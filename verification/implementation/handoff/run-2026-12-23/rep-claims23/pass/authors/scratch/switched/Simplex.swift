// The public simplex strategy (specification §7, §11.2) and its analysis (§11.3).

import ZTronLPCore
import ZTronLPNumerics

/// Bounded-variable revised simplex, primal or dual: one value, configured once, reusable and
/// safe to run concurrently (each run allocates its own engine).
public struct Simplex: SolverStrategy {
    /// Which method drives the solve.
    public enum Method: Sendable, Hashable { case primal, dual }

    /// How the entering column (primal) is priced (§7.1).
    public enum Pricing: Sendable, Hashable {
        /// Largest reduced cost.
        case dantzig
        /// Devex reference weights (default).
        case devex
        /// Exact steepest-edge weights; one extra solve per iteration.
        case steepestEdge
        /// Devex over one of `sections` column sections per iteration.
        case partial(sections: Int)
    }

    /// Which basis factorization strategy to use (§6.3).
    public enum Factorization: Sendable, Hashable {
        /// Dense LU up to 1,500 rows, sparse QR above.
        case automatic
        case denseLU
        case sparseQR
    }

    /// When the anti-stalling perturbation is applied (§7.3).
    public enum Perturbation: Sendable, Hashable {
        case off
        /// From the first iteration: the dual method perturbs its costs, the primal method its
        /// bounds. Not under the boxes of dual phase 1, whose subproblem is solved on the costs
        /// as they are, and the primal method not in a clean-up.
        case always
        /// After 1,000 iterations without progress with more than 30% of basics at a bound. The
        /// dual method also perturbs its costs, once per run, when its objective has not grown
        /// for 1,000 iterations, whatever the share of basics at a bound: its stalls are dual
        /// degenerate, with the basic variables far from their bounds.
        case onStall
        /// The dual method perturbs its costs at its start, once in a run, when more than 30% of
        /// the nonbasic reduced costs of the basis it starts from are zero within the dual
        /// tolerance, and otherwise does as `.onStall`; the primal method does as `.onStall`
        /// (specification v0.2 §4.6). The start is before the first iteration, unless dual
        /// phase 1 runs first: then it is the entry of phase 2, after the iterations of phase 1,
        /// or, where phase 1 stops at its budget, the entry inside the ±1e6 boxes from the
        /// basis the start was entered with. A run that starts from `WarmStart.incremental`, a
        /// node of branch and bound, is not perturbed at its start, nor is the second run of a
        /// solve started so (§4.2), and neither is a run with a cutoff. The default.
        case automatic

        /// Whether a stall is answered with a perturbation: `.onStall`, and `.automatic`, which
        /// is `.onStall` in everything but the dual method's start.
        var waitsForAStall: Bool { self == .onStall || self == .automatic }
    }

    /// Whether the point returned with an answer of "infeasible" carries its violation
    /// (specification v0.2 §4.3; an open choice, §13.17 item 15).
    ///
    /// With such an answer the simplex returns the point its run ended on, and makes no claim
    /// about it: the answer's claim is about the model, a certified infeasibility, which proves
    /// what its check proves (`CompiledLP.farkasCheck` for a dual ray), and says nothing of
    /// where the point lies. The answer of a bound crossed in the problem as given, decided
    /// before presolve, returns no point. Both readings of step STB-04.2 are built; which one
    /// stays is decided on measurements.
    public enum InfeasiblePointViolation: Sendable, Hashable {
        /// The record's `violation` is `nil` (default: "an infeasible LP has `nil`").
        case omitted
        /// The record's `violation` is that of the point, as for every other point returned
        /// ("whenever a point is returned").
        case measured
    }

    /// How a method concludes after it has pivoted, while the factorization it holds carries
    /// updates (specification v0.2 §5.11; an open choice, §13.17 item 55).
    ///
    /// Before a method says "optimal", "infeasible" or "unbounded" on a factorization that
    /// carries updates, it computes its iterate once more and decides on that one. Both ways
    /// of computing it are built.
    public enum Conclusion: Sendable, Hashable {
        /// Through the factorization the method holds, with its updates, when the solve error
        /// of that factorization is at or below `rebuildSolveErrorTolerance`, and after a
        /// factorization built afresh when it is above: what HiGHS does with its option
        /// `no_unnecessary_rebuild_refactor` at its default, true. The default.
        case onKeptFactors
        /// After a factorization built afresh, whatever the factorization held: no solve
        /// error is measured.
        case afterRefactoring
    }

    public let method: Method
    public let pricing: Pricing
    public let factorization: Factorization
    public let perturbation: Perturbation
    public let maxIterations: Int?
    public let presolve: Bool
    public let scaling: ScalingMode
    public let tolerances: Tolerances
    public let infeasiblePointViolation: InfeasiblePointViolation
    public let conclusion: Conclusion
    /// The largest solve error of the factorization a method holds with which
    /// `Conclusion.onKeptFactors` concludes through it: the 1e-8 of HiGHS's option
    /// `rebuild_refactor_solution_error_tolerance` by default. The error is compared with the
    /// value as it is given, so a value below 0 keeps no factorization; HiGHS reads 0 or less
    /// as "do not measure, keep the factorization", which this does not. Not read with
    /// `Conclusion.afterRefactoring`.
    public let rebuildSolveErrorTolerance: Double

    /// Fault hooks set on the engine of a solve; a test sets them (rule L6).
    package var faults = SimplexFaultInjection()
    /// The options of the presolve of a solve (specification v0.2 §13.1, step DEF-01.5: the
    /// fault hook of the certified postsolve travels here); the default options unless a
    /// test changes them.
    package var presolveOptions = Presolve.Options()

    public init(
        _ method: Method = .dual,
        pricing: Pricing = .devex,
        factorization: Factorization = .automatic,
        perturbation: Perturbation = .automatic,
        maxIterations: Int? = nil,
        presolve: Bool = true,
        scaling: ScalingMode = .geometricEquilibration,
        tolerances: Tolerances = .default,
        infeasiblePointViolation: InfeasiblePointViolation = .omitted,
        conclusion: Conclusion = .onKeptFactors,
        rebuildSolveErrorTolerance: Double = Simplex.defaultRebuildSolveErrorTolerance
    ) {
        self.method = method
        self.pricing = pricing
        self.factorization = factorization
        self.perturbation = perturbation
        self.maxIterations = maxIterations
        self.presolve = presolve
        self.scaling = scaling
        self.tolerances = tolerances
        self.infeasiblePointViolation = infeasiblePointViolation
        self.conclusion = conclusion
        self.rebuildSolveErrorTolerance = rebuildSolveErrorTolerance
    }

    public var engineName: String {
        method == .primal ? "Simplex(.primal)" : "Simplex(.dual)"
    }

    /// The row count up to which `.automatic` picks the dense LU basis.
    public static let denseBasisLimit = SimplexConstants.denseBasisLimit

    /// The `rebuildSolveErrorTolerance` of a configuration that names none.
    public static let defaultRebuildSolveErrorTolerance = SimplexConstants.rebuildSolveErrorTolerance

    /// The factorization strategy this configuration uses for a problem with `m` rows.
    public func makeFactorization(rows m: Int) -> any BasisFactorization {
        switch factorization {
        case .denseLU:
            return DenseLUBasis(dropTolerance: tolerances.dropZero)
        case .sparseQR:
            return SparseQRBasis(dropTolerance: tolerances.dropZero)
        case .automatic:
            if m <= Self.denseBasisLimit {
                return DenseLUBasis(dropTolerance: tolerances.dropZero)
            }
            return SparseQRBasis(dropTolerance: tolerances.dropZero)
        }
    }

    /// The iteration cap of a solve: `maxIterations`, or a bound generous enough never to bind
    /// on a healthy solve yet finite, so the engine terminates (rule L3).
    public func iterationCap(rows m: Int, columns n: Int) -> Int {
        maxIterations ?? Swift.max(50_000, 100 * (m + n))
    }

    /// A worker-owned engine for `lp`: scales the problem as configured, picks the
    /// factorization and attaches the run-level resources. No presolve — callers that solve a
    /// sequence of related problems (branch and bound) need a fixed column space.
    package func makeEngine(for lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        let relaxed = lp.relaxed()
        let working = lp.scaling == nil ? Scaler.scale(relaxed, mode: scaling) : relaxed
        var engine = SimplexEngine(lp: working, strategy: self, factorization: makeFactorization(rows: working.m))
        // A problem that arrives scaled brings no copy of what it was before: the engine's
        // checks are then made on its own.
        if lp.scaling == nil { engine.given = relaxed }
        engine.metalPolicy = context.metal
        engine.kernelProvider = context.candidateKernels
        engine.threads = context.resolvedThreads
        return engine
    }

    /// An engine of a whole solve, or of the crossover that ends an interior-point solve: on
    /// `working`, the scaled copy of `given`, the presolved problem, which the engine keeps as
    /// its problem before scaling, with the run-level resources of `context` and its events
    /// sent to `sink`.
    package func engine(
        on working: CompiledLP, given: CompiledLP, context: SolveContext, sink: EventSink?
    ) -> SimplexEngine {
        var engine = SimplexEngine(lp: working, strategy: self, factorization: makeFactorization(rows: working.m))
        // As in `makeEngine`: a problem that carries scale factors of its own (one that
        // arrived scaled, with the presolve off or its infeasibility found by presolve: a
        // presolve that reduces hands on a problem without factors, whatever it removes) is
        // not one before scaling. The engine's copy composes the factors and its values come
        // back in the space before all of them.
        engine.given = given.scaling == nil ? given : nil
        engine.metalPolicy = context.metal
        engine.kernelProvider = context.candidateKernels
        engine.threads = context.resolvedThreads
        engine.budget = ConcurrencyBudget(threads: context.resolvedThreads)
        engine.eventSink = sink
        engine.faults = faults
        return engine
    }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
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
            // Only SolverError leaves this function; `.finished` is still the last event (L10).
            await sink.finish(status: .numericalFailure("\(error)"), seconds: secondsSince(started))
            throw error
        }
    }

    private func solve(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64
    ) async throws -> SimplexAnalysis {
        var warnings: [String] = []
        func warn(_ text: String) async {
            warnings.append(text)
            await sink.warn(text)
        }
        if problem.hasIntegerColumns {
            await warn("the model has integer columns; the simplex engine solves its LP relaxation")
        }

        // A branch-and-bound style warm start names bound changes: they are part of the problem.
        var original = problem.relaxed()
        var warmStart = context.warmStart
        if case .incremental(let parent, let changes) = warmStart {
            original = original.applying(changes)
            // The changes are in the problem now. The start stays a node's: the engine does
            // not perturb it at the start (`Perturbation.automatic`, specification v0.2 §4.6).
            warmStart = .incremental(parent: parent, changes: [])
        }
        // A presolve that runs hands on a problem without scale factors, whatever it removes, and
        // a run without presolve that answers in its place is in the same numbers: those of the
        // problem that arrived.
        if presolve { original = original.withoutScaleFactors }

        // A lower bound above its upper bound makes the problem infeasible whatever else it
        // holds. Decided here, on the problem as given: the presolve has no certificate for
        // it and the engine would judge bounds the presolve has shifted. No combination of
        // rows proves a crossed bound, so there is no dual ray; the warning names the bound.
        if let crossed = original.firstCrossedBound(tolerance: tolerances.primalFeasibility) {
            await warn("the model is infeasible: \(crossed)")
            return SimplexAnalysis(
                base: SolveRecord(status: .infeasible, seconds: secondsSince(started), warnings: warnings),
                method: method, basis: Basis.allLogical(for: original), iterations: 0,
                phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
        }

        let deadline = Deadline.after(seconds: context.timeLimit)
        // Presolve is a stage of the solve: it asks between its passes whether to stop (rule L1).
        let watch = WorkGate(deadline: deadline)
        guard
            let pre = Presolve.run(
                original, tolerances: tolerances, mode: presolve ? .full : .off,
                options: presolveOptions.auditing(context.audit), stop: { watch.pendingStop != nil })
        else {
            return stoppedInSetUp(watch.pendingStop ?? .cancelled, original: original, started: started, warnings: warnings)
        }
        if presolve {
            await sink.emit(
                .presolved(
                    rows: pre.reduced.m, columns: pre.reduced.n, removedRows: pre.removedRows,
                    removedColumns: pre.removedColumns))
        }

        switch pre.outcome {
        case .infeasible(let reason):
            // Presolve has no certificate of its own. The unpresolved problem gives one, and
            // settles the status independently of the presolve's tolerance.
            await warn("presolve found the model infeasible (\(reason)); solving without presolve for the certificate")
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings)
        case .solved:
            let x = pre.expandPrimal([])
            // Presolve gives a column it removed by rule P5 or P6 its value back by a division
            // by the column's entry, and beside a tiny entry the quotient is no double
            // (specification v0.2 §7.5). The reduced point here is the empty one. Where the
            // postsolved point has a coordinate that is not finite, presolve's map says
            // nothing about the problem as given: it is solved again without presolve, under
            // the same deadline, and that run's answer is the answer (the shape of the ray
            // check below).
            if Self.presolvePointIsUnwritten([], presolve: pre) {
                await warn(Self.unwrittenPresolvePoint)
                return try await solveReduced(
                    original: original, pre: .identity(original), warmStart: warmStart, context: context,
                    sink: sink, started: started, deadline: deadline, warnings: warnings)
            }
            let y = pre.expandDual([])
            // Presolve fixed every column and removed every row under its own tolerances: the
            // point is measured, and reported where a relative rule of presolve let a row pass
            // (specification v0.2 §4.3: since its revision of 2026-12-12 not the empty-row
            // check, which lets through what rounding explains; still the collapse of a
            // column's crossed bounds, behind a singleton row).
            let violation = Self.absoluteViolation(of: x, on: original)
            let text = Self.roundingFloorWarning(
                for: x, violation: violation, on: original, tolerances: tolerances, presolve: pre)
            if let text { await warn(text) }
            // The reduced problem has no column and no row: its point is the empty one, and
            // the basis is expanded with it, so that a slack column presolve removed is named
            // by the value `expandPrimal` gave it (fix cycle of PRE-10, defect C).
            // The ray is presolve's own, of the problem as given: the improving column and
            // the slack columns that move with it (defect B). Presolve's claim is checked
            // like every other "unbounded" (specification v0.2 §4.1 as revised on 2026-12-12):
            // the ray is put to the ray check on the problem as given, at the tolerance the
            // engine's own check uses, and looked for in whole numbers where its fall alone is
            // too small (`provenPresolveRay`). A record whose ray does not pass proves nothing, and
            // the problem as given is solved again without presolve: that run's answer is
            // the answer (the shape of presolve's "infeasible" above).
            let provenRay = Self.provenPresolveRay(pre, on: original, tolerance: tolerances.dualFeasibility)
            if pre.unboundedColumn != nil, provenRay == nil {
                await warn(Self.refusedPresolveRay)
                return try await solveReduced(
                    original: original, pre: .identity(original), warmStart: warmStart, context: context,
                    sink: sink, started: started, deadline: deadline, warnings: warnings)
            }
            if let ray = provenRay {
                let unbounded = SimplexAnalysis(
                    base: SolveRecord(
                        status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings,
                        violation: violation),
                    method: method, basis: pre.expandBasis(Basis(status: [], basic: []), primal: []), iterations: 0,
                    phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: ray, dualRay: nil)
                // The point is presolve's, by presolve's tolerances: the checker's limit is asked of it too.
                return try await withinTheCheck(
                    unbounded, on: original, context: context, sink: sink, started: started, deadline: deadline)
            }
            let objective = original.objective(at: x)
            let flip: Double = original.sense == .maximize ? -1 : 1
            let d = original.reducedCosts(forDuals: y)
            let solved = SimplexAnalysis(
                base: SolveRecord(
                    status: .optimal, objectiveValue: objective, bound: objective, primal: x,
                    dual: y.map { flip * $0 }, reducedCosts: d.map { flip * $0 },
                    seconds: secondsSince(started), warnings: warnings, violation: violation),
                method: method, basis: pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: []),
                iterations: 0,
                phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
            // Specification v0.2 §13.1 (defense D1, steps DEF-01.3 and DEF-01.4): an answer
            // that is the postsolve's alone is measured on the problem as given like any
            // other, and solved again without presolve where it does not hold.
            let certified = try await certifiedAfterPostsolve(
                solved, reducedRun: nil, presolve: pre, on: original, context: context, sink: sink,
                started: started, deadline: deadline, warnings: warnings)
            // §13.17 item 101: a point that holds can still be short of the optimum by what a forcing row
            // gave up as rounding, where another row multiplies it.
            let whole = try await withWhatForcingRowsGaveUp(
                certified, expanded: solved, presolve: pre, on: original, context: context, sink: sink,
                started: started, deadline: deadline)
            let checked = try await withinTheCheck(
                whole, on: original, context: context, sink: sink, started: started, deadline: deadline)
            let claimed = try await pastTheCertificate(
                checked, on: original, context: context, sink: sink, started: started, deadline: deadline)
            let settled = try await unlessItFallsForEver(
                claimed, on: original, context: context, sink: sink, started: started, deadline: deadline)
            return try await orWithoutPresolve(
                settled, presolve: pre, on: original, warmStart: warmStart, context: context, sink: sink,
                started: started, deadline: deadline)
        case .reduced:
            return try await solveReduced(
                original: original, pre: pre, warmStart: warmStart, context: context, sink: sink,
                started: started, deadline: deadline, warnings: warnings)
        }
    }

    /// The result of a solve told to stop while it presolved or scaled: no engine exists yet,
    /// so there is no iterate, and the basis is the all-logical one of `original`. (The
    /// callers pass `pendingStop ?? .cancelled`; once `pendingStop` has said "stop" it never
    /// returns `nil`, so the fallback is not reached.)
    private func stoppedInSetUp(
        _ signal: StopSignal, original: CompiledLP, started: UInt64, warnings: [String]
    ) -> SimplexAnalysis {
        SimplexAnalysis(
            base: SolveRecord(
                status: .noSolution(stoppedBy: signal.stopReason), seconds: secondsSince(started), warnings: warnings),
            method: method, basis: Basis.allLogical(for: original), iterations: 0,
            phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
    }

    /// Scales and solves the presolved problem, then maps everything back to `original`. Called too for
    /// a solve of `original` from a basis, with the identity presolve (`withWhatForcingRowsGaveUp`).
    func solveReduced(
        original: CompiledLP, pre: Presolve, warmStart: WarmStart, context: SolveContext,
        sink: EventSink, started: UInt64, deadline: Deadline, warnings: [String],
        defenses: DefenseLog = DefenseLog()
    ) async throws -> SimplexAnalysis {
        var warnings = warnings
        let reduced = pre.reduced
        let watch = WorkGate(deadline: deadline)
        guard let scaled = Scaler.scale(reduced, mode: scaling, stop: { watch.pendingStop != nil }) else {
            return stoppedInSetUp(watch.pendingStop ?? .cancelled, original: original, started: started, warnings: warnings)
        }
        var engine = self.engine(on: scaled, given: reduced, context: context, sink: sink)

        // Map the warm start into the reduced problem's space.
        let mapped: WarmStart
        switch warmStart {
        case .none, .crash:
            mapped = warmStart
        case .basis(let basis):
            if basis.status.count == original.n + original.m {
                mapped = .basis(pre.reduceBasis(basis))
            } else {
                warnings.append("the warm-start basis does not fit the problem and was ignored")
                mapped = .none
            }
        case .primalPoint(let point):
            if point.count == original.n {
                mapped = .primalPoint(pre.reducePrimal(point))
            } else {
                warnings.append("the warm-start point does not fit the problem and was ignored")
                mapped = .none
            }
        case .incremental(let parent, _):
            // A node's start, its changes already in the problem (`solve`): the parent's basis,
            // mapped as a `.basis` start is, and still a node's start to the engine.
            if parent.status.count == original.n + original.m {
                mapped = .incremental(parent: pre.reduceBasis(parent), changes: [])
            } else {
                warnings.append("the warm-start basis does not fit the problem and was ignored")
                mapped = .none
            }
        }

        var gate = WorkGate(deadline: deadline)
        var outcome = try await engine.run(
            method: method, warmStart: mapped, cutoff: nil, iterationLimit: nil, gate: &gate)
        outcome.defenses = defenses
        outcome.defenses.merge(engine.defenseLog)
        // The engine judged optimality on the scaled problem. `.optimal` is a claim about the
        // problem as given, so the answer is measured there (B1-02). Where it does not hold,
        // the unscaled problem is solved from the basis reached: there the engine's
        // tolerances are the model's own. That run may only improve the answer: the table of
        // specification v0.2 §4.2 chooses between the two (`secondRun`). Where it leaves no answer,
        // or an optimum that its own duals do not prove, further runs on the scaled problem are asked for
        // one that is proved (`provedAnswer`, `unlessAProofContradicts`).
        var scaledRun: SimplexOutcome? = ZZMutant.name == "scaled-claim" ? outcome : nil
        if scaling != .none, outcome.status == .optimal,
            let violation = Self.unscaledViolation(of: outcome, on: reduced, tolerances: tolerances) {
            let text = Self.unscaledWarning(violation)
            warnings.append(text)
            await sink.warn(text)
            scaledRun = outcome
            outcome = try await secondRunOrProvedAnswer(
                first: outcome, on: reduced, isPresolved: !pre.isIdentityMapping, context: context, sink: sink,
                gate: &gate)
        }
        // Specification v0.2 §7.5: the reduced problem ended with a ray of the reduced space,
        // and a rule beyond v0.1 fired. The claim is mapped back and measured on the problem as
        // given (`mappedCertificate`). Where it is proved there beyond the tolerances it is the
        // answer, and nothing is solved again. Where it is not, the problem as given is
        // solved again without presolve, under the same deadline (what is left of it, not a
        // fresh limit) and from the caller's own start; that run's answer and certificate
        // are the answer, and its counts are that run's. One warning names the second solve;
        // the identity presolve used no rule, so this happens at most once. A second solve that
        // ends without an answer, at the deadline as a rule, takes no claim away that passes the
        // engine's checks: that claim is the answer then, and a warning says so. Before that an "infeasible" of the
        // run without scaling, beside a scaled run that had ended optimal, is held against what further runs on the
        // reduced problem prove: an optimum that contradicts it takes its place (`unlessAProofContradicts`).
        var claim: (analysis: SimplexAnalysis, roundingFloorWarning: String?)? = nil
        if let text = Self.certificateSolve(after: pre, reducedStatus: outcome.publicStatus) {
            func record() -> (analysis: SimplexAnalysis, roundingFloorWarning: String?) {
                Self.postsolvedWithRoundingFloorWarning(
                    outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
                    infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                    rayTolerance: tolerances.dualFeasibility)
            }
            var mapped = record()
            let certificate = mappedCertificate(of: &mapped.analysis, by: outcome, presolve: pre, on: original)
            if certificate != .proves {
                warnings.append(text)
                await sink.warn(text)
                let second = try await solveReduced(
                    original: original, pre: .identity(original), warmStart: warmStart, context: context,
                    sink: sink, started: started, deadline: deadline, warnings: warnings,
                    defenses: outcome.defenses)
                guard certificate == .passes, case .noSolution = second.status else { return second }
                if ZZMutant.name != "standing-step", let scaledRun {
                    outcome = try await unlessAProofContradicts(
                        outcome, first: scaledRun, on: reduced, context: context, sink: sink, gate: &gate)
                    mapped = record()
                }
                if case .optimal = outcome.status {
                    warnings = second.warnings
                    if ZZMutant.name != "half-record" {
                    outcome.iterations += second.iterations
                    outcome.phase1Iterations += second.phase1Iterations
                    outcome.refactorizations += second.refactorizations
                    }
                    for event in second.defenses { outcome.defenses.record(event.kind, event.detail) }
                } else {
                    let note = Self.mappedClaimStandsWarning(secondSolveEnded: second.status)
                    await sink.warn(note)
                    mapped.analysis = Self.standing(
                        mapped.analysis, after: second, warning: note, seconds: secondsSince(started))
                }
            }
            if case .optimal = outcome.status {} else { claim = mapped }
        }
        // "Infeasible" of the reduced problem is a claim about the problem as given, and its ray,
        // mapped back, proves nothing there beyond the last places the rows are known to: a row
        // that presolve took columns out of does not show what its side was known to
        // (`reducedClaimIsWithinRounding`). The problem as given is solved again without presolve,
        // under the same deadline, and that run's answer is the answer. The identity presolve
        // takes nothing out, so this happens at most once.
        if Self.reducedClaimIsWithinRounding(
            outcome, presolve: pre, original: original, tolerance: tolerances.primalFeasibility) {
            warnings.append(Self.reducedClaimIsWithinRoundingWarning)
            await sink.warn(Self.reducedClaimIsWithinRoundingWarning)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        // An "infeasible" of a problem that the rules of v0.1 alone presolved has no step above that asks it again.
        // The run without scaling can have made it as well, and it is held against the same further runs. Whatever
        // else that run ended at has been held against them (`secondRunOrProvedAnswer`).
        if ZZMutant.name != "v01-step", ZZMutant.name == "claim-twice" || claim == nil, ZZMutant.name == "identity-too" || !pre.isIdentityMapping,
            let scaledRun, ZZMutant.name == "optimum-twice" || outcome.status == .infeasible {
            outcome = try await unlessAProofContradicts(
                outcome, first: scaledRun, on: reduced, context: context, sink: sink, gate: &gate)
        }
        // The answer would be "unbounded" from presolve's record of a column that improves
        // forever, and the record's ray does not pass the ray check on the problem as given, nor
        // in whole numbers (specification v0.2 §4.1 as revised on 2026-12-12): the record proves
        // nothing (`presolveRecordIsRefused`). The
        // problem as given is solved again without presolve, and that run's answer is the
        // answer. The identity presolve records no column, so this happens at most once.
        // The engine's point of the reduced problem is finite and presolve's point of the
        // problem as given is not (a value of rule P5 or P6 that is no double, specification
        // v0.2 §7.5): whatever the status, the record would carry that point. Presolve's map
        // says nothing about the problem as given, which is solved again without presolve,
        // under the same deadline; that run's answer is the answer. The identity presolve
        // changes no point, so this happens at most once.
        if Self.presolvePointIsUnwritten(for: outcome, presolve: pre) {
            warnings.append(Self.unwrittenPresolvePoint)
            await sink.warn(Self.unwrittenPresolvePoint)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        if Self.presolveRecordIsRefused(
            for: outcome, presolve: pre, original: original, tolerance: tolerances.dualFeasibility) {
            warnings.append(Self.refusedPresolveRay)
            await sink.warn(Self.refusedPresolveRay)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        // The engine called the reduced problem unbounded, no ray proved it, there or on the
        // factors made afresh, and the claim was withdrawn (§4.1). That says nothing about the
        // problem as given, whose scaling and vertices are others, and it is no answer: that
        // problem is solved again without presolve, under the same deadline, and what that run
        // says is the answer, a claim with its own proof, or the failure of its own. The identity
        // presolve is the problem as given, so this happens at most once.
        if !pre.isIdentityMapping, case .numericalFailure(Self.unverifiedRay) = outcome.status {
            warnings.append(Self.unverifiedReducedRay)
            await sink.warn(Self.unverifiedReducedRay)
            return try await solveReduced(
                original: original, pre: .identity(original), warmStart: warmStart, context: context,
                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        let (analysis, floorWarning) = claim ?? Self.postsolvedWithRoundingFloorWarning(
            outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
            infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
            rayTolerance: tolerances.dualFeasibility)
        if let floorWarning { await sink.warn(floorWarning) }
        // Specification v0.2 §13.1 (defense D1, steps DEF-01.3 and DEF-01.4): measured on the
        // problem as given, and solved again without presolve where the postsolve broke it.
        let certified = try await certifiedAfterPostsolve(
            analysis, reducedRun: outcome, presolve: pre, on: original, context: context, sink: sink,
            started: started, deadline: deadline, warnings: warnings)
        // Measured for what no feasibility shows (§13.17 item 101): the slack that forcing rows gave up as
        // rounding, where the duals value it at more than that. Solved again from the basis of the answer then.
        let whole = try await withWhatForcingRowsGaveUp(
            certified, expanded: analysis, presolve: pre, on: original, context: context, sink: sink,
            started: started, deadline: deadline)
        // An optimal answer holds by the engine's tolerances, which grow with the terms of a row, and
        // so does the point of an "unbounded". Where the checker of §13.4, whose limit does not,
        // refuses the point, a nearer one is looked for.
        let checked = try await withinTheCheck(
            whole, on: original, context: context, sink: sink, started: started, deadline: deadline)
        // An "infeasible" whose certificate leaves a column out proves how far out a point has to be,
        // and not that there is none, and one that has no certificate proves nothing and ended the solve
        // in a failure: the solve goes on from there.
        let claimed = try await pastTheCertificate(
            checked, on: original, context: context, sink: sink, started: started, deadline: deadline)
        // An optimum holds by a tolerance that grows with the terms of the costs, and a problem whose objective
        // falls for ever by less than that has none: where the reduced costs leave room for such a fall, a ray is
        // looked for.
        let settled = try await unlessItFallsForEver(
            claimed, on: original, context: context, sink: sink, started: started, deadline: deadline)
        // Nothing that was asked of the presolved problem gave an answer: the problem as given is asked.
        return try await orWithoutPresolve(
            settled, presolve: pre, on: original, warmStart: warmStart, context: context, sink: sink,
            started: started, deadline: deadline)
    }

    /// The second run of a solve, the one without scaling (specification v0.2 §4.2). `first` is
    /// the answer of the scaled run, optimal within the tolerances of the scaled problem, and
    /// `reduced` the problem before scaling, on which that answer does not hold. An engine on
    /// `reduced` as it is, where the engine's tolerances are the model's own, starts from the
    /// basis `first` reached. It runs under `gate`, the gate of the scaled run: the two runs
    /// are stages of one solve, and what stops the solve stops this run too (rule L1).
    ///
    /// That run repairs an answer, so it may replace it only by a better one. What comes back is
    /// what the table of §4.2 chooses between the two (`resolved(first:second:on:tolerances:)`,
    /// which measures both answers and checks a claim's certificate on `reduced`): the second
    /// run's answer where it is an optimum that holds or a claim that its certificate proves;
    /// otherwise `first`, where it is near and does not leave an unproved "unbounded" open, or
    /// else what the second run ended as, or a numerical failure. Whichever it is carries the
    /// iteration and refactorization counts of
    /// both runs and the warnings of both engines, the first run's first. Where the table has a
    /// warning of its own, which says what was chosen and why, it comes after them and is sent
    /// to `sink`.
    ///
    /// `faults` is set on the engine before it runs. A solve hands in none; a test hands in
    /// what makes this run stop or fail.
    ///
    /// A solve started as a node (`context.warmStart` is `WarmStart.incremental`) has a second
    /// run that is a node's start too, `.incremental(parent: first.basis, changes: [])`, its
    /// bound changes being in `reduced` already: under `Perturbation.automatic` it is not
    /// perturbed at its start (specification v0.2 §4.6; review of group STB-06, finding 4).
    /// Any other solve's second run starts from `.basis(first.basis)`. The two starts differ
    /// in nothing else on the fresh engine of this run.
    package func secondRun(
        first: SimplexOutcome, on reduced: CompiledLP, context: SolveContext, sink: EventSink?,
        gate: inout WorkGate, faults: SimplexFaultInjection
    ) async throws -> SimplexOutcome {
        let unscaled = Scaler.scale(reduced, mode: .none)
        var engine = self.engine(on: unscaled, given: reduced, context: context, sink: sink)
        engine.faults = faults
        let start: WarmStart
        if case .incremental = context.warmStart {
            start = .incremental(parent: first.basis, changes: [])
        } else {
            start = .basis(first.basis)
        }
        let second = try await engine.run(
            method: method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
        var (outcome, warning) = Self.resolved(first: first, second: second, on: reduced, tolerances: tolerances)
        outcome.defenses = first.defenses
        outcome.defenses.merge(engine.defenseLog)
        if let warning {
            outcome.warnings.append(warning)
            await sink?.warn(warning)
        }
        return outcome
    }

    /// What a solve returns after its second run, with the inputs of the table of §4.2 measured
    /// on `reduced`, the problem before scaling, at `tolerances`: `resolved` of
    ///
    /// - what `first` violates there (`unscaledViolation`) and whether it is near (`isNear`);
    /// - for a `second` that ended optimal, the same two measures of its own answer;
    /// - for a `second` that ended in a claim, `certified`: whether the claim's certificate
    ///   passes its check on `reduced` (§4.1). "Infeasible" is proved by the dual ray or by its
    ///   negative (`CompiledLP.farkasCheck`), and the ray that comes back is the one that
    ///   proves it; a run that gave no ray answered a crossed bound, which no combination of
    ///   rows proves, and is certified by the bound that is crossed there
    ///   (`CompiledLP.firstCrossedBound`). "Unbounded" is certified by the primal ray
    ///   (`CompiledLP.provingRay`: `rayCheck` at the dual feasibility tolerance, or the whole
    ///   numbers beside the ray, which then come back in its place). As at the engine, the
    ///   ray is what is checked: the point the run ended on is not measured;
    /// - for a `second` that claimed "unbounded" and proves nothing, by its status or by a claim
    ///   the engine withdrew: whether a `first` that violates something leaves that claim open
    ///   (`CompiledLP.leavesUnboundedOpen`). One that does is not near, whatever it misses by.
    ///
    /// In exact arithmetic each certificate proves what it is taken for, and the table fed
    /// with measured flags returns a claim with its certificate and never without, and an
    /// optimal answer only if it holds or is near (`verification/lean/UnscaledResolve.lean`,
    /// section D: `d2_farkas_proves_infeasible`, `d2_negated_farkas_proves_infeasible`,
    /// `d1_crossed_column`, `d1_crossed_row`, `d3_claim_only_with_certificate`,
    /// `d3_optimal_is_clean_or_near`; `RayCheck.lean`: `unbounded_of_ray_rows`).
    ///
    /// The engine checks a claim before it returns one, on the same problem at the same
    /// tolerance, and ends in a numerical failure where the check fails; so a claim of an
    /// engine's run arrives here certified, and one that is not is the table's to refuse.
    ///
    /// A `first` that violates nothing on `reduced`, or that is not measured there, is no
    /// reason for a second run, and a solve makes none. Handed in all the same, it has a
    /// violation of zero and is near: it is kept unless the second run ended in an optimum
    /// that holds or in a certified claim (`d3_clean_first_is_never_failed`).
    ///
    /// A `reduced` that carries scale factors of its own is not a problem before scaling
    /// (§4.1): the values of an outcome are in the space before those factors, which is not the
    /// space of its numbers, so nothing can be measured on it and no certificate is one of it.
    /// The table is not asked: the second run's outcome comes back as it ended, with the work
    /// of both runs and no warning, as a solve answered before the table. A solve hands in
    /// such a problem only when it arrives scaled and the presolve is off (a presolve that runs
    /// hands on a problem without factors), where its answer is in another space altogether
    /// (`ScaledInputTests`, a finding older than the table, not repaired here).
    package static func resolved(
        first: SimplexOutcome, second: SimplexOutcome, on reduced: CompiledLP, tolerances: Tolerances
    ) -> (outcome: SimplexOutcome, warning: String?) {
        guard reduced.scaling == nil else {
            var outcome = second
            outcome.iterations += first.iterations
            outcome.phase1Iterations += first.phase1Iterations
            outcome.refactorizations += first.refactorizations
            outcome.warnings = first.warnings + second.warnings
            return (outcome, nil)
        }
        let measured = unscaledViolation(of: first, on: reduced, tolerances: tolerances)
        let firstIsNear = measured == nil || isNear(first, on: reduced, tolerances: tolerances)
        var second = second
        var secondViolation: UnscaledViolation? = nil
        var secondIsNear = false
        var certified = false
        switch second.status {
        case .optimal:
            secondViolation = unscaledViolation(of: second, on: reduced, tolerances: tolerances)
            secondIsNear = secondViolation != nil && isNear(second, on: reduced, tolerances: tolerances)
        case .infeasible:
            if let ray = second.dualRay {
                let negated = ray.map { -$0 }
                if reduced.farkasCheck(ray).certifies {
                    certified = true
                } else if reduced.farkasCheck(negated).certifies {
                    second.dualRay = negated
                    certified = true
                }
            } else {
                certified = reduced.firstCrossedBound(tolerance: tolerances.primalFeasibility) != nil
            }
        case .unbounded:
            if let ray = second.primalRay,
                let proof = reduced.provingRay(from: ray, tolerance: tolerances.dualFeasibility) {
                second.primalRay = proof
                certified = true
            }
        case .cutoff, .iterationLimit, .stopped, .numericalFailure:
            break
        }
        let open = firstIsNear && !certified && claimsUnbounded(second.publicStatus) && measured != nil
            && reduced.leavesUnboundedOpen(x: first.x, y: first.y, d: first.d, tolerances: tolerances)
        let result = resolved(
            first: first, firstViolation: measured ?? UnscaledViolation(primal: 0, dual: 0),
            firstIsNear: firstIsNear && !open, second: second, secondViolation: secondViolation,
            secondIsNear: secondIsNear, certified: certified)
        guard open, let measured else { return result }
        return (result.outcome, unboundedLeftOpenWarning(named(measured)))
    }

    /// What a solve returns after its second run, the one without scaling: the table of
    /// specification v0.2 §4.2 as a pure function.
    ///
    /// `first` is the answer of the scaled run, optimal within the tolerances of the scaled
    /// problem, and `firstViolation` what it violates on the problem as given, which is why
    /// there was a second run. That run repairs an answer, so it replaces it only by a better
    /// one. An answer that violates something is returned as optimal only if it is near, which
    /// is to say that it violates nothing at `nearMissFactor` times the tolerances (`isNear`):
    /// `firstIsNear` says so of the first answer, `secondIsNear` of an optimal second answer
    /// with a violation of its own.
    ///
    /// - `second` is optimal and `secondViolation` is `nil`: the second answer;
    /// - `second` is optimal with a violation of its own, or ended at a limit (an iteration
    ///   limit, a stop signal, a cutoff) or in a numerical failure: the first answer if it is
    ///   near, with the warning of an optimum that a further pass could not improve, worded as
    ///   `SimplexEngine.refine` words it; it names the violation that remains, which is
    ///   `firstViolation`, and says how the second run ended. If the first answer is not near:
    ///   the second answer if it is optimal and near, with that warning for its own violation;
    ///   what the second run ended as, if that is a limit or a failure; and the numerical
    ///   failure `noAnswerHolds` if both answers are beyond the limit;
    /// - `second` is infeasible or unbounded and `certified`, its certificate verified on the
    ///   problem as given (§4.1): that answer;
    /// - infeasible or unbounded without one: the first answer if it is near, with a warning
    ///   that names the claim and the same violation; otherwise the numerical failure of a
    ///   claim that nothing proves (`uncertifiedInfeasibility`, `unverifiedRay`).
    ///
    /// So no answer comes back as optimal with a violation beyond the limit, and with a near
    /// first answer the table is the one that always keeps it
    /// (`verification/lean/UnscaledResolve.lean`: `b2_optimal_is_clean_or_near`,
    /// `b1_new_eq_old_when_first_near`). The limit is a choice, and it can be wrong both ways:
    /// see `nearMissFactor`.
    ///
    /// `secondViolation` and `secondIsNear` are read only beside an optimal `second`, and
    /// `certified` only beside a claim. Whichever answer is returned carries the work of the
    /// whole solve: the iteration and refactorization counts of both runs, summed, and the
    /// warnings of both engines, the first run's first. A failure made here is the second
    /// run's outcome with nothing claimed: no feasibility, no bound, no ray. Nothing is checked
    /// here: that `first` is optimal is the caller's word.
    package static func resolved(
        first: SimplexOutcome, firstViolation: UnscaledViolation, firstIsNear: Bool, second: SimplexOutcome,
        secondViolation: UnscaledViolation?, secondIsNear: Bool, certified: Bool
    ) -> (outcome: SimplexOutcome, warning: String?) {
        /// What comes back, with the warning that says why; no warning where the second answer
        /// is taken as it is.
        enum Returned {
            case second(String?)
            case first(String)
            case failure(reason: String, warning: String)
        }
        /// The second run left no answer of its own; `ending` says how it ended.
        func withoutAnAnswer(_ ending: String) -> Returned {
            firstIsNear
                ? .first(unrepairedWarning(firstViolation, secondRunEnded: ending))
                : .second(notKeptWarning(firstViolation, secondRunEnded: ending))
        }
        /// The second run made a claim; `reason` is the failure of one that nothing proves.
        func claimed(_ claim: String, proof: String, check: String, withdrawn reason: String) -> Returned {
            if certified { return .second(nil) }
            let text = unverifiedClaimWarning(
                firstViolation, kept: firstIsNear, claim: claim, proof: proof, check: check)
            return firstIsNear ? .first(text) : .failure(reason: reason, warning: text)
        }
        let returned: Returned
        switch second.status {
        case .optimal:
            if let own = secondViolation {
                if firstIsNear {
                    returned = .first(
                        unrepairedWarning(
                            firstViolation,
                            secondRunEnded: "optimal, with a bound exceeded by \(own.primal) and a reduced cost of the "
                                + "wrong sign by \(own.dual) in its own answer"))
                } else if secondIsNear {
                    returned = .second(secondKeptWarning(own, scaledRunLeft: firstViolation))
                } else {
                    returned = .failure(reason: noAnswerHolds, warning: noAnswerHoldsWarning(firstViolation, own))
                }
            } else {
                returned = .second(nil)
            }
        case .iterationLimit:
            returned = withoutAnAnswer("at its iteration limit")
        case .cutoff:
            returned = withoutAnAnswer("at its cutoff")
        case .stopped(.cancelled):
            returned = withoutAnAnswer("on a cancellation")
        case .stopped(.deadline):
            returned = withoutAnAnswer("at the deadline")
        case .numericalFailure(let reason):
            returned = withoutAnAnswer("in a numerical failure: \(reason)")
        case .infeasible:
            returned = claimed(
                "infeasible", proof: "dual ray", check: "CompiledLP.farkasCheck", withdrawn: uncertifiedInfeasibility)
        case .unbounded:
            returned = claimed("unbounded", proof: "primal ray", check: "CompiledLP.rayCheck", withdrawn: unverifiedRay)
        }
        var outcome: SimplexOutcome
        let warning: String?
        switch returned {
        case .second(let text):
            (outcome, warning) = (second, text)
        case .first(let text):
            (outcome, warning) = (first, text)
        case .failure(let reason, let text):
            // As the engine reports a failure of its own (`SimplexEngine.conclude`): the run
            // has established nothing, and the outcome claims nothing.
            outcome = second
            outcome.status = .numericalFailure(reason)
            outcome.primalFeasible = false
            outcome.dualFeasible = false
            outcome.dualBound = nil
            outcome.primalRay = nil
            outcome.dualRay = nil
            warning = text
        }
        outcome.iterations = first.iterations + second.iterations
        outcome.phase1Iterations = first.phase1Iterations + second.phase1Iterations
        outcome.refactorizations = first.refactorizations + second.refactorizations
        outcome.warnings = first.warnings + second.warnings
        return (outcome, warning)
    }

    /// The status reason of a solve whose two runs each ended in an answer that misses the
    /// problem as given by more than `nearMissFactor` times the tolerances (§4.2).
    package static let noAnswerHolds =
        "neither the scaled run nor the run without scaling ended in an answer that holds on the problem as given"

    /// "a bound exceeded by …, a reduced cost of the wrong sign by …".
    private static func named(_ violation: UnscaledViolation) -> String {
        "a bound exceeded by \(violation.primal), a reduced cost of the wrong sign by \(violation.dual)"
    }

    /// The warning of a solve that keeps the answer of its scaled run because the run without
    /// scaling did not end in a better one. `remaining` is what that answer violates on the
    /// problem as given.
    static func unrepairedWarning(_ remaining: UnscaledViolation, secondRunEnded ending: String) -> String {
        "the solution is optimal within the tolerances of the scaled problem, but a violation remains on the problem as "
            + "given that solving again without scaling could not remove (\(named(remaining)); that run ended "
            + "\(ending)): the problem is ill-conditioned or badly scaled"
    }

    /// The warning of a solve that returns the answer of the run without scaling although it
    /// violates something on the problem as given: it is near, and the scaled run's is not.
    static func secondKeptWarning(_ remaining: UnscaledViolation, scaledRunLeft first: UnscaledViolation) -> String {
        "the solution, of the run without scaling, is optimal within the tolerances there, but a violation remains on "
            + "the problem as given (\(named(remaining))); the scaled run's answer misses by more than "
            + "\(nearMissFactor) times the tolerances (\(named(first))) and is not returned: the problem is "
            + "ill-conditioned or badly scaled"
    }

    /// The warning of a solve that returns what its second run ended as, a limit or a failure,
    /// because the scaled run's answer is beyond the limit.
    static func notKeptWarning(_ first: UnscaledViolation, secondRunEnded ending: String) -> String {
        "the scaled run's answer is not returned: on the problem as given it misses by more than \(nearMissFactor) "
            + "times the tolerances (\(named(first))), and the run without scaling, which was to repair it, ended "
            + "\(ending)"
    }

    /// The warning beside `noAnswerHolds`.
    static func noAnswerHoldsWarning(_ first: UnscaledViolation, _ second: UnscaledViolation) -> String {
        "no answer is returned as optimal: on the problem as given the scaled run's misses by more than "
            + "\(nearMissFactor) times the tolerances (\(named(first))), and so does the one of the run without "
            + "scaling (\(named(second))); the problem is ill-conditioned or badly scaled, and its status is not "
            + "established"
    }

    /// The warning of a solve whose run without scaling concluded `claim` with nothing that
    /// proves it on the problem as given: the scaled run's answer is kept if it is near, and
    /// otherwise the solve ends as a numerical failure.
    static func unverifiedClaimWarning(
        _ first: UnscaledViolation, kept: Bool, claim: String, proof: String, check: String
    ) -> String {
        let unproved =
            "the run without scaling concluded \"\(claim)\", but no \(proof) proves it on the problem as given "
            + "(\(check)), and the claim is not used; "
        if kept {
            return unproved
                + "the solution is the scaled run's, optimal within the tolerances of the scaled problem, with "
                + "\(named(first)) on the problem as given"
        }
        return unproved
            + "the scaled run's answer is not returned in its place: on the problem as given it misses by more than "
            + "\(nearMissFactor) times the tolerances (\(named(first))); the status of the problem is not established"
    }

    /// The status reason, and the warning, of a run that concluded "infeasible" without a dual
    /// ray that proves it (`CompiledLP.farkasCheck`). `Simplex.solve` goes on from such a run once
    /// more with smaller pivots, and ends so only where that run shows neither a point nor a proof
    /// (`pastTheCertificate`).
    package static let uncertifiedInfeasibility =
        "infeasibility was concluded, but no dual ray proves it (CompiledLP.farkasCheck): the problem is "
        + "ill-conditioned or badly scaled, and its status is not established"

    /// The status reason of a run that concluded "unbounded" twice with a primal ray that does
    /// not pass the check on the problem as given (`CompiledLP.rayCheck`, specification v0.2
    /// §4.1) and that no whole numbers beside it replace (`CompiledLP.wholeRay(near:)`): the
    /// claim is withdrawn, and the outcome carries no ray.
    package static let unverifiedRay = "an unbounded ray could not be verified"

    /// The warning of a solve whose reduced problem ended in that failure: the claim was about the
    /// presolved problem, the problem as given was solved again without presolve, and the answer
    /// is that run's.
    package static let unverifiedReducedRay =
        "the run on the presolved problem called it unbounded with a ray that proves nothing; the model was solved "
        + "again without presolve, and the answer is that run's"

    /// The warning of a solve whose presolve recorded a column that improves forever
    /// (`Presolve.unboundedColumn`) with a ray that does not pass the check on the problem as
    /// given (`CompiledLP.rayCheck`, specification v0.2 §4.1 as revised on 2026-12-12), nor in
    /// whole numbers (`provenPresolveRay`): the
    /// record proves nothing, the problem as given was solved again without presolve, and
    /// the answer is that run's. Both engines say it in these words.
    package static let refusedPresolveRay =
        "presolve recorded a column that improves forever, but its ray does not pass the check on the problem "
        + "as given (CompiledLP.rayCheck): the record proves nothing; the model was solved again without "
        + "presolve, and the answer is that run's"

    /// The status reason `postsolved` gives an answer that would have been "unbounded" from
    /// presolve's record where that record proves nothing on the problem as given
    /// (`provenPresolveRay`). `Simplex.solve` and `InteriorPoint.solve` never return it: they ask first and
    /// solve again without presolve. It is what a caller of `postsolved` that did not ask
    /// gets in place of an unchecked "unbounded".
    package static let unverifiedPresolveRay =
        "presolve recorded a column that improves forever, but its ray could not be verified on the problem "
        + "as given: solve again without presolve"

    /// The warning of a solve whose reduced problem ended `ending` ("infeasible", "unbounded",
    /// "infeasible or unbounded") after presolve used a rule beyond v0.1 (specification v0.2
    /// §7.5): the ray of such a reduced problem, mapped back, did not prove the claim on the
    /// problem as given beyond the tolerances (`mappedCertificate`), or there was none; that problem
    /// was solved again without presolve, and the answer and its certificate are that run's.
    /// Both engines say it in these words.
    package static func certificateSolveWarning(reducedEnded ending: String) -> String {
        "the presolved problem ended \(ending), and presolve used rules whose rays are not mapped back to a proof "
            + "on the problem as given (specification v0.2 §7.5): the model was solved again without presolve, and "
            + "the answer and its certificate are that run's"
    }

    /// The warning of a solve whose second solve for a certificate (`certificateSolveWarning`) ended
    /// `ending`, without an answer, where the claim of the presolved problem passes the engine's checks on
    /// the problem as given (`MappedCertificate.passes`): that claim is the answer. Both engines say it in
    /// these words.
    package static func mappedClaimStandsWarning(secondSolveEnded ending: SolveStatus) -> String {
        "the solve without presolve ended \(ending), without an answer: the answer is the one of the presolved "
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
    package static func certificateSolve(after pre: Presolve, reducedStatus status: SolveStatus) -> String? {
        guard pre.usedRulesBeyondV01 else { return nil }
        switch status {
        case .infeasible: return certificateSolveWarning(reducedEnded: "infeasible")
        case .unbounded: return certificateSolveWarning(reducedEnded: "unbounded")
        case .infeasibleOrUnbounded: return certificateSolveWarning(reducedEnded: "infeasible or unbounded")
        default: return nil
        }
    }

    /// What a claim of the reduced problem, "infeasible" or "unbounded", is worth on the problem as given
    /// (`mappedCertificate(of:by:presolve:on:)`).
    package enum MappedCertificate: Sendable {
        /// It holds beyond the tolerances: a solve without presolve has nothing to add.
        case proves
        /// It passes the checks that the engine makes of a claim of its own, and may hold within a tolerance
        /// only: a solve without presolve is asked, and its answer is the answer where it has one.
        case passes
        /// It does not pass them, or it has no ray.
        case fails
    }

    /// What `claim` is worth on `original`, the problem as given: the record that `postsolved` makes of `run`,
    /// the engine's run on the reduced problem of `pre`, with the ray mapped back. Where presolve recorded a
    /// column that improves forever, an "unbounded" comes with that column's ray; where the ray of the run is the
    /// one that proves it, `claim` has that one afterwards.
    ///
    /// It `passes` by the checks of the engine's own claims, with their tolerances. An "infeasible": its ray is
    /// a certificate there (`CompiledLP.farkasCheck(_:)`, the check of `postsolved`), and still is with the sides
    /// of the rows moved out by their rounding (`reducedClaimIsWithinRounding`). An "unbounded": its ray passes
    /// `CompiledLP.rayCheck` at the dual feasibility tolerance, from a point that holds by the engine's
    /// feasibility rule and that the checker of §13.4 accepts.
    ///
    /// That is not enough to skip the second solve. A certificate can hold on the numbers as stored by less than
    /// an optimal answer may miss them by, and a ray within a tolerance can stand beside an optimum. Measured on
    /// 2026-12-26: with every claim that `passes` for an answer, 9 optima of the dual method and 14 of the primal
    /// one became "infeasible" on 6,000 models with nearly parallel rows, and so did both models of
    /// `ReviewPRE14GroupMergedScaleFindingTests`. So a claim `proves` only what the tolerances cannot undo:
    /// - "infeasible" where the certificate holds with every side and every bound moved out by as much as an
    ///   optimal answer may miss them (`withBoundsMovedOut(_:beside:)`): no point within those is one
    ///   (`moved_certificate_proves` in `verification/lean/SideRounding.lean`). What it leaves out is no more
    ///   than rounding (`leavesOutAColumn(_:of:)`), or nothing at all (`proofThatNonePasses`);
    /// - "unbounded" where a ray holds with no tolerance (`CompiledLP.wholeRay(near:)`,
    ///   `hasRayWithNoTolerance(beside:from:on:)`), which `withinTheCheck` asks of every "unbounded", and the
    ///   objective falls along it by more than an optimal answer can overlook
    ///   (`fallsBeyondTheTolerances(along:on:)`).
    ///
    /// On 100,000 answers called optimal, of 237,000 solves of seeded models with the dual, the primal and the
    /// interior-point method, none changed (measured on 2026-12-26). A problem that arrived with scale factors is
    /// not measured, nor one whose caller set a tolerance as wide as the checker's, as in `withinTheCheck`: no
    /// claim `proves` anything there.
    /// O(the stored entries), and for an "unbounded" that is in no whole numbers one factorization.
    package func mappedCertificate(
        of claim: inout SimplexAnalysis, by run: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP
    ) -> MappedCertificate {
        let isMeasured = original.scaling == nil && tolerances.primalFeasibility < SimplexConstants.checkTolerance
        switch claim.status {
        case .infeasible:
            guard let ray = claim.dualRay, original.farkasCheck(ray).certifies,
                !Self.reducedClaimIsWithinRounding(
                    run, presolve: pre, original: original, tolerance: tolerances.primalFeasibility)
            else { return .fails }
            guard isMeasured, let x = claim.primal else { return .passes }
            let widened = withBoundsMovedOut(original, beside: x)
            let holds = widened.farkasCheck(ray).certifies && !Self.leavesOutAColumn(ray, of: original)
            return holds || Self.proofThatNonePasses(ray, on: widened, exactZeros: true) != nil ? .proves : .passes
        case .unbounded:
            guard let ray = claim.primalRay, let x = claim.primal,
                original.rayCheck(ray, tolerance: tolerances.dualFeasibility) == nil,
                Self.missByTheCheck(x, on: original) <= 1,
                original.optimalityViolation(
                    x: x, y: [Double](repeating: 0, count: original.m),
                    d: [Double](repeating: 0, count: original.n + original.m), status: claim.basis.status,
                    tolerances: tolerances)?.primal ?? 0 == 0
            else { return .fails }
            guard isMeasured else { return .passes }
            func proves(_ ray: [Double]) -> Bool {
                fallsBeyondTheTolerances(along: ray, on: original)
                    && (original.wholeRay(near: ray) != nil
                        || hasRayWithNoTolerance(beside: ray, from: claim.basis, on: original))
            }
            if proves(ray) { return .proves }
            guard pre.unboundedColumn != nil, let own = run.primalRay.map({ pre.expandPrimalRay($0) }),
                original.rayCheck(own, tolerance: tolerances.dualFeasibility) == nil, proves(own)
            else { return .passes }
            claim = SimplexAnalysis(
                base: claim.base, method: claim.method, basis: claim.basis, iterations: claim.iterations,
                phase1Iterations: claim.phase1Iterations, refactorizations: claim.refactorizations,
                degeneracy: claim.degeneracy, primalRay: own, dualRay: nil)
            return .proves
        default:
            return .fails
        }
    }

    /// `lp` with the sides of every row and the bounds of every column moved out by as much as an optimal answer
    /// may miss them at a point as large as `x`. The engine's rule grows with the terms of a row, and an answer
    /// is returned as optimal up to `nearMissFactor` times its tolerance: that share, or the checker's where it is
    /// more, of the largest of 1, the bound, and the row's terms or the column's value at `x`. With the bound
    /// alone, as the checker has it, 10 of 6,000 models with terms of 200 to 1e8 beside sides of about 1 would be
    /// "infeasible" where the second solve ends optimal at a point that the checker refuses, with the warning that
    /// says so (measured on 2026-12-26).
    private func withBoundsMovedOut(_ lp: CompiledLP, beside x: [Double]) -> CompiledLP {
        let share = Swift.max(SimplexConstants.checkTolerance, Self.nearMissFactor * tolerances.primalFeasibility)
        func moved(_ bounds: [Double], by direction: Double, beside sizes: [Double]) -> [Double] {
            zip(bounds, sizes).map { $0 + direction * share * Swift.max(1, Swift.abs($0), $1) }
        }
        let (values, terms) = (x.map { Swift.abs($0) }, lp.rowTermMagnitudes(at: x))
        return lp.withColumnBounds(xl: moved(lp.xl, by: -1, beside: values), xu: moved(lp.xu, by: 1, beside: values))
            .withRowBounds(rl: moved(lp.rl, by: -1, beside: terms), ru: moved(lp.ru, by: 1, beside: terms))
    }

    /// Whether the objective of `lp` falls along `ray` by more than an optimal answer can overlook.
    ///
    /// With any row duals y and their reduced costs d the cost along a ray r is the sum of the d_j·r_j and the
    /// y_i·(A·r)_i. Where nothing stops r, a term of the right sign takes nothing off it. Signs that are wrong by
    /// at most τ, for a reduced cost by τ times the size of its cost, take off at most
    /// τ·Σ_j (max(1, |c_j|) + Σ_i |a_ij|)·|r_j| (`the_fall_is_at_most` in `verification/lean/FallBound.lean`). τ is
    /// the checker's tolerance, or the dual feasibility tolerance where that is more.
    private func fallsBeyondTheTolerances(along ray: [Double], on lp: CompiledLP) -> Bool {
        var fall = CompensatedSum()
        var sizes = 0.0
        for j in 0..<lp.n where ray[j] != 0 {
            fall.addProduct(-lp.c[j], ray[j])
            var terms = Swift.max(1, Swift.abs(lp.c[j]))
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { terms += Swift.abs(lp.a.values[p]) }
            sizes += terms * Swift.abs(ray[j])
        }
        return fall.value > Swift.max(SimplexConstants.checkTolerance, tolerances.dualFeasibility) * sizes
    }

    /// `claim`, the answer of the presolved problem, as the answer of a solve whose second solve, `second`, ended
    /// without one: with the warnings of both and `warning` between them, and the work of both.
    static func standing(
        _ claim: SimplexAnalysis, after second: SimplexAnalysis, warning: String, seconds: Double
    ) -> SimplexAnalysis {
        var base = claim.base
        base.warnings = second.warnings + [warning] + claim.warnings.filter { !second.warnings.contains($0) }
        // The second solve starts with the events of the first; one that was stopped before its run has none, and
        // further runs of the first (`unlessAProofContradicts`) can have more.
        if ZZMutant.name != "old-standing" { base.defenses = second.defenses + claim.defenses.filter { !second.defenses.contains($0) } }
        else if !second.defenses.isEmpty { base.defenses = second.defenses }
        base.seconds = seconds
        return SimplexAnalysis(
            base: base, method: claim.method, basis: claim.basis, iterations: claim.iterations + second.iterations,
            phase1Iterations: claim.phase1Iterations + second.phase1Iterations,
            refactorizations: claim.refactorizations + second.refactorizations, degeneracy: claim.degeneracy,
            primalRay: claim.primalRay, dualRay: claim.dualRay)
    }

    /// The warning of a solve whose presolve gives back a point with a coordinate that is
    /// not finite from a finite point of the reduced problem (specification v0.2 §7.5: a
    /// column that rule P5 or P6 removed gets its value by a division by its entry, and
    /// beside a tiny entry the quotient is no double). Presolve's map then says nothing
    /// about the problem as given, and the engine solves it without presolve; the answer is
    /// that run's. Both engines say it in these words. It is also the reason of the
    /// numerical failure `postsolved` gives a caller that did not ask first
    /// (`presolvePointIsUnwritten`): for that caller the words say what to do.
    package static let unwrittenPresolvePoint =
        "the point presolve gives back for the problem as given has a coordinate that is no number of the "
        + "machine (an infinity or a NaN, the value of a column presolve removed): presolve's map says nothing "
        + "about this problem, which is solved without presolve; the answer is that run's"

    /// Whether `reduced`, a point of `pre.reduced`, has only finite coordinates and the point
    /// presolve makes of it for the problem as given (`Presolve.expandPrimal`) has one that
    /// is not finite: an infinity or a NaN. Specification v0.2 §7.5. `false` for a reduced
    /// point that is itself not finite (that is not presolve's doing) and for one of another
    /// length than the reduced problem has columns. Where this is `true` the engine solves
    /// the problem as given again without presolve. A postsolved point with only finite
    /// coordinates is never refused. O(the postsolve of one point).
    package static func presolvePointIsUnwritten(_ reduced: [Double], presolve pre: Presolve) -> Bool {
        guard reduced.count == pre.reduced.n, reduced.allSatisfy(\.isFinite) else { return false }
        return !pre.expandPrimal(reduced).allSatisfy(\.isFinite)
    }

    /// `presolvePointIsUnwritten(_:presolve:)` for the point of `outcome`, the engine's
    /// outcome on `pre.reduced`; `false` for an outcome without a point. Asked whatever the
    /// status: every record that carries a point carries the postsolved one.
    package static func presolvePointIsUnwritten(for outcome: SimplexOutcome, presolve pre: Presolve) -> Bool {
        outcome.hasPrimalPoint && presolvePointIsUnwritten(outcome.x, presolve: pre)
    }

    /// Whether the ray of the column `pre` recorded as improving forever
    /// (`Presolve.unboundedColumnRay()`: that column and the columns presolve removed that
    /// move with it) passes `CompiledLP.rayCheck` on `original`, the problem as given, at
    /// `tolerance`, the dual feasibility tolerance the engine's own check of an "unbounded"
    /// uses. `false` where there is no ray. Specification v0.2 §4.1 as revised on 2026-12-12.
    ///
    /// What the check refuses besides a wrong record: a true ray whose fall is below the
    /// tolerance for each unit of its largest entry (finding F1 of STB-01, open; §13.17
    /// item 28, (a)), or times the size of its objective's terms. The second kind the two linear
    /// engines take where it holds in whole numbers (`provenPresolveRay`); the search asks this.
    package static func presolveRayHolds(_ pre: Presolve, on original: CompiledLP, tolerance: Double) -> Bool {
        guard let ray = pre.unboundedColumnRay() else { return false }
        return original.rayCheck(ray, tolerance: tolerance) == nil
    }

    /// Whether `outcome`, the engine's outcome on `pre.reduced`, would be answered
    /// "unbounded" from presolve's record of a column that improves forever, and that
    /// record proves nothing (`provenPresolveRay`). The record is read for an
    /// outcome that shows a feasible point of the rest of the model: a primal feasible one,
    /// an unbounded one, and one that withdrew its own "unbounded". Where this is `true` the
    /// record proves nothing and the caller solves the problem as given again without
    /// presolve.
    package static func presolveRecordIsRefused(
        for outcome: SimplexOutcome, presolve pre: Presolve, original: CompiledLP, tolerance: Double
    ) -> Bool {
        guard pre.unboundedColumn != nil else { return false }
        let withdrawn = outcome.status == .numericalFailure(Self.unverifiedRay)
        guard outcome.primalFeasible || outcome.isUnbounded || withdrawn else { return false }
        return provenPresolveRay(pre, on: original, tolerance: tolerance) == nil
    }

    /// The absolute violation of `x` on `original`, as the record of a solve carries it beside
    /// the point it returns (specification v0.2 §4.3): the largest excess over a column bound
    /// and over a row bound, from `CompiledLP.maxViolation(at:)`.
    static func absoluteViolation(of x: [Double], on original: CompiledLP) -> Violation {
        let measured = original.maxViolation(at: x)
        return Violation(bounds: measured.bounds, rows: measured.rows)
    }

    /// The warning of specification v0.2 §4.3 for `x`, the point of a record whose absolute
    /// violation on `original`, the problem as given, is `violation`; `nil` where the point
    /// earns none.
    ///
    /// A point earns it when it is inside the relative rule and yet misses a row by more than
    /// `Violation.reportThreshold` in absolute terms. Inside the rule: no column bound and no
    /// row bound is exceeded by more than `tolerances.primalFeasibility` times max(1, t), where
    /// t is |x_j| for a column and the sum of the magnitudes of its terms for a row; the measure
    /// is `unscaledViolation`'s primal one, taken here on `original`. The warning names the row
    /// with the largest excess (the first of them, where several have it), that excess, which
    /// is the `rows` of `violation`, and the rounding floor of that row
    /// (`CompiledLP.roundingFloors(at:)`). A point outside the rule earns none: what it exceeds
    /// is not what the rule let pass. Nor does a record without a violation, or with one that
    /// is not finite, or a point with a coordinate that is not finite, on either side of its
    /// bounds: the engine's rule counts such a value as violating everything
    /// (`unscaledViolation`).
    ///
    /// Handed `presolve`, the presolve the point was postsolved from, the rows it removed are
    /// not judged again: presolve accepted them under its own rules, which can be wider than
    /// the one written here, so a point it accepted between the two would otherwise be
    /// returned as optimal, above the threshold, with no warning (closing review of group
    /// STB-04, A7; finding 1 of the review of STB-04.4). They are still named, where one of
    /// them has the largest excess. Which removed rows presolve can still accept beyond the
    /// rule written here, since the revision of §4.3 of 2026-12-12:
    ///
    /// - a singleton row whose column's bounds then cross by less than the tolerance ×
    ///   (1 + the bound's magnitude): the bounds collapse to one value
    ///   (`PresolveWorkspace.normalizeBounds`), and the row is then missed by up to the
    ///   crossing times the magnitude of its coefficient;
    /// - a row found empty where its side's rounding is not known (a product that
    ///   overflowed): there the tolerance × (1 + what was moved into the side) still stands,
    ///   where the rule written here has max(1, t) for 1 + t. Every other empty row is let
    ///   through by what rounding can explain (the tolerance or four units in the last place
    ///   of what was moved, plus the accounted rounding), never by more than that relative
    ///   number, and no longer by a miss that is a fraction of its terms
    ///   (`PresolveWorkspace.emptyRowTolerance(row:side:)`).
    static func roundingFloorWarning(
        for x: [Double], violation: Violation?, on original: CompiledLP, tolerances: Tolerances,
        presolve: Presolve? = nil
    ) -> String? {
        // Nearly every answer ends here, at no cost: no row is missed by more than the threshold.
        guard let violation, violation.rows > Violation.reportThreshold, violation.rows.isFinite,
            violation.bounds.isFinite
        else { return nil }
        let tolerance = tolerances.primalFeasibility
        for j in 0..<original.n {
            // Read as an excess, +∞ at an infinite upper bound would be max(−∞, NaN) = −∞,
            // inside any allowance (finding 8 of the review of STB-04.4).
            guard x[j].isFinite else { return nil }
            let excess = Swift.max(original.xl[j] - x[j], x[j] - original.xu[j])
            guard excess <= tolerance * Swift.max(1, Swift.abs(x[j])) else { return nil }
        }
        // The rows the engine's rule is the rule of: every row, or the rows presolve kept.
        var judged = [Bool](repeating: presolve == nil, count: original.m)
        if let presolve {
            for origin in presolve.rowOrigin where Int(origin) < original.m { judged[Int(origin)] = true }
        }
        // The activities of the record's measure (`CompiledLP.maxViolation(at:)`), so that the
        // row named and its excess are the record's.
        let activity = original.compensatedRowActivity(at: x)
        let terms = original.rowTermMagnitudes(at: x)
        var row = 0
        var worst = -Double.infinity
        for i in 0..<original.m {
            let excess = Swift.max(original.rl[i] - activity[i], activity[i] - original.ru[i])
            guard !judged[i] || excess <= tolerance * Swift.max(1, terms[i]) else { return nil }
            if excess > worst { (row, worst) = (i, excess) }
        }
        let floor = original.roundingFloors(at: x)[row]
        return "a bound of row \(original.names.row(row)) is exceeded by \(worst) in absolute terms, more than "
            + "\(Violation.reportThreshold), at a point that is within the feasibility tolerance relative to the "
            + "size of the row's terms; the rounding floor of that row is \(floor)"
    }

    /// Maps an engine outcome on a presolved problem back to the original problem: primal and
    /// dual values, reduced costs, basis and certificates, in the model's own sense (§5.3, §6.5).
    /// A record that returns a point carries the point's absolute violation on `original`;
    /// an answer of "infeasible" does so only with `infeasiblePointViolation: .measured`.
    /// Handed `relativeRule`, the tolerances of the rule the point was accepted under, a record
    /// with a violation also gets the warning of `roundingFloorWarning`, last, which does not
    /// judge again the rows `pre` removed; handed none, as by default, it gets no such warning.
    ///
    /// An answer of "unbounded" from presolve's record of a column that improves forever is
    /// made only where the record's ray passes `CompiledLP.rayCheck` on `original` at
    /// `rayTolerance` (specification v0.2 §4.1 as revised on 2026-12-12), or holds there in whole
    /// numbers (`provenPresolveRay`); the answer carries the ray that does. Where none does, the
    /// status is a numerical failure with the
    /// reason `unverifiedPresolveRay`: a caller asks `presolveRecordIsRefused` first and
    /// solves again without presolve, as `Simplex.solve` does.
    ///
    /// A record never carries a postsolved point with a coordinate that is not finite made
    /// from a finite point of `pre.reduced` (specification v0.2 §7.5). Where the postsolve
    /// gives one, the status is a numerical failure with the reason `unwrittenPresolvePoint`
    /// and the record has no point, no objective, no bound, no duals and no ray: a caller
    /// asks `presolvePointIsUnwritten` first and solves again without presolve, as
    /// `Simplex.solve` does.
    package static func postsolved(
        _ outcome: SimplexOutcome, presolve pre: Presolve, original: CompiledLP, seconds: Double,
        warnings: [String], infeasiblePointViolation: InfeasiblePointViolation = .omitted,
        relativeRule: Tolerances? = nil, rayTolerance: Double = Tolerances.default.dualFeasibility
    ) -> SimplexAnalysis {
        postsolvedWithRoundingFloorWarning(
            outcome, presolve: pre, original: original, seconds: seconds, warnings: warnings,
            infeasiblePointViolation: infeasiblePointViolation, relativeRule: relativeRule,
            rayTolerance: rayTolerance
        ).analysis
    }

    /// `postsolved`, and beside its record the warning of `roundingFloorWarning` the record
    /// holds, or `nil`. The engine sends its own warnings to the progress listener as it makes
    /// them; this one is made after the run, so a caller with a listener sends it on, once
    /// (`solveReduced`, `InteriorPoint.runCrossover`; fix cycle of the closing review of group
    /// STB-04, B2).
    package static func postsolvedWithRoundingFloorWarning(
        _ outcome: SimplexOutcome, presolve pre: Presolve, original: CompiledLP, seconds: Double,
        warnings: [String], infeasiblePointViolation: InfeasiblePointViolation = .omitted,
        relativeRule: Tolerances? = nil, rayTolerance: Double = Tolerances.default.dualFeasibility
    ) -> (analysis: SimplexAnalysis, roundingFloorWarning: String?) {
        var warnings = warnings
        warnings.append(contentsOf: outcome.warnings)

        // All engine values are already unscaled and in the minimization form.
        let flip: Double = original.sense == .maximize ? -1 : 1
        // With optimal duals the postsolve can tell which bound carries a column that a removed
        // singleton row fixed; without them it maps the statuses alone.
        // The point goes with the basis. `outcome.x` is the engine's point of `pre.reduced`,
        // unscaled (`SimplexEngine`: an outcome is unscaled and of the engine's problem), the
        // problem `outcome.basis` is a basis of, and the answer's point below is
        // `pre.expandPrimal(outcome.x)`. With it a slack column presolve removed (rule P5) is
        // named by the value it gets back; without it the postsolve names a bound by the
        // bounds alone, which the value need not be on (fix cycle of PRE-10, defect C). A
        // run that failed numerically has no point, and its basis is a hint.
        let basis: Basis
        switch (outcome.hasDualPoint, outcome.hasPrimalPoint) {
        case (true, true): basis = pre.expandBasis(outcome.basis, duals: outcome.y, primal: outcome.x)
        case (true, false): basis = pre.expandBasis(outcome.basis, duals: outcome.y)
        case (false, true): basis = pre.expandBasis(outcome.basis, primal: outcome.x)
        case (false, false): basis = pre.expandBasis(outcome.basis)
        }
        var status = outcome.publicStatus
        var primal: [Double]? = nil
        var dual: [Double]? = nil
        var reducedCosts: [Double]? = nil
        var objective: Double? = nil
        var bound: Double? = nil
        var primalRay: [Double]? = outcome.primalRay.map { pre.expandPrimalRay($0) }
        var dualRay: [Double]? = outcome.dualRay.map { pre.expandDual($0, objective: false) }
        // "Infeasible" is a claim about the problem as given, and the ray is its proof. What
        // the caller receives is checked here, after the postsolve and the unscaling, against
        // `original`. A ray that does not prove the claim takes the claim with it. (An
        // infeasible outcome without a ray is a crossed bound: the engine's warning names it.)
        var uncertified = false
        if case .infeasible = status, let ray = dualRay, !original.farkasCheck(ray).certifies {
            let negated = ray.map { -$0 }
            if original.farkasCheck(negated).certifies {
                dualRay = negated
            } else {
                uncertified = true
                status = .numericalFailure(Self.uncertifiedInfeasibility)
                if !warnings.contains(Self.uncertifiedInfeasibility) { warnings.append(Self.uncertifiedInfeasibility) }
                dualRay = nil
            }
        }

        if outcome.hasPrimalPoint, !uncertified {
            let x = pre.expandPrimal(outcome.x)
            primal = x
            // Only a status that carries a solution carries its objective. An unbounded run ends
            // on a feasible vertex, but the objective there is not a result.
            if outcome.primalFeasible, status.hasSolution { objective = original.objective(at: x) }
        }
        if outcome.hasDualPoint {
            let y = pre.expandDual(outcome.y)
            dual = y.map { flip * $0 }
            reducedCosts = original.reducedCosts(forDuals: y).map { flip * $0 }
        }
        if case .optimal = status {
            bound = objective
        } else if let dualBound = outcome.dualBound {
            bound = original.reportedObjective(dualBound)
        }

        // An empty column that improves forever makes a feasible model unbounded (§5.3 rule 4).
        // A run that withdrew its own "unbounded" (specification v0.2 §4.1) made that claim,
        // both times, from a primal feasible vertex: the rest of the model has a feasible
        // point, which is all the rule asks of it, and the column's ray is presolve's, not the
        // engine's: `unboundedColumnRay()`, the column and the slack columns presolve removed
        // that move with it (fix cycle of PRE-10, defect B). That vertex is the point of the
        // answer. A failure of any other kind shows no feasible point.
        //
        // Presolve's claim is checked like every other "unbounded" (§4.1 as revised on
        // 2026-12-12): its ray must pass the ray check on the problem as given, at
        // `rayTolerance`, or hold there in whole numbers (`provenPresolveRay`). Where it does
        // neither, the record proves nothing and no answer is made
        // from it. `Simplex.solve` and `InteriorPoint.solve` ask before they come here
        // (`presolveRecordIsRefused`) and solve again without presolve. A caller that did not
        // ask gets a failure that says so: neither an unchecked "unbounded" nor the status of
        // the reduced problem, which lacks the column where rule 4 removed it.
        let withdrawn = outcome.status == .numericalFailure(Self.unverifiedRay)
        let recordRead = pre.unboundedColumn != nil && (outcome.primalFeasible || outcome.isUnbounded || withdrawn)
        let provenRay = recordRead ? Self.provenPresolveRay(pre, on: original, tolerance: rayTolerance) : nil
        if recordRead, provenRay == nil {
            status = .numericalFailure(Self.unverifiedPresolveRay)
            if !warnings.contains(Self.unverifiedPresolveRay) { warnings.append(Self.unverifiedPresolveRay) }
            primalRay = nil
            objective = nil
            bound = nil
            dual = nil
            reducedCosts = nil
        } else if let ray = provenRay {
            primalRay = ray
            if withdrawn {
                primal = pre.expandPrimal(outcome.x)
                warnings.append(
                    "the model is unbounded along a column that is in no row, from the vertex the engine ended on; "
                        + "the engine's own ray, of the rest of the model, is not returned")
            }
            status = .unbounded
            objective = nil
            bound = nil
            dual = nil
            reducedCosts = nil
        }

        // A point of the reduced problem that is finite and a postsolved point that is not
        // (specification v0.2 §7.5): presolve's map says nothing about the problem as given.
        // `Simplex.solve` and `InteriorPoint.solve` ask before they come here
        // (`presolvePointIsUnwritten`) and solve again without presolve. A caller that did not
        // ask gets a failure that says so, without a point and without anything read off it.
        if let x = primal, !x.allSatisfy(\.isFinite), outcome.x.allSatisfy(\.isFinite) {
            status = .numericalFailure(Self.unwrittenPresolvePoint)
            if !warnings.contains(Self.unwrittenPresolvePoint) { warnings.append(Self.unwrittenPresolvePoint) }
            primal = nil
            primalRay = nil
            dualRay = nil
            objective = nil
            bound = nil
            dual = nil
            reducedCosts = nil
        }

        // Measured last: the point and the status of the answer are settled only here. An
        // answer of "infeasible" returns the point its run ended on, which no claim is made
        // about. By default it has no violation with it (step STB-04.2: "an infeasible LP has
        // `nil`"); with `.measured` it has the point's, like every other answer with a point
        // (the same step: "whenever a point is returned"). An open choice: §13.17 item 15.
        var violation = primal.map { Self.absoluteViolation(of: $0, on: original) }
        if case .infeasible = status, infeasiblePointViolation == .omitted { violation = nil }
        var floorWarning: String? = nil
        if let x = primal, let relativeRule,
            let text = Self.roundingFloorWarning(
                for: x, violation: violation, on: original, tolerances: relativeRule, presolve: pre) {
            warnings.append(text)
            floorWarning = text
        }

        let analysis = SimplexAnalysis(
            base: SolveRecord(
                status: status, objectiveValue: objective, bound: bound, primal: primal, dual: dual,
                reducedCosts: reducedCosts, seconds: seconds, warnings: warnings + outcome.defenses.warnings,
                violation: violation, defenses: outcome.defenses.events),
            method: outcome.finalMethod, basis: basis, iterations: outcome.iterations,
            phase1Iterations: outcome.phase1Iterations, refactorizations: outcome.refactorizations,
            degeneracy: outcome.degeneracy, primalRay: primalRay, dualRay: dualRay)
        return (analysis, floorWarning)
    }
}

extension Tolerances {
    /// The tolerances as the engine uses them: the feasibility tolerances as given, the other
    /// two kept in the proportion to them that the defaults have.
    ///
    /// The Harris ratio test lets a basic variable pass its bound by `harris`; that slack has
    /// to stay well inside the feasibility tolerance (two decades) or every such step looks
    /// like a new infeasibility. A ratio test skips entries below `pivot` (relative), and a
    /// step then moves the variables it skipped by up to that much; with a pivot tolerance
    /// above the feasibility tolerance the method keeps breaking the feasibility it has just
    /// restored. So a caller who lowers the feasibility tolerances and leaves the other two
    /// alone gets them lowered as well.
    var consistent: Tolerances {
        var result = self
        let feasibility = Swift.min(primalFeasibility, dualFeasibility)
        result.harris = Swift.min(harris, 0.01 * feasibility)
        result.pivot = Swift.min(pivot, feasibility)
        return result
    }

    /// The tolerances of the engine's refinement pass: the two feasibility tolerances lowered
    /// to the given levels and pivots as small as `pivot` (relative) allowed.
    static func refined(from base: Tolerances, primal: Double, dual: Double, pivot: Double) -> Tolerances {
        var strict = base
        strict.primalFeasibility = Swift.min(base.primalFeasibility, primal)
        strict.dualFeasibility = Swift.min(base.dualFeasibility, dual)
        strict.pivot = Swift.min(base.pivot, pivot)
        return strict.consistent
    }
}

/// The analysis both simplex methods return: the base record decorated with the method used,
/// the final basis, iteration counts by phase, refactorizations, the degeneracy fraction, and
/// the primal or dual ray when the problem is unbounded or infeasible (§7.6).
public struct SimplexAnalysis: AnalysisDecorator, BasisProviding {
    public internal(set) var base: SolveRecord
    public let method: Simplex.Method
    /// Reusable as `WarmStart.basis`.
    public let basis: Basis
    public let iterations: Int
    public let phase1Iterations: Int
    public let refactorizations: Int
    /// Fraction of basic variables at a bound.
    public let degeneracy: Double
    /// When unbounded: a direction that stays feasible and improves the objective forever. It
    /// passes `CompiledLP.rayCheck` at the dual feasibility tolerance, or its objective improves
    /// by too little for that check and it holds with no tolerance: it is then in whole numbers.
    public let primalRay: [Double]?
    /// When infeasible: a Farkas certificate over the rows. `nil` when the infeasibility is a
    /// lower bound above its upper bound (`CompiledLP.firstCrossedBound`): no combination of
    /// rows proves that, and a warning names the bound. Otherwise
    /// `CompiledLP.farkasCheck(_:)` certifies it on the problem as given: a positive entry
    /// leans on the row's lower bound, a negative one on its upper bound.
    public let dualRay: [Double]?
    /// How often the answer was measured on the problem as given after the presolve's
    /// postsolve (specification v0.2 §13.1, step DEF-01.3): 1 for an optimal answer that came
    /// through the postsolve of a presolve that recorded a step, 0 otherwise. So 0 too where
    /// presolve recorded steps and the answer is that of a solve made again without it.
    package var postsolveChecks = 0
    /// What that measure found, as the postsolve returned the answer; `nil` when it holds
    /// and when nothing was measured.
    package var postsolveViolation: OptimalityViolation? = nil
    /// How many second solves the measure started (step DEF-01.4): 1 where the postsolved
    /// answer did not hold and the problem as given was solved again without presolve,
    /// whichever of the two answers came back; 0 otherwise.
    package var postsolveRepairs = 0
    /// 1 where the problem as given was solved again because the slack that forcing rows gave up is worth
    /// more to the postsolved answer than `Presolve.allowedForcedLoss(objective:)` (§13.17 item 101),
    /// whichever of the two answers came back; 0 otherwise.
    package var forcedRowRepairs = 0

    public init(
        base: SolveRecord, method: Simplex.Method, basis: Basis, iterations: Int, phase1Iterations: Int,
        refactorizations: Int, degeneracy: Double, primalRay: [Double]?, dualRay: [Double]?
    ) {
        self.base = base
        self.method = method
        self.basis = basis
        self.iterations = iterations
        self.phase1Iterations = phase1Iterations
        self.refactorizations = refactorizations
        self.degeneracy = degeneracy
        self.primalRay = primalRay
        self.dualRay = dualRay
    }

    public var finalBasis: Basis? { basis }
}
