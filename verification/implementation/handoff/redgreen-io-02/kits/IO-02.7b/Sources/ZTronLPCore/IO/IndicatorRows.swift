// Indicator constraints as big-M rows (specification v0.2 §9.3; group IO-02).
//
// A line `IF row column value` of the MPS section INDICATORS says that the row must hold when
// the binary column z has the value. Over the box of the row's other columns the row's
// activity s = aᵀx lies between its minimum L and its maximum U (`RowActivity`), and with
// M = max(U − b, 0) the row `s ≤ b` is, for value 1, the row `s + M·z ≤ b + M`, and for value
// 0 the row `s − M·z ≤ b`: either holds exactly when z differs from the value or s ≤ b. A row
// `s ≥ b` is the mirror image with M = max(b − L, 0). The proofs are in
// verification/lean/IndicatorRows.lean (I2 to I5), with what follows.
//
// - Any larger M does as well, and a smaller one cuts off a vertex of the box (I6). The M
//   computed here is therefore never below the exact one: the activity is taken rounded
//   outward and every sum is rounded upward.
// - When the binary has a coefficient a_z in its own row, the M of value 0 has to cover the
//   activity with z = 1, the value that switches the indicator off: M ≥ U + a_z − b, with U
//   over the row without the binary (I8 as corrected; the M over the row without the binary
//   alone cuts off a point when a_z > 0).
// - The rewrite is the indicator only for a column that is 0 or 1 (an integer column with
//   the bounds 0 and 1, or one that its bounds fix at 0 or at 1), only on the box, and only
//   with a finite activity (I9).

/// The big-M form of the rows that indicators switch.
enum IndicatorRows {
    /// The side of a row that an indicator switches: `aᵀx ≤ b` or `aᵀx ≥ b`.
    enum Side: Sendable { case atMost, atLeast }

    /// The M that switches one side of row `row` off: for `≤ b` the largest activity of the
    /// row without the binary less b, for `≥ b` b less the smallest; 0 when that is negative
    /// (the row then holds on the whole box), and `nil` when the activity needed is infinite.
    ///
    /// `activity` measures the row over the bounds of its columns, the binary's among them;
    /// `binaryCoefficient` is the binary's entry in the row, 0 when it has none,
    /// `binaryBounds` the binary's bounds as `activity` holds them (0 and 1, or both 0 or
    /// both 1 for a binary that its bounds fix: the proofs ask that the binary is 0 or 1,
    /// which a fixed one is), and `value` the value of the indicator. The binary's own
    /// contribution is taken out of the activity with those bounds. With an entry and value
    /// 0 the binary's coefficient is then added (see the head of this file): the M covers
    /// z = 1 whether or not the bounds let the binary get there.
    ///
    /// The result is never below the exact M: the activity is `maxActivityAbove` or
    /// `minActivityBelow`, which `RowActivity` rounds outward, and the one or two sums after
    /// it are rounded upward. It is the exact M when those sums are doubles, as for integer
    /// data of moderate size; otherwise it is above the exact one by what `RowActivity` moved
    /// outward (one or two doubles and the row's error allowance) and by less than one
    /// spacing of the doubles per sum. A contribution that `RowActivity` counts and does not
    /// sum (larger than `RowActivity.largestSummedContribution`) is an infinite activity
    /// here. `bound` is finite.
    static func bigM(
        activity: RowActivity, row: Int, side: Side, bound: Double, binaryCoefficient: Double = 0,
        binaryBounds: (lower: Double, upper: Double) = (0, 1), value: Int = 1
    ) -> Double? {
        let m: Double
        switch side {
        case .atMost:
            let rest = activity.maxActivityAbove(
                row, withoutEntry: binaryCoefficient, lower: binaryBounds.lower, upper: binaryBounds.upper)
            guard rest < .infinity else { return nil }
            let largest = value == 0 ? sumUp(rest, binaryCoefficient) : rest
            m = Swift.max(sumUp(largest, -bound), 0)
        case .atLeast:
            let rest = activity.minActivityBelow(
                row, withoutEntry: binaryCoefficient, lower: binaryBounds.lower, upper: binaryBounds.upper)
            guard rest > -.infinity else { return nil }
            let smallest = value == 0 ? sumDown(rest, binaryCoefficient) : rest
            m = Swift.max(sumUp(bound, -smallest), 0)
        }
        return m.isFinite ? m : nil
    }

    /// The side `aᵀx ≤ b` of a row under an indicator, as a row over the binary too: the
    /// binary's new coefficient and the new right-hand side. For value 1 the coefficient
    /// gains `+M` and the right-hand side becomes `b + M`; for value 0 the coefficient gains
    /// `−M` and b stays (IndicatorRows.lean, I2, I3 and I8). `m` is the `bigM` of this side
    /// for this value, or any number above it.
    ///
    /// The two sums are rounded to the side that cuts off nothing: the right-hand side
    /// upward, the coefficient downward. With the indicator off the new row then holds on
    /// the whole box, as with exact sums. With it on, the row reads `aᵀx ≤ b` exactly for
    /// value 0 (b is untouched and the binary is 0), and for value 1 it reads `aᵀx + a_z ≤ b′`
    /// with b′ the new right-hand side less the new coefficient plus a_z: not below b, and
    /// above it by less than one spacing of the doubles at `b + M` plus one at `a_z + M`;
    /// equal to b when both sums are doubles. A point of the row is never cut off; a point
    /// that misses the row by less than that can pass.
    static func rewrittenAtMost(
        bound: Double, binaryCoefficient: Double = 0, value: Int, bigM m: Double
    ) -> (binaryCoefficient: Double, bound: Double) {
        if value == 1 {
            return (sumDown(binaryCoefficient, m), sumUp(bound, m))
        }
        return (sumDown(binaryCoefficient, -m), bound)
    }

    /// The side `aᵀx ≥ b` of a row under an indicator: the mirror image of `rewrittenAtMost`.
    /// For value 1 the binary's coefficient gains `−M` and the right-hand side becomes
    /// `b − M`; for value 0 the coefficient gains `+M` and b stays (IndicatorRows.lean, I4).
    /// `m` is the `bigM` of this side for this value, or any number above it. The sums are
    /// rounded the other way round: the right-hand side downward, the coefficient upward,
    /// with the same consequences.
    static func rewrittenAtLeast(
        bound: Double, binaryCoefficient: Double = 0, value: Int, bigM m: Double
    ) -> (binaryCoefficient: Double, bound: Double) {
        if value == 1 {
            return (sumUp(binaryCoefficient, -m), sumDown(bound, -m))
        }
        return (sumUp(binaryCoefficient, m), bound)
    }

    /// A row that takes the place of a row under an indicator: its name, the binary's
    /// coefficient in it, and its two sides. The other coefficients are the row's own.
    typealias Row = (name: String, binaryCoefficient: Double, lower: Double, upper: Double)

    /// The rows that take the place of row `row`, `lower ≤ aᵀx ≤ upper`, under an indicator
    /// with this value; `nil` when a side that has to be switched has no finite activity.
    ///
    /// A `≤` row (no finite lower side) and a `≥` row (no finite upper side) give one row, in
    /// the row's place and under its name. A row with two finite sides, an equality or a
    /// range, gives two (I5): its `≤` half first, in the row's place, and its `≥` half as a
    /// new row named `<name>_ge`, each with its own M. A row without a finite side has
    /// nothing to switch and comes back as it is.
    static func rows(
        name: String, lower: Double, upper: Double, binaryCoefficient: Double = 0,
        binaryBounds: (lower: Double, upper: Double) = (0, 1), value: Int, activity: RowActivity, row: Int
    ) -> [Row]? {
        let hasUpper = upper < .infinity
        let hasLower = lower > -.infinity
        var result: [Row] = []
        if hasUpper {
            guard
                let m = bigM(
                    activity: activity, row: row, side: .atMost, bound: upper,
                    binaryCoefficient: binaryCoefficient, binaryBounds: binaryBounds, value: value)
            else { return nil }
            let new = rewrittenAtMost(bound: upper, binaryCoefficient: binaryCoefficient, value: value, bigM: m)
            result.append((name, new.binaryCoefficient, -.infinity, new.bound))
        }
        if hasLower {
            guard
                let m = bigM(
                    activity: activity, row: row, side: .atLeast, bound: lower,
                    binaryCoefficient: binaryCoefficient, binaryBounds: binaryBounds, value: value)
            else { return nil }
            let new = rewrittenAtLeast(bound: lower, binaryCoefficient: binaryCoefficient, value: value, bigM: m)
            result.append((hasUpper ? name + "_ge" : name, new.binaryCoefficient, new.bound, .infinity))
        }
        if result.isEmpty { result.append((name, binaryCoefficient, lower, upper)) }
        return result
    }

    /// The smallest double that is not below the exact `a + b`, for finite numbers whose sum
    /// does not overflow: the sum to nearest and, by the error-free two-sum, what it rounded
    /// away; when that is positive the exact sum lies above, within half a spacing, and the
    /// next double up is the result.
    static func sumUp(_ a: Double, _ b: Double) -> Double {
        let sum = a + b
        let shifted = sum - a
        let error = (a - (sum - shifted)) + (b - shifted)
        return error > 0 ? sum.nextUp : sum
    }

    /// The largest double that is not above the exact `a + b`; the mirror image of `sumUp`.
    /// A sum of zero is +0: subtracted from 0, not negated, so that no row gets −0 as a side.
    static func sumDown(_ a: Double, _ b: Double) -> Double {
        0 - sumUp(-a, -b)
    }
}
