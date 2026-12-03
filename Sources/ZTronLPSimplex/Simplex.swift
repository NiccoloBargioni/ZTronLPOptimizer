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
        /// From the first iteration.
        case always
        /// After 1,000 iterations without progress with more than 30% of basics at a bound. The
        /// dual method also perturbs its costs, once per run, when its objective has not grown
        /// for 1,000 iterations, whatever the share of basics at a bound: its stalls are dual
        /// degenerate, with the basic variables far from their bounds.
        case onStall
    }

    public let method: Method
    public let pricing: Pricing
    public let factorization: Factorization
    public let perturbation: Perturbation
    public let maxIterations: Int?
    public let presolve: Bool
    public let scaling: ScalingMode
    public let tolerances: Tolerances

    public init(
        _ method: Method = .dual,
        pricing: Pricing = .devex,
        factorization: Factorization = .automatic,
        perturbation: Perturbation = .onStall,
        maxIterations: Int? = nil,
        presolve: Bool = true,
        scaling: ScalingMode = .geometricEquilibration,
        tolerances: Tolerances = .default
    ) {
        self.method = method
        self.pricing = pricing
        self.factorization = factorization
        self.perturbation = perturbation
        self.maxIterations = maxIterations
        self.presolve = presolve
        self.scaling = scaling
        self.tolerances = tolerances
    }

    public var engineName: String {
        method == .primal ? "Simplex(.primal)" : "Simplex(.dual)"
    }

    /// The row count up to which `.automatic` picks the dense LU basis.
    public static let denseBasisLimit = 1_500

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
        let working = lp.scaling == nil ? Scaler.scale(lp.relaxed(), mode: scaling) : lp.relaxed()
        var engine = SimplexEngine(lp: working, strategy: self, factorization: makeFactorization(rows: working.m))
        engine.metalPolicy = context.metal
        engine.kernelProvider = context.candidateKernels
        engine.threads = context.resolvedThreads
        return engine
    }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        do {
            let analysis = try await solve(problem, context: context, sink: sink, started: started)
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
            warmStart = .basis(parent)
        }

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
                original, tolerances: tolerances, mode: presolve ? .full : .off, stop: { watch.pendingStop != nil })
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
            let y = pre.expandDual([])
            if let column = pre.unboundedColumn {
                var ray = [Double](repeating: 0, count: original.n)
                ray[column] = pre.unboundedDirection
                return SimplexAnalysis(
                    base: SolveRecord(status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings),
                    method: method, basis: pre.expandBasis(Basis(status: [], basic: [])), iterations: 0,
                    phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: ray, dualRay: nil)
            }
            let objective = original.objective(at: x)
            let flip: Double = original.sense == .maximize ? -1 : 1
            let d = original.reducedCosts(forDuals: y)
            return SimplexAnalysis(
                base: SolveRecord(
                    status: .optimal, objectiveValue: objective, bound: objective, primal: x,
                    dual: y.map { flip * $0 }, reducedCosts: d.map { flip * $0 },
                    seconds: secondsSince(started), warnings: warnings),
                method: method, basis: pre.expandBasis(Basis(status: [], basic: []), duals: []), iterations: 0,
                phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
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

    /// Scales and solves the presolved problem, then maps everything back to `original`.
    private func solveReduced(
        original: CompiledLP, pre: Presolve, warmStart: WarmStart, context: SolveContext,
        sink: EventSink, started: UInt64, deadline: Deadline, warnings: [String]
    ) async throws -> SimplexAnalysis {
        var warnings = warnings
        let reduced = pre.reduced
        let watch = WorkGate(deadline: deadline)
        guard let scaled = Scaler.scale(reduced, mode: scaling, stop: { watch.pendingStop != nil }) else {
            return stoppedInSetUp(watch.pendingStop ?? .cancelled, original: original, started: started, warnings: warnings)
        }
        var engine = SimplexEngine(lp: scaled, strategy: self, factorization: makeFactorization(rows: scaled.m))
        engine.metalPolicy = context.metal
        engine.kernelProvider = context.candidateKernels
        engine.threads = context.resolvedThreads
        engine.budget = ConcurrencyBudget(threads: context.resolvedThreads)
        engine.eventSink = sink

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
        case .incremental:
            mapped = .none   // rewritten to .basis by the caller
        }

        var gate = WorkGate(deadline: deadline)
        var outcome = try await engine.run(
            method: method, warmStart: mapped, cutoff: nil, iterationLimit: nil, gate: &gate)
        // The engine judged optimality on the scaled problem. `.optimal` is a claim about the
        // problem as given, so the answer is measured there (B1-02). Where it does not hold,
        // the unscaled problem is solved from the basis reached: there the engine's
        // tolerances are the model's own, and whatever that run concludes is the result.
        if scaling != .none, outcome.status == .optimal,
            let violation = Self.unscaledViolation(of: outcome, on: reduced, tolerances: tolerances) {
            let text = Self.unscaledWarning(violation)
            warnings.append(text)
            await sink.warn(text)
            let unscaled = Scaler.scale(reduced, mode: .none)
            var second = SimplexEngine(lp: unscaled, strategy: self, factorization: makeFactorization(rows: unscaled.m))
            second.metalPolicy = context.metal
            second.kernelProvider = context.candidateKernels
            second.threads = context.resolvedThreads
            second.budget = ConcurrencyBudget(threads: context.resolvedThreads)
            second.eventSink = sink
            var again = try await second.run(
                method: method, warmStart: .basis(outcome.basis), cutoff: nil, iterationLimit: nil, gate: &gate)
            again.iterations += outcome.iterations
            again.phase1Iterations += outcome.phase1Iterations
            again.refactorizations += outcome.refactorizations
            again.warnings = outcome.warnings + again.warnings
            outcome = again
        }
        return Self.postsolved(
            outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings)
    }

    /// The status reason, and the warning, of a run that concluded "infeasible" without a dual
    /// ray that proves it (`CompiledLP.farkasCheck`).
    package static let uncertifiedInfeasibility =
        "infeasibility was concluded, but no dual ray proves it (CompiledLP.farkasCheck): the problem is "
        + "ill-conditioned or badly scaled, and its status is not established"

    /// Maps an engine outcome on a presolved problem back to the original problem: primal and
    /// dual values, reduced costs, basis and certificates, in the model's own sense (§5.3, §6.5).
    package static func postsolved(
        _ outcome: SimplexOutcome, presolve pre: Presolve, original: CompiledLP, seconds: Double,
        warnings: [String]
    ) -> SimplexAnalysis {
        var warnings = warnings
        warnings.append(contentsOf: outcome.warnings)

        // All engine values are already unscaled and in the minimization form.
        let flip: Double = original.sense == .maximize ? -1 : 1
        // With optimal duals the postsolve can tell which bound carries a column that a removed
        // singleton row fixed; without them it maps the statuses alone.
        let basis =
            outcome.hasDualPoint
            ? pre.expandBasis(outcome.basis, duals: outcome.y) : pre.expandBasis(outcome.basis)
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
        if let column = pre.unboundedColumn, outcome.primalFeasible || outcome.isUnbounded {
            var ray = [Double](repeating: 0, count: original.n)
            ray[column] = pre.unboundedDirection
            primalRay = ray
            status = .unbounded
            objective = nil
            bound = nil
            dual = nil
            reducedCosts = nil
        }

        return SimplexAnalysis(
            base: SolveRecord(
                status: status, objectiveValue: objective, bound: bound, primal: primal, dual: dual,
                reducedCosts: reducedCosts, seconds: seconds, warnings: warnings),
            method: outcome.finalMethod, basis: basis, iterations: outcome.iterations,
            phase1Iterations: outcome.phase1Iterations, refactorizations: outcome.refactorizations,
            degeneracy: outcome.degeneracy, primalRay: primalRay, dualRay: dualRay)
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
    public let base: SolveRecord
    public let method: Simplex.Method
    /// Reusable as `WarmStart.basis`.
    public let basis: Basis
    public let iterations: Int
    public let phase1Iterations: Int
    public let refactorizations: Int
    /// Fraction of basic variables at a bound.
    public let degeneracy: Double
    /// When unbounded: a direction that stays feasible and improves the objective forever.
    public let primalRay: [Double]?
    /// When infeasible: a Farkas certificate over the rows. `nil` when the infeasibility is a
    /// lower bound above its upper bound (`CompiledLP.firstCrossedBound`): no combination of
    /// rows proves that, and a warning names the bound. Otherwise
    /// `CompiledLP.farkasCheck(_:)` certifies it on the problem as given: a positive entry
    /// leans on the row's lower bound, a negative one on its upper bound.
    public let dualRay: [Double]?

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
