# the source change, written into authors/kit-sources (the lane gets it when the counts of before are done with)
import sys
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex+ProvedAnswers.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:80]); t=t.replace(old,new)

rep('''// The answer of a solve whose run without scaling ended without one (specification v0.2 §4.2), and of one whose
// presolved problem gave none (§13.17 item 117, part (e)).
''','''// The answer of a solve whose run without scaling ended without one (specification v0.2 §4.2), or in one that a proof
// contradicts, and of one whose presolved problem gave none (§13.17 items 117, part (e), and 119).
''')
rep('''    /// A run that a solve makes where the run without scaling of §4.2 left no answer: on the same problem, the one
    /// before scaling, scaled by `scaling`, by `method`.''','''    /// A run that a solve makes where the run without scaling of §4.2 left no answer, or one that its own duals do
    /// not prove: on the same problem, the one before scaling, scaled by `scaling`, by `method`.''')
rep('''    /// The second run of a solve (`secondRun`), and where it leaves no answer the first of the further runs that
    /// ends in one that is proved (`provedAnswer`). `first` is the answer of the scaled run, which does not hold
    /// on `lp`, the problem before scaling.
    ///
    /// `isPresolved` says that a presolve changed `lp`. A claim "unbounded" of such a problem that no ray proves
    /// has a step of its own, which asks the problem as given (`unverifiedReducedRay`), and is left to it.
''','''    /// The second run of a solve (`secondRun`), and where it leaves no answer the first of the further runs that
    /// ends in one that is proved (`provedAnswer`). Where it leaves one, that is the answer unless a further run
    /// proves another (`unlessAProofContradicts`). `first` is the answer of the scaled run, which does not hold
    /// on `lp`, the problem before scaling.
    ///
    /// `isPresolved` says that a presolve changed `lp`. Two claims about such a problem have a step of their own,
    /// which asks the problem as given, and are left to it: an "unbounded" that no ray proves
    /// (`unverifiedReducedRay`), and an "infeasible", whose further runs come after that step, where the claim
    /// would stand because the problem as given has no answer (`solveReduced`).
''')
rep('''        if isPresolved, ended.status == .numericalFailure(Self.unverifiedRay) { return ended }
        return try await provedAnswer(
            inPlaceOf: ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
    }
''','''        if isPresolved, ended.status == .infeasible || ended.status == .numericalFailure(Self.unverifiedRay) {
            return ended
        }
        if leavesNoAnswer(ended.status) {
            return try await provedAnswer(
                inPlaceOf: ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
        }
        return try await unlessAProofContradicts(
            ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
    }
''')
old=t[t.index("        guard lp.scaling == nil, leavesNoAnswer(ended.status) else { return ended }\n"):t.index("    /// `answer`, what a solve of `original` with the presolve `pre` came to")]
new='''        guard lp.scaling == nil, leavesNoAnswer(ended.status) else { return ended }
        var ended = ended
        if var (run, further) = try await provedRun(
            after: &ended, first: first, on: lp, context: context, sink: sink, gate: &gate) {
            let text = Self.provedAnswerWarning(further)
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
    /// Each run takes at most `furtherRunFactor` times the iterations of `first`, or `checkedRunIterations` if that
    /// is more. `ended` gets the counts, the warnings and the events of every run that is made, and what comes back
    /// has them on top of those of `ended`.
    private func provedRun(
        after ended: inout SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, context: SolveContext,
        sink: EventSink?, gate: inout WorkGate
    ) async throws -> (run: SimplexOutcome, further: FurtherRun)? {
        let limit = Swift.min(
            iterationCap(rows: lp.m, columns: lp.n),
            Swift.max(SimplexConstants.checkedRunIterations, SimplexConstants.furtherRunFactor * first.iterations))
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
            if Self.isProved(run, on: lp, tolerances: tolerances) { return (run, further) }
            ended.iterations = run.iterations
            ended.phase1Iterations = run.phase1Iterations
            ended.refactorizations = run.refactorizations
            ended.warnings = run.warnings
            ended.defenses = run.defenses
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
    /// **What an answer is not replaced for is a proof beside it.** Most optima without a proof are right, and the
    /// proved one beside them can be the one with the larger error in its last places. So an optimum is replaced
    /// only where the two are worth more than `checkTolerance` of the objective apart. The proved one is then right
    /// and the other is not: it is worth more by that than a point is, or less than any point is
    /// (`a_replaced_value_is_no_optimum` in `verification/lean/ProofBesideAnAnswer.lean`). An "infeasible" is
    /// replaced only where its certificate does not shut the proved point out (`shutsOut`): a problem without a
    /// point can have some within the tolerances, with duals that prove what they are worth.
    ///
    /// Where nothing contradicts `ended` it is the answer as it was, with the work and the warnings of the runs
    /// that were made, and a warning that says so. An "unbounded" is not asked: none of the 46,560 solves of the
    /// two samples below ends in a wrong one. A problem that arrived with scale factors is left alone.
    func unlessAProofContradicts(
        _ ended: SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, context: SolveContext,
        sink: EventSink?, gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        guard lp.scaling == nil, isOpenToDoubt(ended, on: lp) else { return ended }
        var ended = ended
        let proved = try await provedRun(
            after: &ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
        if var (run, further) = proved, contradicts(run, ended, on: lp) {
            let text = Self.contradictedWarning(
                ended, by: further, worth: lp.reportedObjective(run.objective), instead: lp.reportedObjective(ended.objective))
            run.warnings.append(text)
            await sink?.warn(text)
            return run
        }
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
        case .optimal: return !Self.isProved(ended, on: lp, tolerances: tolerances)
        case .infeasible: return ended.dualRay.map { Self.proofThatNonePasses($0, on: lp) == nil } ?? false
        case .unbounded, .cutoff, .iterationLimit, .stopped, .numericalFailure: return false
        }
    }

    /// Whether `run`, an optimum of `lp` that its own duals prove, says that `ended` is wrong: an optimum that is
    /// worth more than the checker's tolerance more or less, or an "infeasible" whose certificate does not shut the
    /// point of `run` out.
    func contradicts(_ run: SimplexOutcome, _ ended: SimplexOutcome, on lp: CompiledLP) -> Bool {
        switch ended.status {
        case .optimal:
            let proved = lp.internalObjective(at: run.x)
            return !(Swift.abs(lp.internalObjective(at: ended.x) - proved) <= Self.allowedByTheCheck(proved))
        case .infeasible:
            guard let ray = ended.dualRay else { return false }
            return !Self.shutsOut(run.x, by: ray, on: lp, tolerance: tolerances.primalFeasibility)
        case .unbounded, .cutoff, .iterationLimit, .stopped, .numericalFailure: return false
        }
    }

    /// Whether the certificate `ray` of "infeasible" shows that the point `x` is none of `lp`: it still is one with
    /// every column that has no bound kept within |x_j| of 0, so that nothing is left out of it, and with the sides
    /// of every row moved out by their rounding at `x` (`withMovedSides`), by `tolerance` of the side at most.
    ///
    /// `CompiledLP.farkasCheck` leaves out a multiplier that leans on a bound its column does not have where it is
    /// small, and at a point far out its term can carry the whole value of the certificate; and it reads the sides
    /// as they are stored, which the points that the problem was made for miss by the last places of their rows.
    /// Where the certificate holds with both counted, `x` misses the problem by more than its rounding, and passes
    /// the checker only within the tolerances
    /// (`a_claim_that_stands_shuts_the_point_out` in `verification/lean/ProofBesideAnAnswer.lean`).
    static func shutsOut(_ x: [Double], by ray: [Double], on lp: CompiledLP, tolerance: Double) -> Bool {
        let lower = x.indices.map { lp.xl[$0].isFinite ? lp.xl[$0] : -Swift.abs(x[$0]) }
        let upper = x.indices.map { lp.xu[$0].isFinite ? lp.xu[$0] : Swift.abs(x[$0]) }
        let moved = SimplexEngine.withMovedSides(
            lower: lower + lp.rl, upper: upper + lp.ru, columns: lp.n, terms: lp.rowTermMagnitudes(at: x), units: nil,
            tolerance: tolerance)
        return CompiledLP.farkasCheck(ray, matrix: lp.a, lower: moved.lower, upper: moved.upper).certifies
    }

'''
t=t.replace(old,new)
rep('''    /// The warning of a solve whose answer is the one of `run`.
    static func provedAnswerWarning(_ run: FurtherRun) -> String {
        let by = "the''','''    /// "the scaled problem was solved again by …: the answer is that run's, because …".
    private static func solvedAgain(by run: FurtherRun) -> String {
        let by = "the''')
rep('''        return "the run without scaling left no answer, and the scaled problem was solved again by \\(way): the answer "
            + "is that run's, because its point meets every bound and every row to \\(SimplexConstants.checkTolerance) "
            + "of the bound and its duals prove its objective to as much"
    }
''','''        return "the scaled problem was solved again by \\(way): the answer is that run's, because its point meets every "
            + "bound and every row to \\(SimplexConstants.checkTolerance) of the bound and its duals prove its objective "
            + "to as much"
    }

    /// The warning of a solve whose answer is the one of `run`.
    static func provedAnswerWarning(_ run: FurtherRun) -> String {
        "the run without scaling left no answer, and " + solvedAgain(by: run)
    }

    /// "the run without scaling ended …": what the two warnings of `unlessAProofContradicts` say of `ended`.
    private static func doubted(_ ended: SimplexOutcome) -> String {
        ended.status == .infeasible
            ? "the run without scaling called the problem infeasible by a certificate that leaves room for a point"
            : "the run without scaling ended at an optimum that its own duals do not prove"
    }

    /// The warning of a solve whose answer is the one of `run`, worth `value`, in place of `ended`, an optimum
    /// worth `instead` or an "infeasible"; both in the model's own sense.
    static func contradictedWarning(
        _ ended: SimplexOutcome, by run: FurtherRun, worth value: Double, instead: Double
    ) -> String {
        doubted(ended) + ", and " + solvedAgain(by: run)
            + (ended.status == .infeasible
                ? "; the certificate does not shut that point out"
                : "; it is worth \\(value), and the optimum that is not returned \\(instead)")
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
        return doubted(ended) + ", and further runs on the scaled problem \\(found): the answer is as it was"
    }
''')
open(p,'w').write(t)
