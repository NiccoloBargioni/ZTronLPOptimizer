// Closing review of group PRE-16 (2026-12-14). The interior point takes the presolve's
// "infeasible" as its answer (`InteriorPoint.solve`, `case .infeasible`: `plain(.infeasible)`),
// where the simplex solves again without presolve. With the rule on bounds that cross of
// 2026-12-14 the presolve says "infeasible" on models that have a point within the
// tolerances; on them the interior point with its default options answers "infeasible"
// and both simplex methods answer "optimal". Findings as tests that fail on the code as it
// stands. Target: ZTronLPInteriorPointTests. Nothing is repaired.
//
// Later the same day, on the owner's word ("Yes, make the same pick as HiGHS there too"), a
// row against a bound that is not a fixed value is read as HiGHS reads it, in the column's
// units: the first test below passes since (F1, its first half). The other two are open.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

@Suite struct ReviewPRE16GroupInteriorPointFindingTests {
    static let inf = Double.infinity

    /// `coefficient·z ≥ asked` with 0 ≤ z ≤ 1, beside w ≥ 0 and `z + w ≥ 0`, costs 1.
    static func against(_ coefficient: Double, _ asked: Double) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, coefficient), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1, inf], rl: [asked, 0], ru: [inf, inf])
    }

    /// `1000·z ≥ 1000.000001`, z ≤ 1: the bound is missed by 1e-9. Measured: both simplex
    /// methods "optimal" at z = 1.000000001 (with presolve, after its second run, and
    /// without), the interior point without presolve "optimal", HiGHS 1.16.1 "optimal"
    /// with and without its presolve; the interior point with its default options
    /// "infeasible". The same for `2·z ≥ 2 + 1.5e-7` (7.5e-8) and for the model of the
    /// known exception, `1e6·z ≥ 1e6 + 0.05` (5e-8).
    @Test(arguments: [(1000.0, 1000.000001), (2.0, 2.00000015), (1e6, 1e6 + 0.05)])
    func theInteriorPointAnswersAsTheSimplexOnARowAgainstABound(_ coefficient: Double, _ asked: Double) async throws {
        let lp = Self.against(coefficient, asked)
        let simplex = try await Simplex().solve(lp)
        let interior = try await InteriorPoint().solve(lp)
        #expect(
            interior.status.hasSolution == simplex.status.hasSolution,
            "simplex: \(simplex.status); interior point: \(interior.status), \(interior.warnings)")
    }

    /// `z = 0.333333333` and `3e6·z = 1e6` on z ≥ 0: z = 1/3 misses one row by 3.3e-10 and
    /// the other by nothing. Measured: with the scaled row first the interior point answers
    /// "optimal" (z = 1/3); with the other row first, "infeasible". The simplex answers
    /// "optimal" in both orders.
    @Test func theInteriorPointAnswersTheSameInBothOrdersOfTwoRows() async throws {
        let first = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1), (1, 0, 3e6)]), c: [1], xl: [0], xu: [Self.inf],
            rl: [0.333333333, 1e6], ru: [0.333333333, 1e6])
        let second = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 3e6), (1, 0, 1)]), c: [1], xl: [0], xu: [Self.inf],
            rl: [1e6, 0.333333333], ru: [1e6, 0.333333333])
        let one = try await InteriorPoint().solve(first)
        let other = try await InteriorPoint().solve(second)
        #expect(one.status.hasSolution == other.status.hasSolution, "unscaled row first: \(one.status); scaled row first: \(other.status)")
        #expect(one.status.hasSolution, "\(one.status), \(one.warnings)")
    }

    /// `x + y = 1e8`, `x + y = 1e8 + 1`, x, y ≥ 0 (and an empty column that improves): no
    /// point. Before rule P8 was among the default rules the interior point's "infeasible"
    /// on this model came from its crossover, with a dual ray that proves it (the test
    /// `InfeasibleModelTests.anImprovingEmptyColumnDoesNotMakeAnInfeasibleModelUnbounded`
    /// asked for it until step PRE-16.6 changed the test). Now the presolve merges the two
    /// columns and says "infeasible" itself, and the interior point hands that on without
    /// a crossover: a caller that reads the certificate of an infeasible model gets none,
    /// where the simplex solves again without presolve to have one.
    @Test func anInfeasibleAnswerStillComesWithItsCertificate() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1, -1],
            xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf], rl: [1e8, 1e8 + 1], ru: [1e8, 1e8 + 1])
        let simplex = try await Simplex().solve(lp)
        #expect(simplex.status == .infeasible && simplex.dualRay != nil, "simplex: \(simplex.status)")
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .infeasible, "\(analysis.status)")
        let ray = analysis.crossover?.dualRay
        #expect(ray != nil, "no dual ray: \(analysis.warnings)")
        if let ray { #expect(lp.farkasCheck(ray).certifies || lp.farkasCheck(ray.map { -$0 }).certifies) }
    }
}
