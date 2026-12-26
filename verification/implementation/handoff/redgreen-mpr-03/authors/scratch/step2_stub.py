# MPR-03.2, the stub the tests are seen red against: the declarations of the step exist and
# compile; `entries(ofRow:)` answers the compiled row whatever the overlay holds, nobody keeps
# `rowFill` or `editedRows`, and the rules read `lp.aT` as before.
W = 'Sources/ZTronLPCore/Model/PresolveWorkspace.swift'

ROW_ENTRIES = '''    /// The stored entries of one row of the working matrix, in order: a sequence of
    /// (column, value). Like `ColumnEntries`, it holds what it reads (the compiled arrays of
    /// the transpose, shared and not copied, or the list `entries(ofRow:)` made for an
    /// edited row), so a loop over it may change the workspace.
    struct RowEntries: Sequence {
        fileprivate let columnIndex: [Int32]
        fileprivate let values: [Double]
        fileprivate let range: Range<Int>
        fileprivate let edited: [(column: Int32, value: Double)]?

        /// The number of stored entries, zeros included. O(1).
        var count: Int { edited?.count ?? range.count }

        struct Iterator: IteratorProtocol {
            fileprivate let entries: RowEntries
            fileprivate var position: Int

            mutating func next() -> (column: Int32, value: Double)? {
                if let edited = entries.edited {
                    guard position < edited.count else { return nil }
                    defer { position += 1 }
                    return edited[position]
                }
                guard position < entries.range.upperBound else { return nil }
                defer { position += 1 }
                return (entries.columnIndex[position], entries.values[position])
            }
        }

        func makeIterator() -> Iterator {
            Iterator(entries: self, position: edited == nil ? range.lowerBound : 0)
        }
    }
'''

STUB = '''    // MARK: - The row view over the overlay (§7.8, MPR-03.2)

    /// STUB of step MPR-03.2.
    private(set) var rowFill: [Int: [Int32]] = [:]

    /// STUB of step MPR-03.2.
    private(set) var editedRows: Set<Int> = []

''' + ROW_ENTRIES + '''
    /// STUB of step MPR-03.2: the compiled row, whatever the overlay holds.
    func entries(ofRow row: Int) -> RowEntries {
        let aT = lp.aT
        return RowEntries(columnIndex: aT.rowIndex, values: aT.values, range: aT.range(ofColumn: row), edited: nil)
    }

    // MARK: - Column bounds and row activities (rule P1)
'''

EDITS = [
    ('replace', W, '    // MARK: - Column bounds and row activities (rule P1)\n', STUB),
]
