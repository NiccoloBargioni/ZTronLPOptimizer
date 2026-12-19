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
}
