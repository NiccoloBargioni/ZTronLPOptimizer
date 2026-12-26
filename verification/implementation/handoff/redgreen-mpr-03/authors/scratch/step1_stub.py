# MPR-03.1, the stub the tests are seen red against: the declarations of the step exist and
# compile; `setEntry` and `overlay(column:)` write the overlay; nothing reads it
# (`entries(ofColumn:)` answers the compiled column, the rules and `assemble()` read `lp.a`
# as before, the activity and the counts are not told).
W = 'Sources/ZTronLPCore/Model/PresolveWorkspace.swift'

STUB = '''    // MARK: - The column overlay (§7.8, MPR-03.1)

    /// STUB of step MPR-03.1.
    private(set) var columnOverlay: [Int: [(row: Int32, value: Double)]] = [:]

    /// STUB of step MPR-03.1: the entries of one column.
    struct ColumnEntries: Sequence {
        fileprivate let rowIndex: [Int32]
        fileprivate let values: [Double]
        fileprivate let range: Range<Int>
        fileprivate let overlaid: [(row: Int32, value: Double)]?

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

    /// STUB of step MPR-03.1: ignores the overlay.
    func entries(ofColumn column: Int) -> ColumnEntries {
        let a = lp.a
        return ColumnEntries(rowIndex: a.rowIndex, values: a.values, range: a.range(ofColumn: column), overlaid: nil)
    }

    /// STUB of step MPR-03.1: writes the overlay and tells nobody.
    mutating func overlay(column: Int) {
        if columnOverlay[column] == nil { columnOverlay[column] = Array(entries(ofColumn: column)) }
    }

    /// STUB of step MPR-03.1: writes the overlay and tells nobody.
    mutating func setEntry(row: Int, column: Int, to value: Double?) {
        var entries = columnOverlay[column] ?? Array(self.entries(ofColumn: column))
        let target = Int32(row)
        if let position = entries.firstIndex(where: { $0.row == target }) {
            if let value { entries[position].value = value } else { entries.remove(at: position) }
        } else if let value {
            entries.insert((target, value), at: entries.firstIndex { $0.row > target } ?? entries.endIndex)
        }
        columnOverlay[column] = entries
    }

    // MARK: - Column bounds and row activities (rule P1)
'''

EDITS = [
    ('replace', W, '    // MARK: - Column bounds and row activities (rule P1)\n', STUB),
]
