// Repair of the finding `aMappedCertificateThatPassesIsNotSolvedAgain` (group PRE-18, 2026-12-26): a claim of
// the presolved problem, "infeasible" or "unbounded", whose mapped ray proves it on the problem as given beyond
// the tolerances is the answer, and nothing is solved again (`Simplex.mappedCertificate`). Kept here: the
// finding's random models and the plants of the group, the claims that still get the second solve, and what
// stands where that solve is stopped. Some tests of the group expect the second solve on models that are proved
// now; the test here that takes the place of one names it.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

private let marker = "presolve used rules whose rays are not mapped back"

private func isSolvedAgain(_ analysis: SimplexAnalysis) -> Bool {
    analysis.warnings.contains { $0.contains(marker) }
}

/// The plant u − v ≤ 5, v − w ≤ 5, w − u ≤ 5 with the costs −20 on u and 20 − `fall` on w: along (1, 1, 1) the
/// objective falls by `fall` beside costs of 20.
private func thinPlant(_ seed: UInt64, fall: Double) -> CompiledLP {
    let plant = InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed)
    var c = plant.lp.c
    c[plant.columns[0]] = -20
    c[plant.columns[2]] = 20 - fall
    return plant.lp.withObjective(c)
}

/// What a listener hears, in order. It is called synchronously, so it yields into an unbounded stream.
private final class Heard: Sendable {
    private let stream: AsyncStream<SolverEvent>
    private let continuation: AsyncStream<SolverEvent>.Continuation

    init() {
        (stream, continuation) = AsyncStream<SolverEvent>.makeStream(bufferingPolicy: .unbounded)
    }

    var callback: @Sendable (SolverEvent) -> Void {
        let continuation = self.continuation
        return { event in continuation.yield(event) }
    }

    func finish() async -> [SolverEvent] {
        continuation.finish()
        var all: [SolverEvent] = []
        for await event in stream { all.append(event) }
        return all
    }
}

/// The presolved run of `lp` and its claim mapped back, as `solveReduced` makes them for a model whose first run
/// ends with a claim.
private func claim(
    of lp: CompiledLP, _ simplex: Simplex
) async throws -> (analysis: SimplexAnalysis, run: SimplexOutcome, presolve: Presolve) {
    let pre = Presolve.run(lp)
    var engine = simplex.engine(
        on: Scaler.scale(pre.reduced, mode: simplex.scaling), given: pre.reduced, context: SolveContext(), sink: nil)
    var gate = WorkGate(deadline: Deadline.after(seconds: nil))
    let run = try await engine.run(
        method: simplex.method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    let analysis = Simplex.postsolved(
        run, presolve: pre, original: lp, seconds: 0, warnings: [], relativeRule: simplex.tolerances)
    return (analysis, run, pre)
}

/// A solve whose task is cancelled as the warning of the second solve is heard: on the solve's own task, so the
/// scaling that follows sees the stop.
private func solveStoppedAtTheSecondSolve(_ lp: CompiledLP, _ strategy: Simplex) async throws -> SimplexAnalysis {
    var context = SolveContext()
    context.progress = { event in
        if case .warning(let text) = event, text.contains(marker) { withUnsafeCurrentTask { $0?.cancel() } }
    }
    let run = context
    return try await Task { try await strategy.solve(lp, context: run) }.value
}

private func with(
    _ claim: SimplexAnalysis, base: SolveRecord? = nil, primalRay: [Double]?, dualRay: [Double]?
) -> SimplexAnalysis {
    SimplexAnalysis(
        base: base ?? claim.base, method: claim.method, basis: claim.basis, iterations: claim.iterations,
        phase1Iterations: claim.phase1Iterations, refactorizations: claim.refactorizations,
        degeneracy: claim.degeneracy, primalRay: primalRay, dualRay: dualRay)
}

/// Claims that are proved: one solve, with the answer and the certificate that two gave.
@Suite struct MappedCertificateProvedTests {
    /// The finding's 600 random models, both methods, one by one: the status of the solve without presolve and
    /// its objective, and a certificate that passes. The counts are those of the review. 162 of these 1,200
    /// solves were made twice before the repair (16 infeasible, 146 unbounded), none is now. In place of
    /// `ReviewPRE18SimplexConfirmationTests.theDefaultSolveAgreesWithTheSolveWithoutPresolve`, which counts 162.
    @Test func theFindingsRandomModelsKeepTheirAnswersWithoutASecondSolve() async throws {
        var counts: [String: Int] = [:]
        var twice = 0
        for seed in UInt64(0)..<600 {
            let lp = ReviewPRE18SimplexConfirmationTests.randomModel(seed)
            let reachesTheEngine = Presolve.run(lp).outcome == .reduced
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                let plain = try await Simplex(method, presolve: false).solve(lp)
                counts["\(answer.status)", default: 0] += 1
                if isSolvedAgain(answer) { twice += 1 }
                #expect(answer.status == plain.status, "seed \(seed), \(method): \(answer.status), \(plain.status)")
                switch answer.status {
                case .optimal:
                    let (a, b) = (try #require(answer.objectiveValue), try #require(plain.objectiveValue))
                    #expect(abs(a - b) <= 1e-6 * (1 + abs(b)), "seed \(seed), \(method): \(a), \(b)")
                case .infeasible where reachesTheEngine:
                    #expect(answer.dualRay.map { lp.farkasCheck($0).certifies } == true, "seed \(seed), \(method)")
                case .unbounded:
                    #expect(answer.primalRay.map { lp.rayCheck($0) == nil } == true, "seed \(seed), \(method)")
                default: break
                }
            }
        }
        #expect(counts == ["infeasible": 696, "unbounded": 356, "optimal": 148], "\(counts)")
        #expect(twice == 0)
    }

    /// 500 seeds of the infeasible plant: certified by the mapped ray, by the engine's check and by the tests' own
    /// (`farkasGap`), in one solve. In place of
    /// `PresolveCertificateTests.anInfeasibleReducedProblemIsCertifiedOnTheOriginal`, which expects the warning of
    /// the second solve and the very ray of the solve without presolve.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anInfeasiblePlantIsCertifiedByItsMappedRay(_ method: Simplex.Method) async throws {
        for seed in UInt64(0)..<500 {
            let lp = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(seed), seed: seed).lp
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .infeasible && !isSolvedAgain(answer), "seed \(seed): \(answer.status)")
            let ray = try #require(answer.dualRay, "seed \(seed)")
            #expect(ray.count == lp.m && lp.farkasCheck(ray).certifies && farkasGap(lp, ray) > 1e-9, "seed \(seed)")
        }
    }

    /// 500 seeds of the unbounded plant, as above. In place of
    /// `PresolveCertificateTests.anUnboundedReducedProblemIsCertifiedOnTheOriginal`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anUnboundedPlantIsCertifiedByItsMappedRay(_ method: Simplex.Method) async throws {
        for seed in UInt64(0)..<500 {
            let lp = InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed).lp
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .unbounded && !isSolvedAgain(answer), "seed \(seed): \(answer.status)")
            let ray = try #require(answer.primalRay, "seed \(seed)")
            #expect(ray.count == lp.n && lp.rayCheck(ray) == nil && isImprovingRay(lp, ray), "seed \(seed)")
        }
    }

    /// One `.finished`, no word of a second solve on the listener or in the record, the counts of the one run, and
    /// a basis of the caller is still a start. In place of
    /// `ReviewPRE18SimplexConfirmationTests.theSecondSolveAndItsCaller(_:)`, which expects the warning; what it
    /// says of a second solve is in `aThinFallStillGetsTheSecondSolve(_:)`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aProvedClaimIsOneSolveForItsCaller(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(0), seed: 0).lp
        let heard = Heard()
        var context = SolveContext()
        context.progress = heard.callback
        let answer = try await Simplex(method).solve(lp, context: context)
        let events = await heard.finish()
        #expect(events.filter(\.isFinished).count == 1)
        #expect(!isSolvedAgain(answer) && !events.contains { if case .warning = $0 { true } else { false } })
        let reduced = try await Simplex(method, presolve: false).solve(Presolve.run(lp).reduced)
        #expect(answer.iterations == reduced.iterations)

        var warm = SolveContext()
        warm.warmStart = .basis(try await Simplex(method, presolve: false).solve(lp).basis)
        let started = try await Simplex(method).solve(lp, context: warm)
        #expect(started.status == .infeasible && !isSolvedAgain(started))
        #expect(started.dualRay.map { lp.farkasCheck($0).certifies } == true)
    }

    /// The loss the finding names: a limit of 0.3 s and a listener that takes 0.6 s over the warning of the second
    /// solve answered `noSolution(stoppedBy: .timeLimit)` where the first run held a checked answer. In place of
    /// `ReviewPRE18SimplexGapTests.theCertificateSolveKeepsTheDeadline(_:)`, which expects that; that a second
    /// solve keeps the deadline is in `aClaimThatPassesStandsWhereTheDeadlineStopsTheSecondSolve(_:)`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aProvedClaimIsNotLostToATimeLimit(_ method: Simplex.Method) async throws {
        let base = InstanceGenerator.certificateBase(0)
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { event in
            if case .warning(let text) = event, text.contains(marker) {
                let end = ContinuousClock.now + .milliseconds(600)
                while ContinuousClock.now < end {}
            }
        }
        let infeasible = InstanceGenerator.plantedInfeasible(base, seed: 0).lp
        let first = try await Simplex(method).solve(infeasible, context: context)
        #expect(first.status == .infeasible, "\(first.status) after \(first.seconds) s")
        #expect(first.dualRay.map { infeasible.farkasCheck($0).certifies } == true)
        let unbounded = InstanceGenerator.plantedUnbounded(base, seed: 0).lp
        let second = try await Simplex(method).solve(unbounded, context: context)
        #expect(second.status == .unbounded, "\(second.status) after \(second.seconds) s")
        #expect(second.primalRay.map { unbounded.rayCheck($0) == nil } == true)
    }

    /// Presolve records a column that improves forever, and its answer comes with that column's ray, computed from
    /// decimals: no ray without a tolerance is found beside it. The run ended with a ray of its own that is one, and
    /// the claim is answered with that. 88 of the 758 such claims of 3,000 models with decimals were solved again by
    /// the dual method while the recorded column's ray alone was asked, 6 are now (measured on 2026-12-26).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theRunsOwnRayProvesWhatTheRecordedColumnsDoesNot(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-2.5, 0.3, -2.7, 0], rows: [[4.66, 3.34, 0, -3.8], [-7.71, 9.4, 6.4, 0]], rl: [-36.56, -inf],
            ru: [-36.56, 17.43], xl: [0, -inf, 0, 0], xu: [inf, 1.4, inf, inf])
        let (mapped, run, pre) = try await claim(of: lp, Simplex(method))
        #expect(pre.unboundedColumn != nil)
        let recorded = try #require(mapped.primalRay)
        let own = pre.expandPrimalRay(try #require(run.primalRay))
        #expect(recorded != own)
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded && !isSolvedAgain(answer), "\(answer.warnings)")
        #expect(answer.primalRay == own && lp.rayCheck(own) == nil && isImprovingRay(lp, own))
    }

    /// An event of the engines is in the record once, whether there is one solve or two. In place of
    /// `ReviewDEF00GroupConfirmationTests.theSolveWithoutPresolveReportsAnEventOnce`, whose model has a row twice
    /// and is proved now: here with that model, and with one that is still solved again.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anEventIsReportedOnceWithAndWithoutASecondSolve(_ method: Simplex.Method) async throws {
        let planted = DefenseEvent(kind: .finalCheckFailed, detail: "planted by the fault hook")
        var strategy = Simplex(method)
        strategy.faults.plantedDefense = true
        let proved = denseLP(c: [0, 0], rows: [[1, 1], [2, 2], [1, 2]], rl: [3, 6, -inf], ru: [inf, inf, 1])
        let within = thinPlant(0, fall: 0x1p-16)
        for (lp, again, status) in [(proved, false, SolveStatus.infeasible), (within, true, .unbounded)] {
            let answer = try await strategy.solve(lp)
            #expect(answer.status == status && isSolvedAgain(answer) == again, "\(answer.status), \(answer.warnings)")
            #expect(answer.defenses == [planted], "\(answer.defenses)")
            #expect(answer.warnings.filter { $0.hasPrefix("defense: ") }.count == 1, "\(answer.warnings)")
        }
    }
}

/// Claims that hold within a tolerance only, or not at all: the second solve is asked, and has the last word where
/// it has one.
@Suite struct MappedCertificateSecondSolveTests {
    struct Within: Sendable, CustomTestStringConvertible {
        var name: String
        var lp: CompiledLP
        var objective: Double
        var testDescription: String { name }
    }

    /// Two models of `ReviewPRE14GroupMergedScaleFindingTests` (seeds 699 and 738 of its family), an end and an
    /// equation moved between two duplicate rows of different scales; and one whose optimum the checker of §13.4
    /// refuses, returned with the warning that says so (the owner's decision of 2026-12-24).
    static let withinATolerance = [
        Within(
            name: "an end moved into a row a million times larger",
            lp: denseLP(
                c: [-1, 0.5, 0.5],
                rows: [
                    [1_000_000, 100, 3000], [1, 0.0001, 0.003], [300.000000015, 0.03, 0.8999999999999999], [1, -1, 0],
                ],
                rl: [500, 0.0010000003, -inf, -inf], ru: [inf, inf, 0.3, 3], xl: [0, -inf, 0], xu: [inf, inf, 10]),
            objective: -1.5006499350064668),
        Within(
            name: "an equation moved from a row of 300 into a row of 1000",
            lp: denseLP(
                c: [0.5, -1],
                rows: [[1000, 1000], [1, 1.00000000005], [1_000_000, 1_000_000], [300, 300], [1, -1]],
                rl: [0.9999997, 0.000999999, -inf, 0.299999955, -inf],
                ru: [1.2499997, 0.000999999, 1000.0000899999999, 0.299999955, 3], xl: [0, 0], xu: [10, inf]),
            objective: -0.00099999985),
        Within(
            name: "terms of 1e5 beside sides of 1",
            lp: denseLP(
                c: [4.4, -3.8, 0, 0],
                rows: [
                    [-0.81, 2.64, 100_000, -100_000], [1.09, -1.92, 100_000, -100_000],
                    [4.890000000000001, -11.04, 100_000, -100_000],
                    [-8.100000000000001, 26.400000000000002, 1_000_000, -1_000_000],
                ],
                rl: [-inf, 0.3941000000000001, -inf, -inf],
                ru: [0.07109999999999994, inf, 1.040073356022377, 0.7109999999999994],
                xl: [-24.119479801407557, -42.546995991846934, 1, 1], xu: [inf, inf, 1, 1]),
            objective: 2.776043379071253),
    ]

    /// The presolved problem ends "infeasible", its mapped ray passes `farkasCheck` on the problem as given, and
    /// the solve without presolve has an optimum: the certificate holds by less than such an answer may miss a side
    /// by. Taking every ray that passes for a proof would answer "infeasible" here. The second solve is asked, and
    /// its optimum is the answer.
    @Test(arguments: withinATolerance, [Simplex.Method.dual, .primal])
    func aCertificateWithinTheTolerancesTakesNoOptimum(_ model: Within, _ method: Simplex.Method) async throws {
        let pre = Presolve.run(model.lp)
        let reduced = try await Simplex(method, presolve: false).solve(pre.reduced)
        #expect(reduced.status == .infeasible)
        let mapped = pre.expandDual(try #require(reduced.dualRay), objective: false)
        #expect(model.lp.farkasCheck(mapped).certifies)
        let answer = try await Simplex(method).solve(model.lp)
        #expect(answer.status == .optimal && isSolvedAgain(answer), "\(answer.status), \(answer.warnings)")
        let objective = try #require(answer.objectiveValue)
        #expect(abs(objective - model.objective) <= 1e-9, "\(objective)")
    }

    /// A fall of 2⁻¹⁶ beside costs of 20 is within what an optimal answer can overlook in a reduced cost: solved
    /// again, and the answer, its ray and its counts are the second solve's, told once. From 2⁻¹² on it is proved.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aThinFallStillGetsTheSecondSolve(_ method: Simplex.Method) async throws {
        for power in [6, 12, 16, 20] {
            let lp = thinPlant(0, fall: pow(2, -Double(power)))
            let heard = Heard()
            var context = SolveContext()
            context.progress = heard.callback
            let answer = try await Simplex(method).solve(lp, context: context)
            let events = await heard.finish()
            #expect(answer.status == .unbounded, "2^-\(power): \(answer.status)")
            #expect(isSolvedAgain(answer) == (power > 12), "2^-\(power): \(answer.warnings)")
            // 2⁻²⁰ is below the tolerance of `rayCheck` beside these costs. There the claim fails, and the
            // second solve answers by a ray that needs none.
            let tolerance = power < 20 ? Tolerances.default.dualFeasibility : 0
            #expect(answer.primalRay.map { lp.rayCheck($0, tolerance: tolerance) == nil } == true, "2^-\(power)")
            #expect(events.filter(\.isFinished).count == 1)
            guard power > 12 else { continue }
            let text = Simplex.certificateSolveWarning(reducedEnded: "unbounded")
            #expect(answer.warnings.filter { $0 == text }.count == 1 && events.filter { $0 == .warning(text) }.count == 1)
            let plain = try await Simplex(method, presolve: false).solve(lp)
            #expect(answer.primalRay == plain.primalRay && answer.iterations == plain.iterations, "2^-\(power)")
        }
    }

    /// The claim passes the engine's checks and the second solve is stopped with nothing: the claim is the answer,
    /// with its certificate, the counts of both runs, and a warning that says so. By iterations, so without a clock:
    /// the presolved run of seed 2 needs 10 (dual) and 9 (primal), the one without presolve 21 and 22.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aClaimThatPassesStandsWhereTheSecondSolveIsStopped(_ method: Simplex.Method) async throws {
        let lp = thinPlant(2, fall: 0x1p-16)
        let reduced = try await Simplex(method, presolve: false).solve(Presolve.run(lp).reduced)
        let limit = reduced.iterations + 1
        let without = try await Simplex(method, maxIterations: limit, presolve: false).solve(lp)
        #expect(without.status == .noSolution(stoppedBy: .iterationLimit), "\(without.status)")

        let heard = Heard()
        var context = SolveContext()
        context.progress = heard.callback
        let answer = try await Simplex(method, maxIterations: limit).solve(lp, context: context)
        let events = await heard.finish()
        #expect(answer.status == .unbounded, "\(answer.status), \(answer.warnings)")
        #expect(answer.primalRay.map { lp.rayCheck($0) == nil } == true)
        #expect(answer.iterations == reduced.iterations + without.iterations)
        let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: without.status)
        for text in [Simplex.certificateSolveWarning(reducedEnded: "unbounded"), note] {
            #expect(answer.warnings.filter { $0 == text }.count == 1, "\(answer.warnings)")
            #expect(events.filter { $0 == .warning(text) }.count == 1)
        }
        #expect(events.filter(\.isFinished).count == 1)
    }

    /// The same under a time limit, with a listener that is over it when the second solve starts: that solve keeps
    /// the deadline of the first, and `noSolution(stoppedBy: .timeLimit)` does not take the checked claim away.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aClaimThatPassesStandsWhereTheDeadlineStopsTheSecondSolve(_ method: Simplex.Method) async throws {
        let lp = thinPlant(0, fall: 0x1p-16)
        var context = SolveContext()
        context.timeLimit = 1
        context.progress = { event in
            if case .warning(let text) = event, text.contains(marker) {
                let end = ContinuousClock.now + .milliseconds(1100)
                while ContinuousClock.now < end {}
            }
        }
        let answer = try await Simplex(method).solve(lp, context: context)
        #expect(answer.status == .unbounded, "\(answer.status) after \(answer.seconds) s")
        #expect(answer.primalRay.map { lp.rayCheck($0) == nil } == true)
        let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: .noSolution(stoppedBy: .timeLimit))
        #expect(answer.warnings.contains(note), "\(answer.warnings)")
    }

    /// The same for an "infeasible". A solve of these models that is not stopped ends with an optimum within the
    /// tolerances (`aCertificateWithinTheTolerancesTakesNoOptimum(_:_:)`): where it is stopped before it has a
    /// point, the certificate that passes is what is known, and the warning says that it is not shown to hold
    /// beyond the tolerances. Before the repair the answer was `noSolution(stoppedBy:)`.
    @Test(arguments: withinATolerance, [Simplex.Method.dual, .primal])
    func anInfeasibleThatPassesStandsWhereTheSecondSolveIsStopped(
        _ model: Within, _ method: Simplex.Method
    ) async throws {
        let answer = try await solveStoppedAtTheSecondSolve(model.lp, Simplex(method))
        #expect(answer.status == .infeasible && isSolvedAgain(answer), "\(answer.status)")
        #expect(answer.dualRay.map { model.lp.farkasCheck($0).certifies } == true)
        let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: .noSolution(stoppedBy: .cancelled))
        #expect(answer.warnings.filter { $0 == note }.count == 1, "\(answer.warnings)")
    }

    /// A second solve that is stopped in its set-up has no events: those of the first run are in the answer that
    /// stands. In place of `ReviewDEF00GroupFindingTests.aStopInTheSecondSolvesSetUpKeepsTheEventsOfTheFirst`, whose
    /// model is proved now; the same stop beside a claim that fails is in `MappedCertificateOpenFindingTests`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aClaimThatStandsKeepsTheEventsOfItsRun(_ method: Simplex.Method) async throws {
        var strategy = Simplex(method)
        strategy.faults.plantedDefense = true
        let answer = try await solveStoppedAtTheSecondSolve(thinPlant(0, fall: 0x1p-16), strategy)
        #expect(answer.status == .unbounded, "\(answer.status)")
        #expect(answer.warnings.contains(Simplex.mappedClaimStandsWarning(secondSolveEnded: .noSolution(stoppedBy: .cancelled))))
        #expect(answer.defenses == [DefenseEvent(kind: .finalCheckFailed, detail: "planted by the fault hook")])
    }

    /// A second solve that is stopped with a feasible point in hand has something against an "infeasible" that holds
    /// within a tolerance only: its answer stays the answer.
    @Test func aStoppedSecondSolveWithAPointKeepsItsAnswer() async throws {
        let model = Self.withinATolerance[2]
        let answer = try await Simplex(.primal, maxIterations: 3).solve(model.lp)
        #expect(answer.status == .feasible(stoppedBy: .iterationLimit) && isSolvedAgain(answer), "\(answer.status)")
    }

    /// The check itself, on claims that are spoiled one way each: without a ray, with the ray turned round, with no
    /// ray at all in its numbers, from a point that misses a bound. Each fails, so the second solve is asked and
    /// answers. A caller whose tolerance is as wide as the checker's gets no proof either, but a claim that passes.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSpoiledClaimFails(_ method: Simplex.Method) async throws {
        let base = InstanceGenerator.certificateBase(0)
        let simplex = Simplex(method)
        var tolerances = Tolerances()
        tolerances.primalFeasibility = 1e-6
        let wide = Simplex(method, tolerances: tolerances)

        let infeasible = InstanceGenerator.plantedInfeasible(base, seed: 0).lp
        let (farkas, farkasRun, farkasPre) = try await claim(of: infeasible, simplex)
        func worth(_ claim: SimplexAnalysis, _ simplex: Simplex) -> Simplex.MappedCertificate {
            var claim = claim
            return simplex.mappedCertificate(of: &claim, by: farkasRun, presolve: farkasPre, on: infeasible)
        }
        let dual = try #require(farkas.dualRay)
        #expect(worth(farkas, simplex) == .proves)
        #expect(worth(farkas, wide) == .passes)
        for ray in [nil, dual.map { -$0 }, dual.map { _ in 0 }] {
            #expect(worth(with(farkas, primalRay: nil, dualRay: ray), simplex) == .fails)
        }

        let unbounded = InstanceGenerator.plantedUnbounded(base, seed: 0).lp
        let (falling, fallingRun, fallingPre) = try await claim(of: unbounded, simplex)
        func value(_ claim: SimplexAnalysis, _ simplex: Simplex) -> Simplex.MappedCertificate {
            var claim = claim
            return simplex.mappedCertificate(of: &claim, by: fallingRun, presolve: fallingPre, on: unbounded)
        }
        let primal = try #require(falling.primalRay)
        #expect(value(falling, simplex) == .proves)
        #expect(value(falling, wide) == .passes)
        for ray in [nil, primal.map { -$0 }, primal.map { _ in 0 }] {
            #expect(value(with(falling, primalRay: ray, dualRay: nil), simplex) == .fails)
        }
        var outside = falling.base
        let bounded = try #require(unbounded.xl.firstIndex { $0.isFinite })
        outside.primal?[bounded] = unbounded.xl[bounded] - 1
        #expect(value(with(falling, base: outside, primalRay: primal, dualRay: nil), simplex) == .fails)
    }
}

/// Open findings of other rows, red on purpose and not repaired here. Their own tests use models that are proved
/// now, so those no longer reach the second solve the findings are about: here they are on one that is still made.
@Suite struct MappedCertificateOpenFindingTests {
    /// Finding 3 of the review of PRE-18 (low): the warning about a warm start that does not fit is in the record
    /// twice after a second solve. `ReviewPRE18WarmStartWarningFindingTests.aWarmStartThatDoesNotFitIsWarnedOnce`
    /// is green since 2026-12-26 because its model is solved once, and not because this was repaired.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aWarmStartThatDoesNotFitIsWarnedOnceInASecondSolve(_ method: Simplex.Method) async throws {
        var context = SolveContext()
        context.warmStart = .basis(Basis(status: [.basic], basic: [0]))
        let answer = try await Simplex(method).solve(thinPlant(0, fall: 0x1p-16), context: context)
        #expect(isSolvedAgain(answer))
        let text = "the warm-start basis does not fit the problem and was ignored"
        #expect(answer.warnings.filter { $0 == text }.count == 1, "\(answer.warnings)")
    }

    /// `ReviewDEF00GroupFindingTests.aStopInTheSecondSolvesSetUpKeepsTheEventsOfTheFirst`, beside a claim that fails
    /// its check (a fall of 2⁻²⁰, below the tolerance): the stopped second solve is the answer, without the events.
    @Test func aStopInTheSetUpOfASecondSolveKeepsTheEventsOfTheFirst() async throws {
        var strategy = Simplex()
        strategy.faults.plantedDefense = true
        let answer = try await solveStoppedAtTheSecondSolve(thinPlant(0, fall: 0x1p-20), strategy)
        #expect(answer.status == .noSolution(stoppedBy: .cancelled), "\(answer.status)")
        #expect(answer.defenses == [DefenseEvent(kind: .finalCheckFailed, detail: "planted by the fault hook")])
    }
}
