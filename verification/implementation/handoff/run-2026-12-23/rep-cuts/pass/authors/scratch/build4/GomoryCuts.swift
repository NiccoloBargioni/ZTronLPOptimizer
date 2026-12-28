// Gomory mixed-integer cuts: from a tableau row to the cut in shifted variables
// (specification v0.2 §6.5).

import ZTronLPCore

/// The steps from a tableau row to a Gomory mixed-integer cut (§6.5).
///
/// **Validity.** A cut is an inequality that every integer-feasible point of the problem
/// satisfies. Each function here is one link of the derivation and says what it assumes and
/// what it guarantees toward that. A link that cannot give its guarantee gives none: it
/// answers `nil`, `false` or a `Refusal` that names the reason. A row without a cut is always
/// valid, a cut from a doubtful number is not.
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
    /// what the number is. For a cut, `shifted` passes the fraction of the right-hand side of
    /// the shifted row, which it has computed from the bounds of the row's columns and
    /// brought into [0, 1) itself, with what that rounds away measured (§6.5 step 2); the
    /// coordinate of the engine's point serves for ranking rows and gives an invalid cut if
    /// its fraction is used as f₀. The fraction is that of the double given: what that double
    /// is off by, this function does not see.
    ///
    /// **Guarantees**, for a result f₀ that is not `nil`:
    /// - f₀ is the fraction of `value`, measured from the floor (−2.25 gives 0.75, not 0.25 or
    ///   −0.25), and nothing else: never clamped to the range and never rounded to an end,
    ///   because the γ of §6.5 step 3 are valid for the true fraction only. A value the slack
    ///   keeps comes back with the fraction it has (2.01 gives `2.01 − 2`, not 0.01). The
    ///   floor is exact, and so is the subtraction for `value ≥ 0` and for `value ≤ −0.5`
    ///   (the two operands are within a factor of two of each other: Sterbenz); for a value in
    ///   (−0.5, 0) the fraction is `1 + value` rounded to nearest, at most 2⁻⁵⁴ off. That
    ///   rounding is counted nowhere, and `shifted` does not meet it: what it hands in lies in
    ///   [0, 1), where the floor is 0 and the subtraction changes nothing.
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

    // MARK: Integer columns and logicals (§6.5 step 2)

    /// One flag per column of `[A −I]` (`n + m`): whether the column's variable is an integer
    /// at every integer-feasible point. A structural column: whether it is an integer column
    /// of `lp`. A logical: `logicalIsInteger(row:lp:)` of its row.
    ///
    /// **A flag is half of the answer.** It says nothing about the bound the column sits at,
    /// and t_j is an integer only when that bound is one too: `shifted` tests it. What reads
    /// the result of the shift reads `Shifted.Term.isInteger`, never a flag alone.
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
    /// integer exactly when `s_i` and the bound it is measured from are, and the other bound
    /// has no part in it. `shifted` tests that bound, which is finite, and sets
    /// `Shifted.Term.isInteger`, which is what the formula reads. In `0.5 ≤ 2x + 3y ≤ 7`
    /// the logical is integer here, its term integer at upper and continuous at lower.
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

    // MARK: The bounds of every column (§6.5 step 2)

    /// Bounds of every column of `[A −I]`, the ones a row is shifted from (§6.5 step 2): one
    /// pair per column, column `c` lying in `[lower[c], upper[c]]` at every feasible point.
    /// The numbering is that of `basis.status`: a structural column `j < n`, then the
    /// logical of row `i` at `n + i`, whose value is the activity `s_i = a_i·x`.
    ///
    /// An infinite entry is a side without a bound. A structural entry can be anything the
    /// caller gave, a NaN included; a logical's entry is never a NaN (`bounds(of:lower:upper:)`).
    struct Bounds: Sendable {
        /// The lower bound of every column of `[A −I]`: `n + m` entries, `-∞` for none.
        var lower: [Double]
        /// The upper bound of every column of `[A −I]`: `n + m` entries, `+∞` for none.
        var upper: [Double]
    }

    /// The bounds of every column of `[A −I]` over the bounds `lower`, `upper` of the
    /// structural columns (those of `lp`, `lp.xl` and `lp.xu`, when none are given).
    ///
    /// - **A structural column** keeps the pair given, bit for bit. Nothing is read into it
    ///   and nothing repaired: an infinity, a NaN, a pair that is crossed come back as they
    ///   are.
    /// - **The logical of row i** gets the tighter of two bounds on each side: the side of
    ///   its row, `rl_i` or `ru_i`, and the activity of the row over the pairs given,
    ///   `Σ a_ij·(the bound of x_j that makes the term smallest, or largest)`, rounded
    ///   outward. So the logical of `x + y ≤ 4` with x and y in [0, 1] is in [0, 2], and with
    ///   y in [0, +∞) in [0, 4]: the row's own side where the activity is infinite or wider.
    ///   A basic logical of a `≤` row gets a range that way, against which a term that is
    ///   too small for a row of the LP can be dropped (§6.5 step 3).
    ///   (`Tableau.row(ofBasicColumn:)` gives the basic logical of another row no entry; it
    ///   gets one from an elimination through its row.)
    ///
    /// **Assumes** that the pairs given hold at every feasible point: global bounds (the
    /// problem's own, or the root propagator's), not a node's. That is the caller's promise;
    /// nothing here can check it. And that they are in the space of `lp`, as its rows are.
    ///
    /// **Guarantees** that the logical's pair then holds at every feasible point too:
    /// `lower[n + i] ≤ a_i·x ≤ upper[n + i]`. The exact minimum and maximum of the row over
    /// the pairs bound its activity at every point within them (`A2_minAct_le`,
    /// `A2_le_maxAct` of `verification/lean/CutAccounting.lean`). What is used here are
    /// `RowActivity.minActivityBelow(_:)` and `maxActivityAbove(_:)`, doubles that are not
    /// above that minimum and not below that maximum, and the tighter of a row's side and
    /// such a number, each read where it is there, bounds the activity at every feasible
    /// point (`A2b_lower`, `A2b_upper`). The outward rounding is not a formality:
    /// `0.1 + 0.7` is 0.7999999999999999 in doubles, below the sum of the two doubles, and a
    /// point with both columns at 1 has an activity above it; the bound handed out is 0.8.
    ///
    /// **Where the activity gives no bound.** `RowActivity` sums a contribution `a_ij·bound`
    /// only when its magnitude is at most `RowActivity.largestSummedContribution` (1e15);
    /// any other is counted, and the side of the activity that reads it is infinite: an
    /// infinite bound, a bound that is a NaN, and a product above 1e15 (a coefficient of 2 on
    /// a bound of 1e15). The logical then keeps the side of its row, which can be none.
    /// That is the weaker bound, never a wrong one.
    ///
    /// **A NaN in the pairs given** therefore does two things: it comes back on its own
    /// column, where what shifts the row finds it; and it takes the activity's bound from
    /// every row whose minimum (for a lower bound under a positive coefficient, an upper
    /// under a negative) or maximum (the other two) reads it, on that side only. **A side
    /// of a row that is a NaN** is no side: the activity's bound stands in its place (it
    /// holds whatever the sides are), and the infinity where there is none. So a logical's
    /// pair is never a NaN.
    ///
    /// **A row without an entry** has the activity 0 at every point and gets `[0, 0]`
    /// within its sides. **A pair can come out crossed**, `lower` above `upper`: only when
    /// no point within the pairs given satisfies the row (each of the two is a bound).
    /// It is handed out as it is; whether the problem is infeasible is not for this
    /// function to say.
    ///
    /// Cost: one `RowActivity` (a pass over the entries of A, each product with its
    /// remainder, and eight arrays of m numbers while it runs) and O(n + m). A separator
    /// builds it once for a round (CUT-07.2).
    ///
    /// - Precondition: `lower` and `upper`, when given, have `lp.n` entries.
    static func bounds(of lp: CompiledLP, lower: [Double]? = nil, upper: [Double]? = nil) -> Bounds {
        let (n, m) = (lp.n, lp.m)
        var bounds = Bounds(lower: lower ?? lp.xl, upper: upper ?? lp.xu)
        precondition(
            bounds.lower.count == n && bounds.upper.count == n, "GomoryCuts: one pair of bounds per structural column")
        let activity = RowActivity(lp: lp, lower: bounds.lower, upper: bounds.upper)
        bounds.lower.reserveCapacity(n + m)
        bounds.upper.reserveCapacity(n + m)
        for i in 0..<m {
            // Neither activity bound is ever a NaN: an infinity where a contribution is
            // counted. Each comparison is written so that a side that is a NaN loses it.
            let (below, above) = (activity.minActivityBelow(i), activity.maxActivityAbove(i))
            bounds.lower.append(lp.rl[i] > below ? lp.rl[i] : below)
            bounds.upper.append(lp.ru[i] < above ? lp.ru[i] : above)
        }
        return bounds
    }

    // MARK: The row's own column (§6.5 steps 1 and 2)

    /// The row of the multiplier ρ / α_j, ρ being the row's multiplier and α_j the exact entry
    /// of its own column: every entry divided by the own one, so that the own column has
    /// exactly 1; or `nil` where the row is to be used as it came. `gomoryRow` hands its row
    /// through this before the shift. Pure.
    ///
    /// **Why.** `Tableau.row(ofBasicColumn:)` gives the own column 1 to the rounding of the
    /// solve: 3·fl(1/3) is 1 − 2⁻⁵⁴. An integer column without a bound takes no part in the
    /// shift only where its entry is exactly an integer (`shifted`), and a column with a bound
    /// has the rounding as a term, worth its γ times the column's distance from that bound.
    ///
    /// **What it returns.** With `(v, l, e)` the own entry (`basicColumn`, a structural column
    /// below `n` in `structural`, the logical of row `basicColumn − n` in `logical`) and
    /// `L = |v| − |l| − e`, each operation rounded downward, which is at most |α_j|:
    /// - the own entry becomes `(1, 0, 0)`;
    /// - every other entry `(v_k, l_k, e_k)`, structural or logical, becomes `(C.value, C.low, E)`.
    ///   C is the quotient as a pair: `c₁ = fl(v_k / v)`, the residual `v_k + l_k − c₁·v − c₁·l`
    ///   measured by `Tableau.addProduct` and `Tableau.renormalized`, `c₂ = fl(residual / v)`,
    ///   and C the pair (c₁, c₂) put in order by `renormalized`. E is
    ///   `(e_k + |R̂| + r + |C|·e) / L`, every operation upward, with R̂ and r the value and the
    ///   error of `v_k + l_k − C·(v + l)` measured again for the stored C (the four products of
    ///   the two pairs), |R̂| being `|R̂.value| + |R̂.low|` and |C| `|C.value| + |C.low|`;
    /// - an entry whose three numbers come out 0 is left out, which only one that came in so
    ///   does; the order of the entries, `basicColumn` and `value` are kept.
    ///
    /// **Guarantees.** The result is the row of the multiplier ρ / α_j, an identity like the
    /// row of any multiplier (`N1_scaled_row_identity` of
    /// `verification/lean/GomoryOwnColumn.lean`): its exact entries are `α_k / α_j` and, on
    /// the logicals, `−ρ_i / α_j` (`N1_scaled_entries`, `N1_scaled_logical`), 1 on the own
    /// column (`N2_own_entry_is_one`), and each is within E of `C.value + C.low` whatever C is
    /// (`N3_measured`; E rounded upward, `N3_weaker_bound_is_valid`; divided by L, not by
    /// |A|, which would be false: `N3_note_denominator_must_be_L`). A multiplier that is 0
    /// stays 0 and a column without an entry stays without one (`N2_zero_stays_zero`). In one
    /// statement, the own column stored as exactly (1, 0, 0) and every other column and
    /// logical with the bound of N3, which the measured one is at least:
    /// `N4_own_column_exempt` (`N4_measured` is the same with the residuals measured, for an
    /// own entry without an error). Its conclusion, a row of a multiplier with every entry
    /// known within its error, is what `shifted`, `eliminate`, `coefficients(of:)` and
    /// `settleSmallTerms` assume of a row.
    ///
    /// **Only the own column becomes exact.** Every error grows by 1 / L and by what C
    /// misses: an entry of 0 with an error e_k keeps e_k / L, and an entry that was exactly
    /// an integer is in general no longer one (2 over 1 − 2⁻⁵⁴ is 2 + 2⁻⁵³ + …). On an integer
    /// column without a bound such an entry then takes part like any other: it is
    /// eliminated, or the scaled row is refused as `.unbounded` where no row eliminates it,
    /// and `gomoryRow` then takes the cut of the row as it came.
    ///
    /// **`nil`**, the row to be used as it came, where the scaling is not needed or not
    /// covered:
    /// - the row has no entry on its own column;
    /// - a number of the own entry is not finite, or an error of the row is below 0, which
    ///   bounds nothing: `shifted` refuses such a row as `.notFinite`, and sees it as it came;
    /// - the own entry is exactly (1, 0, 0): ρ / α_j is ρ (`N3_unit_scaling_is_identity`);
    /// - the own entry cannot be told from 0: L is not above 0 (`N3_own_entry_nonzero` needs
    ///   `0 < L ≤ |A| − e`, A = v + l);
    /// - a number of a result is not finite (a quotient or an error that overflows). The row
    ///   as it came is as valid as it was: no row is refused for the scaling itself.
    ///
    /// **Assumes** what `shifted` assumes of a row: each exact coefficient within the `error`
    /// of its `entry + low`; and `n` the number of structural columns of the problem
    /// (`lp.n`). That the helpers deliver the bounds they state, as for
    /// `Tableau.measuredDot`, is taken as given by the Lean statements.
    ///
    /// Cost: O(entries of the row); for each, ten `Tableau.addProduct` steps, three
    /// `renormalized`, two divisions and seven operations rounded upward.
    static func scaledToOwnColumn(_ row: Tableau.Row, structuralColumns n: Int) -> Tableau.Row? {
        let own = Int(row.basicColumn)
        let ownIsStructural = own < n
        let ownEntry = ownIsStructural
            ? row.structural.first { Int($0.column) == own }.map { ($0.entry, $0.low, $0.error) }
            : row.logical.first { Int($0.row) == own - n }.map { ($0.entry, $0.low, $0.error) }
        guard case let (v, l, e)? = ownEntry, v.isFinite, l.isFinite, e.isFinite else { return nil }
        if v == 1 && l == 0 && e == 0 { return nil }
        // Written so that a NaN does not pass.
        guard (row.structural.map(\.error) + row.logical.map(\.error)).allSatisfy({ $0 >= 0 }) else { return nil }
        // L = |v| − |l| − e, each operation downward: at most |A| − e, so at most |α_j|.
        let least = -Tableau.sumUpward(Tableau.sumUpward(-abs(v), abs(l)), e)
        guard least > 0 else { return nil }

        /// An entry over the exact own entry, as (C.value, C.low, E); `nil` when a number of
        /// it is not finite.
        func divided(_ entry: Double, _ low: Double, _ error: Double) -> (entry: Double, low: Double, error: Double)? {
            /// `entry + low − c·(v + l)` for each c of `pair`, measured: (R̂, its low part, r).
            func residual(_ pair: [Double]) -> (value: Double, low: Double, error: Double) {
                var (high, rest, lost) = (0.0, 0.0, 0.0)
                Tableau.addProduct(entry, 1, high: &high, low: &rest, error: &lost)
                Tableau.addProduct(low, 1, high: &high, low: &rest, error: &lost)
                for c in pair {
                    Tableau.addProduct(-c, v, high: &high, low: &rest, error: &lost)
                    Tableau.addProduct(-c, l, high: &high, low: &rest, error: &lost)
                }
                return Tableau.renormalized(high: high, low: rest, error: lost)
            }
            // C, to second order: any C is covered (`N3_measured`); this one makes E small.
            let first = entry / v
            let quotient = Tableau.renormalized(high: first, low: residual([first]).value / v, error: 0)
            // E = (e_k + |R̂| + r + |C|·e) / L, with R̂ and r for the stored C, all upward.
            let remainder = residual([quotient.value, quotient.low])
            var numerator = Tableau.sumUpward(error, Tableau.sumUpward(abs(remainder.value), abs(remainder.low)))
            numerator = Tableau.sumUpward(numerator, remainder.error)
            let size = Tableau.sumUpward(abs(quotient.value), abs(quotient.low))
            numerator = Tableau.sumUpward(numerator, Tableau.productUpward(size, e))
            let bound = Tableau.quotientUpward(numerator, least)
            // `renormalized` makes the error +∞ where its pair is not finite.
            guard quotient.error.isFinite, bound.isFinite else { return nil }
            return (quotient.value, quotient.low, bound)
        }
        /// Whether the three numbers are 0: a coefficient that is exactly 0 has no entry.
        func isZero(_ entry: (entry: Double, low: Double, error: Double)) -> Bool {
            entry.entry == 0 && entry.low == 0 && entry.error == 0
        }

        var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = []
        structural.reserveCapacity(row.structural.count)
        for (column, entry, low, error) in row.structural {
            if ownIsStructural && Int(column) == own {
                structural.append((column, 1, 0, 0))
                continue
            }
            guard let next = divided(entry, low, error) else { return nil }
            if !isZero(next) { structural.append((column, next.entry, next.low, next.error)) }
        }
        var logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
        logical.reserveCapacity(row.logical.count)
        for (i, entry, low, error) in row.logical {
            if !ownIsStructural && Int(i) == own - n {
                logical.append((i, 1, 0, 0))
                continue
            }
            guard let next = divided(entry, low, error) else { return nil }
            if !isZero(next) { logical.append((i, next.entry, next.low, next.error)) }
        }
        return Tableau.Row(structural: structural, logical: logical, basicColumn: row.basicColumn, value: row.value)
    }

    // MARK: A column without a bound (§6.5 step 2)

    /// Eliminates the structural column `k` from a row, exactly: the row becomes the one of
    /// another multiplier, in which the coefficient of `x_k` is 0 by algebra and not by
    /// computation. For a column without a finite bound: such a column has no t ≥ 0 to be
    /// measured by, and a coefficient on it that is not known to be 0 is covered by no
    /// relaxation of a cut. `false` when no row of the problem allows it, or when a number
    /// of it is not finite; the row is then as it was, bit for bit.
    ///
    /// **The algebra.** The row is `ρᵀ·[A −I]·(x, s) = 0`, an identity for any ρ. With i a
    /// row of the problem in which `a_ik ≠ 0` and `q = α_k / a_ik`, the multiplier
    /// `ρ − q·e_i` gives the row in which (`verification/lean/GomoryWholeRow.lean`)
    /// - column k has the coefficient 0 (`W3_eliminates`);
    /// - every other structural column j has `α_j − q·a_ij` (`W3_entries`): only the columns
    ///   of row i move;
    /// - the logical of row i has `−ρ_i + q` (`W3_logical_row`), and no other logical moves
    ///   (`W3_logical_other`).
    ///
    /// **Which row.** Row i qualifies when every other column that has an entry in it has
    /// a finite bound in `bounds`, and its logical has one: the columns that the step moves
    /// must be measurable afterwards. A bound is a lower or an upper bound that is finite;
    /// a NaN is none. A stored coefficient that is 0 puts no column into a row. Among the
    /// rows that qualify the one with the largest `|a_ik|` is taken (the smallest quotient
    /// and the smallest ε), the lowest i on a tie. A row with both sides infinite never
    /// qualifies: column k is in it, so its activity is not bounded either (`bounds(of:)`).
    ///
    /// **The quotient is a double, with a measured error.** `q̂ = fl(entry_k / a_ik)`, and
    /// the exact q is within
    ///
    ///     ε = (|rem| + u + |low_k| + error_k) / |a_ik|
    ///
    /// of it (`F2_quotient` of `verification/lean/GomorySubstitution.lean`; without u it
    /// is `W3b_computed_quotient`): `rem = fl(entry_k − q̂·a_ik)` by one fused multiply-add,
    /// the remainder of the division; `low_k` and `error_k` what the entry itself is off
    /// by; and u = 2⁻¹⁰⁷⁴ where that remainder is not exact, 0 elsewhere. It is exact when
    /// the product `q̂·a_ik` is at least `Tableau.smallestCertifiedProduct` in magnitude and
    /// q̂ is not subnormal; below that it has rounded, by at most half of 2⁻¹⁰⁷⁴, and ε
    /// without u is false (`F2_u_is_needed`: an entry of 2⁻¹⁰⁷⁴ over fl(1/3) gives a
    /// remainder of 0 and a quotient that is not exact). Every operation of ε is rounded
    /// upward (`Tableau.sumUpward`, `Tableau.quotientUpward`); any number at or above ε
    /// serves (`F2_computed_quotient`).
    ///
    /// **What is written.** For q̂ in place of q:
    /// - each structural column j ≠ k of row i has the exact product `−q̂·a_ij` added to its
    ///   pair by `Tableau.addProduct` and the pair put in order by `Tableau.renormalized`,
    ///   the step of `Tableau.measuredDot`: what the low part loses goes into its `error`
    ///   (`F2_stored_entry`), and so does `ε·|a_ij|`, upward, for the difference between q̂
    ///   and q (`F2_computed_quotient`). A column that had no entry gets one;
    /// - the logical of row i has q̂ added to its pair the same way, and ε to its `error`:
    ///   from `(−ρ_i, 0, 0)` it becomes `−ρ_i + q̂` with the remainder of that sum in `low`;
    /// - column k leaves the row. Its coefficient is 0 for the exact q, and it is the exact
    ///   q that the errors of the other entries are measured against;
    /// - an entry that comes out with entry, low and error all 0 leaves the row, as in
    ///   `Tableau.row(ofBasicColumn:)`. `basicColumn` and `value` stay.
    ///
    /// **How large ε is.** Where the entry on column k is noise (2⁻⁵⁴ on a column whose true
    /// entry is 0), ε is of the second order: 2⁻¹⁰⁸ / 3 in the example of the specification.
    /// Where it is a real entry, ε is the rounding of one division, about 1.1e-16·|q̂|, and
    /// the columns of row i take errors of the first order. They are true bounds, and they
    /// are what a single double for q costs. (Carrying q as a pair would keep them of the
    /// second order: `F2b_pair`, proved and not built.)
    ///
    /// **Assumes** that the row is one of `Tableau.row(ofBasicColumn:)`, or one this function
    /// has already worked on: both lists ascending, every `error` at least 0 (neither is
    /// checked); that `bounds` is `bounds(of: lp, lower:upper:)` for this `lp`; that `lp` is
    /// the problem the row was taken from; and that `lp.aT` is the transpose of `lp.a`,
    /// which `CompiledLP` builds itself unless it is handed one.
    ///
    /// **Guarantees**, for the answer `true`: the row is the identity of the multiplier
    /// `ρ − q·e_i`, with the exact coefficient of every column within the `error` of its
    /// `entry + low`; column k has no entry; and every number this function wrote is
    /// finite. For the answer `false` the row is untouched.
    ///
    /// `false` for what is not finite: the entry on k, its low part or its error; q̂ or ε
    /// (a quotient that overflowed); an entry of row i or its logical, before or after
    /// the move. Entries that the step does not move are not looked at.
    ///
    /// Cost: the rows of column k, each read until a column without a bound is met, for the
    /// choice; then the entries of the row and those of row i (sorted), once.
    ///
    /// - Precondition: `k` is a structural column with an entry in `row`; `bounds` has
    ///   `n + m` entries on each side.
    static func eliminate(column k: Int, in row: inout Tableau.Row, lp: CompiledLP, bounds: Bounds) -> Bool {
        let (n, m) = (lp.n, lp.m)
        precondition(k >= 0 && k < n, "GomoryCuts: column \(k) is not a structural column")
        precondition(
            bounds.lower.count == n + m && bounds.upper.count == n + m,
            "GomoryCuts: one pair of bounds per column of [A −I]")
        guard let eliminated = row.structural.first(where: { Int($0.column) == k }) else {
            preconditionFailure("GomoryCuts: column \(k) has no entry in the row")
        }
        /// Whether column c of [A −I] has a bound to be measured from. A NaN is none.
        func hasBound(_ c: Int) -> Bool { bounds.lower[c].isFinite || bounds.upper[c].isFinite }

        // The row to eliminate through: the largest |a_ik| among the rows that qualify, the
        // lowest row on a tie. A row is read only when it would be taken.
        var chosen: (row: Int, coefficient: Double)? = nil
        for p in lp.a.range(ofColumn: k) {
            let (i, coefficient) = (Int(lp.a.rowIndex[p]), lp.a.values[p])
            guard coefficient != 0, coefficient.isFinite, hasBound(n + i) else { continue }
            if let best = chosen {
                let (size, most) = (abs(coefficient), abs(best.coefficient))
                guard size > most || (size == most && i < best.row) else { continue }
            }
            let others = lp.aT.range(ofColumn: i).allSatisfy {
                lp.aT.values[$0] == 0 || Int(lp.aT.rowIndex[$0]) == k || hasBound(Int(lp.aT.rowIndex[$0]))
            }
            if others { chosen = (i, coefficient) }
        }
        guard let (i, pivot) = chosen else { return false }

        // q̂ and what the exact quotient may differ from it by, upward.
        let q = eliminated.entry / pivot
        let remainder = eliminated.entry.addingProduct(-q, pivot)
        let remainderIsExact = abs(q * pivot) >= Tableau.smallestCertifiedProduct && !q.isSubnormal
        var numerator = Tableau.sumUpward(abs(remainder), remainderIsExact ? 0 : Double.leastNonzeroMagnitude)
        numerator = Tableau.sumUpward(numerator, abs(eliminated.low))
        numerator = Tableau.sumUpward(numerator, eliminated.error)
        let epsilon = Tableau.quotientUpward(numerator, abs(pivot))
        // A NaN or an infinity anywhere above has reached one of the two.
        guard q.isFinite, epsilon.isFinite else { return false }

        /// A coefficient held as (entry, low, error) after the exact product `x·y` is added
        /// to it and `slack` to its error; `nil` when a number of the result is not finite.
        /// Asked of the error after `renormalized`, which is finite only when all three are
        /// (a product with a zero factor leaves an error that came in as a NaN as it is).
        func moved(
            _ entry: (entry: Double, low: Double, error: Double), by x: Double, times y: Double, slack: Double
        ) -> (entry: Double, low: Double, error: Double)? {
            var (high, low, error) = entry
            Tableau.addProduct(x, y, high: &high, low: &low, error: &error)
            let result = Tableau.renormalized(high: high, low: low, error: Tableau.sumUpward(error, slack))
            return result.error.isFinite ? (result.value, result.low, result.error) : nil
        }
        /// Whether the three numbers are 0: a coefficient that is exactly 0 has no entry.
        func isZero(_ entry: (entry: Double, low: Double, error: Double)) -> Bool {
            entry.entry == 0 && entry.low == 0 && entry.error == 0
        }

        // The structural columns of row i other than k, ascending, to be merged with the
        // entries of the row, which are ascending. Nothing is written to `row` before the
        // end: a number that is not finite leaves it as it was.
        var inRow: [(column: Int32, coefficient: Double)] = []
        for p in lp.aT.range(ofColumn: i) where lp.aT.values[p] != 0 && Int(lp.aT.rowIndex[p]) != k {
            inRow.append((lp.aT.rowIndex[p], lp.aT.values[p]))
        }
        inRow.sort { $0.column < $1.column }
        var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = []
        structural.reserveCapacity(row.structural.count + inRow.count)
        var (old, new) = (0, 0)
        while old < row.structural.count || new < inRow.count {
            if old < row.structural.count, new == inRow.count || row.structural[old].column < inRow[new].column {
                // A column that is not in row i keeps its entry; column k leaves.
                if Int(row.structural[old].column) != k { structural.append(row.structural[old]) }
                old += 1
                continue
            }
            // A column of row i: the entry it has, or none, moved by −q̂·a_ij.
            let column = inRow[new].column
            var entry = (entry: 0.0, low: 0.0, error: 0.0)
            if old < row.structural.count, row.structural[old].column == column {
                entry = (row.structural[old].entry, row.structural[old].low, row.structural[old].error)
                old += 1
            }
            while new < inRow.count, inRow[new].column == column {
                let coefficient = inRow[new].coefficient
                let slack = Tableau.productUpward(epsilon, abs(coefficient))
                guard let next = moved(entry, by: -q, times: coefficient, slack: slack) else { return false }
                entry = next
                new += 1
            }
            if !isZero(entry) { structural.append((column, entry.entry, entry.low, entry.error)) }
        }

        // The logical of row i: −ρ_i + q̂.
        var logical = row.logical
        let position = logical.firstIndex { Int($0.row) >= i } ?? logical.count
        let isPresent = position < logical.count && Int(logical[position].row) == i
        let before = isPresent ? (logical[position].entry, logical[position].low, logical[position].error) : (0, 0, 0)
        guard let after = moved(before, by: q, times: 1, slack: epsilon) else { return false }
        if isPresent { logical.remove(at: position) }
        if !isZero(after) { logical.insert((Int32(i), after.entry, after.low, after.error), at: position) }

        row.structural = structural
        row.logical = logical
        return true
    }

    // MARK: The shifted row of a whole row (§6.5 step 2)

    /// Why a row gives no cut. A row is refused only where no cut can come of it, and each
    /// refusal has its reason, which the separator counts (§6.5 step 3): a refusal is never
    /// silent.
    enum Refusal: Error, Hashable {
        /// The fraction f₀ of the right-hand side is outside [`minFraction`, `maxFraction`]
        /// (`gomoryFraction`): an integer, or too near one.
        case fraction
        /// A column without a finite bound that nothing could deal with. Two sources:
        /// - **the row** (`shifted`): a column of the row has no finite bound and could not be
        ///   taken out of the row: its coefficient is not known to be 0, the column can go
        ///   either way without limit, and no line lies above a V (`W10_no_line_above_a_V` and
        ///   `W10b_no_line_with_intercept` of `verification/lean/GomoryWholeRow.lean`: no
        ///   coefficient and no right-hand side covers `e·|x|` for every x). `column` is the
        ///   column of `[A −I]`: a structural column that no row eliminates, or `n + i` for a
        ///   logical;
        /// - **the cut** (`Substitution.payFreeColumns`): a structural column without a finite
        ///   bound carries a rounding error of the substitution that no row can pay, because
        ///   no row with a finite side holds it in one entry, or every row that does holds a
        ///   free column paid before, and no combination of rows was found that pays all of
        ///   them together (`Substitution.payFreeColumnsTogether`), or the cut that it gives is
        ///   refused after it. On such a column no stored coefficient but the exact one
        ///   keeps the cut valid (`F4e_free_column` of
        ///   `verification/lean/GomorySubstitution.lean`). `column` is that structural column.
        ///   `weakenedCut` refuses so too when it is handed a column without a bound that has
        ///   an error.
        case unbounded(column: Int32)
        /// A column of the row has a pair in `bounds` that is crossed, the lower bound
        /// above the upper. No point within the bounds given satisfies the row the pair
        /// comes from; a range below 0 would let a dropped term raise the right-hand side;
        /// and that the problem is infeasible is not for a separator to conclude. `column`
        /// as above.
        case crossedBounds(column: Int32)
        /// A number of the row, or of what is computed from it, is not finite: an entry, a
        /// low part, an error, a product with a bound, a sum. And an error below 0, which
        /// bounds nothing.
        case notFinite
        /// The relaxed cut would have a right-hand side of 0 or less (CUT-05.12).
        case trivial
        /// No term is left: the row says that an integer equals a fraction, which is
        /// infeasibility and not a cut (CUT-05.12). With the fraction in range and the row's
        /// error below it on both sides, as `gomoryRow` tests, no point of the row has its
        /// basic column integer (`N3_row_by_min` of `verification/lean/GomoryNoTerm.lean`).
        case noTerm
        /// The basic column of the row is not an integer column (CUT-06.3).
        case continuousBasicColumn
        /// `Cut.clean` rejected the cut (CUT-06.4).
        case cleaned

        /// The reason alone, as `CutSummary` counts it: the column is left out.
        var reason: GomoryRefusal {
            switch self {
            case .fraction: return .fraction
            case .unbounded: return .unbounded
            case .crossedBounds: return .crossedBounds
            case .notFinite: return .notFinite
            case .trivial: return .trivial
            case .noTerm: return .noTerm
            case .continuousBasicColumn: return .continuousBasicColumn
            case .cleaned: return .cleaned
            }
        }
    }

    /// A whole row in the variables of §6.5 step 2: `Σ a′_j·t_j = β`, where every t_j is the
    /// distance of a column of the row from one of its bounds, so that t_j ≥ 0 at every
    /// feasible point, and β is known through its fraction f₀ and an error δ.
    struct Shifted: Sendable {
        /// One column of the row with the bound it is measured from.
        struct Term: Sendable, Equatable {
            /// The column of `[A −I]`: a structural column `j < n`, or `n + i` for the logical
            /// of row `i`, the numbering of `basis.status` and of `Bounds`.
            var column: Int32
            /// The computed a′_j: the entry at lower, its negative at upper. The **entry
            /// alone**, without its low part; never −0.
            var coefficient: Double
            /// What `coefficient` may be off by: `|low| + error` of the entry, upward. The
            /// exact a′_j is within it of `coefficient`. The coefficient of the cut is raised
            /// by `error / min(f₀, 1 − f₀)` (CUT-05.12).
            var error: Double
            /// The bound t_j is measured from: finite.
            var bound: Double
            /// `false`: t_j = x_j − bound. `true`: t_j = bound − x_j. For a logical x_j is the
            /// row's activity `a_i·x`.
            var atUpper: Bool
            /// Whether t_j is an integer at every integer-feasible point: the column is flagged
            /// integer and `bound` is an integer. `false` is always safe.
            var isInteger: Bool
            /// Whether the basis marks the column `.basic`.
            var isBasic: Bool
            /// `upper − lower` of the column's pair, rounded upward: t_j is at most this at
            /// every feasible point. `+∞` when one of the two is not finite.
            var range: Double
            /// t*_j, the value of t_j at the point given, for weighing what dropping or
            /// raising a small term costs (CUT-05.13): 0 for a column at the bound its status
            /// names, else its distance from `bound` at `x`, and never below 0. Not used for
            /// anything that validity rests on.
            var distance: Double
        }

        /// The terms, structural columns in ascending order, then logicals. A column that is
        /// fixed, and an integer column without a bound whose entry is exactly an integer (low
        /// and error 0, as the own column of a row that `gomoryRow` has scaled has 1), has
        /// none.
        var terms: [Term]
        /// f₀: a number in [`minFraction`, `maxFraction`] (to `fractionSlack`) that is within
        /// `valueError` of the exact right-hand side less an integer.
        var fraction: Double
        /// δ: what the exact right-hand side of the row may differ by from an integer plus
        /// `fraction`. Finite, at least 0, rounded upward throughout. The cut is relaxed by
        /// `valueError / min(f₀, 1 − f₀)`, whatever its size (CUT-05.12).
        var valueError: Double
    }

    /// §6.5 step 2 for a whole row: every column of the row measured from a bound that
    /// holds at every feasible point, so that the row reads `Σ a′_j·t_j = β` with t ≥ 0
    /// there, the fraction f₀ of β, and what β may be off by. Or the reason why the row has
    /// no such form.
    ///
    /// **In order.**
    /// 1. The whole row is checked: every entry, low part and error finite, every error at
    ///    least 0, else `.notFinite`. Before anything else, because `eliminate` looks only
    ///    at what it moves and takes every error for a bound.
    /// 2. A column of the row whose pair in `bounds` is crossed refuses the row:
    ///    `.crossedBounds`. (Asked again after the eliminations, for a column that one of
    ///    them has brought into the row.)
    /// 3. Every column of the row without a finite bound is dealt with, before any term is
    ///    built. A NaN is no bound.
    ///    - A column flagged integer whose entry is exactly an integer (low and error 0)
    ///      takes no part: `α_j·x_j` is an integer at every integer-feasible point and moves
    ///      β by an integer, which leaves its fraction and the cut as they are
    ///      (`W2b_shift_with_integer_columns`). It is the x_B of the textbook derivation,
    ///      which needs no bound: `gomoryRow` hands in the row scaled to its own column
    ///      (`scaledToOwnColumn`), whose own entry is exactly (1, 0, 0), where the row of
    ///      `Tableau.row(ofBasicColumn:)` has 1 only to the rounding of the solve (and the
    ///      row as it came where the scaled one is `.unbounded`). Any other column takes no
    ///      part only where its own entry is exactly an integer. Both
    ///      conditions are needed: an integer entry on a column that is not flagged is a
    ///      coefficient like any other.
    ///    - Any other structural column is eliminated (`eliminate`), which changes the row;
    ///      where no row of the problem allows it, `.unbounded` with the column.
    ///    - A logical cannot be eliminated: `.unbounded` with `n + i`.
    /// 4. Each remaining column is shifted, by its status in `basis` and its pair in
    ///    `bounds`:
    ///    - `.fixed` with the two bounds equal: no t. Its `(entry + low)·bound` goes into β;
    ///    - `.atLower`, `.atUpper`: from the bound the status names, and from the other where
    ///      that one is not finite;
    ///    - `.basic`, a `.fixed` column whose bounds differ (the bounds given are wider than
    ///      those the LP was solved with) and a `.free` column to which the bounds given
    ///      give one: from its finite bound nearer to its value at `x`, the lower on a tie.
    ///      Its t* is then as small as it can be.
    ///
    ///    A term at lower has `a′ = entry`, one at upper `a′ = −entry`
    ///    (`α·x = α·l + α·(x − l) = α·u − α·(u − x)`: `W2_shift`).
    /// 5. `β = −Σ (entry + low)·bound` over the terms and the fixed columns, summed as a
    ///    pair by `Tableau.addProduct` on both products of each column and put in order by
    ///    `Tableau.renormalized` (`A1c_beta` of `verification/lean/CutAccounting.lean`).
    /// 6. The fraction: `d = fl(high − ⌊high⌋)`, `f = fl(d + low)`, `f₀ = fl(f − ⌊f⌋)`, the
    ///    last of which does nothing unless the low part took f out of [0, 1). `.fraction`
    ///    when `gomoryFraction(f₀)` is `nil`: that includes a result of exactly 1 (an integer
    ///    less a low part too small for a double below 1 to hold).
    ///
    /// **Why the coefficient is the entry alone.** A term carries `coefficient`, the double
    /// â that the γ formulas are applied to, and `error`, with the exact a′ within `error` of
    /// â: that is all the cut needs of a coefficient (`W6c_computed_cut`: any coefficient at
    /// least `γ(â) + e / min(f₀, 1 − f₀)` will do, for `|a′ − â| ≤ e`). The exact a′ is
    /// `±(entry + low + θ)` with `|θ| ≤ error` of the entry, so `|low| + error` is such an e
    /// for â = ±entry. The right-hand side is another matter: there the low part is a
    /// number that is known, and β is summed with it, not charged for it.
    ///
    /// **δ, the error of the right-hand side**, every operation upward
    /// (`Tableau.sumUpward`, `Tableau.productUpward`):
    /// - what the sum of β lost (the error of the pair);
    /// - `Σ error_j·|bound_j|` over every column that is in β, fixed columns and logicals
    ///   included (the logical of an eliminated row carries ε): the exact coefficient is
    ///   within `error_j` of `entry_j + low_j` (`A1d_beta_exact_entries`);
    /// - what each of the three operations of the fraction rounded away, measured exactly by
    ///   `Tableau.sumRemainder` and added in magnitude. With `d + r₁ = high − ⌊high⌋`,
    ///   `f + r₂ = d + low` and `f₀ + r₃ = f − ⌊f⌋`, the pair is an integer plus
    ///   `f₀ + r₁ + r₂ + r₃` (`F1d_bring_into_range` of
    ///   `verification/lean/GomorySubstitution.lean`), and any fraction in (0, 1) may be
    ///   used for the cut at the price of its distance (`F1b_cut_any_fraction`,
    ///   `F1_pipeline`). One charge of 2⁻⁵⁴ is not enough: two of the operations can round
    ///   the same way (`F1c_one_remainder_not_enough`).
    ///
    /// **Assumes** that `row` is a row of `lp` (`Tableau.row(ofBasicColumn:)`, or a row an
    /// elimination has worked on): an identity `Σ α·x + Σ α·s = 0` at every point with `s = A·x`, each
    /// exact coefficient within the `error` of its `entry + low`. That the pairs of
    /// `bounds` hold at every integer-feasible point (`bounds(of:lower:upper:)`: global
    /// bounds, not a node's). That `integer`, when given, is `integerFlags(of: lp)` for
    /// this `lp`: a flag that is `true` for a column that is not integer makes the cut
    /// invalid, a `false` one only weakens it. That `lp` is the problem as compiled, not a
    /// scaled copy (checked).
    ///
    /// **Guarantees**, for a result: every t_j is ≥ 0 at every point within the bounds
    /// (it is measured from a bound that holds there: `W2_shift`), and an integer at every
    /// integer-feasible point when `isInteger` (the column's flag and an integral bound:
    /// `W9_shift_from_lower`, `W9_shift_from_upper`; for a logical the flag is that of its
    /// row, `W9_row_activity_integer`, `W9_logical_lower`, `W9_logical_upper`). At every
    /// integer-feasible point `Σ a*_j·t_j` is an integer plus `fraction` plus η, with a*_j
    /// the exact coefficients, each within its term's `error` of `coefficient`, and
    /// `|η| ≤ valueError`.
    ///
    /// **The point does not decide validity.** `x` chooses the bound a basic column is
    /// measured from and gives `distance`; a status chooses the bound of a nonbasic one.
    /// Whatever they choose, the bound holds at every feasible point. The fraction is that
    /// of β, computed from the bounds, never that of the point's coordinate.
    ///
    /// The row handed in is not changed: an elimination works on a copy.
    ///
    /// Cost: O(entries of the row); an elimination for each column without a bound; the
    /// activity of each logical measured like a basic column, over its row; and
    /// O(n + m + nonzeros of A) more for each of `bounds` and `integer` that is not given: a
    /// caller with more than one row builds both once.
    ///
    /// - Precondition: `lp.scaling == nil`; `x` has `n` entries; `basis.status`, `integer`
    ///   and each side of `bounds` have `n + m`; the columns and rows of `row` are columns
    ///   and rows of `lp`.
    static func shifted(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil, integer: [Bool]? = nil
    ) -> Result<Shifted, Refusal> {
        precondition(lp.scaling == nil, "GomoryCuts: the problem must be the unscaled one")
        let (n, m) = (lp.n, lp.m)
        let (bounds, flags) = (bounds ?? GomoryCuts.bounds(of: lp), integer ?? integerFlags(of: lp))
        precondition(x.count == n, "GomoryCuts: one value per structural column")
        precondition(basis.status.count == n + m, "GomoryCuts: one status per column of [A −I]")
        precondition(flags.count == n + m, "GomoryCuts: one integer flag per column of [A −I]")
        precondition(
            bounds.lower.count == n + m && bounds.upper.count == n + m,
            "GomoryCuts: one pair of bounds per column of [A −I]")

        /// One entry of a row as the shift reads it: its column of [A −I] and its three numbers.
        typealias Entry = (column: Int, entry: Double, low: Double, error: Double)
        func entries(of row: Tableau.Row) -> [Entry] {
            row.structural.map { (Int($0.column), $0.entry, $0.low, $0.error) }
                + row.logical.map { (n + Int($0.row), $0.entry, $0.low, $0.error) }
        }
        func hasBound(_ c: Int) -> Bool { bounds.lower[c].isFinite || bounds.upper[c].isFinite }
        /// The value of column c of [A −I] at the point: a coordinate, or a row's activity.
        func value(_ c: Int) -> Double {
            if c < n { return x[c] }
            return lp.aT.range(ofColumn: c - n).reduce(0) { $0 + lp.aT.values[$1] * x[Int(lp.aT.rowIndex[$1])] }
        }
        /// An integer column without a bound whose coefficient is exactly an integer, low and
        /// error 0: the own column of a row scaled by `scaledToOwnColumn`, and any other such.
        func takesNoPart(_ e: Entry) -> Bool {
            flags[e.column] && !hasBound(e.column) && e.entry == e.entry.rounded() && e.low == 0 && e.error == 0
        }
        /// The first column of the row whose pair is crossed. A NaN crosses nothing.
        func crossed(in row: Tableau.Row) -> Int? {
            entries(of: row).first { bounds.lower[$0.column] > bounds.upper[$0.column] }?.column
        }

        // 1. The whole row: finite, and every error a bound.
        var row = row
        for e in entries(of: row) {
            guard e.entry.isFinite, e.low.isFinite, e.error.isFinite, e.error >= 0 else { return .failure(.notFinite) }
        }
        // 2. A crossed pair.
        if let column = crossed(in: row) { return .failure(.crossedBounds(column: Int32(column))) }
        // 3. The columns without a bound, structural ones in ascending order, then logicals.
        // An elimination moves only columns that have a bound: the list is known beforehand.
        for e in entries(of: row) where !hasBound(e.column) && !takesNoPart(e) {
            guard e.column < n, eliminate(column: e.column, in: &row, lp: lp, bounds: bounds) else {
                return .failure(.unbounded(column: Int32(e.column)))
            }
        }
        if let column = crossed(in: row) { return .failure(.crossedBounds(column: Int32(column))) }

        // 4 and 5. The terms, and β with what the entries may have it off by.
        var terms: [Shifted.Term] = []
        var (high, low, lost) = (0.0, 0.0, 0.0)     // β = −Σ (entry + low)·bound, measured
        var entryError = 0.0                        // Σ error·|bound|, upward
        for e in entries(of: row) where !takesNoPart(e) {
            let (c, status) = (e.column, basis.status[e.column])
            let (lower, upper) = (bounds.lower[c], bounds.upper[c])
            let isFixed = status == .fixed && lower == upper && lower.isFinite
            let atNamedBound = (status == .atLower || status == .atUpper) && !isFixed
            let atUpper: Bool
            var distance = 0.0
            if isFixed {
                atUpper = false
            } else if atNamedBound {
                // The bound the status names, or the other where that one is not finite.
                atUpper = status == .atUpper ? upper.isFinite : !lower.isFinite
            } else {
                // The finite bound nearer to the value at the point, the lower on a tie.
                let value = value(c)
                atUpper = !lower.isFinite || (upper.isFinite && abs(upper - value) < abs(value - lower))
                let away = atUpper ? upper - value : value - lower
                // Written so that a point that misses the bound, or is not a number, gives 0.
                distance = away > 0 ? away : 0
            }
            let bound = atUpper ? upper : lower
            Tableau.addProduct(e.entry, -bound, high: &high, low: &low, error: &lost)
            Tableau.addProduct(e.low, -bound, high: &high, low: &low, error: &lost)
            entryError = Tableau.sumUpward(entryError, Tableau.productUpward(e.error, abs(bound)))
            if isFixed { continue }
            let range = lower.isFinite && upper.isFinite ? Tableau.sumUpward(upper, -lower) : Double.infinity
            terms.append(Shifted.Term(
                column: Int32(c), coefficient: e.entry == 0 ? 0 : (atUpper ? -e.entry : e.entry),
                error: Tableau.sumUpward(abs(e.low), e.error), bound: bound, atUpper: atUpper,
                isInteger: flags[c] && bound == bound.rounded(), isBasic: status == .basic, range: range,
                distance: distance))
        }
        let beta = Tableau.renormalized(high: high, low: low, error: lost)

        // 6. The fraction of the pair, and what each operation that takes it rounds away.
        let floor = beta.value.rounded(.down)
        let aboveFloor = beta.value - floor                                     // d
        let first = Tableau.sumRemainder(beta.value, -floor, sum: aboveFloor)   // r₁
        let withLow = aboveFloor + beta.low                                     // f
        let second = Tableau.sumRemainder(aboveFloor, beta.low, sum: withLow)   // r₂
        let whole = withLow.rounded(.down)
        let inRange = withLow - whole                                           // f₀
        let third = Tableau.sumRemainder(withLow, -whole, sum: inRange)         // r₃
        var valueError = Tableau.sumUpward(beta.error, entryError)
        for remainder in [first, second, third] { valueError = Tableau.sumUpward(valueError, abs(remainder)) }
        // A product or a sum that was not finite has made the error of the pair infinite,
        // and an error times a bound that overflowed its sum.
        guard valueError.isFinite else { return .failure(.notFinite) }
        guard let fraction = gomoryFraction(inRange) else { return .failure(.fraction) }
        return .success(Shifted(terms: terms, fraction: fraction, valueError: valueError))
    }

    // MARK: The cut of a whole row (§6.5 step 3)

    /// The two divisors of §6.5 step 3 for a row whose right-hand side has the fraction `f0`,
    /// each rounded the way that weakens the cut: `complement`, D, is `1 − f0` rounded
    /// downward, and `room`, M, is the smaller of `f0` and D.
    ///
    /// D divides where the formula has `1 − f₀`, and M where it has `min(f₀, 1 − f₀)`: the
    /// raise of a coefficient (`coefficients(of:)`) and the relaxation of the right-hand side
    /// (`GomoryRow.relaxation`). A divisor that is not above the exact one
    /// gives a quotient that is not below it (`G1_cont_neg`, `G2_int_high_branch`,
    /// `G3_raise` of `verification/lean/GomoryUpward.lean`).
    ///
    /// **Guarantees**, for `0 < f0 < 1`: `0 < D ≤ 1 − f0` and `0 < M ≤ min(f0, 1 − f0)`, the
    /// right sides exact (`G3_M`, `G3_M_pos`). D is the difference to nearest where that did
    /// not round up, which the remainder of the subtraction says exactly
    /// (`Tableau.sumRemainder`), and the double below it where it did: never further down.
    /// (From 0.5 on the subtraction is exact; below 0.5 it can round, and D is still at
    /// least 0.5, so that M is `f0` itself: M is in fact the exact minimum for every double.
    /// Nothing here relies on that.) For any other `f0` the two numbers mean nothing; an
    /// `f0` that is not a number gives two that are not. O(1).
    static func divisors(of f0: Double) -> (complement: Double, room: Double) {
        let difference = 1 - f0
        // (1 − f₀) − difference, exactly: below 0 where the subtraction rounded up.
        let complement = Tableau.sumRemainder(1, -f0, sum: difference) < 0 ? difference.nextDown : difference
        return (complement, min(f0, complement))
    }

    /// γ of §6.5 step 3 for an entry whose t_j is continuous, or not known to be an integer,
    /// with every operation rounded upward: `a / f0` when `a ≥ 0`, and `−a / D` otherwise,
    /// D being `1 − f0` downward (`divisors(of:)`). `nil` when `f0` is not strictly between 0
    /// and 1, when `a` is not finite, or when the quotient is not. O(1).
    ///
    /// **Assumes** what the formula assumes: that t_j ≥ 0 at every point within the bounds,
    /// that `a` is the coefficient of the shifted row and `f0` the fraction the right-hand
    /// side of the cut is taken from.
    ///
    /// **Guarantees**, for a result γ that is not `nil`:
    /// - γ is at least the exact γ of the two doubles, `a / f0` or `−a / (1 − f0)`
    ///   (`G1_cont_nonneg`, `G1_cont_neg` of `verification/lean/GomoryUpward.lean`:
    ///   the quotient upward, by a divisor that is not above the exact one). It is a
    ///   coefficient the cut is proved for, not the nearest double to the exact γ: on the
    ///   pairs measured it lies at most three doubles above the smallest double that is
    ///   enough (`everyOperationOfGammaIsRoundedTowardTheWeakerCut`).
    /// - γ is finite and ≥ 0, and it is 0, and +0, exactly when `a` is zero, of either sign
    ///   (`G5_cont_zero`: the exact γ is 0 only there; what is divided is the magnitude of
    ///   `a`, and a quotient that is not 0 never comes out as 0).
    ///
    /// The formula with each operation rounded to nearest is not that coefficient: `1 − f0`
    /// and the quotient both round, and the result lies up to two doubles below the exact γ
    /// (`G7_cont`: −1 at f₀ = 0.46).
    static func gammaUpward(continuous a: Double, f0: Double) -> Double? {
        // Written so that a NaN `f0` passes neither comparison.
        guard f0 > 0, f0 < 1 else { return nil }
        // The magnitude over the divisor of its side: a zero of either sign gives +0.
        let gamma = Tableau.quotientUpward(abs(a), a >= 0 ? f0 : divisors(of: f0).complement)
        // Not finite: `a` was not (a NaN is on neither side, and stays one), or the quotient
        // overflowed.
        return gamma.isFinite ? gamma : nil
    }

    /// γ of §6.5 step 3 for an entry whose t_j is an integer at every integer-feasible point,
    /// with every operation rounded upward. F is the fraction `a − ⌊a⌋`, upward; when
    /// `F ≤ f0` the result is `F / f0`, upward; otherwise U is `⌈a⌉ − a`, upward, and the
    /// result `U / D`, upward, D being `1 − f0` downward (`divisors(of:)`). `nil` when `a` is
    /// not finite or `f0` is not strictly between 0 and 1. O(1).
    ///
    /// **Assumes** what the formula assumes: that t_j is an integer and ≥ 0 at every
    /// integer-feasible point (`Shifted.Term.isInteger`), that `a` is the coefficient of the
    /// shifted row and `f0` the fraction the right-hand side of the cut is taken from.
    ///
    /// **Guarantees**, for a result γ that is not `nil`:
    /// - γ is at least the exact γ of the two doubles, `f / f0` where the exact fraction f is
    ///   at most `f0` and `(1 − f) / (1 − f0)` otherwise. **The branch goes by the computed
    ///   F**, and the bound holds on either: the exact γ is the smaller of the two quotients
    ///   (`G2_gammaInt_le_low`, `G2_gammaInt_le_high` of
    ///   `verification/lean/GomoryUpward.lean`), so `F / f0` upward covers it whatever the
    ///   exact fraction (`G2_int_low_branch`), and so does `U / D` upward
    ///   (`G2_int_high_branch`). An F that rounded up onto `f0`, or past it, weakens the
    ///   coefficient by the rounding and no more: on the pairs measured it lies at most
    ///   three doubles above the smallest double that is enough
    ///   (`everyOperationOfGammaIsRoundedTowardTheWeakerCut`).
    /// - γ is finite and ≥ 0, and it is 0, and +0, exactly when `a` is an integer
    ///   (`G5_int_zero`: the exact γ is 0 only there). The fraction of an integer is 0 with no
    ///   rounding, and nothing else comes out as 0: a fraction above 0 stays above it upward,
    ///   and a quotient that is not 0 never comes out as 0.
    ///
    /// The formula with each operation rounded to nearest is not that coefficient: the
    /// fraction or its complement, `1 − f0` and the quotient all round, and the result lies up
    /// to three doubles below the exact γ (`G7_int`, `G7_int_near_half`).
    static func gammaUpward(integer a: Double, f0: Double) -> Double? {
        // Written so that a NaN `f0` passes neither comparison.
        guard a.isFinite, f0 > 0, f0 < 1 else { return nil }
        let fraction = Tableau.sumUpward(a, -a.rounded(.down))
        if fraction <= f0 { return Tableau.quotientUpward(fraction, f0) }
        let toTheNextInteger = Tableau.sumUpward(a.rounded(.up), -a)
        return Tableau.quotientUpward(toTheNextInteger, divisors(of: f0).complement)
    }

    /// The Gomory mixed-integer cut of a whole row in the shifted variables (§6.5 steps 2
    /// and 3): `Σ γ_j·t_j ≥ 1 − relaxation`, with `relaxation` what `valueError` and `dropped`
    /// take off the right-hand side.
    struct GomoryRow: Sendable {
        /// The terms, in the order of the shifted row: structural columns ascending, then
        /// logicals. `column` is a column of `[A −I]` (`n + i` for the logical of row i);
        /// t_j is `x_j − bound` or, when `atUpper`, `bound − x_j`, x_j being the row's
        /// activity for a logical. Every `gamma` is finite and above 0, and none is below
        /// `termFloor` times the largest but on a structural column without a range, where it
        /// is the γ of `coefficients(of:)`, left to §6.7 (`settleSmallTerms`).
        var terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]
        /// f₀, the fraction every coefficient was computed with: `Shifted.fraction`.
        var fraction: Double
        /// δ, what the right-hand side of the shifted row may be off by: `Shifted.valueError`.
        /// Below M, `divisors(of: fraction).room`.
        var valueError: Double
        /// What the terms left out of the cut take off its right-hand side (§6.5 step 3,
        /// "small terms"): at least `Σ γ_j·R_j` over those terms, R_j the range of the
        /// column, every product and the sum upward. Finite and at least 0.
        var dropped: Double
        /// The basic column the row is of: `Tableau.Row.basicColumn`.
        var basicColumn: Int32

        /// What the right-hand side 1 of the cut is lowered by: `valueError / M + dropped`,
        /// with M the smaller divisor of `fraction` (`divisors(of:)`), the quotient and the
        /// sum upward. At least the exact `valueError / min(f₀, 1 − f₀) + Σ γ_j·R_j`
        /// (`G4_relaxed_rhs_general` of `verification/lean/GomoryUpward.lean`), and below 1
        /// for a cut that `gomoryRow` hands out: it is the number `gomoryRow` refuses a row
        /// by, so that what is taken off (CUT-06.4) and what was tested are one number.
        var relaxation: Double {
            Tableau.sumUpward(Tableau.quotientUpward(valueError, GomoryCuts.divisors(of: fraction).room), dropped)
        }
    }

    /// The coefficient of every term of a shifted row (§6.5 step 3, the formula), before the
    /// small terms are settled: each term of the shift with its γ, in the shift's order, or
    /// the reason why the row gives no cut.
    ///
    /// f₀ is the fraction the shift gives, and D and M are its two divisors
    /// (`divisors(of:)`). Every term of the shift, those of the basic columns included, gets
    /// a coefficient with every operation rounded toward the weaker cut: γ upward on the
    /// term's `coefficient`, by `gammaUpward(integer:f0:)` where `isInteger` and by
    /// `gammaUpward(continuous:f0:)` otherwise; the raise `error / M`, upward
    /// (`Tableau.quotientUpward`); their sum, upward (`Tableau.sumUpward`). No step to the
    /// next double is taken beside.
    ///
    /// **Refusals**, in this order:
    /// - `.trivial` when `valueError ≥ M`: the relaxed cut would have a right-hand side of 0
    ///   or less, which every point with t ≥ 0 satisfies (`W11_trivial` of
    ///   `verification/lean/GomoryWholeRow.lean`). No smaller error refuses the row here, and
    ///   a row that passes has `1 − valueError / min(f₀, 1 − f₀)` above 0 (`G6_not_trivial`);
    /// - `.notFinite` when a term has no γ (the quotient of a continuous t overflowed) or
    ///   its coefficient is not finite (the raise or the sum overflowed; the `error` of a
    ///   term can itself be +∞). A term is never left out for it: that would strengthen
    ///   the cut;
    /// - `.noTerm` when no term is left.
    ///
    /// **One kind of term is left out**: a γ of exactly 0 on a term whose `error` is 0. The
    /// computed γ is 0 only where the exact one is (`gammaUpward`; `G5_zero_is_zero`), and
    /// with no error the exact coefficient is the computed one (`G5_zero_term`): an exact
    /// integer on an integer t, or an exact 0. The term is `0·t_j` in the exact cut too, and
    /// leaving it out drops nothing (`G5_drop_zero_terms`). It is the basic column of the
    /// row itself, where that column is integer, is measured from an integral bound and has
    /// the coefficient 1 with no rounding. A γ of 0 with an `error` is a term: its raise.
    ///
    /// **Guarantees**, for a result: every γ is finite and above 0, and at every
    /// integer-feasible point of the problem within the bounds the shift was made with
    ///
    ///     Σ γ_j·t_j ≥ 1 − valueError / min(f₀, 1 − f₀)
    ///
    /// with t_j ≥ 0 as its term says, and the right side at least `1 − S` for any
    /// `S ≥ valueError / M` (`G4_relaxed_rhs`). The steps:
    /// - by `shifted`, the exact row at such a point is `Σ a*_j·t_j = n + f₀ + η` with n an
    ///   integer, `|η| ≤ valueError`, each exact a*_j within its term's `error` of
    ///   `coefficient`, t ≥ 0 and an integer where `isInteger` (the columns that take no
    ///   part are in n: `W2b_shift_with_integer_columns`). f₀ is the fraction of `n + f₀`
    ///   (`F1a_fract_of_int_add` of `verification/lean/GomorySubstitution.lean`), a number
    ///   within `valueError` of the exact right-hand side, and the cut may be taken on the
    ///   fraction of such a number at the price of that distance (`F1b_cut_any_fraction`):
    ///   it is the β̂ and the δ that the statements below are about;
    /// - whichever side of 0 the integer part of the left side lies on, the terms weighed
    ///   by `1 / f₀` and `1 / (1 − f₀)` sum to at least `1 − valueError / min(f₀, 1 − f₀)`,
    ///   whatever the size of the error (`W4_disjunction`, `W5_whole_row_cut`);
    /// - γ is continuous in the coefficient, also across an integer, and never steeper than
    ///   `1 / min(f₀, 1 − f₀)` (`W6_gammaInt_lipschitz`, `W6_gammaCont_lipschitz`), so any
    ///   coefficient that is at least the exact γ of the computed entry plus the exact
    ///   `error / min(f₀, 1 − f₀)` covers the γ of the exact entry, and t ≥ 0
    ///   (`W6c_computed_cut`);
    /// - each coefficient here is that: computed as `CodeCoef` of
    ///   `verification/lean/GomoryUpward.lean` describes, operation by operation, it is at
    ///   least `γ(coefficient, f₀) + error / min(f₀, 1 − f₀)` (`G4_coefficient`; by branch
    ///   `G4_cont_nonneg`, `G4_cont_neg`, `G4_int_low`, `G4_int_high`; the raise `G3_raise`),
    ///   and the cut follows (`G4_upward_cut`).
    ///
    /// What the Lean statements do not model is floating point: that each operation here
    /// lands on the side named. That is what `Tableau.sumUpward`, `Tableau.quotientUpward`
    /// and `divisors(of:)` are for, and what the tests of this function measure
    /// (`everyOperationOfGammaIsRoundedTowardTheWeakerCut`: against the exact γ and the exact
    /// raise, without a quotient).
    ///
    /// **Nothing is assumed of the row's basic column.** It is a term of the row like any
    /// other. An integer column measured from an integral bound whose coefficient is 1
    /// exactly has no term; any other basic column has the term its coefficient gives, and
    /// the cut is valid with it. (The row of a column that is not integer gives a cut that
    /// the point of the LP satisfies by that column's own term: valid, and of no use.)
    ///
    /// **Assumes** that `shifted` is what `shifted(_:lp:basis:x:bounds:integer:)` returned.
    ///
    /// O(1) for each term.
    static func coefficients(of shifted: Shifted) -> Result<[(term: Shifted.Term, gamma: Double)], Refusal> {
        let f0 = shifted.fraction
        let room = divisors(of: f0).room
        // Written so that a NaN would not pass.
        guard shifted.valueError < room else { return .failure(.trivial) }
        var coefficients: [(term: Shifted.Term, gamma: Double)] = []
        coefficients.reserveCapacity(shifted.terms.count)
        for term in shifted.terms {
            let formula = term.isInteger
                ? gammaUpward(integer: term.coefficient, f0: f0) : gammaUpward(continuous: term.coefficient, f0: f0)
            // No γ, no cut: without the term the cut would be stronger than the row allows.
            guard let formula else { return .failure(.notFinite) }
            // An exact integer on an integer t, or an exact 0: `0·t_j`, in the exact cut too.
            if formula == 0 && term.error == 0 { continue }
            let gamma = Tableau.sumUpward(formula, Tableau.quotientUpward(term.error, room))
            guard gamma.isFinite else { return .failure(.notFinite) }
            coefficients.append((term, gamma))
        }
        // No term: no inequality in t.
        if coefficients.isEmpty { return .failure(.noTerm) }
        return .success(coefficients)
    }

    /// §6.5 step 3, "small terms": the fraction of the largest coefficient of a row's cut
    /// below which a term is dropped, raised to that fraction or, on a structural column
    /// without a range, left as it is: 2 / `Cut.maxDynamism`, which is fl(2 / 1e6), a little
    /// below 2e-6. The terms of the basic columns are the rounding of their entries, 1e-16 of
    /// the others, and a cut whose coefficients are that far apart is not a row for an LP:
    /// §6.7 rejects it above `Cut.maxDynamism`. After the small terms every term is at the
    /// floor, this fraction of the largest rounded to nearest, or above, but the terms of
    /// structural columns without a range: they keep their own γ, however small, and are
    /// left to §6.7, which settles such a column after the logicals are substituted
    /// (CUT-06), on the coefficient the cut will carry. Over the terms at the floor or above
    /// the largest is at most 1 / fl(2e-6) times the smallest, to the rounding of the floor:
    /// a little more than 5e5 (500000.00000000002 beside a largest of 1, and below
    /// 500000.0000000001 wherever the floor is a normal double; `A3e_spread_2e6` of
    /// `verification/lean/CutAccounting.lean` is about the exact 2 / 10⁶).
    static let termFloor = BranchAndBoundConstants.termFloor

    /// §6.5 step 3, "small terms": the terms of a cut with those that are small beside the
    /// largest left out, raised or, on a structural column without a range, kept as they
    /// are, and what the ones left out take off the cut's right-hand side.
    ///
    /// The floor is `termFloor` times the largest γ of `coefficients`. A term at the floor or
    /// above stays as it is. A term below it is
    /// - **dropped** where the range R of its column is 0: t is 0 at every point within the
    ///   bounds, the term says nothing, and nothing is taken off. (It is the basic logical
    ///   of an equality row. Its two costs below are both 0, and the tie would put the floor
    ///   times a whole row of the problem into the cut.)
    /// - **kept** with its own γ where its column is structural (`column < n`, n being
    ///   `structuralColumns`) and has no range (R = +∞): neither raised nor dropped, and
    ///   nothing is taken off. §6.7 settles such a column after the logicals are substituted
    ///   (CUT-06), on the coefficient the cut will carry, to which the logicals of the cut
    ///   add theirs;
    /// - **dropped** where R is finite and dropping costs less than raising: the term is
    ///   left out and `γ·R` is added to `dropped`;
    /// - **raised** otherwise: its γ becomes the floor. That is the case of equal costs, of
    ///   a logical without a range (R = +∞: it cannot be dropped, whatever the raise costs,
    ///   and it has no column in the final cut, so that a term of its own left as it is
    ///   would be spread over the columns of its row), and of a cost that is not a number.
    ///
    /// The cost of dropping is `γ·(R − distance)` and the cost of raising
    /// `(floor − γ)·distance`: what the violation of the cut at the point of the LP falls
    /// by (`A3c_drop_cost`, `A3c_raise_cost` of `verification/lean/CutAccounting.lean`),
    /// `distance` being t at that point. A nonbasic column is at its bound and, where it is
    /// not kept, is raised for nothing; the noise term of a basic column with a range is
    /// dropped for `γ·R`, unless the column is all but at the bound it is measured from.
    ///
    /// **Validity does not depend on the choice**, nor on how the costs, the floor or the
    /// largest γ round: all of them are computed to nearest. Each way is valid for any
    /// term:
    /// - a term left out with `γ·R` off the right-hand side, because `0 ≤ γ` and `t ≤ R` at
    ///   every point within the bounds (`A3a_drop`; R is `Shifted.Term.range`, the
    ///   difference of the bounds rounded upward), and with any number at least `γ·R` in
    ///   its place (`A3a_drop_any`): the product and the sum are rounded upward
    ///   (`Tableau.productUpward`, `Tableau.sumUpward`);
    /// - a coefficient replaced by any number at least as large, because `t ≥ 0`
    ///   (`A3b_raise`): the floor is above the γ it replaces, since only a γ below it is
    ///   raised. Such a coefficient still is at least the exact γ of its entry plus the
    ///   raise of its error, which is all the cut asks of a coefficient (`G4_coefficient`
    ///   of `verification/lean/GomoryUpward.lean`, `W6c_computed_cut`);
    /// - a term kept as it is: a term of the cut with the coefficient `coefficients(of:)`
    ///   gave it, which is that much (`G4_coefficient`).
    ///
    /// For any number of terms treated so, `Σ_left γ_j·t_j ≥ r − dropped` holds wherever
    /// `Σ γ_j·t_j ≥ r` held with every term (`A3d_many_any`; `W11_dropped_terms` of
    /// `verification/lean/GomoryWholeRow.lean` for the cut of a whole row, whose `keep` are
    /// any terms with such coefficients).
    ///
    /// **What it gives up.** A kept term is as small as its entry makes it: the rounding of a
    /// solve, about 1e-16 of the largest, or far less. Until §6.7 has settled it, the terms
    /// of the cut can span far more than the floor allows, and more than `Cut.maxDynamism`.
    ///
    /// **Guarantees.** `terms` are those that stay, in the order given, each with its
    /// column, its side and its bound; `dropped` is at least `Σ γ_j·R_j` over those left
    /// out, at least 0, and infinite where that sum overflows. The largest γ stays, as it
    /// is, and is still the largest (`A3e_largest_unchanged`: `termFloor` is below 1), so a
    /// list with a term gives a list with a term, and one term alone is never touched. No γ
    /// that stays is below the floor but that of a structural column without a range, which
    /// is the γ given.
    ///
    /// **Assumes** every γ finite and at least 0, each `range` what its column's t is at
    /// most at every point within the bounds (what `coefficients(of:)` gives), and `n` the
    /// number of structural columns of the problem, so that a column below it is structural
    /// and any other a logical (what `gomoryRow` gives, `lp.n`).
    ///
    /// O(1) for each term.
    static func settleSmallTerms(
        _ coefficients: [(term: Shifted.Term, gamma: Double)], structuralColumns n: Int
    ) -> (terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)], dropped: Double) {
        let floor = termFloor * coefficients.reduce(0) { max($0, $1.gamma) }
        var terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] = []
        terms.reserveCapacity(coefficients.count)
        var dropped = 0.0
        for (term, gamma) in coefficients {
            // At the floor or above, or on a structural column without a range: the term stays
            // with its own γ.
            guard gamma < floor, !(term.range == .infinity && Int(term.column) < n) else {
                terms.append((term.column, gamma, term.atUpper, term.bound))
                continue
            }
            // Written so that a range that is not finite here (a logical's, or a NaN), and a
            // cost that is not a number, raise the term: a raise needs no bound and takes
            // nothing off.
            let droppingIsCheaper =
                term.range.isFinite && gamma * (term.range - term.distance) < (floor - gamma) * term.distance
            if term.range == 0 || droppingIsCheaper {
                dropped = Tableau.sumUpward(dropped, Tableau.productUpward(gamma, term.range))
            } else {
                terms.append((term.column, floor, term.atUpper, term.bound))
            }
        }
        return (terms, dropped)
    }

    /// §6.5 steps 2 and 3 for a whole row of the tableau: the Gomory mixed-integer cut
    /// `Σ γ_j·t_j ≥ 1 − relaxation` in the shifted variables, or the reason why the row gives
    /// none.
    ///
    /// The row is scaled so that its own column has exactly 1 (`scaledToOwnColumn`, with the
    /// `lp.n` structural columns: the row of ρ / α_j, or the row as it came where that gives
    /// `nil`), the scaled row is shifted (`shifted`), every term of the shift gets its coefficient
    /// (`coefficients(of:)`), and the terms that are small beside the largest are dropped,
    /// raised or, on a structural column without a range, kept (`settleSmallTerms`, with the
    /// `lp.n` structural columns). `relaxation` is `valueError / M + dropped`
    /// (`GomoryRow.relaxation`). The row's own column, where it is an integer column with its
    /// 1, then takes no part in the shift if it has no bound (the x_B of the textbook
    /// derivation), and has no term if it is measured from an integral bound (the coefficient
    /// 1 with no error, whose γ is 0).
    ///
    /// **The row as it came, where the scaled row is unbounded.** Where the scaling changed
    /// the row and the scaled row is refused as `.unbounded`, the same steps are taken on the
    /// row as it came: its cut, where it has one, is the result, and otherwise the refusal of
    /// the scaled row, whatever the reason of the other, which names the column that stands
    /// in the way of the better row. (Every entry is divided by the own one, and an entry
    /// that was exactly an integer on an integer column without a bound, which took no part,
    /// can be one no longer and have no row to be eliminated through.) No other refusal of
    /// the scaled row is tried again. So a row that has a cut without the scaling is never
    /// refused as `.unbounded` because of it. The cut of the row as it came may be the weaker
    /// one: its own column carries the rounding of its entry as a term, or was eliminated.
    ///
    /// **Refusals**, those of the row the cut is built from, in this order (the scaling
    /// itself refuses nothing):
    /// - what `shifted` refuses, for its reason;
    /// - what `coefficients(of:)` refuses: `.trivial` when `valueError ≥ M`, before any
    ///   coefficient is looked at; `.notFinite` for a coefficient that is not finite;
    ///   `.noTerm` for a row without a term;
    /// - `.notFinite` when `dropped` is not finite (the products `γ·R`, or their sum,
    ///   overflowed): there is no right-hand side to hand out;
    /// - `.trivial` when `relaxation` is 1 or more: the right-hand side would be 0 or less,
    ///   which every point with t ≥ 0 satisfies (`W11_trivial` of
    ///   `verification/lean/GomoryWholeRow.lean`, `A3f_trivial` of
    ///   `verification/lean/CutAccounting.lean`). The quotient and the sum are rounded
    ///   upward, and it is the number that is taken off: a row whose exact relaxation is
    ///   below 1 by less than that rounding is refused with it.
    ///
    /// No row is left without a term by its small terms: the largest stays.
    ///
    /// **Guarantees**, for a result. At every integer-feasible point of `lp` within
    /// `bounds`:
    ///
    ///     Σ γ_j·t_j ≥ 1 − relaxation > 0
    ///
    /// over the terms of the result, with t_j ≥ 0 as its term says. The cut is that of the
    /// scaled row, the row of the multiplier ρ / α_j (`N4_own_column_exempt` of
    /// `verification/lean/GomoryOwnColumn.lean`), or of the row as it came, the row of ρ
    /// (`W1_row_identity` of `verification/lean/GomoryWholeRow.lean`): either is the row of a
    /// multiplier with every entry known within its error, and the steps hold for either:
    /// - with every term of the shift and the coefficients of `coefficients(of:)`,
    ///   `Σ γ_j·t_j ≥ 1 − valueError / min(f₀, 1 − f₀)` (there);
    /// - a raised coefficient is larger than the one it replaces, and a kept one is the one
    ///   it was, so each is still at least the exact γ of its entry plus the raise of its
    ///   error (`G4_coefficient` of `verification/lean/GomoryUpward.lean`), and a term that
    ///   is left out has t at most the range of its column:
    ///   `Σ_left γ_j·t_j ≥ 1 − valueError / min(f₀, 1 − f₀) − Σ_dropped γ_j·R_j`
    ///   (`W11_dropped_terms`);
    /// - `relaxation` is at least `valueError / min(f₀, 1 − f₀) + Σ_dropped γ_j·R_j`: M is
    ///   not above the exact minimum, and the quotient, the products and the sums are
    ///   rounded upward (`G4_relaxed_rhs_general`).
    ///
    /// The terms of the result are in the order of the shift, none below `termFloor` times
    /// the largest but those of structural columns without a range (`settleSmallTerms`),
    /// and `dropped` is finite.
    ///
    /// **The point decides the strength of the cut, not its validity**: `x` chooses the
    /// bound a basic column is measured from (`shifted`) and whether a small term is
    /// dropped or raised (`settleSmallTerms`), and every such choice gives a valid cut.
    ///
    /// **Assumes** what `shifted` assumes of `row`, `lp`, `basis`, `bounds` and `integer`.
    /// It holds of the scaled row too: a row of the multiplier ρ / α_j with every entry known
    /// within its error (`scaledToOwnColumn`; `N4_own_column_exempt` of
    /// `verification/lean/GomoryOwnColumn.lean`).
    ///
    /// Cost: that of `scaledToOwnColumn` and of `shifted`, and O(1) more for each term; where
    /// the scaled row is refused as `.unbounded`, the steps once more on the row as it came.
    /// `bounds` and `integer` that are not given are built once, for both.
    ///
    /// - Precondition: those of `shifted`.
    static func gomoryRow(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil, integer: [Bool]? = nil
    ) -> Result<GomoryRow, Refusal> {
        precondition(lp.scaling == nil, "GomoryCuts: the problem must be the unscaled one")
        // Built once, for the scaled row and for the row as it came.
        let (bounds, integer) = (bounds ?? GomoryCuts.bounds(of: lp), integer ?? integerFlags(of: lp))
        let scaled = scaledToOwnColumn(row, structuralColumns: lp.n)
        let cut = cutOf(scaled ?? row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer)
        // Only a scaled row refused as `.unbounded` is tried again, as it came.
        guard scaled != nil, case .failure(.unbounded) = cut else { return cut }
        if case .success(let asItCame) = cutOf(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer) {
            return .success(asItCame)
        }
        return cut
    }

    /// The steps of `gomoryRow` on one row, as it is handed in: `shifted`,
    /// `coefficients(of:)`, `settleSmallTerms` with the `lp.n` structural columns, and the
    /// refusals of a `dropped` that is not finite and of a `relaxation` of 1 or more.
    private static func cutOf(
        _ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds, integer: [Bool]
    ) -> Result<GomoryRow, Refusal> {
        let shiftedRow: Shifted
        switch shifted(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer) {
        case .success(let result): shiftedRow = result
        case .failure(let refusal): return .failure(refusal)
        }
        let everyTerm: [(term: Shifted.Term, gamma: Double)]
        switch coefficients(of: shiftedRow) {
        case .success(let result): everyTerm = result
        case .failure(let refusal): return .failure(refusal)
        }
        let (terms, dropped) = settleSmallTerms(everyTerm, structuralColumns: lp.n)
        // No right-hand side can be written with it.
        guard dropped.isFinite else { return .failure(.notFinite) }
        let cut = GomoryRow(
            terms: terms, fraction: shiftedRow.fraction, valueError: shiftedRow.valueError, dropped: dropped,
            basicColumn: row.basicColumn)
        // Written so that a NaN would not pass.
        guard cut.relaxation < 1 else { return .failure(.trivial) }
        return .success(cut)
    }

    // MARK: Back-substitution (§6.5 step 4)

    /// The cut of a row on its way back to the structural columns (§6.5 step 4): what the
    /// substitution of the terms done so far has put together. With t_j replaced by its
    /// definition, `x_j − bound` or `bound − x_j`,
    ///
    ///     Σ γ_j·t_j = Σ_k c_k·x_k − C,   c_k = Σ σ_j·γ_j over the terms on column k,
    ///                                    C = Σ σ_j·γ_j·bound_j,   σ_j = −1 at upper, +1 at lower
    ///
    /// at every x (`F3a_substitution_identity` of `verification/lean/GomorySubstitution.lean`;
    /// a term on the logical of a row i gives `σ_j·γ_j·a_ik` to every column k of that row).
    /// So the cut `Σ γ_j·t_j ≥ r` is `Σ_k c_k·x_k ≥ r + C` (`F3b_cut_equivalent`):
    /// `constant` is C with that sign, the number that goes to the right-hand side by being
    /// added to it.
    ///
    /// `coefficient[k]` and `constant` are the doubles the sums come to; `coefficientError[k]`
    /// and `constantError` are at least what they are off by: `|c_k − coefficient[k]|` and
    /// `|C − constant|` for the exact c_k and C of the γ and the bounds handed in. Each is the
    /// sum, rounded upward, of the magnitudes of what every operation rounded away: the
    /// remainder of every product, by a fused multiply-add, and of every addition, by an
    /// error-free sum (`Tableau.sumRemainder`). Both remainders are exact, so the bound is
    /// one; signs are not kept, and remainders that cancel still count. A product below
    /// 2⁻⁹⁶⁸ has a remainder that proves nothing (`Tableau.smallestCertifiedProduct`): the
    /// smallest double is charged beside it.
    ///
    /// Nothing is refused here. A γ or a bound that is not finite is carried: the
    /// coefficient or the constant it enters is then not finite or not a number, and its
    /// error is not finite either, so that no later step can take the number for a bound.
    /// (`gomoryRow` hands out no such term.)
    ///
    /// The arrays are dense, one entry per structural column: a cut costs O(n) to start,
    /// O(1) per structural term and the length of its row per term on a logical.
    ///
    /// **After the two substitutions** (`substituteStructurals`, then `substituteLogicals`),
    /// `payFreeColumns` makes exact the coefficient of each column without a finite bound
    /// that carries an error, or refuses the cut, by adding sides of rows that hold those
    /// columns, at the price of errors on the other columns of those rows and on the constant
    /// (CUT-06.4, fix cycle 1); a free column whose coefficient is exact already is left as
    /// it is, unless a pay charges it. `payFreeColumnsBringingExactOnesToZero` does the same
    /// and then brings to exactly 0 each free column still exact, not 0 and below the floor
    /// that a usable side of the direction toward 0 holds (fix cycle 1 of finding 1 of the
    /// closing review of CUT-06). `payFreeColumnsTogether` (`GomoryJointPay.swift`) makes all of
    /// them exact at once, by one combination of rows, for a cut that `payFreeColumns` refuses.
    /// The numbers are then those of a cut that the cut before and those sides imply, in the
    /// sense above.
    struct Substitution: Sendable {
        /// c_k for every structural column k, as far as the terms substituted give it.
        var coefficient: [Double]
        /// What `coefficient[k]` may be off by. 0 for a coefficient that is one `±γ_j`.
        var coefficientError: [Double]
        /// C, as far as the terms substituted give it: the cut is `Σ c_k·x_k ≥ r + C`.
        var constant = 0.0
        /// What `constant` may be off by.
        var constantError = 0.0

        /// Nothing substituted yet, over `n` structural columns: every number 0.
        init(structuralColumns n: Int) {
            coefficient = [Double](repeating: 0, count: n)
            coefficientError = [Double](repeating: 0, count: n)
        }

        /// Adds `value` to c_k. The first value on a column is stored as it is, with no
        /// error; from the second on, what the addition rounds away is recorded.
        private mutating func add(_ value: Double, toColumn k: Int) {
            let sum = coefficient[k] + value
            let remainder = Tableau.sumRemainder(coefficient[k], value, sum: sum)
            coefficient[k] = sum
            coefficientError[k] = Tableau.sumUpward(coefficientError[k], abs(remainder))
        }

        /// Adds `sign·gamma·factor` to `value`, and to `error` what the product and the
        /// addition round away, in magnitude and upward. `sign` is 1 or −1.
        static func add(
            _ gamma: Double, times factor: Double, sign: Double, to value: inout Double, error: inout Double
        ) {
            let product = gamma * factor
            // γ·factor − product, exactly, where the product is large enough for it.
            var lost = abs((-product).addingProduct(gamma, factor))
            if abs(product) < Tableau.smallestCertifiedProduct, gamma != 0, factor != 0 {
                lost = Tableau.sumUpward(lost, Double.leastNonzeroMagnitude)
            }
            let sum = value + sign * product
            lost = Tableau.sumUpward(lost, abs(Tableau.sumRemainder(value, sign * product, sum: sum)))
            value = sum
            error = Tableau.sumUpward(error, lost)
        }

        /// Adds `sign·gamma·bound` to C, with what the product and the addition round away.
        private mutating func addToConstant(_ gamma: Double, times bound: Double, sign: Double) {
            var (value, error) = (constant, constantError)
            Self.add(gamma, times: bound, sign: sign, to: &value, error: &error)
            (constant, constantError) = (value, error)
        }

        /// §6.5 step 4 for the structural terms of `row`: each t_j on a structural column j
        /// replaced by `x_j − bound` (at lower) or `bound − x_j` (at upper), with the bound
        /// the term carries; the problem is not read. `±γ_j` goes to `coefficient[j]` and
        /// `±γ_j·bound` to `constant`, each with what it rounds away. The terms on logicals
        /// are left alone.
        ///
        /// **Guarantees** that after it `coefficient`, `constant` and the two errors are
        /// those of the terms substituted before and the structural terms of `row` together
        /// (the doc of the type). A coefficient that is one `±γ_j` is exact: its error is 0.
        /// A second term on a column is added like any other number, by the error-free sum.
        ///
        /// - Precondition: every structural term of `row` is on a column below
        ///   `coefficient.count`.
        mutating func substituteStructurals(of row: GomoryRow) {
            for term in row.terms where Int(term.column) < coefficient.count {
                let sign: Double = term.atUpper ? -1 : 1
                add(sign * term.gamma, toColumn: Int(term.column))
                addToConstant(term.gamma, times: term.bound, sign: sign)
            }
        }

        /// §6.5 step 4 for the terms of `row` on logicals: each t_j on the logical of a row
        /// i replaced by `s_i − bound` (at lower) or `bound − s_i` (at upper), with the bound
        /// the term carries and `s_i = Σ_k a_ik·x_k`. `±γ_j·a_ik` goes to `coefficient[k]` for
        /// every stored coefficient of row i, read through the transpose `lp.aT`, and
        /// `±γ_j·bound` to `constant`: every product and every addition with what it rounds
        /// away, in `coefficientError[k]` and in `constantError`. The problem is read for
        /// the coefficients of the row and for nothing else. The structural terms are left
        /// alone.
        ///
        /// **Guarantees** that after it `coefficient`, `constant` and the two errors are
        /// those of the terms substituted before and the terms of `row` on logicals together
        /// (the doc of the type; a term on a logical is in `F3a_substitution_identity` as
        /// `σ_j·γ_j·a_ik` on every column k of its row). A row without a coefficient gives
        /// its term to the constant alone: its logical is 0 at every point.
        ///
        /// The additions are made in the order of the terms and, within a row, of the
        /// transpose. A sum of doubles depends on its order: so do the coefficient and its
        /// error, and each order's error is a bound for that order's coefficient.
        ///
        /// Cost: O(Σ length of the rows of the terms).
        ///
        /// **Assumes** that `lp` is the problem the row was taken from and that `lp.aT` is
        /// the transpose of `lp.a`.
        /// - Precondition: `coefficient.count == lp.n`.
        mutating func substituteLogicals(of row: GomoryRow, lp: CompiledLP) {
            let n = lp.n
            precondition(coefficient.count == n, "Substitution: \(coefficient.count) columns for a problem of \(n)")
            for term in row.terms where Int(term.column) >= n {
                let sign: Double = term.atUpper ? -1 : 1
                for p in lp.aT.range(ofColumn: Int(term.column) - n) {
                    let k = Int(lp.aT.rowIndex[p])
                    var (value, error) = (coefficient[k], coefficientError[k])
                    Self.add(term.gamma, times: lp.aT.values[p], sign: sign, to: &value, error: &error)
                    (coefficient[k], coefficientError[k]) = (value, error)
                }
                addToConstant(term.gamma, times: term.bound, sign: sign)
            }
        }

        /// A side of a row that holds a column (`payFreeColumns`): `σ·(a_i·x − bound) ≥ 0`, with
        /// the row's one entry on the column.
        private struct RowSide {
            /// The row i.
            var row: Int
            /// +1 for the side at the lower bound of the logical of row i, −1 at its upper.
            var sigma: Double
            /// That bound: finite.
            var bound: Double
            /// a_ik: finite and not 0.
            var entry: Double
            /// Whether the cut has a term on the logical of row i at this side.
            var ofTheCut: Bool
            /// The direction s = sign(σ·a_ik) is +1: adding the side raises the coefficient.
            var raises: Bool { sigma * entry > 0 }
        }

        /// The free columns of the cut made exact, each paid by a side of a row that holds it
        /// (§6.5 step 4, CUT-06.4; fix cycle 1 of finding 4 of the review of CUT-06.2): `nil`
        /// when no structural column without a finite bound has a `coefficientError` that is
        /// not 0, or the reason why one keeps its error. Called after the two substitutions and
        /// before `weakenedCut`.
        ///
        /// **Why.** `weakenedCut` pays an error with a bound of its column, and a free column has
        /// none: no stored coefficient but the exact one keeps the cut valid there
        /// (`F4e_free_column`, `F4e_every_repair_fails` of
        /// `verification/lean/GomorySubstitution.lean`). The term of a logical puts γ·a_ik on
        /// every column of its row, free basic columns among them, and a product that rounds
        /// leaves an error of 2⁻⁵⁵ or so, for which the whole cut would be refused.
        ///
        /// **A side** of row i is `t = σ·(Σ_j a_ij·x_j − b) ≥ 0`: σ = +1 with b the lower bound of
        /// the logical of row i in `bounds` (column n + i), σ = −1 with b its upper bound, each
        /// where it is finite; an equality row has two. It holds at every point within
        /// `bounds`, so δ·t may be added to the left side of the cut for any δ ≥ 0
        /// (`R5_cut_holds`, `R9_cut_holds_list`). It **holds** column k when its row, read
        /// through `lp.aT`, has exactly one entry on k that is not 0, and that entry a is finite:
        /// a stored 0 is no entry, and a row with two entries on k is not used for k. Its
        /// direction on k is s = sign(σ·a).
        ///
        /// **One pay** of column k by a side, to a stored c′ on the side s of ĉ_k = `coefficient[k]`
        /// and at least E_k = `coefficientError[k]` away (`s·(c′ − ĉ_k) ≥ E_k`, exactly): the
        /// multiplier δ = (c′ − c_k)/(σ·a) of the exact c_k is ≥ 0 and at most
        /// Δ = (|c′ − ĉ_k| + E_k)/|a| (`R1_delta_nonneg`, `R2_delta_bound`), and the cut plus δ·t
        /// has exactly c′ on k (`R3_exact_on_the_column`): `coefficient[k]` becomes c′ and its
        /// error 0. Every other column j of the row gets δ·σ·a_ij and the constant δ·σ·b, δ being
        /// unknown: their errors grow by Δ·|a_ij|, for each entry, and by Δ·|b|
        /// (`R4_other_column`, `R4_constant`, `R13_repeated_entries_list`); a column the cut
        /// did not hold becomes one of `columns` by it. All of it together is
        /// `R10_free_column_paid_by_a_row`. Δ is computed upward from |c′ − ĉ_k| upward, and so
        /// is each product and sum that charges it (`Tableau.sumUpward`, `productUpward`,
        /// `quotientUpward`): each is at least its exact value, and the new error bounds hold
        /// for any Δ at or above the exact δ.
        ///
        /// **In order**, pass by pass:
        /// 1. k is the lowest free column (both bounds infinite) whose `coefficientError` is not
        ///    0; none left: `nil`. `.notFinite` when ĉ_k or E_k is not finite, or E_k < 0.
        /// 2. The sides that may pay it: those that hold k and whose row has no entry that is not
        ///    0 on a column paid before, which stays exact so (`R7_zero_entry_keeps_a_column`).
        ///    None: `.unbounded(column: k)`. Preferred among them: a side of the cut (`gomory`
        ///    has a term on the logical of its row, at upper for σ = −1 and at lower for σ = +1;
        ///    tight at the point of the LP where that logical is nonbasic, where the pay then
        ///    costs no violation: `R6_no_cost_at_the_side`), then the larger |a|, then the lower
        ///    row, then the lower side.
        /// 3. k's coefficient, when `Cut.clean` would refuse it on a free column (|ĉ_k| + E_k
        ///    upward below the floor, `Cut.floorRatio` times the largest |`coefficient`| before
        ///    the step), is brought to exactly 0 where the usable sides of step 2 offer the
        ///    directions it needs, and leaves the cut: when 0 lies outside
        ///    [ĉ_k − E_k, ĉ_k + E_k], by a side of the direction toward 0
        ///    (`R11_known_sign_reaches_zero`); when it lies inside, by a side of direction +1 to
        ///    H = ĉ_k + E_k upward and then by a side of direction −1 from H, now exact, to 0
        ///    (`R12_two_pays_reach_zero`; the two may be the sides of one equality row). These
        ///    steps take up only the columns with an error: a free column whose coefficient is
        ///    exact and below the floor is left to `clean`, which refuses it, unless a pay
        ///    charges it; `payFreeColumnsBringingExactOnesToZero` takes such columns up after
        ///    step 5 (its step 6).
        /// 4. Otherwise one pay by the preferred side, to ĉ_k + E_k upward for s = +1 and to
        ///    ĉ_k − E_k downward for s = −1. A small coefficient no row brings to 0 is kept so,
        ///    and `clean` decides on it.
        /// 5. k is paid. A row used for it may hold another free column, which gets an error
        ///    and is paid in a later pass, by a row without an entry on k.
        ///
        /// **Guarantees**, for `nil`: no free column has an error, and the numbers are those of
        /// a cut, in the sense of the type's doc, that the cut before the step and the sides
        /// used imply at every point within `bounds`: each pay is
        /// `R10_free_column_paid_by_a_row` applied to the exact cut after the pays before it.
        /// A column with a finite bound is never paid here, only charged: `weakenedCut` pays it
        /// with its bound (`F4c_all_columns_rounded`). A Δ or a sum that is not finite stays in
        /// the errors, and `weakenedCut` refuses it as `.notFinite`. With no free column that
        /// has an error nothing changes, and a free column without an error that no row used
        /// touches keeps its numbers.
        ///
        /// **Assumes** what `substituteLogicals` assumes of `lp`, and that the pairs of
        /// `bounds` hold at every point the cut is for (`bounds(of:lower:upper:)`): the sides
        /// are read from them.
        ///
        /// Cost: a pass over the coefficients for the largest and over the terms of `gomory`;
        /// then, for each free column paid, a scan of the columns for it (O(n)), the entries of
        /// its column in `lp.a` and the length of each row among them, and the length of each
        /// row used. At most as many passes as there are free columns: a paid column never gets
        /// an error again.
        ///
        /// - Precondition: `coefficient.count == lp.n`, and each side of `bounds` has
        ///   `lp.n + lp.m` entries.
        mutating func payFreeColumns(of gomory: GomoryRow, lp: CompiledLP, bounds: Bounds) -> Refusal? {
            payFreeColumns(of: gomory, lp: lp, bounds: bounds, bringingExactOnesToZero: false)
        }

        /// `payFreeColumns(of:lp:bounds:)`, then a second phase for the free columns that are
        /// exact (fix cycle 1 of finding 1 of the closing review of CUT-06): `gomoryCut` calls it
        /// only for a row whose cut by `payFreeColumns` `Cut.clean` refuses.
        ///
        /// **The second phase**, after the pays of `payFreeColumns`, which leave every free
        /// column exact or refuse: 6. k is the lowest free column not paid by a step before,
        /// whose coefficient is not 0 and whose |ĉ_k| is below the floor of step 3 (computed
        /// before any change, as there); none left: `nil`. Its E_k is 0, so its sign is known:
        /// above 0 it is brought to exactly 0 by a side of direction −1, below 0 by a side of
        /// direction +1, the preferred among the usable sides of that direction (as in step 2);
        /// the pay is `R11_known_sign_reaches_zero` with E = 0, δ = |ĉ_k| / |a| ≥ 0 and Δ the same
        /// upward, each other column of the row charged Δ·|a_ij| and the constant Δ·|b| as in
        /// every pay. k is paid. With no usable side of that direction k is left as it is, and
        /// `clean` decides on it. 7. The steps 1 to 5 then pay every free column that the pay
        /// charged, and may refuse as they do (`.unbounded` for a charged column that no row
        /// can pay); then 6 again, from the column after k.
        ///
        /// **Guarantees** those of `payFreeColumns` for `nil`, the pays of 6 among those used: each
        /// is `R11_known_sign_reaches_zero` applied to the exact cut after the pays before it.
        /// The pays of steps 1 to 5 come first and are the pays of `payFreeColumns`, bit for bit.
        /// A column paid in steps 1 to 5 is not taken up again, nor a row holding a paid column.
        ///
        /// Cost: that of `payFreeColumns`, and a scan of the columns for each column brought to 0.
        ///
        /// - Precondition: as `payFreeColumns`.
        mutating func payFreeColumnsBringingExactOnesToZero(of gomory: GomoryRow, lp: CompiledLP, bounds: Bounds) -> Refusal? {
            payFreeColumns(of: gomory, lp: lp, bounds: bounds, bringingExactOnesToZero: true)
        }

        /// The steps of the two functions above: 1 to 5, then 6 and 7 where `bringingExactOnesToZero`.
        private mutating func payFreeColumns(
            of gomory: GomoryRow, lp: CompiledLP, bounds: Bounds, bringingExactOnesToZero: Bool
        ) -> Refusal? {
            let n = lp.n
            precondition(coefficient.count == n, "Substitution: \(coefficient.count) columns for a problem of \(n)")
            precondition(
                bounds.lower.count == n + lp.m && bounds.upper.count == n + lp.m,
                "Substitution: one pair of bounds per column of [A −I]")
            func isFree(_ k: Int) -> Bool { bounds.lower[k] == -.infinity && bounds.upper[k] == .infinity }
            // The floor `clean` will apply, from the coefficients before any change.
            var largest = 0.0
            for c in coefficient where abs(c) > largest { largest = abs(c) }
            let floor = Cut.floorRatio * largest
            // The sides of the cut: 2i for the lower side of row i, 2i + 1 for its upper side.
            var ofTheCut = Set<Int>()
            for term in gomory.terms where Int(term.column) >= n {
                ofTheCut.insert(2 * (Int(term.column) - n) + (term.atUpper ? 1 : 0))
            }
            var paid = [Bool](repeating: false, count: n)
            /// The sides that hold column k in rows without an entry on a paid column.
            func sides(holding k: Int) -> [RowSide] {
                var result: [RowSide] = []
                var seen = Set<Int>()
                for p in lp.a.range(ofColumn: k) {
                    let i = Int(lp.a.rowIndex[p])
                    guard seen.insert(i).inserted else { continue }
                    var (entries, entry, touchesPaid) = (0, 0.0, false)
                    for q in lp.aT.range(ofColumn: i) where lp.aT.values[q] != 0 {
                        let j = Int(lp.aT.rowIndex[q])
                        if j == k {
                            entries += 1
                            entry = lp.aT.values[q]
                        } else if paid[j] {
                            touchesPaid = true
                        }
                    }
                    guard entries == 1, entry.isFinite, !touchesPaid else { continue }
                    let (lower, upper) = (bounds.lower[n + i], bounds.upper[n + i])
                    if lower.isFinite {
                        result.append(RowSide(
                            row: i, sigma: 1, bound: lower, entry: entry, ofTheCut: ofTheCut.contains(2 * i)))
                    }
                    if upper.isFinite {
                        result.append(RowSide(
                            row: i, sigma: -1, bound: upper, entry: entry, ofTheCut: ofTheCut.contains(2 * i + 1)))
                    }
                }
                return result
            }
            /// Whether side s comes before side t: of the cut, the larger |a|, the lower row,
            /// the lower side.
            func before(_ s: RowSide, _ t: RowSide) -> Bool {
                if s.ofTheCut != t.ofTheCut { return s.ofTheCut }
                if abs(s.entry) != abs(t.entry) { return abs(s.entry) > abs(t.entry) }
                if s.row != t.row { return s.row < t.row }
                return s.sigma > t.sigma
            }
            // Step 6: the columns below `next` are done.
            var next = 0
            while true {
                while let k = (0..<n).first(where: { isFree($0) && coefficientError[$0] != 0 }) {
                    let (c, error) = (coefficient[k], coefficientError[k])
                    // Written so that a NaN does not pass.
                    guard c.isFinite, error.isFinite, error >= 0 else { return .notFinite }
                    let usable = sides(holding: k)
                    guard let preferred = usable.min(by: before) else { return .unbounded(column: Int32(k)) }
                    let up = usable.filter(\.raises).min(by: before)
                    let down = usable.filter { !$0.raises }.min(by: before)
                    let high = Tableau.sumUpward(c, error)          // ≥ ĉ_k + E_k
                    let low = -Tableau.sumUpward(-c, error)         // ≤ ĉ_k − E_k
                    var atZero = false
                    if Tableau.sumUpward(abs(c), error) < floor {
                        if low >= 0, let down {
                            pay(column: k, by: down, to: 0, lp: lp)
                            atZero = true
                        } else if high <= 0, let up {
                            pay(column: k, by: up, to: 0, lp: lp)
                            atZero = true
                        } else if low < 0, high > 0, let up, let down {
                            pay(column: k, by: up, to: high, lp: lp)
                            pay(column: k, by: down, to: 0, lp: lp)
                            atZero = true
                        }
                    }
                    if !atZero { pay(column: k, by: preferred, to: preferred.raises ? high : low, lp: lp) }
                    paid[k] = true
                }
                guard bringingExactOnesToZero else { return nil }
                // Step 6. Every free column is exact here (the loop above leaves none with an
                // error); a NaN or an infinity is not below a finite floor.
                var zeroed = false
                while !zeroed, let k = (next..<n).first(where: {
                    isFree($0) && !paid[$0] && coefficient[$0] != 0 && abs(coefficient[$0]) < floor
                }) {
                    next = k + 1
                    // Above 0 it needs a side that lowers it, below 0 one that raises it.
                    let toward = sides(holding: k).filter { $0.raises == (coefficient[k] < 0) }
                    if let side = toward.min(by: before) {
                        pay(column: k, by: side, to: 0, lp: lp)
                        (paid[k], zeroed) = (true, true)
                    }
                }
                if !zeroed { return nil }
            }
        }

        /// One pay of `payFreeColumns`: column k by `side` to the stored coefficient `target`,
        /// which the caller has put on the side's direction of `coefficient[k]`, at least
        /// `coefficientError[k]` away. The distance |target − ĉ_k| upward, Δ = (distance + E_k) / |a|
        /// upward; every other entry v ≠ 0 of the row adds Δ·|v| to its column's error, and
        /// Δ·|bound| goes to `constantError`, each product and sum upward; then column k holds
        /// `target` with the error 0 (`R10_free_column_paid_by_a_row`).
        private mutating func pay(column k: Int, by side: RowSide, to target: Double, lp: CompiledLP) {
            let (c, error) = (coefficient[k], coefficientError[k])
            let distance = side.raises ? Tableau.sumUpward(target, -c) : Tableau.sumUpward(c, -target)
            let multiplier = Tableau.quotientUpward(Tableau.sumUpward(distance, error), abs(side.entry))
            for q in lp.aT.range(ofColumn: side.row) where Int(lp.aT.rowIndex[q]) != k && lp.aT.values[q] != 0 {
                let j = Int(lp.aT.rowIndex[q])
                coefficientError[j] = Tableau.sumUpward(
                    coefficientError[j], Tableau.productUpward(multiplier, abs(lp.aT.values[q])))
            }
            constantError = Tableau.sumUpward(constantError, Tableau.productUpward(multiplier, abs(side.bound)))
            (coefficient[k], coefficientError[k]) = (target, 0)
        }

        /// The structural columns of the substituted cut, ascending: those whose coefficient
        /// or whose coefficient error is not 0 (CUT-06.3). A column whose coefficient
        /// cancelled to 0 while its error did not is one of them: its true coefficient is
        /// within the error of 0, on either side. "Not 0" is `!= 0`, which a NaN satisfies:
        /// a coefficient or an error that is not a number keeps its column.
        var columns: [Int32] {
            coefficient.indices.filter { coefficient[$0] != 0 || coefficientError[$0] != 0 }.map { Int32($0) }
        }
    }

    // MARK: The cut of a row in structural space (§6.5 step 4)

    /// The Gomory mixed-integer cut of one tableau row over the structural columns
    /// (§6.5 step 4, CUT-06.3 and CUT-06.4), relaxed by everything its derivation measured
    /// and cleaned.
    ///
    /// The row's cut on the shifted variables, `Σ γ_j·t_j ≥ 1` (`gomoryRow`), has every t_j
    /// replaced by what it stands for: `x_j − l_j` or `u_j − x_j` on a structural column,
    /// `a_i·x − l_i` or `u_i − a_i·x` on the logical of row i (`Substitution`, the
    /// structural terms first, then those on logicals). By `F3a_substitution_identity` the
    /// left side is `Σ c_k·x_k − C`, so in exact numbers the cut is `Σ c_k·x_k ≥ 1 + C`
    /// (`F3b_cut_equivalent`): on the textbook example, from both rows,
    /// `−(50/21)·x₀ − (20/21)·x₁ ≥ −110/21` (`F5_cut_coefficients`), which is
    /// `5x₀ + 2x₁ ≤ 11` (`F5_cut_scaled`). That is the cut before its relaxation, and the
    /// one handed out is never stronger: there `−110/21` is above its `lower` by the
    /// 1e-9·(1 + 110/21) of §6.7 and by rounding, some 6.2e-9 in all.
    ///
    /// **The free columns are paid first** (CUT-06.4, fix cycle 1): a structural column
    /// without a finite bound has no weak side, and the rounding that the substitution leaves
    /// on it is paid by raising the multiplier of a row that holds it instead
    /// (`Substitution.payFreeColumns`). Its stored coefficient becomes the exact one of a cut
    /// that the cut and a side of that row imply, and the other columns of the row and the
    /// constant take the price as errors; a coefficient with an error that `Cut.clean` would
    /// refuse on such a column is brought to exactly 0 where the usable sides offer the
    /// directions it needs. **A second try** (fix cycle 1 of finding 1 of the closing review
    /// of CUT-06): where `Cut.clean` refuses the cut so made, the row is cut once more, with
    /// the same substitution and the same pays followed by a second phase that brings each
    /// free column still exact, not 0 and below that floor to exactly 0 by a usable side of
    /// the direction its sign needs, the pays of the first phase then paying any free column
    /// it charges (`Substitution.payFreeColumnsBringingExactOnesToZero`;
    /// `R11_known_sign_reaches_zero` with E = 0). That cut is returned where `Cut.clean` gives
    /// one; otherwise the answer is `.cleaned`, as without the second try. **And a joint pay**
    /// (the finding of the closing review of CUT-06 on free columns that share their rows):
    /// where the pays, one column after another, leave a free column no row (`.unbounded`), the
    /// row is cut once more with every free column paid by one combination of rows
    /// (`Substitution.payFreeColumnsTogether`). That cut is returned where there is one and
    /// `Cut.clean` does not refuse it; otherwise the answer is the `.unbounded` of the first
    /// try. A row whose first try gives a cut keeps that cut, bit for bit, and every other
    /// refusal is as it was.
    ///
    /// **The errors go to the weak side** (CUT-06.4): `weakenedCut(of:row:bounds:)` moves
    /// every coefficient by the error of its substitution and lowers the right-hand side by
    /// what that costs, by the error of the constant and by the row's `relaxation`; then
    /// `Cut.clean` settles the small coefficients against the structural bounds of `bounds`,
    /// applies the fixed relaxation of §6.7 and tests the efficacy of the relaxed cut
    /// against `minEfficacy`. A cut cleaned against bounds holds where those bounds hold and
    /// no further: the cut of a node's bounds is not a cut of the whole tree.
    ///
    /// **What is guaranteed.** Under the assumptions of `gomoryRow` (the row is a row of the
    /// tableau of `basis` with its measured errors, the problem is not scaled) and with the
    /// basic column of the row integer, which is checked here, the cut returned holds at
    /// every point of the problem within `bounds` whose integer columns, those of `integer`,
    /// are integer. The cut on the shifted variables with its relaxation is `gomoryRow`'s
    /// (`G4_relaxed_rhs`, `G4_relaxed_rhs_general` of `verification/lean/GomoryUpward.lean`);
    /// the substitution is `F3a_substitution_identity` of
    /// `verification/lean/GomorySubstitution.lean`; each pay of a free column adds a side of a
    /// row, which holds at every point within `bounds`, with a multiplier ≥ 0, and leaves the
    /// cut implied by the one before with the column exact and the other errors grown by
    /// what the multiplier may be (`R10_free_column_paid_by_a_row`, and
    /// `R11_known_sign_reaches_zero`, `R12_two_pays_reach_zero` for a column brought to 0, of
    /// `verification/lean/GomoryFreeColumn.lean`; for the pay of all of them by one
    /// combination, `J7_free_columns_paid_together` of
    /// `verification/lean/GomoryJointPay.lean`); the errors on the weak side are then
    /// `F4c_all_columns_rounded` of `verification/lean/GomorySubstitution.lean`; the cleaning
    /// is `A4d_cleaned` of `verification/lean/CutAccounting.lean`. The links are joined in
    /// `verification/lean/GomoryChain.lean`: a multiplier of a pay rounded upward still
    /// bounds what the pay does to the other columns (`H1_larger_multiplier_still_bounds`);
    /// several pays in turn, a column charged before its own pay among them
    /// (`H2_pays_in_sequence`); and the chain from the row to the cut returned
    /// (`H3_the_cut_returned_holds`), which takes three facts of this code as hypotheses
    /// that no theorem covers: every shifted variable is at least 0 within `bounds`, a term
    /// is flagged integer only where its column is integer and its bound an integer, and
    /// the row's identity holds with its basic column an integer. The efficacy is that of the
    /// cut returned. What the pays cost is strength, never validity: a side that is tight at
    /// the point of the LP, as a side of the cut is where its logical is nonbasic, adds
    /// nothing there (`R6_no_cost_at_the_side`), and what comes off is what the errors they
    /// add cost on the weak side.
    ///
    /// Refusals: `.continuousBasicColumn` when the row's basic column is not flagged
    /// integer, before any work (`gomoryRow` assumes an integer basic column and cannot see
    /// the flag of a column that is not among its terms); every refusal of `gomoryRow`, as
    /// it is; `.unbounded(column:)` when a free column carries an error that no row can pay
    /// after the pays before it, and the joint pay gives no cut either (`column` is that of
    /// the first try), and `.notFinite` for such a column's numbers, from
    /// `Substitution.payFreeColumns`;
    /// `.unbounded(column:)` and `.notFinite` of `weakenedCut`; `.cleaned` when `Cut.clean`
    /// gives no cut, on the first try and on the second (whose own refusals, `.unbounded`
    /// for a column it charged that no row can pay among them, are not reported).
    ///
    /// - Parameters:
    ///   - row: a row of the tableau of `basis` (`Tableau.row(ofBasicColumn:)`).
    ///   - bounds: the bounds of the n + m columns; `nil` for `bounds(of: lp)`.
    ///   - integer: one flag per column of `[A −I]`, n + m of them, so that a basic logical
    ///     is looked up at n + its row; `nil` for `integerFlags(of: lp)`.
    ///   - minEfficacy: the least efficacy at `x` of the cut that is returned (`Cut.clean`).
    /// - Precondition: as `gomoryRow`.
    static func gomoryCut(
        fromRow row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil,
        integer: [Bool]? = nil, minEfficacy: Double
    ) -> Result<Cut, Refusal> {
        let flags = integer ?? integerFlags(of: lp)
        guard flags[Int(row.basicColumn)] else { return .failure(.continuousBasicColumn) }
        let bounds = bounds ?? GomoryCuts.bounds(of: lp)
        let cutOfTheRow = gomoryRow(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: flags)
        let first = cutOfTheRow.flatMap { gomory -> Result<Cut, Refusal> in
            var substitution = Substitution(structuralColumns: lp.n)
            substitution.substituteStructurals(of: gomory)
            substitution.substituteLogicals(of: gomory, lp: lp)
            if let refusal = substitution.payFreeColumns(of: gomory, lp: lp, bounds: bounds) {
                return .failure(refusal)
            }
            return weakenedCut(of: substitution, row: gomory, bounds: bounds)
        }.flatMap { cut in
            let cleaned = cut.clean(
                against: lp, minEfficacy: minEfficacy, at: x, lower: Array(bounds.lower[..<lp.n]),
                upper: Array(bounds.upper[..<lp.n]))
            return cleaned.map { .success($0) } ?? .failure(.cleaned)
        }
        // One more try with the same substitution, taken only if it is a cut. For a cut that `clean` refused: the same
        // pays, then the exact free columns below the floor brought to 0. For a free column that no single pay was left
        // for: all of them paid by one combination of rows.
        guard case .failure(let refusal) = first, case .success(let gomory) = cutOfTheRow else { return first }
        var substitution = Substitution(structuralColumns: lp.n)
        substitution.substituteStructurals(of: gomory)
        substitution.substituteLogicals(of: gomory, lp: lp)
        let isPaid: Bool
        switch refusal {
        case .cleaned:
            isPaid = substitution.payFreeColumnsBringingExactOnesToZero(of: gomory, lp: lp, bounds: bounds) == nil
        case .unbounded:
            isPaid = substitution.payFreeColumnsTogether(of: gomory, lp: lp, bounds: bounds, basis: basis)
        default:
            return first
        }
        guard isPaid, case .success(let cut) = weakenedCut(of: substitution, row: gomory, bounds: bounds),
            let cleaned = cut.clean(
                against: lp, minEfficacy: minEfficacy, at: x, lower: Array(bounds.lower[..<lp.n]),
                upper: Array(bounds.upper[..<lp.n]))
        else { return first }
        return .success(cleaned)
    }

    /// The substituted cut of a row with everything that was measured on its weak side
    /// (§6.5 step 4, CUT-06.4): a cut `Σ c′_k·x_k ≥ lower` that the true cut of the row and
    /// the bounds imply. Not cleaned, and its efficacy is not set.
    ///
    /// The true cut is `Σ c̃_k·x_k ≥ 1 + C̃ − (what the derivation measured)`, where the
    /// computed coefficient c_k is within `coefficientError[k]` = E of c̃_k and the computed
    /// constant within `constantError` of C̃ (`Substitution`). In this order, every
    /// operation rounded toward the weaker cut, that is the coefficients as below and
    /// everything that comes off the right-hand side upward:
    ///
    /// 1. **Each column of `substitution.columns`.** E = 0: as it is (`F4e_no_error`). Else,
    ///    with a finite lower bound l: c′ = c + E upward, which is at or above c̃, so
    ///    `c′·x ≥ c̃·x + (c′ − c̃)·l`, and `(c′ − c + E)·max(0, −l)` comes off, computed from
    ///    c′ as stored (`F4a_lower_rounded`, `F4a_rounded_coefficient_needs_its_own_cost`).
    ///    Else, with a finite upper bound u: c′ = c − E downward and `(c + E − c′)·max(0, u)`
    ///    comes off (`F4b_upper_rounded`). The lower bound is taken where both are finite.
    ///    With neither, `.failure(.unbounded(column: k))`: no coefficient covers an error on
    ///    a free column (`F4e_free_column`, `F4e_every_repair_fails`). `gomoryCut` hands in
    ///    none whose bounds are both infinite: `Substitution.payFreeColumns` has made each
    ///    exact before, or refused the cut; a caller that skips that step, or a column whose
    ///    bound is a NaN, which the step does not take for free, meets this refusal. All
    ///    columns together: `F4c_all_columns_rounded`.
    /// 2. **The constant.** `constantError` comes off; `1 + C` is taken downward (the next
    ///    double below where the addition rounded up).
    /// 3. **The derivation.** The row's `relaxation`, `valueError / M + dropped` upward,
    ///    comes off (`G4_relaxed_rhs`, `G4_relaxed_rhs_general`). Nothing is refused for the
    ///    size of it.
    ///
    /// The right-hand side is `(1 + C) − (the sum of what comes off)`, downward.
    ///
    /// `.failure(.notFinite)` when a coefficient, the constant, an error, the relaxation, a
    /// cost or the right-hand side is not finite, or an error or the relaxation is below 0
    /// (it bounds nothing); on a free column too, before `.unbounded`. A coefficient that
    /// the move brings to exactly 0 is left out by `Cut.init`, which is the cut with c′ = 0.
    ///
    /// - Parameter bounds: read at the columns of the substitution only, the structural ones.
    static func weakenedCut(of substitution: Substitution, row gomory: GomoryRow, bounds: Bounds) -> Result<Cut, Refusal> {
        let relaxation = gomory.relaxation
        // What comes off the right-hand side: a sum of numbers ≥ 0, upward.
        var off = substitution.constantError
        guard off >= 0, off.isFinite, relaxation >= 0, relaxation.isFinite, substitution.constant.isFinite else {
            return .failure(.notFinite)
        }
        off = Tableau.sumUpward(off, relaxation)
        var columns: [Int32] = []
        var coefficients: [Double] = []
        for column in substitution.columns {
            let k = Int(column)
            let (c, error) = (substitution.coefficient[k], substitution.coefficientError[k])
            guard c.isFinite, error >= 0, error.isFinite else { return .failure(.notFinite) }
            var moved = c
            if error != 0 {
                let (lower, upper) = (bounds.lower[k], bounds.upper[k])
                if lower.isFinite {
                    moved = Tableau.sumUpward(c, error)
                    let step = Tableau.sumUpward(Tableau.sumUpward(moved, -c), error)
                    off = Tableau.sumUpward(off, Tableau.productUpward(step, max(0, -lower)))
                } else if upper.isFinite {
                    moved = -Tableau.sumUpward(-c, error)
                    let step = Tableau.sumUpward(Tableau.sumUpward(c, -moved), error)
                    off = Tableau.sumUpward(off, Tableau.productUpward(step, max(0, upper)))
                } else {
                    return .failure(.unbounded(column: column))
                }
                guard moved.isFinite else { return .failure(.notFinite) }
            }
            columns.append(column)
            coefficients.append(moved)
        }
        // 1 + C, downward: the remainder is below 0 where the addition rounded up.
        let sum = 1 + substitution.constant
        let base = Tableau.sumRemainder(1, substitution.constant, sum: sum) < 0 ? sum.nextDown : sum
        let difference = base - off
        let lower = Tableau.sumRemainder(base, -off, sum: difference) < 0 ? difference.nextDown : difference
        guard lower.isFinite else { return .failure(.notFinite) }       // a cost or a sum that is not
        return .success(Cut(columns: columns, coefficients: coefficients, atLeast: lower, family: .gomory))
    }
}
