import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Node LPs that start on the factorization the engine holds (specification v0.2 §5.11).
@Suite struct HotStartTests {
    /// The relaxation of a random bounded MILP, feasible and bounded: knapsack rows over
    /// columns in [0, 3].
    private static func model(seed: UInt64) -> CompiledLP {
        InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: seed, upper: 3)
    }

    /// One node run as branch and bound makes it, from `parent` under `changes`, and whether
    /// the engine held the parent's basic set when the run began.
    private static func node(
        _ engine: inout SimplexEngine, method: Simplex.Method, parent: Basis, changes: [BoundChange],
        cutoff: Double? = nil, iterationLimit: Int = 10_000
    ) async throws -> (outcome: SimplexOutcome, held: Bool) {
        let held = engine.holdsBasicSet(of: parent)
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: changes), cutoff: cutoff,
            iterationLimit: iterationLimit, gate: &gate)
        return (outcome, held)
    }

    /// The same node on an engine of its own that has never held a factorization: the
    /// parent's basis is loaded and factored. `cold` is whether the start was counted so.
    private static func coldNode(
        _ lp: CompiledLP, method: Simplex.Method, parent: Basis, changes: [BoundChange],
        cutoff: Double? = nil, iterationLimit: Int = 10_000
    ) async throws -> (outcome: SimplexOutcome, cold: Bool) {
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let run = try await node(
            &engine, method: method, parent: parent, changes: changes, cutoff: cutoff, iterationLimit: iterationLimit)
        return (run.outcome, engine.coldStarts == 1 && engine.hotStarts == 0)
    }

    /// The root's run on `engine`, as branch and bound makes it.
    private static func solveRoot(_ engine: inout SimplexEngine, method: Simplex.Method) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: .none)
        return try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// The first column of the root's point that is not whole, with the two bound changes that
    /// branch on it; `nil` when the point is whole.
    private static func branching(_ lp: CompiledLP, at root: SimplexOutcome) -> (down: BoundChange, up: BoundChange)? {
        guard let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else { return nil }
        return (
            BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down)),
            BoundChange(column: Int32(column), lower: root.x[column].rounded(.up), upper: lp.xu[column]))
    }

    /// Whether two runs of the same node give the same answer: the status, and at an optimum
    /// the objective to 1e-9 and the point to 1e-7.
    private static func sameAnswer(_ a: SimplexOutcome, _ b: SimplexOutcome) -> Bool {
        guard a.status == b.status else { return false }
        guard a.status == .optimal else { return true }
        guard Swift.abs(a.objective - b.objective) <= 1e-9 * Swift.max(1, Swift.abs(b.objective)) else { return false }
        return zip(a.x, b.x).allSatisfy { Swift.abs($0 - $1) <= 1e-7 * Swift.max(1, Swift.abs($1)) }
    }

    /// `holdsBasicSet(of:)` answers yes exactly when the engine holds a factorization and its
    /// basic columns are the ones the basis marks basic.
    @Test(arguments: bothMethods)
    func theBasicSetTestIsExact(_ method: Simplex.Method) async throws {
        let lp = Self.model(seed: 11)
        let n = lp.n
        let total = lp.n + lp.m
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)

        // An engine without a factorization: its own basis has its basic set, and is refused.
        let heldBeforeAnyRun = engine.holdsBasicSet(of: engine.basis)
        #expect(!heldBeforeAnyRun)

        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        // The basis the engine just returned.
        let heldAfterTheRun = engine.holdsBasicSet(of: root.basis)
        #expect(heldAfterTheRun)

        let basic = (0..<total).filter { root.basis.status[$0] == .basic }
        let nonbasic = (0..<total).filter { root.basis.status[$0] != .basic }
        // The instance has structural and logical columns on both sides, so the pairs below
        // reach both parts of the pass.
        #expect(basic.contains { $0 < n } && basic.contains { $0 >= n })
        #expect(nonbasic.contains { $0 < n } && nonbasic.contains { $0 >= n })

        // Two statuses swapped, a basic one and a nonbasic one: every such basis is refused.
        var accepted = 0
        for b in basic {
            for q in nonbasic {
                var swapped = root.basis
                swapped.status.swapAt(b, q)
                if engine.holdsBasicSet(of: swapped) { accepted += 1 }
            }
        }
        #expect(accepted == 0, "\(accepted) of \(basic.count * nonbasic.count) swapped bases were taken for the engine's")

        // One column more marked basic, or one fewer: not the engine's set either.
        for q in nonbasic {
            var more = root.basis
            more.status[q] = .basic
            let held = engine.holdsBasicSet(of: more)
            #expect(!held, "column \(q) marked basic as well")
        }
        for b in basic {
            var fewer = root.basis
            fewer.status[b] = .atLower
            let held = engine.holdsBasicSet(of: fewer)
            #expect(!held, "column \(b) no longer marked basic")
        }

        // The basic set alone decides: not the order its columns are listed in, and not the
        // bound a nonbasic column is said to sit on.
        var reordered = root.basis
        reordered.basic.reverse()
        let heldReordered = engine.holdsBasicSet(of: reordered)
        #expect(heldReordered)
        var relabelled = root.basis
        for q in nonbasic { relabelled.status[q] = relabelled.status[q] == .atUpper ? .atLower : .atUpper }
        let heldRelabelled = engine.holdsBasicSet(of: relabelled)
        #expect(heldRelabelled)

        // A basis of another shape than the engine's problem is not its basic set.
        let shorter = Basis(status: Array(root.basis.status.dropLast()), basic: root.basis.basic)
        let longer = Basis(status: root.basis.status + [.atLower], basic: root.basis.basic)
        let heldShorter = engine.holdsBasicSet(of: shorter)
        let heldLonger = engine.holdsBasicSet(of: longer)
        #expect(!heldShorter)
        #expect(!heldLonger)
    }

    /// Every start from `.incremental` is counted once, over the life of the engine: in
    /// `hotStarts` when the engine holds the parent's basic set, in `coldStarts` otherwise; a
    /// start of another kind is not counted.
    @Test(arguments: bothMethods)
    func everyIncrementalStartIsCountedOnce(_ method: Simplex.Method) async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: method)
        var gate = WorkGate(deadline: .none)
        #expect(root.status == .optimal)
        // The root's start is not a node's.
        #expect(engine.coldStarts == 0)
        #expect(engine.hotStarts == 0)
        guard let (down, up) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }

        // Five starts: a child right after its parent, its sibling, the child again from its
        // own basis, once more right after that, and the root's bounds again.
        var held: [Bool] = []
        let first = try await Self.node(&engine, method: method, parent: root.basis, changes: [down])
        held.append(first.held)
        let second = try await Self.node(&engine, method: method, parent: root.basis, changes: [up])
        held.append(second.held)
        let third = try await Self.node(&engine, method: method, parent: first.outcome.basis, changes: [down])
        held.append(third.held)
        let fourth = try await Self.node(&engine, method: method, parent: third.outcome.basis, changes: [down])
        held.append(fourth.held)
        let fifth = try await Self.node(&engine, method: method, parent: root.basis, changes: [])
        held.append(fifth.held)
        // Both kinds of start are among the five: the engine held the first one's parent, and
        // did not hold every parent.
        #expect(held.first == true, "\(held)")
        #expect(held.contains(false), "\(held)")
        #expect(fifth.outcome.status == .optimal)

        let hot = held.filter { $0 }.count
        #expect(engine.hotStarts == hot)
        #expect(engine.coldStarts == 5 - hot)

        // No other kind of start is counted, and no run resets the counts.
        let others: [WarmStart] = [.basis(root.basis), .crash(.triangular), .crash(.slack), .primalPoint(root.x), .none]
        for start in others {
            _ = try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        }
        #expect(engine.hotStarts == hot)
        #expect(engine.coldStarts == 5 - hot)
    }

    /// 30 nodes of random MILPs, each the root and one bound change on a fractional column,
    /// down or up in turn: the child started on the factorization the root left gives the
    /// answer of the same child started from a loaded basis. Beyond the status and the
    /// objective: the point, and the basis the hot child returns, which a fresh factorization
    /// finds primal and dual feasible for the child at the same objective.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aChildSolvedHotEqualsTheChildSolvedCold(_ method: Simplex.Method) async throws {
        var nodes = 0
        var endings: [String: Int] = [:]
        var seed: UInt64 = 0
        while nodes < 30 && seed < 200 {
            defer { seed += 1 }
            let lp = InstanceGenerator.randomMILP(rows: 6 + Int(seed % 5), columns: 10 + Int(seed % 7), seed: seed, upper: 3)
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            let root = try await Self.solveRoot(&engine, method: method)
            guard root.status == .optimal, let (down, up) = Self.branching(lp, at: root) else { continue }
            let change = nodes % 2 == 0 ? down : up
            nodes += 1

            let hot = try await Self.node(&engine, method: method, parent: root.basis, changes: [change])
            #expect(hot.held, "seed \(seed): the engine does not hold the root's basis")
            #expect(engine.hotStarts == 1, "seed \(seed)")
            #expect(engine.coldStarts == 0, "seed \(seed)")
            let cold = try await Self.coldNode(lp, method: method, parent: root.basis, changes: [change])
            #expect(cold.cold, "seed \(seed): the reference was not a cold start")

            #expect(hot.outcome.status == cold.outcome.status, "seed \(seed): hot \(hot.outcome.status), cold \(cold.outcome.status)")
            #expect(
                Self.sameAnswer(hot.outcome, cold.outcome),
                "seed \(seed): hot \(hot.outcome.status) \(hot.outcome.objective), cold \(cold.outcome.status) \(cold.outcome.objective)")
            endings["\(hot.outcome.status)", default: 0] += 1
            guard hot.outcome.status == .optimal else { continue }
            // The basis the hot child returned, loaded on a fresh engine and not pivoted on.
            let check = try await Self.coldNode(
                lp, method: .dual, parent: hot.outcome.basis, changes: [change], iterationLimit: 0)
            #expect(check.outcome.primalFeasible && check.outcome.dualFeasible, "seed \(seed): the hot child's basis is not optimal")
            #expect(
                Swift.abs(check.outcome.objective - cold.outcome.objective) <= 1e-9 * Swift.max(1, Swift.abs(cold.outcome.objective)),
                "seed \(seed)")
        }
        #expect(nodes == 30)
        // Both endings a node has are among the 30.
        #expect(endings["optimal", default: 0] > 0 && endings["infeasible", default: 0] > 0, "\(endings)")
    }

    /// A parent whose basic columns are listed in another order than the engine holds them is
    /// started hot: no refactorization at the start, the engine's own order of the basic
    /// columns kept, and the answer of the child started cold.
    @Test func aParentListedInAnotherOrderStartsHot() async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .dual)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        var reordered = root.basis
        reordered.basic.reverse()
        #expect(reordered.basic != root.basis.basic)
        let headBefore = engine.head

        // One iteration allowed: the count of refactorizations is that of the start.
        let started = try await Self.node(&engine, method: .dual, parent: reordered, changes: [down], iterationLimit: 1)
        #expect(started.held)
        #expect(engine.hotStarts == 1)
        #expect(started.outcome.iterations == 1)
        #expect(started.outcome.refactorizations == 0)
        // One pivot changed one position; every other one holds the column it held.
        let moved = zip(engine.head, headBefore).filter { $0 != $1 }.count
        #expect(moved == 1)
        let misfit = Self.factorizationMisfit(engine)
        #expect(misfit <= 1e-8, "the factorization misses the basis by \(misfit)")

        // The whole child, from the root's bounds again (a cold start: the engine has moved on).
        var second = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let again = try await Self.solveRoot(&second, method: .dual)
        #expect(again.basis == root.basis)
        let hot = try await Self.node(&second, method: .dual, parent: reordered, changes: [down])
        #expect(hot.held)
        let cold = try await Self.coldNode(lp, method: .dual, parent: reordered, changes: [down])
        #expect(cold.cold)
        #expect(Self.sameAnswer(hot.outcome, cold.outcome), "hot \(hot.outcome.objective), cold \(cold.outcome.objective)")
        #expect(hot.outcome.status == .optimal)
    }

    /// A node that starts hot on what a run stopped at its iteration limit left, and on what a
    /// run that was cut off left, gives the answer of the same node started cold.
    @Test func aChildAfterALimitOrACutoffEqualsTheChildSolvedCold() async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .dual)
        guard let (down, up) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }

        // Stopped after one pivot: updates in the factorization, a basis that is not optimal.
        let limited = try await Self.node(&engine, method: .dual, parent: root.basis, changes: [down], iterationLimit: 1)
        #expect(limited.outcome.status == .iterationLimit)
        #expect(engine.factor.updatesSinceRefactor > 0)
        let afterLimit = try await Self.node(&engine, method: .dual, parent: limited.outcome.basis, changes: [down])
        #expect(afterLimit.held)
        let coldAfterLimit = try await Self.coldNode(lp, method: .dual, parent: limited.outcome.basis, changes: [down])
        #expect(coldAfterLimit.cold)
        #expect(Self.sameAnswer(afterLimit.outcome, coldAfterLimit.outcome))
        #expect(afterLimit.outcome.status == .optimal)

        // Cut off: the bound of the child reaches a cutoff just above the root's objective.
        var second = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let again = try await Self.solveRoot(&second, method: .dual)
        #expect(again.status == .optimal)
        let cutoff = root.objective + 1e-9 * (1 + Swift.abs(root.objective))
        let cut = try await Self.node(&second, method: .dual, parent: root.basis, changes: [down], cutoff: cutoff)
        #expect(cut.outcome.status == .cutoff)
        let afterCutoff = try await Self.node(&second, method: .dual, parent: cut.outcome.basis, changes: [up])
        #expect(afterCutoff.held)
        let coldAfterCutoff = try await Self.coldNode(lp, method: .dual, parent: cut.outcome.basis, changes: [up])
        #expect(coldAfterCutoff.cold)
        #expect(Self.sameAnswer(afterCutoff.outcome, coldAfterCutoff.outcome))
        #expect(second.hotStarts == 2)
        #expect(second.coldStarts == 0)
    }

    /// A hot child whose bounds leave no feasible point is infeasible, with a dual ray, as the
    /// child started cold is; the engine then starts the next node hot or cold as it holds
    /// that node's parent, and gives its answer.
    @Test func aHotChildWithoutAFeasiblePointIsInfeasible() async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .dual)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        // Every column fixed at its upper bound: the knapsack rows cannot hold.
        let allUp = (0..<lp.n).map { BoundChange(column: Int32($0), lower: lp.xu[$0], upper: lp.xu[$0]) }
        let hot = try await Self.node(&engine, method: .dual, parent: root.basis, changes: allUp)
        #expect(hot.held)
        #expect(hot.outcome.status == .infeasible)
        #expect(hot.outcome.dualRay != nil)
        let cold = try await Self.coldNode(lp, method: .dual, parent: root.basis, changes: allUp)
        #expect(cold.outcome.status == .infeasible)

        let next = try await Self.node(&engine, method: .dual, parent: root.basis, changes: [down])
        let coldNext = try await Self.coldNode(lp, method: .dual, parent: root.basis, changes: [down])
        #expect(Self.sameAnswer(next.outcome, coldNext.outcome))
        #expect(next.outcome.status == .optimal)
        #expect(engine.hotStarts + engine.coldStarts == 2)
        #expect(engine.hotStarts == (next.held ? 2 : 1))
    }

    /// The same runs on two engines make the same pivots: every outcome is the same to the
    /// last bit, and so are the counts of the starts.
    @Test func theSameRunsOnTwoEnginesAreTheSameToTheLastBit() async throws {
        let lp = Self.model(seed: 11)
        var traces: [[String]] = []
        for _ in 0..<2 {
            var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
            let root = try await Self.solveRoot(&engine, method: .dual)
            guard let (down, up) = Self.branching(lp, at: root) else {
                Issue.record("the root has no fractional column to branch on")
                return
            }
            var reordered = root.basis
            reordered.basic.reverse()
            var trace: [String] = []
            func note(_ outcome: SimplexOutcome) {
                trace.append(
                    "\(outcome.status) \(outcome.iterations) \(outcome.refactorizations) \(outcome.objective.bitPattern) "
                        + "\(outcome.x.map(\.bitPattern)) \(outcome.y.map(\.bitPattern)) \(outcome.basis.basic) \(outcome.basis.status)")
            }
            note(root)
            let first = try await Self.node(&engine, method: .dual, parent: reordered, changes: [down])
            note(first.outcome)
            let second = try await Self.node(&engine, method: .dual, parent: root.basis, changes: [up])
            note(second.outcome)
            let third = try await Self.node(&engine, method: .dual, parent: first.outcome.basis, changes: [down], iterationLimit: 1)
            note(third.outcome)
            let fourth = try await Self.node(&engine, method: .dual, parent: third.outcome.basis, changes: [down])
            note(fourth.outcome)
            trace.append("hot \(engine.hotStarts) cold \(engine.coldStarts)")
            traces.append(trace)
        }
        #expect(traces[0] == traces[1])
        #expect(traces[0].count == 6)
    }

    /// The dual steepest-edge weights at a hot start. Weights that the dual method carried
    /// through its pivots are kept as they are; weights that primal pivots left behind begin
    /// again from 1. The primal pricing weights begin again at every hot start. Both as after
    /// a loaded basis.
    @Test func weightsLeftBehindByPrimalPivotsBeginAgainFromOne() async throws {
        let lp = Self.model(seed: 11)
        // No perturbation, so that the root's dual run is followed by no primal clean-up.
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        let fresh = strategy.makeEngine(for: lp, context: SolveContext())
        let unitWeights = fresh.dse
        let freshPricing = fresh.devex
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        guard let (down, up) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }

        // After dual pivots alone: the weights are not all 1, they are current, and a hot
        // start keeps them, position by position.
        let carried = engine.dse
        #expect(carried != unitWeights)
        let staleAfterTheRoot = engine.dualWeightsStale
        #expect(!staleAfterTheRoot)
        engine.prepare(.incremental(parent: root.basis, changes: [down]))
        #expect(engine.hotStarts == 1)
        #expect(engine.dse == carried)
        #expect(engine.devex == freshPricing)

        // A child solved by the primal method pivots without the weights.
        let primal = try await engine.run(
            method: .primal, warmStart: .incremental(parent: root.basis, changes: [up]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(primal.iterations > 0)
        #expect(engine.hotStarts == 2)
        let staleAfterPrimalPivots = engine.dualWeightsStale
        #expect(staleAfterPrimalPivots)
        #expect(engine.dse == carried)

        // The next hot start begins both sets of weights again. A primal pricing weight is
        // planted, so that the start has one to put back whatever the pivots above left.
        engine.devex[0] = 7
        engine.prepare(.incremental(parent: primal.basis, changes: [up]))
        #expect(engine.hotStarts == 3)
        #expect(engine.dse == unitWeights)
        #expect(engine.devex == freshPricing)
        let staleAfterTheHotStart = engine.dualWeightsStale
        #expect(!staleAfterTheHotStart)
    }

    // MARK: - The primal method on a kept basis

    /// A child solved by the primal method on what its parent's run left, however that run
    /// ended: after a refinement, without one, at an iteration limit, infeasible, cut off. Each
    /// start is hot and gives the answer of the same child started cold.
    @Test func aPrimalChildAfterEachEndingOfItsParentEqualsTheChildSolvedCold() async throws {
        let lp = Self.model(seed: 11)
        var checked: [String] = []
        func same(_ name: String, _ hot: (outcome: SimplexOutcome, held: Bool), _ cold: (outcome: SimplexOutcome, cold: Bool)) {
            #expect(hot.held, "\(name): the start was not hot")
            #expect(cold.cold, "\(name): the reference was not a cold start")
            #expect(
                Self.sameAnswer(hot.outcome, cold.outcome),
                "\(name): hot \(hot.outcome.status) \(hot.outcome.objective), cold \(cold.outcome.status) \(cold.outcome.objective)")
            checked.append("\(name): \(hot.outcome.status)")
        }

        // The root as branch and bound solves it: no limit, so its run ends with the refinement.
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .primal)
        #expect(root.status == .optimal)
        guard let (down, up) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        let refined = try await Self.node(&engine, method: .primal, parent: root.basis, changes: [down])
        same("after a refinement", refined, try await Self.coldNode(lp, method: .primal, parent: root.basis, changes: [down]))

        // The root under an iteration limit, as a node is solved: no refinement.
        var limitedEngine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let plain = try await limitedEngine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        #expect(plain.status == .optimal)
        let unrefined = try await Self.node(&limitedEngine, method: .primal, parent: plain.basis, changes: [down])
        same("without a refinement", unrefined, try await Self.coldNode(lp, method: .primal, parent: plain.basis, changes: [down]))

        // A parent stopped at its iteration limit, after one iteration.
        let limited = try await Self.node(&engine, method: .primal, parent: root.basis, changes: [up], iterationLimit: 1)
        #expect(limited.outcome.status == .iterationLimit)
        let afterLimit = try await Self.node(&engine, method: .primal, parent: limited.outcome.basis, changes: [up])
        same("after a limit", afterLimit, try await Self.coldNode(lp, method: .primal, parent: limited.outcome.basis, changes: [up]))

        // An infeasible parent: every column fixed at its upper bound. Its basis carries the
        // statuses of fixed columns, which the child's bounds no longer fix.
        let allUp = (0..<lp.n).map { BoundChange(column: Int32($0), lower: lp.xu[$0], upper: lp.xu[$0]) }
        let infeasible = try await Self.node(&engine, method: .primal, parent: root.basis, changes: allUp)
        #expect(infeasible.outcome.status == .infeasible)
        #expect(infeasible.outcome.basis.status.contains(.fixed))
        let afterInfeasible = try await Self.node(&engine, method: .primal, parent: infeasible.outcome.basis, changes: [down])
        same(
            "after an infeasible parent", afterInfeasible,
            try await Self.coldNode(lp, method: .primal, parent: infeasible.outcome.basis, changes: [down]))
        #expect(afterInfeasible.outcome.status == .optimal)

        // A parent that the dual method cut off, on the same engine.
        let cutoff = root.objective + 1e-9 * (1 + Swift.abs(root.objective))
        let cut = try await Self.node(&engine, method: .dual, parent: root.basis, changes: [down], cutoff: cutoff)
        #expect(cut.outcome.status == .cutoff)
        let afterCutoff = try await Self.node(&engine, method: .primal, parent: cut.outcome.basis, changes: [up])
        same("after a cutoff", afterCutoff, try await Self.coldNode(lp, method: .primal, parent: cut.outcome.basis, changes: [up]))

        #expect(checked.count == 5, "\(checked)")
    }

    /// The composite phase 1 of a primal child starts from the basis the engine kept: no
    /// refactorization at the start, a first iteration that is one of phase 1 and exchanges
    /// one column of the engine's own `head`, on a factorization that still solves with it.
    /// The parent lists its basic columns in another order than the engine holds them.
    @Test func theCompositePhaseOneStartsFromTheKeptBasis() async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .primal)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        var reordered = root.basis
        reordered.basic.reverse()
        let headBefore = engine.head

        let started = try await Self.node(&engine, method: .primal, parent: reordered, changes: [down], iterationLimit: 1)
        #expect(started.held)
        #expect(engine.hotStarts == 1)
        #expect(started.outcome.status == .iterationLimit)
        #expect(started.outcome.iterations == 1)
        #expect(started.outcome.phase1Iterations == 1)
        #expect(started.outcome.refactorizations == 0)
        let moved = zip(engine.head, headBefore).filter { $0 != $1 }.count
        #expect(moved == 1)
        let misfit = Self.factorizationMisfit(engine)
        #expect(misfit <= 1e-8, "the factorization misses the basis by \(misfit)")

        // The same child on an engine that holds nothing factors the basis first.
        let cold = try await Self.coldNode(lp, method: .primal, parent: reordered, changes: [down], iterationLimit: 1)
        #expect(cold.cold)
        #expect(cold.outcome.refactorizations >= 1)
    }

    /// What a hot start prepares is what a cold start of the same node prepares, on an engine
    /// that holds the parent's basic columns in another order and its nonbasic columns on other
    /// bounds: the statuses, the values of the nonbasic columns, the bounds, the costs, the
    /// primal pricing weights and the hash of the basis. The order of the basic columns and the
    /// factorization are the engine's own.
    @Test(arguments: bothMethods)
    func aHotStartPreparesWhatAColdStartPrepares(_ method: Simplex.Method) async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: method)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        // The parent: the root's basic set, listed in reverse, with every boxed nonbasic column
        // said to sit on its other bound.
        var parent = root.basis
        parent.basic.reverse()
        var relabelled = 0
        for j in 0..<lp.n where parent.status[j] == .atLower || parent.status[j] == .atUpper {
            parent.status[j] = parent.status[j] == .atLower ? .atUpper : .atLower
            relabelled += 1
        }
        #expect(relabelled > 0)
        let headBefore = engine.head

        engine.prepare(.incremental(parent: parent, changes: [down]))
        var cold = Simplex(method).makeEngine(for: lp, context: SolveContext())
        cold.prepare(.incremental(parent: parent, changes: [down]))
        #expect(engine.hotStarts == 1)
        #expect(cold.coldStarts == 1)

        #expect(engine.status == cold.status)
        #expect(engine.status != root.basis.status)
        let nonbasic = (0..<lp.n + lp.m).filter { parent.status[$0] != .basic }
        #expect(nonbasic.map { engine.x[$0].bitPattern } == nonbasic.map { cold.x[$0].bitPattern })
        #expect(engine.lower == cold.lower)
        #expect(engine.upper == cold.upper)
        #expect(engine.trueLower == cold.trueLower)
        #expect(engine.trueUpper == cold.trueUpper)
        #expect(engine.cost == cold.cost)
        #expect(engine.devex == cold.devex)
        #expect(engine.basisHash == cold.basisHash)
        #expect(engine.dualStartPending == cold.dualStartPending)
        // The engine's order, not the parent's; the cold start took the parent's.
        #expect(engine.head == headBefore)
        #expect(cold.head == parent.basic)
        let hotHasFactors = engine.hasFactor
        let coldHasFactors = cold.hasFactor
        #expect(hotHasFactors && !coldHasFactors)

        // And the child itself, from that parent, gives the answer of the child started cold.
        let hot = try await Self.node(&engine, method: method, parent: parent, changes: [down])
        let reference = try await Self.coldNode(lp, method: method, parent: parent, changes: [down])
        #expect(hot.held && reference.cold)
        #expect(
            Self.sameAnswer(hot.outcome, reference.outcome),
            "hot \(hot.outcome.status) \(hot.outcome.objective), cold \(reference.outcome.status) \(reference.outcome.objective)")
    }

    /// After a child solved by the primal method the dual weights are marked as left behind,
    /// so a child solved by the dual method on the same engine begins them from 1, and gives
    /// the answer of the same child started cold.
    @Test func aDualChildAfterAPrimalChildBeginsItsWeightsFromOne() async throws {
        let lp = Self.model(seed: 11)
        // No perturbation, so that the root's dual run is followed by no primal clean-up.
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        let unitWeights = strategy.makeEngine(for: lp, context: SolveContext()).dse
        let root = try await Self.solveRoot(&engine, method: .dual)
        guard let (down, up) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        #expect(engine.dse != unitWeights)

        let primal = try await Self.node(&engine, method: .primal, parent: root.basis, changes: [down])
        #expect(primal.held)
        #expect(primal.outcome.status == .optimal)
        #expect(primal.outcome.iterations > 0)
        let stale = engine.dualWeightsStale
        #expect(stale)
        #expect(engine.dse != unitWeights)

        // The start of the dual child, alone: the weights are 1 again.
        engine.prepare(.incremental(parent: primal.outcome.basis, changes: [up]))
        #expect(engine.dse == unitWeights)
        // And the child itself, from the same parent.
        let dual = try await Self.node(&engine, method: .dual, parent: primal.outcome.basis, changes: [up])
        #expect(dual.held)
        let cold = try await Self.coldNode(lp, method: .dual, parent: primal.outcome.basis, changes: [up])
        #expect(cold.cold)
        #expect(Self.sameAnswer(dual.outcome, cold.outcome), "hot \(dual.outcome.status) \(dual.outcome.objective), cold \(cold.outcome.status) \(cold.outcome.objective)")
    }

    /// Children solved by the dual and the primal method in turn on one engine: each gives
    /// the answer of the same child on an engine of its own, and two engines with the same
    /// history agree to the last bit.
    @Test func childrenOfBothMethodsInTurnEqualTheColdOnesAndRepeatToTheLastBit() async throws {
        let lp = Self.model(seed: 11)
        var traces: [[String]] = []
        var hotStarts = 0
        for _ in 0..<2 {
            var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
            let root = try await Self.solveRoot(&engine, method: .dual)
            guard let (down, up) = Self.branching(lp, at: root) else {
                Issue.record("the root has no fractional column to branch on")
                return
            }
            var trace: [String] = []
            var parents = [root.basis]
            // The method, the index of the parent among the outcomes so far, the changes.
            let plan: [(Simplex.Method, Int, [BoundChange])] = [
                (.dual, 0, [down]), (.primal, 0, [up]), (.dual, 1, [down]), (.primal, 3, [down]),
                (.dual, 4, [up]), (.primal, 0, []),
            ]
            for (method, parent, changes) in plan {
                let hot = try await Self.node(&engine, method: method, parent: parents[parent], changes: changes)
                let cold = try await Self.coldNode(lp, method: method, parent: parents[parent], changes: changes)
                #expect(
                    Self.sameAnswer(hot.outcome, cold.outcome),
                    "\(method) child of \(parent): \(hot.outcome.status) \(hot.outcome.objective), cold \(cold.outcome.status) \(cold.outcome.objective)")
                parents.append(hot.outcome.basis)
                trace.append(
                    "\(method) \(hot.held) \(hot.outcome.status) \(hot.outcome.iterations) \(hot.outcome.refactorizations) "
                        + "\(hot.outcome.objective.bitPattern) \(hot.outcome.x.map(\.bitPattern)) \(hot.outcome.basis.basic) "
                        + "\(hot.outcome.basis.status)")
            }
            trace.append("hot \(engine.hotStarts) cold \(engine.coldStarts)")
            hotStarts = engine.hotStarts
            traces.append(trace)
        }
        #expect(traces[0] == traces[1])
        #expect(traces[0].count == 7)
        // Starts of both kinds are among the six.
        #expect(hotStarts > 0 && hotStarts < 6)
    }

    /// The limit and the cutoff of a hot child claim nothing above its optimum. Stopped at an
    /// iteration limit it has made no more iterations than the limit, and a bound it returns
    /// is at most the optimum of the child. A dual child that is cut off has an optimum at or
    /// above the cutoff. A primal child is not stopped by a cutoff: hot as cold it returns the
    /// optimum.
    @Test(arguments: bothMethods)
    func theLimitAndTheCutoffOfAHotChildClaimNothingAboveItsOptimum(_ method: Simplex.Method) async throws {
        let lp = Self.model(seed: 11)
        var first = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&first, method: method)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        let reference = try await Self.coldNode(lp, method: method, parent: root.basis, changes: [down])
        #expect(reference.outcome.status == .optimal)
        let optimum = reference.outcome.objective
        let slack = 1e-7 * Swift.max(1, Swift.abs(optimum))
        #expect(optimum > root.objective + slack)

        var limitsReached = 0
        for limit in 0...4 {
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            _ = try await Self.solveRoot(&engine, method: method)
            let hot = try await Self.node(&engine, method: method, parent: root.basis, changes: [down], iterationLimit: limit)
            #expect(hot.held, "limit \(limit)")
            #expect(hot.outcome.iterations <= limit, "limit \(limit): \(hot.outcome.iterations) iterations")
            if hot.outcome.status == .iterationLimit { limitsReached += 1 }
            if let bound = hot.outcome.dualBound {
                #expect(bound <= optimum + slack, "limit \(limit): a bound of \(bound) above the optimum \(optimum)")
            }
            if hot.outcome.status == .optimal {
                #expect(Swift.abs(hot.outcome.objective - optimum) <= slack, "limit \(limit)")
            }
        }
        #expect(limitsReached > 0)

        // A cutoff between the root's objective and the child's optimum.
        let cutoff = 0.5 * (root.objective + optimum)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        _ = try await Self.solveRoot(&engine, method: method)
        let hot = try await Self.node(&engine, method: method, parent: root.basis, changes: [down], cutoff: cutoff)
        let cold = try await Self.coldNode(lp, method: method, parent: root.basis, changes: [down], cutoff: cutoff)
        #expect(hot.held)
        #expect(hot.outcome.status == cold.outcome.status)
        switch method {
        case .dual:
            #expect(hot.outcome.status == .cutoff)
            if let bound = hot.outcome.dualBound {
                #expect(bound <= optimum + slack)
            }
        case .primal:
            #expect(hot.outcome.status == .optimal)
            #expect(Swift.abs(hot.outcome.objective - optimum) <= slack)
        }
    }

    // MARK: A plunge (row SPX-04.5)

    /// A model for a plunge: large enough that the relaxation stays fractional through ten
    /// branchings and every one of them costs pivots.
    private static func plungeModel() -> CompiledLP {
        InstanceGenerator.randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)
    }

    /// The updates after which the engine's factorization asks to be built afresh: the
    /// interval of the factorization the engine holds.
    private static func refactorInterval(of engine: borrowing SimplexEngine) -> Int? {
        if let dense = engine.factor as? DenseLUBasis { return dense.refactorInterval }
        if let sparse = engine.factor as? SparseQRBasis { return sparse.refactorInterval }
        return nil
    }

    /// One node of a plunge, with what was seen at its start.
    private struct PlungeNode {
        /// The basis the node started from.
        let parent: Basis
        /// The node's bounds against the engine's problem.
        let changes: [BoundChange]
        /// Whether the engine held the parent's basic set when the node began.
        let held: Bool
        /// The factorizations the start preparation alone made.
        let refactorizationsInPreparation: Int
        /// Whether the start preparation alone left the factorization as it was: held, and
        /// with the updates it carried.
        let factorKept: Bool
        /// The factorizations of the node's run stopped before its first iteration.
        let refactorizationsBeforeTheFirstIteration: Int
        let outcome: SimplexOutcome
    }

    /// An engine of its own that has run the root and then `history`, node by node: by the
    /// determinism of the engine, the state of any engine with that history.
    private static func replay(
        _ lp: CompiledLP, method: Simplex.Method, history: [PlungeNode]
    ) async throws -> SimplexEngine {
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        _ = try await solveRoot(&engine, method: method)
        for past in history {
            _ = try await node(&engine, method: method, parent: past.parent, changes: past.changes)
        }
        return engine
    }

    /// A node from `parent` under `changes` on `engine`, which has run the root and then
    /// `history`. The start is looked at twice on engines that replay that history, so that
    /// `engine` and its counters see the node once: the start preparation by itself, and the
    /// node's run stopped at iteration 0.
    private static func plungeNode(
        _ engine: inout SimplexEngine, lp: CompiledLP, method: Simplex.Method, history: [PlungeNode], parent: Basis,
        changes: [BoundChange]
    ) async throws -> PlungeNode {
        var prepared = try await replay(lp, method: method, history: history)
        let before = prepared.refactorizations
        let updates = prepared.factor.updatesSinceRefactor
        prepared.prepare(.incremental(parent: parent, changes: changes))
        let made = prepared.refactorizations - before
        let kept = prepared.hasFactor && prepared.factor.updatesSinceRefactor == updates
        var stopped = try await replay(lp, method: method, history: history)
        let atZero = try await node(&stopped, method: method, parent: parent, changes: changes, iterationLimit: 0)
        let run = try await node(&engine, method: method, parent: parent, changes: changes)
        return PlungeNode(
            parent: parent, changes: changes, held: run.held, refactorizationsInPreparation: made, factorKept: kept,
            refactorizationsBeforeTheFirstIteration: atZero.outcome.refactorizations, outcome: run.outcome)
    }

    /// A root and ten successive children on `engine`, each child from the outcome before it
    /// with one more column branched down; then a node that backtracks: the other child of
    /// depth 5, from the basis of depth 5. `nodes[k - 1]` is depth k, `nodes[10]` the
    /// backtracking node; the two counts are the engine's when the tenth child had ended.
    /// `nil` when a relaxation on the way has no fractional column.
    private static func plunge(
        _ engine: inout SimplexEngine, lp: CompiledLP, method: Simplex.Method
    ) async throws -> (root: SimplexOutcome, nodes: [PlungeNode], hotAtDepth10: Int, coldAtDepth10: Int)? {
        let root = try await solveRoot(&engine, method: method)
        var nodes: [PlungeNode] = []
        var current = root
        var changes: [BoundChange] = []
        var sibling: [BoundChange] = []
        for depth in 1...10 {
            guard let (down, up) = branching(lp, at: current) else { return nil }
            if depth == 6 { sibling = changes + [up] }
            changes.append(down)
            let child = try await plungeNode(
                &engine, lp: lp, method: method, history: nodes, parent: current.basis, changes: changes)
            nodes.append(child)
            current = child.outcome
        }
        let (hot, cold) = (engine.hotStarts, engine.coldStarts)
        nodes.append(
            try await plungeNode(
                &engine, lp: lp, method: method, history: nodes, parent: nodes[4].outcome.basis, changes: sibling))
        return (root, nodes, hot, cold)
    }

    /// A plunge of depth 10 refactors nothing at its node starts: every child starts on the
    /// factorization its parent left (ten hot starts, none cold), and neither the start
    /// preparation nor the run up to its first iteration builds a factorization. A child's
    /// run builds no more than one factorization and one per interval of its iterations: the
    /// one is the factorization a run that has pivoted builds before it concludes, which a
    /// cold child pays on top of the one of its start. Every child pivots, and its answer is
    /// the one of the same child on an engine of its own.
    @Test(arguments: bothMethods)
    func aPlungeOfDepth10RefactorsNothingAtNodeStarts(_ method: Simplex.Method) async throws {
        let lp = Self.plungeModel()
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        guard let run = try await Self.plunge(&engine, lp: lp, method: method) else {
            Issue.record("the plunge ran out of fractional columns")
            return
        }
        #expect(run.root.status == .optimal)
        guard let interval = Self.refactorInterval(of: engine) else {
            Issue.record("the engine's factorization names no interval")
            return
        }
        var hot = 0
        var previous = run.root
        for (index, child) in run.nodes.prefix(10).enumerated() {
            let depth = index + 1
            // Each child from the outcome before it.
            #expect(child.parent.status == previous.basis.status && child.parent.basic == previous.basis.basic, "depth \(depth)")
            #expect(child.held, "depth \(depth)")
            if child.held { hot += 1 }
            #expect(child.refactorizationsInPreparation == 0, "depth \(depth)")
            #expect(child.factorKept, "depth \(depth)")
            #expect(child.refactorizationsBeforeTheFirstIteration == 0, "depth \(depth)")
            #expect(child.outcome.status == .optimal, "depth \(depth): \(child.outcome.status)")
            #expect(child.outcome.iterations > 0, "depth \(depth) did not pivot")
            #expect(child.changes.count == depth)
            let cold = try await Self.coldNode(lp, method: method, parent: child.parent, changes: child.changes)
            #expect(cold.cold, "depth \(depth)")
            #expect(cold.outcome.refactorizations >= 1, "depth \(depth)")
            #expect(
                Self.sameAnswer(child.outcome, cold.outcome),
                "depth \(depth): \(child.outcome.status) \(child.outcome.objective), cold \(cold.outcome.status) \(cold.outcome.objective)")
            #expect(
                child.outcome.refactorizations <= 1 + child.outcome.iterations / interval,
                "depth \(depth): \(child.outcome.refactorizations) factorizations in \(child.outcome.iterations) iterations, interval \(interval)")
            // The same child from a cold start pays the factorization of its start: it builds at
            // least as many as the hot child, and more where the hot child built none.
            #expect(cold.outcome.refactorizations >= child.outcome.refactorizations, "depth \(depth)")
            #expect(
                child.outcome.refactorizations > 0 || cold.outcome.refactorizations > child.outcome.refactorizations,
                "depth \(depth)")
            previous = child.outcome
        }
        #expect(hot == 10)
        #expect(run.hotAtDepth10 == 10)
        #expect(run.coldAtDepth10 == 0)
    }

    /// A plunge that backtracks. After depth 10 the engine holds the basis of depth 10; the
    /// other child of depth 5 comes from the basis of depth 5, which the engine no longer
    /// holds. That start is cold and counted cold, it builds its factorization before its
    /// first iteration, and its answer is the one of an engine of its own.
    @Test(arguments: bothMethods)
    func aNodeAfterBacktrackingStartsColdAndEqualsTheNodeSolvedAlone(_ method: Simplex.Method) async throws {
        let lp = Self.plungeModel()
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        guard let run = try await Self.plunge(&engine, lp: lp, method: method) else {
            Issue.record("the plunge ran out of fractional columns")
            return
        }
        let back = run.nodes[10]
        let parent = run.nodes[4].outcome.basis
        #expect(parent.status != run.nodes[9].outcome.basis.status)
        #expect(!back.held)
        #expect(!back.factorKept)
        #expect(back.refactorizationsBeforeTheFirstIteration == 1)
        #expect(back.outcome.refactorizations >= 1)
        #expect(engine.hotStarts == 10)
        #expect(engine.coldStarts == 1)
        #expect(back.changes.count == 6)
        let alone = try await Self.coldNode(lp, method: method, parent: parent, changes: back.changes)
        #expect(alone.cold)
        #expect(
            Self.sameAnswer(back.outcome, alone.outcome),
            "\(back.outcome.status) \(back.outcome.objective), alone \(alone.outcome.status) \(alone.outcome.objective)")
        // A start after it from the basis it ended on is hot again.
        let next = try await Self.node(&engine, method: method, parent: back.outcome.basis, changes: back.changes)
        #expect(next.held)
        #expect(engine.hotStarts == 11)
        #expect(engine.coldStarts == 1)
        #expect(Self.sameAnswer(next.outcome, back.outcome))
    }

    /// Two engines with the same history, a plunge of depth 10 and a node after backtracking,
    /// end with the same bits: every outcome on the way, and the state the engines are left
    /// in.
    @Test(arguments: bothMethods)
    func twoEnginesWithTheSamePlungeEndWithTheSameBits(_ method: Simplex.Method) async throws {
        let lp = Self.plungeModel()
        var traces: [[String]] = []
        for _ in 0..<2 {
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        guard let run = try await Self.plunge(&engine, lp: lp, method: method) else {
                Issue.record("the plunge ran out of fractional columns")
                return
            }
            var trace: [String] = []
            for outcome in [run.root] + run.nodes.map(\.outcome) {
                trace.append(
                    "\(outcome.status) \(outcome.iterations) \(outcome.phase1Iterations) \(outcome.refactorizations) "
                        + "\(outcome.objective.bitPattern) \(outcome.x.map(\.bitPattern)) \(outcome.y.map(\.bitPattern)) "
                        + "\(outcome.d.map(\.bitPattern)) \(outcome.basis.basic) \(outcome.basis.status)")
            }
            trace.append(
                "hot \(engine.hotStarts) cold \(engine.coldStarts) head \(engine.head) x \(engine.x.map(\.bitPattern)) "
                    + "dse \(engine.dse.map(\.bitPattern)) devex \(engine.devex.map(\.bitPattern)) "
                    + "updates \(engine.factor.updatesSinceRefactor) hash \(engine.basisHash)")
            traces.append(trace)
        }
        #expect(traces[0] == traces[1])
        #expect(traces[0].count == 13)
    }

    // MARK: - Settled findings

    /// What the dual weights a hot start keeps are: the engine's own, position by position,
    /// which the start does not change. Weights that were last set to 1 at the all-logical
    /// basis, and that the dual method alone has updated since, are the squared norms of the
    /// rows of B⁻¹. Weights that a cold start set to 1 at another basis need not be: on this
    /// model, after the dual method has solved the child from them, one still misses its norm
    /// by more than half.
    @Test func aHotStartKeepsTheEnginesDualWeightsWhichAreTheRowNormsWhenTheyBeganAtTheAllLogicalBasis() async throws {
        let lp = Self.model(seed: 11)
        // No perturbation, so that the dual method alone pivots.
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        let root = try await Self.solveRoot(&engine, method: .dual)
        #expect(root.status == .optimal)
        #expect(root.finalMethod == .dual)
        guard let (down, _) = Self.branching(lp, at: root) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        /// The largest distance of a weight of `engine` from the squared norm of its row of
        /// B⁻¹, taken from the engine's factorization, relative to the larger of 1 and the norm.
        func misfit(_ engine: borrowing SimplexEngine) -> Double {
            var worst = 0.0
            for k in 0..<engine.m {
                var row = [Double](repeating: 0, count: engine.m)
                row[k] = 1
                engine.factor.btran(&row)
                let norm = row.reduce(0) { $0 + $1 * $1 }
                worst = Swift.max(worst, Swift.abs(engine.dse[k] - norm) / Swift.max(1, norm))
            }
            return worst
        }

        // The root's engine began at the all-logical basis: its weights are the norms.
        let rootStale = engine.dualWeightsStale
        #expect(!rootStale)
        let control = misfit(engine)
        #expect(control <= 1e-6, "weights from the all-logical basis miss the norms by \(control)")
        // A hot start keeps them, bit for bit, on the factorization they belong to.
        let rootWeights = engine.dse
        engine.prepare(.incremental(parent: root.basis, changes: [down]))
        #expect(engine.hotStarts == 1)
        #expect(engine.dse.map(\.bitPattern) == rootWeights.map(\.bitPattern))
        let kept = misfit(engine)
        #expect(kept == control)

        // A cold start from the root's basis, which is not the all-logical one, sets the
        // weights to 1, and the dual method updates them from there to the child's optimum.
        var cold = strategy.makeEngine(for: lp, context: SolveContext())
        let child = try await Self.node(&cold, method: .dual, parent: root.basis, changes: [down])
        #expect(child.outcome.status == .optimal)
        #expect(child.outcome.finalMethod == .dual)
        #expect(cold.coldStarts == 1)
        let stale = cold.dualWeightsStale
        #expect(!stale)
        // The hot start of its own child keeps those weights too, bit for bit.
        let childWeights = cold.dse
        cold.prepare(.incremental(parent: child.outcome.basis, changes: [down]))
        #expect(cold.hotStarts == 1)
        #expect(cold.dse.map(\.bitPattern) == childWeights.map(\.bitPattern))
        // They are not the norms.
        let worst = misfit(cold)
        #expect(worst > 0.5, "the kept weights are within \(worst) of the norms")
    }
}
