// Mixed-integer rounding cuts (specification v0.2 §6.10): the base inequality of a problem
// row and its bound substitution (CUT-19, §6.10 step 1), and after them, each under its own
// mark, the pieces of §6.10 steps 2 to 5 as group CUT-20 builds them: the relaxation, the
// rounding for a divisor, the divisors, the best of them, the complementation the other way
// and the cut on the structural columns; and after those the aggregation of rows as group
// CUT-21 builds it (§6.10, "Aggregation"): the rows to start from, the column to cancel, the
// row that cancels it, the aggregate and the cuts of an aggregation; and last the separator
// of the cut loop (CUT-22, `mirCuts`), which is what `CutLoop.separate` calls.

import ZTronLPCore
import ZTronLPNumerics

/// A base inequality `Σ_t coefficients[t]·x[columns[t]] ≤ rhs` over structural columns
/// (§6.10): one side of a problem row, as `MIRCuts.mirBases(row:lp:)` returns it, or rows
/// added together, as `MIRCuts.aggregate` returns them.
///
/// **Form.** `columns` is strictly ascending (so no column twice), `coefficients[t]` belongs
/// to `columns[t]`, and no coefficient is exactly 0. `mirBases` and `aggregate` establish
/// that, and return finite coefficients and a finite `rhs`; a base built by hand must keep
/// all of it, because the substitutions read one term per column and take the numbers as
/// finite.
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
/// `C2_upper`, `C3_vub` and, for the bound as stored, rounded upward, `C4_vub_rounded` of
/// `verification/lean/MIRSubstitution.lean`). "An integer" holds for the columns that take
/// integer values in the problem: the columns of the row are the ones the caller's flags
/// called integer (`substituteContinuous`, `integer:`), and nothing checks a flag against
/// the problem. A row with a continuous column among its integer terms is still the base,
/// but a rounding built on it is not valid.
/// In exact arithmetic it is the base inequality itself, with the same slack at every point
/// (`S3_slack_kept`, which takes as given that the terms of one integer column are summed
/// into one). As stored, each coefficient is the base's or its negation, exactly, or, for a
/// binary that gained from a variable upper bound, its own plus its gains, stored not above
/// the exact sum; `rhs` is the base's less a sum of products, stored not below the exact
/// one. So the row stored is implied by the base, in doubles, wherever the integer columns'
/// x̄ and the binaries are at least 0 (`W5_stored_row_implied`, `W6_complement_after`). What
/// each stored number gives away is in `MIRCuts.substituteContinuous`.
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
        /// The term does not hold L or U: whoever undoes the substitution takes them from the
        /// problem again, `lp.xl[column].rounded(.down)` and `lp.xu[column].rounded(.up)`, and
        /// not the bounds as they stand (with `xu` = 3.5 the term is measured from 4).
        var complemented: Bool
        /// The upper bound of `x̄`: `U − L` to nearest, or `+∞` where the column has no bound
        /// on the other side. Three edges: from 2⁵³ on the difference can be a double below
        /// the range (L = −1, U = 2⁵³ gives 2⁵³), so `upper − x̄` can be below 0 at a point of
        /// the problem; it is `+∞` also where the difference overflows; and it is below 0
        /// where the bounds cross by 1 or more (a problem without a point).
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
/// other variables, or nothing. `nil` and an empty list are always valid. Every number the
/// substitutions compute is held to second order (`Tableau.addProduct`) and stored on the
/// side on which the row stays implied by the base: a right-hand side not below the exact
/// one (`W1_weaker_side`), the coefficient of a binary that gained from a variable upper
/// bound not above the exact one (`W2_coefficient_down`). Every other coefficient is the
/// base's or its negation, exactly. So the row stored is implied by the base, in doubles,
/// wherever the integer columns' x̄ and the binaries are at least 0, as they are at every
/// point of the problem (`W5_stored_row_implied`, `W6_complement_after` of
/// `verification/lean/MIRSubstitution.lean`).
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
    /// it has one, plus the gains, stored not above that sum (below). A column that gained
    /// nothing keeps its own coefficient as it is. A coefficient stored as exactly 0 is left
    /// out: `0·y` says nothing of y.
    ///
    /// **Validity.** In exact arithmetic the row returned has the slack of the base at every
    /// point (`S1_continuous`), and every t is at least 0 at the points that keep the bound it
    /// is measured from (the second halves of `C1_lower`, `C2_upper`, `C3_vub`; for a variable upper bound that is `x_j ≤ u·y`, which
    /// `variableUpperBounds` reads from a row of the problem). Whichever bound is taken, the
    /// row is the same inequality: the point decides only which form, never whether it holds.
    /// As stored it is implied by the base, in doubles, wherever the binaries that gained are
    /// at least 0 (`W5_stored_row_implied`): `rhs` is not below the exact side
    /// (`W1_weaker_side`), the coefficient of a binary that gained is not above the exact sum
    /// (`W2_coefficient_down`, `W4_binaries_down`), and every other coefficient is the base's
    /// or its negation, exactly.
    ///
    /// **Rounding.** The side is held as a sum `(high, low, error)` that starts from the
    /// base's, and each product `a_j·xl_j` or `a_j·xu_j` is taken off it with
    /// `Tableau.addProduct`: the exact side is within `error` of `high + low`. The coefficient
    /// of a binary that gained is held the same way, from its own coefficient or 0, each gain
    /// `a_j·u` added in the order of the base. The order matters only through `error`: where
    /// `error` is 0 the number stored is fixed by the exact sum alone. At the end the pair is
    /// put in order (`Tableau.renormalized`). The side is stored as
    /// `value + (low + error)`, both additions rounded upward, so not below the exact one
    /// (`W3_side_from_accounting`); a coefficient as `value + (low − error)`, both rounded
    /// downward, so not above the exact one (`W3_coefficient_from_accounting`).
    ///
    /// **What is given away.** `error` is 0 unless an addition into the low part rounded or
    /// a product was below 2⁻⁹⁶⁸ in magnitude. Where it is 0, the side stored is the least
    /// double not below the exact side, and a coefficient the greatest double not above the
    /// exact sum: nothing is given away where the exact number is a double, and less than one
    /// unit in the last place where it is not. A side that then comes to nearly 0 from
    /// products of size 1e6 is what is left of them, not their rounding, and a coefficient
    /// whose gains cancel keeps what is left of them. Where `error` is not 0, a number stored
    /// can be farther from the exact one: by less than twice `error` and two units in the last
    /// place. That counts where the products cancel and the additions of their remainders into
    /// the low part round: the low part is then the whole number, and what those additions
    /// round away can be several units in its last place.
    ///
    /// **`nil`** also where the right-hand side or the coefficient of an integer column does
    /// not come to a finite number, which an entry of the base that is not finite brings about
    /// (the sum's `error` is then `+∞`).
    ///
    /// Cost: O(terms · log terms), and O(n) for the flags when they are not handed in. Per
    /// product taken off the side or gain added to a coefficient, one `Tableau.addProduct`
    /// (a multiplication, a fused multiply-add and about thirty additions); per sum stored,
    /// a dozen additions more.
    ///
    /// - Parameters:
    ///   - x: the point the row is wanted for, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column, of which the first `lp.n` are read; `nil`
    ///     for `lp.integerMask()`. The flags must agree with the mask `vubs` was read with on
    ///     the columns of `vubs`, and nothing checks it: the binary of a bound that is used
    ///     comes out among the integer columns whatever its flag says, and a column flagged
    ///     integer is never measured from its variable bound. A column flagged integer must
    ///     take integer values at the points the cut is to hold at: it comes out as an
    ///     integer column of the row, and what is rounded on it later is valid for integers.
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
        // The integer terms as they come: a column's own coefficient from the base (`bound`
        // nil), and a gain `a·u` where it arises, as its two factors.
        var integerTerms: [(column: Int32, coefficient: Double, bound: Double?)] = []
        var continuousTerms: [ContinuousSubstitution.Term] = []
        // The right-hand side to second order, from the base's.
        var (high, low, error) = (base.rhs, 0.0, 0.0)
        for (t, column) in base.columns.enumerated() {
            let (j, a) = (Int(column), base.coefficients[t])
            if a == 0 { continue }
            if isInteger[j] {
                integerTerms.append((column, a, nil))
                continue
            }
            if let vub = vubs[column], abs(vub.bound * x[Int(vub.binary)] - x[j]) <= vubTightness {
                integerTerms.append((vub.binary, a, vub.bound))
                continuousTerms.append(
                    .init(
                        column: column, coefficient: -a,
                        kind: .variableUpperBound(binary: vub.binary, bound: vub.bound)))
                continue
            }
            let (lower, upper) = (lp.xl[j], lp.xu[j])
            if lower.isFinite && (!upper.isFinite || x[j] - lower <= upper - x[j]) {
                continuousTerms.append(.init(column: column, coefficient: a, kind: .lowerBound))
                Tableau.addProduct(-a, lower, high: &high, low: &low, error: &error)
            } else if upper.isFinite {
                continuousTerms.append(.init(column: column, coefficient: -a, kind: .upperBound))
                Tableau.addProduct(-a, upper, high: &high, low: &low, error: &error)
            } else {
                return nil
            }
        }
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        // One term per integer column: by column; within a column its own coefficient first
        // (the base has it once at most), then its gains by position, the base's order.
        let order = integerTerms.indices.sorted {
            let (first, second) = (integerTerms[$0], integerTerms[$1])
            if first.column != second.column { return first.column < second.column }
            if (first.bound == nil) != (second.bound == nil) { return first.bound == nil }
            return $0 < $1
        }
        var integerColumns: [Int32] = []
        var integerCoefficients: [Double] = []
        var p = 0
        while p < order.count {
            let column = integerTerms[order[p]].column
            var end = p + 1
            while end < order.count, integerTerms[order[end]].column == column { end += 1 }
            let coefficient: Double
            if end == p + 1, integerTerms[order[p]].bound == nil {
                // It gained nothing: its own coefficient, as it is.
                coefficient = integerTerms[order[p]].coefficient
            } else {
                // Its own coefficient (first in the order) or 0, and each gain, to second
                // order; stored not above the exact sum.
                var (high, low, error) = (0.0, 0.0, 0.0)
                for q in p..<end {
                    let term = integerTerms[order[q]]
                    if let bound = term.bound {
                        Tableau.addProduct(term.coefficient, bound, high: &high, low: &low, error: &error)
                    } else {
                        high = term.coefficient
                    }
                }
                guard let stored = storedDownward(high: high, low: low, error: error) else { return nil }
                coefficient = stored
            }
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                integerColumns.append(column)
                integerCoefficients.append(coefficient)
            }
            p = end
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
    /// - **complemented**, `x_j = U − x̄`, when the upper bound is one and the point is nearer
    ///   to it, `U − x*_j < x*_j − L`, or there is no lower bound: x̄ gets `−a_j` and `a_j·U`
    ///   goes off `rhs` (`I2_complement` of `verification/lean/MIRSubstitution.lean`);
    /// - **shifted**, `x_j = L + x̄`, otherwise (a tie too, and a point that is a NaN): x̄ gets
    ///   `a_j` and `a_j·L` goes off `rhs` (`I1_shift`). The nearness is measured from L and U,
    ///   the rounded bounds, not from `xl_j` and `xu_j`;
    /// - a term with **the coefficient 0** is no term: it is left out, and its column, free
    ///   or not, disqualifies nothing;
    /// - a column with **no finite bound**: `nil`. A bound that is infinite or a NaN is no
    ///   bound. A column with one bound is measured from that one, wherever the point is
    ///   (§6.10: only a column "with no finite bound on the side needed" disqualifies the row).
    ///
    /// **The bounds are rounded outward to integers.** On integer bounds, which is what an
    /// integer column has but for dirt, that changes nothing: `x_j = xl_j + x̄` and
    /// `x_j = xu_j − x̄` as §6.10 has them. On a bound that is not an integer it is what keeps
    /// x̄ an integer, which the rounding of CUT-20 needs: `x − xl` is none for an integer x
    /// (`I5_fractional_bound`, an instance), `x − ⌊xl⌋` is one (`I3_integer`). And it keeps `x̄ ≥ 0` at every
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
    /// coefficients are the row's or their negations, exactly, and `rhs` is not below the
    /// exact side. So the row stored is implied by `row` at every point (`W1_weaker_side`;
    /// `W6_complement_after` for a binary complemented after its coefficient was stored), and
    /// by the base wherever the integer columns' x̄ and the binaries are at least 0.
    ///
    /// **Rounding.** The side is held to second order as in `substituteContinuous`: from
    /// `row.rhs`, which is already on the safe side, each `a_j·L` or `a_j·U` is taken off with
    /// `Tableau.addProduct`, and the result is stored upward again, with what that gives away
    /// as there.
    ///
    /// **`nil`** also where the right-hand side is not finite.
    ///
    /// Cost: O(terms): per term one `Tableau.addProduct` (a multiplication, a fused
    /// multiply-add and about thirty additions); a dozen additions more to store the side.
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
        // The right-hand side to second order, from the row's.
        var (high, low, error) = (row.rhs, 0.0, 0.0)
        for (p, column) in row.integerColumns.enumerated() {
            let (j, a) = (Int(column), row.integerCoefficients[p])
            if a == 0 { continue }
            // Rounding leaves an infinity and a NaN as they are.
            let (lower, upper) = (lp.xl[j].rounded(.down), lp.xu[j].rounded(.up))
            let range = lower.isFinite && upper.isFinite ? upper - lower : Double.infinity
            if upper.isFinite && (!lower.isFinite || upper - x[j] < x[j] - lower) {
                terms.append(.init(column: column, coefficient: -a, complemented: true, upper: range))
                Tableau.addProduct(-a, upper, high: &high, low: &low, error: &error)
            } else if lower.isFinite {
                terms.append(.init(column: column, coefficient: a, complemented: false, upper: range))
                Tableau.addProduct(-a, lower, high: &high, low: &low, error: &error)
            } else {
                return nil
            }
        }
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        return SubstitutedRow(integerTerms: terms, continuousTerms: row.continuousTerms, rhs: rhs)
    }

    // MARK: Sums stored on the side that keeps the row implied

    /// A sum held as `(high, low, error)` (`Tableau.addProduct`), stored as a double not below
    /// it: after `Tableau.renormalized`, `value + (low + error)` with both additions rounded
    /// upward (`W3_side_from_accounting`). `nil` where that is not finite: where the sum's
    /// `error` is `+∞`, and where the number stored overflows.
    private static func storedUpward(high: Double, low: Double, error: Double) -> Double? {
        let sum = Tableau.renormalized(high: high, low: low, error: error)
        let stored = Tableau.sumUpward(sum.value, Tableau.sumUpward(sum.low, sum.error))
        return sum.error.isFinite && stored.isFinite ? stored : nil
    }

    /// The same sum stored as a double not above it: `value + (low − error)` with both
    /// additions rounded downward, computed as the negation of `−value + (−low + error)`
    /// rounded upward (`W3_coefficient_from_accounting`). `nil` where that is not finite.
    private static func storedDownward(high: Double, low: Double, error: Double) -> Double? {
        let sum = Tableau.renormalized(high: high, low: low, error: error)
        let stored = -Tableau.sumUpward(-sum.value, Tableau.sumUpward(-sum.low, sum.error))
        return sum.error.isFinite && stored.isFinite ? stored : nil
    }
}

// MARK: - CUT-20.1: the relaxation

/// A substituted row after the relaxation (§6.10 step 2), as `MIRCuts.relaxed` returns it:
///
///     Σ a′_j·x̄_j  −  s  ≤  rhs,        s = Σ_k weight_k·t_k
///
/// At the points of the problem every `x̄_j` is an integer that is at least 0 and every `t_k`
/// is at least 0, as in the `SubstitutedRow` it comes from. Every weight is above 0, so `s`
/// is at least 0 there; the one exception is a weight that is a NaN, which `relaxed` keeps
/// where a coefficient was one and for which `mirRow` gives no row.
struct RelaxedRow: Sendable, Equatable {
    /// One continuous term that stays: the distance `t` of a column from a bound, and what it
    /// weighs.
    struct SlackTerm: Sendable, Equatable {
        /// The structural column `x` that `t` is measured on.
        var column: Int32
        /// What `t` weighs in `s`: `−c′`, above 0 (a NaN where c′ was one). The row holds
        /// `−weight·t`.
        var weight: Double
        /// The bound `t` is measured from.
        var kind: ContinuousSubstitution.Kind
    }

    /// The integer terms, as the substituted row has them.
    var integerTerms: [SubstitutedRow.IntegerTerm]
    /// The terms of `s`, in the order of the substituted row.
    var slackTerms: [SlackTerm]
    /// `b′`.
    var rhs: Double
}

extension MIRCuts {
    /// `row` without the continuous terms that can only help it (§6.10 step 2): a term
    /// `c′·t` with `c′ ≥ 0` is dropped, and the others make `s = Σ (−c′)·t`. The integer terms
    /// and `b′` are the row's own.
    ///
    /// **Validity.** A term `c′·t` with `c′ ≥ 0` is at least 0 wherever `t ≥ 0`, so the row
    /// without it holds wherever the row does (`R1_drop`, `R2_relax` of
    /// `verification/lean/MIRRounding.lean`). Not conversely: the relaxed row holds at points
    /// where the row does not (`R4_not_conversely`). Nothing is computed: every number is the
    /// row's or its negation, exactly.
    ///
    /// **Which terms stay** is asked as "not `c′ ≥ 0`": a coefficient below 0, and one that is
    /// a NaN, which then is a weight that is a NaN and stops the rounding (`mirRow` gives no
    /// row for it). A coefficient of 0, with either sign, is dropped.
    ///
    /// Cost: O(terms).
    static func relaxed(_ row: SubstitutedRow) -> RelaxedRow {
        var slackTerms: [RelaxedRow.SlackTerm] = []
        for term in row.continuousTerms where !(term.coefficient >= 0) {
            slackTerms.append(.init(column: term.column, weight: -term.coefficient, kind: term.kind))
        }
        return RelaxedRow(integerTerms: row.integerTerms, slackTerms: slackTerms, rhs: row.rhs)
    }
}

// MARK: - CUT-20.2: the rounding for a divisor

/// A relaxed row rounded for a divisor (§6.10 step 3), as `MIRCuts.mirRow` returns it:
///
///     Σ G_j·x̄_j  −  Σ ω_k·t_k  ≤  rhs
///
/// in the variables of the relaxed row it was made from, term for term: `integerTerms[p]` is
/// that row's `integerTerms[p]` with `G_p` as its coefficient (a coefficient of 0 stays a
/// term, so that the two rows are read with the same point), `slackTerms[q]` its
/// `slackTerms[q]` with `ω_q` as its weight, and `rhs` is `⌊β⌋`.
struct MIRRow: Sendable, Equatable {
    /// The integer terms of the relaxed row; `coefficient` is `G_j`.
    var integerTerms: [SubstitutedRow.IntegerTerm]
    /// The slack terms of the relaxed row; `weight` is `ω_k`, at least 0: the row holds
    /// `−ω_k·t_k`.
    var slackTerms: [RelaxedRow.SlackTerm]
    /// `⌊β⌋`, an integer.
    var rhs: Double
}

extension MIRCuts {
    /// The least fraction of `b′/δ` for which a row is rounded (§6.10 step 3; 0.05,
    /// `BranchAndBoundConstants.mirMinFraction`).
    static let minFraction = BranchAndBoundConstants.mirMinFraction
    /// The largest such fraction (0.95, `BranchAndBoundConstants.mirMaxFraction`).
    static let maxFraction = BranchAndBoundConstants.mirMaxFraction

    /// The mixed-integer rounding of `r` for the divisor `delta` (§6.10 step 3), or `nil`.
    ///
    /// **The formula.** With `β = b′/δ`, `f = β − ⌊β⌋`, `ā_j = a′_j/δ` and
    /// `f_j = ā_j − ⌊ā_j⌋`:
    ///
    ///     Σ (⌊ā_j⌋ + max(0, f_j − f)/(1 − f))·x̄_j  −  Σ (weight_k/(δ·(1 − f)))·t_k  ≤  ⌊β⌋
    ///
    /// It holds at every point of the relaxed row with every `x̄_j` an integer that is at
    /// least 0 and every `t_k` at least 0 (`M3_cut` of `verification/lean/MIRRounding.lean`,
    /// after `D1_divide`). It needs all three: `M5_needs_integers`, `M6a_needs_nonneg_x`,
    /// `M6b_needs_nonneg_s`.
    ///
    /// **`nil`** unless `minFraction ≤ f ≤ maxFraction` (0.05 and 0.95), for the f that is
    /// computed (below); for a `delta` that is not above 0 or not finite; and where a number
    /// of the row or of the result is not finite, or a weight is below 0 or a NaN.
    ///
    /// **Every number is rounded to the side on which the row stays implied.** The doubles
    /// stored are not the formula's numbers; they are numbers for which the row stored is
    /// implied by the relaxed row (`D5_stored_cut_implied`):
    /// - `β̂`, the quotient `b′/δ` rounded upward (`D2_weaker_row`), `k = ⌊β̂⌋`, and
    ///   `f = β̂ − k` rounded upward: `b′/δ ≤ k + f`. The difference is a double for `β̂ ≥ 0`;
    ///   below 0 it can round (`β̂ = −1e-20` has the fraction `1 − 1e-20`);
    /// - per integer term `â`, the quotient `a′/δ` rounded downward, `n = ⌊â⌋`, and
    ///   `g = â − n` rounded downward: `n + g ≤ a′/δ` and `0 ≤ g < 1`. To nearest `g` can
    ///   come to 1, and the coefficient to `n + 1`, above the formula's;
    /// - the coefficient `G(n, g, f)`: `n` where `g ≤ f`, else `n + (g − f)/(1 − f)` with
    ///   the difference rounded downward, `1 − f` upward, the quotient downward and the sum
    ///   downward: not above `G(n, g, f)` (`D3_coefficient_rounded`);
    /// - per slack term `(weight/δ)/(1 − f)` with both quotients rounded upward and `1 − f`
    ///   downward: not below the exact one (`D4_slack_rounded`);
    /// - `rhs = k`, exactly.
    /// A coefficient of an integer term that is smaller, and a weight that is larger, make a
    /// weaker row because `x̄ ≥ 0` and `t ≥ 0`.
    ///
    /// **What is given away.** Against the formula on the row's own numbers, each stored
    /// coefficient is not above the formula's and each weight not below it, and they differ
    /// by rounding, which is not always small beside 1: a unit in the last place of the
    /// coefficient stored (`(2⁵⁰ + 0.75)x̄ ≤ 0.3` is stored with 2⁵⁰ + 0.5 where the formula
    /// has 2⁵⁰ + 0.643), and a unit in the last place of `β` or of `ā` taken over `1 − f`
    /// twice, which is at least 0.05 (5.8e-7 on the coefficient 1e9 of `a′ = 1e9/3`,
    /// `b′ = 0.25`, `δ = 1/3`). Where every quotient, difference and sum of the formula is a
    /// double (the exact rows of the tests), the row stored is the formula's, exactly.
    /// Dyadic data alone does not make it so (`0.5x̄ ≤ 0.25` has the coefficient 1/3), and
    /// numbers so small that a remainder underflows (a product below 2⁻⁹⁶⁸) are stepped to
    /// the safe side though their quotient is exact.
    ///
    /// **The window is read on the computed f,** which is not below the exact fraction of
    /// the doubles and is above it by rounding at most (a unit in the last place of `β`).
    /// What a decimal side loses is more than that and comes from how it is stored: 3.95 is
    /// a double above 3.95 and its fraction is above the double 0.95, so `x̄ ≤ 3.95` is
    /// refused, and so are 74 of the 100 rows `x̄ ≤ k + 0.95` with k below 100 and 74 of the
    /// 100 rows `x̄ ≤ k + 0.05` (§13.17, item 50).
    ///
    /// Cost: O(terms); per integer term two divisions and a few additions.
    ///
    /// - Parameter delta: the divisor δ.
    static func mirRow(_ r: RelaxedRow, delta: Double) -> MIRRow? {
        guard delta > 0, delta.isFinite, r.rhs.isFinite else { return nil }
        // β̂ is not below b′/δ; f is not below β̂ − k.
        let beta = quotientUpward(signed: r.rhs, delta)
        guard beta.isFinite else { return nil }
        let k = beta.rounded(.down)
        let f = Tableau.sumUpward(beta, -k)
        guard f >= minFraction, f <= maxFraction else { return nil }
        // 1 − f, not below it and not above it.
        let restUpward = Tableau.sumUpward(1, -f)
        let restDownward = -Tableau.sumUpward(f, -1)
        var row = MIRRow(integerTerms: r.integerTerms, slackTerms: r.slackTerms, rhs: k)
        for (p, term) in r.integerTerms.enumerated() {
            // â is not above a′/δ; n + g is not above â.
            let ratio = quotientDownward(signed: term.coefficient, delta)
            guard ratio.isFinite else { return nil }
            let n = ratio.rounded(.down)
            let g = -Tableau.sumUpward(n, -ratio)
            var coefficient = n
            if g > f {
                let excess = -Tableau.sumUpward(f, -g)
                let share = quotientDownward(excess, restUpward)
                coefficient = -Tableau.sumUpward(-n, -share)
            }
            guard coefficient.isFinite else { return nil }
            row.integerTerms[p].coefficient = coefficient
        }
        for (q, term) in r.slackTerms.enumerated() {
            guard term.weight >= 0, term.weight.isFinite else { return nil }
            let weight = Tableau.quotientUpward(Tableau.quotientUpward(term.weight, delta), restDownward)
            guard weight.isFinite else { return nil }
            row.slackTerms[q].weight = weight
        }
        return row
    }

    // MARK: Quotients rounded to a side

    /// `x / y` rounded downward, for `x ≥ 0` and `y > 0`: never below 0 and, where it is
    /// finite, never above the exact quotient. Where the division overflows it is `+∞`,
    /// which is above: every caller refuses what is not finite. Otherwise the mirror of
    /// `Tableau.quotientUpward`: the computed quotient where the
    /// division was exact or rounded down, the next double below it where it rounded up,
    /// which the remainder `x − q·y` says (one fused multiply-add). A quotient whose product
    /// with `y` is below `Tableau.smallestCertifiedProduct`, or that is subnormal, is stepped
    /// down without asking: that remainder is not to be trusted. Infinite or not a number
    /// where the computed quotient is.
    static func quotientDownward(_ x: Double, _ y: Double) -> Double {
        let q = x / y
        if x == 0 || !q.isFinite || q == 0 { return q }
        let uncertain = q * y < Tableau.smallestCertifiedProduct || q.isSubnormal
        return (x.addingProduct(-q, y) < 0 || uncertain) ? q.nextDown : q
    }

    /// `x / y` rounded downward for `x` of either sign and `y > 0`: below 0 it is the
    /// quotient of the magnitudes rounded upward, negated.
    private static func quotientDownward(signed x: Double, _ y: Double) -> Double {
        x >= 0 ? quotientDownward(x, y) : -Tableau.quotientUpward(-x, y)
    }

    /// `x / y` rounded upward for `x` of either sign and `y > 0`.
    private static func quotientUpward(signed x: Double, _ y: Double) -> Double {
        x >= 0 ? Tableau.quotientUpward(x, y) : -quotientDownward(-x, y)
    }
}

// MARK: - CUT-20.3: the divisors

/// A point in the variables of a relaxed row: the value of each `x̄` and of each `t`.
/// `MIRCuts.point(of:x:lp:)` reads one from a point of the problem.
struct MIRPoint: Sendable, Equatable {
    /// `x̄*` of each integer term, in the order of the row's `integerTerms`.
    var integer: [Double]
    /// `t*` of each slack term, in the order of the row's `slackTerms`.
    var slack: [Double]
}

extension MIRCuts {
    /// The most divisors `divisors` returns (§6.10 step 4; 6,
    /// `BranchAndBoundConstants.mirMaxDivisors`).
    static let maxDivisors = BranchAndBoundConstants.mirMaxDivisors
    /// How near two coefficients must be, relative to the larger, to be one divisor (1e-9,
    /// `BranchAndBoundConstants.mirDivisorTolerance`).
    static let divisorTolerance = BranchAndBoundConstants.mirDivisorTolerance

    /// The divisors δ to round `r` for at `point` (§6.10 step 4): the distinct `|a′_j|` of the
    /// integer terms whose `x̄*_j` is strictly between 0 and its upper bound, those of the
    /// largest `x̄*_j` first, at most `maxDivisors`.
    ///
    /// **Which terms.** `0 < x̄*_j < upper_j`, by comparisons of doubles and with no
    /// tolerance: a value of 1e-12 counts as between the bounds, a value of exactly 0 does
    /// not. A term without an upper bound (`upper` is `+∞`) needs `x̄*_j > 0` alone. A value
    /// that is a NaN or infinite is not between anything. A coefficient that is 0 or not
    /// finite gives no divisor.
    ///
    /// **The order.** By `x̄*_j`, the largest first; among equal values, by position in the
    /// row (ascending column).
    ///
    /// **Distinct.** A coefficient within `divisorTolerance`, relative to the larger of the
    /// two, of a divisor already taken is that divisor again, and the one taken first (the
    /// larger `x̄*`) is the number returned. "Within 1e-9 of" is not transitive: of three
    /// coefficients in a chain, each within 1e-9 of the next and the ends not of each other,
    /// both ends are returned unless the middle one is met first, and then it alone is.
    ///
    /// **Validity.** None is at stake: every `delta > 0` gives a valid row or none (`mirRow`).
    /// The list decides which rows are tried.
    ///
    /// Cost: O(terms · log terms) for the order; each term is compared with at most
    /// `maxDivisors` numbers.
    ///
    /// - Precondition: `point.integer` has one value per integer term of `r`.
    static func divisors(_ r: RelaxedRow, at point: MIRPoint) -> [Double] {
        precondition(
            point.integer.count == r.integerTerms.count,
            "MIRCuts: a point of \(point.integer.count) values for \(r.integerTerms.count) integer terms")
        let eligible = r.integerTerms.indices
            .filter { p in
                let (value, term) = (point.integer[p], r.integerTerms[p])
                return value > 0 && value < term.upper && term.coefficient != 0 && term.coefficient.isFinite
            }
            .sorted { point.integer[$0] != point.integer[$1] ? point.integer[$0] > point.integer[$1] : $0 < $1 }
        var found: [Double] = []
        for p in eligible {
            let candidate = abs(r.integerTerms[p].coefficient)
            if found.contains(where: { abs(candidate - $0) <= divisorTolerance * max(candidate, $0) }) { continue }
            found.append(candidate)
            if found.count == maxDivisors { break }
        }
        return found
    }
}

// MARK: - CUT-20.4: the best divisor

extension MIRRow {
    /// `Σ G_j·x̄*_j − Σ ω_k·t*_k − rhs`: above 0 where `point` violates the row, by that
    /// much. Summed to nearest, in the order of the terms: a figure to choose rows by, on
    /// which nothing of a row's validity rests.
    ///
    /// - Precondition: `point` has one value per term of the row.
    func violation(at point: MIRPoint) -> Double {
        precondition(
            point.integer.count == integerTerms.count && point.slack.count == slackTerms.count,
            "MIRRow: a point of \(point.integer.count) + \(point.slack.count) values for \(integerTerms.count) + \(slackTerms.count) terms")
        var activity = 0.0
        for (p, term) in integerTerms.enumerated() { activity += term.coefficient * point.integer[p] }
        for (q, term) in slackTerms.enumerated() { activity -= term.weight * point.slack[q] }
        return activity - rhs
    }

    /// The efficacy of the row at `point` in the substituted space (§6.10 step 4): the
    /// violation over `√(Σ G_j² + Σ ω_k²)`, the Euclidean norm of the coefficients of the
    /// `x̄` and the `t`. `nil` where the norm is 0 (a row without a coefficient has no
    /// distance to measure: it cuts off nothing, or with a side below 0 everything) or the
    /// norm or the quotient is not finite. The square of a number above 1.34e154 overflows,
    /// so a row with such a coefficient has no efficacy though its quotient is a double.
    ///
    /// - Precondition: as `violation(at:)`.
    func efficacy(at point: MIRPoint) -> Double? {
        var squares = 0.0
        for term in integerTerms { squares += term.coefficient * term.coefficient }
        for term in slackTerms { squares += term.weight * term.weight }
        let norm = squares.squareRoot()
        let efficacy = violation(at: point) / norm
        return norm > 0 && norm.isFinite && efficacy.isFinite ? efficacy : nil
    }
}

extension MIRCuts {
    /// What the best divisor is divided by for three rows more (§6.10 step 4; 2, 4 and 8,
    /// `BranchAndBoundConstants.mirHalvings`).
    static let halvings = BranchAndBoundConstants.mirHalvings

    /// The most efficacious rounding of `r` at `point` (§6.10 step 4) and its divisor, or
    /// `nil` where no row that is tried is violated.
    ///
    /// **The rows tried.** `mirRow(r, delta:)` for each of `divisors(r, at: point)`, in that
    /// order. The best of them is the one of the highest efficacy, whatever its sign; among
    /// equal efficacies the one of the larger δ. Then that divisor over 2, over 4 and over
    /// 8 (each a division of the best divisor itself, exact but for underflow). A divisor
    /// that gives no row, or a row without an efficacy (`MIRRow.efficacy(at:)`), is passed
    /// over.
    ///
    /// **The answer** is the row of the highest efficacy among all of those, if that
    /// efficacy is above 0; among equal efficacies the one of the larger δ: a part of the
    /// best divisor replaces it only where its efficacy is strictly higher. An efficacy of 0
    /// or below is no answer: the row is not violated at the point.
    ///
    /// **Where no divisor of the list gives a row, nothing is divided** and the answer is
    /// `nil`: there is no best one to take parts of. (The list was empty, or for each of its
    /// divisors the fraction of `b′/δ` was outside the window, a quotient was not finite, or
    /// the row had no efficacy; a part of one of them could give a row. §6.10 has "the best
    /// of them divided by 2, 4 and 8".)
    ///
    /// **Validity.** Every row returned is a `mirRow` of `r`, valid by what is said there.
    /// The efficacies choose among valid rows and are computed to nearest.
    ///
    /// Cost: at most `maxDivisors` + 3 roundings of the row and as many efficacies.
    ///
    /// - Precondition: `point` has one value per term of `r`.
    static func bestMIRRow(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double)? {
        guard let best = bestRounding(r, at: point) else { return nil }
        return (best.row, best.delta)
    }

    /// `bestMIRRow` with the efficacy of its answer, which is above 0.
    static func bestRounding(_ r: RelaxedRow, at point: MIRPoint) -> (row: MIRRow, delta: Double, efficacy: Double)? {
        precondition(
            point.integer.count == r.integerTerms.count && point.slack.count == r.slackTerms.count,
            "MIRCuts: a point of \(point.integer.count) + \(point.slack.count) values for \(r.integerTerms.count) + \(r.slackTerms.count) terms")
        func rounding(_ delta: Double) -> (row: MIRRow, delta: Double, efficacy: Double)? {
            guard let row = mirRow(r, delta: delta), let efficacy = row.efficacy(at: point) else { return nil }
            return (row, delta, efficacy)
        }
        var best: (row: MIRRow, delta: Double, efficacy: Double)?
        for delta in divisors(r, at: point) {
            guard let tried = rounding(delta) else { continue }
            if let held = best, !(tried.efficacy > held.efficacy || (tried.efficacy == held.efficacy && tried.delta > held.delta)) {
                continue
            }
            best = tried
        }
        guard let first = best else { return nil }
        var winner = first
        // The parts come in descending order, so among equal efficacies the larger δ is kept.
        for part in halvings {
            guard let tried = rounding(first.delta / part), tried.efficacy > winner.efficacy else { continue }
            winner = tried
        }
        return winner.efficacy > 0 ? winner : nil
    }
}

// MARK: - CUT-20.5: complementing the other way

extension MIRCuts {
    /// By how much the efficacy must rise for a term to stay complemented the other way
    /// (§6.10 step 4; 1e-9, `BranchAndBoundConstants.mirComplementationGain`).
    static let complementationGain = BranchAndBoundConstants.mirComplementationGain
    /// 2⁵³: below it the `upper` of an integer term is its range `U − L` exactly, and the
    /// term can be complemented the other way.
    static let exactRangeLimit = 9_007_199_254_740_992.0

    /// `r` with its integer term `p` substituted the other way (§6.10 step 4), and `point`
    /// in the variables of that row; or `nil` where the term cannot be turned.
    ///
    /// **The change.** With R the term's `upper`, `x̄ = R − x̄′`: the term `a′·x̄` becomes
    /// `(−a′)·x̄′`, `a′·R` goes off the right-hand side, the term's `complemented` is turned
    /// over and `upper` stays (`K1_complement` of `verification/lean/MIRRounding.lean`). A
    /// term that was `x − L` is now `U − x` and the other way round, which is what
    /// `complemented` says of it; done twice, the row is the first one again (`K4_twice`).
    /// The point's `x̄*` becomes `R − x̄*`, to nearest.
    ///
    /// **Validity.** `x̄′ = R − x̄` is an integer, and at least 0 wherever `x̄ ≤ R`
    /// (`K2_range`), so the row returned is one a rounding may be built on. That needs R to
    /// be the range itself. `upper` is `U − L` to nearest: below 2⁵³ that is the range,
    /// exactly, because a difference of two integers below 2⁵³ is a double. From 2⁵³ on it
    /// can be a double below the range, and `x̄′` would be below 0 at a point of the problem
    /// (`K3_range_below_loses`): **`nil`** there, and for an `upper` that is `+∞`, a NaN or
    /// below 0. The coefficient is negated, exactly; the right-hand side is held to second
    /// order (`Tableau.addProduct`) and stored not below the exact one, so the row stored is
    /// implied by `r`. **`nil`** also where it is not finite.
    ///
    /// - Precondition: `p` is a term of `r`, and `point.integer` has one value per integer
    ///   term of `r`.
    static func complemented(_ r: RelaxedRow, term p: Int, at point: MIRPoint) -> (row: RelaxedRow, point: MIRPoint)? {
        precondition(r.integerTerms.indices.contains(p), "MIRCuts: term \(p) of \(r.integerTerms.count)")
        precondition(
            point.integer.count == r.integerTerms.count,
            "MIRCuts: a point of \(point.integer.count) values for \(r.integerTerms.count) integer terms")
        let term = r.integerTerms[p]
        guard term.upper >= 0, term.upper < exactRangeLimit else { return nil }
        var (high, low, error) = (r.rhs, 0.0, 0.0)
        Tableau.addProduct(-term.coefficient, term.upper, high: &high, low: &low, error: &error)
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        var (row, moved) = (r, point)
        row.integerTerms[p].coefficient = -term.coefficient
        row.integerTerms[p].complemented.toggle()
        row.rhs = rhs
        moved.integer[p] = term.upper - point.integer[p]
        return (row, moved)
    }

    /// The complementation pass (§6.10 step 4): each integer term of `r` whose `x̄*` is
    /// strictly between its bounds is substituted the other way, one at a time in the order
    /// of the row (ascending column), and the change is kept when the efficacy of
    /// `bestMIRRow` rises by more than `complementationGain`.
    ///
    /// **Per term,** with the row and the point as the kept changes before it left them:
    /// `0 < x̄* < upper` (as in `divisors`: exact comparisons) and `complemented(_:term:at:)`
    /// gives a row. The efficacy of `bestMIRRow` on that row at its point is compared with
    /// the one held; a row without a violated rounding counts as 0. Above the one held by
    /// more than `complementationGain` (absolute), the change is kept and is what the next
    /// term starts from; otherwise the term stays as it was.
    ///
    /// **The answer** is the row and the point after the pass, in the variables the kept
    /// changes left, and the best rounding of that row there: `nil` where it has none, and
    /// then nothing was kept. The efficacy never goes down: it starts as `bestMIRRow`'s on
    /// `r` and each kept change raises it.
    ///
    /// **Validity.** Every row of the pass is `r` in other variables, with the right-hand
    /// side stored not below the exact one (`complemented`), and the rounding returned is a
    /// `mirRow` of the last of them. Which changes are kept decides which valid row comes
    /// back, and nothing else. A term the first substitution left at a multiple of a divisor
    /// gives the same cut both ways for that divisor (`K5_multiple`, `K5_cut_coefficient`);
    /// its change is kept only where another divisor gains by it, as on `x̄₁ + 2x̄₂ ≤ 4.5` at
    /// (2.25, 1): turning x̄₁ leaves the cut of δ = 1 as it is and raises that of δ = 2.
    ///
    /// Cost: one `bestMIRRow` for `r` and one per term strictly between its bounds, each of
    /// them O(terms·log terms): the square of the number of terms and more, with no cap
    /// (§13.17, item 50).
    ///
    /// - Precondition: `point` has one value per term of `r`.
    static func complementationPass(
        _ r: RelaxedRow, at point: MIRPoint
    ) -> (row: RelaxedRow, point: MIRPoint, best: (row: MIRRow, delta: Double)?) {
        var (row, moved) = (r, point)
        var best = bestRounding(row, at: moved)
        for p in r.integerTerms.indices {
            let (value, upper) = (moved.integer[p], row.integerTerms[p].upper)
            guard value > 0, value < upper, let turned = complemented(row, term: p, at: moved) else { continue }
            let candidate = bestRounding(turned.row, at: turned.point)
            if (candidate?.efficacy ?? 0) > (best?.efficacy ?? 0) + complementationGain {
                (row, moved, best) = (turned.row, turned.point, candidate)
            }
        }
        return (row, moved, best.map { ($0.row, $0.delta) })
    }
}

// MARK: - CUT-20.6: the cut

extension MIRCuts {
    /// `x` in the variables of `r`: `x̄* = x_j − L` or `U − x_j` for each integer term, as its
    /// `complemented` says, with `L = ⌊xl_j⌋` and `U = ⌈xu_j⌉`; `t* = x_j − xl_j`,
    /// `xu_j − x_j` or `bound·y − x_j` for each slack term, as its kind says. Each to
    /// nearest. At a point that a solver admits with a tolerance a value can be below 0 by
    /// that tolerance (and a `t` on a variable upper bound by more: `variableUpperBounds`).
    ///
    /// - Precondition: the columns of `r` are columns of `lp`, and `x` has at least `lp.n`
    ///   values.
    static func point(of r: RelaxedRow, x: [Double], lp: CompiledLP) -> MIRPoint {
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let integer = r.integerTerms.map { term -> Double in
            let j = Int(term.column)
            return term.complemented ? lp.xu[j].rounded(.up) - x[j] : x[j] - lp.xl[j].rounded(.down)
        }
        let slack = r.slackTerms.map { term -> Double in
            let j = Int(term.column)
            switch term.kind {
            case .lowerBound: return x[j] - lp.xl[j]
            case .upperBound: return lp.xu[j] - x[j]
            case .variableUpperBound(let binary, let bound): return bound * x[Int(binary)] - x[j]
            }
        }
        return MIRPoint(integer: integer, slack: slack)
    }

    /// `row` on the structural columns of `lp` (§6.10 step 5): the substitutions undone, as a
    /// cut of family `.mir`; or `nil`.
    ///
    /// **Per term.** An integer term `G·x̄` is `G·(x − L)` or `G·(U − x)`: `G` or `−G` on its
    /// column, and `G·L` goes onto the right-hand side or `G·U` off it, with `L = ⌊xl⌋` and
    /// `U = ⌈xu⌉` read from `lp` again (`U1_integer` of `verification/lean/MIRRounding.lean`).
    /// A slack term `−ω·t` is `−ω·(x − xl)`, `−ω·(xu − x)` or `−ω·(bound·y − x)`: `−ω` or `ω`
    /// on its column, `ω·xl` off the right-hand side or `ω·xu` onto it, and for a variable
    /// upper bound `−ω·bound` on the binary y (`U2_slack`). A term whose coefficient or
    /// weight is 0 is no term.
    ///
    /// **One coefficient per column.** A column that one term reaches with a coefficient of
    /// its own (`±G`, `±ω`) has that coefficient, exactly. A column that a product reaches
    /// (`−ω·bound` on the binary of a variable upper bound), alone or with other parts (the
    /// binary's own term, other bounds), has the sum of its parts, held to second order
    /// (`Tableau.addProduct`) and stored not above the exact one. A coefficient stored as
    /// exactly 0 is left out.
    ///
    /// **Validity.** In exact arithmetic the cut is the row: the same inequality at every
    /// point, with the same violation (`U3_same_violation`). As stored it is implied by the
    /// row: the right-hand side is the row's with each product added to second order, stored
    /// not below the exact one, and a coefficient that is a product or a sum is stored not
    /// above it, which weakens the cut because its column is at least 0 (`U4_stored`). That
    /// the column is at least 0 is read from `lp`: a column with such a coefficient, be it of
    /// one product, whose lower bound in `lp` is below 0 or a NaN gives **`nil`**.
    ///
    /// **`nil`** also for a cut without a term, and where the right-hand side or a
    /// coefficient is not finite (a term measured from a bound that `lp` does not have).
    ///
    /// The cut's `efficacy` is 0, as for every cut that `Cut.clean` or `setEfficacy` has not
    /// seen.
    ///
    /// Cost: O(terms · log terms); per term at most one `Tableau.addProduct`.
    ///
    /// - Precondition: `lp.scaling == nil`, and the columns of `row` are columns of `lp`.
    static func cut(of row: MIRRow, lp: CompiledLP) -> Cut? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        // What each column gets: a coefficient of its own (`bound` nil) or a product.
        var parts: [(column: Int32, coefficient: Double, bound: Double?)] = []
        var (high, low, error) = (row.rhs, 0.0, 0.0)
        for term in row.integerTerms where term.coefficient != 0 {
            let j = Int(term.column)
            if term.complemented {
                parts.append((term.column, -term.coefficient, nil))
                Tableau.addProduct(-term.coefficient, lp.xu[j].rounded(.up), high: &high, low: &low, error: &error)
            } else {
                parts.append((term.column, term.coefficient, nil))
                Tableau.addProduct(term.coefficient, lp.xl[j].rounded(.down), high: &high, low: &low, error: &error)
            }
        }
        for term in row.slackTerms where term.weight != 0 {
            let j = Int(term.column)
            switch term.kind {
            case .lowerBound:
                parts.append((term.column, -term.weight, nil))
                Tableau.addProduct(-term.weight, lp.xl[j], high: &high, low: &low, error: &error)
            case .upperBound:
                parts.append((term.column, term.weight, nil))
                Tableau.addProduct(term.weight, lp.xu[j], high: &high, low: &low, error: &error)
            case .variableUpperBound(let binary, let bound):
                parts.append((term.column, term.weight, nil))
                parts.append((binary, -term.weight, bound))
            }
        }
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        // By column; within a column in the order met.
        let order = parts.indices.sorted { parts[$0].column != parts[$1].column ? parts[$0].column < parts[$1].column : $0 < $1 }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        var p = 0
        while p < order.count {
            let column = parts[order[p]].column
            var end = p + 1
            while end < order.count, parts[order[end]].column == column { end += 1 }
            let coefficient: Double
            if end == p + 1, parts[order[p]].bound == nil {
                coefficient = parts[order[p]].coefficient
            } else {
                // Stored not above the exact sum: valid on a column that is at least 0.
                guard lp.xl[Int(column)] >= 0 else { return nil }
                var (high, low, error) = (0.0, 0.0, 0.0)
                for q in p..<end {
                    let part = parts[order[q]]
                    Tableau.addProduct(part.coefficient, part.bound ?? 1, high: &high, low: &low, error: &error)
                }
                guard let stored = storedDownward(high: high, low: low, error: error) else { return nil }
                coefficient = stored
            }
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(column)
                coefficients.append(coefficient)
            }
            p = end
        }
        guard !columns.isEmpty else { return nil }
        return Cut(columns: columns, coefficients: coefficients, atMost: rhs, family: .mir)
    }

    /// The mixed-integer rounding cut of `base` at `x` (§6.10 steps 1 to 5), or `nil`.
    ///
    /// **The steps.** `substituteContinuous` and `substituteIntegers` (step 1); `relaxed`
    /// (step 2); `complementationPass` at `point(of:x:lp:)`, which rounds the row for each
    /// divisor and each change it tries and keeps the most efficacious rounding (steps 3 and
    /// 4); `cut(of:lp:)` (step 5, the way back). **`nil`** where a step gives nothing: a
    /// column without a bound to be measured from, no rounding that `x` violates, a cut
    /// without a term or with a number that is not finite.
    ///
    /// **Validity.** The cut holds at every point of the problem that satisfies the base,
    /// its bounds and the rows the variable upper bounds were read from, exactly, with the
    /// columns flagged integer at integers: each step returns an inequality implied by the
    /// one before it, in doubles as well (`W5_stored_row_implied` of
    /// `verification/lean/MIRSubstitution.lean` for the substitutions; `R2_relax`,
    /// `D5_stored_cut_implied`, `K1_complement`, `U4_stored` of
    /// `verification/lean/MIRRounding.lean` for the steps here). `x` decides which cut, never
    /// whether it holds.
    ///
    /// **Exact points only.** The rounding takes every `t` as at least 0. At a point that a
    /// solver admits with a tolerance, a `t` can be below 0 by E and the base missed by τ,
    /// and the cut can then be missed by up to `(τ + Σ|c′|·E)/(δ·(1 − f))`, the sum over the
    /// continuous terms, those that the relaxation dropped among them (`T2_tolerance`, which
    /// is of the row divided by δ; `T3_plain_cut_fails`): 2000·E on `z − 1000x ≤ 0.5`, whose
    /// cut is `z − 2000x ≤ 0`. For the distance from a variable upper bound E is the row's
    /// tolerance over the size of the column's coefficient in that row (`T1_vub_tolerance`),
    /// which nothing here bounds. `Cut.clean` relaxes a `.mir` cut as it does a `.gomory`
    /// one, by 1e-9·(1 + |rhs|), and that is all that is allowed for it (open: v0.2 §13.17,
    /// item 50 (a)).
    ///
    /// The cut is not cleaned and its `efficacy` is 0: `Cut.clean(against:…)` is the
    /// caller's (CUT-22). The violation of the cut at `x` is the violation of its row in the
    /// substituted space, up to rounding (`U3_same_violation`), which was above 0 there.
    ///
    /// Cost: the substitutions, then at most (terms + 1)·(`maxDivisors` + 3) roundings of the
    /// row.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`. As in
    ///     `substituteContinuous`.
    /// - Precondition: as `substituteContinuous`.
    static func mirCut(
        base: MIRBase, x: [Double], lp: CompiledLP, vubs: [Int32: (binary: Int32, bound: Double)],
        integer: [Bool]? = nil
    ) -> Cut? {
        guard let continuous = substituteContinuous(base, x: x, lp: lp, vubs: vubs, integer: integer),
            let row = substituteIntegers(continuous, x: x, lp: lp)
        else { return nil }
        let r = relaxed(row)
        guard let best = complementationPass(r, at: point(of: r, x: x, lp: lp)).best else { return nil }
        return cut(of: best.row, lp: lp)
    }
}

// MARK: - CUT-21.1: the rows to start from

extension MIRCuts {
    /// How much slack a side of a row may have at the point and count as tight: at most
    /// `rowTightness · max(1, |rhs|)` (§6.10, "Aggregation"; 1e-6,
    /// `BranchAndBoundConstants.mirRowTightness`).
    static let rowTightness = BranchAndBoundConstants.mirRowTightness
    /// How far from an integer the value of an integer column must be to count as
    /// fractional: by more than this (1e-6, `BranchAndBoundConstants.mirMinFractionality`,
    /// the default integrality tolerance of the search; a search that was given another
    /// tolerance is not asked for it: §13.17, item 51 (b)).
    static let minFractionality = BranchAndBoundConstants.mirMinFractionality

    /// `rhs − Σ a_j·x_j`: the slack of `base` at `x`, at least 0 where `x` satisfies it.
    /// Summed to nearest in the order of the base: a figure to choose rows by, on which
    /// nothing of a cut's validity rests.
    ///
    /// - Precondition: the columns of `base` index `x`.
    static func slack(of base: MIRBase, at x: [Double]) -> Double {
        var activity = 0.0
        for (t, column) in base.columns.enumerated() { activity += base.coefficients[t] * x[Int(column)] }
        return base.rhs - activity
    }

    /// Whether `base` is tight at `x` (§6.10, "Aggregation"): its slack there is at most
    /// `rowTightness · max(1, |rhs|)`. The test has one side: a base that `x` violates is
    /// tight too, by however much, and so one that an infinite value violates without end.
    /// A slack that is a NaN is not tight. The tolerance reads the side alone, not the size
    /// of the terms: on a row with terms of 1e10 and a side of 0 the rounding of the point
    /// is larger than it, and the row is not tight at the best point there is (§13.17,
    /// item 51 (a)).
    ///
    /// - Precondition: as `slack(of:at:)`.
    static func isTight(_ base: MIRBase, at x: [Double]) -> Bool {
        slack(of: base, at: x) <= rowTightness * max(1, abs(base.rhs))
    }

    /// How far `value` is from the nearest integer, or `nil` where it is not finite.
    static func fractionality(_ value: Double) -> Double? {
        value.isFinite ? abs(value - value.rounded()) : nil
    }

    /// The base inequalities the aggregation starts from at `x` (§6.10, "Aggregation"), in
    /// the order they are tried: each side of a problem row that is tight at `x` and holds an
    /// integer column whose value there is fractional, the side with the most fractional
    /// such column first.
    ///
    /// **Which sides.** For every row, each base of `mirBases(row:lp:)` (the upper side,
    /// then the negated lower side) that `isTight` at `x`: so both sides of an equality that
    /// `x` satisfies, and of a ranged row the side `x` is on. Of those, the ones with a term
    /// on a column that is flagged integer and whose `x*` is more than `minFractionality`
    /// from the nearest integer. A row without such a column is left out, whatever its
    /// slack, and so is a row with an entry that is not finite (it has no base).
    ///
    /// **The order.** By the largest distance from an integer among those columns of the
    /// side, the largest first; among equal ones the lower row first, and of one row the
    /// upper side before the lower. "Equal" is read as in the Gomory round
    /// (`GomoryCuts.gomoryCandidates`): the distance is counted in whole multiples of
    /// `GomoryCuts.fractionSlack` (1e-9), rounded to the nearest, so that the key is a pair
    /// of integers and the order a total one. Values that are equally fractional on paper
    /// differ in their last digits as doubles (1.4 − 1 and 3 − 2.6), and without the count
    /// the order of such rows would be an accident of their integer parts.
    ///
    /// **Validity.** None is at stake: every base returned is a side of a row of the problem
    /// as it is stored (`B1_bases_hold` of `verification/lean/MIRSubstitution.lean`), whether
    /// it is tight or not. The list decides which rows are tried, and in what order.
    ///
    /// Cost: O(n + m + nnz) for one pass over the rows, their bases and their slacks, and
    /// O(k·log k) for the sort of the k sides that are kept (k ≤ 2m).
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`.
    /// - Precondition: `lp.scaling == nil` (a scaled column is not an integer where the
    ///   problem's is); `x` has at least `lp.n` values; `integer`, when given, has at least
    ///   `lp.n`.
    static func startRows(lp: CompiledLP, x: [Double], integer: [Bool]? = nil) -> [(row: Int, base: MIRBase)] {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let isInteger = integer ?? lp.integerMask()
        precondition(isInteger.count >= lp.n, "MIRCuts: \(isInteger.count) flags for \(lp.n) columns")
        var keyed: [(units: Int, row: Int, side: Int, base: MIRBase)] = []
        for i in 0..<lp.m {
            for (side, base) in mirBases(row: i, lp: lp).enumerated() where isTight(base, at: x) {
                var most = 0.0
                for column in base.columns where isInteger[Int(column)] {
                    if let distance = fractionality(x[Int(column)]), distance > most { most = distance }
                }
                guard most > minFractionality else { continue }
                // At most 0.5 / fractionSlack: far inside Int.
                keyed.append((Int((most / GomoryCuts.fractionSlack).rounded()), i, side, base))
            }
        }
        keyed.sort {
            if $0.units != $1.units { return $0.units > $1.units }
            return $0.row != $1.row ? $0.row < $1.row : $0.side < $1.side
        }
        return keyed.map { (row: $0.row, base: $0.base) }
    }
}

// MARK: - CUT-21.2: the column to cancel

extension MIRCuts {
    /// How far from both of its bounds the value of a continuous column must be at the point
    /// for the aggregation to cancel it: by more than this (§6.10, "strictly between its
    /// bounds"; 1e-6, `BranchAndBoundConstants.mirBoundDistance`).
    static let boundDistance = BranchAndBoundConstants.mirBoundDistance

    /// The continuous column of `base` that the aggregation cancels next (§6.10,
    /// "Aggregation"), or `nil` where it holds none to cancel.
    ///
    /// **Which columns.** Those of the base that are not flagged integer and whose `x*` is
    /// more than `boundDistance` from both bounds of `lp`: `x* − xl > boundDistance` and
    /// `xu − x* > boundDistance`, absolute and in the column's own unit. An infinite bound
    /// is infinitely far. A value or a bound that is a NaN passes neither test.
    ///
    /// **Which of them.** The one farthest from its nearer bound, `min(x* − xl, xu − x*)`:
    /// a free column first (its distance is infinite), and among equal distances the lower
    /// column.
    ///
    /// **The bounds are the simple ones.** A column on its variable upper bound `u·y` with
    /// y fractional is strictly between its simple bounds and is cancelled, though the
    /// substitution of `mirCut` would have measured it from that bound (§13.17, item 51 (c):
    /// HiGHS measures the distance from the variable bound it chose and passes over a
    /// column that is on it).
    ///
    /// **Validity.** None is at stake: the answer decides which row is added next.
    ///
    /// Cost: O(terms), and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`.
    /// - Precondition: the columns of `base` are columns of `lp`; `x` has at least `lp.n`
    ///   values; `integer`, when given, has at least `lp.n`.
    static func columnToCancel(_ base: MIRBase, x: [Double], lp: CompiledLP, integer: [Bool]? = nil) -> Int32? {
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let isInteger = integer ?? lp.integerMask()
        precondition(isInteger.count >= lp.n, "MIRCuts: \(isInteger.count) flags for \(lp.n) columns")
        var best: (column: Int32, distance: Double)?
        for (t, column) in base.columns.enumerated() where base.coefficients[t] != 0 {
            let j = Int(column)
            if isInteger[j] { continue }
            let (below, above) = (x[j] - lp.xl[j], lp.xu[j] - x[j])
            guard below > boundDistance, above > boundDistance else { continue }
            let distance = min(below, above)
            // The columns ascend: a strict comparison keeps the lower column of a tie.
            if best == nil || distance > best!.distance { best = (column, distance) }
        }
        return best?.column
    }
}

// MARK: - CUT-21.3: the row that cancels it

extension MIRCuts {
    /// One side of row i of `lp` as a base inequality, or `nil` where the row has no such
    /// side: `Σ a_j·x_j ≤ ru_i` for `upper`, else `Σ (−a_j)·x_j ≤ −rl_i`. They are the bases
    /// of `mirBases(row:lp:)`, told apart.
    ///
    /// - Precondition: `0 ≤ i < lp.m`.
    static func side(ofRow i: Int, upper: Bool, lp: CompiledLP) -> MIRBase? {
        let bases = mirBases(row: i, lp: lp)
        if upper { return lp.ru[i].isFinite ? bases.first : nil }
        return lp.rl[i].isFinite ? bases.last : nil
    }

    /// The coefficient of `column` in `base`, or `nil` where the base does not hold it.
    static func coefficient(of column: Int32, in base: MIRBase) -> Double? {
        var (low, high) = (0, base.columns.count)
        while low < high {
            let middle = (low + high) / 2
            if base.columns[middle] < column { low = middle + 1 } else { high = middle }
        }
        return low < base.columns.count && base.columns[low] == column ? base.coefficients[low] : nil
    }

    /// The row that is added to `base` to cancel `column`, and its multiplier (§6.10,
    /// "Aggregation"); or `nil` where no row qualifies.
    ///
    /// **Which rows.** A row of `lp` that is not in `used`, holds the column with an entry
    /// that is finite and not 0, and has a side that
    /// - cancels: in its `≤` form (`side(ofRow:upper:lp:)`) the column's coefficient `a_row`
    ///   has the sign opposite to the base's `a_base`, so that the multiplier
    ///   `−a_base / a_row` is above 0 (`A3_positive_iff` of
    ///   `verification/lean/MIRAggregation.lean`). That is the upper side where the row's
    ///   entry has the other sign than `a_base`, the lower side where it has the same; and
    /// - is tight at `x` (`isTight`).
    /// A row has one side that cancels, so an equality that `x` satisfies qualifies, by
    /// that side (`A4_one_side`), and an inequality only where its one side is the
    /// cancelling one. An equality that `x` misses by more than the tolerance, on the side
    /// that does not cancel, has slack on the one that does and is passed over, though
    /// §6.10 reads "an equality or tight at x*" (§13.17, item 51 (d)).
    ///
    /// **Which of them.** The one with the fewest entries that are not 0; among equal
    /// counts the lower row. Nothing else is weighed: not the size of the multiplier (a row
    /// that holds the column with a tiny entry is taken for its count: §13.17, item 51 (f)),
    /// and not, on a column without a bound, whether the quotient is a double (item 51 (e)).
    ///
    /// **The multiplier** is `|a_base| / |a_row|`, above 0, and rounded to a side where the
    /// quotient is no double; it is stepped to that side without asking where the remainder
    /// of the division is not to be trusted (a quotient that is subnormal, or whose product
    /// with `a_row` is below `Tableau.smallestCertifiedProduct`), though the quotient may
    /// then be exact. With the multiplier as it is stored the column keeps a residue
    /// `δ = a_base + multiplier·a_row`, and `aggregate` drops it for a price it takes from a
    /// bound of the column: the lower bound for `δ ≥ 0`, the upper bound for `δ ≤ 0`. The
    /// quotient is rounded so that δ has the sign of a bound the column has, the lower one
    /// where it has both (`S5a_residue_sign` to `S5d_residue_sign`): downward
    /// where the sign wanted is that of `a_base`, upward where it is the other. For a column
    /// without a bound the quotient is taken to nearest, and `aggregate` gives a base only
    /// where it cancels exactly. A row whose multiplier is not finite or not above 0 (a
    /// quotient that overflows or underflows) does not qualify.
    ///
    /// **Validity.** Any row and any multiplier that is at least 0 give a valid aggregate
    /// (`A1_combine`); tightness and the count of entries choose among them. What the
    /// rounding of the multiplier leaves on the column is `aggregate`'s to account for.
    ///
    /// Cost: O(the entries of the rows that hold the column).
    ///
    /// - Parameters:
    ///   - used: the rows already in the aggregate, the start row among them.
    ///   - x: the point to cut off, of which the structural values are read.
    /// - Precondition: `lp.scaling == nil`; `column` is a column of `lp`; `x` has at least
    ///   `lp.n` values.
    static func partner(
        for column: Int32, in base: MIRBase, used: Set<Int>, x: [Double], lp: CompiledLP
    ) -> (row: Int, multiplier: Double)? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(0 <= column && Int(column) < lp.n, "MIRCuts: column \(column) of \(lp.n)")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }
        let j = Int(column)
        // The sign the residue is wanted with: that of the bound the column has.
        let (hasLower, hasUpper) = (lp.xl[j].isFinite, lp.xu[j].isFinite)
        var best: (row: Int, multiplier: Double, entries: Int)?
        for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
            let (i, entry) = (Int(lp.a.rowIndex[k]), lp.a.values[k])
            guard entry != 0, entry.isFinite, !used.contains(i) else { continue }
            guard let side = side(ofRow: i, upper: (entry > 0) != (own > 0), lp: lp), isTight(side, at: x) else { continue }
            let multiplier: Double
            if hasLower || hasUpper {
                // δ = sign(a_base)·(|a_base| − multiplier·|a_row|): rounded downward it has
                // the sign of a_base, upward the other.
                let downward = (own > 0) == hasLower
                multiplier = downward ? quotientDownward(abs(own), abs(entry)) : Tableau.quotientUpward(abs(own), abs(entry))
            } else {
                multiplier = abs(own) / abs(entry)
            }
            guard multiplier > 0, multiplier.isFinite else { continue }
            let entries = side.columns.count
            if let held = best, (held.entries, held.row) <= (entries, i) { continue }
            best = (i, multiplier, entries)
        }
        return best.map { (row: $0.row, multiplier: $0.multiplier) }
    }
}

// MARK: - CUT-21.4: the aggregate

extension MIRCuts {
    /// `base` plus `multiplier` times a side of row i, without `column` (§6.10,
    /// "Aggregation"); or `nil` where that cannot be stored as a base that is implied.
    ///
    /// **The side** is the `≤` form of the row in which the column's coefficient has the
    /// sign opposite to the base's (`side(ofRow:upper:lp:)`: the upper side where the row's
    /// entry has the other sign, else the lower), the one `partner` took the multiplier
    /// from. With `a` the base's coefficients and b its side, r and ρ the row's:
    ///
    ///     Σ_j (a_j + multiplier·r_j)·x_j  ≤  b + multiplier·ρ
    ///
    /// which holds wherever the base and the row do, for any multiplier that is at least 0
    /// (`A1_combine`, `A7_aggregate_holds` of `verification/lean/MIRAggregation.lean`), with
    /// the slack `slack(base) + multiplier·slack(row)` (`A5_slack`). The supports are merged
    /// in ascending order of column.
    ///
    /// **The cancelled column is left out.** For the exact quotient `−a_c / r_c` its
    /// coefficient is 0 (`A2_cancels`). The multiplier handed in is a double, and with it the
    /// column keeps a residue `δ = a_c + multiplier·r_c`, which is computed here to second
    /// order (`Tableau.addProduct`): 0 exactly or of the size of a rounding with the
    /// multiplier of `partner`, and of any size with another multiplier, which is taken as
    /// it comes (what is returned is then the base and the row added together, less the
    /// column and for its price). A residue
    /// that is not 0 is dropped for a price that a bound of the column pays
    /// (`S4a_residue_lower`, `S4b_residue_upper`, `S4c_residue_interval`): for `δ ≥ 0`,
    /// `δ·max(0, −xl_c)`, which is nothing on a column that is at least 0; for `δ ≤ 0`,
    /// `|δ|·max(0, xu_c)`. `partner` rounds its multiplier so that δ has the sign the
    /// column's bound pays for. Where the sign of δ is not known (a product too small for
    /// its remainder to be trusted, below `Tableau.smallestCertifiedProduct`), both bounds
    /// pay: the largest `|δ|` times `max(|xl_c|, |xu_c|)` (`S4d_residue_both`). **`nil`**
    /// where the bound that is needed is none (`S8a_free_residue`): on a free column, unless
    /// the residue is exactly 0.
    ///
    /// **Every other coefficient** `c_j = a_j + multiplier·r_j` is computed to second order.
    /// A column of the base alone keeps its coefficient, exactly. Where `c_j` is a double
    /// and its product is not below `Tableau.smallestCertifiedProduct`, it is stored as it
    /// is, also where it is what a rounded multiplier left of a column that cancels on paper
    /// (2⁻⁵³ where −1 met 3 times the double above 1/3): nothing is dropped for being small,
    /// and `columnToCancel` can name such a column next (§13.17, item 51 (g)). Where it is no
    /// double, or its product is too small for the remainder to be trusted (it is then
    /// stepped to a side though exact), it is stored on a side and the right-hand side pays
    /// (`S1_round_down`, `S2_round_up`, `S3a_price_lower`, `S3b_price_upper`):
    /// - on a column with a lower bound, the greatest double not above `c_j` where nothing
    ///   rounded on the way, and never above it; the price is `g·max(0, −xl_j)`, with g not
    ///   below the distance between the doubles on the two sides of `c_j`: nothing where the
    ///   column is at least 0;
    /// - else, on a column with an upper bound, a double not below `c_j`, for
    ///   `g·max(0, xu_j)`;
    /// - on a column without a bound: **`nil`** (`S8b_no_upper_bound`,
    ///   `S8c_no_lower_bound`).
    /// The lower bound pays wherever the column has one, whatever that costs: the upper
    /// bound is not asked where it would pay less (§13.17, item 51 (j)).
    /// A coefficient stored as exactly 0 is left out.
    ///
    /// **The right-hand side** is `b + multiplier·ρ` plus the prices, held to second order
    /// and stored not below the exact sum.
    ///
    /// **Validity.** The base returned is implied by `base`, the row's side and the bounds
    /// of the columns in `lp`, in doubles: `S6_stored_base_implied`, `S7_whole_step`. It
    /// holds at the points that keep those bounds exactly; the bounds read are `lp.xl` and
    /// `lp.xu` as they stand, for the integer columns too. Where every coefficient and the
    /// side are doubles and the column cancels exactly (data of 0 and ±1, as in a flow
    /// balance), the base returned is the aggregate itself and nothing is paid.
    ///
    /// **`nil`** also where the base or the row does not hold the column, the row has no
    /// such side or an entry that is not finite, the multiplier is not above 0 or not
    /// finite, or a number of the result is not finite. Whether the side is tight at a point
    /// is not asked here.
    ///
    /// Cost: O(terms of the base + entries of the row); per column of the row one
    /// `Tableau.addProduct`.
    ///
    /// - Precondition: `lp.scaling == nil`; `0 ≤ i < lp.m`; `base.isWellFormed` and its
    ///   columns are columns of `lp`.
    static func aggregate(
        _ base: MIRBase, row i: Int, multiplier: Double, cancelling column: Int32, lp: CompiledLP
    ) -> MIRBase? {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(base.isWellFormed, "MIRCuts: a base with its columns out of order")
        precondition(0 <= i && i < lp.m, "MIRCuts: row \(i) of \(lp.m)")
        guard multiplier > 0, multiplier.isFinite else { return nil }
        guard let own = coefficient(of: column, in: base), own != 0, own.isFinite else { return nil }
        // The row's entry on the column, as it is stored.
        var entry: Double?
        for k in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] where lp.aT.rowIndex[k] == column { entry = lp.aT.values[k] }
        guard let entry, entry != 0, entry.isFinite else { return nil }
        guard let side = side(ofRow: i, upper: (entry > 0) != (own > 0), lp: lp) else { return nil }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        // What the bounds are asked to pay, summed upward.
        var price = 0.0
        var (p, q) = (0, 0)
        while p < base.columns.count || q < side.columns.count {
            let fromBase = q == side.columns.count || (p < base.columns.count && base.columns[p] <= side.columns[q])
            let fromSide = p == base.columns.count || (q < side.columns.count && side.columns[q] <= base.columns[p])
            let j = fromBase ? base.columns[p] : side.columns[q]
            let a = fromBase ? base.coefficients[p] : 0
            if fromBase { p += 1 }
            guard fromSide else {
                // A column of the base alone: its coefficient, exactly.
                if a != 0 {
                    columns.append(j)
                    coefficients.append(a)
                }
                continue
            }
            let r = side.coefficients[q]
            q += 1
            // c = a + multiplier·r to second order.
            var (high, low, error) = (a, 0.0, 0.0)
            Tableau.addProduct(multiplier, r, high: &high, low: &low, error: &error)
            let sum = Tableau.renormalized(high: high, low: low, error: error)
            guard sum.error.isFinite else { return nil }
            let isExact = sum.low == 0 && sum.error == 0
            let (lower, upper) = (lp.xl[Int(j)], lp.xu[Int(j)])
            if j == column {
                if isExact && sum.value == 0 { continue }
                // δ is within [below, above].
                guard let below = storedDownward(high: high, low: low, error: error),
                    let above = storedUpward(high: high, low: low, error: error)
                else { return nil }
                if below >= 0, lower.isFinite {
                    price = Tableau.sumUpward(price, Tableau.productUpward(above, max(0, -lower)))
                } else if above <= 0, upper.isFinite {
                    price = Tableau.sumUpward(price, Tableau.productUpward(-below, max(0, upper)))
                } else if lower.isFinite, upper.isFinite {
                    // The sign is not known (the sum carries an error): both bounds pay.
                    price = Tableau.sumUpward(price, Tableau.productUpward(max(-below, above), max(abs(lower), abs(upper))))
                } else {
                    return nil
                }
                continue
            }
            var coefficient = sum.value
            if !isExact {
                guard let below = storedDownward(high: high, low: low, error: error),
                    let above = storedUpward(high: high, low: low, error: error)
                else { return nil }
                let gap = Tableau.sumUpward(above, -below)
                if lower.isFinite {
                    coefficient = below
                    price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, -lower)))
                } else if upper.isFinite {
                    coefficient = above
                    price = Tableau.sumUpward(price, Tableau.productUpward(gap, max(0, upper)))
                } else {
                    return nil
                }
            }
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(j)
                coefficients.append(coefficient)
            }
        }
        var (high, low, error) = (base.rhs, 0.0, 0.0)
        Tableau.addProduct(multiplier, side.rhs, high: &high, low: &low, error: &error)
        Tableau.addProduct(price, 1, high: &high, low: &low, error: &error)
        guard let rhs = storedUpward(high: high, low: low, error: error) else { return nil }
        return MIRBase(columns: columns, coefficients: coefficients, rhs: rhs)
    }
}

// MARK: - CUT-21.5: the cuts of an aggregation

extension MIRCuts {
    /// The most rows an aggregation adds to the row it starts from (§6.10, "Aggregation";
    /// 4, `BranchAndBoundConstants.mirMaxAggregation`).
    static let maxAggregation = BranchAndBoundConstants.mirMaxAggregation
    /// By how much the point must violate a cut for the cut to be returned: by more than
    /// this (1e-6, `BranchAndBoundConstants.mirMinViolation`).
    static let minViolation = BranchAndBoundConstants.mirMinViolation

    /// The mixed-integer rounding cuts of the aggregation that starts from `start` (§6.10,
    /// "Aggregation"): those that `x` violates by more than `minViolation`, in the order
    /// they are found.
    ///
    /// **The steps.** `mirCut` on the start base. Then, at most `maxAggregation` times:
    /// `columnToCancel` names a continuous column of the base strictly between its bounds,
    /// `partner` a row not yet used that cancels it and is tight at `x`, `aggregate` adds
    /// that row, and `mirCut` is tried on the base that results. The aggregation ends where
    /// one of the three gives nothing: no column to cancel, no row for the column that was
    /// named (the next farthest column is not tried: §13.17, item 51 (h)), or an aggregate
    /// that cannot be stored (item 51 (e)). The rows used are the start row and each row
    /// added; none is added twice.
    ///
    /// **What is returned.** Every cut of those `mirCut` calls whose violation at `x`
    /// (`Cut.violation(at:)`, on the structural columns) is above `minViolation`, as
    /// `mirCut` returned it: not cleaned, with `efficacy` 0 (`Cut.clean` is the caller's,
    /// CUT-22). Two bases of one aggregation can give the same cut, and it is then returned
    /// twice.
    ///
    /// **Validity.** Each base of the aggregation is implied by the rows used and the
    /// bounds of the columns (`S6_stored_base_implied` of
    /// `verification/lean/MIRAggregation.lean`, by induction over the rows added), and each
    /// cut by its base, its bounds and the rows the variable upper bounds were read from
    /// (`mirCut`). The point, the tightness of the rows and the order decide which cuts
    /// are found, never whether one holds. As `mirCut`'s, the cuts are for exact points.
    ///
    /// Cost: at most `maxAggregation` + 1 calls of `mirCut`, each on a base that can be as
    /// long as the rows used together; for each row added one `partner`, which builds both
    /// sides of every row that holds the column and reads the slack of one of them, and one
    /// `aggregate`; and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - start: a row of `lp` and one of its sides, as `startRows(lp:x:)` returns them.
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`. As in
    ///     `substituteContinuous`.
    /// - Precondition: as `substituteContinuous`, with `start.base` as the base; `start.row`
    ///   is a row of `lp`.
    static func aggregatedMIRCuts(
        start: (row: Int, base: MIRBase), x: [Double], lp: CompiledLP,
        vubs: [Int32: (binary: Int32, bound: Double)], integer: [Bool]? = nil
    ) -> [Cut] {
        precondition(0 <= start.row && start.row < lp.m, "MIRCuts: row \(start.row) of \(lp.m)")
        let flags = integer ?? lp.integerMask()
        var cuts: [Cut] = []
        var base = start.base
        var used: Set<Int> = [start.row]
        var added = 0
        while true {
            if let cut = mirCut(base: base, x: x, lp: lp, vubs: vubs, integer: flags), cut.violation(at: x) > minViolation {
                cuts.append(cut)
            }
            guard added < maxAggregation,
                let column = columnToCancel(base, x: x, lp: lp, integer: flags),
                let found = partner(for: column, in: base, used: used, x: x, lp: lp),
                let next = aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: column, lp: lp)
            else { break }
            used.insert(found.row)
            base = next
            added += 1
        }
        return cuts
    }
}

// MARK: - CUT-22.1: the separator

extension MIRCuts {
    /// A separation round of §6.10: the mixed-integer rounding cuts of the first `limit`
    /// start rows at `x`, cleaned.
    ///
    /// **What is tried.** The sides of `startRows(lp:x:)`, in that order, the first
    /// `min(limit, their count)` of them: `limit` counts the start rows **tried**, not the
    /// cuts, as the limit of `GomoryCuts.gomoryCuts` does, and a `limit` of 0 or less tries
    /// none. An equality that the point satisfies takes two of the places, one a side. Each
    /// start row goes through `aggregatedMIRCuts(start:x:lp:vubs:integer:)`: its own cut,
    /// then that of each aggregate, up to `maxAggregation` rows added. The variable upper
    /// bounds (`variableUpperBounds(of:)`) and the integer flags are read once a call, and
    /// not at all where no row is tried: a point with every integer column at an integer
    /// has no start row and gives `[]`.
    ///
    /// **What is returned.** Every cut found that `Cut.clean(against:minEfficacy:at:)` lets
    /// pass, as it leaves it, in the order found: by start row, and of one start row by the
    /// number of rows added. So each has the family `.mir`, finite numbers, no term below
    /// the floor of §6.7, the right-hand side relaxed as a Gomory cut's is (§6.10 step 5),
    /// and in `efficacy` its efficacy at `x`, which is at least `minEfficacy`: `clean`
    /// stores it, so no `setEfficacy` follows. **The same cut can come back more than once**
    /// (two bases of one aggregation that round alike, the two sides of an equality, two
    /// start rows that aggregate the same rows): nothing is compared here; `CutPool.add`
    /// keeps one of identical cuts. A cut that is refused, by the rounding or by the
    /// cleaning, is refused silently: nothing is counted, as for a cover.
    ///
    /// **Validity.** Each cut holds at every point of `lp` with its integer columns at
    /// integers, exactly: `aggregatedMIRCuts` says why for the cut as found, and `clean`
    /// returns a cut that holds wherever the one handed in and the bounds of `lp` do. The
    /// rows of `lp` are read as they stand, cuts of earlier rounds among them, and so are
    /// its bounds: with the bounds of a node the cuts are that node's. The point decides
    /// which cuts are found, never whether one holds. **Exact points only**: what a point
    /// that a solver admits with a tolerance can miss such a cut by is in `mirCut`
    /// (specification v0.2 §13.17, item 50 (a)); the relaxation of `clean` is all that is
    /// allowed for it.
    ///
    /// Cost: `startRows` once, which reads every row and sorts the tight ones before the
    /// limit applies; `variableUpperBounds` once; then per start row what
    /// `aggregatedMIRCuts` costs, and one `clean` per cut found.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, one value per structural column.
    ///   - limit: the most start rows to try.
    ///   - minEfficacy: handed to `clean` as it is.
    /// - Precondition: `lp.scaling == nil`; `x.count == lp.n` (what `clean` asks).
    static func mirCuts(lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double) -> [Cut] {
        var gate = WorkGate(deadline: .none)
        return mirCuts(lp: lp, x: x, limit: limit, minEfficacy: minEfficacy, gate: &gate)
    }

    /// `mirCuts` under a gate: after each start row tried, a stop that `gate` reports
    /// (`pendingStop`: a cancellation, a raised flag, the deadline) ends the separation with
    /// the cuts found so far, as in `GomoryCuts.gomoryCuts` and
    /// `KnapsackCoverCuts.coverCuts`. Nothing is thrown; the loop finds the stop at its next
    /// check. One start row is the least that is done between two looks at the gate:
    /// nothing below this function takes one.
    static func mirCuts(
        lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double, gate: inout WorkGate
    ) -> [Cut] {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(x.count == lp.n, "MIRCuts: one value per structural column, \(x.count) given for \(lp.n)")
        guard limit > 0 else { return [] }
        let flags = lp.integerMask()
        let tried = startRows(lp: lp, x: x, integer: flags).prefix(limit)
        guard !tried.isEmpty else { return [] }
        let vubs = variableUpperBounds(of: lp)
        var cuts: [Cut] = []
        for start in tried {
            for cut in aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs, integer: flags) {
                if let kept = cut.clean(against: lp, minEfficacy: minEfficacy, at: x) { cuts.append(kept) }
            }
            if gate.pendingStop != nil { break }
        }
        return cuts
    }
}
