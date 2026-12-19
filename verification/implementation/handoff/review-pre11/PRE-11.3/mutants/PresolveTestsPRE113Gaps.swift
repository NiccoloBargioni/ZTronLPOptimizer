// Gap tests of the review of PRE-11.3, passing on the code as it stands.
// - `aRowMateRemovedLaterAsAnEmptyColumnIsInTheSum`: a hand case for mutant M1
//   (`mutants/M1-empty-column-not-present.diff`); M1 is killed by the suite already (log
//   `run-M1.log`), the test pins the case by hand.
// - `theValueIsTheQuotientRoundedOnce`: kills mutant M5 (`mutants/M5.diff`,
//   `(b - r)/a` -> `b/a - r/a`), which no test of `PresolveTests` notices (`run-M5.log`).

import Testing
@testable import ZTronLPCore

@Suite struct PresolveTestsPRE113Gaps {
    /// x + t = 5, x in [0, 10] with cost 1, t free with cost 2. P6 takes t (q = 2):
    /// c_x <- 1 - 2*1 = -1, b = 5. x is then in no row with a cost below 0: the empty-column
    /// rule puts it at 10, a step recorded after P6's. The walk must count x in the row:
    /// t = (5 - 10)/1 = -5 and the row reads 5. Without x: t = 5 and the row reads 15.
    @Test func aRowMateRemovedLaterAsAnEmptyColumnIsInTheSum() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 2], xl: [0, -inf], xu: [10, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons, .emptyColumns]))
        #expect(pre.columnOrigin.isEmpty && pre.rowOrigin.isEmpty)
        let x = pre.expandPrimal([])
        #expect(x == [10, -5], "expanded \(x)")
        #expect(lp.rowActivity(x) == [5], "row \(lp.rowActivity(x))")
        #expect(lp.internalObjective(at: x) == 0)
    }

    /// x + 3t = 1, x in [0, 1], t free with cost 1. From x = 1 - 2^-52 the difference
    /// 1 - x = 2^-52 is exact (Sterbenz), so x_t is that quotient rounded once:
    /// fl(2^-52/3) = 0x1.5555555555555p-54. `b/a - r/a` gives 0x1p-54, 25 % off, and the row
    /// still reads 1 in doubles: only the value tells the two apart.
    @Test func theValueIsTheQuotientRoundedOnce() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, 3]], rl: [1], ru: [1], c: [0, 1], xl: [0, -inf], xu: [1, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.columnOrigin == [0])
        let x = pre.expandPrimal([1 - 0x1p-52])
        #expect(x[1] == 0x1.5555555555555p-54, "t = \(x[1])")
    }
}
