// The absolute violation of a point (specification v0.2 §4.3).
//
// The simplex checks its answer under a relative rule: on the problem before scaling, an excess
// counts when it is above the tolerance times max(1, t), where t is the sum of the magnitudes of
// the terms it is computed from (`Simplex.unscaledViolation`). That rule stays, because an
// absolute 1e-7 is below rounding for a row whose terms are 1e9. What such a rule leaves is said
// beside the point: the record of a solve has a place for the largest absolute excess over a
// column bound and over a row bound, measured on the problem as it was given.

/// The largest absolute excess of a point over a column bound and over a row bound.
///
/// An engine that fills it takes the two measures from `CompiledLP.maxViolation(at:)` on the
/// problem as it was given to `solve`: 0 where no bound is exceeded, `+∞` where a coordinate, a
/// row's activity or a bound is NaN. Integrality is not measured. A value built by hand holds
/// what it is given.
public struct Violation: Sendable, Hashable {
    /// The largest excess over a column bound.
    public var bounds: Double
    /// The largest excess over a row bound.
    public var rows: Double

    /// The absolute row violation above which a point the simplex accepts earns a warning
    /// (§4.3; `Simplex.roundingFloorWarning`).
    public static let reportThreshold = CoreConstants.reportThreshold

    public init(bounds: Double, rows: Double) {
        self.bounds = bounds
        self.rows = rows
    }

    /// The violation of `x` on `problem`: the two measures of `CompiledLP.maxViolation(at:)`.
    /// The interior point, branch and bound and CP-SAT build the value of their records with
    /// it (step STB-04.3); the simplex has `Simplex.absoluteViolation(of:on:)`, which does
    /// the same.
    package init(of x: [Double], on problem: CompiledLP) {
        let measured = problem.maxViolation(at: x)
        self.init(bounds: measured.bounds, rows: measured.rows)
    }
}
