// Rule P7 (specification v0.2 §7.2): duplicate rows. The detection (group PRE-13).
//
// Rows i and k are duplicates when a_k = λ·a_i for a λ that is not 0: the same columns, and
// one ratio across the entries. Row k then says `rl_k/λ ≤ a_iᵀx ≤ ru_k/λ` (ends swapped for
// λ < 0) and can be merged into row i. This file finds such pairs (group PRE-13: the
// detection removes nothing and records nothing) and, at its end, merges them (group
// PRE-14): the range the kept row of a pair takes (PRE-14.1,
// `mergedRange(kept:removed:ratio:)`) and the reduction (PRE-14.2, `duplicateRows()`, which
// has the merge test, the verdict and what is proved in `DuplicateRowsMerge.lean`). The
// reduction runs in `runPasses` only where `Presolve.Options.rules` holds `.duplicateRows`,
// which is in `.all` since PRE-14.6; the postsolve is in `Presolve.swift`. The exact statements of the
// detection are `DuplicateRows.lean` (Lean 4, over the rationals).
//
// What a row is here (PRE-13.1). Its active entries: the stored entries of the row that are
// not 0, in columns that are still in the problem (`columnActive`). A column that left has
// moved its value into the row's bounds and is no part of the row any more; a stored entry
// equal to 0 (stored zeros exist: `SparseCSC`'s memberwise initializer keeps them) says
// nothing about its column. That is not what `rowCount` counts: `rowCount` counts every
// stored entry in an active column, a stored zero too, so a row with stored zeros has fewer
// active entries here than `rowCount` says. The entries are read in ascending column order
// and divided by the first of them, which makes two rows that are multiples of one another
// the same row (`normalize_scale_invariant`), the first value being 1 exactly.
//
// How pairs are found (PRE-13.2 to PRE-13.4). A 64-bit key of the columns and of the
// normalized values, each rounded to `duplicateKeyBits` significant bits, puts the rows into
// buckets; inside a bucket rows are compared entry by entry.
//
// The tolerance, and why. "One ratio across the entries" is asked to `duplicateRatioTolerance`
// (1e-10, §7.2) relative: the normalized values of the two rows differ by at most that
// fraction of the smaller of the two magnitudes, entry by entry (`rowsAreProportional` has
// the test as it is computed). Exactly equal is too strict: the multiple of a row by 3 or by
// −7, computed in doubles, normalizes to values that differ from the row's in the last place
// in about one entry in seven (measured: 4.2e-16 relative at worst over 1.6 million
// entries). What the tolerance costs the merge is `dot_tolerance`: for every point x,
// |a_kᵀx − λ·a_iᵀx| ≤ 1e-10·Σ|a_kj|·|x_j|.
// Since 2026-12-13 (the critical finding of the group's closing review) a normalized value
// below the normal range is charged its own rounding, twice the smallest double, before it
// is compared: there a value is within half of the smallest double of its exact quotient,
// which is not small beside 1e-10 of it, and without the charge rows out of ratio were
// paired (`ratio(from:to:)` has the test, the proof's names and what the charge costs).
//
// Two things the tolerance brings with it, both stated where they bite:
//
// - The tolerant relation is not transitive (`tolProp_not_transitive`; with the ratio taken
//   from the first entries, as here: (1, 1), (1, 1 + 9e-11), (1, 1 + 1.8e-10)). So "the
//   duplicates of a row" is not a class, and `duplicateRowPairs()` says which row a row is
//   compared with and in what order.
// - The key cannot keep every proportional pair together (`rounding_separates`: no rounding
//   keeps close values together, whatever the number of bits). Two values a last place
//   apart on either side of a midpoint of the 30-bit grid round apart, the rows get
//   different keys and are never compared. A pair of doubles: the row
//   (0x1.0066fed4b1621p+0, 0x1.dc4a46b82d0f5p-1) and its multiple by −7. On random data it
//   did not happen in 320,000 pairs; aimed at a midpoint, in 72,176 of 400,000. Such a pair
//   is missed, which is safe (the rows stay), and it is an open question of §7.2's wording,
//   not something this file works around.

extension PresolveWorkspace {
    /// A row as the duplicate-row detection reads it: the columns of its active entries in
    /// ascending order, each entry divided by the first one, and that first entry.
    typealias NormalizedRow = (columns: [Int32], values: [Double], divisor: Double)

    /// The active entries of row `row`, sorted by column, with the values divided by the
    /// first one (PRE-13.1): `values[p] = fl(a[row, columns[p]] / divisor)`, and `divisor`
    /// is the entry in the lowest column, as stored. So `values[0]` is 1 exactly, and the
    /// row is `divisor × values` up to one rounding per entry.
    ///
    /// An entry is active when its column is active (`columnActive`) and its stored value
    /// is not 0. `rowCount[row]` is not the number of them: it counts stored zeros in active
    /// columns too. A NaN is not 0 and is an entry. `rowActive` is not read: the entries of
    /// a row that was removed are still in the matrix, and it is the caller that knows
    /// whether the row is one of the problem.
    ///
    /// The order. The transpose that `CompiledLP` builds itself has ascending columns in
    /// every row, but the type does not guarantee it: `CompiledLP.init` takes a transpose
    /// it is handed as it is, and `SparseCSC.init` checks no order. So the entries are
    /// sorted here when they are not ascending (`normalized(_:)`); when they are, which is
    /// the usual case, nothing is sorted.
    ///
    /// What comes back where there is no row to normalize:
    ///
    /// - a row without an active entry: no columns, no values and the divisor 0, which no
    ///   row with an entry has;
    /// - a row with an entry that is not finite: the columns as they are and what the
    ///   division gives. A first entry that is not finite is the divisor, and every value
    ///   is then NaN or 0 (`∞/∞`, `x/NaN`; `x/∞` for a finite x); a later one gives ±∞ or
    ///   NaN in its own place and leaves the other values as they are;
    /// - finite entries can do the same without any of them being special: `1e200/1e-200`
    ///   overflows to ∞ and `1e-200/1e200` underflows to 0.
    ///
    /// None of these is a row that can be a duplicate: `rowKey(row:)` hashes whatever the
    /// values are without trapping, `rowsAreProportional(_:_:)` answers `nil` for a row
    /// that is empty or whose divisor or any value is not finite or is 0, and
    /// `duplicateRowPairs()` skips it.
    ///
    /// O(row length) when the entries are ascending, O(length·log length) otherwise; two
    /// arrays of the row's length are allocated.
    func normalizedRow(row: Int) -> NormalizedRow {
        let stored = self.entries(ofRow: row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        for entry in stored {
            let column = entry.column
            let value = entry.value
            guard columnActive[Int(column)], value != 0 else { continue }
            entries.append((column, value))
        }
        return Self.normalized(entries)
    }

    /// The entries of a row, in any order, as a normalized row: sorted by column, the
    /// values divided by the value of the lowest column. `normalizedRow(row:)` hands it the
    /// active entries of a row; it is a function of its argument so that the sort can be
    /// given an input that is not sorted.
    ///
    /// The entries are taken as given: nothing is left out, and two entries of one column
    /// (which `SparseCSC.init` does not refuse) stay two entries, in the order they came
    /// in, so the result does not depend on how a sort treats equal elements. No entries
    /// give no columns, no values and the divisor 0.
    static func normalized(_ entries: [(column: Int32, value: Double)]) -> NormalizedRow {
        guard let first = entries.first else { return ([], [], 0) }
        var ascending = true
        for p in 1..<entries.count where entries[p - 1].column > entries[p].column {
            ascending = false
            break
        }
        if ascending {
            let divisor = first.value
            return (entries.map { $0.column }, entries.map { $0.value / divisor }, divisor)
        }
        // By column, and by position among the entries of one column.
        let order = entries.indices.sorted {
            entries[$0].column != entries[$1].column ? entries[$0].column < entries[$1].column : $0 < $1
        }
        let divisor = entries[order[0]].value
        return (order.map { entries[$0].column }, order.map { entries[$0].value / divisor }, divisor)
    }

    // MARK: - The key of a row (PRE-13.2)

    /// The significant bits of a normalized value that enter a row's key: 30 (§7.2's rows).
    /// A double has 53; the 23 that are dropped are 8e6 last places, far more than the one
    /// last place by which the normalized values of a row and of its multiple differ, so
    /// the two round to the same 30 bits unless a midpoint of the 30-bit grid lies between
    /// them (the header has the pair of doubles for which it does).
    static let duplicateKeyBits = CoreConstants.duplicateRowKeyBits

    /// A 64-bit key of row `row` for the duplicate-row detection (PRE-13.2): a hash of the
    /// columns of its active entries and of each normalized value rounded to
    /// `duplicateKeyBits` significant bits, over `normalizedRow(row:)`.
    ///
    /// Rows with equal keys are candidates and nothing more: `rowsAreProportional(_:_:)`
    /// decides. Rows with different keys are never compared. Rows that are multiples of
    /// one another have equal keys except where two normalized values, a last place apart,
    /// round to different 30 bits; that pair is then missed (the header says how often
    /// that was measured).
    ///
    /// The same row has the same key in every process and on every run: no `Hasher`,
    /// which is seeded per process (`key(of:)` has the function). Safe for every row: a
    /// row without an active entry has the key of the empty row, and values that are not
    /// finite or are 0 enter by their bits; no value is converted to an integer, so
    /// nothing traps. Such rows pair with nothing because `rowsAreProportional(_:_:)`
    /// refuses them, not because of their key. O(row length), plus the sort of
    /// `normalizedRow(row:)` where the row is not stored ascending.
    func rowKey(row: Int) -> UInt64 {
        Self.key(of: normalizedRow(row: row))
    }

    /// The key of a normalized row: the number of entries, then for each entry its column
    /// and the bits of its value rounded to `duplicateKeyBits` significant bits
    /// (`roundedToKeyBits(_:)`), each word folded into a 64-bit state by
    /// `state ← mix(state ^ word)`.
    ///
    /// The mixing function is the finalizer of SplitMix64 (Steele, Lea and Flood, 2014: an
    /// addition, two xor-shift-multiply rounds, a last xor-shift), with fixed constants and
    /// wrapping arithmetic: a function of its argument alone, the same on every machine.
    /// Why it is enough. The key has to do two things. It has to be a function of the
    /// columns and the rounded values, which it is by construction. And it has to spread
    /// rows that differ, because rows of one key are compared pair by pair: every step of
    /// the fold is a bijection of the 64-bit state (an addition, xor-shifts and
    /// multiplications by odd numbers are), so two rows of the same length that differ in
    /// exactly one word never share a key, and each bit of a word changes about half of
    /// the bits of the state, so other rows that differ share one with probability about
    /// 2⁻⁶⁴. A collision costs comparisons, never a wrong pair. It is not a defence against
    /// rows built to collide; `duplicateRowPairs()` says what many rows of one key cost.
    static func key(of row: NormalizedRow) -> UInt64 {
        var state = mix(UInt64(row.columns.count))
        for p in row.columns.indices {
            state = mix(state ^ UInt64(UInt32(bitPattern: row.columns[p])))
            state = mix(state ^ roundedToKeyBits(row.values[p]).bitPattern)
        }
        return state
    }

    /// The finalizer of SplitMix64: a bijection of the 64-bit integers.
    static func mix(_ word: UInt64) -> UInt64 {
        var z = word &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// `value` rounded to `duplicateKeyBits` significant bits: the nearest number
    /// `±s·2^e` whose significand s in [1, 2] has 29 bits after the point. A tie (the
    /// value is the midpoint of two such numbers) goes to the one whose 30-bit significand
    /// is even, as the arithmetic of doubles rounds and as the exact arithmetic run before
    /// this build did.
    ///
    /// The rounding is done on the bits of the significand, with integers, so no rounding
    /// mode and no conversion is involved. A value below the normal range is rounded at
    /// its own leading bit like any other (`significand` and `exponent` are those of the
    /// number, not of its storage). The largest doubles round up to ∞. A value that is 0 or
    /// not finite comes back as it is.
    static func roundedToKeyBits(_ value: Double) -> Double {
        guard value.isFinite, value != 0 else { return value }
        let dropped = Double.significandBitCount + 1 - duplicateKeyBits
        let unit = UInt64(1) << dropped
        var bits = value.significand.bitPattern
        let low = bits & (unit - 1)
        bits -= low
        if low > unit / 2 || (low == unit / 2 && (bits >> dropped) & 1 == 1) { bits += unit }
        return Double(sign: value.sign, exponent: Int(value.exponent), significand: Double(bitPattern: bits))
    }

    // MARK: - Two rows (PRE-13.3)

    /// How far apart, relative to the smaller of the two, the normalized values of two
    /// rows may lie for the rows to count as multiples of one another: 1e-10 (§7.2, "ratio
    /// constant to 1e-10 relative"). The header says why there is a tolerance at all;
    /// `ratio(from:to:)` has the test.
    static let duplicateRatioTolerance = CoreConstants.duplicateRowRatioTolerance

    /// Whether rows `i` and `k` are multiples of one another (PRE-13.3): λ with
    /// `a_k = λ·a_i` to `duplicateRatioTolerance`, or `nil`. Over the active entries of
    /// the two rows (`normalizedRow(row:)`); the test is that of `ratio(from:to:)`, with
    /// row `i` as its first argument.
    ///
    /// `(i, k)` answers exactly when `(k, i)` answers, and the two answers are reciprocal
    /// up to the rounding of the two quotients. A row with itself answers 1, where it
    /// answers. `rowActive` is not read: whether the rows are rows of the problem is the
    /// caller's to know. O(the longer row), plus the sort of `normalizedRow(row:)` where a
    /// row is not stored ascending.
    func rowsAreProportional(_ i: Int, _ k: Int) -> Double? {
        Self.ratio(from: normalizedRow(row: i), to: normalizedRow(row: k))
    }

    /// λ with `b = λ·a` for two normalized rows, or `nil` when they are not multiples of
    /// one another. With p = `a.values`, q = `b.values` (each row's entries over its first
    /// one, as computed) and ε = `duplicateRatioTolerance`, the answer is
    /// λ = `fl(b.divisor / a.divisor)` exactly when all of this holds:
    ///
    /// 1. the rows have an entry, and the same columns in the same places;
    /// 2. `fl(b.divisor / a.divisor)` and `fl(a.divisor / b.divisor)` are both finite and
    ///    not 0;
    /// 3. every p_j and every q_j is finite and not 0;
    /// 4. for every entry j:   `|p_j − q_j| + lost ≤ fl(ε·min(|p_j|, |q_j|))`,   with
    ///    `lost` = 0 where p_j and q_j are both normal doubles and 2·h otherwise
    ///    (h = `Double.leastNonzeroMagnitude`, 2⁻¹⁰⁷⁴); the difference, the sum and the
    ///    product each computed in doubles. Where both are normal nothing is added: the
    ///    comparison is `|p_j − q_j| ≤ fl(ε·min(|p_j|, |q_j|))` as it was before the
    ///    repair of 2026-12-13, bit for bit.
    ///
    /// Every condition reads the same whichever row is called a, so `(a, b)` answers
    /// exactly when `(b, a)` does; the two answers are the two quotients of 2.
    ///
    /// Why this is "the ratio is constant to 1e-10 relative". The ratio of entry j is
    /// b_j/a_j = λ·q_j/p_j, so 4 says that every entry's ratio is within ε of the first
    /// entry's, λ, measured from either row: `|b_j − λ·a_j| ≤ ε·|b_j|` and
    /// `|a_j − b_j/λ| ≤ ε·|a_j|` both follow, up to the rounding of the quotients. The
    /// first is the hypothesis of `dot_tolerance` with row b removed, the second with row
    /// a removed: whichever of the two a merge keeps, the other is within
    /// ε·Σ|its entries|·|x_j| of the kept row's multiple. (With `max` in place of `min`
    /// only one of the two would be certain; the two forms differ by ε² relative.)
    ///
    /// Why 2 and 3 are there. A row with an entry that is not finite, a quotient that
    /// overflowed or underflowed (`1e200/1e-200`, `1e-200/1e200`) and a ratio that did
    /// (rows (1e-200) and (1e200) of one column: λ = 1e400) are no pair: nothing could be
    /// merged with a λ that is ∞ or 0. Both quotients are asked for so that the answer does
    /// not depend on the order of the rows where one of them is the smallest double. So a
    /// row can fail to be a multiple of itself: (1e200, 1e-200) is not.
    ///
    /// "Up to the rounding of the quotients" is a relative 2⁻⁵³ per quotient where the
    /// values are normal doubles, nothing beside ε. Below the normal range it is not: a
    /// value below 2⁻¹⁰²² is a whole number of h and lies within h/2 of the exact quotient
    /// of its entries, whatever its size, so two quotients that are far out of ratio can
    /// be the same double ((1e308, 1e-15) and (1e308, 1.2e-15) both have 2h as their
    /// second value). That is why `lost` is there (the critical finding of the closing
    /// review of group PRE-13, repaired on 2026-12-13): the h/2 of each value, doubled, is
    /// charged to the difference before it is compared. What is proved
    /// (`DuplicateRowsQuotientError.lean`, over the rationals): an entry that 4 accepts
    /// has its exact quotients within ε of one another from either side
    /// (`repaired_sound`), which gives the two inequalities above for the exact ratio
    /// (`entries_of_q`, `entries_of_p`); the comparison without `lost` did not
    /// (`as_built_not_sound`); and a value below the smallest normal double M beside one
    /// of 2M or more is refused by its size (`mixed_refused`). The sum in 4 is exact
    /// wherever it can decide: both values below 2M are whole numbers of h, and beside a
    /// value of 2M or more the difference alone is above the right side.
    ///
    /// What it costs (`cost_refuses`, `cost_accepts`): an exact multiple whose normalized
    /// value is below about 7.4e-314 (1.5·10¹⁰ h) is no longer paired, since the right side
    /// is then below 2h; above about 1.24e-313 (2.5·10¹⁰ h) it is, the two values of an
    /// exact multiple being at most h apart. Between the two it depends on whether they
    /// are the same double. Such rows are missed, which is safe; reading the entries
    /// themselves there is another rule, an open question of specification §13.17 (item 32).
    ///
    /// The relation is not an equivalence: it is reflexive where it answers, symmetric,
    /// and not transitive (`tolProp_not_transitive`: (1, 1) with (1, 1 + 9e-11) and that
    /// with (1, 1 + 1.8e-10) answer, the first with the third does not).
    /// `duplicateRowPairs()` says what it does about that.
    static func ratio(from a: NormalizedRow, to b: NormalizedRow) -> Double? {
        guard !a.columns.isEmpty, a.columns == b.columns else { return nil }
        let ratio = b.divisor / a.divisor
        let inverse = a.divisor / b.divisor
        guard ratio.isFinite, ratio != 0, inverse.isFinite, inverse != 0 else { return nil }
        for j in a.values.indices {
            let p = a.values[j]
            let q = b.values[j]
            guard p.isFinite, p != 0, q.isFinite, q != 0 else { return nil }
            let allowed = duplicateRatioTolerance * Swift.min(Swift.abs(p), Swift.abs(q))
            if p.isNormal && q.isNormal {
                // Both quotients carry a relative rounding of 2⁻⁵³: nothing is charged.
                guard Swift.abs(p - q) <= allowed else { return nil }
            } else {
                // A value below the normal range is within h/2 of its exact quotient, not
                // within 2⁻⁵³ of itself: the two halves, doubled, are charged to the difference.
                let lost = 2 * Double.leastNonzeroMagnitude
                guard Swift.abs(p - q) + lost <= allowed else { return nil }
            }
        }
        return ratio
    }

    // MARK: - Every pair (PRE-13.4)

    /// The duplicate rows of the working problem (PRE-13.4): for each row that is a
    /// multiple of an earlier one, the earlier row `kept`, the row itself `removed` and
    /// `ratio` = λ with `a_removed = λ·a_kept`, in ascending order of `removed`. Nothing
    /// is removed or recorded here: the names say what the merge (PRE-14) does with a pair.
    ///
    /// How. The active rows are visited in ascending index. Each has a key
    /// (`key(of:)`), and a bucket per key holds, in ascending order, the rows of that key
    /// that were kept. A row is compared with the kept rows of its bucket in that order
    /// (`ratio(from:to:)`, the kept row first) and is paired with the first it is a
    /// multiple of; a row that is a multiple of none becomes a kept row of its bucket. So
    /// `kept < removed` in every pair, a row is `removed` at most once, and no row is both
    /// `kept` in one pair and `removed` in another.
    ///
    /// Skipped: a row that is not active; a row without an active entry; and a row that
    /// can be a multiple of nothing, itself included, because its first entry or one of
    /// its normalized values is not finite or is 0 (`canPair(_:)`). Skipping the last
    /// kind changes no pair, since every comparison with such a row answers `nil`; it only
    /// keeps rows out of the buckets that would be compared and refused each time.
    ///
    /// What the result depends on, because the tolerant relation is not an equivalence
    /// and the key is not a function of the class of a row:
    ///
    /// - Rows are compared with kept rows only, never with removed ones. Being a multiple
    ///   within the tolerance is not transitive (`tolProp_not_transitive`), so two rows
    ///   paired with one kept row are multiples of it, and of one another only to twice
    ///   the tolerance; and a row that is a multiple of a removed row but not of the row
    ///   that one was removed for is kept. With A = (1, 1), B = (1, 1 + 9e-11),
    ///   C = (1, 1 + 1.8e-10) in this order, B is paired with A and C is kept; in the order
    ///   B, A, C both A and C are paired with B. The order is the ascending row index, and
    ///   the first kept row that answers wins: the result is a function of the problem.
    /// - Rows with different keys are never compared. Multiples of one another whose
    ///   normalized values round to different 30 bits (the header has such a pair) are
    ///   both kept: a duplicate that is missed, never a pair that is none.
    ///
    /// The buckets are a dictionary that is only ever read by key and written by key: it
    /// is never iterated, so the result does not depend on its order, and the pairs come
    /// out in the order the rows are visited.
    ///
    /// The cost. Every active row is normalized and hashed once: O(z), with two arrays of
    /// the row's length allocated per row. A comparison normalizes the kept row again and
    /// walks both: O(row length). With keys that spread, a row meets about one kept row,
    /// the one it is a multiple of, and the whole is O(z + m) expected (§7.4). The worst
    /// case is many rows of one key that are not multiples of one another: r such rows of
    /// length L cost r·(r − 1)/2 comparisons, O(r²·L). That takes rows of one pattern whose
    /// normalized values agree to 30 bits (9.3e-10 relative) and not to the tolerance
    /// (1e-10), entry by entry: near-duplicates in a narrow band, or rows built to collide.
    /// There is no cap on the comparisons of a bucket.
    func duplicateRowPairs() -> [(kept: Int, removed: Int, ratio: Double)] {
        var pairs: [(kept: Int, removed: Int, ratio: Double)] = []
        var buckets: [UInt64: [Int]] = [:]
        for i in 0..<lp.m where rowActive[i] {
            let row = normalizedRow(row: i)
            guard Self.canPair(row) else { continue }
            let key = Self.key(of: row)
            var paired = false
            for kept in buckets[key] ?? [] {
                guard let ratio = Self.ratio(from: normalizedRow(row: kept), to: row) else { continue }
                pairs.append((kept: kept, removed: i, ratio: ratio))
                paired = true
                break
            }
            if !paired { buckets[key, default: []].append(i) }
        }
        return pairs
    }

    /// Whether a normalized row can be a multiple of any row: it has an entry, its divisor
    /// is finite and not 0, and so is every value. Exactly the rows that
    /// `ratio(from:to:)` answers for when they are compared with themselves; for any other
    /// row it answers `nil` whatever the second row is.
    static func canPair(_ row: NormalizedRow) -> Bool {
        guard !row.columns.isEmpty, row.divisor.isFinite, row.divisor != 0 else { return false }
        return row.values.allSatisfy { $0.isFinite && $0 != 0 }
    }

    // MARK: - The merged range (PRE-14.1)

    /// The ends the kept row of a pair would have after the merge, as
    /// `mergedRange(kept:removed:ratio:)` computes them. Numbers only: nothing is written.
    struct MergedRange: Sendable, Equatable {
        /// The larger of the two lower ends, in the kept row's units.
        var lower: Double
        /// The smaller of the two upper ends, in the kept row's units.
        var upper: Double
        /// Whether `lower` is the removed row's end: it is strictly above the kept row's.
        /// A tie keeps the kept row's end, and this is false.
        var lowerFromRemoved: Bool
        /// Whether `upper` is the removed row's end: it is strictly below the kept row's.
        var upperFromRemoved: Bool
        /// By how much the ends cross, `lower − upper` as computed where `lower > upper`,
        /// and 0 where they do not cross.
        var gap: Double

        /// The range with the removed row's end moved onto the kept row's end, where the
        /// ends cross and came one from each row: an equality at the kept row's end, the
        /// flags as they were, the gap 0. That is what two equalities become whose ends
        /// differ by the rounding of the quotient (`fl(fl(3·0.1)/3)` is not 0.1). Whether
        /// a crossing is small enough for this is the caller's to judge (PRE-14.2); a
        /// range that does not cross, and one whose crossing ends are both of one row
        /// (that row is crossed in itself), come back as they are.
        func movedOntoTheKeptEnd() -> MergedRange {
            guard gap > 0, lowerFromRemoved != upperFromRemoved else { return self }
            var moved = self
            if lowerFromRemoved { moved.lower = upper } else { moved.upper = lower }
            moved.gap = 0
            return moved
        }
    }

    /// The intersection of the ranges of a pair (PRE-14.1): row `removed` is `ratio` times
    /// row `kept`, so it says `rl_k/λ ≤ a_iᵀx ≤ ru_k/λ` for λ > 0 and
    /// `ru_k/λ ≤ a_iᵀx ≤ rl_k/λ` for λ < 0 (`side_pos_lower`, `side_pos_upper`,
    /// `side_neg_lower`, `side_neg_upper` in `DuplicateRowsMerge.lean`), and both rows hold
    /// exactly when `a_iᵀx` lies between the larger lower end and the smaller upper end
    /// (`merge_pos`, `merge_neg`). Those statements are over the rationals and for a pair
    /// that is an exact multiple; what a pair within the detection's tolerance adds is
    /// PRE-14.2's to judge.
    ///
    /// In doubles. `rl`, `ru` are read as stored: they are shifted by the removed columns
    /// already. Each end of the removed row is the plain quotient, within one rounding of
    /// the exact end (not rounded outward: that would make a range of an equality); an
    /// infinite end stays infinite, with the sign the division gives it. The comparisons
    /// are exact, and a tie keeps the kept row's end. Not proved and not asked here: that
    /// the row's own ends do not cross (`rl ≤ ru`), and that a quotient of finite numbers
    /// is finite; the caller looks at both.
    ///
    /// `movedOut` is for a pair that is a near multiple and not a rounded one: what
    /// `movedOut(deviation:ratio:)` gives, E/|λ| in the kept row's units. A removed row
    /// `b` with `|bᵀx − λ·a_iᵀx| ≤ E` over the box that asks `bᵀx ≤ U` says
    /// `a_iᵀx ≤ (U + E)/λ` there and no less (`relaxed_upper_pos` and its three siblings
    /// in `DuplicateRowsCrossedEnds.lean`), so each finite end of the removed row is moved
    /// out by that much, every step rounded away from the row: the end as stored is not
    /// inside the exact one (0 of 200,000 in `exact-crossed-ends.py`). The plain quotient
    /// would be an end the removed row does not imply: a later verdict on it, of this rule
    /// or of another, called a problem with a point infeasible (the chain of the review of
    /// PRE-14.5). With 0, the default, nothing moves.
    ///
    /// Reads, changes nothing. O(1).
    ///
    /// - Precondition: `ratio` is finite and not 0, as `duplicateRowPairs()` returns it.
    func mergedRange(kept: Int, removed: Int, ratio: Double, movedOut: Double = 0) -> MergedRange {
        let fromLower = rl[removed] / ratio
        let fromUpper = ru[removed] / ratio
        // A negative ratio turns the row round: its upper bound makes the lower end.
        var removedLower = ratio > 0 ? fromLower : fromUpper
        var removedUpper = ratio > 0 ? fromUpper : fromLower
        if movedOut > 0 {
            if removedLower.isFinite { removedLower = (removedLower.nextDown - movedOut).nextDown }
            if removedUpper.isFinite { removedUpper = (removedUpper.nextUp + movedOut).nextUp }
        }
        let lowerFromRemoved = removedLower > rl[kept]
        let upperFromRemoved = removedUpper < ru[kept]
        let lower = lowerFromRemoved ? removedLower : rl[kept]
        let upper = upperFromRemoved ? removedUpper : ru[kept]
        return MergedRange(
            lower: lower, upper: upper, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved,
            gap: lower > upper ? lower - upper : 0)
    }

    // MARK: - The reduction (PRE-14.2)

    /// How many rounding units (2⁻⁵³) of `|a_kj|` the residual of an entry may have for a
    /// pair to be a rounded multiple: 4. Proved (`rounded_multiple` in
    /// `DuplicateRowsMerge.lean`): a row `fl(λ0·a)`, with λ taken as the quotient of the
    /// first entries, has every exact residual within 4 units; measured at most 2.77.
    static let duplicateResidualUnits = CoreConstants.duplicateRowResidualUnits

    /// The smallest magnitude of an entry of a pair that the merge judges: 2⁻⁹⁶⁹. From it
    /// on the fused residual is the exact residual rounded once, and is 0 exactly when
    /// the residual is 0 (exact arithmetic, `exact-merge.py` part 1: 0 mismatches; an
    /// argument and a measurement, not in Lean).
    static let duplicateSmallestEntry = CoreConstants.duplicateRowSmallestEntry

    /// The active entries of row `row` as the detection reads them (`normalizedRow(row:)`):
    /// column active, stored value not 0, sorted by column, and by position among the
    /// entries of one column. The values as stored, not divided.
    func activeEntries(row: Int) -> [(column: Int32, value: Double)] {
        let stored = self.entries(ofRow: row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(stored.count)
        var ascending = true
        for entry in stored {
            let column = entry.column
            let value = entry.value
            guard columnActive[Int(column)], value != 0 else { continue }
            if let last = entries.last, last.column > column { ascending = false }
            entries.append((column, value))
        }
        guard !ascending else { return entries }
        let order = entries.indices.sorted {
            entries[$0].column != entries[$1].column ? entries[$0].column < entries[$1].column : $0 < $1
        }
        return order.map { entries[$0] }
    }

    /// How far row `removed` is from `ratio` times row `kept`, entry by entry, or `nil`
    /// where the pair cannot be judged: the two rows do not have the same columns in the
    /// same places, or an entry of either is below `duplicateSmallestEntry` in magnitude
    /// or is not a number.
    ///
    /// For each entry j the residual `r_j = fl(λ·a_ij − a_kj)`, one rounding, by a fused
    /// product. `rounded`: every `|r_j| ≤ duplicateResidualUnits·2⁻⁵³·|a_kj|` (the right
    /// side is exact: a power of two times an entry of 2⁻⁹⁶⁹ or more). `deviation`:
    /// `E = Σ_j |r_j|·max(|xl_j|, |xu_j|)`, summed in doubles in column order; an entry
    /// with `r_j = 0` adds nothing whatever its bounds, so `0·∞` is never formed, and one
    /// with a residual and no finite bound makes E infinite.
    ///
    /// What E is (`box_deviation`): over the working bounds, `|λ·a_iᵀx − a_kᵀx| ≤ E` in
    /// exact arithmetic with exact residuals. As computed, the exact sum was at most
    /// (1 + 3.4e-16)·E on 20,000 pairs (`exact-merge.py` part 2): measured, not proved.
    /// O(the two rows), two arrays.
    func mergeResiduals(kept: Int, removed: Int, ratio: Double) -> (rounded: Bool, deviation: Double)? {
        let a = activeEntries(row: kept)
        let b = activeEntries(row: removed)
        guard !a.isEmpty, a.count == b.count else { return nil }
        let allowed = Self.duplicateResidualUnits * (Double.ulpOfOne / 2)
        var rounded = true
        var deviation = 0.0
        for p in a.indices {
            guard a[p].column == b[p].column else { return nil }
            let entry = a[p].value
            let multiple = b[p].value
            guard Swift.abs(entry) >= Self.duplicateSmallestEntry, Swift.abs(multiple) >= Self.duplicateSmallestEntry
            else { return nil }
            let residual = Swift.abs((-multiple).addingProduct(ratio, entry))
            if residual == 0 { continue }
            if !(residual <= allowed * Swift.abs(multiple)) { rounded = false }
            let j = Int(a[p].column)
            deviation += residual * Swift.max(Swift.abs(xl[j]), Swift.abs(xu[j]))
        }
        return (rounded, deviation)
    }

    /// What each end of a near multiple is moved out by, in the kept row's units: E/|λ|,
    /// a little more than computed. E is a sum of products in doubles and the quotient
    /// rounds once: the factor 1 + 2⁻³⁰ is far above what either can lose (the exact sum
    /// was at most (1 + 3.4e-16) times the computed one on 20,000 pairs). 0 for E = 0;
    /// `+∞` where the quotient overflows, and then no end of the removed row is taken.
    static func movedOut(deviation: Double, ratio: Double) -> Double {
        (deviation / Swift.abs(ratio)) * (1 + 0x1p-30)
    }

    /// A bound on the distance of an end that the kept row takes from the removed row
    /// from the exact end it stands for, in the kept row's units: the sum of
    ///
    /// - what the quotient `fl(bound/ratio)` rounds away, `|fl(bound/ratio)·ratio − bound|`
    ///   over `|ratio|`. The remainder of a division is a double and a fused product gives
    ///   it; where `|bound|` is below `exactRemainderFloor` the fused product may round it,
    ///   and the least positive double is added, as `substitute` does for its products;
    /// - `record`, the removed row's own rounding number of that bound, over `|ratio|`.
    ///
    /// Each part that is not 0 and each sum is rounded up, so the result is not below the
    /// sum of the two. 0 where both are (λ = 2 and exact bounds add nothing); `+∞`
    /// where the removed row's number is. Not covered: a quotient below the normal range,
    /// whose remainder the fused product may round by more than the amount added.
    ///
    /// An end that was moved onto the kept row's end where the ends crossed gets this
    /// number too, and the amount of the move is not added to it: the moved end lies
    /// outside the removed row's own end, so the removed row implies it with the rounding
    /// of its own end (`moved_lower_end_is_implied`, `moved_upper_end_is_implied` in
    /// `DuplicateRowsMovedEnd.lean`). Until 2026-12-14 the move was added, and a rule that
    /// reads an end outward by its rounding number read it a second gap further out:
    /// `x + y = 1` with `x + y = 1 + 9e-8` came back at 1 − 9e-8, the second row missed
    /// by 1.8e-7 (`the_move_as_a_rounding_number_doubles_the_gap`).
    static func mergedEndRounding(bound: Double, ratio: Double, record: Double) -> Double {
        let quotient = bound / ratio
        var remainder = Swift.abs((-bound).addingProduct(quotient, ratio))
        if Swift.abs(bound) < exactRemainderFloor && bound != 0 { remainder += Double.leastNonzeroMagnitude }
        var total = 0.0
        func add(_ part: Double) {
            if part != 0 { total = (total + part.nextUp).nextUp }
        }
        add(remainder / Swift.abs(ratio))
        add(record / Swift.abs(ratio))
        return total
    }

    /// Rule P7, the reduction (PRE-14.2): every pair of `duplicateRowPairs()`, in the order
    /// returned, that passes the merge test is merged: the kept row takes the tighter end
    /// on each side and the removed row leaves the problem. Returns the reason of an
    /// infeasible result, or `nil`.
    ///
    /// 1. **The merge test** (`mergeResiduals(kept:removed:ratio:)`). A pair of the
    ///    detection is a multiple only to 1e-10, and the merged row then says something
    ///    else than the removed one, by `Σ_j r_j·x_j` (`dev_eq_sum`). A pair is merged when
    ///    it is a **rounded multiple** (every residual within 4 rounding units of its
    ///    entry, whatever the bounds), or a **near multiple inside its box**
    ///    (`2·E ≤ removalTolerance(row: removed)`). Any other pair is left: both rows stay
    ///    and nothing is recorded, and no verdict is given on it either. The ends a near
    ///    multiple gives are moved out by E/|λ| (`mergedRange(kept:removed:ratio:movedOut:)`):
    ///    the merged row is then implied by the two rows, and a point of it is within 2·E
    ///    of the removed row (`merged_point_lower_pos` and its three siblings), which is
    ///    why the test asks for twice E. What a merge means for the removed row otherwise
    ///    (`removed_lower_pos` and its three siblings): a point within τ of the merged row
    ///    is within `|λ|·τ + E` of the removed row; for a rounded multiple within
    ///    `|λ|·τ + 4·2⁻⁵³·Σ|a_kj|·|x_j|` (`residual_deviation`), which has no bound where
    ///    a column has none (specification §13.17 item 33). The ends of a rounded multiple
    ///    are not moved out: it is read as the same row, and its E is counted in this
    ///    rule's verdict on the pair and nowhere else.
    /// 2. **Rows this rule leaves alone:** a pair of which a row has its own ends crossed
    ///    (`rl > ru`, or a NaN: another check's), and a pair in which an end the kept row
    ///    would take is not finite (a quotient that overflowed).
    /// 3. **Where the ends cross** by a gap g (then one end is of each row), one of three:
    ///    - **the move:** with g within the kept row's tolerance (the feasibility tolerance
    ///      times the smaller of 1 and its largest coefficient) and `|λ|·g` (plus 2·E for a
    ///      near multiple) within `removalTolerance(row: removed)`, the removed row's end is
    ///      moved onto the kept row's and the merged row is an equality there. The kept
    ///      row's end stays, and the rows merged into it before lose nothing: what the row
    ///      stands for (`largestMultiple`) is asked of the removed row alone. Both rows
    ///      then hold within their own removal tolerance at its points
    ///      (`moved_lower_pos` and its three siblings), and the moved end carries the
    ///      rounding number of the removed row's own end, not the gap
    ///      (`mergedEndRounding`). The wide tolerance of a verdict
    ///      does not move an end: `−1e6 ≤ x + y ≤ 0` with `x + y ≥ 0.09` came back as
    ///      `x + y = 0` (`wide_move_breaks_the_removed_row`), and a gap of 9e-8 is 9e-5 in
    ///      a removed row a thousand times the kept one;
    ///    - **the verdict:** the run is infeasible where g is beyond the verdict's
    ///      tolerance in both rows' units, `max(rowMagnitudeTolerance(row: kept),
    ///      rowMagnitudeTolerance(row: removed)/|λ|)`, by more than what the crossed ends
    ///      carry: E/|λ| of a rounded multiple, which must be finite, and the rounding
    ///      numbers of the two ends. Then a point of the box that satisfies one row breaks
    ///      the other by more than its tolerance (`verdict_lower_pos` and its three
    ///      siblings). The kept row's units alone are not enough
    ///      (`kept_units_alone_not_enough`): `1000x + 1000y ≥ 9e-5` with `x + y ≤ 0` has
    ///      a gap of 9e-5 there and a point within 9e-8 of both rows. On rows of one scale
    ///      this is the verdict of HiGHS's presolve (288 of 288 runs); on rows of two
    ///      scales HiGHS reads the gap in the units of the row it keeps, and its answer
    ///      changes with the order of the rows;
    ///    - **otherwise** the pair is left: both rows stay, nothing is recorded, and the
    ///      rules and the solve that follow judge it.
    /// 4. **The merge.** An end taken from the removed row is written through
    ///    `tighten(row:side:to:rounding:)` with `mergedEndRounding(…)`. The removed row
    ///    goes as a redundant row does: `rowActive` false, `columnCount` of each of its
    ///    active columns one less, its activity not read again. A removed row larger than the
    ///    kept one, by itself or through a row merged into it before, is remembered with the
    ///    kept one (`largestMultiple`): a rule that lets the kept row go lets it go too. The
    ///    step is `.duplicateRow(kept:removed:ratio:lowerFromRemoved:upperFromRemoved:)`.
    ///
    /// Several multiples of one row are merged into it one after another, each against
    /// the kept row's entries and the ends it has by then. One firing of `.duplicateRows`
    /// is one row removed. No column bound changes. What the rule rests on, as P2 does: E
    /// is taken over the working bounds as they are now, and holds while they only tighten
    /// (`PresolveRules+RedundantRows.swift` has the one exception, the midpoint of bounds
    /// crossed by noise).
    ///
    /// - Gate: `rules` holds `.duplicateRows`, and rows may be removed (mode `.full`).
    ///
    /// The cost of `duplicateRowPairs()`, once per pass, and O(the two rows) per pair.
    mutating func duplicateRows() -> String? {
        guard removing, rules.contains(.duplicateRows) else { return nil }
        for pair in duplicateRowPairs() {
            let kept = pair.kept
            let removed = pair.removed
            let ratio = pair.ratio
            guard rowActive[kept], rowActive[removed] else { continue }
            // 1. The merge test.
            guard let residuals = mergeResiduals(kept: kept, removed: removed, ratio: ratio) else { continue }
            let removedAllows = removalTolerance(row: removed)
            guard residuals.rounded || 2 * residuals.deviation <= removedAllows else { continue }
            // 2. A row crossed in itself, an end that is not finite: not this rule's.
            guard rl[kept] <= ru[kept], rl[removed] <= ru[removed] else { continue }
            let movedOut = residuals.rounded ? 0 : Self.movedOut(deviation: residuals.deviation, ratio: ratio)
            var range = mergedRange(kept: kept, removed: removed, ratio: ratio, movedOut: movedOut)
            guard !range.lowerFromRemoved || range.lower.isFinite, !range.upperFromRemoved || range.upper.isFinite
            else { continue }
            // 3. Where the ends cross: the move, the verdict, or both rows left.
            let gap = range.gap
            if gap > 0 {
                let scale = Swift.abs(ratio)
                let inTheRemovedRow = scale * gap + (residuals.rounded ? 0 : 2 * residuals.deviation)
                // (The kept row in its own units: neither its end nor the rows behind it move.)
                let keptAllows = feasibility * Swift.min(1.0, largestMagnitude(row: kept))
                guard gap <= keptAllows, inTheRemovedRow <= removedAllows else {
                    // What the two crossed ends carry, in the kept row's units: the rounding
                    // number of the kept row's end, and for the removed row's end what its
                    // quotient rounded away and its own number.
                    var carried = residuals.rounded ? residuals.deviation / scale : 0
                    func add(_ part: Double) {
                        if part != 0 { carried = (carried + part).nextUp }
                    }
                    add(
                        range.lowerFromRemoved
                            ? Self.mergedEndRounding(
                                bound: ratio > 0 ? rl[removed] : ru[removed], ratio: ratio,
                                record: ratio > 0 ? rlRounding[removed] : ruRounding[removed])
                            : rlRounding[kept])
                    add(
                        range.upperFromRemoved
                            ? Self.mergedEndRounding(
                                bound: ratio > 0 ? ru[removed] : rl[removed], ratio: ratio,
                                record: ratio > 0 ? ruRounding[removed] : rlRounding[removed])
                            : ruRounding[kept])
                    let allowed = Swift.max(rowMagnitudeTolerance(row: kept), rowMagnitudeTolerance(row: removed) / scale)
                    let threshold = (allowed + carried).nextUp
                    if threshold.isFinite && gap.nextDown > threshold {
                        return "rows \(lp.names.row(kept)) and \(lp.names.row(removed)) are multiples of one another "
                            + "(factor \(ratio)) and their ranges do not meet: \(rl[kept]) to \(ru[kept]) and "
                            + "\(rl[removed]) to \(ru[removed]), a gap of \(gap) in the units of \(lp.names.row(kept))"
                    }
                    continue
                }
                range = range.movedOntoTheKeptEnd()
            }
            // 4. The merge. An end that was moved keeps the rounding number of the removed
            // row's own end, as one that was not: the move took it outward.
            if range.lowerFromRemoved {
                let rounding = Self.mergedEndRounding(
                    bound: ratio > 0 ? rl[removed] : ru[removed], ratio: ratio,
                    record: ratio > 0 ? rlRounding[removed] : ruRounding[removed])
                tighten(row: kept, side: .lower, to: range.lower, rounding: rounding)
            }
            if range.upperFromRemoved {
                let rounding = Self.mergedEndRounding(
                    bound: ratio > 0 ? ru[removed] : rl[removed], ratio: ratio,
                    record: ratio > 0 ? ruRounding[removed] : rlRounding[removed])
                tighten(row: kept, side: .upper, to: range.upper, rounding: rounding)
            }
            let multiple = Swift.abs(ratio) * (largestMultiple[removed] ?? 1)
            if multiple > largestMultiple[kept] ?? 1 { largestMultiple[kept] = multiple }
            rowActive[removed] = false
            for entry in entries(ofRow: removed) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
            record(
                .duplicateRow(
                    kept: kept, removed: removed, ratio: ratio, lowerFromRemoved: range.lowerFromRemoved,
                    upperFromRemoved: range.upperFromRemoved),
                rule: .duplicateRows)
            changed = true
        }
        return nil
    }
}
