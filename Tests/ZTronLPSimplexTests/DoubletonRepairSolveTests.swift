// The repair of §13.17 item 76 (a), its number: what an engine leaves a column off by, and what
// that is worth to a column that left for it through a doubleton equation.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct DoubletonRepairSolveTests {
    /// `x0 + q·x1 = b` with x0 in [0, 1], x1 in six more rows and x0 in one. The planted point
    /// has x0 on one of its bounds, and each of the six rows passes within 9e-8 of it, on one
    /// side or the other: at an optimum x1 can be held by a row beyond the end that the bound
    /// of x0 gives it, by less than the feasibility tolerance.
    static func edge(_ seed: UInt64, _ q: Double) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 7_919 &+ 0xED6E)
        let end = Double(g.integer(in: 1...40)) / 8 + g.uniform(in: 0...0.1)
        let atLower = g.chance(0.5)
        let b = q * end + (atLower ? 0 : 1)
        let offs = [0, 1e-10, 5e-10, 1e-9, 5e-9, 1e-8, 5e-8, 9e-8, -1e-10, -1e-9, -1e-8, -9e-8]
        let extra = 5
        var at = [atLower ? 0 : 1.0, end]
        for _ in 0..<extra { at.append(g.chance(0.6) ? Double(g.integer(in: 0...1)) : g.uniform(in: 0...1)) }
        var rows: [[Double]] = [[1, q] + [Double](repeating: 0, count: extra)]
        var rl = [b]
        var ru = [b]
        for i in 0..<7 {
            var row = [Double](repeating: 0, count: 2 + extra)
            if i == 6 { row[0] = 1 } else { row[1] = g.chance(0.5) ? 1 : -1 }
            for j in 2..<(2 + extra) where g.chance(0.5) { row[j] = (g.uniform(in: -3...3) * 10).rounded() / 10 }
            let value = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 } + (i == 6 ? 1 : 0)
            let off = i == 6 ? 0 : offs[g.integer(in: 0...(offs.count - 1))]
            let isUpper = g.chance(0.5)
            rows.append(row)
            rl.append(isUpper ? -.infinity : value - off)
            ru.append(isUpper ? value + off : .infinity)
        }
        let c = (0..<(2 + extra)).map { _ in (g.uniform(in: -2...2) * 10).rounded() / 10 }
        let ones = [Double](repeating: 1, count: extra)
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xu: [1, 100] + ones)
    }

    /// x0 leaves, whatever the ratio, where the growth is at most `limit` (the row's order: the
    /// other column, which the rule would take, never does). How far it comes back outside
    /// [0, 1] over 180 models solved: the largest miss, and on how many models it left.
    static func worstMiss(_ q: Double, limit: Double) async throws -> (miss: Double, fired: Int) {
        var worst = 0.0
        var fired = 0
        for seed in 40..<220 as Range<UInt64> {
            var ws = PresolveWorkspace(
                edge(seed, q), tolerances: .default, mode: .full,
                options: .init(rules: Presolve.Options.Rules.all.union(.doubletonEquations)))
            (ws.doubletonOrderGrowth, ws.doubletonGrowthLimit) = (.infinity, limit)
            guard ws.runPasses(stop: { false }) == nil else { continue }
            fired += ws.statistics.fired(.doubletonEquations) > 0 ? 1 : 0
            let pre = ws.assemble()
            var x: [Double] = []
            if pre.reduced.n > 0 {
                let answer = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                guard answer.status == .optimal, let primal = answer.primal else { continue }
                x = primal
            }
            let x0 = pre.expandPrimal(x)[0]
            worst = max(worst, -x0, x0 - 1)
        }
        return (worst, fired)
    }

    /// The number behind `doubletonGrowthLimit`, 2. An answer may hold x1 outside its end by
    /// the feasibility tolerance (here 9e-8), and x0 is then out by the ratio times that: at
    /// most twice the tolerance up to the limit, and up to it the pair is taken. With a limit
    /// of 100, which is what the engine's ratio test alone would allow (it passes a bound by
    /// 1e-9 at most), x0 was 2.7e-7 to 1.6e-6 out.
    @Test func aColumnThatLeftIsOutByAtMostTwiceTheTolerance() async throws {
        let limit = CoreConstants.doubletonGrowthLimit
        let healthy = try await Self.worstMiss(limit, limit: limit)
        #expect(healthy.fired >= 120 && healthy.miss <= 2e-7, "a ratio of \(limit): \(healthy)")
        for q in [3.0, 10, 30, 100] {
            let now = try await Self.worstMiss(q, limit: limit)
            #expect(now.miss <= 2e-7, "a ratio of \(q): \(now)")
            let before = try await Self.worstMiss(q, limit: 100)
            #expect(before.miss > 2e-7, "the models show the defect at a ratio of \(q): \(before)")
        }
    }
}
