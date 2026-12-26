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

    /// Whether the outcome is an optimum that the engine's own multipliers do not prove: its
    /// checked bound is below the objective (`FinalCheck.isBelow`). The LP is then not known to
    /// be solved. An engine's tolerance is one on its scaled copy, and there a reduced cost of −1
    /// can be zero to it, beside a column that the scaling took down by 1e7
    /// (`SearchRepair3FindingTests`). Of 3,192 random LPs one was such a false optimum; the others
    /// had their bound within 1e-8 of the objective, relative, with every engine of the package,
    /// and LPs with rows whose terms cancel within 1e-5. `false` without a checked bound: nothing
    /// says then that the optimum is none.
    var isUnproven: Bool {
        guard case .optimal(let objective, _, _) = outcome, let dualBound else { return false }
        return FinalCheck.isBelow(dualBound, objective)
    }
}

/// What reduced-cost fixing reads of an LP: a lower bound of it and the reduced costs of its
/// columns, both of one vector of row multipliers (specification v0.2 §4.4, §8.8).
struct CheckedReducedCosts: Sendable, Equatable {
    /// At most the weak-duality bound of the multipliers over the LP's column bounds, and at
    /// most the objective the engine reported.
    let bound: Double
    /// One entry per structural column. For an integer column: of the sign of the reduced cost
    /// that the multipliers give it, and no larger than it in absolute value; 0 for every
    /// other column, which nothing fixes.
    let reducedCosts: [Double]
}

extension CompiledLP {
    /// What the checked bounds of a search on this problem read where a column has no bound of
    /// its own (`dualBound(y:near:missing:)`). What the rows of the whole problem imply holds
    /// at every node (`N5` of `verification/lean/NodeReach.lean`).
    var missingBoundsInSearch: MissingColumnBounds {
        MissingColumnBounds(reach: BranchAndBoundConstants.boundBox, implied: impliedColumnBounds)
    }

    /// The bound and the reduced costs that reduced-cost fixing may use together, from what an
    /// engine reports of its solve of this LP: the n + m reduced costs `reported` (the entry of
    /// a row's logical is the row's multiplier), the objective and the point. `nil` where they
    /// give no pair: another number of entries, or no finite bound.
    ///
    /// The rule holds for any multipliers y with the reduced costs d = c − Aᵀy and the
    /// weak-duality bound of **the same** y (`verification/lean/NodePropagation.lean`,
    /// `N4_rule_lower`, `N4_rule_upper`; with cut rows among the rows `N4_rule_with_cuts`). The
    /// numbers an engine reports are not such a pair. Its objective lies above the bound where
    /// a reduced cost has the wrong sign within the dual tolerance
    /// (`N5_reported_rule_cuts_the_optimum`). Its checked bound reads a multiplier that leans on
    /// a side its row does not have as 0, and its reduced costs still have that multiplier in
    /// them (`N5_bound_of_other_multipliers_cuts_the_optimum`). So both are made here, from the
    /// multipliers in `reported` with those entries set to 0.
    ///
    /// What the rounding of the sum c_j − Σ a_ij·y_i can be worth is taken off each reduced
    /// cost, and none is larger than the reported one: the pair fixes no more than the reported
    /// numbers did, and a column the engine calls basic (0) is never fixed.
    func checkedReducedCosts(
        _ reported: [Double], objective: Double, near x: [Double], missing: MissingColumnBounds
    ) -> CheckedReducedCosts? {
        guard reported.count == n + m, x.count == n else { return nil }
        var y = Array(reported[n...])
        // Step 1 of `dualBound(y:near:missing:)`, taken here so that the reduced costs have it too.
        for i in 0..<m where (y[i] > 0 && !rl[i].isFinite) || (y[i] < 0 && !ru[i].isFinite) { y[i] = 0 }
        guard let bound = dualBound(y: y, near: x, missing: missing) else { return nil }
        var safe = [Double](repeating: 0, count: n)
        for column in integerColumns where reported[Int(column)] != 0 {
            let j = Int(column)
            var value = c[j]
            var terms = Swift.abs(c[j])
            let entries = a.colStart[j]..<a.colStart[j + 1]
            for p in entries {
                let term = a.values[p] * y[Int(a.rowIndex[p])]
                value -= term
                terms += Swift.abs(term)
            }
            // The rounding error of a sum of k + 1 products is at most (k + 2)/2 units in the last
            // place of the sum of their absolute values; twice that is taken off.
            let rounding = Double(entries.count + 2) * .ulpOfOne * terms
            let magnitude = Swift.min(Swift.abs(value) - rounding, Swift.abs(reported[j]))
            guard magnitude > 0, (value > 0) == (reported[j] > 0) else { continue }
            safe[j] = value > 0 ? magnitude : -magnitude
        }
        // `dualBound` is the double nearest to its sum: the one below it is not above the sum.
        return CheckedReducedCosts(bound: Swift.min(objective, bound.nextDown), reducedCosts: safe)
    }

    /// Whether the checked bound of these multipliers rests on the reach that stands in for a
    /// bound a column does not have (step 3 of `dualBound(y:near:missing:)`): read twice as far
    /// out, the bound falls by more than an objective may be off (`FinalCheck.isBelow`). A reduced
    /// cost then has the wrong sign on a column that nothing stops. That it is within the
    /// engine's tolerance does not say that there is an optimum
    /// (`verification/lean/ThinRays.lean`, `a_clean_measure_does_not_prove_an_optimum`): the
    /// objective may fall along that column for ever, and the bound is then none.
    func boundRestsOnTheReach(_ reported: [Double], objective: Double, near x: [Double]) -> Bool {
        let near = missingBoundsInSearch
        let far = MissingColumnBounds(reach: 2 * near.reach, implied: near.implied)
        guard let bound = checkedReducedCosts(reported, objective: objective, near: x, missing: near)?.bound,
            let further = checkedReducedCosts(reported, objective: objective, near: x, missing: far)?.bound
        else { return false }
        return FinalCheck.isBelow(further, bound)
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

    /// The row multipliers and the reduced costs the engine holds after the node LP that `w`
    /// solved last (specification v0.2 §8.9; row TRE-03.2), when that run ended `.optimal` or
    /// `.cutoff`. `y` has one multiplier for each row of the problem the worker was made for
    /// (`makeWorker(lp:context:)`), in that problem's own units and in the convention of
    /// `CompiledLP.farkasCheck`: a positive entry leans on the row's lower bound and a
    /// negative one on its upper bound. `reducedCosts` are the engine's own, as in
    /// `NodeLPResult.Outcome.optimal`: the structural columns first. `nil` after any other
    /// end, before the first run, and for an engine that has none to give: the default
    /// implementation returns `nil`.
    ///
    /// Nothing is promised about the pair beyond what the engine computed. The search builds
    /// its row from `y` and from the problem's own costs (`DualProofRow.fromCutoff`), which
    /// is valid for any `y` (`verification/lean/DualProofs.lean`, `R6_weak_duality`).
    func lastDuals(_ w: borrowing Worker) -> (y: [Double], reducedCosts: [Double])?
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

    public func lastDuals(_ w: borrowing Worker) -> (y: [Double], reducedCosts: [Double])? { nil }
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

extension SolutionAnalysis {
    /// The simplex iterations behind this analysis of a whole solve: a simplex's own, those of
    /// an interior point's crossover, 0 for an analysis that does not say.
    var simplexIterations: Int {
        if let simplex = self as? SimplexAnalysis { return simplex.iterations }
        if let interiorPoint = self as? InteriorPointAnalysis { return interiorPoint.crossover?.iterations ?? 0 }
        return 0
    }
}

// MARK: - Simplex

extension Simplex {
    /// An engine for the LPs of a search on `lp`: `makeEngine`, with outcomes whose bound
    /// leaves nothing out (§4.4, "The bound of a node").
    func makeNodeEngine(for lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        var engine = makeEngine(for: lp, context: context)
        engine.missingBounds = lp.missingBoundsInSearch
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
        guard let back = factorsBack(w) else { return outcome.dualRay }
        return outcome.dualRay.map { back.unscaleDual($0) }
    }

    /// What takes a pair or a ray of an outcome to the units of the problem `w` was made for,
    /// where that problem brought scale factors of its own: an outcome is taken back through
    /// every factor there is, those included. Their reciprocals, exact because a factor is a
    /// power of two. `nil` for a problem without factors, whose units an outcome has.
    private func factorsBack(_ w: borrowing SimplexEngine) -> Scaling? {
        guard w.given == nil, let factors = w.lp.scaling else { return nil }
        return Scaling(rows: factors.rows.map { 1 / $0 }, columns: factors.columns.map { 1 / $0 })
    }

    /// The engine's row multipliers and reduced costs after the run that ended last, in the units
    /// of the problem handed to `makeWorker`
    /// (row TRE-03.2): those of the basis the run ended on, n + m reduced costs with the
    /// structural columns first. After a run that stopped on the cutoff they belong to the
    /// problem's own costs: the dual loop tests the cutoff only while no cost is perturbed and
    /// outside its phase 1, and it updates the multipliers with the reduced costs at every
    /// pivot, so `d = c − Aᵀy` on the node's problem up to the rounding of those updates.
    /// `nil` after a run with any other end (infeasible, unbounded, a limit, a stop, a
    /// failure) and before the first run.
    public func lastDuals(_ w: borrowing SimplexEngine) -> (y: [Double], reducedCosts: [Double])? {
        guard let outcome = w.lastOutcome, outcome.status == .optimal || outcome.status == .cutoff else { return nil }
        guard let back = factorsBack(w) else { return (outcome.y, outcome.d) }
        return (back.unscaleDual(outcome.y), back.unscaleReducedCosts(outcome.d))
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

    /// The ray of the dual simplex engine that solves the nodes (`Simplex.infeasibilityRay`).
    public func infeasibilityRay(_ w: borrowing InteriorPointNodeWorker) -> [Double]? {
        nodeSimplex.infeasibilityRay(w.engine)
    }

    /// The pair of the dual simplex engine that solves the nodes (`Simplex.lastDuals`); after the
    /// root, that of the basis the engine was put on, not the interior point's own multipliers.
    public func lastDuals(_ w: borrowing InteriorPointNodeWorker) -> (y: [Double], reducedCosts: [Double])? {
        nodeSimplex.lastDuals(w.engine)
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
