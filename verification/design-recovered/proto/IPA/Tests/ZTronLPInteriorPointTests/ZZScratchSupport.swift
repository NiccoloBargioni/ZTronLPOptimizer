// SCRATCH (not part of the plan): ports of the probe generators, for exploration only.
import Foundation
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

let sInf = Double.infinity

func sDenseLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: c,
        xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: .infinity, count: n),
        rl: rl, ru: ru)
}

func sName(_ s: SolveStatus) -> String {
    switch s {
    case .optimal: return "optimal"
    case .infeasible: return "infeasible"
    case .unbounded: return "unbounded"
    case .infeasibleOrUnbounded: return "infOrUnb"
    case .feasible(let r): return "feasible(\(r))"
    case .noSolution(let r): return "noSolution(\(r))"
    case .numericalFailure(let m): return "numFail[\(m.prefix(60))]"
    }
}

func sE(_ v: Double) -> String { String(format: "%.3e", v) }

// Cycle A generator.
struct RngA {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func gaussian() -> Double {
        let u1 = max(uniform(), 1e-300), u2 = uniform()
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }
}

func randomOrthogonalA(_ m: Int, _ rng: inout RngA) -> [Double] {
    var q = (0..<(m * m)).map { _ in rng.gaussian() }
    for j in 0..<m {
        for _ in 0..<2 {
            for k in 0..<j {
                var dot = 0.0
                for i in 0..<m { dot += q[k * m + i] * q[j * m + i] }
                for i in 0..<m { q[j * m + i] -= dot * q[k * m + i] }
            }
        }
        var norm = 0.0
        for i in 0..<m { norm += q[j * m + i] * q[j * m + i] }
        norm = norm.squareRoot()
        for i in 0..<m { q[j * m + i] /= norm }
    }
    return q
}

func matrixWithConditionA(_ m: Int, kappa2: Double, _ rng: inout RngA) -> [Double] {
    let u = randomOrthogonalA(m, &rng)
    let v = randomOrthogonalA(m, &rng)
    var sigma = [Double](repeating: 1, count: m)
    for k in 0..<m { sigma[k] = m == 1 ? 1 : pow(kappa2, -Double(k) / Double(m - 1)) }
    var a = [Double](repeating: 0, count: m * m)
    for j in 0..<m {
        for i in 0..<m {
            var s = 0.0
            for k in 0..<m { s += u[k * m + i] * sigma[k] * v[k * m + j] }
            a[j * m + i] = s
        }
    }
    return a
}

/// illone / illfree model of cycle A: A x = A·1, c = factor·Aᵀ1, columns free or boxed [-10, 10].
func illModelA(m: Int, kappa: Double, factor: Double, seed: Int, free: Bool) -> CompiledLP {
    var rng = RngA(UInt64(1000 + seed))
    let a = matrixWithConditionA(m, kappa2: kappa, &rng)
    var entries: [(row: Int, col: Int, value: Double)] = []
    var b = [Double](repeating: 0, count: m)
    var c = [Double](repeating: 0, count: m)
    for j in 0..<m { for i in 0..<m { entries.append((i, j, a[j * m + i])); b[i] += a[j * m + i]; c[j] += factor * a[j * m + i] } }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: c,
        xl: [Double](repeating: free ? -.infinity : -10, count: m), xu: [Double](repeating: free ? .infinity : 10, count: m), rl: b, ru: b)
}

// Cycle B generator.
struct RngB {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x1234_5678_9ABC_DEF1 }
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func u() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func u(_ a: Double, _ b: Double) -> Double { a + (b - a) * u() }
    mutating func chance(_ p: Double) -> Bool { u() < p }
    mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() % UInt64(b - a + 1)) }
}

func makeSparseB(_ rng: inout RngB, m: Int, n: Int, density: Double, spread: Double) -> [[Double]] {
    var a = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    let rs = (0..<m).map { _ in pow(10, spread * rng.u(-1, 1)) }
    let cs = (0..<n).map { _ in pow(10, spread * rng.u(-1, 1)) }
    for i in 0..<m {
        for j in 0..<n where rng.chance(density) {
            a[i][j] = (rng.chance(0.5) ? 1 : -1) * rng.u(0.1, 1) * rs[i] * cs[j]
        }
    }
    for i in 0..<m where a[i].allSatisfy({ $0 == 0 }) {
        let j = rng.int(0, n - 1); a[i][j] = rng.u(0.2, 1) * rs[i] * cs[j]
    }
    for j in 0..<n where (0..<m).allSatisfy({ a[$0][j] == 0 }) {
        let i = rng.int(0, m - 1); a[i][j] = -rng.u(0.2, 1) * rs[i] * cs[j]
    }
    return a
}

func compileB(_ a: [[Double]], c: [Double], c0: Double = 0, xl: [Double], xu: [Double], rl: [Double], ru: [Double]) -> CompiledLP {
    let m = a.count, n = c.count
    var e: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m { for j in 0..<n where a[i][j] != 0 { e.append((i, j, a[i][j])) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, e), c: c, c0: c0, xl: xl, xu: xu, rl: rl, ru: ru)
}

/// knownOptimum of cycle B with default options (density 0.3, free, ranged, equality, infinite bounds).
func knownOptimumB(seed: UInt64, m: Int, n: Int, spread: Double) -> (lp: CompiledLP, objective: Double, x: [Double]) {
    var rng = RngB(seed)
    let a = makeSparseB(&rng, m: m, n: n, density: 0.3, spread: spread)
    var x = [Double](repeating: 0, count: n), xl = x, xu = x, d = x
    var nBasicLike = 0
    for j in 0..<n {
        let t = rng.u()
        if t < 0.25 && nBasicLike < m / 2 {
            nBasicLike += 1
            x[j] = rng.u(-5, 5)
            xl[j] = rng.chance(0.3) ? -.infinity : x[j] - rng.u(0.5, 3)
            xu[j] = rng.chance(0.3) ? .infinity : x[j] + rng.u(0.5, 3)
            d[j] = 0
        } else if t < 0.55 {
            x[j] = rng.u(-3, 3).rounded()
            xl[j] = x[j]
            xu[j] = rng.chance(0.4) ? .infinity : x[j] + rng.u(1, 5)
            d[j] = rng.u(0.1, 2)
        } else if t < 0.8 {
            x[j] = rng.u(-3, 3).rounded()
            xu[j] = x[j]
            xl[j] = rng.chance(0.4) ? -.infinity : x[j] - rng.u(1, 5)
            d[j] = -rng.u(0.1, 2)
        } else if t < 0.9 {
            x[j] = rng.u(-2, 2)
            xl[j] = x[j]; xu[j] = x[j]
            d[j] = rng.u(-1, 1)
        } else if nBasicLike < m / 2 {
            nBasicLike += 1
            x[j] = rng.u(-5, 5)
            xl[j] = -.infinity; xu[j] = .infinity
            d[j] = 0
        } else {
            x[j] = 0; xl[j] = 0; xu[j] = .infinity; d[j] = rng.u(0.1, 2)
        }
    }
    var r = [Double](repeating: 0, count: m)
    for i in 0..<m { for j in 0..<n { r[i] += a[i][j] * x[j] } }
    var rl = r, ru = r, y = [Double](repeating: 0, count: m)
    for i in 0..<m {
        let t = rng.u()
        if t < 0.25 {
            rl[i] = rng.chance(0.4) ? -.infinity : r[i] - rng.u(0.5, 3)
            ru[i] = (rl[i] == -.infinity || rng.chance(0.5)) ? r[i] + rng.u(0.5, 3) : .infinity
            y[i] = 0
        } else if t < 0.55 {
            rl[i] = r[i]
            ru[i] = rng.chance(0.3) ? r[i] + rng.u(1, 5) : .infinity
            y[i] = rng.u(0.1, 2)
        } else if t < 0.8 {
            ru[i] = r[i]
            rl[i] = rng.chance(0.3) ? r[i] - rng.u(1, 5) : -.infinity
            y[i] = -rng.u(0.1, 2)
        } else {
            rl[i] = r[i]; ru[i] = r[i]
            y[i] = rng.u(-2, 2)
        }
    }
    var c = d
    for j in 0..<n { for i in 0..<m { c[j] += a[i][j] * y[i] } }
    let c0 = rng.u(-10, 10).rounded()
    var obj = c0
    for j in 0..<n { obj += c[j] * x[j] }
    return (compileB(a, c: c, c0: c0, xl: xl, xu: xu, rl: rl, ru: ru), obj, x)
}

func farkasValueProbe(_ lp: CompiledLP, _ r: [Double]) -> Double {
    var value = 0.0
    for i in 0..<lp.m where r[i] != 0 {
        let bound = r[i] > 0 ? lp.rl[i] : lp.ru[i]
        if bound.isInfinite { return -.infinity }
        value += r[i] * bound
    }
    let z = lp.a.multiplyTranspose(r)
    for j in 0..<lp.n where z[j] != 0 {
        let bound = z[j] > 0 ? lp.xu[j] : lp.xl[j]
        if bound.isInfinite { return -.infinity }
        value -= z[j] * bound
    }
    return value
}

func describe(_ label: String, _ lp: CompiledLP, _ a: InteriorPointAnalysis) -> String {
    var line = "\(label): \(sName(a.status)) it=\(a.iterations) mu=\(sE(a.finalMu)) pr=\(sE(a.primalResidual)) dr=\(sE(a.dualResidual))"
    if let x = a.primal {
        let v = lp.maxViolation(at: x)
        line += " viol=(b \(sE(v.bounds)), r \(sE(v.rows)))"
    }
    if let o = a.objectiveValue { line += " obj=\(o)" }
    if let x = a.crossover {
        line += " xo=\(sName(x.status))/\(x.iterations)"
        if let ray = x.dualRay { line += " farkas=\(sE(farkasValueProbe(lp, ray)))" }
    }
    if !a.warnings.isEmpty { line += " W=\(a.warnings.map { String($0.prefix(70)) })" }
    return line
}
