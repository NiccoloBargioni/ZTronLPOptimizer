import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// What the closing review of group STB-03 checked and found sound, its answers 1b and 1d, and
// the rows of its table 1a marked "yes": each confirmed by a test named by what it shows, green
// before the repairs of the fix pass and after them
// (`verification/implementation/handoff/review-stb03-group/report.md`).

private let inf = Double.infinity

// MARK: - Checked and found sound

@Suite struct GroupReviewSoundTests {
    /// Sense and sign: the tree is in the minimization form; `progressEvents` negates its bound
    /// once for a maximizing model.
    @Test func aMaximizingModelsBoundIsNegatedOnceInItsEvents() async {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(-5), TreeDriver.draft(-4)], iterations: 0)
        var reported: [Double] = []
        for case .boundImproved(let value, _) in await tree.progressEvents(flip: -1) { reported.append(value) }
        #expect(reported == [5])
    }

    /// Sense and sign: the constant c0 is in the incumbent's objective (`internalObjective`)
    /// and in the checked bound (`dualBound`), so the two share it.
    @Test func theConstantIsInTheIncumbentsObjectiveAndInTheCheckedBound() {
        let lp = BoundThroughTheLayersTests.model(c0: 1000, sense: .minimize)
        #expect(lp.internalObjective(at: [2, 0]) == 1002)
        #expect(lp.dualBound(y: [0])?.bound == 1000)
        let maximizing = BoundThroughTheLayersTests.model(c0: 1000, sense: .maximize)
        #expect(maximizing.internalObjective(at: [2, 0]) == -998)
        #expect(maximizing.reportedObjective(maximizing.internalObjective(at: [2, 0])) == 998)
        #expect(maximizing.dualBound(y: [0])?.bound == -1000)
    }

    /// `nil` and −∞: a node stopped at the cutoff without a checked bound hands over the bound
    /// it came with.
    @Test func aCutoffAnswerWithoutACheckedBoundHandsOverTheBoundTheNodeCameWith() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(NodeLPResult(outcome: .cutoff, state: 0, iterations: 1)))
        let expansion = try await ScriptedSearch.process(search, bound: 1.0)
        #expect(expansion.pruned == 1.0)
    }

    /// `nil` and −∞: a probe without a bound leaves its child at its node's bound.
    @Test func aProbeWithoutABoundLeavesTheChildAtItsNodesBound() async throws {
        let engine = ProbingNodeEngine(
            root: ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5),
            node: { _, _ in ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5) },
            probeBound: { _ in nil })
        let search = await ScriptedTree.search(engine, branching: .strong(candidates: 1))
        let expansion = try await ScriptedTree.process(search, bound: 1.0)
        #expect(expansion.children.map(\.bound) == [1.5, 1.5])
    }

    /// `nil` and −∞: a checked bound whose sum is not finite is no bound (never +∞, which the
    /// tree would read as "infeasible").
    @Test func aCheckedBoundThatOverflowsIsNoBound() {
        // min 0·x, x ≥ 1e308, x ≤ 5: the multiplier 10 makes y·rl overflow.
        let lp = denseMIP(c: [0], rows: [[1]], rl: [1e308], ru: [inf], xu: [5], integer: [])
        #expect(lp.dualBound(y: [10]) == nil)
    }

    /// `nil` and −∞: a bound of −∞ gives a gap of infinity and no bound event.
    @Test func aBoundOfMinusInfinityGivesAnInfiniteGapAndNoEvent() async {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(-inf)], iterations: 0)
        await TreeDriver.offer(1, to: tree)
        #expect(await tree.relativeGap == .infinity)
        let events = await tree.progressEvents(flip: 1)
        #expect(!events.contains { if case .boundImproved = $0 { return true } else { return false } })
    }

    /// The node's problem: the simplex's checked bound of a node is of the node's box (x0 ≥ 2:
    /// 2), not the root's (1.95).
    @Test func aNodesCheckedBoundIsOfTheNodesBox() async throws {
        let lp = BoundThroughTheLayersTests.model(c0: 0, sense: .minimize)
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let node = try await engine.solveNode(
            &worker, changes: [BoundChange(column: 0, lower: 2, upper: 5)], parent: root.state, cutoff: nil,
            iterationLimit: 100, gate: &gate)
        let checked = try #require(node.dualBound)
        #expect(abs(checked - 2) <= 1e-9, "checked \(checked)")
    }

    /// The node's problem: the interior point as a node engine solves its root again by the
    /// dual simplex and gives a checked bound.
    @Test func theInteriorPointsRootCarriesACheckedBound() async throws {
        let lp = BoundThroughTheLayersTests.model(c0: 0, sense: .minimize)
        let engine = InteriorPoint()
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let checked = try #require(root.dualBound)
        #expect(abs(checked - 1.95) <= 1e-7, "checked \(checked)")
    }

    /// `.cutoff` and the leaf: a checked bound that reaches the cutoff hands over the cutoff
    /// (slack) or nothing (step).
    @Test func aCheckedBoundAtTheCutoffHandsOverWhatTheCutoffCloses() async throws {
        let answer = NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 2.2)
        let slack = await ScriptedSearch.makeSearch(ScriptedSearch.answering(answer))
        #expect(try await ScriptedSearch.process(slack, bound: 1.0).pruned == slack.currentCutoff())
        let step = await ScriptedSearch.makeSearch(ScriptedSearch.answering(answer), objectiveStep: 1)
        #expect(try await ScriptedSearch.process(step, bound: 1.0).pruned == .infinity)
    }

    /// The face: a stop while a crossover face is in place leaves the face before the run
    /// concludes, and the bound it reports is of the problem, not of the face. min x0 + x1,
    /// x0 + x1 ≥ 1, x in [0, 5]; the face holds x0 at 5, where the face's minimum is 5 and
    /// the problem's 1. The stop flag is raised before the run: the first tick, on the face,
    /// stops it. (A stop inside `pushDuals`, after the face came off, is not reachable
    /// deterministically from here: no tick count separates the two passes.)
    @Test func aStopOnACrossoverFaceReportsABoundOfTheProblem() async throws {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [5, 5], integer: [])
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none, checkEvery: 1)
        let flag = StopFlag()
        flag.set()
        gate.stopFlag = flag
        let outcome = try await engine.run(
            method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate,
            face: [BoundChange(column: 0, lower: 5, upper: 5)])
        guard case .stopped = outcome.status else {
            Issue.record("the run was not stopped: \(outcome.status)")
            return
        }
        #expect((outcome.dualBound ?? -inf) <= 1 + 1e-9, "bound \(outcome.dualBound ?? .nan)")
    }

    /// `acceptedBound`: a bound that is not a number is returned as it was, without a warning;
    /// of two refused pairs, the warning names the first.
    @Test func aBoundThatIsNotANumberPassesAndTheWarningNamesTheFirstRefusal() async {
        let tree = TreeDriver.tree()
        #expect(await tree.acceptedBound(.nan, incumbent: 10)?.isNaN == true)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.acceptedBound(10.5, incumbent: 10) == nil)
        #expect(await tree.acceptedBound(11.5, incumbent: 10) == nil)
        let warnings = await tree.warnings
        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("10.5") == true && warnings.first?.contains("11.5") == false)
    }

    /// A tree closed before `begin`: the root's bound is its only part.
    @Test func aTreeClosedBeforeTheRootIsRecordedKeepsTheRootsBound() async {
        let tree = TreeDriver.tree()
        await tree.close(.cancelled)
        _ = await tree.begin(root: TreeDriver.root, children: [], iterations: 0, pruned: 3)
        #expect(await tree.provenBound == 3)
        #expect(await tree.nodesOpen == 0)
    }

    /// A dive that never starts: the tree closes while deciding it, and the child goes back to
    /// the pool, still a part.
    @Test func aDiveThatNeverStartsLeavesItsChildAPart() async throws {
        let tree = TreeDriver.tree(selection: .depthFirst, nodeLimit: 2)
        // Depth-first, `begin` dives into the first child, 3; 4 stays open.
        let node = try #require(
            await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(3), TreeDriver.draft(4)], iterations: 0))
        #expect(node.bound == 3)
        let dive = await tree.finish(node, children: [TreeDriver.draft(3.5)], iterations: 0)
        #expect(dive == nil)
        #expect(await tree.closeReason == .nodeLimit)
        #expect(await tree.nodesOpen == 2)
        #expect(await tree.provenBound == 3.5)
    }

    /// Several workers: two nodes in flight both count until each is finished.
    @Test func twoNodesInFlightBothCount() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(3), TreeDriver.draft(4)], iterations: 0)
        let first = try #require(await tree.next())
        let second = try #require(await tree.next())
        #expect(await tree.provenBound == 3)
        _ = await tree.finish(first, children: [], iterations: 0)
        #expect(await tree.provenBound == 4)
        _ = await tree.finish(second, children: [], iterations: 0, pruned: 7)
        #expect(await tree.provenBound == 7)
    }
}

// MARK: - Answers 1b and 1d

@Suite struct AcceptedBoundAnswerTests {
    /// Answer 1b: the bound moves only where the parts or the incumbent change. Taking,
    /// abandoning and taking again move a bound between open and in flight and leave the
    /// proven bound as it was; a refusal's −∞ stays through them too.
    @Test func theProvenBoundMovesOnlyWhereThePartsOrTheIncumbentChange() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(
            root: TreeDriver.root, children: [TreeDriver.draft(5), TreeDriver.draft(6), TreeDriver.draft(7)],
            iterations: 0)
        await TreeDriver.offer(10, to: tree)
        #expect(await tree.provenBound == 5)
        let a = try #require(await tree.next())
        #expect(await tree.provenBound == 5)
        await tree.abandon(a)
        #expect(await tree.provenBound == 5)
        let b = try #require(await tree.next())
        let c = try #require(await tree.next())
        #expect(await tree.provenBound == 5)
        await TreeDriver.offer(4, to: tree)
        #expect(await tree.provenBound == -inf)
        await tree.abandon(b)
        await tree.abandon(c)
        #expect(await tree.provenBound == -inf)
        #expect(await tree.warnings.count == 1)
    }

    /// Answer 1d: when nothing is refused, the proven bound is the smallest bound of the parts
    /// (open, in flight, handed over), never above the incumbent. Random healthy searches on
    /// the tree, checked after every step against a reference kept by the test.
    @Test(arguments: [NodeSelection.bestBound, .depthFirst])
    func withNothingRefusedTheBoundIsTheSmallestPart(_ selection: NodeSelection) async throws {
        var checks = 0
        for seed in 0..<60 {
            var rng = SeededGenerator(seed: UInt64(9_000 + seed))
            let tree = TreeDriver.tree(selection: selection)
            var open: [Double] = (0..<3).map { _ in rng.uniform(in: 0...1) }
            var flying: [Node<Int>] = []
            var pruned = inf
            func take(_ node: Node<Int>) {
                if let i = open.firstIndex(of: node.bound) { open.remove(at: i) }
                flying.append(node)
            }
            // Depth-first, the tree dives into the first child at once.
            if let dive = await tree.begin(root: TreeDriver.root, children: open.map { TreeDriver.draft($0) }, iterations: 0) {
                take(dive)
            }
            for _ in 0..<200 {
                guard await tree.closeReason == nil else { break }
                let z = await tree.incumbent.objective
                let cut = await tree.currentCutoff
                let roll = rng.uniform()
                if roll < 0.05 {
                    let smallest = Swift.min(pruned, open.min() ?? inf, flying.map(\.bound).min() ?? inf)
                    if smallest.isFinite {
                        await TreeDriver.offer(smallest + rng.uniform(in: 0...3), to: tree)
                    }
                } else if roll < 0.15, let index = flying.indices.randomElement(using: &rng) {
                    let node = flying.remove(at: index)
                    open.append(node.bound)
                    await tree.abandon(node)
                } else if roll < 0.6, let index = flying.indices.randomElement(using: &rng) {
                    let node = flying.remove(at: index)
                    let cap = Swift.max(node.bound, z)
                    let count = rng.integer(in: 0...2)
                    let children = (0..<count).map { _ in Swift.min(node.bound + rng.uniform(in: 0...1), cap) }
                    let handed = count == 0 ? Swift.min(node.bound + rng.uniform(in: 0...1), cap) : inf
                    open.append(contentsOf: children)
                    pruned = Swift.min(pruned, handed)
                    if let dive = await tree.finish(
                        node, children: children.map { TreeDriver.draft($0) }, iterations: 0, pruned: handed) {
                        take(dive)
                    }
                } else if open.contains(where: { $0 < cut }) {
                    if let node = await tree.next() { take(node) }
                } else if flying.isEmpty {
                    _ = await tree.next()
                    break
                }
                let smallest = Swift.min(pruned, open.min() ?? inf, flying.map(\.bound).min() ?? inf)
                let incumbent = await tree.incumbent.objective
                #expect(await tree.warnings.isEmpty, "seed \(seed)")
                #expect(await tree.provenBound == Swift.min(smallest, incumbent), "seed \(seed)")
                checks += 1
            }
        }
        #expect(checks >= 1_000, "\(checks) checks")
    }
}

// MARK: - Table 1a: the paths marked "yes"

/// Each path by which a part enters the tree's accounting, where the review found the part
/// that holds the incumbent's point represented.
@Suite struct PartsAccountingTests {
    /// A node whose bound reaches the cutoff hands over its bound.
    @Test func aNodeAtTheCutoffHandsOverItsBound() async throws {
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(NodeLPResult(outcome: .infeasible, state: 0, iterations: 1)))
        #expect(try await ScriptedSearch.process(search, bound: 2.0).pruned == 2.0)
    }

    /// Reduced-cost fixing hands over the cutoff for what it fixed away. The parent's LP is 1.5
    /// with x0 at 0 and reduced cost 1: x0 ≥ 1 costs at least 2.5, above the cutoff 1.9.
    @Test func reducedCostFixingHandsOverTheCutoffForWhatItFixedAway() async throws {
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(NodeLPResult(outcome: .infeasible, state: 0, iterations: 1)))
        let parent = NodeState(
            state: 0, objective: 1.5, reducedCosts: [1, 0], values: [0, 1.5], checkedBound: 1.5)
        let expansion = try await ScriptedSearch.process(search, bound: 1.5, parent: parent)
        #expect(expansion.pruned == search.currentCutoff())
    }

    /// An iteration limit puts the node back as a retry at its own bound; the third attempt
    /// ends the search by a failure.
    @Test func aNodeAtItsIterationLimitIsRetriedAtItsBound() async throws {
        let limit = NodeLPResult<Int>(outcome: .limit, state: 0, iterations: 1)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(limit))
        let retry = try await ScriptedSearch.process(search, bound: 1.0).children
        #expect(retry.count == 1 && retry.first?.bound == 1.0 && retry.first?.attempt == 1)
        await #expect(throws: SearchFailure.self) {
            _ = try await ScriptedTree.process(search, bound: 1.0, attempt: 2)
        }
    }

    /// An integral leaf whose rounding moved nothing hands over at most its point's objective.
    @Test func anIntegralLeafHandsOverAtMostItsPointsObjective() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(1.0, x: [1, 0], checked: 0.8)))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(await search.tree.incumbent.objective == 1.0)
        #expect(expansion.pruned == 0.8)
    }

    /// Branching: the children carry the larger of the node's bound and their probe's.
    @Test func theChildrenCarryTheLargerOfTheNodesBoundAndTheirProbes() async throws {
        let engine = ProbingNodeEngine(
            root: ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5),
            node: { _, _ in ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5) },
            probeBound: { changes in changes.contains { $0.column == 0 && $0.upper <= 1 } ? 1.7 : 1.4 })
        let search = await ScriptedTree.search(engine, branching: .strong(candidates: 1))
        let expansion = try await ScriptedTree.process(search, bound: 1.0)
        #expect(expansion.children.map(\.bound).sorted() == [1.5, 1.7])
    }

    /// The restart of the deterministic mode takes the open node of the smallest bound and
    /// changes no bound.
    @Test func theDeterministicRestartMovesNoBound() async throws {
        let tree = TreeDriver.tree(deterministic: true)
        // Depth-first, `begin` dives into the first child, 6; 5 stays open until the restart.
        var node = try #require(
            await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(6), TreeDriver.draft(5)], iterations: 0))
        #expect(node.bound == 6)
        var restarted = false
        for step in 0..<1_100 {
            #expect(await tree.provenBound == 5)
            if step % 2 == 0 {
                let children = [TreeDriver.draft(node.bound), TreeDriver.draft(node.bound)]
                node = try #require(await tree.finish(node, children: children, iterations: 0))
            } else {
                _ = await tree.finish(node, children: [], iterations: 0)
                node = try #require(await tree.next())
                if node.bound == 5 {
                    restarted = true
                    break
                }
            }
        }
        #expect(restarted)
        #expect(await tree.provenBound == 5)
    }

    /// The memory budget strips parent states and closes the search; no bound moves.
    @Test func theMemoryBudgetMovesNoBound() async {
        let tree = TreeDriver.tree(memoryBudget: 1)
        let state = NodeState(state: 0, objective: 0, reducedCosts: [0], values: [0])
        _ = await tree.begin(
            root: TreeDriver.root,
            children: [TreeDriver.draft(5, parentState: state), TreeDriver.draft(6, parentState: state)], iterations: 0)
        #expect(await tree.closeReason == .memoryBudget)
        #expect(await tree.provenBound == 5)
    }
}
