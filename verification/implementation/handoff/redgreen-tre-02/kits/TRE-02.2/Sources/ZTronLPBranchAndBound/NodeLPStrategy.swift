// The Strategy interface of the node LP (specification §9.1).
//
// `BranchAndBound<Engine>` is the GoF Strategy pattern applied to the node LP: the tree search
// is the Context, `NodeLPStrategy` is the Strategy interface, and `Simplex` and `InteriorPoint`
// are the concrete strategies. A user-defined engine conforms to the same protocol.
//
// Conventions shared by every method: `lp` is the problem branch and bound hands to
// `makeWorker` (its own working copy, in the original column space), objectives and cutoffs
// are values of that problem's minimization form `cᵀx + c₀`, primal values are its n
// structural columns, reduced costs its n + m columns, and bound changes are absolute bounds
// on its columns. When the gate stops a solve, the method throws the gate's `StopSignal`.

import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex

/// What solving one node's LP produced.
public struct NodeLPResult<State: Sendable>: Sendable {
    public enum Outcome: Sendable {
        case optimal(objective: Double, x: [Double], reducedCosts: [Double])
        case infeasible
        /// The engine stopped before optimality when its own objective reached the cutoff it
        /// was given (dual only). That objective is not checked and proves nothing: the node
        /// hands over its checked bound (`dualBound`), or the bound it came with (STB-03.5).
        case cutoff
        case unbounded
        /// Iteration limit hit; node is re-queued.
        case limit
    }

    public let outcome: Outcome
    /// Warm-start state shared by the node's children.
    public let state: State
    public let iterations: Int
    /// The checked bound of the multipliers the engine holds (specification v0.2 §4.4), `nil`
    /// when the engine has none. The engines of the package give
    /// `CompiledLP.dualBound(y:near:missing:)`, which leaves no term out: a lower bound on the
    /// node LP's minimum up to what §13.17 items 13 (a) and 44 (a) leave open (the nearest
    /// double to the formula; a column without a bound that no row bounds). An optimal node's
    /// bound is `min(objective, dualBound)`, never below the bound the node came with; without
    /// a checked bound the node keeps the bound it came with. A search proves what these bounds
    /// give and no more: with an engine that gives none it can seldom prove its incumbent, and
    /// its answer is then `.feasible(stoppedBy: .searchExhausted)`, not `.optimal`.
    public let dualBound: Double?

    public init(outcome: Outcome, state: State, iterations: Int, dualBound: Double? = nil) {
        self.outcome = outcome
        self.state = state
        self.iterations = iterations
        self.dualBound = dualBound
    }

    /// The bound of a node whose LP is optimal at `objective` (STB-03.5): the smaller of the
    /// objective and the checked bound, or `parent`, the bound the node came with, when that is
    /// larger or there is no checked bound. The node's box lies inside its parent's, so the
    /// bound it came with stays a bound of it, and the larger of two bounds is one (closing
    /// review of group STB-03, finding 3; `verification/lean/NodeBound.lean`, `node_bound_rule`).
    /// Where the parent's bound stands on the reach of `dualBound(y:near:missing:)`, so does this
    /// one: a point it shut out there is not let in again here
    /// (`NodeReach.N7_child_needs_node_box`; `NodeBoundReachFindingTests`).
    public func nodeBound(objective: Double, parent: Double) -> Double {
        guard let dualBound else { return parent }
        return Swift.max(parent, Swift.min(objective, dualBound))
    }
}

/// What a strong-branching probe produced.
public struct ProbeResult: Sendable {
    /// A lower bound on the child's LP optimum: `.infinity` when the child is proven
    /// infeasible, `nil` when the probe ran out of budget without a valid bound.
    public let bound: Double?
    /// The LP iterations the probe took.
    public let iterations: Int
    /// The objective of a child whose LP the probe solved, `nil` without one. It is what the
    /// branching rule measures the child's gain with, and no bound: it can be above the
    /// minimum, and `bound` then is not.
    let objective: Double?

    public init(bound: Double?, iterations: Int) {
        self.init(bound: bound, iterations: iterations, objective: nil)
    }

    init(bound: Double?, iterations: Int, objective: Double?) {
        self.bound = bound
        self.iterations = iterations
        self.objective = objective
    }

    /// What the gain of the child is measured from: the objective, or else the bound.
    var value: Double? { objective ?? bound }
}

/// The Strategy interface: a SolverStrategy that can also solve one node at a time from a
/// parent's state.
public protocol NodeLPStrategy: SolverStrategy {
    associatedtype State: Sendable
    associatedtype Worker: ~Copyable

    /// Called once per worker task; returns the worker-private engine (buffers are never shared).
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<State>

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: State, cutoff: Double?,
        iterationLimit: Int, gate: inout WorkGate
    ) async throws -> NodeLPResult<State>

    /// Strong-branching probe with a small iteration budget; default implementation calls
    /// solveNode.
    ///
    /// Returns a lower bound on the child's LP optimum: `.infinity` when the child is proven
    /// infeasible, `nil` when the probe ran out of budget without a valid bound. The default
    /// returns the objective `solveNode` claims, unchecked; the engines of the package return the
    /// smaller of it and the checked bound.
    func probe(
        _ w: inout Worker, changes: [BoundChange], parent: State, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> Double?

    /// The probe the search calls: `probe` together with the LP iterations it took, which
    /// `BranchAndBoundAnalysis.lpIterations` adds up. The default implementation calls
    /// `probe` and reports 0 iterations; an engine that knows its count implements this.
    func countedProbe(
        _ w: inout Worker, changes: [BoundChange], parent: State, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> ProbeResult

    /// The engine's own Analysis of the root solve, which BranchAndBoundAnalysis carries as `root`.
    func rootAnalysis(_ result: NodeLPResult<State>, worker: borrowing Worker) -> Analysis

    /// The Farkas ray of the node LP that `w` solved last, when that run ended `.infeasible`
    /// with one (specification v0.2 §8.9; row TRE-02.1): one multiplier for each row of the
    /// problem the worker was made for (`makeWorker(lp:context:)`), in that problem's own
    /// units and in the convention of `CompiledLP.farkasCheck`, a positive entry leaning on
    /// the row's lower bound and a negative one on its upper bound. `nil` when the last run
    /// did not end `.infeasible`, when it did without a ray, and for an engine that has none
    /// to give: the default implementation returns `nil`.
    ///
    /// The search checks what it is given (`farkasCheck` on the node's problem) before it
    /// keeps a row for it, so a ray that proves nothing costs a count and no more.
    func infeasibilityRay(_ w: borrowing Worker) -> [Double]?
}

extension NodeLPStrategy {
    /// The tolerances the search judges its points with: the engine's own, so that the
    /// incumbent test and the check of an integral node point accept what the node LPs accepted
    /// (a `Simplex` built with `Tolerances().scaled(by: 10)` returns points that miss a row by up
    /// to 1e-6; the closing review of DEF-14, finding F1). An engine of another type gives the
    /// search no tolerances to read: it gets the defaults.
    var searchTolerances: Tolerances {
        if let simplex = self as? Simplex { return simplex.tolerances }
        if let interiorPoint = self as? InteriorPoint { return interiorPoint.tolerances }
        return .default
    }

    public func probe(
        _ w: inout Worker, changes: [BoundChange], parent: State, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> Double? {
        let result = try await solveNode(
            &w, changes: changes, parent: parent, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
        switch result.outcome {
        case .optimal(let objective, _, _): return objective
        case .infeasible: return .infinity
        case .cutoff, .unbounded, .limit: return nil
        }
    }

    public func countedProbe(
        _ w: inout Worker, changes: [BoundChange], parent: State, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> ProbeResult {
        let bound = try await probe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        return ProbeResult(bound: bound, iterations: 0)
    }

    public func infeasibilityRay(_ w: borrowing Worker) -> [Double]? { nil }
}

/// A warm-start state that can say how much memory it holds, so the node pool can enforce the
/// memory budget (§9.2). States that do not conform are counted by their inline size.
public protocol NodeStateSizing {
    var approximateBytes: Int { get }
}

extension Basis: NodeStateSizing {
    public var approximateBytes: Int {
        status.count * MemoryLayout<BasisStatus>.stride + basic.count * MemoryLayout<Int32>.stride + 64
    }
}

// MARK: - Simplex

extension Simplex {
    /// An engine for the LPs of a search on `lp`: `makeEngine`, with outcomes whose bound
    /// leaves nothing out (§4.4, "The bound of a node").
    func makeNodeEngine(for lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        var engine = makeEngine(for: lp, context: context)
        // What the rows of the whole problem imply holds at every node (`N5` of
        // `verification/lean/NodeReach.lean`).
        engine.missingBounds = MissingColumnBounds(
            reach: BranchAndBoundConstants.boundBox, implied: lp.impliedColumnBounds)
        return engine
    }
}

/// Maps an engine outcome to a node result; a stop signal is rethrown, and a numerical failure
/// counts as `.limit` so the tree retries the node and, failing that, reports the path (rule L5).
func nodeResult(_ outcome: SimplexOutcome) throws -> NodeLPResult<Basis> {
    let result: NodeLPResult<Basis>.Outcome
    switch outcome.status {
    case .optimal: result = .optimal(objective: outcome.objective, x: outcome.x, reducedCosts: outcome.d)
    case .infeasible: result = .infeasible
    case .unbounded: result = .unbounded
    case .cutoff: result = .cutoff
    case .iterationLimit, .numericalFailure: result = .limit
    case .stopped(let signal): throw signal
    }
    return NodeLPResult(
        outcome: result, state: outcome.basis, iterations: outcome.iterations, dualBound: outcome.dualBound)
}

/// A strong-branching probe on a simplex engine. Probes always use the dual method: the
/// parent's basis is dual feasible after a bound change, so even an unfinished probe yields a
/// valid lower bound, which the primal method cannot give.
func simplexProbe(
    _ engine: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int,
    gate: inout WorkGate
) async throws -> ProbeResult {
    let outcome = try await engine.run(
        method: .dual, warmStart: .incremental(parent: parent, changes: changes), cutoff: nil,
        iterationLimit: iterationLimit, gate: &gate)
    let bound: Double?
    var objective: Double? = nil
    switch outcome.status {
    case .optimal:
        // The rule of every node (`nodeBound`): the objective alone can pass the minimum.
        objective = outcome.objective
        bound = outcome.dualBound.map { Swift.min(outcome.objective, $0) }
    case .infeasible: bound = .infinity
    case .iterationLimit, .cutoff: bound = outcome.dualBound
    case .unbounded, .numericalFailure: bound = nil
    case .stopped(let signal): throw signal
    }
    return ProbeResult(bound: bound, iterations: outcome.iterations, objective: objective)
}

extension Simplex: NodeLPStrategy {
    public typealias State = Basis
    public typealias Worker = SimplexEngine

    public func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        makeNodeEngine(for: lp, context: context)
    }

    public func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try nodeResult(
            try await w.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate))
    }

    public func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?,
        iterationLimit: Int, gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        // `.incremental` hot start: with `.dual` the parent basis is still dual feasible and
        // the dual method starts directly, stopping early on the cutoff; with `.primal` the
        // composite phase 1 starts from the parent basis and there is no early stop.
        try nodeResult(
            try await w.run(
                method: method, warmStart: .incremental(parent: parent, changes: changes),
                cutoff: method == .dual ? cutoff : nil, iterationLimit: iterationLimit, gate: &gate))
    }

    public func probe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> Double? {
        try await simplexProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate).bound
    }

    public func countedProbe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await simplexProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    /// The ray of the engine's last run, as `SimplexAnalysis.dualRay` has it (row TRE-02.1):
    /// the `dualRay` of the outcome that run was concluded with, which `makeOutcome` fills
    /// for the status `.infeasible` alone and takes back through the scaling
    /// (`Scaling.unscaleDual`), so that it reads against the rows as they were handed to
    /// `makeWorker`.
    ///
    /// **Whose ray.** Every run clears the engine's ray before it prepares its start, and
    /// every run that returns an outcome stores it, a hot start on kept factors included: the
    /// ray is that of the last run and of no earlier node. It has one entry for each row of
    /// the engine's problem, the cut rows of the search problem among them, and belongs to
    /// that problem under the bounds of that run: the node's changes on the problem's own.
    ///
    /// **What it certifies.** The engine returned `.infeasible` with it because it, or its
    /// negative (the sign that certifies is kept), passed `CompiledLP.farkasCheck` on the
    /// engine's own, scaled problem. The scale factors are powers of two and leave the
    /// certificate's value as it is, but the check reads a multiplier as negligible against
    /// the largest one, which is not the same entry in both spaces: on the problem as given
    /// the ray can fail the check. `nil` after a run that found a lower bound above its upper
    /// bound, which is infeasible before any pivot and by no combination of rows, after a run
    /// with any other end (an optimum, a cutoff, a limit, a stop), and before the first run.
    public func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? {
        guard let outcome = w.lastOutcome, outcome.status == .infeasible else { return nil }
        return outcome.dualRay
    }

    public func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        if let outcome = worker.lastOutcome {
            return worker.analysis(from: outcome, seconds: worker.lastRunSeconds)
        }
        return SimplexAnalysis(
            base: SolveRecord(status: .noSolution(stoppedBy: .cancelled)), method: method, basis: result.state,
            iterations: result.iterations, phase1Iterations: 0, refactorizations: 0, degeneracy: 0,
            primalRay: nil, dualRay: nil)
    }
}

// MARK: - Interior point

/// The worker of `InteriorPoint` as a node engine: the interior-point method solves the root,
/// crossover-lite turns its solution into a basis, and a dual simplex engine warm-started from
/// that basis solves every other node.
public struct InteriorPointNodeWorker: ~Copyable {
    var engine: SimplexEngine
    let lp: CompiledLP
    let context: SolveContext
    var root: InteriorPointAnalysis? = nil
    var rootSeconds = 0.0
}

extension InteriorPoint: NodeLPStrategy {
    public typealias State = Basis
    public typealias Worker = InteriorPointNodeWorker

    /// The dual simplex configuration used at every node after the root.
    var nodeSimplex: Simplex {
        Simplex(.dual, presolve: false, scaling: scaling, tolerances: tolerances)
    }

    public func makeWorker(lp: CompiledLP, context: SolveContext) -> InteriorPointNodeWorker {
        InteriorPointNodeWorker(engine: nodeSimplex.makeNodeEngine(for: lp, context: context), lp: lp, context: context)
    }

    public func solveRoot(_ w: inout InteriorPointNodeWorker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        // The interior-point solve, as a nested solve of the enclosing one: same listener,
        // without its own start and finish events, inside what is left of the time limit.
        let started = Deadline.now
        var nested = w.context.nested()
        if let remaining = gate.currentDeadline.remainingSeconds { nested.timeLimit = remaining }
        nested.warmStart = .none
        let analysis = try await InteriorPoint(
            crossover: .lite, maxIterations: maxIterations, regularization: regularization, presolve: presolve,
            scaling: scaling, tolerances: tolerances
        ).solve(w.lp, context: nested)
        w.root = analysis
        // Put the node engine on the crossover's basis; this normally takes no iterations.
        // Without a basis (the interior point did not converge) the dual simplex solves the
        // root itself, which also settles "infeasible or unbounded".
        let warm: WarmStart = analysis.finalBasis.map { .basis($0) } ?? .none
        let outcome = try await w.engine.run(method: .dual, warmStart: warm, cutoff: nil, iterationLimit: nil, gate: &gate)
        w.rootSeconds = secondsSince(started)
        return try nodeResult(outcome)
    }

    public func solveNode(
        _ w: inout InteriorPointNodeWorker, changes: [BoundChange], parent: Basis, cutoff: Double?,
        iterationLimit: Int, gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try nodeResult(
            try await w.engine.run(
                method: .dual, warmStart: .incremental(parent: parent, changes: changes), cutoff: cutoff,
                iterationLimit: iterationLimit, gate: &gate))
    }

    public func probe(
        _ w: inout InteriorPointNodeWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> Double? {
        try await simplexProbe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate).bound
    }

    public func countedProbe(
        _ w: inout InteriorPointNodeWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await simplexProbe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    public func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing InteriorPointNodeWorker) -> InteriorPointAnalysis {
        if let root = worker.root, root.status == .optimal { return root }
        // The interior point did not deliver the root; describe what the dual simplex found.
        var record = SolveRecord(status: .noSolution(stoppedBy: .iterationLimit), seconds: worker.rootSeconds)
        var crossover: SimplexAnalysis? = nil
        if let outcome = worker.engine.lastOutcome {
            let simplex = worker.engine.analysis(from: outcome, seconds: worker.rootSeconds)
            record = simplex.base
            crossover = simplex
        }
        if let root = worker.root {
            record.warnings.append("the interior point ended with \(root.status); the root was solved by the dual simplex")
        }
        return InteriorPointAnalysis(
            base: record, iterations: worker.root?.iterations ?? 0, finalMu: worker.root?.finalMu ?? 0,
            primalResidual: worker.root?.primalResidual ?? 0, dualResidual: worker.root?.dualResidual ?? 0,
            crossover: crossover)
    }
}
