// Mixed-integer rounding cuts (specification v0.2 §6.10): the base inequality of a problem
// row and its bound substitution (CUT-19, §6.10 step 1). The rounding formula, the divisors
// and the cut itself are CUT-20; nothing here is a cut yet, chooses among cuts or is called
// from the search.

import ZTronLPCore

/// A base inequality `Σ_t coefficients[t]·x[columns[t]] ≤ rhs` over structural columns
/// (§6.10): one side of a problem row, as `MIRCuts.mirBases(row:lp:)` returns it.
///
/// **Form.** `columns` is strictly ascending (so no column twice), `coefficients[t]` belongs
/// to `columns[t]`, and no coefficient is exactly 0. `mirBases` establishes that, and returns
/// finite coefficients and a finite `rhs`; a base built by hand must keep all of it, because
/// the substitutions read one term per column and take the numbers as finite.
struct MIRBase: Sendable, Equatable {
    /// Structural columns, strictly ascending.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`.
    var coefficients: [Double]
    /// The right-hand side: the base is read as `Σ a_j·x_j ≤ rhs`.
    var rhs: Double

    /// The part of the form that is checked: as many coefficients as columns, and columns
    /// strictly ascending. That no coefficient is exactly 0 is promised and not looked at here.
    var isWellFormed: Bool {
        columns.count == coefficients.count && zip(columns, columns.dropFirst()).allSatisfy { $0 < $1 }
    }
}

/// A base inequality whose continuous columns are replaced by their distances from a bound
/// (§6.10 step 1, first half), as `MIRCuts.substituteContinuous` returns it:
///
///     Σ_p integerCoefficients[p]·x[integerColumns[p]]  +  Σ_q c′_q·t_q  ≤  rhs
///
/// with every `t_q ≥ 0` at the points that keep the bound it is measured from. The integer
/// columns are still the problem's own; `MIRCuts.substituteIntegers` replaces them.
struct ContinuousSubstitution: Sendable, Equatable {
    /// What a continuous column was replaced by.
    enum Kind: Sendable, Equatable {
        /// `x = xl + t`: t is the distance above the lower bound.
        case lowerBound
        /// `x = xu − t`: t is the distance below the upper bound.
        case upperBound
        /// `x = bound·y − t` for the binary column `binary`: t is the distance below the
        /// variable upper bound.
        case variableUpperBound(binary: Int32, bound: Double)
    }

    /// One continuous column of the row, as its distance `t` from a bound.
    struct Term: Sendable, Equatable {
        /// The structural column `x` that `t` is measured on.
        var column: Int32
        /// `c′`, the coefficient of `t`: the column's own for `.lowerBound`, its negation for
        /// the other two kinds.
        var coefficient: Double
        /// The bound `t` is measured from.
        var kind: Kind
    }

    /// The integer columns of the row, strictly ascending: those of the base, and the binary
    /// of every variable upper bound used, less the columns whose coefficient comes to 0.
    var integerColumns: [Int32]
    /// Their coefficients; none is exactly 0.
    var integerCoefficients: [Double]
    /// One term per continuous column of the base whose coefficient is not 0, in the order of
    /// the base.
    var continuousTerms: [Term]
    /// The right-hand side, with the constants of the simple bounds taken off.
    var rhs: Double
}

/// A base inequality after bound substitution (§6.10 step 1), as
/// `MIRCuts.substituteIntegers` returns it:
///
///     Σ a′_j·x̄_j  +  Σ c′_j·t_j  ≤  rhs        (rhs is b′)
///
/// with every `x̄_j` an integer that is at least 0, and every `t_j` at least 0, at the points
/// of the problem (`I3_integer`, `I4_shift_nonneg`, `I4_complement_nonneg`, `C1_lower`,
/// `C2_upper`, `C3_vub` of `verification/lean/MIRSubstitution.lean`).
/// In exact arithmetic it is the base inequality itself, with the same slack at every point
/// (`S3_slack_kept`, which takes as given that the terms of one integer column are summed
/// into one); as stored, each coefficient is the base's or its negation, exactly, or a sum of
/// products rounded to nearest (the coefficient of a binary that gained from a variable upper
/// bound), and `rhs` is the base's less a sum of products rounded to nearest.
struct SubstitutedRow: Sendable, Equatable {
    /// One integer column of the row, as `x̄`.
    struct IntegerTerm: Sendable, Equatable {
        /// The structural column `x` that `x̄` stands for.
        var column: Int32
        /// `a′`, the coefficient of `x̄`: the column's own where it is shifted, its negation
        /// where it is complemented.
        var coefficient: Double
        /// `false`: `x̄ = x − L`, L the column's lower bound rounded down to an integer.
        /// `true`: `x̄ = U − x`, U its upper bound rounded up to an integer.
        var complemented: Bool
        /// The upper bound of `x̄`: `U − L`, or `+∞` where the column has no bound on the
        /// other side.
        var upper: Double
    }

    /// The integer terms, in ascending order of column.
    var integerTerms: [IntegerTerm]
    /// The continuous terms, in the order of the base (ascending column): the column, `c′`
    /// and the bound its `t` is measured from, as `substituteContinuous` left them.
    var continuousTerms: [ContinuousSubstitution.Term]
    /// `b′`.
    var rhs: Double
}

/// From a problem row to its base inequalities and their substituted form (§6.10 step 1).
///
/// **Validity.** `mirBases` returns the sides of a row as they are stored;
/// `variableUpperBounds` reads bounds that rows of the problem state, each rounded to the side
/// on which it stays a bound; the two substitutions return the inequality they were given in
/// other variables, or nothing. `nil` and an empty list are always valid. The substitutions
/// round no coefficient and no right-hand side towards a stronger inequality on purpose, and
/// none away from one either: their sums and products are to nearest, so a substituted row is
/// the base up to rounding. The relaxation that pays for that rounding belongs to the cut
/// (§6.10 step 5).
enum MIRCuts {
    /// How near to its variable upper bound a continuous column must be at the point for the
    /// bound to be the one substituted: `|u·y* − x*| ≤ vubTightness`, absolute (§6.10 step 1,
    /// "tight at x*"; 1e-6, `BranchAndBoundConstants.mirVubTightness`).
    static let vubTightness = BranchAndBoundConstants.mirVubTightness

    // MARK: CUT-19.3: the base inequalities of a row

    /// The base inequalities of row i of `lp`: `Σ a_j·x_j ≤ ru_i` when `ru_i` is finite, then
    /// `Σ (−a_j)·x_j ≤ −rl_i` when `rl_i` is finite. A ranged row and an equality row give
    /// both, a row with one side one, a free row none.
    ///
    /// **Validity.** Both hold at every point that satisfies the row exactly, and together
    /// they are the row (`B1_bases_hold`, `B2_bases_give_row` of
    /// `verification/lean/MIRSubstitution.lean`). Where fewer bases are returned than the row
    /// has sides (a side that is a NaN, an entry that is not finite), what is returned is a
    /// relaxation of the row. The
    /// coefficients are the stored entries or their negations and the right-hand side is the
    /// side or its negation: every number is exact.
    ///
    /// **The terms** are the row's stored entries that are not exactly 0, in the order of the
    /// matrix (ascending column). A row whose entries are all 0, or that has none, gives its
    /// bases without a term. A row with an entry that is infinite or a NaN gives none: what
    /// such a row says of a point is not an inequality between numbers.
    ///
    /// **Assumes** that `lp.aT` is the transpose of `lp.a` with each row's entries in
    /// ascending column order and no column twice, which `CompiledLP` builds itself unless it
    /// is handed one. A scaled working copy is not refused here: it gives the bases of the
    /// scaled rows, over the scaled columns. The substitutions refuse one (their
    /// precondition), so no rounded row comes of it.
    ///
    /// Cost: O(length of row i).
    ///
    /// - Precondition: `0 ≤ i < lp.m`.
    static func mirBases(row i: Int, lp: CompiledLP) -> [MIRBase] {
        precondition(0 <= i && i < lp.m, "MIRCuts: row \(i) of \(lp.m)")
        var columns: [Int32] = []
        var coefficients: [Double] = []
        for k in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
            let a = lp.aT.values[k]
            if a == 0 { continue }
            guard a.isFinite else { return [] }
            columns.append(lp.aT.rowIndex[k])
            coefficients.append(a)
        }
        var bases: [MIRBase] = []
        if lp.ru[i].isFinite {
            bases.append(MIRBase(columns: columns, coefficients: coefficients, rhs: lp.ru[i]))
        }
        if lp.rl[i].isFinite {
            bases.append(MIRBase(columns: columns, coefficients: coefficients.map { -$0 }, rhs: -lp.rl[i]))
        }
        return bases
    }

    // MARK: CUT-19.4: variable upper bounds

    /// The variable upper bounds of `lp`: for a continuous column x, a binary column y and a
    /// bound u > 0 with `x ≤ u·y` at every point of the problem, read from the rows that say
    /// exactly that. Keyed by the continuous column.
    ///
    /// **The rows read** have exactly two stored entries that are not 0, `a_x` on a
    /// continuous column and `a_y` on a binary one, and say `x − u·y ≤ 0` on either side:
    /// - the upper side, `a_x·x + a_y·y ≤ 0` (`ru_i` is 0), with `a_x > 0` and `a_y < 0`; or
    /// - the lower side, `0 ≤ a_x·x + a_y·y` (`rl_i` is 0), with `a_x < 0` and `a_y > 0`.
    /// In both `u = |a_y| / |a_x|` (`V1_positive`, `V2_negative` of
    /// `verification/lean/MIRSubstitution.lean`).
    /// An equality row at 0 is read on the one side whose signs fit. No bound is read from:
    /// - a side that is not 0. Above 0 the row states no bound of this form
    ///   (`V6_nonzero_side`); below 0 it states a stronger one, `x ≤ u·y − c`, which is left
    ///   unread because the specification's row reads sides of 0 alone;
    /// - the other signs on either side: they say `x ≤ −u·y` (a bound that is not above 0), or
    ///   bound x from below, or say nothing of x from above;
    /// - two continuous columns, or an integer column that is not binary.
    ///
    /// **Binary** is what it is for the cover cuts: an integer column whose bounds in `lp` are
    /// exactly 0 and 1. **Continuous** is every column that is not an integer column.
    ///
    /// **The bound is rounded upward** (`Tableau.quotientUpward`): never below `|a_y| / |a_x|`.
    /// A larger bound is still one, because y is at least 0 (`V3_round_up`, and `C4_vub_rounded`
    /// for the substitution through it); the quotient to nearest can
    /// be below the exact one, and then `x ≤ u·y` fails at a point of the row with y = 1
    /// (`V4_round_down_fails`). A quotient that overflows gives no bound.
    ///
    /// **Exact points only.** `x ≤ u·y` holds at the points that satisfy the row exactly. At a
    /// point that a solver admits with a tolerance τ on the row, x can be above `u·y` by
    /// `τ / |a_x|`, which is large where `a_x` is small, and rounding u upward does not help
    /// where y is 0. The distance `t = u·y − x` of the substitution is then below 0 by as
    /// much, and the cut built on it has to carry that (CUT-20).
    ///
    /// **One bound per column:** the row of lowest index that gives one. The rows are scanned
    /// once, in order. A column with several such rows keeps the first, whichever of them a
    /// point is tight on.
    ///
    /// Cost: O(n + m + nnz).
    ///
    /// - Precondition: `lp.scaling == nil` (a scaled column is `x_j / s_j`, which is not
    ///   binary where `x_j` is).
    static func variableUpperBounds(of lp: CompiledLP) -> [Int32: (binary: Int32, bound: Double)] {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        let isInteger = lp.integerMask()
        var found: [Int32: (binary: Int32, bound: Double)] = [:]
        for i in 0..<lp.m {
            // The first two entries that are not 0, and whether there is a third.
            var first: (column: Int32, value: Double)?
            var second: (column: Int32, value: Double)?
            var others = false
            for k in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] where lp.aT.values[k] != 0 {
                let entry = (column: lp.aT.rowIndex[k], value: lp.aT.values[k])
                if first == nil {
                    first = entry
                } else if second == nil {
                    second = entry
                } else {
                    others = true
                    break
                }
            }
            guard !others, let first, let second else { continue }
            // At most one of the two orders has a continuous column and then a binary one.
            for (x, y) in [(first, second), (second, first)] {
                let (j, b) = (Int(x.column), Int(y.column))
                guard !isInteger[j], isInteger[b], lp.xl[b] == 0, lp.xu[b] == 1 else { continue }
                guard found[x.column] == nil else { continue }
                let upperSide = lp.ru[i] == 0 && x.value > 0 && y.value < 0
                let lowerSide = lp.rl[i] == 0 && x.value < 0 && y.value > 0
                guard upperSide || lowerSide else { continue }
                // A NaN entry fails both sign tests above; an infinite one is left out here.
                guard x.value.isFinite, y.value.isFinite else { continue }
                let bound = Tableau.quotientUpward(abs(y.value), abs(x.value))
                guard bound.isFinite, bound > 0 else { continue }
                found[x.column] = (binary: y.column, bound: bound)
            }
        }
        return found
    }

    // MARK: CUT-19.5: the continuous columns

    /// `base` with every continuous column replaced by its distance from a bound (§6.10 step
    /// 1), or `nil` where a continuous column has no bound to be measured from.
    ///
    /// **Per term `a_j·x_j` of a continuous column,** in the order of the base:
    /// - **a variable upper bound** `x_j ≤ u·y` (`vubs[j]`) that is tight at the point,
    ///   `|u·y* − x*_j| ≤ vubTightness`: `x_j = u·y − t`. The term becomes `(a_j·u)·y − a_j·t`:
    ///   the binary y gains `a_j·u`, t gets `−a_j`, and `rhs` is unchanged (`C3_vub` of
    ///   `verification/lean/MIRSubstitution.lean`);
    /// - otherwise **the nearer simple bound**: `x_j = xl_j + t` when `x*_j − xl_j` is at most
    ///   `xu_j − x*_j` or the upper bound is infinite: t gets `a_j` and `a_j·xl_j` goes off
    ///   `rhs` (`C1_lower`); else `x_j = xu_j − t`: t gets `−a_j` and `a_j·xu_j` goes off `rhs`
    ///   (`C2_upper`). A bound that is infinite or a NaN is no bound; a tie goes to the lower one;
    /// - a column with **no finite bound** and no tight variable upper bound: `nil`.
    ///
    /// **The integer columns** keep their terms. The binary of a variable upper bound that is
    /// used is one of them whether the base holds it or not; its coefficient is its own, if
    /// it has one, plus the gains in the order of the base, summed to nearest. A coefficient
    /// that comes to exactly 0 is not stored: `0·y` says nothing of y.
    ///
    /// **Validity.** In exact arithmetic the row returned has the slack of the base at every
    /// point (`S1_continuous`), and every t is at least 0 at the points that keep the bound it
    /// is measured from (the second halves of `C1_lower`, `C2_upper`, `C3_vub`; for a variable upper bound that is `x_j ≤ u·y`, which
    /// `variableUpperBounds` reads from a row of the problem). Whichever bound is taken, the
    /// row is the same inequality: the point decides only which form, never whether it holds.
    /// As computed, the products `a_j·u`, `a_j·xl_j`, `a_j·xu_j` and the sums are to nearest.
    /// **The size of that rounding** is that of the summands, not of what is left of them: a
    /// right-hand side that comes to nearly 0 from products of size 1e6 is off by the rounding
    /// of 1e6, and a coefficient whose gains cancel can come to 0 and be left out where the
    /// exact one is not 0. The row returned does not say how large its summands were; the cut
    /// that relaxes it reads them again from the base, the bounds and the problem (CUT-20).
    ///
    /// **`nil`** also where the right-hand side or the coefficient of an integer column does
    /// not come to a finite number, which an entry of the base that is not finite brings about.
    ///
    /// Cost: O(terms · log terms), and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - x: the point the row is wanted for, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column, of which the first `lp.n` are read; `nil`
    ///     for `lp.integerMask()`. The flags must agree with the mask `vubs` was read with on
    ///     the columns of `vubs`, and nothing checks it: the binary of a bound that is used
    ///     comes out among the integer columns whatever its flag says, and a column flagged
    ///     integer is never measured from its variable bound.
    /// - Precondition: `lp.scaling == nil`; `base.isWellFormed` and its columns are columns of
    ///   `lp`; `x` has at least `lp.n` values; `integer`, when given, has at least `lp.n`.
    static func substituteContinuous(
        _ base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)],
        integer: [Bool]? = nil
    ) -> ContinuousSubstitution? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(base.isWellFormed, "MIRCuts: a base with its columns out of order")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let isInteger = integer ?? lp.integerMask()
        precondition(isInteger.count >= lp.n, "MIRCuts: \(isInteger.count) flags for \(lp.n) columns")
        // The integer terms as they come: a column's own from the base, a gain where it arises.
        var integerTerms: [(column: Int32, coefficient: Double, gained: Bool)] = []
        var continuousTerms: [ContinuousSubstitution.Term] = []
        var rhs = base.rhs
        for (t, column) in base.columns.enumerated() {
            let (j, a) = (Int(column), base.coefficients[t])
            if a == 0 { continue }
            if isInteger[j] {
                integerTerms.append((column, a, false))
                continue
            }
            if let vub = vubs[column], abs(vub.bound * x[Int(vub.binary)] - x[j]) <= vubTightness {
                integerTerms.append((vub.binary, a * vub.bound, true))
                continuousTerms.append(
                    .init(
                        column: column, coefficient: -a,
                        kind: .variableUpperBound(binary: vub.binary, bound: vub.bound)))
                continue
            }
            let (lower, upper) = (lp.xl[j], lp.xu[j])
            if lower.isFinite && (!upper.isFinite || x[j] - lower <= upper - x[j]) {
                continuousTerms.append(.init(column: column, coefficient: a, kind: .lowerBound))
                rhs -= a * lower
            } else if upper.isFinite {
                continuousTerms.append(.init(column: column, coefficient: -a, kind: .upperBound))
                rhs -= a * upper
            } else {
                return nil
            }
        }
        guard rhs.isFinite else { return nil }
        // One term per integer column: by column; within a column its own coefficient first
        // (the base has it once at most), then its gains by position, the base's order.
        let order = integerTerms.indices.sorted {
            let (first, second) = (integerTerms[$0], integerTerms[$1])
            if first.column != second.column { return first.column < second.column }
            if first.gained != second.gained { return second.gained }
            return $0 < $1
        }
        var integerColumns: [Int32] = []
        var integerCoefficients: [Double] = []
        var p = 0
        while p < order.count {
            let column = integerTerms[order[p]].column
            var sum = integerTerms[order[p]].coefficient
            p += 1
            while p < order.count, integerTerms[order[p]].column == column {
                sum += integerTerms[order[p]].coefficient
                p += 1
            }
            guard sum.isFinite else { return nil }
            if sum != 0 {
                integerColumns.append(column)
                integerCoefficients.append(sum)
            }
        }
        return ContinuousSubstitution(
            integerColumns: integerColumns, integerCoefficients: integerCoefficients,
            continuousTerms: continuousTerms, rhs: rhs)
    }

    // MARK: CUT-19.6: the integer columns

    /// `row` with every integer column replaced by `x̄ ≥ 0` (§6.10 step 1), or `nil` where an
    /// integer column has no bound to be measured from.
    ///
    /// **Per term `a_j·x_j`,** in the order of the row, with `L = ⌊xl_j⌋` and `U = ⌈xu_j⌉`:
    /// - **complemented**, `x_j = U − x̄`, when the point is nearer to the upper bound,
    ///   `U − x*_j < x*_j − L`, or the lower bound is infinite: x̄ gets `−a_j` and `a_j·U` goes
    ///   off `rhs` (`I2_complement` of `verification/lean/MIRSubstitution.lean`);
    /// - **shifted**, `x_j = L + x̄`, otherwise (a tie too): x̄ gets `a_j` and `a_j·L` goes off
    ///   `rhs` (`I1_shift`);
    /// - a column with **no finite bound**: `nil`. A bound that is infinite or a NaN is no
    ///   bound. A column with one bound is measured from that one, wherever the point is
    ///   (§6.10: only a column "with no finite bound on the side needed" disqualifies the row).
    ///
    /// **The bounds are rounded outward to integers.** On integer bounds, which is what an
    /// integer column has but for dirt, that changes nothing: `x_j = xl_j + x̄` and
    /// `x_j = xu_j − x̄` as §6.10 has them. On a bound that is not an integer it is what keeps
    /// x̄ an integer, which the rounding of CUT-20 needs: `x − xl` is none for an integer x
    /// (`I5_fractional_bound`), `x − ⌊xl⌋` is one (`I3_integer`). And it keeps `x̄ ≥ 0` at every
    /// integer point within less than 1 of the bound (`I4_shift_nonneg`,
    /// `I4_complement_nonneg`), the points a solver admits with a tolerance; rounding inward
    /// would not (`I6_inward_rounding_loses`: a lower bound of 3.0000000001 admits 3, and
    /// 3 − 4 < 0).
    ///
    /// **`upper`** of a term is `U − L` to nearest, the upper bound of x̄ (`I7_range`), or `+∞` where
    /// the other bound is none.
    ///
    /// **Validity.** In exact arithmetic the row returned has the slack of `row` at every
    /// point (`S2_integer`), so with `substituteContinuous` before it, that of the base
    /// (`S3_slack_kept`). The
    /// coefficients are the row's or their negations, exactly; the products `a_j·L`, `a_j·U`
    /// and the differences that take them off `rhs` are to nearest.
    ///
    /// **`nil`** also where the right-hand side is not finite.
    ///
    /// Cost: O(terms).
    ///
    /// - Parameter x: the point the row is wanted for, of which the structural values are read.
    /// - Precondition: `lp.scaling == nil` (a scaled column is not an integer where the
    ///   problem's is); the integer columns of `row` are columns of `lp`; `x` has at least
    ///   `lp.n` values.
    static func substituteIntegers(_ row: ContinuousSubstitution, x: [Double], lp: CompiledLP) -> SubstitutedRow? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        var terms: [SubstitutedRow.IntegerTerm] = []
        terms.reserveCapacity(row.integerColumns.count)
        var rhs = row.rhs
        for (p, column) in row.integerColumns.enumerated() {
            let (j, a) = (Int(column), row.integerCoefficients[p])
            if a == 0 { continue }
            // Rounding leaves an infinity and a NaN as they are.
            let (lower, upper) = (lp.xl[j].rounded(.down), lp.xu[j].rounded(.up))
            let range = lower.isFinite && upper.isFinite ? upper - lower : Double.infinity
            if upper.isFinite && (!lower.isFinite || upper - x[j] < x[j] - lower) {
                terms.append(.init(column: column, coefficient: -a, complemented: true, upper: range))
                rhs -= a * upper
            } else if lower.isFinite {
                terms.append(.init(column: column, coefficient: a, complemented: false, upper: range))
                rhs -= a * lower
            } else {
                return nil
            }
        }
        guard rhs.isFinite else { return nil }
        return SubstitutedRow(integerTerms: terms, continuousTerms: row.continuousTerms, rhs: rhs)
    }
}
