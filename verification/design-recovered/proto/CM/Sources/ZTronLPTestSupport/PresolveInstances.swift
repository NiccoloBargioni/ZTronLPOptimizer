// Instances and an oracle for the postsolve of the presolve (specification v0.2 §6,
// "Zero-pivot basis"): random problems on which every presolve rule fires, and what a basis
// says about its own optimality, worked out with a dense solve and no simplex engine.

import ZTronLPCore
import ZTronLPNumerics

extension InstanceGenerator {
    /// A small random LP built around a feasible point, with what the presolve removes: fixed
    /// columns, singleton rows (some of which pin a column at one of its own bounds), empty
    /// rows and empty columns. 2 to 8 rows, 2 to 9 columns, minimization. Most seeds have an
    /// optimum; the rest are unbounded.
    public static func presolveRich(seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = 2 + Int(seed % 7)
        let n = 2 + Int((seed / 7) % 8)
        var point = [Double](repeating: 0, count: n)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 0, count: n)
        var isEmpty = [Bool](repeating: false, count: n)
        for j in 0..<n {
            point[j] = Double(rng.integer(in: -6...6)) / 2
            switch rng.integer(in: 0...9) {
            case 0, 1: (xl[j], xu[j]) = (point[j], point[j])
            case 2: (xl[j], xu[j]) = (-.infinity, .infinity)
            case 3: (xl[j], xu[j]) = (point[j] - Double(rng.integer(in: 0...3)), .infinity)
            case 4: (xl[j], xu[j]) = (-.infinity, point[j] + Double(rng.integer(in: 0...3)))
            default: (xl[j], xu[j]) = (point[j] - Double(rng.integer(in: 0...4)), point[j] + Double(rng.integer(in: 0...4)))
            }
            isEmpty[j] = rng.chance(0.12)
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        var activity = [Double](repeating: 0, count: m)
        for i in 0..<m {
            let shape = rng.integer(in: 0...9)
            if shape == 0 { continue }                              // an empty row
            if shape <= 3 {                                         // a singleton row
                let j = rng.integer(in: 0...(n - 1))
                if !isEmpty[j] {
                    let sign: Double = rng.chance(0.5) ? 1 : -1
                    entries.append((i, j, Double(rng.integer(in: 1...4)) * sign * (rng.chance(0.3) ? 0.5 : 1)))
                }
                continue
            }
            for j in 0..<n where !isEmpty[j] && rng.chance(0.4) {
                let value = Double(rng.integer(in: -5...5))
                if value != 0 { entries.append((i, j, value)) }
            }
        }
        for entry in entries { activity[entry.row] += entry.value * point[entry.col] }
        var rl = [Double](repeating: 0, count: m)
        var ru = [Double](repeating: 0, count: m)
        for i in 0..<m {
            let below = rng.chance(0.4) ? 0 : Double(rng.integer(in: 1...6)) / 2
            let above = rng.chance(0.4) ? 0 : Double(rng.integer(in: 1...6)) / 2
            switch rng.integer(in: 0...5) {
            case 0: (rl[i], ru[i]) = (activity[i], activity[i])
            case 1, 4: (rl[i], ru[i]) = (-.infinity, activity[i] + above)
            case 2, 5: (rl[i], ru[i]) = (activity[i] - below, .infinity)
            default: (rl[i], ru[i]) = (activity[i] - below, activity[i] + above)
            }
        }
        var c = [Double](repeating: 0, count: n)
        for j in 0..<n {
            c[j] = rng.chance(0.2) ? 0 : Double(rng.integer(in: -5...5))
            // A column whose cost improves forever gets a bound on that side.
            if c[j] > 0 && xl[j] == -.infinity { xl[j] = point[j] - 3 }
            if c[j] < 0 && xu[j] == .infinity { xu[j] = point[j] + 3 }
        }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }
}

/// What a basis says about a problem, worked out with a dense solve.
public enum BasisOracle {
    /// The row duals of `basis` as a basis of the minimization form `[A −I]` of `lp`: the
    /// solution of `Bᵀy = c_B`. `nil` when the basis does not have exactly `m` basic columns
    /// or its matrix is singular.
    public static func duals(of basis: Basis, in lp: CompiledLP) -> [Double]? {
        let n = lp.n
        let m = lp.m
        guard basis.status.count == n + m else { return nil }
        let basic = (0..<(n + m)).filter { basis.status[$0] == .basic }
        guard basic.count == m else { return nil }
        let dense = DenseMatrix(lp.a)
        var transposed = DenseMatrix(rows: m, cols: m)
        var costs = [Double](repeating: 0, count: m)
        for (position, k) in basic.enumerated() {
            for i in 0..<m { transposed[position, i] = k < n ? dense[i, k] : (i == k - n ? -1 : 0) }
            costs[position] = k < n ? lp.c[k] : 0
        }
        return denseSolve(transposed, costs)
    }

    /// The largest amount by which a nonbasic column or row of `basis` has, under the basis's
    /// own duals, a reduced cost of the wrong sign for its status: negative at a lower bound,
    /// positive at an upper bound, nonzero when free. 0 for a dual feasible basis; `nil` as
    /// for `duals(of:in:)`.
    public static func dualInfeasibility(of basis: Basis, in lp: CompiledLP) -> Double? {
        guard let y = duals(of: basis, in: lp) else { return nil }
        let d = lp.reducedCosts(forDuals: y)
        var worst = 0.0
        for k in 0..<(lp.n + lp.m) {
            switch basis.status[k] {
            case .atLower: worst = Swift.max(worst, -d[k])
            case .atUpper: worst = Swift.max(worst, d[k])
            case .free: worst = Swift.max(worst, Swift.abs(d[k]))
            case .basic, .fixed: break
            }
        }
        return worst
    }
}
