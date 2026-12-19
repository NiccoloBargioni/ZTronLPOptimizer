// Transcription of GomoryCuts.Substitution (new/GomoryCuts.swift, CUT-06.1 + CUT-06.2) with a
// mutant switch, a stand-in for CompiledLP (n, m, aT, rl, ru), the assertions of the two tests,
// and a fuzzer printing bit patterns for an exact check in Python.
import Foundation

var M = 0  // mutant number; 0 = the code as written

enum T {
    static let smallestCertifiedProduct = 0x1p-968
    static func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
        let yPart = s - x
        let xPart = s - yPart
        return (x - xPart) + (y - yPart)
    }
    static func sumUpward(_ x: Double, _ y: Double) -> Double {
        let s = x + y
        return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
    }
}

struct LP {
    var n: Int
    var m: Int
    var colStart: [Int]   // aT: column i = row i
    var rowIndex: [Int32]
    var values: [Double]
    var rl: [Double]
    var ru: [Double]
    func range(ofColumn i: Int) -> Range<Int> { colStart[i]..<colStart[i + 1] }
    // dense rows -> sparse, exact zeros dropped unless keepZeros
    init(rows: [[Double]], keepZeros: Bool = false, rl: [Double]? = nil, ru: [Double]? = nil) {
        m = rows.count; n = rows.first?.count ?? 0
        colStart = [0]; rowIndex = []; values = []
        for r in rows {
            for (k, v) in r.enumerated() where v != 0 || keepZeros { rowIndex.append(Int32(k)); values.append(v) }
            colStart.append(values.count)
        }
        self.rl = rl ?? [Double](repeating: -.infinity, count: m)
        self.ru = ru ?? [Double](repeating: .infinity, count: m)
    }
    init(n: Int, sparseRows: [[(Int, Double)]]) {
        self.n = n; m = sparseRows.count
        colStart = [0]; rowIndex = []; values = []
        for r in sparseRows {
            for (k, v) in r { rowIndex.append(Int32(k)); values.append(v) }
            colStart.append(values.count)
        }
        rl = [Double](repeating: -.infinity, count: m)
        ru = [Double](repeating: .infinity, count: m)
    }
}

typealias Term = (column: Int32, gamma: Double, atUpper: Bool, bound: Double)

struct Sub {
    var coefficient: [Double]
    var coefficientError: [Double]
    var constant = 0.0
    var constantError = 0.0
    init(structuralColumns n: Int) {
        coefficient = [Double](repeating: 0, count: n)
        coefficientError = [Double](repeating: 0, count: n)
    }
    mutating func add(_ value: Double, toColumn k: Int) {
        let sum = coefficient[k] + value
        let remainder = T.sumRemainder(coefficient[k], value, sum: sum)
        coefficient[k] = sum
        coefficientError[k] = T.sumUpward(coefficientError[k], abs(remainder))
    }
    static func add(_ gamma: Double, times factor: Double, sign: Double, to value: inout Double, error: inout Double, coef: Bool) {
        let product = gamma * factor
        var lost = abs((-product).addingProduct(gamma, factor))
        if M == 11 { lost = (-product).addingProduct(gamma, factor) }
        if coef && M == 6 { lost = 0 }
        let charge = !(coef && M == 8)
        let exempt = M == 13 ? true : (gamma != 0 && factor != 0)
        if charge && abs(product) < T.smallestCertifiedProduct, exempt {
            lost = M == 12 ? lost + Double.leastNonzeroMagnitude : T.sumUpward(lost, Double.leastNonzeroMagnitude)
        }
        let sum = value + sign * product
        var rem = abs(T.sumRemainder(value, sign * product, sum: sum))
        if M == 14 { rem = T.sumRemainder(value, sign * product, sum: sum) }
        if coef && M == 7 { rem = 0 }
        lost = M == 12 ? lost + rem : T.sumUpward(lost, rem)
        value = sum
        error = M == 15 ? error + lost : T.sumUpward(error, lost)
    }
    mutating func addToConstant(_ gamma: Double, times bound: Double, sign: Double) {
        var (value, error) = (constant, constantError)
        Self.add(gamma, times: bound, sign: sign, to: &value, error: &error, coef: false)
        (constant, constantError) = (value, error)
    }
    mutating func substituteStructurals(of terms: [Term]) {
        for term in terms where Int(term.column) < coefficient.count {
            let sign: Double = term.atUpper ? -1 : 1
            add(sign * term.gamma, toColumn: Int(term.column))
            addToConstant(term.gamma, times: term.bound, sign: sign)
        }
    }
    mutating func substituteLogicals(of terms: [Term], lp: LP) {
        let n = lp.n
        precondition(coefficient.count == n)
        for term in terms where (M == 4 ? Int(term.column) > n : Int(term.column) >= n) {
            let sign: Double = term.atUpper ? -1 : 1
            var i = Int(term.column) - n
            if M == 9 { i = (i + 1) % lp.m }
            if M == 19 { i = 0 }
            for p in lp.range(ofColumn: i) {
                let k = M == 16 ? p - lp.colStart[i] : (M == 18 ? 0 : Int(lp.rowIndex[p]))
                var (value, error) = (coefficient[k], coefficientError[k])
                let csign = M == 1 ? -sign : sign
                Self.add(term.gamma, times: M == 17 ? lp.values[k] : lp.values[p], sign: csign, to: &value, error: &error, coef: true)
                if M == 5 { coefficient[k] = value } else { (coefficient[k], coefficientError[k]) = (value, error) }
            }
            if M == 3 { continue }
            let ksign = M == 2 ? -sign : sign
            let bound = M == 10 ? (term.atUpper ? lp.ru[i] : lp.rl[i]) : term.bound
            addToConstant(term.gamma, times: bound, sign: ksign)
        }
    }
}

// MARK: The assertions of the two tests, transcribed
var failures: [String] = []
func expect(_ c: Bool, _ s: String, line: Int = #line) { if !c { failures.append("\(line): \(s)") } }

func substituted(_ terms: [Term], structuralColumns n: Int) -> Sub {
    var cut = Sub(structuralColumns: n); cut.substituteStructurals(of: terms); return cut
}
func substituted(_ terms: [Term], lp: LP) -> Sub {
    var cut = Sub(structuralColumns: lp.n)
    cut.substituteStructurals(of: terms); cut.substituteLogicals(of: terms, lp: lp); return cut
}
func rowsOnly(_ rows: [[Double]]) -> LP { LP(rows: rows) }

func structuralTest() {
    let plain = substituted([(1, 2, false, 1), (2, 3, true, 4)], structuralColumns: 4)
    expect(plain.coefficient == [0, 2, -3, 0] && plain.coefficientError == [0, 0, 0, 0], "s.plain1")
    expect(plain.constant == -10 && plain.constantError == 0 && 1 + plain.constant == -9, "s.plain2")
    expect(0.1 == 3_602_879_701_896_397 * 0x1p-55 && 0.1 * 3 == 0x1.3333333333334p-2, "s.tenthlit")
    let tenth = substituted([(0, 0.1, false, 3)], structuralColumns: 1)
    expect(tenth.coefficient == [0.1] && tenth.coefficientError == [0], "s.tenth1")
    expect(tenth.constant == 0x1.3333333333334p-2 && tenth.constantError == 0x1p-55, "s.tenth2")
    let atUpper = substituted([(0, 0.1, true, 3)], structuralColumns: 1)
    expect(atUpper.coefficient == [-0.1] && atUpper.coefficientError == [0], "s.up1")
    expect(atUpper.constant == -0x1.3333333333334p-2 && atUpper.constantError == 0x1p-55, "s.up2")
    let withLogical = substituted([(1, 2, false, 1), (2, 3, true, 4), (4, 7, true, 0.1), (5, 0.1, false, 3)], structuralColumns: 4)
    expect(withLogical.coefficient == plain.coefficient && withLogical.coefficientError == plain.coefficientError, "s.wl1")
    expect(withLogical.constant == plain.constant && withLogical.constantError == plain.constantError, "s.wl2")
    let twice = substituted([(0, 1, false, 1), (0, 0x1p-53, false, 1)], structuralColumns: 1)
    expect(twice.coefficient == [1] && twice.coefficientError == [0x1p-53], "s.twice1")
    expect(twice.constant == 1 && twice.constantError == 0x1p-53, "s.twice2")
    let cancelled = substituted([(0, 0.1, false, 3), (1, 0.1, true, 3)], structuralColumns: 2)
    expect(cancelled.coefficient == [0.1, -0.1] && cancelled.constant == 0 && cancelled.constantError == 0x1p-54, "s.cancel")
    let tiny = Double.leastNonzeroMagnitude
    let underflowed = substituted([(0, 0x1p-600, false, 0x1p-600)], structuralColumns: 1)
    expect(underflowed.coefficient == [0x1p-600] && underflowed.constant == 0 && underflowed.constantError == tiny, "s.under")
    let inf = Double.infinity
    let infinite = substituted([(0, inf, false, 3), (1, 2, false, 1)], structuralColumns: 2)
    expect(infinite.coefficient == [inf, 2] && !infinite.coefficientError[0].isFinite && infinite.coefficientError[1] == 0, "s.inf1")
    expect(infinite.constant == inf && !infinite.constantError.isFinite, "s.inf2")
    let unbounded = substituted([(0, 2, false, -inf)], structuralColumns: 1)
    expect(unbounded.coefficient == [2] && unbounded.coefficientError == [0], "s.unb1")
    expect(unbounded.constant == -inf && !unbounded.constantError.isFinite, "s.unb2")
}

func logicalTest() {
    let sum = rowsOnly([[1, 1]])
    let plain = substituted([(2, 2, true, 4)], lp: sum)
    expect(plain.coefficient == [-2, -2] && plain.coefficientError == [0, 0], "l.plain1")
    expect(plain.constant == -8 && plain.constantError == 0 && 1 + plain.constant == -7, "l.plain2")
    let atLower = substituted([(2, 2, false, 1)], lp: sum)
    expect(atLower.coefficient == [2, 2] && atLower.coefficientError == [0, 0], "l.lower1")
    expect(atLower.constant == 2 && atLower.constantError == 0, "l.lower2")
    let three = rowsOnly([[3, 1]])
    let tenth = substituted([(2, 0.1, true, 4)], lp: three)
    expect(tenth.coefficient == [-0x1.3333333333334p-2, -0.1] && tenth.coefficientError == [0x1p-55, 0], "l.tenth1")
    expect(tenth.constant == -0.4 && tenth.constantError == 0, "l.tenth2")
    let otherBound = substituted([(2, 0.1, true, 3)], lp: three)
    expect(otherBound.coefficient == tenth.coefficient && otherBound.coefficientError == tenth.coefficientError, "l.ob1")
    expect(otherBound.constant == -0x1.3333333333334p-2 && otherBound.constantError == 0x1p-55, "l.ob2")
    var alone = Sub(structuralColumns: 2)
    alone.substituteLogicals(of: [(0, 5, false, 1), (2, 0.1, true, 4)], lp: three)
    expect(alone.coefficient == tenth.coefficient && alone.constant == tenth.constant, "l.alone")
    let two = rowsOnly([[2, 1]])
    let both = substituted([(0, 0.5, false, 1), (2, 0.75, true, 8)], lp: two)
    expect(both.coefficient == [-1, -0.75] && both.coefficientError == [0, 0], "l.both1")
    expect(both.constant == -5.5 && both.constantError == 0, "l.both2")
    for (x, y) in [(3.0, 2.0), (-1.5, 0.25)] {
        let ofTheTerms = 0.5 * (x - 1) + 0.75 * (8 - (2 * x + y))
        expect(both.coefficient[0] * x + both.coefficient[1] * y - both.constant == ofTheTerms, "l.ident")
    }
    expect(T.sumRemainder(4, 0x1.3333333333334p-2, sum: 4 + 0x1.3333333333334p-2) == 0x1p-52, "l.remlit")
    let twice = substituted([(0, 4, false, 0), (2, 0.1, false, 0)], lp: three)
    expect(twice.coefficient == [4 + 0x1.3333333333334p-2, 0.1] && twice.coefficientError == [0x1p-55 + 0x1p-52, 0], "l.twice1")
    expect(twice.constant == 0 && twice.constantError == 0, "l.twice2")
    let cancelled = substituted([(0, 0x1.3333333333334p-2, false, 0), (2, 0.1, true, 0)], lp: three)
    expect(cancelled.coefficient == [0, -0.1] && cancelled.coefficientError == [0x1p-55, 0], "l.cancel")
    let small = rowsOnly([[0x1p-53], [0x1p-53]])
    let terms: [Term] = [(0, 1, false, 0), (1, 1, false, 0), (2, 1, false, 0)]
    let structuralsFirst = substituted(terms, lp: small)
    expect(structuralsFirst.coefficient == [1] && structuralsFirst.coefficientError == [0x1p-52], "l.sfirst")
    var logicalsFirst = Sub(structuralColumns: 1)
    logicalsFirst.substituteLogicals(of: terms, lp: small)
    logicalsFirst.substituteStructurals(of: terms)
    expect(logicalsFirst.coefficient == [1 + 0x1p-52] && logicalsFirst.coefficientError == [0], "l.lfirst")
    let empty = substituted([(2, 2, true, 4)], lp: rowsOnly([[0, 0]]))
    expect(empty.coefficient == [0, 0] && empty.coefficientError == [0, 0] && empty.constant == -8 && empty.constantError == 0, "l.empty")
    let tiny = Double.leastNonzeroMagnitude
    let underflowed = substituted([(1, 0x1p-600, false, 0)], lp: rowsOnly([[0x1p-600]]))
    expect(underflowed.coefficient == [0] && underflowed.coefficientError == [tiny], "l.under")
    let infinite = substituted([(2, .infinity, false, 0)], lp: sum)
    expect(infinite.coefficient == [.infinity, .infinity] && infinite.coefficientError.allSatisfy { !$0.isFinite }, "l.inf")
}

// MARK: Fuzz
struct Rng { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
    mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
    mutating func int(_ k: Int) -> Int { Int(next() % UInt64(k)) } }

func hex(_ d: Double) -> String { String(d.bitPattern, radix: 16) }

func fuzz(cases: Int, seed: UInt64) {
    var r = Rng(s: seed)
    func mant() -> Double {
        switch r.int(6) {
        case 0: return 1
        case 1: return 1 + Double(r.int(8)) * 0x1p-52
        case 2: return 2 - Double(1 + r.int(4)) * 0x1p-52
        case 3: return [0.1, 0.3, 1.5, 1.75, 1.0 / 3][r.int(5)]
        default: return 1 + r.unit()
        }
    }
    func num(_ e: Int) -> Double { scalbn(mant(), e) }
    // a pair (gamma, a) whose product is near 2^-968 or in a given band
    func pairExp() -> (Int, Int) {
        switch r.int(5) {
        case 0: let t = -968 + r.int(5) - 2; let eg = -r.int(60); return (eg, t - eg)   // near 2^-968
        case 1: let t = -1074 + r.int(110) - 20; let eg = -r.int(80); return (eg, t - eg)   // subnormal / underflow
        case 2: return (r.int(10) - 5, r.int(10) - 5)
        case 3: let eg = -1070 + r.int(40); return (eg, -968 - eg + r.int(6) - 3)   // subnormal gamma
        default: return (r.int(120) - 60, r.int(120) - 60)
        }
    }
    for c in 0..<cases {
        let n = 1 + r.int(3)
        let m = 1 + r.int(3)
        var rows: [[(Int, Double)]] = []
        var shared = pairExp()
        for _ in 0..<m {
            var row: [(Int, Double)] = []
            let len = r.int(n + 3)   // may hold duplicates
            for _ in 0..<len {
                let k = r.int(n)
                var v: Double
                switch r.int(8) {
                case 0: v = 0
                case 1: v = -0.0
                case 2: v = num(shared.1)
                default: v = num(pairExp().1)
                }
                if r.int(2) == 0 { v = -v }
                row.append((k, v))
            }
            if r.int(3) == 0 { row.reverse() }   // order of the transpose not sorted
            rows.append(row)
        }
        let lp = LP(n: n, sparseRows: rows)
        var terms: [Term] = []
        let nt = 1 + r.int(r.int(4) == 0 ? 40 : 6)
        for _ in 0..<nt {
            let col = r.int(n + m)
            var g: Double
            switch r.int(7) {
            case 0: g = 0
            case 1: g = num(shared.0)
            case 2:  // gamma making a structural cancel a logical product: fl(g'·a)
                let i = r.int(m)
                if let e = rows[i].first { g = abs(num(shared.0) * e.1) } else { g = num(pairExp().0) }
            default: g = num(pairExp().0)
            }
            var b: Double
            switch r.int(5) {
            case 0: b = 0
            case 1: b = -0.0
            case 2: b = num(pairExp().1)
            default: b = num(r.int(40) - 20)
            }
            if r.int(2) == 0 { b = -b }
            terms.append((Int32(col), g, r.int(2) == 0, b))
        }
        let order = r.int(2)
        var s = Sub(structuralColumns: n)
        if order == 0 { s.substituteStructurals(of: terms); s.substituteLogicals(of: terms, lp: lp) }
        else { s.substituteLogicals(of: terms, lp: lp); s.substituteStructurals(of: terms) }
        var line = "\(c);\(n);"
        line += rows.map { $0.map { "\($0.0):\(hex($0.1))" }.joined(separator: ",") }.joined(separator: "|") + ";"
        line += terms.map { "\($0.column):\(hex($0.gamma)):\($0.atUpper ? 1 : 0):\(hex($0.bound))" }.joined(separator: ",") + ";"
        line += s.coefficient.map(hex).joined(separator: ",") + ";" + s.coefficientError.map(hex).joined(separator: ",") + ";"
        line += hex(s.constant) + ";" + hex(s.constantError)
        print(line)
    }
}

let args = CommandLine.arguments
if args.count > 1 && args[1] == "mutants" {
    for mu in 0...19 {
        M = mu; failures = []
        structuralTest(); let sf = failures.count; let sfl = failures; failures = []
        logicalTest(); let lf = failures.count
        print("M\(mu): structural \(sf) failing, logical \(lf) failing  \(sfl.prefix(3)) \(failures.prefix(4))")
    }
} else if args.count > 1 && args[1] == "fuzz" {
    M = Int(args.count > 4 ? args[4] : "0")!
    fuzz(cases: Int(args[2])!, seed: UInt64(args[3])!)
}

// Targeted: a structural term and a logical term cancelling on one column, products near 2^-968
func cancelFuzz(cases: Int, seed: UInt64) {
    var r = Rng(s: seed)
    for c in 0..<cases {
        let e = -968 + r.int(120) - 100
        let eg = -r.int(60) - (r.int(2) == 0 ? 0 : 40)
        let g = scalbn(1 + r.unit(), eg)
        var a = scalbn(1 + r.unit(), e - eg)
        if r.int(2) == 0 { a = -a }
        let a2 = r.int(3) == 0 ? -a : scalbn(1 + r.unit(), e - eg + r.int(3) - 1)
        let p = g * a
        let up = r.int(2) == 0
        // structural on column 0 with gamma |fl(g·a)| and the sign that cancels
        let sUp = (p > 0) == up ? false : true
        let sgn: Double = up ? -1 : 1
        _ = sgn
        let lp = LP(n: 2, sparseRows: [[(0, a), (1, a2)], [(0, a2), (0, -a)]])
        var terms: [Term] = [(0, abs(p), sUp, scalbn(1 + r.unit(), r.int(20) - 10)), (2, g, up, 1)]
        if r.int(2) == 0 { terms.append((3, g, !up, scalbn(1, r.int(10)))) }
        if r.int(3) == 0 { terms.append((2, g, !up, 0)) }
        let order = r.int(2)
        var s = Sub(structuralColumns: 2)
        if order == 0 { s.substituteStructurals(of: terms); s.substituteLogicals(of: terms, lp: lp) }
        else { s.substituteLogicals(of: terms, lp: lp); s.substituteStructurals(of: terms) }
        let rows: [[(Int, Double)]] = [[(0, a), (1, a2)], [(0, a2), (0, -a)]]
        var line = "\(c);2;"
        line += rows.map { $0.map { "\($0.0):\(hex($0.1))" }.joined(separator: ",") }.joined(separator: "|") + ";"
        line += terms.map { "\($0.column):\(hex($0.gamma)):\($0.atUpper ? 1 : 0):\(hex($0.bound))" }.joined(separator: ",") + ";"
        line += s.coefficient.map(hex).joined(separator: ",") + ";" + s.coefficientError.map(hex).joined(separator: ",") + ";"
        line += hex(s.constant) + ";" + hex(s.constantError)
        print(line)
    }
}
if args.count > 1 && args[1] == "cancel" { M = Int(args.count > 4 ? args[4] : "0")!; cancelFuzz(cases: Int(args[2])!, seed: UInt64(args[3])!) }
if args.count > 1 && args[1] == "kill" {
    func show(_ label: String, _ terms: [Term], _ lp: LP) {
        for mu in [0, 9, 12, 14, 15, 16, 17, 19] {
            M = mu
            let s = substituted(terms, lp: lp)
            print(label, "M\(mu)", s.coefficient.map { $0.description }, s.coefficientError.map { String(format: "%a", $0) }, String(format: "%a %a", s.constant, s.constantError))
        }
    }
    // negative addition remainder: 1 + 1.5·2^-52 rounds up
    show("negrem", [(0, 1, false, 0), (1, 1, false, 0)], LP(rows: [[0x1.8p-52]]))
    // a gap in the row, two different rows
    show("gap", [(3, 2, false, 1), (2, 0.5, true, 0)], LP(rows: [[1, 0, 1], [0, 3, 5]]))
    // error accumulation that rounds: 0.1·3 then a product with a far smaller remainder
    show("accum", [(0, 4, false, 0), (1, 0.1, false, 0), (2, 0.1, false, 0)], LP(rows: [[3], [0x1.8p-70]]))
}
if args.count > 1 && args[1] == "kill2" {
    let gapLP = LP(rows: [[1, 0, 1], [0, 3, 5]])
    for mu in [0, 9, 16, 17, 19] { M = mu; let s = substituted([(4, 2, false, 1), (3, 0.5, true, 0)], lp: gapLP); print("gap M\(mu)", s.coefficient, s.constant) }
    let simple: [Double] = [0.1, 0.3, 0.7, 3, 5, 7, 1.0/3, 0.2]
    var found = 0
    outer: for g1 in simple { for a1 in simple { for g2 in simple { for a2 in simple {
        let lp = LP(rows: [[a1], [a2]])
        let terms: [Term] = [(1, g1, false, 0), (2, g2, false, 0)]
        M = 0; let s0 = substituted(terms, lp: lp)
        for mu in [12, 15] { M = mu; let s = substituted(terms, lp: lp)
            if s.coefficientError != s0.coefficientError { print("M\(mu) killed by g1=\(g1) a1=\(a1) g2=\(g2) a2=\(a2):", String(format: "%a vs %a", s0.coefficientError[0], s.coefficientError[0]), "coef", String(format: "%a", s0.coefficient[0])); found += 1 } }
        if found > 3 { break outer }
    } } } }
}
