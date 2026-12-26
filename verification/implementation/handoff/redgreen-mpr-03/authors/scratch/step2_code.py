# MPR-03.2, the code: applied on top of step2_stub.py.
import runpy, pathlib
HERE = pathlib.Path(__file__).parent
_stub = runpy.run_path(str(HERE / 'step2_stub.py'))
STUB = _stub['STUB']
ROW_ENTRIES = _stub['ROW_ENTRIES']

M = 'Sources/ZTronLPCore/Model/'
W = M + 'PresolveWorkspace.swift'

CODE = '''    // MARK: - The row view over the overlay (§7.8, MPR-03.2)

    /// Per row, the columns that have an entry in the row now and none in the compiled
    /// row: the fill, in ascending order. A row without fill is not a key. `entries(ofRow:)`
    /// finds every other entry of the working row by walking the compiled row; these it
    /// cannot find there, so they are listed.
    ///
    /// Kept by `setEntry(row:column:to:)` alone, in the same call that writes the overlay
    /// (`private(set)` enforces it), so the two views cannot disagree: an entry that is new
    /// in a column whose compiled form has none in the row is listed; when it is dropped
    /// again it leaves the list; an entry of the compiled row that was dropped and comes
    /// back is not fill, it returns at the place it had. Never walked as a dictionary: a
    /// read is a lookup by row.
    private(set) var rowFill: [Int: [Int32]] = [:]

    /// The rows in which `setEntry(row:column:to:)` has changed, dropped or added an entry.
    /// A row that is not here reads as compiled, at the cost of reading `lp.aT` and one
    /// test of this set; only a row that is here is looked up in the overlay. Only asked
    /// whether it holds a row, never walked. (`overlay(column:)` changes no entry and puts
    /// no row here.)
    private(set) var editedRows: Set<Int> = []

''' + ROW_ENTRIES + '''
    /// The entries of row `row` as the workspace has them now, the second view of the
    /// working matrix: the compiled row (`lp.aT`), with the value the overlay has for an
    /// entry of an overlaid column, without the entries the overlay dropped, and then the
    /// row's fill (`rowFill`). Columns that have left are among them (a reader skips them,
    /// as it did on `lp.aT`), and stored zeros.
    ///
    /// **Every reader of a working row reads it here**, as every reader of a column reads
    /// `entries(ofColumn:)`. Both views read the one overlay, so they describe the same
    /// matrix, entry for entry (`rowAndColumnViewsAgree`).
    ///
    /// The order is fixed by the problem and the edits, not by any dictionary: the compiled
    /// row's order (ascending columns from `compile`), then the fill by ascending column.
    /// **A row with fill is therefore not ascending as a whole**; the readers that need
    /// order sort (`normalized(_:)`, `activeEntries(row:)`), the others do not ask.
    ///
    /// A row the compiled matrix stores twice in one column: the n-th of its entries there
    /// is the n-th the overlaid column has for the row.
    ///
    /// O(row length) and no allocation for a row nobody edited. For an edited row: one
    /// list of the row's length, a lookup of the overlay per entry, and for each entry of
    /// an overlaid column a walk of that column.
    func entries(ofRow row: Int) -> RowEntries {
        let aT = lp.aT
        let range = aT.range(ofColumn: row)
        guard !editedRows.isEmpty, editedRows.contains(row) else {
            return RowEntries(columnIndex: aT.rowIndex, values: aT.values, range: range, edited: nil)
        }
        let fill = rowFill[row] ?? []
        let target = Int32(row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(range.count + fill.count)
        // How many entries of the compiled row have been met in an overlaid column.
        var met: [Int32: Int] = [:]
        for p in range {
            let column = aT.rowIndex[p]
            guard let overlaid = columnOverlay[Int(column)] else {
                entries.append((column, aT.values[p]))
                continue
            }
            let earlier = met[column, default: 0]
            met[column] = earlier + 1
            var seen = 0
            for entry in overlaid where entry.row == target {
                if seen == earlier {
                    entries.append((column, entry.value))
                    break
                }
                seen += 1
            }
        }
        for column in fill {
            guard let overlaid = columnOverlay[Int(column)] else {
                preconditionFailure("rowFill names a column that is not in the overlay")
            }
            for entry in overlaid where entry.row == target {
                entries.append((column, entry.value))
                break
            }
        }
        return RowEntries(columnIndex: aT.rowIndex, values: aT.values, range: range, edited: entries)
    }

    // MARK: - Column bounds and row activities (rule P1)
'''

def row_loop(old, new):
    return old, new

EDITS = [
    # --- PresolveWorkspace.swift
    ('replace', W, STUB, CODE),
    ('replace', W,
     '''        columnOverlay[column] = entries
        if (old == nil) != (value == nil) {
            let change = value == nil ? -1 : 1
''',
     '''        columnOverlay[column] = entries
        editedRows.insert(row)
        if (old == nil) != (value == nil) {
            // An entry came or went. Where the compiled column has none in this row, the
            // row view cannot find it by walking the compiled row: it is fill.
            let a = lp.a
            if !a.range(ofColumn: column).contains(where: { a.rowIndex[$0] == target }) {
                let key = Int32(column)
                var fill = rowFill[row] ?? []
                if value == nil {
                    fill.removeAll { $0 == key }
                } else {
                    fill.insert(key, at: fill.firstIndex { $0 > key } ?? fill.endIndex)
                }
                rowFill[row] = fill.isEmpty ? nil : fill
            }
            let change = value == nil ? -1 : 1
'''),
    ('replace', W,
     '''    /// What is told, so that no cache is stale:
    ///
''',
     '''    /// What is told, so that no cache is stale:
    ///
    /// - the row view: the row is from now on read through the overlay (`editedRows`), and
    ///   an entry that the compiled row does not have is listed as the row's fill, or
    ///   taken off that list (`rowFill`);
'''),
    ('replace', W,
     '''        let m = lp.m
        let aT = lp.aT
        for i in 0..<m where rowActive[i] && rowCount[i] == 1 {
            // Find the one active column of this row.
            var column = -1
            var coefficient = 0.0
            for p in aT.colStart[i]..<aT.colStart[i + 1] where columnActive[Int(aT.rowIndex[p])] {
                column = Int(aT.rowIndex[p])
                coefficient = aT.values[p]
                break
            }
''',
     '''        let m = lp.m
        for i in 0..<m where rowActive[i] && rowCount[i] == 1 {
            // Find the one active column of this row.
            var column = -1
            var coefficient = 0.0
            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                column = Int(entry.column)
                coefficient = entry.value
                break
            }
'''),
    # --- PresolveRules+Activity.swift
    ('replace', M + 'PresolveRules+Activity.swift',
     '''        let aT = lp.aT
        var largest = 0.0
        for p in aT.range(ofColumn: row) where columnActive[Int(aT.rowIndex[p])] {
            largest = Swift.max(largest, Swift.abs(aT.values[p]))
        }
''',
     '''        var largest = 0.0
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            largest = Swift.max(largest, Swift.abs(entry.value))
        }
'''),
    ('replace', M + 'PresolveRules+Activity.swift',
     '''        let aT = lp.aT
        var contributions = 0.0
        for p in aT.range(ofColumn: row) {
            let j = Int(aT.rowIndex[p])
            guard columnActive[j] else { continue }
            let a = aT.values[p]
''',
     '''        var contributions = 0.0
        for entry in entries(ofRow: row) {
            let j = Int(entry.column)
            guard columnActive[j] else { continue }
            let a = entry.value
'''),
    # --- PresolveRules+DuplicateRows.swift
    ('replace', M + 'PresolveRules+DuplicateRows.swift',
     '''        let aT = lp.aT
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(aT.count(inColumn: row))
        for p in aT.range(ofColumn: row) {
            let column = aT.rowIndex[p]
            let value = aT.values[p]
            guard columnActive[Int(column)], value != 0 else { continue }
            entries.append((column, value))
        }
        return Self.normalized(entries)
''',
     '''        let stored = self.entries(ofRow: row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        for entry in stored {
            let column = entry.column
            let value = entry.value
            guard columnActive[Int(column)], value != 0 else { continue }
            entries.append((column, value))
        }
        return Self.normalized(entries)
'''),
    ('replace', M + 'PresolveRules+DuplicateRows.swift',
     '''        let aT = lp.aT
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(aT.count(inColumn: row))
        var ascending = true
        for p in aT.range(ofColumn: row) {
            let column = aT.rowIndex[p]
            let value = aT.values[p]
            guard columnActive[Int(column)], value != 0 else { continue }
''',
     '''        let stored = self.entries(ofRow: row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        var ascending = true
        for entry in stored {
            let column = entry.column
            let value = entry.value
            guard columnActive[Int(column)], value != 0 else { continue }
'''),
    ('replace', M + 'PresolveRules+DuplicateRows.swift',
     '''        guard removing, rules.contains(.duplicateRows) else { return nil }
        let aT = lp.aT
        for pair in duplicateRowPairs() {
''',
     '''        guard removing, rules.contains(.duplicateRows) else { return nil }
        for pair in duplicateRowPairs() {
'''),
    ('replace', M + 'PresolveRules+DuplicateRows.swift',
     '''            for p in aT.range(ofColumn: removed) where columnActive[Int(aT.rowIndex[p])] {
                columnCount[Int(aT.rowIndex[p])] -= 1
            }
''',
     '''            for entry in entries(ofRow: removed) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
'''),
    # --- PresolveRules+ForcingRows.swift
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''        guard rules.contains(.forcingRows) else { return }
        let aT = lp.aT
''',
     '''        guard rules.contains(.forcingRows) else { return }
'''),
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''            for p in aT.range(ofColumn: i) where columnActive[Int(aT.rowIndex[p])] {
                columnCount[Int(aT.rowIndex[p])] -= 1
            }
''',
     '''            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
'''),
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''        let aT = lp.aT
        var forced: [Presolve.ForcedColumn] = []
        forced.reserveCapacity(rowCount[i])
        for p in aT.range(ofColumn: i) {
            let j = Int(aT.rowIndex[p])
            let coefficient = aT.values[p]
''',
     '''        var forced: [Presolve.ForcedColumn] = []
        forced.reserveCapacity(rowCount[i])
        for entry in entries(ofRow: i) {
            let j = Int(entry.column)
            let coefficient = entry.value
'''),
    ('replace', M + 'PresolveRules+ForcingRows.swift',
     '''        let aT = lp.aT
        var contributions = 0.0
        var smallest = Double.infinity
        for p in aT.range(ofColumn: row) {
            let j = Int(aT.rowIndex[p])
            let a = aT.values[p]
''',
     '''        var contributions = 0.0
        var smallest = Double.infinity
        for entry in entries(ofRow: row) {
            let j = Int(entry.column)
            let a = entry.value
'''),
    # --- PresolveRules+FreeColumnSingletons.swift
    ('replace', M + 'PresolveRules+FreeColumnSingletons.swift',
     '''        guard removing, rules.contains(.freeColumnSingletons) else { return }
        let aT = lp.aT
''',
     '''        guard removing, rules.contains(.freeColumnSingletons) else { return }
'''),
    ('replace', M + 'PresolveRules+FreeColumnSingletons.swift',
     '''            var finite = true
            for p in aT.range(ofColumn: row) {
                let k = Int(aT.rowIndex[p])
                guard columnActive[k], k != j else { continue }
                if !Self.costAfterFreeSingleton(c[k], quotient: quotient, entry: aT.values[p]).isFinite {
                    finite = false
                    break
                }
            }
            guard finite else { continue }
            // The other columns of the row: the cost moves, and the row leaves their count.
            for p in aT.range(ofColumn: row) {
                let k = Int(aT.rowIndex[p])
                guard columnActive[k], k != j else { continue }
                // A cost within the rounding of its own update is written as 0 (`zeroCost`).
                c[k] = Self.freeSingletonCost(
                    c[k], quotient: quotient, entry: aT.values[p], exactQuotient: cost == 0, zeroCost: zeroCost)
''',
     '''            var finite = true
            let others = entries(ofRow: row)
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                if !Self.costAfterFreeSingleton(c[k], quotient: quotient, entry: entry.value).isFinite {
                    finite = false
                    break
                }
            }
            guard finite else { continue }
            // The other columns of the row: the cost moves, and the row leaves their count.
            for entry in others {
                let k = Int(entry.column)
                guard columnActive[k], k != j else { continue }
                // A cost within the rounding of its own update is written as 0 (`zeroCost`).
                c[k] = Self.freeSingletonCost(
                    c[k], quotient: quotient, entry: entry.value, exactQuotient: cost == 0, zeroCost: zeroCost)
'''),
    # --- PresolveRules+MILP.swift
    ('replace', M + 'PresolveRules+MILP.swift',
     '''        let aT = lp.aT
        let singletonRowsRun = rules.contains(.singletonRows)
        for i in 0..<lp.m where rowActive[i] {
            if singletonRowsRun && rowCount[i] == 1 { continue }
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
                guard columnActive[j] else { continue }
                let replaced = tighten(row: i, column: j, coefficient: aT.values[p])
''',
     '''        let singletonRowsRun = rules.contains(.singletonRows)
        for i in 0..<lp.m where rowActive[i] {
            if singletonRowsRun && rowCount[i] == 1 { continue }
            for entry in entries(ofRow: i) {
                let j = Int(entry.column)
                guard columnActive[j] else { continue }
                let replaced = tighten(row: i, column: j, coefficient: entry.value)
'''),
    ('replace', M + 'PresolveRules+MILP.swift',
     '''        guard !removing, rules.contains(.forcingRows) else { return }
        let aT = lp.aT
        rows: for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            guard let side = forcingSide(row: i) else { continue }
            // Bounds that cross: the problem has no point, and a fixing would make one.
            for p in aT.range(ofColumn: i) {
                let j = Int(aT.rowIndex[p])
''',
     '''        guard !removing, rules.contains(.forcingRows) else { return }
        rows: for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            guard let side = forcingSide(row: i) else { continue }
            // Bounds that cross: the problem has no point, and a fixing would make one.
            for entry in entries(ofRow: i) {
                let j = Int(entry.column)
'''),
    ('replace', M + 'PresolveRules+MILP.swift',
     '''    /// O(7 × the row's stored entries) at most, no allocation.
''',
     '''    /// O(7 × the row's stored entries) at most, no allocation (one list for a row of the
    /// overlay: `entries(ofRow:)`).
'''),
    ('replace', M + 'PresolveRules+MILP.swift',
     '''        let aT = lp.aT
        var nonzero = false
        for p in aT.range(ofColumn: row) {
            let j = Int(aT.rowIndex[p])
            guard columnActive[j] else { continue }
            guard isInteger[j], aT.values[p].isFinite else { return nil }
            if aT.values[p] != 0 { nonzero = true }
        }
''',
     '''        let stored = entries(ofRow: row)
        var nonzero = false
        for entry in stored {
            let j = Int(entry.column)
            guard columnActive[j] else { continue }
            guard isInteger[j], entry.value.isFinite else { return nil }
            if entry.value != 0 { nonzero = true }
        }
'''),
    ('replace', M + 'PresolveRules+MILP.swift',
     '''            for p in aT.range(ofColumn: row) where columnActive[Int(aT.rowIndex[p])] {
                guard Self.isWhole(aT.values[p], times: scale) else {
''',
     '''            for entry in stored where columnActive[Int(entry.column)] {
                guard Self.isWhole(entry.value, times: scale) else {
'''),
    ('replace', M + 'PresolveRules+MILP.swift',
     '''        let aT = lp.aT
        var divisor: Int64 = 0
        for p in aT.range(ofColumn: row) where columnActive[Int(aT.rowIndex[p])] {
            let scaled = Swift.abs(aT.values[p] * scale)
            guard Self.isWhole(aT.values[p], times: scale), scaled < Self.integerRowsLargestWhole else { return nil }
''',
     '''        var divisor: Int64 = 0
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            let scaled = Swift.abs(entry.value * scale)
            guard Self.isWhole(entry.value, times: scale), scaled < Self.integerRowsLargestWhole else { return nil }
'''),
    # --- PresolveRules+RedundantRows.swift
    ('replace', M + 'PresolveRules+RedundantRows.swift',
     '''        guard rules.contains(.redundantRows) else { return }
        let aT = lp.aT
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
''',
     '''        guard rules.contains(.redundantRows) else { return }
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
'''),
    ('replace', M + 'PresolveRules+RedundantRows.swift',
     '''            for p in aT.range(ofColumn: i) where columnActive[Int(aT.rowIndex[p])] {
                columnCount[Int(aT.rowIndex[p])] -= 1
            }
''',
     '''            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
'''),
]
