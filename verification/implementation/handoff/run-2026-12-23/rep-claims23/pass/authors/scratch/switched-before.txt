// The answer of a solve whose run without scaling ended without one (specification v0.2 §4.2), or in one that a proof
// contradicts, and of one whose presolved problem gave none (§13.17 items 117, part (e), and 119).

import Foundation
import ZTronLPCore
import ZTronLPNumerics

extension Simplex {
    /// A run that a solve makes where the run without scaling of §4.2 left no answer, or one that nothing proves: on
    /// the same problem, the one before scaling, scaled by `scaling`, by `method`. One with a `tolerance` goes on
    /// from the basis of the scaled run's answer, at that feasibility tolerance; one without starts anew, at the
    /// solve's own.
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
        case .optimal, .infeasible, .unbounded, .cutoff, .stopped: return false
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
        if ZZMutant.name == "without-the-checker" {
            let missing = MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds)
            let value = lp.internalObjective(at: run.x)
            return lp.dualBound(y: run.y, near: run.x, missing: missing).map { value - $0 <= allowedByTheCheck(value) } ?? false
        }
        if ZZMutant.name == "without-the-duals" { return missBeyondTheCheck(run.x, on: lp) == 0 }
        return holdsByTheCheck(x: run.x, y: run.y, on: lp, tolerances: tolerances)
    }

    /// The second run of a solve (`secondRun`), and where it leaves no answer the first of the further runs that
    /// ends in one that is proved (`provedAnswer`). Where it leaves one, that is the answer unless a further run
    /// proves another (`unlessAProofContradicts`). `first` is the answer of the scaled run, which does not hold
    /// on `lp`, the problem before scaling.
    ///
    /// `isPresolved` says that a presolve changed `lp`. Two claims about such a problem have steps of their own,
    /// which ask the problem as given, and are left to them: an "unbounded" that no ray proves
    /// (`unverifiedReducedRay`), and an "infeasible" (`mappedCertificate`, `reducedClaimIsWithinRounding`). Where
    /// those steps leave the "infeasible" standing, `solveReduced` asks the further runs after them.
    func secondRunOrProvedAnswer(
        first: SimplexOutcome, on lp: CompiledLP, isPresolved: Bool, context: SolveContext, sink: EventSink?,
        gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        let ended = try await secondRun(
            first: first, on: lp, context: context, sink: sink, gate: &gate, faults: SimplexFaultInjection())
        if isPresolved, (ZZMutant.name != "own-step" && ended.status == .infeasible) || ended.status == .numericalFailure(Self.unverifiedRay) {
            return ended
        }
        if leavesNoAnswer(ended.status) {
            return try await provedAnswer(
                inPlaceOf: ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
        }
        return try await unlessAProofContradicts(
            ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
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
        var ended = ended
        let limit = Swift.max(
            SimplexConstants.checkedRunIterations, SimplexConstants.furtherRunFactor * first.iterations)
        if let proved = try await provedRun(
            after: &ended, first: first, on: lp, limit: limit, context: context, sink: sink, gate: &gate) {
            var run = proved.run
            let text = Self.provedAnswerWarning(proved.further)
            run.warnings.append(text)
            await sink?.warn(text)
            return run
        }
        ended.warnings.append(Self.noProvedAnswerWarning)
        await sink?.warn(Self.noProvedAnswerWarning)
        return ended
    }

    /// The first of the `furtherRuns` that ends at an optimum of `lp`, the problem before scaling, that its own
    /// duals prove (`isProved`), and which run it was; `nil` where none does, or something stops the solve before.
    /// Each run takes at most `limit` iterations. `ended` gets the counts, the warnings and the events of every run
    /// that is made, and so does what comes back.
    private func provedRun(
        after ended: inout SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, limit: Int,
        context: SolveContext, sink: EventSink?, gate: inout WorkGate
    ) async throws -> (run: SimplexOutcome, further: FurtherRun)? {
        let limit = Swift.min(iterationCap(rows: lp.m, columns: lp.n), limit)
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
            else { return nil }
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
            ended.iterations = run.iterations
            ended.phase1Iterations = run.phase1Iterations
            ended.refactorizations = run.refactorizations
            ended.warnings = run.warnings
            ended.defenses = run.defenses
            if Self.isProved(run, on: lp, tolerances: tolerances) { return (run, further) }
            if case .stopped = run.status { return nil }
        }
        return nil
    }

    // MARK: - An answer that a proof contradicts

    /// `ended`, the optimum or the "infeasible" that a solve has after its second run, unless the first of the
    /// `furtherRuns` that ends in an optimum with a proof contradicts it: then that optimum. `first` is the answer
    /// of the scaled run, and `lp` the problem before scaling, on which it does not hold.
    ///
    /// The run without scaling can lose its way among numbers of every size and end where the table of §4.2 takes
    /// it at its word: at an "infeasible" whose certificate passes the check, on a problem that has a point, or at
    /// an optimum within the tolerances that is short of the optimum. Asked is what nothing proves: an optimum that
    /// its own duals do not prove (`isProved`), and an "infeasible" that leaves room for a point that the checker
    /// of §13.4 accepts (`proofThatNonePasses`). An answer that is proved costs nothing and comes back untouched.
    ///
    /// **A proof beside an answer is no reason to replace it.** Most optima without a proof are right, and the proved
    /// one beside them can have the larger error in its last places. So an optimum is replaced only where the two
    /// are worth more than `checkTolerance` of the objective apart. The proved one is then right and the other is
    /// not: it is worth more by that than a point is, or less than any point is (`a_replaced_value_is_no_optimum` in
    /// `verification/lean/ProofBesideAnAnswer.lean`). An "infeasible" is replaced only where its certificate does not
    /// shut the proved point out (`shutsOut`): a problem without a point can have some within the tolerances, with
    /// duals that prove what they are worth.
    ///
    /// The runs that an "infeasible" is held against have the limit of those for a lost answer. An optimum is as a
    /// rule right, and no solve becomes a multiple of itself to say so: each of its runs takes at most
    /// `checkedRunIterations`.
    ///
    /// Where nothing contradicts `ended` it is the answer as it was, with the work and the warnings of the runs
    /// that were made, and a warning that says so. An "unbounded" is not asked. A problem that arrived with scale
    /// factors is left alone, and so is the answer of a solve that is told to stop.
    func unlessAProofContradicts(
        _ ended: SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, context: SolveContext,
        sink: EventSink?, gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        guard ZZMutant.name == "no-scale-guard" || lp.scaling == nil, ZZMutant.name == "no-stop-guard" || gate.pendingStop == nil,
            isOpenToDoubt(ended, on: lp)
        else { return ended }
        var ended = ended
        let few = SimplexConstants.checkedRunIterations
        let many = Swift.max(few, SimplexConstants.furtherRunFactor * first.iterations)
        let limit = ended.status == .optimal && ZZMutant.name != "long-doubt" ? few : many
        let proved = try await provedRun(
            after: &ended, first: first, on: lp, limit: limit, context: context, sink: sink, gate: &gate)
        if var run = proved?.run, let further = proved?.further, contradicts(run, ended, on: lp) {
            if ZZMutant.name == "no-warning" { return run }
            let text = Self.contradictedWarning(ended, by: further, worth: run, on: lp)
            run.warnings.append(text)
            await sink?.warn(text)
            return run
        }
        if ZZMutant.name == "no-warning" { return ended }
        let text = Self.notContradictedWarning(ended, wasProved: proved != nil)
        ended.warnings.append(text)
        await sink?.warn(text)
        return ended
    }

    /// Whether nothing proves `ended`, an answer of a solve of `lp`: an optimum whose own duals do not, or an
    /// "infeasible" whose certificate leaves room for a point that the checker of §13.4 accepts. Without a
    /// certificate an "infeasible" is a crossed bound, which needs none.
    func isOpenToDoubt(_ ended: SimplexOutcome, on lp: CompiledLP) -> Bool {
        switch ended.status {
        case .optimal: return ZZMutant.name == "after-a-proof" || !Self.isProved(ended, on: lp, tolerances: tolerances)
        case .infeasible: return ended.dualRay.map { ZZMutant.name == "proved-claim" || Self.proofThatNonePasses($0, on: lp) == nil } ?? false
        case .unbounded, .cutoff, .iterationLimit, .stopped, .numericalFailure: return false
        }
    }

    /// Whether `run`, an optimum of `lp` that its own duals prove, says that `ended` is wrong: an optimum that is
    /// worth more than the checker's tolerance more or less, or an "infeasible" whose certificate does not shut the
    /// point of `run` out.
    ///
    /// Not where `run` is worth less than a point can be: its point is one within the checker's tolerance, and what
    /// it misses a side by can be worth more than the objective
    /// (`a_value_below_the_floor_is_no_optimum` in `verification/lean/ProofBesideAnAnswer.lean`). The duals of
    /// either answer put a floor under every point no farther out than the two
    /// (`CompiledLP.dualBound(y:near:missing:)`), and a value below one of them by more than the tolerance says
    /// nothing about the other answer.
    func contradicts(_ run: SimplexOutcome, _ ended: SimplexOutcome, on lp: CompiledLP) -> Bool {
        let value = lp.internalObjective(at: run.x)
        let room = Self.allowedByTheCheck(value)
        let missing = MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds)
        /// Whether the duals `y` put a floor under the points as far out as `reach` that `value` lies below.
        func liesBelowTheFloor(of y: [Double], near reach: [Double]) -> Bool {
            ZZMutant.name != "no-floors" && (lp.dualBound(y: y, near: reach, missing: missing).map { value < $0 - room } ?? false)
        }
        switch ended.status {
        case .optimal:
            guard ZZMutant.name == "any-proof" || !(Swift.abs(lp.internalObjective(at: ended.x) - value) <= room) else { return false }
            let farther = zip(ended.x, run.x).map { Swift.max(Swift.abs($0), Swift.abs($1)) }
            let floors = ZZMutant.name == "own-floor-only" ? [run.y] : ZZMutant.name == "other-floor-only" ? [ended.y] : [run.y, ended.y]
            return !floors.contains { liesBelowTheFloor(of: $0, near: farther) }
        case .infeasible:
            guard let ray = ended.dualRay, ZZMutant.name == "no-own-floor" || !liesBelowTheFloor(of: run.y, near: run.x) else { return false }
            return ZZMutant.name == "claim-unasked" || !Self.shutsOut(run.x, by: ray, on: lp, tolerance: tolerances.primalFeasibility)
        case .unbounded, .cutoff, .iterationLimit, .stopped, .numericalFailure: return false
        }
    }

    /// Whether the certificate `ray` of "infeasible", with the sign that certifies (the one that
    /// `resolved(first:second:on:tolerances:)` hands on), shows that the point `x` is none of `lp`: it still is one
    /// with every column that has no bound kept within |x_j| of 0, so that nothing is left out of it, and with the
    /// sides of every row moved out by their rounding at `x` (`withMovedSides`), by `tolerance` of the side at most.
    ///
    /// `CompiledLP.farkasCheck` leaves out a multiplier that leans on a bound its column does not have where it is
    /// small, and at a point far out its term can carry the whole value of the certificate; and it reads the sides
    /// as they are stored, which the points that the problem was made for miss by the last places of their rows.
    /// Where the certificate holds with both counted, `x` misses the problem by more than its rounding, and passes
    /// the checker only within the tolerances
    /// (`a_claim_that_stands_shuts_the_point_out` in `verification/lean/ProofBesideAnAnswer.lean`).
    static func shutsOut(_ x: [Double], by ray: [Double], on lp: CompiledLP, tolerance: Double) -> Bool {
        let bare = ZZMutant.name == "no-reach"
        let lower = x.indices.map { bare || lp.xl[$0].isFinite ? lp.xl[$0] : -Swift.abs(x[$0]) }
        let upper = x.indices.map { bare || lp.xu[$0].isFinite ? lp.xu[$0] : Swift.abs(x[$0]) }
        let moved = withMovedSides(
            lower: lower + lp.rl, upper: upper + lp.ru, columns: lp.n, terms: lp.rowTermMagnitudes(at: x), units: nil,
            tolerance: tolerance)
        if ZZMutant.name == "stored-sides" { return CompiledLP.farkasCheck(ray, matrix: lp.a, lower: lower + lp.rl, upper: upper + lp.ru).certifies }
        return CompiledLP.farkasCheck(ray, matrix: lp.a, lower: moved.lower, upper: moved.upper).certifies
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

    /// "the scaled problem was solved again by …: the answer is that run's, because …".
    private static func solvedAgain(by run: FurtherRun) -> String {
        let by = "the \(run.method == .dual ? "dual" : "primal") method"
        let way: String
        if let tolerance = run.tolerance {
            way = "\(by) from the basis of the scaled run's answer, at the feasibility tolerance \(tolerance)"
        } else {
            way = "\(by) from the start, "
                + (run.scaling == .equilibration ? "scaled by equilibration alone" : "scaled by geometric means")
        }
        return "the scaled problem was solved again by \(way): the answer is that run's, because its point meets "
            + "every bound and every row to \(SimplexConstants.checkTolerance) of the bound and its duals prove its "
            + "objective to as much"
    }

    /// The warning of a solve whose answer is the one of `run`.
    static func provedAnswerWarning(_ run: FurtherRun) -> String {
        "the run without scaling left no answer, and " + solvedAgain(by: run)
    }

    /// What the two warnings of `unlessAProofContradicts` say of `ended`.
    private static func doubted(_ ended: SimplexOutcome) -> String {
        ended.status == .infeasible
            ? "the run without scaling called the problem infeasible by a certificate that leaves room for a point"
            : "the answer after the run without scaling is an optimum that its own duals do not prove"
    }

    /// The warning of a solve of `lp` whose answer is the optimum `proved` of `run`, in place of `ended`, an optimum
    /// or an "infeasible".
    static func contradictedWarning(
        _ ended: SimplexOutcome, by run: FurtherRun, worth proved: SimplexOutcome, on lp: CompiledLP
    ) -> String {
        guard ended.status == .optimal else {
            return doubted(ended) + ", and " + solvedAgain(by: run) + "; the certificate does not shut that point out"
        }
        let values = [proved, ended].map { lp.reportedObjective(lp.internalObjective(at: $0.x)) }
        return doubted(ended) + ", and " + solvedAgain(by: run)
            + "; its objective is \(values[0]), and that of the optimum in whose place it stands \(values[1])"
    }

    /// The warning of a solve whose answer is `ended`, which no further run contradicts; `wasProved` where one ended
    /// in an optimum with a proof all the same.
    static func notContradictedWarning(_ ended: SimplexOutcome, wasProved: Bool) -> String {
        let found: String
        switch (ended.status, wasProved) {
        case (.infeasible, true): found = "found a point within the tolerances that the certificate shuts out"
        case (_, true): found = "proved an optimum that is worth as much"
        case (_, false): found = "ended in no optimum that its own duals prove"
        }
        return doubted(ended) + ", and further runs on the scaled problem \(found): the answer is as it was"
    }

    /// The warning of a solve that ends as its run without scaling did, after further runs.
    static let noProvedAnswerWarning =
        "the run without scaling left no answer, and further runs on the scaled problem, by both methods, ended in "
        + "none that its own duals prove; the solve ends as the run without scaling did"
}

/// The switch of the mutants, in the build that asks them all.
enum ZZMutant { static let name = ProcessInfo.processInfo.environment["ZZ_MUTANT"] ?? "" }
