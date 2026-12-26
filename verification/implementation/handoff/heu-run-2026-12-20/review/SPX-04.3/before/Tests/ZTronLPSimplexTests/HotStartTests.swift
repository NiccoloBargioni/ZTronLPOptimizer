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
        _ engine: inout SimplexEngine, method: Simplex.Method, parent: Basis, changes: [BoundChange]
    ) async throws -> (outcome: SimplexOutcome, held: Bool) {
        let held = engine.holdsBasicSet(of: parent)
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: changes), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        return (outcome, held)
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

    /// The node starts of an engine are counted over its life, every one of them as a cold
    /// start, whether or not the engine held the parent's basic set when the node began; a
    /// start that is not a node's is not counted.
    @Test(arguments: bothMethods)
    func everyIncrementalStartIsCountedCold(_ method: Simplex.Method) async throws {
        let lp = Self.model(seed: 11)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        // The root's start is not a node's.
        #expect(engine.coldStarts == 0)
        #expect(engine.hotStarts == 0)
        guard let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else {
            Issue.record("the root has no fractional column to branch on")
            return
        }
        let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
        let up = BoundChange(column: Int32(column), lower: root.x[column].rounded(.up), upper: lp.xu[column])

        // Five node starts: a child right after its parent, its sibling, the child again from
        // its own basis, once more right after that, and the root's bounds again.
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

        #expect(engine.coldStarts == 5)
        #expect(engine.hotStarts == 0)

        // No other kind of start is counted, and no run resets the counts.
        let others: [WarmStart] = [.basis(root.basis), .crash(.triangular), .crash(.slack), .primalPoint(root.x), .none]
        for start in others {
            _ = try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        }
        #expect(engine.coldStarts == 5)
        #expect(engine.hotStarts == 0)
    }
}
