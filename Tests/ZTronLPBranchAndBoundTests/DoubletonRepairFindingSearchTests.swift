// Found while §13.17 item 76 was repaired, and not part of it: a bare failing test, no repair.
// (Its Core twin is `DoubletonRepairFindingTests.swift`; the search is only here.)

import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

@Suite struct DoubletonRepairFindingSearchTests {
    /// What the presolve of mode `.reduceMILP` leaves of a chain of twenty equations: one
    /// integer column, three rows, no presolve needed to solve it.
    ///
    ///     min x0 − x3 − 0.3·x4
    ///     0.01·x1 − 1e6·x2 = −7548885682.256821
    ///     1e-4·x0 − 100·x1 = −3795950718.22281
    ///     2·x3 + 0.7·x4 + 1e-7·x2 ≤ 5.100754926562501
    ///     x0 in [0, 7e10], x1 near 3.8e7, x2 near 7549.2653, x3 integer in [0, 2], x4 in [0, 7.29]
    static func model() -> CompiledLP {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 1, 0.010000000000000002), (0, 2, -1_000_000), (1, 0, 0.00010000000000000003), (1, 1, -100),
            (2, 3, 2), (2, 4, 0.7), (2, 2, 1.0000000000000005e-07),
        ]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 5, entries), c: [1, 0, 0, -1, -0.3], c0: 0, sense: .minimize,
            xl: [0, 37959507.182228096, 7549.265277328643, 0, 0],
            xu: [69534271289, 38029041.4535171, 7549.265972671356, 2, 7.285714288699551],
            rl: [-7548885682.256821, -3795950718.22281, -.infinity],
            ru: [-7548885682.256821, -3795950718.22281, 5.100754926562501], integerColumns: [3], names: nil)
    }

    /// The relaxation has the optimum (0, 37959507.18, 7549.26527732862, 2, 1.571428571) with
    /// the value −2.4714285714, whole in x3 and admitted as an incumbent. The search finds
    /// it, or nothing better than 0, and ends after one node without a proof.
    @Test(arguments: ["the default search", "no heuristics", "dual simplex, one thread, exact gap"])
    func aModelOfThreeRowsIsSolvedToTheEnd(_ setting: String) async throws {
        let lp = Self.model()
        let relaxed = try await Simplex(.dual, presolve: false).solve(lp.relaxed())
        let point = try #require(relaxed.primal)
        try #require(relaxed.status == .optimal && abs(lp.objective(at: point) + 2.471428571) < 1e-6)
        try #require(IncumbentRule.admits(point, on: lp, feasibility: 1e-7) && point[3] == 2, "\(point)")
        let (exact, one) = (Gap(relative: 0, absolute: 1e-9), SolveContext())
        let answer =
            switch setting {
            case "the default search": try await BranchAndBound().solve(lp, context: one)
            case "no heuristics": try await BranchAndBound(heuristics: .none).solve(lp, context: one)
            default:
                try await BranchAndBound(
                    engine: Simplex(.dual), presolve: .boundsOnly, gap: exact, deterministic: true
                ).solve(lp, context: one)
            }
        let value = answer.objectiveValue ?? .nan
        #expect(
            answer.status == .optimal && abs(value + 2.471428571) < 1e-6,
            "\(answer.status) \(value), bound \(answer.bound ?? .nan), \(answer.nodesProcessed) nodes")
    }
}
