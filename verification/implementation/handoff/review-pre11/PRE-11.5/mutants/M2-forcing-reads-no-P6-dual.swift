import Testing
import ZTronLPCore

/// Review of PRE-11.5, gap G1: the basis expansion with duals writes the P6 duals before its
/// walk, and the forcing exchange reads them; no test of the step reaches that path (the
/// by-hand case covers the singleton-row claim only). Mutant M2 (`M2-forcing-reads-no-P6-dual.diff`)
/// hides the P6 duals from `forcingDual` in `expandedBasis` and every test of the suite passes.
///
///              x    w    t
///     r0 = 4    1    .    1        costs 0.5, 0, 1;  x in [0, 2], w in [0, 3], t free
///     r1 ≤ 0    1    1    .
///
/// r1 is forcing at its upper bound (x = w = 0); P6 takes t with r0, y_0 = 1. Back with
/// duals: d_x without r1 is 0.5 − 1 = −0.5, ratio −0.5 < 0: y_1 = −0.5 and x enters the
/// basis, the logical of r1 at its upper bound. (Without y_0 the ratio is 0.5, no exchange:
/// x at its lower bound with d_x = 0.5 − 1 − 0 = −0.5 < 0, not optimal, and the logical of r1
/// basic where `expandDual` gives it −0.5.)
@Suite("PRE-11.5 review gaps")
struct FreeSingletonForcingBasisGapTests {
    @Test func theForcingExchangeReadsTheDualOfTheRemovedEquation() {
        let lp = denseLP(
            rows: [[1, 0, 1], [1, 1, 0]], rl: [4, -.infinity], ru: [4, 0], c: [0.5, 0, 1],
            xl: [0, 0, -.infinity], xu: [2, 3, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows, .freeColumnSingletons]))
        #expect(pre.outcome == .solved && pre.statistics.fired(.freeColumnSingletons) == 1)
        #expect(pre.expandPrimal([]) == [0, 0, 4] && pre.expandDual([]) == [1, -0.5])
        let none = Basis(status: [], basic: [])
        for basis in [pre.expandBasis(none, duals: []), pre.expandBasis(none, duals: [], primal: [])] {
            #expect(basis.status == [.basic, .atLower, .basic, .fixed, .atUpper], "\(basis.status)")
        }
    }
}
