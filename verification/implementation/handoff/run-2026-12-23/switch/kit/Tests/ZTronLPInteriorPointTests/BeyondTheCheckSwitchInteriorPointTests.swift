// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103), on the interior point. Asked for a status of its own
// (`SolveContext.beyondTheCheck == .statusOfItsOwn`), such an answer is
// `.feasible(stoppedBy: .pointBeyondTheCheck)`. What the default answers is in
// `WithinTheCheckInteriorPointTests`, and stays as it is there.
//
// Two runs of the interior point are compared here by their status and by the measure of their
// own points, not value for value: the factorizations are Accelerate's, and nothing in this
// target says that two runs agree to the last bit.

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct BeyondTheCheckSwitchInteriorPointTests {
    typealias F = WithinTheCheckInteriorPointFindingTests
    typealias W = WithinTheCheckInteriorPointTests
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    static func asked(_ name: BeyondTheCheck) -> SolveContext {
        var context = SolveContext()
        context.beyondTheCheck = name
        return context
    }

    /// The status that an answer `usual` of the default has when it is asked for a status of
    /// its own: the status of its own where it is ".optimal" at a point that the checker refuses
    /// by the test's own measure, its own status otherwise.
    static func expected(of usual: InteriorPointAnalysis, on lp: CompiledLP) -> SolveStatus {
        usual.status == .optimal && W.miss(usual.primal ?? [], lp) > 1 ? own : usual.status
    }

    /// A record is renamed by its status, the name asked for and the measure, and by nothing
    /// else; what is renamed keeps everything but its status.
    @Test func aRecordIsRenamedByTheMeasureAlone() {
        let lp = F.model([[1, 1]], rl: [-F.inf], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1])
        func record(_ status: SolveStatus, _ point: [Double]?) -> InteriorPointAnalysis {
            InteriorPointAnalysis(
                base: SolveRecord(status: status, objectiveValue: -1, bound: -1, primal: point, warnings: ["said"]),
                iterations: 9, finalMu: 1e-9, primalResidual: 1e-10, dualResidual: 1e-11, crossover: nil)
        }
        let beyond = [0.5, 0.50001], within = [0.5, 0.5]
        let limited = SolveStatus.feasible(stoppedBy: .iterationLimit)
        #expect(record(.optimal, beyond).named(.statusOfItsOwn, on: lp).status == Self.own)
        #expect(record(.optimal, beyond).named(.optimalWithWarning, on: lp).status == .optimal)
        #expect(record(.optimal, within).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(.optimal, nil).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(limited, beyond).named(.statusOfItsOwn, on: lp).status == limited)
        #expect(record(.infeasibleOrUnbounded, nil).named(.statusOfItsOwn, on: lp).status == .infeasibleOrUnbounded)
        let renamed = record(.optimal, beyond).named(.statusOfItsOwn, on: lp)
        #expect(renamed.base.status == Self.own && renamed.primal == beyond && renamed.warnings == ["said"])
        #expect(renamed.objectiveValue == -1 && renamed.bound == -1 && renamed.iterations == 9)
        #expect(renamed.finalMu == 1e-9 && renamed.primalResidual == 1e-10 && renamed.dualResidual == 1e-11)
    }

    /// A caller whose own tolerance is as wide as the limit: the vertex of the crossover is not
    /// solved again, and model 294 at five decades is ".optimal" at a point that misses row 2 by
    /// more than the limit, without a word of the checker. Asked for a status of its own the
    /// answer has it; the record of the crossover is the run inside and keeps its word. The
    /// listener hears the status that is returned, once and last.
    @Test func aToleranceAsWideAsTheLimitIsMeasuredToo() async throws {
        var wide = Tolerances()
        wide.primalFeasibility = 1e-6
        let lp = F.moved294
        let usual = try await InteriorPoint(tolerances: wide).solve(lp, context: SolveContext())
        #expect(usual.status == .optimal && !W.isWarned(usual.warnings), "\(usual.status) \(usual.warnings)")
        #expect(W.miss(usual.primal ?? [], lp) > 1, "\(W.miss(usual.primal ?? [], lp))")

        var context = Self.asked(.statusOfItsOwn)
        let stream = context.makeEventStream()
        let asked = try await InteriorPoint(tolerances: wide).solve(lp, context: context)
        var finished: [SolveStatus] = []
        var last: SolverEvent? = nil
        for await event in stream {
            if case .finished(let status, _) = event { finished.append(status) }
            last = event
        }
        #expect(asked.status == Self.own && finished == [Self.own], "\(asked.status) \(finished)")
        #expect(last?.isFinished == true)
        #expect(W.miss(asked.primal ?? [], lp) > 1 && !W.isWarned(asked.warnings), "\(asked.warnings)")
        #expect(asked.crossover?.status == .optimal && asked.crossover?.primal == asked.primal)
        #expect(asked.objectiveValue != nil && asked.dual != nil && asked.reducedCosts != nil)
    }

    /// An answer that the solve brought within the limit keeps the word: with its own tolerance
    /// the interior point answers model 294 with the optimum of the rows moved out by 0.037 of
    /// the limit (`aVertexBeyondTheLimitIsReplacedByANearerOne`), ".optimal" either way.
    @Test(arguments: [true, false])
    func anAnswerBroughtWithinTheLimitIsStillOptimal(presolve: Bool) async throws {
        let lp = F.moved294
        let asked = try await InteriorPoint(presolve: presolve).solve(lp, context: Self.asked(.statusOfItsOwn))
        #expect(asked.status == .optimal && W.isWarned(asked.warnings), "\(asked.status) \(asked.warnings)")
        #expect(W.miss(asked.primal ?? [], lp) <= 0.04, "\(W.miss(asked.primal ?? [], lp))")
    }

    /// An answer that is not called optimal keeps its word, whatever its point: the model that no
    /// point of the checker's holds ends "infeasible" either way, without a value. Such an answer
    /// carries the point that the run stopped at (measured at the first run of this test, which
    /// had expected none), 3.4 times the limit out or more as every point of this model is; it is
    /// no optimum, and it is not renamed.
    @Test func anInfeasibleAnswerKeepsItsWord() async throws {
        let usual = try await InteriorPoint().solve(W.beyond, context: SolveContext())
        let asked = try await InteriorPoint().solve(W.beyond, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .infeasible && asked.status == .infeasible, "\(usual.status), asked \(asked.status)")
        #expect(asked.objectiveValue == nil && asked.crossover?.status == .infeasible)
        #expect(asked.warnings.filter { $0.hasSuffix("it accepts no point") }.count == 1, "\(asked.warnings)")
        let point = try #require(asked.primal)
        #expect(W.miss(point, W.beyond) > 3.4, "\(W.miss(point, W.beyond))")
    }

    /// An interior point without a vertex is measured like any other point: on model 294 the
    /// solve without crossover answers by the measure of its own point, either way.
    @Test func aPointWithoutAVertexIsMeasuredToo() async throws {
        let lp = F.moved294
        let usual = try await InteriorPoint(crossover: .none).solve(lp, context: SolveContext())
        let asked = try await InteriorPoint(crossover: .none).solve(lp, context: Self.asked(.statusOfItsOwn))
        #expect(asked.crossover == nil)
        #expect(asked.status == Self.expected(of: usual, on: lp), "\(usual.status), asked \(asked.status)")
        #expect(asked.status != .optimal || W.miss(asked.primal ?? [], lp) <= 1)
    }

    /// Healthy input, the 240 planted LPs of `aVertexWithinTheLimitIsNotSolvedAgain`: asked for a
    /// status of its own, 238 are ".optimal" at a point within the limit, as by default, and
    /// none has the status of its own.
    @Test func aHealthyOptimumKeepsItsWord() async throws {
        var optimal = 0, renamed = 0
        for s in 0..<400 where (s / 5) % 5 <= 2 {
            let planted = ReviewDEF01GroupIP.healthy(s)
            let asked = try await InteriorPoint().solve(planted.lp, context: Self.asked(.statusOfItsOwn))
            if asked.status == Self.own { renamed += 1 }
            guard asked.status == .optimal else { continue }
            optimal += 1
            #expect(W.miss(asked.primal ?? [], planted.lp) <= 1, "\(s)")
            #expect(ReviewDEF01GroupIP.relative(asked.objectiveValue, planted.objective) <= 1e-6, "\(s)")
        }
        #expect(optimal == 238 && renamed == 0, "\(optimal) optimal, \(renamed) renamed")
    }
}
