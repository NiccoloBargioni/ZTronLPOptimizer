// Confirmations of the closing review of group PRE-15 (rule P8, duplicate columns: detection
// and domination; Opus 5.5 at high effort, 2026-12-14), kept as green tests: the engine's
// answer through the rule. The engines take no presolve options (they run the default rules,
// which do not hold `.duplicateColumns`), so the reduced problem of the rule is solved with
// the presolve off and compared with the engine's own solve of the problem.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE15GroupSimplexConfirmationTests {
    // On 30 planted instances, under `.all` with P8 and under P8 alone: the objective of the
    // reduced problem and of its expanded point against the engine's own.
    private static func base(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    @Test func theEngineThroughP8MatchesTheEngineWithout() async throws {
        var fired = 0
        var worst = 0.0
        for seed in UInt64(0)..<30 {
            let instance = InstanceGenerator.planted(
                Self.base(seed), columns: 6, seed: seed, kinds: [.duplicateProportional, .duplicateDominated])
            let lp = instance.lp
            for rules in [Presolve.Options.Rules.all.union([.duplicateColumns]), [.duplicateColumns]] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                guard pre.outcome == .reduced else {
                    Issue.record("seed \(seed): outcome \(pre.outcome)")
                    continue
                }
                fired += pre.statistics.fired(.duplicateColumns)
                let through = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                let direct = try await Simplex(.dual).solve(lp)
                guard let a = through.objectiveValue, let b = direct.objectiveValue, let x = through.primal else {
                    Issue.record("seed \(seed): \(through.status), \(direct.status)")
                    continue
                }
                let expanded = pre.expandPrimal(x)
                var value = lp.c0
                for j in 0..<lp.n { value += lp.c[j] * expanded[j] }
                // The compiled costs are in the minimization form (a maximization is negated).
                if lp.sense == .maximize { value = -value }
                let gap = Swift.max(Swift.abs(a - b), Swift.abs(value - b)) / (1 + Swift.abs(b))
                worst = Swift.max(worst, gap)
                #expect(gap <= 1e-7, "seed \(seed): through P8 \(a) (expanded \(value)), direct \(b)")
            }
        }
        print("ReviewPRE15 engine: \(fired) P8 firings over 30 instances x 2 rule sets, worst relative objective gap \(worst)")
        #expect(fired > 0)
    }

    // 400 small random problems with three exact multiples of one column (ratios of both
    // signs), bounds finite or not, integer costs in every order; P8 alone and `.all` with
    // P8. An exact multiple is never fixed wrongly here: no optimum differs, no feasible
    // problem is called infeasible, no unbounded problem comes back optimal.
    @Test func threeMultiplesOfBothSignsAgreeWithTheEngine() async throws {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 33
        }
        func pick<T>(_ values: [T]) -> T { values[Int(next() % UInt64(values.count))] }
        var fired = 0
        var compared = 0
        for trial in 0..<400 {
            let m = 3
            let base = (0..<m).map { _ in Double(Int(next() % 7) - 3) }.map { $0 == 0 ? 1 : $0 }
            let ratios: [Double] = [1, pick([-2, -0.5, 1.5, 3, -1]), pick([-3, 2, -1.5, 0.25, 4])]
            let others = (0..<2).map { _ in (0..<m).map { _ in Double(Int(next() % 5) - 2) } }
            var columns = ratios.map { r in base.map { r * $0 } }
            columns += others
            let n = columns.count
            var xl = [Double](), xu = [Double]()
            for _ in 0..<n {
                let lower = pick([-Double.infinity, -4, 0, 1])
                let upper = pick([Double.infinity, 5, 8])
                xl.append(lower)
                xu.append(upper)
            }
            let c = (0..<n).map { _ in Double(Int(next() % 11) - 5) }
            // A point inside the bounds, and rows around it (some equations, some ranges).
            let point = (0..<n).map { j -> Double in
                let lo = xl[j].isFinite ? xl[j] : -3
                let hi = xu[j].isFinite ? xu[j] : lo + 6
                return lo + Double(next() % 100) / 99 * (hi - lo)
            }
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            for j in 0..<n { for i in 0..<m { rows[i][j] = columns[j][i] } }
            var rl = [Double](), ru = [Double]()
            for i in 0..<m {
                let activity = (0..<n).reduce(0.0) { $0 + rows[i][$1] * point[$1] }
                switch next() % 3 {
                case 0: rl.append(activity); ru.append(activity)
                case 1: rl.append(activity - 2); ru.append(.infinity)
                default: rl.append(-.infinity); ru.append(activity + 3)
                }
            }
            var entries: [(row: Int, col: Int, value: Double)] = []
            for i in 0..<m { for j in 0..<n where rows[i][j] != 0 { entries.append((i, j, rows[i][j])) } }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, c0: 0, sense: .minimize,
                xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [], names: nil)
            let direct = try await Simplex(.dual).solve(lp)
            for rules in [Presolve.Options.Rules([.duplicateColumns]), Presolve.Options.Rules.all.union([.duplicateColumns])] {
                let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
                fired += pre.statistics.fired(.duplicateColumns)
                if case .infeasible(let reason) = pre.outcome {
                    #expect(direct.status != .optimal, "trial \(trial): P8 says infeasible (\(reason)), the engine \(direct.status)")
                    continue
                }
                // The presolve's own record of a column that improves forever (an empty
                // column, P4's ray) says "unbounded" for a feasible problem.
                if pre.unboundedColumn != nil {
                    #expect(direct.status != .optimal, "trial \(trial) \(rules.rawValue): the presolve records a ray, the engine \(direct.status)")
                    continue
                }
                let through = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                if direct.status == .optimal, let b = direct.objectiveValue {
                    compared += 1
                    #expect(through.status == .optimal, "trial \(trial) \(rules.rawValue): through P8 \(through.status), direct optimal \(b)")
                    if let a = through.objectiveValue {
                        #expect(Swift.abs(a - b) <= 1e-7 * (1 + Swift.abs(b)), "trial \(trial) \(rules.rawValue): through P8 \(a), direct \(b); c \(c) xl \(xl) xu \(xu) ratios \(ratios)")
                    }
                } else {
                    #expect(through.status != .optimal, "trial \(trial) \(rules.rawValue): direct \(direct.status), through P8 \(through.status) \(through.objectiveValue ?? .nan); rows \(rows) rl \(rl) ru \(ru) c \(c) xl \(xl) xu \(xu); fired \(pre.statistics.fired(.duplicateColumns)), kept \(pre.columnOrigin)")
                }
            }
        }
        print("ReviewPRE15 random: \(fired) P8 firings, \(compared) optimal comparisons")
        #expect(fired > 0)
    }
}
