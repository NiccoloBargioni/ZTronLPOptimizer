// Review of group PRE-21 (rule M1 among the default rules), finding 2 (medium): at large
// magnitudes M1's snap (at most max(1e-7, 1e-6, 2 ulp) in the column's units) is far below
// what the search's incumbent rule admits on a row (1e-7·min(1, max|a|) plus 2.2e-12 of the
// row's Σ|a·x|). A pure-integer model, every coefficient at least 1 in magnitude (outside the
// filed class "behind a coefficient below 1"), whose only integer point misses its equality
// row 2 by 4.997e-5 (exact arithmetic, Python fractions), less than one unit in the last
// place of the row's side (ulp(3.4866e11) = 2^-14 = 6.1e-5): the default search answers
// "infeasible" (M1: "column x3 has lower bound 632436089.0 above upper bound 632436088.0",
// from row 2 and its entry −3.255, i.e. 1.5e-5 in the column's units), the search without M1
// "optimal" at that point, objective −5037771691.157931. HiGHS 1.16.1 answers the same split:
// "Infeasible" with its presolve, "Optimal" −5037771691.16 without
// (`highs-review/s10119.lp`). In exact arithmetic the model has no integer point; the
// question is which answer the package wants where the data cannot say it more closely.
// Found by `BoundTighteningReviewProbeTests` (seed 119 of the mixed probe).
//
// Target: ZTronLPBranchAndBoundTests. Red on purpose; nothing repaired.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

@Suite("PRE-21 review finding: M1 refuses a point the incumbent rule admits at a large magnitude")
struct BoundTighteningLargeMagnitudeFindingTests {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity

    static let model = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 4, cols: 6, [
            (0, 2, 1.0), (0, 4, 94.0172558096537),
            (1, 0, -124.79486756652064), (1, 1, 1.0), (1, 2, -1.0), (1, 3, -1.0), (1, 4, -755.4905291702977),
            (1, 5, -58.587405869703105),
            (2, 1, -27.043057153156873), (2, 2, -3.2554853136968664), (2, 3, -198.9480354877345),
            (2, 4, -508.0928062602682), (2, 5, 1.0),
            (3, 5, -16.77154089606334),
        ]),
        c: [-1.1974401329229822, -0.8948864533180769, 2.3775587739500628, -4.025073518133183, -0.9854343176922882,
            -3.617365189719388],
        xl: [-763988906.0, 23222524.0, 632436088.0, 944573177.0, 312869679.0, 919228756.0],
        xu: [-763988904.0, 23222525.0, 632436091.0, 944573178.0, 312869682.0, 919228758.0],
        rl: [-inf, -inf, -348655478368.8474, -15416882707.63451],
        ru: [41090768101.418625, -127847318242.17401, -348655478368.8474, -15416882707.63451],
        integerColumns: [0, 1, 2, 3, 4, 5])

    @Test func theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude() async throws {
        let lp = Self.model
        let preWith = Presolve.run(lp, mode: .boundsOnly)
        let preWithout = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.boundTightening)))
        #expect(preWithout.outcome == .reduced)
        #expect(preWith.outcome == preWithout.outcome, "presolve with M1: \(preWith.outcome)")
        for method in [Simplex.Method.primal, .dual] {
            let with = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
            let without = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            #expect(without.status == .optimal, "\(method): without M1 \(without.status)")
            #expect(with.status == without.status, "\(method): with M1 \(with.status); without M1 \(without.status) \(without.primal ?? [])")
        }
    }
}
