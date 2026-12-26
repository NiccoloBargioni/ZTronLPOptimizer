// Row activity bounds (specification v0.2 §8.2; presolve rule P1 of §7.2).
//
// For a row `aᵀx` and column bounds `l ≤ x ≤ u` the smallest and the largest value the row can
// take are
//
//     L = Σ_{a_j > 0} a_j·l_j + Σ_{a_j < 0} a_j·u_j,     U = Σ_{a_j > 0} a_j·u_j + Σ_{a_j < 0} a_j·l_j.
//
// A term with an infinite bound is not summed: it is counted. Each side is therefore kept as
// a finite part and a number of counted contributions, so that a bound which later turns
// finite can be put back without `∞ − ∞`. The propagator and presolve share this arithmetic.
//
// The finite parts are sums that contributions enter and leave. In plain doubles a large
// contribution that leaves takes the digits of the small ones with it (fl(1e15 − 0.3) − 1e15
// is −0.25), and the minimum that is left can be above the true one. Each finite part is
// therefore a double-double: a high part, which is the public array, and a low part beside
// it. Products enter exactly (the product and its FMA remainder) through an error-free sum.

/// The minimum and the maximum activity of every row of a matrix over given column bounds.
///
/// Each side is held as the sum of its summed contributions and the number of counted ones.
/// `minActivity(_:)` and `maxActivity(_:)` put the two together.
///
/// A contribution is the product of a coefficient and the bound it meets. It is summed when
/// its magnitude is at most `largestSummedContribution` and counted otherwise: an infinite
/// bound, a NaN bound, a product that is too large. Whether a contribution is summed depends
/// on the coefficient and the bound alone, so what `update` takes out is what went in. No
/// infinity and no NaN is ever added to a finite part, and no finite part can overflow. A
/// stored coefficient that is exactly zero contributes nothing to either side.
///
/// **Guarantee.** `minActivity` is never above the true minimum activity of the row and
/// `maxActivity` never below the true maximum, up to the rounding of a double-double sum: a
/// counted contribution makes its side infinite, which only weakens the bound.
///
/// **What the sums have lost.** A double-double sum is not exact either: each contribution
/// that enters or leaves a row rounds twice in the low part. Those roundings are measured
/// exactly and their magnitudes accumulated, per row and side, into an error allowance
/// (`minFiniteError`, `maxFiniteError`): the exact sum of the exact products of the summed
/// contributions lies within the allowance of the double-double. `minActivityBelow` and
/// `maxActivityAbove`, the residuals from which bounds are derived, go outward by it. The
/// allowance is 0 while everything has summed exactly, which is the case for integer data of
/// moderate size, and it never shrinks: a contribution that leaves keeps what it lost. One
/// loss is not measured but bounded: a product below `smallestExactProduct` in magnitude
/// may not be held exactly, and puts one smallest double into the allowance.
///
/// A value type and deterministic: the same calls give the same arrays. `==` compares the
/// matrix, the sums and the counts and costs O(nonzeros); see `==` for what it leaves out.
public struct RowActivity: Sendable, Equatable {
    /// The largest magnitude of a contribution that is summed; a larger one is counted like
    /// an infinite one.
    ///
    /// It protects two things. A double-double sum of contributions up to 1e15 keeps an
    /// absolute accuracy far below the feasibility tolerance at which rows are tested, which
    /// larger terms would not leave to the small ones. And no sum of summed contributions can
    /// overflow, whatever the number of entries of a row.
    public static let largestSummedContribution = CoreConstants.largestSummedContribution

    /// The smallest magnitude of a contribution, in the units of the row's activity, that is
    /// certain to be held exactly; a product that is not zero and smaller than this adds
    /// `Double.leastNonzeroMagnitude` to the error allowance of its side.
    ///
    /// A product `a·bound` is held as its double and what the double rounds away (the FMA
    /// remainder), which is exact as long as the remainder is a double. The exact product of
    /// two doubles has up to 106 significant bits, so its last bit is worth more than
    /// 2⁻¹⁰⁶ times its magnitude; the smallest double is 2⁻¹⁰⁷⁴. From a magnitude of
    /// 2⁻¹⁰⁷⁴⁺¹⁰⁶ = 2⁻⁹⁶⁸ on, every bit of the product is a multiple of the smallest double
    /// and the remainder is exact. Below it the remainder can underflow, and the pair is
    /// then off by less than one smallest double, which no two-sum sees. (2⁻⁹⁶⁹ would do:
    /// the bound keeps one binade of margin, and the comparison is made on the rounded
    /// product.) Such magnitudes, about 4e-292, do not occur in a model that means anything;
    /// the rule exists so that the allowance is a bound without exception.
    public static let smallestExactProduct = CoreConstants.smallestExactProduct

    /// The matrix whose rows are measured, column-major (`CompiledLP.a`).
    public let matrix: SparseCSC
    /// Per row, the sum of the summed contributions to the minimum activity: the high part of
    /// the double-double, which is the double nearest to the sum.
    public internal(set) var minFinite: [Double]
    /// Per row, the sum of the summed contributions to the maximum activity: the high part of
    /// the double-double, which is the double nearest to the sum.
    public internal(set) var maxFinite: [Double]
    /// Per row, the number of counted contributions to the minimum activity.
    public internal(set) var minInfinite: [Int]
    /// Per row, the number of counted contributions to the maximum activity.
    public internal(set) var maxInfinite: [Int]
    /// The low parts of `minFinite`: what the high part rounds away.
    var minFiniteLow: [Double]
    /// The low parts of `maxFinite`.
    var maxFiniteLow: [Double]
    /// Per row, the error allowance of the minimum side, in the units of the row's activity:
    /// an upper bound on the distance between the double-double `minFinite` + `minFiniteLow`
    /// and the exact sum of the exact products of the summed contributions. It is the sum of
    /// the magnitudes of what the low-part additions of every `add` on this side have rounded
    /// away, each measured exactly and the sum rounded up. 0 while nothing was rounded away;
    /// never decreases. Not part of `==`.
    private(set) var minFiniteError: [Double]
    /// Per row, the error allowance of the maximum side; as `minFiniteError`.
    private(set) var maxFiniteError: [Double]

    /// The activities of the rows of `lp.a` over the column bounds `lower`, `upper`.
    ///
    /// A coefficient `a > 0` puts `a·lower` into the minimum and `a·upper` into the maximum;
    /// `a < 0` the other way round. The bounds are given apart from the problem's own because
    /// the callers measure working bounds. O(nonzeros).
    public init(lp: CompiledLP, lower: [Double], upper: [Double]) {
        precondition(lower.count == lp.n && upper.count == lp.n, "column bounds must have n entries")
        matrix = lp.a
        minFinite = [Double](repeating: 0, count: lp.m)
        maxFinite = [Double](repeating: 0, count: lp.m)
        minInfinite = [Int](repeating: 0, count: lp.m)
        maxInfinite = [Int](repeating: 0, count: lp.m)
        minFiniteLow = [Double](repeating: 0, count: lp.m)
        maxFiniteLow = [Double](repeating: 0, count: lp.m)
        minFiniteError = [Double](repeating: 0, count: lp.m)
        maxFiniteError = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            for p in matrix.range(ofColumn: j) {
                let a = matrix.values[p]
                if a == 0 { continue }
                let i = Int(matrix.rowIndex[p])
                let atMinimum = a > 0 ? lower[j] : upper[j]
                let atMaximum = a > 0 ? upper[j] : lower[j]
                if Self.isSummed(a, atMinimum) {
                    Self.add(
                        a, atMinimum, negated: false, high: &minFinite[i], low: &minFiniteLow[i],
                        allowance: &minFiniteError[i])
                } else {
                    minInfinite[i] += 1
                }
                if Self.isSummed(a, atMaximum) {
                    Self.add(
                        a, atMaximum, negated: false, high: &maxFinite[i], low: &maxFiniteLow[i],
                        allowance: &maxFiniteError[i])
                } else {
                    maxInfinite[i] += 1
                }
            }
        }
    }

    /// Moves the bounds of one column from `old` to `new` in every row the column enters.
    ///
    /// - Precondition: `old` is the bounds this value holds for the column: the ones given to
    ///   `init` or to the last update of the column. The caller owns this: the value does not
    ///   know which column a counted contribution belongs to. A wrong `old` stops the process
    ///   only when it would take a row's count below zero. Any other wrong `old` corrupts the
    ///   value silently: a counted one takes another column's count away (in the row `x + y`
    ///   with y counted, saying that x was counted leaves a finite minimum where the truth
    ///   is `-∞`), and a summed one leaves the finite parts wrong.
    ///
    /// Per entry the old contribution is taken out and the new one put in; a contribution
    /// that turns summed moves from the count to the finite part, and one that turns counted
    /// moves back. A side whose bound does not change is not touched, so an update with
    /// `old == new` leaves the value bit for bit as it was. O(column length).
    public mutating func update(
        column: Int, from old: (lower: Double, upper: Double), to new: (lower: Double, upper: Double)
    ) {
        let lowerChanged = old.lower != new.lower
        let upperChanged = old.upper != new.upper
        if !lowerChanged && !upperChanged { return }
        for p in matrix.range(ofColumn: column) {
            let a = matrix.values[p]
            if a == 0 { continue }
            let i = Int(matrix.rowIndex[p])
            // As in `init`: a > 0 meets the lower bound in the minimum and the upper bound in
            // the maximum; any other coefficient the other way round.
            let minimumChanged = a > 0 ? lowerChanged : upperChanged
            let maximumChanged = a > 0 ? upperChanged : lowerChanged
            if minimumChanged {
                Self.replace(
                    a, a > 0 ? old.lower : old.upper, by: a > 0 ? new.lower : new.upper,
                    high: &minFinite[i], low: &minFiniteLow[i], allowance: &minFiniteError[i],
                    counted: &minInfinite[i])
            }
            if maximumChanged {
                Self.replace(
                    a, a > 0 ? old.upper : old.lower, by: a > 0 ? new.upper : new.lower,
                    high: &maxFinite[i], low: &maxFiniteLow[i], allowance: &maxFiniteError[i],
                    counted: &maxInfinite[i])
            }
        }
    }

    /// `update(column:from:to:)` for a column whose entries are not the matrix's: the
    /// presolve's overlay (specification v0.2 §7.8, MPR-03.1) hands the entries the column
    /// has now. The same operations in the same order as `update(column:from:to:)` performs
    /// for a column of the matrix with these entries, so for a column's own entries the
    /// value comes out the same, bit for bit. (That loop is repeated here and not shared, so
    /// that the one every solve runs is untouched.)
    ///
    /// - Precondition: as for `update(column:from:to:)`, and every contribution of these
    ///   entries over `old` is in this value: those of the matrix's column, moved by
    ///   `replaceCoefficient(row:from:to:lower:upper:)` wherever an entry differs.
    mutating func update(
        entries: [(row: Int32, value: Double)], from old: (lower: Double, upper: Double),
        to new: (lower: Double, upper: Double)
    ) {
        let lowerChanged = old.lower != new.lower
        let upperChanged = old.upper != new.upper
        if !lowerChanged && !upperChanged { return }
        for entry in entries {
            let a = entry.value
            if a == 0 { continue }
            let i = Int(entry.row)
            let minimumChanged = a > 0 ? lowerChanged : upperChanged
            let maximumChanged = a > 0 ? upperChanged : lowerChanged
            if minimumChanged {
                Self.replace(
                    a, a > 0 ? old.lower : old.upper, by: a > 0 ? new.lower : new.upper,
                    high: &minFinite[i], low: &minFiniteLow[i], allowance: &minFiniteError[i],
                    counted: &minInfinite[i])
            }
            if maximumChanged {
                Self.replace(
                    a, a > 0 ? old.upper : old.lower, by: a > 0 ? new.upper : new.lower,
                    high: &maxFinite[i], low: &maxFiniteLow[i], allowance: &maxFiniteError[i],
                    counted: &maxInfinite[i])
            }
        }
    }

    /// One entry of row `row` changes its coefficient from `old` to `new` (0: no entry) in
    /// a column whose bounds are `lower`, `upper`: the contribution of `old` leaves both
    /// sides of the row and that of `new` enters, as `init` puts a contribution in. From
    /// here on the sums are those of the caller's matrix (the presolve's overlay), not of
    /// `matrix`, which `init`, `update(column:from:to:)` and `==` go on reading: the caller
    /// moves such a column through `update(entries:from:to:)`.
    ///
    /// - Precondition: `old` is the coefficient whose contribution over these bounds this
    ///   value holds for the entry (0 where it holds none), as for `update`.
    mutating func replaceCoefficient(row i: Int, from old: Double, to new: Double, lower: Double, upper: Double) {
        if old != 0 {
            let atMinimum = old > 0 ? lower : upper
            let atMaximum = old > 0 ? upper : lower
            if Self.isSummed(old, atMinimum) {
                Self.add(
                    old, atMinimum, negated: true, high: &minFinite[i], low: &minFiniteLow[i],
                    allowance: &minFiniteError[i])
            } else {
                precondition(minInfinite[i] > 0, "RowActivity.replaceCoefficient: a counted contribution the row does not hold")
                minInfinite[i] -= 1
            }
            if Self.isSummed(old, atMaximum) {
                Self.add(
                    old, atMaximum, negated: true, high: &maxFinite[i], low: &maxFiniteLow[i],
                    allowance: &maxFiniteError[i])
            } else {
                precondition(maxInfinite[i] > 0, "RowActivity.replaceCoefficient: a counted contribution the row does not hold")
                maxInfinite[i] -= 1
            }
        }
        if new != 0 {
            let atMinimum = new > 0 ? lower : upper
            let atMaximum = new > 0 ? upper : lower
            if Self.isSummed(new, atMinimum) {
                Self.add(
                    new, atMinimum, negated: false, high: &minFinite[i], low: &minFiniteLow[i],
                    allowance: &minFiniteError[i])
            } else {
                minInfinite[i] += 1
            }
            if Self.isSummed(new, atMaximum) {
                Self.add(
                    new, atMaximum, negated: false, high: &maxFinite[i], low: &maxFiniteLow[i],
                    allowance: &maxFiniteError[i])
            } else {
                maxInfinite[i] += 1
            }
        }
    }

    /// The smallest value row `row` can take over the bounds: `-∞` when a contribution to the
    /// minimum is counted, the finite part otherwise.
    public func minActivity(_ row: Int) -> Double {
        minInfinite[row] > 0 ? -.infinity : minFinite[row]
    }

    /// The largest value row `row` can take over the bounds: `+∞` when a contribution to the
    /// maximum is counted, the finite part otherwise.
    public func maxActivity(_ row: Int) -> Double {
        maxInfinite[row] > 0 ? .infinity : maxFinite[row]
    }

    /// The smallest value row `row` can take without one of its entries: the minimum activity
    /// of the other columns of the row. Bound tightening divides the row's slack by it.
    ///
    /// - Precondition: `coefficient` is the entry of a column in row `row`, and `lower`,
    ///   `upper` are that column's bounds as this value last saw them (`init` or the last
    ///   `update` of the column). The caller owns this: the value does not know which column
    ///   a counted contribution belongs to. Wrong arguments stop the process only when they
    ///   name a counted contribution in a row whose count is zero. Any other wrong arguments
    ///   give a wrong result silently: in a row with a count of one, an entry wrongly said to
    ///   be the counted one gets the finite part where the truth is infinite.
    ///
    /// When the entry's contribution is a counted one, the result is the finite part if it is
    /// the row's only counted one and `-∞` otherwise. When it is a summed one, the result is
    /// `-∞` if the row counts any and otherwise the finite part less the contribution.
    public func minActivity(_ row: Int, withoutEntry coefficient: Double, lower: Double, upper: Double) -> Double {
        Self.residual(
            coefficient, coefficient > 0 ? lower : upper, high: minFinite[row], low: minFiniteLow[row],
            counted: minInfinite[row], unbounded: -.infinity)
    }

    /// The largest value row `row` can take without one of its entries: the maximum activity
    /// of the other columns of the row.
    ///
    /// - Precondition: as for `minActivity(_:withoutEntry:lower:upper:)`.
    ///
    /// When the entry's contribution is a counted one, the result is the finite part if it is
    /// the row's only counted one and `+∞` otherwise. When it is a summed one, the result is
    /// `+∞` if the row counts any and otherwise the finite part less the contribution.
    public func maxActivity(_ row: Int, withoutEntry coefficient: Double, lower: Double, upper: Double) -> Double {
        Self.residual(
            coefficient, coefficient > 0 ? upper : lower, high: maxFinite[row], low: maxFiniteLow[row],
            counted: maxInfinite[row], unbounded: .infinity)
    }

    // MARK: - Residuals rounded outward

    /// The smallest value row `row` can take without one of its entries, rounded down: a
    /// double that is not above the true residual minimum, that is the exact sum of the
    /// exact products of the row's other summed contributions.
    ///
    /// `minActivity(_:withoutEntry:lower:upper:)` gives the double nearest to the residual
    /// this value holds, which can lie above the true one. A bound derived from it then lies
    /// inside the true bound and cuts off points that satisfy the row: without x, the row
    /// `0.05x + y + z` with y fixed at 1e15 and z at least 0.0749999 is at least
    /// 1e15 + 0.0749999; the nearest double is 1e15 + 0.125, and from `… ≤ 1e15 + 0.125` it
    /// gives x ≤ 0 where x = 1 is feasible.
    /// **Whatever derives a bound from a residual uses this function and
    /// `maxActivityAbove`, never the nearest ones.**
    ///
    /// Two things can put the nearest double above the true residual, and the result goes
    /// down for each.
    /// - The rounding of the double-double to one double. The low part is at most half a
    ///   unit in the last place of the high part; when it is negative the sum lies below the
    ///   high part, and the next double down is taken, which is not above the sum.
    /// - What the double-double sums have themselves lost, which the low part does not show:
    ///   the row's error allowance (`minFiniteError`) and what taking the entry's
    ///   contribution out has rounded away. When that total is not 0 it is subtracted, and
    ///   the difference is taken one double further down, which is not above the exact
    ///   difference.
    ///
    /// The result is exact when the allowance is 0 and the residual is a double: integer
    /// data of moderate size comes back as it is. Otherwise it is below the nearest double
    /// by one double for each of the two steps that applied, and by more only when the
    /// allowance has grown past the spacing of the doubles at the residual. The same holds
    /// on every path: with the entry's contribution taken out, with the finite part as it
    /// stands (the entry's contribution is the row's only counted one), and for a
    /// coefficient that is zero.
    ///
    /// `-∞` whenever `minActivity(_:withoutEntry:lower:upper:)` is `-∞`, and when the
    /// allowance is not a number.
    ///
    /// - Precondition: as for `minActivity(_:withoutEntry:lower:upper:)`.
    public func minActivityBelow(_ row: Int, withoutEntry coefficient: Double, lower: Double, upper: Double) -> Double {
        guard
            let rest = Self.residualParts(
                coefficient, coefficient > 0 ? lower : upper, high: minFinite[row], low: minFiniteLow[row],
                allowance: minFiniteError[row], counted: minInfinite[row])
        else { return -.infinity }
        // Written so that a low part that is NaN moves the result down, the safe side.
        let rounded = rest.low >= 0 ? rest.high : rest.high.nextDown
        if rest.allowance == 0 { return rounded }
        // The difference to nearest is at most half a spacing above the exact one, so its
        // neighbour below is not above it. A NaN allowance gives NaN here: unknown.
        let lowered = (rounded - rest.allowance).nextDown
        return lowered.isNaN ? -.infinity : lowered
    }

    /// The largest value row `row` can take without one of its entries, rounded up: a double
    /// that is not below the true residual maximum. The mirror image of
    /// `minActivityBelow(_:withoutEntry:lower:upper:)`, which says why it exists and when it
    /// is exact: a positive low part moves the result to the next double up, and an error
    /// allowance (`maxFiniteError` and what taking the entry out has rounded away) that is
    /// not 0 is added, the sum taken one double further up.
    ///
    /// `+∞` whenever `maxActivity(_:withoutEntry:lower:upper:)` is `+∞`, and when the
    /// allowance is not a number.
    ///
    /// - Precondition: as for `minActivity(_:withoutEntry:lower:upper:)`.
    public func maxActivityAbove(_ row: Int, withoutEntry coefficient: Double, lower: Double, upper: Double) -> Double {
        guard
            let rest = Self.residualParts(
                coefficient, coefficient > 0 ? upper : lower, high: maxFinite[row], low: maxFiniteLow[row],
                allowance: maxFiniteError[row], counted: maxInfinite[row])
        else { return .infinity }
        // Written so that a low part that is NaN moves the result up, the safe side.
        let rounded = rest.low <= 0 ? rest.high : rest.high.nextUp
        if rest.allowance == 0 { return rounded }
        let raised = (rounded + rest.allowance).nextUp
        return raised.isNaN ? .infinity : raised
    }

    /// The smallest value row `row` can take over the bounds, rounded down: a double that
    /// is not above the true minimum activity, the exact sum of the exact products of the
    /// row's summed contributions. `-∞` when a contribution to the minimum is counted, and
    /// when the allowance is not a number.
    ///
    /// `minActivity(_:)` gives the nearest double, which can lie above the true minimum: by
    /// half a unit in its last place, and by what the sums have lost. A test that calls a
    /// row infeasible because its smallest value is above the row's upper side uses this
    /// one, so that it never fails a row which the true activity satisfies. It is
    /// `minActivityBelow(_:withoutEntry:lower:upper:)` with nothing taken out, rounded the
    /// same way: exact when the allowance is 0 and the minimum is a double.
    public func minActivityBelow(_ row: Int) -> Double {
        // A coefficient of zero takes nothing out and reads no bound.
        minActivityBelow(row, withoutEntry: 0, lower: 0, upper: 0)
    }

    /// The largest value row `row` can take over the bounds, rounded up: a double that is
    /// not below the true maximum activity. `+∞` when a contribution to the maximum is
    /// counted, and when the allowance is not a number. The mirror image of
    /// `minActivityBelow(_:)`, for a test against the row's lower side.
    public func maxActivityAbove(_ row: Int) -> Double {
        maxActivityAbove(row, withoutEntry: 0, lower: 0, upper: 0)
    }

    // MARK: - One row saved and written back (PRP-02.3)

    /// Everything the structure holds for one row: the finite parts with their low parts,
    /// the numbers of contributions that are counted and not summed, and the error
    /// allowances.
    struct SavedRow: Sendable {
        var minFinite: Double
        var maxFinite: Double
        var minInfinite: Int
        var maxInfinite: Int
        var minFiniteLow: Double
        var maxFiniteLow: Double
        var minFiniteError: Double
        var maxFiniteError: Double
    }

    /// What the structure holds for `row`, for `restore(row:to:)` to write back.
    func saved(row: Int) -> SavedRow {
        SavedRow(
            minFinite: minFinite[row], maxFinite: maxFinite[row], minInfinite: minInfinite[row],
            maxInfinite: maxInfinite[row], minFiniteLow: minFiniteLow[row], maxFiniteLow: maxFiniteLow[row],
            minFiniteError: minFiniteError[row], maxFiniteError: maxFiniteError[row])
    }

    /// Writes back what `saved(row:)` returned. The row is then what it was, bit for bit,
    /// the error allowances included. An update there and back does not give that: each
    /// update can only add to an allowance, and taking a contribution out and putting one in
    /// leaves other low parts than the sum had.
    mutating func restore(row: Int, to saved: SavedRow) {
        minFinite[row] = saved.minFinite
        maxFinite[row] = saved.maxFinite
        minInfinite[row] = saved.minInfinite
        maxInfinite[row] = saved.maxInfinite
        minFiniteLow[row] = saved.minFiniteLow
        maxFiniteLow[row] = saved.maxFiniteLow
        minFiniteError[row] = saved.minFiniteError
        maxFiniteError[row] = saved.maxFiniteError
    }

    // MARK: - Equality

    /// Whether two values measure the same matrix and hold the same sums and counts: the
    /// high and the low parts of both sides and the numbers of counted contributions, as
    /// before the error allowances existed. O(nonzeros) for the matrix.
    ///
    /// The allowances (`minFiniteError`, `maxFiniteError`) are left out on purpose. They
    /// record the history of a value, not its state: a value that was updated back and forth
    /// and a value built afresh over the same bounds can hold the same sums with different
    /// allowances, and they are equal. Two equal values may therefore give outward residuals
    /// (`minActivityBelow`, `maxActivityAbove`) that differ by what their histories lost.
    public static func == (lhs: RowActivity, rhs: RowActivity) -> Bool {
        lhs.matrix == rhs.matrix && lhs.minFinite == rhs.minFinite && lhs.maxFinite == rhs.maxFinite
            && lhs.minInfinite == rhs.minInfinite && lhs.maxInfinite == rhs.maxInfinite
            && lhs.minFiniteLow == rhs.minFiniteLow && lhs.maxFiniteLow == rhs.maxFiniteLow
    }

    // MARK: - The arithmetic

    /// Whether the contribution `a·bound` is summed (true) or counted (false). The one rule
    /// `init`, `update` and the residuals share. False for a NaN product.
    private static func isSummed(_ a: Double, _ bound: Double) -> Bool {
        Swift.abs(a * bound) <= largestSummedContribution
    }

    /// Adds the exact product `a·bound`, or its negative, to the double-double `(high, low)`
    /// and leaves it normalized: `high` is the double nearest to the sum.
    ///
    /// Two of its additions round, the two that gather the low parts. What each rounds away
    /// is measured exactly, and the two magnitudes are added to `allowance`, rounded up: with
    /// S the exact value of `(high, low)` before, the exact `S ± a·bound` lies within what
    /// was added to the allowance of `(high, low)` after. Nothing is added when both
    /// additions are exact and the product is held exactly.
    ///
    /// The product is held exactly, as its double and the FMA remainder, unless the remainder
    /// underflows: then the pair is off by less than `Double.leastNonzeroMagnitude`, which
    /// the two-sums cannot see. A product that is not zero and below `smallestExactProduct`
    /// in magnitude therefore adds that much to what was lost, whether its remainder did
    /// underflow or not. A product that is zero because the bound is (or the coefficient)
    /// is exact and adds nothing: a column at 0 must not cost a row its exactness.
    private static func add(
        _ a: Double, _ bound: Double, negated: Bool, high: inout Double, low: inout Double,
        allowance: inout Double
    ) {
        // The product as a double and what the double rounds away, exact by FMA.
        var product = a * bound
        var remainder = (-product).addingProduct(a, bound)
        if negated {
            product = -product
            remainder = -remainder
        }
        // Error-free sum of the high parts (Knuth's two-sum).
        let sum = high + product
        let shifted = sum - high
        let error = (high - (sum - shifted)) + (product - shifted)
        // The low parts, then one more two-sum to normalize.
        let gathered = error + remainder
        let tail = low + gathered
        // What those two additions rounded away, by two-sums again: exact, and zero when
        // the additions were. A sum that is NaN goes into the allowance as it is, and the
        // outward residuals then read "unknown".
        let gatheredShift = gathered - error
        let gatheredLost = (error - (gathered - gatheredShift)) + (remainder - gatheredShift)
        let tailShift = tail - low
        let tailLost = (low - (tail - tailShift)) + (gathered - tailShift)
        var lost = Swift.abs(gatheredLost) + Swift.abs(tailLost)
        // The remainder may have underflowed: the pair is then not the product. Asked of the
        // factors, not of the product, which can have underflowed to zero itself.
        if Swift.abs(product) < smallestExactProduct && a != 0 && bound != 0 {
            lost += Double.leastNonzeroMagnitude
        }
        if lost != 0 { allowance = (allowance + lost.nextUp).nextUp }
        let total = sum + tail
        let moved = total - sum
        low = (sum - (total - moved)) + (tail - moved)
        high = total
    }

    /// Takes the contribution `a·old` out of one side of a row and puts `a·new` in. A counted
    /// contribution lives in the count, never in the finite part.
    private static func replace(
        _ a: Double, _ old: Double, by new: Double, high: inout Double, low: inout Double,
        allowance: inout Double, counted: inout Int
    ) {
        if isSummed(a, old) {
            add(a, old, negated: true, high: &high, low: &low, allowance: &allowance)
        } else {
            precondition(
                counted > 0,
                "RowActivity.update: `from` is not the bounds last given for this column (a counted contribution the row does not hold)")
            counted -= 1
        }
        if isSummed(a, new) {
            add(a, new, negated: false, high: &high, low: &low, allowance: &allowance)
        } else {
            counted += 1
        }
    }

    /// One side of a row without the contribution `a·bound`; `unbounded` is that side's
    /// infinity.
    private static func residual(
        _ a: Double, _ bound: Double, high: Double, low: Double, counted: Int, unbounded: Double
    ) -> Double {
        if a == 0 { return counted > 0 ? unbounded : high }
        if isSummed(a, bound) {
            if counted > 0 { return unbounded }
            var rest = high
            var restLow = low
            var unused = 0.0
            add(a, bound, negated: true, high: &rest, low: &restLow, allowance: &unused)
            return rest
        }
        precondition(
            counted > 0,
            "RowActivity: the entry's bounds are not the ones last given for its column (a counted contribution the row does not hold)")
        return counted == 1 ? high : unbounded
    }

    /// One side of a row without the contribution `a·bound`, as the double-double it is: the
    /// high part, which is the double nearest to the sum, the low part beside it, and the
    /// error allowance of that pair: the side's own (`allowance`) and what taking the
    /// contribution out has rounded away. `nil` where `residual` gives the side's infinity: a
    /// contribution other than the entry's is counted. The cases are those of `residual`,
    /// which rounds the same sum to nearest.
    private static func residualParts(
        _ a: Double, _ bound: Double, high: Double, low: Double, allowance: Double, counted: Int
    ) -> (high: Double, low: Double, allowance: Double)? {
        if a == 0 { return counted > 0 ? nil : (high, low, allowance) }
        if isSummed(a, bound) {
            if counted > 0 { return nil }
            var rest = high
            var restLow = low
            var restAllowance = allowance
            add(a, bound, negated: true, high: &rest, low: &restLow, allowance: &restAllowance)
            return (rest, restLow, restAllowance)
        }
        precondition(
            counted > 0,
            "RowActivity: the entry's bounds are not the ones last given for its column (a counted contribution the row does not hold)")
        return counted == 1 ? (high, low, allowance) : nil
    }
}
