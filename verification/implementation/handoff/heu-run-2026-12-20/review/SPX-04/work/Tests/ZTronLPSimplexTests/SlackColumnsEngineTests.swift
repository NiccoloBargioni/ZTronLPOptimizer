// Rule P5 (slack column singletons, PRE-10) through an engine: confirmations of the step
// review of PRE-10.4 (2026-12-12), kept as tests. The reviewer wrote them as measurements
// that print; the session gave them assertions on what was measured. The rule is switched
// on by its option here, so the tests do not depend on the default rules. The reduced
// problem is solved by the simplex without presolve, the pair is expanded by `expandPrimal`
// and `expandDual` and judged on the problem as given.
// Report: verification/implementation/handoff/review-pre10/PRE-10.4/report.md.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct SlackColumnsEngineTests {
    // MARK: Random small problems with slacks of every shape

    struct Rng {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state >> 11
        }
        mutating func pick<T>(_ xs: [T]) -> T { xs[Int(next() % UInt64(xs.count))] }
        mutating func unit() -> Double { Double(next() % 1_000_001) / 1_000_000 }
    }

    static func violation(_ lp: CompiledLP, x: [Double], y: [Double], tolerance: Double = 1e-9) -> (Double, String) {
        let d = lp.reducedCosts(forDuals: y)
        let activity = lp.rowActivity(x)
        let feasibility = lp.maxViolation(at: x)
        var worst = max(feasibility.bounds, feasibility.rows)
        var why = "feasibility"
        for j in 0..<lp.n {
            var v = 0.0
            if d[j] > tolerance { v = min(abs(x[j] - lp.xl[j]), abs(d[j])) }
            if d[j] < -tolerance { v = min(abs(lp.xu[j] - x[j]), abs(d[j])) }
            if v > worst { worst = v; why = "column \(j): d \(d[j]) x \(x[j]) in [\(lp.xl[j]), \(lp.xu[j])]" }
        }
        for i in 0..<lp.m {
            var v = 0.0
            if y[i] > tolerance { v = min(abs(activity[i] - lp.rl[i]), abs(y[i])) }
            if y[i] < -tolerance { v = min(abs(lp.ru[i] - activity[i]), abs(y[i])) }
            if v > worst { worst = v; why = "row \(i): y \(y[i]) activity \(activity[i]) in [\(lp.rl[i]), \(lp.ru[i])]" }
        }
        return (worst, why)
    }

    static func instance(_ seed: UInt64) -> CompiledLP {
        var rng = Rng(state: seed &* 2654435761 &+ 17)
        let k = 2 + Int(rng.next() % 3)
        let m = 1 + Int(rng.next() % 3)
        var rows: [[Double]] = Array(repeating: [], count: m)
        var c: [Double] = []
        var xl: [Double] = [], xu: [Double] = []
        var x0: [Double] = []
        for _ in 0..<k {
            c.append(rng.pick([-2, -1, 0.5, 1, 3]))
            xl.append(-5); xu.append(5)
            x0.append(rng.unit() * 6 - 3)
        }
        for i in 0..<m {
            rows[i] = (0..<k).map { _ in rng.pick([0, 1, -1, 2, 0.5]) }
        }
        // Slacks: 0, 1 or 2 per row.
        var slackOf: [Int] = []
        for i in 0..<m {
            let count = rng.pick([0, 1, 1, 2])
            for _ in 0..<count { slackOf.append(i) }
        }
        var slackA: [Double] = []
        for i in slackOf {
            _ = i
            let a = rng.pick([1.0, -1.0, 2.5, -0.1, 3.0, -7.0])
            slackA.append(a)
            let shape = rng.next() % 5
            switch shape {
            case 0: xl.append(0); xu.append(rng.pick([1, 4, 10]))
            case 1: xl.append(rng.pick([0, -2, 1])); xu.append(.infinity)
            case 2: xl.append(-.infinity); xu.append(rng.pick([0, 3]))
            case 3: xl.append(-.infinity); xu.append(.infinity)
            default: let v = rng.pick([0.0, 2.0]); xl.append(v); xu.append(v)
            }
            let lo = xl.last!, hi = xu.last!
            let s0 = lo.isFinite ? (hi.isFinite ? (lo + hi) / 2 : lo + 1) : (hi.isFinite ? hi - 1 : 0)
            x0.append(s0)
            c.append(0)
        }
        let n = k + slackOf.count
        var dense = rows.map { $0 + Array(repeating: 0.0, count: slackOf.count) }
        for (t, i) in slackOf.enumerated() { dense[i][k + t] = slackA[t] }
        var rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var act = 0.0
            for j in 0..<n { act += dense[i][j] * x0[j] }
            switch rng.next() % 4 {
            case 0: rl.append(act); ru.append(act)
            case 1: rl.append(act - 1); ru.append(act + 2)
            case 2: rl.append(act - 1); ru.append(.infinity)
            default: rl.append(-.infinity); ru.append(act + 1)
            }
        }
        return denseLP(c: c, rows: dense, rl: rl, ru: ru, xl: xl, xu: xu)
    }

    /// 3,000 random small problems: both signs of the slack's entry, |a| in {0.1, 1, 2.5, 3,
    /// 7}, slacks with one or two infinite bounds (so a widened row can be left free), fixed
    /// slacks, none to two slacks in a row, equations, ranges and one-sided rows; presolved
    /// with P5 alone, beside v0.1, beside the default rules, and with the default rules
    /// alone. Measured at the review: no run of the 3,000 per rule set misses feasibility,
    /// complementarity or the optimum of the problem solved whole by more than 1e-7 (worst
    /// 8.9e-15). The same run on a dual postsolve that zeroes the dual of a slack's row when
    /// a later rule removed the row: 87 and 86 runs miss, worst 5.48.
    @Test func randomProblemsWithSlacksComeBackOptimalThroughTheSimplex() async throws {
        let sets: [(String, Presolve.Options)] = [
            ("P5", Presolve.Options(rules: [.slackColumns])),
            ("v01+P5", Presolve.Options(rules: Presolve.Options.Rules.v01.union(.slackColumns))),
            ("all+P5", Presolve.Options(rules: Presolve.Options.Rules.all.union(.slackColumns))),
            ("all", Presolve.Options(rules: Presolve.Options.Rules.all)),
        ]
        var worst: [String: (Double, String)] = [:]
        var bad: [String: Int] = [:]
        var runs: [String: Int] = [:]
        for seed in UInt64(0)..<3000 {
            let lp = Self.instance(seed)
            let whole = try await Simplex(.dual, presolve: false).solve(lp)
            guard whole.status == .optimal, let optimum = whole.objectiveValue else { continue }
            for (name, options) in sets {
                let pre = Presolve.run(lp, options: options)
                var xr: [Double] = [], yr: [Double] = []
                switch pre.outcome {
                case .reduced:
                    let analysis = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                    guard analysis.status == .optimal, let p = analysis.primal, let q = analysis.dual else {
                        bad[name, default: 0] += 1
                        continue
                    }
                    xr = p; yr = q
                case .solved: break
                default:
                    bad[name, default: 0] += 1
                    continue
                }
                runs[name, default: 0] += 1
                let x = pre.expandPrimal(xr)
                let y = pre.expandDual(yr)
                var (v, why) = Self.violation(lp, x: x, y: y)
                let gap = abs(lp.objective(at: x) - optimum)
                if gap > v { v = gap; why = "objective \(lp.objective(at: x)) vs \(optimum)" }
                if v > (worst[name]?.0 ?? -1) { worst[name] = (v, "seed \(seed): \(why)") }
                if v > 1e-7 {
                    bad[name, default: 0] += 1
                }
            }
        }
        for (name, _) in sets {
            let summary =
                "\(name): runs \(runs[name] ?? 0), bad \(bad[name] ?? 0), worst \(worst[name].map { "\($0.0) \($0.1)" } ?? "-")"
            #expect((runs[name] ?? 0) >= 2_900, "\(summary)")
            #expect((bad[name] ?? 0) == 0, "\(summary)")
        }
    }

    // MARK: The planted family through the engine

    static func plantedBase(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    /// The planted family (80 minimization seeds), the reduced problem solved by the primal
    /// and by the dual simplex: for every planted slack with a reduced cost above 1e-9, the
    /// size of the reduced cost times the distance of the slack from the bound its sign
    /// asks. Measured at the review: 197 to 200 such slacks per run, 28 to 37 of them off
    /// their bound, worst distance 7.1e-15, worst product 2.0e-14, never larger than the
    /// reduced row's own error |y_i|·|r − w|. The author had measured known pairs only.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSimplexPairOfAPlantedSlackIsComplementary(_ method: Simplex.Method) async throws {
        let sets: [(String, Presolve.Options)] = [
            ("P5", Presolve.Options(rules: [.slackColumns])),
            ("all+P5", Presolve.Options(rules: Presolve.Options.Rules.all.union(.slackColumns))),
        ]
        for (name, options) in sets {
            var worstProduct = 0.0, worstDistance = 0.0, worstReducedRow = 0.0, worstRatio = 0.0
            var withDual = 0, slacks = 0, notOptimal = 0, offBound = 0
            for seed in UInt64(0)..<100 where seed % 5 != 4 {
                let planted = InstanceGenerator.planted(Self.plantedBase(seed), columns: 4, seed: seed, kinds: [.slack])
                let lp = planted.lp
                let pre = Presolve.run(lp, options: options)
                guard case .reduced = pre.outcome else { continue }
                let analysis = try await Simplex(method, presolve: false).solve(pre.reduced)
                guard analysis.status == .optimal, let xr = analysis.primal, let yr = analysis.dual else {
                    notOptimal += 1
                    continue
                }
                let x = pre.expandPrimal(xr)
                let y = pre.expandDual(yr)
                let d = lp.reducedCosts(forDuals: y)
                let removed = Set(0..<lp.n).subtracting(pre.columnOrigin.map { Int($0) })
                let act = lp.rowActivity(x)
                for column in planted.plantedColumns where column.kind == .slack && removed.contains(column.index) {
                    let j = column.index
                    let i = column.row!
                    slacks += 1
                    var distance = 0.0
                    if d[j] > 1e-9 { distance = x[j] - lp.xl[j] } else if d[j] < -1e-9 { distance = lp.xu[j] - x[j] } else { continue }
                    withDual += 1
                    if distance != 0 { offBound += 1 }
                    let product = abs(d[j]) * distance
                    worstDistance = max(worstDistance, distance)
                    worstProduct = max(worstProduct, product)
                    // The original row's activity without the slack, against the widened bound the
                    // slack's bound supplies: the reduced row's own complementarity error.
                    let r = act[i] - lp.a.values[lp.a.colStart[j]] * x[j]
                    let a = lp.a.values[lp.a.colStart[j]]
                    let supplied = d[j] < 0 ? lp.xu[j] : lp.xl[j]
                    let w = (y[i] > 0 ? lp.rl[i] : lp.ru[i]) - a * supplied
                    let reducedRow = abs(y[i]) * abs(r - w)
                    worstReducedRow = max(worstReducedRow, reducedRow)
                    if reducedRow > 0 { worstRatio = max(worstRatio, product / reducedRow) }
                }
            }
            let summary =
                "\(method) \(name): slacks \(slacks), |d| > 1e-9 \(withDual), off their bound \(offBound), worst distance \(worstDistance), worst |d|·distance \(worstProduct), worst reduced row \(worstReducedRow), worst ratio \(worstRatio), not optimal \(notOptimal)"
            #expect(notOptimal == 0, "\(summary)")
            #expect(withDual >= 150, "\(summary)")
            #expect(worstProduct <= 1e-9, "\(summary)")
        }
    }

    // MARK: Beside a singleton row and a forcing row

    /// A slack whose bound a singleton row made before P5 took it and whose own row then
    /// becomes a singleton row; and a widened row that is forcing. Neither rule's dual
    /// postsolve reads the slack's column, and neither needs to: any dual of the sign the
    /// side allows leaves d_s = −a·y on the bound that supplied that side. Measured at the
    /// review: y = [1, 1], d_s = 0; y = −2, d_s = 2 with s on its lower bound; violation 0.
    @Test func aSlackBesideASingletonOrAForcingRowComesBackOptimal() async throws {
        let models: [(String, CompiledLP)] = [
            // r1 makes s ≥ 1; then s is a slack of r0; then r0 is a singleton row in x.
            ("singleton bound", denseLP(c: [1, 0], rows: [[1, -1], [0, 1]], rl: [2, 1], ru: [10, 100], xl: [-20, 0], xu: [20, 10])),
            ("singleton bound, a = 2.5, max", denseLP(c: [-1, 0, 0], rows: [[1, 2.5, 1], [0, 1, 0]], rl: [-30, -inf], ru: [4, 3], xl: [-20, -10, 0], xu: [20, 10, 1])),
            // forcing: x + y + s ≤ 1 with x, y ≥ 0... widened ru − a·xl = 1 − 1 = 0 = min activity of x + y.
            ("forcing", denseLP(c: [-1, -2, 0], rows: [[1, 1, 1], [1, -1, 0]], rl: [-inf, -5], ru: [1, 5], xl: [0, 0, 1], xu: [3, 3, 4])),
        ]
        for (name, lp) in models {
            let whole = try await Simplex(.dual, presolve: false).solve(lp)
            for rules in [Presolve.Options.Rules.v01.union(.slackColumns), Presolve.Options.Rules.all.union(.slackColumns)] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                var xr: [Double] = [], yr: [Double] = []
                if case .reduced = pre.outcome {
                    let analysis = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                    xr = analysis.primal ?? []; yr = analysis.dual ?? []
                }
                let x = pre.expandPrimal(xr)
                let y = pre.expandDual(yr)
                let d = lp.reducedCosts(forDuals: y)
                let (v, why) = Self.violation(lp, x: x, y: y)
                #expect(v <= 1e-9, "\(name): \(pre.outcome), x \(x), y \(y), d \(d), \(why)")
                #expect(abs(lp.objective(at: x) - (whole.objectiveValue ?? .nan)) <= 1e-9, "\(name)")
            }
        }
    }
}
