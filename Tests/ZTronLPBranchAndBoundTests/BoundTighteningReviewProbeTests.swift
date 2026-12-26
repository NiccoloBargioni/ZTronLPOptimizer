// Review of group PRE-21 (rule M1 among the default rules): probes by the reviewer.
// Target: ZTronLPBranchAndBoundTests.
//
// 1. `m1KeepsEveryExactIntegerPointOnFractionalData`: pure-integer models with dyadic
//    fractional data (k·2^e, k < 2^10, e in -10...10: from 2^-10 to about 1e6), both signs,
//    equality rows, column offsets up to 1e5, so that every row sum is exact in doubles:
//    every integer point of the box that satisfies the rows exactly is inside the bounds the
//    default `.boundsOnly` presolve leaves, and the presolve does not answer "infeasible"
//    where such a point exists (brief item 2: the rounding of the activity, of the
//    difference and of the quotient behind v).
// 2. `theDefaultSearchAnswersAsWithoutM1OnMixedModels`: mixed-integer models with continuous
//    columns (some with one infinite end), fractional data: `BranchAndBound` with the default
//    rules and with `.all.subtracting(.boundTightening)` give the same status, and objectives
//    within the gap, with primal and dual node engines, but on the two models pinned
//    below. Every coefficient at least 1 in magnitude there (the filed class of item 42,
//    "behind a coefficient below 1", is left out); offsets up to 1e9.

import Foundation
import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

enum PRE21ReviewModels {
    static let inf = Double.infinity

    /// A model built around an integer point `x0` that satisfies every row exactly in the
    /// rows' arithmetic (the sides are set from its activity with a slack of 0 on equality
    /// rows and on rows whose slack draw is 0).
    static func model(seed: UInt64, mixed: Bool, dyadic: Bool = false, minimumCoefficient: Double = 0) -> (lp: CompiledLP, anchor: [Double]) {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 17)
        let m = rng.integer(in: 2...4)
        let n = rng.integer(in: 4...6)
        let offsetScale = dyadic ? [0.0, 10, 1e3, 1e5][rng.integer(in: 0...3)] : [0.0, 0.0, 10, 1e4, 1e6, 1e9][rng.integer(in: 0...5)]
        let coefficientSpan = [1.0, 3, 6][rng.integer(in: 0...2)]   // decades either side of 1
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 0, count: n)
        var integer: [Int32] = []
        var anchor = [Double](repeating: 0, count: n)
        for j in 0..<n {
            let isInteger = !mixed || rng.chance(0.6)
            let base = (rng.uniform(in: -1...1) * offsetScale).rounded()
            let width = Double(rng.integer(in: 1...3))
            if isInteger {
                integer.append(Int32(j))
                xl[j] = base
                xu[j] = base + width
                anchor[j] = base + Double(rng.integer(in: 0...Int(width)))
            } else {
                xl[j] = base
                xu[j] = rng.chance(0.3) ? inf : base + width * rng.uniform(in: 0.5...2)
                anchor[j] = xl[j] + rng.uniform(in: 0...1) * (xu[j].isFinite ? xu[j] - xl[j] : width)
                if rng.chance(0.2) { swap(&xl[j], &xu[j]); xl[j] = -inf; xu[j] = base; anchor[j] = base - rng.uniform(in: 0...width) }
            }
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        var activity = [Double](repeating: 0, count: m)
        for i in 0..<m {
            var any = 0
            for j in 0..<n where rng.chance(0.6) || (any == 0 && j == n - 1) || (any == 1 && j == n - 1) {
                var magnitude = pow(10, rng.uniform(in: -coefficientSpan...coefficientSpan))
                if dyadic {
                    // k·2^e with k < 2^10 and e in -10...10: every product and every sum of the
                    // row is exact in doubles at offsets up to 1e5.
                    magnitude = Double(rng.integer(in: 1...1023)) * pow(2, Double(rng.integer(in: -10...10)))
                }
                magnitude = Swift.max(magnitude, minimumCoefficient)
                let v = rng.chance(0.5) ? magnitude : -magnitude
                entries.append((i, j, v))
                activity[i] += v * anchor[j]
                any += 1
            }
        }
        var rl = [Double](repeating: -inf, count: m)
        var ru = [Double](repeating: inf, count: m)
        for i in 0..<m {
            let scale = Swift.max(1, abs(activity[i]))
            let slack = rng.chance(0.4) ? 0 : rng.uniform(in: 0...0.5) * scale
            switch rng.integer(in: 0...2) {
            case 0: ru[i] = activity[i] + slack
            case 1: rl[i] = activity[i] - slack
            default: rl[i] = activity[i]; ru[i] = activity[i]
            }
        }
        let c = (0..<n).map { _ in rng.uniform(in: -5...5) }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integer)
        return (lp, anchor)
    }

    /// Every row satisfied to `relative` of max(1, Σ|terms|, |side|), and the bounds exactly.
    static func nearlyExact(_ x: [Double], _ lp: CompiledLP, relative: Double = 1e-12) -> Bool {
        for j in 0..<lp.n where x[j] < lp.xl[j] || x[j] > lp.xu[j] { return false }
        var act = [Double](repeating: 0, count: lp.m)
        var mag = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                act[Int(lp.a.rowIndex[k])] += lp.a.values[k] * x[j]
                mag[Int(lp.a.rowIndex[k])] += abs(lp.a.values[k] * x[j])
            }
        }
        for i in 0..<lp.m {
            let tol = relative * Swift.max(1, mag[i], abs(lp.rl[i].isFinite ? lp.rl[i] : 0), abs(lp.ru[i].isFinite ? lp.ru[i] : 0))
            if lp.rl[i].isFinite && act[i] < lp.rl[i] - tol { return false }
            if lp.ru[i].isFinite && act[i] > lp.ru[i] + tol { return false }
        }
        return true
    }
}

@Suite("PRE-21 review: probes of M1 among the default rules")
struct BoundTighteningReviewProbeTests {
    typealias Rules = Presolve.Options.Rules

    /// Dyadic fractional data (k·2^e, k < 2^10, e in -10...10, both signs), offsets up to
    /// 1e5, equality rows: every row sum is exact in doubles, so a point that passes with a
    /// tolerance of 0 satisfies the model exactly.
    ///
    /// (Brought up to date in PRE-22.5, 2026-12-20: the runs are without `.dominatedColumns`.
    /// Since then P4 fixes through the bounds in this mode, M2 of §7.3, and a dominated
    /// column fixed so keeps the optimum and not every point: `fix_lower_drops_points` in
    /// `verification/lean/BoundRulesAsBounds.lean`. P2 and P3 keep every point and stay in.)
    @Test func m1KeepsEveryExactIntegerPointOnFractionalData() {
        var cut = 0, infeasibleWrongly = 0, points = 0, fired = 0, models = 0
        let rules = Rules.all.subtracting(.dominatedColumns)
        for seed in 0..<UInt64(1500) {
            let (lp, _) = PRE21ReviewModels.model(seed: seed, mixed: false, dyadic: true)
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules))
            let preWithout = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules.subtracting(.boundTightening)))
            if pre.statistics.fired(.boundTightening) > 0 { fired += 1 }
            models += 1
            // The box, odometer.
            var digit = [Int](repeating: 0, count: lp.n)
            let count = (0..<lp.n).map { Int(lp.xu[$0] - lp.xl[$0]) + 1 }
            var any = false
            outer: while true {
                let x = (0..<lp.n).map { lp.xl[$0] + Double(digit[$0]) }
                if PRE21ReviewModels.nearlyExact(x, lp, relative: 0) {
                    points += 1
                    any = true
                    if pre.outcome == .reduced {
                        let r = pre.reduced
                        if let j = (0..<lp.n).first(where: { x[$0] < r.xl[$0] || x[$0] > r.xu[$0] }) {
                            cut += 1
                            let w = preWithout.reduced
                            let alsoWithout = preWithout.outcome != .reduced || (0..<lp.n).contains { x[$0] < w.xl[$0] || x[$0] > w.xu[$0] }
                            Issue.record("seed \(seed): point \(x) cut off at column \(j): [\(r.xl[j]), \(r.xu[j])]; also without M1: \(alsoWithout)")
                        }
                    }
                }
                var j = lp.n - 1
                while j >= 0 && digit[j] == count[j] - 1 { digit[j] = 0; j -= 1 }
                if j < 0 { break outer }
                digit[j] += 1
            }
            if any, case .infeasible(let reason) = pre.outcome {
                infeasibleWrongly += 1
                Issue.record("seed \(seed): presolve infeasible (\(reason)) with an exact point; without M1 \(preWithout.outcome)")
            }
        }
        print("PRE21-review exact points (dyadic): \(models) models, \(points) points, M1 fired on \(fired), \(cut) cut off, \(infeasibleWrongly) wrongly infeasible")
        #expect(cut == 0 && infeasibleWrongly == 0)
    }

    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultSearchAnswersAsWithoutM1OnMixedModels(_ method: Simplex.Method) async throws {
        var differ = 0, fired = 0, optimal = 0
        var differing: [UInt64] = []
        for seed in 0..<UInt64(300) {
            let (lp, _) = PRE21ReviewModels.model(seed: seed &+ 10_000, mixed: true, minimumCoefficient: 1)
            if Presolve.run(lp, mode: .boundsOnly).statistics.fired(.boundTightening) > 0 { fired += 1 }
            let with = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
            let without = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            let ow = with.primal.map { lp.objective(at: $0) }
            let oo = without.primal.map { lp.objective(at: $0) }
            if with.status == .optimal { optimal += 1 }
            var same = with.status == without.status
            // Two answers `.unbounded` agree: since group UNB-01 each carries a feasible point of
            // its own, and the objective at such a point is no answer to compare.
            if same, with.status != .unbounded, let a = ow, let b = oo, abs(a - b) > 1e-4 * Swift.max(1, abs(a), abs(b)) + 1e-6 { same = false }
            if !same {
                differ += 1
                differing.append(seed)
                print("PRE21-review mixed \(method) seed \(seed): with M1 \(with.status) \(ow ?? .nan); without \(without.status) \(oo ?? .nan)")
            }
        }
        print("PRE21-review mixed \(method): 300 models, M1 fired on \(fired), optimal with M1 \(optimal), differ \(differ)")
        // Measured: one model of 300 differs, with either node engine. On seed 191 M1 helps:
        // with it "optimal", without it a node LP hits its iteration limit (not M1's fault).
        // Until 2026-12-23 it was [119, 191]: seed 119 was finding 2
        // (`BoundTighteningLargeMagnitudeFindingTests`), "infeasible" with M1 for a model with a
        // point. The presolve does not take such ends for a proof any more
        // (`PresolveVerdict.swift`), and with M1 the answer is −5037771691.1579 as well, the best
        // of its integer points by enumeration and HiGHS's without presolve.
        // Read again on 2026-12-24, when it was [191]: with the two kits of that day in the
        // checkout (the engine's repair, specification v0.2 §13.17 item 86, and group TRE-03,
        // item 87; which of the two it was is not told apart) the node LP that hit its
        // iteration limit without M1 ends, and the search without M1 answers as with it
        // (6626623.0236 on seed 191; 277 of 300 optimal with M1 before and after). The old
        // line: #expect(differing == [191], "\(differing)")
        #expect(differing == [], "\(differing)")
    }
}
