import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.3 (the node hot start, specification v0.2 §5.11) found: each
/// test asserts what should hold and fails on the code as it stands.
@Suite struct HotStartReviewFindingTests3 {
    /// Finding 1 (low). Seen in `nonbasicStatus` (`Sources/ZTronLPSimplex/SimplexEngine.swift`,
    /// line 473), which both starts from `.incremental` call before the bound changes are
    /// applied (the hot path, `keepFactorization(takingStatusesOf:)`, `SimplexEngine+Driver.swift`
    /// line 96; the cold one, `loadBasis`, line 159): a parent status that the column's working
    /// bounds do not allow (`.fixed` on a column the child leaves boxed) is replaced by the bound
    /// nearest the value `x[j]` the engine holds from its previous run. So the same start from
    /// the same parent, on two engines with different histories, puts the column on different
    /// bounds, and a run of the primal method stopped at once returns a different basis and
    /// point. Input: the relaxation of `randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)`,
    /// solved with the dual method; then a run that makes no pivot with a column c (column 0)
    /// that is nonbasic at its lower bound fixed at its upper bound 3, whose basis marks c
    /// `.fixed`; then `.incremental(parent: that basis, changes: [])`, which leaves c in [0, 3],
    /// as CP-SAT's relaxation does when a domain widens again. The engine that ran (a hot start,
    /// x[c] = 3) puts c at its upper bound; a fresh engine (a cold start, x[c] = 0) at its lower
    /// bound. The dual method hides it where the reduced cost of c is not zero: its start flips
    /// c to the bound that reduced cost asks for, on both engines. Both paths alike, before this
    /// step too; not reachable from branch and bound, whose children keep every bound of their
    /// parent.
    @Test func aStartFromTheSameParentPlacesEveryColumnAlikeOnEveryEngine() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        let strategy = Simplex(.dual)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let c = try #require((0..<lp.n).first {
            root.basis.status[$0] == .atLower && lp.xl[$0] < lp.xu[$0] && lp.xu[$0] < .infinity
        })
        let fix = BoundChange(column: Int32(c), lower: lp.xu[c], upper: lp.xu[c])
        let fixed = try await engine.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [fix]), cutoff: nil,
            iterationLimit: 0, gate: &gate)
        #expect(fixed.basis.status[c] == .fixed)
        let held = engine.holdsBasicSet(of: fixed.basis)
        #expect(held)

        // The start itself, on the engine that ran (hot) and on a fresh one (cold).
        engine.prepare(.incremental(parent: fixed.basis, changes: []))
        #expect(engine.hotStarts == 2)
        var fresh = strategy.makeEngine(for: lp, context: SolveContext())
        fresh.prepare(.incremental(parent: fixed.basis, changes: []))
        #expect(fresh.coldStarts == 1)
        let hotStatus = engine.status[c]
        let coldStatus = fresh.status[c]
        #expect(hotStatus == coldStatus, "column \(c): \(hotStatus) on the engine that ran, \(coldStatus) on a fresh one")

        // A run that stops at once, by the primal method, which flips nothing at its start.
        var hotEngine = strategy.makeEngine(for: lp, context: SolveContext())
        _ = try await hotEngine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        _ = try await hotEngine.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [fix]), cutoff: nil,
            iterationLimit: 0, gate: &gate)
        let hot = try await hotEngine.run(
            method: .primal, warmStart: .incremental(parent: fixed.basis, changes: []), cutoff: nil,
            iterationLimit: 0, gate: &gate)
        #expect(hotEngine.hotStarts == 2)
        var coldEngine = strategy.makeEngine(for: lp, context: SolveContext())
        let cold = try await coldEngine.run(
            method: .primal, warmStart: .incremental(parent: fixed.basis, changes: []), cutoff: nil,
            iterationLimit: 0, gate: &gate)
        #expect(coldEngine.coldStarts == 1)
        #expect(hot.basis == cold.basis, "column \(c): \(hot.basis.status[c]) hot, \(cold.basis.status[c]) cold")
        #expect(hot.x == cold.x)
    }

    /// Finding 2 (low, a sentence). The doc comment of `keepFactorization(takingStatusesOf:)`
    /// (`Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, lines 89 to 91) says of the kept
    /// dual steepest-edge weights: "They are the squared norms of the rows of B⁻¹ in the
    /// engine's order". They are not, in general: every start that is not hot sets them to 1
    /// whatever basis it loads (`loadBasis`, line 163), and the dual loop updates them from
    /// there (`SimplexEngine+Dual.swift`, lines 644 to 656, clipped at 1e-4); they are the norms
    /// only from the all-logical basis on. Input: the relaxation of `randomMILP(rows: 8,
    /// columns: 14, seed: 11, upper: 3)`, its root solved; on a fresh engine the child with the
    /// first fractional column rounded down, a cold start from the root's basis, to its optimum
    /// by the dual method alone; then the hot start of its own child. The weights the hot start
    /// keeps are compared with ‖(B⁻ᵀe_k)‖² from the engine's factorization.
    @Test func theWeightsAHotStartKeepsAreTheSquaredRowNormsOfTheInverse() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        let strategy = Simplex(.dual, perturbation: .off)
        var engine = strategy.makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let column = try #require((0..<lp.n).first { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
        let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))

        var cold = strategy.makeEngine(for: lp, context: SolveContext())
        let child = try await cold.run(
            method: .dual, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(child.status == .optimal)
        #expect(child.finalMethod == .dual)
        #expect(cold.coldStarts == 1)
        let stale = cold.dualWeightsStale
        #expect(!stale)
        cold.prepare(.incremental(parent: child.basis, changes: [down]))
        #expect(cold.hotStarts == 1)

        /// The largest relative distance of a weight from ‖B⁻ᵀe_k‖² on `engine`'s factorization.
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
        // The measure itself: the root's engine began from the all-logical basis, where 1 is
        // exact, and the dual method alone pivoted, so its weights are the norms.
        let rootStale = engine.dualWeightsStale
        #expect(!rootStale)
        let control = misfit(engine)
        #expect(control <= 1e-6, "the measure is wrong: the root's weights miss by \(control)")
        let worst = misfit(cold)
        #expect(worst <= 1e-6, "a kept weight misses the squared row norm by \(worst), relative")
    }
}
