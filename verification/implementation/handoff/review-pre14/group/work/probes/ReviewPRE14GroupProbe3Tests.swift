// Third probe of the closing review of group PRE-14 (2026-12-14). Measures and prints.

import Foundation
import Testing
import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE14GroupProbe3Tests {
    typealias P = PRE14GroupProbe

    static func report(_ name: String, _ lp: CompiledLP) async throws -> String {
        var text = ""
        for (rules, options) in [("default", Presolve.Options()), ("without P7", P.withoutP7)] {
            let pre = Presolve.run(lp, options: options)
            let route = try await P.route(lp, pre)
            text += "PROBE3 \(name) \(rules): \(pre.outcome) P7 fired \(pre.statistics.fired(.duplicateRows)); route \(route.status) \(route.point as Any) violation \(route.point.map { lp.maxViolation(at: $0) } as Any)\n"
        }
        for (solve, method) in [("dual", Simplex.Method.dual), ("primal", .primal)] {
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp)
                text += "PROBE3 \(name) \(solve)\(presolve ? "" : ", no presolve"): \(answer.status) \(answer.primal as Any) objective \(answer.objectiveValue as Any) violation \(answer.primal.map { lp.maxViolation(at: $0) } as Any) dual \(answer.dual as Any) warnings \(answer.warnings.count)\n"
            }
        }
        for presolve in [true, false] {
            let answer = try await InteriorPoint(presolve: presolve).solve(lp)
            text += "PROBE3 \(name) interior\(presolve ? "" : ", no presolve"): \(answer.status) \(answer.primal as Any) violation \(answer.primal.map { lp.maxViolation(at: $0) } as Any) warnings \(answer.warnings.count)\n"
        }
        return text
    }

    @Test func theModelsByHand() async throws {
        setlinebuf(stdout)
        let inf = P.inf
        // M4: an end moved into a row of a larger scale.
        let m4 = P.lp(
            [[1_048_576, 1_048_576], [1, 1], [512, 512 * (1 + 0x1p-30)]], rl: [524_288, 1 + 5e-10, -inf], ru: [inf, inf, 512],
            c: [1, 1], xl: [0, 0], xu: [inf, inf])
        print(try await Self.report("m4", m4))
        // The same with the small row first: the kept row is the one of scale 1.
        let m4Swapped = P.lp(
            [[1, 1], [1_048_576, 1_048_576], [512, 512 * (1 + 0x1p-30)]], rl: [1 + 5e-10, 524_288, -inf], ru: [inf, inf, 512],
            c: [1, 1], xl: [0, 0], xu: [inf, inf])
        print(try await Self.report("m4 swapped", m4Swapped))
        // Three rows in two orders: an equation and two rows 9e-8 either side of it.
        let abc = P.lp([[1, 1], [1, 1], [1, 1]], rl: [1, 1 + 9e-8, -inf], ru: [1, inf, 1 - 9e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        print(try await Self.report("A B C", abc))
        let bac = P.lp([[1, 1], [1, 1], [1, 1]], rl: [1 + 9e-8, 1, -inf], ru: [inf, 1, 1 - 9e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        print(try await Self.report("B A C", bac))
        let bc = P.lp([[1, 1], [1, 1]], rl: [1 + 9e-8, -inf], ru: [inf, 1 - 9e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        print(try await Self.report("B C", bc))
        // A gap a point within 1e-7 of both rows bridges, on two scales.
        let bridge = P.lp([[1, 1], [0.5, 0.5]], rl: [-inf, 1.25e-7], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        print(try await Self.report("bridge 0.5", bridge))
        // A moved-out end: a near multiple whose end binds.
        let near = P.lp(
            [[1, 1], [2, 2 * (1 + 5e-11)], [1, -1]], rl: [0, 3, -inf], ru: [10, inf, 1], c: [1, 1.5], xl: [0, 0], xu: [4, 4])
        print(try await Self.report("near multiple binds", near))
        let nearNegative = P.lp(
            [[1, 1], [-2, -2 * (1 + 5e-11)], [1, -1]], rl: [0, -inf, -inf], ru: [10, -3, 1], c: [1, 1.5], xl: [0, 0], xu: [4, 4])
        print(try await Self.report("near multiple binds, negative", nearNegative))
        // A moved end that binds, with a row beside it.
        let moved = P.lp(
            [[1, 1], [3, 3], [1, -1]], rl: [-inf, 3 + 2.4e-7, -inf], ru: [1, inf, 0.5], c: [1, 2], xl: [0, 0], xu: [4, 4])
        print(try await Self.report("moved end binds", moved))
    }

    /// The families once more: where the three default solves differ from the solve without
    /// presolve, and whether the default rules without P7 differ too. Then the duals.
    @Test func theFamiliesOnceMore() async throws {
        setlinebuf(stdout)
        var counts: [String: Int] = [:]
        var examples: [String: [String]] = [:]
        func note(_ key: String, _ seed: UInt64, _ text: String) {
            counts[key, default: 0] += 1
            if examples[key, default: []].count < 12 { examples[key, default: []].append("seed \(seed): \(text)") }
        }
        for seed in UInt64(0)..<3000 {
            let f = P.family(seed)
            let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
            let pre = Presolve.run(lp)
            let fired = pre.statistics.fired(.duplicateRows)
            var p7Verdict = false
            if case .infeasible(let reason) = pre.outcome, reason.contains("multiples of one another") { p7Verdict = true }
            guard fired > 0 || p7Verdict else { continue }
            counts["models where P7 fired or gave the verdict", default: 0] += 1
            let off = try await Simplex(.dual, presolve: false).solve(lp)
            let on = try await Simplex(.dual).solve(lp)
            let without = try await P.route(lp, Presolve.run(lp, options: P.withoutP7))
            let offViolation = off.primal.map { lp.maxViolation(at: $0) }
            let healthy = "\(off.status)" == "optimal" && Swift.max(offViolation!.rows, offViolation!.bounds) <= 1e-7
            if "\(on.status)" != "\(off.status)" {
                let key = "dual default \(on.status), no presolve \(off.status)" + (healthy ? " (its point within 1e-7)" : "") + ", rules without P7 \(without.status)"
                note(key, seed, "fired \(fired) verdict \(p7Verdict) off violation \(offViolation as Any)")
            }
            if !on.warnings.isEmpty && off.warnings.isEmpty { counts["dual default warns where no presolve does not", default: 0] += 1 }
            // The duals of the default solve on the model as given.
            guard "\(on.status)" == "optimal", "\(off.status)" == "optimal", let x = on.primal, let y = on.dual, fired > 0 else { continue }
            counts["optimal both ways with P7 fired", default: 0] += 1
            func worst(_ x: [Double], _ y: [Double]) -> (cost: Double, slack: Double) {
                var cost = 0.0
                var slack = 0.0
                for j in 0..<lp.n {
                    var d = lp.c[j]
                    for i in 0..<lp.m { d -= f.rows[i][j] * y[i] }
                    let scale = Swift.max(1, Swift.abs(lp.c[j]))
                    if d > 1e-6 * scale && x[j] - lp.xl[j] > 1e-6 * Swift.max(1, Swift.abs(x[j])) { cost = Swift.max(cost, Swift.abs(d)) }
                    if d < -1e-6 * scale && lp.xu[j] - x[j] > 1e-6 * Swift.max(1, Swift.abs(x[j])) { cost = Swift.max(cost, Swift.abs(d)) }
                }
                for i in 0..<lp.m {
                    var activity = 0.0
                    for j in 0..<lp.n { activity += f.rows[i][j] * x[j] }
                    let size = Swift.max(1, f.rows[i].map { Swift.abs($0) }.max() ?? 1) * 1e-5
                    if y[i] > 1e-7 && Swift.abs(activity - lp.rl[i]) > size { slack = Swift.max(slack, Swift.abs(activity - lp.rl[i])) }
                    if y[i] < -1e-7 && Swift.abs(activity - lp.ru[i]) > size { slack = Swift.max(slack, Swift.abs(activity - lp.ru[i])) }
                }
                return (cost, slack)
            }
            let withRule = worst(x, y)
            if withRule.cost > 0 || withRule.slack > 0 {
                let reference = off.dual.map { worst(off.primal!, $0) }
                note((reference.map { $0.cost > 0 || $0.slack > 0 } ?? false) ? "duals off, and off without presolve too" : "duals off with the default rules only", seed,
                    "\(withRule), x \(x) y \(y); no presolve \(reference as Any) y \(off.dual as Any)")
            }
            if let objective = on.objectiveValue, let reference = off.objectiveValue, Swift.abs(objective - reference) > 1e-6 * Swift.max(1, Swift.abs(reference)) {
                note("objective differs from no presolve by more than 1e-6", seed, "\(objective) vs \(reference); rules without P7 \(without.objective as Any)")
            }
        }
        for key in counts.keys.sorted() {
            print("PROBE3 families: \(key): \(counts[key]!)")
            for example in examples[key] ?? [] { print("PROBE3 families:     \(example)") }
        }
    }
}
