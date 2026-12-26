@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPTestSupport
import Foundation

let inf = Double.infinity

enum Handed {
    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double], integer: [Int32] = []
    ) -> CompiledLP {
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: 0, sense: .minimize,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer)
    }

    static func planted(_ seed: UInt64, decades: Double) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 1_000_003 &+ 0xA11CE)
        let n = g.integer(in: 5...9)
        var at = (0..<n).map { _ in (g.uniform(in: -5...5) * 1000).rounded() / 1000 }
        var width = [Double](repeating: 1, count: n)
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        let length = g.integer(in: 2...4)
        var path = Array(0..<n)
        for i in stride(from: n - 1, to: 0, by: -1) { path.swapAt(i, g.integer(in: 0...i)) }
        for t in 0..<length {
            let a = path[t], b = path[t + 1]
            let q = (g.chance(0.5) ? 1.0 : -1) * (pow(10, g.uniform(in: 0...decades)) * 100).rounded() / 100
            let p = ((at[a] + q * at[b]) * 1000).rounded() / 1000
            var row = [Double](repeating: 0, count: n)
            (row[a], row[b]) = (1, q)
            at[a] = p - q * at[b]
            rows.append(row)
            rl.append(p)
            ru.append(p)
            if g.chance(0.5) { width[a] = Swift.max(1, abs(q)) }
        }
        // The values along the path were set one after the other: again, from its end.
        for t in (0..<length).reversed() { at[path[t]] = rl[t] - rows[t][path[t + 1]] * at[path[t + 1]] }
        for _ in 0..<g.integer(in: 3...6) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where g.chance(0.5) { row[j] = (g.uniform(in: -5...5) * 10).rounded() / 10 }
            let v = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
            rows.append(row)
            rl.append(g.chance(0.3) ? v - g.uniform(in: 0...3) : -inf)
            ru.append(v + (g.chance(0.5) ? 0 : g.uniform(in: 0...3)))
        }
        let xl = (0..<n).map { at[$0] - width[$0] * (g.chance(0.3) ? 0 : g.uniform(in: 0...4)) }
        let xu = (0..<n).map { at[$0] + width[$0] * g.uniform(in: 0.1...4) }
        let c = (0..<n).map { _ in (g.uniform(in: -5...5) * 10).rounded() / 10 }
        return model(rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
    }

    static func moved(_ lp: CompiledLP, _ seed: UInt64) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 7_919 &+ 0xB0B)
        var (xl, xu, rl, ru) = (lp.xl, lp.xu, lp.rl, lp.ru)
        let amount = pow(10, g.uniform(in: -9...1))
        if g.chance(0.6) {
            let i = g.integer(in: 0...(lp.m - 1))
            if rl[i] == ru[i] {
                let by = (g.chance(0.5) ? 1.0 : -1) * amount * Swift.max(1, abs(ru[i]))
                (rl[i], ru[i]) = (rl[i] + by, ru[i] + by)
            } else if rl[i].isFinite && (ru[i] == inf || g.chance(0.5)) {
                rl[i] += amount * Swift.max(1, abs(rl[i]))
                ru[i] = Swift.max(rl[i], ru[i])
            } else {
                ru[i] -= amount * Swift.max(1, abs(ru[i]))
                rl[i] = Swift.min(rl[i], ru[i])
            }
        } else {
            let j = g.integer(in: 0...(lp.n - 1))
            if g.chance(0.5) {
                xl[j] += amount * Swift.max(1, abs(xl[j]))
                xu[j] = Swift.max(xl[j], xu[j])
            } else {
                xu[j] -= amount * Swift.max(1, abs(xu[j]))
                xl[j] = Swift.min(xl[j], xu[j])
            }
        }
        return CompiledLP(a: lp.a, c: lp.c, c0: 0, sense: .minimize, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [])
    }
}

enum Parallel {
    static let inf = Double.infinity
    static let withoutP7 = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))

    static func lp(_ seed: UInt64) -> CompiledLP {
        let f = family(seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in f.rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: f.rows.count, cols: f.c.count, entries), c: f.c, xl: f.xl, xu: f.xu, rl: f.rl, ru: f.ru)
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
}

enum Merged {
    struct Model: Sendable, CustomStringConvertible {
        var name: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        var xl: [Double]
        var xu: [Double]
        var description: String { name }

        var lp: CompiledLP {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() {
                for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
            }
            return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
        }
    }

    static let inf = Double.infinity
    static let scaleMillion = Model(
        name: "seed 699, an end moved into a row a million times larger",
        rows: [[1_000_000, 100, 3000], [1, 0.0001, 0.003], [300.000000015, 0.03, 0.8999999999999999], [1, -1, 0]],
        rl: [500, 0.0010000003, -inf, -inf], ru: [inf, inf, 0.3, 3], c: [-1, 0.5, 0.5], xl: [0, -inf, 0], xu: [inf, inf, 10])
    static let scaleThousand = Model(
        name: "seed 738, an equation moved from a row of 300 into a row of 1000",
        rows: [[1000, 1000], [1, 1.00000000005], [1_000_000, 1_000_000], [300, 300], [1, -1]],
        rl: [0.9999997, 0.000999999, -inf, 0.299999955, -inf], ru: [1.2499997, 0.000999999, 1000.0000899999999, 0.299999955, 3],
        c: [0.5, -1], xl: [0, 0], xu: [10, inf])
    static let all = [scaleMillion, scaleThousand]
    static let withoutP7 = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))
}

enum Decimals {
    static func typed(
        _ seed: UInt64, columns: ClosedRange<Int> = 2...6, rows count: ClosedRange<Int> = 2...6, filled: Double = 0.7
    ) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 6_700_417 &+ 0xDEC1)
        func typed(_ low: Int, _ high: Int, _ unit: Double) -> Double { Double(g.integer(in: low...high)) / unit }
        let n = g.integer(in: columns), m = g.integer(in: count)
        var xl: [Double] = [], xu: [Double] = [], at: [Double] = [], move: [Double] = [], c: [Double] = []
        for j in 0..<n {
            at.append(typed(-30, 30, 10))
            switch j == 0 ? g.integer(in: 0...6) : g.integer(in: 0...9) {
            case 0...3: (xl, xu, at[j]) = (xl + [0], xu + [inf], abs(at[j]))
            case 4...5: (xl, xu) = (xl + [at[j] - typed(0, 40, 10)], xu + [inf])
            case 6: (xl, xu) = (xl + [-inf], xu + [inf])
            case 7: (xl, xu) = (xl + [-inf], xu + [at[j] + typed(0, 40, 10)])
            default: (xl, xu) = (xl + [at[j] - typed(0, 40, 10)], xu + [at[j] + typed(1, 40, 10)])
            }
            let size = j == 0 || g.chance(0.6) ? typed(1, 50, 10) : 0
            move.append(xl[j] == -inf ? (xu[j] == inf && g.chance(0.5) ? size : -size) : xu[j] == inf ? size : 0)
            c.append(typed(-50, 50, 10))
        }
        func along(_ row: [Double]) -> Double { zip(row, move).reduce(0) { $0 + $1.0 * $1.1 } }
        if abs(along(c)) < 0.01 { c[0] += c[0] < 0 ? -1.5 : 1.5 }
        if along(c) > 0 { c = c.map { -$0 } }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = [], own: [(row: Int, value: Double)] = []
        for i in 0..<m {
            var row = (0..<n).map { _ in g.chance(filled) ? typed(-999, 999, 100) : 0 }
            if along(row) < 0 { row = row.map { -$0 } }
            let value = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
            if along(row) < 0.01 {
                (rl, ru) = (rl + [-inf], ru + [inf])
            } else if g.chance(0.4) {
                own.append((i, -typed(1, 999, 100)))
                let side = ((value + own.last!.value * typed(1, 100, 10)) * 100).rounded() / 100
                (rl, ru) = (rl + [side], ru + [g.chance(0.7) ? side : side + typed(1, 300, 100)])
            } else {
                (rl, ru) = (rl + [((value - typed(0, 300, 100)) * 100).rounded(.down) / 100], ru + [inf])
                if g.chance(0.5) {
                    row = row.map { -$0 }
                    (rl[i], ru[i]) = (-inf, -rl[i])
                }
            }
            rows.append(row)
        }
        for (k, balance) in own.enumerated() {
            for i in 0..<m { rows[i].append(i == balance.row ? balance.value : 0) }
            (xl, xu, c) = (xl + [0], xu + [inf], c + [k % 2 == 0 ? 0 : -0.1])
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [])
    }
}

enum Random18 {
    static func randomModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: 90_000 + seed)
        let m = Int.random(in: 2...5, using: &rng), n = Int.random(in: 2...6, using: &rng)
        var rows: [[Double]] = (0..<m).map { _ in
            (0..<n).map { _ in Bool.random(using: &rng) ? Double(Int.random(in: -2...2, using: &rng)) : 0 }
        }
        var rl: [Double] = [], ru: [Double] = []
        for _ in 0..<m {
            let b = Double(Int.random(in: -3...4, using: &rng))
            switch Int.random(in: 0..<3, using: &rng) {
            case 0: rl.append(b); ru.append(.infinity)
            case 1: rl.append(-.infinity); ru.append(b)
            default: rl.append(b); ru.append(b + Double(Int.random(in: 0...2, using: &rng)))
            }
        }
        if Bool.random(using: &rng), m > 0 {
            let k = Int.random(in: 0..<m, using: &rng)
            rows.append(rows[k].map { 2 * $0 })
            let b = Double(Int.random(in: -6...8, using: &rng))
            if Bool.random(using: &rng) { rl.append(b); ru.append(.infinity) } else { rl.append(-.infinity); ru.append(b) }
        }
        var nn = n
        if Bool.random(using: &rng) {
            let k = Int.random(in: 0..<n, using: &rng)
            for i in rows.indices { rows[i].append(rows[i][k]) }
            nn += 1
        }
        if Bool.random(using: &rng) {
            let i = Int.random(in: 0..<rows.count, using: &rng)
            for r in rows.indices { rows[r].append(r == i ? 1 : 0) }
            nn += 1
        }
        var c = (0..<nn).map { _ in Double(Int.random(in: -2...2, using: &rng)) }
        var xl = [Double](repeating: 0, count: nn), xu = [Double](repeating: .infinity, count: nn)
        for j in 0..<nn {
            switch Int.random(in: 0..<4, using: &rng) {
            case 0: xl[j] = -.infinity
            case 1: xu[j] = Double(Int.random(in: 1...3, using: &rng))
            default: break
            }
        }
        if nn > n, Bool.random(using: &rng) { c[nn - 1] = 0 }
        var t: [(row: Int, col: Int, value: Double)] = []
        for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: nn, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }
}

func keptBases(_ count: Int) -> [(seed: UInt64, base: PlantedInstance)] {
    var kept: [(seed: UInt64, base: PlantedInstance)] = []
    var seed: UInt64 = 0
    while kept.count < count && seed < UInt64(4 * count) {
        let base = InstanceGenerator.certificateBase(seed)
        if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) }
        seed += 1
    }
    return kept
}
