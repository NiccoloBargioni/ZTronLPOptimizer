@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPTestSupport
import Foundation

/// As `gapModel`, with rows whose terms are up to 1e7 times their sides at the point the model is made around: the engine's rule, which
/// grows with the terms, lets a point miss such a side by much more than the checker does. The gap goes from 1e-9 to 1 of what the terms allow the engine.
func bigModel(_ seed: Int) -> (lp: CompiledLP, gap: Double, terms: Double) {
    var g = SeededGenerator(seed: 0xB16_0000 &+ UInt64(seed))
    let n = g.integer(in: 2...5), m = g.integer(in: 1...4)
    var at = (0..<n).map { _ in (g.uniform(in: -5...5) * 100).rounded() / 100 }
    let size = pow(10, Double(g.integer(in: 1...7)))
    var twin = (0..<n).map { _ in (g.uniform(in: 0.5...5) * 100).rounded() / 100 * (g.chance(0.5) ? 1 : -1) * size }
    if g.chance(0.3), n > 2 { twin[0] = 0 }
    // The terms of the row cancel at the point.
    let rest = zip(twin, at).dropLast().reduce(0) { $0 + $1.0 * $1.1 }
    at[n - 1] = (g.uniform(in: -2...2) - rest) / twin[n - 1]
    var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
    for _ in 0..<m {
        let row = (0..<n).map { _ in g.chance(0.7) ? (g.uniform(in: -5...5) * 100).rounded() / 100 : 0 }
        let v = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
        rows.append(row); rl.append(g.chance(0.5) ? v - g.uniform(in: 0...3) : -inf); ru.append(v + g.uniform(in: 0...3))
    }
    let v = zip(twin, at).reduce(0) { $0 + $1.0 * $1.1 }
    let terms = zip(twin, at).reduce(0) { $0 + abs($1.0 * $1.1) }
    let gap = pow(10, g.uniform(in: -9 ... 1)) * 1e-7 * terms * (g.chance(0.85) ? 1 : -1)
    let lambda = [1e-3, 0.5, 3, 1000][g.integer(in: 0...3)] * (g.chance(0.5) ? 1 : -1)
    rows.append(twin); rl.append(v); ru.append(g.chance(0.5) ? inf : v + 1)
    var other = twin.map { lambda * $0 }
    // In half of the models the second row is the first one plus one of the others: no rule sees a duplicate.
    var side = lambda * (v - gap)
    if g.chance(0.5) {
        let k = g.integer(in: 0...(m - 1))
        for j in 0..<n { other[j] += rows[k][j] }
        side += lambda > 0 ? (rl[k].isFinite ? rl[k] : ru[k] - 4) : ru[k]
        if lambda > 0, !rl[k].isFinite { rl[k] = ru[k] - 4 }
    }
    rows.append(other)
    if lambda > 0 { rl.append(-inf); ru.append(side) } else { rl.append(side); ru.append(inf) }
    let xl = at.map { g.chance(0.3) ? -inf : $0 - g.uniform(in: 0...4) }, xu = at.map { g.chance(0.5) ? inf : $0 + g.uniform(in: 0...4) }
    let c = (0..<n).map { _ in (g.uniform(in: -5...5) * 10).rounded() / 10 }
    return (Handed.model(rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu), gap, terms)
}

/// `thin(k)` with its fall `factor` times as large.
func thinner(_ k: Int, _ factor: Double) -> CompiledLP {
    let t = thin(k)
    let last = t.lp.n - 1, largest = t.ray.max()!
    var c = t.lp.c
    c[last] -= (factor - 1) * t.fall * largest / t.ray[last]
    return t.lp.withObjective(c)
}

/// Rows that contradict each other by a gap, with two fixed columns whose large terms cancel in some of them: presolve takes these out, and the
/// engine's rule, which grows with the terms, allows the problem as given a much larger miss than the presolved one. A row is there twice, so
/// that a rule beyond v0.1 fires.
func cancelModel(_ seed: Int, wholly: Bool = false) -> (lp: CompiledLP, gap: Double, terms: Double) {
    var g = SeededGenerator(seed: 0xCA9_0000 &+ UInt64(seed))
    func entry() -> Double { (g.uniform(in: 0.3...4) * 100).rounded() / 100 * (g.chance(0.5) ? 1 : -1) }
    let n = g.integer(in: 2...4)
    let at = (0..<n).map { _ in (g.uniform(in: -3...3) * 100).rounded() / 100 }
    let large = pow(10, Double(g.integer(in: 2...7))), fixed = Double(g.integer(in: 1...5))
    var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
    var combined = [Double](repeating: 0, count: n + 2), side = 0.0
    for i in 0..<n {
        var row = (0..<n).map { _ in entry() }
        let v = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
        row += g.chance(0.6) || i == 0 ? [large, -large] : [0, 0]
        rows.append(row)
        let weight = Double(g.integer(in: 1...3)) * (g.chance(0.5) ? 1 : -1)
        for j in 0..<(wholly ? n + 2 : n) { combined[j] += weight * row[j] }
        side += weight * v
        if g.chance(0.4) { rl.append(v); ru.append(v) } else if weight > 0 { rl.append(v); ru.append(inf) } else { rl.append(-inf); ru.append(v) }
    }
    let gap = pow(10, g.uniform(in: -8 ... 0)) * (g.chance(0.85) ? 1 : -1)
    // Every row is at least (at most) its side in the direction of its weight, and the combination at most that less the gap.
    rows.append(combined); rl.append(-inf); ru.append(side - gap)
    let again = g.integer(in: 0...(n - 1)), lambda = [0.5, 2, 3, 10][g.integer(in: 0...3)]
    rows.append(rows[again].map { lambda * $0 }); rl.append(lambda * rl[again]); ru.append(lambda * ru[again])
    let c = (0..<n).map { _ in (g.uniform(in: -5...5) * 10).rounded() / 10 } + [0, 0]
    let xl = at.map { g.chance(0.2) ? -inf : $0 - g.uniform(in: 1...50) } + [fixed, fixed], xu = at.map { g.chance(0.2) ? inf : $0 + g.uniform(in: 1...50) } + [fixed, fixed]
    return (Handed.model(rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu), gap, 2 * large * fixed)
}
