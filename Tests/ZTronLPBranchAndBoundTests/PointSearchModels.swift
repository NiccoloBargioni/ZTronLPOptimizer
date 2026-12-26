import Foundation
import ZTronLPCore

/// The models of the tests of the search for a point behind an unbounded root LP (specification
/// v0.2 §9.5; §13.17, item 69): the seeded families of the review of group UNB-01, made again
/// here number for number (`ReviewUNB01GroupTests.swift` keeps its own private), and what the
/// tests share.
enum PointSearchModels {
    static let inf = Double.infinity

    struct SplitMix {
        var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        /// Uniform in lo...hi.
        mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int(next() % UInt64(hi - lo + 1)) }
        mutating func chance(_ p: Double) -> Bool { Double(next() >> 11) / Double(1 << 53) < p }
    }

    static func dense(
        c: [Double], c0: Double = 0, rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
        integer: [Int], sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        let n = c.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n),
            sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer.map { Int32($0) })
        return lp.withObjective(c, constant: c0)
    }

    /// Family A of the review: mixed models, 55 % of them with every column in a box, the others
    /// with columns without a bound on one side or on both; coefficients in units of 1, 0.1 or
    /// 1/3; a fifth of the rows shifted off the planted point. The relaxation of 158 of the first
    /// 600 is unbounded.
    static func a(seed: UInt64) -> CompiledLP {
        var g = SplitMix(seed &* 7919 &+ 13)
        let n = g.int(3, 8)
        let m = g.int(1, 5)
        let boxedOnly = g.chance(0.55)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 0, count: n)
        var integer: [Int] = []
        var plant = [Double](repeating: 0, count: n)
        for j in 0..<n {
            let isInteger = g.chance(0.7) || j == 0
            if isInteger { integer.append(j) }
            let kind = boxedOnly ? 0 : g.int(0, 3)
            switch kind {
            case 0:
                xl[j] = Double(g.int(-2, 1))
                xu[j] = xl[j] + Double(g.int(1, 7))
            case 1:
                xl[j] = 0
                xu[j] = inf
            case 2:
                xl[j] = -inf
                xu[j] = Double(g.int(0, 3))
            default:
                xl[j] = -inf
                xu[j] = inf
            }
            let lo = xl[j].isFinite ? xl[j] : (xu[j].isFinite ? xu[j] - 5 : -3)
            let hi = xu[j].isFinite ? xu[j] : lo + 5
            plant[j] = Double(g.int(Int(lo), Int(hi)))
            if !isInteger, g.chance(0.5) { plant[j] = Swift.min(hi, plant[j] + 0.5) }
        }
        let scales: [Double] = [1, 1, 1, 0.1, 1.0 / 3.0]
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            let scale = scales[g.int(0, scales.count - 1)]
            var row = [Double](repeating: 0, count: n)
            var activity = 0.0
            for j in 0..<n where g.chance(0.6) {
                let v = Double(g.int(-5, 5))
                row[j] = v * scale
                activity += v * scale * plant[j]
            }
            rows.append(row)
            let feasible = g.chance(0.8)
            let shift = feasible ? 0.0 : Double(g.int(-3, 3)) * scale + 0.5 * scale
            switch g.int(0, 3) {
            case 0:
                rl.append(-inf)
                ru.append(activity + shift + Double(g.int(0, 3)) * scale)
            case 1:
                rl.append(activity + shift - Double(g.int(0, 3)) * scale)
                ru.append(inf)
            case 2:
                rl.append(activity + shift)
                ru.append(activity + shift)
            default:
                rl.append(activity + shift - Double(g.int(0, 2)) * scale)
                ru.append(activity + shift + Double(g.int(0, 2)) * scale)
            }
        }
        var c = [Double](repeating: 0, count: n)
        for j in 0..<n where g.chance(0.8) { c[j] = Double(g.int(-4, 4)) * (g.chance(0.2) ? 0.1 : 1) }
        let sense: ObjectiveSense = g.chance(0.3) ? .maximize : .minimize
        let c0 = g.chance(0.3) ? Double(g.int(-5, 5)) + 0.25 : 0
        return dense(c: c, c0: c0, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer, sense: sense)
    }

    /// Family B of the review: every column an integer ≥ 0 without an upper bound, whole
    /// coefficients in −9...9, and a last column in no row with the cost −1 (the ray). Kinds 0, 2
    /// and 3 have a planted point; kind 1 has a row without a solution by its divisor.
    static func b(seed: UInt64, kind: Int) -> (lp: CompiledLP, plant: [Double]?) {
        var g = SplitMix(seed &* 104_729 &+ UInt64(kind) &* 31 &+ 7)
        let n = g.int(3, 6)
        let m = g.int(1, 3)
        var plant = (0..<n).map { _ in Double(g.int(0, 9)) }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where g.chance(0.85) { row[j] = Double(g.int(-9, 9)) }
            let activity = zip(row, plant).reduce(0) { $0 + $1.0 * $1.1 }
            rows.append(row + [0])
            if kind == 2 {
                switch g.int(0, 2) {
                case 0:
                    rl.append(-inf)
                    ru.append(activity + Double(g.int(0, 2)))
                case 1:
                    rl.append(activity - Double(g.int(0, 2)))
                    ru.append(inf)
                default:
                    rl.append(activity - Double(g.int(0, 1)))
                    ru.append(activity + Double(g.int(0, 1)))
                }
            } else {
                rl.append(activity)
                ru.append(activity)
            }
        }
        var feasible = true
        if kind == 1 {
            let i = g.int(0, m - 1)
            let factor = Double(g.int(2, 3))
            rows[i] = rows[i].map { $0 * factor }
            let side = rl[i] * factor + 1
            rl[i] = side
            ru[i] = side
            feasible = !rows[i].contains { $0 != 0 }
        }
        var c = [Double](repeating: 0, count: n + 1)
        c[n] = -1
        if kind == 3 {
            for j in 0..<n { c[j] = Double(g.int(-3, 3)) }
            c[n] = 0
        }
        plant.append(0)
        let lp = dense(
            c: c, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: 0, count: n + 1),
            xu: [Double](repeating: inf, count: n + 1), integer: Array(0...n))
        return (lp, feasible ? plant : nil)
    }

    /// The step 2 review's model: a point at (4, 8, 5, 5, 9), and z in no row.
    static let wandering = dense(
        c: [0, 0, 0, 0, 0, -1],
        rows: [[5, -6, 6, -4, 2, 0], [9, 8, -6, -7, -2, 0], [-3, -1, 5, -2, -3, 0]],
        rl: [0, 17, -32], ru: [0, 17, -32], xl: [0, 0, 0, 0, 0, 0], xu: [inf, inf, inf, inf, inf, inf],
        integer: [0, 1, 2, 3, 4, 5])

    /// The step 3 review's model behind a continuous column: 2x − 2y + s = 1, s in [0, ½], x and y
    /// whole: no point, and no branch that ends.
    static let withoutAPoint = dense(
        c: [-1, 0, 0], rows: [[2, -2, 1]], rl: [1], ru: [1], xl: [0, 0, 0], xu: [inf, inf, 0.5], integer: [0, 1])

    /// Whole numbers on the integer columns, and every bound and row to the last bit.
    static func isExact(_ x: [Double], _ lp: CompiledLP) -> Bool {
        guard x.count == lp.n else { return false }
        for j in lp.integerColumns where x[Int(j)] != x[Int(j)].rounded() { return false }
        for j in 0..<lp.n where !(x[j] >= lp.xl[j] && x[j] <= lp.xu[j]) { return false }
        let activity = lp.a.multiply(x)
        for i in 0..<lp.m where !(activity[i] >= lp.rl[i] && activity[i] <= lp.ru[i]) { return false }
        return true
    }

    /// Whether `x` holds its bounds and every row that has integer columns alone, in whole arithmetic: a row of tenths
    /// times ten, or of thirds times three, has whole coefficients, and whole values give it a whole activity that no size
    /// rounds. Nothing here is a rule of the search. A row with other coefficients is not held.
    static func holdsInWholeNumbers(_ x: [Double], _ lp: CompiledLP) -> Bool {
        guard x.count == lp.n else { return false }
        for j in lp.integerColumns where x[Int(j)] != x[Int(j)].rounded() { return false }
        for j in 0..<lp.n where !(x[j] >= lp.xl[j] - 1e-6 && x[j] <= lp.xu[j] + 1e-6) { return false }
        let integers = Set(lp.integerColumns.map { Int($0) })
        for i in 0..<lp.m {
            let row = (lp.aT.colStart[i]..<lp.aT.colStart[i + 1]).map { (Int(lp.aT.rowIndex[$0]), lp.aT.values[$0]) }
            guard !row.isEmpty, row.allSatisfy({ integers.contains($0.0) }) else { continue }
            let scale = [1.0, 10, 3].first { scale in
                row.allSatisfy { Swift.abs($0.1 * scale - ($0.1 * scale).rounded()) < 1e-9 }
            }
            guard let scale else { return false }
            var activity = 0
            for (column, coefficient) in row { activity += Int((coefficient * scale).rounded()) * Int(x[column]) }
            let (lower, upper) = (lp.rl[i] * scale - 1e-6, lp.ru[i] * scale + 1e-6)
            if Double(activity) < lower || Double(activity) > upper { return false }
        }
        return true
    }

    /// A tree that ends without a point, after some 1,075 nodes: 2·Σ b + s = 11 over 11 integer columns b in 0...1 with
    /// s in 0...½, which no whole values hold; and the ray, an integer column in no row.
    /// - Parameters:
    ///   - n: how many columns b there are, an odd number, which is the row's side too (the session's, for a tree
    ///     that is far longer and has LPs of one row all the same: `PointSearchTests.long`).
    ///   - byRows: the upper bounds of the b are rows, b ≤ 1, and not bounds.
    ///   - open: an integer column x ≥ 0 without an upper bound beside them, in the row x − b₀ ≥ 0.
    static func parity(columns n: Int = 11, byRows: Bool = false, open: Bool = false) -> CompiledLP {
        var rows = [[Double](repeating: 2, count: n) + [1, 0, 0]]
        var (rl, ru) = ([Double(n)], [Double(n)])
        if byRows {
            for i in 0..<n {
                rows.append((0..<n + 3).map { $0 == i ? 1 : 0 })
                rl.append(-inf)
                ru.append(1)
            }
        }
        if open {
            rows.append((0..<n + 3).map { $0 == 0 ? -1 : ($0 == n + 1 ? 1 : 0) })
            rl.append(0)
            ru.append(inf)
        }
        return dense(
            c: [Double](repeating: 0, count: n + 2) + [-1], rows: rows, rl: rl, ru: ru,
            xl: [Double](repeating: 0, count: n + 3),
            xu: [Double](repeating: byRows ? inf : 1, count: n) + [0.5, open ? inf : 0, inf],
            integer: Array(0..<n) + [n + 1, n + 2])
    }
}
