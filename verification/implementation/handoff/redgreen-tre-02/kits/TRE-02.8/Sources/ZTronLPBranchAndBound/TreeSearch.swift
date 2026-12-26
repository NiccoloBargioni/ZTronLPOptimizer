// Workers: node processing, branching, heuristics and reduced-cost fixing (specification
// §9.4, §9.5).

import Atomics
import ZTronLPCore
import ZTronLPNumerics

/// A failure of the search itself, reported as `.numericalFailure` (rule L5).
enum SearchFailure: Error {
    /// A node LP hit its iteration limit on the first attempt, with four times the budget,
    /// and cold from the root state.
    case iterationLimit(path: String)
    /// A node LP point is integral within the integrality tolerance, the integral point next
    /// to it is not admitted by `IncumbentRule`, and no integer column is left to branch on.
    case unresolvedPoint(path: String)

    var message: String {
        switch self {
        case .iterationLimit(let path):
            return "a node LP hit its iteration limit three times, the last from the root basis; path: \(path)"
        case .unresolvedPoint(let path):
            return "a node LP solution is integral within the integrality tolerance, but its integral point violates the problem as given and no integer column is left to branch on; path: \(path)"
        }
    }
}

/// What processing one node produced.
struct Expansion<State: Sendable>: Sendable {
    var children: [NodeDraft<State>]
    /// LP iterations spent on the node, its probes and its heuristics.
    var iterations: Int
    /// The smallest lower bound of what was closed at the slack cutoff inside the node's
    /// subtree without being explored; `.infinity` when there is none (`SearchTree.finish`).
    var pruned: Double = .infinity
    /// Whether the propagation over the node's bounds closed it before any LP (row
    /// TRE-01.5); the tree counts these (`SearchTree.nodesClosedByPropagation`).
    var closedByPropagation = false
}

/// What the propagation of a node tightened (row TRE-01.6; specification v0.2 §8.8 step 4):
/// for each column whose bounds moved at the node's level and stand inside the node's own
/// (its change for the column, or the problem's bounds), the bounds the propagator ended with.
/// Each holds for every point of the node that the tree's global bounds hold for.
struct NodeTightenings: Sendable, Equatable {
    /// Integer columns: merged into the node's changes, so that its LP and its children
    /// have them.
    var integer: [BoundChange] = []
    /// Continuous columns: for this node's LP call only. A pair of bounds that pass each
    /// other, which the propagator lets stand within its tolerance, is not in the list.
    var continuous: [BoundChange] = []
}

/// Per-worker scratch state.
struct WorkerScratch: Sendable {
    /// Tracks how often fp64 verification contradicts the `batchedActivity` kernel (§6.4).
    var kernelGuard = KernelDisagreementGuard()
    /// The worker's propagator over the searched problem (row TRE-01.5), made at the first
    /// node the worker takes with `SearchOptions.nodePropagation`; `nil` before, and in a
    /// search without the option. Between two nodes it stands at its base level: the tree's
    /// global bounds as of `boundsVersion`, and what the rows give from them.
    var propagator: LinearPropagator? = nil
    /// `SearchTree.globalVersion` of the global bounds the propagator holds; −1 before the
    /// first refresh, so that the first one takes the bounds the tree was made with.
    var boundsVersion = -1
    /// `SearchTree.globalCutoff` of those bounds: what the propagator derives holds for every
    /// point of the problem with an objective below it, and a node it closes hands the tree
    /// this number (`+∞` while the bounds hold for every point: nothing is handed over).
    var boundsCutoff = Double.infinity
    /// The worker's copy of the tree's dual-proof pool (row TRE-02.7), refreshed before a node
    /// when the tree's is newer; empty, at version 0, before the first refresh and in a search
    /// without `SearchOptions.dualProofs`. An old copy holds rows that are valid all the same.
    var proofs = DualProofPool()
}

/// The outcome of choosing a branching variable.
struct BranchDecision: Sendable {
    var column: Int
    var value: Double
    var downFeasible = true
    var upFeasible = true
    /// LP bounds of the children, when a probe established them.
    var downBound: Double? = nil
    var upBound: Double? = nil
    /// Expected objective degradation of each child, for the best-estimate.
    var downEstimate = 0.0
    var upEstimate = 0.0
}

/// Everything the workers of one search share. Immutable, hence `Sendable`; the mutable state
/// is in the `SearchTree` actor and in each worker's private engine.
struct TreeSearch<Engine: NodeLPStrategy>: Sendable {
    typealias State = Engine.State

    let engine: Engine
    let lp: CompiledLP
    let isInteger: [Bool]
    let branching: BranchingRule
    let heuristics: Heuristics
    let gap: Gap
    let objectiveStep: Double
    let integrality: Double
    let feasibility: Double
    let nodeIterationLimit: Int
    let tree: SearchTree<Engine.State>
    let sink: EventSink
    let deadline: Deadline
    let rootState: NodeState<Engine.State>
    let budget: ConcurrencyBudget
    let context: SolveContext
    let evaluator: (any BatchedActivityEvaluating)?
    let seed: UInt64
    /// −1 for a maximization model: reported values are the negated internal ones.
    let flip: Double
    /// The presolve of a search on a reduced problem (`BranchAndBound(presolve: .reduce)`,
    /// specification v0.2 §7.7): `lp` is then its reduced problem, with the cuts of the loop as
    /// rows, and `offer` admits a candidate on `reduction.original`, the problem as given.
    /// `nil` when `lp` has the columns of the problem as given. A `var` with a default only
    /// so that the memberwise initializer takes it last and optional; nothing writes it.
    var reduction: Presolve? = nil
    /// The search options of the strategy (`BranchAndBound.search`); `.none` where the
    /// memberwise initializer is not given them, and then nothing below reads the tree's
    /// global bounds or writes them. A `var` with a default for the same reason as `reduction`.
    var options: SearchOptions = .none
    /// How many candidates `offer` dropped because the problem as given does not admit their
    /// expansion. Lock-free like the tree's incumbent bits (rule C5); the search reads it once
    /// the workers have ended and turns it into one warning.
    let refusedOnTheOriginal = ManagedAtomic<Int>(0)

    /// The candidates `offer` has dropped so far.
    var refusedCount: Int { refusedOnTheOriginal.load(ordering: .relaxed) }

    /// Strong-branching probes are capped at 50 simplex iterations (§9.5).
    static var probeIterationLimit: Int { BranchAndBoundConstants.probeIterationLimit }
    /// At most this many unreliable candidates are strong-branched at one node.
    static var maxProbedCandidates: Int { BranchAndBoundConstants.maxProbedCandidates }

    // MARK: - Cutoff

    /// The value a node's bound must stay below to be worth solving, for a given incumbent.
    func cutoff(for incumbent: Double) -> Double {
        guard incumbent < .infinity else { return .infinity }
        if objectiveStep > 0 {
            return incumbent - objectiveStep + 1e-9 * Swift.max(1, Swift.abs(incumbent))
        }
        return incumbent - gap.slack(for: incumbent)
    }

    /// The cutoff for the current incumbent, read lock-free (rule C5): pruning never hops to
    /// the actor.
    func currentCutoff() -> Double {
        cutoff(for: Double(bitPattern: tree.incumbentBits.load(ordering: .acquiring)))
    }

    /// The expansion of a node closed at the cutoff; `bound` is a lower bound on every point
    /// of what is closed. Whatever leaves the search unexplored hands the tree such a bound.
    func closed(bound: Double, iterations: Int) -> Expansion<State> {
        Expansion(children: [], iterations: iterations, pruned: handedOver(bound))
    }

    /// What a part of the search space closed at the cutoff contributes to the proven bound.
    /// Slack cutoff: its bound, since it may hold points better than the incumbent. Step
    /// cutoff: nothing, since none of its integral points improves on the incumbent.
    func handedOver(_ bound: Double) -> Double {
        objectiveStep > 0 ? .infinity : bound
    }

    // MARK: - Worker loop (§9.4)

    /// Takes nodes from the tree until it closes. Every node taken is handed back exactly
    /// once — `finish` on success, `abandon` on a stop signal or a failure — which is the
    /// invariant the tree's termination detection rests on.
    func workerLoop(_ worker: inout Engine.Worker, first: Node<State>?) async {
        var gate = WorkGate(deadline: deadline)
        gate.stopFlag = tree.stopFlag
        var scratch = WorkerScratch()
        var next = first
        while true {
            let node: Node<State>
            if let diving = next {
                node = diving
                next = nil
            } else if let taken = await tree.next() {
                node = taken
            } else {
                break
            }
            do {
                let expansion = try await process(node, worker: &worker, gate: &gate, scratch: &scratch)
                next = await tree.finish(
                    node, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned,
                    closedByPropagation: expansion.closedByPropagation)
                await tree.report(flip: flip, to: sink)
            } catch let signal as StopSignal {
                // If the tree raised the flag itself the closing is a no-op: the first reason wins.
                await tree.abandon(node, closing: signal == .deadline ? .timeLimit : .cancelled)
            } catch let failure as SearchFailure {
                await tree.abandon(node, closing: .numericalFailure(failure.message))
            } catch {
                await tree.abandon(node, closing: .numericalFailure("\(error)"))
            }
        }
    }

    /// Processes a node: reduced-cost fixing from the parent, the node LP, pruning, and the
    /// expansion of what is left.
    func process(
        _ node: Node<State>, worker: inout Engine.Worker, gate: inout WorkGate, scratch: inout WorkerScratch
    ) async throws -> Expansion<State> {
        try await gate.tick()
        let cut = currentCutoff()
        if node.bound >= cut { return closed(bound: node.bound, iterations: 0) }

        var changes = node.changes
        var fixedAway = Double.infinity
        if cut < .infinity, let parent = node.parentState {
            applyReducedCostFixing(parent, into: &changes, cutoff: cut, skipping: node.branch?.column)
            // Every point the fixing removed from the node has an LP value above the cutoff.
            if changes != node.changes { fixedAway = handedOver(cut) }
        }
        var expansion = try await solveAndExpand(
            node, changes: changes, cut: cut, worker: &worker, gate: &gate, scratch: &scratch)
        expansion.pruned = Swift.min(expansion.pruned, fixedAway)
        return expansion
    }

    /// The node LP under the node's bounds as `process` tightened them, and what follows from
    /// its outcome. `cut` is the cutoff `process` read.
    func solveAndExpand(
        _ node: Node<State>, changes: [BoundChange], cut: Double, worker: inout Engine.Worker,
        gate: inout WorkGate, scratch: inout WorkerScratch
    ) async throws -> Expansion<State> {
        // Row TRE-01.5: the propagation over the node's bounds comes before its LP. A node it
        // closes costs no LP; it hands the tree the cutoff under which the global bounds were
        // written, as a node cut off by its LP bound does, and not `+∞`: the node holds no
        // point better than that cutoff, and may hold worse ones
        // (`verification/lean/NodePropagation.lean`, `N6c_hand_over`, `N6c_infinity_overclaims`).
        //
        // Row TRE-01.6: what it tightened without closing the node. The bounds of integer
        // columns join the node's changes, which its LP, its probes and dives and its children
        // take from here on; those of continuous columns go to this node's LP call and no
        // further (`N6d_child_inherits`, `N6e_continuous_for_this_lp`). Nothing of it is
        // written into the tree's global bounds: a bound derived at a node holds at the node
        // (`N7_node_bound_is_not_global`).
        var changes = changes
        var lpChanges = changes
        // Row TRE-02.7: with `dualProofs` the rows of the tree's pool are part of that step,
        // and with `dualProofs` alone they are all of it: the node is closed by a pooled row
        // or goes to its LP with its own bounds.
        if options.nodePropagation || options.dualProofs {
            guard let tightened = await propagateNode(changes, node: node.id, scratch: &scratch) else {
                return Expansion(
                    children: [], iterations: 0, pruned: scratch.boundsCutoff, closedByPropagation: true)
            }
            for change in tightened.integer { merge(change, into: &changes) }
            lpChanges = changes
            for change in tightened.continuous { merge(change, into: &lpChanges) }
        }
        // Rule L5: first attempt, then the budget × 4, then cold from the root state.
        let parentState = node.attempt >= 2 ? rootState.state : (node.parentState?.state ?? rootState.state)
        let limit = node.attempt >= 1 ? nodeIterationLimit * 4 : nodeIterationLimit
        let result = try await engine.solveNode(
            &worker, changes: lpChanges, parent: parentState, cutoff: cut < .infinity ? cut : nil,
            iterationLimit: limit, gate: &gate)

        switch result.outcome {
        case .infeasible:
            if options.dualProofs {
                await keepProof(ray: engine.infeasibilityRay(worker), node: node.id, changes: lpChanges)
            }
            return Expansion(children: [], iterations: result.iterations)

        case .cutoff:
            // The engine stopped when its own objective reached the cutoff it was given; that
            // objective is not checked (STB-03.5). The node hands over its checked bound, or the
            // bound it came with where that is larger or there is none, at most the cutoff
            // (`NodeBound.cutoff_hand_over_rule`); only a bound that reaches the cutoff hands
            // over what the cutoff closes (`handedOver`).
            let checked = Swift.min(cut, Swift.max(node.bound, result.dualBound ?? node.bound))
            if checked >= cut { return closed(bound: cut, iterations: result.iterations) }
            return Expansion(children: [], iterations: result.iterations, pruned: checked)

        case .unbounded:
            await tree.addWarning("a node LP was unbounded although the root LP was not; the node was dropped")
            return Expansion(children: [], iterations: result.iterations)

        case .limit:
            if node.attempt >= 2 {
                throw SearchFailure.iterationLimit(path: describe(node.changes))
            }
            let retry = NodeDraft(
                changes: node.changes, bound: node.bound, depth: node.depth, estimate: node.estimate,
                parentState: node.attempt == 0 ? node.parentState : nil, branch: node.branch,
                attempt: node.attempt + 1)
            return Expansion(children: [retry], iterations: result.iterations)

        case .optimal(let objective, let x, let reducedCosts):
            // The gain is measured from the parent's objective, as strong branching measures it;
            // not from the node's bound, which is the parent's checked one or an ancestor's.
            if let branch = node.branch, let parentObjective = branch.parentObjective ?? node.parentState?.objective,
                objective.isFinite, parentObjective.isFinite, node.attempt == 0
            {
                await tree.recordPseudocost(
                    column: Int(branch.column), up: branch.up,
                    gainPerUnit: Swift.max(0, objective - parentObjective) / Swift.max(branch.fraction, 1e-9))
            }
            // The node's bound is checked (STB-03.5): its objective alone can pass the minimum.
            let bound = result.nodeBound(objective: objective, parent: node.bound)
            if bound >= currentCutoff() {
                return closed(bound: bound, iterations: result.iterations)
            }
            var expansion = try await expand(
                node: node, changes: changes, objective: objective, bound: bound, x: x,
                reducedCosts: reducedCosts, state: result.state, worker: &worker, gate: &gate, scratch: &scratch)
            expansion.iterations += result.iterations
            return expansion
        }
    }

    /// Row TRE-02.6: what an infeasible node LP leaves in the tree's pool. `ray` is the
    /// engine's (`NodeLPStrategy.infeasibilityRay`), `node` the node's id and `changes` the
    /// bounds its LP was solved under.
    ///
    /// 1. No ray: nothing. (An engine without one; a node infeasible by crossed bounds.)
    /// 2. The ray is checked on the node's problem, `lp.applying(changes).farkasCheck`. A ray
    ///    that fails is counted (`SearchTree.proofRaysRejected`) and nothing is kept: the
    ///    engine certified on its own scaled copy, and the two can disagree on a multiplier
    ///    that is negligible in one of them. A ray of another length than the rows of `lp`
    ///    fails here.
    /// 3. `DualProofRow.fromRay(_:lp:)` on `lp`, the problem the worker solves, cut rows
    ///    included: the row holds at every point that satisfies those rows
    ///    (`verification/lean/DualProofs.lean`, `R1_row`), hence at every feasible point of
    ///    the search (`R3_with_cuts`), whatever the bounds of the node were: bounds the
    ///    propagation tightened, or reduced-cost fixing set below the cutoff, enter the check
    ///    and not the row.
    /// 4. `cleaned` at the bounds of `lp` itself, which hold at every feasible point; not at
    ///    the tree's global bounds, which hold only below their cutoff once an incumbent has
    ///    tightened them (`R4d_cutoff_bounds_fail`). A row that is refused there is dropped.
    /// 5. `SearchTree.addProof`. The pool refuses a row it holds.
    ///
    /// That the ray passed the check is not a claim about the row kept: cleaned, it may no
    /// longer exclude the node's box (`R4h_cleaned_may_not_close`), and nothing here needs it
    /// to. O(nonzeros + m + n) for an infeasible node, and one or no call of the tree.
    func keepProof(ray: [Double]?, node: Int, changes: [BoundChange]) async {
        guard let ray else { return }
        guard lp.applying(changes).farkasCheck(ray).certifies else {
            await tree.countRejectedProofRay()
            return
        }
        guard let row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        else { return }
        await tree.addProof(row, node: node)
    }

    /// The propagation of a node before its LP (rows TRE-01.5 and TRE-01.6): `nil` when the
    /// rows of the searched problem leave no point inside the node's bounds `changes` and the
    /// tree's global bounds, which closes the node; otherwise what it tightened
    /// (`NodeTightenings`), which says nothing about whether the node has a point.
    ///
    /// The worker's propagator (`WorkerScratch.propagator`) is made at the first call. Each
    /// call works on two levels:
    /// 1. **The base level.** When the tree's global bounds are newer than the ones the
    ///    propagator holds (`boundsVersion`), they are set, column by column (`setBounds`
    ///    intersects), and the rows are propagated from them. What that derives stays: it
    ///    holds wherever the global bounds do, for every point below `boundsCutoff`. A base
    ///    level that is infeasible closes this node and every later one of the worker: the
    ///    global bounds only tighten.
    /// 2. **The node.** A mark, the node's bounds, the propagation, and the undo to the mark,
    ///    whatever the result: the next node finds the base level, bit for bit.
    ///
    /// Each propagation may do `nodePropagationWorkFactor` times the problem's nonzeros of
    /// work. One that the limit ends closes nothing, and its bounds are valid as far as it
    /// got (`verification/lean/NodePropagation.lean`, `N8_work_limit_stop`); at the base
    /// level the next call goes on from there.
    ///
    /// The propagator's conclusions are the group PRP's, to its tolerances
    /// (`engine.searchTolerances`): a node is closed where a row's activity misses a side by
    /// more than its allowance or a column's bounds cross by more than the tolerance. No LP
    /// confirms it.
    ///
    /// **What is handed back.** The columns of the trail above the mark, each once, in the
    /// order they first moved: the node's own columns and those the rows moved from them. A
    /// column is listed when the propagator's bounds for it are inside the node's own. Those
    /// bounds include what the base level holds for the column, so a global bound reaches
    /// the node's LP for the columns the node touched, and for no other. A propagation the
    /// work limit ended hands back what it had: fewer bounds, each valid (`N8_work_limit_stop`).
    ///
    /// **The rows of the pool** (row TRE-02.7; with `SearchOptions.dualProofs`). The worker's
    /// copy of the tree's pool is refreshed when the tree's is newer. After the node's bounds
    /// are set and before the rows of the matrix are propagated, each row of the copy that
    /// does not read the cutoff goes once through `LinearPropagator.tightenExtra`, in the
    /// order of the slots, until one answers that the node's box holds no point of it, which
    /// closes the node, or the pass has done the work of one propagation
    /// (`nodePropagationWorkFactor` times the nonzeros; the rows left are not looked at, at
    /// this node). A pooled row holds at every feasible point of the search, so what it
    /// excludes of the node's box holds no feasible point
    /// (`verification/lean/DualProofs.lean`, `R2b_valid_row_closes`, `R5_tighten`); the box
    /// it is read on is the node's inside the base level, so a node it closes hands over
    /// `boundsCutoff` like any other (`R2c`, `R6c`). The bounds it sets are on the trail above
    /// the mark and leave with the undo, as the rows' own do. The rows that closed the node
    /// or set a bound are reported to the tree with `node`, when one is given
    /// (`SearchTree.markProofsActive`), after the undo.
    ///
    /// **With `dualProofs` and without `nodePropagation`** the rows of the matrix are not
    /// propagated, at the base level or at the node, and nothing is handed back: the node is
    /// closed by a pooled row (or by bounds of its own that cross) or goes to its LP as it
    /// came. While the copy of the pool is empty the call does nothing at all.
    func propagateNode(
        _ changes: [BoundChange], node: Int? = nil, scratch: inout WorkerScratch
    ) async -> NodeTightenings? {
        let limit = BranchAndBoundConstants.nodePropagationWorkFactor * lp.nnz
        // The rows of the matrix: a negative limit examines none of them.
        let rowLimit = options.nodePropagation ? limit : -1
        if options.dualProofs {
            if let pool = await tree.proofs(ifNewerThan: scratch.proofs.version) { scratch.proofs = pool }
            if !options.nodePropagation && scratch.proofs.rows.isEmpty { return NodeTightenings() }
        }
        // Taken out of the scratch while it is written, so that its arrays have one owner.
        var propagator: LinearPropagator
        if let held = scratch.propagator {
            propagator = held
            scratch.propagator = nil
        } else {
            propagator = LinearPropagator(lp, tolerances: engine.searchTolerances)
        }
        defer { scratch.propagator = propagator }

        if let global = await tree.globalBounds(ifNewerThan: scratch.boundsVersion) {
            for j in 0..<lp.n {
                propagator.setBounds(column: j, lower: global.lower[j], upper: global.upper[j])
            }
            scratch.boundsVersion = global.version
            scratch.boundsCutoff = global.cutoff
        }
        // With nothing queued this is two tests; after `.limit` it goes on where it stopped.
        if case .infeasible = propagator.propagate(workLimit: rowLimit) { return nil }

        let mark = propagator.mark()
        for change in changes {
            propagator.setBounds(column: Int(change.column), lower: change.lower, upper: change.upper)
        }
        // Row TRE-02.7: the pool's rows, each once, before the rows of the matrix. A box whose
        // own bounds cross is left to the propagation below, so that no pooled row is marked
        // for it.
        var closedByProof = false
        var active: [Int] = []
        var crossed = false
        if options.dualProofs, case .infeasible = propagator.propagate(workLimit: -1) { crossed = true }
        if options.dualProofs && !crossed {
            let workAtStart = propagator.work
            for (slot, row) in scratch.proofs.rows.enumerated() where !row.usesCutoff {
                if propagator.work - workAtStart > limit { break }
                let height = propagator.trail.count
                let holds = propagator.tightenExtra(
                    columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                if !holds || propagator.trail.count > height { active.append(scratch.proofs.ids[slot]) }
                if !holds {
                    closedByProof = true
                    break
                }
            }
        }
        let result = closedByProof ? .infeasible(row: nil) : propagator.propagate(workLimit: rowLimit)
        var tightened = NodeTightenings()
        if case .infeasible = result {
            // Nothing to hand back.
        } else if !options.nodePropagation {
            // `dualProofs` alone: the node goes to its LP as it came.
        } else {
            var seen = Set<Int32>()
            for entry in propagator.trail[mark...] where seen.insert(entry.column).inserted {
                let j = Int(entry.column)
                let (lower, upper) = (propagator.lower[j], propagator.upper[j])
                let own = bounds(of: j, in: changes)
                guard lower <= upper, lower > own.lower || upper < own.upper else { continue }
                let change = BoundChange(column: entry.column, lower: lower, upper: upper)
                if isInteger[j] { tightened.integer.append(change) } else { tightened.continuous.append(change) }
            }
        }
        propagator.undo(to: mark)
        if let node, !active.isEmpty { await tree.markProofsActive(ids: active, node: node) }
        if case .infeasible = result { return nil }
        return tightened
    }

    /// Whether the propagation of a node closes it: `propagateNode` without what it tightened.
    func propagationCloses(_ changes: [BoundChange], scratch: inout WorkerScratch) async -> Bool {
        await propagateNode(changes, scratch: &scratch) == nil
    }

    /// What follows an optimal node LP: a solution that is integral within the tolerance is
    /// rounded and becomes the incumbent if `IncumbentRule` admits the rounded point; otherwise
    /// the heuristics run, a branching variable is chosen and two children are created.
    /// `bound` is the node's bound (STB-03.5): `min(objective, dualBound)`, or the one the node
    /// came with where that is larger or there is no checked bound; it can be above
    /// `objective`. It is what
    /// the cutoff tests read and what the node's subtree and children carry.
    func expand(
        node: Node<State>, changes: [BoundChange], objective: Double, bound: Double, x: [Double],
        reducedCosts: [Double],
        state: State, worker: inout Engine.Worker, gate: inout WorkGate, scratch: inout WorkerScratch
    ) async throws -> Expansion<State> {
        var iterations = 0
        var fractional: [(column: Int32, value: Double)] = []
        for column in lp.integerColumns {
            let v = x[Int(column)]
            if Swift.abs(v - v.rounded()) > integrality { fractional.append((column, v)) }
        }
        if fractional.isEmpty {
            var solution = x
            for column in lp.integerColumns { solution[Int(column)] = solution[Int(column)].rounded() }
            let admitted = IncumbentRule.admits(solution, on: lp, feasibility: feasibility)
            var subtreeBound = bound
            if admitted {
                // The incumbent's objective is that of the stored point; the LP's differs by
                // what the rounding moved. The node is then closed by the ordinary cutoff test.
                let pointObjective = lp.internalObjective(at: solution)
                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
                // The subtree's bound is the node's checked one; when the rounding moved nothing,
                // the LP point is the stored point and the incumbent's number is the subtree's
                // bound where the checked bound reaches it (STB-03.5: never above it).
                if solution == x { subtreeBound = Swift.min(bound, pointObjective) }
                if bound >= currentCutoff() { return closed(bound: subtreeBound, iterations: 0) }
            }
            // The rounding moved the point out of the feasible set, or the engine's point was
            // never in it: the node is not solved. Branch on a column that is off its integer.
            fractional = offIntegerColumns(of: x, in: changes)
            if fractional.isEmpty {
                // Nothing is off its integer: the LP point is the admitted point. The leaf is closed
                // because nothing is left to branch on, not by the cutoff: only a bound that
                // reaches the cutoff hands over what the cutoff closes (STB-03.5).
                if admitted {
                    if subtreeBound >= currentCutoff() { return closed(bound: subtreeBound, iterations: 0) }
                    return Expansion(children: [], iterations: 0, pruned: subtreeBound)
                }
                throw SearchFailure.unresolvedPoint(path: describe(changes))
            }
        }

        if heuristics.rounding {
            await roundingHeuristic(x: x, node: node, scratch: &scratch)
        }
        if heuristics.diving, node.id % heuristics.divingInterval == 0 {
            iterations += try await dive(
                node: node, changes: changes, x: x, state: state, worker: &worker, gate: &gate)
        }
        if bound >= currentCutoff() {
            return closed(bound: bound, iterations: iterations)
        }

        guard let decision = try await chooseBranch(
            fractional: fractional, changes: changes, objective: objective, state: state, worker: &worker,
            gate: &gate, iterations: &iterations)
        else {
            // Both sides of some candidate are infeasible: so is the node.
            return Expansion(children: [], iterations: iterations)
        }

        let nodeState = NodeState(
            state: state, objective: objective, reducedCosts: Array(reducedCosts.prefix(lp.n)), values: x)
        let (lower, upper) = bounds(of: decision.column, in: changes)
        let down = decision.value.rounded(.down)
        func child(up: Bool) -> NodeDraft<State> {
            var childChanges = changes
            merge(
                BoundChange(column: Int32(decision.column), lower: up ? down + 1 : lower, upper: up ? upper : down),
                into: &childChanges)
            let probed = up ? decision.upBound : decision.downBound
            return NodeDraft(
                changes: childChanges, bound: Swift.max(bound, probed ?? bound), depth: node.depth + 1,
                estimate: objective + (up ? decision.upEstimate : decision.downEstimate), parentState: nodeState,
                branch: BranchRecord(
                    column: Int32(decision.column), up: up,
                    fraction: up ? down + 1 - decision.value : decision.value - down, parentObjective: objective),
                attempt: 0)
        }
        var children: [NodeDraft<State>] = []
        if decision.downFeasible && decision.upFeasible {
            // Child order: the side nearer the LP value first.
            let downFirst = decision.value - down <= 0.5
            children = downFirst ? [child(up: false), child(up: true)] : [child(up: true), child(up: false)]
        } else if decision.downFeasible {
            children = [child(up: false)]
        } else if decision.upFeasible {
            children = [child(up: true)]
        }
        return Expansion(children: children, iterations: iterations)
    }

    /// The integer columns of a node LP point that are off their integers by any amount and
    /// can be branched on: with d = ⌊v⌋, both [lower, d] and [d + 1, upper] are nonempty, so
    /// each child is a strictly smaller domain that excludes v.
    func offIntegerColumns(of x: [Double], in changes: [BoundChange]) -> [(column: Int32, value: Double)] {
        var result: [(column: Int32, value: Double)] = []
        for column in lp.integerColumns {
            let v = x[Int(column)]
            let down = v.rounded(.down)
            let fraction = v - down
            guard fraction > 0, fraction < 1 else { continue }
            let (lower, upper) = bounds(of: Int(column), in: changes)
            if lower <= down && down + 1 <= upper { result.append((column, v)) }
        }
        return result
    }

    // MARK: - Bound bookkeeping

    /// The bounds of a column at a node: the node's change for it, or the problem's bounds.
    func bounds(of column: Int, in changes: [BoundChange]) -> (lower: Double, upper: Double) {
        for change in changes where Int(change.column) == column { return (change.lower, change.upper) }
        return (lp.xl[column], lp.xu[column])
    }

    /// Adds a change, replacing an earlier one on the same column, so a path holds one entry
    /// per column.
    func merge(_ change: BoundChange, into changes: inout [BoundChange]) {
        if let index = changes.firstIndex(where: { $0.column == change.column }) {
            changes[index] = change
        } else {
            changes.append(change)
        }
    }

    func describe(_ changes: [BoundChange]) -> String {
        if changes.isEmpty { return "root" }
        let names = lp.names
        return changes.prefix(12).map { "\(names.column(Int($0.column))) in [\($0.lower), \($0.upper)]" }
            .joined(separator: ", ") + (changes.count > 12 ? ", … (\(changes.count) changes)" : "")
    }

    /// Reduced-cost fixing (§9.5): a column that was nonbasic at its lower bound in the
    /// parent LP, with reduced cost d_j > 0, cannot rise by more than (cutoff − z_LP)/d_j in
    /// any solution worth having; symmetric at the upper bound. For a binary column that
    /// fixes it; for a general integer it tightens the bound.
    func applyReducedCostFixing(
        _ parent: NodeState<State>, into changes: inout [BoundChange], cutoff: Double, skipping: Int32?
    ) {
        let slack = cutoff - parent.objective
        guard slack >= 0, slack.isFinite, parent.reducedCosts.count == lp.n, parent.values.count == lp.n else { return }
        var current: [Int32: (Double, Double)] = [:]
        for change in changes { current[change.column] = (change.lower, change.upper) }
        for column in lp.integerColumns where column != skipping {
            let j = Int(column)
            let d = parent.reducedCosts[j]
            if Swift.abs(d) <= 1e-9 { continue }
            let (lower, upper) = current[column] ?? (lp.xl[j], lp.xu[j])
            guard lower < upper else { continue }
            let value = parent.values[j]
            if d > 0, Swift.abs(value - lower) <= integrality {
                let room = (slack / d + 1e-9).rounded(.down)
                if lower + room < upper {
                    merge(BoundChange(column: column, lower: lower, upper: lower + room), into: &changes)
                }
            } else if d < 0, Swift.abs(value - upper) <= integrality {
                let room = (slack / -d + 1e-9).rounded(.down)
                if upper - room > lower {
                    merge(BoundChange(column: column, lower: upper - room, upper: upper), into: &changes)
                }
            }
        }
    }

    // MARK: - Incumbents

    /// Offers a solution to the tree and reports it when it is a new incumbent.
    ///
    /// In a search on a reduced problem (`reduction`) the candidate is first expanded to the
    /// columns of the problem as given and must pass `IncumbentRule.admits` there, at the
    /// search's feasibility tolerance (specification v0.2 §4.1, §7.7). A candidate that does
    /// not, or that has not the reduced problem's columns, is dropped and counted
    /// (`refusedCount`): the tree does not see it. The node that found it goes on as if the
    /// tree had not taken the point: its bound is handed over, not the point's objective.
    ///
    /// What the event and the history carry is then the objective of the problem as given at
    /// the expanded point, in its own sense: its costs times the point, the constant of the
    /// removed columns in it. The tree keeps `objective`, the number of the problem it
    /// searches, which is what it compares with the bounds of the node LPs: the two differ by
    /// rounding only (the reduced problem's constant is the same sum in another order).
    func offer(objective: Double, x: [Double], node: Int, source: String) async {
        var reported = flip * objective
        if let reduction {
            guard x.count == reduction.reduced.n else {
                refusedOnTheOriginal.wrappingIncrement(ordering: .relaxed)
                return
            }
            let expanded = reduction.expandPrimal(x)
            guard IncumbentRule.admits(expanded, on: reduction.original, feasibility: feasibility) else {
                refusedOnTheOriginal.wrappingIncrement(ordering: .relaxed)
                return
            }
            reported = reduction.original.objective(at: expanded)
        }
        // The tree queued the event when it accepted the solution (`SearchTree.deliver`).
        guard await tree.offerIncumbent(
            objective: objective, x: x, node: node, source: source, reportedObjective: reported) != nil
        else { return }
        // An improving incumbent tightens the global bounds (specification v0.2 §8.8; row
        // TRE-01.4): the reduced-cost rule at the root under the cutoff of this incumbent, the
        // number the nodes prune with (`cutoff(for:)`). It runs in the task that offered the
        // point, before that task takes its next node: a deterministic search has one worker,
        // so what a node reads of the global bounds does not depend on timing.
        if options.nodePropagation {
            let cut = cutoff(for: objective)
            let fixings = rootFixings(below: cut)
            if !fixings.isEmpty { await tree.tightenGlobal(fixings, below: cut) }
        }
        await tree.deliver(to: sink)
    }

    /// The reduced-cost rule at the root under `cutoff` (row TRE-01.4): the fixings of
    /// `applyReducedCostFixing` with the root's state, at the root LP's own bounds (the
    /// problem's), for the global bounds. Each is valid below `cutoff`: every point of the
    /// problem with an objective under it lies inside (`verification/lean/NodePropagation.lean`,
    /// `N4_rule_lower_below`, `N4_rule_upper_below`).
    ///
    /// Two things differ from the rule as the nodes apply it:
    /// - **The room is measured from the root's checked bound** (`NodeState.checkedBound`:
    ///   the smaller of the root LP's objective and its checked dual bound, of the multipliers
    ///   that gave the reduced costs), not from the reported objective: one other reduced
    ///   cost of the wrong sign by ε over a box of width w puts the reported objective ε·w
    ///   above the bound, and the rule then cuts off the optimum (`N5_reported_rule_cuts_the_optimum`,
    ///   `N5_safe_rule`). Without a checked bound, or with one of −∞, nothing is fixed.
    /// - **A bound that is not whole is not fixed from**: ⌊room⌋ added to it cuts off a point
    ///   (`N4_fractional_bound_cuts_a_point`). The root presolve rounds the bounds of integer
    ///   columns inward, so this takes a rule set without that rule.
    ///
    /// The rule is applied at the bounds of the LP that gave the bound, never at a bound
    /// looser than them (`N4_looser_bound_cuts_a_point`); the global bounds are only inside
    /// them, and the tree intersects. The checked bound is as good as the engine's: where a
    /// column has no bound of its own it stands on the reach of
    /// `CompiledLP.dualBound(y:near:missing:)` (§13.17 item 45 (a)).
    func rootFixings(below cutoff: Double) -> [BoundChange] {
        guard let checked = rootState.checkedBound else { return [] }
        let safe = NodeState(
            state: rootState.state, objective: Swift.min(rootState.objective, checked),
            reducedCosts: rootState.reducedCosts, values: rootState.values)
        var fixings: [BoundChange] = []
        applyReducedCostFixing(safe, into: &fixings, cutoff: cutoff, skipping: nil)
        return fixings.filter { fixing in
            // The rule moved the upper bound from the lower one, or the lower from the upper.
            let j = Int(fixing.column)
            let from = fixing.upper < lp.xu[j] ? lp.xl[j] : lp.xu[j]
            return from == from.rounded()
        }
    }

    /// Whether a point may become an incumbent: `IncumbentRule`, in Double, on the problem
    /// the search holds, which is the problem after the bounds-only presolve and not the
    /// problem as given: every row and column is there, with the column bounds the presolve
    /// tightened or fixed and with the sides of the rows it freed at their infinity (rule P2,
    /// since PRE-22.5). A freed side is implied by the presolve's final column bounds: the
    /// presolve judges it again over them at its end and keeps the row where it is not. So a
    /// point inside those bounds satisfies the freed side, within the presolve's tolerance;
    /// a point that stands outside a bound by the rule's tolerance can still miss a freed
    /// side by that tolerance times the coefficient, and the rule does not see it (finding 3
    /// of the review of group PRE-22, open). The same rule decides for the node LP's rounded
    /// point in `expand`.
    func isFeasible(_ point: [Double]) -> Bool {
        IncumbentRule.admits(point, on: lp, feasibility: feasibility)
    }

    // MARK: - Heuristics (§9.5)

    /// Simple rounding after every node LP: the nearest, the floor and the ceiling rounding
    /// of the integer columns. When the `batchedActivity` kernel is available a batch of
    /// randomized roundings goes to the GPU first, and the CPU re-evaluates every point it
    /// flags feasible in Double before that point becomes an incumbent (§6.4).
    func roundingHeuristic(x: [Double], node: Node<State>, scratch: inout WorkerScratch) async {
        func rounded(_ rule: (Double) -> Double) -> [Double] {
            var point = x
            for column in lp.integerColumns {
                let j = Int(column)
                point[j] = Swift.min(Swift.max(rule(x[j]), lp.xl[j].rounded(.up)), lp.xu[j].rounded(.down))
            }
            return point
        }
        var candidates: [[Double]] = [
            rounded { $0.rounded() },
            rounded { ($0 + integrality).rounded(.down) },
            rounded { ($0 - integrality).rounded(.up) },
        ]
        var best: (objective: Double, x: [Double])? = nil
        func consider(_ point: [Double]) {
            guard isFeasible(point) else { return }
            let objective = lp.internalObjective(at: point)
            if objective < (best?.objective ?? .infinity) { best = (objective, point) }
        }

        var screened = false
        let batch = heuristics.roundingBatch
        if let evaluator, !scratch.kernelGuard.isDisabled,
           KernelThresholds.allowsBatchedActivity(points: batch, nonzeros: lp.nnz, policy: context.metal) {
            // Randomized roundings: each integer column rounds up with probability equal to
            // its fractional part. The generator is seeded by the node, so the batch does not
            // depend on timing.
            var generator = seed ^ (UInt64(truncatingIfNeeded: node.id) &* 0x9E37_79B9_7F4A_7C15)
            func nextUniform() -> Double {
                generator &+= 0x9E37_79B9_7F4A_7C15
                var z = generator
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                z ^= z >> 31
                return Double(z >> 11) * (1.0 / 9_007_199_254_740_992.0)
            }
            while candidates.count < batch {
                candidates.append(rounded { value in
                    let floor = value.rounded(.down)
                    return value - floor > nextUniform() ? floor + 1 : floor
                })
            }
            var flat: [Double] = []
            flat.reserveCapacity(candidates.count * lp.n)
            for candidate in candidates { flat.append(contentsOf: candidate) }
            if let flags = await evaluator.evaluate(points: flat, count: candidates.count, tolerance: feasibility),
               flags.count == candidates.count {
                screened = true
                var flagged = 0
                var disagreements = 0
                for (k, flag) in flags.enumerated() where flag {
                    flagged += 1
                    let before = best?.objective
                    consider(candidates[k])
                    if !isFeasible(candidates[k]) { disagreements += 1 }
                    _ = before
                }
                if scratch.kernelGuard.record(candidates: flagged, disagreements: disagreements) {
                    let rate = Int((scratch.kernelGuard.disagreementRate * 100).rounded())
                    let text = "the batchedActivity kernel disagreed with fp64 verification on \(rate)% of the points it flagged and was disabled for this solve"
                    await tree.addWarning(text)
                    await sink.warn(text)
                }
            }
        }
        if !screened {
            for candidate in candidates.prefix(3) { consider(candidate) }
        }
        if let best, best.objective < currentCutoff() {
            await offer(objective: best.objective, x: best.x, node: node.id, source: "rounding")
        }
    }

    /// Fractional diving: repeatedly fix the integer column closest to an integer at that
    /// integer and re-solve, down to `divingMaxDepth` levels or `divingIterationLimit` LP
    /// iterations. Returns the LP iterations spent.
    func dive(
        node: Node<State>, changes: [BoundChange], x: [Double], state: State,
        worker: inout Engine.Worker, gate: inout WorkGate
    ) async throws -> Int {
        var used = 0
        var current = changes
        var point = x
        var parent = state
        var depth = 0
        while depth < heuristics.divingMaxDepth && used < heuristics.divingIterationLimit {
            var target = -1
            var smallest = Double.infinity
            for column in lp.integerColumns {
                let v = point[Int(column)]
                let distance = Swift.abs(v - v.rounded())
                if distance > integrality && distance < smallest {
                    smallest = distance
                    target = Int(column)
                }
            }
            if target < 0 {
                var solution = point
                for column in lp.integerColumns { solution[Int(column)] = solution[Int(column)].rounded() }
                if isFeasible(solution) {
                    await offer(objective: lp.internalObjective(at: solution), x: solution, node: node.id, source: "diving")
                }
                break
            }
            let (lower, upper) = bounds(of: target, in: current)
            let fixed = Swift.min(Swift.max(point[target].rounded(), lower), upper)
            merge(BoundChange(column: Int32(target), lower: fixed, upper: fixed), into: &current)
            let cut = currentCutoff()
            let result = try await engine.solveNode(
                &worker, changes: current, parent: parent, cutoff: cut < .infinity ? cut : nil,
                iterationLimit: Swift.max(1, heuristics.divingIterationLimit - used), gate: &gate)
            used += result.iterations
            guard case .optimal(let objective, let next, _) = result.outcome, objective < cut else { break }
            point = next
            parent = result.state
            depth += 1
        }
        return used
    }

    // MARK: - Branching (§9.5)

    /// Chooses the branching variable. Returns nil when a probe proves the node infeasible.
    func chooseBranch(
        fractional: [(column: Int32, value: Double)], changes: [BoundChange], objective: Double, state: State,
        worker: inout Engine.Worker, gate: inout WorkGate, iterations: inout Int
    ) async throws -> BranchDecision? {
        func fractionality(_ value: Double) -> Double {
            let down = value - value.rounded(.down)
            return Swift.min(down, 1 - down)
        }
        // Candidate order: most fractional first, ties to the lower column index.
        let order = fractional.indices.sorted {
            let (a, b) = (fractionality(fractional[$0].value), fractionality(fractional[$1].value))
            return a != b ? a > b : fractional[$0].column < fractional[$1].column
        }

        let reliability: Int
        let probeCount: Int
        switch branching {
        case .mostFractional:
            let pick = fractional[order[0]]
            return BranchDecision(column: Int(pick.column), value: pick.value)
        case .strong(let candidates):
            reliability = Int.max
            probeCount = Swift.max(1, candidates)
        case .pseudocost(let required):
            reliability = Swift.max(0, required)
            probeCount = Self.maxProbedCandidates
        }

        let snapshot = await tree.pseudocosts(for: fractional.map(\.column))
        // Candidates without enough observations in both directions are strong-branched.
        var toProbe: [Int] = []
        for index in order where toProbe.count < probeCount {
            let entry = snapshot.entries[index]
            if Swift.min(entry.downCount, entry.upCount) < reliability { toProbe.append(index) }
        }
        var probed = [(down: ProbeResult, up: ProbeResult)?](repeating: nil, count: fractional.count)
        if !toProbe.isEmpty {
            let results = try await runProbes(
                toProbe.map { fractional[$0] }, changes: changes, state: state, worker: &worker, gate: &gate)
            iterations += results.iterations
            for (k, index) in toProbe.enumerated() { probed[index] = results.probes[k] }
        }

        var best: BranchDecision? = nil
        var bestScore = -Double.infinity
        for index in order {
            let candidate = fractional[index]
            let downFraction = candidate.value - candidate.value.rounded(.down)
            let upFraction = 1 - downFraction
            let entry = snapshot.entries[index]
            var decision = BranchDecision(column: Int(candidate.column), value: candidate.value)
            var downGain = (entry.down ?? snapshot.averageDown) * downFraction
            var upGain = (entry.up ?? snapshot.averageUp) * upFraction
            if let probe = probed[index] {
                // The child's bound is the probe's; its gain is measured from the child's
                // objective where the probe solved it (`ProbeResult.value`).
                decision.downBound = probe.down.bound
                decision.upBound = probe.up.bound
                if let value = probe.down.value {
                    if value == .infinity {
                        decision.downFeasible = false
                    } else {
                        downGain = Swift.max(0, value - objective)
                        // A child's minimum is never below its parent's: a probe's value below the
                        // objective (a probe stopped with a weak checked bound) measured no gain and is
                        // no observation (closing review of group STB-03, finding 9;
                        // `NodeBound.probe_below_objective_fits_every_gain`).
                        if value >= objective {
                            await tree.recordPseudocost(column: Int(candidate.column), up: false, gainPerUnit: downGain / downFraction)
                        }
                    }
                }
                if let value = probe.up.value {
                    if value == .infinity {
                        decision.upFeasible = false
                    } else {
                        upGain = Swift.max(0, value - objective)
                        if value >= objective {
                            await tree.recordPseudocost(column: Int(candidate.column), up: true, gainPerUnit: upGain / upFraction)
                        }
                    }
                }
            }
            decision.downEstimate = downGain
            decision.upEstimate = upGain
            if !decision.downFeasible && !decision.upFeasible { return nil }
            if !decision.downFeasible || !decision.upFeasible {
                // One side is proven infeasible: branching here is a fixing, take it at once.
                return decision
            }
            let score = Swift.max(downGain, 1e-6) * Swift.max(upGain, 1e-6)
            if score > bestScore {
                bestScore = score
                best = decision
            }
        }
        return best
    }

    /// Strong-branching probes for a set of candidates, both directions each.
    ///
    /// Evaluated in parallel across candidates inside a nested task group governed by the
    /// `ConcurrencyBudget` (rule C7): when the budget grants slots, the candidates are spread
    /// over that many child tasks plus one, each with a private engine, while this task waits
    /// (its own slot is the "plus one"); when it grants none, the probes run inline.
    func runProbes(
        _ candidates: [(column: Int32, value: Double)], changes: [BoundChange], state: State,
        worker: inout Engine.Worker, gate: inout WorkGate
    ) async throws -> (probes: [(down: ProbeResult, up: ProbeResult)], iterations: Int) {
        let limit = Self.probeIterationLimit
        func childChanges(_ candidate: (column: Int32, value: Double), up: Bool) -> [BoundChange] {
            var result = changes
            let (lower, upper) = bounds(of: Int(candidate.column), in: changes)
            let down = candidate.value.rounded(.down)
            merge(
                BoundChange(column: candidate.column, lower: up ? down + 1 : lower, upper: up ? upper : down),
                into: &result)
            return result
        }

        var extra = 0
        if candidates.count >= 4 {
            extra = await budget.borrow(upTo: Swift.min(candidates.count, 8) - 1)
        }
        // Deterministic mode (rule C9): where a probe runs must not depend on the thread count.
        // A node with four or more candidates is probed on private engines whatever the budget
        // grants — with no free slot, in one child task while this task waits — so that every
        // probe starts from a factorization of the parent basis, built for it or kept from the
        // probe before it on the same engine when that probe ended on the parent's basic set,
        // and this worker's engine keeps the node's.
        let onPrivateEngines = tree.deterministic && candidates.count >= 4
        if extra == 0 && !onPrivateEngines {
            var results: [(down: ProbeResult, up: ProbeResult)] = []
            results.reserveCapacity(candidates.count)
            var used = 0
            for candidate in candidates {
                let down = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: false), parent: state, iterationLimit: limit, gate: &gate)
                let up = try await engine.countedProbe(
                    &worker, changes: childChanges(candidate, up: true), parent: state, iterationLimit: limit, gate: &gate)
                results.append((down, up))
                used += down.iterations + up.iterations
            }
            return (results, used)
        }

        let tasks = extra + 1
        let plans: [[(index: Int, down: [BoundChange], up: [BoundChange])]] = (0..<tasks).map { task in
            stride(from: task, to: candidates.count, by: tasks).map {
                ($0, childChanges(candidates[$0], up: false), childChanges(candidates[$0], up: true))
            }
        }
        let search = self
        let gathered: [(Int, ProbeResult, ProbeResult)]
        do {
            gathered = try await withThrowingTaskGroup(of: [(Int, ProbeResult, ProbeResult)].self) { group in
                for plan in plans {
                    group.addTask {
                        var own = search.engine.makeWorker(lp: search.lp, context: search.context)
                        var ownGate = WorkGate(deadline: search.deadline)
                        ownGate.stopFlag = search.tree.stopFlag
                        var part: [(Int, ProbeResult, ProbeResult)] = []
                        for item in plan {
                            let down = try await search.engine.countedProbe(
                                &own, changes: item.down, parent: state, iterationLimit: limit, gate: &ownGate)
                            let up = try await search.engine.countedProbe(
                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
                            part.append((item.index, down, up))
                        }
                        return part
                    }
                }
                var all: [(Int, ProbeResult, ProbeResult)] = []
                for try await part in group { all.append(contentsOf: part) }
                return all
            }
        } catch {
            await budget.giveBack(extra)
            throw error
        }
        await budget.giveBack(extra)
        let none = ProbeResult(bound: nil, iterations: 0)
        var results = [(down: ProbeResult, up: ProbeResult)](repeating: (none, none), count: candidates.count)
        var used = 0
        for (index, down, up) in gathered {
            results[index] = (down, up)
            used += down.iterations + up.iterations
        }
        return (results, used)
    }
}
