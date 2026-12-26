# MPR-03.1, the code: applied on top of step1_stub.py.
import runpy, pathlib
HERE = pathlib.Path(__file__).parent
STUB = runpy.run_path(str(HERE / 'step1_stub.py'))['STUB']

M = 'Sources/ZTronLPCore/Model/'
W = M + 'PresolveWorkspace.swift'
R = M + 'RowActivity.swift'

CODE = '''    // MARK: - The column overlay (§7.8, MPR-03.1)

    /// The columns whose entries a rule has changed, each with the entries it has now as
    /// (row, value) pairs: the overlay of specification v0.2 §7.8, consulted before the
    /// compiled column. A column that is not a key has the entries of `lp.a`.
    ///
    /// The order of a column's entries is the compiled column's (ascending rows, as
    /// `SparseCSC` stores them); a new entry stands before the first entry of a higher row,
    /// so a column that was ascending stays so. Never walked: every read is a lookup by
    /// column (`entries(ofColumn:)`), so a dictionary's order reaches no result. Written by
    /// `setEntry(row:column:to:)` and `overlay(column:)` alone, which `private(set)`
    /// enforces. Empty unless a rule that changes coefficients fired: every run of a linear
    /// program in mode `.full` under the default rules.
    private(set) var columnOverlay: [Int: [(row: Int32, value: Double)]] = [:]

    /// The stored entries of one column of the working matrix, in order: a sequence of
    /// (row, value). It holds what it reads (the compiled arrays, which are shared and not
    /// copied, or the overlay's list), so a loop over it may change the workspace: it goes
    /// on reading the column as it was when `entries(ofColumn:)` was called.
    struct ColumnEntries: Sequence {
        fileprivate let rowIndex: [Int32]
        fileprivate let values: [Double]
        fileprivate let range: Range<Int>
        fileprivate let overlaid: [(row: Int32, value: Double)]?

        /// The number of stored entries, zeros included. O(1).
        var count: Int { overlaid?.count ?? range.count }

        struct Iterator: IteratorProtocol {
            fileprivate let entries: ColumnEntries
            fileprivate var position: Int

            mutating func next() -> (row: Int32, value: Double)? {
                if let overlaid = entries.overlaid {
                    guard position < overlaid.count else { return nil }
                    defer { position += 1 }
                    return overlaid[position]
                }
                guard position < entries.range.upperBound else { return nil }
                defer { position += 1 }
                return (entries.rowIndex[position], entries.values[position])
            }
        }

        func makeIterator() -> Iterator {
            Iterator(entries: self, position: overlaid == nil ? range.lowerBound : 0)
        }
    }

    /// The entries of column `column` as the workspace has them now: the overlay's where
    /// the column is in the overlay, the compiled column's otherwise. Rows that have left
    /// are among them (a reader skips them, as it did on `lp.a`), and stored zeros.
    ///
    /// **Every reader of a column reads it here** (the rules, `assemble()`, and the
    /// activity through `setBounds` and `deactivate`), so that a rule which changes a
    /// coefficient is seen by all of them. What the indirection costs while the overlay is
    /// empty: one test of the dictionary's count per column read and one branch per entry;
    /// no allocation, no hashing.
    func entries(ofColumn column: Int) -> ColumnEntries {
        let a = lp.a
        return ColumnEntries(
            rowIndex: a.rowIndex, values: a.values, range: a.range(ofColumn: column),
            overlaid: columnOverlay.isEmpty ? nil : columnOverlay[column])
    }

    /// Puts column `column` into the overlay with the entries it has now. Nothing changes
    /// for any reader: the same entries in the same order, read from the overlay. Nothing
    /// happens for a column that is in it. O(column length).
    mutating func overlay(column: Int) {
        if columnOverlay[column] == nil { columnOverlay[column] = Array(entries(ofColumn: column)) }
    }

    /// **The one place where an entry of the working matrix changes**: the entry of column
    /// `column` in row `row` becomes `value`, or leaves the matrix (`nil`). An entry the
    /// column does not have is new; a value of 0 is a stored zero, an entry like any other.
    /// The column is in the overlay afterwards, unless nothing changed: an entry set to the
    /// bits it has, or an entry dropped that was not there.
    ///
    /// What is told, so that no cache is stale:
    ///
    /// - `activity`: where the column is active, the contribution of the old coefficient
    ///   over the column's working bounds leaves the row and that of the new one enters
    ///   (`RowActivity.replaceCoefficient`); from then on `setBounds` and `deactivate` move
    ///   the column through its overlaid entries;
    /// - `rowCount`, `columnCount`: a new entry adds one to the row's count where the
    ///   column is active and to the column's where the row is active, a dropped entry
    ///   takes them off; a changed value changes no count.
    ///
    /// Nothing else in the workspace is computed from coefficients and kept: the hashing
    /// rules hash again in each of their passes, P1 to P4, M1 and M3 read the activity and
    /// walk the matrix when they run. Row bounds, costs and steps are the caller's, and so
    /// are `changed` and the counting of a firing.
    ///
    /// Where the column stores a row twice, the first of the two entries is the one
    /// meant. O(column length), and one copy of the column.
    mutating func setEntry(row: Int, column: Int, to value: Double?) {
        var entries = columnOverlay[column] ?? Array(self.entries(ofColumn: column))
        let target = Int32(row)
        let position = entries.firstIndex { $0.row == target }
        let old = position.map { entries[$0].value }
        if let position {
            if let value {
                if value.bitPattern == entries[position].value.bitPattern { return }
                entries[position].value = value
            } else {
                entries.remove(at: position)
            }
        } else {
            guard let value else { return }
            entries.insert((target, value), at: entries.firstIndex { $0.row > target } ?? entries.endIndex)
        }
        columnOverlay[column] = entries
        if (old == nil) != (value == nil) {
            let change = value == nil ? -1 : 1
            if columnActive[column] { rowCount[row] += change }
            if rowActive[row] { columnCount[column] += change }
        }
        if columnActive[column] {
            activity.replaceCoefficient(
                row: row, from: old ?? 0, to: value ?? 0, lower: xl[column], upper: xu[column])
        }
    }

    /// Tells `activity` that column `column` moves from the bounds the workspace holds to
    /// `bounds`: through the compiled column, or, for a column of the overlay, through the
    /// entries it has now. The two do the same operations on the same entries in the same
    /// order (`RowActivity.update(entries:from:to:)`).
    private mutating func moveInActivity(column: Int, to bounds: (lower: Double, upper: Double)) {
        if !columnOverlay.isEmpty, let overlaid = columnOverlay[column] {
            activity.update(entries: overlaid, from: (xl[column], xu[column]), to: bounds)
        } else {
            activity.update(column: column, from: (xl[column], xu[column]), to: bounds)
        }
    }

    // MARK: - Column bounds and row activities (rule P1)
'''

ROW_ACTIVITY = '''    /// `update(column:from:to:)` for a column whose entries are not the matrix's: the
    /// presolve's overlay (specification v0.2 §7.8, MPR-03.1) hands the entries the column
    /// has now. The same operations in the same order as `update(column:from:to:)` performs
    /// for a column of the matrix with these entries, so for a column's own entries the
    /// value comes out the same, bit for bit. (That loop is repeated here and not shared, so
    /// that the one every solve runs is untouched.)
    ///
    /// - Precondition: as for `update(column:from:to:)`, and every contribution of these
    ///   entries over `old` is in this value: those of the matrix's column, moved by
    ///   `replaceCoefficient(row:from:to:lower:upper:)` wherever an entry differs.
    mutating func update(
        entries: [(row: Int32, value: Double)], from old: (lower: Double, upper: Double),
        to new: (lower: Double, upper: Double)
    ) {
        let lowerChanged = old.lower != new.lower
        let upperChanged = old.upper != new.upper
        if !lowerChanged && !upperChanged { return }
        for entry in entries {
            let a = entry.value
            if a == 0 { continue }
            let i = Int(entry.row)
            let minimumChanged = a > 0 ? lowerChanged : upperChanged
            let maximumChanged = a > 0 ? upperChanged : lowerChanged
            if minimumChanged {
                Self.replace(
                    a, a > 0 ? old.lower : old.upper, by: a > 0 ? new.lower : new.upper,
                    high: &minFinite[i], low: &minFiniteLow[i], allowance: &minFiniteError[i],
                    counted: &minInfinite[i])
            }
            if maximumChanged {
                Self.replace(
                    a, a > 0 ? old.upper : old.lower, by: a > 0 ? new.upper : new.lower,
                    high: &maxFinite[i], low: &maxFiniteLow[i], allowance: &maxFiniteError[i],
                    counted: &maxInfinite[i])
            }
        }
    }

    /// One entry of row `row` changes its coefficient from `old` to `new` (0: no entry) in
    /// a column whose bounds are `lower`, `upper`: the contribution of `old` leaves both
    /// sides of the row and that of `new` enters, as `init` puts a contribution in. From
    /// here on the sums are those of the caller's matrix (the presolve's overlay), not of
    /// `matrix`, which `init`, `update(column:from:to:)` and `==` go on reading: the caller
    /// moves such a column through `update(entries:from:to:)`.
    ///
    /// - Precondition: `old` is the coefficient whose contribution over these bounds this
    ///   value holds for the entry (0 where it holds none), as for `update`.
    mutating func replaceCoefficient(row i: Int, from old: Double, to new: Double, lower: Double, upper: Double) {
        if old != 0 {
            let atMinimum = old > 0 ? lower : upper
            let atMaximum = old > 0 ? upper : lower
            if Self.isSummed(old, atMinimum) {
                Self.add(
                    old, atMinimum, negated: true, high: &minFinite[i], low: &minFiniteLow[i],
                    allowance: &minFiniteError[i])
            } else {
                precondition(minInfinite[i] > 0, "RowActivity.replaceCoefficient: a counted contribution the row does not hold")
                minInfinite[i] -= 1
            }
            if Self.isSummed(old, atMaximum) {
                Self.add(
                    old, atMaximum, negated: true, high: &maxFinite[i], low: &maxFiniteLow[i],
                    allowance: &maxFiniteError[i])
            } else {
                precondition(maxInfinite[i] > 0, "RowActivity.replaceCoefficient: a counted contribution the row does not hold")
                maxInfinite[i] -= 1
            }
        }
        if new != 0 {
            let atMinimum = new > 0 ? lower : upper
            let atMaximum = new > 0 ? upper : lower
            if Self.isSummed(new, atMinimum) {
                Self.add(
                    new, atMinimum, negated: false, high: &minFinite[i], low: &minFiniteLow[i],
                    allowance: &minFiniteError[i])
            } else {
                minInfinite[i] += 1
            }
            if Self.isSummed(new, atMaximum) {
                Self.add(
                    new, atMaximum, negated: false, high: &maxFinite[i], low: &maxFiniteLow[i],
                    allowance: &maxFiniteError[i])
            } else {
                maxInfinite[i] += 1
            }
        }
    }

'''

MIN_ACTIVITY = '''    /// The smallest value row `row` can take over the bounds: `-∞` when a contribution to the
    /// minimum is counted, the finite part otherwise.
    public func minActivity(_ row: Int) -> Double {
'''

WORKING_MATRIX = '''    // MARK: - Assembling the reduced problem

    /// The working matrix over the columns `columns`, in that order, and the rows that
    /// `newRow` numbers (−1: the row is not written): for each column its entries as
    /// `entries(ofColumn:)` gives them, the compiled column's or the overlay's, in their
    /// order. With an empty overlay these are the entries of the original matrix, filtered.
    private func workingMatrix(columns: [Int32], newRow: [Int32], rows: Int) -> SparseCSC {
        var colStart = [Int](repeating: 0, count: columns.count + 1)
        var rowIndex: [Int32] = []
        var values: [Double] = []
        rowIndex.reserveCapacity(lp.a.nnz)
        values.reserveCapacity(lp.a.nnz)
        for (k, origin) in columns.enumerated() {
            for entry in entries(ofColumn: Int(origin)) {
                let i = newRow[Int(entry.row)]
                guard i >= 0 else { continue }
                rowIndex.append(i)
                values.append(entry.value)
            }
            colStart[k + 1] = values.count
        }
        return SparseCSC(
            rows: Int32(rows), cols: Int32(columns.count), colStart: colStart, rowIndex: rowIndex, values: values)
    }
'''

EDITS = [
    # --- PresolveWorkspace.swift
    ('replace', W,
     '''// everything a postsolve has to undo. The matrix itself is never changed: every rule removes
// rows and columns or changes bounds, row bounds and costs, and none changes a coefficient,
// so the reduced problem is assembled by filtering the entries of the original one.
''',
     '''// everything a postsolve has to undo. The compiled matrix itself is never changed. A rule
// that changes a coefficient (doubleton equations, §7.8) writes the column into an overlay
// (`columnOverlay`, MPR-03.1), which every reader of a column consults before the compiled
// column (`entries(ofColumn:)`). While the overlay is empty, which is every run without such
// a rule, the reduced problem is assembled by filtering the entries of the original matrix.
'''),
    ('replace', W, STUB, CODE),
    ('replace', W,
     '''        precondition(columnActive[column], "setBounds: a removed column has no bounds to change")
        activity.update(column: column, from: (xl[column], xu[column]), to: (lower, upper))
''',
     '''        precondition(columnActive[column], "setBounds: a removed column has no bounds to change")
        moveInActivity(column: column, to: (lower, upper))
'''),
    ('replace', W,
     '''        precondition(columnActive[column], "deactivate: the column was removed before")
        activity.update(column: column, from: (xl[column], xu[column]), to: (0, 0))
''',
     '''        precondition(columnActive[column], "deactivate: the column was removed before")
        moveInActivity(column: column, to: (0, 0))
'''),
    ('replace', W,
     '''        let n = lp.n
        let a = lp.a
        for j in 0..<n where columnActive[j] {
            let before = (xl[j], xu[j])
''',
     '''        let n = lp.n
        for j in 0..<n where columnActive[j] {
            let before = (xl[j], xu[j])
'''),
    ('replace', W,
     '''            for p in a.colStart[j]..<a.colStart[j + 1] where rowActive[Int(a.rowIndex[p])] {
                substitute(row: Int(a.rowIndex[p]), coefficient: a.values[p], value: value)
            }
            c0 += c[j] * value
''',
     '''            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: entry.value, value: value)
            }
            c0 += c[j] * value
'''),
    ('replace', W, '    // MARK: - Assembling the reduced problem\n', WORKING_MATRIX),
    ('replace', W,
     '''    /// The presolve this workspace has arrived at: the reduced problem, built by filtering the
    /// entries of the original matrix, with `columnOrigin` and `rowOrigin`, the steps and the
''',
     '''    /// The presolve this workspace has arrived at: the reduced problem, built by filtering the
    /// working entries (those of the original matrix; for a column of the overlay, the
    /// overlay's: `workingMatrix`), with `columnOrigin` and `rowOrigin`, the steps and the
'''),
    ('replace', W,
     '''        if !removing {
            let reduced = CompiledLP(
                a: a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: lp.integerColumns, names: lp.names, scaling: lp.scaling, transpose: aT)
''',
     '''        if !removing {
            // Every row and column stays: the matrix is the problem's own, with its
            // transpose, unless a column is in the overlay; then it is written from the
            // working entries, every row and every column of it.
            let overlaid = !columnOverlay.isEmpty
            let matrix = overlaid
                ? workingMatrix(columns: (0..<n).map { Int32($0) }, newRow: (0..<m).map { Int32($0) }, rows: m) : a
            let reduced = CompiledLP(
                a: matrix, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: lp.integerColumns, names: lp.names, scaling: lp.scaling,
                transpose: overlaid ? nil : aT)
'''),
    ('replace', W,
     '''        var colStart = [Int](repeating: 0, count: reducedN + 1)
        var rowIndex: [Int32] = []
        var values: [Double] = []
        rowIndex.reserveCapacity(a.nnz)
        values.reserveCapacity(a.nnz)
        for (k, origin) in columnOrigin.enumerated() {
            let j = Int(origin)
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                guard rowActive[i] else { continue }
                rowIndex.append(newRow[i])
                values.append(a.values[p])
            }
            colStart[k + 1] = values.count
        }
        let reducedA = SparseCSC(
            rows: Int32(reducedM), cols: Int32(reducedN), colStart: colStart, rowIndex: rowIndex,
            values: values)
''',
     '''        let reducedA = workingMatrix(columns: columnOrigin, newRow: newRow, rows: reducedM)
'''),
    # --- RowActivity.swift
    ('replace', R, MIN_ACTIVITY, ROW_ACTIVITY + MIN_ACTIVITY),
    # --- PresolveRules+Activity.swift
    ('replace', M + 'PresolveRules+Activity.swift',
     '''        let a = lp.a
        for p in a.range(ofColumn: column) where Int(a.rowIndex[p]) == row {
            return impliedBounds(column: column, row: row, coefficient: a.values[p])
        }
''',
     '''        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return impliedBounds(column: column, row: row, coefficient: entry.value)
        }
'''),
    ('replace', M + 'PresolveRules+Activity.swift',
     '''        let a = lp.a
        for p in a.range(ofColumn: column) where Int(a.rowIndex[p]) == row {
            return isImpliedFree(column: column, row: row, coefficient: a.values[p])
        }
''',
     '''        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return isImpliedFree(column: column, row: row, coefficient: entry.value)
        }
'''),
    # --- PresolveRules+MILP.swift
    ('replace', M + 'PresolveRules+MILP.swift',
     '''        let a = lp.a
        for p in a.range(ofColumn: column) where Int(a.rowIndex[p]) == row {
            return tighten(row: row, column: column, coefficient: a.values[p])
        }
''',
     '''        for entry in entries(ofColumn: column) where Int(entry.row) == row {
            return tighten(row: row, column: column, coefficient: entry.value)
        }
'''),
    # --- PresolveRules+DominatedColumns.swift
    ('replace', M + 'PresolveRules+DominatedColumns.swift',
     '''        let a = lp.a
        var count = 0
        for p in a.range(ofColumn: j) {
            let i = Int(a.rowIndex[p])
            guard rowActive[i] else { continue }
            let coefficient = a.values[p]
''',
     '''        var count = 0
        for entry in entries(ofColumn: j) {
            let i = Int(entry.row)
            guard rowActive[i] else { continue }
            let coefficient = entry.value
'''),
    ('replace', M + 'PresolveRules+DominatedColumns.swift',
     '''        guard rules.contains(.dominatedColumns) else { return nil }
        let a = lp.a
        for j in 0..<lp.n where columnActive[j] {
''',
     '''        guard rules.contains(.dominatedColumns) else { return nil }
        for j in 0..<lp.n where columnActive[j] {
'''),
    ('replace', M + 'PresolveRules+DominatedColumns.swift',
     '''            for p in a.range(ofColumn: j) where rowActive[Int(a.rowIndex[p])] {
                substitute(row: Int(a.rowIndex[p]), coefficient: a.values[p], value: value)
            }
''',
     '''            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: entry.value, value: value)
            }
'''),
    # --- PresolveRules+DuplicateColumns.swift
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '// The column is read through `lp.a`; the entries are taken in ascending row order and\n',
     '// The column is read through `entries(ofColumn:)`; the entries are taken in ascending row order and\n'),
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '''        let a = lp.a
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(a.count(inColumn: column))
        for p in a.range(ofColumn: column) {
            let row = a.rowIndex[p]
            let value = a.values[p]
            guard rowActive[Int(row)], value != 0 else { continue }
''',
     '''        let stored = self.entries(ofColumn: column)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        for entry in stored {
            let row = entry.row
            let value = entry.value
            guard rowActive[Int(row)], value != 0 else { continue }
'''),
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '''        let a = lp.a
        var entries: [(row: Int32, value: Double)] = []
        entries.reserveCapacity(a.count(inColumn: column))
        var ascending = true
        for p in a.range(ofColumn: column) {
            let row = a.rowIndex[p]
            let value = a.values[p]
            guard rowActive[Int(row)], value != 0 else { continue }
''',
     '''        let stored = self.entries(ofColumn: column)
        var entries: [(row: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        var ascending = true
        for entry in stored {
            let row = entry.row
            let value = entry.value
            guard rowActive[Int(row)], value != 0 else { continue }
'''),
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '''        guard removing, rules.contains(.duplicateColumns) else { return nil }
        let a = lp.a
        for pair in duplicateColumnPairs() {
''',
     '''        guard removing, rules.contains(.duplicateColumns) else { return nil }
        for pair in duplicateColumnPairs() {
'''),
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '''            for p in a.range(ofColumn: fixed) where rowActive[Int(a.rowIndex[p])] {
                substitute(row: Int(a.rowIndex[p]), coefficient: a.values[p], value: value)
            }
''',
     '''            for entry in entries(ofColumn: fixed) where rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: entry.value, value: value)
            }
'''),
    ('replace', M + 'PresolveRules+DuplicateColumns.swift',
     '''        let a = lp.a
        for p in a.range(ofColumn: k) where rowActive[Int(a.rowIndex[p])] { rowCount[Int(a.rowIndex[p])] -= 1 }
''',
     '''        for entry in entries(ofColumn: k) where rowActive[Int(entry.row)] { rowCount[Int(entry.row)] -= 1 }
'''),
    # --- PresolveRules+ForcingRows.swift
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''        guard rules.contains(.forcingRows) else { return }
        let a = lp.a
        let aT = lp.aT
''',
     '''        guard rules.contains(.forcingRows) else { return }
        let aT = lp.aT
'''),
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''                for p in a.range(ofColumn: j) where rowActive[Int(a.rowIndex[p])] {
                    substitute(row: Int(a.rowIndex[p]), coefficient: a.values[p], value: column.value)
                }
''',
     '''                for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                    substitute(row: Int(entry.row), coefficient: entry.value, value: column.value)
                }
'''),
    # --- PresolveRules+FreeColumnSingletons.swift
    ('replace', M + 'PresolveRules+FreeColumnSingletons.swift',
     '''        let free = xl[j] == -.infinity && xu[j] == .infinity
        let a = lp.a
        var row = -1
        var coefficient = 0.0
        for p in a.range(ofColumn: j) {
            let i = Int(a.rowIndex[p])
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(a.values[p] == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = a.values[p]
        }
''',
     '''        let free = xl[j] == -.infinity && xu[j] == .infinity
        var row = -1
        var coefficient = 0.0
        for entry in entries(ofColumn: j) {
            let i = Int(entry.row)
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(entry.value == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = entry.value
        }
'''),
    ('replace', M + 'PresolveRules+FreeColumnSingletons.swift',
     '''        guard removing, rules.contains(.freeColumnSingletons) else { return }
        let a = lp.a
        let aT = lp.aT
''',
     '''        guard removing, rules.contains(.freeColumnSingletons) else { return }
        let aT = lp.aT
'''),
    ('replace', M + 'PresolveRules+FreeColumnSingletons.swift',
     '''            for p in a.range(ofColumn: j) where Int(a.rowIndex[p]) != row && rowActive[Int(a.rowIndex[p])] {
                substitute(row: Int(a.rowIndex[p]), coefficient: 0, value: 0)
            }
''',
     '''            for entry in entries(ofColumn: j) where Int(entry.row) != row && rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: 0, value: 0)
            }
'''),
    # --- PresolveRules+SlackColumns.swift
    ('replace', M + 'PresolveRules+SlackColumns.swift',
     '''        guard columnActive[j], allows(.slackColumns, column: j), c[j] == 0 else { return nil }
        let a = lp.a
        var row = -1
        var coefficient = 0.0
        for p in a.range(ofColumn: j) {
            let i = Int(a.rowIndex[p])
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(a.values[p] == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = a.values[p]
        }
''',
     '''        guard columnActive[j], allows(.slackColumns, column: j), c[j] == 0 else { return nil }
        var row = -1
        var coefficient = 0.0
        for entry in entries(ofColumn: j) {
            let i = Int(entry.row)
            // `!(v == 0)`: a NaN is an entry.
            guard rowActive[i], !(entry.value == 0) else { continue }
            if row >= 0 { return nil }
            row = i
            coefficient = entry.value
        }
'''),
    ('replace', M + 'PresolveRules+SlackColumns.swift',
     '''        guard removing, rules.contains(.slackColumns) else { return nil }
        let a = lp.a
        for j in 0..<lp.n where columnActive[j] {
''',
     '''        guard removing, rules.contains(.slackColumns) else { return nil }
        for j in 0..<lp.n where columnActive[j] {
'''),
    ('replace', M + 'PresolveRules+SlackColumns.swift',
     '''            for p in a.range(ofColumn: j) where rowActive[Int(a.rowIndex[p])] {
                if a.values[p] == 0 {
                    // A stored zero: the row loses the entry from its count and nothing else.
                    substitute(row: Int(a.rowIndex[p]), coefficient: 0, value: 0)
                } else {
''',
     '''            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                if entry.value == 0 {
                    // A stored zero: the row loses the entry from its count and nothing else.
                    substitute(row: Int(entry.row), coefficient: 0, value: 0)
                } else {
'''),
    # --- PresolveRules+Probing.swift
    ('replace', M + 'PresolveRules+Probing.swift',
     '''        let a = lp.a
        var columns: [(length: Int, column: Int32)] = []
        for j in 0..<lp.n where columnActive[j] && isInteger[j] && xl[j] == 0 && xu[j] == 1 {
            var length = 0
            for p in a.colStart[j]..<a.colStart[j + 1] where rowActive[Int(a.rowIndex[p])] { length += 1 }
''',
     '''        var columns: [(length: Int, column: Int32)] = []
        for j in 0..<lp.n where columnActive[j] && isInteger[j] && xl[j] == 0 && xu[j] == 1 {
            var length = 0
            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] { length += 1 }
'''),
]
