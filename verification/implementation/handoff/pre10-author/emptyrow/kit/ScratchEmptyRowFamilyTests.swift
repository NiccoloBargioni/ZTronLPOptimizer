// SCRATCH, not part of the kit: the family of the closing review of group PRE-10
// (`review-pre10/group/work/GroupReviewBigRangeTests.swift`, its generator copied), run to
// count the problems that go from infeasible (the simplex without presolve) to optimal (the
// simplex with the default presolve), and what the presolve says of each.
import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct ScratchEmptyRowFamilyTests {
    typealias Generator = SlackColumnsBasisEngineTests.Generator

    static func model(_ seed: UInt64) -> CompiledLP {
        var g = Generator(seed &* 104729 &+ 17)
        let k = 1 + Int(g.next() % 3)
        var c: [Double] = [], xl: [Double] = [], xu: [Double] = []
        var rows: [[Double]] = [[]]
        var rl: [Double] = [0], ru: [Double] = [0]
        var pinned: [(Int, Double)] = []
        var sum = 0.0
        for j in 0..<k {
            let v: Double = g.pick([100, 4, -100, 1e10, -1e10, 7, 0.1, 1e8])
            let a: Double = g.pick([1, -1, 1, 2])
            rows[0].append(a)
            c.append(g.pick([1, 0, -1]))
            sum += a * v
            switch g.next() % 4 {
            case 0: xl.append(v); xu.append(v)
            case 1: xl.append(v); xu.append(.infinity); if c[j] < 0 { c[j] = 1 }
            case 2: xl.append(-.infinity); xu.append(v); if c[j] > 0 { c[j] = -1 }
            default: xl.append(-.infinity); xu.append(.infinity); pinned.append((j, v))
            }
        }
        let slacks = 1 + Int(g.next() % 2)
        var low = 0.0, high = 0.0
        for _ in 0..<slacks {
            let a: Double = g.pick([1, -1, 1e-3, 1e3])
            let lower: Double = g.pick([0, -1e10, -1e8, 0, 5])
            let upper: Double = lower + g.pick([1e10, 1, 1e8, 0, 3])
            rows[0].append(a); c.append(0); xl.append(lower); xu.append(upper)
            low += min(a * lower, a * upper); high += max(a * lower, a * upper)
        }
        let n = c.count
        let gap: Double = g.pick([0, 0, 5, -5, 200, -200, 1e-3, -1e-3, 3e3, -3e3])
        switch g.next() % 3 {
        case 0: rl[0] = sum + high + gap; ru[0] = .infinity
        case 1: rl[0] = -.infinity; ru[0] = sum + low + gap
        default: rl[0] = sum + high + gap; ru[0] = sum + high + gap + 1
        }
        for (j, v) in pinned {
            var row = [Double](repeating: 0, count: n); row[j] = 1
            rows.append(row); rl.append(v); ru.append(v)
        }
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
    }

    static func kind(_ s: SolveStatus) -> String {
        switch s {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        default: return "other"
        }
    }

    static func outcome(_ pre: Presolve) -> String {
        switch pre.outcome {
        case .infeasible(let reason):
            if reason.contains("has no variables left") { return "infeasible (empty row)" }
            if reason.contains("above upper bound") { return "infeasible (crossed bounds)" }
            return "infeasible (other)"
        case .solved: return "solved"
        case .reduced: return "reduced"
        }
    }

    @Test func family() async throws {
        var counts: [String: Int] = [:]
        var plainInfeasible = 0, toOptimal = 0, toOptimalWithoutP5Too = 0
        var worst = 0.0, smallest = Double.infinity
        var first: [String: String] = [:]
        var shapes: [String: Int] = [:]
        var worstRowOnly = 0.0
        for seed in UInt64(0)..<6000 {
            let lp = Self.model(seed)
            let with = try await Simplex(.dual).solve(lp)
            let without = try await Simplex(.dual, presolve: false).solve(lp)
            let kw = Self.kind(with.status), ko = Self.kind(without.status)
            guard ko == "infeasible" else { continue }
            plainInfeasible += 1
            let pre = Presolve.run(lp)
            let noP5 = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.slackColumns)))
            let key = "plain infeasible -> \(kw); default presolve: \(Self.outcome(pre)); presolve without P5: \(Self.outcome(noP5))"
            counts[key, default: 0] += 1
            if first[key] == nil { first[key] = "seed \(seed)" }
            if kw == "optimal" {
                toOptimal += 1
                if Self.outcome(noP5) == "solved" { toOptimalWithoutP5Too += 1 }
                if let x = with.primal {
                    let v = lp.maxViolation(at: x)
                    let shape = v.bounds > 0 ? "a column outside its bounds (by \(v.bounds > 1e-6 ? "more than 1e-6" : "at most 1e-6"))" : (v.rows > 1e-6 ? "columns in bounds, a row missed by more than 1e-6" : "columns in bounds, rows missed by at most 1e-6")
                    shapes["\(shape); presolve without P5: \(Self.outcome(noP5))", default: 0] += 1
                    if v.bounds == 0 { worstRowOnly = max(worstRowOnly, v.rows) }
                    worst = max(worst, max(v.bounds, v.rows)); smallest = min(smallest, max(v.bounds, v.rows))
                }
            }
        }
        var report = "FAMILY 6000 problems: infeasible without presolve \(plainInfeasible); of them optimal with the default presolve \(toOptimal) (the presolve without P5 solves \(toOptimalWithoutP5Too) of those); violation of those answers from \(smallest) to \(worst)\n"
        for key in counts.keys.sorted() { report += "FAMILY   \(counts[key]!)  \(key)  [first: \(first[key]!)]\n" }
        for key in shapes.keys.sorted() { report += "FAMILY still optimal: \(shapes[key]!)  \(key)\n" }
        report += "FAMILY still optimal with every column in bounds: largest row miss \(worstRowOnly)\n"
        Issue.record("\(report)")
    }
}
