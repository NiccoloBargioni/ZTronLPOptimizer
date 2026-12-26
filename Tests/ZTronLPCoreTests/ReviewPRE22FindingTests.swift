// Review of group PRE-22 (rules P2, P3, P4 as bound changes in mode `.boundsOnly`, M2 of
// specification v0.2 §7.3): findings that need no search. Each is a bare failing test that
// states what should hold. Target: ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("PRE-22 review: findings")
struct ReviewPRE22FindingTests {
    typealias Rules = Presolve.Options.Rules

    /// Finding 4 of the report (question D; not the group's code, it is there without the
    /// three members too). The passes of mode `.boundsOnly` must end before `maxPasses` once
    /// the bounds no longer move. An integer x in [2, 3] under the row `x ≥ 3 + 1.6e-9`: the
    /// singleton-row rule writes the lower bound 3 + 1.6e-9 in every pass (a tightening, so
    /// `changed`), and the integer rounding at the start of the next pass rounds it back to 3
    /// (`integerSnap`: within 1e-9 relative of 3); the bounds end at [3, 3] after one pass
    /// and the run goes on to its limit. The statistics at 20 and at 21 passes must be equal.
    @Test func theSingletonRowAndTheRoundingDoNotTakeTurnsForever() {
        let lp = denseLP(rows: [[1, 1]], rl: [3 + 1.6e-9], ru: [.infinity], c: [1, 1], xl: [2, 0], xu: [3, 0], integer: [0])
        let single = denseLP(rows: [[1]], rl: [3 + 1.6e-9], ru: [.infinity], c: [1], xl: [2], xu: [3], integer: [0])
        for (name, model) in [("one column", single), ("x + y, y fixed at 0", lp)] {
            for rules in [Rules.all, Rules.all.subtracting([.redundantRows, .forcingRows, .dominatedColumns])] {
                let at20 = Presolve.run(model, mode: .boundsOnly, options: .init(rules: rules))
                let at21 = Presolve.run(model, mode: .boundsOnly, options: .init(rules: rules, maxPasses: 21))
                print(
                    "REVIEW-PRE22 F4 \(name) rules \(rules == Rules.all ? "default" : "without M2"): xl \(at20.reduced.xl) xu \(at20.reduced.xu);",
                    "singleton fired \(at20.statistics.fired(.singletonRows)) at 20 passes, \(at21.statistics.fired(.singletonRows)) at 21;",
                    "rounding \(at20.statistics.fired(.integerRounding)), \(at21.statistics.fired(.integerRounding))")
                #expect(at20.reduced == at21.reduced)
                #expect(at20.statistics == at21.statistics, "\(name): a rule still fires in pass 21")
            }
        }
    }
}
