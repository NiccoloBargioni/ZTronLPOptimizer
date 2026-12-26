import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

@testable import ZTronLPBranchAndBound

// Found by the review of step TRE-01.4 (2026-12-22, finding 2) in code older than that group,
// and run again by the session on the code as it was before the group: reduced-cost fixing at
// the nodes (`applyReducedCostFixing`) measures from the objective the engine reports, and a
// multiplier of the wrong sign inside the dual tolerance then lets it fix a column the optimum
// needs (`verification/lean/NodePropagation.lean`, N5). §13.17 item 75 of the specification.

/// min 1.69e-7·x + 0.183·p − 1.65e-7·w − 0.5·t + 0.103·q + 0.233·r + 1e5·s with
///
///     x + 2e6·p + s ≥ 1e6       (x in [0, 2e6] integer, p binary)
///     2q + 2r + s ≥ 1           (q, r binary)
///     w + t ≤ 7.5               (w in [0, 7], t in [0, 1])
///     4x + 3w + q + s ≥ 1       (s in [0, 1])
///
/// The optimum is −0.2280010725 at x = 1e6, p = 0, w = 6.5, t = 1, q = 1 (HiGHS 1.16.1 and by
/// hand); with p = 1 in place of x the value is −0.2140010725, 140 times the default gap worse.
enum NodeFixingModel {
    static let optimum = -0.2280010725
    static func lp() -> CompiledLP {
        let inf = Double.infinity
        let rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
            ([(0, 1), (1, 2e6), (6, 1)], 1e6, inf), ([(4, 2), (5, 2), (6, 1)], 1, inf),
            ([(2, 1), (3, 1)], -inf, 7.5), ([(0, 4), (2, 3), (4, 1), (6, 1)], 1, inf),
        ]
        let c: [Double] = [1.69e-7, 0.183, -1.65e-7, -0.5, 0.103, 0.233, 1e5]
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: [0, 0, 0, 0, 0, 0, 0],
            xu: [2e6, 1, 7, 1, 1, 1, 1], rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: [0, 1, 4, 5])
    }
}

@Suite struct NodeFixingFindingTests {
    /// Red: with the primal method, no scaling and every default of the search the answer is
    /// `.optimal` at −0.2140000275.
    @Test func theSearchWithTheUnscaledPrimalEngineFindsTheOptimum() async throws {
        let answer = try await BranchAndBound(engine: Simplex(.primal, scaling: .none), deterministic: true)
            .solve(NodeFixingModel.lp(), context: SolveContext())
        #expect(
            (answer.objectiveValue ?? 0) <= NodeFixingModel.optimum + 2e-4,
            "\(answer.status): \(String(describing: answer.objectiveValue))")
    }
}

@Suite struct NodeFixingConfirmationTests {
    /// Green: the same model with the other engines and settings that were run, the package's
    /// defaults among them.
    @Test func theOtherSettingsFindTheOptimumOfThatModel() async throws {
        let runs: [(String, BranchAndBound<Simplex>)] = [
            ("primal, no scaling, heuristics off", BranchAndBound(engine: Simplex(.primal, scaling: .none), heuristics: .none, deterministic: true)),
            ("dual, no scaling", BranchAndBound(engine: Simplex(.dual, scaling: .none), deterministic: true)),
            ("primal, default scaling", BranchAndBound(engine: Simplex(.primal), deterministic: true)),
            ("dual, default scaling", BranchAndBound(engine: Simplex(.dual), deterministic: true)),
            ("every default", BranchAndBound()),
        ]
        for (label, strategy) in runs {
            let answer = try await strategy.solve(NodeFixingModel.lp(), context: SolveContext())
            #expect(answer.status == .optimal, "\(label)")
            #expect(
                Swift.abs((answer.objectiveValue ?? 0) - NodeFixingModel.optimum) <= 2e-4,
                "\(label): \(String(describing: answer.objectiveValue))")
        }
    }
}
