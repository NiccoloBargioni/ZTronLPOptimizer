// Closing review of group PRE-14 (2026-12-14), finding 2. Bare failing tests: red on
// purpose, nothing is repaired.
//
// With rule P7 among the default rules the three default solves answer "infeasible" on
// models that have a point within 1e-9 of every row and bound, where the same solves
// without presolve, and the default rules without rule P7, answer "optimal". Found by the
// review's generated families (3 of 3,000: seeds 699, 738, 2645); two are written out here.
//
// The merge writes the removed row's end into the kept row, which is the first of the two
// whatever its scale. With |λ| < 1 the kept row is the larger: an end the model let a point
// miss by the tolerance in the removed row's units is 1/|λ| times that in the kept row's.
//
// `scaleMillion` (seed 699): row 1, `x + 1e-4y + 0.003z ≥ 0.0010000003`, is 1e-6 times row 0
// and is merged into it: row 0 becomes `1e6x + 100y + 3000z ≥ 1000.0003`. Row 2 (a near
// multiple that is left: x has no upper bound) says `row 0 ≤ 1000 − …`. The model's point
// misses row 1 by 3.0e-10; the same miss is 3.0e-4 in the merged row.
//
// `scaleThousand` (seed 738): rows 2 and 3 (λ = 1000 and 0.3) are merged into row 0, which
// becomes `1000x + 1000y = 0.99999985`; row 1, `x + (1 + 5e-11)y = 0.000999999`, is left
// (y has no upper bound). The model's point misses row 1 by 8.5e-10.
//
// HiGHS 1.16.1 (`work/highs/run.txt`): seed 699 optimal with and without its presolve (with
// it, the reduced LP ends "non-optimal" and HiGHS solves the model again after the
// postsolve); seed 738 infeasible from its presolve, optimal without it.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

enum ReviewPRE14GroupMergedScaleModels {
    struct Model: Sendable, CustomStringConvertible {
        var name: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        var xl: [Double]
        var xu: [Double]
        var description: String { name }

        var lp: CompiledLP {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() {
                for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
            }
            return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
        }
    }

    static let inf = Double.infinity
    static let scaleMillion = Model(
        name: "seed 699, an end moved into a row a million times larger",
        rows: [[1_000_000, 100, 3000], [1, 0.0001, 0.003], [300.000000015, 0.03, 0.8999999999999999], [1, -1, 0]],
        rl: [500, 0.0010000003, -inf, -inf], ru: [inf, inf, 0.3, 3], c: [-1, 0.5, 0.5], xl: [0, -inf, 0], xu: [inf, inf, 10])
    static let scaleThousand = Model(
        name: "seed 738, an equation moved from a row of 300 into a row of 1000",
        rows: [[1000, 1000], [1, 1.00000000005], [1_000_000, 1_000_000], [300, 300], [1, -1]],
        rl: [0.9999997, 0.000999999, -inf, 0.299999955, -inf], ru: [1.2499997, 0.000999999, 1000.0000899999999, 0.299999955, 3],
        c: [0.5, -1], xl: [0, 0], xu: [10, inf])
    static let all = [scaleMillion, scaleThousand]
    static let withoutP7 = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))
}

@Suite struct ReviewPRE14GroupMergedScaleFindingTests {
    typealias Models = ReviewPRE14GroupMergedScaleModels

    /// The premise, which holds: without presolve the model is optimal at a point within
    /// 1e-9 of every row and bound, and the default rules without rule P7 leave a problem
    /// the dual simplex solves to the same value.
    static func premise(_ model: Models.Model) async throws -> Double {
        let lp = model.lp
        let off = try await Simplex(.dual, presolve: false).solve(lp)
        let point = try #require(off.primal)
        let violation = lp.maxViolation(at: point)
        try #require("\(off.status)" == "optimal" && violation.rows <= 1e-9 && violation.bounds <= 1e-9, "\(off.status) \(violation)")
        let pre = Presolve.run(lp, options: Models.withoutP7)
        try #require(pre.outcome == .reduced)
        let inner = try await Simplex(.dual, presolve: false).solve(pre.reduced)
        try #require("\(inner.status)" == "optimal")
        try #require(Presolve.run(lp).statistics.fired(.duplicateRows) >= 1)
        return try #require(off.objectiveValue)
    }

    @Test(arguments: Models.all)
    func theDualSimplexWithItsDefaultPresolveFindsThePoint(model: Models.Model) async throws {
        let objective = try await Self.premise(model)
        let answer = try await Simplex(.dual).solve(model.lp)
        #expect("\(answer.status)" == "optimal", "\(answer.status)")
        #expect(answer.objectiveValue.map { abs($0 - objective) <= 1e-6 } ?? false, "\(answer.objectiveValue as Any) against \(objective)")
    }

    @Test(arguments: Models.all)
    func thePrimalSimplexWithItsDefaultPresolveFindsThePoint(model: Models.Model) async throws {
        _ = try await Self.premise(model)
        let answer = try await Simplex(.primal).solve(model.lp)
        #expect("\(answer.status)" == "optimal", "\(answer.status)")
    }

    @Test(arguments: Models.all)
    func theInteriorPointWithItsDefaultPresolveFindsThePoint(model: Models.Model) async throws {
        _ = try await Self.premise(model)
        let off = try await InteriorPoint(presolve: false).solve(model.lp)
        try #require("\(off.status)" == "optimal")
        let answer = try await InteriorPoint().solve(model.lp)
        #expect("\(answer.status)" == "optimal", "\(answer.status)")
    }
}

/// The other direction, |λ| > 1 (seed 669 of the families): a point within the tolerance
/// of the merged row is |λ| times that from the removed row, which the rule's comment
/// states (`removed_lower_pos`). Here the presolve's own answer is such a point.
///
///     row 0:   3x + 1000y + 0.7z  in [999.99999995, 1001.99999995]
///     row 1:  −7 times row 0      = −7000.00000063         (row 0 = 1000.00000009)
///     row 2:  −1 times row 0      in [−1002.00000015, −1000.00000015]
///     row 3:   2 times row 0      ≥ 1999.999998
///     x in [0, 10], y in [−1, 1], z in [0, 10]; cost 0.5x + z
///
/// The point (0, 1 + 9e-11, 0) is within 6e-8 of every row and 9e-11 of y's bound. The
/// default presolve merges the three rows into `row 0 = 1000.00000009` and answers "solved"
/// at (0, 1, 0): row 0 is missed by 9e-8, inside the tolerance of the kept row, and row 1,
/// seven times row 0, by 6.3e-7. (Without rule P7 the dual simplex answers at
/// (0, 1 + 1.5e-10, 0), row 1 missed by 4.2e-7.)
@Suite struct ReviewPRE14GroupMergedScaleLooseFindingTests {
    @Test func thePresolvesOwnPointIsWithinTheToleranceOfARemovedRow() {
        let inf = Double.infinity
        let model = ReviewPRE14GroupMergedScaleModels.Model(
            name: "seed 669", rows: [[3, 1000, 0.7], [-21, -7000, -4.8999999999999995], [-3, -1000, -0.7], [6, 2000, 1.4]],
            rl: [999.99999995, -7000.00000063, -1002.00000015, 1999.999998],
            ru: [1001.99999995, -7000.00000063, -1000.00000015, inf], c: [0.5, 0, 1], xl: [0, -1, 0], xu: [10, 1, 10])
        let lp = model.lp
        // The premise, which holds.
        let near = lp.maxViolation(at: [0, 1.00000000009, 0])
        #expect(near.rows <= 6.1e-8 && near.bounds <= 1e-10, "\(near)")
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateRows) == 3, "\(pre.outcome)")
        guard pre.outcome == .solved else { return }
        // Red: 6.3e-7.
        let violation = lp.maxViolation(at: pre.expandPrimal([]))
        #expect(violation.rows <= 1e-7, "\(violation)")
    }
}
