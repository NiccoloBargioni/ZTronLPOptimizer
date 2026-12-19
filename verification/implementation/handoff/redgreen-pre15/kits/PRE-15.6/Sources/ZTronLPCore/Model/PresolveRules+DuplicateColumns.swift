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
//
// The domination (PRE-15.4, `duplicateColumns()`), with j the kept column of a pair, k the
// removed one and λ the ratio. Moving the two columns so that z stays where it is changes no
// row (`row_moveJ`, `row_moveK`) and changes the cost by the difference of the two costs per
// unit of z (`cost_moveJ`, `cost_moveK`). So when the cheaper column can take over without
// meeting a bound, the other one can be pushed to a bound of its own and fixed there:
//
//     cheaper   λ      the cheaper column has   the other is fixed at          the proof
//     k         > 0    xu_k = +∞                xl_j, if finite                `fix_aplus_optimum`
//     k         < 0    xl_k = −∞                xl_j, if finite                `fix_aminus_optimum`
//     j         > 0    xu_j = +∞                xl_k, if finite                `fix_b_optimum`
//     j         < 0    xu_j = +∞                xu_k, if finite                `fix_c_optimum`
//
// (the staying column keeps its bounds: `stay_aplus`, `stay_aminus`, `stay_b`, `stay_c`; a
// feasible problem stays feasible: `fix_aplus_exists` and its siblings; the reduced cost of
// the fixed column has the sign of the bound it took: `rc_aplus_exact`, `rc_aminus_exact`,
// `rc_b_exact`, `rc_c_exact`, so the postsolve is P4's and the step is P4's
// `.dominatedColumn`). Where the bound the other column is pushed to is infinite the pair
// improves forever when the problem is feasible (`forever_aplus`, `forever_b`): both columns
// stay, nothing is recorded, and the engine finds the ray.
//
// Those statements are for an exact multiple. The detection accepts a multiple to 1e-10, and
// fixing a column of such a pair moves a row by the residual r_i = a_ik − λ·a_ij times the
// distance the column travels (`dev_moveK`, `dev_moveJ`), which lost a feasible problem
// (`near_iv_none`, `near_iv_miss`: by 5e-5, 500 times the feasibility tolerance). So the
// residual test of the duplicate-row merge is carried over (`duplicateColumns()` has it):
// a rounded multiple is fixed whatever the bounds (`rounded_moveK`, `rounded_moveJ`), a near
// multiple only inside the fixed column's range (`act_moveK_lower`, `act_moveK_upper`,
// `act_moveJ_lower`, `act_moveJ_upper`; `near_v` for the pair above with a range of 100).
// All of it over the rationals: nothing here is proved of the doubles.
//
// What the rule reads: the working costs `c`, the working column bounds `xl`, `xu` (judged
// by `normalizeBounds` first, as P4 does and for P4's reason), the matrix over the active
// rows, and `removalTolerance(row:)`. Mode `.full` only, and only where `rules` names
// `.duplicateColumns`, which is not among the default rules.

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

    // MARK: - Every pair (PRE-15.2)

    /// The duplicate columns of the working problem (PRE-15.2): for each continuous column
    /// that is a multiple of an earlier one, the earlier column `kept`, the column itself
    /// `removed` and `ratio` = λ with `a_removed = λ·a_kept`, in ascending order of
    /// `removed`. Nothing is removed or recorded here: the names say which column of a pair
    /// the merge of PRE-16 keeps; the domination (`duplicateColumns()`) fixes either.
    ///
    /// How, as `duplicateRowPairs()` does it for rows. The active continuous columns are
    /// visited in ascending index. Each has a key (`key(of:)`), and a bucket per key
    /// holds, in ascending order, the columns of that key that were kept. A column is
    /// compared with the kept columns of its bucket in that order (`ratio(from:to:)`, the
    /// kept column first) and is paired with the first it is a multiple of; a column that
    /// is a multiple of none becomes a kept column of its bucket. So `kept < removed` in
    /// every pair, a column is `removed` at most once, and no column is both `kept` in one
    /// pair and `removed` in another.
    ///
    /// Skipped: a column that is not active (`columnActive`); an integer column; a column
    /// without an active entry; and a column that can be a multiple of nothing, itself
    /// included, because its first entry or one of its normalized values is not finite or
    /// is 0 (`canPair(_:)`: skipping it changes no pair, every comparison with it answers
    /// `nil`).
    ///
    /// What the result depends on, because the tolerant relation is not an equivalence and
    /// the key is not a function of the class of a column: columns are compared with kept
    /// columns only, and the first kept column that answers wins (of A = (1, 1),
    /// B = (1, 1 + 9e-11), C = (1, 1 + 1.8e-10) in this order, B is paired with A and C is
    /// kept); columns with different keys are never compared, so multiples of one another
    /// whose normalized values round to different 30 bits are both kept. The order is the
    /// ascending column index: the result is a function of the working problem. The
    /// buckets are a dictionary that is only ever read by key and written by key: it is
    /// never iterated, so the result does not depend on its order, and the pairs come out
    /// in the order the columns are visited.
    ///
    /// The pairs change when a row leaves (the detection reads `rowActive`) and when a
    /// column does: a list is not to be kept across a rule that removes either.
    ///
    /// The cost. Every active continuous column is normalized and hashed once: O(z), with
    /// two arrays of the column's length allocated per column. A comparison normalizes the
    /// kept column again and walks both: O(column length). With keys that spread, a column
    /// meets about one kept column, the one it is a multiple of, and the whole is
    /// O(z + n) expected (§7.4). The worst case, measured for rows by the closing review of
    /// PRE-13 and the same here, is many columns of one key that are not multiples of one
    /// another: r such columns of length L cost r·(r − 1)/2 comparisons, O(r²·L). That
    /// takes columns of one pattern whose normalized values agree to 30 bits (9.3e-10
    /// relative) and not to the tolerance (1e-10), entry by entry: near-duplicates in a
    /// narrow band, or columns built to collide. There is no cap on the comparisons of a
    /// bucket.
    func duplicateColumnPairs() -> [(kept: Int, removed: Int, ratio: Double)] {
        var pairs: [(kept: Int, removed: Int, ratio: Double)] = []
        var buckets: [UInt64: [Int]] = [:]
        for j in 0..<lp.n where columnActive[j] && !isInteger[j] {
            let column = normalizedColumn(column: j)
            guard Self.canPair(column) else { continue }
            let key = Self.key(of: column)
            var paired = false
            for kept in buckets[key] ?? [] {
                guard let ratio = Self.ratio(from: normalizedColumn(column: kept), to: column) else { continue }
                pairs.append((kept: kept, removed: j, ratio: ratio))
                paired = true
                break
            }
            if !paired { buckets[key, default: []].append(j) }
        }
        return pairs
    }

    // MARK: - The costs of a pair (PRE-15.3)

    /// How the costs of a pair of duplicate columns stand to one another (`classify(pair:)`).
    enum DuplicateColumnClass: Sendable, Equatable {
        /// `c_k = λ·c_j` to `duplicateCostTolerance`: the two columns are one column, at one
        /// cost per unit of z. The merge is group PRE-16's.
        case proportional
        /// The costs are not in the columns' ratio, and column `cheaper` (an original
        /// column index: the pair's `kept` or its `removed`) is the one with the lower cost
        /// per unit of `z = x_j + λ·x_k`.
        case dominated(cheaper: Int)
    }

    /// How far, relative to the larger of the two magnitudes, the cost of the removed
    /// column of a pair may lie from λ times the kept column's cost for the pair to count
    /// as proportional: 1e-10 (§7.2). `classify(pair:)` has the test and why it is a band.
    static let duplicateCostTolerance = CoreConstants.duplicateColumnCostTolerance

    /// The class of a pair of `duplicateColumnPairs()` by its costs (PRE-15.3), or `nil`
    /// where the costs cannot be compared. With j = `pair.kept`, k = `pair.removed`,
    /// λ = `pair.ratio` (`a_k = λ·a_j`), the rows see the pair through `z = x_j + λ·x_k`,
    /// and a unit of z costs `c_j` when column j makes it and `c_k/λ` when column k does.
    ///
    /// As computed, with the **working** costs `c` (rule P6 changes them; the problem's
    /// own `lp.c` is not read, as in P4) and `p = fl(λ·c_j)`, one rounding:
    ///
    /// - `.proportional` when `|c_k − p| ≤ duplicateCostTolerance·max(|c_k|, |p|)`; both 0
    ///   is proportional;
    /// - otherwise `.dominated(cheaper: k)` when `λ > 0 && c_k < p` or `λ < 0 && c_k > p`,
    ///   and `.dominated(cheaper: j)` in the other two cases;
    /// - `nil` when `c_j`, `c_k` or p is not finite (a NaN, an infinite cost, a product
    ///   that overflowed), and when λ is 0 or not finite, which `duplicateColumnPairs()`
    ///   never returns: such a pair is left alone.
    ///
    /// Why no quotient. Over the rationals `c_k/λ < c_j` is `c_k < λ·c_j` for λ > 0 and
    /// `c_k > λ·c_j` for λ < 0 (`classify_pos`, `classify_neg` in `DuplicateColumns.lean`),
    /// and exactly one of "proportional", "k cheaper", "j cheaper" holds
    /// (`classify_trichotomy`). In doubles the quotient `c_k/λ` compared with `c_j` named
    /// the wrong column for 31,689 of 200,000 costs within three units in the last place
    /// of `λ·c_j` (exact arithmetic before the build, part 5). With the product and the
    /// band the rounding of p cannot do that: a cost outside a band of ε around a p' that
    /// is within ε·|p'| of p is not p and lies on the same side of both (`band`), and the
    /// one rounding of p is 2⁻⁵³ relative beside ε = 1e-10. Measured: of 79,878 pairs
    /// classified dominated none had the wrong column named; 40,000 planted proportional
    /// copies (`c_k = fl(λ·c_j)`) all proportional. The comparisons themselves are in
    /// doubles and are not rounded outward.
    ///
    /// For λ < 0 the improving direction moves both columns the same way, and which of
    /// the two is called the cheaper depends on which is called j (`reverse_neg`; for
    /// λ > 0 the name does not depend on it, `reverse_pos`); the rule is sound whichever
    /// column the name falls on, because any move that keeps z and lowers the cost is an
    /// exchange (`exchange`).
    ///
    /// Reads `c` alone: not the bounds, not the matrix, and not whether the two columns
    /// are a pair or are active (the caller's to know). O(1).
    func classify(pair: (kept: Int, removed: Int, ratio: Double)) -> DuplicateColumnClass? {
        let j = pair.kept
        let k = pair.removed
        let ratio = pair.ratio
        guard ratio.isFinite, ratio != 0 else { return nil }
        let kept = c[j]
        let removed = c[k]
        // The kept column's cost in the removed column's units; no quotient is formed.
        let product = ratio * kept
        guard kept.isFinite, removed.isFinite, product.isFinite else { return nil }
        let allowed = Self.duplicateCostTolerance * Swift.max(Swift.abs(removed), Swift.abs(product))
        if Swift.abs(removed - product) <= allowed { return .proportional }
        let removedIsCheaper = (ratio > 0 && removed < product) || (ratio < 0 && removed > product)
        return .dominated(cheaper: removedIsCheaper ? k : j)
    }

    // MARK: - The domination (PRE-15.4)

    /// The active entries of column `column` as the detection reads them
    /// (`normalizedColumn(column:)`): row active, stored value not 0, sorted by row, and by
    /// position among the entries of one row. The values as stored, not divided.
    func activeEntries(column: Int) -> [(row: Int32, value: Double)] {
        let a = lp.a
        var entries: [(row: Int32, value: Double)] = []
        entries.reserveCapacity(a.count(inColumn: column))
        var ascending = true
        for p in a.range(ofColumn: column) {
            let row = a.rowIndex[p]
            let value = a.values[p]
            guard rowActive[Int(row)], value != 0 else { continue }
            if let last = entries.last, last.row > row { ascending = false }
            entries.append((row, value))
        }
        guard !ascending else { return entries }
        let order = entries.indices.sorted {
            entries[$0].row != entries[$1].row ? entries[$0].row < entries[$1].row : $0 < $1
        }
        return order.map { entries[$0] }
    }

    /// How far column `removed` is from `ratio` times column `kept`, row by row, or `nil`
    /// where the pair cannot be judged: the two columns do not have the same active rows in
    /// the same places (they are read again here), or an entry of either is below
    /// `duplicateSmallestEntry` (2⁻⁹⁶⁹) in magnitude or is not a number.
    ///
    /// For each row i the residual `r_i = fl(a_ik − λ·a_ij)`, one rounding, by a fused
    /// product. `residuals` holds `|r_i|` for the rows where it is not 0, in ascending row
    /// order; `rounded` says that every `|r_i| ≤ duplicateResidualUnits·2⁻⁵³·|a_ik|` (the
    /// rows' constant, 4: what the rounding of `λ·a` entry by entry and of the quotient of
    /// the first entries can leave, `rounded_multiple` in `DuplicateRowsMerge.lean`; the
    /// right side is exact, a power of two times an entry of 2⁻⁹⁶⁹ or more). No residual
    /// at all is an exact multiple. O(the two columns), three arrays.
    func dominationResiduals(
        kept: Int, removed: Int, ratio: Double
    ) -> (rounded: Bool, residuals: [(row: Int, magnitude: Double)])? {
        let a = activeEntries(column: kept)
        let b = activeEntries(column: removed)
        guard !a.isEmpty, a.count == b.count else { return nil }
        let allowed = Self.duplicateResidualUnits * (Double.ulpOfOne / 2)
        var rounded = true
        var residuals: [(row: Int, magnitude: Double)] = []
        for p in a.indices {
            guard a[p].row == b[p].row else { return nil }
            let entry = a[p].value
            let multiple = b[p].value
            guard Swift.abs(entry) >= Self.duplicateSmallestEntry, Swift.abs(multiple) >= Self.duplicateSmallestEntry
            else { return nil }
            let residual = Swift.abs(multiple.addingProduct(-ratio, entry))
            if residual == 0 { continue }
            if !(residual <= allowed * Swift.abs(multiple)) { rounded = false }
            residuals.append((Int(a[p].row), residual))
        }
        return (rounded, residuals)
    }

    /// Rule P8, the domination (PRE-15.4; the header of this file has the rule and its
    /// proof): for every pair of `duplicateColumnPairs()`, in the order returned, whose
    /// costs are not in the columns' ratio (`classify(pair:)` answers `.dominated`), the
    /// column that is not the cheaper one is fixed at the bound it is pushed to and
    /// removed, when the cheaper column has no bound in the direction that grows its share
    /// of z and that bound is finite. Returns a reason on failure: the bounds of a column
    /// of a pair the rule was about to judge cross (`normalizeBounds`).
    ///
    /// 1. **Pairs this rule leaves alone:** a pair of which a column has left (the kept
    ///    column of a pair can be the one an earlier pair of this call fixed; the pairs are
    ///    computed once per call); a `.proportional` pair (PRE-16 merges it); a pair
    ///    without a class (a cost that is not finite).
    /// 2. **The bounds are judged before they are read**, for both columns of a dominated
    ///    pair: `normalizeBounds`, as P4 does for a column it is about to take and for
    ///    P4's reason (a removed column is never judged again); `changed` is set where it
    ///    moved a bound.
    /// 3. **The four cases** of the header's table, on "infinite or not" alone, no
    ///    tolerance. Anything else leaves both columns. In particular where the bound the
    ///    other column is pushed to is infinite: the pair improves forever, nothing is
    ///    recorded, not in `unboundedColumn` either (that record holds one column's own
    ///    direction, and this ray has two columns), and the engine finds it.
    /// 4. **The residual test** (`dominationResiduals(kept:removed:ratio:)`), the test of
    ///    the duplicate-row merge carried over. The column is fixed when the pair is a
    ///    **rounded multiple** (every residual within 4 rounding units of its entry of
    ///    column k), whatever the bounds; or a **near multiple inside its range**: the
    ///    fixed column's range `w = xu − xl` is finite and, for every row with a residual,
    ///    `|r_i|·w ≤ removalTolerance(row: i)` when the fixed column is k and
    ///    `|r_i|·w/|λ| ≤ removalTolerance(row: i)` when it is j. Then every point of the
    ///    problem moves onto one with the fixed column at its bound that misses row i by
    ///    at most that and costs no more. Any other pair is left alone, as is one with an
    ///    entry below 2⁻⁹⁶⁹ or whose columns no longer have the same active rows. The
    ///    products, the quotient and the comparisons are in doubles and are not rounded
    ///    outward (the row merge's E is the same): measured, not proved. For a rounded
    ///    multiple a row moves by at most `4·2⁻⁵³·|a_ik|` times the distance the column
    ///    travels, which has no bound where the column has none (the rows' open question,
    ///    specification §13.17 item 33, and item 35 for this test as a whole).
    /// 5. **The fixing** is P4's, line for line: the value goes into every active row of
    ///    the column through `substitute(row:coefficient:value:)` (this file adds no
    ///    arithmetic of its own to a row bound), `cost·value` with the working cost goes
    ///    into `c0`, the column is deactivated, `removedValue` is set and one step
    ///    `.dominatedColumn` is recorded, under the rule `.duplicateColumns`.
    ///
    /// One firing is one column removed. No row is removed and no bound of the staying
    /// column changes.
    ///
    /// - Gate: `rules` holds `.duplicateColumns`, and columns may be removed (mode `.full`;
    ///   in `.boundsOnly` the rule does nothing, as P4).
    ///
    /// The cost of `duplicateColumnPairs()`, once per call, and O(the two columns) plus
    /// one `removalTolerance` (O(row length)) per row with a residual, per pair.
    mutating func duplicateColumns() -> String? {
        guard removing, rules.contains(.duplicateColumns) else { return nil }
        let a = lp.a
        for pair in duplicateColumnPairs() {
            let j = pair.kept
            let k = pair.removed
            let ratio = pair.ratio
            // 1. A column that left, a proportional pair, a pair without a class.
            guard columnActive[j], columnActive[k] else { continue }
            guard case .dominated(let cheaper)? = classify(pair: pair) else { continue }
            // 2. The bounds of both columns are judged before they are read.
            for column in [j, k] {
                let before = (xl[column], xu[column])
                if let reason = normalizeBounds(column) { return reason }
                if before != (xl[column], xu[column]) { changed = true }
            }
            // 3. The four cases: the cheaper column without a bound on the side that grows
            // its share of z, the other at the bound it is pushed to.
            let fixed: Int
            let value: Double
            let atUpper: Bool
            if cheaper == k {
                guard ratio > 0 ? xu[k] == .infinity : xl[k] == -.infinity else { continue }
                fixed = j
                value = xl[j]
                atUpper = false
            } else {
                guard xu[j] == .infinity else { continue }
                fixed = k
                value = ratio > 0 ? xl[k] : xu[k]
                atUpper = ratio < 0
            }
            // An infinite bound: the pair improves forever. Nothing is recorded.
            guard value.isFinite else { continue }
            // 4. The residual test.
            guard let test = dominationResiduals(kept: j, removed: k, ratio: ratio) else { continue }
            if !test.rounded {
                let range = xu[fixed] - xl[fixed]
                guard range.isFinite else { continue }
                var inside = true
                for residual in test.residuals {
                    var moved = residual.magnitude * range
                    if fixed == j { moved /= Swift.abs(ratio) }
                    if !(moved <= removalTolerance(row: residual.row)) {
                        inside = false
                        break
                    }
                }
                guard inside else { continue }
            }
            // 5. The fixing, as `dominatedColumns()` removes its column.
            let cost = c[fixed]
            for p in a.range(ofColumn: fixed) where rowActive[Int(a.rowIndex[p])] {
                substitute(row: Int(a.rowIndex[p]), coefficient: a.values[p], value: value)
            }
            c0 += cost * value
            deactivate(column: fixed)
            // The primal postsolve: `expandPrimal` gives the column the bound it took.
            removedValue[fixed] = value
            record(.dominatedColumn(column: fixed, value: value, atUpper: atUpper), rule: .duplicateColumns)
            changed = true
        }
        return nil
    }
}
