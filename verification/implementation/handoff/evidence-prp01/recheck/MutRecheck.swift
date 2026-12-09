// Scratch tests of the independent recheck (not for the repository): killing tests for M24 and M27,
// and probes of the instances of PropagationTests+Mutants.swift.
import Dispatch
import Testing
import ZTronLPCore

fileprivate let rroundoff = 1e4 * Double.ulpOfOne

fileprivate func rTolerances(feasibility: Double) -> Tolerances {
    var t = Tolerances()
    t.primalFeasibility = feasibility
    return t
}

fileprivate func rOneRow(_ c: [Double], rl: Double, ru: Double, xl: [Double], xu: [Double]) -> CompiledLP {
    let n = c.count
    return CompiledLP(
        a: SparseCSC(rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n), values: c),
        c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [rl], ru: [ru], integerColumns: [])
}

/// A propagator of `lp` (public API only: `tighten(row:)`'s bounds do not depend on the queue).
fileprivate func rDrained(_ lp: CompiledLP, _ t: Tolerances) -> LinearPropagator {
    LinearPropagator(lp, tolerances: t)
}

fileprivate func rSumUp(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    let shifted = s - x
    let error = (x - (s - shifted)) + (y - shifted)
    return error > 0 ? s.nextUp : s
}

@Suite("Recheck: killing tests and probes")
struct MutRecheck {
    /// M24 (D-L: a column's old term subtracted from the running sum rounded down). τ = 0; the row
    /// 2⁻⁶⁰·x2 + 2⁻⁶⁰·x1 + x3, x2 in [128, 6400], x1 in [128, 12800], x3 in [−1, 0.01]: the minimum's
    /// terms 2⁻⁵³, 2⁻⁵³, 1 sum exactly to 1 + 2⁻⁵². rl moves x1's lower bound (its term out); x3's own
    /// term dominates its E′, so x3's implied upper bound, (ru + E′ − L′)(1 + w) with ru ≥ L′ and
    /// E′ ≥ (3r + γ)·Σ abs(a_ij·b_j) over x2 and x1 (PRP-01.4: "E′ so taken is at least the exact
    /// sum"), is at least 3r·(2⁻⁶⁰·128 + 2⁻⁶⁰·ℓ). It crosses x3's raised lower bound and is taken
    /// as it is.
    @Test func m24RunningSumKeepsWhatTheOldTermLeaves() throws {
        let a = 0x1p-60
        let coefficients = [a, a, 1.0]
        let xl = [128.0, 128.0, -1.0]
        let xu = [6400.0, 12800.0, 0.01]
        let rl = 0.010000000000072338
        var probe = rDrained(rOneRow(coefficients, rl: rl, ru: 1, xl: xl, xu: xu), rTolerances(feasibility: 0))
        probe.tighten(row: 0)
        let ell = probe.lower[1]
        try #require(probe.lower[0] == 128 && probe.upper[0] == 6400 && probe.upper[1] == 12800 && ell > 128)
        let ru = rSumUp(a * 128, a * ell)
        var p = rDrained(rOneRow(coefficients, rl: rl, ru: ru, xl: xl, xu: xu), rTolerances(feasibility: 0))
        p.tighten(row: 0)
        try #require(p.lower[1] == ell && p.lower[0] == 128 && p.upper[0] == 6400 && p.upper[2] < p.lower[2])
        let least = 3 * rroundoff * (a * 128 + a * ell)
        print("RECHECK m24: ell \(ell) ru \(ru) x3 upper \(p.upper[2]) least \(least)")
        #expect(p.upper[2] >= least, "x3 upper \(p.upper[2]) below 3r·Σ = \(least)")
    }

    /// M27 (D-L: E′'s magnitude difference rounded down). τ = −2⁻³⁶; the row x_a + x_b + x3 − x4 with
    /// 248 stored zeros (n_i = 252, where 3r + γ_i rounds up by under 1 % of an ulp), x_a in
    /// [2⁻⁵⁶, 1], x_b in [3.875·2⁻⁵³, 1], x3 in [1, 2], x4 in [−2, 1], ru = 3.875·2⁻⁵³ = L′ of x_a: the
    /// minimum's terms sum exactly to 2 + 2⁻⁵¹, and E′ of x_a, whose τ part nearly cancels its
    /// magnitude part, is S − 2⁻⁵⁶ rounded up. x_a's implied upper bound crosses its lower bound and
    /// is taken: at least RU(exact) = −1.172617558506498e-12 (Python fractions, the formula of
    /// PRP-01.4 at x_a's bounds as given).
    @Test func m27EntryAllowanceRoundsItsDifferenceUp() {
        let eps = 0x1p-53
        let zeros = 248
        let coefficients = [1.0, 1, 1, -1] + [Double](repeating: 0, count: zeros)
        let xl = [0x1p-56, 3.875 * eps, 1, -2] + [Double](repeating: 0, count: zeros)
        let xu = [1.0, 1, 2, 1] + [Double](repeating: 1, count: zeros)
        var p = rDrained(rOneRow(coefficients, rl: -.infinity, ru: 3.875 * eps, xl: xl, xu: xu), rTolerances(feasibility: -0x1p-36))
        p.tighten(row: 0)
        print("RECHECK m27: x_a upper \(p.upper[0])")
        #expect(p.upper[0] >= -1.172617558506498e-12, "x_a upper \(p.upper[0]) below RU(exact)")
    }

    /// Probe: the outward minimum and E of rowTestAllowanceCarriesTheAbsoluteTerm's instance.
    @Test func probeUnderflowMinimum() {
        let tiny = Double.leastNonzeroMagnitude
        let lp = rOneRow([1], rl: -.infinity, ru: 0, xl: [8 * tiny], xu: [1])
        let p = LinearPropagator(lp, tolerances: rTolerances(feasibility: 0))
        print("RECHECK probe M237 instance: minActivityBelow \(p.activity.minActivityBelow(0) / tiny) tiny, E \(p.rowAllowance(row: 0, atMinimum: true, without: nil) / tiny) tiny")
    }

    /// Probe: the timing ratio of tightenIsLinearInTheRowLength's instance.
    @Test func probeLinearRatio() {
        func leastSeconds(_ n: Int) -> Double {
            let lp = rOneRow(
                [1.0] + [Double](repeating: 0.0625, count: n), rl: -.infinity, ru: 1e9,
                xl: [Double](repeating: 0, count: n + 1), xu: [Double](repeating: 2, count: n + 1))
            var least = Double.infinity
            for _ in 0..<3 {
                var p = rDrained(lp, .default)
                let start = DispatchTime.now().uptimeNanoseconds
                p.tighten(row: 0)
                least = Swift.min(least, Double(DispatchTime.now().uptimeNanoseconds - start) * 1e-9)
            }
            return least
        }
        _ = leastSeconds(125)
        let small = leastSeconds(125)
        let large = leastSeconds(4000)
        print("RECHECK probe linear: t(125) \(small) t(4000) \(large) ratio \(large / small) (allowed 320)")
    }
}
