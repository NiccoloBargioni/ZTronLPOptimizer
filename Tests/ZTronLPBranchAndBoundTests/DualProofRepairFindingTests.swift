import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the repair of §13.17 item 79 (a) leaves open, each as a test of what should hold.
/// Every test here fails as it stands.
@Suite struct DualProofRepairFindingTests {
    static let inf = Double.infinity

    /// **Not the repair's file.** `TreeSearch.keepProof` makes the row of a ray without saying
    /// with which tolerance the search takes a point: `DualProofRow.fromRay` then takes the
    /// default, 1e-7. A search whose engine has a larger `primalFeasibility` admits points that
    /// miss the pooled row by more than its constant was lowered. The change is one argument,
    /// `feasibility: feasibility`. (With a smaller tolerance the row is only looser than it
    /// has to be.)
    /// Here: the three rows z_i − z_(i+1) − 0.002x ≥ −0.001, x continuous, in a search at 1e-5.
    /// What should hold: the row's constant is −0.003 less three tolerances of 1e-5, and the
    /// point x = 0.504, which the rule admits at 1e-5, satisfies it.
    @Test func theSearchMakesItsRowsWithItsOwnTolerance() async throws {
        let s = 1e-3
        let lp = NodePropagationTests.problem(
            c: [-1, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1, 1000, 1000, 1000], integers: [1, 2, 3],
            rows: [
                ([(1, 1), (2, -1), (0, -2 * s)], -s, Self.inf), ([(2, 1), (3, -1), (0, -2 * s)], -s, Self.inf),
                ([(3, 1), (1, -1), (0, -2 * s)], -s, Self.inf),
            ])
        let (tolerance, point) = (1e-5, [0.504, 0, 0, 0])
        #expect(IncumbentRule.admits(point, on: lp, feasibility: tolerance), "the premise: the rule admits the point")
        let rig = try await NodePropagationTests.rig(lp)
        let search = TreeSearch(
            engine: Simplex(.dual), lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: tolerance, nodeIterationLimit: 1_000,
            tree: rig.tree, sink: EventSink(nil), deadline: .none, rootState: rig.search.rootState,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1,
            options: SearchOptions(dualProofs: true))
        await search.keepProof(ray: [1, 1, 1], node: 1, changes: [BoundChange(column: 0, lower: 0.6, upper: 1)])
        let row = await rig.tree.proofPool.rows.first
        #expect(row != nil, "the premise: the ray passes the check and the row is kept")
        let miss = row.map { $0.constant - $0.activity(at: point) } ?? 0
        #expect(miss <= 0, "the point misses the row by \(miss): constant \(row?.constant ?? .nan)")
    }

    /// **The rule's allowance for rounding, in a column that cancels.** The rule lets a point
    /// miss a row by 2.2e-12·Σ|a·x| beyond the tolerance. What a column that cancels in the
    /// sum of the rows adds to that no number of the pooled row shows, so `fromRay` takes it
    /// from the constant for values up to `dualProofCancelledReach` = 1e6; a column that has
    /// larger values is paid for as if they were 1e6. Here: z1 − z2 − 0.002x ≥ −0.001 and
    /// z2 − z1 − 0.002x ≥ −0.001 with z1 = z2 = 1e8 and x = 0.7. Each row is missed by 4e-4, the
    /// rule allows 4.4e-4 there, and the row of the matrix keeps the point; the sum
    /// −0.004x ≥ −0.002 puts x ≤ 0.505.
    /// What should hold (the promise of `LinearPropagator`): no point the incumbent rule
    /// admits is excluded. The price of paying in full is 4.4e-12 of the largest bound for each
    /// unit that cancels, and nothing can be paid for a column without a bound. In exact
    /// arithmetic the point is not feasible.
    @Test func aColumnThatCancelsIsPaidForWhateverItsValues() {
        let (s, large) = (1e-3, 1e8)
        let lp = NodePropagationTests.problem(
            c: [-1, 0, 0], xl: [0, 0, 0], xu: [1, large, large], integers: [1, 2],
            rows: [
                ([(1, 1), (2, -1), (0, -2 * s)], -s, Self.inf), ([(2, 1), (1, -1), (0, -2 * s)], -s, Self.inf),
            ])
        let point = [0.7, large, large]
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "the premise: the rule admits the point")
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent && propagator.upper[0] >= 0.7, "the premise: the matrix keeps it")
        guard let row = DualProofRow.fromRay([1, 1], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 3) else {
            Issue.record("no row")
            return
        }
        let holds = propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
        #expect(holds && propagator.upper[0] >= point[0], "the pooled row puts x ≤ \(propagator.upper[0])")
    }
}
