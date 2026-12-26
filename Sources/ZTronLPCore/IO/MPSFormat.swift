// MPS reader and writer (specification §3, §4.5, §14.2).
//
// The reader accepts free and fixed MPS (sections NAME, OBJSENSE, OBJSENSE MAX, ROWS, COLUMNS
// with integer markers, RHS, RANGES, BOUNDS, INDICATORS, ENDATA). The writer emits free MPS by default
// with shortest round-trip number formatting, so `read(write(lp)) == lp` for every number
// but one bound of a range row that MPS cannot hold exactly (see `write`).

import Foundation

/// MPS and LP files have no spelling for "no bound" where a number is expected, so by
/// long-standing convention a bound or right-hand side of magnitude 1e20 or more means exactly
/// that. Both readers map such values to ±∞ on the side where an infinite bound makes sense
/// (an upper bound of +1e30, a lower bound of −1e30); read as finite numbers they would
/// poison ratio tests and bound flips. Coefficients are never reinterpreted. A value that is
/// infinite on the other side (a lower bound of +∞, an upper bound of −∞), an infinite
/// coefficient or objective constant, and NaN anywhere are refused with
/// `SolverError.invalidModel` (`refuseUnusableReadValues`).
let conventionalInfinity = 1e20

public enum MPSFormat {
    /// Options of the reader.
    public struct ReadOptions: Sendable {
        /// Keep `N` rows after the first as free rows. The default drops them, as every
        /// mainstream reader does: they constrain nothing.
        public var keepFreeRows: Bool = false
        /// Force fixed-column parsing (names may then contain spaces). The default tries free
        /// tokenization first and falls back to fixed columns when that fails.
        public var fixedColumns: Bool = false
        public init() {}
    }

    // MARK: - Reading

    /// Parses an MPS document.
    ///
    /// The document must end with `ENDATA`: one that stops earlier is refused as cut short.
    /// RHS, RANGES and BOUNDS are read in any order after the rows and columns they name, and a
    /// section given twice adds to what was read. A row has at most one value in RHS and one in
    /// RANGES; a BOUNDS line has at most four fields.
    ///
    /// A line that starts in its first character is a section line, and a section line is its
    /// keyword alone: NAME keeps the model's name, OBJSENSE may carry MIN or MAX, and what
    /// follows ENDATA is not read. Any other section line with a further field is refused: it
    /// is a data line that is not indented (`RHS g 5` of a set named RHS), and taking it for
    /// the section line would drop its row and value without a word.
    ///
    /// The section INDICATORS (lines `IF row column value`: the row must hold when the binary
    /// column has the value, 0 or 1) may stand anywhere after the rows and columns it names.
    /// Each of its rows is rewritten as a big-M row over the bounds of the whole file
    /// (`IndicatorRows`, §9.3); an equality or a ranged row becomes two rows, the second
    /// appended after the file's rows as `<name>_ge`. The column must be integer with the
    /// bounds 0 and 1 (or fixed at 0 or at 1), the row a constraint with at most one indicator; a row whose M would
    /// need the bound of an unbounded column is refused as unsupported.
    ///
    /// Throws `SolverError.invalidModel` with a `.syntax` diagnostic for malformed input, with
    /// `.nonFiniteValue` or `.nonFiniteCoefficient` for a value no linear program has, and
    /// `SolverError.unsupported` for sections outside linear programming (quadratic terms,
    /// SOS, semi-continuous bounds) and for an indicator row without a finite activity bound.
    public static func read(_ text: String, options: ReadOptions = .init()) throws -> CompiledLP {
        if options.fixedColumns {
            return try parse(text, fixed: true, options: options)
        }
        do {
            return try parse(text, fixed: false, options: options)
        } catch let first as SolverError {
            // Fixed-format files may have names with embedded spaces, which whitespace
            // tokenization cannot read. Retry by column position; report the original error
            // if that fails as well.
            guard case .invalidModel = first else { throw first }
            if let retried = try? parse(text, fixed: true, options: options) { return retried }
            throw first
        }
    }

    /// Reads an MPS file.
    public static func read(contentsOf url: URL, options: ReadOptions = .init()) throws -> CompiledLP {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw SolverError.invalidModel(.error(.syntax(line: 0, message: "the file is not text")))
        }
        return try read(text, options: options)
    }

    private enum Section {
        case none, name, objsense, objsect, rows, columns, rhs, ranges, bounds, indicators, end
    }

    private static func syntax(_ line: Int, _ message: String) -> SolverError {
        .invalidModel(.error(.syntax(line: line, message: message)))
    }

    private static func number(_ token: Substring, line: Int) throws -> Double {
        if let value = Double(token) { return value }
        // Fortran-style exponents: 1.5D+02.
        let patched = token.replacingOccurrences(of: "D", with: "e").replacingOccurrences(of: "d", with: "e")
        if let value = Double(patched) { return value }
        let lowered = token.lowercased()
        if lowered == "inf" || lowered == "+inf" || lowered == "infinity" || lowered == "+infinity" || lowered == "1e+30" {
            return .infinity
        }
        if lowered == "-inf" || lowered == "-infinity" { return -.infinity }
        throw syntax(line, "'\(token)' is not a number")
    }

    /// Splits a data line into fields: by whitespace, or by the fixed MPS column positions
    /// (2–3, 5–12, 15–22, 25–36, 40–47, 50–61).
    private static func fields(of line: Substring, fixed: Bool) -> [Substring] {
        if !fixed {
            return line.split(whereSeparator: { $0 == " " || $0 == "\t" })
        }
        let characters = Array(line)
        func slice(_ from: Int, _ to: Int) -> Substring? {
            guard characters.count >= from else { return nil }
            let end = Swift.min(to, characters.count)
            let text = String(characters[(from - 1)..<end]).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : Substring(text)
        }
        var result: [Substring] = []
        for (from, to) in [(2, 3), (5, 12), (15, 22), (25, 36), (40, 47), (50, 61)] {
            if let field = slice(from, to) { result.append(field) }
        }
        return result
    }

    /// Drops a `$` comment from the fields of a data line (§9.3). In MPS a `$` as the first
    /// character of field 3 or field 5 starts a comment that runs to the end of the line, as on
    /// line 319,610 of neos-5044663-wairoa, `    C0063540  LB_full              0   $ empty column`
    /// (the `$` at column 40, the first character of field 5). The first field after the first
    /// field of the line that starts with `$` and stands where a comment may start ends the
    /// line, and goes with every field after it. A comment may start at these positions,
    /// counted from 0 over the fields the line has (a blank field of fixed format is not
    /// counted): ROWS 2, after the type and the name; COLUMNS 1, after the column, and 3 and 5,
    /// after one or two pairs; RHS and RANGES 1 to 5, after the set name or after one or two
    /// pairs with or without it; BOUNDS 2 to 4, after the type and the set name or after a full
    /// bound. A `$` field anywhere else is left to the section's parser, and the search goes on
    /// after it, so in ` UP $y 4   $ note` the column `$y` (BOUNDS 1) is bounded and the comment
    /// dropped (§13.17 item 26). The first field is never a comment, so a name such as `$x`
    /// there is a name. In fixed format with a blank set
    /// name, field 3 stands at position 0 (RHS, RANGES) or 1 (BOUNDS), so a `$` there is read
    /// as data (§13.17 item 25). A `$` field where a value belongs is refused as not a number
    /// in COLUMNS (positions 2 and 4); in RHS, RANGES and BOUNDS it ends the line like any other
    /// at those positions, and the line left is then read: `rhs c1 $5` is refused as "'c1' is
    /// not a number", `c1 $5` as "incomplete line", `UP x $5` as a bound without a value.
    ///
    /// One exception (§13.17 item 24, repair (b)): where a row name may stand (COLUMNS 1 and 3;
    /// RHS and RANGES 1 to 3, with or without a set name) or a column name (BOUNDS 2, after a set
    /// name), a field that starts with `$` and that `isDeclared` names is kept as that name, and
    /// the search goes on after it. Where no name belongs (ROWS 2, COLUMNS 5, RHS and RANGES 4
    /// and 5, BOUNDS 3 and 4) a declared name starts a comment like any other `$` field. The cost
    /// is a comment whose first word is a declared name: read as that name (`x c1 1 $r 2`, or
    /// `FR x $y`, which frees `$y`), or refused (`x c1 1 $r note`). INDICATORS (`IF row column
    /// value`, group IO-02): a comment may start at 2, field 3, where a declared column name is
    /// kept, and at 4, after a complete line. Other sections are returned as they are.
    private static func droppingComment(
        _ tokens: [Substring], section: Section, isDeclared: (Substring) -> Bool
    ) -> [Substring] {
        var k = 1
        while k < tokens.count {
            guard tokens[k].first == "$" else {
                k += 1
                continue
            }
            let ends: Bool
            let nameMayStand: Bool
            switch section {
            case .rows:
                ends = k == 2
                nameMayStand = false
            case .columns:
                ends = k == 1 || k == 3 || k == 5
                nameMayStand = k == 1 || k == 3
            case .rhs, .ranges:
                ends = k <= 5
                nameMayStand = k <= 3
            case .bounds:
                ends = k >= 2 && k <= 4
                nameMayStand = k == 2
            case .indicators:
                ends = k == 2 || k == 4
                nameMayStand = k == 2
            case .none, .name, .objsense, .objsect, .end:
                ends = false
                nameMayStand = false
            }
            guard ends else {
                k += 1
                continue
            }
            if nameMayStand && isDeclared(tokens[k]) {
                k += 1
                continue
            }
            return Array(tokens[..<k])
        }
        return tokens
    }

    /// One line `IF row column value` of the section INDICATORS (§9.3): the row must hold when
    /// the binary column has the value, 0 or 1. `line` is the line's number in the document.
    typealias IndicatorLine = (row: String, column: String, value: Int, line: Int)

    /// The lines of the section INDICATORS of a document, in the order of the file, as they
    /// are read and before anything is asked of the rows and columns they name. Throws the
    /// syntax errors of the document, those of the section's lines included.
    static func indicatorLines(in text: String, fixed: Bool = false) throws -> [IndicatorLine] {
        var lines: [IndicatorLine] = []
        _ = try parse(text, fixed: fixed, options: .init(), indicatorLines: &lines, linesOnly: true)
        return lines
    }

    private static func parse(_ text: String, fixed: Bool, options: ReadOptions) throws -> CompiledLP {
        var lines: [IndicatorLine] = []
        guard let lp = try parse(text, fixed: fixed, options: options, indicatorLines: &lines, linesOnly: false) else {
            throw SolverError.internalInconsistency("the MPS reader returned no problem")
        }
        return lp
    }

    /// Reads a document. With `linesOnly` it stops when the whole text is read and returns
    /// `nil`: `indicators` then holds the lines of the section INDICATORS.
    private static func parse(
        _ text: String, fixed: Bool, options: ReadOptions, indicatorLines indicators: inout [IndicatorLine],
        linesOnly: Bool
    ) throws -> CompiledLP? {
        var section = Section.none
        var sense = ObjectiveSense.minimize

        // Rows.
        var rowIndex: [String: Int] = [:]          // constraint rows only
        var rowNames: [String] = []
        var rowType: [Character] = []
        var objectiveRow: String? = nil
        var ignoredRows = Set<String>()

        // Columns.
        var columnIndex: [String: Int] = [:]
        var columnNames: [String] = []
        var cost: [Double] = []
        var isInteger: [Bool] = []
        var entries: [(row: Int, col: Int, value: Double)] = []
        var inIntegerBlock = false

        // Right-hand sides, ranges, bounds.
        var rhs: [Double] = []
        var range: [Double?] = []
        var objectiveConstant = 0.0
        // The rows that have a value in RHS, and in RANGES: a second one is refused.
        var rhsGiven = Set<String>()
        var rangeGiven = Set<String>()
        var lower: [Double] = []
        var upper: [Double] = []
        var boundSeen: [Bool] = []

        func column(named name: Substring, line: Int) throws -> Int {
            guard let j = columnIndex[String(name)] else { throw syntax(line, "unknown column '\(name)'") }
            return j
        }

        var lineNumber = 0
        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            lineNumber += 1
            var line = rawLine
            if line.last == "\r" { line = line.dropLast() }
            if line.isEmpty || line.first == "*" { continue }
            if line.allSatisfy({ $0 == " " || $0 == "\t" }) { continue }

            let isHeader = line.first != " " && line.first != "\t"
            if isHeader {
                let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                let keyword = tokens[0].uppercased()
                switch keyword {
                case "NAME":
                    section = .name
                case "OBJSENSE":
                    section = .objsense
                    if tokens.count > 1 {
                        let value = tokens[1].uppercased()
                        if value.hasPrefix("MAX") {
                            sense = .maximize
                        } else if value.hasPrefix("MIN") {
                            sense = .minimize
                        } else {
                            // The same word on a line of its own is refused below: ignored
                            // here, it would leave the problem minimised without a word.
                            throw syntax(lineNumber, "OBJSENSE must be MIN or MAX, found '\(tokens[1])'")
                        }
                    }
                case "OBJSECT":
                    section = .objsect
                case "ROWS":
                    section = .rows
                case "COLUMNS":
                    section = .columns
                case "RHS":
                    section = .rhs
                case "RANGES":
                    section = .ranges
                case "BOUNDS":
                    section = .bounds
                case "ENDATA":
                    section = .end
                case "INDICATORS":
                    section = .indicators
                case "QUADOBJ", "QMATRIX", "QSECTION", "QCMATRIX", "SOS", "PWLOBJ", "GENCONS", "CSECTION", "LAZYCONS", "USERCUTS":
                    throw SolverError.unsupported("the MPS section \(keyword) is outside linear programming")
                default:
                    throw syntax(lineNumber, "unknown section '\(tokens[0])'")
                }
                if section == .end { break }
                // A section line is its keyword and nothing else (NAME keeps the model's name,
                // OBJSENSE its sense). A line that starts in its first character and carries
                // further fields is a data line that is not indented, such as `RHS g 5` of a
                // set named RHS: read as the section line, its row and value would be dropped
                // without a word and the problem read would not be the file's (specification
                // v0.2 §13.17 item 80). It is refused.
                if tokens.count > 1 && keyword != "NAME" && keyword != "OBJSENSE" {
                    throw syntax(
                        lineNumber,
                        "the section line \(keyword) carries further fields ('\(tokens[1])'): a data line starts with a blank")
                }
                continue
            }

            let tokens = droppingComment(fields(of: line, fixed: fixed), section: section) { name in
                let name = String(name)
                if section == .bounds || section == .indicators { return columnIndex[name] != nil }
                return rowIndex[name] != nil || name == objectiveRow || ignoredRows.contains(name)
            }
            if tokens.isEmpty { continue }

            switch section {
            case .none, .name, .end:
                continue

            case .objsense:
                let value = tokens[0].uppercased()
                if value.hasPrefix("MAX") {
                    sense = .maximize
                } else if value.hasPrefix("MIN") {
                    sense = .minimize
                } else {
                    throw syntax(lineNumber, "OBJSENSE must be MIN or MAX, found '\(tokens[0])'")
                }

            case .objsect:
                objectiveRow = String(tokens[0])

            case .rows:
                guard tokens.count >= 2 else { throw syntax(lineNumber, "a ROWS line needs a type and a name") }
                let type = tokens[0].uppercased()
                let name = String(tokens[1])
                switch type {
                case "N":
                    if objectiveRow == nil {
                        objectiveRow = name
                    } else if name != objectiveRow {
                        if options.keepFreeRows {
                            guard rowIndex[name] == nil else { throw syntax(lineNumber, "duplicate row '\(name)'") }
                            rowIndex[name] = rowNames.count
                            rowNames.append(name)
                            rowType.append("N")
                            rhs.append(0)
                            range.append(nil)
                        } else {
                            ignoredRows.insert(name)
                        }
                    }
                case "L", "G", "E":
                    guard rowIndex[name] == nil, name != objectiveRow else {
                        throw syntax(lineNumber, "duplicate row '\(name)'")
                    }
                    rowIndex[name] = rowNames.count
                    rowNames.append(name)
                    rowType.append(type.first!)
                    rhs.append(0)
                    range.append(nil)
                default:
                    throw syntax(lineNumber, "unknown row type '\(tokens[0])'")
                }

            case .columns:
                // Integer markers: <name> 'MARKER' 'INTORG' / 'INTEND'.
                if tokens.count >= 3, tokens[1].uppercased() == "'MARKER'" {
                    let kind = tokens[2].uppercased()
                    if kind == "'INTORG'" {
                        inIntegerBlock = true
                    } else if kind == "'INTEND'" {
                        inIntegerBlock = false
                    } else {
                        throw syntax(lineNumber, "unknown marker \(tokens[2])")
                    }
                    continue
                }
                guard tokens.count == 3 || tokens.count == 5 else {
                    throw syntax(lineNumber, "a COLUMNS line needs a column and one or two (row, value) pairs")
                }
                let name = String(tokens[0])
                let j: Int
                if let existing = columnIndex[name] {
                    j = existing
                } else {
                    j = columnNames.count
                    columnIndex[name] = j
                    columnNames.append(name)
                    cost.append(0)
                    isInteger.append(inIntegerBlock)
                    lower.append(0)
                    upper.append(.infinity)
                    boundSeen.append(false)
                }
                var k = 1
                while k + 1 < tokens.count {
                    let row = String(tokens[k])
                    let value = try number(tokens[k + 1], line: lineNumber)
                    guard value.isFinite else { throw syntax(lineNumber, "the coefficient of '\(name)' in '\(row)' is not finite") }
                    if row == objectiveRow {
                        cost[j] += value
                    } else if let i = rowIndex[row] {
                        if value != 0 { entries.append((i, j, value)) }
                    } else if !ignoredRows.contains(row) {
                        throw syntax(lineNumber, "unknown row '\(row)'")
                    }
                    k += 2
                }

            case .rhs, .ranges:
                // [set] row value [row value]: an odd token count means the set name is present.
                var k = tokens.count % 2 == 1 ? 1 : 0
                guard tokens.count >= 2 else { throw syntax(lineNumber, "incomplete line") }
                while k + 1 < tokens.count {
                    let row = String(tokens[k])
                    let value = try number(tokens[k + 1], line: lineNumber)
                    guard !value.isNaN else { throw syntax(lineNumber, "the value of '\(row)' is not a number") }
                    let isFirst = section == .rhs ? rhsGiven.insert(row).inserted : rangeGiven.insert(row).inserted
                    guard isFirst else {
                        throw syntax(lineNumber, "'\(row)' is given twice in \(section == .rhs ? "RHS" : "RANGES")")
                    }
                    if row == objectiveRow {
                        // The objective's right-hand side is the negated objective constant.
                        if section == .rhs { objectiveConstant = -value }
                    } else if let i = rowIndex[row] {
                        if section == .rhs { rhs[i] = value } else { range[i] = value }
                    } else if !ignoredRows.contains(row) {
                        throw syntax(lineNumber, "unknown row '\(row)'")
                    }
                    k += 2
                }

            case .bounds:
                let type = tokens[0].uppercased()
                let needsValue: Bool
                switch type {
                case "UP", "LO", "FX", "LI", "UI": needsValue = true
                case "FR", "MI", "PL", "BV": needsValue = false
                case "SC", "SI":
                    throw SolverError.unsupported("semi-continuous bounds (\(type)) are outside linear programming")
                default:
                    throw syntax(lineNumber, "unknown bound type '\(tokens[0])'")
                }
                // type [set] column [value]
                guard tokens.count <= 4 else {
                    throw syntax(lineNumber, "a BOUNDS line has at most four fields, found \(tokens.count)")
                }
                var columnToken: Substring
                var valueToken: Substring? = nil
                if needsValue {
                    guard tokens.count >= 3 else { throw syntax(lineNumber, "a \(type) bound needs a column and a value") }
                    if tokens.count >= 4 {
                        columnToken = tokens[2]
                        valueToken = tokens[3]
                    } else {
                        columnToken = tokens[1]
                        valueToken = tokens[2]
                    }
                } else {
                    guard tokens.count >= 2 else { throw syntax(lineNumber, "a \(type) bound needs a column") }
                    if tokens.count == 2 {
                        columnToken = tokens[1]
                    } else if columnIndex[String(tokens[2])] != nil {
                        columnToken = tokens[2]          // type set column [dummy value]
                    } else {
                        columnToken = tokens[1]          // type column dummy-value
                    }
                }
                let j = try column(named: columnToken, line: lineNumber)
                let value = try valueToken.map { try number($0, line: lineNumber) } ?? 0
                if value.isNaN { throw syntax(lineNumber, "a bound of '\(columnToken)' is not a number") }
                switch type {
                case "UP":
                    upper[j] = value
                    // An upper bound below zero on a column whose lower bound was never given
                    // makes the lower bound −∞ (the long-standing MPS convention).
                    if value < 0 && lower[j] == 0 && !boundSeen[j] { lower[j] = -.infinity }
                case "LO":
                    lower[j] = value
                case "FX":
                    lower[j] = value
                    upper[j] = value
                case "FR":
                    lower[j] = -.infinity
                    upper[j] = .infinity
                case "MI":
                    lower[j] = -.infinity
                case "PL":
                    upper[j] = .infinity
                case "BV":
                    isInteger[j] = true
                    lower[j] = 0
                    upper[j] = 1
                case "LI":
                    isInteger[j] = true
                    lower[j] = value
                case "UI":
                    isInteger[j] = true
                    upper[j] = value
                default:
                    break
                }
                boundSeen[j] = true

            case .indicators:
                // IF row column value
                guard tokens.count == 4 else {
                    throw syntax(lineNumber, "an INDICATORS line needs IF, a row, a column and a value, found \(tokens.count) fields")
                }
                guard tokens[0].uppercased() == "IF" else {
                    throw syntax(lineNumber, "unknown indicator type '\(tokens[0])'")
                }
                let value = try number(tokens[3], line: lineNumber)
                guard value == 0 || value == 1 else {
                    throw syntax(lineNumber, "the value of an indicator is 0 or 1, found '\(tokens[3])'")
                }
                indicators.append((String(tokens[1]), String(tokens[2]), value == 1 ? 1 : 0, lineNumber))
            }
        }

        guard section == .end || !rowNames.isEmpty || !columnNames.isEmpty else {
            throw syntax(lineNumber, "the document has no ROWS or COLUMNS section")
        }
        // A document that stops before ENDATA is cut short: reading it would return a smaller
        // problem than the one that was written.
        guard section == .end else { throw syntax(lineNumber, "the document ends without ENDATA") }
        if linesOnly { return nil }

        let m = rowNames.count
        let n = columnNames.count
        // `rhs` and `range` have one entry per row: the ROWS section appends to all of them, so
        // RHS and RANGES may come in any order and more than once.

        // Integer columns declared between markers and given no bound are binary.
        for j in 0..<n where isInteger[j] && !boundSeen[j] {
            lower[j] = 0
            upper[j] = 1
        }

        var rl = [Double](repeating: 0, count: m)
        var ru = [Double](repeating: 0, count: m)
        for i in 0..<m {
            let b = rhs[i]
            switch rowType[i] {
            case "L":
                rl[i] = -.infinity
                ru[i] = b
                if let r = range[i] { rl[i] = b - Swift.abs(r) }
            case "G":
                rl[i] = b
                ru[i] = .infinity
                if let r = range[i] { ru[i] = b + Swift.abs(r) }
            case "E":
                rl[i] = b
                ru[i] = b
                if let r = range[i] {
                    if r >= 0 { ru[i] = b + Swift.abs(r) } else { rl[i] = b - Swift.abs(r) }
                }
            default:   // "N": a free row kept on request
                rl[i] = -.infinity
                ru[i] = .infinity
            }
        }
        // Magnitudes of 1e20 and more mean "no bound" (`conventionalInfinity`).
        for i in 0..<m {
            if rl[i] <= -conventionalInfinity { rl[i] = -.infinity }
            if ru[i] >= conventionalInfinity { ru[i] = .infinity }
        }
        for j in 0..<n {
            if lower[j] <= -conventionalInfinity { lower[j] = -.infinity }
            if upper[j] >= conventionalInfinity { upper[j] = .infinity }
        }
        for j in 0..<n where lower[j] > upper[j] {
            throw SolverError.invalidModel(
                .error(.inconsistentVariableBounds(variable: columnNames[j], lower: lower[j], upper: upper[j])))
        }
        guard n <= Int(Int32.max), m <= Int(Int32.max), entries.count <= Int(Int32.max) else {
            throw SolverError.invalidModel(.error(.sizeLimitExceeded(what: "rows, columns or nonzeros", count: Swift.max(n, m, entries.count))))
        }

        // The indicators are checked here, when the whole file is read: the section may stand
        // before the BOUNDS that make its column a binary or not, and the bounds are now the
        // final ones (row IO-02.2). The column must be integer with the bounds 0 and 1, or
        // fixed at one of them: for a column that can be anything but 0 or 1 the rewritten
        // row is not the indicator (IndicatorRows.lean, I9). A row of type N constrains
        // nothing, whether the reader keeps it or drops it.
        var indicatorOfRow: [Int: Int] = [:]
        var switched: [(row: Int, column: Int, value: Int)] = []
        for (k, indicator) in indicators.enumerated() {
            func invalid(_ what: String) -> SolverError {
                syntax(indicator.line, "the indicator on row '\(indicator.row)' \(what)")
            }
            guard indicator.row != objectiveRow else { throw invalid("names the objective") }
            guard !ignoredRows.contains(indicator.row) else { throw invalid("names a free row (type N)") }
            guard let i = rowIndex[indicator.row] else { throw invalid("names a row the model does not have") }
            guard rowType[i] != "N" else { throw invalid("names a free row (type N)") }
            guard let j = columnIndex[indicator.column] else {
                throw invalid("names a column the model does not have, '\(indicator.column)'")
            }
            // Bounds of 0 and 1, or both 0 or both 1: a binary that BOUNDS fix is still 0 or 1.
            guard isInteger[j], lower[j] == 0 || lower[j] == 1, upper[j] == 0 || upper[j] == 1 else {
                let kind = isInteger[j] ? "integer" : "continuous"
                throw invalid(
                    "needs an integer column with bounds of 0 or 1: '\(indicator.column)' is \(kind) with the bounds \(lower[j]) and \(upper[j])")
            }
            if let first = indicatorOfRow[i] {
                throw invalid("is the row's second: the first is on line \(indicators[first].line)")
            }
            indicatorOfRow[i] = k
            switched.append((i, j, indicator.value))
        }

        var a = SparseCSC.fromTriplets(rows: m, cols: n, entries)
        try refuseUnusableReadValues(
            a: a, cost: cost, constant: objectiveConstant, xl: lower, xu: upper, rl: rl, ru: ru,
            columnNames: columnNames, rowNames: rowNames)
        // The rows under an indicator become big-M rows over the file's final bounds (row
        // IO-02.6). A file without indicators does not come here.
        if !switched.isEmpty {
            var otherNames = ignoredRows
            if let objectiveRow { otherNames.insert(objectiveRow) }
            a = try convertingIndicators(
                switched, in: a, lower: lower, upper: upper, rl: &rl, ru: &ru, rowNames: &rowNames,
                otherNames: otherNames)
        }
        let flip = sense == .maximize
        let c = flip ? cost.map { $0 == 0 ? 0 : -$0 } : cost
        let c0 = flip ? (objectiveConstant == 0 ? 0 : -objectiveConstant) : objectiveConstant
        var integerColumns: [Int32] = []
        for j in 0..<n where isInteger[j] { integerColumns.append(Int32(j)) }
        return CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: lower, xu: upper, rl: rl, ru: ru,
            integerColumns: integerColumns, names: LPNames(columns: columnNames, rows: rowNames))
    }

    /// The matrix of a read problem with every row under an indicator rewritten as a big-M
    /// row (`IndicatorRows`, §9.3), and the rows' sides and names brought along.
    ///
    /// `indicators` holds, per indicator, the indices of its row and its binary column and
    /// its value: validated, so one indicator per row and a column that is integer with
    /// bounds of 0 or 1. `a`, `lower`, `upper`, `rl`, `ru` are the problem as read, the bounds
    /// final. The M of a row is taken over its coefficients and the bounds as read, so no
    /// rewrite depends on another.
    ///
    /// A row with one finite side is rewritten in place: only the binary's entry and that
    /// side change. A row with two finite sides (an equality or a range) keeps its `≤` half in
    /// place, and its `≥` half is appended after the last row of the problem, in the order of
    /// the indicators, as a row of its own with the same entries in the other columns. Its
    /// name is `<name>_ge`, with underscores added while that is the name of a row of the
    /// file (`otherNames`: the objective and the dropped N rows) or of a row appended before.
    /// No index of an existing row or column moves.
    ///
    /// Throws `SolverError.unsupported` for a row whose needed activity is not finite.
    private static func convertingIndicators(
        _ indicators: [(row: Int, column: Int, value: Int)], in a: SparseCSC, lower: [Double], upper: [Double],
        rl: inout [Double], ru: inout [Double], rowNames: inout [String], otherNames: Set<String>
    ) throws -> SparseCSC {
        let n = Int(a.cols)
        // The problem as read, for the activities of its rows and for its rows' entries.
        let read = CompiledLP(a: a, c: [Double](repeating: 0, count: n), xl: lower, xu: upper, rl: rl, ru: ru)
        let activity = RowActivity(lp: read, lower: lower, upper: upper)
        var taken = Set(rowNames).union(otherNames)
        // Per rewritten row, the binary's new coefficient; and the entries of the new rows.
        var binaryEntry: [Int: (column: Int, value: Double)] = [:]
        var appended: [(row: Int, col: Int, value: Double)] = []
        for indicator in indicators {
            let i = indicator.row
            let entries = read.aT.range(ofColumn: i)
            var binaryCoefficient = 0.0
            for p in entries where Int(read.aT.rowIndex[p]) == indicator.column {
                binaryCoefficient = read.aT.values[p]
            }
            guard
                let rows = IndicatorRows.rows(
                    name: rowNames[i], lower: rl[i], upper: ru[i], binaryCoefficient: binaryCoefficient,
                    binaryBounds: (lower[indicator.column], upper[indicator.column]), value: indicator.value,
                    activity: activity, row: i),
                let inPlace = rows.first
            else {
                throw SolverError.unsupported("indicator row \(rowNames[i]) needs a finite activity bound")
            }
            binaryEntry[i] = (indicator.column, inPlace.binaryCoefficient)
            rl[i] = inPlace.lower
            ru[i] = inPlace.upper
            for new in rows.dropFirst() {
                var name = new.name
                while taken.contains(name) { name += "_" }
                taken.insert(name)
                let index = rowNames.count
                rowNames.append(name)
                rl.append(new.lower)
                ru.append(new.upper)
                for p in entries where Int(read.aT.rowIndex[p]) != indicator.column {
                    appended.append((index, Int(read.aT.rowIndex[p]), read.aT.values[p]))
                }
                appended.append((index, indicator.column, new.binaryCoefficient))
            }
        }
        guard rowNames.count <= Int(Int32.max), a.nnz + indicators.count + appended.count <= Int(Int32.max) else {
            throw SolverError.invalidModel(
                .error(.sizeLimitExceeded(what: "rows or nonzeros", count: Swift.max(rowNames.count, a.nnz + appended.count))))
        }
        // Every entry as read but the binaries' in their rows, then those, then the new rows:
        // no position twice, so nothing is summed.
        var entries: [(row: Int, col: Int, value: Double)] = []
        entries.reserveCapacity(a.nnz + indicators.count + appended.count)
        for j in 0..<n {
            for p in a.range(ofColumn: j) {
                let i = Int(a.rowIndex[p])
                if let binary = binaryEntry[i], binary.column == j { continue }
                entries.append((i, j, a.values[p]))
            }
        }
        for indicator in indicators {
            if let binary = binaryEntry[indicator.row] { entries.append((indicator.row, binary.column, binary.value)) }
        }
        entries.append(contentsOf: appended)
        return SparseCSC.fromTriplets(rows: rowNames.count, cols: n, entries)
    }

    // MARK: - Writing

    /// Writes a problem as MPS.
    ///
    /// Free format (the default) keeps every name that is one field of a line and does not start
    /// with `$` (in any other, a blank, a tab or a line break becomes `_`, a leading `$` becomes
    /// `_` because a reader takes such a field for a comment where a row or column name stands,
    /// §9.3, the empty name becomes `_`, and names made equal are numbered `_2`, `_3`, …) and
    /// prints numbers with the shortest
    /// representation that reads back to the same `Double`, so the numbers read back as they
    /// are, with one exception. MPS stores a range row as one bound and the width of the range,
    /// and for some pairs of bounds no `Double` width gives back the other bound. Such a row is
    /// anchored at its bound of smaller magnitude, which reads back exactly; the other bound
    /// reads back within 2⁻⁵¹ of its magnitude. Fixed
    /// format places fields in the classic column positions; it cannot hold more than twelve
    /// characters per number or eight per name, so it is lossy and replaces longer names, and
    /// names that start with `$`, by generated ones.
    public static func write(_ lp: CompiledLP, free: Bool = true, name: String = "ZTRONLP") -> String {
        let m = lp.m
        let n = lp.n
        var columnNames = lp.names.columns
        var rowNames = lp.names.rows
        var objectiveName = "COST"

        /// Whether a character ends a field or a line when the file is read: a name cannot hold it.
        func separates(_ c: Character) -> Bool { c == " " || c == "\t" || c.isNewline }
        /// Whether a name can be written as it is: one field, and not one a reader takes for a
        /// comment (a field that starts with `$`, §9.3; §13.17 item 24, repair (a)).
        func usable(_ s: String) -> Bool {
            !s.isEmpty && !s.contains(where: separates) && s.first != "$"
        }
        /// A name that is one field and does not start with `$`: separators become underscores,
        /// a leading `$` becomes `_`, the empty name becomes `_`.
        func freeName(_ s: String) -> String {
            if usable(s) { return s }
            if s.isEmpty { return "_" }
            let joined = String(s.map { separates($0) ? "_" : $0 })
            return joined.first == "$" ? "_" + joined.dropFirst() : joined
        }
        if free {
            columnNames = LPName.uniqued(columnNames.map(freeName))
            rowNames = LPName.uniqued(rowNames.map(freeName))
        } else {
            if columnNames.contains(where: { $0.count > 8 || !usable($0) }) || Set(columnNames).count != n {
                columnNames = (0..<n).map { "C" + String(format: "%07d", $0 + 1) }
            }
            if rowNames.contains(where: { $0.count > 8 || !usable($0) }) || Set(rowNames).count != m {
                rowNames = (0..<m).map { "R" + String(format: "%07d", $0 + 1) }
            }
        }
        let taken = Set(rowNames)
        while taken.contains(objectiveName) { objectiveName += "_" }

        func format(_ value: Double) -> String {
            if free { return "\(value)" }
            // At most 12 characters: reduce precision until the text fits.
            var precision = 12
            while precision > 1 {
                let text = String(format: "%.\(precision)g", value)
                if text.count <= 12 { return text }
                precision -= 1
            }
            return String(format: "%.1g", value)
        }
        func pad(_ s: String, _ width: Int) -> String {
            s.count >= width ? s : s + String(repeating: " ", count: width - s.count)
        }
        /// One data line with fields 2…6 (field 1 is the two-character type code).
        func dataLine(_ code: String, _ f2: String, _ f3: String, _ f4: String? = nil) -> String {
            if free {
                var parts = [code.isEmpty ? "   " : " " + code, f2, f3]
                if let f4 { parts.append(f4) }
                return parts.joined(separator: " ")
            }
            // Columns 2–3, 5–12, 15–22, 25–36.
            var line = " " + pad(code, 2) + " " + pad(f2, 8) + "  " + pad(f3, 8)
            if let f4 { line += "  " + pad(f4, 12) }
            return line
        }

        let flip = lp.sense == .maximize
        var out: [String] = []
        out.reserveCapacity(n + m + lp.nnz + 16)
        out.append("NAME          \(name)")
        if flip {
            out.append("OBJSENSE")
            out.append("    MAX")
        }

        // Row types and right-hand sides.
        var type = [String](repeating: "E", count: m)
        var rhs = [Double](repeating: 0, count: m)
        var range = [Double?](repeating: nil, count: m)
        for i in 0..<m {
            let (lo, hi) = (lp.rl[i], lp.ru[i])
            if lo == hi {
                type[i] = "E"
                rhs[i] = lo
            } else if lo == -.infinity && hi == .infinity {
                type[i] = "N"
            } else if lo == -.infinity {
                type[i] = "L"
                rhs[i] = hi
            } else if hi == .infinity {
                type[i] = "G"
                rhs[i] = lo
            } else if let r = exactRange(anchor: lo, other: hi, plus: true), Swift.abs(lo) <= Swift.abs(hi) || exactRange(anchor: hi, other: lo, plus: false) == nil {
                // G row anchored at the lower bound: upper = lower + |R|.
                type[i] = "G"
                rhs[i] = lo
                range[i] = r
            } else if let r = exactRange(anchor: hi, other: lo, plus: false) {
                // L row anchored at the upper bound: lower = upper − |R|.
                type[i] = "L"
                rhs[i] = hi
                range[i] = r
            } else if Swift.abs(lo) <= Swift.abs(hi) {
                // No width reproduces the other bound from either anchor (the doubles near R
                // can be spaced wider than those near the bound). Anchor at the bound of smaller
                // magnitude, which then reads back exactly; the other bound b reads back within
                // 2⁻⁵¹·|b|: R = fl(hi − lo) is off by at most 2⁻⁵³·2|b|, the sum's rounding by 2⁻⁵³|b|.
                type[i] = "G"
                rhs[i] = lo
                range[i] = hi - lo
            } else {
                type[i] = "L"
                rhs[i] = hi
                range[i] = hi - lo
            }
        }

        out.append("ROWS")
        out.append(free ? " N \(objectiveName)" : " N  \(objectiveName)")
        for i in 0..<m {
            out.append(free ? " \(type[i]) \(rowNames[i])" : " \(type[i])  \(rowNames[i])")
        }

        out.append("COLUMNS")
        let isInteger = lp.integerMask()
        var inInteger = false
        var marker = 0
        for j in 0..<n {
            if isInteger[j] != inInteger {
                marker += 1
                let kind = isInteger[j] ? "'INTORG'" : "'INTEND'"
                out.append(free ? "    MARKER\(marker) 'MARKER' \(kind)" : "    " + pad("MARKER\(marker)", 8) + "  " + pad("'MARKER'", 8) + "                 " + kind)
                inInteger = isInteger[j]
            }
            var wrote = false
            let cost = flip ? -lp.c[j] : lp.c[j]
            if cost != 0 {
                out.append(dataLine("", columnNames[j], objectiveName, format(cost)))
                wrote = true
            }
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                out.append(dataLine("", columnNames[j], rowNames[Int(lp.a.rowIndex[p])], format(lp.a.values[p])))
                wrote = true
            }
            if !wrote {
                // An empty column still has to be declared; a zero cost entry does that.
                out.append(dataLine("", columnNames[j], objectiveName, format(0)))
            }
        }
        if inInteger {
            marker += 1
            out.append(free ? "    MARKER\(marker) 'MARKER' 'INTEND'" : "    " + pad("MARKER\(marker)", 8) + "  " + pad("'MARKER'", 8) + "                 'INTEND'")
        }

        out.append("RHS")
        let constant = flip ? -lp.c0 : lp.c0
        if constant != 0 {
            out.append(dataLine("", "RHS", objectiveName, format(-constant)))
        }
        for i in 0..<m where rhs[i] != 0 {
            out.append(dataLine("", "RHS", rowNames[i], format(rhs[i])))
        }

        if range.contains(where: { $0 != nil }) {
            out.append("RANGES")
            for i in 0..<m {
                if let r = range[i] { out.append(dataLine("", "RNG", rowNames[i], format(r))) }
            }
        }

        var boundLines: [String] = []
        for j in 0..<n {
            let (lo, hi) = (lp.xl[j], lp.xu[j])
            let cname = columnNames[j]
            if lo == hi {
                boundLines.append(dataLine("FX", "BND", cname, format(lo)))
                continue
            }
            if lo == -.infinity && hi == .infinity {
                boundLines.append(dataLine("FR", "BND", cname))
                continue
            }
            if lo == -.infinity {
                boundLines.append(dataLine("MI", "BND", cname))
            } else if lo != 0 {
                boundLines.append(dataLine("LO", "BND", cname, format(lo)))
            }
            if hi != .infinity {
                boundLines.append(dataLine("UP", "BND", cname, format(hi)))
            } else if isInteger[j] {
                // Without any bound line an integer column would be read back as binary.
                boundLines.append(dataLine("PL", "BND", cname))
            }
        }
        if !boundLines.isEmpty {
            out.append("BOUNDS")
            out.append(contentsOf: boundLines)
        }
        out.append("ENDATA")
        return out.joined(separator: "\n") + "\n"
    }

    /// A range value `R ≥ 0` for which `anchor ± R` reproduces `other` exactly in floating
    /// point, so a range row reads back bit-for-bit. Searches a few ulps around the obvious
    /// candidate; `nil` when none of them works, which happens: for some pairs no width does.
    private static func exactRange(anchor: Double, other: Double, plus: Bool) -> Double? {
        let candidate = Swift.abs(other - anchor)
        func reproduces(_ r: Double) -> Bool {
            (plus ? anchor + r : anchor - r) == other
        }
        if reproduces(candidate) { return candidate }
        var up = candidate
        var down = candidate
        for _ in 0..<8 {
            up = up.nextUp
            down = down.nextDown
            if reproduces(up) { return up }
            if down > 0 && reproduces(down) { return down }
        }
        return nil
    }
}
