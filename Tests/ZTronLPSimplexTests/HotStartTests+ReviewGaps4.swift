import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.4 found the step's tests do not see (specification v0.2
/// §5.11, a `.primal` node engine on the factorization the engine holds).
extension HotStartTests {
    /// min x1 + 2·x2 subject to x1 + x2 ≥ 1, 0 ≤ x1, x2 ≤ 5. The optimum is x = (1, 0), x1
    /// basic, x2 and the row's logical nonbasic at their lower bounds.
    private static var oneRow: CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 2], xl: [0, 0], xu: [5, 5],
            rl: [1], ru: [.infinity])
    }

    /// One `.incremental` run of `engine`, and whether the engine held the parent's basic set.
    private static func reviewNode(
        _ engine: inout SimplexEngine, method: Simplex.Method, parent: Basis, changes: [BoundChange], iterationLimit: Int
    ) async throws -> (outcome: SimplexOutcome, held: Bool) {
        let held = engine.holdsBasicSet(of: parent)
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: method, warmStart: .incremental(parent: parent, changes: changes), cutoff: nil,
            iterationLimit: iterationLimit, gate: &gate)
        return (outcome, held)
    }

    /// A primal child whose bound change moves a nonbasic column, on a factorization with no
    /// update left in it: the start is already optimal, so the run makes no pivot and no
    /// verification refactors. The basic values must be those of the moved column, computed at
    /// the start of `runPrimal` (`SimplexEngine+Primal.swift`, the `computePrimals()` after
    /// `if !hasFactor { try refactorize() }`): x = (0.5, 0.5), objective 1.5, as the cold child.
    /// Without that recomputation the hot child is "optimal" at x = (1, 0.5), objective 2,
    /// above the child's optimum, and every test of step SPX-04.4 passes.
    @Test func aPrimalChildWhoseNonbasicColumnMovesIsSolvedAtTheMovedVertex() async throws {
        let lp = Self.oneRow
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        #expect(Swift.abs(root.objective - 1) <= 1e-12)
        #expect(root.basis.status[1] == .atLower)
        let updates = engine.factor.updatesSinceRefactor
        #expect(updates == 0)

        // x2 in [0.5, 5]: x2 stays nonbasic at its lower bound, which moves.
        let change = BoundChange(column: 1, lower: 0.5, upper: 5)
        let hot = try await Self.reviewNode(&engine, method: .primal, parent: root.basis, changes: [change], iterationLimit: 10_000)
        #expect(hot.held)
        var other = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let cold = try await Self.reviewNode(&other, method: .primal, parent: root.basis, changes: [change], iterationLimit: 10_000)
        #expect(!cold.held)

        #expect(hot.outcome.status == .optimal)
        #expect(hot.outcome.iterations == 0)
        #expect(Swift.abs(hot.outcome.objective - 1.5) <= 1e-12, "hot objective \(hot.outcome.objective)")
        #expect(Swift.abs(hot.outcome.x[0] - 0.5) <= 1e-12 && Swift.abs(hot.outcome.x[1] - 0.5) <= 1e-12, "hot x \(hot.outcome.x)")
        #expect(cold.outcome.status == .optimal)
        #expect(Swift.abs(cold.outcome.objective - hot.outcome.objective) <= 1e-12)
    }

    /// A primal child stopped at an iteration limit of 0 returns the point of its start: the
    /// basic values that go with the nonbasic ones the parent's statuses and the child's bounds
    /// give, as the same child started cold returns them. The parent is the root's basic set
    /// with every boxed nonbasic column said to sit on its other bound, so the nonbasic values
    /// move. Every test of step SPX-04.4 at limit 0 reads only the bound and the count.
    @Test func aPrimalChildAtLimitZeroReturnsThePointOfItsStart() async throws {
        var compared = 0
        for seed: UInt64 in [11, 12, 13, 14] {
            let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: seed, upper: 3)
            var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard root.status == .optimal,
                let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
            else { continue }
            let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
            var parent = root.basis
            for j in 0..<lp.n where parent.status[j] == .atLower || parent.status[j] == .atUpper {
                parent.status[j] = parent.status[j] == .atLower ? .atUpper : .atLower
            }
            let hot = try await Self.reviewNode(&engine, method: .primal, parent: parent, changes: [down], iterationLimit: 0)
            #expect(hot.held, "seed \(seed)")
            var other = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
            let cold = try await Self.reviewNode(&other, method: .primal, parent: parent, changes: [down], iterationLimit: 0)
            #expect(hot.outcome.status == .iterationLimit && cold.outcome.status == .iterationLimit, "seed \(seed)")
            #expect(hot.outcome.iterations == 0)
            let gap = zip(hot.outcome.x, cold.outcome.x).map { Swift.abs($0 - $1) / Swift.max(1, Swift.abs($1)) }.max() ?? 0
            #expect(gap <= 1e-9, "seed \(seed): the hot point differs from the cold one by \(gap)")
            #expect(hot.outcome.primalFeasible == cold.outcome.primalFeasible, "seed \(seed)")
            #expect(Swift.abs(hot.outcome.objective - cold.outcome.objective) <= 1e-9 * Swift.max(1, Swift.abs(cold.outcome.objective)))
            compared += 1
        }
        #expect(compared >= 3, "\(compared) seeds compared")
    }

    /// Confirmation: a primal child whose bound change opens an unbounded direction is
    /// unbounded hot as it is cold, with a ray that passes the check on the child's bounds.
    /// min −x1 subject to x1 − x2 ≤ 1, x1 ≥ 0, 0 ≤ x2 ≤ 5: the root is optimal at (6, 5); the
    /// child takes x2's upper bound away.
    @Test func aPrimalChildThatIsUnboundedIsUnboundedHotAsCold() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, -1)]), c: [-1, 0], xl: [0, 0],
            xu: [.infinity, 5], rl: [-.infinity], ru: [1])
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        #expect(Swift.abs(root.objective + 6) <= 1e-9)
        let open = BoundChange(column: 1, lower: 0, upper: .infinity)
        let hot = try await Self.reviewNode(&engine, method: .primal, parent: root.basis, changes: [open], iterationLimit: 10_000)
        #expect(hot.held)
        var other = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let cold = try await Self.reviewNode(&other, method: .primal, parent: root.basis, changes: [open], iterationLimit: 10_000)
        #expect(hot.outcome.status == .unbounded)
        #expect(cold.outcome.status == .unbounded)
        let verified = engine.unboundedIsVerified(hot.outcome)
        #expect(verified)
    }
}
