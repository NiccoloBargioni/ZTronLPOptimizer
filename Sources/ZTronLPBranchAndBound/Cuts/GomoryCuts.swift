// Gomory mixed-integer cuts: from a tableau row to the cut in shifted variables
// (specification v0.2 §6.5).

import ZTronLPCore

/// The steps from a tableau row to a Gomory mixed-integer cut (§6.5).
///
/// **Validity.** A cut is an inequality that every integer-feasible point of the problem
/// satisfies. Each function here is one link of the derivation and says what it assumes and
/// what it guarantees toward that. A link that cannot give its guarantee returns `nil`: a row
/// without a cut is always valid, a cut from a doubtful number is not.
enum GomoryCuts {
    /// §6.5: the smallest fraction f₀ of a row's right-hand side a cut is derived from.
    /// The coefficients of the cut are entries of the tableau row divided by f₀ (`f / f₀` and
    /// `a′ / f₀`, §6.5 step 3): below this fraction the division multiplies the rounding
    /// errors of the row by more than 100 and spreads the cut's coefficients as far, and a
    /// right-hand side that close to an integer is as likely an integer with noise on it,
    /// where there is nothing to cut off.
    static let minFraction = BranchAndBoundConstants.minFraction

    /// §6.5: the largest such fraction. The same reason at the other end: the other half of
    /// the coefficients is divided by 1 − f₀ (`(1 − f) / (1 − f₀)` and `−a′ / (1 − f₀)`).
    static let maxFraction = BranchAndBoundConstants.maxFraction

    /// The two ends of the range are compared with this allowance. Not a tolerance of §6.5:
    /// it is what makes the range closed for values as they are stored. Neither end is a
    /// double, and a value written `k.01` is the double nearest to it, up to half a unit in
    /// the last place of `k` away; its fraction, which the subtraction gives exactly, is that
    /// far from the double 0.01, on either side: `2.01 − 2` is `0.01 − 2.1e-16`, below the
    /// double 0.01, and `2.99 − 2` is `0.99 + 2.1e-16`. Compared without an allowance, the
    /// ends would be in the range for some integer parts and out for others. 1e-9 covers that
    /// half unit for every value below 2²⁴ (16 million) in magnitude; for a larger one an end
    /// is in or out by its integer part again, which costs or keeps a row and nothing else
    /// (the fraction that comes back is the one the value has). It moves the purpose of the
    /// range by nothing: 1 / f₀ and 1 / (1 − f₀) stay below 100.0001 (they are at most
    /// 100 / (1 − 1e-7), up to the rounding of the two comparisons).
    static let fractionSlack = BranchAndBoundConstants.fractionSlack

    /// The fraction f₀ = value − ⌊value⌋ of the right-hand side of a row, or `nil` when no
    /// cut is to be derived from it: `value` is NaN or infinite, or f₀ lies outside
    /// [`minFraction`, `maxFraction`] by more than `fractionSlack`. O(1).
    ///
    /// **Assumes** nothing about `value`: every double has an answer. What it cannot know is
    /// what the number is. For a cut, the caller passes the right-hand side x̄ of the shifted
    /// row (§6.5 step 2: computed from the bounds the statuses name); the coordinate of the
    /// engine's point serves for ranking rows and gives an invalid cut if its fraction is used
    /// as f₀. The fraction is that of the double given: an x̄ of large magnitude carries an
    /// absolute error of its own, which this function does not see.
    ///
    /// **Guarantees**, for a result f₀ that is not `nil`:
    /// - f₀ is the fraction of `value`, measured from the floor (−2.25 gives 0.75, not 0.25 or
    ///   −0.25), and nothing else: never clamped to the range and never rounded to an end,
    ///   because the γ of §6.5 step 3 are valid for the true fraction only. A value the slack
    ///   keeps comes back with the fraction it has (2.01 gives `2.01 − 2`, not 0.01). The
    ///   floor is exact, and so is the subtraction for `value ≥ 0` and for `value ≤ −0.5`
    ///   (the two operands are within a factor of two of each other: Sterbenz); for a value in
    ///   (−0.5, 0) the fraction is `1 + value` rounded to nearest, at most 2⁻⁵⁴ off. That
    ///   rounding is in no error term of the shift: what derives the cut adds 2⁻⁵⁴ to the
    ///   error of the right-hand side for a value in that interval (CUT-05.6).
    /// - `minFraction − fractionSlack ≤ f₀ ≤ maxFraction + fractionSlack`: f₀ is finite, and
    ///   f₀ and 1 − f₀, the divisors of step 3, are both positive and above 0.0099999989
    ///   (0.01 − 1e-9, less the rounding of the comparison).
    ///
    /// **Edges, all `nil`.** An integer, and −0.0, has the fraction 0. A value just below an
    /// integer has a fraction just below 1, and a negative value so small that `1 + value`
    /// rounds to 1 (−1e-17) has the computed fraction 1.0: both lie above the range, so 1.0 is
    /// never returned. From 2⁵² on every double is an integer.
    static func gomoryFraction(_ value: Double) -> Double? {
        guard value.isFinite else { return nil }
        let fraction = value - value.rounded(.down)
        // Written so that a NaN could not pass either comparison.
        guard fraction >= minFraction - fractionSlack, fraction <= maxFraction + fractionSlack else { return nil }
        return fraction
    }

    // MARK: The shifted row (§6.5 step 2)

    /// A tableau row as `Tableau.row(ofBasicColumn:)` gives it: the entries ᾱ on the nonbasic
    /// structural columns (by column, each with `error`, the rounding bound e_j of its own dot
    /// product, 0 for a sum shown exact; an entry can be within that bound, or 0 with a bound
    /// that is not) and on the nonbasic logicals (by ROW index); `value`, the coordinate of
    /// the point, which nothing in this file reads; and `rowError`, the error of the row's
    /// equation (`Tableau.rowError(ofBasicColumn:)`).
    typealias TableauRow = (
        structural: [(column: Int32, entry: Double, error: Double)], logical: [(row: Int32, entry: Double)],
        value: Double, rowError: Double
    )

    /// A tableau row in the variables of §6.5 step 2: `x_B + Σ a′_j·t_j = value`, where every
    /// t_j is the distance of a nonbasic column from one of its bounds and so t_j ≥ 0 at every
    /// point within the bounds.
    ///
    /// **What the two errors are for.** `valueError` is what the right-hand side may be off
    /// by, and the cut is relaxed by it: `valueError / min(f₀, 1 − f₀)` comes off the cut's
    /// right-hand side (CUT-06.4), which keeps the cut valid for an error of any size; from
    /// `min(f₀, 1 − f₀)` on nothing would be left of it, and the row gives no cut
    /// (CUT-05.6). No size of error refuses a row before that. Each entry carries
    /// `error`, what its coefficient may be off by, and the coefficient of the cut is to be
    /// raised by it (§6.5 step 3; CUT-05.6 builds that, nothing in the shift does): γ_j
    /// becomes `γ_j + error / min(f₀, 1 − f₀)`. γ as a function of
    /// a′ is continuous (for an integer column also across an integer, where it is 0 on both
    /// sides) and its slope is `1 / f₀` or `−1 / (1 − f₀)`, so
    /// `|γ(a′) − γ(a*)| ≤ |a′ − a*| / min(f₀, 1 − f₀)`: the raised value is at least the γ of
    /// the exact entry a*. And t_j ≥ 0, so a larger coefficient only weakens the cut,
    /// whatever the bounds of the column. No threshold decides what is noise, and no entry
    /// is left out for being small: within its rounding bound is not the same as small, the
    /// bound growing with the cancellation behind an entry and not with the entry.
    struct ShiftedRow: Sendable {
        /// One nonbasic column of the row: at a bound, not fixed, with an entry that the
        /// tableau handed out, however small.
        struct Entry: Sendable, Equatable {
            /// The column of `[A −I]`: a structural column `j < n`, or `n + i` for the logical
            /// of row `i`. One numbering for both kinds, the one of `basis.status` and of
            /// `Tableau.basic`, so that a column says by itself which kind it is (`column < n`)
            /// and the terms of the cut need no second field; back-substitution expands a
            /// logical through row `column − n`.
            var column: Int32
            /// a′_j: ᾱ_j for a column at lower, −ᾱ_j for one at upper. Finite. Zero only for
            /// an entry that cancelled to 0, whose `error` is then not zero; never −0.
            var coefficient: Double
            /// `false`: t_j = x_j − l_j. `true`: t_j = u_j − x_j. For a logical x_j is the row
            /// activity `a_i·x` and the bounds are `rl_i` and `ru_i`.
            var atUpper: Bool
            /// Whether t_j is an integer at every integer-feasible point, which is what the
            /// integer formula of step 3 needs: the column is flagged integer **and** the bound
            /// t_j is measured from is an integer. `false` is always safe: the formula for a
            /// continuous t_j is valid for every t_j ≥ 0, only weaker.
            var isInteger: Bool
            /// e_j, what `coefficient` may be off by: the rounding bound the tableau computed
            /// the entry with, so that the exact a′_j, for the ρ of the row, is within `error`
            /// of `coefficient`. Finite and ≥ 0; 0 for a logical, whose entry is −ρ_i itself,
            /// and for a structural entry whose sum the tableau showed exact. The γ_j of the
            /// cut is to be raised by `error / min(f₀, 1 − f₀)` (CUT-05.6; see `ShiftedRow`).
            var error: Double
        }

        /// The entries, in the order of the row: ascending by `column` for a row of the tableau.
        var entries: [Entry]
        /// The right-hand side x̄ = −Σ ᾱ_j·bound_j over every entry of the tableau row, the
        /// fixed ones included: the value of the basic variable when every nonbasic column is
        /// exactly at the bound its status names. f₀ is the fraction of this number.
        var value: Double
        /// What `value` may be off by as the right-hand side of the row. Three parts, added:
        /// - the sum: with T the number of products `ᾱ_j·bound_j` whose two factors are not
        ///   zero, `T·ulpOfOne·Σ |ᾱ_j·bound_j| + T·2⁻¹⁰⁷⁴`. (T rounded products added one after
        ///   the other are off by at most `γ·Σ |ᾱ_j·bound_j|`, `γ = T·u / (1 − T·u)`,
        ///   `u = ulpOfOne / 2`; the factor 2 covers γ and the rounding inside the sum of
        ///   magnitudes. The second term is for the products below the normal range, each
        ///   off by up to 2⁻¹⁰⁷⁵ whatever its size: one that underflowed to 0 is a term like
        ///   any other, `2⁻⁶⁰⁰·2⁻⁶⁰⁰` is not zero. Only a product with a factor that is zero is
        ///   not counted: it is exactly zero, and adding it is exact.)
        /// - the entries: `Σ e_j·|bound_j|` over the structural entries, the fixed ones
        ///   included, the exact coefficient `ρ·a_j` of the ρ the tableau computed being
        ///   within e_j of the entry. A logical entry is the computed ρ_i and has none.
        /// - the row: the `rowError` of the tableau row, the error of its equation: what the
        ///   terms on the basic columns, which the row does not have, can amount to, each
        ///   basic column weighed by the largest of 1, its value at the tableau's point and
        ///   its finite bounds.
        ///
        /// The first two are bounds: `value` is within their sum of `−Σ c_j·bound_j` taken
        /// with the exact coefficients c_j. The third is one at every point where the basic
        /// columns are within their bounds, when those bounds are finite; a basic column
        /// with an infinite bound is weighed by what is finite, and beyond that the third
        /// part is a defense and not a bound (`Tableau.rowError(ofBasicColumn:)`). CUT-06.4
        /// takes the three together, divided by `min(f₀, 1 − f₀)`, off the right-hand side
        /// of the cut. Finite and ≥ 0, and of any size: the tableau hands out a row with
        /// an error of up to `Tableau.hopelessRowError`.
        ///
        /// **Rounded upward throughout**: every product and every sum in the three parts,
        /// and the sum of the parts (`Tableau.productUpward`, `Tableau.sumUpward`). Since no
        /// size of error refuses a row, this number can be near `min(f₀, 1 − f₀)`, where it
        /// decides whether there is a cut and by how much it is relaxed: a sum to nearest
        /// could come out below what it bounds (0.7 + 0.1 is 0.7999999999999999 to nearest,
        /// and an error of 2⁻¹⁰⁷⁴ at a bound of 0.5 would be 0).
        var valueError: Double
    }

    /// One flag per column of `[A −I]` (`n + m`): whether the column's variable is an integer
    /// at every integer-feasible point. A structural column: whether it is an integer column
    /// of `lp`. A logical: `logicalIsInteger(row:lp:)` of its row.
    ///
    /// **A flag is half of the answer.** It says nothing about the bound the column sits at,
    /// and t_j is an integer only when that bound is one too: `shifted` tests it. What reads
    /// the result of the shift reads `Entry.isInteger`, never a flag alone.
    ///
    /// **The flags hold for the `lp` they were built from**, unscaled: for its matrix and its
    /// integer columns. The separator (CUT-07.2) builds them once for a round, after the
    /// rows of the round before are in the problem, and hands them to `shifted`, not once
    /// per tableau row. Flags of another problem with as many rows and columns would go
    /// unnoticed: only the count is checked. A change of bounds alone does not touch them.
    ///
    /// O(n + m + nnz), each row read once through the transpose.
    ///
    /// - Precondition: `lp.scaling == nil`. A scaled copy keeps its integer columns, but its
    ///   column j is `x_j / s_j`, which is not an integer where `x_j` is, and its
    ///   coefficients are not the integers of the problem.
    static func integerFlags(of lp: CompiledLP) -> [Bool] {
        precondition(lp.scaling == nil, "GomoryCuts: the problem must be the unscaled one")
        var flags = [Bool](repeating: false, count: lp.n + lp.m)
        for j in lp.integerColumns { flags[Int(j)] = true }
        // The structural part is complete here, and the rows read only that part.
        for i in 0..<lp.m { flags[lp.n + i] = logicalIsInteger(row: i, lp: lp, integerColumn: flags) }
        return flags
    }

    /// Whether the logical of row i, `s_i = a_i·x`, is an integer at every integer-feasible
    /// point. `true` when both of these hold, each tested exactly:
    /// - every stored coefficient of the row that is not zero is finite and an integer
    ///   (`a == a.rounded()`);
    /// - each of those coefficients sits on an integer column of `lp`.
    ///
    /// **Exact, not to a tolerance.** With coefficients integral only to within τ, `s_i` is
    /// an integer only to within τ·Σ abs(x_j), and the integer formula invalid by as much: a
    /// coefficient `3 + 1e-10` makes the row continuous. `false` is always safe: the
    /// continuous formula is valid for an integer variable, only weaker.
    ///
    /// **Stored zeros.** A stored coefficient that is zero, of either sign, does not move
    /// `s_i`, whatever its column: it is skipped, on a continuous column too. An empty row
    /// and a row of stored zeros have `s_i = 0`, an integer.
    ///
    /// **The row bounds are no part of it.** Whether `s_i` is an integer does not depend on
    /// them. Whether the shifted variable is one does: `t = s_i − rl_i` or `ru_i − s_i` is an
    /// integer exactly when `s_i` and the bound the status names are, and the other bound
    /// has no part in it. `shifted` tests that bound, after it has made sure it is finite,
    /// and sets `Entry.isInteger`, which is what the formula reads. In `0.5 ≤ 2x + 3y ≤ 7`
    /// the logical is integer here, its entry integer at upper and continuous at lower.
    ///
    /// **Large coefficients.** Every double of magnitude 2⁵³ or more is an integer, and
    /// passes. The flag is about the exact `s_i` of the stored coefficients, an integer at
    /// integer `x`, which is the variable the derivation of the cut uses; that nobody
    /// computes `a_i·x` exactly at that size is the business of whoever evaluates the cut,
    /// not of this flag.
    ///
    /// O(n + length of row i): the row through the transpose, and a mask of the integer
    /// columns. `integerFlags(of:)` builds that mask once for all rows.
    ///
    /// - Precondition: `lp.scaling == nil` and `0 ≤ i < lp.m`. Assumes that `lp.aT` is the
    ///   transpose of `lp.a`, which `CompiledLP` builds itself unless it is handed one.
    static func logicalIsInteger(row i: Int, lp: CompiledLP) -> Bool {
        logicalIsInteger(row: i, lp: lp, integerColumn: lp.integerMask())
    }

    /// `logicalIsInteger(row:lp:)` with the mask handed in: `integerColumn[j]` for `j < n` is
    /// whether column j is an integer column of `lp`; entries past n are not read.
    /// O(length of row i).
    private static func logicalIsInteger(row i: Int, lp: CompiledLP, integerColumn: [Bool]) -> Bool {
        precondition(lp.scaling == nil, "GomoryCuts: the problem must be the unscaled one")
        precondition(i >= 0 && i < lp.m, "GomoryCuts: no such row")
        precondition(integerColumn.count >= lp.n, "GomoryCuts: one flag per structural column")
        for p in lp.aT.range(ofColumn: i) {
            let a = lp.aT.values[p]
            if a == 0 { continue }
            // `isFinite` first: `∞ == ∞.rounded()` holds, and ∞ is no integer.
            guard a.isFinite, a == a.rounded(), integerColumn[Int(lp.aT.rowIndex[p])] else { return false }
        }
        return true
    }

    /// §6.5 step 2: the row `x_B + Σ ᾱ_j·x_j = 0` rewritten as `x_B + Σ a′_j·t_j = x̄`, or `nil`
    /// when the row has no such form.
    ///
    /// For each nonbasic column with an entry, by its status in `basis`:
    /// - `.atLower`: bound l_j, `t_j = x_j − l_j`, `a′_j = ᾱ_j`, since `ᾱ_j·x_j = ᾱ_j·l_j + ᾱ_j·t_j`;
    /// - `.atUpper`: bound u_j, `t_j = u_j − x_j`, `a′_j = −ᾱ_j`, since `ᾱ_j·x_j = ᾱ_j·u_j − ᾱ_j·t_j`;
    /// - `.fixed`: `x_j` is its one value at every feasible point, so `ᾱ_j·x_j` is a constant:
    ///   it goes into `value`, its `e_j·|bound_j|` into `valueError`, and there is no entry
    ///   (its t is 0);
    /// - `.free`: the column can move both ways and has no t ≥ 0: `nil`.
    ///
    /// **Every entry the tableau hands out counts, however small.** One within its rounding
    /// bound, and one that cancelled to 0 with a bound above it, are entries like any other:
    /// at a finite bound they are kept, with their `error`; on a free column, or where the
    /// status names a bound that is infinite or not a number, they give `nil` as a large
    /// entry does. A coefficient that cannot be shown to be zero has no valid place in a cut
    /// on a column without that bound. (Left out there for lying within its rounding bound,
    /// an entry of 6e-6 on an ill-conditioned basis was 0.6 of the cut's right-hand side at
    /// x_j = 1000.) Only an entry that is exactly zero with the bound zero is skipped,
    /// whatever its status: `0·x_j` is not in the row, and the tableau does not hand it out.
    ///
    /// The bounds of a logical are those of its row, on the activity `s_i = a_i·x`. `value` is
    /// `−Σ ᾱ_j·bound_j` with the entries as they are, never flipped, summed in the order of
    /// the row (structural, then logical); `row.value`, the point's coordinate, is not read.
    ///
    /// `nil` as well, each time because no valid row can be written: an entry that is not
    /// finite, or one whose `error` is not finite or is negative; a `rowError` that is not
    /// finite or is negative; `.fixed` on a column whose two bounds differ; an entry on a
    /// column the basis marks basic (the row is not a row of this basis); a `value` or
    /// `valueError` that is not finite (a product overflowed, or their magnitudes did).
    ///
    /// **Assumes** that `row` is a row of the tableau of `basis` on `lp`
    /// (`Tableau.row(ofBasicColumn:)`), so that `x_B + Σ ᾱ_j·x_j = 0` holds at every point with
    /// `s = A·x`, up to the row error the tableau measured (`row.rowError`, of any size
    /// below `Tableau.hopelessRowError`) and the rounding bounds of the entries; that `lp`
    /// is the problem as compiled, not a scaled copy (checked: a scaled column `x_j / s_j`
    /// is not an integer where `x_j` is, and its bounds are scaled); that
    /// the bounds of `lp` hold at every integer-feasible point (global bounds, not a node's);
    /// and that `integer`, when given, is `integerFlags(of: lp)` for this `lp`: a flag that
    /// is `true` for a column that is not integer makes the cut invalid, a `false` one only
    /// weakens it.
    ///
    /// **Guarantees**, for a result that is not `nil`: every t_j is ≥ 0 at every point within
    /// the bounds of `lp`, and every nonbasic column the tableau row has an entry for is
    /// either an entry of the result or fixed. With a*_j the exact coefficient behind an
    /// entry (`±ρ·a_j` for the ρ of the row), `|a′_j − a*_j| ≤ error_j`, and `value` is
    /// within the first two parts of `valueError` of the right-hand side that goes with the
    /// a*_j: also where a product `ᾱ_j·bound_j` or `e_j·|bound_j|` is below the normal range
    /// or underflowed, since such a product is counted as a term that rounded and every
    /// part is rounded upward (`ShiftedRow.valueError`). What is left is the error of the
    /// row's equation, which the third part bounds where the basic columns have finite
    /// bounds. That holds whether or not the point is where the statuses say: a status
    /// only chooses the bound a t is measured from. An entry is flagged integer only when
    /// its t_j is an integer wherever `x_j` is: the column is flagged and the bound is an
    /// integer (`x_j − 0.5` is never one; §6.5 says this for logicals, and it is needed for
    /// structural columns alike).
    ///
    /// Cost: O(entries of the row), and O(n + m + nonzeros of A) more for the flags when
    /// `integer` is `nil`: a caller with more than one row builds them once.
    ///
    /// - Precondition: `lp.scaling == nil`; `basis.status` and `integer` have `n + m` entries;
    ///   the columns and rows of `row` are columns and rows of `lp`.
    static func shifted(row: TableauRow, lp: CompiledLP, basis: Basis, integer: [Bool]? = nil) -> ShiftedRow? {
        precondition(lp.scaling == nil, "GomoryCuts: the problem must be the unscaled one")
        let n = lp.n
        let flags = integer ?? integerFlags(of: lp)
        precondition(basis.status.count == n + lp.m, "GomoryCuts: one status per column of [A −I]")
        precondition(flags.count == n + lp.m, "GomoryCuts: one integer flag per column of [A −I]")
        guard row.rowError.isFinite, row.rowError >= 0 else { return nil }
        var entries: [ShiftedRow.Entry] = []
        entries.reserveCapacity(row.structural.count + row.logical.count)
        var value = 0.0         // −Σ ᾱ·bound
        var magnitude = 0.0     // Σ |ᾱ·bound|, upward
        var terms = 0           // the products whose two factors are not zero
        var entryError = 0.0    // Σ e·|bound| over the structural entries, upward
        /// Takes the entry of one column of `[A −I]`, with the rounding bound it comes with
        /// (0 for a logical); `false` when it disqualifies the row.
        func take(column: Int, entry: Double, error: Double, lower: Double, upper: Double) -> Bool {
            // First, whatever the status: what is not a number, or not a bound, makes no row.
            // (For an infinite or NaN value this is the plain statement of what the checks
            // below would also refuse: at a finite bound ∞·bound is ∞ or NaN and the last
            // guard sees it. A negative `error` is refused here alone.)
            guard entry.isFinite, error.isFinite, error >= 0 else { return false }
            if entry == 0 && error == 0 { return true }     // exactly zero: `0·x_j` is not in the row
            let status = basis.status[column]
            let bound: Double
            switch status {
            case .atLower: bound = lower
            case .atUpper: bound = upper
            case .fixed:
                guard lower == upper else { return false }
                bound = lower
            case .free, .basic: return false
            }
            // Every entry handed out needs the bound its status names, one within its own
            // rounding bound as well: nothing shows that its coefficient is zero.
            guard bound.isFinite else { return false }
            // A product of two factors that are not zero is a term, also where it underflowed
            // to 0: it rounded, by up to 2⁻¹⁰⁷⁵. One with a zero factor is exactly zero.
            if entry != 0 && bound != 0 {
                let product = entry * bound
                value -= product
                magnitude = Tableau.sumUpward(magnitude, abs(product))
                terms += 1
            }
            entryError = Tableau.sumUpward(entryError, Tableau.productUpward(error, abs(bound)))
            if status != .fixed {
                let atUpper = status == .atUpper
                entries.append(ShiftedRow.Entry(
                    column: Int32(column), coefficient: entry == 0 ? 0 : (atUpper ? -entry : entry), atUpper: atUpper,
                    isInteger: flags[column] && bound == bound.rounded(), error: error))
            }
            return true
        }
        for (k, entry, error) in row.structural {
            let j = Int(k)
            guard take(column: j, entry: entry, error: error, lower: lp.xl[j], upper: lp.xu[j]) else { return nil }
        }
        for (i, entry) in row.logical {
            let r = Int(i)
            guard take(column: n + r, entry: entry, error: 0, lower: lp.rl[r], upper: lp.ru[r]) else { return nil }
        }
        // T·ulp·Σ|ᾱ·bound| + T·2⁻¹⁰⁷⁴, the entries and the row, every step upward. `count·ulp`
        // and `count·2⁻¹⁰⁷⁴` are exact: an integer times a power of two.
        let count = Double(terms)
        let sumError = Tableau.sumUpward(
            Tableau.productUpward(count * Double.ulpOfOne, magnitude), count * Double.leastNonzeroMagnitude)
        let valueError = Tableau.sumUpward(Tableau.sumUpward(sumError, entryError), row.rowError)
        guard value.isFinite, valueError.isFinite else { return nil }
        return ShiftedRow(entries: entries, value: value, valueError: valueError)
    }

    // MARK: The formula (§6.5 step 3)

    /// γ of §6.5 step 3 for an entry whose t_j is an integer: with `f = a′ − ⌊a′⌋`, the
    /// fraction of the coefficient, `f / f₀` when `f ≤ f₀` and `(1 − f) / (1 − f₀)` otherwise.
    /// `nil` when `a` is not finite or `f0` is not strictly between 0 and 1. O(1).
    ///
    /// **Assumes** that t_j is an integer and ≥ 0 at every integer-feasible point, which is
    /// what `ShiftedRow.Entry.isInteger` says: for a t_j that is not, this γ is too small and
    /// the cut invalid (`gamma(continuous:f0:)` is the formula there). And that `a` is the
    /// coefficient a′_j of the shifted row and `f0` the fraction of that row's right-hand
    /// side as `gomoryFraction` returns it, never clamped: the formula is valid for the
    /// fraction the row has and for no other.
    ///
    /// **Guarantees**, for a result γ that is not `nil`:
    /// - 0 ≤ γ ≤ 1, and γ is 0 (never −0) exactly when `a` is an integer: an integer
    ///   coefficient on an integer t_j has no place in the cut, and nothing else is dropped,
    ///   however close to an integer it is. (Never above 1: rounding keeps order, so in the
    ///   first branch the quotient of `f ≤ f0` is at most 1, and in the second the numerator
    ///   is at most the denominator, `1 − f0` rounded.)
    /// - γ is the formula for the doubles `a` and `f0`, to the rounding of its own
    ///   operations and no further: at most 3·2⁻⁵³ of γ, to first order (one rounding each
    ///   for the fraction or its complement, for `1 − f0` and for the division). The
    ///   fraction is exact for `a ≥ 0` and `a ≤ −0.5`; the complement is taken from the
    ///   integer above, `⌈a′⌉ − a′`, which is exact for every `a` outside (0, 0.5). **Not
    ///   `1 − f`:** for an `a` just below an integer f rounds to 1.0 (−1e-17 has the fraction
    ///   `1 − 1e-17`, which is 1.0 in doubles), `1 − f` is 0 and the entry would be dropped,
    ///   short of the formula by `1e-17 / (1 − f₀)`; and before f reaches 1.0 the difference
    ///   has lost its digits (−5·2⁻⁵⁵ would come out a fifth low).
    /// - Two exceptions to the second point. **Below the normal range** the division rounds
    ///   to a multiple of 2⁻¹⁰⁷⁴, by up to half of that, 2⁻¹⁰⁷⁵, which can be a large part of γ:
    ///   `gamma(integer: 0x1p-1074, f0: 0.67)` is 2⁻¹⁰⁷⁴ where the formula gives 1.49·2⁻¹⁰⁷⁴.
    ///   Still not 0. **Across `f0`:** for `a` in (−0.5, 0) the fraction `1 + a` rounds, by at
    ///   most 2⁻⁵⁴. Rounding keeps order, so a fraction at or below `f0` stays there; one
    ///   above it can round onto `f0` itself, and γ is then 1 exactly where the formula
    ///   gives `(1 − f) / (1 − f₀)`, less than 1 by at most `2⁻⁵⁴ / (1 − f₀)` (5.6e-15 at the
    ///   upper end of the range of f₀). That error is upward, which only weakens a cut.
    ///
    /// Nothing is rounded outward here: γ can be below the formula by its rounding, 3·2⁻⁵³
    /// of itself or 2⁻¹⁰⁷⁵. What covers that is said where the cut is put together: the step
    /// to the next double that every γ takes there covers the second, and the relaxation of
    /// the cut the first (CUT-05.6, CUT-06.4).
    static func gamma(integer a: Double, f0: Double) -> Double? {
        // Written so that a NaN `f0` passes neither comparison.
        guard a.isFinite, f0 > 0, f0 < 1 else { return nil }
        let fraction = a - a.rounded(.down)
        if fraction <= f0 { return fraction / f0 }
        return (a.rounded(.up) - a) / (1 - f0)
    }

    /// γ of §6.5 step 3 for an entry whose t_j is continuous, or not known to be an integer:
    /// `a′ / f₀` when `a′ ≥ 0` and `−a′ / (1 − f₀)` otherwise. `nil` when `a` is not finite,
    /// when `f0` is not strictly between 0 and 1, or when the quotient is not finite. O(1).
    ///
    /// **Assumes** that t_j ≥ 0 at every point within the bounds, which every entry of a
    /// `ShiftedRow` has, and nothing about t_j being an integer: this is the formula for
    /// every entry, and `gamma(integer:f0:)` the stronger one that an integer t_j allows.
    /// And that `a` is the coefficient a′_j of the shifted row and `f0` the fraction of that
    /// row's right-hand side as `gomoryFraction` returns it, never clamped.
    ///
    /// **Guarantees**, for a result γ that is not `nil`:
    /// - γ is finite and ≥ 0, and it is 0 (never −0) exactly when `a` is zero, of either
    ///   sign. What is divided is the magnitude of `a`, by a divisor that is above 0 and at
    ///   most 1, so γ ≥ |a|: nothing that is not zero comes out as zero. No fraction is
    ///   taken: a coefficient that is an integer is a coefficient like any other, and γ has
    ///   no upper end (`gamma(continuous: 2, f0: 0.25)` is 8).
    /// - γ is the formula for the doubles `a` and `f0`, to the rounding of its own
    ///   operations: the division, and for a negative `a` the subtraction `1 − f0` before
    ///   it (exact for `f0 ≥ 0.5`). At most 2·2⁻⁵³ of γ, to first order, in either
    ///   direction. Below the normal range the division rounds to a multiple of 2⁻¹⁰⁷⁴, by up
    ///   to 2⁻¹⁰⁷⁵, as in `gamma(integer:f0:)`. The side is never mistaken: the sign of `a` is
    ///   read, not computed.
    ///
    /// **The quotient can overflow**: `a / f0` is above the largest double from an `a` of
    /// 1.8e306 on at `f0 = 0.01`. An infinite coefficient is no coefficient: `nil`, and the
    /// row gives no cut.
    ///
    /// **Not an upper end for the integer γ.** In exact arithmetic the γ of an integer t_j
    /// is at most this one for the same `a`. In doubles it is not, where the fraction of
    /// `a` rounds onto `f0`: for `a = −(0.25).nextDown` at `f0 = 0.75` the integer γ is 1
    /// and this one is 1 − 2⁻⁵³. The difference is at most `2⁻⁵⁴ / (1 − f₀)`. Nothing may
    /// rely on the order of the two.
    ///
    /// Nothing is rounded outward here, as in `gamma(integer:f0:)`. With every γ_j low by at
    /// most 3·2⁻⁵³ of itself (2·2⁻⁵³ here), `Σ γ_j·t_j` is low by at most that part of
    /// itself, t being ≥ 0: where the exact sum is at least 1, the computed one is at least
    /// 1 − 3·2⁻⁵³, the right-hand side less 1.5 ulp of 1. That, and the half step a γ below
    /// the normal range can lose, is covered where the cut is put together: by the step to
    /// the next double that every γ takes (CUT-05.6) and by the relaxation of the cut
    /// (`formulaRounding`, CUT-06.4).
    static func gamma(continuous a: Double, f0: Double) -> Double? {
        // Written so that a NaN `f0` passes neither comparison.
        guard f0 > 0, f0 < 1 else { return nil }
        // The magnitude over the divisor of its side. A zero of either sign gives +0 over
        // either divisor: written `a / f0`, −0.0 would pass `a >= 0` and come back as −0.0.
        let gamma = abs(a) / (a >= 0 ? f0 : 1 - f0)
        // Not finite: `a` was not (a NaN is on neither side, and stays one), or the
        // quotient overflowed.
        return gamma.isFinite ? gamma : nil
    }

    // MARK: The cut of a row (§6.5 steps 2 and 3)

    /// What the fraction of a right-hand side in (−0.5, 0) may be off by: 2⁻⁵⁴. There the
    /// fraction is `1 + x̄`, a number in (0.5, 1), where doubles are 2⁻⁵³ apart and a sum
    /// rounded to nearest is off by at most half of that. The bound is reached:
    /// `−(0.5).nextDown` has the fraction 0.5 + 2⁻⁵⁴ and `gomoryFraction` gives 0.5. Everywhere
    /// else the fraction is exact. Not a tolerance: it is added to the error of the
    /// right-hand side, by which the cut is relaxed.
    static let fractionRounding = BranchAndBoundConstants.fractionRounding

    /// §6.5 steps 2 and 3 for one row of the tableau: the Gomory mixed-integer cut
    /// `Σ γ_j·t_j ≥ 1` in the shifted variables, or `nil` when the row gives none.
    ///
    /// The row is shifted (`shifted`); f₀ is the fraction of the shifted row's right-hand
    /// side, `gomoryFraction(ShiftedRow.value)`, and never that of `row.value`, the
    /// coordinate of the point; each entry gets the γ of its kind, `gamma(integer:f0:)`
    /// where `Entry.isInteger` and `gamma(continuous:f0:)` otherwise, and that γ is raised:
    /// `(γ + error / min(f₀, 1 − f₀)).nextUp`.
    ///
    /// The result:
    /// - `terms`: the terms of the cut, in the order of the shifted row. `column` is a column
    ///   of `[A −I]` and `atUpper` says which bound its t_j is measured from, as in
    ///   `ShiftedRow.Entry`. Every `gamma` is finite and above 0.
    /// - `fraction`: f₀, as `gomoryFraction` gives it.
    /// - `valueError`: `ShiftedRow.valueError`, and `fractionRounding` more, added upward,
    ///   when the right-hand side lies in (−0.5, 0), where its fraction is rounded. What f₀
    ///   may be off by as the fraction the row has at a feasible point. Below
    ///   `min(f₀, 1 − f₀)`.
    ///
    /// **Every entry of the shifted row is a term, but one kind.** An entry whose γ is
    /// exactly 0 and whose `error` is 0 has none. That is an integer coefficient on an
    /// integer t_j and nothing else (`gamma(integer:f0:)` gives 0 for an integer and only
    /// for one, without rounding: the fraction of an integer is 0; the γ of a continuous
    /// t_j is 0 only for an entry of 0, which the shift hands out only with an `error`).
    /// With `error` 0 the exact coefficient is that integer, and its γ is 0 at every
    /// fraction: the term is `0·t_j`, also in the exact cut, and leaving it out drops
    /// nothing. Stepped to the next double it would be a coefficient of 2⁻¹⁰⁷⁴ on every
    /// such column, in a 0/±1 model on most of them, for what follows to carry, to round
    /// and to judge against the column's far bound. Everything else takes the raise and
    /// the step, also a γ of 0 with an `error` and a γ with none.
    ///
    /// `nil`, each time because no valid cut can be written or none is left:
    /// - the shift gives none (`shifted`: a free column, an infinite bound, a number that
    ///   is not finite), or the fraction is outside the range (`gomoryFraction`);
    /// - `valueError ≥ min(f₀, 1 − f₀)`: the relaxed cut (below) has a right-hand side of
    ///   0 or less and says nothing, and the argument for it needs the fraction of every
    ///   feasible point to stay between 0 and 1. No smaller error refuses the row;
    /// - a γ is `nil` (the quotient of a continuous entry overflowed), or a raised γ is not
    ///   finite: a term is never left out, since dropping one strengthens the cut;
    /// - no term is left: every entry was fixed or an exact integer on an integer t_j.
    ///   The row then says that x_B is x̄ plus an integer at every integer-feasible point.
    ///   With a fractional x̄ that means there is none, and that is not a cut, and not for
    ///   a separator to conclude from doubles.
    ///
    /// **Assumes** what `shifted` assumes of `row`, `lp`, `basis` and `integer`, and that
    /// the basic variable of the row is an integer at every integer-feasible point: an
    /// integer column of `lp`. The row does not say which column it is of, and nothing
    /// here can check it; for another basic variable the cut is invalid.
    ///
    /// **Guarantees**, for a result that is not `nil`: at every integer-feasible point of
    /// `lp` at which the row's equation holds to the third part of `valueError` (every
    /// such point where the basic columns have finite bounds, `ShiftedRow.valueError`),
    /// `Σ γ_j·t_j ≥ 1 − valueError / min(f₀, 1 − f₀)`, to the rounding of the formula
    /// (below). CUT-06.4 takes that quotient off the right-hand side. The steps:
    /// - At such a point the exact row reads `x_B + Σ a*_j·t_j = x̄*`, with x̄* within
    ///   `ShiftedRow.valueError` of `value`. Its fraction f* is within `valueError` of f₀,
    ///   the rounding of f₀ counted, and so strictly between 0 and 1, and the
    ///   mixed-integer rounding argument gives `Σ γ(a*_j, f*)·t_j ≥ 1` there.
    /// - `γ(a, f₀) ≥ (1 − valueError / min(f₀, 1 − f₀))·γ(a, f*)` for every a, of either
    ///   kind: f₀ and f* stand in the divisors, f and 1 − f, and each is off by at most
    ///   `valueError` (§6.5 step 2).
    /// - γ is continuous in a and never steeper than `1 / min(f₀, 1 − f₀)`, so
    ///   `γ(a′_j, f₀) + error_j / min(f₀, 1 − f₀) ≥ γ(a*_j, f₀)` (§6.5 step 3).
    /// - t_j ≥ 0, so a larger coefficient only weakens the cut.
    ///
    /// **Rounding.** `min(f₀, 1 − f₀)` is exact: `1 − f₀` is exact from f₀ = 0.5 on, and
    /// below 0.5 it rounds without falling under 0.5, so that the minimum is f₀ itself. The
    /// raise is never short: its quotient is off by at most half a unit in its last place,
    /// the sum by half a unit of its own, which is no smaller, and the step to the next
    /// double is a whole one. Without an `error` the step pays for the half step, 2⁻¹⁰⁷⁵,
    /// that a γ below the normal range can have lost. What is left is the rounding inside
    /// the formula: a γ_j can be low by 3·2⁻⁵³ of itself, `Σ γ_j·t_j` by as much of itself,
    /// which is 1.5 units in the last place of the right-hand side 1. That is relative
    /// to the whole cut and is left to its relaxation: CUT-06.4 keeps `formulaRounding`
    /// for it. Every part of `valueError` is rounded upward.
    ///
    /// **The order of the two formulas is not used.** In exact arithmetic the γ of an
    /// integer t_j is at most that of a continuous one with the same entry; in doubles it
    /// can be above (`gamma(continuous:f0:)`). Each entry gets the formula its flag names
    /// and nothing compares the two.
    ///
    /// Cost: that of `shifted`, and O(1) more for each entry.
    ///
    /// - Precondition: those of `shifted`.
    static func gomoryRow(
        _ row: TableauRow, lp: CompiledLP, basis: Basis, integer: [Bool]? = nil
    ) -> (terms: [(column: Int32, gamma: Double, atUpper: Bool)], fraction: Double, valueError: Double)? {
        guard let shiftedRow = shifted(row: row, lp: lp, basis: basis, integer: integer),
              let f0 = gomoryFraction(shiftedRow.value)
        else { return nil }
        let room = min(f0, 1 - f0)
        // The fraction of a value in (−0.5, 0) is `1 + value`, rounded; elsewhere it is exact.
        let fractionIsRounded = shiftedRow.value < 0 && shiftedRow.value > -0.5
        let valueError = fractionIsRounded
            ? Tableau.sumUpward(shiftedRow.valueError, fractionRounding) : shiftedRow.valueError
        // Written so that a NaN would not pass.
        guard valueError < room else { return nil }
        var terms: [(column: Int32, gamma: Double, atUpper: Bool)] = []
        terms.reserveCapacity(shiftedRow.entries.count)
        for entry in shiftedRow.entries {
            let formula = entry.isInteger
                ? gamma(integer: entry.coefficient, f0: f0) : gamma(continuous: entry.coefficient, f0: f0)
            // No γ, no cut: without the term the cut would be stronger than the row allows.
            guard let formula else { return nil }
            // An integer coefficient on an integer t, exactly: `0·t_j`, in the exact cut too.
            if formula == 0 && entry.error == 0 { continue }
            let raised = (formula + entry.error / room).nextUp
            guard raised.isFinite else { return nil }
            terms.append((entry.column, raised, entry.atUpper))
        }
        // No term: no inequality in t.
        if terms.isEmpty { return nil }
        return (terms, f0, valueError)
    }
}
