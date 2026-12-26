// A confirmation beside the repair of the slack that forcing rows give up (specification v0.2 §13.17 item 112 (h) 4;
// seen by the repair pass and written down by the session). Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct GivenUpSlackColdStartTests {
    /// Rows that are forcing as typed, `a·x + y ≤ side` with x ≥ 1000 and a·1000 = side in decimals, with
    /// `v ≤ 5e14·y` behind them and v ≤ 100 (`GivenUpSlackTests.rows`). The simplex without presolve, from a cold
    /// start, ends at −111 on each: v at its bound, with a y of 2e-13 that misses the row by less than any
    /// tolerance of the engine. That is the optimum over the points that the checker of §13.4 accepts, and no
    /// point of any reading has less: 11 is the most that the other two columns make, and 100 the bound of v. The
    /// default solve ends elsewhere on the same rows (−11 as typed, or the optimum of the doubles as stored where
    /// plain doubles show a slack): the readings differ by the setting, and this pins the one of `presolve: false`.
    @Test(arguments: [(0.7, 700.0), (0.1, 100.0), (0.3, 300.0), (0.6, 600.0), (0.9, 900.0)])
    func aColdStartWithoutPresolveEndsAtTheOptimumOverThePointsThatTheCheckerAccepts(_ a: Double, _ side: Double) async throws {
        let lp = GivenUpSlackTests.rows(a, 1000, side, 5e14)
        let answer = try await Simplex(presolve: false).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(Swift.abs((answer.objectiveValue ?? .nan) + 111) < 1e-9, "\(String(describing: answer.objectiveValue))")
        let x = try #require(answer.primal)
        #expect(x[2] == 100 && x[1] > 0 && x[1] < 1e-12, "\(x)")
        #expect(Simplex.missBeyondTheCheck(x, on: lp) == 0)
    }
}
