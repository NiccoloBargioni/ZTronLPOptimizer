// Rule P8 (specification v0.2 §7.2): duplicate columns. The detection and the domination
// case (group PRE-15). Continuous columns only.
//
// Columns j and k are duplicates when a_k = λ·a_j for a λ that is not 0: the same rows, and
// one ratio across the entries. Every row then sees the two columns only through
// z = x_j + λ·x_k (`z_moveJ`, `row_moveJ`, `row_moveK` in `DuplicateColumns.lean`). Where the
// costs are in the same ratio (c_k = λ·c_j) the two columns are one column, and the merge is
// group PRE-16's: this file leaves such a pair alone. Where they are not, one of the two is
// always the cheaper way to make z, and the other can be fixed at a bound when the cheaper
// one has no bound in the direction that grows its share of z (the domination).
//
// What a column is here (PRE-15.1). Its active entries: the stored entries of the column
// that are not 0, in rows that are still in the problem (`rowActive`). A row that was
// removed says nothing any more, and a stored entry equal to 0 says nothing about its row.
// That is not what `columnCount` counts (stored zeros in active rows are counted there).
// The column is read through `lp.a`; the entries are taken in ascending row order and
// divided by the first of them, exactly as the duplicate-row detection does with a row:
// the functions are the rows' own (`normalized(_:)`, `key(of:)`, `ratio(from:to:)`,
// `canPair(_:)` of `PresolveRules+DuplicateRows.swift`), handed a column's entries. They work
// on a list of (index, value) and do not care whether the index is a column's or a row's;
// the tuple label `column` and the type name `NormalizedRow` then hold row indices.
//
// The tolerances, and why. They are the rows', by construction, because the functions are:
// "one ratio across the entries" is asked to `CoreConstants.duplicateRowRatioTolerance`
// (1e-10, §7.2) relative to the smaller of the two normalized values, entry by entry; the
// key rounds each normalized value to `CoreConstants.duplicateRowKeyBits` (30) significant
// bits; a normalized value below the normal range is charged its own rounding before it is
// compared. `PresolveRules+DuplicateRows.swift` says why each is what it is, and what is
// proved of the comparison (`DuplicateRows.lean`, `DuplicateRowsQuotientError.lean`: the
// statements are about lists of entries and hold for a column as for a row).
//
// Two things the tolerance brings with it, as for rows:
//
// - The tolerant relation is not transitive (`tolProp_not_transitive`), so
//   `duplicateColumnPairs()` says which column a column is compared with and in what order.
// - A column and its multiple do not always share a key (`rounding_separates`: no rounding
//   keeps close values together). The pair of doubles of the rows' header,
//   (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its multiple by −7, is such a pair of
//   columns too. The pair is then missed, which is safe (both columns stay); it is an open
//   question of the specification (§13.17 item 31), not something this file works around.
//
// Integer columns are no part of the rule (§7.2: "continuous columns only"): they have no
// key and are a multiple of nothing.

extension PresolveWorkspace {
    // MARK: - A column as the detection reads it (PRE-15.1)

    /// The active entries of column `column`, sorted by row, with the values divided by the
    /// first one: what `normalizedRow(row:)` is for a row, for a column. In the result
    /// `columns` holds the **row** indices of the entries (the type is the rows' type, and
    /// its label says `column`), `values[p] = fl(a[rows[p], column] / divisor)` and
    /// `divisor` is the entry in the lowest row, as stored; `values[0]` is 1 exactly.
    ///
    /// An entry is active when its row is active (`rowActive`) and its stored value is not
    /// 0. `columnCount[column]` is not the number of them: it counts stored zeros in active
    /// rows too. A NaN is not 0 and is an entry. `columnActive` and `isInteger` are not
    /// read: the entries of a column that left are still in the matrix, and it is the
    /// caller that knows whether the column is one of the problem and of the rule.
    ///
    /// A column without an active entry gives no rows, no values and the divisor 0; a
    /// column with an entry that is not finite, or whose quotients overflow or underflow,
    /// gives what the division gives (`normalizedRow(row:)` lists the cases). None of them
    /// can be a duplicate: `ratio(from:to:)` answers `nil` for them.
    ///
    /// O(column length) when the rows of the column are stored ascending (`SparseCSC`
    /// does not promise it; `normalized(_:)` sorts when they are not); two arrays of the
    /// column's length are allocated.
    func normalizedColumn(column: Int) -> NormalizedRow {
        let a = lp.a
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(a.count(inColumn: column))
        for p in a.range(ofColumn: column) {
            let row = a.rowIndex[p]
            let value = a.values[p]
            guard rowActive[Int(row)], value != 0 else { continue }
            // The rows' functions take (index, value) pairs and label the index `column`:
            // for a column of the matrix the index in the tuple's first place is the row.
            entries.append((column: row, value: value))
        }
        return Self.normalized(entries)
    }

    /// A 64-bit key of column `column` for the duplicate-column detection (PRE-15.1), or
    /// `nil` for an integer column (`isInteger`), which the rule does not read: the rows'
    /// key (`key(of:)`: the number of entries, then each row index and each normalized
    /// value rounded to 30 significant bits, folded by SplitMix64's finalizer) over
    /// `normalizedColumn(column:)`.
    ///
    /// Columns with equal keys are candidates and nothing more:
    /// `columnsAreProportional(_:_:)` decides. Columns with different keys are never
    /// compared. Columns that are multiples of one another have equal keys except where
    /// two normalized values, a last place apart, round to different 30 bits; such a pair
    /// is missed (the header has one).
    ///
    /// A continuous column without an active entry has the key of the empty list of
    /// entries, `key(of: ([], [], 0))`: one key for all such columns (and the one a row
    /// without an active entry has). They pair with nothing all the same, because
    /// `columnsAreProportional(_:_:)` refuses a column without an entry. The same column
    /// has the same key in every process; no value is converted to an integer, so nothing
    /// traps. `columnActive` is not read. O(column length).
    func columnKey(column: Int) -> UInt64? {
        guard !isInteger[column] else { return nil }
        return Self.key(of: normalizedColumn(column: column))
    }

    /// Whether columns `j` and `k` are multiples of one another (PRE-15.1): λ with
    /// `a_k = λ·a_j` to the rows' tolerance (`duplicateRatioTolerance`, 1e-10), or `nil`.
    /// Over the active entries of the two columns (`normalizedColumn(column:)`); the test
    /// is the rows', `ratio(from:to:)`, with column `j` as its first argument, and λ is the
    /// quotient of the entries in the lowest row.
    ///
    /// `nil` when either column is an integer column (in either place, and whatever the
    /// other is: an integer column is not a multiple of itself here), when either has no
    /// active entry, and when the rows' test says no: other rows, a quotient or a
    /// normalized value that is not finite or is 0, or an entry out of ratio.
    ///
    /// `(j, k)` answers exactly when `(k, j)` answers, and the two answers are reciprocal
    /// up to the rounding of the two quotients. It answers for any two columns:
    /// `columnActive` is not read, and only `duplicateColumnPairs()` reads it.
    /// O(the longer column).
    func columnsAreProportional(_ j: Int, _ k: Int) -> Double? {
        guard !isInteger[j], !isInteger[k] else { return nil }
        return Self.ratio(from: normalizedColumn(column: j), to: normalizedColumn(column: k))
    }
}
