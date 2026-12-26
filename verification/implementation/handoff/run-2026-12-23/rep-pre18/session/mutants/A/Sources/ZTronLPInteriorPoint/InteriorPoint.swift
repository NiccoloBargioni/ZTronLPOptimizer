// The public interior-point strategy (specification §8, §11.2) and its analysis (§11.3).
//
// `InteriorPoint` implements Mehrotra's predictor–corrector primal-dual method on the logical
// form, factoring the normal equations with Accelerate's sparse Cholesky and reusing the
// symbolic analysis across iterations. Crossover-lite (§8.4) feeds the interior point to the
// simplex engine as a `WarmStart.primalPoint`: a crash builds a basis from the columns far
// from their bounds, primal phase 1 removes any residual infeasibility and phase 2 finishes
// at a vertex. That step is why this target imports ZTronLPSimplex.

import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

/// Mehrotra predictor–corrector interior point, optionally followed by crossover-lite.
public struct InteriorPoint: SolverStrategy {
    /// What happens after the interior-point iterations converge (§8.4).
    public enum Crossover: Sendable, Hashable {
        /// Return the interior solution: a point, with no vertex and no basis. It is called
        /// optimal only after a check on the problem as given: every row and bound holds to
        /// `Tolerances.primalFeasibility`, and the duals prove the objective to within
        /// `Tolerances.ipmResidual` × (1 + |objective|). The iterations go on until the point
        /// passes; if it does not, the result is `.numericalFailure`. One answer is a vertex
        /// with its basis all the same: that of the simplex, where the answer that came through
        /// the presolve's postsolve did not hold on the problem as given (`postsolveRepairs`).
        case none
        /// Hand the point to the simplex engine and return a vertex with its basis. The
        /// simplex also decides every run that stalls or does not converge: the iterations
        /// never answer `.infeasible` or `.unbounded`, so those statuses are the simplex's,
        /// with the ray in `InteriorPointAnalysis.crossover`, or presolve's, without one.
        /// A run that reaches `maxIterations` is a limit; the simplex is not asked.
        case lite
    }

    /// Regularization of the normal equations (§8.1, §8.2).
    public struct Regularization: Sendable, Hashable {
        /// Added to Θ⁻¹ on both halves of a split free column, so Θ stays bounded.
        public var primal: Double
        /// δ_d, added to the diagonal of AΘAᵀ after scaling by ‖M‖.
        public var dual: Double

        public init(primal: Double = 1e-8, dual: Double = 1e-10) {
            self.primal = primal
            self.dual = dual
        }

        public static let `default` = Regularization()
    }

    public let crossover: Crossover
    public let maxIterations: Int
    public let regularization: Regularization
    public let presolve: Bool
    public let scaling: ScalingMode
    public let tolerances: Tolerances
    /// The options of the presolve of a solve (specification v0.2 §13.1, step DEF-01.6: the
    /// fault hook of the certified postsolve travels here); the default options unless a
    /// test changes them.
    package var presolveOptions = Presolve.Options()

    public init(
        crossover: Crossover = .lite,
        maxIterations: Int = 200,
        regularization: Regularization = .default,
        presolve: Bool = true,
        scaling: ScalingMode = .geometricEquilibration,
        tolerances: Tolerances = .default
    ) {
        self.crossover = crossover
        self.maxIterations = maxIterations
        self.regularization = regularization
        self.presolve = presolve
        self.scaling = scaling
        self.tolerances = tolerances
    }

    public var engineName: String {
        crossover == .lite ? "InteriorPoint(crossover: .lite)" : "InteriorPoint(crossover: .none)"
    }

    /// The simplex configuration crossover-lite runs with.
    package var crossoverSimplex: Simplex {
        Simplex(.primal, presolve: false, scaling: .none, tolerances: tolerances)
    }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> InteriorPointAnalysis {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        // What an optimum beyond the check is called (`BeyondTheCheck`) is asked of this solve:
        // everything inside it runs by the default, and the name goes to its answer at the end.
        let (name, context) = context.takingTheName()
        do {
            let analysis = try await solve(problem, context: context, sink: sink, started: started)
                .named(name, on: problem)
            await sink.finish(status: analysis.status, seconds: analysis.seconds)
            return analysis
        } catch {
            await sink.finish(status: .numericalFailure("\(error)"), seconds: secondsSince(started))
            throw error
        }
    }

    /// One solve. `again` is `true` for the second solve of a problem whose presolve
    /// recorded a column that improves forever with a ray that does not pass the check on
    /// the problem as given (specification v0.2 §4.1 as revised on 2026-12-12): that solve
    /// runs without presolve, whatever `presolve` says, and starts with the warnings of the
    /// first, `inherited`.
    private func solve(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64,
        withoutPresolve again: Bool = false, warnings inherited: [String] = []
    ) async throws -> InteriorPointAnalysis {
        let presolve = presolve && !again
        var warnings = inherited
        if problem.hasIntegerColumns, !again {
            let text = "the model has integer columns; the interior-point engine solves its LP relaxation"
            warnings.append(text)
            await sink.warn(text)
        }
        // Without its scale factors where the strategy presolves, in the second solve too: the
        // answer is in the numbers of the problem that arrived, as in `Simplex`.
        let original = self.presolve ? problem.relaxed().withoutScaleFactors : problem.relaxed()
        // A lower bound above its upper bound makes the problem infeasible; decided on the
        // problem as given, before presolve, as `Simplex` does.
        if let crossed = original.firstCrossedBound(tolerance: tolerances.primalFeasibility) {
            let text = "the model is infeasible: \(crossed)"
            warnings.append(text)
            await sink.warn(text)
            return InteriorPointAnalysis(
                base: SolveRecord(status: .infeasible, seconds: secondsSince(started), warnings: warnings),
                iterations: 0, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
        }
        let deadline = Deadline.after(seconds: context.timeLimit)
        // Presolve and scaling are stages of the solve: they ask between their passes whether
        // to stop (rule L1). Once `pendingStop` has answered, the answer stays.
        let watch = WorkGate(deadline: deadline)
        func stoppedInSetUp() -> InteriorPointAnalysis {
            // The fields of a run stopped at its first check.
            InteriorPointAnalysis(
                base: SolveRecord(
                    status: .noSolution(stoppedBy: (watch.pendingStop ?? .cancelled).stopReason),
                    seconds: secondsSince(started), warnings: warnings),
                iterations: 0, finalMu: 0, primalResidual: .infinity, dualResidual: .infinity, crossover: nil)
        }
        guard
            let pre = Presolve.run(
                original, tolerances: tolerances, mode: presolve ? .full : .off,
                options: presolveOptions.auditing(context.audit), stop: { watch.pendingStop != nil })
        else { return stoppedInSetUp() }
        if presolve {
            await sink.emit(
                .presolved(
                    rows: pre.reduced.m, columns: pre.reduced.n, removedRows: pre.removedRows,
                    removedColumns: pre.removedColumns))
        }
        // Presolve's record of a column that improves forever is a claim of "unbounded", and
        // it is checked like every other (specification v0.2 §4.1 as revised on 2026-12-12):
        // the record's ray (`Presolve.unboundedColumnRay()`) is put to the ray check on the
        // problem as given, at the dual feasibility tolerance, and looked for in whole numbers
        // where its fall alone is too small (`Simplex.provenPresolveRay`). A record whose ray does
        // not pass proves nothing: the problem as given is solved again without presolve, that
        // run's answer is the answer, and a warning says so. The question is asked here,
        // once, before the iterations: the record is read below for the model presolve
        // solved alone, for the converged iterate, and by the postsolve of both crossover
        // runs (`Simplex.postsolved`), and an answer of the reduced problem is no answer
        // beside a record that proves nothing. A presolve that found the model infeasible
        // answers without its record. The second solve records no column (it has no
        // presolve), so this happens at most once.
        var foundInfeasible = false
        if case .infeasible = pre.outcome { foundInfeasible = true }
        let recordedRay = foundInfeasible
            ? nil : Simplex.provenPresolveRay(pre, on: original, tolerance: tolerances.dualFeasibility)
        if pre.unboundedColumn != nil, !foundInfeasible, recordedRay == nil {
            warnings.append(Simplex.refusedPresolveRay)
            await sink.warn(Simplex.refusedPresolveRay)
            return try await solve(
                problem, context: context, sink: sink, started: started, withoutPresolve: true, warnings: warnings)
        }
        let flip: Double = original.sense == .maximize ? -1 : 1

        // No record of this solve carries a postsolved point with a coordinate that is not
        // finite made from a finite point of the reduced problem (specification v0.2 §7.5: a
        // value of rule P5 or P6 that is no double). Where presolve would give one, its map
        // says nothing about the problem as given: the problem is solved again without
        // presolve, through the path of the ray check above, and that run's answer is the
        // answer, with one warning. The second solve has no presolve, so this happens at
        // most once. Asked for the model presolve solved alone, for the converged interior
        // point, and for the vertex of each crossover run.
        func againWithoutPresolve() async throws -> InteriorPointAnalysis {
            warnings.append(Simplex.unwrittenPresolvePoint)
            await sink.warn(Simplex.unwrittenPresolvePoint)
            return try await solve(
                problem, context: context, sink: sink, started: started, withoutPresolve: true, warnings: warnings)
        }

        // Specification v0.2 §7.5: where a rule of the presolve beyond v0.1 fired and the
        // reduced problem ended infeasible, unbounded, or so that neither can be told, the
        // claim needs its proof on the problem as given. `certificate` says what the
        // crossover's record, mapped back, is worth there (`Simplex.mappedCertificate`): where
        // its ray proves the claim beyond the tolerances, it is the answer. Where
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
            reducedEnded status: SolveStatus, certificate: () -> Simplex.MappedCertificate = { .fails }
        ) async throws -> InteriorPointAnalysis? {
            let ended = status == .numericalFailure(Simplex.uncertifiedInfeasibility) ? .infeasible : status
            guard let text = Simplex.certificateSolve(after: pre, reducedStatus: ended) else { return nil }
            let certificate = certificate()
            if certificate == .proves, certificate != .proves { return nil }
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

        // Specification v0.2 §13.1 (defense D1, step DEF-01.6): an optimal answer that came
        // through the postsolve is measured on the problem as given, and the problem is
        // solved again by the dual simplex where the answer does not hold. What is returned as
        // optimal then has a point that the checker of §13.4 accepts, where one is found. An
        // "unbounded" whose point it refuses gives way to what is proved, or says that it is not.
        func certified(
            _ answer: InteriorPointAnalysis, basis: Basis? = nil, reducedRun: SimplexOutcome? = nil
        ) async throws -> InteriorPointAnalysis {
            let certified = try await certifiedAfterPostsolve(
                answer, basis: basis, reducedRun: reducedRun, presolve: pre, on: original, context: context, sink: sink,
                started: started)
            return try await withinTheCheck(
                certified, on: original, context: context, sink: sink, started: started, deadline: deadline)
        }

        func plain(
            _ status: SolveStatus, bound: Double? = nil, iterations: Int = 0, mu: Double = 0, primal: Double = 0,
            dual: Double = 0
        ) -> InteriorPointAnalysis {
            InteriorPointAnalysis(
                base: SolveRecord(status: status, bound: bound, seconds: secondsSince(started), warnings: warnings),
                iterations: iterations, finalMu: mu, primalResidual: primal, dualResidual: dual, crossover: nil)
        }
        // Specification v0.2 §4.4, row STB-03.4: the bound of a run that stops is computed from
        // the interior iterate's duals, on the problem as given, also where the simplex that
        // finishes the run is stopped (the owner's decision, 2026-12-08). It is never read off
        // an objective. The first lines of the function would take a crossover's duals first;
        // they never run, since the record of a stopped simplex has none. A run stopped before
        // its first iterate holds y = 0 until its starting point is computed (the bound of the
        // columns' own bounds, where they give one) and the starting point's y from then on. A
        // run stopped earlier, in presolve or scaling, holds no multipliers and answers without
        // a bound (`stoppedInSetUp`).
        func stoppedBound(_ outcome: IPMOutcome, crossover: SimplexAnalysis? = nil) -> Double? {
            if let dual = crossover?.base.dual,
               let bound = checkedBound(ofDuals: dual.map { flip * $0 }, on: original) {
                return bound
            }
            return checkedBound(ofDuals: pre.expandDual(outcome.y), on: original)
        }

        switch pre.outcome {
        case .infeasible(let reason):
            warnings.append("presolve found the model infeasible: \(reason)")
            return plain(.infeasible)

        case .solved:
            if Simplex.presolvePointIsUnwritten([], presolve: pre) { return try await againWithoutPresolve() }
            let x = pre.expandPrimal([])
            // A record that is still here has a ray that passed on the problem as given, by the
            // ray check or in whole numbers (above): the answer is "unbounded", as before.
            if pre.unboundedColumn != nil {
                var answer = InteriorPointAnalysis(
                    base: SolveRecord(
                        status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings,
                        violation: Violation(of: x, on: original)),
                    iterations: 0, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
                answer.presolveRay = recordedRay
                return try await withinTheCheck(
                    answer, basis: pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: []), on: original,
                    context: context, sink: sink, started: started, deadline: deadline)
            }
            let y = pre.expandDual([])
            let objective = original.objective(at: x)
            return try await certified(InteriorPointAnalysis(
                base: SolveRecord(
                    status: .optimal, objectiveValue: objective, bound: objective, primal: x,
                    dual: y.map { flip * $0 }, reducedCosts: original.reducedCosts(forDuals: y).map { flip * $0 },
                    seconds: secondsSince(started), warnings: warnings, violation: Violation(of: x, on: original)),
                iterations: 0, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil),
                basis: pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: []))

        case .reduced:
            break
        }

        guard let scaled = Scaler.scale(pre.reduced, mode: scaling, stop: { watch.pendingStop != nil })
        else { return stoppedInSetUp() }
        var gate = WorkGate(deadline: deadline)
        // Without crossover nothing follows the iterations, so they go on until the iterate
        // holds on the problem as given, not only in the worker's relative test.
        var acceptance: (@Sendable (IPMOutcome) -> String?)? = nil
        if crossover == .none {
            acceptance = { [self] candidate in
                // An iterate presolve cannot write back as a point of the problem as given
                // (§7.5) is not refused here: more iterations do not change presolve's map,
                // and the answer is the one of the run without presolve (below).
                if Simplex.presolvePointIsUnwritten(candidate.x, presolve: pre) { return nil }
                return answerRejection(of: candidate, presolve: pre, original: original)
            }
        }
        let outcome = try await runInteriorPoint(
            on: scaled, context: context, sink: sink, gate: &gate, acceptance: acceptance)
        warnings.append(contentsOf: outcome.warnings)

        switch outcome.status {
        case .converged:
            break
        case .iterationLimit:
            return plain(.noSolution(stoppedBy: .iterationLimit), bound: stoppedBound(outcome), iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        case .infeasibleOrUnbounded where crossover == .none:
            if let again = try await certifiedOnTheOriginal(reducedEnded: .infeasibleOrUnbounded) { return again }
            return plain(.infeasibleOrUnbounded, iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        case .notConverging where crossover == .none:
            // Nothing is shown about the model and there is no engine to ask: the answer is a
            // failure of the method, not a status of the model (findings B3-03, B3-04).
            return plain(
                .numericalFailure(
                    "the interior point did not converge (primal residual \(outcome.primalResidual), dual residual \(outcome.dualResidual), \(outcome.iterations) iteration(s)): the model is infeasible, unbounded, ill-conditioned or has magnitudes beyond \(IPMWorker.magnitudeLimit), and the iterations cannot tell which; the simplex, or crossover: .lite, decides it"),
                iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        case .infeasibleOrUnbounded, .notConverging, .stalled:
            // "Infeasible or unbounded" is the worker's reading of a run that does not
            // converge (§8.2). An infeasible model, an unbounded one and a feasible, bounded
            // one whose normal equations lost the digits the residual needs all end that way,
            // so with crossover-lite it is handled like a stall: the simplex decides.
            // The iterations stopped making progress close to a solution: an ill-conditioned
            // problem, on which the normal equations lose the digits the residual needs. That
            // decides nothing about the problem. The simplex engine does, from the last
            // iterate, and whatever it concludes is the answer — a vertex, or a certificate.
            let residuals = "primal residual \(outcome.primalResidual), dual residual \(outcome.dualResidual), tolerance \(tolerances.ipmResidual)"
            guard crossover == .lite else {
                return plain(
                    .numericalFailure(
                        "the interior point stalled (\(residuals)): the problem is ill-conditioned; the simplex, or crossover: .lite, decides it"),
                    iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
            }
            let text = outcome.status == .stalled
                ? "the interior point stalled (\(residuals)): the problem is ill-conditioned; the simplex finished from its last iterate"
                : "the interior point did not converge (\(residuals), \(outcome.iterations) iteration(s)): it cannot tell an infeasible or unbounded model from an ill-conditioned one or from one with magnitudes beyond \(IPMWorker.magnitudeLimit); the simplex decided from its last iterate"
            warnings.append(text)
            await sink.warn(text)
            var (finished, reducedRun) = try await crossoverRun(
                on: scaled, outcome: outcome, presolve: pre, original: original, context: context, sink: sink,
                gate: &gate)
            // The vertex cannot be written as a point of the problem as given (§7.5).
            if finished.status == .numericalFailure(Simplex.unwrittenPresolvePoint) {
                return try await againWithoutPresolve()
            }
            if let again = try await certifiedOnTheOriginal(
                reducedEnded: finished.status,
                certificate: {
                    crossoverSimplex.mappedCertificate(of: &finished, by: reducedRun, presolve: pre, on: original)
                }) {
                return again
            }
            // A limit or a cancellation gives `.noSolution` (README §2.5), also when the
            // simplex was stopped at a feasible vertex; that vertex stays in `crossover`.
            let (answer, note) = InteriorPoint.answer(forCrossover: finished.base)
            var base = answer
            if case .noSolution = base.status { base.bound = stoppedBound(outcome, crossover: finished) }
            base.warnings = warnings + finished.warnings.filter { !warnings.contains($0) }
            base.defenses += eventsOfTheSecondSolve
            if let note {
                base.warnings.append(note)
                await sink.warn(note)
            }
            base.seconds = secondsSince(started)
            return try await certified(InteriorPointAnalysis(
                base: base, iterations: outcome.iterations, finalMu: outcome.mu,
                primalResidual: outcome.primalResidual, dualResidual: outcome.dualResidual, crossover: finished),
                reducedRun: reducedRun)
        case .stopped(let signal):
            return plain(.noSolution(stoppedBy: signal.stopReason), bound: stoppedBound(outcome), iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        case .numericalFailure(let message):
            return plain(.numericalFailure(message), iterations: outcome.iterations, mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        }

        // "Converged" is the worker's relative test on the standard form. Without crossover
        // the interior point is the answer, so it is measured on the problem as given before
        // anything is claimed for it: "optimal" below, or "unbounded" for an improving empty
        // column. The worker asked the same question before it stopped; this is the place
        // that answers for the status, whichever way the worker came out.
        // The converged interior point cannot be written as a point of the problem as given
        // (§7.5): asked before the point is judged, with or without crossover. With
        // crossover the interior point is still the record where the vertex is not optimal,
        // and a vertex of the same reduced problem is no better witness of a map that
        // already failed on one of its points.
        if Simplex.presolvePointIsUnwritten(outcome.x, presolve: pre) { return try await againWithoutPresolve() }
        if crossover == .none, let reason = answerRejection(of: outcome, presolve: pre, original: original) {
            return plain(
                .numericalFailure(InteriorPoint.refusalMessage(reason)), iterations: outcome.iterations,
                mu: outcome.mu, primal: outcome.primalResidual, dual: outcome.dualResidual)
        }

        // Converged. An empty column that improves forever makes the model unbounded (§5.3),
        // if the rest of it is feasible. The interior point shows that only when it satisfies
        // the problem as given; when it does not, crossover-lite decides below. The record was
        // proved on the problem as given before the iterations (above), by the ray check or in
        // whole numbers; one that proves nothing never comes here.
        if pre.unboundedColumn != nil,
           crossover == .none || unexplainedViolation(at: pre.expandPrimal(outcome.x), of: original) == 0 {
            let x = pre.expandPrimal(outcome.x)
            var answer = InteriorPointAnalysis(
                base: SolveRecord(
                    status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings,
                    violation: Violation(of: x, on: original)),
                iterations: outcome.iterations, finalMu: outcome.mu, primalResidual: outcome.primalResidual,
                dualResidual: outcome.dualResidual, crossover: nil)
            answer.presolveRay = recordedRay
            return try await withinTheCheck(
                answer, basis: pre.expandBasis(Basis.allLogical(for: pre.reduced)), on: original, context: context,
                sink: sink, started: started, deadline: deadline)
        }

        // The interior solution, mapped back to the original problem.
        let interiorX = pre.expandPrimal(outcome.x)
        let interiorY = pre.expandDual(outcome.y)
        let interiorObjective = original.objective(at: interiorX)
        let interior = SolveRecord(
            status: .optimal, objectiveValue: interiorObjective, bound: interiorObjective, primal: interiorX,
            dual: interiorY.map { flip * $0 },
            reducedCosts: original.reducedCosts(forDuals: interiorY).map { flip * $0 },
            seconds: secondsSince(started), warnings: warnings, violation: Violation(of: interiorX, on: original))

        guard crossover == .lite else {
            return try await certified(InteriorPointAnalysis(
                base: interior, iterations: outcome.iterations, finalMu: outcome.mu,
                primalResidual: outcome.primalResidual, dualResidual: outcome.dualResidual, crossover: nil))
        }

        // Crossover-lite (§8.4).
        var (crossed, reducedRun) = try await crossoverRun(
            on: scaled, outcome: outcome, presolve: pre, original: original, context: context, sink: sink,
            gate: &gate)
        // The interior point can be written and the vertex cannot (§7.5): presolve's map
        // fails on a point of this reduced problem, and the answer is the one of the run
        // without presolve, as everywhere else. The interior point is not returned in its
        // place: the uniform rule is the second solve.
        if crossed.status == .numericalFailure(Simplex.unwrittenPresolvePoint) {
            return try await againWithoutPresolve()
        }
        if let again = try await certifiedOnTheOriginal(
            reducedEnded: crossed.status,
            certificate: {
                crossoverSimplex.mappedCertificate(of: &crossed, by: reducedRun, presolve: pre, on: original)
            }) {
            return again
        }
        var base = interior
        if crossed.status == .optimal {
            // The vertex replaces the interior point; the record keeps this solve's warnings.
            base = crossed.base
            base.warnings = warnings + crossed.warnings.filter { !warnings.contains($0) }
        } else if case let violation = unexplainedViolation(at: interiorX, of: original),
                  case let unproven = crossed.status == .infeasible || violation > 0
                      ? nil : answerRejection(of: outcome, presolve: pre, original: original),
                  crossed.status == .infeasible || violation > 0 || unproven != nil {
            // "Converged" is the worker's word for residuals that are small relative to the
            // largest right-hand side of the presolved, scaled problem. It proves nothing. An
            // "infeasible" from `Simplex.postsolved` is a proof (it comes only with a dual ray
            // that `CompiledLP.farkasCheck` certifies on the problem as given, or for a crossed
            // bound), and a point that violates the problem as given is not a solution of it.
            // Nor is a point shown optimal whose duals do not prove its objective there within
            // `Tolerances.ipmResidual`: `answerRejection`, the check `crossover: .none` makes
            // before it calls a point optimal (specification v0.2 §4.1; review of group STB-08,
            // finding 2: before it, such a point was returned `.optimal`, its objective reported
            // as its bound). In each case what the simplex concluded is the answer, and an answer of
            // `.noSolution` carries the checked bound of the iterate's duals (§4.4, row STB-03.4),
            // never the interior objective.
            let text = crossed.status == .infeasible
                ? "crossover-lite proved the model infeasible; the interior point is not a solution of it"
                : violation > 0
                    ? "crossover-lite ended with \(crossed.status), and the interior point violates the problem as given by \(violation) (tolerance \(tolerances.primalFeasibility)); it is not returned"
                    : "crossover-lite ended with \(crossed.status), and the interior point is not proven optimal on the problem as given: \(unproven ?? ""); it is not returned"
            let (answer, note) = InteriorPoint.answer(forCrossover: crossed.base)
            base = answer
            if case .noSolution = base.status { base.bound = stoppedBound(outcome, crossover: crossed) }
            base.warnings = warnings + crossed.warnings.filter { !warnings.contains($0) } + [text]
            await sink.warn(text)
            if let note {
                base.warnings.append(note)
                await sink.warn(note)
            }
        } else {
            // The interior point holds on the problem as given and its duals prove its objective
            // there within the tolerance: it is the answer, with its objective as its bound
            // (row STB-03.4).
            let text = "crossover-lite ended with \(crossed.status); returning the interior solution"
            base.warnings.append(text)
            await sink.warn(text)
        }
        base.defenses += eventsOfTheSecondSolve
        base.seconds = secondsSince(started)
        return try await certified(InteriorPointAnalysis(
            base: base, iterations: outcome.iterations, finalMu: outcome.mu,
            primalResidual: outcome.primalResidual, dualResidual: outcome.dualResidual, crossover: crossed),
            reducedRun: reducedRun)
    }

    /// `answer`, the answer of a solve of `original`, as `Simplex.withinTheCheck` leaves an answer of
    /// `Simplex.solve`, where the checker of specification v0.2 §13.4 refuses its point, or accepts that of an
    /// "unbounded" whose ray may hold within a tolerance only:
    /// - the optimal vertex of `crossover`, with a nearer point if one is found, or "infeasible" if it is
    ///   proved that the checker accepts none. The simplex that crossover-lite runs with asks, from the
    ///   vertex's basis;
    /// - an "unbounded", with what is proved in its place (`Simplex.unboundedWithinTheCheck`): "unbounded" at
    ///   a point that the checker accepts beside a ray that holds with no tolerance, an optimum, or
    ///   "infeasible". The dual simplex asks, scaled as this solve, from the crossover's vertex, or from
    ///   `basis` where the claim is presolve's (`presolveRay`). That is what presolve knows of a vertex: the
    ///   logical basis takes an iteration for each row that does not hold at the columns' bounds. It is
    ///   made only where the point is refused or no ray in whole numbers is near presolve's: any other
    ///   claim costs a pass over the matrix for each.
    ///
    /// Where the answer changes, the run that gave it is this one's `crossover`, beside the iteration
    /// figures of the interior point, and has the ray of an "unbounded"; where it does not, the record has
    /// the warning that says so, and an "unbounded" keeps its ray. An optimal point without a vertex comes back
    /// as it is: an interior point (`crossover: .none`, or a crossover that ended without an optimum), and
    /// the point of a model that presolve solved alone.
    private func withinTheCheck(
        _ answer: InteriorPointAnalysis, basis: @autoclosure () -> Basis? = nil, on original: CompiledLP,
        context: SolveContext, sink: EventSink, started: UInt64, deadline: Deadline
    ) async throws -> InteriorPointAnalysis {
        let vertex: SimplexAnalysis
        let simplex: Simplex
        if let crossed = answer.crossover, crossed.status == answer.status, crossed.primal == answer.primal,
            answer.status == .optimal || answer.status == .unbounded {
            vertex = crossed
            simplex = answer.status == .optimal
                ? crossoverSimplex : Simplex(.dual, presolve: false, scaling: scaling, tolerances: tolerances)
        } else if answer.status == .unbounded, let ray = answer.presolveRay, let x = answer.primal,
            Simplex.isBeyondTheCheck(x, on: original) || original.wholeRay(near: ray) == nil {
            vertex = SimplexAnalysis(
                base: answer.base, method: .dual, basis: basis() ?? Basis.allLogical(for: original), iterations: 0,
                phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: ray, dualRay: nil)
            simplex = Simplex(.dual, presolve: false, scaling: scaling, tolerances: tolerances)
        } else {
            return answer
        }
        let checked = try await simplex.withinTheCheck(
            vertex, on: original, context: context, sink: sink, started: started, deadline: deadline)
        let added = checked.warnings.filter { !vertex.warnings.contains($0) }
        if added.isEmpty { return answer }

        // What the vertex's record alone said of its point goes with the point.
        let gone = vertex.warnings.filter { !checked.warnings.contains($0) }
        var base = checked.base
        base.warnings = answer.warnings.filter { !gone.contains($0) } + added
        base.defenses = answer.defenses + checked.defenses.dropFirst(vertex.defenses.count)
        // Presolve's "unbounded" stands with presolve's ray, and no simplex gave it.
        let stands = answer.crossover == nil && checked.status == answer.status && checked.primal == answer.primal
            && checked.primalRay == vertex.primalRay
        var result = InteriorPointAnalysis(
            base: base, iterations: answer.iterations, finalMu: answer.finalMu,
            primalResidual: answer.primalResidual, dualResidual: answer.dualResidual,
            crossover: stands ? nil : checked)
        result.presolveRay = stands ? answer.presolveRay : nil
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        return result
    }

    /// The checked bound (specification v0.2 §4.4) of row multipliers `y` of `problem`, in
    /// the minimization form, as the model reports it: a lower bound on a minimum, an upper
    /// bound on a maximum. By weak duality any `y` gives a valid bound or none in exact
    /// arithmetic. This one is `CompiledLP.dualBound`, computed in doubles and with its drop
    /// rule, and is as valid as that function is: the open findings on its rounding and on
    /// what it drops (specification v0.2, rows STB-03.1 and STB-03.2;
    /// `DualBoundReviewFindingTests`) hold for this bound too.
    func checkedBound(ofDuals y: [Double], on problem: CompiledLP) -> Double? {
        problem.dualBound(y: y, tolerance: tolerances.dualFeasibility).map { problem.reportedObjective($0.bound) }
    }

    /// Runs the interior-point iterations on a presolved, scaled problem.
    package func runInteriorPoint(
        on scaled: CompiledLP, context: SolveContext, sink: EventSink?, gate: inout WorkGate,
        acceptance: (@Sendable (IPMOutcome) -> String?)? = nil
    ) async throws -> IPMOutcome {
        var worker: IPMWorker
        do {
            worker = try IPMWorker(lp: scaled, config: self, watch: gate)
        } catch let signal as StopSignal {
            // Stopped while the pattern was analysed: the outcome of a run stopped at its
            // first check, which has no iterate either.
            return IPMOutcome(
                status: .stopped(signal), x: [Double](repeating: 0, count: scaled.n),
                y: [Double](repeating: 0, count: scaled.m), objective: scaled.c0, iterations: 0, mu: 0,
                primalResidual: .infinity, dualResidual: .infinity, gap: .infinity, warnings: [])
        }
        worker.threads = context.resolvedThreads
        worker.budget = ConcurrencyBudget(threads: context.resolvedThreads)
        worker.eventSink = sink
        worker.acceptance = acceptance
        return try await worker.run(gate: &gate)
    }

    /// Crossover-lite: the simplex engine, started from a crash on the interior point, on the
    /// same scaled problem; the result is postsolved to `original`.
    ///
    /// An interior-point method converges to the middle of the optimal face, which on a
    /// degenerate problem is not a vertex. A crash from there followed by phase 1 can land on
    /// a vertex off that face and leave phase 2 a long way to walk back. The duals say which
    /// columns rest on a bound in every optimal solution, so the crash first works on the
    /// problem with those columns held there — any vertex of that face is optimal. The basis
    /// of that vertex need not be dual feasible, so the interior-point duals, which are, are
    /// then pushed onto it (at most one pivot per held column in the basis). The run on the
    /// real bounds that ends the crossover costs a few iterations when the identification
    /// was right and is still correct when it was not.
    ///
    /// The engine judges its vertex on the scaled copy. An optimal vertex is measured, as
    /// `Simplex.solve` measures its scaled run's answer, on the problem before scaling, the
    /// presolved one (`Simplex.unscaledViolation`, specification v0.2 §4.1, §4.2): where it
    /// does not hold, the warning of that check is given and the simplex solves the presolved
    /// problem again without scaling from the vertex's basis, and the table of §4.2 chooses
    /// between the two answers (`Simplex.secondRun`; `verification/lean/UnscaledResolve.lean`:
    /// no answer comes back optimal with a violation beyond `Simplex.nearMissFactor` times the
    /// tolerances). Review of group STB-08, finding 3 (`neos-3135526-osun`: a vertex 537 times
    /// the relative rule off one row, returned as optimal).
    package func runCrossover(
        on scaled: CompiledLP, outcome ipm: IPMOutcome, presolve pre: Presolve, original: CompiledLP,
        context: SolveContext, sink: EventSink?, gate: inout WorkGate
    ) async throws -> SimplexAnalysis {
        try await crossoverRun(
            on: scaled, outcome: ipm, presolve: pre, original: original, context: context, sink: sink, gate: &gate
        ).analysis
    }

    /// `runCrossover`, with the engine's answer of the presolved problem beside the postsolved one:
    /// the measure of the postsolve reads what that answer missed (`certifiedAfterPostsolve`).
    private func crossoverRun(
        on scaled: CompiledLP, outcome ipm: IPMOutcome, presolve pre: Presolve, original: CompiledLP,
        context: SolveContext, sink: EventSink?, gate: inout WorkGate
    ) async throws -> (analysis: SimplexAnalysis, reducedRun: SimplexOutcome) {
        let point = ipm.x
        let reduced = pre.reduced
        var face: [BoundChange] = []
        face.reserveCapacity(ipm.restingAtLower.count + ipm.restingAtUpper.count)
        for column in ipm.restingAtLower {
            let j = Int(column)
            let bound = j < reduced.n ? reduced.xl[j] : reduced.rl[j - reduced.n]
            if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
        }
        for column in ipm.restingAtUpper {
            let j = Int(column)
            let bound = j < reduced.n ? reduced.xu[j] : reduced.ru[j - reduced.n]
            if bound.isFinite { face.append(BoundChange(column: column, lower: bound, upper: bound)) }
        }
        let started = Deadline.now
        let strategy = crossoverSimplex
        // The engine works on the interior point's scaled copy and keeps the presolved problem
        // as the one before scaling: an "unbounded" it concludes is checked there
        // (specification v0.2 §4.1).
        var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)
        var outcome = try await engine.run(
            method: .primal, warmStart: .primalPoint(point), cutoff: nil, iterationLimit: nil, gate: &gate,
            face: face, faceDuals: ipm.y)
        // As in `Simplex.solveReduced`: the problem before scaling is `reduced` in both callers,
        // and the engine's values come back in its space. The second run starts from the basis
        // reached, under this solve's gate.
        var warnings: [String] = []
        if scaling != .none, outcome.status == .optimal,
            let violation = Simplex.unscaledViolation(of: outcome, on: reduced, tolerances: strategy.tolerances) {
            let text = Simplex.unscaledWarning(violation)
            warnings.append(text)
            await sink?.warn(text)
            outcome = try await strategy.secondRun(
                first: outcome, on: reduced, context: context, sink: sink, gate: &gate,
                faults: SimplexFaultInjection())
        }
        // The vertex was accepted under the engine's relative rule, with this solve's tolerances
        // (`crossoverSimplex`): its record gets the warning of specification v0.2 §4.3 under the
        // conditions of `Simplex.solve`'s, and the listener hears it, as it hears the engine's
        // own warnings (fix cycle of the closing review of group STB-04, B1 and B2).
        // An "unbounded" from presolve's record is made there only where the record is proved
        // on the problem as given, by the ray check (specification v0.2 §4.1 as revised on
        // 2026-12-12) or in whole numbers. `solve` asks before it iterates and never comes here
        // with a record that proves nothing.
        let (analysis, floorWarning) = Simplex.postsolvedWithRoundingFloorWarning(
            outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
            relativeRule: tolerances, rayTolerance: tolerances.dualFeasibility)
        if let floorWarning { await sink?.warn(floorWarning) }
        return (analysis, outcome)
    }
}

/// The analysis of an interior-point solve (§11.3).
public struct InteriorPointAnalysis: AnalysisDecorator, BasisProviding {
    public internal(set) var base: SolveRecord
    /// Interior-point iterations.
    public let iterations: Int
    public let finalMu: Double
    /// The primal residual of the last iterate as the iterations measure it: on the
    /// presolved, scaled problem in standard form, relative to 1 + its largest right-hand
    /// side. It is not the violation of the model's rows; `CompiledLP.maxViolation(at:)` at
    /// `primal` gives that.
    public let primalResidual: Double
    /// The dual residual of the last iterate, measured the same way, relative to 1 + the
    /// largest cost of that problem.
    public let dualResidual: Double
    /// When crossover ran; its basis is what branch and bound reuses. It keeps the simplex's
    /// own status: when a limit or a cancellation stopped the simplex at a feasible vertex,
    /// this says `.feasible(stoppedBy:)` and holds the vertex, while the analysis itself
    /// says `.noSolution(stoppedBy:)`. Also, with and without crossover, the second solve of a
    /// postsolved answer that did not hold on the problem as given, where the answer is not
    /// that first one (`postsolveRepairs`), and the run that gave the answer in place of an
    /// "unbounded" whose point the checker of specification v0.2 §13.4 refuses.
    public let crossover: SimplexAnalysis?
    /// The ray that proved presolve's record of a column that improves forever on the problem as
    /// given (`Simplex.provenPresolveRay`), with the answer `.unbounded` that rests on it; `nil`
    /// with every other answer. An "unbounded" of the crossover's simplex, or one that got
    /// another point because the checker refuses the first, has its ray in `crossover`.
    package var presolveRay: [Double]? = nil
    /// How often the answer was measured on the problem as given after the postsolve
    /// (specification v0.2 §13.1, step DEF-01.6): 1 for an optimal answer that came through the
    /// postsolve of a presolve that recorded a step, 0 otherwise. So 0 too where presolve
    /// recorded steps and the answer is that of a solve made again without it.
    package var postsolveChecks = 0
    /// What that measure found the postsolved answer to violate, `nil` where it held or was
    /// not measured; kept when the answer returned is the second solve's.
    package var postsolveViolation: OptimalityViolation? = nil
    /// How many second solves the measure started: 1 where the postsolved answer did not
    /// hold, by more than the crossover's answer of the presolved problem had missed already,
    /// whichever of the two answers came back; 0 otherwise.
    package var postsolveRepairs = 0

    public init(
        base: SolveRecord, iterations: Int, finalMu: Double, primalResidual: Double, dualResidual: Double,
        crossover: SimplexAnalysis?
    ) {
        self.base = base
        self.iterations = iterations
        self.finalMu = finalMu
        self.primalResidual = primalResidual
        self.dualResidual = dualResidual
        self.crossover = crossover
    }

    public var finalBasis: Basis? { crossover?.basis }
}
