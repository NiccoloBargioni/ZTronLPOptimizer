// Rule M1 of specification v0.2 §7.3 (group PRE-21): bound tightening by activity, a rule of
// mode `.boundsOnly`. The expected bounds are worked by hand in each test, from
//
//     a > 0:   x ≤ (ru − L') / a,   x ≥ (rl − U') / a          (mirrored for a < 0)
//
// with L', U' the least and the most the row's other columns can add. The data are small
// integers and halves, so every sum and quotient here is an exact double.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal

@Suite("Presolve: bound tightening by activity (M1)")
struct PresolveMILPTests {
    typealias Rules = Presolve.Options.Rules
    /// The default rules and M1, which is not among them before PRE-21.6.
    static let withM1 = Rules.all.union(.boundTightening)

    /// A workspace in mode `.boundsOnly` that has done nothing yet.
    static func workspace(_ lp: CompiledLP, rules: Rules = withM1) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: rules))
    }

    // MARK: - PRE-21.1: the two bounds of M1

    /// `x + y ≤ 4` with y ≥ 1 and x in [0, 10] gives x ≤ 4 − 1 = 3; a row whose second column
    /// has no bound says nothing about the first.
    @Test func aRowTightensAColumnBound() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [0, 0], xl: [0, 1], xu: [10, inf])
        var ws = Self.workspace(lp)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [0, 1] && ws.xu == [3, inf])
        // The call counts nothing and does not ask for another pass: both are the caller's.
        #expect(!ws.changed)
        #expect(ws.statistics.fired(.boundTightening) == 0 && ws.statistics.boundsTightened == 0)
        // A second call finds the bound where the row puts it.
        #expect(ws.tighten(row: 0, column: 0) == 0)
        #expect(ws.xl == [0, 1] && ws.xu == [3, inf])
        // The other column of the row: y ≤ 4 − 0, an infinite bound that becomes finite.
        #expect(ws.tighten(row: 0, column: 1) == 1)
        #expect(ws.xl == [0, 1] && ws.xu == [3, 4])

        // An unbounded second column: the least the rest can add is −∞.
        let free = denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [0, 0], xl: [0, -inf], xu: [10, inf])
        var unbounded = Self.workspace(free)
        #expect(unbounded.tighten(row: 0, column: 0) == 0)
        #expect(unbounded.xl == [0, -inf] && unbounded.xu == [10, inf])
        // And the first column, bounded, does tighten the second: y ≤ 4 − 0.
        #expect(unbounded.tighten(row: 0, column: 1) == 1)
        #expect(unbounded.xl == [0, -inf] && unbounded.xu == [10, 4])
    }

    /// Without `.boundTightening` in the rules nothing changes.
    @Test func tighteningIsGatedByItsRule() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [0, 0], xl: [0, 1], xu: [10, inf])
        for rules in [Rules.all, Rules.v01, []] {
            var ws = Self.workspace(lp, rules: rules)
            #expect(ws.tighten(row: 0, column: 0) == 0)
            #expect(ws.tighten(row: 0, column: 0, coefficient: 1) == 0)
            #expect(ws.xl == [0, 1] && ws.xu == [10, inf])
        }
        // The member alone is enough.
        var only = Self.workspace(lp, rules: .boundTightening)
        #expect(only.tighten(row: 0, column: 0, coefficient: 1) == 1)
        #expect(only.xu == [3, inf])
    }

    /// A negative coefficient turns the inequality round: `−2x + y ≤ 4` with y ≥ 1 gives
    /// −2x ≤ 3, x ≥ −1.5; and `−2x + y ≥ −6` with y ≤ 5 gives −2x ≥ −11, x ≤ 5.5.
    @Test func aNegativeCoefficientGivesTheOtherBound() {
        let upperSide = denseLP(rows: [[-2, 1]], rl: [-inf], ru: [4], c: [0, 0], xl: [-10, 1], xu: [10, 5])
        var ws = Self.workspace(upperSide)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [-1.5, 1] && ws.xu == [10, 5])

        let lowerSide = denseLP(rows: [[-2, 1]], rl: [-6], ru: [inf], c: [0, 0], xl: [-10, 1], xu: [10, 5])
        ws = Self.workspace(lowerSide)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [-10, 1] && ws.xu == [5.5, 5])
    }

    /// A lower bound from a `≥` row: `x + y ≥ 4` with y ≤ 1 gives x ≥ 3. An equation gives
    /// both ends in one call, from the row's activity before either is written:
    /// `x + y = 4` with y in [1, 2] gives x in [2, 3].
    @Test func aLowerBoundFromAGreaterOrEqualRow() {
        let lp = denseLP(rows: [[1, 1]], rl: [4], ru: [inf], c: [0, 0], xl: [0, 0], xu: [10, 1])
        var ws = Self.workspace(lp)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [3, 0] && ws.xu == [10, 1])

        let equation = denseLP(rows: [[1, 1]], rl: [4], ru: [4], c: [0, 0], xl: [0, 1], xu: [10, 2])
        ws = Self.workspace(equation)
        #expect(ws.tighten(row: 0, column: 0) == 2)
        #expect(ws.xl == [2, 1] && ws.xu == [3, 2])
        #expect(ws.tighten(row: 0, column: 1) == 0)          // y in [1, 2] is what x in [2, 3] leaves
    }

    /// A column with no entry in the row is not touched, and the activity the workspace
    /// keeps follows a bound that M1 wrote (`setBounds` is the one writer).
    @Test func aColumnOutsideTheRowIsLeftAlone() {
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 1]], rl: [-inf, -inf], ru: [4, 9], c: [0, 0, 0], xl: [0, 1, 0],
            xu: [10, 20, 20])
        var ws = Self.workspace(lp)
        #expect(ws.tighten(row: 0, column: 2) == 0)
        #expect(ws.xl == [0, 1, 0] && ws.xu == [10, 20, 20])
        #expect(ws.maxActivity(row: 0) == 30)
        #expect(ws.tighten(row: 0, column: 0) == 1)          // x ≤ 3
        #expect(ws.maxActivity(row: 0) == 23)
        #expect(ws.tighten(row: 0, column: 1) == 1)          // y ≤ 4
        #expect(ws.maxActivity(row: 1) == 24)
        #expect(ws.tighten(row: 1, column: 2) == 1)          // z ≤ 9 − 1
        #expect(ws.xu == [3, 4, 8])
    }

    // MARK: - PRE-21.2: integer columns round inward

    /// One integer column x in [0, 10] (or the bounds given) under the row `a·x ≤ ru` or
    /// `a·x ≥ rl`, after one call of M1 on the entry.
    static func oneRow(
        _ a: Double, rl: Double = -inf, ru: Double = inf, integer: Bool = true, xl: Double = 0, xu: Double = 10,
        rules: Rules = withM1
    ) -> (replaced: Int, lower: Double, upper: Double) {
        let lp = denseLP(rows: [[a]], rl: [rl], ru: [ru], c: [0], xl: [xl], xu: [xu], integer: integer ? [0] : [])
        var ws = workspace(lp, rules: rules)
        let replaced = ws.tighten(row: 0, column: 0)
        return (replaced, ws.xl[0], ws.xu[0])
    }

    /// `2x ≤ 7` over an integer x gives x ≤ floor(3.5) = 3; a value of 3 − 1e-12, which is 3
    /// computed with rounding, stays 3 (upper `floor(v + 1e-9)`). The lower side mirrored:
    /// `2x ≥ 5` gives x ≥ 3, and a value of 2 + 1e-12 stays 2 (lower `ceil(v − 1e-9)`).
    @Test func integerBoundsRoundInward() {
        #expect(Self.oneRow(2, ru: 7) == (1, 0, 3))
        #expect(Self.oneRow(1, ru: 3 - 1e-12) == (1, 0, 3))
        #expect(Self.oneRow(2, rl: 5) == (1, 3, 10))
        #expect(Self.oneRow(1, rl: 2 + 1e-12) == (1, 2, 10))
        // The snap is 1e-9, an absolute number: inside it the integer is kept, beyond it
        // the value is rounded inward.
        #expect(Self.oneRow(1, ru: 3 - 5e-10) == (1, 0, 3))
        #expect(Self.oneRow(1, ru: 3 - 2e-9) == (1, 0, 2))
        #expect(Self.oneRow(1, rl: 2 + 5e-10) == (1, 2, 10))
        #expect(Self.oneRow(1, rl: 2 + 2e-9) == (1, 3, 10))
        // A negative coefficient: `−2x ≥ −7` is x ≤ 3.5, `−2x ≤ −5` is x ≥ 2.5.
        #expect(Self.oneRow(-2, rl: -7) == (1, 0, 3))
        #expect(Self.oneRow(-2, ru: -5) == (1, 3, 10))
        // The rounded value is the one compared with the bound: 3 − 1e-12 does not replace 3.
        #expect(Self.oneRow(1, ru: 3 - 1e-12, xu: 3) == (0, 0, 3))
        #expect(Self.oneRow(1, rl: 2 + 1e-12, xl: 2) == (0, 2, 10))
        // A continuous column keeps the quotient.
        #expect(Self.oneRow(2, ru: 7, integer: false) == (1, 0, 3.5))
        #expect(Self.oneRow(2, rl: 5, integer: false) == (1, 2.5, 10))
        // M1's own rounding: not that of rule 6, and not gated by `.integerRounding`.
        #expect(Self.oneRow(2, ru: 7, rules: .boundTightening) == (1, 0, 3))
        #expect(Self.oneRow(2, rl: 5, rules: .boundTightening) == (1, 3, 10))
    }

    /// An integer column next to a continuous one: `2x + y ≤ 8` with y in [0.5, 5] gives
    /// x ≤ floor(3.75) = 3, and `2x + y ≥ 8` gives x ≥ ceil(1.5) = 2; the continuous y takes
    /// the plain quotient, y ≤ 8 − 2·0 and y ≥ 8 − 2·10 (no bound).
    @Test func anIntegerColumnInARowOfTwoRoundsInward() {
        let upperSide = denseLP(
            rows: [[2, 1]], rl: [-inf], ru: [8], c: [0, 0], xl: [0, 0.5], xu: [10, 5], integer: [0])
        var ws = Self.workspace(upperSide)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [0, 0.5] && ws.xu == [3, 5])
        #expect(ws.tighten(row: 0, column: 1) == 0)          // y ≤ 8 − 0 is outside y ≤ 5

        let lowerSide = denseLP(
            rows: [[2, 1]], rl: [8], ru: [inf], c: [0, 0], xl: [0, 0.5], xu: [10, 5], integer: [0])
        ws = Self.workspace(lowerSide)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl == [2, 0.5] && ws.xu == [10, 5])
    }
}
