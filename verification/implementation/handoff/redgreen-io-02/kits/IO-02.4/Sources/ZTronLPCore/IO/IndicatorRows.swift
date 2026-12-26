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
// - The rewrite is the indicator only for a column that is integer with the bounds 0 and 1,
//   only on the box, and only with a finite activity (I9).

/// The big-M form of the rows that indicators switch.
enum IndicatorRows {
    /// The side of a row that an indicator switches: `aᵀx ≤ b` or `aᵀx ≥ b`.
    enum Side: Sendable { case atMost, atLeast }

    /// The M that switches one side of row `row` off: for `≤ b` the largest activity of the
    /// row without the binary less b, for `≥ b` b less the smallest; 0 when that is negative
    /// (the row then holds on the whole box), and `nil` when the activity needed is infinite.
    ///
    /// `activity` measures the row over the bounds of its columns, the binary's bounds 0 and 1
    /// among them; `binaryCoefficient` is the binary's entry in the row, 0 when it has none,
    /// and `value` the value of the indicator. With an entry and value 0 the binary's
    /// coefficient is added to the activity (see the head of this file).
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
        activity: RowActivity, row: Int, side: Side, bound: Double, binaryCoefficient: Double = 0, value: Int = 1
    ) -> Double? {
        let m: Double
        switch side {
        case .atMost:
            let rest = activity.maxActivityAbove(row, withoutEntry: binaryCoefficient, lower: 0, upper: 1)
            guard rest < .infinity else { return nil }
            let largest = value == 0 ? sumUp(rest, binaryCoefficient) : rest
            m = Swift.max(sumUp(largest, -bound), 0)
        case .atLeast:
            let rest = activity.minActivityBelow(row, withoutEntry: binaryCoefficient, lower: 0, upper: 1)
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
    static func sumDown(_ a: Double, _ b: Double) -> Double {
        -sumUp(-a, -b)
    }
}
