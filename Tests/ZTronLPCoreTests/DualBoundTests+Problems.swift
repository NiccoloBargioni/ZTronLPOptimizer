import ZTronLPCore
import ZTronLPTestSupport

// The generated problems that the measured tests of `CompiledLP.dualBound` run on. Each is
// drawn from a `SeededGenerator`, so a test names its seed and is the same on every run.

enum DualBoundProblems {
    static let inf = Double.infinity

    /// `min cᵀx + c0` over the column bounds and the rows of a dense matrix, zeros left out.
    static func problem(
        c: [Double], c0: Double, xl: [Double], xu: [Double], rows: [[Double]], rl: [Double], ru: [Double]
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: c0, xl: xl, xu: xu,
            rl: rl, ru: ru)
    }

    /// A number with a sign: its magnitude drawn from the range.
    static func signed(_ range: ClosedRange<Double>, using rng: inout SeededGenerator) -> Double {
        let magnitude = rng.uniform(in: range)
        return rng.chance(0.5) ? magnitude : -magnitude
    }

    /// A decimal with three digits and a power of ten from 1 down to 1e-9, as a model file
    /// would have it: the double nearest to it.
    static func decimal(using rng: inout SeededGenerator) -> Double {
        let digits = rng.integer(in: 100...999)
        let power = rng.integer(in: 0...9)
        return Double("\(rng.chance(0.5) ? "" : "-")\(digits)e-\(power)") ?? 0
    }

    /// A problem shaped like an optimal basis, every bound finite. About half of the columns
    /// have a reduced cost that is zero but for rounding (their cost is the double beside
    /// `(Aᵀy)_j`) and bounds of the size `big`; the others have a reduced cost of 0.2 to 3 and
    /// bounds of size 1. The multipliers are the ones the costs were built from; nothing
    /// makes them optimal.
    static func basisShaped(bounds big: Double, using rng: inout SeededGenerator) -> (lp: CompiledLP, y: [Double]) {
        let m = rng.integer(in: 3...12)
        let n = rng.integer(in: 3...20)
        let y = (0..<m).map { _ in signed(0.2...3, using: &rng) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        var c = [Double](repeating: 0, count: n)
        var xl = c
        var xu = c
        for j in 0..<n {
            var any = false
            for i in 0..<m where rng.chance(0.4) {
                rows[i][j] = signed(0.5...4, using: &rng)
                any = true
            }
            if !any { rows[rng.integer(in: 0...(m - 1))][j] = signed(0.5...4, using: &rng) }
            var exact = ExactSum()
            for i in 0..<m { exact.add(rows[i][j], times: y[i]) }
            if rng.chance(0.5) {
                c[j] = exact.estimate
                xl[j] = -rng.uniform(in: 1...4) * big
                xu[j] = xl[j] + rng.uniform(in: 2...8) * big
            } else {
                c[j] = exact.estimate + signed(0.2...3, using: &rng)
                xl[j] = -rng.uniform(in: 0...4)
                xu[j] = xl[j] + rng.uniform(in: 1...8)
            }
        }
        let rl = (0..<m).map { _ in -rng.uniform(in: 0...5) }
        let ru = rl.map { $0 + rng.uniform(in: 0...5) }
        return (problem(c: c, c0: rng.uniform(in: -3...3), xl: xl, xu: xu, rows: rows, rl: rl, ru: ru), y)
    }

    /// Ordinary numbers, decimals or whole ones, with bounds missing here and there. Half of
    /// the columns have the cost that doubles get for `(Aᵀy)_j` added term by term, as a
    /// solve's multipliers leave a basic column.
    static func ordinary(whole: Bool, using rng: inout SeededGenerator) -> (lp: CompiledLP, y: [Double]) {
        func number(_ rng: inout SeededGenerator) -> Double {
            whole ? Double(rng.integer(in: -9...9)) : decimal(using: &rng)
        }
        let m = rng.integer(in: 1...6)
        let n = rng.integer(in: 1...8)
        let y = (0..<m).map { _ in rng.chance(0.3) ? 0 : number(&rng) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        var c = [Double](repeating: 0, count: n)
        for j in 0..<n {
            for i in 0..<m where rng.chance(0.5) { rows[i][j] = number(&rng) }
            if rng.chance(0.5) {
                for i in 0..<m { c[j] += rows[i][j] * y[i] }
            } else {
                c[j] = number(&rng)
            }
        }
        let xl = (0..<n).map { _ in rng.chance(0.3) ? -inf : -abs(number(&rng)) }
        let xu = (0..<n).map { _ in rng.chance(0.3) ? inf : abs(number(&rng)) }
        let rl = (0..<m).map { _ in rng.chance(0.3) ? -inf : -abs(number(&rng)) }
        let ru = (0..<m).map { _ in rng.chance(0.3) ? inf : abs(number(&rng)) }
        return (problem(c: c, c0: number(&rng), xl: xl, xu: xu, rows: rows, rl: rl, ru: ru), y)
    }

    /// One free column whose reduced cost is exactly zero because its terms cancel in pairs
    /// (`e17_cancelling_pairs`): rows a_1 … a_k and −a_1 … −a_k, each equal to 0, with the
    /// multipliers s_1 … s_k twice, all decimals. The formula gives the constant.
    static func cancellingPairs(using rng: inout SeededGenerator) -> (lp: CompiledLP, y: [Double], constant: Double) {
        let pairs = rng.integer(in: 1...3)
        let a = (0..<pairs).map { _ in decimal(using: &rng) }
        let s = (0..<pairs).map { _ in decimal(using: &rng) }
        let constant = decimal(using: &rng)
        let zeros = [Double](repeating: 0, count: 2 * pairs)
        let lp = problem(
            c: [0], c0: constant, xl: [-inf], xu: [inf], rows: (a + a.map { -$0 }).map { [$0] }, rl: zeros, ru: zeros)
        return (lp, s + s, constant)
    }

    /// Numbers across eighty binary orders, with costs that leave reduced costs of every
    /// size down to nothing, and bounds missing on either side: where a rounding can decide
    /// whether a bound is asked for.
    static func wide(using rng: inout SeededGenerator) -> (lp: CompiledLP, y: [Double]) {
        func number(_ rng: inout SeededGenerator) -> Double {
            if rng.chance(0.3) { return decimal(using: &rng) }
            let scale = Double(sign: .plus, exponent: rng.integer(in: -40...40), significand: 1)
            return Double(rng.integer(in: -9...9)) * scale
        }
        let m = rng.integer(in: 1...5)
        let n = rng.integer(in: 1...5)
        let y = (0..<m).map { _ in rng.chance(0.3) ? 0 : number(&rng) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        var c = [Double](repeating: 0, count: n)
        for j in 0..<n {
            for i in 0..<m where rng.chance(0.6) { rows[i][j] = number(&rng) }
            var exact = ExactSum()
            for i in 0..<m { exact.add(rows[i][j], times: y[i]) }
            switch rng.integer(in: 0...3) {
            case 0: c[j] = number(&rng)
            case 1: c[j] = exact.estimate
            case 2: c[j] = exact.parts.last ?? 0
            default: c[j] = exact.estimate + number(&rng) * 0x1p-60
            }
        }
        let xl = (0..<n).map { _ in rng.chance(0.4) ? -inf : -abs(number(&rng)) }
        let xu = (0..<n).map { _ in rng.chance(0.4) ? inf : abs(number(&rng)) }
        let rl = (0..<m).map { _ in rng.chance(0.3) ? -inf : -abs(number(&rng)) }
        let ru = (0..<m).map { _ in rng.chance(0.3) ? inf : abs(number(&rng)) }
        return (problem(c: c, c0: number(&rng), xl: xl, xu: xu, rows: rows, rl: rl, ru: ru), y)
    }
}
