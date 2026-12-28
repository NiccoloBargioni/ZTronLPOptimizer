// The answer of a solve whose run without scaling ended without one (specification v0.2 §4.2), and of one whose
// presolved problem gave none (§13.17 item 117, part (e)).

import ZTronLPCore
import ZTronLPNumerics

extension Simplex {
    /// A run that a solve makes where the run without scaling of §4.2 left no answer: on the same problem, the one
    /// before scaling, scaled by `scaling`, by `method`. One with a `tolerance` goes on from the basis of the
    /// scaled run's answer, at that feasibility tolerance; one without starts anew, at the solve's own.
    struct FurtherRun: Sendable, Equatable {
        var method: Method
        var scaling: ScalingMode
        var tolerance: Double? = nil
    }

    /// The further runs of a solve by this strategy, in the order they are made.
    ///
    /// The scaled run's answer is optimal within the tolerance on the scaled problem, and behind a factor of the
    /// scaling the same miss is a larger one on the problem as given. What the answer needs is a few pivots at a
    /// smaller tolerance. The run without scaling looks for them where the numbers are of every size, with one
    /// absolute tolerance for all of them, and over 8 decades it can leave the optimum that it starts at and go
    /// in a circle. The first further runs look for them on the scaled problem, by the solve's method, at
    /// `furtherRunTolerances`. Where none of these ends in an answer that is proved, the other method starts
    /// anew, first under the solve's scaling and then under the other one: two runs that have as little as can be
    /// in common with those that lost the answer.
    var furtherRuns: [FurtherRun] {
        let other: Method = method == .dual ? .primal : .dual
        let otherScaling: ScalingMode = scaling == .equilibration ? .geometricEquilibration : .equilibration
        return SimplexConstants.furtherRunTolerances.map { FurtherRun(method: method, scaling: scaling, tolerance: $0) }
            + [FurtherRun(method: other, scaling: scaling), FurtherRun(method: other, scaling: otherScaling)]
    }

    /// Whether a run without scaling that ended as `status` left no answer, and not because the caller had it
    /// stop: in a numerical failure, or at the iteration limit that a solve has where the caller names none
    /// (`iterationCap(rows:columns:)`). A claim is an answer, a stop signal is the caller's, and so is a limit of
    /// `maxIterations`.
    func leavesNoAnswer(_ status: SimplexOutcome.Status) -> Bool {
        switch status {
        case .numericalFailure: return true
        case .iterationLimit: return maxIterations == nil
        case .infeasible, .unbounded, .cutoff, .stopped: return false
        case .optimal: return true
        }
    }

    /// The same of a solve that ended as `status`.
    func leavesNoAnswer(_ status: SolveStatus) -> Bool {
        switch status {
        case .numericalFailure: return true
        case .noSolution(stoppedBy: .iterationLimit), .feasible(stoppedBy: .iterationLimit): return maxIterations == nil
        default: return false
        }
    }

    /// Whether `run` ended at an optimum of `lp`, the problem before scaling, that its own duals prove
    /// (`holdsByTheCheck`). Whatever the point and the duals, a run that ended as anything else is no optimum.
    static func isProved(_ run: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances) -> Bool {
        guard case .optimal = run.status else { return false }
        return holdsByTheCheck(x: run.x, y: run.y, on: lp, tolerances: tolerances)
    }

    /// The second run of a solve (`secondRun`), and where it leaves no answer the first of the further runs that
    /// ends in one that is proved (`provedAnswer`). `first` is the answer of the scaled run, which does not hold
    /// on `lp`, the problem before scaling.
    ///
    /// `isPresolved` says that a presolve changed `lp`. A claim "unbounded" of such a problem that no ray proves
    /// has a step of its own, which asks the problem as given (`unverifiedReducedRay`), and is left to it.
    func secondRunOrProvedAnswer(
        first: SimplexOutcome, on lp: CompiledLP, isPresolved: Bool, context: SolveContext, sink: EventSink?,
        gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        let ended = try await secondRun(
            first: first, on: lp, context: context, sink: sink, gate: &gate, faults: SimplexFaultInjection())
        if isPresolved, ended.status == .numericalFailure(Self.unverifiedRay) { return ended }
        return try await provedAnswer(
            inPlaceOf: ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
    }

    /// `ended`, what the second run of a solve came to, unless it is no answer (`leavesNoAnswer`): then the
    /// optimum of the first of the `furtherRuns` that ends in one that its own duals prove. `first` is the answer
    /// of the scaled run, and `lp` the problem before scaling, on which it does not hold.
    ///
    /// An optimum is taken by the rule that reads neither a basis nor the measure (`isProved`): the checker of
    /// §13.4 accepts its point, and its duals put a floor under the objective of every point that is within the
    /// checker's tolerance of its own (`a_floor_close_to_the_objective_proves_it` in
    /// `verification/lean/CarriedMiss.lean`). So what a run that lost its way ends at is not returned, whichever
    /// run it is, and nothing is taken on the word of a tolerance. A claim of a further run is not taken: the
    /// scaled run ended at an optimum, and beside it an "infeasible" or an "unbounded" of a run that is made
    /// because another one failed is no better than the failure.
    ///
    /// Where none of them is proved the solve ends as the second run did, with a warning. An `ended` that is an
    /// answer comes back untouched, so no solve that the second run answers changes. The runs are under `gate`,
    /// the gate of the solve, and what stops one of them stops the rest. Each takes at most `furtherRunFactor`
    /// times the iterations of `first`, or `checkedRunIterations` if that is more. The outcome counts the work
    /// of every run and has the warnings of every engine. A problem that arrived with scale factors is left
    /// alone, as in `resolved(first:second:on:tolerances:)`: its numbers are not those of the point.
    ///
    /// Measured on 2026-12-28 on 11,820 healthy programs over 4 to 8 decades, by both methods, with presolve and
    /// without: at the 419 places where the run without scaling left no optimum within 8,000 iterations, a proved
    /// one comes from these runs 361 times, 121 of 128 on presolved problems, each within 1e-6 of the planted
    /// objective, for 37 iterations a place in the mean. Taken on the word of the tolerances, the first run that
    /// ends optimal is off by up to 3e-6 on others of these programs. Of 23,280 whole solves of 5,820 of them 257
    /// ended without an answer: 156 have one from these runs, none more than 6.2e-10 off.
    func provedAnswer(
        inPlaceOf ended: SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, context: SolveContext,
        sink: EventSink?, gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        guard lp.scaling == nil, leavesNoAnswer(ended.status) else { return ended }
        let limit = Swift.min(
            iterationCap(rows: lp.m, columns: lp.n),
            Swift.max(SimplexConstants.checkedRunIterations, SimplexConstants.furtherRunFactor * first.iterations))
        var ended = ended
        for further in furtherRuns {
            var level = tolerances
            if let tight = further.tolerance {
                level = .refined(from: tolerances, primal: tight, dual: tight, pivot: tolerances.pivot)
            }
            let strategy = Simplex(
                further.method, pricing: pricing, factorization: factorization, perturbation: perturbation,
                maxIterations: limit, presolve: false, scaling: further.scaling, tolerances: level,
                conclusion: conclusion, rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
            let watch = gate
            guard let scaled = Scaler.scale(lp, mode: further.scaling, stop: { watch.pendingStop != nil })
            else { break }
            var engine = strategy.engine(on: scaled, given: lp, context: context, sink: sink)
            // A node's start: under `Perturbation.automatic` its costs are not moved at the start.
            let start: WarmStart = further.tolerance == nil ? .none : .incremental(parent: first.basis, changes: [])
            var run = try await engine.run(
                method: further.method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)

            run.iterations += ended.iterations
            run.phase1Iterations += ended.phase1Iterations
            run.refactorizations += ended.refactorizations
            run.warnings = ended.warnings + run.warnings
            run.defenses = ended.defenses
            run.defenses.merge(engine.defenseLog)
            if Self.isProved(run, on: lp, tolerances: tolerances) {
                let text = Self.provedAnswerWarning(further)
                run.warnings.append(text)
                await sink?.warn(text)
                return run
            }
            ended.iterations = run.iterations
            ended.phase1Iterations = run.phase1Iterations
            ended.refactorizations = run.refactorizations
            ended.warnings = run.warnings
            ended.defenses = run.defenses
            if case .stopped = run.status { break }
        }
        ended.warnings.append(Self.noProvedAnswerWarning)
        await sink?.warn(Self.noProvedAnswerWarning)
        return ended
    }

    /// `answer`, what a solve of `original` with the presolve `pre` came to, unless it is no answer
    /// (`leavesNoAnswer`): then the optimum that the solve without presolve ends in.
    ///
    /// The presolved problem is another one to an engine, with other vertices and other numbers, and where
    /// everything that a solve asks of it fails, the problem as given has not been asked. It is solved as a solve
    /// without presolve is, from the caller's own start and under the same deadline, and its optimum is an answer
    /// by the rules of that solve: it is measured on the problem as given (§4.2), one that is lost there is proved
    /// (`provedAnswer`), and the checker's limit is asked of it (`withinTheCheck`). So a program that the solve
    /// without presolve answers is answered by the default solve too.
    ///
    /// A claim of that run is not taken: a healthy program can be called infeasible there with a certificate that
    /// passes the check, and beside a solve that lost its way that is no better than the failure. Then, and where
    /// that run ends without an answer, `answer` stands as it was, with a warning. The record counts the work of
    /// both.
    ///
    /// Measured on 2026-12-28 on 5,820 healthy programs over 4 to 8 decades, by both methods: 9 default solves come
    /// to this, and 8 of them get the planted optimum. On 7 of those the first run of the presolved problem had
    /// failed, so that there was no answer for `provedAnswer` to go on from.
    ///
    /// Not asked: a solve under the `.presolve` audit, whose failure names a step of the postsolve and is what the
    /// caller asked for. The identity presolve is the problem as given, so this happens at most once.
    func orWithoutPresolve(
        _ answer: SimplexAnalysis, presolve pre: Presolve, on original: CompiledLP, warmStart: WarmStart,
        context: SolveContext, sink: EventSink, started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        guard !pre.isIdentityMapping, !context.audit.contains(.presolve), leavesNoAnswer(answer.status) else {
            return answer
        }
        let plain = try await solveReduced(
            original: original, pre: .identity(original), warmStart: warmStart, context: context, sink: sink,
            started: started, deadline: deadline, warnings: [])

        var taken = answer
        var text = Self.noAnswerWithoutPresolveWarning(ended: plain.status)
        if case .optimal = plain.status {
            taken = plain
            text = Self.answerWithoutPresolveWarning
        }
        await sink.warn(text)

        var base = taken.base
        base.seconds = secondsSince(started)
        base.warnings = answer.warnings + plain.warnings + [text]
        base.defenses = answer.defenses + plain.defenses
        var result = SimplexAnalysis(
            base: base, method: taken.method, basis: taken.basis, iterations: answer.iterations + plain.iterations,
            phase1Iterations: answer.phase1Iterations + plain.phase1Iterations,
            refactorizations: answer.refactorizations + plain.refactorizations, degeneracy: taken.degeneracy,
            primalRay: taken.primalRay, dualRay: taken.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        result.forcedRowRepairs = answer.forcedRowRepairs
        return result
    }

    /// The warning of a solve whose answer is the one of the solve without presolve, asked last.
    static let answerWithoutPresolveWarning =
        "the solve of the presolved problem ended without an answer, and the problem as given was solved again "
        + "without presolve: the answer is that run's"

    /// The warning of a solve without an answer whose solve without presolve, which ended as `status`, has none
    /// that is taken either.
    static func noAnswerWithoutPresolveWarning(ended status: SolveStatus) -> String {
        "the solve of the presolved problem ended without an answer, and the problem as given was solved again "
            + "without presolve: that run ended \(status), and the solve ends as it did before it"
    }

    /// The warning of a solve whose answer is the one of `run`.
    static func provedAnswerWarning(_ run: FurtherRun) -> String {
        let by = "the \(run.method == .dual ? "dual" : "primal") method"
        let way: String
        if let tolerance = run.tolerance {
            way = "\(by) from the basis of the scaled run's answer, at the feasibility tolerance \(tolerance)"
        } else {
            way = "\(by) from the start, "
                + (run.scaling == .equilibration ? "scaled by equilibration alone" : "scaled by geometric means")
        }
        return "the run without scaling left no answer, and the scaled problem was solved again by \(way): the answer "
            + "is that run's, because its point meets every bound and every row to \(SimplexConstants.checkTolerance) "
            + "of the bound and its duals prove its objective to as much"
    }

    /// The warning of a solve that ends as its run without scaling did, after further runs.
    static let noProvedAnswerWarning =
        "the run without scaling left no answer, and further runs on the scaled problem, by both methods, ended in "
        + "none that its own duals prove; the solve ends as the run without scaling did"
}
