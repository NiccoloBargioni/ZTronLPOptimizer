import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.1 found (specification v0.2 §5.11): each test asserts what
/// should hold, or what a sentence of the specification says, and fails on the code as it
/// stands.
@Suite struct HotStartReviewFindingTests {
    /// Specification v0.2 §5.11, first paragraph: "Every node LP and every strong-branching
    /// probe starts with `loadBasis(parent)` and a refactorization". What happens instead: a
    /// child solved on the engine that has just solved its parent starts with no
    /// refactorization, because `loadBasis` (`Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`,
    /// lines 88 to 96) keeps the factorization, `head` and the DSE weights when
    /// `basis.basic == head`, which holds for the basis the engine has just returned. Input: the
    /// relaxation of `randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)`, solved with the
    /// dual method; then `.incremental(parent: root.basis, changes:)` with the first fractional
    /// column's upper bound rounded down, and an iteration limit of 1, so that the count is that
    /// of the start (a run that goes on to optimality refactors once at its end, to verify it).
    /// The child makes its pivot and 0 refactorizations; the same child on an engine that has
    /// not just solved its parent makes 1.
    @Test func aChildSolvedRightAfterItsParentStartsWithARefactorization() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let fractional = try #require((0..<lp.n).first { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
        let down = BoundChange(column: Int32(fractional), lower: 0, upper: root.x[fractional].rounded(.down))
        let child = try await engine.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 1, gate: &gate)
        #expect(child.status == .iterationLimit)
        #expect(child.iterations == 1)
        #expect(child.refactorizations >= 1, "the child made \(child.iterations) pivot and no refactorization")

        var cold = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        let coldChild = try await cold.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 1, gate: &gate)
        #expect(coldChild.refactorizations >= 1)
    }
}
