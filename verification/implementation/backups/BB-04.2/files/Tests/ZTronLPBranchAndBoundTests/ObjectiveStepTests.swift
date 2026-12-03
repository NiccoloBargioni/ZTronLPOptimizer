import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding A4-03: the objective has a step only when every cost is on one lattice up to
/// rounding, and a nonzero cost is never the multiple 0.
@Suite struct ObjectiveStepTests {
    /// The step of a pure-integer problem with these costs.
    static func step(_ c: [Double]) -> Double {
        BranchAndBound<Simplex>.objectiveStep(
            of: denseMIP(
                c: c, rows: [[Double](repeating: 1, count: c.count)], rl: [0], ru: [5], integer: Array(c.indices)))
    }

    @Test func aCostOffTheLatticeGivesNoStep() async throws {
        // min x1 + 1e-9·x2, x1 + (1e-9 / 1.5)·x2 ≥ 0.5, x1 binary, x2 integer in [0, 1e9].
        // By hand: x1 = 1 costs at least 1; x1 = 0 needs x2 ≥ 7.5e8 and costs 0.75.
        let tinyCost = denseMIP(
            c: [1, 1e-9], rows: [[1, 1e-9 / 1.5]], rl: [0.5], ru: [inf], xu: [1, 1e9], integer: [0, 1])
        let runs = try await knownOptimumRuns(
            "tiny cost", tinyCost, optimum: 0.75, with: HeuristicIncumbentTests.searches)
        withKnownIssue("A4-03: a cost of 1e-9 counts as an integral 0 and the objective step becomes 1") {
            #expect(Self.step([1, 1e-9]) == 0)
            #expect(Self.step([1, 1.0000000005]) == 0)
            expectOptimum(runs)
        }
    }

    /// Control: costs that are multiples of one step up to the rounding of a decimal keep it.
    @Test func costsOnALatticeKeepTheirStep() {
        #expect(Self.step([2, 4, 6]) == 2)
        #expect(Self.step([1.5, 3]) == 1.5)
        #expect(Self.step([0.07, 0.21]) == 0.07)
        #expect(Self.step([1234.56, 0.01]) == 0.01)
    }
}
