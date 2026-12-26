// Node and tree data, the search tree actor and termination detection (specification §9.2, §9.3).

import Atomics
import HeapModule
import ZTronLPCore
import ZTronLPNumerics

/// The parent's warm-start state and LP facts, shared by the parent's children.
///
/// Immutable: every stored property is a `let` of a `Sendable` type, so the class is
/// `Sendable` without any unchecked conformance. A processed node yields at most two children
/// that reference one `NodeState`, so the tree holds one basis per processed node with open
/// children, not one per open node.
final class NodeState<State: Sendable>: Sendable {
    let state: State
    /// The parent's LP objective (minimization form).
    let objective: Double
    /// The parent's structural reduced costs, for reduced-cost fixing at the children: those of
    /// the multipliers behind `checkedBound` (`CompiledLP.checkedReducedCosts`), 0 for a
    /// continuous column; empty where the parent's LP gave no such pair.
    let reducedCosts: [Double]
    /// The parent's structural LP values; fixing needs to know which bound a column sat on.
    let values: [Double]
    /// A checked lower bound of the LP that gave `reducedCosts`, from the same multipliers, and
    /// at most `objective`. `nil` where the search has none, and then nothing is fixed from the
    /// state: an engine that does not report the reduced costs of the logicals. In the root's
    /// state it is also at most the engine's own checked bound (`NodeLPResult.dualBound`), and
    /// `nil` where the engine hands out none and after a finished round of the cut loop.
    ///
    /// It is what reduced-cost fixing starts from, at a node's children and into the global
    /// bounds (row TRE-01.4): with
    /// z at most the weak-duality bound of the multipliers behind the reduced costs the rule
    /// is valid below its cutoff, and with the reported objective, or with a bound of other
    /// multipliers, it cuts off the optimum (`verification/lean/NodePropagation.lean`,
    /// `N5_safe_rule`, `N5_reported_rule_cuts_the_optimum`,
    /// `N5_bound_of_other_multipliers_cuts_the_optimum`). Not counted in `approximateBytes`.
    let checkedBound: Double?
    let approximateBytes: Int

    init(state: State, objective: Double, reducedCosts: [Double], values: [Double], checkedBound: Double? = nil) {
        self.state = state
        self.objective = objective
        self.reducedCosts = reducedCosts
        self.values = values
        self.checkedBound = checkedBound
        let stateBytes = (state as? any NodeStateSizing)?.approximateBytes ?? MemoryLayout<State>.stride
        approximateBytes = stateBytes + (reducedCosts.count + values.count) * MemoryLayout<Double>.stride + 64
    }
}

/// The branching decision that created a node; the node's LP turns it into a pseudocost
/// observation.
struct BranchRecord: Sendable, Hashable {
    let column: Int32
    let up: Bool
    /// The distance the branched variable had to move to satisfy the branch, in (0, 1).
    let fraction: Double
    /// The objective of the parent's LP, from which the node's gain is measured; `nil` falls
    /// back to the parent's state, and without one no gain is recorded.
    var parentObjective: Double? = nil
}

/// The first node of a path at which a row of the dual-proof pool moved a bound, as it came to
/// its worker: with none of what such a row moves (`Node.proofOrigin`). A class, so that the nodes
/// below it share one; immutable, like `NodeState`.
final class ProofOrigin<State: Sendable>: Sendable {
    let node: Node<State>

    init(_ node: Node<State>) { self.node = node }
}

/// A node of the search tree.
struct Node<State: Sendable>: Sendable {
    let id: Int
    /// Full path from the root, one entry per changed column, length ≤ depth plus the fixings.
    let changes: [BoundChange]
    /// A lower bound of the node's box, in the minimization form: the bound its parent
    /// computed (`NodeLPResult.nodeBound`: the larger of the parent's own bound and its
    /// checked bound, at most its objective), or a probe's bound where that is larger
    /// (`TreeSearch.expand`). −∞ where nothing above the node was checked. Not the parent's
    /// LP objective, which is not checked (STB-03.5).
    let bound: Double
    let depth: Int
    /// Pseudocost-based best-estimate.
    let estimate: Double
    /// Immutable class holding the parent's state; shared by siblings. `nil` warm-starts from
    /// the root state instead.
    let parentState: NodeState<State>?
    let branch: BranchRecord?
    /// 0 for a first attempt, 1 after one iteration-limit retry (budget × 4), 2 for the cold
    /// attempt from the root state (rule L5).
    let attempt: Int
    /// Where the bounds in `changes` go back to a row of the dual-proof pool: the node to search
    /// again without the pool if a leaf below it, or the emptiness of a node, cannot be settled
    /// (`TreeSearch.searchedAgain(_:)`). Its box contains this node's. `nil` where no such row
    /// moved a bound on the path, and so in every search but one with
    /// `SearchOptions.nodePropagation` and `dualProofs`.
    var proofOrigin: ProofOrigin<State>? = nil
    /// Whether the node and all that comes of it leave the rows of the pool alone: they belong to
    /// the second search of such an origin, and have none themselves.
    var leavesProofsAlone = false

    /// What the origin holds is not in it: the nodes below an origin share one, and a node that
    /// gives up its parent's state gives up the origin's too (`SearchTree.checkMemory`).
    var approximateBytes: Int {
        changes.count * MemoryLayout<BoundChange>.stride + 96 + (parentState?.approximateBytes ?? 0)
    }
}

/// A node as a worker creates it; the tree assigns the id.
struct NodeDraft<State: Sendable>: Sendable {
    var changes: [BoundChange]
    var bound: Double
    var depth: Int
    var estimate: Double
    var parentState: NodeState<State>?
    var branch: BranchRecord?
    var attempt: Int = 0
    /// `Node.proofOrigin` and `Node.leavesProofsAlone`.
    var proofOrigin: ProofOrigin<State>? = nil
    var leavesProofsAlone = false
    /// On the draft of a second search, the id of the origin it searches again: the tree takes
    /// the first such draft of an origin and drops the others (`SearchTree.absorb`).
    var secondSearchOf: Int? = nil
}

/// Heap entry: nodes ordered by a two-part key chosen by the node selection rule.
struct OpenNode<State: Sendable>: Comparable, Sendable {
    let primary: Double
    let secondary: Int
    let node: Node<State>

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.primary != rhs.primary ? lhs.primary < rhs.primary : lhs.secondary < rhs.secondary
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.primary == rhs.primary && lhs.secondary == rhs.secondary
    }
}

/// The incumbent: the best integral solution found so far (minimization form).
struct Incumbent: Sendable {
    var objective: Double
    var x: [Double]?
    /// Whether the final check's rule took the point where `IncumbentRule` refused it
    /// (`TreeSearch.takenAsTheFinalCheckDoes`). What the search proves is of the points of the
    /// narrower rule, so such a point is not shown to be the best of its own kind
    /// (`BranchAndBound.nothingBetterPassesTheFinalCheck`).
    var byFinalCheck = false
}

/// Why the tree stopped handing out nodes.
enum CloseReason: Sendable, Equatable {
    /// Every node was processed or pruned. For a search without a point that is the claim that
    /// there is none: the summary of one that left a leaf unresolved gives a failure in its
    /// place (`SearchTree.summary`).
    case complete
    /// The gap between the incumbent and the proven bound is within tolerance.
    case gapReached
    case nodeLimit
    case timeLimit
    case cancelled
    case memoryBudget
    case numericalFailure(String)
    /// The search was asked to stop at its first incumbent and has it
    /// (`SearchTree.stopAtFirstIncumbent`; specification v0.2 §9.5).
    case firstIncumbent
}

/// One pseudocost table row: the average objective gain per unit of fractionality removed, in
/// each direction, with the number of observations behind it.
struct Pseudocost: Sendable {
    var downSum = 0.0
    var downCount = 0
    var upSum = 0.0
    var upCount = 0

    var down: Double? { downCount > 0 ? downSum / Double(downCount) : nil }
    var up: Double? { upCount > 0 ? upSum / Double(upCount) : nil }
}

/// The shared state of one branch-and-bound search (rule C2: shared mutable state lives in
/// actors).
///
/// Invariant (§9.3): every `next()` that returns a node is paired with exactly one `finish`
/// or `abandon`. Consequently `inFlight == 0 && open.isEmpty` holds if and only if the search
/// is complete, and a waiter is resumed either with a node or with `nil` under that condition
/// or after `close()`. No continuation can leak: `wake()` runs after every state change, and
/// on `close()` every waiter is resumed (rule L4).
actor SearchTree<State: Sendable> {
    // MARK: Configuration

    let selection: NodeSelection
    let deterministic: Bool
    let gap: Gap
    let nodeLimit: Int?
    let memoryBudget: Int
    /// Smallest possible improvement of the objective, when the objective is integral on
    /// integer columns; 0 otherwise.
    let objectiveStep: Double
    let started: UInt64
    /// −1 for a maximizing model: the tree is in the minimization form, and the numbers its
    /// warnings name are multiplied by `flip` to be in the model's sense.
    let flip: Double
    /// The search wants one point and no optimum (specification v0.2 §9.5, the feasibility
    /// search behind an unbounded relaxation): the first incumbent closes the tree with the
    /// reason `.firstIncumbent`, and no later point is taken. False in every other search.
    let stopAtFirstIncumbent: Bool

    // MARK: Shared, lock-free (rule C5)

    /// The incumbent objective as a bit pattern, read by workers without hopping to the actor.
    nonisolated let incumbentBits: ManagedAtomic<UInt64>
    /// Raised when the tree closes, so workers in the middle of an LP stop within one tick.
    nonisolated let stopFlag: StopFlag

    // MARK: State

    private var open = Heap<OpenNode<State>>()
    private var inFlight = 0
    private var inFlightBounds: [Int: Double] = [:]
    private var waiters: [CheckedContinuation<Node<State>?, Never>] = []
    private var closed = false
    private(set) var closeReason: CloseReason? = nil
    private(set) var incumbent: Incumbent

    private var nextID = 1
    private var openBytes = 0
    private var pseudocosts: [Pseudocost]
    private(set) var nodesProcessed = 0
    /// How many of the nodes processed were closed by the propagation over their bounds,
    /// before any LP (row TRE-01.5); they are counted in `nodesProcessed` too. 0 in a search
    /// without `SearchOptions.nodePropagation`.
    private(set) var nodesClosedByPropagation = 0
    private(set) var lpIterations = 0
    private(set) var incumbentHistory: [IncumbentEvent] = []
    private(set) var warnings: [String] = []
    private var lastBound = -Double.infinity
    private var lastNodeReport: UInt64
    private var nodesSinceRestart = 0
    /// Events wait here until the one task that is draining the queue delivers them, so that
    /// they reach the listener in the order the tree produced them, whichever worker asked
    /// (the arrangement of CP-SAT's `SolutionStore`).
    private var pendingEvents: [SolverEvent] = []
    private var draining = false
    /// The smallest bound of everything that left the search unexplored: nodes pruned here
    /// at the cutoff and what the workers closed at the slack cutoff, left unexplored or left
    /// unresolved (the `pruned` of `finish` and `begin`). The proven bound can never exceed it.
    private var prunedBound = Double.infinity
    /// The bounds of the leaves the search could not settle (`leaveUnresolved`), in the order
    /// they came: 8 bytes for a leaf that cost a whole solve. What they mean for the proven
    /// bound is in `prunedBound`; the list is for the answer (`summary`), which counts those
    /// that the last incumbent does not answer for.
    private var unresolvedBounds: [Double] = []
    /// The least of `unresolvedBounds`, the first of equals, and the path of its leaf.
    private var leastUnresolved: (bound: Double, path: String) = (.infinity, "")
    /// The origins that are being searched again, or were (`NodeDraft.secondSearchOf`), by id.
    private var searchedAgain: Set<Int> = []
    /// The nodes given up because their LP claimed to be unbounded (`dropNode`), and the path of
    /// the first.
    private var droppedNodes: (count: Int, path: String) = (0, "")
    /// Set when `checkBound` refuses the bound of the parts (STB-03.6), for the rest of the
    /// search: nothing is proven from then on (closing review of group STB-03, finding 2).
    private var boundRefused = false
    private var boundRefusalWarned = false

    // MARK: Global bounds (specification v0.2 §8.8)

    /// The global lower bound of every column of the search problem, in its columns (under
    /// `presolve: .reduce`, the reduced problem's). Where the search starts it is the
    /// problem's own bound; `tightenGlobal(column:lower:upper:)` is the one thing that changes
    /// it, and it only tightens. `-.infinity` for a column without one.
    private(set) var globalLower: [Double]
    /// The global upper bound of every column, as `globalLower`; `.infinity` without one.
    private(set) var globalUpper: [Double]
    /// How many calls of `tightenGlobal(column:lower:upper:)` have changed a bound: 0 for the
    /// bounds the tree was made with.
    private(set) var globalVersion = 0
    /// The smallest cutoff under which a bound was written into the global bounds
    /// (`tightenGlobal(_:below:)`); `+∞` while every write was valid for every point of the
    /// problem (the bounds the tree was made with, the propagation at the root). Below it the
    /// global bounds are valid: every point with an objective under it lies inside them. A
    /// point at or above it can lie outside, the incumbent included, so the global bounds are
    /// no test of feasibility (`verification/lean/NodePropagation.lean`, `N2_mixed`,
    /// `N2_global_bounds_are_no_feasibility_test`).
    private(set) var globalCutoff = Double.infinity

    /// The dual-proof rows of this search (specification v0.2 §8.9; row TRE-02.4): written
    /// through `addProof(_:node:)` and read by the workers as copies
    /// (`proofs(ifNewerThan:)`). Empty, at version 0, in a search that adds none.
    private(set) var proofPool = DualProofPool()
    /// The rows the pool took (`addProof(_:node:)` returned true); 0 in a search without
    /// `SearchOptions.dualProofs`.
    private(set) var proofsAdded = 0
    /// Those of `proofsAdded` that read the cutoff (row TRE-03.3; `DualProofRow.usesCutoff`).
    private(set) var cutoffProofsAdded = 0
    /// A test hook (row TRE-03.6): once `recordCutoffProofs()` was called, every row that
    /// reads the cutoff, as the pool took it, with the cutoff that closed its node. `nil`
    /// otherwise, and then nothing is kept. No decision of the search reads it.
    private(set) var cutoffProofLog: [(row: DualProofRow, cutoff: Double)]? = nil
    /// How many nodes the tree has handed out (row TRE-03.5: the pool is aged at every
    /// `dualProofAgeingInterval`th).
    private var handedOut = 0
    /// In a deterministic tree: the rows offered for a node that is out, in the order they
    /// were offered, until the node is finished (row TRE-03.5).
    private var heldProofs: [Int: [(row: DualProofRow, cutoff: Double)]] = [:]
    /// In a deterministic tree: the pooled rows that were of use at a node that is out
    /// (`DualProofPool.ids`), until the node is finished.
    private var heldMarks: [Int: [Int]] = [:]
    /// The nodes closed before their LP at which a row that reads the cutoff had closed the
    /// node or moved a bound (row TRE-03.4); they are among `nodesClosedByPropagation`.
    private(set) var nodesClosedByCutoffProofs = 0
    /// The rays of infeasible node LPs that did not pass `CompiledLP.farkasCheck` on their
    /// node's problem (row TRE-02.6): counted, and nothing kept for them.
    private(set) var proofRaysRejected = 0

    /// - Parameters:
    ///   - objectiveToBeat: An objective from outside the search. The tree starts with the cutoff
    ///     of an incumbent that has it, and has no incumbent: what does not beat it by the gap,
    ///     or under an objective step by the step, is pruned and is not taken.
    ///   - lower, upper: The global bounds the tree starts from: the search problem's own
    ///     column bounds, `columns` entries each. Left out, or of another length, every column
    ///     starts without bounds.
    init(
        columns: Int, selection: NodeSelection, deterministic: Bool, gap: Gap, nodeLimit: Int?,
        memoryBudget: Int, objectiveStep: Double, started: UInt64, flip: Double = 1,
        stopAtFirstIncumbent: Bool = false, objectiveToBeat: Double? = nil, lower: [Double]? = nil,
        upper: [Double]? = nil
    ) {
        if let lower, let upper, lower.count == columns, upper.count == columns {
            globalLower = lower
            globalUpper = upper
        } else {
            globalLower = [Double](repeating: -.infinity, count: columns)
            globalUpper = [Double](repeating: .infinity, count: columns)
        }
        self.flip = flip
        self.stopAtFirstIncumbent = stopAtFirstIncumbent
        self.selection = selection
        self.deterministic = deterministic
        self.gap = gap
        self.nodeLimit = nodeLimit
        self.memoryBudget = memoryBudget
        self.objectiveStep = objectiveStep
        self.started = started
        incumbent = Incumbent(objective: objectiveToBeat ?? .infinity, x: nil)
        incumbentBits = ManagedAtomic<UInt64>((objectiveToBeat ?? .infinity).bitPattern)
        stopFlag = StopFlag()
        pseudocosts = [Pseudocost](repeating: Pseudocost(), count: columns)
        lastNodeReport = started
    }

    // MARK: - The §9.3 protocol

    /// The next node to process, or `nil` when the search is over. Suspends while other
    /// workers may still produce nodes.
    func next() async -> Node<State>? {
        if let n = pop() {
            inFlight += 1
            inFlightBounds[n.id] = n.bound
            countHandedOut(n)
            return n
        }
        if inFlight == 0 || closed {
            if !closed { close(.complete) }
            return nil
        }
        return await withCheckedContinuation { waiters.append($0) }
    }

    /// Called exactly once per `next()` that returned a node. Pushes the children and returns
    /// the one the worker should dive into, if plunging applies; that child stays in flight.
    func finish(
        _ node: Node<State>, children: [NodeDraft<State>], iterations: Int, pruned: Double = .infinity,
        closedByPropagation: Bool = false
    ) -> Node<State>? {
        inFlight -= 1
        inFlightBounds[node.id] = nil
        if closedByPropagation { nodesClosedByPropagation += 1 }
        // Row TRE-03.5: the marks and the rows a deterministic tree held for this node reach
        // the pool now.
        if let held = heldMarks.removeValue(forKey: node.id) {
            proofPool.markActive(ids: held, node: node.id, at: handedOut)
        }
        if let held = heldProofs.removeValue(forKey: node.id) {
            for entry in held { takeProof(entry.row, node: node.id, at: handedOut, cutoff: entry.cutoff) }
        }
        return absorb(children: children, iterations: iterations, pruned: pruned)
    }

    /// Records the root (node 0), which is solved before any worker asks for a node, and
    /// queues its children. Returns the child a single worker should start with, in flight.
    func begin(
        root: Node<State>, children: [NodeDraft<State>], iterations: Int, pruned: Double = .infinity
    ) -> Node<State>? {
        absorb(children: children, iterations: iterations, pruned: pruned)
    }

    private func absorb(children: [NodeDraft<State>], iterations: Int, pruned: Double) -> Node<State>? {
        prunedBound = Swift.min(prunedBound, pruned)
        nodesProcessed += 1
        nodesSinceRestart += 1
        lpIterations += iterations

        var created: [Node<State>] = []
        created.reserveCapacity(children.count)
        for draft in children {
            // An origin is searched again once. A later leaf that asks for it has its box in the one
            // that the first asked for, and that one is a part of the tree by now.
            if let origin = draft.secondSearchOf, !searchedAgain.insert(origin).inserted { continue }
            created.append(
                Node(
                    id: nextID, changes: draft.changes, bound: draft.bound, depth: draft.depth,
                    estimate: draft.estimate, parentState: draft.parentState, branch: draft.branch,
                    attempt: draft.attempt, proofOrigin: draft.proofOrigin,
                    leavesProofsAlone: draft.leavesProofsAlone))
            nextID += 1
        }

        var dive: Node<State>? = nil
        if !closed, let first = created.first, shouldDive(into: first) {
            dive = first
            created.removeFirst()
        }
        created.forEach(push)
        if let dive {
            inFlight += 1
            inFlightBounds[dive.id] = dive.bound
            countHandedOut(dive)
        }
        // The parts changed: this is where the proven bound is raised (STB-03.6).
        checkBound()
        // What ends a search by itself comes first: a search that ends with the node that
        // reaches the limit reports its end, not the limit.
        if !closed { checkGap() }
        if let limit = nodeLimit, nodesProcessed >= limit, !closed {
            close(nothingLeftToProcess() ? .complete : .nodeLimit)
        }
        if !closed { checkMemory() }
        if closed, let abandoned = dive {
            // The tree closed while deciding: the dive never starts.
            inFlight -= 1
            inFlightBounds[abandoned.id] = nil
            push(abandoned)
            dive = nil
        }
        wake()
        return dive
    }

    /// Keeps a leaf that a worker closes without having settled it (`TreeSearch.leftUnresolved`:
    /// the final check refuses its point too) for the answer. `bound` is its bound, below the
    /// cutoff the worker read; it joins the other bounds of the tree when the worker hands the
    /// node back, as its `pruned`.
    func leaveUnresolved(bound: Double, path: String) {
        unresolvedBounds.append(bound)
        if bound < leastUnresolved.bound { leastUnresolved = (bound, path) }
    }

    /// Keeps a node that a worker gives up because its LP claims to be unbounded, which the root's
    /// optimum contradicts: its points were not searched. Its bound joins the others when the
    /// worker hands the node back, as its `pruned`; a search that ends without a point has not
    /// shown that there is none (`summary`).
    func dropNode(path: String) {
        addWarning("a node LP was unbounded although the root LP was not; the node was dropped")
        if droppedNodes.count == 0 { droppedNodes.path = path }
        droppedNodes.count += 1
    }

    /// Returns an interrupted node to the pool. Pairs with `next()` like `finish` does.
    func abandon(_ node: Node<State>, iterations: Int = 0) {
        inFlight -= 1
        inFlightBounds[node.id] = nil
        heldProofs[node.id] = nil
        heldMarks[node.id] = nil
        lpIterations += iterations
        push(node)
        wake()
    }

    /// Stops the search because of what happened on `node` — a stop signal, a failure — and
    /// returns the node to the pool, in one step.
    ///
    /// Closing first matters: `abandon` alone wakes a waiting worker with the node it was
    /// just given, and that worker would repeat the work that failed before a separate
    /// `close` could stop it. A closed tree hands out nothing.
    func abandon(_ node: Node<State>, closing reason: CloseReason, iterations: Int = 0) {
        close(reason)
        abandon(node, iterations: iterations)
    }

    /// Stops the search: cancellation, limits, the gap. The first reason wins; every waiter is
    /// resumed and every worker's gate sees the stop flag.
    func close(_ reason: CloseReason) {
        if !closed {
            closed = true
            closeReason = reason
            stopFlag.set()
        }
        wake()
    }

    private func wake() {
        while let w = waiters.popLast() {
            if let n = pop() {
                inFlight += 1
                inFlightBounds[n.id] = n.bound
                countHandedOut(n)
                w.resume(returning: n)
            } else if inFlight == 0 || closed {
                if !closed { close(.complete) }
                w.resume(returning: nil)
            } else {
                waiters.append(w)
                return
            }
        }
    }

    // MARK: - Pool

    /// The value a node's bound must stay below to be worth solving.
    private var cutoff: Double {
        guard incumbent.objective < .infinity else { return .infinity }
        if objectiveStep > 0 {
            // Any better solution improves by at least one step of the integral objective.
            return incumbent.objective - objectiveStep + 1e-9 * Swift.max(1, Swift.abs(incumbent.objective))
        }
        return incumbent.objective - gap.slack(for: incumbent.objective)
    }

    private func key(for node: Node<State>) -> (Double, Int) {
        switch effectiveSelection {
        case .depthFirst:
            // Deepest first, newest first.
            return (-Double(node.depth), -node.id)
        case .bestBound, .bestBoundWithPlunging:
            // Best bound first; among equals the deeper node, then the older one.
            return (node.bound, -node.depth * 1_000_000 + node.id % 1_000_000)
        }
    }

    /// Deterministic mode searches depth-first (with best-bound restarts); otherwise the
    /// configured rule applies.
    private var effectiveSelection: NodeSelection {
        deterministic ? .depthFirst : selection
    }

    private func push(_ node: Node<State>) {
        if node.bound >= cutoff {
            prunedBound = Swift.min(prunedBound, node.bound)
            return
        }
        let (primary, secondary) = key(for: node)
        open.insert(OpenNode(primary: primary, secondary: secondary, node: node))
        openBytes += node.approximateBytes
    }

    private func pop() -> Node<State>? {
        guard !closed else { return nil }
        // Deterministic mode: every 1,000 nodes restart from the best-bound node.
        if deterministic, nodesSinceRestart >= 1_000, open.count > 1 {
            nodesSinceRestart = 0
            if let best = removeBestBound() { return best }
        }
        while let entry = open.popMin() {
            openBytes -= entry.node.approximateBytes
            if entry.node.bound >= cutoff {
                // Pruned by an incumbent found after the node was queued.
                prunedBound = Swift.min(prunedBound, entry.node.bound)
                continue
            }
            return entry.node
        }
        return nil
    }

    /// Removes and returns the open node with the smallest bound, whatever the heap order is.
    private func removeBestBound() -> Node<State>? {
        var entries = Array(open.unordered)
        guard let index = entries.indices.min(by: { entries[$0].node.bound < entries[$1].node.bound }) else {
            return nil
        }
        let best = entries.remove(at: index)
        open = Heap(entries)
        openBytes -= best.node.approximateBytes
        if best.node.bound >= cutoff {
            prunedBound = Swift.min(prunedBound, best.node.bound)
            return nil
        }
        return best.node
    }

    private func shouldDive(into child: Node<State>) -> Bool {
        guard child.bound < cutoff else { return false }
        switch effectiveSelection {
        case .depthFirst:
            return true
        case .bestBound:
            return false
        case .bestBoundWithPlunging(let maxDepth):
            // Dive while depth < maxDepth and the child bound is within 10% of the global best bound.
            guard child.depth < maxDepth else { return false }
            let best = Swift.min(open.min?.node.bound ?? .infinity, inFlightBounds.values.min() ?? .infinity, child.bound)
            // A child at the best bound is within it, also at −∞, where the margin's sum is
            // not a number (closing review of group STB-03, finding 8).
            return child.bound <= best || child.bound <= best + 0.1 * Swift.max(Swift.abs(best), 1e-9)
        }
    }

    // MARK: - Bounds, gap, memory

    /// The proven lower bound: what the parts of the search prove (`partsBound`), never above
    /// the incumbent. Once the parts have contradicted the incumbent (`checkBound`), −∞:
    /// nothing is proven.
    var provenBound: Double {
        boundRefused ? -.infinity : Swift.min(partsBound, incumbent.objective)
    }

    /// The smallest bound of every part of the search: the nodes still open or in flight and
    /// what left the search unexplored. `+∞` when there is no such part.
    private var partsMinimum: Double {
        var bound = prunedBound
        if let top = bestOpenBound() { bound = Swift.min(bound, top) }
        if let flying = inFlightBounds.values.min() { bound = Swift.min(bound, flying) }
        return bound
    }

    /// What the parts prove of the whole problem: their smallest bound. Under an objective
    /// step, when every part is at or above the cutoff, `+∞`: a point of theirs lies at or
    /// above the cutoff, so on the lattice of the objective's values at or above the
    /// incumbent's objective, and the incumbent is the bound. The tree's own prunes and the
    /// workers' closes (`TreeSearch.handedOver`) then agree, and a finite bound handed over
    /// below the cutoff stays (closing review of group STB-03, finding 1;
    /// `verification/lean/AcceptedBound.lean`, `reported_is_a_lower_bound`).
    private var partsBound: Double {
        let minimum = partsMinimum
        if objectiveStep > 0, minimum >= cutoff { return .infinity }
        return minimum
    }

    /// A bound on the whole problem, as far as it agrees with the incumbent (§4.4, STB-03.6):
    /// a bound above the incumbent's objective by more than the gap's slack says that the
    /// incumbent does not exist. It is a contradiction — the bound or the incumbent's
    /// objective is wrong, or the incumbent's point was admitted within a tolerance and lies
    /// outside the problem the bound is of (a valid bound is then refused: the review's T1) —
    /// and it is not used: `nil`, and one warning for the search, which
    /// names both numbers in the model's sense (the first refused pair; closing review of
    /// group STB-03, finding 10). Without an incumbent (`+∞`) every bound is returned.
    func acceptedBound(_ bound: Double, incumbent: Double) -> Double? {
        guard bound > incumbent + gap.slack(for: incumbent) else { return bound }
        if !boundRefusalWarned {
            boundRefusalWarned = true
            warnings.append(
                "a proven bound of \(flip * bound) is \(flip < 0 ? "below" : "above") the incumbent's objective of "
                    + "\(flip * incumbent) by more than the gap; the bound was not used")
        }
        return nil
    }

    /// Called where the proven bound is raised (a node is finished: `absorb`) and where the
    /// incumbent comes down to it (`offerIncumbent`, `incumbentArrived`), before the gap is
    /// tested. Before the root is recorded there are no parts.
    ///
    /// Slack cutoff: every part carries a bound of its own points, and the incumbent lies in
    /// one of them, so the smallest of them is at most its objective, up to the tolerances
    /// a point is admitted within. Objective step: where a node is finished, nothing is
    /// checked. What a worker closes at the step cutoff hands over nothing (`handedOver`),
    /// so the parts left can say nothing about the incumbent's own part, and the end of a
    /// healthy search would look like a contradiction (`AcceptedBound.absorb_check_unsound_under_step`).
    /// Where an incumbent arrives the check is sound: it comes from a node in flight, and a
    /// part closed at an earlier step cutoff holds no point below the earlier incumbent
    /// (`check_at_an_arriving_incumbent_is_sound`).
    ///
    /// A refused bound leaves nothing proven, for the rest of the search. The check reads the
    /// smallest part only: a part whose bound is false is not seen while a smaller one exists,
    /// so neither a bound accepted before the refusal nor one accepted after it is known to be
    /// a bound (closing review of group STB-03, finding 2; `verification/lean/AcceptedBound.lean`,
    /// `held_bound_is_no_bound`, `accepted_after_refusal_is_no_bound`).
    private func checkBound(incumbentArrived: Bool = false) {
        guard !boundRefused, nodesProcessed > 0, objectiveStep == 0 || incumbentArrived else { return }
        if acceptedBound(partsMinimum, incumbent: incumbent.objective) == nil { boundRefused = true }
    }

    private func bestOpenBound() -> Double? {
        switch effectiveSelection {
        case .bestBound, .bestBoundWithPlunging:
            return open.min?.node.bound
        case .depthFirst:
            return open.unordered.lazy.map(\.node.bound).min()
        }
    }

    var nodesOpen: Int { open.count + inFlight }

    /// The relative gap between the incumbent and the proven bound; `nil` without an incumbent.
    var relativeGap: Double? {
        guard incumbent.objective < .infinity else { return nil }
        let bound = provenBound
        guard bound > -.infinity else { return .infinity }
        return Swift.max(0, incumbent.objective - bound) / Swift.max(1, Swift.abs(incumbent.objective))
    }

    /// Whether the search has ended: no node is in flight and no open node is below the
    /// cutoff. Open nodes at or above it were overtaken by a later incumbent; when the answer
    /// is yes they are discarded exactly as `pop()` discards them, so that the tree is in the
    /// state in which `next()` would have completed it. When it is no, nothing changes.
    private func nothingLeftToProcess() -> Bool {
        guard inFlight == 0 else { return false }
        let limit = cutoff
        // "Live" is the negation of the test in `pop()`, so the two cannot disagree.
        if open.unordered.contains(where: { !($0.node.bound >= limit) }) { return false }
        for entry in open.unordered {
            openBytes -= entry.node.approximateBytes
            prunedBound = Swift.min(prunedBound, entry.node.bound)
        }
        open = Heap()
        return true
    }

    private func checkGapAndMemory() {
        checkGap()
        if !closed { checkMemory() }
    }

    private func checkGap() {
        if open.count + inFlight > 0, boundWithinGap {
            close(.gapReached)
        }
    }

    /// Whether the proven bound confirms the incumbent within the gap; false without an
    /// incumbent. It closes a search that still has nodes (`checkGap`), and it is what a tree
    /// run empty is judged by (§4.4): outside the gap the incumbent is the best point found,
    /// not a proven optimum.
    var boundWithinGap: Bool { isWithinGap(provenBound) }

    private func isWithinGap(_ bound: Double) -> Bool {
        guard incumbent.objective < .infinity else { return false }
        // Slack cutoff: "within the gap" is the pruning test itself, so a bound handed over by
        // a prune exactly at the cutoff counts as closed, without a second rounding.
        return objectiveStep > 0
            ? incumbent.objective - bound <= gap.slack(for: incumbent.objective)
            : bound >= cutoff
    }

    private func checkMemory() {
        guard openBytes > memoryBudget else { return }
        // Over budget (rule L7): the lowest-priority open nodes drop their parent state and
        // will warm-start from the root state instead.
        var entries = Array(open.unordered).sorted()
        var index = entries.count - 1
        var bytes = openBytes
        var dropped = false
        while bytes > memoryBudget && index >= 0 {
            let entry = entries[index]
            if entry.node.parentState != nil {
                let node = entry.node
                func strip(_ node: Node<State>, origin: ProofOrigin<State>?) -> Node<State> {
                    Node(
                        id: node.id, changes: node.changes, bound: node.bound, depth: node.depth,
                        estimate: node.estimate, parentState: nil, branch: node.branch, attempt: node.attempt,
                        proofOrigin: origin, leavesProofsAlone: node.leavesProofsAlone)
                }
                let stripped = strip(node, origin: node.proofOrigin.map { ProofOrigin(strip($0.node, origin: nil)) })
                bytes -= node.approximateBytes - stripped.approximateBytes
                entries[index] = OpenNode(primary: entry.primary, secondary: entry.secondary, node: stripped)
                dropped = true
            }
            index -= 1
        }
        if dropped {
            open = Heap(entries)
            openBytes = bytes
        }
        // Still over with nothing left to drop: stop, keeping the incumbent.
        if openBytes > memoryBudget { close(.memoryBudget) }
    }

    // MARK: - Incumbent

    /// Offers a feasible integral solution. Returns the events to report when it improves on
    /// the incumbent, or `nil` when it does not.
    ///
    /// With `stopAtFirstIncumbent` the first point offered is the incumbent of the search and
    /// closes the tree (`.firstIncumbent`); a point offered after it, a better one included,
    /// is not taken: what is still running when the tree closes (the rest of a node's
    /// heuristics, the other workers) cannot make a second incumbent of it.
    ///
    /// The first point of a tree that was given an objective to beat has to beat it (`cutoff`).
    func offerIncumbent(
        objective: Double, x: [Double], node: Int, source: String, reportedObjective: Double, byFinalCheck: Bool = false
    ) -> [SolverEvent]? {
        if stopAtFirstIncumbent, incumbent.x != nil { return nil }
        if incumbent.x == nil, incumbent.objective < .infinity, !(objective < cutoff) { return nil }
        guard incumbent.x == nil || objective < incumbent.objective - 1e-9 * Swift.max(1, Swift.abs(objective)) else {
            return nil
        }
        incumbent = Incumbent(objective: objective, x: x, byFinalCheck: byFinalCheck)
        incumbentBits.store(objective.bitPattern, ordering: .releasing)
        let seconds = secondsSince(started)
        incumbentHistory.append(IncumbentEvent(objective: reportedObjective, node: node, seconds: seconds, source: source))
        let events: [SolverEvent] = [.newIncumbent(objective: reportedObjective, node: node, source: source)]
        // Queued in the turn that accepts the solution; `deliver(to:)` hands it to the listener.
        pendingEvents.append(contentsOf: events)
        // The first reason wins: a tree that a limit closed before this point came keeps it.
        if stopAtFirstIncumbent { close(.firstIncumbent) }
        checkBound(incumbentArrived: true)
        if !closed { checkGapAndMemory() }
        wake()
        return events
    }

    /// The pruning threshold for the workers' own checks.
    var currentCutoff: Double { cutoff }

    // MARK: - Global bounds (specification v0.2 §8.8)

    /// Intersects the global bounds of one column with the given ones (row TRE-01.2): the
    /// lower bound becomes the larger of the two lower bounds, the upper bound the smaller of
    /// the two upper bounds. Returns whether a bound changed; a call that changed one raises
    /// `globalVersion` by 1, whichever sides moved.
    ///
    /// A change is a bound tighter by any amount: there is no threshold and no rounding (the
    /// tree does not know which columns are integer; whoever writes gives an integer column
    /// whole bounds). A looser bound, the bound in place, a NaN (no comparison with it holds)
    /// and a column the problem has not change nothing. Nothing is clamped and nothing is
    /// refused: a bound that passes the column's other bound is set as it is, as
    /// `LinearPropagator` sets one, and the tree does not end the search for it.
    ///
    /// What is written here has to be valid: every point of the search problem that is worth
    /// having lies inside it (`verification/lean/NodePropagation.lean`, N1 and N2: the
    /// intersection of valid boxes is valid).
    @discardableResult
    func tightenGlobal(column: Int, lower: Double, upper: Double) -> Bool {
        guard column >= 0, column < globalLower.count else { return false }
        var changed = false
        // False for a NaN on either side: a NaN is no bound.
        if lower > globalLower[column] {
            globalLower[column] = lower
            changed = true
        }
        if upper < globalUpper[column] {
            globalUpper[column] = upper
            changed = true
        }
        if changed { globalVersion += 1 }
        return changed
    }

    /// The global bounds as they stand, when they are newer than `version` (row TRE-01.2):
    /// `nil` for the current version, and for a number above it. A worker hands in the version
    /// of the snapshot it holds, −1 for none. An older snapshot is a looser box and stays
    /// valid (`NodePropagation.lean`, `N2_looser`).
    func globalBounds(ifNewerThan version: Int) -> GlobalBounds? {
        globalVersion > version
            ? GlobalBounds(lower: globalLower, upper: globalUpper, version: globalVersion, cutoff: globalCutoff)
            : nil
    }

    // MARK: - Dual proofs (§8.9)

    /// Offers `row`, found at node `node`, to the pool (row TRE-02.4): `DualProofPool.add`.
    /// True when the pool took it. The pool does not ask where the row holds: the caller
    /// hands in a row that is valid for the whole search (`DualProofRow.fromRay`, cleaned at
    /// bounds of every feasible point; or, row TRE-03.3, `DualProofRow.fromCutoff`, which is
    /// read at the cutoff of the moment and holds for every point at or below it).
    ///
    /// **In a deterministic tree** (row TRE-03.5) a row offered for a node that is out is held
    /// and enters the pool when that node is finished (`finish`), after the rows offered for
    /// it before; the answer is then true, whatever the pool will say. The rows of a node
    /// that is handed back unfinished (`abandon`) are dropped (`R8_any_subset`). The marks of
    /// such a node wait with its rows (`markProofsActive`). So the pool changes only between
    /// two nodes, in the order the nodes finish, and what a node reads of it does not depend
    /// on when a worker's call arrives. A row for a node that is not out (the root) is taken
    /// at once.
    ///
    /// `cutoff` is the cutoff that closed the node of a row that reads the cutoff; only the
    /// test hook of row TRE-03.6 keeps it (`cutoffProofLog`).
    @discardableResult
    func addProof(_ row: DualProofRow, node: Int, cutoff: Double = .infinity) -> Bool {
        if deterministic, inFlightBounds[node] != nil {
            heldProofs[node, default: []].append((row, cutoff))
            return true
        }
        return takeProof(row, node: node, at: useClock(of: node), cutoff: cutoff)
    }

    @discardableResult
    private func takeProof(_ row: DualProofRow, node: Int, at clock: Int, cutoff: Double) -> Bool {
        let taken = proofPool.add(row, node: node, at: clock)
        if taken { proofsAdded += 1 }
        if taken && row.usesCutoff {
            cutoffProofsAdded += 1
            cutoffProofLog?.append((row, cutoff))
        }
        return taken
    }

    /// Switches the test hook of row TRE-03.6 on: from now on `cutoffProofLog` records.
    func recordCutoffProofs() {
        if cutoffProofLog == nil { cutoffProofLog = [] }
    }

    /// Row TRE-03.5: counts a node the tree hands out, and at every
    /// `dualProofAgeingInterval`th (100th) lets the pool's idle rows go
    /// (`DualProofPool.age(now:)`). The count is the clock of the pool: the uses of its rows are
    /// recorded in it (`useClock`), the nodes of §8.9 are counted in it, and a full pool lets
    /// the row go that is idle longest in it. Nothing to do for an empty pool.
    private func countHandedOut(_: Node<State>) {
        handedOut += 1
        if handedOut % BranchAndBoundConstants.dualProofAgeingInterval == 0 { proofPool.age(now: handedOut) }
    }

    /// The time of a use at node `node`: how many nodes have been handed out by now. A node
    /// that is not out (the root; a test's) has its id for it where that is more.
    private func useClock(of node: Int) -> Int {
        inFlightBounds[node] != nil ? handedOut : Swift.max(handedOut, node)
    }

    /// Marks the rows named by `ids` (`DualProofPool.ids`) as of use at node `node`: they
    /// closed it or tightened a bound at it (row TRE-02.7). `closedBelowCutoff` says that the
    /// node was closed before its LP and that a row that reads the cutoff was among those of
    /// use (row TRE-03.4): counted in `nodesClosedByCutoffProofs`. In a deterministic tree the
    /// marks of a node that is out wait for its `finish`, before its rows, and are dropped if
    /// it is handed back unfinished.
    func markProofsActive(ids: [Int], node: Int, closedBelowCutoff: Bool = false) {
        if deterministic, inFlightBounds[node] != nil {
            heldMarks[node, default: []].append(contentsOf: ids)
        } else {
            proofPool.markActive(ids: ids, node: node, at: useClock(of: node))
        }
        if closedBelowCutoff { nodesClosedByCutoffProofs += 1 }
    }

    /// Counts a ray that failed the check on its node's problem (row TRE-02.6).
    func countRejectedProofRay() {
        proofRaysRejected += 1
    }

    /// The pool as it stands, when it is newer than `version`: `nil` for the current version
    /// and for a number above it. A worker hands in the version of the copy it holds, and
    /// starts from an empty pool at version 0. An older copy holds rows the pool held once:
    /// each is valid for the whole search, in the pool or out of it
    /// (`verification/lean/DualProofs.lean`, `R8_any_subset`).
    func proofs(ifNewerThan version: Int) -> DualProofPool? {
        proofPool.version > version ? proofPool : nil
    }

    /// Writes bounds that are valid only below `cutoff` into the global bounds (row
    /// TRE-01.4: the fixings of the reduced-cost rule at the root under the cutoff of an
    /// improving incumbent), each through `tightenGlobal(column:lower:upper:)`. Returns how
    /// many of them changed a bound.
    ///
    /// When one did, the global bounds hold from now on only for points with an objective
    /// below `cutoff` (`globalCutoff` keeps the smallest such cutoff), and everything they shut
    /// out leaves the search unexplored. That part is handed over here, once, as a node cut
    /// off by its LP bound is handed over: `prunedBound` falls to `cutoff` at most, so the
    /// proven bound of the search never claims more for it. A node that a propagation over
    /// the global bounds closes, and a node LP that runs inside them, prove "no point better
    /// than the cutoff here" and not `+∞` (`verification/lean/NodePropagation.lean`,
    /// `N6c_final_claim`, `N6c_claim_smaller_cutoff`, `N6c_infinity_overclaims`,
    /// `N6_node_bound_with_G`). The number is the cutoff as given, also under an objective
    /// step: `partsBound` reads it there as it reads every part at or above the cutoff.
    @discardableResult
    func tightenGlobal(_ fixings: [BoundChange], below cutoff: Double) -> Int {
        var changed = 0
        for fixing in fixings
        where tightenGlobal(column: Int(fixing.column), lower: fixing.lower, upper: fixing.upper) {
            changed += 1
        }
        if changed > 0 {
            globalCutoff = Swift.min(globalCutoff, cutoff)
            prunedBound = Swift.min(prunedBound, cutoff)
        }
        return changed
    }

    // MARK: - Pseudocosts

    func recordPseudocost(column: Int, up: Bool, gainPerUnit: Double) {
        guard column >= 0, column < pseudocosts.count, gainPerUnit.isFinite, gainPerUnit >= 0 else { return }
        if up {
            pseudocosts[column].upSum += gainPerUnit
            pseudocosts[column].upCount += 1
        } else {
            pseudocosts[column].downSum += gainPerUnit
            pseudocosts[column].downCount += 1
        }
    }

    /// The pseudocosts of the given columns, plus the averages over every column with
    /// observations (the stand-in for a column that has none).
    func pseudocosts(for columns: [Int32]) -> (entries: [Pseudocost], averageDown: Double, averageUp: Double) {
        var downTotal = 0.0
        var downCount = 0
        var upTotal = 0.0
        var upCount = 0
        for entry in pseudocosts {
            if let down = entry.down {
                downTotal += down
                downCount += 1
            }
            if let up = entry.up {
                upTotal += up
                upCount += 1
            }
        }
        return (
            columns.map { pseudocosts[Int($0)] }, downCount > 0 ? downTotal / Double(downCount) : 1,
            upCount > 0 ? upTotal / Double(upCount) : 1
        )
    }

    // MARK: - Reporting

    func addWarning(_ text: String) {
        warnings.append(text)
    }

    /// The event for `bound`, a proven bound in the minimization form, when it is finite and
    /// above the last one reported by more than 1e-9 of it, with a floor of 1; `nil` otherwise.
    /// It is then the last one reported. The search calls it for the rounds of the cut loop,
    /// before the tree has a node (specification v0.2 §6.8), and `progressEvents` for the
    /// tree's own bound, which therefore does not repeat the bound of the last round.
    func boundEvent(_ bound: Double, flip: Double) -> SolverEvent? {
        guard bound > lastBound + 1e-9 * Swift.max(1, Swift.abs(bound)), bound.isFinite else { return nil }
        lastBound = bound
        return .boundImproved(bound: flip * bound, gap: relativeGap ?? .infinity)
    }

    /// Events due after a node: an improved bound, and node counts at most every 100 ms
    /// (every 100 nodes in deterministic mode, so the event sequence does not depend on timing).
    ///
    /// `flip` is −1 for a maximization model, whose reported bound is the negated internal one.
    func progressEvents(flip: Double) -> [SolverEvent] {
        var events: [SolverEvent] = []
        if let event = boundEvent(provenBound, flip: flip) { events.append(event) }
        if deterministic {
            if nodesProcessed % 100 == 0 { events.append(.nodes(processed: nodesProcessed, open: nodesOpen)) }
        } else {
            let now = Deadline.now
            if now &- lastNodeReport >= 100_000_000 {
                lastNodeReport = now
                events.append(.nodes(processed: nodesProcessed, open: nodesOpen))
            }
        }
        return events
    }

    /// Queues the events due after a node (`progressEvents`) and delivers what is queued.
    func report(flip: Double, to sink: EventSink) async {
        pendingEvents.append(contentsOf: progressEvents(flip: flip))
        await deliver(to: sink)
    }

    /// Hands the queued events to the listener, oldest first. One task drains at a time: a
    /// call that finds another one draining returns at once, and that one also delivers what
    /// is queued meanwhile (the actor is re-entered while `emit` is awaited). The listener
    /// therefore sees the events in the order the tree produced them. Every queued event is
    /// followed by a call of this method from the task that queued it, and the loop ends only
    /// on an empty queue, so nothing is left when the workers have ended.
    func deliver(to sink: EventSink) async {
        guard !draining else { return }
        draining = true
        while !pendingEvents.isEmpty {
            let event = pendingEvents.removeFirst()
            await sink.emit(event)
        }
        draining = false
    }

    /// The risk defenses that fired in the search (specification v0.2 §13.0).
    private(set) var defenseLog = DefenseLog()

    /// Records one firing of a defense; repeats are merged.
    func recordDefense(_ kind: DefenseEvent.Kind, _ detail: String) {
        defenseLog.record(kind, detail)
    }

    /// Everything the final analysis needs, read in one hop.
    ///
    /// The leaves left unresolved (`leaveUnresolved`) speak here. The incumbent answers for one
    /// whose bound is at the cutoff or within the gap: it holds no point better by more than
    /// that, whenever the incumbent came. The others get one warning together, with their number
    /// and the least of their bounds in the model's sense; none of them is a proof, so with an
    /// incumbent the proven bound stays outside the gap, and a tree run empty without a point
    /// has not shown that there is none: its reason is then a failure and not `.complete`.
    func summary() -> TreeSummary {
        var reason = closeReason ?? .complete
        var warnings = self.warnings
        let unanswered = unresolvedBounds.filter { !($0 >= cutoff || isWithinGap($0)) }.count
        if unanswered > 0 {
            // The least of all the bounds is one of these: it is the last the incumbent answers for.
            let (least, path) = leastUnresolved
            warnings.append(Self.unresolvedWarning(count: unanswered, bound: flip * least, path: path))
            if reason == .complete, incumbent.x == nil {
                reason = .numericalFailure(SearchFailure.unresolvedPoint(path: path).message)
            }
        }
        if droppedNodes.count > 0, reason == .complete, incumbent.x == nil {
            reason = .numericalFailure(SearchFailure.droppedNodes(count: droppedNodes.count, path: droppedNodes.path).message)
        }
        return TreeSummary(
            closeReason: reason, incumbent: incumbent, provenBound: provenBound,
            relativeGap: relativeGap, nodesProcessed: nodesProcessed, nodesOpen: nodesOpen,
            lpIterations: lpIterations, incumbentHistory: incumbentHistory, warnings: warnings,
            waiters: waiters.count, boundWithinGap: boundWithinGap,
            nodesClosedByPropagation: nodesClosedByPropagation, proofsAdded: proofsAdded,
            proofRaysRejected: proofRaysRejected, cutoffProofsAdded: cutoffProofsAdded,
            nodesClosedByCutoffProofs: nodesClosedByCutoffProofs)
    }

    /// The warning for `count` unresolved leaves that no incumbent answers for; `bound` is the
    /// least of their bounds, in the model's sense, and `path` that leaf's.
    static func unresolvedWarning(count: Int, bound: Double, path: String) -> String {
        let one = count == 1
        let leaves = one ? "1 leaf of the search is unresolved" : "\(count) leaves of the search are unresolved"
        let least = bound.isFinite
            ? "\(one ? "its bound" : "the weakest of their bounds") is \(bound), and the search proves no better one"
            : "\(one ? "it" : "one of them") has no bound, and neither has the search"
        return "\(leaves): rounded to its integers the LP point violates the problem as given, no integer column "
            + "is left to branch on, and solving the leaf once more as a problem of its own gave no point either; "
            + "\(least); path: \(path)"
    }
}

/// A snapshot of the tree's global bounds (`SearchTree.globalBounds(ifNewerThan:)`): both
/// arrays as they stood at `version`, one entry for each column of the search problem. A value:
/// what the tree tightens afterwards is not in it. The arrays share the tree's storage until
/// the tree writes again, so a snapshot costs two references, and the first tightening after
/// one costs the tree a copy of the array it writes (n doubles for each side written).
struct GlobalBounds: Sendable, Equatable {
    let lower: [Double]
    let upper: [Double]
    /// `SearchTree.globalVersion` when the snapshot was taken.
    let version: Int
    /// `SearchTree.globalCutoff` when the snapshot was taken: the bounds hold for every point
    /// of the problem with an objective below it; `+∞` when they hold for every point.
    let cutoff: Double

    init(lower: [Double], upper: [Double], version: Int, cutoff: Double = .infinity) {
        self.lower = lower
        self.upper = upper
        self.version = version
        self.cutoff = cutoff
    }
}

/// A snapshot of the tree at the end of a search.
struct TreeSummary: Sendable {
    let closeReason: CloseReason
    let incumbent: Incumbent
    let provenBound: Double
    let relativeGap: Double?
    let nodesProcessed: Int
    let nodesOpen: Int
    let lpIterations: Int
    let incumbentHistory: [IncumbentEvent]
    let warnings: [String]
    /// Continuations still parked; always 0 after the search (rule L4).
    let waiters: Int
    /// Whether `provenBound` confirms the incumbent within the gap (`SearchTree.boundWithinGap`).
    let boundWithinGap: Bool
    /// `SearchTree.nodesClosedByPropagation`; 0 where a summary is made without a tree.
    var nodesClosedByPropagation = 0
    /// `SearchTree.proofsAdded`: the dual-proof rows the pool took (row TRE-02.6); 0 where a
    /// summary is made without a tree.
    var proofsAdded = 0
    /// `SearchTree.proofRaysRejected`: the rays that failed the check on their node's problem.
    var proofRaysRejected = 0
    /// `SearchTree.cutoffProofsAdded`: those of `proofsAdded` that read the cutoff (row TRE-03.3).
    var cutoffProofsAdded = 0
    /// `SearchTree.nodesClosedByCutoffProofs`: the nodes closed before their LP with a row that
    /// reads the cutoff (row TRE-03.4).
    var nodesClosedByCutoffProofs = 0
}
