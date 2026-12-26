@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import Foundation

func nano() -> UInt64 { clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) }
/// Design A as a probe: what a look at an optimal end finds, with its counts.
struct Look { var candidates = 0, tried = 0, open = 0, whole = 0; var ray: [Double]?; var largestThin = 0.0; var factored = false; var seconds = 0.0; var scan = 0.0; var beyond = 0 }
/// `noise`: a wrong sign counts from noise·ulp·terms on. `most`: the most columns that are solved for.
func look(_ s: Simplex, _ answer: SimplexAnalysis, on lp: CompiledLP, noise: Double = 64, most: Int = 1_000_000) -> Look {
    var out = Look()
    let from = nano()
    defer { out.seconds = Double(nano() - from) / 1e9 }
    guard answer.status == .optimal, let dual = answer.dual, answer.basis.basic.count == lp.m, answer.basis.status.count == lp.n + lp.m else { return out }
    let flip: Double = lp.sense == .maximize ? -1 : 1
    let y = dual.map { flip * $0 }
    var found: [(j: Int, sigma: Double, share: Double)] = []
    for j in 0..<lp.n + lp.m {
        let status = answer.basis.status[j]
        if status == .basic || status == .fixed { continue }
        var d = 0.0, terms = 0.0
        if j < lp.n {
            d = lp.c[j]; terms = abs(d)
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { let t = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]; d -= t; terms += abs(t) }
        } else { d = y[j - lp.n]; terms = abs(d) }
        let (lo, hi) = j < lp.n ? (lp.xl[j], lp.xu[j]) : (lp.rl[j - lp.n], lp.ru[j - lp.n])
        guard lo != hi else { continue }
        // Up where the column has no upper bound and its cost falls, down where it has no lower one.
        let sigma: Double
        if d < 0, hi == .infinity { sigma = 1 } else if d > 0, lo == -.infinity { sigma = -1 } else { continue }
        let wrong = abs(d)
        guard wrong > noise * Double.ulpOfOne * terms, wrong > 0 else { continue }
        out.largestThin = max(out.largestThin, wrong)
        if wrong > 1e-7 { out.beyond += 1 }
        found.append((j, sigma, wrong))
    }
    out.scan = Double(nano() - from) / 1e9
    out.candidates = found.count
    guard !found.isEmpty else { return out }
    var factor = s.makeFactorization(rows: lp.m)
    do throws(NumericalError) { try factor.refactor(basic: answer.basis.basic, lp: lp) } catch { return out }
    out.factored = true
    let head = answer.basis.basic.map(Int.init)
    for f in found.sorted(by: { $0.share > $1.share }).prefix(most) {
        out.tried += 1
        var v = [Double](repeating: 0, count: lp.m)
        if f.j < lp.n { for p in lp.a.colStart[f.j]..<lp.a.colStart[f.j + 1] { v[Int(lp.a.rowIndex[p])] = lp.a.values[p] } } else { v[f.j - lp.n] = -1 }
        factor.ftran(&v)
        let largest = v.reduce(1) { max($0, abs($1)) }
        var ray = [Double](repeating: 0, count: lp.n)
        if f.j < lp.n { ray[f.j] = f.sigma }
        var stopped = false
        for k in 0..<lp.m {
            let r = -f.sigma * v[k]
            guard abs(r) > 1e-9 * largest else { continue }
            let j = head[k]
            let (lo, hi) = j < lp.n ? (lp.xl[j], lp.xu[j]) : (lp.rl[j - lp.n], lp.ru[j - lp.n])
            if r > 0 ? hi != .infinity : lo != -.infinity { stopped = true; break }
            if j < lp.n { ray[j] = r }
        }
        if stopped { continue }
        out.open += 1
        if let w = lp.wholeRay(near: ray) { out.whole += 1; if out.ray == nil { out.ray = w } }
    }
    return out
}
func fallShare(_ lp: CompiledLP, _ ray: [Double]) -> Double {
    var fall = 0.0, largest = 0.0
    for j in ray.indices { fall -= lp.c[j] * ray[j]; largest = max(largest, abs(ray[j])) }
    return fall / largest
}
