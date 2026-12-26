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
    @Test(arguments: [Simplex.Method.dual])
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
}
