// Closing review of group PRE-16 (2026-12-14): the engines with their default options on
// small models that hold proportional columns (rule P8, among the default rules since
// PRE-16.6) and on models of the rule on bounds that cross. A measurement: it prints what
// each engine answers and passes. Target: ZTronLPBranchAndBoundTests (it has every engine).
//
// The lines it printed on the reviewed state are in the review's report and in
// `logs/engines-measurement.log`.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

private let inf = Double.infinity

private func lp(
    _ m: Int, _ n: Int, _ entries: [(Int, Int, Double)], c: [Double], xl: [Double], xu: [Double], rl: [Double],
    ru: [Double], integers: [Int32] = []
) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integers)
}

/// The largest miss of a row or a bound by `x` on `problem`, as given.
private func miss(_ x: [Double]?, on problem: CompiledLP) -> Double {
    guard let x else { return .nan }
    var worst = 0.0
    for j in 0..<problem.n {
        worst = max(worst, problem.xl[j] - x[j], x[j] - problem.xu[j])
    }
    var activity = [Double](repeating: 0, count: problem.m)
    for j in 0..<problem.n {
        for p in problem.a.colStart[j]..<problem.a.colStart[j + 1] {
            activity[Int(problem.a.rowIndex[p])] += problem.a.values[p] * x[j]
        }
    }
    for i in 0..<problem.m {
        worst = max(worst, problem.rl[i] - activity[i], activity[i] - problem.ru[i])
    }
    return worst
}

@Suite struct ReviewPRE16GroupEngineMeasurementTests {
    static let models: [(name: String, lp: CompiledLP)] = [
        // The rule on bounds that cross.
        ("A first: z = 0.333333333, 3e6·z = 1e6",
            lp(2, 1, [(0, 0, 1), (1, 0, 3e6)], c: [1], xl: [0], xu: [inf], rl: [0.333333333, 1e6], ru: [0.333333333, 1e6])),
        ("B first: 3e6·z = 1e6, z = 0.333333333",
            lp(2, 1, [(0, 0, 3e6), (1, 0, 1)], c: [1], xl: [0], xu: [inf], rl: [1e6, 0.333333333], ru: [1e6, 0.333333333])),
        ("1000·z ≥ 1000.000001, z ≤ 1 (beside w)",
            lp(2, 2, [(0, 0, 1000), (1, 0, 1), (1, 1, 1)], c: [1, 1], xl: [0, 0], xu: [1, inf], rl: [1000.000001, 0], ru: [inf, inf])),
        ("2·z ≥ 2 + 1.5e-7, z ≤ 1 (beside w)",
            lp(2, 2, [(0, 0, 2), (1, 0, 1), (1, 1, 1)], c: [1, 1], xl: [0, 0], xu: [1, inf], rl: [2.00000015, 0], ru: [inf, inf])),
        ("1e6·z ≥ 1e6 + 0.05, z ≤ 1 (beside w)",
            lp(2, 2, [(0, 0, 1e6), (1, 0, 1), (1, 1, 1)], c: [1, 1], xl: [0, 0], xu: [1, inf], rl: [1e6 + 0.05, 0], ru: [inf, inf])),
        ("1e12·f + z = 1e12 + 3 units, f = 1, z ≤ 1e-9",
            lp(1, 2, [(0, 0, 1e12), (0, 1, 1)], c: [0, 1], xl: [1, 0], xu: [1, 1e-9],
               rl: [1e12 + 3 * 0.0001220703125], ru: [1e12 + 3 * 0.0001220703125])),
        // Rule P8 on every solve.
        ("x⁺ − x⁻ free: min x⁺ − x⁻ + 2w, x⁺ − x⁻ + w ≥ 2, x⁺ − x⁻ − w ≥ −5 (optimum 2)",
            lp(2, 3, [(0, 0, 1), (0, 1, -1), (0, 2, 1), (1, 0, 1), (1, 1, -1), (1, 2, -1)], c: [1, -1, 2],
               xl: [0, 0, 0], xu: [inf, inf, inf], rl: [2, -5], ru: [inf, inf])),
        ("x⁺ − x⁻, the optimum at z = −3: min x⁺ − x⁻ + 2w, x⁺ − x⁻ + w ≥ −3, x⁺ − x⁻ − w ≥ −5 (optimum −3)",
            lp(2, 3, [(0, 0, 1), (0, 1, -1), (0, 2, 1), (1, 0, 1), (1, 1, -1), (1, 2, -1)], c: [1, -1, 2],
               xl: [0, 0, 0], xu: [inf, inf, inf], rl: [-3, -5], ru: [inf, inf])),
        ("three multiples a, 2a, −3a with costs 1, 2, −3 in boxes: min, a·(x + 2y − 3v) + w ≥ 4, … ≤ 9 (optimum 4 at w = 0)",
            lp(2, 4, [(0, 0, 1), (0, 1, 2), (0, 2, -3), (0, 3, 1), (1, 0, 2), (1, 1, 4), (1, 2, -6), (1, 3, -1)],
               c: [1, 2, -3, 3], xl: [0, 0, 0, 0], xu: [1, 1, 1, inf], rl: [4, -inf], ru: [inf, 18])),
        ("a merge and a domination in one call: columns a, a (cost 1, 1) and a (cost 3), min, x + y + v ≥ 2.5, boxes [0, 1] (optimum 3.5)",
            lp(1, 3, [(0, 0, 1), (0, 1, 1), (0, 2, 1)], c: [1, 1, 3], xl: [0, 0, 0], xu: [1, 1, 1], rl: [2.5], ru: [inf])),
        ("λ < 0 in boxes: min x − 2y + w, x − 2y + w ≥ −1.5, x − 2y − w ≤ 0.5, x in [0, 1], y in [0, 1] (optimum −1.5)",
            lp(2, 3, [(0, 0, 1), (0, 1, -2), (0, 2, 1), (1, 0, 1), (1, 1, -2), (1, 2, -1)], c: [1, -2, 1],
               xl: [0, 0, 0], xu: [1, 1, inf], rl: [-1.5, -inf], ru: [inf, 0.5])),
    ]

    @Test func theEnginesOnModelsOfTheRules() async throws {
        for model in Self.models {
            print("MEASURE \(model.name)")
            for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(.duplicateColumns)] {
                let pre = Presolve.run(model.lp, options: Presolve.Options(rules: rules))
                let label = rules == .all ? "default rules" : "without P8"
                print("MEASURE   presolve, \(label): \(pre.outcome), \(pre.reduced.m) rows, \(pre.reduced.n) columns")
            }
            for method in [Simplex.Method.dual, .primal] {
                for presolve in [true, false] {
                    let a = try await Simplex(method, presolve: presolve).solve(model.lp)
                    print(
                        "MEASURE   simplex \(method), presolve \(presolve): \(a.status), objective \(String(describing: a.objectiveValue)), "
                            + "x \(String(describing: a.primal)), miss \(miss(a.primal, on: model.lp)), iterations \(a.iterations), "
                            + "warnings \(a.warnings)")
                }
            }
            for presolve in [true, false] {
                let a = try await InteriorPoint(presolve: presolve).solve(model.lp)
                print(
                    "MEASURE   interior point, presolve \(presolve): \(a.status), objective \(String(describing: a.objectiveValue)), "
                        + "x \(String(describing: a.primal)), miss \(miss(a.primal, on: model.lp)), warnings \(a.warnings)")
            }
        }
    }

    /// Integer columns that are multiples of one another, beside continuous ones that are:
    /// the branch and bound with the simplex (root presolve of bounds only) and with the
    /// interior point at the root (the full presolve, so rule P8, on the relaxation).
    @Test func theBranchAndBoundThroughTheRule() async throws {
        // min −3i − 3k − x − y + 0·w:  i + k + x + y ≤ 3.5,  2i + 2k − x − y ≥ 0.5 … i, k integer in [0, 2],
        // x, y continuous in [0, 0.8].
        let model = lp(
            2, 4, [(0, 0, 1), (0, 1, 1), (0, 2, 1), (0, 3, 1), (1, 0, 2), (1, 1, 2), (1, 2, -1), (1, 3, -1)],
            c: [-3, -3, -1, -1], xl: [0, 0, 0, 0], xu: [2, 2, 0.8, 0.8], rl: [-inf, 0.5], ru: [3.5, inf],
            integers: [0, 1])
        let pre = Presolve.run(model)
        print("MEASURE mixed model, full presolve with the default rules: \(pre.outcome), \(pre.reduced.n) columns of 4, steps \(pre.statistics)")
        let simplex = try await BranchAndBound().solve(model)
        print("MEASURE   branch and bound, simplex: \(simplex.status), objective \(String(describing: simplex.objectiveValue)), x \(String(describing: simplex.primal)), miss \(miss(simplex.primal, on: model)), warnings \(simplex.warnings)")
        let interior = try await BranchAndBound(engine: InteriorPoint()).solve(model)
        print("MEASURE   branch and bound, interior point at the root: \(interior.status), objective \(String(describing: interior.objectiveValue)), x \(String(describing: interior.primal)), miss \(miss(interior.primal, on: model)), warnings \(interior.warnings)")
        #expect(simplex.status == .optimal)
        #expect(interior.status == .optimal)
        if let a = simplex.objectiveValue, let b = interior.objectiveValue { #expect(abs(a - b) <= 1e-6) }
    }
}
