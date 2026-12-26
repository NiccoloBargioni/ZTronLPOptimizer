// A bare failing test, red on purpose, open for the sweep (specification v0.2 §13.17 item 113 (f) 1): what the
// second search of the repair of finding F1 of group TRE-01 leaves in a strip just beyond its line. Written by the
// session at the audit of the kit, from the pass's own measurement. Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct RootEndsStripFindingTests {
    /// MEDIUM by the session's grade (the value is right, the status is weaker and a warning says why; small
    /// models made for a strip that is 1e-7 wide; no model of the planted, hostile, healthy or review families
    /// lies in it). The model of `RootEndsTests.aContinuousColumnBesideItsEndBehindAChoice`: x0 whole in 0...1
    /// costs 1, and z has to lie d beyond its end where x0 = 0. From d = 1.1e-6 on the best admitted point is
    /// beyond the line, and the answer is 1. At d = 1.11e-6 to 1.2e-6 the node engine has a point within its own
    /// 1e-7 that lies just beyond the line, the second search leaves that leaf open, and the answer, 1, comes as
    /// `.feasible(stoppedBy: .searchExhausted)` where the search without the repair said `.optimal` (by the
    /// pass's reasoning: the first search alone says so). At 1.09e-6 and from 1.25e-6 on it is `.optimal`.
    @Test(arguments: [1.0, 20, 200], [1.11e-6, 1.15e-6, 1.2e-6])
    func anAnswerJustBeyondTheLineIsCalledOptimal(end: Double, d: Double) async throws {
        let lp = denseMIP(
            c: [1, 0, 0], rows: [[0, 0.05, 1], [-2, 1, 0]], rl: [0.05 * (end + d), -.infinity], ru: [.infinity, end],
            xl: [0, 0, -1], xu: [1, end + 5, 0], integer: [0])
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await ReviewTRE01Group.search(method).solve(lp, context: SolveContext())
            #expect(answer.objectiveValue == 1, "\(method): \(answer.objectiveValue ?? .nan)")
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
        }
    }
}
