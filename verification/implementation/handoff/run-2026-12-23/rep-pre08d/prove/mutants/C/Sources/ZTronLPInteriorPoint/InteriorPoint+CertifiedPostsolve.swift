// The certified postsolve of the interior point (specification v0.2 §13.1, defense D1, step
// DEF-01.6): the measure of step DEF-01.3 and the repair of step DEF-01.4, as the simplex has
// them (`Simplex.certifiedAfterPostsolve`), for the answers of `InteriorPoint.solve`. After them, as there,
// what the presolve's forcing rows gave up (§13.17 item 101; `Simplex.withWhatForcingRowsGaveUp`).

import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

extension InteriorPoint {
    /// What an optimal answer violates on `original`, the problem as given, at `tolerances`;
    /// `nil` where it holds, and for an answer that is not optimal or has no point or duals.
    ///
    /// A crossover vertex, the answer whose point and duals are those of an optimal
    /// `crossover`, is measured with its basis: the four parts of
    /// `CompiledLP.optimalityViolation`. So is the point of a model that presolve solved
    /// alone, with the `basis` that `Presolve.expandBasis` gives it, as in `Simplex.solve`.
    /// Any other point (the interior point of `crossover: .none`, the interior point returned
    /// beside a crossover that did not end optimal) has no basis and is measured by the primal
    /// and the dual part only. For the dual part every column and row is read at
    /// the bounds it has: a reduced cost is of the wrong sign where it is positive without a
    /// lower bound or negative without an upper one, and not 0 on a free column or row.
    /// Complementarity and the count of basic entries are not asked of such a point: an
    /// interior point rests on no bound. (Measured before the step on 60 planted and 13
    /// netlib instances: an interior point reaches at most 0.035 of the primal limit and
    /// 0.002 of the dual one, a crossover vertex 2e-5.) `quotients` are the presolve's, which
    /// the measure takes back, as in `Simplex.postsolveViolation`, and `carried` what the vertex
    /// of the reduced problem missed: a vertex is asked for the rest alone.
    package static func postsolveViolation(
        of answer: InteriorPointAnalysis, on original: CompiledLP, tolerances: Tolerances,
        quotients: PostsolveQuotients? = nil, carried: CarriedMisses? = nil, basis: Basis? = nil
    ) -> OptimalityViolation? {
        guard case .optimal = answer.status, let x = answer.primal, let dual = answer.dual else { return nil }
        if let vertex = answer.crossover, vertex.status == .optimal, vertex.primal == x, vertex.dual == dual {
            return Simplex.postsolveViolation(
                of: vertex, on: original, tolerances: tolerances, quotients: quotients, carried: carried)
        }
        let flip: Double = original.sense == .maximize ? -1 : 1
        let y = dual.map { flip * $0 }
        if let basis, y.count == original.m {
            return original.optimalityViolation(
                x: x, y: y, d: original.reducedCosts(forDuals: y), status: basis.status, tolerances: tolerances,
                quotients: quotients)
        }
        func byBounds(_ lower: Double, _ upper: Double) -> BasisStatus {
            switch (lower.isFinite, upper.isFinite) {
            case (true, true): return .fixed
            case (true, false): return .atLower
            case (false, true): return .atUpper
            case (false, false): return .free
            }
        }
        var status: [BasisStatus] = []
        status.reserveCapacity(original.n + original.m)
        for j in 0..<original.n { status.append(byBounds(original.xl[j], original.xu[j])) }
        for i in 0..<original.m { status.append(byBounds(original.rl[i], original.ru[i])) }
        guard y.count == original.m,
              let parts = original.optimalityViolation(
                  x: x, y: y, d: original.reducedCosts(forDuals: y), status: status, tolerances: tolerances,
                  quotients: quotients),
              parts.primal > 0 || parts.dual > 0
        else { return nil }
        return OptimalityViolation(primal: parts.primal, dual: parts.dual)
    }

    /// The warning of a solve whose postsolved answer did not hold on the problem as given
    /// and was replaced by the dual simplex's.
    package static func postsolveRepairedWarning(_ violation: OptimalityViolation) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(Simplex.described(violation))): the problem was solved again by the dual simplex without presolve, "
            + "from the point of that answer, and the answer is that run's"
    }

    /// The warning of a solve whose postsolved answer did not hold on the problem as given
    /// and is returned all the same, because the dual simplex, which ended `ending`, gave
    /// nothing better.
    package static func postsolveKeptWarning(_ violation: OptimalityViolation, repairEnded ending: String) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(Simplex.described(violation))): the problem was solved again by the dual simplex without presolve, "
            + "from the point of that answer, and that run ended \(ending), which is no better; the answer is the "
            + "postsolve's, as it was"
    }

    /// The warning of a solve whose postsolved answer missed the problem as given by more than
    /// `Simplex.nearMissFactor` times the tolerances, and whose second solve, which ended
    /// `ending`, gave no answer that holds either: the solve ends as that one did, `answer` in
    /// words.
    package static func postsolveRefusedWarning(
        _ violation: OptimalityViolation, repairEnded ending: String, answer: String
    ) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(Simplex.described(violation))), by more than \(Simplex.nearMissFactor) times the tolerances, and is not "
            + "returned: the problem was solved again by the dual simplex without presolve, from the point of that "
            + "answer, and that run ended \(ending); \(answer)"
    }

    /// Whether `second`, a solve of `original` without presolve, ended in a claim that its
    /// certificate proves there: "infeasible" by its dual ray or the negative of it, or, where
    /// it gave none, by a crossed bound; "unbounded" by its primal ray.
    func provesItsClaim(_ second: SimplexAnalysis, on original: CompiledLP) -> Bool {
        switch second.status {
        case .infeasible:
            guard let ray = second.dualRay else {
                return original.firstCrossedBound(tolerance: tolerances.primalFeasibility) != nil
            }
            return original.farkasCheck(ray).certifies || original.farkasCheck(ray.map { -$0 }).certifies
        case .unbounded:
            guard let ray = second.primalRay else { return false }
            return original.provingRay(from: ray, tolerance: tolerances.dualFeasibility) != nil
        default:
            return false
        }
    }

    /// The record of `second` where neither answer is taken: its limit or its failure, and the
    /// failure of an answer that is not near or of a claim that nothing proves.
    private static func recordWithoutAnAnswer(_ second: SimplexAnalysis) -> SolveRecord {
        let reason: String
        switch second.status {
        case .optimal: reason = Simplex.noPostsolvedAnswerHolds
        case .infeasible: reason = Simplex.uncertifiedInfeasibility
        case .unbounded: reason = Simplex.unverifiedRay
        default: return InteriorPoint.answer(forCrossover: second.base).record
        }
        return SolveRecord(status: .numericalFailure(reason), warnings: second.warnings, defenses: second.defenses)
    }

    /// `answer`, what this solve would return, as the measure and the repair of the certified postsolve leave it
    /// (`certifiedByTheMeasure`), and asked for what the presolve's forcing rows gave up
    /// (`withWhatForcingRowsGaveUp`): what holds by the measure can be short of the optimum by that.
    func certifiedAfterPostsolve(
        _ answer: InteriorPointAnalysis, basis: Basis? = nil, reducedRun: SimplexOutcome? = nil,
        presolve pre: Presolve, on original: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64
    ) async throws -> InteriorPointAnalysis {
        let certified = try await certifiedByTheMeasure(
            answer, basis: basis, reducedRun: reducedRun, presolve: pre, on: original, context: context, sink: sink,
            started: started)
        return try await withWhatForcingRowsGaveUp(
            certified, expanded: answer, basis: basis, presolve: pre, on: original, context: context, sink: sink,
            started: started)
    }

    /// `answer`, with the optimum that the presolve's forcing rows gave up where there is one, as
    /// `Simplex.withWhatForcingRowsGaveUp` asks for it: only an optimal answer that is still the postsolve's,
    /// `expanded`, and whose duals leave more open than the checker allows an objective
    /// (`Presolve.floorOfForcedRows(at:duals:)`). `original` is then solved again by the dual simplex at this
    /// solve's tolerances, in the time that it has left.
    ///
    /// Where there is a vertex, the crossover's or that of a model which presolve solved alone (`basis`), the run
    /// starts from its basis and without presolve. An answer without one is no start for that: a run that has
    /// to make a basis from the point ends where the tolerance on these rows lets it, on the finding's rows at
    /// five times what their slack is worth. There the simplex starts from `.primalPoint` with its own
    /// presolve, which takes it to a vertex, and asks this question again itself.
    ///
    /// Its answer is taken where it is the better one (`Simplex.endingShortOf`), and is then this one's
    /// `crossover`, beside the iteration figures of the interior point; `answer` stands as it is in every other
    /// case. Either way the record has one warning and one `.postsolveRepaired` event of this step, beside
    /// those of the run it took.
    private func withWhatForcingRowsGaveUp(
        _ answer: InteriorPointAnalysis, expanded: InteriorPointAnalysis, basis: Basis?, presolve pre: Presolve,
        on original: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64
    ) async throws -> InteriorPointAnalysis {
        guard case .optimal = answer.status, let x = answer.primal, let y = answer.dual, x == expanded.primal,
            y == expanded.dual, let floor = pre.floorOfForcedRows(at: x, duals: y)
        else { return answer }
        if x.count >= 0 { return answer }
        let original = original.withoutScaleFactors
        var vertex = basis
        if let crossed = answer.crossover, crossed.status == .optimal, crossed.primal == x { vertex = crossed.basis }
        var nested = context.nested()
        nested.warmStart = vertex.map { WarmStart.incremental(parent: $0, changes: []) } ?? .primalPoint(x)
        nested.timeLimit = context.timeLimit.map { Swift.max(0, $0 - secondsSince(started)) }
        let second = try await Simplex(.dual, presolve: vertex == nil, tolerances: tolerances)
            .solve(original, context: nested)

        let ending = Simplex.endingShortOf(floor, second, after: x, on: original)
        let (objective, open) = (original.objective(at: x), original.reportedObjective(floor))
        let text = Simplex.forcedRowsWarning(
            objective: objective, floor: open,
            by: vertex == nil
                ? "by the dual simplex, from the point of that answer"
                : "by the dual simplex without presolve, from the basis of that answer",
            repairEnded: ending)
        var log = DefenseLog()
        log.record(
            .postsolveRepaired,
            Simplex.forcedRowsEvent(
                objective: objective, floor: open, firedRules: pre.statistics.firedRules, repairEnded: ending))
        await sink.warn(text)

        var base = ending == nil ? second.base : answer.base
        base.warnings = answer.warnings + [text]
        base.defenses = answer.defenses
        if ending == nil {
            base.warnings += second.warnings.filter { !answer.warnings.contains($0) }
            base.defenses += second.defenses
        }
        base.warnings += log.warnings
        base.defenses += log.events
        base.seconds = secondsSince(started)
        var result = InteriorPointAnalysis(
            base: base, iterations: answer.iterations, finalMu: answer.finalMu,
            primalResidual: answer.primalResidual, dualResidual: answer.dualResidual,
            crossover: ending == nil ? second : answer.crossover)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        return result
    }

    /// The measure and the repair of an answer of this solve. `answer` is what the solve
    /// would return, `basis` the basis of a model that presolve solved alone, and `pre` the
    /// presolve.
    ///
    /// An answer that is not optimal, or of a solve whose presolve recorded no step, is not
    /// measured and comes back as it is. A problem that arrived with scale factors of its own
    /// is measured, and solved again, in its own numbers (`withoutScaleFactors`), which are the
    /// numbers of an answer that came through a presolve. An optimal answer is measured once
    /// (`postsolveViolation`), and one that holds comes back as it is, counted. So does a vertex
    /// that misses nothing but what `reducedRun`, the crossover's answer of the reduced problem it
    /// was expanded from, missed there already (`Presolve.carriedMisses`), as in
    /// `Simplex.certifiedAfterPostsolve`. For any other, `original` is solved again by
    /// `Simplex(.dual, presolve: false)` at this solve's tolerances from `.primalPoint` of
    /// the answer's point, in the time this solve has left.
    ///
    /// The table of §4.2 decides, as there:
    /// - The second answer is optimal and holds, measured with its basis, or is a claim whose
    ///   certificate passes its check on `original`: that is the answer.
    /// - Any other, and the first answer is near: it is the answer, as it was, except beside an
    ///   "unbounded" that nothing proves and that it leaves open
    ///   (`CompiledLP.leavesUnboundedOpen`), where the solve ends in the failure of that claim.
    /// - Any other, and the first answer is not near: the solve ends as the second one did,
    ///   optimal if its answer is near, at its limit or in a failure (`recordWithoutAnAnswer`).
    ///
    /// Before the last, and before an optimal second answer whose point the checker's rule
    /// refuses, comes the first answer that holds by that rule (`Simplex.holdsByTheCheck`), with a
    /// warning that says both.
    ///
    /// Where the first answer is not kept the second solve is this one's `crossover`, which has
    /// the vertex or the ray, beside the iteration figures of the interior point. Each way the
    /// record gets one warning and one `.postsolveRepaired` event that names the rules that
    /// fired, and `postsolveRepairs` is 1.
    private func certifiedByTheMeasure(
        _ answer: InteriorPointAnalysis, basis: Basis?, reducedRun: SimplexOutcome?,
        presolve pre: Presolve, on original: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64
    ) async throws -> InteriorPointAnalysis {
        var first = answer
        guard !pre.isIdentityMapping, case .optimal = answer.status, let point = answer.primal, let dual = answer.dual
        else { return answer }
        let original = original.withoutScaleFactors
        first.postsolveChecks = 1
        func missed(_ tolerances: Tolerances, beside carried: CarriedMisses? = nil) -> OptimalityViolation? {
            Self.postsolveViolation(
                of: answer, on: original, tolerances: tolerances, quotients: pre.postsolveQuotients, carried: carried,
                basis: basis)
        }
        guard let violation = missed(tolerances) else { return first }
        if let reducedRun, let vertex = answer.crossover, vertex.status == .optimal, vertex.primal == point,
           vertex.dual == dual,
           let carried = pre.carriedMisses(
               x: reducedRun.x, y: reducedRun.y, status: reducedRun.basis.status, tolerances: tolerances),
           missed(tolerances, beside: carried) == nil {
            first.postsolveViolation = violation
            return first
        }
        let near = Simplex.nearTolerances(tolerances)
        let firstIsNear = missed(near)?.isOfTheCountAlone ?? true

        var nested = context.nested()
        nested.warmStart = .primalPoint(point)
        nested.timeLimit = context.timeLimit.map { Swift.max(0, $0 - secondsSince(started)) }
        let second = try await Simplex(.dual, presolve: false, tolerances: tolerances).solve(original, context: nested)
        // No postsolve made this answer: it has no quotients, and is asked by the same measure.
        func ownViolation(_ tolerances: Tolerances) -> OptimalityViolation? {
            Simplex.postsolveViolation(of: second, on: original, tolerances: tolerances, quotients: PostsolveQuotients())
        }
        let own = ownViolation(tolerances)
        let proved = provesItsClaim(second, on: original)
        let repaired = proved || (second.status == .optimal && own == nil)
        let y = dual.map { original.sense == .maximize ? -$0 : $0 }
        let open = firstIsNear && !proved && Simplex.claimsUnbounded(second.status)
            && original.leavesUnboundedOpen(x: point, y: y, d: original.reducedCosts(forDuals: y), tolerances: tolerances)
        let tableKeeps = !repaired && firstIsNear && !open
        // An answer of the second solve is one only where the checker's rule accepts its point, if
        // the first answer holds by that rule.
        var miss = 0.0
        var answered = proved
        if !proved, !tableKeeps, second.status == .optimal, repaired || (ownViolation(near)?.isOfTheCountAlone ?? true) {
            miss = Simplex.missBeyondTheCheck(second.primal ?? [], on: original)
            answered = miss == 0
        }
        let stands = !tableKeeps && !answered
            && Simplex.holdsByTheCheck(x: point, y: y, on: original, tolerances: tolerances)
        let kept = tableKeeps || stands

        let ending = own.map { "\(second.status) with \(Simplex.described($0)) of its own" } ?? "\(second.status)"
        let text: String
        let taken: String
        var base: SolveRecord
        if stands {
            text = Simplex.postsolveStandsWarning(
                violation, by: "by the dual simplex without presolve, from the point of that answer",
                repairEnded: miss > 0 ? Simplex.endingBeyondTheCheck(miss) : ending)
            taken = "the postsolved answer was kept, which holds by the checker's rule"
            base = answer.base
        } else if repaired {
            text = Self.postsolveRepairedWarning(violation)
            taken = "the second solve's answer was taken"
            base = second.base
        } else if kept {
            text = Self.postsolveKeptWarning(violation, repairEnded: ending)
            taken = "the postsolved answer was kept"
            base = answer.base
        } else if open {
            text = Simplex.unboundedLeftOpenWarning(
                Simplex.described(violation), by: "the dual simplex, asked again without presolve,")
            taken = "neither answer was taken"
            base = Self.recordWithoutAnAnswer(second)
        } else if second.status == .optimal, ownViolation(near)?.isOfTheCountAlone ?? true {
            text = Self.postsolveRefusedWarning(
                violation, repairEnded: ending, answer: "the answer is that run's, which misses by less")
            taken = "the second solve's answer was taken, which is near"
            base = second.base
        } else {
            text = Self.postsolveRefusedWarning(violation, repairEnded: ending, answer: "there is no answer that holds")
            taken = "neither answer was taken"
            base = Self.recordWithoutAnAnswer(second)
        }

        var log = DefenseLog()
        log.record(
            .postsolveRepaired,
            "presolve rules that fired: \(pre.statistics.firedRules); the postsolved answer left "
                + "\(Simplex.described(violation)); \(taken)")
        await sink.warn(text)

        if !kept {
            base.warnings = answer.warnings + [text] + second.warnings.filter { !answer.warnings.contains($0) }
            base.defenses = answer.defenses + second.defenses
        } else {
            base.warnings.append(text)
        }
        base.warnings += log.warnings
        base.defenses += log.events
        base.seconds = secondsSince(started)
        var result = InteriorPointAnalysis(
            base: base, iterations: answer.iterations, finalMu: answer.finalMu,
            primalResidual: answer.primalResidual, dualResidual: answer.dualResidual,
            crossover: kept ? answer.crossover : second)
        result.postsolveChecks = 1
        result.postsolveViolation = violation
        result.postsolveRepairs = 1
        return result
    }
}
