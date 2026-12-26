import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Findings of the review of step SPX-04.4 (specification v0.2 §5.11, a `.primal` node engine
/// on the factorization the engine holds). Each test is bare and fails until its finding is
/// settled.
@Suite struct HotStartReviewFindingTests4 {
    /// The doc comment of `keepFactorization(takingStatusesOf:)` (`SimplexEngine+Driver.swift`,
    /// lines 85 to 87) says: "The basic values, the duals and the reduced costs are not
    /// touched: each method computes them at its start, from the nonbasic values and the costs
    /// as they are then." The primal method does not, when its start is primal infeasible:
    /// `runPrimal` (`SimplexEngine+Primal.swift` lines 713 to 715) computes the basic values,
    /// and the duals only in phase 2; the phase-1 duals come at line 774, after the limit test
    /// of line 729. A primal child stopped at an iteration limit of 0 whose start is in phase 1
    /// returns the multipliers and reduced costs the engine's earlier run left, and its checked
    /// bound is made from them. Input: the root of `randomMILP(rows: 8, columns: 14, seed: 11,
    /// upper: 3)` solved by the primal method, the child that rounds its first fractional
    /// column down, limit 0. What should hold, if the sentence were true: the same child
    /// started cold, from a state that `aHotStartPreparesWhatAColdStartPrepares` shows equal
    /// in statuses, values, bounds and costs, returns the same multipliers and the same bound.
    /// What happens: the hot child returns the root's `y` (bit for bit), the cold child a fresh
    /// engine's, and the two bounds differ. Both bounds are valid (`dualBound` holds for any
    /// multipliers), and branch and bound never runs a node at limit 0; the sentence is what
    /// is wrong.
    @Test func aPrimalChildStoppedAtItsStartReturnsTheMultipliersOfItsStart() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        guard let column = (0..<lp.n).first(where: { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else {
            Issue.record("the root has no fractional column")
            return
        }
        let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
        let start = WarmStart.incremental(parent: root.basis, changes: [down])
        let held = engine.holdsBasicSet(of: root.basis)
        #expect(held)
        let hot = try await engine.run(method: .primal, warmStart: start, cutoff: nil, iterationLimit: 0, gate: &gate)
        var other = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let cold = try await other.run(method: .primal, warmStart: start, cutoff: nil, iterationLimit: 0, gate: &gate)
        #expect(hot.status == .iterationLimit && cold.status == .iterationLimit)
        // The start is primal infeasible: the rounded column is basic and outside its new bound.
        #expect(!hot.primalFeasible)

        let carried = hot.y.map(\.bitPattern) == root.y.map(\.bitPattern)
        print("SPX-04.4 review: hot y carried from the root: \(carried); hot bound \(String(describing: hot.dualBound)), cold bound \(String(describing: cold.dualBound))")
        #expect(hot.y.map(\.bitPattern) == cold.y.map(\.bitPattern), "hot y \(hot.y), cold y \(cold.y)")
        #expect(hot.dualBound == cold.dualBound, "hot bound \(String(describing: hot.dualBound)), cold bound \(String(describing: cold.dualBound))")
    }
}
