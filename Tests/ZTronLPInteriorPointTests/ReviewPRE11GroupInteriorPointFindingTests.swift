// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report: verification/implementation/handoff/review-pre11/group/report.md).
// The suite fails on purpose: nothing here was repaired, the findings are put to the owner. A
// test leaves this file when its finding is repaired or decided. The numbers "3" and "4" in
// the comments below are findings 2 and 3 of the report (its "2" is matter C: finding F1 of
// the step review of PRE-11.3, open since that review, reaching a default answer).
// One change by the session, for the repository's lint (rule C6): the slow listener of
// `theSecondSolveKeepsTheTimeLimitOfTheFirst` watches the clock for 0.6 s where the reviewer
// had a blocking sleep of the thread. The file as the reviewer wrote it is in
// handoff/review-pre11/group/findings/.
//
// Closing review of group PRE-11 (2026-12-13). Findings kept as failing tests: each test is
// red on the code as the group leaves it and says what should hold.
// Compiles inside pkg/Tests/ZTronLPInteriorPointTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

private let reviewInf = Double.infinity
private func reviewLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

@Suite struct ReviewPRE11GroupInteriorPointFindingTests {
    /// Finding 1 of the closing review (medium), repair B in `InteriorPoint.solve`: the
    /// second solve, the one without presolve after a refused record, starts a new time
    /// limit. The private `solve` computes `Deadline.after(seconds: context.timeLimit)`
    /// itself and is called again for the second solve; `Simplex.solveReduced` is handed
    /// the deadline of the first.
    ///
    ///     min x − 1e-9·z     x + y ≥ 1     x, y, z ≥ 0     (the record of z is refused)
    ///
    /// A time limit of 0.3 s, and a listener that takes 0.6 s over the warning of the
    /// refused record: when the second solve starts, the limit has passed. Measured: the
    /// simplex answers `noSolution(stoppedBy: .timeLimit)` after 0.61 s (both methods); the
    /// interior point answers `optimal` after 0.61 s (both crossovers).
    /// What should hold: one time limit for the whole solve, as in the simplex.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func theSecondSolveKeepsTheTimeLimitOfTheFirst(_ crossover: InteriorPoint.Crossover) async throws {
        let lp = reviewLP(
            c: [1, 0, -1e-9], rows: [[1, 1, 0]], rl: [1], ru: [reviewInf], xl: [0, 0, 0],
            xu: [reviewInf, reviewInf, reviewInf])
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { event in
            if case .warning(let text) = event, text == Simplex.refusedPresolveRay {
                // The listener takes 0.6 s (the session's change for the repository's lint,
                // rule C6: the reviewer's sleep of the thread is a blocking primitive; this loop
                // watches the clock for the same time).
                let end = ContinuousClock.now + .milliseconds(600)
                while ContinuousClock.now < end {}
            }
        }
        // The reference: the simplex holds one deadline over both solves.
        let simplex = try await Simplex(.dual).solve(lp, context: context)
        #expect(simplex.warnings.contains(Simplex.refusedPresolveRay))
        #expect(simplex.status == .noSolution(stoppedBy: .timeLimit), "the simplex: \(simplex.status)")
        let answer = try await InteriorPoint(crossover: crossover).solve(lp, context: context)
        #expect(answer.warnings.contains(Simplex.refusedPresolveRay))
        #expect(
            answer.status == .noSolution(stoppedBy: .timeLimit),
            "the interior point: \(answer.status) after \(answer.seconds) s under a limit of 0.3 s")
    }

}
