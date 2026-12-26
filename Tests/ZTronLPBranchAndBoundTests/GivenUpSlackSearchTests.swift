// A confirmation beside the finding of GivenUpSlackFindingTests.swift (ZTronLPSimplexTests; specification v0.2 §13.17
// item 101), asked of the search. The root presolve of a search runs rule P3 too, in the modes `.boundsOnly` and
// `.reduceMILP`, and there no duals are asked what the slack of a forcing row is worth. On the finding's rows
// nothing is lost: this was green before the repair, which has no part in it. Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPNumerics

@Suite struct GivenUpSlackSearchTests {
    /// The finding's rows, `0.1·x + y ≤ 100.00000000000004` with x ≥ 1000 and `v ≤ 5e14·y`, beside `k ≤ 1.5` with
    /// k integer: `min −v − k`. The slack of the first row is 3.7e-14, v is 18.54 of it, and the optimum of
    /// these doubles is −19.54. The search ends there with `.boundsOnly`, and at −22.32 with `.reduce`, whose rules
    /// take the slack as the difference of rounded numbers, 4.3e-14. So does HiGHS 1.16.1 without its presolve; with
    /// it, HiGHS ends at −1.
    @Test(arguments: [(MILPPresolve.boundsOnly, -19.54), (.reduce, -22.32)])
    func theSearchKeepsASlackThatARowMultiplies(_ presolve: MILPPresolve, _ expected: Double) async throws {
        let inf = Double.infinity
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 0.1), (0, 1, 1), (1, 1, 5e14), (1, 2, -1), (2, 3, 1)]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, entries), c: [0, 0, -1, -1], xl: [1000, 0, 0, 0],
            xu: [2000, 1, 100, 2], rl: [-inf, 0, -inf], ru: [100.00000000000004, inf, 1.5], integerColumns: [3])
        #expect(lp.maxViolation(at: [1000, 3.7e-14, 18.5, 1]) == (0, 0))
        let answer = try await BranchAndBound(presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - expected) < 0.01, "\(String(describing: answer.objectiveValue))")
    }
}
