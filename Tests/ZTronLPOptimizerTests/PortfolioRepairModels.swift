import Foundation
import ZTronLPOptimizer
import ZTronLPTestSupport

/// Models with a ray that improves forever, for the tests of an "unbounded" answer through a
/// portfolio (`PortfolioRepairStatusTests`).
enum WideModelWithARay {
    /// Model `k` of the family `lpwide` of the review of row DEF-04.9 (as `FinalCheckAcceptanceTests`
    /// makes it: 3 to 10 columns and 2 to 8 rows over many powers of ten, built around a point that
    /// meets them), with one more column z >= 0 at the cost -1. z enters the rows with one side and
    /// pushes away from it, so every z is feasible with that point: the model is unbounded.
    ///
    /// With a `gap` two more rows stand over the columns of the first, without z: its activity is at
    /// least a side s + `gap` · max(1, |s|), and at most s. No point meets both, and the ray is
    /// still there: the model is infeasible, and looks unbounded to a run that takes a point near
    /// those rows for one of the model.
    static func model(_ k: Int, gap: Double? = nil) -> CompiledLP {
        let inf = Double.infinity
        var rng = SeededGenerator(seed: UInt64(k) &+ 7_000_000)
        func decimal(_ range: ClosedRange<Double>, _ digits: Double) -> Double {
            (rng.uniform(in: range) * digits).rounded() / digits
        }
        func decade(_ range: ClosedRange<Int>) -> Double { pow(10, Double(rng.integer(in: range))) }
        let n = rng.integer(in: 3...10), m = rng.integer(in: 2...8)
        var known = [Double](), xu = [Double]()
        for _ in 0..<n {
            let upper = decade(-2...3) * decimal(0.5...2, 1e7)
            xu.append(upper)
            known.append(upper * (rng.chance(0.3) ? 1 : decimal(0...1, 1e3)))
        }
        var rows = [(entries: [(Int, Double)], lower: Double, upper: Double)]()
        for _ in 0..<m {
            var entries = [(Int, Double)](), activity = 0.0
            for j in 0..<n where rng.chance(0.5) {
                let value = decimal(-9...9, 1e4) * decade(-3...4)
                if value != 0 { entries.append((j, value)); activity += value * known[j] }
            }
            if entries.isEmpty { continue }
            let slack = rng.chance(0.6) ? 0 : abs(activity) * rng.uniform()
            switch rng.integer(in: 0...2) {
            case 0: rows.append((entries, activity, activity))
            case 1: rows.append((entries, activity - slack, inf))
            default: rows.append((entries, -inf, activity + slack))
            }
        }
        if rows.isEmpty { rows = [([(0, 1.0)], -inf, xu[0])] }
        let c = (0..<n).map { _ in decimal(-5...5, 1e3) }
        if let gap {
            let entries = rows[0].entries
            let side = entries.reduce(0) { $0 + $1.1 * known[$1.0] }
            rows.append((entries, side + gap * max(1, abs(side)), inf))
            rows.append((entries, -inf, side))
        }
        var triplets = [(row: Int, col: Int, value: Double)]()
        for (i, row) in rows.enumerated() {
            for (j, value) in row.entries { triplets.append((i, j, value)) }
            if gap != nil, i >= rows.count - 2 { continue }
            if row.lower == -inf { triplets.append((i, n, -1)) } else if row.upper == inf { triplets.append((i, n, 1)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n + 1, triplets), c: c + [-1],
            xl: [Double](repeating: 0, count: n + 1), xu: xu + [inf], rl: rows.map(\.lower), ru: rows.map(\.upper))
    }
}
