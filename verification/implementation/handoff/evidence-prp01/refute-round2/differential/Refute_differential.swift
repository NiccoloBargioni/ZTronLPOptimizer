// Refutation run of finding DM-1 (clone c2 only): tighten's E' against the bound PRP-01.4 / D-M states.

import Testing
import ZTronLPCore

@Suite("Refute_differential")
struct Refute_differential {
    private static func gamma(_ n: Int) -> Double {
        let share = Double(n + 3) * 0x1p-53
        return share / (1 - share)
    }

    private static func oneRow(values: [Double], xl: [Double], xu: [Double], ru: Double, integers: [Int32]) -> CompiledLP {
        let n = values.count
        return CompiledLP(
            a: SparseCSC(
                rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n),
                values: values),
            c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [-.infinity], ru: [ru], integerColumns: integers)
    }

    /// DM-1: x0 + x1 + ... + x20 <= 0, x0 continuous in [-1e19, inf), x1..x20 integers in [1, 2], tau = 1e-7.
    @Test func dm1_longRowAt1e19() {
        let k = 20, n = k + 1
        let lp = Self.oneRow(values: [Double](repeating: 1, count: n), xl: [-1e19] + [Double](repeating: 1, count: k),
                             xu: [.infinity] + [Double](repeating: 2, count: k), ru: 0, integers: (1...k).map { Int32($0) })
        var p = LinearPropagator(lp)
        let onePass = p.impliedBounds(row: 0, entry: 0).upper
        p.tighten(row: 0)
        let r = LinearPropagator.roundoff, g = Self.gamma(n)
        let largest = 1e19 + Double(k) * 2048
        let dm = (3 * r + g) * 2 * largest.ulp + (1 + 3 * r + g) * 1e-7 * 2 * (2.0).ulp
        print("DM-1 onePass=\(onePass) tighten=\(p.upper[0]) excess=\(p.upper[0] - onePass) bound=\(dm)")
        #expect(p.upper[0] - onePass <= dm + 8 * onePass.ulp)
        #expect(p.upper[0] - onePass <= 1e-7)
    }

    /// DM-1b: the same with k = 200 and xl[0] = -1e18.
    @Test func dm1b_longRowAt1e18() {
        let k = 200, n = k + 1
        let lp = Self.oneRow(values: [Double](repeating: 1, count: n), xl: [-1e18] + [Double](repeating: 1, count: k),
                             xu: [.infinity] + [Double](repeating: 2, count: k), ru: 0, integers: (1...k).map { Int32($0) })
        var p = LinearPropagator(lp)
        let onePass = p.impliedBounds(row: 0, entry: 0).upper
        p.tighten(row: 0)
        let r = LinearPropagator.roundoff, g = Self.gamma(n)
        let largest = 1e18 + Double(k) * 128
        let dm = (3 * r + g) * 2 * largest.ulp + (1 + 3 * r + g) * 1e-7 * 2 * (2.0).ulp
        print("DM-1b onePass=\(onePass) tighten=\(p.upper[0]) excess=\(p.upper[0] - onePass) bound=\(dm)")
        #expect(p.upper[0] - onePass <= dm + 8 * onePass.ulp)
        #expect(p.upper[0] - onePass <= 1e-7)
    }

    /// DM-1t (tau part): 1e15*x0 + 0.3*(x1 + ... + x20) <= 1, all continuous in [0, inf), tau = 1e-7.
    @Test func dm1t_tauPart() {
        let k = 20, n = k + 1
        let lp = Self.oneRow(values: [1e15] + [Double](repeating: 0.3, count: k), xl: [Double](repeating: 0, count: n),
                             xu: [Double](repeating: .infinity, count: n), ru: 1, integers: [])
        var p = LinearPropagator(lp)
        let onePass = p.impliedBounds(row: 0, entry: 0).upper
        p.tighten(row: 0)
        let r = LinearPropagator.roundoff, g = Self.gamma(n)
        let s = 1e15 + 8.5
        let dmInX = ((1 + 3 * r + g) * 1e-7 * 2 * s.ulp) / 1e15
        print("DM-1t onePass=\(onePass) tighten=\(p.upper[0]) excess=\(p.upper[0] - onePass) bound=\(dmInX)")
        #expect(p.upper[0] - onePass <= dmInX + 8 * onePass.ulp)
    }
}
