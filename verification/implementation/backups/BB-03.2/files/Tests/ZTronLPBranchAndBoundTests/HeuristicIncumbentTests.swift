import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Findings A4-02 and B4-04: a point found by rounding or diving becomes an incumbent only if
/// it meets the rows in the model's units and in the rows' own units.
@Suite struct HeuristicIncumbentTests {
    /// Heuristics on; the node limit only guards against a long search.
    static var searches: [(String, BranchAndBound<Simplex>)] {
        [
            ("default", BranchAndBound(nodeLimit: 5_000)),
            ("deterministic", BranchAndBound(nodeLimit: 5_000, deterministic: true)),
        ]
    }

    /// max x1 + x2, 3·x1 + 3·x2 ≤ `rhs`, integers in [0, 1e7]: the optimum is ⌊rhs / 3⌋.
    static func knapsack(rhs: Double) -> CompiledLP {
        denseMIP(c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [rhs], xu: [1e7, 1e7], integer: [0, 1], sense: .maximize)
    }

    @Test func aRoundedPointMustMeetTheRows() async throws {
        // min x, 2x − z ≥ 20,000,001, z in [0, 0.5]: x ≥ 10,000,000.5, so the optimum is 10,000,001.
        let mixed = denseMIP(c: [1, 0], rows: [[2, -1]], rl: [20_000_001], ru: [inf], xu: [inf, 0.5], integer: [0])
        // min x, 3x + y ≥ 1e9 + 1, y fixed at 0: x ≥ 333,333,333.67, so the optimum is 333,333,334.
        let covering = denseMIP(c: [1, 0], rows: [[3, 1]], rl: [1e9 + 1], ru: [inf], xu: [1e9, 0], integer: [0])
        // max x + y, 1e-7·x + 1e-7·y ≤ 1.5e-7, binaries: x + y ≤ 1.5, so the optimum is 1.
        let small = denseMIP(
            c: [1, 1], rows: [[1e-7, 1e-7]], rl: [-inf], ru: [1.5e-7], xu: [1, 1], integer: [0, 1], sense: .maximize)
        var runs = try await knownOptimumRuns(
            "knapsack", Self.knapsack(rhs: 29_999_999), optimum: 9_999_999, with: Self.searches)
        runs += try await knownOptimumRuns("mixed", mixed, optimum: 10_000_001, with: Self.searches)
        runs += try await knownOptimumRuns("covering", covering, optimum: 333_333_334, with: Self.searches)
        runs += try await knownOptimumRuns("small units", small, optimum: 1, with: Self.searches)
        withKnownIssue("A4-02, B4-04: heuristic incumbents pass a test relative to the row bound") {
            expectOptimum(runs)
        }
    }

    /// Control: with a right-hand side of 3,000,001 the old allowance (0.3) was already below
    /// one unit. The nearest rounding (1,000,000, 0) has activity 3,000,000 and is accepted.
    @Test func aRoundedPointThatMeetsItsRowIsStillAccepted() async throws {
        expectOptimum(
            try await knownOptimumRuns(
                "knapsack, rhs 3,000,001", Self.knapsack(rhs: 3_000_001), optimum: 1_000_000, with: Self.searches))
    }
}
