// Rule P7 (duplicate rows), the end a removed row gives after a move. Written by the
// session on 2026-12-14, before the change, for a finding of the rehearsal of step
// PRE-14.6: where the ends of a pair cross by a gap g within the removal tolerance of both
// rows, the removed row's end is moved onto the kept row's, and the rule wrote g into the
// end's rounding number. A rule that reads an end reads it moved outward by that number:
// the singleton-row rule gave the column the room [end − g, end], and a point at end − g
// misses the kept row by g and the removed row by 2g, up to twice its tolerance
// (`x + y = 1` with `x + y = 1 + 9e-8` came back at x + y = 1 − 9e-8, the second row missed
// by 1.8e-7). The moved end lies outside the removed row's end already, so the removed row
// implies it with the rounding number of its own end and no more
// (`verification/lean/DuplicateRowsMovedEnd.lean`; exact arithmetic:
// `handoff/redgreen-pre17/p7-moved-end/exact-moved-end.py`). HiGHS 1.16.1 sets the end to
// the kept row's and answers x = 1, y = 0 on that model with its presolve.
//
// Red on the code as it was (`handoff/redgreen-pre17/p7-moved-end/red-before.log`), green
// since. The rule is named in every test, so they say the same whether or not it is among
// the default rules.

import Testing
@testable import ZTronLPCore

@Suite struct DuplicateRowsMovedEndTests {
    static let inf = Double.infinity
    /// The default rules with rule P7.
    static let rules = Presolve.Options.Rules.all.union(.duplicateRows)

    /// `x + y = 1` and `x + y = 1 + δ`, x, y ≥ 0, cost x + y: the answer of HiGHS with its
    /// presolve, x = 1 and y = 0. The second row is missed by δ, within the tolerance.
    @Test(arguments: [5e-8, 9e-8])
    func aMovedEndGivesTheColumnNoRoomBeyondTheKeptRowsEnd(delta: Double) {
        let inf = Self.inf
        let lp = denseLP(rows: [[1, 1], [1, 1]], rl: [1, 1 + delta], ru: [1, 1 + delta], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Self.rules))
        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateRows) == 1, "\(pre.outcome)")
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let violation = lp.maxViolation(at: x)
        #expect(x == [1, 0], "\(x)")
        #expect(violation.bounds == 0 && violation.rows == (1 + delta) - 1 && violation.rows <= 1e-7, "\(violation)")
    }

    /// The same two rows in the other order: the kept row is the first, and the column
    /// comes back at its value, 1 + δ; the second row is missed by δ.
    @Test func theKeptRowIsTheFirstAndItsValueIsTheAnswer() {
        let inf = Self.inf
        let delta = 9e-8
        let lp = denseLP(rows: [[1, 1], [1, 1]], rl: [1 + delta, 1], ru: [1 + delta, 1], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Self.rules))
        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateRows) == 1, "\(pre.outcome)")
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let violation = lp.maxViolation(at: x)
        #expect(x == [1 + delta, 0], "\(x)")
        #expect(violation.bounds == 0 && violation.rows == (1 + delta) - 1 && violation.rows <= 1e-7, "\(violation)")
    }

    /// An upper end from a negative multiple: `x + y ≥ 1` and `−2x − 2y ≥ −(2 − 8e-8)`,
    /// that is `x + y ≤ 1 − 4e-8`, with the cost −x − y, which pulls the column upward.
    /// The column comes back at the kept row's end 1; the removed row is missed by 8e-8 in
    /// its own units. (As it was: at 1 + 4e-8, the removed row missed by 1.6e-7.)
    @Test func anUpperEndFromANegativeMultipleIsMovedWithoutRoom() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1], [-2, -2]], rl: [1, -(2 - 8e-8)], ru: [inf, inf], c: [-1, -1], xl: [0, 0], xu: [inf, inf])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Self.rules))
        #expect(pre.outcome == .solved && pre.statistics.fired(.duplicateRows) == 1, "\(pre.outcome)")
        guard pre.outcome == .solved else { return }
        let x = pre.expandPrimal([])
        let violation = lp.maxViolation(at: x)
        #expect(x[0] + x[1] == 1, "\(x)")
        #expect(violation.bounds == 0 && violation.rows <= 1e-7, "\(violation)")
    }

    /// Two rows on one column, `z = 1` and `z = 1 + 5e-8`: the reading of HiGHS for a row
    /// against a bound (`CrossedBoundsRuleTests.twoRowsOnOneColumn`) is what rule P7 gives
    /// too when it takes the pair first: the column at the first row's value.
    @Test func twoRowsOnOneColumnComeBackAtTheFirstRowsValue() {
        let inf = Self.inf
        let lp = denseLP(rows: [[1], [1]], rl: [1, 1 + 5e-8], ru: [1, 1 + 5e-8], c: [1], xl: [0], xu: [inf])
        for rules in [Self.rules, Presolve.Options.Rules.v01.union(.duplicateRows)] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x == [1], "rules \(rules.rawValue): \(x)")
            #expect(violation.bounds == 0 && violation.rows == (1 + 5e-8) - 1, "rules \(rules.rawValue): \(violation)")
        }
    }

    /// The rounding number of a moved end is that of the removed row's own end: 0 where
    /// the quotient is exact, the quotient's rounding where it is not, and never the gap.
    @Test func aMovedEndCarriesTheRoundingNumberOfTheRemovedRowsEnd() {
        let inf = Self.inf
        let options = Presolve.Options(rules: [.duplicateRows])
        let exact = denseLP(rows: [[1, 1], [1, 1]], rl: [1, 1 + 5e-8], ru: [1, 1 + 5e-8], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        var first = PresolveWorkspace(exact, tolerances: .default, mode: .full, options: options)
        #expect(first.duplicateRows() == nil)
        #expect(first.rowActive == [true, false] && first.rl[0] == 1 && first.ru[0] == 1)
        #expect(first.rlRounding[0] == 0 && first.ruRounding[0] == 0, "\(first.rlRounding[0]), \(first.ruRounding[0])")

        // `x + y = 0.1` and `3x + 3y = fl(3·0.1)`: the ends cross by 2⁻⁵⁶.
        let tenth = 0.1
        let tripled = 3 * tenth
        let rounded = denseLP(rows: [[1, 1], [3, 3]], rl: [tenth, tripled], ru: [tenth, tripled], c: [1, 1], xl: [0, 0], xu: [9, 9])
        var second = PresolveWorkspace(rounded, tolerances: .default, mode: .full, options: options)
        #expect(second.duplicateRows() == nil)
        let own = PresolveWorkspace.mergedEndRounding(bound: tripled, ratio: 3, record: 0)
        #expect(second.rowActive == [true, false] && second.rl[0] == tenth && second.ru[0] == tenth)
        #expect(own > 0 && own < 0x1p-56 && second.rlRounding[0] == own && second.ruRounding[0] == 0, "\(second.rlRounding[0]), own \(own)")
    }

    /// The model of `PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`: once the slack
    /// column and the dominated one have left, `x1 ≤ 1` (the row of the slack) and
    /// `x1 ≥ 1 + 1e-8` are two rows of one column, and rule P7 takes them before the
    /// singleton-row rule does. x1 comes back at 1, inside its bounds, and the last row is
    /// missed by 1e-8. (As it was: x1 = 1 − 1e-8, the last row missed by 2e-8.)
    @Test func theModelOfTheNoteComesBackWithTheColumnAtTheKeptRowsEnd() {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [3, 3, 0, 0], [0, 1, 1e-4, 0], [0, 1, 0, -1]],
            rl: [1, -inf, 1, 1 + 1e-8], ru: [inf, 20, 1, inf],
            c: [1, 1, 0, 1], xl: [0, 0, 0, 0], xu: [1, 1, 1e4, inf])
        for rules in [Self.rules, Self.rules.subtracting(.duplicateColumns)] {
            let pre = Presolve.run(lp, options: Presolve.Options(rules: rules))
            #expect(pre.outcome == .solved, "rules \(rules.rawValue): \(pre.outcome)")
            guard pre.outcome == .solved else { continue }
            let x = pre.expandPrimal([])
            let violation = lp.maxViolation(at: x)
            #expect(x[1] == 1 && x[2] == 0, "rules \(rules.rawValue): \(x)")
            #expect(violation.bounds == 0 && violation.rows <= 1.0000001e-8, "rules \(rules.rawValue): \(violation)")
        }
    }
}
