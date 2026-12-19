import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// Reviewer's oracle for PRE-10.4: random small LPs with slacks of every shape (both signs,
/// |a| ≠ 1, one or two infinite bounds, fixed, two slacks in one row, equations, ranges,
/// one-sided rows), presolved with P5 alone, v0.1 + P5 and all + P5, the reduced problem
/// solved by the simplex, the pair expanded and judged on the problem as given.
@Suite struct ReviewPRE104Oracle {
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

    @Test func randomSlackLPs() async throws {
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
                        print("ORACLE \(name) seed \(seed): reduced status \(analysis.status)")
                        continue
                    }
                    xr = p; yr = q
                case .solved: break
                default:
                    bad[name, default: 0] += 1
                    print("ORACLE \(name) seed \(seed): outcome \(pre.outcome)")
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
                    if bad[name]! <= 6 { print("ORACLE BAD \(name) seed \(seed): \(v) \(why)") }
                }
            }
        }
        for (name, _) in sets {
            print("ORACLE \(name): runs \(runs[name] ?? 0), bad \(bad[name] ?? 0), worst \(worst[name].map { "\($0.0) \($0.1)" } ?? "-")")
        }
    }
}
