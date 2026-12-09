import ZTronLPOptimizer

/// Counts the node LPs of a search that were warm-started from the state of the root LP.
actor WarmStartLog {
    private(set) var fromRootState = 0

    func record(fromRoot: Bool) {
        if fromRoot { fromRootState += 1 }
    }
}

/// The dual simplex as a node engine whose warm-start states claim `stateBytes` each
/// (`NodeStateSizing`), so that a memory budget of megabytes binds on a small model.
///
/// A node is solved from its parent's state. Only LPs of the root's expansion (the first LP of
/// its dive, its probes) and the root's two children start from the root's state — unless the
/// node pool dropped a node's parent state to stay within the budget: such a node is solved
/// from the root's state as well (rule L7).
struct HeavyStateEngine: NodeLPStrategy {
    struct State: Sendable, NodeStateSizing {
        let basis: Basis
        /// True for the state the root LP produced.
        let isRoot: Bool
        let approximateBytes: Int
    }

    typealias Worker = SimplexEngine

    /// 1 dive LP + 2 probes for each of at most 8 candidates + 2 children.
    static let rootStartsWithoutDegrading = 19

    let stateBytes: Int
    let log: WarmStartLog
    let inner = Simplex(.dual)

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    private func heavy(_ result: NodeLPResult<Basis>, isRoot: Bool) -> NodeLPResult<State> {
        let outcome: NodeLPResult<State>.Outcome
        switch result.outcome {
        case .optimal(let objective, let x, let reducedCosts):
            outcome = .optimal(objective: objective, x: x, reducedCosts: reducedCosts)
        case .infeasible: outcome = .infeasible
        case .cutoff: outcome = .cutoff
        case .unbounded: outcome = .unbounded
        case .limit: outcome = .limit
        }
        // The simplex's checked bound goes with its answer (§4.4): without it nothing the
        // search finds is proven, and its answer is `.feasible(stoppedBy: .searchExhausted)`.
        return NodeLPResult(
            outcome: outcome, state: State(basis: result.state, isRoot: isRoot, approximateBytes: stateBytes),
            iterations: result.iterations, dualBound: result.dualBound)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<State> {
        heavy(try await inner.solveRoot(&w, gate: &gate), isRoot: true)
    }

    /// Probes go through here too (the protocol's default `probe`).
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: State, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<State> {
        await log.record(fromRoot: parent.isRoot)
        return heavy(
            try await inner.solveNode(
                &w, changes: changes, parent: parent.basis, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate),
            isRoot: false)
    }

    func rootAnalysis(_ result: NodeLPResult<State>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        // The simplex describes its own last run; of `result` it reads only the basis.
        inner.rootAnalysis(
            NodeLPResult(outcome: .limit, state: result.state.basis, iterations: result.iterations), worker: worker)
    }
}
