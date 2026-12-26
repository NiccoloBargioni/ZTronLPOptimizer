// Rule L1 before the first pivot (RT-01): a stop that is pending while the simplex presolves
// or scales ends the solve there. Nothing is timed: what is checked is what was built.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct SimplexStopTests {
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSolveWhoseLimitHasPassedBuildsNoEngine(_ method: Simplex.Method) async throws {
        let lp = try NetlibFixtures.load("degen2")
        var expired = SolveContext()
        expired.timeLimit = 0
        // With presolve the stop lands in presolve, without it in scaling.
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp, context: expired)
            #expect(analysis.status == .noSolution(stoppedBy: .timeLimit))
            #expect(analysis.primal == nil && analysis.iterations == 0 && analysis.refactorizations == 0)
            #expect(analysis.basis == Basis.allLogical(for: lp))
        }
        // Control: a limit that does not bind changes no pivot.
        var generous = SolveContext()
        generous.timeLimit = 3_600
        let plain = try await Simplex(method).solve(lp)
        let limited = try await Simplex(method).solve(lp, context: generous)
        #expect(plain.status == .optimal && limited.status == .optimal)
        #expect(plain.iterations == limited.iterations && plain.basis == limited.basis)
    }
}
