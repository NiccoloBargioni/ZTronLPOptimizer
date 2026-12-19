// Finding F1 of the review of PRE-11.3 (medium): the value of a free column singleton
// overflows to infinity and the expanded point is returned with it. Fails on the code as it
// stands.

import Testing
@testable import ZTronLPCore

@Suite struct PresolveTestsPRE113Findings {
    /// x + 1e-300*t = 1e9, x in [0, 1] with cost 1, t free with cost 0. q = 0/1e-300 = 0 is
    /// finite, the new constant and cost are finite: P6 fires. The reduced problem is
    /// `min x, x in [0, 1]`, optimum x = 0, and `freeSingletonValue` gives
    /// t = (1e9 - 0)/1e-300 = 1e309, which is +infinity in doubles. The point that comes
    /// back holds an infinity and misses the row by infinity (`maxViolation`). What should
    /// hold: the postsolve never hands back a non-finite coordinate for a finite reduced
    /// point; a column whose value cannot be represented is not removed (or the overflow
    /// is reported), rather than returned as a solution.
    @Test func aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint() {
        let inf = Double.infinity
        let lp = denseLP(rows: [[1, 1e-300]], rl: [1e9], ru: [1e9], c: [1, 0], xl: [0, -inf], xu: [1, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        let x = pre.expandPrimal(pre.columnOrigin.map { _ in 0.0 })
        let violation = lp.maxViolation(at: x)
        let finite = x.allSatisfy { $0.isFinite }
        #expect(finite, "expanded \(x), removed columns \(lp.n - pre.columnOrigin.count)")
        #expect(violation.rows <= 1e-9, "row violation \(violation.rows)")
    }
}
