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
    /// The search ended without a point and with a leaf it could not settle, whose path this
    /// is: the leaf's LP point, rounded to its integers, is not admitted by `IncumbentRule`, no
    /// integer column is left whose bounds at the leaf can be split, one whole solve of the
    /// leaf (`TreeSearch.solveWhole`) ended no better: the same of its point, or no optimal and
    /// no infeasible answer, and the final check refuses the point too. It is not thrown: such a
    /// leaf is closed with its bound and the search goes on (`TreeSearch.leftUnresolved`).
    /// `SearchTree.summary` makes it the reason of a search that runs out of nodes without a point.
    case unresolvedPoint(path: String)
    /// The search ended without a point after it gave up `count` nodes whose LP claimed to be
    /// unbounded beside the root's optimum, the first of them at `path`: their points were not
    /// searched. Not thrown either (`SearchTree.dropNode`, `SearchTree.summary`).
    case droppedNodes(count: Int, path: String)

    var message: String {
        switch self {
        case .iterationLimit(let path):
            return "a node LP hit its iteration limit three times, the last from the root basis; path: \(path)"
        case .unresolvedPoint(let path):
            return "a node LP solution rounded to its integers violates the problem as given, no integer column is left to branch on, and solving the node once more as a problem of its own gave no point either; path: \(path)"
        case .droppedNodes(let count, let path):
            return "the search ended without a point after it dropped \(count) node\(count == 1 ? "" : "s") whose LP was unbounded although the root LP was not, and whose points were not searched; \(count == 1 ? "its" : "the first one's") path: \(path)"
        }
    }
}

/// What processing one node produced.
struct Expansion<State: Sendable>: Sendable {
    var children: [NodeDraft<State>]
    /// LP iterations spent on the node, its probes and its heuristics.
    var iterations: Int
    /// The smallest lower bound of what was closed at the slack cutoff inside the node's
    /// subtree without being explored, left unresolved (`TreeSearch.leftUnresolved`), or dropped
    /// because its LP claims to be unbounded; `.infinity` when there is none (`SearchTree.finish`).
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
    /// The lowest cutoff at which a row of the pool that reads the cutoff took something from
    /// the node the worker is processing (row TRE-03.4): it closed the node, or it tightened
    /// bounds that the node keeps. What it took holds no point with an objective at or below
    /// that cutoff, and may hold others, so the node hands the tree this cutoff
    /// (`verification/lean/DualProofs.lean`, `R4e_close`, `R4e_tighten`); under an objective step
    /// it hands over nothing for it (`TreeSearch.handedOver`). `+∞` when no such row did;
    /// `process` resets it for each node.
    var proofCutoff = Double.infinity
    /// Whether a row of the pool moved a bound in the last `TreeSearch.propagateNode`, and the node
    /// keeps what came of it.
    var movedByProofs = false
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
    /// The problem as the caller gave it, the sides of its rows of integer columns as they are read
    /// (`CompiledLP.withSidesAsRead`), where that is not `lp`: `lp` has the presolve's bounds
    /// and freed sides and the rows of the cut loop. `takenAsTheFinalCheckDoes`, and `isFeasible` at
    /// a freed side, judge a point there; `nil` stands for `lp`. A `var` with a default for the same
    /// reason as `reduction`.
    var given: CompiledLP? = nil
    /// `lp` with the sides that its presolve freed given back (`CompiledLP.givingBackFreedSides`):
    /// what a point is judged on first (`isFeasible`), and a leaf whose point only such a side
    /// refuses is solved whole on (`solveWhole`). `nil` where the presolve freed none. A `var` with a
    /// default for the same reason as `reduction`.
    var unfreed: CompiledLP? = nil
    /// How many splits of a column without a bound the rows with integer columns may ask for
    /// (`goesOn(with:)`). A `var` with a default for the same reason as `reduction`.
    var splitsWithoutEnd = BranchAndBoundConstants.integerRowSplitsWithoutEnd
    /// What the search keeps of its closings for the rule for incumbents (`RuleReading`); `nil` where
    /// nothing is kept. A `var` with a default for the same reason as `reduction`.
    var reading: RuleReading? = nil
    /// In the second search of an answer (`BranchAndBound.bestAdmitted`), what its points are judged
    /// on in place of `lp`, whose sides are moved out; `nil` in every other. A `var` with a default
    /// for the same reason as `reduction`.
    var admittedOn: AdmittedPoints? = nil
    /// How many they have asked for so far.
    let splitsOfOpenRanges = ManagedAtomic<Int>(0)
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

    /// Whether `bound`, the checked bound of a node the engine ended at the cutoff `cut`, reaches
    /// it. The multipliers of that bound carry the rounding of the solve, and with whole data the
    /// least value of a node can be the cutoff itself: under a slack cutoff a bound that misses it
    /// by no more than the objective of an answer may be off (`finalCheckObjective`) reaches it.
    /// Not under a step cutoff, which stands about that far above the next better value.
    func reaches(_ bound: Double, _ cut: Double) -> Bool {
        if objectiveStep > 0 { return bound >= cut }
        return cut - bound <= BranchAndBoundConstants.finalCheckObjective * Swift.max(1, Swift.abs(cut))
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

    /// The expansion of a leaf whose LP point, rounded (`point`), `IncumbentRule` does not admit,
    /// with nothing to branch on and a whole solve that ended no better (`expandSolvedWhole`).
    /// `bound` is a lower bound on every point of the leaf.
    ///
    /// A leaf at the cutoff is closed by it like any other. Where the final check takes the
    /// point (`takenAsTheFinalCheckDoes`), so does the search: the leaf is closed as one with an
    /// admitted point is, by the cutoff of the new incumbent, or with its bound. That bound is at
    /// most the point's objective: a point that misses a row within a tolerance can be worth less
    /// than every point of the leaf, and the tree would read the larger number as a
    /// contradiction (`SearchTree.acceptedBound`).
    ///
    /// A leaf inside bounds that go back to a row of the dual-proof pool is taken back to where
    /// they do (`searchedAgain`), and says nothing itself.
    ///
    /// Where a row of integer columns alone refuses the point, or one with continuous columns too that these cannot
    /// complete its whole values in, that row says what is left of the leaf (`integerRowRefusal`):
    /// nothing, and it is closed as one without a point is, or a smaller
    /// box, or two of them, which are searched like any node (`nodes(after:of:_:bound:state:)`). Over
    /// columns without a bound that has a limit (`goesOn(with:)`), past which the leaf is as any other.
    ///
    /// In a search on a reduced problem the row may be one that the presolve took out. A point that
    /// the reduced problem admits is then a candidate dropped like any other that the problem as given
    /// refuses (`offer`).
    ///
    /// Any other leaf is neither solved nor shown to be empty, and may hold a point that is worth
    /// having: it is closed all the same, and its bound stays in the bound the search
    /// proves, as it is and with an objective step too (`handedOver` drops only what the cutoff
    /// closed). The tree keeps the leaf for its answer (`SearchTree.leaveUnresolved`), and the
    /// search goes on.
    ///
    /// `state` is the node LP's own, from which the nodes that take the leaf's place start.
    func leftUnresolved(
        _ changes: [BoundChange], point: [Double], node: Node<State>, bound: Double, iterations: Int, state: State
    ) async -> Expansion<State> {
        if bound >= currentCutoff() { return closed(bound: bound, iterations: iterations) }
        if let objective = await takenAsTheFinalCheckDoes(point, node: node.id) {
            let kept = Swift.min(bound, objective)
            if kept >= currentCutoff() { return closed(bound: kept, iterations: iterations) }
            return Expansion(children: [], iterations: iterations, pruned: kept)
        }
        if let again = searchedAgain(node) { return Expansion(children: [again], iterations: iterations) }
        if let refusal = integerRowRefusal(of: point, in: changes), goesOn(with: refusal) {
            return Expansion(
                children: nodes(after: refusal, of: node, changes, bound: bound, state: state), iterations: iterations)
        }
        if reduction != nil, IncumbentRule.admits(point, on: lp, feasibility: feasibility, modelRows: modelRows) {
            refusedOnTheOriginal.wrappingIncrement(ordering: .relaxed)
            return Expansion(children: [], iterations: iterations, pruned: bound)
        }
        await tree.leaveUnresolved(bound: bound, path: describe(changes))
        return Expansion(children: [], iterations: iterations, pruned: bound)
    }

    /// For a leaf whose LP has a point that the search refuses, with a whole solve that finds none
    /// (`expandSolvedWhole`) or one that is refused as well (`leftUnresolved`), and for a node whose
    /// LP is infeasible without proof that the final check accepts no point there
    /// (`FinalCheck.provesNoAcceptedPoint`): the node to search again without the rows of the
    /// dual-proof pool, where the bounds go back to such a row. `nil` where they do not.
    ///
    /// What a pooled row takes from a node is no point of the model as written, and none that
    /// `IncumbentRule` admits (`DualProofRow.fromRay`). A leaf is judged by more than that. Its LP
    /// is solved within tolerances: where a side is missed by 6e-5 and an integer column with the
    /// coefficient 1e3 is free, that column can stand 6e-8 off its value and the LP has a point,
    /// whose rounding the final check takes, and the search with it (`takenAsTheFinalCheckDoes`).
    /// Where a pooled row has fixed the column, at the very value it is rounded to, nothing is left
    /// to pay with: the same leaf has no point, or one that misses another row than the one where
    /// the final check allows it, or the LP that would have led to it is infeasible, by 6e-8 where the
    /// final check allows 5e-6. The search without the pool answers with that point, and the pool
    /// is to save it nodes and not a point. That the leaf is empty as written says nothing
    /// of the points the final check takes (`verification/lean/WiderRule.lean`,
    /// `an_empty_leaf_holds_an_accepted_point`).
    ///
    /// So the search goes back to the node where a pooled row first moved a bound
    /// (`Node.proofOrigin`) and does it again as it came, with nothing read from the pool there or
    /// below, as the search without `dualProofs` has it. Not to the leaf without the pool's
    /// bounds: what the pool fixed there is a branching in that search, and it ends on
    /// other leaves (seeds 51, 1279 and 1387 of the family of `ReviewTRE02GroupFindingTests`).
    /// The bound is the origin's: the leaf's is one of a smaller box. An origin is searched again
    /// once (`SearchTree.absorb`), and its second search has no origins, so this ends; it costs
    /// at most the nodes that the search without the pool has below the origin, and only where a
    /// leaf is refused below the cutoff or a node is empty by less than the final check allows.
    func searchedAgain(_ below: Node<State>) -> NodeDraft<State>? {
        guard let node = below.proofOrigin?.node else { return nil }
        return NodeDraft(
            changes: node.changes, bound: node.bound, depth: node.depth, estimate: node.estimate,
            parentState: node.parentState, branch: node.branch, attempt: node.attempt, leavesProofsAlone: true,
            secondSearchOf: node.id)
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
            guard applyReducedCostFixing(parent, into: &changes, cutoff: cut, skipping: node.branch?.column) else {
                // A column has no value left under the cutoff, so the node has no point under it.
                return closed(bound: cut, iterations: 0)
            }
            // Every point the fixing removed from the node has an LP value above the cutoff.
            if changes != node.changes { fixedAway = handedOver(cut) }
        }
        scratch.proofCutoff = .infinity
        var expansion = try await solveAndExpand(
            node, changes: changes, cut: cut, worker: &worker, gate: &gate, scratch: &scratch)
        expansion.pruned = Swift.min(expansion.pruned, fixedAway)
        // Row TRE-03.4: what a row that reads the cutoff took from the node lies above that
        // cutoff and no higher is known of it (`R4e_close`).
        if scratch.proofCutoff < .infinity {
            expansion.pruned = Swift.min(expansion.pruned, handedOver(scratch.proofCutoff))
        }
        return expansion
    }

    /// The node LP under the node's bounds as `process` tightened them, and what follows from
    /// its outcome. `cut` is the cutoff `process` read.
    func solveAndExpand(
        _ arrived: Node<State>, changes: [BoundChange], cut: Double, worker: inout Engine.Worker,
        gate: inout WorkGate, scratch: inout WorkerScratch
    ) async throws -> Expansion<State> {
        var node = arrived
        // Row TRE-01.5: the propagation over the node's bounds comes before its LP. A node it
        // closes costs no LP. It hands the tree the cutoff under which the global bounds were
        // written, or where that is lower the one a row of the pool was read at (`process`, by
        // `scratch.proofCutoff`), as a node cut off by its LP bound does, and not `+∞`: the node
        // holds no point better than that cutoff, and may hold worse ones
        // (`verification/lean/NodePropagation.lean`, `N6c_hand_over`, `N6c_infinity_overclaims`).
        //
        // Row TRE-01.6: what it tightened without closing the node. The bounds of integer
        // columns join the node's changes, which its LP, its probes and dives and its children
        // take from here on; those of continuous columns go to this node's LP call and no
        // further (`N6b_children`, `N6e_children_without_continuous`). Nothing of it is
        // written into the tree's global bounds: a bound derived at a node holds at the node
        // (`N7_node_bound_is_not_global`).
        var changes = changes
        var lpChanges = changes
        // Row TRE-02.7: with `dualProofs` the rows of the tree's pool are part of that step,
        // and with `dualProofs` alone they are all of it: the node is closed by a pooled row
        // or goes to its LP with its own bounds.
        if options.nodePropagation || options.dualProofs {
            guard let tightened = await propagateNode(
                changes, node: node.id, readingProofs: !node.leavesProofsAlone, scratch: &scratch)
            else {
                return Expansion(
                    children: [], iterations: 0, pruned: scratch.boundsCutoff, closedByPropagation: true)
            }
            // From here on the node's bounds go back to a pooled row: the node as it came is kept
            // for what cannot be settled inside them (`searchedAgain`).
            if scratch.movedByProofs, node.proofOrigin == nil { node.proofOrigin = ProofOrigin(arrived) }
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
            // Asked about the node's own bounds, as below.
            reading?.close(changes, emptyBy: engine.infeasibilityRay(worker))
            guard options.dualProofs else { return Expansion(children: [], iterations: result.iterations) }
            let ray = engine.infeasibilityRay(worker)
            await keepProof(ray: ray, node: node.id, changes: lpChanges)
            // Inside bounds that go back to a pooled row the ray has to hold of the points that the
            // search takes by the final check's rule too (`searchedAgain`). It is asked about the node's bounds without
            // those the propagation gave the continuous columns for this LP: they are made for the
            // points that `IncumbentRule` admits.
            let again = node.proofOrigin == nil
                || FinalCheck.provesNoAcceptedPoint(
                    ray, on: lp.applying(changes), feasibility: feasibility, modelRows: modelRows)
                ? nil : searchedAgain(node)
            return Expansion(children: again.map { [$0] } ?? [], iterations: result.iterations)

        case .cutoff:
            // The engine stopped when its own objective reached the cutoff it was given; that
            // objective is not checked (STB-03.5). The node hands over its checked bound, or the
            // bound it came with where that is larger or there is none, at most the cutoff
            // (`NodeBound.cutoff_hand_over_rule`); only a bound that reaches the cutoff
            // (`reaches`) hands over what the cutoff closes (`handedOver`).
            //
            // Where the engine's own multipliers put the bound below the cutoff by more than an
            // objective may be off, the node is not cut off: a reduced cost that is zero to the
            // scaled copy has the wrong sign (`NodeLPResult.isUnproven`). It is solved whole.
            //
            // Row TRE-03.3: the engine's duals at the cutoff give the pool a row.
            if options.dualProofs, let duals = engine.lastDuals(worker) {
                await keepCutoffProof(
                    y: duals.y, reducedCosts: duals.reducedCosts, node: node.id, changes: lpChanges, cutoff: cut)
            }
            let checked = Swift.min(cut, Swift.max(node.bound, result.dualBound ?? node.bound))
            if reaches(checked, cut) {
                reading?.close(changes, boundedBy: engine.lastDuals(worker)?.y, near: rootState.values)
                return closed(bound: cut, iterations: result.iterations)
            }
            if result.dualBound != nil, FinalCheck.isBelow(checked, cut) {
                var expansion = try await expandSolvedWhole(
                    node: node, changes: changes, bound: checked, point: nil, state: result.state,
                    worker: &worker, gate: &gate, scratch: &scratch)
                expansion.iterations += result.iterations
                return expansion
            }
            return Expansion(children: [], iterations: result.iterations, pruned: checked)

        case .unbounded:
            // The root LP has an optimum, so the claim is false. The node's points are not
            // searched: it hands over the bound it came with, and the tree keeps that it was
            // dropped, for a search that ends without a point.
            await tree.dropNode(path: describe(changes))
            return Expansion(children: [], iterations: result.iterations, pruned: node.bound)

        case .limit:
            if node.attempt >= 2 {
                throw SearchFailure.iterationLimit(path: describe(node.changes))
            }
            let retry = NodeDraft(
                changes: node.changes, bound: node.bound, depth: node.depth, estimate: node.estimate,
                parentState: node.attempt == 0 ? node.parentState : nil, branch: node.branch,
                attempt: node.attempt + 1, proofOrigin: arrived.proofOrigin,
                leavesProofsAlone: arrived.leavesProofsAlone)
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
                // Row TRE-03.3: the multipliers are the reduced costs of the logical columns.
                if options.dualProofs, reducedCosts.count == lp.n + lp.m {
                    await keepCutoffProof(
                        y: Array(reducedCosts[lp.n...]), reducedCosts: reducedCosts, node: node.id, changes: lpChanges,
                        cutoff: currentCutoff())
                }
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
                return closed(bound: bound, iterations: result.iterations)
            }
            var expansion = try await expand(
                node: node, changes: changes, objective: objective, bound: bound, x: x,
                reducedCosts: reducedCosts, state: result.state, worker: &worker, gate: &gate, scratch: &scratch,
                lpChanges: lpChanges, unproven: result.isUnproven)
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
    /// 3. `DualProofRow.fromRay(_:lp:feasibility:)` on `lp`, the problem the worker solves, cut
    ///    rows included: the row holds at every point that satisfies those rows
    ///    (`verification/lean/DualProofs.lean`, `R1_row`), hence at every feasible point of
    ///    the search (`R3b_with_cuts`), whatever the bounds of the node were: bounds the
    ///    propagation tightened, or reduced-cost fixing set below the cutoff, enter the check
    ///    and not the row. It is made with this search's feasibility tolerance, so that it
    ///    also keeps the points `isFeasible(_:)` takes that satisfy those rows only within it
    ///    (`RowTolerance.lean`, `T1_sum_of_rows`).
    /// 4. `cleaned` at the bounds of `lp` itself, which hold at every feasible point; not at
    ///    the tree's global bounds, which hold only below their cutoff once an incumbent has
    ///    tightened them (`R4e_cutoff_bound_breaks_enumeration`). A row that is refused there
    ///    is dropped.
    /// 5. `SearchTree.addProof`. The pool refuses a row it holds.
    ///
    /// That the ray passed the check is not a claim about the row kept: cleaned, it may no
    /// longer exclude the node's box (`R4g_cleaned_row_may_not_close`), and nothing here needs
    /// it to. O(nonzeros + m + n) for an infeasible node, and one or no call of the tree.
    func keepProof(ray: [Double]?, node: Int, changes: [BoundChange]) async {
        guard let ray else { return }
        guard lp.applying(changes).farkasCheck(ray).certifies else {
            await tree.countRejectedProofRay()
            return
        }
        guard
            let row = DualProofRow.fromRay(ray, lp: lp, feasibility: feasibility)?
                .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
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
    /// are set and before the rows of the matrix are propagated, each row of the copy goes
    /// once through `LinearPropagator.tightenExtra`, in the
    /// order of the slots, until one answers that the node's box holds no point of it, which
    /// closes the node, or the pass has done the work of one propagation
    /// (`nodePropagationWorkFactor` times the nonzeros; the rows left are not looked at, at
    /// this node). The row of a ray holds at every feasible point of the search
    /// (`verification/lean/DualProofs.lean`, `R3_valid`), so what it excludes of the node's box
    /// holds no feasible point (`R5a_closes`, `R5b_lower`, `R5b_upper`, `R5b_integer`); of a row
    /// that reads the cutoff the next paragraph speaks. The box a row is read on is the node's
    /// inside the base level, so a node closed here hands over `boundsCutoff`, or the cutoff such
    /// a row was read at where that is lower (`R4e_close`). The bounds a row sets are on the trail above
    /// the mark and leave with the undo, as the rows' own do. The rows that closed the node
    /// or set a bound are reported to the tree with `node`, when one is given
    /// (`SearchTree.markProofsActive`), after the undo.
    ///
    /// **A row that reads the cutoff** (row TRE-03.4; `DualProofRow.usesCutoff`) is read
    /// through `atLeastForm(cutoff: currentCutoff())`, each time it is read: the same row
    /// closes more as the incumbent improves (`R6a_row_at_any_cutoff`, `R7a_later_cutoff`).
    /// While there is no incumbent it is skipped. What it excludes holds no point with an
    /// objective at or below that cutoff and may hold others, so a node that such a row
    /// closed, or helped close by a bound it moved, and with `nodePropagation` a node whose
    /// tightened bounds it moved, hands the tree that cutoff and not `+∞`
    /// (`R4e_close`, `R4e_tighten`), and under an objective step nothing (`handedOver`): the
    /// cutoff is written to `scratch.proofCutoff`, which `process`
    /// reads. A probe or a dive of the node that calls this function counts for the node.
    ///
    /// **With `dualProofs` and without `nodePropagation`** the rows of the matrix are not
    /// propagated, at the base level or at the node, and nothing is handed back: the node is
    /// closed by a pooled row (or by bounds of its own that cross) or goes to its LP as it
    /// came. While the copy of the pool is empty the call does nothing at all.
    ///
    /// **`readingProofs: false`** leaves the pool out, as without `dualProofs`: for a node of a
    /// second search (`searchedAgain`). `scratch.movedByProofs` says afterwards whether a pooled
    /// row moved a bound and the tightenings handed back hold what came of it.
    func propagateNode(
        _ changes: [BoundChange], node: Int? = nil, readingProofs: Bool = true, scratch: inout WorkerScratch
    ) async -> NodeTightenings? {
        let limit = BranchAndBoundConstants.nodePropagationWorkFactor * lp.nnz
        // The rows of the matrix: a negative limit examines none of them.
        let rowLimit = options.nodePropagation ? limit : -1
        let readsProofs = options.dualProofs && readingProofs
        scratch.movedByProofs = false
        if readsProofs {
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
        // Row TRE-03.4: the lowest cutoff at which a row that reads the cutoff closed the node
        // or moved a bound in this pass.
        var cutoffRead = Double.infinity
        if readsProofs, case .infeasible = propagator.propagate(workLimit: -1) { crossed = true }
        if readsProofs && !crossed {
            let workAtStart = propagator.work
            for (slot, row) in scratch.proofs.rows.enumerated() {
                if propagator.work - workAtStart > limit { break }
                let height = propagator.trail.count
                let holds: Bool
                if row.usesCutoff {
                    // Read at the cutoff of this moment; skipped while there is no incumbent.
                    let cutoff = currentCutoff()
                    guard cutoff < .infinity else { continue }
                    let form = row.atLeastForm(cutoff: cutoff)
                    holds = propagator.tightenExtra(
                        columns: form.columns, coefficients: form.coefficients, atLeast: form.constant)
                    if !holds || propagator.trail.count > height { cutoffRead = Swift.min(cutoffRead, cutoff) }
                } else {
                    holds = propagator.tightenExtra(
                        columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                }
                if !holds || propagator.trail.count > height { active.append(scratch.proofs.ids[slot]) }
                if !holds {
                    closedByProof = true
                    break
                }
            }
        }
        let result = closedByProof ? .infeasible(row: nil) : propagator.propagate(workLimit: rowLimit)
        // What the node keeps of a row that read the cutoff: its closing, by that row or by
        // another on the bounds it moved, or with `nodePropagation` the bounds handed back.
        var closedBelowCutoff = false
        if cutoffRead < .infinity {
            if case .infeasible = result { closedBelowCutoff = true }
            if closedBelowCutoff || options.nodePropagation {
                scratch.proofCutoff = Swift.min(scratch.proofCutoff, cutoffRead)
            }
        }
        var tightened = NodeTightenings()
        if case .infeasible = result {
            // Nothing to hand back.
        } else if !options.nodePropagation {
            // `dualProofs` alone: the node goes to its LP as it came.
        } else {
            scratch.movedByProofs = !active.isEmpty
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
        if let node, !active.isEmpty {
            await tree.markProofsActive(ids: active, node: node, closedBelowCutoff: closedBelowCutoff)
        }
        if case .infeasible = result { return nil }
        return tightened
    }

    /// Whether the propagation of a node closes it: `propagateNode` without what it tightened.
    func propagationCloses(_ changes: [BoundChange], scratch: inout WorkerScratch) async -> Bool {
        await propagateNode(changes, scratch: &scratch) == nil
    }

    /// What follows an optimal node LP: a solution that is integral within the tolerance is
    /// rounded and becomes the incumbent if `IncumbentRule` admits the rounded point; otherwise
    /// the heuristics run, a branching variable is chosen and two children are created. A
    /// column is a candidate only where the node's bounds can be split at its value
    /// (`offIntegerColumns`): one that an engine leaves off its integer although the node fixes
    /// it is none. A point that is off its integers in such columns alone gives nothing to branch
    /// on: after the heuristics the node has its whole solve (`expandSolvedWhole`), whose point
    /// is judged by its rounding, wherever it stands. Neither follows where a row with integer columns
    /// refuses the rounded point and shows that the node has none (`integerRowRefusal`). A rounded point that the
    /// search would take although its continuous columns leave a row open is completed first (`expandUncompleted`).
    /// `bound` is the node's bound (STB-03.5): `min(objective, dualBound)`, or the one the node
    /// came with where that is larger or there is no checked bound; it can be above
    /// `objective`. It is what
    /// the cutoff tests read and what the node's subtree and children carry.
    /// `lpChanges` are the bounds of the LP that was solved, `changes` with what was tightened
    /// for that LP only; without them the LP had `changes`. The checked pair of the children's
    /// reduced-cost fixing is computed over them (`CompiledLP.checkedReducedCosts`).
    /// `solvedWhole` says that the point is that of the node's whole solve (`expandSolvedWhole`):
    /// a node has one, and a second point that leads nowhere is the final check's to judge, or
    /// leaves the node unresolved (`leftUnresolved`).
    /// `unproven` says that the checked bound does not prove the LP's optimum
    /// (`NodeLPResult.isUnproven`). A leaf whose point is admitted has its whole solve then too,
    /// before it is closed below the cutoff with what that bound proves.
    func expand(
        node: Node<State>, changes: [BoundChange], objective: Double, bound: Double, x: [Double],
        reducedCosts: [Double],
        state: State, worker: inout Engine.Worker, gate: inout WorkGate, scratch: inout WorkerScratch,
        lpChanges: [BoundChange]? = nil, solvedWhole: Bool = false, unproven: Bool = false
    ) async throws -> Expansion<State> {
        var iterations = 0
        var fractional = offIntegerColumns(of: x, in: changes, byMoreThan: integrality)
        // Off its integer by more than the tolerance in a column that the node's bounds do not
        // split, and in no other: the point stands outside the node's bounds. It is no integral
        // point, and there is nothing to branch on.
        let astray = fractional.isEmpty && !solvedWhole
            && lp.integerColumns.contains { Swift.abs(x[Int($0)] - x[Int($0)].rounded()) > integrality }
        if fractional.isEmpty && !astray {
            let solution = roundedToIntegers(x)
            // Continuous values that leave a row open are the engine's, and so is the objective they give.
            if let expansion = try await expandUncompleted(
                solution, node: node, changes: changes, bound: bound, state: state, worker: &worker, gate: &gate,
                scratch: &scratch, solvedWhole: solvedWhole, iterations: &iterations) {
                return expansion
            }
            let admitted = isFeasible(solution)
            var subtreeBound = bound
            if admitted {
                // The incumbent's objective is that of the stored point; the LP's differs by
                // what the rounding moved. The node is then closed by the ordinary cutoff test.
                let pointObjective = lp.internalObjective(at: solution)
                await offer(objective: pointObjective, x: solution, node: node.id, source: "lp")
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
                // The subtree's bound is the node's checked one; when the rounding moved nothing,
                // the LP point is the stored point and the incumbent's number is the subtree's
                // bound where the checked bound reaches it (STB-03.5: never above it).
                if solution == x { subtreeBound = Swift.min(bound, pointObjective) }
                if bound >= currentCutoff() { return closed(bound: subtreeBound, iterations: iterations) }
            }
            // The rounding moved the point out of the feasible set, or the engine's point was
            // never in it: the node is not solved. Where the row that refuses the point has no other
            // for it either, that is all. Branch else on a column that is off its integer.
            if !admitted, node.proofOrigin == nil, integerRowRefusal(of: solution, in: changes) == .noPoint {
                return Expansion(children: [], iterations: iterations)
            }
            fractional = offIntegerColumns(of: x, in: changes)
            if fractional.isEmpty {
                // Nothing is off its integer, but for what a whole solve leaves in a column that
                // cannot be split: the LP point is the admitted point. The leaf is closed because
                // nothing is left to branch on, not by the cutoff: only a bound that reaches the
                // cutoff hands over what the cutoff closes (STB-03.5).
                if admitted {
                    if subtreeBound >= currentCutoff() { return closed(bound: subtreeBound, iterations: iterations) }
                    if unproven {
                        var expansion = try await expandSolvedWhole(
                            node: node, changes: changes, bound: subtreeBound, point: nil, hasPoint: true,
                            state: state, worker: &worker, gate: &gate, scratch: &scratch)
                        expansion.iterations += iterations
                        return expansion
                    }
                    return Expansion(children: [], iterations: iterations, pruned: subtreeBound)
                }
                if solvedWhole {
                    if admittedOn != nil, bound < currentCutoff(),
                       let objective = try await offerFromInside(
                        solution, node: node.id, gate: &gate, iterations: &iterations) {
                        // As in `leftUnresolved`: the leaf is worth what its bound says, and at most
                        // the point's objective.
                        let kept = Swift.min(bound, objective)
                        if kept >= currentCutoff() { return closed(bound: kept, iterations: iterations) }
                        return Expansion(children: [], iterations: iterations, pruned: kept)
                    }
                    return await leftUnresolved(
                        changes, point: solution, node: node, bound: bound, iterations: iterations, state: state)
                }
                var expansion = try await expandSolvedWhole(
                    node: node, changes: changes, bound: bound, point: solution, state: state, worker: &worker,
                    gate: &gate, scratch: &scratch)
                expansion.iterations += iterations
                return expansion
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
            reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
            return closed(bound: bound, iterations: iterations)
        }

        if astray {
            var expansion = try await expandSolvedWhole(
                node: node, changes: changes, bound: bound, point: roundedToIntegers(x), state: state,
                worker: &worker, gate: &gate, scratch: &scratch)
            expansion.iterations += iterations
            return expansion
        }

        guard let decision = try await chooseBranch(
            fractional: fractional, changes: changes, objective: objective, state: state, worker: &worker,
            gate: &gate, iterations: &iterations)
        else {
            // Both sides of some candidate are infeasible: so is the node.
            return Expansion(children: [], iterations: iterations)
        }

        // What the children's reduced-cost fixing reads. The bounds of the LP hold every point of
        // the node that is worth having (`N6d_tightened_lp`), and the children's integer bounds
        // lie inside them.
        let checked = lp.applying(lpChanges ?? changes).checkedReducedCosts(
            reducedCosts, objective: objective, near: x, missing: lp.missingBoundsInSearch)
        let nodeState = NodeState(
            state: state, objective: objective, reducedCosts: checked?.reducedCosts ?? [], values: x,
            checkedBound: checked?.bound)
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
                attempt: 0, proofOrigin: node.proofOrigin, leavesProofsAlone: node.leavesProofsAlone)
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

    /// What follows a node whose LP point leaves nothing to branch on, and is not admitted or
    /// stands outside the node's bounds: its LP is solved once more, whole (`solveWhole`), and
    /// that answer is judged as the node LP's was, with the larger of the two bounds. An LP
    /// without a point closes the node; where the node LP had one (`point`) inside bounds that go
    /// back to a row of the dual-proof pool, the search goes back there first (`searchedAgain`).
    /// Where that point is refused again, or there is no optimal
    /// and no infeasible answer and `point` is what is left, the node LP's own, rounded, the final
    /// check's rule and the rows with integer columns decide whether the node is resolved, and into
    /// what (`leftUnresolved`).
    ///
    /// The same, with `nil` for `point`, for a node whose LP is not known to be solved, because the
    /// engine's own multipliers put its bound below what it says (`NodeLPResult.isUnproven`): a
    /// leaf whose point the tree has (`hasPoint`), and a node that the engine's objective cut off.
    /// The whole solve can find a better point, a fractional one too, or the bound that the node
    /// LP did not have. With no answer the node is closed as without it, with `bound`; so is the
    /// leaf with the answer that its LP has no point, which the admitted one contradicts.
    ///
    /// The children, if there are any, start from the node LP's own basis (`state`): the whole
    /// solve hands out none.
    ///
    /// The cause is a tolerance read twice: a node LP ends on a bound that passes a row by less
    /// than the engine's tolerance on the scaled row and by more than the incumbent rule's on
    /// the row as given (§13.17, item 75 (c)), or leaves a column off the value the node fixes it
    /// at, in the same way (item 79 (h)).
    ///
    /// `takingWholeTermsOut` is for a node that fixes the integer columns of a row which the point's continuous values
    /// leave open (`expandUncompleted`): the solve has their terms in the sides (`solveWhole`).
    func expandSolvedWhole(
        node: Node<State>, changes: [BoundChange], bound: Double, point: [Double]?, hasPoint: Bool = false,
        takingWholeTermsOut: Bool = false,
        state: State, worker: inout Engine.Worker, gate: inout WorkGate, scratch: inout WorkerScratch
    ) async throws -> Expansion<State> {
        let whole = try await solveWhole(
            changes, withFreedSides: point.map(isRefusedByAFreedSide) ?? false,
            takingWholeTermsOut: takingWholeTermsOut, state: state, gate: &gate)
        switch whole.outcome {
        case .infeasible where !hasPoint:
            // The engine has two answers for the leaf: a point that the rule for incumbents refuses,
            // and none.
            reading?.leaveOpen()
            let again = point == nil || bound >= currentCutoff() ? nil : searchedAgain(node)
            return Expansion(children: again.map { [$0] } ?? [], iterations: whole.iterations)
        case .optimal(let objective, let x, let reducedCosts):
            let bound = whole.nodeBound(objective: objective, parent: bound)
            if bound >= currentCutoff() {
                reading?.close(changes, boundedBy: rowMultipliers(in: reducedCosts), near: x)
                return closed(bound: bound, iterations: whole.iterations)
            }
            var expansion = try await expand(
                node: node, changes: changes, objective: objective, bound: bound, x: x, reducedCosts: reducedCosts,
                state: state, worker: &worker, gate: &gate, scratch: &scratch, solvedWhole: true)
            expansion.iterations += whole.iterations
            return expansion
        case .infeasible, .cutoff, .unbounded, .limit:
            guard let point else { return Expansion(children: [], iterations: whole.iterations, pruned: bound) }
            return await leftUnresolved(
                changes, point: point, node: node, bound: bound, iterations: whole.iterations, state: state)
        }
    }

    /// The LP of a node as a problem of its own: `Engine.solve` of the searched problem's
    /// relaxation under the node's bounds `changes`, with no cutoff, no iteration limit and no
    /// warm start. The engines of the package presolve and refine such a solve and judge its
    /// point on the problem as given, which they do not do for a node. What was tightened for
    /// the node's LP alone is left out: the node has the points of its own bounds.
    ///
    /// `withFreedSides` puts the sides in that the root presolve freed (`unfreed`), for a node whose
    /// point nothing but such a side refuses: without it that point would be found again. A point of
    /// the solve that is refused so has the LP solved once more, with them. A point that something
    /// else refuses does not: with the freed sides an engine may see no point at all where one misses
    /// a row by a little more than the rule for incumbents allows and the final check passes it.
    /// `earlier` is what the solve before took of iterations: they count in this one's.
    ///
    /// `takingWholeTermsOut` solves the same LP with the terms of the integer columns that `changes` fix in the sides
    /// of the rows with continuous columns (`CompiledLP.withWholeTermsInTheSides`): an engine sees by how much the
    /// others miss such a row then, which beside terms of 10¹⁰ it does not. The multipliers are the same rows', and
    /// the checked bound is read on the problem that was solved.
    ///
    /// It runs in the worker's task, on one thread and unheard, inside what is left of the
    /// search's time, and sees the task's cancellation; a stop leaves as the gate's
    /// `StopSignal`. The bound of the result is the checked one of the reduced costs it reports.
    /// Its state is `state`, handed through.
    func solveWhole(
        _ changes: [BoundChange], withFreedSides: Bool = false, takingWholeTermsOut: Bool = false, earlier: Int = 0,
        state: State, gate: inout WorkGate
    ) async throws -> NodeLPResult<State> {
        try await gate.check()
        let node = (withFreedSides ? unfreed ?? lp : lp).applying(changes)
        let problem = takingWholeTermsOut ? node.withWholeTermsInTheSides() : node
        var own = context.silenced()
        own.warmStart = .none
        own.threads = 1
        own.timeLimit = gate.currentDeadline.remainingSeconds
        let analysis = try await engine.solve(problem.relaxed(), context: own)
        try await gate.check()
        let iterations = earlier + analysis.simplexIterations
        switch analysis.status {
        case .infeasible:
            return NodeLPResult(outcome: .infeasible, state: state, iterations: iterations)
        case .optimal:
            guard let x = analysis.primal, x.count == lp.n else { break }
            if !withFreedSides, isRefusedByAFreedSide(roundedToIntegers(x)) {
                return try await solveWhole(
                    changes, withFreedSides: true, takingWholeTermsOut: takingWholeTermsOut, earlier: iterations,
                    state: state, gate: &gate)
            }
            // An analysis speaks in the model's own sense, a node result in the minimization form.
            let reducedCosts = (analysis.reducedCosts ?? []).map { flip * $0 }
            let objective = lp.internalObjective(at: x)
            let checked = problem.checkedReducedCosts(
                reducedCosts, objective: objective, near: x, missing: lp.missingBoundsInSearch)
            return NodeLPResult(
                outcome: .optimal(objective: objective, x: x, reducedCosts: reducedCosts), state: state,
                iterations: iterations, dualBound: checked?.bound)
        default:
            break
        }
        return NodeLPResult(outcome: .limit, state: state, iterations: iterations)
    }

    /// The integer columns of a node LP point that are off their integers by more than
    /// `tolerance`, or by any amount, and can be branched on: with d = ⌊v⌋, neither x ≤ d nor
    /// x ≥ d + 1 is all that the node's bounds allow, so each child is a strictly smaller domain
    /// that excludes v (`verification/lean/BranchSplit.lean`, `S2_both_smaller`,
    /// `S2_value_left`). With whole bounds both children have a whole value. A search whose
    /// presolve does not round the bounds of integer columns can have one such as 0.5: the value
    /// 0.7 is branched on although no whole value lies below it
    /// (`S6_the_whole_test_refuses_a_healthy_branch`), and that child is empty.
    ///
    /// That is what ends a search (`S6_search_ends`). An LP point can stand outside the node's
    /// bounds by what the engine's tolerance on the scaled column is worth on the column as
    /// given: one that the node fixes at 1 comes back as 0.99998. Branched on, it gives a child
    /// with the node's own bounds, whose LP is the same one again (`S6_no_progress`;
    /// §13.17, item 79 (h)).
    func offIntegerColumns(
        of x: [Double], in changes: [BoundChange], byMoreThan tolerance: Double = 0
    ) -> [(column: Int32, value: Double)] {
        func isOff(_ v: Double) -> Bool {
            let fraction = v - v.rounded(.down)
            return fraction > 0 && fraction < 1 && Swift.abs(v - v.rounded()) > tolerance
        }
        func splits(_ lower: Double, _ upper: Double, at v: Double) -> Bool {
            let down = v.rounded(.down)
            return lower < down + 1 && down < upper
        }
        // The node's changes are read once, not once for each column: a node of the propagation
        // can have one for nearly every column.
        var unsplit: Set<Int32> = []
        for change in changes where isInteger[Int(change.column)] {
            let v = x[Int(change.column)]
            if isOff(v), !splits(change.lower, change.upper, at: v) { unsplit.insert(change.column) }
        }
        var result: [(column: Int32, value: Double)] = []
        for column in lp.integerColumns {
            let j = Int(column)
            let v = x[j]
            // A change lies inside the problem's bounds: what these do not split, it does not.
            if isOff(v), splits(lp.xl[j], lp.xu[j], at: v), !unsplit.contains(column) { result.append((column, v)) }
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
    /// parent LP, with reduced cost d_j > 0, cannot rise by more than (cutoff − z)/d_j in
    /// any solution worth having; symmetric at the upper bound. For a binary column that
    /// fixes it; for a general integer it tightens the bound.
    ///
    /// z is the parent's checked bound (`NodeState.checkedBound`), of the multipliers that gave
    /// d, and not the LP's reported objective: that one can lie above the bound, by ε·w for one
    /// other reduced cost of the wrong sign by ε over a box of width w, and the rule then cuts
    /// off the optimum (`verification/lean/NodePropagation.lean`, `N4_rule_lower`,
    /// `N4_rule_upper`, `N5_reported_rule_cuts_the_optimum`). A state without a checked bound
    /// fixes nothing.
    ///
    /// From a whole bound the new one is that bound and the floor of the room. From one that is
    /// not (a rule set without `.integerRounding` leaves them as they were given) it is the
    /// floor of the sum, at an upper bound the ceiling of the difference: the floor of the room
    /// alone cuts off a point (`N4_fractional_bound_cuts_a_point`;
    /// `verification/lean/FractionalFixing.lean`, `F1_rule_lower_below`, `F1_rule_upper_below`,
    /// and `F2_whole_lower`, `F2_whole_upper`: at a whole bound the two are one number).
    ///
    /// Returns false when that leaves a column no value inside its bounds, which takes a bound
    /// that is off its whole number by more than `IncumbentRule` forgives (`highest`): no point
    /// inside `changes` is worth having then (`F3_nothing_left_lower`,
    /// `F3_nothing_left_upper`). The other columns are fixed as always.
    @discardableResult
    func applyReducedCostFixing(
        _ parent: NodeState<State>, into changes: inout [BoundChange], cutoff: Double, skipping: Int32?
    ) -> Bool {
        guard let checked = parent.checkedBound else { return true }
        let slack = cutoff - Swift.min(parent.objective, checked)
        guard slack >= 0, slack.isFinite, parent.reducedCosts.count == lp.n, parent.values.count == lp.n else {
            return true
        }
        var hasValues = true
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
                let last = Self.highest(from: lower, room: slack / d + 1e-9, tolerance: tolerance(at: lower))
                if let last, last < upper {
                    merge(BoundChange(column: column, lower: lower, upper: last), into: &changes)
                }
                if last == nil { hasValues = false }
            } else if d < 0, Swift.abs(value - upper) <= integrality {
                let first = Self.lowest(from: upper, room: slack / -d + 1e-9, tolerance: tolerance(at: upper))
                if let first, first > lower {
                    merge(BoundChange(column: column, lower: first, upper: upper), into: &changes)
                }
                if first == nil { hasValues = false }
            }
        }
        return hasValues
    }

    /// The highest value an integer column can take at most `room` above its lower bound: from a
    /// bound that is not whole the floor of the sum, which is rounded up first, so that its own
    /// rounding loses no value. Nil when that is below the bound, and with it no value is left.
    ///
    /// One case is kept from that: a bound a hair above a whole number, as arithmetic leaves
    /// it (0.1·3·10 is 3.0000000000000004). `IncumbentRule` admits the whole value within
    /// `tolerance` of the bound, and the LP's value at the bound is rounded to it, so the
    /// bound stands for it and is what the column keeps.
    static func highest(from lower: Double, room: Double, tolerance: Double) -> Double? {
        if lower == lower.rounded() { return lower + room.rounded(.down) }
        let last = (lower + room).nextUp.rounded(.down)
        if last >= lower { return last }
        return lower - last <= tolerance ? lower : nil
    }

    /// The lowest value an integer column can take at most `room` below its upper bound, as
    /// `highest`.
    static func lowest(from upper: Double, room: Double, tolerance: Double) -> Double? {
        if upper == upper.rounded() { return upper - room.rounded(.down) }
        let first = (upper - room).nextDown.rounded(.up)
        if first <= upper { return first }
        return first - upper <= tolerance ? upper : nil
    }

    /// By how much `IncumbentRule` lets a column pass this bound.
    func tolerance(at bound: Double) -> Double { feasibility + IncumbentRule.roundoff * Swift.abs(bound) }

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
    ///
    /// `passed` says that the point has passed the final check's rule on the problem as given
    /// (`takenAsTheFinalCheckDoes`): it is not judged again by the narrower one here. Returns
    /// whether the point is the incumbent now.
    @discardableResult
    func offer(objective: Double, x: [Double], node: Int, source: String, passed: Bool = false) async -> Bool {
        var reported = flip * objective
        if let reduction {
            guard x.count == reduction.reduced.n else {
                refusedOnTheOriginal.wrappingIncrement(ordering: .relaxed)
                return false
            }
            let expanded = reduction.expandPrimal(x)
            guard passed || IncumbentRule.admits(expanded, on: reduction.original, feasibility: feasibility) else {
                refusedOnTheOriginal.wrappingIncrement(ordering: .relaxed)
                return false
            }
            reported = reduction.original.objective(at: expanded)
        }
        // The tree queued the event when it accepted the solution (`SearchTree.deliver`).
        guard await tree.offerIncumbent(
            objective: objective, x: x, node: node, source: source, reportedObjective: reported, byFinalCheck: passed) != nil
        else { return false }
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
        return true
    }

    /// Offers the point of a leaf the search is about to give up on, `point`, where the final
    /// check passes it although `IncumbentRule` does not, and returns its objective; `nil`, and
    /// nothing offered, where the final check refuses it too.
    ///
    /// The rule for incumbents allows a row an absolute tolerance, and an engine meets a scaled
    /// row within a relative one: the optimum of a model with a side of 33,448 can miss it by
    /// 2.5e-7, where the rule allows 1.8e-7 and the independent checker of §13.4 allows 0.033
    /// (§13.17, item 80 (f), of the answer; this is the same decision in the tree). Judged is
    /// what the answer is judged by, `FinalCheck.isAcceptedByTheChecker` on the problem as given,
    /// so that the final check does not throw out what is taken here; and an incumbent's integer
    /// columns are whole, also those a presolve took out and the expansion computed. So the point's
    /// activity in a row of integer columns alone is known, and such a row takes it by the rule for
    /// incumbents or not at all (`FinalCheck.isTakenByTheSearch`; §13.17, item 91): what an engine
    /// lets its scaled row miss is there no error of the point. A row with continuous columns too takes only
    /// whole values that these can complete (`IntegerRow.side`). The record
    /// of defenses says for each such incumbent what it misses and by how much.
    ///
    /// Not in a second search, whose points are those of the rule for incumbents (`admittedOn`).
    func takenAsTheFinalCheckDoes(_ point: [Double], node: Int) async -> Double? {
        guard admittedOn == nil else { return nil }
        let problem = reduction?.original ?? given ?? lp
        let whole = reduction?.expandPrimal(point) ?? point
        guard problem.integerColumns.allSatisfy({ whole[Int($0)] == whole[Int($0)].rounded() }),
            FinalCheck.isTakenByTheSearch(whole, on: problem, feasibility: feasibility)
        else { return nil }
        let objective = lp.internalObjective(at: point)
        if await offer(objective: objective, x: point, node: node, source: "lp", passed: true) {
            let miss = FinalCheck.furthestMiss(of: whole, on: problem, feasibility: feasibility) { $0.incumbents }
            await tree.recordDefense(
                .pointRulesDisagreed,
                "the LP point of node \(node) is an incumbent by the final check's rule: \(miss?.text ?? "no side is missed")")
        }
        return objective
    }

    /// `x` with every integer column at the whole number nearest to it.
    func roundedToIntegers(_ x: [Double]) -> [Double] {
        var point = x
        for column in lp.integerColumns { point[Int(column)] = point[Int(column)].rounded() }
        return point
    }

    /// The reduced-cost rule at the root under `cutoff` (row TRE-01.4): the fixings of
    /// `applyReducedCostFixing` with the root's state, at the root LP's own bounds (the
    /// problem's), for the global bounds. Each is valid below `cutoff`: every point of the
    /// problem with an objective under it lies inside (`verification/lean/NodePropagation.lean`,
    /// `N4_rule_lower_below`, `N4_rule_upper_below`).
    ///
    /// The room is measured from the root's checked bound, as at the nodes, and the reduced
    /// costs are of the multipliers that gave it (`CompiledLP.checkedReducedCosts`): the
    /// search makes the root's state so. Without a checked bound nothing is fixed.
    ///
    /// One thing differs from the rule as the nodes apply it. **A bound that is not whole is not
    /// fixed from**, although what the nodes do there would be valid here too
    /// (`verification/lean/FractionalFixing.lean`, `F1_rule_lower_below`): the global bounds go
    /// without. The root presolve rounds the bounds of integer columns inward, so this takes a
    /// rule set without that rule.
    ///
    /// The rule is applied at the bounds of the LP that gave the bound, never at a bound
    /// looser than them (`N4_looser_bound_cuts_a_point`); the global bounds are only inside
    /// them, and the tree intersects. The checked bound is as good as the engine's: where a
    /// column has no bound of its own it stands on the reach of
    /// `CompiledLP.dualBound(y:near:missing:)` (§13.17 item 45 (a)).
    func rootFixings(below cutoff: Double) -> [BoundChange] {
        var fixings: [BoundChange] = []
        applyReducedCostFixing(rootState, into: &fixings, cutoff: cutoff, skipping: nil)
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
    /// side by that tolerance times the coefficient, and the rule does not see it. So where a side
    /// was freed, the rule is asked with it (`unfreed`), and what only such a side refuses is
    /// taken where the final check passes it on the problem as given and no row with integer columns
    /// refuses it there (`FinalCheck.isTakenByTheSearch`): no incumbent misses a freed side
    /// by more than that lets it, and none is refused for one that it takes. The same
    /// decides for the node LP's rounded point in `expand`; what is refused there with nothing left
    /// to branch on is solved whole (`expandSolvedWhole`), and what is refused of that the final
    /// check judges (`leftUnresolved`).
    ///
    /// In a search on a reduced problem the rows with integer columns are asked too, as given and at the
    /// expanded point: that is what `offer` asks, and a point it would drop is none that closes a
    /// leaf.
    ///
    /// And no row with continuous columns may refuse the point's whole values, on the problem as given: where no
    /// values of those columns inside their bounds bring the row back to its side, the point is none of the model
    /// (`IncumbentRule.refusingIntegerRows`), however little of a scaled row it misses.
    func isFeasible(_ point: [Double]) -> Bool {
        isAdmittedByTheRule(point)
            && (reduction != nil || IncumbentRule.refusingIntegerRows(
                of: given ?? lp, at: point, feasibility: feasibility, onlyMixed: true
            ).isEmpty)
    }

    /// `isFeasible` without the rows with continuous columns; in a search on a reduced problem with them.
    /// In a second search the rule is asked on the problem as given (`admittedOn`), whose sides are not
    /// those of `lp`.
    private func isAdmittedByTheRule(_ point: [Double]) -> Bool {
        func isAdmitted(on problem: CompiledLP) -> Bool {
            IncumbentRule.admits(point, on: problem, feasibility: feasibility, modelRows: modelRows)
        }
        if let admittedOn { return isAdmitted(on: admittedOn.problem) }
        if let reduction {
            return isAdmitted(on: lp)
                && IncumbentRule.refusingIntegerRows(
                    of: reduction.original, at: reduction.expandPrimal(point), feasibility: feasibility
                ).isEmpty
        }
        guard let unfreed, let given else { return isAdmitted(on: lp) }
        return isAdmitted(on: unfreed)
            || (isAdmitted(on: lp) && FinalCheck.isTakenByTheSearch(point, on: given, feasibility: feasibility))
    }

    /// Whether nothing but a side that the presolve freed refuses `point`: the searched problem,
    /// which lacks the side, admits it.
    func isRefusedByAFreedSide(_ point: [Double]) -> Bool {
        unfreed != nil && IncumbentRule.admits(point, on: lp, feasibility: feasibility, modelRows: modelRows)
            && !isAdmittedByTheRule(point)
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
            // The objective of a point whose continuous values leave a row open is not one of the model.
            guard isFeasible(point), uncompletedRows(at: point).isEmpty else { return }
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
                    // The kernel judges on `lp`, and so does the count of what it got wrong.
                    if !IncumbentRule.admits(candidates[k], on: lp, feasibility: feasibility, modelRows: 0) {
                        disagreements += 1
                    }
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
                guard isFeasible(solution) else { break }
                if !uncompletedRows(at: solution).isEmpty {
                    guard case .point(let completed) = try await completion(
                        of: solution, in: current, state: state, gate: &gate, iterations: &used), isFeasible(completed)
                    else { break }
                    solution = completed
                }
                await offer(objective: lp.internalObjective(at: solution), x: solution, node: node.id, source: "diving")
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
                let (below, above) = (childChanges(candidate, up: false), childChanges(candidate, up: true))
                let down = try await engine.countedProbe(
                    &worker, changes: below, parent: state, iterationLimit: limit, gate: &gate)
                if down.bound == .infinity { reading?.close(below, emptyBy: engine.infeasibilityRay(worker)) }
                let up = try await engine.countedProbe(
                    &worker, changes: above, parent: state, iterationLimit: limit, gate: &gate)
                if up.bound == .infinity { reading?.close(above, emptyBy: engine.infeasibilityRay(worker)) }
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
                            if down.bound == .infinity {
                                search.reading?.close(item.down, emptyBy: search.engine.infeasibilityRay(own))
                            }
                            let up = try await search.engine.countedProbe(
                                &own, changes: item.up, parent: state, iterationLimit: limit, gate: &ownGate)
                            if up.bound == .infinity {
                                search.reading?.close(item.up, emptyBy: search.engine.infeasibilityRay(own))
                            }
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
