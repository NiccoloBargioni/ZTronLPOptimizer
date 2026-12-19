// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report and mutants:
// verification/implementation/handoff/review-pre11/group/). Every test passes on the code;
// the session ran each mutant itself (handoff/review-pre11/group/session-mutants.txt).
// One change by the session, for the repository's lint (rules C3 and C6: no lock, no
// `@unchecked Sendable` without its invariant): `theSecondSolveSaysEachWarningOnce` records
// the events with the test support's `EventRecorder` where the reviewer had a box with a
// lock. What the test expects is unchanged; mutant D was run again on the changed test
// (session-mutants.txt, the last block). The file as the reviewer wrote it is in
// handoff/review-pre11/group/mutants/tests/.
//
// Closing review of group PRE-11 (2026-12-13). Gaps in the tests of repair B in the interior
// point, closed: each test passes on the code as the group leaves it and fails on the mutant
// named beside it (mutants/*.diff). Compiles inside pkg/Tests/ZTronLPInteriorPointTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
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

@Suite struct ReviewPRE11GroupInteriorPointGapTests {
    /// Mutant D (`mutants/D-interior-point-warns-of-integer-columns-twice.diff`): the second
    /// solve of a refused record does not repeat the warning of the integer columns, in the
    /// record and to the listener; one `.started`, one `.presolved`, one `.finished`.
    ///
    ///     min x − 1e-9·z     x + y ≥ 1     x, y, z ≥ 0, x integer
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func theSecondSolveSaysEachWarningOnce(_ crossover: InteriorPoint.Crossover) async throws {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)])
        let lp = CompiledLP(
            a: a, c: [1, 0, -1e-9], xl: [0, 0, 0], xu: [reviewInf, reviewInf, reviewInf], rl: [1], ru: [reviewInf],
            integerColumns: [0])
        let recorder = EventRecorder()
        let answer = try await InteriorPoint(crossover: crossover).solve(lp, context: recorder.context)
        let events = await recorder.finish()
        #expect(answer.status == .optimal)
        #expect(answer.warnings.filter { $0 == Simplex.refusedPresolveRay }.count == 1)
        #expect(answer.warnings.filter { $0.contains("integer columns") }.count == 1, "\(answer.warnings)")
        var heard = 0, started = 0, presolved = 0, finished = 0
        for event in events {
            switch event {
            case .warning(let text) where text.contains("integer columns"): heard += 1
            case .started: started += 1
            case .presolved: presolved += 1
            case .finished: finished += 1
            default: break
            }
        }
        #expect(heard == 1, "the listener heard the warning \(heard) times")
        #expect(started == 1 && presolved == 1 && finished == 1, "\(started) \(presolved) \(finished)")
    }

    /// Mutant E (`mutants/E-interior-point-checks-at-the-default-tolerance.diff`): the
    /// interior point asks at its own dual feasibility tolerance.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func presolvesRayIsCheckedAtTheCallersTolerance(_ crossover: InteriorPoint.Crossover) async throws {
        func alone(_ c: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 0, cols: 1, [(row: Int, col: Int, value: Double)]()), c: [-c], xl: [0],
                xu: [reviewInf], rl: [], ru: [])
        }
        var tight = Tolerances.default
        tight.dualFeasibility = 1e-10
        let passes = try await InteriorPoint(crossover: crossover, tolerances: tight).solve(alone(1e-9))
        #expect(passes.status == .unbounded, "\(passes.status)")
        #expect(!passes.warnings.contains(Simplex.refusedPresolveRay), "\(passes.warnings)")
        var loose = Tolerances.default
        loose.dualFeasibility = 1e-3
        let refused = try await InteriorPoint(crossover: crossover, tolerances: loose).solve(alone(1e-5))
        #expect(refused.warnings.contains(Simplex.refusedPresolveRay), "\(refused.status), \(refused.warnings)")
        #expect(refused.status != .unbounded, "\(refused.status)")
    }

    // MARK: Settled by the repair of the overflow case (2026-12-13)

    // Moved here unchanged from the suite of open findings: finding F1 of the step review of
    // PRE-11.3 as it reached the default answer (matter C of the closing review). Red before
    // the repair (handoff/review-pre11/group/, handoff/redgreen-pre11/overflow/red.log), green
    // since: the engines read the postsolved point and solve again without presolve where a
    // coordinate is not finite (specification v0.2 §7.5).
    // The test asks only where the answer is "optimal". Since the repair that is the primal
    // simplex and the interior point with crossover (the point (1e9, 0)); the dual simplex
    // and the interior point without crossover answer with a numerical failure, as without
    // presolve, and do not reach the two expectations. `PresolvePointFinite…Tests` state
    // the claim for every status.

    /// Matter C of the brief: finding F1 of the review of PRE-11.3 (open) reaches the
    /// default answer of the interior point as well (the model and the numbers are in
    /// `ReviewPRE11GroupSimplexFindingTests`). Measured: optimal, objective +∞, point
    /// [0, +∞], 0 iterations, both crossovers; with presolve off and crossover `.lite` the
    /// answer is optimal with the objective 1e9.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func anOptimalAnswerThroughAFreeSingletonHasAFinitePoint(_ crossover: InteriorPoint.Crossover) async throws {
        let lp = reviewLP(
            c: [1, 1e-300], rows: [[1, 1e-300]], rl: [1e9], ru: [1e9], xl: [0, -reviewInf], xu: [reviewInf, reviewInf])
        let answer = try await InteriorPoint(crossover: crossover).solve(lp)
        if answer.status == .optimal {
            let point = answer.primal ?? []
            #expect(point.allSatisfy { $0.isFinite }, "optimal with the point \(point)")
            #expect(answer.objectiveValue?.isFinite == true, "optimal with the objective \(String(describing: answer.objectiveValue))")
        }
    }
}
