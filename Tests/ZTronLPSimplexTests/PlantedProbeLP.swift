import Foundation
import Testing
import ZTronLPCore

// The planted-optimum generator of the verification probes (cycle B, slot F2: `Gen.swift` and
// `makeInstance` in `main.swift`), copied so that a seed named in a finding is the same LP
// here. A point x*, row duals y* and reduced costs d* are drawn with complementary slackness,
// the row bounds are placed around A·x* and the costs are c = Aᵀy* + d*: x* is optimal by
// construction, with value cᵀx*. Do not tidy the order of the random draws: it is the seed.

/// SplitMix64, seeded as the probe seeds it.
struct ProbeSplitMix: RandomNumberGenerator {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x0123_4567_89AB_CDEF }
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func u() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
    mutating func u(_ a: Double, _ b: Double) -> Double { a + (b - a) * u() }
    mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() % UInt64(b - a + 1)) }
    mutating func chance(_ p: Double) -> Bool { u() < p }
}

struct ProbePlantOptions {
    var density = 0.4
    var integerData = true
    var degenerate = 0.25
    var maximize = false
    var spread = 0.0
    var allowFree = true
    var allowRanged = true
}

struct ProbePlanted {
    var lp: CompiledLP
    var x: [Double]
    var opt: Double
    var m: Int
    var n: Int
}

func probePlanted(seed: UInt64, m: Int, n: Int, _ o: ProbePlantOptions) -> ProbePlanted {
    var g = ProbeSplitMix(seed)
    func coef() -> Double {
        if o.integerData { let v = Double(g.int(1, 9)); return g.chance(0.5) ? v : -v }
        let v = g.u(0.2, 5); return g.chance(0.5) ? v : -v
    }
    func val(_ a: Double, _ b: Double) -> Double { o.integerData ? Double(g.int(Int(a), Int(b))) : g.u(a, b) }
    var A = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    for i in 0..<m { for j in 0..<n where g.chance(o.density) { A[i][j] = coef() } }
    for j in 0..<n where !(0..<m).contains(where: { A[$0][j] != 0 }) { A[g.int(0, m - 1)][j] = coef() }
    for i in 0..<m where !A[i].contains(where: { $0 != 0 }) { A[i][g.int(0, n - 1)] = coef() }
    if o.spread > 0 {
        let rs = (0..<m).map { _ in pow(10, g.u(-o.spread, o.spread)) }
        let cs = (0..<n).map { _ in pow(10, g.u(-o.spread, o.spread)) }
        for i in 0..<m { for j in 0..<n { A[i][j] *= rs[i] * cs[j] } }
    }
    var xl = [Double](repeating: 0, count: n), xu = [Double](repeating: .infinity, count: n)
    var x = [Double](repeating: 0, count: n), d = [Double](repeating: 0, count: n)
    func pos() -> Double { g.chance(o.degenerate) ? 0 : val(1, 6) }
    for j in 0..<n {
        let kind = g.int(0, o.allowFree ? 7 : 6)
        switch kind {
        case 0, 1:
            xl[j] = 0; xu[j] = .infinity
            if g.chance(0.5) { x[j] = 0; d[j] = pos() } else { x[j] = val(1, 5); d[j] = 0 }
        case 2:
            xl[j] = val(-5, 5); xu[j] = .infinity
            if g.chance(0.5) { x[j] = xl[j]; d[j] = pos() } else { x[j] = xl[j] + val(1, 4); d[j] = 0 }
        case 3:
            xl[j] = -.infinity; xu[j] = g.chance(0.5) ? 0 : val(-4, 4)
            if g.chance(0.5) { x[j] = xu[j]; d[j] = -pos() } else { x[j] = xu[j] - val(1, 4); d[j] = 0 }
        case 4, 5:
            xl[j] = val(-4, 2); xu[j] = xl[j] + val(1, 6)
            let r = g.int(0, 2)
            if r == 0 { x[j] = xl[j]; d[j] = pos() } else if r == 1 { x[j] = xu[j]; d[j] = -pos() } else {
                x[j] = o.integerData ? xl[j] : g.u(xl[j], xu[j])
                if o.integerData {
                    if xu[j] - xl[j] >= 2 { x[j] = xl[j] + Double(g.int(1, Int(xu[j] - xl[j]) - 1)) }
                }
                d[j] = 0
            }
        case 6:
            xl[j] = val(-3, 3); xu[j] = xl[j]; x[j] = xl[j]
            d[j] = o.integerData ? Double(g.int(-5, 5)) : g.u(-5, 5)
        default:
            xl[j] = -.infinity; xu[j] = .infinity; x[j] = val(-4, 4); d[j] = 0
        }
    }
    var s = [Double](repeating: 0, count: m)
    for i in 0..<m { for j in 0..<n { s[i] += A[i][j] * x[j] } }
    var rl = [Double](repeating: -.infinity, count: m), ru = [Double](repeating: .infinity, count: m)
    var y = [Double](repeating: 0, count: m)
    for i in 0..<m {
        let kind = g.int(0, o.allowRanged ? 6 : 5)
        switch kind {
        case 0:
            rl[i] = s[i]; ru[i] = s[i]
            y[i] = o.integerData ? Double(g.int(-4, 4)) : g.u(-4, 4)
        case 1, 2:
            if g.chance(0.6) { rl[i] = s[i]; y[i] = pos() } else { rl[i] = s[i] - val(1, 5); y[i] = 0 }
        case 3, 4:
            if g.chance(0.6) { ru[i] = s[i]; y[i] = -pos() } else { ru[i] = s[i] + val(1, 5); y[i] = 0 }
        case 5:
            if g.chance(0.3) { y[i] = 0 } else { rl[i] = s[i] - val(1, 3); ru[i] = .infinity; y[i] = 0 }
        default:
            let r = g.int(0, 2)
            if r == 0 { rl[i] = s[i]; ru[i] = s[i] + val(1, 5); y[i] = pos() } else if r == 1 {
                ru[i] = s[i]; rl[i] = s[i] - val(1, 5); y[i] = -pos()
            } else { rl[i] = s[i] - val(1, 3); ru[i] = s[i] + val(1, 3); y[i] = 0 }
        }
    }
    var cmin = d
    for j in 0..<n { for i in 0..<m { cmin[j] += A[i][j] * y[i] } }
    var optMin = 0.0
    for j in 0..<n { optMin += cmin[j] * x[j] }
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m { for j in 0..<n where A[i][j] != 0 { entries.append((i, j, A[i][j])) } }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: o.maximize ? cmin.map { $0 == 0 ? 0 : $0 } : cmin, c0: 0, sense: o.maximize ? .maximize : .minimize,
        xl: xl, xu: xu, rl: rl, ru: ru)
    return ProbePlanted(lp: lp, x: x, opt: o.maximize ? -optMin : optMin, m: m, n: n)
}

func probeInstance(_ s: UInt64, _ mMax: Int, _ nMax: Int, hard: Bool) -> ProbePlanted {
    var g = ProbeSplitMix(s &* 7919)
    let m = g.int(1, mMax), n = g.int(1, nMax)
    var o = ProbePlantOptions()
    o.maximize = g.chance(0.4)
    o.degenerate = g.chance(0.5) ? 0.5 : 0.1
    o.density = g.u(0.2, 0.8)
    o.integerData = g.chance(0.7)
    o.spread = g.chance(0.2) ? g.u(0.5, 3) : 0
    if hard { o.spread = g.u(2, 3.5); o.integerData = false; o.degenerate = 0.5 }
    return probePlanted(seed: s, m: m, n: n, o)
}

@Suite struct PlantedProbeLPTests {
    /// Seed 1356 with limits 60 × 80 is the LP of finding B2-03: 36 rows, 78 columns, real
    /// data, planted optimum 7255833.9693.
    @Test func seed1356IsTheProblemOfTheFinding() {
        let planted = probeInstance(1356, 60, 80, hard: false)
        #expect(planted.m == 36 && planted.n == 78)
        #expect(planted.lp.m == 36 && planted.lp.n == 78 && planted.lp.sense == .minimize)
        #expect(abs(planted.opt - 7255833.9693) <= 1e-3, "planted optimum \(planted.opt)")
        let violation = planted.lp.maxViolation(at: planted.x)
        #expect(violation.bounds == 0 && violation.rows <= 1e-6, "\(violation)")
        #expect(abs(planted.lp.objective(at: planted.x) - planted.opt) <= 1e-6 * (1 + abs(planted.opt)))
    }
}
