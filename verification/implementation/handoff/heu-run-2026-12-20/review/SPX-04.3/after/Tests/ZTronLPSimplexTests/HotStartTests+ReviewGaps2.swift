import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.2 found the step's own test does not see (specification
/// v0.2 §5.11, the counters `hotStarts` and `coldStarts`).
extension HotStartTests {
    /// A node start is counted however the node's run ends: one whose bounds cross (the run
    /// returns "infeasible" right after `prepare`, before any method runs) and one that ends at
    /// its iteration limit, as a strong-branching probe does. The step's own test has only
    /// nodes that end optimal, so a count taken after the crossed-bound check of `run` would
    /// pass it and miss every node that propagation or branching leaves with crossed bounds.
    ///
    /// Restated with the hot path of step SPX-04.3: each of the two starts counts once, in
    /// `hotStarts` on the engine that holds the parent's basic set (the one that solved the
    /// root) and in `coldStarts` on an engine that holds no factorization.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aNodeStartIsCountedHoweverItsRunEnds(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        // An engine that has not solved the root and holds no factorization.
        var other = Simplex(method).makeEngine(for: lp, context: SolveContext())

        // Column 0 with lower bound 2 above upper bound 1.
        let crossed = BoundChange(column: 0, lower: 2, upper: 1)
        let infeasible = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [crossed]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(infeasible.status == .infeasible)
        #expect(engine.hotStarts == 1)
        #expect(engine.coldStarts == 0)
        let infeasibleCold = try await other.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [crossed]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(infeasibleCold.status == .infeasible)
        #expect(other.coldStarts == 1)
        #expect(other.hotStarts == 0)

        // A probe-like start: a bound change that moves the point, one iteration allowed.
        let column = (0..<lp.n).first { root.x[$0] > lp.xl[$0] + 0.5 } ?? 0
        let tightened = BoundChange(column: Int32(column), lower: lp.xl[column], upper: lp.xl[column])
        _ = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [tightened]), cutoff: nil,
            iterationLimit: 1, gate: &gate)
        #expect(engine.hotStarts == 2)
        #expect(engine.coldStarts == 0)
        _ = try await other.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [tightened]), cutoff: nil,
            iterationLimit: 1, gate: &gate)
        #expect(other.coldStarts == 2)
        #expect(other.hotStarts == 0)
    }
}
