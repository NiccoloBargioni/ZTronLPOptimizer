// Crossed bounds: a lower bound above its upper bound.
//
// `CompiledLP` accepts any bound arrays of the right length, so a problem built by hand,
// derived with `withColumnBounds` / `withRowBounds` / `applying`, changed by a `BoundChange`
// or read from an LP file can hold `xl[j] > xu[j]` or `rl[i] > ru[i]`. Such a problem has no
// feasible point. This file is the one definition of "crossed" the engines share: each LP
// engine asks it before it solves and answers `.infeasible`.

/// A column or a row of a `CompiledLP` whose bounds no value satisfies.
public struct CrossedBound: Sendable, Hashable, CustomStringConvertible {
    /// `true` for a row (`rl`, `ru`), `false` for a column (`xl`, `xu`).
    public let isRow: Bool
    /// The row or column index.
    public let index: Int
    /// The row or column name.
    public let name: String
    public let lower: Double
    public let upper: Double

    public var description: String {
        "\(isRow ? "row" : "column") \(name) has lower bound \(lower) above upper bound \(upper)"
    }
}

extension CompiledLP {
    /// Whether no value satisfies `lower ≤ value ≤ upper` within `tolerance`.
    ///
    /// True when the lower bound exceeds the upper one by more than `tolerance`, taken as an
    /// absolute number whatever the size of the bounds. That is the rule of HiGHS, and the
    /// package's since 2026-12-14; until then the tolerance was relative,
    /// `tolerance · (1 + |lower|)`, under which `x = 1e8` and `x = 1e8 + 1` were one value.
    /// It is the rule `Presolve` applies to a continuous column: a smaller crossing describes
    /// a fixed value, the midpoint, which misses each bound by at most half the tolerance
    /// (`verification/lean/CrossedBounds.lean`). From 2²⁹ on, two doubles that differ at all
    /// differ by more than 1e-7, the default tolerance: there every crossing is crossed, a
    /// crossing of one unit in the last place included (so does HiGHS). Also true when the
    /// lower bound is +∞ or the upper bound is −∞, which no finite value satisfies. A NaN
    /// bound is not judged here (the result is false).
    public static func boundsCross(lower: Double, upper: Double, tolerance: Double) -> Bool {
        if lower == .infinity || upper == -.infinity { return true }
        return lower - upper > tolerance
    }

    /// The first column, or else the first row, whose bounds cross (`boundsCross`); `nil` when
    /// none does. Integrality is not considered. O(n + m).
    public func firstCrossedBound(tolerance: Double = Tolerances.default.primalFeasibility) -> CrossedBound? {
        for j in 0..<n where Self.boundsCross(lower: xl[j], upper: xu[j], tolerance: tolerance) {
            return CrossedBound(isRow: false, index: j, name: names.column(j), lower: xl[j], upper: xu[j])
        }
        for i in 0..<m where Self.boundsCross(lower: rl[i], upper: ru[i], tolerance: tolerance) {
            return CrossedBound(isRow: true, index: i, name: names.row(i), lower: rl[i], upper: ru[i])
        }
        return nil
    }
}
