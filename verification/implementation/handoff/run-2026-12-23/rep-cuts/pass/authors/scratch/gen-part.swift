// Scratch of the closing review of CUT-06 (not delivered): its own generator, with weight on
// the free columns, and a dump of every finished cut for an exact check in Python.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

struct C6RNG {
    var a: UInt64
    var b: UInt64
    init(seed: UInt64) { a = seed &* 0x2545F4914F6CDD1D &+ 1; b = seed ^ 0xDEADBEEFCAFEF00D }
    mutating func next() -> UInt64 {
        // xoroshiro128+
        let (s0, s1x) = (a, b)
        let result = s0 &+ s1x
        let s1 = s1x ^ s0
        a = ((s0 << 24) | (s0 >> 40)) ^ s1 ^ (s1 << 16)
        b = (s1 << 37) | (s1 >> 27)
        return result
    }
    mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int((next() >> 11) % UInt64(hi - lo + 1)) }
    mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func pick<T>(_ v: [T]) -> T { v[int(0, v.count - 1)] }
    mutating func shuffled(_ n: Int) -> [Int] {
        var v = Array(0..<n)
        for i in stride(from: n - 1, to: 0, by: -1) { v.swapAt(i, int(0, i)) }
        return v
    }
}

nonisolated(unsafe) var c6CurrentID = -1
private let env6 = ProcessInfo.processInfo.environment
    var shape: Int
    var free: [Int]
    var explicit: [Int]? = nil
}

/// Shape 9: free columns defined by rows of their own from a one-sided column j, and a row 0
/// in which the entry of j cancels what the free columns bring: the tableau row of the integer
/// column has (nearly) nothing on j, so that the cut must be flat along the ray of j.
func c6Cancel(_ g: inout C6RNG) -> C6Problem {
    let f = g.int(1, 2)
    let extraCols = g.int(0, 2), extraRows = g.int(0, 2)
    let n = 2 + f + extraCols, m = 1 + f + extraRows
    let perm = g.shuffled(n)
    let colB = perm[0], colJ = perm[1]
    let colK = (0..<f).map { perm[2 + $0] }
    let others = (0..<extraCols).map { perm[2 + f + $0] }
    var isInt = [Bool](repeating: false, count: n)
    var xl = [Double](repeating: 0, count: n), xu = [Double](repeating: 0, count: n)
    var z = [Double](repeating: 0, count: n)
    isInt[colB] = true
    z[colB] = Double(g.int(-3, 6))
    switch g.int(0, 4) {
    case 0: (xl[colB], xu[colB]) = (-.infinity, .infinity)
    case 1: (xl[colB], xu[colB]) = (z[colB] - 3, .infinity)
    default: (xl[colB], xu[colB]) = (z[colB] - Double(g.int(1, 5)), z[colB] + Double(g.int(1, 5)))
    }
    isInt[colJ] = g.chance(0.4)
    switch g.int(0, 5) {
    case 0, 1: (xl[colJ], xu[colJ]) = (0, .infinity)
    case 2: (xl[colJ], xu[colJ]) = (-.infinity, 0)
    case 3: (xl[colJ], xu[colJ]) = (0, g.pick([1e9, 1e12, 1e15]))
    case 4: (xl[colJ], xu[colJ]) = (g.pick([-1e9, -1e12, -3, 2]), .infinity)
    default: (xl[colJ], xu[colJ]) = (-.infinity, g.pick([5, 1e10, -7]))
    }
    z[colJ] = xl[colJ].isFinite ? xl[colJ] : xu[colJ]
    for k in colK {
        isInt[k] = g.chance(0.2)
        (xl[k], xu[k]) = (-.infinity, .infinity)
    }
    for o in others {
        isInt[o] = g.chance(0.5)
        z[o] = isInt[o] ? Double(g.int(-2, 5)) : Double(g.int(-8, 16)) / 4
        switch g.int(0, 4) {
        case 0: (xl[o], xu[o]) = (z[o], .infinity)
        case 1: (xl[o], xu[o]) = (-.infinity, z[o])
        case 2: (xl[o], xu[o]) = (z[o] - 1e9, z[o] + 2)
        default: (xl[o], xu[o]) = (z[o] - Double(g.int(0, 3)), z[o] + Double(g.int(0, 3)))
        }
    }
    var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    let e0: Double = g.pick([1, 1, 1, 2, -1, 0.5])
    rows[0][colB] = e0
    var w = 0.0
    for (t, k) in colK.enumerated() {
        let a: Double = g.pick([0.1, 0.3, 1.0 / 3, 3, 0.7, 5, 1e-3, 7e5, -0.1, -1.0 / 7, 1, 0.75, 1e-9])
        let p: Double = g.pick([1, 2, 0.5, -1, -4, 1, 3, 0.1])
        let v: Double = g.pick([1, 2, 4, 0.5, 8, -2, 3, 1e6, 0.3])
        rows[0][k] = a
        rows[1 + t][k] = p
        rows[1 + t][colJ] = -v
        w -= a * v / p
        // A chain: the second free column's row holds the first as well, now and then.
        if t == 1 && g.chance(0.4) {
            let q: Double = g.pick([1, -2, 0.5, 0.1])
            rows[2][colK[0]] = q
            // x_k1 = (v1 / p1)·x_j, so row 2 gives x_k2 = (v2 − q·v1/p1)/p2 · x_j.
            let v1p1 = -rows[1][colJ] / rows[1][colK[0]]
            w += a * v / p
            w -= a * (v - q * v1p1) / p
        }
    }
    if g.chance(0.85) { rows[0][colJ] = w } else { rows[0][colJ] = w * (1 + g.pick([1e-12, -1e-9, 0x1p-50])) }
    for o in others {
        for i in 0..<(1 + f) where g.chance(0.6) { rows[i][o] = Double(g.pick([-3, -1, 1, 2, 5])) * g.pick([1, 0.1, 0.25, 1.0 / 3]) }
    }
    for i in (1 + f)..<m {
        for j in 0..<n where g.chance(0.6) { rows[i][j] = Double(g.pick([-3, -2, -1, 1, 2, 4])) * g.pick([1, 0.1, 0.5, 1.0 / 3]) }
        if rows[i].allSatisfy({ $0 == 0 }) { rows[i][colB] = 1 }
    }
    // The free columns at the reference point follow from their rows; row 0 gets a fraction.
    for (t, k) in colK.enumerated() {
        var rest = 0.0
        for j in 0..<n where j != k { rest += rows[1 + t][j] * z[j] }
        z[k] = -rest / rows[1 + t][k]
    }
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        var act = 0.0
        for j in 0..<n { act += rows[i][j] * z[j] }
        let frac: Double = i == 0 ? g.pick([0.5, 0.25, 0.3, 0.75, 1.0 / 3, 0.9]) * e0 : 0
        let slackOffs: [Double] = [0, 0.5, 1, 3]
        switch i < 1 + f ? g.pick([0, 0, 0, 1, 2, 3]) : g.pick([0, 1, 2, 3, 2, 3]) {
        case 0: rl.append(act + frac); ru.append(act + frac)
        case 1: rl.append(act + frac - g.pick(slackOffs)); ru.append(act + frac)
        case 2: rl.append(-.infinity); ru.append(act + frac)
        default: rl.append(act + frac); ru.append(.infinity)
        }
    }
    let c = (0..<n).map { _ in Double(g.int(-3, 3)) }
    let lp = denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: (0..<n).filter { isInt[$0] })
    let basic = ([colB] + colK + ((1 + f)..<m).map { n + $0 }).sorted()
    return C6Problem(lp: lp, rows: rows, isInt: isInt, z: z, shape: 9, free: colK.sorted(), explicit: basic)
}

/// Shapes: 0 chain of free columns, 1 cycle of free columns, 2 an integer free column,
/// 3 free columns whose rows have one side only, 4 tiny and huge entries, 5 bounds of 1e9 to
/// 1e15, 6 free columns sharing every row, 7 rows that nearly cancel, 8 plain.
func c6Problem(_ g: inout C6RNG) -> C6Problem {
    let n = g.int(2, 7), m = g.int(1, 5)
    let shape = g.int(0, 8)
    var isInt = (0..<n).map { _ in g.chance(0.5) }
    var kind = (0..<n).map { _ in g.pick([0, 0, 0, 0, 1, 1, 2, 2, 3, 4]) }
    var free: [Int] = []
    if shape <= 3 || shape == 6 || g.chance(0.3) {
        let f = min(n - 1, g.int(1, 3))
        free = Array(g.shuffled(n)[0..<f])
        for j in free { kind[j] = 3 }
        if shape == 2 { isInt[free[0]] = true } else { for j in free { isInt[j] = g.chance(0.25) } }
    }
    free = (0..<n).filter { kind[$0] == 3 }
    if !isInt.contains(true) { isInt[g.int(0, n - 1)] = true }
    var z = [Double](repeating: 0, count: n)
    var xl = z, xu = z
    let big = shape == 5 || g.chance(0.15)
    for j in 0..<n {
        z[j] = isInt[j] ? Double(g.int(-4, 9)) : g.pick([Double(g.int(-20, 40)) / 4, Double(g.int(-9, 20)) / 3, Double(g.int(-30, 60)) / 10])
        var below = isInt[j] ? Double(g.int(0, 6)) : Double(g.int(0, 24)) / 4
        var above = isInt[j] ? Double(g.int(0, 6)) : Double(g.int(0, 24)) / 4
        if big && g.chance(0.6) {
            let b: Double = g.pick([1e9, 1e10, 1e12, 1e15, 4.5e13, 7e9, 0x1p40])
            switch g.int(0, 2) {
            case 0: below = b
            case 1: above = b
            default: (below, above) = (b, b)
            }
        }
        (xl[j], xu[j]) = (z[j] - below, z[j] + above)
        if isInt[j] { (xl[j], xu[j]) = (xl[j].rounded(.down), xu[j].rounded(.up)) }
        switch kind[j] {
        case 1: xu[j] = .infinity
        case 2: xl[j] = -.infinity
        case 3: (xl[j], xu[j]) = (-.infinity, .infinity)
        case 4: xu[j] = xl[j]
        default: break
        }
    }
    func entry(_ g: inout C6RNG) -> Double {
        var v: Double
        switch g.int(0, 11) {
        case 0...4: v = Double(g.pick([-5, -3, -2, -1, 1, 1, 2, 3, 4, 6]))
        case 5, 6: v = Double(g.pick([-7, -3, -1, 1, 3, 5, 9])) / Double(g.pick([2, 4, 8, 16]))
        case 7, 8: v = 0.1 * Double(g.pick([-17, -7, -3, -1, 1, 3, 7, 13]))
        case 9: v = Double(g.pick([-7, -4, -2, -1, 1, 2, 5, 8])) / 3
        default: v = Double(g.pick([-11, -5, -1, 1, 6, 13])) / 7
        }
        if shape == 4 || g.chance(0.06) {
            switch g.int(0, 4) {
            case 0: v *= g.pick([1e-7, 1e-9, 1e-12, 3e-6, 0x1p-30])
            case 1: v *= g.pick([1e6, 1e8, 1e10, 7e5, 0x1p33])
            case 2: v *= g.pick([1e-3, 1e3])
            default: break
            }
        }
        return v
    }
    var rows: [[Double]] = []
    var rl: [Double] = [], ru: [Double] = []
    for i in 0..<m {
        var row = [Double](repeating: 0, count: n)
        if shape == 7 && i > 0 && g.chance(0.6) {
            row = rows[i - 1]
            let j = g.int(0, n - 1)
            row[j] = row[j] * (1 + g.pick([1e-9, -1e-12, 1e-6, 0x1p-40])) + g.pick([0, 0, 1e-8, 1])
        } else {
            let density = g.pick([0.35, 0.55, 0.8])
            for j in 0..<n where g.chance(density) { row[j] = entry(&g) }
            if !free.isEmpty {
                let f = free.count
                switch shape {
                case 0:     // chain: row i holds free i and i + 1
                    for j in free { row[j] = 0 }
                    row[free[i % f]] = entry(&g)
                    if (i % f) + 1 < f { row[free[(i % f) + 1]] = entry(&g) }
                case 1:     // cycle
                    for j in free { row[j] = 0 }
                    row[free[i % f]] = entry(&g)
                    row[free[(i + 1) % f]] = entry(&g)
                case 6:     // every row holds every free column
                    for j in free { row[j] = entry(&g) }
                default:
                    if g.chance(0.7) { row[g.pick(free)] = entry(&g) }
                }
            }
            if row.allSatisfy({ $0 == 0 }) { row[g.int(0, n - 1)] = 1 }
        }
        var act = 0.0
        for j in 0..<n { act += row[j] * z[j] }
        let offs: [Double] = [0, 0, 0.5, 0.25, 1, 2, 0.1, 1.0 / 3, 3.75, 0.01, 6]
        let touchesFree = free.contains { row[$0] != 0 }
        var rowKind = g.pick([0, 0, 0, 1, 2, 2, 3, 3, 4])   // 0 equality, 1 range, 2 ≤, 3 ≥, 4 free
        if shape == 3 && touchesFree { rowKind = g.pick([2, 3]) }
        if rowKind == 4 && !g.chance(0.4) { rowKind = 0 }
        switch rowKind {
        case 0: rl.append(act); ru.append(act)
        case 1: rl.append(act - g.pick(offs)); ru.append(act + g.pick(offs))
        case 2: rl.append(-.infinity); ru.append(act + g.pick(offs))
