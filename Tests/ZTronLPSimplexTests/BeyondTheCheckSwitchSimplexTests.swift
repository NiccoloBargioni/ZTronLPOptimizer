// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103), on the LP solve of the simplex. Asked for a status of its own
// (`SolveContext.beyondTheCheck == .statusOfItsOwn`), such an answer is
// `.feasible(stoppedBy: .pointBeyondTheCheck)` and nothing else of it differs. What the default
// answers is in `WithinTheCheckTests`, and stays as it is there.

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct BeyondTheCheckSwitchSimplexTests {
    typealias W = WithinTheCheckTests
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    static func asked(_ name: BeyondTheCheck) -> SolveContext {
        var context = SolveContext()
        context.beyondTheCheck = name
        return context
    }

    /// What two answers differ in beside their status and their time; empty where in nothing.
    static func differences(_ a: SimplexAnalysis, _ b: SimplexAnalysis) -> [String] {
        var found: [String] = []
        if a.primal != b.primal { found.append("point") }
        if a.objectiveValue != b.objectiveValue { found.append("objective") }
        if a.bound != b.bound { found.append("bound") }
        if a.dual != b.dual { found.append("duals") }
        if a.reducedCosts != b.reducedCosts { found.append("reduced costs") }
        if a.warnings != b.warnings { found.append("warnings") }
        if a.violation != b.violation { found.append("violation") }
        if a.defenses != b.defenses { found.append("defenses") }
        if a.basis != b.basis { found.append("basis") }
        if a.method != b.method { found.append("method") }
        if a.iterations != b.iterations || a.phase1Iterations != b.phase1Iterations { found.append("iterations") }
        if a.refactorizations != b.refactorizations { found.append("refactorizations") }
        if a.primalRay != b.primalRay || a.dualRay != b.dualRay { found.append("rays") }
        return found
    }

    /// The seeded family of rows whose terms cancel (`CancellingRows`, 500 LPs, the family of
    /// `theModelsWhoseTermsCancelKeepTheirOptima`). The answer that is asked for a status of its
    /// own is the default's answer in its point, its value, its bound, its duals, its basis, its
    /// warnings and its work, and its status is the status of its own exactly where the default's
    /// is ".optimal" at a point that the checker refuses, by the test's own measure
    /// (`WithinTheCheckTests.miss`). Each answer that is renamed is one that said so by default.
    /// No ".optimal" that is left has a point beyond the limit. (498 and 497 were optimal before a
    /// solve went on from a claim of "infeasible" that nothing proves, `Simplex.pastTheCertificate`:
    /// one failure became the optimum. And 499 and 498, with 117 and 118 renamed, before a solve that ends
    /// without an answer asked for one once more, `Simplex.provedAnswer` and `Simplex.orWithoutPresolve`:
    /// one failure of each method became an optimum.)
    @Test(arguments: [(Simplex.Method.dual, 500, 118), (.primal, 499, 118)])
    func onlyTheWordDiffersAndOnlyBeyondTheCheck(_ set: (method: Simplex.Method, optimal: Int, renamed: Int)) async throws {
        var optimal = 0, renamed = 0
        for k in 0..<500 {
            let lp = CancellingRows.lp(k)
            let usual = try await Simplex(set.method).solve(lp, context: SolveContext())
            let asked = try await Simplex(set.method).solve(lp, context: Self.asked(.statusOfItsOwn))
            let beyond = usual.status == .optimal && W.miss(usual.primal ?? [], lp) > 1
            #expect(asked.status == (beyond ? Self.own : usual.status), "\(k): \(usual.status), asked \(asked.status)")
            #expect(Self.differences(usual, asked).isEmpty, "\(k): \(Self.differences(usual, asked))")
            #expect(!beyond || W.isWarned(usual), "\(k)")
            if usual.status == .optimal { optimal += 1 }
            if beyond { renamed += 1 }
            if asked.status == .optimal {
                #expect(W.miss(asked.primal ?? [], lp) <= 1, "\(k)")
            }
        }
        #expect(optimal == set.optimal && renamed == set.renamed, "\(optimal) optimal by default, \(renamed) renamed")
    }

    /// Asked for the default by its name, a solve answers what it answers when it is asked
    /// nothing: on models whose answer is beyond the limit, on one that is brought within it,
    /// and on one that ends infeasible.
    @Test func theDefaultByNameIsTheDefault() async throws {
        let models = [58, 79, 194, 237, 378].map { CancellingRows.lp($0) } + [W.moved294, W.beyond]
        for (index, lp) in models.enumerated() {
            let usual = try await Simplex().solve(lp, context: SolveContext())
            let named = try await Simplex().solve(lp, context: Self.asked(.optimalWithWarning))
            #expect(usual.status == named.status, "\(index): \(usual.status) \(named.status)")
            #expect(Self.differences(usual, named).isEmpty, "\(index): \(Self.differences(usual, named))")
        }
    }

    /// A caller whose own tolerance is as wide as the limit (`aToleranceAsWideAsTheLimitIsLeftAlone`).
    /// By default the answer is ".optimal" and no warning speaks of the checker: that is what was
    /// asked for, and the answer is not solved again. Asked for a status of its own it has it:
    /// the measure is the checker's, whatever the engine was allowed. It is the same answer, not
    /// solved again, and no warning is added.
    @Test func aToleranceAsWideAsTheLimitIsMeasuredToo() async throws {
        var wide = Tolerances()
        wide.primalFeasibility = 1e-6
        let usual = try await Simplex(tolerances: wide).solve(W.moved294, context: SolveContext())
        let asked = try await Simplex(tolerances: wide).solve(W.moved294, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(Self.differences(usual, asked).isEmpty, "\(Self.differences(usual, asked))")
        #expect(!W.isWarned(asked) && W.miss(asked.primal ?? [], W.moved294) > 1)
    }

    /// An answer that the solve brought within the limit keeps the word: model 294 at five
    /// decades, where the default takes the optimum of the rows moved out by 0.037 of the limit.
    /// Its record has the warning that begins as the others do, and its point is within the limit.
    @Test func anAnswerBroughtWithinTheLimitIsStillOptimal() async throws {
        let asked = try await Simplex().solve(W.moved294, context: Self.asked(.statusOfItsOwn))
        #expect(asked.status == .optimal && W.isWarned(asked), "\(asked.status) \(asked.warnings)")
        #expect(W.miss(asked.primal ?? [], W.moved294) <= 0.04, "\(W.miss(asked.primal ?? [], W.moved294))")
    }

    /// An answer that is not called optimal keeps its word, whatever its point: the model that no
    /// point of the checker's holds ends "infeasible" either way. Such an answer of the simplex
    /// carries the point that the run stopped at (measured at the first run of this test, which
    /// had expected none), 3.4 times the limit out or more as every point of this model is; it is
    /// no optimum, and it is not renamed.
    @Test func anInfeasibleAnswerKeepsItsWord() async throws {
        let usual = try await Simplex().solve(W.beyond, context: SolveContext())
        let asked = try await Simplex().solve(W.beyond, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .infeasible && asked.status == .infeasible, "\(usual.status), asked \(asked.status)")
        #expect(asked.objectiveValue == nil && Self.differences(usual, asked).isEmpty, "\(Self.differences(usual, asked))")
        let point = try #require(asked.primal)
        #expect(W.miss(point, W.beyond) > 3.4, "\(W.miss(point, W.beyond))")
    }

    /// Healthy input, the 200 planted LPs of `anOptimumThatTheCheckerAcceptsIsNotSolvedAgain`:
    /// every answer is ".optimal" when it is asked for a status of its own, at the planted value.
    @Test func aHealthyOptimumKeepsItsWord() async throws {
        for seed in 0..<200 {
            let planted = ReviewDEF01Group.healthy(25 * (seed / 10) + seed % 10)
            let asked = try await Simplex().solve(planted.lp, context: Self.asked(.statusOfItsOwn))
            #expect(asked.status == .optimal, "\(seed): \(asked.status)")
            let apart = abs((asked.objectiveValue ?? .nan) - planted.objective) / max(1, abs(planted.objective))
            #expect(apart <= 1e-9, "\(seed): \(apart)")
        }
    }

    /// The listener hears the status that is returned: `.finished` comes once, last, with the
    /// status of its own (rule L10), on model 79 of the family, whose optimum stays beyond the
    /// limit.
    @Test func theFinishedEventCarriesTheReturnedStatus() async throws {
        let lp = CancellingRows.lp(79)
        var context = Self.asked(.statusOfItsOwn)
        let stream = context.makeEventStream()
        let answer = try await Simplex().solve(lp, context: context)
        var finished: [SolveStatus] = []
        var last: SolverEvent? = nil
        for await event in stream {
            if case .finished(let status, _) = event { finished.append(status) }
            last = event
        }
        #expect(answer.status == Self.own && finished == [Self.own], "\(answer.status) \(finished)")
        #expect(last?.isFinished == true)
    }

    /// The measure is `missByTheCheck`, more than 1, on a problem as it is given. One that arrives
    /// with scale factors is not measured, as in `withinTheCheck`: its numbers are not those of
    /// the point.
    @Test func theMeasureIsTheOneOfTheCheckAndAScaledProblemIsNotMeasured() {
        let lp = W.model([[1, 1]], rl: [-W.inf], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1])
        let beyond = [0.5, 0.50001], within = [0.5, 0.5000005]
        #expect(Simplex.missByTheCheck(beyond, on: lp) > 1 && Simplex.isBeyondTheCheck(beyond, on: lp))
        #expect(Simplex.missByTheCheck(within, on: lp) <= 1 && !Simplex.isBeyondTheCheck(within, on: lp))
        #expect(Simplex.isBeyondTheCheck([0.5], on: lp) && Simplex.isBeyondTheCheck([0.5, .nan], on: lp))
        let scaled = CompiledLP(
            a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: [],
            scaling: Scaling(rows: [1], columns: [1, 1]))
        #expect(Simplex.missByTheCheck(beyond, on: scaled) > 1 && !Simplex.isBeyondTheCheck(beyond, on: scaled))
    }

    /// A record is renamed by its status, the name asked for and the measure, and by nothing
    /// else; what is renamed keeps everything but its status.
    @Test func aRecordIsRenamedByTheMeasureAlone() {
        let lp = W.model([[1, 1]], rl: [-W.inf], ru: [1], c: [-1, -1], xl: [0, 0], xu: [1, 1])
        func record(_ status: SolveStatus, _ point: [Double]?) -> SimplexAnalysis {
            SimplexAnalysis(
                base: SolveRecord(status: status, objectiveValue: -1, bound: -1, primal: point, warnings: ["said"]),
                method: .dual, basis: Basis.allLogical(for: lp), iterations: 3, phase1Iterations: 1,
                refactorizations: 1, degeneracy: 0, primalRay: nil, dualRay: nil)
        }
        let beyond = [0.5, 0.50001], within = [0.5, 0.5]
        let limited = SolveStatus.feasible(stoppedBy: .iterationLimit)
        #expect(record(.optimal, beyond).named(.statusOfItsOwn, on: lp).status == Self.own)
        #expect(record(.optimal, beyond).named(.optimalWithWarning, on: lp).status == .optimal)
        #expect(record(.optimal, within).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(.optimal, nil).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(limited, beyond).named(.statusOfItsOwn, on: lp).status == limited)
        #expect(record(.infeasible, nil).named(.statusOfItsOwn, on: lp).status == .infeasible)
        let renamed = record(.optimal, beyond).named(.statusOfItsOwn, on: lp)
        #expect(Self.differences(record(.optimal, beyond), renamed).isEmpty)
        #expect(renamed.base.status == Self.own && renamed.warnings == ["said"] && renamed.primal == beyond)
    }
}
