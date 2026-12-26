import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.3 found the step's tests do not see, and what it checked of
/// the hot path of specification v0.2 §5.11 (`keepFactorization(takingStatusesOf:)`).
extension HotStartTests {
    /// The bounds of column or row j of `lp` as given: a structural's, or the row's for a logical.
    private static func givenBounds(_ lp: CompiledLP, _ j: Int) -> (lower: Double, upper: Double) {
        j < lp.n ? (lp.xl[j], lp.xu[j]) : (lp.rl[j - lp.n], lp.ru[j - lp.n])
    }

    /// Gap 1 (mutants A, B, H and I of the review). Every hot start of the step's tests takes a
    /// parent whose nonbasic statuses are those the engine already holds, so a hot path that
    /// does not place the nonbasic columns at all, places them by the engine's own statuses, takes
    /// them before the bounds of the previous node are reset, or leaves `basisHash` as it was,
    /// passes them all. Here the engine holds the root's basic set with two statuses that are not
    /// the parent's: column c, which a run that made no pivot fixed at its upper bound, and a
    /// boxed column e whose status the parent has the other way round (as a long step of the
    /// dual ratio test leaves it, flipping a column without a basis change). The hot start must
    /// set every status, every nonbasic value and the hash that the same start sets on an engine
    /// that has never run.
    @Test func aHotStartTakesEveryNonbasicStatusOfTheParentAsAColdStartDoes() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        let strategy = Simplex(.dual)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let total = lp.n + lp.m
        let c = try #require((0..<lp.n).first {
            root.basis.status[$0] == .atLower && lp.xl[$0] < lp.xu[$0] && lp.xu[$0] < .infinity
        })
        let e = try #require((0..<total).first { j in
            let (lo, up) = Self.givenBounds(lp, j)
            return j != c && lo > -.infinity && up < .infinity && lo < up
                && (root.basis.status[j] == .atLower || root.basis.status[j] == .atUpper)
        })
        // No pivot, column c fixed at its upper bound: the engine keeps the root's basic set.
        let fix = BoundChange(column: Int32(c), lower: lp.xu[c], upper: lp.xu[c])
        let moved = try await engine.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [fix]), cutoff: nil,
            iterationLimit: 0, gate: &gate)
        #expect(moved.status == .iterationLimit)
        var parent = root.basis
        parent.status[e] = parent.status[e] == .atLower ? .atUpper : .atLower
        let held = engine.holdsBasicSet(of: parent)
        #expect(held)
        // Not vacuous: the engine holds c fixed and e as the root had it.
        let engineC = engine.status[c]
        let engineE = engine.status[e]
        #expect(engineC == .fixed)
        #expect(engineE == root.basis.status[e])

        engine.prepare(.incremental(parent: parent, changes: []))
        #expect(engine.hotStarts == 2)
        var cold = strategy.makeEngine(for: lp, context: SolveContext())
        cold.prepare(.incremental(parent: parent, changes: []))
        #expect(cold.coldStarts == 1)

        let hotStatus = engine.status
        let coldStatus = cold.status
        #expect(hotStatus == coldStatus, "c: hot \(hotStatus[c]), cold \(coldStatus[c]); e: hot \(hotStatus[e]), cold \(coldStatus[e])")
        #expect(hotStatus[c] == .atLower)
        #expect(hotStatus[e] == parent.status[e])
        let hotNonbasic = (0..<total).filter { engine.pos[$0] < 0 }.map { engine.x[$0] }
        let coldNonbasic = (0..<total).filter { cold.pos[$0] < 0 }.map { cold.x[$0] }
        #expect(hotNonbasic == coldNonbasic)
        let hotHash = engine.basisHash
        let coldHash = cold.basisHash
        #expect(hotHash == coldHash, "the hash of the hot start is not that of its basis")
    }

    /// Gap 2 (mutant C of the review). The dual steepest-edge weights are indexed by basis
    /// position, in the engine's order. The step's weights test keeps them for a parent listed in
    /// the engine's own order, and its test of a parent listed in another order looks at the
    /// answer only, which weights do not change; weights moved into the parent's listed order pass
    /// both. A hot start from the root's basis listed backwards must leave every weight at the
    /// position it had.
    @Test func aHotStartKeepsTheWeightsInTheEnginesOrderForAParentListedInAnotherOrder() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        // No perturbation, so that no primal clean-up leaves the weights stale.
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let stale = engine.dualWeightsStale
        #expect(!stale)
        let weights = engine.dse
        #expect(weights.contains { $0 != 1 }, "the weights are all 1: the test would see nothing")
        #expect(Set(weights).count > 1)
        let head = engine.head
        var reversed = root.basis
        reversed.basic.reverse()
        #expect(reversed.basic != head)

        engine.prepare(.incremental(parent: reversed, changes: []))
        #expect(engine.hotStarts == 1)
        let kept = engine.dse
        let keptHead = engine.head
        #expect(keptHead == head)
        #expect(kept == weights, "the weights moved with the parent's listed order")
    }

    /// One child of `aHotChildAfterEveryEndingEqualsTheChildSolvedCold`: from `parent` under
    /// `change`, on `engine` and on a fresh engine of `strategy`. Returns whether the engine held
    /// the parent's basic set, and a line for the log.
    private static func childAgainstCold(
        _ engine: inout SimplexEngine, lp: CompiledLP, strategy: Simplex, method: Simplex.Method,
        after name: String, parent: Basis, change: BoundChange
    ) async throws -> (held: Bool, line: String) {
        let held = engine.holdsBasicSet(of: parent)
        let hotBefore = engine.hotStarts
        let coldBefore = engine.coldStarts
        var g = WorkGate(deadline: .none)
        let hot = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &g)
        #expect(engine.hotStarts - hotBefore == (held ? 1 : 0), "\(name)")
        #expect(engine.coldStarts - coldBefore == (held ? 0 : 1), "\(name)")
        var fresh = strategy.makeEngine(for: lp, context: SolveContext())
        let cold = try await fresh.run(
            method: method, warmStart: .incremental(parent: parent, changes: [change]), cutoff: nil,
            iterationLimit: 10_000, gate: &g)
        let line = "\(name): held \(held), hot \(hot.status) \(hot.objective), cold \(cold.status) \(cold.objective)"
        #expect(hot.status == cold.status, "\(name): hot \(hot.status), cold \(cold.status)")
        guard hot.status == .optimal, cold.status == .optimal else { return (held, line) }
        #expect(
            Swift.abs(hot.objective - cold.objective) <= 1e-9 * Swift.max(1, Swift.abs(cold.objective)),
            "\(name): hot \(hot.objective), cold \(cold.objective)")
        var check = strategy.makeEngine(for: lp, context: SolveContext())
        let loaded = try await check.run(
            method: .dual, warmStart: .incremental(parent: hot.basis, changes: [change]), cutoff: nil,
            iterationLimit: 0, gate: &g)
        #expect(loaded.primalFeasible && loaded.dualFeasible, "\(name): the hot child's basis is not optimal")
        return (held, line)
    }

    /// Confirmation (point 2 of the brief). One engine is taken through the ways a run can end:
    /// optimal after the refinement, an iteration limit, a cutoff, crossed bounds on a hot start
    /// (whose basic values are not recomputed), a stop, a numerical failure, a cost perturbation
    /// left by a limit, primal pivots, a second opinion from the all-logical basis; and, on a
    /// small model whose all-logical basis is neither primal nor dual feasible, dual phase 1
    /// stopped by its budget (the ±1e6 boxes then go on and come off) and a stop at the first
    /// check of the gate, inside phase 1 with its boxes up. After each, the child from the basis
    /// that run returned is solved on the engine and on a fresh one: same status, objective to
    /// 1e-9; the basis the engine returns is optimal for the child on a fresh factorization; and
    /// each start counts once, hot exactly when the engine held the parent's basic set. The hot
    /// path is asserted to be taken after nearly every ending, so the test is not vacuous.
    @Test(arguments: bothMethods)
    func aHotChildAfterEveryEndingEqualsTheChildSolvedCold(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        let strategy = Simplex(method)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var log: [String] = []
        var hotChildren = 0
        func note(_ result: (held: Bool, line: String)) {
            log.append(result.line)
            if result.held { hotChildren += 1 }
        }

        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let column = try #require((0..<lp.n).first { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
        let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
        let up = BoundChange(column: Int32(column), lower: root.x[column].rounded(.up), upper: lp.xu[column])
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "optimal, refined", parent: root.basis, change: down))

        let limited = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil, iterationLimit: 1,
            gate: &gate)
        if method == .dual { #expect(limited.status == .iterationLimit) }
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "limit 1 (\(limited.status))", parent: limited.basis,
            change: down))

        if method == .dual {
            let cutoff = root.objective + 1e-9 * (1 + Swift.abs(root.objective))
            let cut = try await engine.run(
                method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: cutoff,
                iterationLimit: 10_000, gate: &gate)
            #expect(cut.status == .cutoff)
            note(try await Self.childAgainstCold(
                &engine, lp: lp, strategy: strategy, method: method, after: "cutoff", parent: cut.basis, change: up))
        }

        // Crossed bounds on a hot start: the run returns before any method.
        let current = engine.basis
        let heldForCrossed = engine.holdsBasicSet(of: current)
        #expect(heldForCrossed)
        let crossed = try await engine.run(
            method: method, warmStart: .incremental(parent: current, changes: [BoundChange(column: 0, lower: 2, upper: 1)]),
            cutoff: nil, iterationLimit: 10_000, gate: &gate)
        #expect(crossed.status == .infeasible)
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "crossed bounds, hot", parent: crossed.basis, change: down))

        let flag = StopFlag()
        flag.set()
        var stopping = WorkGate(deadline: .none, checkEvery: 1)
        stopping.stopFlag = flag
        let stopped = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [up]), cutoff: nil,
            iterationLimit: 10_000, gate: &stopping)
        if case .stopped = stopped.status {} else { Issue.record("not stopped: \(stopped.status)") }
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "stopped", parent: stopped.basis, change: up))

        engine.faults.failingResidualChecks = 3
        let failed = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        engine.faults.failingResidualChecks = 0
        if case .numericalFailure = failed.status {} else { Issue.record("no numerical failure: \(failed.status)") }
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "numerical failure", parent: failed.basis, change: down))

        engine.faults.costPerturbationAfter = 1
        let perturbed = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil, iterationLimit: 2,
            gate: &gate)
        engine.faults.costPerturbationAfter = nil
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "cost perturbation, limit 2 (\(perturbed.status))",
            parent: perturbed.basis, change: down))

        let primal = try await engine.run(
            method: .primal, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "primal pivots (\(primal.status))", parent: primal.basis,
            change: down))

        let allUp = (0..<lp.n).map { BoundChange(column: Int32($0), lower: lp.xu[$0], upper: lp.xu[$0]) }
        engine.faults.rejectedCertificates = 1
        let second = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: allUp), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        engine.faults.rejectedCertificates = 0
        #expect(second.status == .infeasible)
        note(try await Self.childAgainstCold(
            &engine, lp: lp, strategy: strategy, method: method, after: "second opinion", parent: second.basis, change: down))

        // minimize −x + 2y with x − y ≤ 1, x + y ≥ 2, x, y ≥ 0: the all-logical basis is primal
        // infeasible (row 2) and dual infeasible (x has no upper bound and d = −1). The child
        // asks x ≥ 1.8; its optimum is −0.2 at (1.8, 0.8).
        let small = denseLP(c: [-1, 2], rows: [[1, -1], [1, 1]], rl: [-.infinity, 2], ru: [1, .infinity])
        let atLeast = BoundChange(column: 0, lower: 1.8, upper: .infinity)
        var phaseOne = strategy.makeEngine(for: small, context: SolveContext())
        phaseOne.faults.phaseOneIterationLimit = 0
        let boxed = try await phaseOne.run(
            method: .dual, warmStart: .none, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        phaseOne.faults.phaseOneIterationLimit = nil
        #expect(boxed.status == .optimal)
        #expect(phaseOne.artificialBoundInstalls > 0, "the fallback inside the boxes did not run")
        note(try await Self.childAgainstCold(
            &phaseOne, lp: small, strategy: strategy, method: method, after: "dual phase 1 at its budget, boxes",
            parent: boxed.basis, change: atLeast))

        var inside = WorkGate(deadline: .none, checkEvery: 1)
        inside.stopFlag = flag
        let stoppedInside = try await phaseOne.run(
            method: .dual, warmStart: .crash(.slack), cutoff: nil, iterationLimit: 10_000, gate: &inside)
        if case .stopped = stoppedInside.status {} else { Issue.record("not stopped: \(stoppedInside.status)") }
        #expect(stoppedInside.phase1Iterations == 0)
        note(try await Self.childAgainstCold(
            &phaseOne, lp: small, strategy: strategy, method: method, after: "stopped in dual phase 1",
            parent: stoppedInside.basis, change: atLeast))

        #expect(log.count == (method == .dual ? 11 : 10), "\(log)")
        #expect(hotChildren >= log.count - 2, "\(log)")
    }
}
