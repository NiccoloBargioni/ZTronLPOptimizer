// Scratch tests of the independent recheck (not for the repository): spec-only replacements for
// absoluteTermIsAddedLast and rowTestAllowanceCarriesTheAbsoluteTerm.
import Testing
import ZTronLPCore

fileprivate func r2Tolerances(feasibility: Double) -> Tolerances {
    var t = Tolerances()
    t.primalFeasibility = feasibility
    return t
}

fileprivate func r2OneRow(_ c: [Double], rl: Double, ru: Double, xl: [Double], xu: [Double], integer: [Int32] = []) -> CompiledLP {
    let n = c.count
    return CompiledLP(
        a: SparseCSC(rows: 1, cols: Int32(n), colStart: Array(0...n), rowIndex: [Int32](repeating: 0, count: n), values: c),
        c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [rl], ru: [ru], integerColumns: integer)
}

@Suite("Recheck 2: spec-only absolute-term tests")
struct MutRecheck2 {
    /// τ = 2⁻³², the row `x ≤ 10⁶`, x integer in [255, 1000]: E of the minimum is at least the exact
    /// τ·(1 + 3r + γ_1) + (3r + γ_1)·255, so its value without the term is at least
    /// RU(exact) = 0x1.09799c0000ea7p-29 (Python fractions), and the term added last moves it
    /// one ulp up (§8.2, D-O): E > RU(exact), in every order of the upward sums.
    @Test func absoluteTermLiftsEAboveTheRoundedExactValue() {
        let lp = r2OneRow([1], rl: -.infinity, ru: 1e6, xl: [255], xu: [1000], integer: [0])
        let p = LinearPropagator(lp, tolerances: r2Tolerances(feasibility: 0x1p-32))
        let e = p.rowAllowance(row: 0, atMinimum: true, without: nil)
        print("RECHECK2 T4': E \(e) bits \(String(e.bitPattern, radix: 16))")
        #expect(e > 0x1.09799c0000ea7p-29, "E \(e) not above RU(exact E without the term)")
    }

    /// τ = 0, `x + 0·y1 + … + 0·y10 ≤ 0`, x continuous in [8·tiny, 1]: n_i = 11, so E ≥ 14·tiny
    /// (the absolute term, added last, upward, to parts that are ≥ 0), and the outward minimum is
    /// at most the exact 8·tiny whatever RowActivity rounds: the row test passes and the tighten
    /// runs (work counts the row's length). Without the term E is 1·tiny.
    @Test func rowTestWithStoredZerosCarriesTheAbsoluteTerm() {
        let tiny = Double.leastNonzeroMagnitude
        let z = 10
        let lp = r2OneRow([1.0] + [Double](repeating: 0, count: z), rl: -.infinity, ru: 0,
                          xl: [8 * tiny] + [Double](repeating: 0, count: z), xu: [Double](repeating: 1, count: z + 1))
        var p = LinearPropagator(lp, tolerances: r2Tolerances(feasibility: 0))
        print("RECHECK2 M237': min \(p.activity.minActivityBelow(0) / tiny) tiny, E \(p.rowAllowance(row: 0, atMinimum: true, without: nil) / tiny) tiny")
        let verdict = p.propagate(workLimit: .max)
        #expect(p.work >= 1, "the row test failed: \(verdict) at work \(p.work)")
    }
}
