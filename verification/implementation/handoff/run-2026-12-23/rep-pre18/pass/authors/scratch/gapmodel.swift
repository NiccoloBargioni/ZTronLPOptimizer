@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPTestSupport
import Foundation

/// A healthy small LP made around a point, one of its rows a second time at `lambda` times its size with the opposite side
/// `gap` beyond the first one's, in the units of the first row.
func gapModel(_ seed: Int) -> (lp: CompiledLP, gap: Double, lambda: Double) {
    var g = SeededGenerator(seed: 0x9A9_0000 &+ UInt64(seed))
    let n = g.integer(in: 2...5), m = g.integer(in: 1...4)
    let at = (0..<n).map { _ in (g.uniform(in: -5...5) * 100).rounded() / 100 }
    var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
    for _ in 0..<m {
        let row = (0..<n).map { _ in g.chance(0.7) ? (g.uniform(in: -5...5) * 100).rounded() / 100 : 0 }
        let v = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
        rows.append(row); rl.append(g.chance(0.5) ? v - g.uniform(in: 0...3) : -inf); ru.append(v + g.uniform(in: 0...3))
    }
    var twin = (0..<n).map { _ in (g.uniform(in: 0.1...5) * 100).rounded() / 100 * (g.chance(0.5) ? 1 : -1) }
    if g.chance(0.3) { twin[0] = 0 }
    let v = zip(twin, at).reduce(0) { $0 + $1.0 * $1.1 }
    let gap = pow(10, g.uniform(in: -13 ... -3)) * max(1, abs(v)) * (g.chance(0.8) ? 1 : -1)
    let lambda = [1e-6, 1e-3, 0.5, 1, 3, 1000, 1e6][g.integer(in: 0...6)] * (g.chance(0.5) ? 1 : -1)
    rows.append(twin); rl.append(v); ru.append(g.chance(0.5) ? inf : v + 1)
    rows.append(twin.map { lambda * $0 })
    let side = lambda * (v - gap)
    if lambda > 0 { rl.append(-inf); ru.append(side) } else { rl.append(side); ru.append(inf) }
    let xl = at.map { g.chance(0.3) ? -inf : $0 - g.uniform(in: 0...4) }, xu = at.map { g.chance(0.5) ? inf : $0 + g.uniform(in: 0...4) }
    let c = (0..<n).map { _ in (g.uniform(in: -5...5) * 10).rounded() / 10 }
    return (Handed.model(rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu), gap, lambda)
}
