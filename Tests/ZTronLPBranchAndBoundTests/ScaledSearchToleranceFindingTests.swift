import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// The closing review of group DEF-14 (specification v0.2 §13.14), its finding F1: the search of
// `BranchAndBound` built its own tolerances from `Tolerances.default`
// (`BranchAndBound.swift`, `let tolerances = Tolerances.default`), whatever tolerances its engine
// was built with. The incumbent test (`IncumbentRule.admits`) and the check of an integral node
// point then judged at 1e-7 a point the engine accepted at 1e-6, as `neos-3421095-cinca` did
// under `bbdual` at a tolerance scale of 10 ("integral point violates the problem as given").
// Repaired on 2026-12-09: the search reads the engine's tolerances (`searchTolerances`).

/// min −x with x integer in [0, 1], y continuous in [0, 1], and the row x + y ≤ 1 − `miss`.
/// The LP optimum is x = 1 − `miss`, y = 0: for a miss below the integrality tolerance (1e-6)
/// it is integral within that tolerance, and its rounding x = 1, y = 0 misses the row by `miss`.
/// The row has two columns, so the bound-only presolve leaves it and x's bounds alone.
private func nearlyIntegralRow(miss: Double) -> CompiledLP {
    denseMIP(c: [-1, 0], rows: [[1, 1]], rl: [-.infinity], ru: [1 - miss], xu: [1, 1], integer: [0])
}

/// The row's miss of the point x = 1, y = 0: between the default feasibility tolerance (1e-7)
/// and ten times it (1e-6).
private let miss = 5e-7

// This suite failed before the repair of F1 (`handoff/redgreen-def14/review-f1-scaled-search-
// tolerance-red.txt`) and passes after it, unchanged (`…-green.txt`).
@Suite struct ScaledSearchToleranceFindingTests {
    /// F1. An engine built with `Tolerances().scaled(by: 10)` accepts a point that misses a row
    /// by up to 1e-6. What should hold: the search of a `BranchAndBound` over that engine judges
    /// its incumbents and its integral node points with that same tolerance, so the point
    /// x = 1, y = 0, which misses the row by 5e-7, is a feasible integer point of the search, and
    /// the best one (objective −1). Before the repair the search judged it at 1e-7: it refused
    /// the rounded root point, branched, and either ended in `numericalFailure` (the child x ≥ 1
    /// answers the integral point x = 1, which it refused again, with nothing left to branch on)
    /// or settled for x = 0.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSearchOverAScaledEngineJudgesItsPointsAtTheEnginesTolerance(method: Simplex.Method) async throws {
        let scaled = Tolerances().scaled(by: 10)
        #expect(scaled.primalFeasibility == 1e-6)
        let lp = nearlyIntegralRow(miss: miss)
        let analysis = try await BranchAndBound(
            engine: Simplex(method, tolerances: scaled), heuristics: .none, deterministic: true
        ).solve(lp)
        #expect(analysis.status == .optimal, "\(method): \(analysis.status)")
        let objective = try #require(analysis.objectiveValue, "\(method): no incumbent, \(analysis.status)")
        #expect(abs(objective - -1) <= 1e-9, "\(method): objective \(objective)")
        #expect(analysis.primal?.first == 1, "\(method): \(analysis.primal ?? [])")
    }
}

@Suite struct ScaledSearchToleranceTests {
    /// The default stays: over an engine built with the default tolerances, the same point
    /// misses the row by five times the feasibility tolerance (1e-7) and is no point of the
    /// search. The only feasible integer points have x = 0, so the optimum is 0.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSearchOverAnUnscaledEngineStillRefusesAPointMissingARowBeyondTheDefault(method: Simplex.Method) async throws {
        let lp = nearlyIntegralRow(miss: miss)
        let analysis = try await BranchAndBound(
            engine: Simplex(method), heuristics: .none, deterministic: true
        ).solve(lp)
        #expect(analysis.status == .optimal, "\(method): \(analysis.status)")
        let objective = try #require(analysis.objectiveValue, "\(method): no incumbent, \(analysis.status)")
        #expect(abs(objective) <= 1e-9, "\(method): objective \(objective)")
        #expect(analysis.primal?.first == 0, "\(method): \(analysis.primal ?? [])")
    }
}
