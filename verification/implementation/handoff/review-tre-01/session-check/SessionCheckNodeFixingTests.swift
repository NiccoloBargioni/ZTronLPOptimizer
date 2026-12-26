import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

@testable import ZTronLPBranchAndBound

/// The session's own check of finding 2 of TRE-01.4's review, on the code BEFORE group TRE-01:
/// the model of `ReviewTRE01Step4.wrongSign`, whose optimum is −0.2280010725 (HiGHS 1.16.1 and
/// by hand: x = 1e6, p = 0, w = 6.5, t = 1, q = 1).
@Suite struct SessionCheckNodeFixingTests {
    static let inf = Double.infinity
    static func model() -> CompiledLP {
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

    @Test func theSearchBeforeTheGroupOnTheModelOfTheWrongSign() async throws {
        let lp = Self.model()
        let optimum = -0.2280010725
        let runs: [(String, BranchAndBound<Simplex>)] = [
            ("primal, no scaling, all defaults", BranchAndBound(engine: Simplex(.primal, scaling: .none), deterministic: true)),
            ("primal, no scaling, heuristics off", BranchAndBound(engine: Simplex(.primal, scaling: .none), heuristics: .none, deterministic: true)),
            ("dual, no scaling, all defaults", BranchAndBound(engine: Simplex(.dual, scaling: .none), deterministic: true)),
            ("primal, default scaling", BranchAndBound(engine: Simplex(.primal), deterministic: true)),
            ("dual, default scaling", BranchAndBound(engine: Simplex(.dual), deterministic: true)),
            ("every default", BranchAndBound()),
        ]
        for (label, strategy) in runs {
            let answer = try await strategy.solve(lp, context: SolveContext())
            print("SESSION-CHECK \(label): \(answer.status) objective \(String(describing: answer.objectiveValue)) bound \(String(describing: answer.bound))")
            #expect((answer.objectiveValue ?? 0) <= optimum + 2e-4, "\(label): \(answer.status) \(String(describing: answer.objectiveValue))")
        }
    }
}
