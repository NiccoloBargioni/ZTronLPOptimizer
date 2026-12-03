// Presolve and scaling ask whether to stop (RT-01). The question is a stub that counts and
// says "stop" at its k-th call: every question is one at which the work really ends.

import Testing
import ZTronLPCore
import ZTronLPTestSupport

@Suite struct SetUpStopTests {
    @Test func presolveStopsAtEveryQuestion() throws {
        let lp = try NetlibFixtures.load("degen2")
        let plain = Presolve.run(lp)
        var questions = 0
        let polled = try #require(Presolve.run(lp, stop: { questions += 1; return false }))
        #expect(questions >= 2)                                // each pass, and the assembly
        // Control: a question that is never answered "stop" changes nothing.
        #expect(polled.outcome == plain.outcome && polled.reduced == plain.reduced)
        #expect(polled.columnOrigin == plain.columnOrigin && polled.rowOrigin == plain.rowOrigin)
        for k in 1...questions {
            var asked = 0
            let stopped = Presolve.run(lp, stop: { asked += 1; return asked == k })
            #expect(stopped == nil && asked == k)
        }
        // Off is the identity and asks nothing.
        var asked = 0
        #expect(Presolve.run(lp, mode: .off, stop: { asked += 1; return true }) != nil && asked == 0)
    }

    @Test func scalingStopsAtEveryQuestion() throws {
        let lp = try NetlibFixtures.load("degen2")
        for mode in [ScalingMode.none, .equilibration, .geometricEquilibration] {
            var questions = 0
            let polled = try #require(Scaler.scale(lp, mode: mode, stop: { questions += 1; return false }))
            #expect(questions >= 2)                            // on entry, and before the scaled copy
            #expect(polled == Scaler.scale(lp, mode: mode))
            for k in 1...questions {
                var asked = 0
                let stopped = Scaler.scale(lp, mode: mode, stop: { asked += 1; return asked == k })
                #expect(stopped == nil && asked == k)
            }
        }
    }
}
