import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding B4-02: the objective of an incumbent is the objective of its point, and a node
/// whose LP point was rounded is closed only by the cutoff.
@Suite struct IncumbentObjectiveTests {
    /// The finder's minimized model: nine binaries, a knapsack row and three rows that tie two
    /// binaries with a coefficient of 1e6 and a right-hand side between 0 and 1 (times `shift`).
    static func tiedKnapsack(shift: Double = 1) -> CompiledLP {
        denseMIP(
            c: [2, 21, 1, 24, 3, 22, 7, 11, 9],
            rows: [
                [2, 7, 5, 4, 9, 2, 4, 8, 0],
                [0, 1e6, -1e6, 0, 0, 0, 0, 0, 0],
                [0, 1e6, 0, 0, 0, 0, -1e6, 0, 0],
                [0, 0, 0, 0, -1e6, 0, 0, 0, 1e6],
            ],
            rl: [-inf, -inf, -inf, -inf],
            ru: [21, 0.7381787698023262 * shift, 0.8789166025652512 * shift, 0.6272604256811957 * shift],
            xu: [Double](repeating: 1, count: 9), integer: Array(0..<9), sense: .maximize)
    }

    /// min 2e6·z − w − 1999999·q, w − 1e6·z ≤ −999999.5, z binary, w in [0, 10], q fixed at 1.
    /// By hand: z = 0 needs w ≤ −999999.5; z = 1 allows w ≤ 0.5, so the optimum is 0.5 at
    /// (1, 0.5, 1). The LP relaxation has z = 0.9999995, w = 0, value 0; rounded, (1, 0, 1) has value 1.
    static func roundingCost() -> CompiledLP {
        denseMIP(
            c: [2e6, -1, -1_999_999], rows: [[-1e6, 1, 0]], rl: [-inf], ru: [-999_999.5],
            xl: [0, 0, 1], xu: [1, 10, 1], integer: [0, 2])
    }

    static func expectOwnObjective(_ runs: [KnownOptimumRun]) {
        for run in runs {
            guard let x = run.primal else { continue }
            #expect(run.objective == run.lp.objective(at: x), "\(run.label): \(run.objective ?? .nan) at a point of value \(run.lp.objective(at: x))")
        }
    }

    @Test func theIncumbentHasItsOwnObjectiveAndTheOptimumIsNotPruned() async throws {
        let tied = Self.tiedKnapsack()
        #expect(bruteForce(tied) == 67)
        var runs = try await knownOptimumRuns("tied knapsack", tied, optimum: 67, with: RoundedLPPointTests.searches)
        runs += try await knownOptimumRuns(
            "rounding cost", Self.roundingCost(), optimum: 0.5, with: RoundedLPPointTests.searches)
        withKnownIssue("B4-02: the incumbent keeps the LP objective of the unrounded point") {
            expectOptimum(runs)
            Self.expectOwnObjective(runs)
        }
    }

    /// Control: with right-hand sides of 0 the LP has nothing fractional to use.
    @Test func exactTiesAreUnchanged() async throws {
        let exact = Self.tiedKnapsack(shift: 0)
        #expect(bruteForce(exact) == 67)
        let runs = try await knownOptimumRuns("exact ties", exact, optimum: 67, with: RoundedLPPointTests.searches)
        expectOptimum(runs)
    }
}
