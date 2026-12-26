import sys
P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def sub(path, old, new, count=1):
    s=open(P+path).read()
    assert s.count(old)==count, (path, s.count(old), old[:80])
    s=s.replace(old,new)
    open(P+path,'w').write(s)

F='ZTronLPSimplex/Simplex.swift'
sub(F,'''        // Specification v0.2 §7.5: the reduced problem ended with a ray of the reduced space,
        // and a rule beyond v0.1 fired, whose steps map no ray back. The problem as given is
        // solved again without presolve, under the same deadline (what is left of it, not a
        // fresh limit) and from the caller's own start; that run's answer and certificate
        // are the answer, and its counts are that run's. One warning names the second solve;
        // the identity presolve used no rule, so this happens at most once.
        if let text = Self.certificateSolve(after: pre, reducedStatus: outcome.publicStatus) {
            warnings.append(text)
            await sink.warn(text)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
''','''        // Specification v0.2 §7.5: the reduced problem ended with a ray of the reduced space,
        // and a rule beyond v0.1 fired. The claim is mapped back and measured on the problem as
        // given (`mappedCertificate`). Where it is proved there beyond the tolerances it is the
        // answer, and nothing is solved again. Where it is not, the problem as given is
        // solved again without presolve, under the same deadline (what is left of it, not a
        // fresh limit) and from the caller's own start; that run's answer and certificate
        // are the answer, and its counts are that run's. One warning names the second solve;
        // the identity presolve used no rule, so this happens at most once. A second solve that
        // ends without an answer, at the deadline as a rule, takes no claim away that passes the
        // engine's checks: that claim is the answer then, and a warning says so.
        var claim: (analysis: SimplexAnalysis, roundingFloorWarning: String?)? = nil
        if let text = Self.certificateSolve(after: pre, reducedStatus: outcome.publicStatus) {
            var mapped = Self.postsolvedWithRoundingFloorWarning(
                outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
                infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                rayTolerance: tolerances.dualFeasibility)
            let certificate = mappedCertificate(of: mapped.analysis, by: outcome, presolve: pre, on: original)
            if certificate != .proves {
                warnings.append(text)
                await sink.warn(text)
                let second = try await solveReduced(
                    original: original, pre: .identity(original), warmStart: warmStart, context: context,
                    sink: sink, started: started, deadline: deadline, warnings: warnings,
                    defenses: outcome.defenses)
                guard certificate == .passes, case .noSolution = second.status else { return second }
                let note = Self.mappedClaimStandsWarning(secondSolveEnded: second.status)
                await sink.warn(note)
                mapped.analysis = Self.standing(
                    mapped.analysis, after: second, warning: note, seconds: secondsSince(started))
            }
            claim = mapped
        }
''')
sub(F,'''        let (analysis, floorWarning) = Self.postsolvedWithRoundingFloorWarning(
            outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
            infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
            rayTolerance: tolerances.dualFeasibility)
        if let floorWarning { await sink.warn(floorWarning) }
''','''        let (analysis, floorWarning) = claim ?? Self.postsolvedWithRoundingFloorWarning(
            outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
            infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
            rayTolerance: tolerances.dualFeasibility)
        if let floorWarning { await sink.warn(floorWarning) }
''')
sub(F,'''    /// "infeasible or unbounded") after presolve used a rule beyond v0.1 (specification v0.2
    /// §7.5): the rays of such a reduced problem are not mapped back, the problem as given
    /// was solved again without presolve, and the answer and its certificate are that run's.
    /// Both engines say it in these words.
    package static func certificateSolveWarning(reducedEnded ending: String) -> String {
        "the presolved problem ended \\(ending), and presolve used rules whose rays are not mapped back to the "
            + "problem as given (specification v0.2 §7.5): the model was solved again without presolve, and the "
            + "answer and its certificate are that run's"
    }

    /// The decision of specification v0.2 §7.5, in one place: whether the problem as given is
    /// solved again without presolve for its answer and certificate, and with which warning.
    /// Reads two things only: `pre`, the presolve the reduced problem came from, and `status`,
    /// what the engine's run on `pre.reduced` ended as. `nil` means no second solve.
    ///
    /// The second solve is due when a rule outside `Presolve.Options.Rules.v01` fired
    /// (`Presolve.usedRulesBeyondV01`) and the reduced run ended infeasible, unbounded, or
    /// where neither can be told: the status `SolveStatus.infeasibleOrUnbounded`, which the
    /// interior point answers and the simplex engine never does. A numerical failure is
    /// none of the three, also the one of an "unbounded" the engine withdrew
    /// (`unverifiedRay`): it claims nothing about the reduced problem. Where only v0.1
    /// rules fired the rays of the reduced problem are mapped back as before (`postsolved`),
    /// and the identity presolve used no rule at all, so the second solve, which runs on the
    /// identity, never asks for a third.
''','''    /// "infeasible or unbounded") after presolve used a rule beyond v0.1 (specification v0.2
    /// §7.5): the ray of such a reduced problem, mapped back, did not prove the claim on the
    /// problem as given beyond the tolerances (`mappedCertificate`), or there was none, the problem as given
    /// was solved again without presolve, and the answer and its certificate are that run's.
    /// Both engines say it in these words.
    package static func certificateSolveWarning(reducedEnded ending: String) -> String {
        "the presolved problem ended \\(ending), and presolve used rules whose rays are not mapped back to a proof "
            + "on the problem as given (specification v0.2 §7.5): the model was solved again without presolve, and "
            + "the answer and its certificate are that run's"
    }

    /// The warning of a solve whose second solve for a certificate (`certificateSolveWarning`) ended
    /// `ending`, without an answer, where the claim of the presolved problem passes the engine's checks on
    /// the problem as given (`MappedCertificate.passes`): that claim is the answer. Both engines say it in
    /// these words.
    package static func mappedClaimStandsWarning(secondSolveEnded ending: SolveStatus) -> String {
        "the solve without presolve ended \\(ending), without an answer: the answer is the one of the presolved "
            + "problem after all, whose certificate, mapped back, passes its check on the problem as given, and is not "
            + "shown to hold beyond the tolerances"
    }

    /// The decision of specification v0.2 §7.5, in one place: whether an answer of the reduced problem is a
    /// claim that needs its proof on the problem as given, and with which warning that problem is
    /// solved again without presolve where the claim has none (`mappedCertificate`).
    /// Reads two things only: `pre`, the presolve the reduced problem came from, and `status`,
    /// what the engine's run on `pre.reduced` ended as. `nil` means no second solve.
    ///
    /// The proof is due when a rule outside `Presolve.Options.Rules.v01` fired
    /// (`Presolve.usedRulesBeyondV01`) and the reduced run ended infeasible, unbounded, or
    /// where neither can be told: the status `SolveStatus.infeasibleOrUnbounded`, which the
    /// interior point answers and the simplex engine never does. A numerical failure is
    /// none of the three, also the one of an "unbounded" the engine withdrew
    /// (`unverifiedRay`): it claims nothing about the reduced problem. Where only v0.1
    /// rules fired the mapped ray is the answer's as before (`postsolved`),
    /// and the identity presolve used no rule at all, so the second solve, which runs on the
    /// identity, never asks for a third.
''')
sub(F,'''        case .infeasibleOrUnbounded: return certificateSolveWarning(reducedEnded: "infeasible or unbounded")
        default: return nil
        }
    }

''','''        case .infeasibleOrUnbounded: return certificateSolveWarning(reducedEnded: "infeasible or unbounded")
        default: return nil
        }
    }

    /// What a claim of the reduced problem, "infeasible" or "unbounded", is worth on the problem as given
    /// (`mappedCertificate(of:by:presolve:on:)`).
    package enum MappedCertificate: Sendable {
        /// It holds beyond the tolerances: a solve without presolve has nothing to add.
        case proves
        /// It passes the checks that the engine makes of a claim of its own, and may hold within a tolerance
        /// only: a solve without presolve is asked, and has the last word where it has an answer.
        case passes
        /// It does not pass them, or it has no ray.
        case fails
    }

    /// What `claim` is worth on `original`, the problem as given: the record that `postsolved` makes of `run`,
    /// the engine's run on the reduced problem of `pre`, with the ray mapped back.
    ///
    /// It `passes` by the checks of the engine's own claims, with their tolerances. An "infeasible": its ray is
    /// a certificate there (`CompiledLP.farkasCheck(_:)`, which `postsolved` asked), and still is with the sides
    /// of the rows moved out by their rounding (`reducedClaimIsWithinRounding`). An "unbounded": its ray passes
    /// `CompiledLP.rayCheck` at the dual feasibility tolerance, from a point that holds by the engine's
    /// feasibility rule and that the checker of §13.4 accepts.
    ///
    /// That is not enough to skip the second solve. A certificate can hold on the numbers as stored by less than
    /// a point is allowed to miss them by, and a ray within a tolerance can stand beside an optimum: with
    /// `passes` for an answer, 9 optima of the dual method and 14 of the primal one became "infeasible" on 6,000
    /// models with nearly parallel rows, and so did both models of two groups of duplicate columns that differ by
    /// the rounding of a scale (measured on 2026-12-26). So it `proves` only what no tolerance can undo:
    /// - "infeasible" where the checker accepts no point at all (`proofThatNonePasses`: the certificate holds
    ///   with every side and every bound moved out by as much as it allows, and leaves nothing out);
    /// - "unbounded" where a ray holds with no tolerance (`CompiledLP.wholeRay(near:)`,
    ///   `hasRayWithNoTolerance(beside:from:on:)`), as `withinTheCheck` asks of every "unbounded", and the
    ///   objective falls along it by more than an answer called optimal can overlook. With row duals y and
    ///   reduced costs d the cost along a ray r is the sum of d_j·r_j and y_i·(A·r)_i, so signs that are wrong by at
    ///   most τ take off at most τ times the sizes of these terms (`the_fall_is_at_most` in
    ///   `verification/lean/FallBound.lean`).
    ///
    /// A problem that arrived with scale factors is not measured, nor one whose caller set a tolerance as wide as
    /// the checker's, as in `withinTheCheck`: nothing is proved there.
    /// O(the stored entries), and for an "unbounded" that is in no whole numbers one factorization.
    package func mappedCertificate(
        of claim: SimplexAnalysis, by run: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP
    ) -> MappedCertificate {
        let isMeasured = original.scaling == nil && tolerances.primalFeasibility < SimplexConstants.checkTolerance
        switch claim.status {
        case .infeasible:
            guard let ray = claim.dualRay,
                !Self.reducedClaimIsWithinRounding(
                    run, presolve: pre, original: original, tolerance: tolerances.primalFeasibility)
            else { return .fails }
            return isMeasured && Self.proofThatNonePasses(ray, on: original, exactZeros: true) != nil
                ? .proves : .passes
        case .unbounded:
            guard let ray = claim.primalRay, let x = claim.primal,
                original.rayCheck(ray, tolerance: tolerances.dualFeasibility) == nil,
                Self.missByTheCheck(x, on: original) <= 1,
                original.optimalityViolation(
                    x: x, y: [Double](repeating: 0, count: original.m),
                    d: [Double](repeating: 0, count: original.n + original.m), status: claim.basis.status,
                    tolerances: tolerances)?.primal ?? 0 == 0
            else { return .fails }
            return isMeasured && fallsBeyondTheTolerances(along: ray, on: original)
                && (original.wholeRay(near: ray) != nil
                    || hasRayWithNoTolerance(beside: ray, from: claim.basis, on: original))
                ? .proves : .passes
        default:
            return .fails
        }
    }

    /// Whether the objective of `lp` falls along `ray` by more than reduced costs and row duals take off whose
    /// signs are wrong by the checker's tolerance or the dual feasibility tolerance, a reduced cost by as much
    /// beside the size of its cost.
    private func fallsBeyondTheTolerances(along ray: [Double], on lp: CompiledLP) -> Bool {
        var fall = CompensatedSum()
        var sizes = 0.0
        for j in 0..<lp.n where ray[j] != 0 {
            fall.addProduct(-lp.c[j], ray[j])
            sizes += Swift.max(1, Swift.abs(lp.c[j])) * Swift.abs(ray[j])
        }
        for activity in lp.compensatedRowActivity(at: ray) { sizes += Swift.abs(activity) }
        return fall.value > Swift.max(SimplexConstants.checkTolerance, tolerances.dualFeasibility) * sizes
    }

    /// `claim`, the answer of the presolved problem, as the answer of a solve whose second solve, `second`, ended
    /// without one: with the warnings of both and `warning` between them, and the work of both.
    private static func standing(
        _ claim: SimplexAnalysis, after second: SimplexAnalysis, warning: String, seconds: Double
    ) -> SimplexAnalysis {
        var base = claim.base
        base.warnings = second.warnings + [warning] + claim.warnings.filter { !second.warnings.contains($0) }
        // The second solve starts with the events of the first; one that was stopped before its run has none.
        if !second.defenses.isEmpty { base.defenses = second.defenses }
        base.seconds = seconds
        return SimplexAnalysis(
            base: base, method: claim.method, basis: claim.basis, iterations: claim.iterations + second.iterations,
            phase1Iterations: claim.phase1Iterations + second.phase1Iterations,
            refactorizations: claim.refactorizations + second.refactorizations, degeneracy: claim.degeneracy,
            primalRay: claim.primalRay, dualRay: claim.dualRay)
    }

''')

G='ZTronLPInteriorPoint/InteriorPoint.swift'
sub(G,'''        // Specification v0.2 §7.5: where a rule of the presolve beyond v0.1 fired and the
        // reduced problem ended infeasible, unbounded, or so that neither can be told, no ray
        // of the reduced problem is mapped back. The problem as given is solved again without
        // presolve, through the path of the ray check above, and that run's answer and
        // certificate (the ray of its crossover) are the answer, with one warning. The
        // decision is `Simplex.certificateSolve`, the same function the simplex asks; `nil`
        // here means no second solve. `status` is what the run on the reduced problem ended
        // as: the iterations' "infeasible or unbounded" without crossover, or the status of
        // the crossover's record. That record is postsolved, and an "infeasible" of the
        // reduced run whose ray did not pass the check on the problem as given arrives as
        // the failure `Simplex.uncertifiedInfeasibility`: it is read as the "infeasible" it
        // was. The second solve has no presolve, so this happens at most once.
        func certifiedOnTheOriginal(reducedEnded status: SolveStatus) async throws -> InteriorPointAnalysis? {
            let ended = status == .numericalFailure(Simplex.uncertifiedInfeasibility) ? .infeasible : status
            guard let text = Simplex.certificateSolve(after: pre, reducedStatus: ended) else { return nil }
            warnings.append(text)
            await sink.warn(text)
            return try await solve(
                problem, context: context, sink: sink, started: started, withoutPresolve: true, warnings: warnings)
        }
''','''        // Specification v0.2 §7.5: where a rule of the presolve beyond v0.1 fired and the
        // reduced problem ended infeasible, unbounded, or so that neither can be told, the
        // claim needs its proof on the problem as given. `claim` is the crossover's record,
        // mapped back, and `run` its run on the reduced problem: where the ray proves the claim
        // there beyond the tolerances (`Simplex.mappedCertificate`), `claim` is the answer. Where
        // it does not, or there is none (the iterations' "infeasible or unbounded" without
        // crossover), the problem as given is solved again without
        // presolve, through the path of the ray check above, and that run's answer and
        // certificate (the ray of its crossover) are the answer, with one warning. The
        // decision is `Simplex.certificateSolve`, the same function the simplex asks; `nil`
        // here means that the caller goes on with what it has: no proof was due, the claim is
        // proved, or it passes the engine's checks and the second solve ended without an answer,
        // which a warning then says. `status` is what the run on the reduced problem ended
        // as. The crossover's record is postsolved, and an "infeasible" of the
        // reduced run whose ray did not pass the check on the problem as given arrives as
        // the failure `Simplex.uncertifiedInfeasibility`: it is read as the "infeasible" it
        // was. The second solve has no presolve, so this happens at most once.
        var eventsOfTheSecondSolve: [DefenseEvent] = []
        func certifiedOnTheOriginal(
            reducedEnded status: SolveStatus, claim: SimplexAnalysis? = nil, by run: SimplexOutcome? = nil
        ) async throws -> InteriorPointAnalysis? {
            let ended = status == .numericalFailure(Simplex.uncertifiedInfeasibility) ? .infeasible : status
            guard let text = Simplex.certificateSolve(after: pre, reducedStatus: ended) else { return nil }
            var certificate = Simplex.MappedCertificate.fails
            if let claim, let run {
                certificate = crossoverSimplex.mappedCertificate(of: claim, by: run, presolve: pre, on: original)
            }
            if certificate == .proves { return nil }
            warnings.append(text)
            await sink.warn(text)
            let second = try await solve(
                problem, context: context, sink: sink, started: started, withoutPresolve: true, warnings: warnings)
            guard certificate == .passes, case .noSolution = second.status else { return second }
            let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: second.status)
            warnings = second.warnings + [note]
            eventsOfTheSecondSolve = second.defenses
            await sink.warn(note)
            return nil
        }
''')
sub(G,'''            if let again = try await certifiedOnTheOriginal(reducedEnded: finished.status) { return again }
''','''            if let again = try await certifiedOnTheOriginal(
                reducedEnded: finished.status, claim: finished, by: reducedRun) {
                return again
            }
''')
sub(G,'''            base.warnings = warnings + finished.warnings.filter { !warnings.contains($0) }
''','''            base.warnings = warnings + finished.warnings.filter { !warnings.contains($0) }
            base.defenses += eventsOfTheSecondSolve
''')
sub(G,'''        if let again = try await certifiedOnTheOriginal(reducedEnded: crossed.status) { return again }
''','''        if let again = try await certifiedOnTheOriginal(reducedEnded: crossed.status, claim: crossed, by: reducedRun) {
            return again
        }
''')
