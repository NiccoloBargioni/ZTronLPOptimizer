// Probe of the closing review of group PRE-14 (2026-12-14). Measures and prints; asserts nothing.

import Foundation
import Testing
import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

enum PRE14GroupProbe {
    static let inf = Double.infinity
    static let withoutP7 = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))

    static func lp(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double], integer: [Int32] = []
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: integer)
    }

    /// A family of parallel rows whose ends nearly meet, by seed.
    static func family(_ seed: UInt64) -> (rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) {
        var rng = SeededGenerator(seed: 0xC0FFEE &+ seed &* 7919)
        func pick<T>(_ pool: [T]) -> T { pool[rng.integer(in: 0...(pool.count - 1))] }
        let n = rng.integer(in: 2...3)
        let base = (0..<n).map { _ in pick([1.0, -2, 0.5, 3, 0.1, 0.7, 1000]) }
        let k = rng.integer(in: 2...4)
        let v = pick([0.0, 1, -5, 1000])
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for r in 0..<k {
            let lambda = r == 0 && rng.chance(0.5) ? 1.0 : pick([1.0, 2, -1, -7, 1000, 0.001, 3, 0.3, -0.5])
            var row = base.map { lambda * $0 }
            let j = rng.integer(in: 0...(n - 1))
            switch rng.integer(in: 0...9) {
            case 0: row[j] = row[j] * (1 + 0x1p-52)
            case 1: row[j] = row[j] * (1 + 5e-11)
            case 2: row[j] = row[j] * (1 - 9e-11)
            default: break
            }
            let o = pick([0.0, 0, 5e-8, -5e-8, 9e-8, -9e-8, 1.5e-7, -1.5e-7, 3e-7, -3e-7, 1e-6, -1e-6, 1e-3, -1e-3, 0.5, -0.5])
            var lower = -inf
            var upper = inf
            switch rng.integer(in: 0...3) {
            case 0: upper = v + o
            case 1: lower = v + o
            case 2: lower = v + o; upper = v + o
            default: lower = v + o; upper = v + o + pick([0.25, 1e-7, 2])
            }
            rows.append(row)
            if lambda > 0 { rl.append(lambda * lower); ru.append(lambda * upper) } else { rl.append(lambda * upper); ru.append(lambda * lower) }
        }
        if rng.chance(0.3) {
            var extra = [Double](repeating: 0, count: n)
            extra[0] = 1
            extra[1] = -1
            rows.append(extra)
            rl.append(-inf)
            ru.append(3)
        }
        var xl: [Double] = []
        var xu: [Double] = []
        var c: [Double] = []
        for _ in 0..<n {
            let pool: [(Double, Double)] = [(-1.0, 1.0), (0, inf), (0, 10), (-inf, inf), (-1e4, 1e4)]
            let bounds = pick(pool)
            xl.append(bounds.0)
            xu.append(bounds.1)
            c.append(pick([-1.0, 0, 1, 0.5]))
        }
        return (rows, rl, ru, c, xl, xu)
    }

    /// The point of a presolve followed by the dual simplex without presolve on what is left.
    static func route(_ lp: CompiledLP, _ pre: Presolve) async throws -> (status: String, point: [Double]?, objective: Double?) {
        switch pre.outcome {
        case .infeasible: return ("infeasible", nil, nil)
        case .solved:
            let x = pre.expandPrimal([])
            return ("optimal", x, zip(lp.c, x).reduce(0) { $0 + $1.0 * $1.1 })
        case .reduced:
            let answer = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            guard let point = answer.primal, "\(answer.status)" == "optimal" else { return ("\(answer.status)", nil, nil) }
            let x = pre.expandPrimal(point)
            return ("optimal", x, zip(lp.c, x).reduce(0) { $0 + $1.0 * $1.1 })
        }
    }
}

@Suite struct ReviewPRE14GroupProbeTests {
    typealias P = PRE14GroupProbe

    @Test func theRoundedChain() async throws {
        setlinebuf(stdout)
        let inf = P.inf
        for (name, bound) in [("free", inf), ("box 1e10", 1e10)] {
            let lp = P.lp(
                [[1, 1], [1, (1.0).nextUp], [2, 2]], rl: [-inf, -inf, 2 + 0x1p-19], ru: [100, 1, inf], c: [0, 0],
                xl: [-bound, -bound], xu: [bound, bound])
            let point = [0x1p32 + 1 + 0x1p-20, -0x1p32]
            let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            print("PROBE chain \(name): pairs \(workspace.duplicateRowPairs())")
            print("PROBE chain \(name): point \(point) violation \(lp.maxViolation(at: point)) rows \(point[0] + point[1]), \(point[0] + (1.0).nextUp * point[1]), \(2 * point[0] + 2 * point[1]) against 100, 1, \(2 + 0x1p-19)")
            let pre = Presolve.run(lp)
            let preNo = Presolve.run(lp, options: P.withoutP7)
            print("PROBE chain \(name): default \(pre.outcome), fired \(pre.statistics.fired(.duplicateRows)); without P7 \(preNo.outcome)")
            for (solve, presolve) in [("dual", true), ("dual, no presolve", false)] {
                let answer = try await Simplex(.dual, presolve: presolve).solve(lp)
                print("PROBE chain \(name): \(solve): \(answer.status) \(String(describing: answer.primal)) warnings \(answer.warnings)")
            }
            let interior = try await InteriorPoint().solve(lp)
            print("PROBE chain \(name): interior point: \(interior.status) warnings \(interior.warnings)")
        }
    }

    @Test func theFamilies() async throws {
        setlinebuf(stdout)
        var counts: [String: Int] = [:]
        var examples: [String: [String]] = [:]
        func note(_ key: String, _ seed: UInt64, _ text: String) {
            counts[key, default: 0] += 1
            if examples[key, default: []].count < 6 { examples[key, default: []].append("seed \(seed): \(text)") }
        }
        var worstWith = 0.0
        var worstWithout = 0.0
        for seed in UInt64(0)..<1500 {
            let f = P.family(seed)
            let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
            let pre = Presolve.run(lp)
            let preNo = Presolve.run(lp, options: P.withoutP7)
            let fired = pre.statistics.fired(.duplicateRows)
            let off = try await Simplex(.dual, presolve: false).solve(lp)
            let offStatus = "\(off.status)"
            let with = try await P.route(lp, pre)
            let without = try await P.route(lp, preNo)
            counts["models", default: 0] += 1
            if fired > 0 { counts["P7 fired", default: 0] += 1 }
            var p7Verdict = false
            if case .infeasible(let reason) = pre.outcome, reason.contains("multiples of one another") {
                p7Verdict = true
                counts["P7 verdict", default: 0] += 1
            }
            if with.status == "infeasible" && offStatus == "optimal" {
                note(p7Verdict ? "a: P7 says infeasible, no presolve optimal" : "a': presolve (not P7) infeasible, no presolve optimal", seed,
                    "\(pre.outcome); without P7 \(without.status); off point \(String(describing: off.primal)) violation \(off.primal.map { lp.maxViolation(at: $0) } as Any)")
            }
            if with.status == "optimal" && offStatus == "infeasible" {
                note(without.status == "optimal" ? "c': optimal with and without P7, no presolve infeasible" : "c: optimal with P7 only, no presolve infeasible", seed,
                    "fired \(fired), point \(with.point!) violation \(lp.maxViolation(at: with.point!))")
            }
            if with.status != without.status { note("status differs with/without P7", seed, "\(with.status) / \(without.status) / off \(offStatus)") }
            if let x = with.point {
                let violation = lp.maxViolation(at: x)
                let worst = Swift.max(violation.rows, violation.bounds)
                let other = without.point.map { lp.maxViolation(at: $0) }
                let otherWorst = other.map { Swift.max($0.rows, $0.bounds) } ?? .nan
                if fired > 0 { worstWith = Swift.max(worstWith, worst) }
                if let other { worstWithout = Swift.max(worstWithout, Swift.max(other.rows, other.bounds)) }
                let scale = f.rows.flatMap { $0 }.map { Swift.abs($0) }.max() ?? 1
                if worst > 2.5e-7 * Swift.max(1, scale) && !(otherWorst >= worst) {
                    note("b: violation with P7 beyond 2.5e-7·scale and beyond the one without", seed,
                        "fired \(fired) violation \(violation), without \(other as Any), rows \(f.rows) rl \(f.rl) ru \(f.ru) xl \(f.xl) xu \(f.xu) c \(f.c) x \(x)")
                }
                if worst > 1.05e-7 && fired > 0 && !(otherWorst >= worst) && offStatus == "optimal" {
                    note("b2: violation with P7 beyond 1.05e-7 (absolute) and beyond the one without", seed, "fired \(fired) \(violation) without \(other as Any)")
                }
                if offStatus == "optimal", let objective = with.objective, let reference = off.objectiveValue,
                    Swift.abs(objective - reference) > 1e-5 * Swift.max(1, Swift.abs(reference))
                {
                    note("objective differs from no presolve", seed, "\(objective) vs \(reference); without P7 \(without.objective as Any); fired \(fired)")
                }
            }
            // The engines with their default options.
            let on = try await Simplex(.dual).solve(lp)
            if "\(on.status)" != offStatus { note("engine: dual status differs with presolve", seed, "\(on.status) vs \(offStatus), fired \(fired), \(pre.outcome)") }
            if !on.warnings.isEmpty {
                counts["engine: dual warns", default: 0] += 1
                if p7Verdict { counts["engine: dual warns and solves again after a P7 verdict", default: 0] += 1 }
            }
            if seed % 5 == 0 {
                let primal = try await Simplex(.primal).solve(lp)
                if "\(primal.status)" != offStatus { note("engine: primal status differs", seed, "\(primal.status) vs \(offStatus), fired \(fired)") }
                let interior = try await InteriorPoint().solve(lp)
                let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
                if "\(interior.status)" != "\(interiorOff.status)" {
                    note("engine: interior point status differs with presolve", seed, "\(interior.status) vs \(interiorOff.status) (dual off: \(offStatus)), fired \(fired)")
                }
            }
            // Bounds only: the rule cannot fire.
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly)
            if boundsOnly.statistics.fired(.duplicateRows) != 0 || boundsOnly.reduced.m != lp.m { note("bounds only: the rule fired", seed, "") }
            if case .infeasible(let reason) = boundsOnly.outcome, reason.contains("multiples of one another") { note("bounds only: P7 verdict", seed, reason) }
        }
        for key in counts.keys.sorted() {
            print("PROBE families: \(key): \(counts[key]!)")
            for example in examples[key] ?? [] { print("PROBE families:     \(example)") }
        }
        print("PROBE families: worst violation where P7 fired \(worstWith); worst without P7 \(worstWithout)")
    }

    @Test func theFamiliesWithIntegerColumns() async throws {
        setlinebuf(stdout)
        var counts: [String: Int] = [:]
        var examples: [String: [String]] = [:]
        func note(_ key: String, _ seed: UInt64, _ text: String) {
            counts[key, default: 0] += 1
            if examples[key, default: []].count < 6 { examples[key, default: []].append("seed \(seed): \(text)") }
        }
        for seed in UInt64(0)..<120 {
            print("PROBE integer seed \(seed)")
            let f = P.family(seed)
            // Every column an integer one in [−20, 20] where it has no finite bounds of its own.
            let xl = f.xl.map { Swift.max($0, -20) }
            let xu = f.xu.map { Swift.min($0, 20) }
            let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: xl, xu: xu, integer: f.c.indices.map { Int32($0) })
            let search = try await BranchAndBound().solve(lp)
            let pre = Presolve.run(lp)
            let preNo = Presolve.run(lp, options: P.withoutP7)
            counts["models", default: 0] += 1
            let fired = pre.statistics.fired(.duplicateRows)
            if fired > 0 { counts["P7 fired in a full presolve", default: 0] += 1 }
            var with = "reduced"
            var withObjective: Double?
            switch pre.outcome {
            case .infeasible: with = "infeasible"
            case .solved:
                with = "optimal"
                let x = pre.expandPrimal([])
                withObjective = zip(lp.c, x).reduce(0) { $0 + $1.0 * $1.1 }
                let violation = lp.maxViolation(at: x)
                if Swift.max(violation.rows, violation.bounds) > 1e-6 * 1000 { note("full presolve solved with a point off by more than 1e-3", seed, "\(violation)") }
                if x.contains(where: { $0 != $0.rounded() }) { note("full presolve solved with a fractional integer column", seed, "\(x), fired \(fired), without P7 \(preNo.outcome)") }
            case .reduced:
                let inner = try await BranchAndBound().solve(pre.reduced)
                with = "\(inner.status)"
                if let point = inner.primal, with == "optimal" {
                    let x = pre.expandPrimal(point)
                    withObjective = zip(lp.c, x).reduce(0) { $0 + $1.0 * $1.1 }
                }
            }
            if with != "\(search.status)" {
                var without = "reduced"
                if case .infeasible = preNo.outcome { without = "infeasible" }
                if case .solved = preNo.outcome { without = "solved" }
                note("full presolve then search differs from the search", seed, "\(with) vs \(search.status); fired \(fired); without P7 the presolve says \(without); \(pre.outcome)")
            } else if let withObjective, let reference = search.objectiveValue, Swift.abs(withObjective - reference) > 1e-6 * Swift.max(1, Swift.abs(reference)) {
                note("objective differs", seed, "\(withObjective) vs \(reference), fired \(fired)")
            }
        }
        for key in counts.keys.sorted() {
            print("PROBE integer: \(key): \(counts[key]!)")
            for example in examples[key] ?? [] { print("PROBE integer:     \(example)") }
        }
    }

    @Test func theNetlibFixtures() async throws {
        setlinebuf(stdout)
        for reference in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(reference.name)
            let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            let pairs = workspace.duplicateRowPairs().count
            let pre = Presolve.run(lp)
            let preNo = Presolve.run(lp, options: P.withoutP7)
            let fired = pre.statistics.fired(.duplicateRows)
            var line = "PROBE netlib \(reference.name): pairs at the start \(pairs), P7 fired \(fired), rows left \(pre.reduced.m) (without P7 \(preNo.reduced.m))"
            if fired > 0 || pairs > 0 {
                let started = Date()
                let answer = try await Simplex(.dual).solve(lp)
                let error = answer.objectiveValue.map { Swift.abs($0 - reference.optimalObjective) / Swift.max(1, Swift.abs(reference.optimalObjective)) }
                line += "; dual \(answer.status) relative error \(error as Any) warnings \(answer.warnings.count)"
                if let x = answer.primal { line += " violation \(lp.maxViolation(at: x))" }
                line += String(format: " %.1fs", Date().timeIntervalSince(started))
            }
            print(line)
        }
    }
}
