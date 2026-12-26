import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the author of group TRE-02 found and did not repair (2026-12-22), each as a test of
/// what should hold. Every test here fails as it stands.
@Suite struct DualProofFindingTests {
    static let inf = Double.infinity

    /// **Not the group's file.** The comment on `SearchOptions.dualProofs` in
    /// `BranchAndBound.swift` says that no code stands behind the flag and that a search with
    /// it set does exactly what it does without it. From rows TRE-02.6 and TRE-02.7 on the
    /// flag keeps rows of infeasible node LPs and closes nodes by them
    /// (`DualProofTests.dualProofsOnTheModelOfTheFlagsTest`: fewer node LPs on that model).
    /// What should hold: the comment says what the flag does.
    @Test func theCommentOnTheDualProofsFlagSaysWhatTheFlagDoes() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/BranchAndBound.swift"),
            encoding: .utf8)
        #expect(!text.contains("/// Dual proofs (§8.9; group TRE-02). No code stands behind this flag yet"))
    }

    /// **Row TRE-02.8 as worded.** "Both options on … rows with `usesCutoff == false` hold at
    /// every enumerated feasible point": on models small enough to enumerate, the propagation
    /// of the node closes nearly every infeasible node before its LP, no ray is asked for, and
    /// with both options on the row's check looks at few rows or none. Here: the 25 models of
    /// the debug run of `DualProofTests.rayRowsHoldAtEveryFeasiblePoint`, whose pools hold no
    /// row at all. (The release run's 100 models: 7 rows on 6 models, against 116 rows on 54
    /// models with `dualProofs` alone.)
    /// What should hold: the models of the row's test leave rows in the pool with both
    /// options on (for one, a family in which a node's LP is infeasible by several rows
    /// together whatever the bounds: x + y ≤ 1, y + z ≤ 1, x + z ≤ 1, x + y + z ≥ 2s).
    @Test func withBothOptionsOnTheModelsOfTheRowsTestLeaveRowsToCheck() async throws {
        var rows = 0
        for seed in 101...125 {
            let lp =
                seed % 5 == 0
                ? DualProofTests.model(seed) : seed % 5 <= 2 ? DualProofTests.cycles(seed) : DualProofTests.packing(seed)
            let searched = try await DualProofTests.searched(
                lp, engine: Simplex(.dual), options: SearchOptions(nodePropagation: true, dualProofs: true))
            // The rows the finding is about: since group TRE-03 the pools also hold rows that
            // read the cutoff, which the check of row TRE-02.8 does not look at.
            rows += searched.pool.rows.filter { !$0.usesCutoff }.count
        }
        #expect(rows > 0, "\(rows) rows in the pools of 25 models")
    }

    /// **Row TRE-02.3 as worded** ("the dropping rule of CUT-03.4 with the global bounds";
    /// `verification/lean/DualProofs.lean`, `R4d_cutoff_bounds_fail`). The tree's global
    /// bounds hold only below their cutoff once an incumbent has tightened them
    /// (`tightenGlobal(_:below:)`, row TRE-01.4). A row of a ray cleaned at them is not valid
    /// at every feasible point. Here: x in [0, 4] and z a whole number in [0, 1e7], the row
    /// x + 5e-13·z ≥ 1, the objective z. With the incumbent (1, 0) no point is better, and
    /// "z ≤ 0 below the cutoff" is a bound the tree may hold. The term of z is dropped at it,
    /// the constant stays 1, and the feasible point (1 − 5e-6, 1e7) misses the row by 5e-6.
    /// The group does not do this: step 6 cleans at the bounds of the problem. What should
    /// hold, were the row built as worded: the cleaned row holds at every feasible point.
    @Test func aRowCleanedAtTheTreesGlobalBoundsHoldsAtEveryFeasiblePoint() async throws {
        let lp = NodePropagationTests.problem(
            c: [0, 1], xl: [0, 0], xu: [4, 1e7], integers: [1], rows: [([(0, 1), (1, 5e-13)], 1, Self.inf)])
        let feasible = [1 - 5e-6, 1e7]
        #expect(IncumbentRule.admits(feasible, on: lp, feasibility: 1e-9), "the premise: the point is feasible")
        let rig = try await NodePropagationTests.rig(lp)
        await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 0)
        let global = await rig.tree.globalBounds(ifNewerThan: -1)
        let row = DualProofRow.fromRay([1], lp: lp)
        #expect((row?.activity(at: feasible) ?? -Self.inf) >= (row?.constant ?? Self.inf), "the premise: the row holds there")
        let cleaned = row?.cleaned(globalLower: global?.lower ?? [], globalUpper: global?.upper ?? [], n: lp.n)
        let miss = (cleaned?.constant ?? Self.inf) - (cleaned?.activity(at: feasible) ?? -Self.inf)
        #expect(miss <= 1e-7, "missed by \(miss): \(String(describing: cleaned))")
    }

    /// **The group's own step 5, not repaired: it needs a decision.** `tightenExtra` keeps
    /// the points whose activity in the row is within one feasibility tolerance of the
    /// constant. A row of a ray is a sum of rows of the problem, and a point the incumbent
    /// rule admits may miss each of those by the tolerance: it misses the sum by up to
    /// Σ|y_i| times it, and the relaxation of step 3 (1e-9·(1 + |constant|)) does not pay
    /// for that. Here: the three rows of `DualProofTests.cycle` with 0.002 for the 2 and
    /// 0.001 for the 1, `z_i − z_(i+1) − 0.002x ≥ −0.001`, and x continuous. The unit of each
    /// row is 1 (the coefficients of the z_i), so x = 0.50004, which misses each row by 8e-8,
    /// is admitted at 1e-7. In the sum the z_i cancel: the row of the multipliers (1, 1, 1) is
    /// −0.006x ≥ −0.003, its unit 0.006 and its slack 6e-10, and cleaned it puts
    /// x ≤ 0.5000003.
    /// What should hold (the promise of `LinearPropagator`): no point the incumbent rule
    /// admits is excluded. One way: `fromRay` lowers the constant by Σ|y_i|·τ·u_i.
    @Test func aPooledRowKeepsEveryPointTheIncumbentRuleAdmits() {
        let s = 1e-3
        let lp = NodePropagationTests.problem(
            c: [-1, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1000, 1000, 1000], integers: [1, 2, 3],
            rows: [
                ([(1, 1), (2, -1), (0, -2 * s)], -s, Self.inf), ([(2, 1), (3, -1), (0, -2 * s)], -s, Self.inf),
                ([(3, 1), (1, -1), (0, -2 * s)], -s, Self.inf),
            ])
        let point = [0.50004, 0, 0, 0]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "the premise: the rule admits the point")
        var propagator = LinearPropagator(lp)
        _ = propagator.propagate(workLimit: .max)
        #expect(propagator.upper[0] >= point[0], "the premise: the rows of the matrix keep it")
        guard let row = DualProofRow.fromRay([1, 1, 1], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        else {
            Issue.record("no row")
            return
        }
        let holds = propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
        #expect(holds && propagator.upper[0] >= point[0], "the pooled row puts x ≤ \(propagator.upper[0])")
    }
}
