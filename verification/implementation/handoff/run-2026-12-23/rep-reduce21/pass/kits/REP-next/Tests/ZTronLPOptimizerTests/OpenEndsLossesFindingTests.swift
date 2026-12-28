// What the repair of 2026-12-28 (`OpenEndsTests.swift`) brings with it, met on 122,400 seeds of the family in
// `ReviewMPR03GroupTests` that were run only after its proof run: two answers behind `presolve: .reduce` that
// were right before.

import Testing
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPTestSupport

@Suite("Finding: what the ends moved out behind large sides cost")
struct OpenEndsLossesFindingTests {
    typealias Support = ReviewMPR03Group

    /// Seed 231139, `0.007·x3 + 2·x4 = 600000000.009625` with x4 ≤ 3e8. Rule M1 has the end 1.375 of x3 moved
    /// out by 6.8e-5, the doubleton equation writes it again, out by 3.4e-5, and forgot that the run had rounded
    /// only 1e-16 of it: the row that reads x3 gets 1.0e-5 too much, the optimum of the reduced problem misses it,
    /// and the search ends "feasible" at 299999995.339.
    @Test func aDoubletonEquationKeepsWhatTheRunRoundedInAnEnd() async { await OpenEndsTests.check(231_139, 299999994.875) }

    /// Seed 216511, `−x6 + 0.0005·x3 = −7769999999.99875` with x6 ≤ 7.77e9 and the cost −1.5 of x3, whose end 2.5
    /// is the end of the optimum: −3.875 as typed, −3.8758010864 as stored, which is the default search's answer.
    /// The engine's end is further out: −3.8815231323 where the doubleton equation's own measure counts, −3.87723
    /// where half a unit of the side does.
    @Test func anEndThatIsMovedOutIsNotPaidForAtTheCostOfItsColumn() async {
        for primal in [false, true] {
            let reduced = await Support.search(Support.model(216_511), presolve: .reduce, primal: primal)
            let plain = await Support.search(Support.model(216_511), presolve: .boundsOnly, primal: primal)
            #expect(Support.agree(reduced, plain), "primal \(primal): \(reduced.text) for \(plain.text)")
        }
    }
}
