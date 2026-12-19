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
}
