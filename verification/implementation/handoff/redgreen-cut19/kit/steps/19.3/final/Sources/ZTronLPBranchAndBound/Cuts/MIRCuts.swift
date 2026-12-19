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
}
