@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import Foundation

/// The bound of `mostFall3` with what `noise` units of roundoff on a column's terms can be left out: a reduced cost, and what a
/// row's multiplier puts on a column.
func mostFall4(_ d: [Double], on lp: CompiledLP, noise: Double, passes: Int = 3) -> Double {
    let (n, m) = (lp.n, lp.m)
    var least = [Double](repeating: 0, count: n)
    var columns = 0.0
    for j in 0..<n {
        var terms = abs(lp.c[j])
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { terms += abs(lp.a.values[p] * d[n + Int(lp.a.rowIndex[p])]) }
        least[j] = noise * Double.ulpOfOne * terms
        if d[j] < 0 ? lp.xu[j] == .infinity : (d[j] > 0 && lp.xl[j] == -.infinity), abs(d[j]) > least[j] { columns += abs(d[j]) }
    }
    var wrong: [Int] = []
    for i in 0..<m { let y = d[n + i]; if y < 0 ? lp.ru[i] == .infinity : (y > 0 && lp.rl[i] == -.infinity) { wrong.append(i) } }
    var most = Double.infinity
    for _ in 0..<passes {
        var sum = columns
        for i in wrong {
            let y = d[n + i], up: Double = y < 0 ? 1 : -1
            for p in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
                let j = Int(lp.aT.rowIndex[p]), a = up * lp.aT.values[p]
                if a > 0 ? lp.xu[j] != .infinity : lp.xl[j] != -.infinity { continue }
                guard abs(a * y) > least[j] else { continue }
                let against = a > 0 ? d[j] : -d[j]
                sum += abs(a * y) * (against > 0 ? min(1, most / against) : 1)
            }
        }
        if sum >= most { break }
        most = sum
    }
    return most
}
