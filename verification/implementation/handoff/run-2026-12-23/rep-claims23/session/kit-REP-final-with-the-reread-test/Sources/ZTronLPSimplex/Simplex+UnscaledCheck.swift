// The answer of a scaled run, measured on the problem that was scaled (finding B1-02).

import ZTronLPCore
import ZTronLPNumerics

extension Simplex {
    /// What an answer violates on the unscaled problem beyond the tolerances; both absolute.
    package struct UnscaledViolation: Sendable, Equatable {
        /// The largest excess over a column bound or a row bound.
        package var primal: Double
        /// The largest reduced cost of the wrong sign at a nonbasic column or row.
        package var dual: Double

        package init(primal: Double, dual: Double) {
            self.primal = primal
            self.dual = dual
        }
    }

    /// Measures an optimal outcome, its unscaled values and its basis, on `lp`, the problem
    /// before scaling. `nil` when every bound and every reduced-cost sign holds.
    ///
    /// A violation counts when it exceeds the feasibility tolerance times max(1, t), where t
    /// is the sum of the magnitudes of the terms the quantity is computed from: |x_j| for a
    /// column bound, the sum of |a_ij x_j| for a row, |c_j| plus the sum of |a_ij y_i| for a
    /// column's reduced cost, |y_i| for a row's. So the tolerance is absolute for quantities
    /// of size up to 1, as documented, and relative beyond, where an absolute 1e-7 lies below
    /// rounding. The sign rule is the engine's (`SimplexEngine.dualInfeasibility`): at its
    /// lower bound a reduced cost must not be negative, at its upper bound not positive, on a
    /// free nonbasic column it must vanish; basic and fixed columns have none.
    ///
    /// An answer with a value that is not finite violates everything. An outcome whose arrays
    /// do not fit `lp` is not an answer to it and is not measured.
    ///
    /// `Simplex.solve` measures its scaled run's answer with it, and so does the interior
    /// point's crossover (`InteriorPoint.runCrossover`), whose engine also works on a scaled copy
    /// of the presolved problem.
    package static func unscaledViolation(
        of outcome: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances
    ) -> UnscaledViolation? {
        // The measure is `CompiledLP.optimalityViolation`'s since step DEF-01.1: its primal
        // and its dual part. Its two basis tests are not read here: a scaled run's answer
        // is asked what it asked before.
        guard
            let measured = lp.optimalityViolation(
                x: outcome.x, y: outcome.y, d: outcome.d, status: outcome.basis.status, tolerances: tolerances),
            measured.primal > 0 || measured.dual > 0
        else { return nil }
        return UnscaledViolation(primal: measured.primal, dual: measured.dual)
    }

    /// How many times the tolerances an answer may miss on the problem as given and still be
    /// returned as optimal, with a warning (specification v0.2 §4.2, §4.9).
    ///
    /// **A choice, and potentially a problematic one** (the owner's decision of 2026-12-06;
    /// §13.17 of the specification). It bounds the violation of what is returned as optimal,
    /// not its distance from the optimum, and it can be wrong both ways. An answer within it
    /// can be far from the optimum: the distance is the violation of a reduced cost times how
    /// far its column can still move (`KeptAnswerTests.theLimitKeepsAnAnswerFarFromTheOptimum`:
    /// 5 tolerances, 500 above the optimum). An answer beyond it can be as good as the optimum
    /// (`theLimitRefusesAnAnswerCloseToTheOptimum`: 100 tolerances, 1e-8 above it). The number
    /// is one decade. The answer the rule was written for, the scaled run's of `supportcase35`,
    /// misses by 2.384 tolerances, and it is no optimum: that problem is unbounded, as the second
    /// run had claimed. So beside an "unbounded" that nothing proves a near answer is kept only
    /// where it does not leave that open (`CompiledLP.leavesUnboundedOpen`).
    package static let nearMissFactor = SimplexConstants.nearMissFactor

    /// Whether `outcome`, an optimal answer, is near on `lp`, the problem before scaling: it
    /// violates nothing at `nearMissFactor` times the feasibility tolerances. The measure is
    /// `unscaledViolation`'s, asked again: an excess within ten times its allowance is one
    /// within the allowance of ten times the tolerance
    /// (`verification/lean/UnscaledResolve.lean`, `a3_near_iff_clean_scaled`). An answer that
    /// holds is near, and one with a value that is not finite is not. An outcome whose arrays
    /// do not fit `lp` is not measured, as there, and counts as holding.
    package static func isNear(_ outcome: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances) -> Bool {
        unscaledViolation(of: outcome, on: lp, tolerances: nearTolerances(tolerances)) == nil
    }

    /// The tolerances at which a near answer violates nothing: `nearMissFactor` times
    /// `tolerances`.
    package static func nearTolerances(_ tolerances: Tolerances) -> Tolerances {
        var relaxed = tolerances
        relaxed.primalFeasibility *= nearMissFactor
        relaxed.dualFeasibility *= nearMissFactor
        return relaxed
    }

    /// What an optimal answer that came through the presolve's postsolve violates on
    /// `original`, the problem as given (specification v0.2 §13.1, step DEF-01.3): the
    /// measure of `CompiledLP.optimalityViolation`, all four parts, at `tolerances`, of the
    /// record's point, its duals and reduced costs put back into the minimization form (the
    /// record has them in the model's own sense) and the statuses of its basis. `nil` when
    /// the answer holds, and for a record without a point or without duals, which is not
    /// measured. With `quotients`, the presolve's (`Presolve.postsolveQuotients`), the measure
    /// takes back what is rounding (`MeasuredAnswer.takeBack`); without them the answer is
    /// measured as it stands. With `carried`, what the reduced answer missed
    /// (`Presolve.carriedMisses`), it is asked for what the postsolve added alone.
    package static func postsolveViolation(
        of analysis: SimplexAnalysis, on original: CompiledLP, tolerances: Tolerances,
        quotients: PostsolveQuotients? = nil, carried: CarriedMisses? = nil
    ) -> OptimalityViolation? {
        guard let x = analysis.primal, let dual = analysis.dual, let reducedCosts = analysis.reducedCosts else {
            return nil
        }
        let flip: Double = original.sense == .maximize ? -1 : 1
        return original.optimalityViolation(
            x: x, y: dual.map { flip * $0 }, d: reducedCosts.map { flip * $0 }, status: analysis.basis.status,
            tolerances: tolerances, quotients: quotients, carried: carried)
    }

    /// `analysis`, the answer of a solve whose presolve was `pre`, with the measure of step
    /// DEF-01.3 taken and counted (specification v0.2 §13.1, defense D1): `.optimal` is a
    /// claim about the problem as given, and what is returned came through the presolve's
    /// postsolve, so the expanded point, duals, reduced costs and basis are measured on
    /// `original`, once (`postsolveViolation(of:on:tolerances:)`), and `postsolveChecks` is 1.
    ///
    /// Not measured, and returned as it is: an answer that is not `.optimal`; the answer of
    /// an identity presolve, which expanded nothing (a solve with `presolve: false`, and the
    /// second solve without presolve that answers for a refused record or certificate). A
    /// problem that arrives with scale factors of its own is measured in its own numbers,
    /// which are the numbers of an answer that came through a presolve. Nothing is changed in
    /// the answer.
    func measuredAfterPostsolve(
        _ analysis: SimplexAnalysis, presolve pre: Presolve, on original: CompiledLP
    ) -> SimplexAnalysis {
        guard !pre.isIdentityMapping, case .optimal = analysis.status else { return analysis }
        var measured = analysis
        measured.postsolveChecks = 1
        measured.postsolveViolation = Self.postsolveViolation(
            of: analysis, on: original, tolerances: tolerances, quotients: pre.postsolveQuotients)
        return measured
    }

    /// "a bound exceeded by …, …": the four parts of a violation, in words.
    package static func described(_ violation: OptimalityViolation) -> String {
        "a bound exceeded by \(violation.primal), a reduced cost of the wrong sign by \(violation.dual), a reduced "
            + "cost of \(violation.complementarity) off its bound, \(violation.basicCount) basic entries beyond one "
            + "per row"
    }

    /// The warning of a solve whose postsolved answer did not hold on the problem as given
    /// and was replaced by the answer of the second solve (step DEF-01.4).
    package static func postsolveRepairedWarning(_ violation: OptimalityViolation) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(described(violation))): the problem was solved again without presolve, from the basis of that "
            + "answer, and the answer is that run's"
    }

    /// The warning of a solve whose postsolved answer did not hold on the problem as given
    /// and is returned all the same, because the second solve, which ended `ending`, gave
    /// nothing better (step DEF-01.4).
    package static func postsolveKeptWarning(_ violation: OptimalityViolation, repairEnded ending: String) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(described(violation))): the problem was solved again without presolve, from the basis of that "
            + "answer, and that run ended \(ending), which is no better; the answer is the postsolve's, as it was"
    }

    /// The warning of a solve whose postsolved answer missed the problem as given by more than
    /// `nearMissFactor` times the tolerances, and whose second solve, which ended `ending`,
    /// gave no answer that holds either: the solve ends as that run did, `answer` in words.
    package static func postsolveRefusedWarning(
        _ violation: OptimalityViolation, repairEnded ending: String, answer: String
    ) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(described(violation))), by more than \(nearMissFactor) times the tolerances, and is not returned: the "
            + "problem was solved again without presolve, from the basis of that answer, and that run ended \(ending); "
            + answer
    }

    /// The warning of a solve whose postsolved answer missed the problem as given by more than
    /// `nearMissFactor` times the tolerances and is returned all the same: the second solve, by
    /// `solver`, ended `ending`, and the answer holds by the checker's rule (`holdsByTheCheck`).
    package static func postsolveStandsWarning(
        _ violation: OptimalityViolation, by solver: String = "without presolve, from the basis of that answer",
        repairEnded ending: String
    ) -> String {
        "the answer that the presolve's postsolve returned does not hold on the problem as given "
            + "(\(described(violation))): the problem was solved again \(solver), and that run ended \(ending); the "
            + "answer is the postsolve's, as it was, because its point meets every bound and every row to "
            + "\(SimplexConstants.checkTolerance) of the bound and its duals prove its objective to as much"
    }

    /// How the second solve ended where its point is refused by the checker's rule, by `miss`.
    package static func endingBeyondTheCheck(_ miss: Double) -> String {
        "optimal at a point \(miss) further beyond a bound or a row than \(SimplexConstants.checkTolerance) of the bound"
    }

    /// How much further beyond a bound of a column or a row of `lp` the point `x` lies, at the
    /// worst place, than the checker of specification v0.2 §13.4 allows: `checkTolerance` times
    /// max(1, |bound|). 0 where the checker accepts it, infinite for a point that does not fit or
    /// is not finite. The allowance does not grow with the terms of a row, as the measure's does,
    /// so a point that holds by the measure can be refused here. O(stored entries + rows + columns).
    package static func missBeyondTheCheck(_ x: [Double], on lp: CompiledLP) -> Double {
        guard x.count == lp.n, x.allSatisfy(\.isFinite) else { return .infinity }
        let activity = lp.a.multiply(x)
        guard activity.allSatisfy(\.isFinite) else { return .infinity }
        func beyond(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
            let below = lower - value - SimplexConstants.checkTolerance * Swift.max(1, Swift.abs(lower))
            let above = value - upper - SimplexConstants.checkTolerance * Swift.max(1, Swift.abs(upper))
            return Swift.max(below, above)
        }
        var worst = 0.0
        for j in 0..<lp.n { worst = Swift.max(worst, beyond(x[j], lp.xl[j], lp.xu[j])) }
        for i in 0..<lp.m { worst = Swift.max(worst, beyond(activity[i], lp.rl[i], lp.ru[i])) }
        return worst
    }

    /// Whether the answer `x`, `y` of `lp`, in the minimization form, holds by a rule that reads
    /// neither a basis nor a status nor the measure: the checker accepts its point
    /// (`missBeyondTheCheck`), and its duals prove its objective. By weak duality the duals put a
    /// floor under the objective of every point (`CompiledLP.dualBound`), and where that is within
    /// `checkTolerance` times max(1, |objective|) of the point's, no point is better by more
    /// (`a_floor_close_to_the_objective_proves_it` in `verification/lean/CarriedMiss.lean`). Duals
    /// with a sign turned put the floor far below, or none.
    ///
    /// Two floors have to say so. `dualBound(y:tolerance:)` is none where a multiplier beyond the
    /// tolerance leans on a bound that is not there, and leaves out what one within it is worth: on
    /// rows with large terms that can be more than the objective, and such a floor is no floor.
    /// `dualBound(y:near:missing:)` leaves nothing out, and holds for every point no farther out than
    /// `x`, or than 1.
    package static func holdsByTheCheck(
        x: [Double], y: [Double], on lp: CompiledLP, tolerances: Tolerances
    ) -> Bool {
        guard missBeyondTheCheck(x, on: lp) == 0,
            let within = lp.dualBound(y: y, tolerance: tolerances.dualFeasibility)?.bound,
            let whole = lp.dualBound(
                y: y, near: x, missing: MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds))
        else { return false }
        let objective = lp.internalObjective(at: x)
        return objective - Swift.min(within, whole)
            <= SimplexConstants.checkTolerance * Swift.max(1, Swift.abs(objective))
    }

    /// The status reason of a solve whose postsolved answer and whose second solve both miss
    /// the problem as given by more than `nearMissFactor` times the tolerances (§4.2, §13.1).
    package static let noPostsolvedAnswerHolds =
        "neither the answer of the presolve's postsolve nor the run without presolve holds on the problem as given"

    /// The numerical failure of an audited solve whose postsolve has a faulty step (step
    /// DEF-01.8): the step's index among the `count` recorded steps, its rule, and what the
    /// answer violates on the problem before the step.
    package static func faultyPostsolveStep(_ faulty: Presolve.FaultyStep, of count: Int) -> String {
        "the presolve audit: the postsolve of step \(faulty.index) of \(count) (rule \(faulty.rule.name)) returns an "
            + "answer that does not hold on the problem before that step (\(described(faulty.violation)))"
    }

    /// How a second solve that gave no answer of its own ended, in the words of the warning.
    static func repairEnding(of second: SimplexOutcome, own: OptimalityViolation?) -> String {
        switch second.status {
        case .optimal: return own.map { "optimal with \(described($0)) of its own" } ?? "optimal"
        case .infeasible: return "infeasible without a certificate that holds on the problem as given"
        case .unbounded: return "unbounded without a ray that holds on the problem as given"
        case .cutoff: return "at the cutoff"
        case .iterationLimit: return "at its iteration limit"
        case .stopped: return "on a stop signal"
        case .numericalFailure(let reason): return "in a numerical failure (\(reason))"
        }
    }

    /// Whether what the reduced answer violates on the reduced problem, `carried`, accounts for
    /// what the expanded answer violates, `violation`: part by part at most
    /// `carriedMissFactor` times as much, so that the postsolve added no more than was there
    /// (`beyond_the_carried_part` in `verification/lean/PostsolveQuotients.lean`). A reduced
    /// cost off its bound is held against the reduced answer's wrong sign, which shows in both
    /// parts: §4.2 reads no other, and said nothing of it. A count that is off is accounted
    /// for by nothing.
    static func accounts(_ carried: OptimalityViolation, for violation: OptimalityViolation) -> Bool {
        let factor = SimplexConstants.carriedMissFactor
        return violation.basicCount == 0 && violation.primal <= factor * carried.primal
            && violation.dual <= factor * carried.dual && violation.complementarity <= factor * carried.dual
    }

    /// What `second`, the answer of the run without presolve, violates on `original`, by the
    /// measure the postsolved answer is asked by. No postsolve made it, so it has no quotients;
    /// the dual that rounding left on a basic row is taken back in it too.
    static func ownViolation(
        of second: SimplexOutcome, on original: CompiledLP, tolerances: Tolerances
    ) -> OptimalityViolation? {
        original.optimalityViolation(
            x: second.x, y: second.y, d: second.d, status: second.basis.status, tolerances: tolerances,
            quotients: PostsolveQuotients())
    }

    /// `second`, a run on `original` that a limit or a stop signal ended, as the optimal outcome
    /// it is where its point, its multipliers and its basis hold by the whole measure; `nil`
    /// where they do not. The run did not get to say so, and the measure is what proves it
    /// (`objective_gap` in `verification/lean/CutoffSigns.lean`).
    static func optimalAtItsLimit(
        _ second: SimplexOutcome, on original: CompiledLP, tolerances: Tolerances
    ) -> SimplexOutcome? {
        // The measure says `nil` of arrays that do not fit, too.
        guard second.x.count == original.n, second.y.count == original.m,
            second.basis.status.count == original.n + original.m
        else { return nil }
        var optimal = second
        optimal.status = .optimal
        optimal.d = original.reducedCosts(forDuals: second.y)
        optimal.primalFeasible = true
        optimal.dualFeasible = true
        // A run that ends optimal names its fixed columns and rows so, and this one did not end.
        for j in 0..<original.n where second.basis.status[j] != .basic && original.xl[j] == original.xu[j] {
            optimal.basis.status[j] = .fixed
        }
        for i in 0..<original.m where second.basis.status[original.n + i] != .basic && original.rl[i] == original.ru[i] {
            optimal.basis.status[original.n + i] = .fixed
        }
        return ownViolation(of: optimal, on: original, tolerances: tolerances) == nil ? optimal : nil
    }

    /// The measure of step DEF-01.3 and the repair of step DEF-01.4 (specification v0.2
    /// §13.1, defense D1). `analysis` is the postsolved answer of a solve whose presolve is
    /// `pre`, and `reducedRun` the engine's answer of `pre.reduced` it was expanded from
    /// (`nil` where presolve solved the model alone).
    ///
    /// An answer that holds on `original`, or that is not measured (`measuredAfterPostsolve`),
    /// comes back as it is: nothing else runs. So does one that misses nothing but what the
    /// reduced answer missed already, place by place (`Presolve.carriedMisses`, and the measure
    /// with it): the postsolve added nothing there, the reduced answer is one that §4.2 took, and a
    /// solve without presolve would be asked no more. What it leaves is in `postsolveViolation`. A
    /// near answer is let pass too where the largest miss of the reduced one accounts for it
    /// (`accounts`). Otherwise `original` is solved again without presolve, as a solve without
    /// presolve is made, scaled as this one and with §4.2's run without scaling after it where the
    /// scaled answer does not hold (and the further runs where that one leaves no answer, or one that
    /// nothing proves: `secondRunOrProvedAnswer`), from the basis of the answer and under the same deadline. An
    /// answer of a problem that arrived with scale factors is in the numbers of that problem, and
    /// everything here is done in them (`withoutScaleFactors`).
    ///
    /// The table of §4.2 decides (`resolved`). An answer is near if it violates nothing at
    /// `nearMissFactor` times the tolerances, by the whole measure; a count of basic entries
    /// that is off has no tolerance, says nothing against the point and its duals, and makes
    /// no answer far.
    /// - The second solve is optimal and holds, or ends in a claim whose certificate passes its
    ///   check on `original`: that is the answer. A run that a limit or a stop signal ended on
    ///   a point that holds is optimal too (`optimalAtItsLimit`).
    /// - Any other, and the postsolved answer is near: it is the answer, as it was, except
    ///   beside an "unbounded" that nothing proves and that it leaves open
    ///   (`CompiledLP.leavesUnboundedOpen`), where the solve ends in the failure of that
    ///   claim, as in §4.2.
    /// - Any other, and the postsolved answer is not near: the solve ends as the second one
    ///   did, optimal if its answer is near, at its limit or in its failure; in a failure
    ///   where that answer is not near either (`noPostsolvedAnswerHolds`) or where nothing
    ///   proves its claim.
    ///
    /// Before the last, and before an optimal second answer whose point the checker's rule refuses
    /// (`missBeyondTheCheck`), comes the postsolved answer that holds by that rule
    /// (`holdsByTheCheck`: its point is accepted, and its duals prove its objective): it is the
    /// answer, as it was, with a warning that says both. So a failure of the second solve takes no
    /// answer away that needs no repair, and nothing leaves as `.optimal` that is neither near nor
    /// proved by its own duals.
    ///
    /// Each way has one warning that says how the second solve ended and one
    /// `.postsolveRepaired` event that names the rules that fired, the record counts the work
    /// of both solves, and `postsolveRepairs` is 1.
    func certifiedAfterPostsolve(
        _ analysis: SimplexAnalysis, reducedRun: SimplexOutcome?, presolve pre: Presolve, on original: CompiledLP,
        context: SolveContext, sink: EventSink, started: UInt64, deadline: Deadline, warnings: [String]
    ) async throws -> SimplexAnalysis {
        // Step DEF-01.8: under the `.presolve` audit the postsolve is replayed first, one
        // step more at a time, and a step that breaks the answer ends the solve: nothing is
        // repaired, the failure names the step and its rule.
        if context.audit.contains(.presolve), case .optimal = analysis.status,
           let faulty = pre.auditedExpand(
               x: reducedRun?.x ?? [], y: reducedRun?.y ?? [], d: reducedRun?.d ?? [],
               basis: reducedRun?.basis ?? Basis(status: [], basic: []), tolerances: tolerances) {
            let text = Self.faultyPostsolveStep(faulty, of: pre.stepCount)
            await sink.warn(text)
            var base = analysis.base
            base.status = .numericalFailure(text)
            base.objectiveValue = nil
            base.bound = nil
            base.primal = nil
            base.dual = nil
            base.reducedCosts = nil
            base.violation = nil
            base.warnings.append(text)
            base.seconds = secondsSince(started)
            return SimplexAnalysis(
                base: base, method: analysis.method, basis: analysis.basis, iterations: analysis.iterations,
                phase1Iterations: analysis.phase1Iterations, refactorizations: analysis.refactorizations,
                degeneracy: analysis.degeneracy, primalRay: nil, dualRay: nil)
        }
        let measured = measuredAfterPostsolve(analysis, presolve: pre, on: original)
        guard let violation = measured.postsolveViolation else { return measured }
        let original = original.withoutScaleFactors
        let near = Self.nearTolerances(tolerances)
        let firstIsNear = Self.postsolveViolation(
            of: analysis, on: original, tolerances: near, quotients: pre.postsolveQuotients)?.isOfTheCountAlone ?? true
        if let reducedRun {
            if let carried = pre.carriedMisses(
                x: reducedRun.x, y: reducedRun.y, status: reducedRun.basis.status, tolerances: tolerances),
                Self.postsolveViolation(
                    of: analysis, on: original, tolerances: tolerances, quotients: pre.postsolveQuotients,
                    carried: carried) == nil {
                return measured
            }
            if firstIsNear, pre.reduced.scaling == nil,
               let carried = pre.reduced.optimalityViolation(
                   x: reducedRun.x, y: reducedRun.y, d: reducedRun.d, status: reducedRun.basis.status,
                   tolerances: tolerances),
               Self.accounts(carried, for: violation) {
                return measured
            }
        }

        // Stopped before the copy is made, the run is made without scaling: it loads the basis,
        // and where that stands on the optimum the answer is there (`optimalAtItsLimit`).
        let watch = WorkGate(deadline: deadline)
        let copy = Scaler.scale(original, mode: scaling, stop: { watch.pendingStop != nil })
            ?? Scaler.scale(original, mode: .none)
        var engine = self.engine(on: copy, given: original, context: context, sink: sink)
        engine.faults = SimplexFaultInjection()
        let start: WarmStart
        if case .incremental = context.warmStart {
            start = .incremental(parent: analysis.basis, changes: [])
        } else {
            start = .basis(analysis.basis)
        }
        var gate = WorkGate(deadline: deadline)
        var second = try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
        second.defenses = engine.defenseLog
        if scaling != .none, case .optimal = second.status,
           let left = Self.unscaledViolation(of: second, on: original, tolerances: tolerances) {
            let text = Self.unscaledWarning(left)
            second.warnings.append(text)
            await sink.warn(text)
            second = try await secondRunOrProvedAnswer(
                first: second, on: original, isPresolved: false, context: context, sink: sink, gate: &gate)
        }

        var own: OptimalityViolation? = nil
        var secondIsNear = false
        var certified = false
        switch second.status {
        case .optimal:
            own = Self.ownViolation(of: second, on: original, tolerances: tolerances)
            secondIsNear = Self.ownViolation(of: second, on: original, tolerances: near)?.isOfTheCountAlone ?? true
        case .infeasible:
            if let ray = second.dualRay {
                let negated = ray.map { -$0 }
                if original.farkasCheck(ray).certifies {
                    certified = true
                } else if original.farkasCheck(negated).certifies {
                    second.dualRay = negated
                    certified = true
                }
            } else {
                certified = original.firstCrossedBound(tolerance: tolerances.primalFeasibility) != nil
            }
        case .unbounded:
            if let ray = second.primalRay,
                let proof = original.provingRay(from: ray, tolerance: tolerances.dualFeasibility) {
                second.primalRay = proof
                certified = true
            }
        case .cutoff, .iterationLimit, .stopped:
            if let optimal = Self.optimalAtItsLimit(second, on: original, tolerances: tolerances) { second = optimal }
        case .numericalFailure:
            break
        }

        // The postsolved answer as the table's first answer: its values in the minimization
        // form, the work of the solve so far, and the warnings of the reduced run.
        let flip: Double = original.sense == .maximize ? -1 : 1
        var first = second
        first.status = .optimal
        first.finalMethod = analysis.method
        first.x = analysis.primal ?? []
        first.y = (analysis.dual ?? []).map { flip * $0 }
        first.d = (analysis.reducedCosts ?? []).map { flip * $0 }
        first.basis = analysis.basis
        first.objective = original.internalObjective(at: first.x)
        first.primalRay = nil
        first.dualRay = nil
        first.iterations = analysis.iterations
        first.phase1Iterations = analysis.phase1Iterations
        first.refactorizations = analysis.refactorizations
        first.degeneracy = analysis.degeneracy
        first.warnings = reducedRun?.warnings ?? []
        func table(_ v: OptimalityViolation) -> UnscaledViolation {
            UnscaledViolation(primal: v.primal, dual: Swift.max(v.dual, v.complementarity))
        }
        let open = firstIsNear && !certified && Self.claimsUnbounded(second.publicStatus)
            && original.leavesUnboundedOpen(x: first.x, y: first.y, d: first.d, tolerances: tolerances)
        let resolved = Self.resolved(
            first: first, firstViolation: table(violation), firstIsNear: firstIsNear && !open, second: second,
            secondViolation: own.map(table), secondIsNear: secondIsNear, certified: certified)
        // The table warns wherever it does not take the second answer as it is: then it keeps
        // the first one if that is near and leaves no claim open, and ends as the second run did
        // if not. Its own words are about a scaled run.
        let tableKeeps = resolved.warning != nil && firstIsNear && !open
        // An answer of the second solve is one only where the checker's rule accepts its point, if
        // the first answer holds by that rule.
        var miss = 0.0
        var answered = certified
        if !certified, !tableKeeps, case .optimal = resolved.outcome.status {
            miss = Self.missBeyondTheCheck(resolved.outcome.x, on: original)
            answered = miss == 0
        }
        let stands = !tableKeeps && !answered
            && Self.holdsByTheCheck(x: first.x, y: first.y, on: original, tolerances: tolerances)
        let kept = tableKeeps || stands
        let ending = Self.repairEnding(of: second, own: own)
        let text: String
        let taken: String
        if stands {
            text = Self.postsolveStandsWarning(violation, repairEnded: miss > 0 ? Self.endingBeyondTheCheck(miss) : ending)
            taken = "the postsolved answer was kept, which holds by the checker's rule"
        } else if resolved.warning == nil {
            text = Self.postsolveRepairedWarning(violation)
            taken = "the second solve's answer was taken"
        } else if kept {
            text = Self.postsolveKeptWarning(violation, repairEnded: ending)
            taken = "the postsolved answer was kept"
        } else if open {
            text = Self.unboundedLeftOpenWarning(Self.described(violation))
            taken = "neither answer was taken"
        } else if case .optimal = resolved.outcome.status {
            text = Self.postsolveRefusedWarning(
                violation, repairEnded: ending, answer: "the answer is that run's, which misses by less")
            taken = "the second solve's answer was taken, which is near"
        } else {
            text = Self.postsolveRefusedWarning(
                violation, repairEnded: ending, answer: "there is no answer that holds")
            taken = "neither answer was taken"
        }

        var log = reducedRun?.defenses ?? DefenseLog()
        let logged = log.events.count
        log.merge(second.defenses)
        log.record(
            .postsolveRepaired,
            "presolve rules that fired: \(pre.statistics.firedRules); the postsolved answer left \(Self.described(violation)); "
                + taken)
        await sink.warn(text)

        var answer: SimplexAnalysis
        if !kept {
            var chosen = resolved.outcome
            if case .numericalFailure(Self.noAnswerHolds) = chosen.status {
                chosen.status = .numericalFailure(Self.noPostsolvedAnswerHolds)
            }
            chosen.defenses = log
            let (record, floorWarning) = Self.postsolvedWithRoundingFloorWarning(
                chosen, presolve: .identity(original), original: original, seconds: secondsSince(started),
                warnings: warnings + [text], infeasiblePointViolation: infeasiblePointViolation,
                relativeRule: tolerances, rayTolerance: tolerances.dualFeasibility)
            if let floorWarning { await sink.warn(floorWarning) }
            answer = record
        } else {
            var base = analysis.base
            base.seconds = secondsSince(started)
            base.warnings += [text] + second.warnings + log.warnings.dropFirst(logged)
            base.defenses = log.events
            answer = SimplexAnalysis(
                base: base, method: analysis.method, basis: analysis.basis,
                iterations: analysis.iterations + second.iterations,
                phase1Iterations: analysis.phase1Iterations + second.phase1Iterations,
                refactorizations: analysis.refactorizations + second.refactorizations,
                degeneracy: analysis.degeneracy, primalRay: analysis.primalRay, dualRay: analysis.dualRay)
        }
        answer.postsolveChecks = 1
        answer.postsolveViolation = violation
        answer.postsolveRepairs = 1
        return answer
    }

    // MARK: - What forcing rows gave up

    /// The warning of a solve whose postsolved answer, with the objective `objective`, was asked again because what
    /// forcing rows gave up as rounding leaves `floor` open, both in the model's own sense: the problem was solved
    /// again by `solver`, and that run gave the answer, or ended `ending` and the first answer stands.
    package static func forcedRowsWarning(
        objective: Double, floor: Double, by solver: String = "without presolve, from the basis of that answer",
        repairEnded ending: String?
    ) -> String {
        "the presolve took rows that hold their columns at their bounds, and gave up as rounding what is left on their "
            + "sides: by the duals of the answer, whose objective is \(objective), that can be worth an objective of "
            + "\(floor). The problem was solved again \(solver), and "
            + (ending.map { "that run ended \($0), which is no better; the answer is the postsolve's, as it was" }
                ?? "the answer is that run's")
    }

    /// The event of the same: what the duals left open, beside the rules that fired, and which answer was `taken`.
    package static func forcedRowsEvent(
        objective: Double, floor: Double, firedRules: String, repairEnded ending: String?
    ) -> String {
        "presolve rules that fired: \(firedRules); what forcing rows gave up as rounding can be worth an objective of "
            + "\(floor) where the postsolved answer has \(objective); "
            + (ending == nil ? "the second solve's answer was taken" : "the postsolved answer was kept")
    }

    /// How `second`, another solve of `original`, ended where its answer does not take the place of the optimal one
    /// with the point `x`, whose duals leave the objective `floor` open (in the minimization form); `nil` where it
    /// does. It does where it is optimal, its objective is the nearer one to `floor`
    /// (`Presolve.isNearer(_:than:to:)`), and its point misses no bound and no row by more than the checker of
    /// §13.4 allows, or than `x` does.
    package static func endingShortOf(
        _ floor: Double, _ second: SimplexAnalysis, after x: [Double], on original: CompiledLP
    ) -> String? {
        guard case .optimal = second.status, let point = second.primal else { return "\(second.status)" }
        let miss = missByTheCheck(point, on: original)
        guard miss.isFinite, miss <= Swift.max(1, missByTheCheck(x, on: original)) else {
            return "optimal at a point that misses a bound or a row by \(miss) times what the checker allows"
        }
        let objective = original.internalObjective(at: point)
        return Presolve.isNearer(objective, than: original.internalObjective(at: x), to: floor)
            ? nil : "optimal with an objective of \(original.reportedObjective(objective))"
    }

    /// `answer`, with the optimum that the presolve's forcing rows gave up where there is one (§13.17 item 101;
    /// `PresolveRules+ForcingRows.swift`, the postsolve, says what that is). `expanded` is the postsolved answer as
    /// it came, and `answer` what `certifiedAfterPostsolve` made of it.
    ///
    /// Rule P3 takes a row that leaves its columns no room but a slack of the size of the rounding of its
    /// terms. Where another row multiplies that slack the optimum can be far from the answer, whose point and duals
    /// hold by every measure all the same. The duals of the answer tell: `Presolve.floorOfForcedRows(at:duals:)`
    /// is what they leave open, and where that is no more than the checker allows an objective, or `answer`
    /// is not the postsolve's any more, `answer` comes back as it is and nothing else runs.
    ///
    /// Otherwise `original` is solved again without presolve, as a solve without presolve is made, from the
    /// basis of the answer. That basis is the one of a vertex that uses the slack: each of these rows is nonbasic
    /// in it, on its side, and the column that takes the slack is basic. So the run ends where it starts as a rule.
    /// A run with the rule off and the others on does not do as well: they compute the slack as a difference of
    /// rounded numbers, and on 254 of the 1,024 seeded models of `GivenUpSlackTests` its answer is off by more than
    /// 1e-6, up to nearly all of what was lost, where the run without presolve is right on every one and takes no
    /// iteration (measured on 2026-12-25). It runs under the same deadline and takes at most
    /// `checkedRunIterations` iterations, or as many as the first solve did if that is more.
    ///
    /// Its answer is taken only where it is the better one (`endingShortOf`). In every other case, a limit or a
    /// failure among them, `answer` stands as it is: a second solve takes no answer away. Each way has one warning
    /// and one `.postsolveRepaired` event, the record counts the work of both solves, and `forcedRowRepairs` is 1.
    func withWhatForcingRowsGaveUp(
        _ answer: SimplexAnalysis, expanded: SimplexAnalysis, presolve pre: Presolve, on original: CompiledLP,
        context: SolveContext, sink: EventSink, started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        guard case .optimal = answer.status, let x = answer.primal, let y = answer.dual, x == expanded.primal,
            y == expanded.dual, let floor = pre.floorOfForcedRows(at: x, duals: y)
        else { return answer }
        let original = original.withoutScaleFactors
        let strategy = Simplex(
            method, pricing: pricing, factorization: factorization, perturbation: perturbation,
            maxIterations: Swift.min(
                Swift.max(SimplexConstants.checkedRunIterations, answer.iterations),
                iterationCap(rows: original.m, columns: original.n)),
            presolve: false, scaling: scaling, tolerances: tolerances,
            infeasiblePointViolation: infeasiblePointViolation, conclusion: conclusion,
            rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
        // A node's start: under `Perturbation.automatic` its costs are not moved at the start, and a basis that
        // is optimal is found to be.
        var fromTheBasis = context
        fromTheBasis.warmStart = .incremental(parent: answer.basis, changes: [])
        let second = try await strategy.solveReduced(
            original: original, pre: .identity(original), warmStart: fromTheBasis.warmStart, context: fromTheBasis,
            sink: sink, started: started, deadline: deadline, warnings: [])

        let ending = Self.endingShortOf(floor, second, after: x, on: original)
        let (objective, open) = (original.objective(at: x), original.reportedObjective(floor))
        let text = Self.forcedRowsWarning(objective: objective, floor: open, repairEnded: ending)
        var log = DefenseLog()
        log.record(
            .postsolveRepaired,
            Self.forcedRowsEvent(
                objective: objective, floor: open, firedRules: pre.statistics.firedRules, repairEnded: ending))
        await sink.warn(text)

        let taken = ending == nil ? second : answer
        // What the first record says of the rows its point missed is not said of another point.
        let said = ending == nil
            ? Self.roundingFloorWarning(
                for: x, violation: answer.violation, on: original, tolerances: tolerances, presolve: pre) : nil
        var base = taken.base
        base.seconds = secondsSince(started)
        base.warnings = answer.warnings.filter { $0 != said } + [text] + second.warnings + log.warnings
        base.defenses = answer.defenses + second.defenses + log.events
        var result = SimplexAnalysis(
            base: base, method: taken.method, basis: taken.basis, iterations: answer.iterations + second.iterations,
            phase1Iterations: answer.phase1Iterations + second.phase1Iterations,
            refactorizations: answer.refactorizations + second.refactorizations, degeneracy: taken.degeneracy,
            primalRay: taken.primalRay, dualRay: taken.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        result.forcedRowRepairs = 1
        return result
    }

    // MARK: - An optimal answer whose point the checker refuses

    /// What the checker of specification v0.2 §13.4 allows beyond the bound `bound`.
    static func allowedByTheCheck(_ bound: Double) -> Double {
        SimplexConstants.checkTolerance * Swift.max(1, Swift.abs(bound))
    }

    /// The largest miss of a bound of a column or a row of `lp` at `x`, as a multiple of what the
    /// checker allows there: at most 1 where it accepts the point, infinite for a point that does
    /// not fit or is not finite. The checker sums a row in fractions, so what the sum of a row's
    /// terms rounds away is kept here (`CompiledLP.compensatedRowActivity`).
    /// O(stored entries + rows + columns).
    static func missByTheCheck(_ x: [Double], on lp: CompiledLP) -> Double {
        guard x.count == lp.n, x.allSatisfy(\.isFinite) else { return .infinity }
        let activity = lp.compensatedRowActivity(at: x)
        guard activity.allSatisfy(\.isFinite) else { return .infinity }
        func miss(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
            Swift.max(
                lower.isFinite ? (lower - value) / allowedByTheCheck(lower) : 0,
                upper.isFinite ? (value - upper) / allowedByTheCheck(upper) : 0)
        }
        var worst = 0.0
        for j in 0..<lp.n { worst = Swift.max(worst, miss(x[j], lp.xl[j], lp.xu[j])) }
        for i in 0..<lp.m { worst = Swift.max(worst, miss(activity[i], lp.rl[i], lp.ru[i])) }
        return worst
    }

    /// `lp` with the sides of every row moved out by `share` times what the checker allows there.
    static func withSidesMovedOut(_ lp: CompiledLP, by share: Double) -> CompiledLP {
        lp.withRowBounds(
            rl: lp.rl.map { $0 - share * allowedByTheCheck($0) }, ru: lp.ru.map { $0 + share * allowedByTheCheck($0) })
    }

    /// How far the sides of the rows of `lp` have to move out, as a share of what the checker
    /// allows them, before `ray` or its negative, which proves that `lp` has no point, proves it
    /// no more; `nil` where neither proves it. With the sides moved out the value of a certificate
    /// falls by the sum of its multipliers' magnitudes times what the side each leans on was moved
    /// by, and by nothing else (`moved_certificate_value` in `verification/lean/SideRounding.lean`),
    /// so with less than this share no point holds the moved rows (`moved_certificate_proves`). From
    /// 1 on no point within the bounds of its columns is one that the checker accepts, short of what is
    /// rounded here and of the columns' own allowance: `proofThatNonePasses(_:on:)` has both.
    static func shareThatUndoes(_ ray: [Double], on lp: CompiledLP) -> Double? {
        guard let proof = [ray, ray.map { -$0 }].first(where: { lp.farkasCheck($0).certifies }) else { return nil }
        var fall = 0.0
        for i in 0..<lp.m {
            let side = proof[i] > 0 ? lp.rl[i] : lp.ru[i]
            if side.isFinite { fall += Swift.abs(proof[i]) * allowedByTheCheck(side) }
        }
        return lp.farkasCheck(proof).value / fall
    }

    /// `lp` with the sides of every row and the bounds of every column moved out by at least what the
    /// checker allows there. Every step is rounded outward, the tolerance too, which is no double, so
    /// every point that the checker accepts is a point of it (`accepted_iff_a_point_of_the_widened`
    /// and `wider_sides_keep` in `verification/lean/WiderRule.lean`).
    static func withEveryBoundMovedOut(_ lp: CompiledLP) -> CompiledLP {
        func allowed(_ bound: Double) -> Double {
            (SimplexConstants.checkTolerance.nextUp * Swift.max(1, Swift.abs(bound))).nextUp
        }
        func down(_ bounds: [Double]) -> [Double] { bounds.map { ($0 - allowed($0)).nextDown } }
        func up(_ bounds: [Double]) -> [Double] { bounds.map { ($0 + allowed($0)).nextUp } }
        return lp.withColumnBounds(xl: down(lp.xl), xu: up(lp.xu)).withRowBounds(rl: down(lp.rl), ru: up(lp.ru))
    }

    /// `lp` with a bound on each side of a column that has none there and for which a row shows one:
    /// the size of the row's side and the sizes of the terms of the other columns, each at the bound
    /// that leaves the column the most room, over the size of its coefficient. No point of `lp` is
    /// beyond it. It is a sum of sizes, from which nothing cancels, and it is taken twice, which is
    /// far more than its rounding. A bound that is found counts in the next pass, and the passes end
    /// where none is, or after `shownBoundPasses`. O(stored entries + rows) a pass.
    static func withTheBoundsThatRowsShow(_ lp: CompiledLP) -> CompiledLP {
        var (xl, xu) = (lp.xl, lp.xu)
        var found = xl.contains { !$0.isFinite } || xu.contains { !$0.isFinite }
        for _ in 0..<SimplexConstants.shownBoundPasses where found {
            found = false
            // Of each row, the sizes of the terms at their least and at their greatest, and how many
            // of them have no bound there.
            var least = [(size: Double, missing: Int)](repeating: (0, 0), count: lp.m)
            var most = least
            for j in 0..<lp.n {
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where lp.a.values[p] != 0 {
                    let (a, i) = (lp.a.values[p], Int(lp.a.rowIndex[p]))
                    let (low, high) = a > 0 ? (xl[j], xu[j]) : (xu[j], xl[j])
                    if low.isFinite { least[i].size += Swift.abs(a * low) } else { least[i].missing += 1 }
                    if high.isFinite { most[i].size += Swift.abs(a * high) } else { most[i].missing += 1 }
                }
            }
            for j in 0..<lp.n where !(xl[j].isFinite && xu[j].isFinite) {
                let (noLower, noUpper) = (!xl[j].isFinite, !xu[j].isFinite)
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where lp.a.values[p] != 0 {
                    let (a, i) = (lp.a.values[p], Int(lp.a.rowIndex[p]))
                    // The upper side holds the column up where its coefficient is positive and down
                    // where it is negative, and leaves the most room where the others are least.
                    let (noLow, noHigh) = a > 0 ? (noLower, noUpper) : (noUpper, noLower)
                    if noHigh, lp.ru[i].isFinite, least[i].missing == (noLow ? 1 : 0) {
                        let bound = 2 * ((Swift.abs(lp.ru[i]) + least[i].size) / Swift.abs(a))
                        if a > 0 { xu[j] = Swift.min(xu[j], bound) } else { xl[j] = Swift.max(xl[j], -bound) }
                    }
                    if noLow, lp.rl[i].isFinite, most[i].missing == (noHigh ? 1 : 0) {
                        let bound = 2 * ((Swift.abs(lp.rl[i]) + most[i].size) / Swift.abs(a))
                        if a > 0 { xl[j] = Swift.max(xl[j], -bound) } else { xu[j] = Swift.min(xu[j], bound) }
                    }
                }
                if (noLower && xl[j].isFinite) || (noUpper && xu[j].isFinite) { found = true }
            }
        }
        return lp.withColumnBounds(xl: xl, xu: xu)
    }

    /// Whether `proof`, a multiplier for each row, shows that `lp` has no point, with nothing left out
    /// as negligible (`certificate_proves` in `verification/lean/SideRounding.lean`).
    ///
    /// The multiplier of a row that leans on a side the row does not have is 0 before anything is
    /// summed: any multipliers give a value. A column whose multiplier leans on a bound it does not
    /// have proves nothing, nor does one whose multiplier is within the rounding of its own sum, so
    /// that its sign is not known, unless it has both. The value is one sum of products that keeps
    /// what each of its steps rounds away (`CompensatedSum`). It has to be larger than what such a sum
    /// can be wrong by: one rounding of the result, and the square of the number of its steps times the
    /// unit roundoff, on the sizes of all its terms. That is `farkasCheck`'s measure, with the terms it
    /// skips in it.
    ///
    /// With `exactZeros` a column whose multiplier is exactly 0 (`cancelsExactly(_:of:weighedWith:)`)
    /// adds nothing, whichever bounds it has: the theorem has the same case.
    static func provesWithNothingLeftOut(
        _ proof: [Double], thatNoPointHolds lp: CompiledLP, exactZeros: Bool = false
    ) -> Bool {
        guard proof.count == lp.m, proof.allSatisfy(\.isFinite) else { return false }
        let sides = proof.indices.map { proof[$0] > 0 ? lp.rl[$0] : lp.ru[$0] }
        let y = proof.indices.map { sides[$0].isFinite ? proof[$0] : 0 }
        var value = CompensatedSum()
        var sizes = 0.0
        var products = 0
        for i in 0..<lp.m where y[i] != 0 {
            value.addProduct(y[i], sides[i])
            sizes += Swift.abs(y[i] * sides[i])
            products += 1
        }
        for j in 0..<lp.n {
            let entries = lp.a.colStart[j]..<lp.a.colStart[j + 1]
            var multiplier = CompensatedSum()
            var size = 0.0
            for p in entries {
                multiplier.addProduct(lp.a.values[p], y[Int(lp.a.rowIndex[p])])
                size += Swift.abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])])
            }
            guard size > 0 else { continue }
            if exactZeros, cancelsExactly(j, of: lp, weighedWith: y) { continue }
            let (bound, other) = multiplier.value > 0 ? (lp.xu[j], lp.xl[j]) : (lp.xl[j], lp.xu[j])
            let signIsKnown = Swift.abs(multiplier.value) > Double.ulpOfOne * size
            let reach = signIsKnown ? Swift.abs(bound) : Swift.max(Swift.abs(bound), Swift.abs(other))
            guard reach.isFinite else { return false }
            for p in entries {
                let (product, error) = twoProduct(lp.a.values[p], y[Int(lp.a.rowIndex[p])])
                value.addProduct(-product, bound)
                value.addProduct(-error, bound)
            }
            sizes += size * reach
            products += 2 * entries.count
        }
        let steps = Double(2 * products + 4) * Double.ulpOfOne
        return value.value > Double.ulpOfOne * Swift.abs(value.value) + steps * steps * sizes
    }

    /// `ray` or its negative, where it proves that the checker of specification v0.2 §13.4 accepts no
    /// point of `lp` at all; `nil` where neither does.
    ///
    /// The points it accepts are those of `withEveryBoundMovedOut(_:)`, and a certificate of that
    /// problem says that there are none (`moved_certificate_proves` in
    /// `verification/lean/SideRounding.lean`, with the moved bounds of the columns for its box). It is
    /// one that rounding cannot make: the bounds are rounded outward, a multiplier that leans on a
    /// bound the column does not have is taken at one that the rows show, and nothing is left out
    /// (`provesWithNothingLeftOut(_:thatNoPointHolds:exactZeros:)`). What is returned are the multipliers
    /// that prove it, with 0 for one that leans on a side its row does not have.
    ///
    /// With `exactZeros` the whole numbers that they are in proportion to are tried as well
    /// (`wholeMultipliers(near:on:)`), and a column that cancels exactly adds nothing. Only
    /// `unboundedWithinTheCheck` asks for that, whose problems all have a column without a bound.
    static func proofThatNonePasses(_ ray: [Double], on lp: CompiledLP, exactZeros: Bool = false) -> [Double]? {
        let moved = withTheBoundsThatRowsShow(withEveryBoundMovedOut(lp))
        var tried = [ray, ray.map { -$0 }]
        if exactZeros { tried += tried.compactMap { wholeMultipliers(near: $0, on: moved) } }
        let proof = tried.first { provesWithNothingLeftOut($0, thatNoPointHolds: moved, exactZeros: exactZeros) }
        return proof.map { y in y.indices.map { (y[$0] > 0 ? lp.rl[$0] : lp.ru[$0]).isFinite ? y[$0] : 0 } }
    }

    /// Whether the optimal answer `run` may stand for the first one, `x` with the row duals `y`, where
    /// its point is the nearer one. It may where it is worth as much, to `checkTolerance`. Where it
    /// is worth less, the first one's value has to be shown to be one that no point has: the duals of
    /// one of the two put a floor under the objective, and the new value is that floor, to
    /// `checkTolerance`, or lies no farther above the floor than the first one lies below it.
    ///
    /// Without the floor a run that fails among large terms would replace an optimum by a nearer
    /// point that is worth less. Nothing may be left out of it (`CompiledLP.dualBound(y:near:missing:)`):
    /// a multiplier within the tolerance that leans on a bound that is not there can have a term
    /// that is worth more than the objective. It holds for every point no farther out than the two.
    /// Objectives and duals are those of the minimization form.
    static func mayReplace(_ x: [Double], _ y: [Double], by run: SimplexOutcome, on lp: CompiledLP) -> Bool {
        let first = lp.internalObjective(at: x)
        let objective = lp.internalObjective(at: run.x)
        if objective - first <= allowedByTheCheck(first) { return true }
        let farther = zip(x, run.x).map { Swift.max(Swift.abs($0), Swift.abs($1)) }
        let missing = MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds)
        let floor = [y, run.y].compactMap { lp.dualBound(y: $0, near: farther, missing: missing) }.max() ?? -.infinity
        return objective - floor <= Swift.max(allowedByTheCheck(objective), floor - first)
    }

    /// "the optimal point misses …": how the two warnings of `withinTheCheck` begin.
    private static func checkRefuses(_ miss: Double) -> String {
        "the optimal point misses a bound or a row by \(miss) times the \(SimplexConstants.checkTolerance) of the "
            + "bound that the checker allows: the problem was solved again without scaling, from the basis of that "
            + "answer, "
    }

    /// The warning of a solve whose optimal point missed a bound or a row by `miss` times what the
    /// checker allows, and which returns the point of a run with the sides of the rows moved out by
    /// `share` of that, which misses one by `left` times that.
    static func nearerPointWarning(_ miss: Double, sidesMovedOutBy share: Double, left: Double) -> String {
        checkRefuses(miss)
            + (share > 0 ? "with the sides of the rows moved out by \(share) of it because no point holds them, " : "")
            + "and the answer is that run's, which misses one by \(left) times that"
    }

    /// The warning of a solve whose optimal point missed a bound or a row by `miss` times what the
    /// checker allows, and which ends "infeasible" because the checker accepts no point.
    static func noPointPassesWarning(_ miss: Double) -> String {
        checkRefuses(miss)
            + "and the answer is that run's, infeasible, by a certificate that holds with the sides of all rows and "
            + "the bounds of all columns moved out by as much as the checker allows: it accepts no point"
    }

    /// The warning of a solve whose optimal point missed a bound or a row by `miss` times what the
    /// checker allows and is returned all the same: the last run that looked for a nearer one ended
    /// `ending`.
    static func noNearerPointWarning(_ miss: Double, runEnded ending: String) -> String {
        checkRefuses(miss) + "and that run ended \(ending); the answer is as it was"
    }

    /// `answer`, the answer of a solve of `original`, with a point that the checker of
    /// specification v0.2 §13.4 accepts where it is optimal, the checker refuses its point, and a
    /// better one is found; "infeasible" where it is proved that the checker accepts none. The
    /// engine's tolerances, and the measure the answer holds by, grow with the size of a row's terms
    /// and the checker's limit does not: a row with terms of 32 can be missed by 1.049e-6 at an
    /// optimum, and the limit is 1e-6.
    ///
    /// `original` is solved again without scaling from the basis of the answer, as in §4.2, under
    /// the same deadline: there the engine's tolerance is absolute. An answer beyond the limit can
    /// stand for a problem that no point holds, by less than the limit, and that run then ends in a
    /// certificate. The certificate says how far the sides of the rows have to move out before it
    /// proves nothing (`shareThatUndoes`), and the next run has them moved out by twice as much, or
    /// half of the way to the most that leaves the engine its own tolerance within the limit, if
    /// that is less. So the sides move only where the problem needs it, and by about what it needs.
    /// Where a run with moved sides ends with neither a point nor a certificate, the next has them
    /// moved out by that most.
    ///
    /// The answer of such a run is taken only if it holds on the problem it solved, its point is
    /// nearer by the checker's rule (`missByTheCheck`), and it is worth as much or proves that no
    /// point is (`mayReplace(_:_:by:on:)`). A certificate is the answer where it still proves that
    /// there is no point with every side and every bound moved out by all that the checker allows
    /// (`proofThatNonePasses(_:on:)`): the first point is none of the model's, and there is none to
    /// look for. No threshold on what the runs saw decides it. In every other case the answer is as it
    /// was: its status, its point, its duals. A miss that the rounding of a row's terms explains is
    /// mostly of that kind: this step has no other point to offer.
    ///
    /// Each way has one warning, and the record counts the work of all runs. A problem that arrived
    /// with scale factors is not measured: its numbers are not those of the point. Nor is one whose
    /// caller set a tolerance as wide as the limit: that is what was asked for.
    ///
    /// The point of an "unbounded" is held to the same limit, and its ray to none, in runs of their own
    /// (`unboundedWithinTheCheck`): there the claim itself is in question.
    package func withinTheCheck(
        _ answer: SimplexAnalysis, on original: CompiledLP, context: SolveContext, sink: EventSink,
        started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        if case .unbounded = answer.status {
            return try await unboundedWithinTheCheck(
                answer, on: original, context: context, sink: sink, started: started, deadline: deadline)
        }
        let most = 1 - tolerances.primalFeasibility / SimplexConstants.checkTolerance
        guard case .optimal = answer.status, let point = answer.primal, original.scaling == nil, most > 0 else {
            return answer
        }
        let miss = Self.missByTheCheck(point, on: original)
        guard miss > 1, miss.isFinite else { return answer }

        let strategy = Simplex(
            method, pricing: pricing, factorization: factorization, perturbation: perturbation,
            maxIterations: Swift.min(
                SimplexConstants.checkedRunIterations, iterationCap(rows: original.m, columns: original.n)),
            presolve: false, scaling: .none, tolerances: tolerances, conclusion: conclusion,
            rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
        let flip: Double = original.sense == .maximize ? -1 : 1
        let duals = (answer.dual ?? []).map { flip * $0 }
        var gate = WorkGate(deadline: deadline)
        var share = 0.0
        var start = answer.basis
        var work = (iterations: answer.iterations, phase1: answer.phase1Iterations, factors: answer.refactorizations)
        var warnings: [String] = []
        var log = DefenseLog()
        var taken: SimplexOutcome? = nil
        var ending = ""
        for _ in 0..<SimplexConstants.checkedRuns {
            let sides = share > 0 ? Self.withSidesMovedOut(original, by: share) : original
            var engine = strategy.engine(
                on: Scaler.scale(sides, mode: .none), given: sides, context: context, sink: sink)
            let run = try await engine.run(
                method: method, warmStart: .incremental(parent: start, changes: []), cutoff: nil, iterationLimit: nil,
                gate: &gate)
            work = (
                work.iterations + run.iterations, work.phase1 + run.phase1Iterations,
                work.factors + run.refactorizations)
            warnings += run.warnings
            log.merge(engine.defenseLog)
            let own = Self.ownViolation(of: run, on: sides, tolerances: tolerances)
            ending = Self.repairEnding(of: run, own: own)
            if case .optimal = run.status {
                guard own == nil else { break }
                let nearer = Self.missByTheCheck(run.x, on: original)
                if nearer >= miss {
                    ending = "optimal at a point that misses one by \(nearer) times that"
                } else if Self.mayReplace(point, duals, by: run, on: original) {
                    taken = run
                } else {
                    ending = "optimal at a nearer point that is worth less, and no duals show that no point is worth "
                        + "what the first one is"
                }
                break
            }
            if case .infeasible = run.status, let ray = run.dualRay,
                let least = Self.shareThatUndoes(ray, on: original) {
                ending = "infeasible, by a certificate that holds until the sides of the rows are moved out by "
                    + "\(least) times that"
                if least > 1, let proof = Self.proofThatNonePasses(ray, on: original) {
                    var refuted = run
                    refuted.dualRay = proof
                    taken = refuted
                    break
                }
                guard least > share, least < most else { break }
                share = Swift.min(2 * least, (least + most) / 2)
                start = run.basis
            } else if share > 0, share < most {
                // No point holds the rows as they are, and this run did not say how far to go.
                share = most
            } else {
                break
            }
        }

        let text: String
        if let taken, case .infeasible = taken.status {
            text = Self.noPointPassesWarning(miss)
        } else if let taken {
            let left = Self.missByTheCheck(taken.x, on: original)
            text = Self.nearerPointWarning(miss, sidesMovedOutBy: share, left: left)
        } else {
            text = Self.noNearerPointWarning(miss, runEnded: ending)
        }
        await sink.warn(text)
        var base = answer.base
        var (chosenMethod, basis, degeneracy, ray) = (answer.method, answer.basis, answer.degeneracy, answer.dualRay)
        if let taken {
            let (record, floorWarning) = Self.postsolvedWithRoundingFloorWarning(
                taken, presolve: .identity(original), original: original, seconds: 0, warnings: [],
                infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                rayTolerance: tolerances.dualFeasibility)
            if let floorWarning {
                await sink.warn(floorWarning)
                warnings.append(floorWarning)
            }
            // What the first record says of the rows its point missed is not said of this one.
            let said = Self.roundingFloorWarning(
                for: point, violation: answer.violation, on: original, tolerances: tolerances)
            base = record.base
            base.warnings = answer.warnings.filter { $0 != said }
            base.defenses = answer.defenses
            (chosenMethod, basis, degeneracy, ray) = (record.method, record.basis, record.degeneracy, record.dualRay)
        }
        base.seconds = secondsSince(started)
        base.warnings += [text] + warnings + log.warnings
        base.defenses += log.events
        var result = SimplexAnalysis(
            base: base, method: chosenMethod, basis: basis, iterations: work.iterations, phase1Iterations: work.phase1,
            refactorizations: work.factors, degeneracy: degeneracy, primalRay: nil, dualRay: ray)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        result.forcedRowRepairs = answer.forcedRowRepairs
        return result
    }

    /// The warning of a run whose scaled optimum did not hold on the problem as given.
    package static func unscaledWarning(_ violation: UnscaledViolation) -> String {
        "the basis that is optimal for the scaled problem is not optimal for the problem as given: unscaled, a bound "
            + "is exceeded by \(violation.primal) and a reduced cost has the wrong sign by \(violation.dual), beyond "
            + "the tolerances; solved again without scaling, from that basis"
    }
}
