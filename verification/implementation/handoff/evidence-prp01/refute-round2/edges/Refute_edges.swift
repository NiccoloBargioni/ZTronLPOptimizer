// Refutation run of C4R2-F1 (tests 1, 2) and C4R2-F2 (test 3), copied from C4R2Reproducers. Only the propagator's API.

import Testing
@testable import ZTronLPCore

@Suite("Refute_edges")
struct Refute_edges {
    /// D-M / PRP-01.4: "it can exceed the one-pass value by up to (3r + γ_i)·2·ulp of the largest
    /// magnitude sum the call held ... that loosens a bound by more than τ only on a row whose
    /// Σ abs(a_ij·b_j) is above about 3·10¹⁹". Row x0 + y1 + … + y1000 ≤ 1000·0.01 + 5, x0 in
    /// [−1e18, ∞), y_j in [0.01, 1], τ = 1e-7: E′ of x0 from the running sums keeps one ulp of
    /// 1e18 (128) for every y_j added after x0's term, 1000·128 instead of 2·128.
    @Test func runningSumsExceedTheStatedBound() {
        let n = 1000
        let coefficients = [Double](repeating: 1, count: n + 1)
        let lp = CompiledLP(
            a: SparseCSC(
                rows: 1, cols: Int32(n + 1), colStart: Array(0...(n + 1)),
                rowIndex: [Int32](repeating: 0, count: n + 1), values: coefficients),
            c: [Double](repeating: 0, count: n + 1), xl: [-1e18] + [Double](repeating: 0.01, count: n),
            xu: [.infinity] + [Double](repeating: 1, count: n), rl: [-.infinity], ru: [Double(n) * 0.01 + 5],
            integerColumns: [])
        var p = LinearPropagator(lp)
        while p.nextRow() != nil {}
        p.tighten(row: 0)
        let running = p.upper[0]
        // Nothing else moved, so the one-pass value is over the same bounds.
        let onePass = p.impliedBounds(row: 0, entry: 0).upper
        let r = LinearPropagator.roundoff
        let share = Double(n + 1 + 3) * 0x1p-53
        let gamma = share / (1 - share)
        let largestSum = 1e18 + Double(n)  // the largest magnitude sum the call held
        let stated = (3 * r + gamma) * 2 * largestSum.ulp
        print("C4R2|DM running=\(running) onePass=\(onePass) excess=\(running - onePass) stated=\(stated)")
        // The widening (2r + γ)·N moves the two by less than 1e-20 here.
        #expect(running - onePass <= stated * 1.01)
        // Σ abs(a_ij·b_j) is 1e18 + 10, below 3·10¹⁹: the bound must not loosen by more than τ.
        #expect(running - onePass <= 1e-7)
    }

    /// The τ part of the same sentence: "and its τ part by (1 + 3r + γ_i)·abs(τ)·2·ulp(u_i +
    /// Σ abs(a_ij))". Row 1e20·x0 + 0.01·(y1 + … + y1000) ≤ 0, x0 in [0, ∞), y_j in [0, 1], τ = 1e-7:
    /// S is summed once at the start of the call, every 0.01 added to 1e20 rounds up by 16384.
    @Test func runningTauPartExceedsTheStatedBound() {
        let n = 1000
        let lp = CompiledLP(
            a: SparseCSC(
                rows: 1, cols: Int32(n + 1), colStart: Array(0...(n + 1)),
                rowIndex: [Int32](repeating: 0, count: n + 1), values: [1e20] + [Double](repeating: 0.01, count: n)),
            c: [Double](repeating: 0, count: n + 1), xl: [Double](repeating: 0, count: n + 1),
            xu: [.infinity] + [Double](repeating: 1, count: n), rl: [-.infinity], ru: [0], integerColumns: [])
        var p = LinearPropagator(lp)
        while p.nextRow() != nil {}
        p.tighten(row: 0)
        let running = p.upper[0]
        let onePass = p.impliedBounds(row: 0, entry: 0).upper
        let r = LinearPropagator.roundoff
        let share = Double(n + 1 + 3) * 0x1p-53
        let gamma = share / (1 - share)
        let s = 1 + 1e20 + Double(n) * 0.01
        let stated = (1 + 3 * r + gamma) * 1e-7 * 2 * s.ulp / 1e20  // in x0's units
        print("C4R2|DMtau running=\(running) onePass=\(onePass) excess=\(running - onePass) stated=\(stated)")
        #expect(running - onePass <= stated * 1.01)
    }

    /// The same τ-part excess without bound: S = u_i + Σ abs(a_ij) summed once at the start overflows
    /// (1 + 1e308 + 1e308), and less the entry's own 1e308 it stays +∞; the one-pass S′ is 1 + 1e308.
    /// Row 1e308·x0 + 1e308·x1 ≤ 1, x0 in [0, ∞), x1 in [0, 1e-300]: impliedBounds gives x0 a finite
    /// upper bound, tighten (whose E′ the decisions call at least the exact sum, up to a few ulps
    /// more) leaves it at +∞; at τ = 0 the running E′ is 0·∞ = NaN.
    @Test func runningSOverflowLosesTheBound() {
        for tau in [1e-7, 0] {
            var t = Tolerances()
            t.primalFeasibility = tau
            let lp = CompiledLP(
                a: SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [1e308, 1e308]),
                c: [0, 0], xl: [0, 0], xu: [.infinity, 1e-300], rl: [-.infinity], ru: [1], integerColumns: [])
            var p = LinearPropagator(lp, tolerances: t)
            while p.nextRow() != nil {}
            let onePass = p.impliedBounds(row: 0, entry: 0).upper
            p.tighten(row: 0)
            print("C4R2|Sovf tau=\(tau) onePass=\(onePass) tightened=\(p.upper[0]) work=\(p.work)")
            #expect(p.upper[0] <= onePass)
        }
    }
}
