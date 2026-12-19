// Confirmation run of the closing review of PRE-15 (items 2 and 5): small random problems
// with three exact multiples of one column (ratios of both signs), bounds finite or not,
// integer costs in every order; the reduced problem of P8 alone and of `.all ∪ P8`, solved
// with the presolve off, against the engine's solve of the problem.

import Testing
import ZTronLPCore
import ZTronLPSimplex

@Suite struct ReviewPRE15GroupRandomTests {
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
