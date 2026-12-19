// Fourth probe of the closing review of group PRE-14 (2026-12-14). Measures and prints.

import Foundation
import Testing
import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE14GroupProbe4Tests {
    typealias P = PRE14GroupProbe

    @Test(arguments: [UInt64(148), 1503, 1562, 2144, 2355, 886, 2316, 310, 2282, 2938, 2645, 435, 399, 349, 1431])
    func aSeed(seed: UInt64) async throws {
        setlinebuf(stdout)
        let f = P.family(seed)
        let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
        var text = "PROBE4 seed \(seed): rows \(f.rows) rl \(f.rl) ru \(f.ru) c \(f.c) xl \(f.xl) xu \(f.xu)\n"
        let pre = Presolve.run(lp)
        text += "PROBE4 seed \(seed): default presolve \(pre.outcome) fired \(pre.statistics.fired(.duplicateRows)) reduced rl \(pre.reduced.rl) ru \(pre.reduced.ru) xl \(pre.reduced.xl) xu \(pre.reduced.xu)\n"
        let without = try await P.route(lp, Presolve.run(lp, options: P.withoutP7))
        text += "PROBE4 seed \(seed): rules without P7: \(without.status) \(without.point as Any) objective \(without.objective as Any) violation \(without.point.map { lp.maxViolation(at: $0) } as Any)\n"
        for presolve in [true, false] {
            let answer = try await Simplex(.dual, presolve: presolve).solve(lp)
            text += "PROBE4 seed \(seed): dual\(presolve ? "" : ", no presolve"): \(answer.status) \(answer.primal as Any) objective \(answer.objectiveValue as Any) violation \(answer.primal.map { lp.maxViolation(at: $0) } as Any) warnings \(answer.warnings)\n"
        }
        print(text)
    }

    /// Bounds only: the rule cannot fire. And a full presolve of the families with every
    /// column an integer one in a box of 41 values, against every point of the box.
    @Test func boundsOnlyAndIntegerColumns() {
        setlinebuf(stdout)
        var boundsOnlyFired = 0
        var counts: [String: Int] = [:]
        var lines: [String] = []
        for seed in UInt64(0)..<1500 {
            let f = P.family(seed)
            let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
            let boundsOnly = Presolve.run(lp, mode: .boundsOnly)
            if boundsOnly.statistics.fired(.duplicateRows) != 0 || boundsOnly.reduced.m != lp.m { boundsOnlyFired += 1 }
            if case .infeasible(let reason) = boundsOnly.outcome, reason.contains("multiples of one another") { boundsOnlyFired += 1 }
            guard seed < 600 else { continue }
            let xl = f.xl.map { Swift.max($0, -20).rounded(.up) }
            let xu = f.xu.map { Swift.min($0, 20).rounded(.down) }
            let integer = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: xl, xu: xu, integer: f.c.indices.map { Int32($0) })
            // Every point of the box: the least largest violation of a row.
            var best = Double.infinity
            var bestObjective = Double.infinity
            var x = xl
            let n = xl.count
            search: while true {
                let violation = integer.maxViolation(at: x).rows
                let objective = zip(f.c, x).reduce(0) { $0 + $1.0 * $1.1 }
                if violation < best { best = violation }
                if violation <= 1e-9 && objective < bestObjective { bestObjective = objective }
                var j = 0
                while j < n {
                    if x[j] < xu[j] { x[j] += 1; break }
                    x[j] = xl[j]
                    j += 1
                }
                if j == n { break search }
            }
            let pre = Presolve.run(integer)
            let preNo = Presolve.run(integer, options: P.withoutP7)
            counts["models", default: 0] += 1
            let fired = pre.statistics.fired(.duplicateRows)
            if fired > 0 { counts["P7 fired", default: 0] += 1 }
            switch pre.outcome {
            case .infeasible(let reason):
                let p7 = reason.contains("multiples of one another")
                if p7 { counts["P7 verdict", default: 0] += 1 }
                if best <= 1e-7 {
                    let key = (p7 ? "P7 verdict" : "another rule's verdict") + " where an integer point is within \(best <= 1e-9 ? "1e-9" : "1e-7") of every row"
                    counts[key, default: 0] += 1
                    if lines.count < 10 { lines.append("seed \(seed): \(key): best \(best); without P7 \(preNo.outcome); \(reason)") }
                }
            case .solved:
                let point = pre.expandPrimal([])
                let violation = integer.maxViolation(at: point)
                let objective = zip(f.c, point).reduce(0) { $0 + $1.0 * $1.1 }
                counts["solved", default: 0] += 1
                if point.contains(where: { $0 != $0.rounded() }) {
                    counts["solved at a point that is not whole", default: 0] += 1
                    if lines.count < 10 { lines.append("seed \(seed): solved at \(point), fired \(fired); without P7 \(preNo.outcome)") }
                }
                if Swift.max(violation.rows, violation.bounds) > 1e-6 && fired > 0 {
                    counts["solved with P7 at a point more than 1e-6 off (best of the box \(best <= 1e-7 ? "within 1e-7" : "beyond 1e-7"))", default: 0] += 1
                    if lines.count < 10 { lines.append("seed \(seed): solved at \(point) violation \(violation), best of the box \(best), fired \(fired); without P7 \(preNo.outcome)") }
                }
                if best <= 1e-9 && fired > 0 && Swift.abs(objective - bestObjective) > 1e-6 {
                    counts["solved with P7 at another value than the best whole point", default: 0] += 1
                    if lines.count < 10 { lines.append("seed \(seed): solved at \(point) objective \(objective), best \(bestObjective), fired \(fired)") }
                }
            case .reduced:
                counts["reduced", default: 0] += 1
                if best > 1e-6 && fired > 0 { counts["reduced with P7 where no whole point is within 1e-6", default: 0] += 1 }
            }
        }
        print("PROBE4 bounds only: the rule fired or gave a verdict on \(boundsOnlyFired) of 1500")
        for key in counts.keys.sorted() { print("PROBE4 integer: \(key): \(counts[key]!)") }
        for line in lines { print("PROBE4 integer:     \(line)") }
    }
}
