// Rule M1 of specification v0.2 §7.3 (group PRE-21): bound tightening by activity, a rule of
// mode `.boundsOnly`. The expected bounds are worked by hand in each test, from
//
//     a > 0:   x ≤ (ru − L') / a,   x ≥ (rl − U') / a          (mirrored for a < 0)
//
// with L', U' the least and the most the row's other columns can add. The data are small
// integers and halves, so every sum and quotient here is an exact double.

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

@Suite("Presolve: bound tightening by activity (M1)")
struct PresolveMILPTests {
    typealias Rules = Presolve.Options.Rules
    /// The default rules and M1, which is not among them before PRE-21.6.
    static let withM1 = Rules.all.union(.boundTightening)
    /// The default rules without M1: since PRE-21.6 `.all` holds the member, and the tests that
    /// compare a run with the rule against a run without it name this set.
    static let withoutM1 = Rules.all.subtracting(.boundTightening)
    /// The three members of M2 (§7.3, group PRE-22). Since PRE-22.5 they change bounds in a
    /// run of mode `.boundsOnly`: a redundant row is freed, a forcing row and a dominated
    /// column fix through the bounds.
    static let m2: Rules = [.redundantRows, .forcingRows, .dominatedColumns]
    /// M1 and the default rules less M2: what a run of mode `.boundsOnly` under `withM1` was
    /// before PRE-22.5. The tests of M1 that read the bounds or the counts of a run name it.
    static let m1WithoutM2 = withM1.subtracting(m2)
    /// The default rules without M1 and without M2.
    static let neitherM1NorM2 = withoutM1.subtracting(m2)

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
        for rules in [Self.withoutM1, Rules.v01, []] {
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
    /// computed with rounding, stays 3 (upper `floor(v + snap)`). The lower side mirrored:
    /// `2x ≥ 5` gives x ≥ 3, and a value of 2 + 1e-12 stays 2 (lower `ceil(v − snap)`).
    /// The snap is the run's feasibility tolerance (1e-7) since the repair of 2026-12-20;
    /// row 21.2 as written had an absolute 1e-9, and this test then expected 3 − 2e-9 to
    /// give 2 and 2 + 2e-9 to give 3 (`BoundTighteningRepairTests` has the snap's own tests).
    @Test func integerBoundsRoundInward() {
        #expect(Self.oneRow(2, ru: 7) == (1, 0, 3))
        #expect(Self.oneRow(1, ru: 3 - 1e-12) == (1, 0, 3))
        #expect(Self.oneRow(2, rl: 5) == (1, 3, 10))
        #expect(Self.oneRow(1, rl: 2 + 1e-12) == (1, 2, 10))
        // The snap is the feasibility tolerance, 1e-7: inside it the integer is kept, beyond
        // it the value is rounded inward.
        #expect(Self.oneRow(1, ru: 3 - 5e-10) == (1, 0, 3))
        #expect(Self.oneRow(1, ru: 3 - 2e-9) == (1, 0, 3))
        #expect(Self.oneRow(1, ru: 3 - 2e-7) == (1, 0, 2))
        #expect(Self.oneRow(1, rl: 2 + 5e-10) == (1, 2, 10))
        #expect(Self.oneRow(1, rl: 2 + 2e-9) == (1, 2, 10))
        #expect(Self.oneRow(1, rl: 2 + 2e-7) == (1, 3, 10))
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

    // MARK: - PRE-21.3: the improvement threshold

    /// x, y in [0, 10] under `x − y/2 ≤ 0` and `y − x/2 ≤ 1`. The feasible set is the
    /// triangle (0, 0), (0, 1), (2/3, 4/3). The rows give x ≤ y/2 and y ≤ 1 + x/2, each from
    /// the other's upper bound, so the distance of x's upper bound from 2/3 is quartered in
    /// every pass and never reaches 0.
    static let creeping = denseLP(
        rows: [[1, -0.5], [-0.5, 1]], rl: [-inf, -inf], ru: [0, 1], c: [0, 0], xl: [0, 0], xu: [10, 10])

    /// M1 by hand until a pass replaces nothing: a pass is every row and each of its columns
    /// once, in the rows' stored order. The number of passes, the last one (which replaced
    /// nothing) included; `limit` when the passes did not end.
    static func passesByHand(_ ws: inout PresolveWorkspace, limit: Int = 200) -> Int {
        let aT = ws.lp.aT
        var passes = 0
        while passes < limit {
            passes += 1
            var replaced = 0
            for i in 0..<ws.lp.m {
                for p in aT.range(ofColumn: i) {
                    replaced += ws.tighten(row: i, column: Int(aT.rowIndex[p]), coefficient: aT.values[p])
                }
            }
            if replaced == 0 { break }
        }
        return passes
    }

    /// The passes over the creeping system end before `maxPasses` (20), and the bounds they
    /// leave are valid for the feasible set. By hand (every value is a dyadic fraction, so
    /// exact): x's upper bound goes 10, 5, 1.75, 0.9375, 0.734375, 0.68359375, 0.6708984375,
    /// 0.667724609375 and y's 10, 3.5, 1.875, 1.46875, 1.3671875, 1.341796875, 1.33544921875,
    /// 1.3338623046875: seven passes that replace two bounds each. The eighth would move x
    /// by 0.00079, not more than 1e-3·max(1, 0.6677), and replaces nothing.
    @Test func tighteningStopsOnSmallImprovements() {
        var ws = Self.workspace(Self.creeping)
        let passes = Self.passesByHand(&ws)
        print(
            "PRE-21.3 tighteningStopsOnSmallImprovements: \(passes) passes;",
            "x in [\(ws.xl[0]), \(ws.xu[0])], upper \(ws.xu[0] - 2.0 / 3) above 2/3;",
            "y in [\(ws.xl[1]), \(ws.xu[1])], upper \(ws.xu[1] - 4.0 / 3) above 4/3")
        #expect(Presolve.Options().maxPasses == 20)
        #expect(passes < Presolve.Options().maxPasses)
        #expect(passes == 8)
        // Valid for the feasible set: no vertex is cut off.
        #expect(ws.xl[0] <= 0 && ws.xl[1] <= 0)
        #expect(ws.xu[0] >= 2.0 / 3 && ws.xu[1] >= 4.0 / 3)
        // And as far as the threshold lets them go.
        #expect(ws.xl == [0, 0])
        #expect(ws.xu == [0.667724609375, 1.3338623046875])
    }

    /// The threshold on one row over one column x in [0, 10]: 1e-3·max(1, 10) = 0.01. A
    /// bound is replaced only when it improves by more than that.
    @Test func aBoundIsReplacedOnlyWhenItImprovesEnough() {
        #expect(Self.oneRow(1, ru: 9.995, integer: false) == (0, 0, 10))         // by 0.005
        #expect(Self.oneRow(1, ru: 9.98, integer: false) == (1, 0, 9.98))        // by 0.02
        #expect(Self.oneRow(1, rl: 0.005, integer: false) == (0, 0, 10))
        #expect(Self.oneRow(1, rl: 0.02, integer: false) == (1, 0.02, 10))
        // One range for both ends, read before either is written: 0.02 ≤ x ≤ 9.98.
        #expect(Self.oneRow(1, rl: 0.02, ru: 9.98, integer: false) == (2, 0.02, 9.98))
        #expect(Self.oneRow(1, rl: 0.02, ru: 9.995, integer: false) == (1, 0.02, 10))
        // max(1, range): for x in [0, 0.5] the threshold is 1e-3, not 5e-4.
        #expect(Self.oneRow(1, ru: 0.49925, integer: false, xu: 0.5) == (0, 0, 0.5))     // by 0.00075
        #expect(Self.oneRow(1, ru: 0.498, integer: false, xu: 0.5) == (1, 0, 0.498))     // by 0.002
        // An integer column: the rounded value is the one judged. `2x ≤ 19.99` is x ≤ 9.995,
        // 0.005 inside 10, and rounds to 9, one unit inside.
        #expect(Self.oneRow(2, ru: 19.99) == (1, 0, 9))
        // A whole unit is not enough over a large range: x in [0, 5000], threshold 5.
        #expect(Self.oneRow(1, ru: 4996.5, xu: 5000) == (0, 0, 5000))            // 4996: by 4
        #expect(Self.oneRow(1, ru: 4994.5, xu: 5000) == (1, 0, 4994))            // by 6
    }

    /// Read literally: with exactly one end infinite the range is +∞, so is the threshold,
    /// and the finite end cannot improve by more than it. Only the infinite end can become
    /// finite. `6 ≤ x + y ≤ 8` with y in [0, 1] implies 5 ≤ x ≤ 8.
    @Test func aFiniteEndOfAHalfBoundedColumnIsNotImproved() {
        func model(xl: Double, xu: Double) -> CompiledLP {
            denseLP(rows: [[1, 1]], rl: [6], ru: [8], c: [0, 0], xl: [xl, 0], xu: [xu, 1])
        }
        // x ≥ 0: the upper bound becomes 8, the lower bound 0 stays although the row says 5.
        var ws = Self.workspace(model(xl: 0, xu: inf))
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl[0] == 0 && ws.xu[0] == 8)
        // The range is finite now, 8: the next call takes the lower bound.
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl[0] == 5 && ws.xu[0] == 8)

        // x ≤ 10: the lower bound becomes 5, the upper bound 10 stays although the row says 8.
        ws = Self.workspace(model(xl: -inf, xu: 10))
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl[0] == 5 && ws.xu[0] == 10)
        #expect(ws.tighten(row: 0, column: 0) == 1)
        #expect(ws.xl[0] == 5 && ws.xu[0] == 8)

        // A free column: both ends become finite at once.
        ws = Self.workspace(model(xl: -inf, xu: inf))
        #expect(ws.tighten(row: 0, column: 0) == 2)
        #expect(ws.xl[0] == 5 && ws.xu[0] == 8)
    }

    // MARK: - PRE-21.4: the rule in the passes

    /// A presolve run with M1 named (it is not among the default rules before PRE-21.6).
    static func run(
        _ lp: CompiledLP, mode: Presolve.Mode = .boundsOnly, rules: Rules = withM1, maxPasses: Int = 20
    ) -> Presolve {
        Presolve.run(lp, mode: mode, options: .init(rules: rules, maxPasses: maxPasses))
    }

    static func infeasibleReason(_ pre: Presolve) -> String? {
        if case .infeasible(let reason) = pre.outcome { return reason }
        return nil
    }

    /// `x + y ≤ 2`, `x − y ≥ 3`, x, y in [0, 10]: no point (x ≤ 2 from the first row, x ≥ 3
    /// from the second). P1's test reads the bounds as given, 0 ≤ 2 and 10 ≥ 3, and lets the
    /// model through; M1 tightens x to [3, 2], which crosses by 1.
    @Test func tighteningThatCrossesBoundsIsInfeasible() {
        let lp = denseLP(rows: [[1, 1], [1, -1]], rl: [-inf, 3], ru: [2, inf], c: [0, 0], xl: [0, 0], xu: [10, 10])
        // Without M1 and without M2 (PRE-22.5: P4 fixes the costless y, which no row keeps
        // from falling, at 0; the line after next has that run).
        let without = Self.run(lp, rules: Self.neitherM1NorM2)
        #expect(without.outcome == .reduced)
        #expect(without.reduced.xl == [0, 0] && without.reduced.xu == [10, 10])
        let withM2 = Self.run(lp, rules: Self.withoutM1)
        #expect(withM2.outcome == .reduced && withM2.reduced.xl == [0, 0] && withM2.reduced.xu == [10, 0])
        #expect(without.statistics.fired(.boundTightening) == 0 && without.statistics.boundsTightened == 0)

        let with = Self.run(lp)
        let reason = Self.infeasibleReason(with)
        print("PRE-21.4 tighteningThatCrossesBoundsIsInfeasible: \(String(describing: reason))")
        #expect(reason?.contains("lower bound 3.0 above upper bound 2.0") == true)

        // An integer column: `2x + y ≥ 5` and `2x + y ≤ 5.5` with y in [0, 0.5] have the
        // points x in [2.25, 2.75] and none with x whole. Rounded inward, x ≥ 3 and x ≤ 2.
        let whole = denseLP(
            rows: [[2, 1], [2, 1]], rl: [5, -inf], ru: [inf, 5.5], c: [0, 0], xl: [0, 0], xu: [10, 0.5],
            integer: [0])
        #expect(Self.run(whole, rules: Self.withoutM1).outcome == .reduced)
        #expect(Self.infeasibleReason(Self.run(whole))?.contains("lower bound 3.0 above upper bound 2.0") == true)
    }

    /// Bounds that cross by no more than the feasibility tolerance are not infeasible: the
    /// package's one judge (`normalizeBounds`) reads a continuous column so as one value.
    /// `x + y ≤ 2`, `x − y ≥ 2 + 5e-8`: x ≤ 2 and x ≥ 2 + 5e-8.
    @Test func tighteningThatCrossesWithinTheToleranceIsOneValue() {
        let lp = denseLP(
            rows: [[1, 1], [1, -1]], rl: [-inf, 2 + 5e-8], ru: [2, inf], c: [0, 0], xl: [0, 0], xu: [10, 10])
        let pre = Self.run(lp)
        print("PRE-21.4 tighteningThatCrossesWithinTheToleranceIsOneValue: \(pre.outcome), x in [\(pre.reduced.xl[0]), \(pre.reduced.xu[0])], y in [\(pre.reduced.xl[1]), \(pre.reduced.xu[1])]")
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] == pre.reduced.xu[0])
        #expect(abs(pre.reduced.xl[0] - 2) <= 1e-7)
    }

    /// What a run counts: one firing for each entry (row, column) at which M1 replaced a
    /// bound, and the bounds it replaced. `x + y ≤ 4` with x in [0, 10], y in [1, 10]:
    /// x ≤ 3 and y ≤ 4 in the first pass, nothing in the second. Every row and column stays.
    @Test func aRunCountsWhatM1Tightened() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [1, 1], xl: [0, 1], xu: [10, 10])
        // M1's counts, so without M2 (PRE-22.5); the default run is at the end of the test.
        let pre = Self.run(lp, rules: Self.m1WithoutM2)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl == [0, 1] && pre.reduced.xu == [3, 4])
        #expect(pre.statistics.fired(.boundTightening) == 2)
        #expect(pre.statistics.boundsTightened == 2)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.a == lp.a && pre.reduced.c == lp.c && pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru)
        #expect(pre.expandPrimal([3, 1]) == [3, 1])
        #expect(pre.columnOrigin == [0, 1] && pre.rowOrigin == [0])

        // An equation replaces both bounds of a column at one entry: one firing, two bounds.
        // `x + y = 4` with y in [1, 2] gives x in [2, 3]; y in [1, 2] is what that leaves.
        let equation = denseLP(rows: [[1, 1]], rl: [4], ru: [4], c: [1, 1], xl: [0, 1], xu: [10, 2])
        let both = Self.run(equation)
        #expect(both.reduced.xl == [2, 1] && both.reduced.xu == [3, 2])
        #expect(both.statistics.fired(.boundTightening) == 1 && both.statistics.boundsTightened == 2)

        // Without the member the run tightens nothing.
        let without = Self.run(lp, rules: Self.neitherM1NorM2)
        #expect(without.reduced.xl == [0, 1] && without.reduced.xu == [10, 10])
        #expect(without.statistics.fired(.boundTightening) == 0 && without.statistics.boundsTightened == 0)

        // With the default rules (M2 too, since PRE-22.5): M1 tightens x ≤ 3 and y ≤ 4 as
        // above; then P4 fixes x at 0 and y at 1 (costs 1, the row keeps neither from
        // falling), and in the second pass the row reaches 1 at most and is freed (P2).
        let all = Self.run(lp)
        #expect(all.reduced.xl == [0, 1] && all.reduced.xu == [0, 1] && all.reduced.ru == [inf])
        #expect(all.statistics.fired(.boundTightening) == 2 && all.statistics.boundsTightened == 4)
        #expect(all.statistics.fired(.dominatedColumns) == 2 && all.statistics.fired(.redundantRows) == 1)
        #expect(all.reduced.n == 2 && all.reduced.m == 1 && all.isIdentityMapping)
    }

    /// Mode `.full` with the member named: the rule does nothing, and the run is the run
    /// without it (rows, duals and bases are postsolved there, and a tightened bound has no
    /// postsolve step).
    @Test func inModeFullTheRuleDoesNothing() {
        let models = [
            denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [1, 1], xl: [0, 1], xu: [10, 10]),
            denseLP(rows: [[1, 1], [1, -1]], rl: [-inf, 3], ru: [2, inf], c: [0, 0], xl: [0, 0], xu: [10, 10]),
            denseLP(rows: [[1, 1], [1, -1]], rl: [-inf, 3], ru: [2, inf], c: [1, -1], xl: [0, 0], xu: [10, 10]),
            Self.creeping,
            denseLP(rows: [[1, -0.5], [-0.5, 1]], rl: [-inf, -inf], ru: [0, 1], c: [-1, -1], xl: [0, 0], xu: [10, 10]),
        ]
        for (index, lp) in models.enumerated() {
            let with = Self.run(lp, mode: .full)
            let without = Self.run(lp, mode: .full, rules: Self.withoutM1)
            #expect(with.outcome == without.outcome, "model \(index)")
            #expect(with.reduced == without.reduced, "model \(index)")
            #expect(with.statistics == without.statistics, "model \(index)")
            #expect(with.statistics.fired(.boundTightening) == 0, "model \(index)")
            #expect(with.columnOrigin == without.columnOrigin && with.rowOrigin == without.rowOrigin, "model \(index)")
        }
    }

    /// The creeping system of PRE-21.3 through `Presolve.run`: the passes end by themselves
    /// (the result is the same under a limit of 8, 20 and 100 passes: seven passes replace
    /// two bounds each, the eighth nothing), and the bounds are valid for the feasible set.
    @Test func theCreepingSystemEndsInARun() {
        let pre = Self.run(Self.creeping)
        print(
            "PRE-21.4 theCreepingSystemEndsInARun: \(pre.outcome), x in [\(pre.reduced.xl[0]), \(pre.reduced.xu[0])],",
            "y in [\(pre.reduced.xl[1]), \(pre.reduced.xu[1])], fired \(pre.statistics.fired(.boundTightening)),",
            "bounds tightened \(pre.statistics.boundsTightened)")
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.xl[0] <= 0 && pre.reduced.xl[1] <= 0)
        #expect(pre.reduced.xu[0] >= 2.0 / 3 && pre.reduced.xu[1] >= 4.0 / 3)
        #expect(pre.reduced.xl == [0, 0] && pre.reduced.xu == [0.667724609375, 1.3338623046875])
        #expect(pre.statistics.fired(.boundTightening) == 14 && pre.statistics.boundsTightened == 14)
        for limit in [7, 8, 100] {
            let other = Self.run(Self.creeping, maxPasses: limit)
            #expect(other.reduced == pre.reduced && other.statistics == pre.statistics, "limit \(limit)")
        }
        // A limit that cuts the passes short leaves looser bounds, still valid.
        let cut = Self.run(Self.creeping, maxPasses: 3)
        #expect(cut.reduced.xu == [0.9375, 1.46875])
        #expect(cut.statistics.fired(.boundTightening) == 6)
    }

    /// The model of `PresolveTests/boundsOnlyKeepsEveryRowAndColumn` with M1 named: the same
    /// bounds as without it. `2·x0 ≥ 3` implies x0 ≥ 1.5, but x0 has no upper bound and M1
    /// leaves the finite end of such a column (the singleton-row rule takes it); the second
    /// row, `x0 + x1 + x2 ≥ 2`, implies nothing inside the bounds.
    @Test func theBoundsOnlyModelWithM1Named() {
        let lp = denseLP(
            rows: [[2, 0, 0], [1, 1, 1]], rl: [3, 2], ru: [inf, inf], c: [1, 1, 1], xl: [0, 0.5, 4],
            xu: [inf, 2.5, 4], integer: [1])
        // M1's test, so without M2: since PRE-22.5 the default run also frees the second row
        // and fixes x1 (`PresolveTests/boundsOnlyKeepsEveryRowAndColumn` has that run).
        let pre = Self.run(lp, rules: Self.m1WithoutM2)
        print(
            "PRE-21.4 theBoundsOnlyModelWithM1Named: \(pre.outcome), xl \(pre.reduced.xl), xu \(pre.reduced.xu),",
            "M1 fired \(pre.statistics.fired(.boundTightening)), bounds tightened \(pre.statistics.boundsTightened)")
        let without = Self.run(lp, rules: Self.neitherM1NorM2)
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.n == 3 && pre.reduced.m == 2 && pre.isIdentityMapping)
        #expect(pre.reduced.xl == [1.5, 1, 4] && pre.reduced.xu == [inf, 2, 4])
        #expect(pre.reduced == without.reduced)
        #expect(pre.statistics.fired(.boundTightening) == 0)

        // Its infeasible model, `x ≥ 5` (a row) with x ≤ 3: infeasible with M1 named too.
        let infeasible = denseLP(
            rows: [[1, 0], [1, 1]], rl: [5, 0], ru: [inf, inf], c: [1, 1], xl: [0, 0], xu: [3, inf])
        let reason = Self.infeasibleReason(Self.run(infeasible))
        print("PRE-21.4 theBoundsOnlyModelWithM1Named, infeasible: \(String(describing: reason))")
        #expect(reason != nil)
    }

    // MARK: - PRE-21.5: validity by enumeration

    /// How many instances `tighteningInstance` is asked for: 40 in a debug build, 200 else.
    #if DEBUG
    static let tighteningCount = 40
    #else
    static let tighteningCount = 200
    #endif

    /// The `seed`-th small pure-integer model with integral data, from `randomMILP`: rows 2 to
    /// 4, columns 5 to 8 and column upper bound 1 to 3, each chosen from the seed. The box
    /// is at most 4⁸ = 65 536 points, inside the enumeration's limit. x = 0 is feasible (every
    /// row is `≤ ru` with `ru ≥ 0`).
    static func tighteningInstance(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x5EED_0021)
        let rows = rng.integer(in: 2...4)
        let columns = rng.integer(in: 5...8)
        let upper = rng.integer(in: 1...3)
        return InstanceGenerator.randomMILP(rows: rows, columns: columns, seed: seed, upper: upper)
    }

    /// Bound tightening by M1 (with every default rule) keeps every integer point: the list
    /// of feasible points of the reduced model, by enumeration, is that of the model as given.
    @Test func tighteningKeepsEveryIntegerPoint() {
        var failed = 0
        var total = 0
        var firedOn = 0
        var tightened = 0
        var smallest = Int.max
        var largest = 0
        var empty = 0
        for seed in 0..<UInt64(Self.tighteningCount) {
            let lp = Self.tighteningInstance(seed)
            // Without P4 (since PRE-22.5 it runs in this mode): a dominated column fixed through
            // its bounds keeps the optimum and not every point (`fix_lower_drops_points` in
            // `verification/lean/BoundRulesAsBounds.lean`), and this is M1's test of every
            // point. P2 and P3 keep every point (`free_row_same_mfeasible`,
            // `forcing_up_same_mfeasible`) and stay in.
            let pre = Presolve.run(
                lp, mode: .boundsOnly, options: .init(rules: Self.withM1.subtracting(.dominatedColumns)))
            guard let before = IntegerEnumeration.feasiblePoints(of: lp) else {
                Issue.record("seed \(seed): no list for the model as given")
                failed += 1
                continue
            }
            guard pre.outcome == .reduced else {
                Issue.record("seed \(seed): outcome \(pre.outcome), not reduced")
                failed += 1
                continue
            }
            guard let after = IntegerEnumeration.feasiblePoints(of: pre.reduced) else {
                Issue.record("seed \(seed): no list for the presolved model")
                failed += 1
                continue
            }
            if after != before {
                Issue.record("seed \(seed): \(before.count) points before, \(after.count) after")
                failed += 1
            }
            total += before.count
            smallest = Swift.min(smallest, before.count)
            largest = Swift.max(largest, before.count)
            if before.isEmpty { empty += 1 }
            if pre.statistics.fired(.boundTightening) > 0 { firedOn += 1 }
            tightened += pre.statistics.boundsTightened
        }
        print(
            "PRE-21.5 tighteningKeepsEveryIntegerPoint: \(Self.tighteningCount) instances, \(failed) failed,",
            "\(total) feasible points in all, M1 fired on \(firedOn) instances, \(tightened) bounds tightened,",
            "points per instance \(smallest) to \(largest), \(empty) instances without a point")
        #expect(failed == 0)
    }

    // MARK: - PRE-21.6: M1 among the default rules

    /// The default rules hold M1 since PRE-21.6: on the instances of PRE-21.5 the default
    /// run in mode `.boundsOnly` (what branch and bound's root presolve is) tightens at
    /// least one bound by M1 on more than half.
    @Test func tighteningFindsSomethingOnMostInstances() {
        var firedOn = 0
        var tightened = 0
        // The same run without M2 (the default run before PRE-22.5), for the count alone.
        var firedOnWithoutM2 = 0
        var tightenedWithoutM2 = 0
        for seed in 0..<UInt64(Self.tighteningCount) {
            let pre = Presolve.run(Self.tighteningInstance(seed), mode: .boundsOnly)
            if pre.statistics.fired(.boundTightening) > 0 { firedOn += 1 }
            tightened += pre.statistics.boundsTightened
            let before = Presolve.run(
                Self.tighteningInstance(seed), mode: .boundsOnly, options: .init(rules: Self.m1WithoutM2))
            if before.statistics.fired(.boundTightening) > 0 { firedOnWithoutM2 += 1 }
            tightenedWithoutM2 += before.statistics.boundsTightened
        }
        print(
            "PRE-21.6 tighteningFindsSomethingOnMostInstances: M1 fired on \(firedOn) of \(Self.tighteningCount)",
            "instances in the default run of mode .boundsOnly, \(tightened) bounds tightened in all",
            "(by every rule; without M2: M1 on \(firedOnWithoutM2), \(tightenedWithoutM2) bounds)")
        #expect(2 * firedOn > Self.tighteningCount, "\(firedOn) of \(Self.tighteningCount)")
    }

    /// The default run in mode `.full` (the presolve of an LP) is the run without the member:
    /// M1 does nothing where rows and columns may be removed.
    @Test func theDefaultRunInModeFullIsTheRunWithoutM1() {
        for seed in 0..<UInt64(8) {
            let lp = Self.tighteningInstance(seed)
            let pre = Presolve.run(lp, mode: .full)
            let without = Presolve.run(lp, mode: .full, options: .init(rules: Rules.all.subtracting(.boundTightening)))
            #expect(pre.statistics.fired(.boundTightening) == 0, "seed \(seed)")
            #expect(pre.outcome == without.outcome, "seed \(seed)")
            #expect(pre.reduced == without.reduced, "seed \(seed)")
        }
    }

    // MARK: - PRE-22.1: a redundant row is freed, not removed (P2 in mode `.boundsOnly`)

    /// A workspace in mode `.full` that has done nothing yet, for the gates of group PRE-22
    /// and for what the `.full` forms of the rules still do.
    static func fullWorkspace(_ lp: CompiledLP, rules: Rules = .all) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: rules))
    }

    /// `−3 ≤ x + y ≤ 5` and `x − y ≤ 0.5` with x, y in [0, 1]. The first row lies in [0, 2]
    /// and can never bind; the second reaches 1 and can.
    static let redundantModel = denseLP(
        rows: [[1, 1], [1, -1]], rl: [-3, -inf], ru: [5, 0.5], c: [1, 2], xl: [0, 0], xu: [1, 1])

    /// `1 ≤ x + y ≤ 5` with x, y in [0, 1]: the upper side can never bind, the lower one can.
    static let oneSideModel = denseLP(rows: [[1, 1]], rl: [1], ru: [5], c: [1, 2], xl: [0, 0], xu: [1, 1])

    /// The row of the specification: the redundant row keeps its place and gets the bounds
    /// ±∞; the row and column counts are those of the model, in the workspace and in the
    /// assembled problem; one firing, no step, no row removed.
    @Test func aRedundantRowIsFreedNotRemoved() {
        let lp = Self.redundantModel
        var ws = Self.workspace(lp)
        ws.redundantRowsAsBounds()
        #expect(ws.rowActive == [true, true] && ws.columnActive == [true, true])
        #expect(ws.rowCount == [2, 2] && ws.columnCount == [2, 2])
        #expect(ws.rl == [-inf, -inf] && ws.ru == [inf, 0.5])
        #expect(ws.statistics.fired(.redundantRows) == 1)
        #expect(ws.steps.isEmpty && ws.statistics.rowsRemoved == 0 && ws.statistics.columnsRemoved == 0)
        #expect(ws.statistics.boundsTightened == 0)
        #expect(ws.changed)
        // Nothing else moved: the column bounds, the objective constant.
        #expect(ws.xl == [0, 0] && ws.xu == [1, 1] && ws.c0 == 0)
        let pre = ws.assemble()
        #expect(pre.outcome == .reduced && pre.reduced.m == 2 && pre.reduced.n == 2)
        #expect(pre.reduced.rl == [-inf, -inf] && pre.reduced.ru == [inf, 0.5])
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.a == lp.a && pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu)
    }

    /// One side alone: the redundant side is set to its infinity, the other stays.
    @Test func aRedundantSideAloneIsFreed() {
        var ws = Self.workspace(Self.oneSideModel)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [1] && ws.ru == [inf] && ws.rowActive == [true])
        #expect(ws.statistics.fired(.redundantRows) == 1 && ws.changed && ws.steps.isEmpty)
        // The mirror, `−5 ≤ x + y ≤ 1`, loses its lower side.
        let mirror = denseLP(rows: [[1, 1]], rl: [-5], ru: [1], c: [-1, -2], xl: [0, 0], xu: [1, 1])
        ws = Self.workspace(mirror)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.ru == [1])
        #expect(ws.statistics.fired(.redundantRows) == 1 && ws.changed)
        // A row with one side infinite already and the other redundant: the finite side goes.
        let oneSided = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, 2], xl: [0, 0], xu: [1, 1])
        ws = Self.workspace(oneSided)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.ru == [inf] && ws.rowActive == [true])
        #expect(ws.statistics.fired(.redundantRows) == 1 && ws.statistics.rowsRemoved == 0)
    }

    /// A row that can bind on both sides stays as it is, and so does a row whose activity is
    /// not known (z has no upper bound). The third row is the control: it is freed.
    @Test func aRowThatCanBindStaysAsItIs() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1], [1, 1, 0]], rl: [0.5, -inf, -3], ru: [1.5, 5, 5], c: [0, 0, 0],
            xl: [0, 0, 0], xu: [1, 1, inf])
        var ws = Self.workspace(lp)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [0.5, -inf, -inf] && ws.ru == [1.5, 5, inf])
        #expect(ws.statistics.fired(.redundantRows) == 1)
    }

    /// The tolerance is the `.full` rule's, `removalTolerance(row:)`: the feasibility
    /// tolerance (1e-7) times the smaller of 1 and the row's largest coefficient magnitude.
    /// A side that is missed by 5e-8 at the extreme is freed, one missed by 2e-7 stays.
    @Test func aRowRedundantWithinTheToleranceIsFreed() {
        func freed(_ row: [Double], rl: Double = -inf, ru: Double = inf) -> (lower: Double, upper: Double, fired: Int) {
            let lp = denseLP(rows: [row], rl: [rl], ru: [ru], c: [1, 1], xl: [0, 0], xu: [1, 1])
            var ws = Self.workspace(lp)
            ws.redundantRowsAsBounds()
            return (ws.rl[0], ws.ru[0], ws.statistics.fired(.redundantRows))
        }
        // x + y reaches 2: `≤ 2 − 5e-8` is within the tolerance, `≤ 2 − 2e-7` is beyond it.
        #expect(freed([1, 1], ru: 2 - 5e-8) == (-inf, inf, 1))
        #expect(freed([1, 1], ru: 2 - 2e-7) == (-inf, 2 - 2e-7, 0))
        // x + y reaches 0 at least: `≥ 5e-8` within, `≥ 2e-7` beyond.
        #expect(freed([1, 1], rl: 5e-8) == (-inf, inf, 1))
        #expect(freed([1, 1], rl: 2e-7) == (2e-7, inf, 0))
        // Small coefficients, τ = 1e-7·1e-8: `1e-8·x + 1e-8·y ≥ 1e-8` says x + y ≥ 1 and
        // stays (the model of `aRowOfSmallCoefficientsIsJudgedAtItsOwnScale`); `≥ 0` is freed.
        #expect(freed([1e-8, 1e-8], rl: 1e-8) == (1e-8, inf, 0))
        #expect(freed([1e-8, 1e-8], rl: 0) == (-inf, inf, 1))
        // Ten columns in [0, 1] with the coefficient 0.1 and `≤ 1` (the model of
        // `aRowImpliedUpToRoundingIsRemoved`): implied up to rounding, freed.
        let n = 10
        let tenths = denseLP(
            rows: [[Double](repeating: 0.1, count: n)], rl: [-inf], ru: [1], c: [Double](repeating: -1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n))
        var ws = Self.workspace(tenths)
        ws.redundantRowsAsBounds()
        #expect(ws.ru == [inf] && ws.statistics.fired(.redundantRows) == 1)
    }

    /// A row of one column is the singleton-row rule's: `x ≤ 5` with x in [0, 1] is left
    /// alone, `x + y ≤ 9` is freed.
    @Test func aRedundantRowOfOneColumnIsLeftAlone() {
        let lp = denseLP(rows: [[1, 0], [1, 1]], rl: [-inf, -inf], ru: [5, 9], c: [1, 2], xl: [0, 0], xu: [1, 1])
        var ws = Self.workspace(lp)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf, -inf] && ws.ru == [5, inf])
        #expect(ws.statistics.fired(.redundantRows) == 1)
    }

    /// A call that frees nothing is not a firing and leaves `changed` alone: a freed row
    /// stays in the problem and is met again in every pass.
    @Test func aSecondCallFreesNothing() {
        var ws = Self.workspace(Self.redundantModel)
        ws.redundantRowsAsBounds()
        #expect(ws.statistics.fired(.redundantRows) == 1 && ws.changed)
        ws.changed = false
        ws.redundantRowsAsBounds()
        #expect(!ws.changed && ws.statistics.fired(.redundantRows) == 1)
        #expect(ws.rl == [-inf, -inf] && ws.ru == [inf, 0.5])
        // The row that lost one side: the second call finds nothing either.
        ws = Self.workspace(Self.oneSideModel)
        ws.redundantRowsAsBounds()
        ws.changed = false
        ws.redundantRowsAsBounds()
        #expect(!ws.changed && ws.statistics.fired(.redundantRows) == 1 && ws.rl == [1] && ws.ru == [inf])
    }

    /// The gate: nothing in mode `.full`, nothing without `.redundantRows`; the member alone
    /// is enough.
    @Test func freeingIsGatedByModeAndMember() {
        let lp = Self.redundantModel
        var full = Self.fullWorkspace(lp)
        full.redundantRowsAsBounds()
        #expect(full.rl == lp.rl && full.ru == lp.ru && full.rowActive == [true, true])
        #expect(full.statistics == Presolve.Statistics() && !full.changed && full.steps.isEmpty)
        for rules in [Rules.all.subtracting(.redundantRows), Rules.v01, []] {
            var without = Self.workspace(lp, rules: rules)
            without.redundantRowsAsBounds()
            #expect(without.rl == lp.rl && without.ru == lp.ru)
            #expect(without.statistics == Presolve.Statistics() && !without.changed)
        }
        var only = Self.workspace(lp, rules: .redundantRows)
        only.redundantRowsAsBounds()
        #expect(only.rl == [-inf, -inf] && only.ru == [inf, 0.5])
        #expect(only.statistics.fired(.redundantRows) == 1 && only.changed)
    }

    /// Mode `.full`'s `redundantRows()` does on the same models what it did: the row is
    /// removed with a step, the one side relaxed with a step; and in mode `.boundsOnly` that
    /// function hands over to `redundantRowsAsBounds()` (since PRE-22.5): the sides are
    /// freed, the row stays, no step.
    @Test func inModeFullARedundantRowIsStillRemoved() {
        let lp = Self.redundantModel
        var full = Self.fullWorkspace(lp, rules: .redundantRows)
        full.redundantRows()
        #expect(full.rowActive == [false, true] && full.columnCount == [1, 1])
        #expect(full.statistics.fired(.redundantRows) == 1 && full.statistics.rowsRemoved == 1)
        #expect(full.steps.count == 1 && full.changed)
        #expect(full.rl == lp.rl && full.ru == lp.ru)
        var side = Self.fullWorkspace(Self.oneSideModel, rules: .redundantRows)
        side.redundantRows()
        #expect(side.rowActive == [true] && side.rl == [1] && side.ru == [inf])
        #expect(side.statistics.fired(.redundantRows) == 1 && side.statistics.rowsRemoved == 0 && side.steps.count == 1)
        // Since PRE-22.5 the same function reaches the bounds form where rows are kept.
        var kept = Self.workspace(lp)
        kept.redundantRows()
        #expect(kept.rl == [-inf, -inf] && kept.ru == [inf, 0.5] && kept.rowActive == [true, true])
        #expect(kept.statistics.fired(.redundantRows) == 1 && kept.changed && kept.steps.isEmpty)
    }

    // MARK: - PRE-22.2: a forcing row fixes through the bounds (P3 in mode `.boundsOnly`)

    /// `x + y ≤ 3` and `x − y ≤ 10` with x an integer in [1, 4] and y in [2, 5]. The first
    /// row reaches 3 at least, at x = 1, y = 2: forcing at its upper side. The second lies
    /// in [−4, 2] and is not forcing.
    static let forcingModel = denseLP(
        rows: [[1, 1], [1, -1]], rl: [-inf, -inf], ru: [3, 10], c: [1, 1], xl: [1, 2], xu: [4, 5], integer: [0])

    /// The bounds and the counts after one call of `forcingRowsAsBounds()` on a workspace of
    /// mode `.boundsOnly` over the rows `rows·x ≤ ru` (and `≥ rl`).
    static func forced(
        _ rows: [[Double]], rl: [Double]? = nil, ru: [Double], xl: [Double], xu: [Double], integer: [Int32] = [],
        rules: Rules = withM1
    ) -> (xl: [Double], xu: [Double], fired: Int, tightened: Int, changed: Bool) {
        let lp = denseLP(
            rows: rows, rl: rl ?? [Double](repeating: -inf, count: rows.count), ru: ru,
            c: [Double](repeating: 1, count: xl.count), xl: xl, xu: xu, integer: integer)
        var ws = workspace(lp, rules: rules)
        ws.forcingRowsAsBounds()
        return (ws.xl, ws.xu, ws.statistics.fired(.forcingRows), ws.statistics.boundsTightened, ws.changed)
    }

    /// The row of the specification: the forcing row stays with its bounds, its columns have
    /// equal bounds at the forced bound, the integer one at an integer; the counts are those
    /// of the model, in the workspace and in the assembled problem.
    @Test func aForcingRowFixesThroughBounds() {
        let lp = Self.forcingModel
        var ws = Self.workspace(lp)
        #expect(ws.forcingSide(row: 0) == .upper && ws.forcingSide(row: 1) == nil)
        ws.forcingRowsAsBounds()
        #expect(ws.rowActive == [true, true] && ws.columnActive == [true, true])
        #expect(ws.rowCount == [2, 2] && ws.columnCount == [2, 2])
        #expect(ws.xl == [1, 2] && ws.xu == [1, 2])
        #expect(ws.isInteger[0] && ws.xl[0] == ws.xl[0].rounded())
        #expect(ws.rl == lp.rl && ws.ru == lp.ru)
        #expect(ws.statistics.fired(.forcingRows) == 1 && ws.statistics.boundsTightened == 2)
        #expect(ws.steps.isEmpty && ws.statistics.rowsRemoved == 0 && ws.statistics.columnsRemoved == 0)
        #expect(ws.changed && ws.c0 == 0 && ws.removedValue == [0, 0])
        // The activity follows the bounds: the row is at its bound over the fixed box.
        #expect(ws.minActivity(row: 0) == 3 && ws.maxActivity(row: 0) == 3)
        let pre = ws.assemble()
        #expect(pre.outcome == .reduced && pre.reduced.m == 2 && pre.reduced.n == 2)
        #expect(pre.reduced.xl == [1, 2] && pre.reduced.xu == [1, 2])
        #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru && pre.reduced.a == lp.a)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
    }

    /// Forcing at the lower side: `x − y ≥ 1` with x, y in [0, 1] reaches 1 at most, at
    /// x = 1 (its upper bound) and y = 0 (a negative entry: its lower bound).
    @Test func aRowForcingAtItsLowerSideFixesThroughBounds() {
        let result = Self.forced([[1, -1]], rl: [1], ru: [inf], xl: [0, 0], xu: [1, 1])
        #expect(result == ([1, 0], [1, 0], 1, 2, true))
        // An equation that is forcing at its lower side: `x + y = 2`.
        #expect(Self.forced([[1, 1]], rl: [2], ru: [2], xl: [0, 0], xu: [1, 1]) == ([1, 1], [1, 1], 1, 2, true))
    }

    /// Forcing at the upper side, a column with a negative entry goes to its upper bound:
    /// `x − 2y ≤ −4` with x in [0, 3], y in [0, 2] reaches −4 at least, at x = 0, y = 2.
    @Test func aNegativeCoefficientIsForcedToTheUpperBound() {
        #expect(Self.forced([[1, -2]], ru: [-4], xl: [0, 0], xu: [3, 2]) == ([0, 2], [0, 2], 1, 2, true))
    }

    /// An entry stored as 0 says nothing about its column: `x + y + 0·z ≤ 0` fixes x and y
    /// and leaves z its range.
    @Test func aStoredZeroIsNotForced() {
        let a = SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [1, 1, 0])
        let lp = CompiledLP(a: a, c: [1, 1, -1], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-inf], ru: [0])
        var ws = Self.workspace(lp)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [0, 0, 0] && ws.xu == [0, 0, 1])
        #expect(ws.statistics.fired(.forcingRows) == 1 && ws.statistics.boundsTightened == 2)
        #expect(ws.rowCount == [3] && ws.columnCount == [1, 1, 1] && ws.rowActive == [true])
    }

    /// Rows are judged in index order with the activity as it is then (the model of
    /// `aSecondForcingRowIsJudgedAfterTheFirstFixedItsColumn`): `x + y ≤ 1` fixes x = 1,
    /// y = 0; `x + z + w ≥ 7` reaches 8 before that and 7 with x fixed: forcing at lower in
    /// the same call, z = w = 3. In the other order the second row waits for the next call.
    @Test func aRowThatSharesAColumnIsJudgedWithTheColumnFixed() {
        let first = Self.forced(
            [[1, 1, 0, 0], [1, 0, 1, 1]], rl: [-inf, 7], ru: [1, inf], xl: [1, 0, 0, 0], xu: [2, 1, 3, 3])
        #expect(first == ([1, 0, 3, 3], [1, 0, 3, 3], 2, 4, true))
        let lp = denseLP(
            rows: [[1, 0, 1, 1], [1, 1, 0, 0]], rl: [7, -inf], ru: [inf, 1], c: [1, 1, 1, 1], xl: [1, 0, 0, 0],
            xu: [2, 1, 3, 3])
        var ws = Self.workspace(lp)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 0, 0, 0] && ws.xu == [1, 0, 3, 3] && ws.statistics.fired(.forcingRows) == 1)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 0, 3, 3] && ws.xu == [1, 0, 3, 3])
        #expect(ws.statistics.fired(.forcingRows) == 2 && ws.statistics.boundsTightened == 4)
    }

    /// An integer column whose forced bound is not a whole number: the whole row is left
    /// alone (the problem has no mixed-integer point; the rule writes no fractional fixing).
    /// `x + y ≤ 2` with x in [0.5, 4] and y in [1.5, 5] is forcing at x = 0.5, y = 1.5.
    @Test func anIntegerColumnWithAFractionalForcedBoundIsNotFixed() {
        let withoutRounding = Self.withM1.subtracting(.integerRounding)
        // Continuous columns: fixed (the control).
        #expect(
            Self.forced([[1, 1]], ru: [2], xl: [0.5, 1.5], xu: [4, 5], rules: withoutRounding)
                == ([0.5, 1.5], [0.5, 1.5], 1, 2, true))
        // x an integer: nothing is fixed, not y either, and it is no firing.
        #expect(
            Self.forced([[1, 1]], ru: [2], xl: [0.5, 1.5], xu: [4, 5], integer: [0], rules: withoutRounding)
                == ([0.5, 1.5], [4, 5], 0, 0, false))
        // The function does not round: called by hand under the default rules it reads the
        // bound as it is and leaves the row alone too (rule 6 rounds at the start of a pass).
        #expect(
            Self.forced([[1, 1]], ru: [2], xl: [0.5, 1.5], xu: [4, 5], integer: [0])
                == ([0.5, 1.5], [4, 5], 0, 0, false))
        // An integer column at a whole bound next to a continuous one at a fractional bound
        // (`x + y ≤ 3.5` with x in [2, 4]): fixed.
        #expect(
            Self.forced([[1, 1]], ru: [3.5], xl: [2, 1.5], xu: [4, 5], integer: [0], rules: withoutRounding)
                == ([2, 1.5], [2, 1.5], 1, 2, true))
    }

    /// A row with a column whose working bounds cross is left alone: `x + y ≤ 1` with x in
    /// [1, 0] and y in [0, 1] has no point, and it reads as forcing (L = 1); fixing x = 1,
    /// y = 0 would give the problem a point.
    @Test func aRowWithCrossedBoundsIsNotForced() {
        // The control, with x in [1, 2]: fixed.
        #expect(Self.forced([[1, 1]], ru: [1], xl: [1, 0], xu: [2, 1]) == ([1, 0], [1, 0], 1, 2, true))
        let crossed = denseLP(rows: [[1, 1]], rl: [-inf], ru: [1], c: [1, 1], xl: [1, 0], xu: [0, 1])
        var ws = Self.workspace(crossed)
        #expect(ws.forcingSide(row: 0) == .upper)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 0] && ws.xu == [0, 1])
        #expect(ws.statistics.fired(.forcingRows) == 0 && ws.statistics.boundsTightened == 0 && !ws.changed)
        // A column of the row with a stored zero and crossed bounds: left alone as well.
        let a = SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [1, 1, 0])
        let zero = CompiledLP(a: a, c: [1, 1, 1], xl: [0, 0, 1], xu: [1, 1, 0], rl: [-inf], ru: [0])
        ws = Self.workspace(zero)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [0, 0, 1] && ws.xu == [1, 1, 0] && ws.statistics.fired(.forcingRows) == 0)
        // In a run the crossing is judged before the rule is reached, in either mode.
        for mode in [Presolve.Mode.full, .boundsOnly] {
            let pre = Presolve.run(crossed, mode: mode, options: .init(rules: [.forcingRows]))
            #expect(Self.infeasibleReason(pre) != nil, "mode \(mode)")
        }
    }

    /// A row that is not forcing is left alone: a slack or a miss of 5e-8 is not rounding
    /// (rows 5 and 6 of `forcingSidesAreRecognised`), nor is a slack that is a range of a
    /// column (`aSlackThatIsARangeOfAColumnForcesNothing`). The first line is the control.
    @Test func aRowThatIsNotForcingIsLeftAlone() {
        #expect(Self.forced([[1, 1]], ru: [0], xl: [0, 0], xu: [1, 1]) == ([0, 0], [0, 0], 1, 2, true))
        #expect(Self.forced([[1, 1]], ru: [5e-8], xl: [0, 0], xu: [1, 1]) == ([0, 0], [1, 1], 0, 0, false))
        #expect(Self.forced([[1, 1]], ru: [-5e-8], xl: [0, 0], xu: [1, 1]) == ([0, 0], [1, 1], 0, 0, false))
        #expect(Self.forced([[1, 1]], ru: [1e-3], xl: [0, 0], xu: [1, 1]) == ([0, 0], [1, 1], 0, 0, false))
        #expect(
            Self.forced([[1, 1e-6]], ru: [1000 + 9e-10], xl: [1000, 0], xu: [2000, 1])
                == ([1000, 0], [2000, 1], 0, 0, false))
        // A row of one column is the singleton-row rule's: `x ≤ 0` with x in [0, 1].
        #expect(Self.forced([[1, 0]], ru: [0], xl: [0, 0], xu: [1, 1]) == ([0, 0], [1, 1], 0, 0, false))
    }

    /// A forcing row whose columns are all fixed already is no firing and leaves `changed`
    /// alone: the row stays in the problem and is met again in every pass.
    @Test func aSecondCallFixesNothing() {
        var ws = Self.workspace(Self.forcingModel)
        ws.forcingRowsAsBounds()
        #expect(ws.statistics.fired(.forcingRows) == 1 && ws.changed)
        ws.changed = false
        #expect(ws.forcingSide(row: 0) == .upper)
        ws.forcingRowsAsBounds()
        #expect(!ws.changed && ws.statistics.fired(.forcingRows) == 1 && ws.statistics.boundsTightened == 2)
        #expect(ws.xl == [1, 2] && ws.xu == [1, 2])
    }

    /// The gate: nothing in mode `.full`, nothing without `.forcingRows`; the member alone
    /// is enough.
    @Test func fixingThroughBoundsIsGatedByModeAndMember() {
        let lp = Self.forcingModel
        var full = Self.fullWorkspace(lp)
        full.forcingRowsAsBounds()
        #expect(full.xl == lp.xl && full.xu == lp.xu && full.rowActive == [true, true])
        #expect(full.columnActive == [true, true] && full.statistics == Presolve.Statistics() && !full.changed)
        for rules in [Rules.all.subtracting(.forcingRows), Rules.v01, []] {
            var without = Self.workspace(lp, rules: rules)
            without.forcingRowsAsBounds()
            #expect(without.xl == lp.xl && without.xu == lp.xu)
            #expect(without.statistics == Presolve.Statistics() && !without.changed)
        }
        var only = Self.workspace(lp, rules: .forcingRows)
        only.forcingRowsAsBounds()
        #expect(only.xl == [1, 2] && only.xu == [1, 2])
        #expect(only.statistics.fired(.forcingRows) == 1 && only.changed)
    }

    /// Mode `.full`'s `forcingRows()` does on the same model what it did: the row and its
    /// columns are removed with one step; and in mode `.boundsOnly` that function hands over
    /// to `forcingRowsAsBounds()` (since PRE-22.5): the columns are fixed through their
    /// bounds, the row stays, no step.
    @Test func inModeFullAForcingRowIsStillRemoved() {
        let lp = Self.forcingModel
        var full = Self.fullWorkspace(lp, rules: .forcingRows)
        full.forcingRows()
        #expect(full.rowActive == [false, true] && full.columnActive == [false, false])
        #expect(full.statistics.fired(.forcingRows) == 1 && full.statistics.rowsRemoved == 1)
        #expect(full.statistics.columnsRemoved == 2 && full.statistics.boundsTightened == 0)
        #expect(full.steps.count == 1 && full.changed && full.removedValue == [1, 2] && full.c0 == 3)
        // x = 1 and y = 2 moved into the other row: `x − y ≤ 10` is `0 ≤ 11`.
        #expect(full.ru == [3, 11] && full.rowCount[1] == 0)
        // Since PRE-22.5 the same function reaches the bounds form where rows are kept.
        var kept = Self.workspace(lp)
        kept.forcingRows()
        #expect(kept.xl == [1, 2] && kept.xu == [1, 2] && kept.columnActive == [true, true])
        #expect(kept.statistics.fired(.forcingRows) == 1 && kept.changed && kept.steps.isEmpty)
    }

    /// In the fixed box the row holds with equality and is redundant on both sides: P2 frees
    /// it. `x + y = 3` with x in [1, 4], y in [2, 5], in either order of the two rules.
    @Test func aForcedRowIsRedundantAfterwards() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [3], c: [1, 1], xl: [1, 2], xu: [4, 5])
        var ws = Self.workspace(lp)
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 2] && ws.xu == [1, 2] && ws.rl == [3] && ws.ru == [3])
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.ru == [inf] && ws.rowActive == [true])
        #expect(ws.statistics.fired(.forcingRows) == 1 && ws.statistics.fired(.redundantRows) == 1)
        // P2 first: the side opposite to the forcing one goes, the row is still forcing.
        ws = Self.workspace(lp)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.ru == [3])
        ws.forcingRowsAsBounds()
        #expect(ws.xl == [1, 2] && ws.xu == [1, 2])
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.ru == [inf])
        #expect(ws.statistics.fired(.forcingRows) == 1 && ws.statistics.fired(.redundantRows) == 2)
    }

    // MARK: - PRE-22.3: a dominated column is fixed through its bounds (P4 in mode `.boundsOnly`)

    /// `min x − y + 2.5` s.t. `x + y ≤ 8`, x in [3, 7], y in [0, 3]. x: cost 1, no down-lock
    /// (a positive entry, rl = −∞): dominated at its lower bound. y: cost −1, and the row
    /// keeps it from rising.
    static let dominatedModel = denseLP(
        rows: [[1, 1]], rl: [-inf], ru: [8], c: [1, -1], xl: [3, 0], xu: [7, 3], c0: 2.5)

    /// `min x − y` s.t. `x + y ≤ 10`, x in (−∞, 5], y in [0, 3] (the model of
    /// `aDominatedColumnThatImprovesForeverIsRecorded`): x falls forever.
    static let fallingModel = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [1, -1], xl: [-inf, 0], xu: [5, 3])

    /// The workspace of mode `.boundsOnly` after one call of `dominatedColumnsAsBounds()`,
    /// and the reason the call returned.
    static func dominated(_ lp: CompiledLP, rules: Rules = withM1) -> (ws: PresolveWorkspace, reason: String?) {
        var ws = workspace(lp, rules: rules)
        let reason = ws.dominatedColumnsAsBounds()
        return (ws, reason)
    }

    /// The row of the specification: the dominated column has equal bounds at the dominated
    /// bound and stays, in its row; the counts are those of the model, in the workspace and
    /// in the assembled problem; `c0` is not touched.
    @Test func aDominatedColumnIsFixedThroughItsBounds() {
        let lp = Self.dominatedModel
        let (ws, reason) = Self.dominated(lp)
        #expect(reason == nil)
        #expect(ws.rowActive == [true] && ws.columnActive == [true, true])
        #expect(ws.rowCount == [2] && ws.columnCount == [1, 1])
        #expect(ws.xl == [3, 0] && ws.xu == [3, 3])
        #expect(ws.statistics.fired(.dominatedColumns) == 1 && ws.statistics.boundsTightened == 1)
        #expect(ws.steps.isEmpty && ws.statistics.columnsRemoved == 0 && ws.statistics.rowsRemoved == 0)
        #expect(ws.changed && ws.c0 == 2.5 && ws.c == lp.c && ws.removedValue == [0, 0])
        #expect(ws.rl == lp.rl && ws.ru == lp.ru && ws.unboundedColumn == nil)
        // Nothing is substituted: the column is in its row, and the activity follows it.
        #expect(ws.minActivity(row: 0) == 3 && ws.maxActivity(row: 0) == 6)
        let pre = ws.assemble()
        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 2)
        #expect(pre.reduced.xl == [3, 0] && pre.reduced.xu == [3, 3])
        #expect(pre.reduced.c0 == 2.5 && pre.reduced.c == lp.c && pre.reduced.a == lp.a)
        #expect(pre.isIdentityMapping && pre.removedColumns == 0 && pre.unboundedColumn == nil)
    }

    /// The mirror: `min −x + y` s.t. `x + y ≥ 2`. x: cost −1, no up-lock (a positive entry,
    /// ru = +∞): fixed at its upper bound. y: cost 1, kept from falling by the row.
    @Test func aDominatedColumnIsFixedAtItsUpperBound() {
        let lp = denseLP(rows: [[1, 1]], rl: [2], ru: [inf], c: [-1, 1], xl: [3, 0], xu: [7, 3])
        let (ws, reason) = Self.dominated(lp)
        #expect(reason == nil && ws.xl == [7, 0] && ws.xu == [7, 3])
        #expect(ws.statistics.fired(.dominatedColumns) == 1 && ws.statistics.boundsTightened == 1 && ws.changed)
        // A negative entry turns the locks round: in `−x + y ≥ −4` raising x lowers the row.
        // Cost 1, no down-lock (a negative entry, ru = +∞): fixed at its lower bound.
        let negative = denseLP(rows: [[-1, 1]], rl: [-4], ru: [inf], c: [1, 1], xl: [3, 0], xu: [7, 3])
        let other = Self.dominated(negative).ws
        #expect(other.xl == [3, 0] && other.xu == [3, 3] && other.statistics.fired(.dominatedColumns) == 1)
    }

    /// A cost of 0 (or −0.0) with neither lock satisfies both cases: the lower bound is taken;
    /// the upper one only where there is no finite lower bound; a free column is left alone.
    @Test func aCostlessColumnWithNeitherLockTakesItsLowerBound() {
        func fixed(_ cost: Double, _ lower: Double, _ upper: Double) -> (Double, Double, Int) {
            // A free row locks nothing.
            let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [inf], c: [cost, -1], xl: [lower, 0], xu: [upper, 0])
            let ws = Self.dominated(lp).ws
            return (ws.xl[0], ws.xu[0], ws.statistics.fired(.dominatedColumns))
        }
        #expect(fixed(0, 2, 5) == (2, 2, 1))
        #expect(fixed(-0.0, 2, 5) == (2, 2, 1))
        #expect(fixed(0, -inf, 5) == (5, 5, 1))
        #expect(fixed(0, -inf, inf) == (-inf, inf, 0))
        #expect(Self.dominated(denseLP(rows: [[1, 1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [-inf, 0], xu: [inf, 0])).ws.unboundedColumn == nil)
    }

    /// A lock keeps the column: cost 1 under `x + y ≥ 2` (lowering x can violate the row),
    /// cost −1 under `x + y ≤ 8`, cost 1 under `−x + y ≤ 4`. The first line is the control.
    @Test func aLockKeepsTheColumn() {
        func fired(_ row: [Double], rl: Double, ru: Double, cost: Double) -> Int {
            // y is locked both ways by its own row, `0 ≤ y ≤ 3` as a row of one column.
            let lp = denseLP(
                rows: [row, [0, 1]], rl: [rl, 0], ru: [ru, 3], c: [cost, 0], xl: [3, 0], xu: [7, 3])
            let ws = Self.dominated(lp).ws
            return ws.statistics.fired(.dominatedColumns)
        }
        #expect(fired([1, 1], rl: -inf, ru: 8, cost: 1) == 1)
        #expect(fired([1, 1], rl: 2, ru: inf, cost: 1) == 0)
        #expect(fired([1, 1], rl: -inf, ru: 8, cost: -1) == 0)
        #expect(fired([-1, 1], rl: -inf, ru: 4, cost: 1) == 0)
        #expect(fired([1, 1], rl: 2, ru: 8, cost: 0) == 0)
    }

    /// The locks are read on the working row bounds: a lock on a row that
    /// `redundantRowsAsBounds()` has freed no longer keeps the column. `min x + y` s.t.
    /// `x + y ≥ −3` with x, y in [0, 1]: the row cannot bind.
    @Test func aLockOnAFreedRowNoLongerKeepsTheColumn() {
        let lp = denseLP(rows: [[1, 1]], rl: [-3], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        var ws = Self.workspace(lp)
        #expect(ws.downLocks(column: 0) == 1)
        #expect(ws.dominatedColumnsAsBounds() == nil)
        #expect(ws.xl == [0, 0] && ws.xu == [1, 1] && ws.statistics.fired(.dominatedColumns) == 0 && !ws.changed)
        ws.redundantRowsAsBounds()
        #expect(ws.rl == [-inf] && ws.downLocks(column: 0) == 0)
        #expect(ws.dominatedColumnsAsBounds() == nil)
        #expect(ws.xl == [0, 0] && ws.xu == [0, 0] && ws.statistics.fired(.dominatedColumns) == 2)
    }

    /// An integer column with a fractional bound, x in [0.5, 7.5] in the model of the first
    /// test: with `.integerRounding` the bound is rounded (⌈0.5⌉ = 1) and taken; without it
    /// the column is left alone (fixing an integer column at 0.5 is wrong).
    @Test func anIntegerColumnIsFixedAtAWholeBoundOrLeftAlone() {
        func model(_ lower: Double, _ upper: Double, cost: Double = 1, rl: Double = -inf, ru: Double = 8) -> CompiledLP {
            denseLP(rows: [[1, 1]], rl: [rl], ru: [ru], c: [cost, -cost], xl: [lower, 0], xu: [upper, 3], integer: [0])
        }
        let withoutRounding = Self.withM1.subtracting(.integerRounding)
        var ws = Self.dominated(model(0.5, 7.5)).ws
        #expect(ws.xl == [1, 0] && ws.xu == [1, 3] && ws.changed)
        #expect(ws.statistics.fired(.dominatedColumns) == 1 && ws.statistics.fired(.integerRounding) == 1)
        #expect(ws.statistics.boundsTightened == 3)
        ws = Self.dominated(model(0.5, 7.5), rules: withoutRounding).ws
        #expect(ws.xl == [0.5, 0] && ws.xu == [7.5, 3] && !ws.changed && ws.statistics == Presolve.Statistics())
        // A whole bound is taken without the rounding rule too: x in [3, 7.5] at 3.
        ws = Self.dominated(model(3, 7.5), rules: withoutRounding).ws
        #expect(ws.xl == [3, 0] && ws.xu == [3, 3] && ws.statistics.fired(.dominatedColumns) == 1)
        // The upper side, cost −1 under `x + y ≥ 2`: ⌊7.5⌋ = 7 with the rounding, left alone
        // without it.
        ws = Self.dominated(model(0.5, 7.5, cost: -1, rl: 2, ru: inf)).ws
        #expect(ws.xl == [7, 0] && ws.xu == [7, 3] && ws.statistics.fired(.dominatedColumns) == 1)
        ws = Self.dominated(model(0.5, 7.5, cost: -1, rl: 2, ru: inf), rules: withoutRounding).ws
        #expect(ws.xl == [0.5, 0] && ws.xu == [7.5, 3] && ws.statistics.fired(.dominatedColumns) == 0)
        // No whole value between the bounds: the reason of `normalizeBounds`.
        #expect(Self.dominated(model(0.25, 0.75)).reason?.contains("above upper bound") == true)
    }

    /// PRE-09.3 where rows and columns are kept: a column that improves forever is recorded
    /// and is not a firing (no count, no `changed`), and `assemble()` hands the record on.
    @Test func aColumnThatImprovesForeverIsRecordedInBoundsOnly() {
        let down = Self.fallingModel
        var (ws, reason) = Self.dominated(down)
        #expect(reason == nil && ws.unboundedColumn == 0 && ws.unboundedDirection == -1)
        #expect(ws.statistics == Presolve.Statistics() && !ws.changed && ws.steps.isEmpty && !ws.usedRulesBeyondV01)
        #expect(ws.xl == down.xl && ws.xu == down.xu && ws.columnActive == [true, true])
        var pre = ws.assemble()
        #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == -1 && pre.unboundedColumnRay() == [-1, 0])
        #expect(pre.outcome == .reduced && pre.isIdentityMapping && pre.reduced.n == 2 && pre.reduced.m == 1)
        // A second call records the same column again and is no firing either.
        #expect(ws.dominatedColumnsAsBounds() == nil && ws.unboundedColumn == 0 && !ws.changed)
        // The mirror: min −x − y, −x + y ≤ 10 (a negative entry, rl = −∞: no up-lock), x ≥ 0.
        let up = denseLP(rows: [[-1, 1]], rl: [-inf], ru: [10], c: [-1, -1], xl: [0, 0], xu: [inf, 3])
        (ws, reason) = Self.dominated(up)
        #expect(reason == nil && ws.unboundedColumn == 0 && ws.unboundedDirection == 1)
        #expect(ws.statistics.fired(.dominatedColumns) == 0 && !ws.changed)
        pre = ws.assemble()
        #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == 1)
        // A workspace that recorded nothing hands on nothing.
        let none = Self.workspace(Self.dominatedModel).assemble()
        #expect(none.unboundedColumn == nil && none.unboundedDirection == 0)
    }

    /// Without a cost the rule does not apply to a column with no finite bound to take:
    /// nothing is recorded. With the cost 1 the same column is (the control).
    @Test func aCostlessUnboundedColumnIsLeftAlone() {
        #expect(Self.dominated(Self.fallingModel).ws.unboundedColumn == 0)
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [0, -1], xl: [-inf, 0], xu: [5, 3])
        let (ws, reason) = Self.dominated(lp)
        #expect(reason == nil && ws.unboundedColumn == nil && ws.unboundedDirection == 0)
        #expect(ws.xl == lp.xl && ws.xu == lp.xu && ws.statistics == Presolve.Statistics() && !ws.changed)
    }

    /// The first column recorded wins. `min x − z` s.t. `x + y − z ≤ 10`, x in (−∞, 5],
    /// y in [0, 3], z in [0, +∞): x falls forever and z rises forever; y, costless and
    /// without a down-lock, is fixed at 0.
    @Test func aSecondImprovingColumnDoesNotReplaceTheFirst() {
        let lp = denseLP(rows: [[1, 1, -1]], rl: [-inf], ru: [10], c: [1, 0, -1], xl: [-inf, 0, 0], xu: [5, 3, inf])
        let (ws, reason) = Self.dominated(lp)
        #expect(reason == nil && ws.unboundedColumn == 0 && ws.unboundedDirection == -1)
        #expect(ws.xl == [-inf, 0, 0] && ws.xu == [5, 0, inf] && ws.statistics.fired(.dominatedColumns) == 1)
        // Whoever recorded first: a record that is there stays.
        var held = Self.workspace(lp)
        held.unboundedColumn = 2
        held.unboundedDirection = 1
        #expect(held.dominatedColumnsAsBounds() == nil)
        #expect(held.unboundedColumn == 2 && held.unboundedDirection == 1 && held.xu == [5, 0, inf])
    }

    /// The column's own bounds are judged before it is taken (`normalizeBounds`): bounds that
    /// cross beyond the tolerance give a reason; within it the column becomes one value,
    /// which sets `changed` and is no firing; a column the rule does not take is not judged.
    @Test func crossedBoundsOfADominatedColumnGiveAReason() {
        func model(_ lower: Double, _ upper: Double, rl: Double = -inf, ru: Double = 8) -> CompiledLP {
            denseLP(rows: [[1, 1]], rl: [rl], ru: [ru], c: [1, -1], xl: [lower, 0], xu: [upper, 3])
        }
        let beyond = Self.dominated(model(2, 1))
        #expect(beyond.reason?.contains("lower bound 2.0 above upper bound 1.0") == true)
        #expect(beyond.ws.xl == [2, 0] && beyond.ws.xu == [1, 3] && beyond.ws.statistics.fired(.dominatedColumns) == 0)
        let within = Self.dominated(model(1 + 5e-8, 1))
        #expect(within.reason == nil && within.ws.xl[0] == within.ws.xu[0] && abs(within.ws.xl[0] - 1) <= 1e-7)
        #expect(within.ws.changed && within.ws.statistics.fired(.dominatedColumns) == 0)
        // `2 ≤ x + y ≤ 8` locks x both ways: the rule passes the column by, crossed or not.
        let locked = Self.dominated(model(2, 1, rl: 2))
        #expect(locked.reason == nil && locked.ws.xl == [2, 0] && locked.ws.xu == [1, 3] && !locked.ws.changed)
    }

    /// A column whose bounds are equal already is no firing and leaves `changed` alone.
    @Test func aSecondCallFixesNoColumn() {
        var ws = Self.workspace(Self.dominatedModel)
        #expect(ws.dominatedColumnsAsBounds() == nil)
        #expect(ws.statistics.fired(.dominatedColumns) == 1 && ws.changed)
        ws.changed = false
        #expect(ws.dominatedColumnsAsBounds() == nil)
        #expect(!ws.changed && ws.statistics.fired(.dominatedColumns) == 1 && ws.statistics.boundsTightened == 1)
        #expect(ws.xl == [3, 0] && ws.xu == [3, 3])
    }

    /// The gate: nothing in mode `.full` and nothing without `.dominatedColumns`, not the
    /// record of a column that improves forever either; the member alone is enough.
    @Test func fixingADominatedColumnIsGatedByModeAndMember() {
        for lp in [Self.dominatedModel, Self.fallingModel] {
            var full = Self.fullWorkspace(lp)
            #expect(full.dominatedColumnsAsBounds() == nil)
            #expect(full.xl == lp.xl && full.xu == lp.xu && full.columnActive == [true, true])
            #expect(full.statistics == Presolve.Statistics() && !full.changed && full.unboundedColumn == nil)
            for rules in [Rules.all.subtracting(.dominatedColumns), Rules.v01, []] {
                let without = Self.dominated(lp, rules: rules).ws
                #expect(without.xl == lp.xl && without.xu == lp.xu && without.unboundedColumn == nil)
                #expect(without.statistics == Presolve.Statistics() && !without.changed)
            }
        }
        let only = Self.dominated(Self.dominatedModel, rules: .dominatedColumns).ws
        #expect(only.xl == [3, 0] && only.xu == [3, 3] && only.statistics.fired(.dominatedColumns) == 1 && only.changed)
        #expect(Self.dominated(Self.fallingModel, rules: .dominatedColumns).ws.unboundedColumn == 0)
    }

    /// Mode `.full`'s `dominatedColumns()` does on the same models what it did: the column
    /// is removed with one step and its value substituted; the record of PRE-09.3 is as it
    /// was; and in mode `.boundsOnly` that function hands over to
    /// `dominatedColumnsAsBounds()` (since PRE-22.5): the column is fixed through its bounds
    /// and stays, no step, and the record of PRE-09.3 is made there too.
    @Test func inModeFullADominatedColumnIsStillRemoved() {
        let lp = Self.dominatedModel
        var full = Self.fullWorkspace(lp, rules: .dominatedColumns)
        #expect(full.dominatedColumns() == nil)
        #expect(full.columnActive == [false, true] && full.rowActive == [true] && full.rowCount == [1])
        #expect(full.statistics.fired(.dominatedColumns) == 1 && full.statistics.columnsRemoved == 1)
        #expect(full.statistics.boundsTightened == 0 && full.steps.count == 1 && full.changed)
        #expect(full.removedValue == [3, 0] && full.c0 == 5.5 && full.ru == [5])
        var falling = Self.fullWorkspace(Self.fallingModel, rules: .dominatedColumns)
        #expect(falling.dominatedColumns() == nil)
        #expect(falling.unboundedColumn == 0 && falling.unboundedDirection == -1)
        #expect(falling.statistics == Presolve.Statistics() && !falling.changed && falling.columnActive == [true, true])
        // Since PRE-22.5 the same function reaches the bounds form where columns are kept.
        var kept = Self.workspace(lp)
        #expect(kept.dominatedColumns() == nil)
        #expect(kept.xl == [3, 0] && kept.xu == [3, 3] && kept.columnActive == [true, true])
        #expect(kept.statistics.fired(.dominatedColumns) == 1 && kept.changed && kept.steps.isEmpty)
        var recorded = Self.workspace(Self.fallingModel)
        #expect(recorded.dominatedColumns() == nil)
        #expect(recorded.unboundedColumn == 0 && recorded.unboundedDirection == -1)
        #expect(recorded.xl == Self.fallingModel.xl && recorded.xu == Self.fallingModel.xu)
        #expect(recorded.statistics.fired(.dominatedColumns) == 0 && !recorded.changed)
    }

    /// The rule reads the stored cost, which is that of the minimisation: `max x − y` is
    /// stored as `min −x + y`. Under `x + y ≥ 2` x has no up-lock and goes to its upper bound.
    @Test func aMaximisedColumnIsFixedAtItsUpperBound() {
        let lp = denseLP(rows: [[1, 1]], rl: [2], ru: [inf], c: [0, 0], xl: [3, 0], xu: [7, 3], sense: .maximize)
            .withObjective([1, -1])
        #expect(lp.sense == .maximize && lp.c == [-1, 1])
        let (ws, reason) = Self.dominated(lp)
        #expect(reason == nil && ws.xl == [7, 0] && ws.xu == [7, 3])
        #expect(ws.statistics.fired(.dominatedColumns) == 1 && ws.changed)
        // Maximising a column that nothing keeps from rising: recorded, direction +1.
        let rising = denseLP(rows: [[1, 1]], rl: [2], ru: [inf], c: [0, 0], xl: [3, 0], xu: [inf, 3], sense: .maximize)
            .withObjective([1, -1])
        let record = Self.dominated(rising).ws
        #expect(record.unboundedColumn == 0 && record.unboundedDirection == 1 && record.statistics.fired(.dominatedColumns) == 0)
    }

    // MARK: - PRE-22.4: validity by enumeration

    /// The three rules of 22.1 to 22.3 driven by hand, as they were before they entered the
    /// presolve's pass (PRE-22.5; `compareBoundRulesInARun` has the run): a pass is `boundTightening()` (M1), `redundantRowsAsBounds()`
    /// (P2), `forcingRowsAsBounds()` (P3) and `dominatedColumnsAsBounds()` (P4), repeated
    /// until a pass changes nothing, at most 20 times. Returns the first reason a rule gives.
    static func boundRulesByHand(_ ws: inout PresolveWorkspace) -> String? {
        for _ in 0..<20 {
            ws.changed = false
            if let reason = ws.boundTightening() { return reason }
            ws.redundantRowsAsBounds()
            ws.forcingRowsAsBounds()
            if let reason = ws.dominatedColumnsAsBounds() { return reason }
            if !ws.changed { break }
        }
        return nil
    }

    /// What one comparison found, summed over a family of instances.
    struct BoundRuleTally {
        var instances = 0
        var failed = 0
        var redundantOn = 0, forcingOn = 0, dominatedOn = 0
        /// Instances on which M1 fired (PRE-22.5; not in `summary`).
        var tighteningOn = 0
        var rowsFreed = 0, columnsFixed = 0
        var differ: [String] = []

        var summary: String {
            "\(instances) instances, \(failed) failed, P2 (redundantRows) fired on \(redundantOn), "
                + "P3 (forcingRows) on \(forcingOn), P4 (dominatedColumns) on \(dominatedOn) instances, "
                + "\(rowsFreed) row sides freed and \(columnsFixed) columns fixed in all"
        }
    }

    /// One instance: the optimum of `lp` by enumeration, and of the problem the bound rules
    /// leave, by enumeration; the postsolve is the identity, so the optimal point of the
    /// presolved problem must be feasible for `lp` as given.
    static func compareBoundRules(
        _ lp: CompiledLP, seed: UInt64, family: String, rules: Rules = withM1, into tally: inout BoundRuleTally
    ) {
        tally.instances += 1
        var ws = workspace(lp, rules: rules)
        let reason = boundRulesByHand(&ws)
        judgeBoundRules(lp, pre: ws.assemble(), reason: reason, seed: seed, family: family, into: &tally)
    }

    /// The same instance through `Presolve.run` in mode `.boundsOnly` (PRE-22.5: the three
    /// rules are in the pass), judged by the same comparison.
    static func compareBoundRulesInARun(
        _ lp: CompiledLP, seed: UInt64, family: String, rules: Rules, into tally: inout BoundRuleTally
    ) {
        tally.instances += 1
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules))
        judgeBoundRules(lp, pre: pre, reason: infeasibleReason(pre), seed: seed, family: family, into: &tally)
    }

    /// The comparison of `compareBoundRules`, on the presolve `pre` of `lp` and the reason
    /// its rules gave, if one did (moved here unchanged for PRE-22.5, so that the rules by
    /// hand and the rules in a run are judged by the same lines).
    static func judgeBoundRules(
        _ lp: CompiledLP, pre: Presolve, reason: String?, seed: UInt64, family: String,
        into tally: inout BoundRuleTally
    ) {
        if pre.statistics.fired(.redundantRows) > 0 { tally.redundantOn += 1 }
        if pre.statistics.fired(.forcingRows) > 0 { tally.forcingOn += 1 }
        if pre.statistics.fired(.dominatedColumns) > 0 { tally.dominatedOn += 1 }
        if pre.statistics.fired(.boundTightening) > 0 { tally.tighteningOn += 1 }
        guard let points = IntegerEnumeration.feasiblePoints(of: lp) else {
            Issue.record("\(family) seed \(seed): no list for the model as given")
            tally.failed += 1
            return
        }
        if let reason {
            // The model has a point (x = 0): a rule that finds the problem infeasible or
            // unbounded here is wrong.
            Issue.record("\(family) seed \(seed): a rule gave the reason \(reason) on a model with \(points.count) points")
            tally.failed += 1
            return
        }
        guard pre.outcome == .reduced, pre.reduced.m == lp.m, pre.reduced.n == lp.n else {
            Issue.record("\(family) seed \(seed): outcome \(pre.outcome), \(pre.reduced.m)×\(pre.reduced.n) for \(lp.m)×\(lp.n)")
            tally.failed += 1
            return
        }
        for i in 0..<lp.m {
            if lp.rl[i] > -.infinity && pre.reduced.rl[i] == -.infinity { tally.rowsFreed += 1 }
            if lp.ru[i] < .infinity && pre.reduced.ru[i] == .infinity { tally.rowsFreed += 1 }
        }
        for j in 0..<lp.n where lp.xl[j] < lp.xu[j] && pre.reduced.xl[j] == pre.reduced.xu[j] { tally.columnsFixed += 1 }
        let before = IntegerEnumeration.optimum(of: lp)
        let after = IntegerEnumeration.optimum(of: pre.reduced)
        switch (before, after) {
        case let (b?, a?):
            if abs(a.objective - b.objective) > 1e-9 {
                Issue.record("\(family) seed \(seed): optimum \(b.objective) before, \(a.objective) after")
                tally.differ.append("\(family) seed \(seed): \(b.objective) before, \(a.objective) after")
                tally.failed += 1
            } else if !points.contains(a.point) {
                Issue.record("\(family) seed \(seed): the optimal point \(a.point) of the presolved problem is not feasible for the model as given")
                tally.failed += 1
            }
        case (nil, nil):
            Issue.record("\(family) seed \(seed): no optimum on either side (\(points.count) points, x = 0 should be one)")
            tally.failed += 1
        default:
            Issue.record("\(family) seed \(seed): an optimum on one side only (before \(before != nil), after \(after != nil))")
            tally.failed += 1
        }
    }

    /// The row of the specification, P2 + P3 + P4 + M1 in mode `.boundsOnly`: the optimum by
    /// enumeration is the same, to 1e-9, before and after.
    @Test func boundRulesKeepTheOptimum() {
        var tally = BoundRuleTally()
        for seed in 0..<UInt64(Self.tighteningCount) {
            Self.compareBoundRules(Self.tighteningInstance(seed), seed: seed, family: "family 1", into: &tally)
        }
        print("PRE-22.4 boundRulesKeepTheOptimum: \(tally.summary)")
        #expect(tally.failed == 0)
    }

    /// The instances of `tighteningInstance` give the rules little to do (every cost pushes
    /// its column against its rows, and no row is forcing), so a second family: the same
    /// models with the cost of about half the columns turned negative (those are dominated at
    /// their lower bound: no row keeps them from falling) and the upper side of one row set
    /// to 0 (a forcing row: nonnegative entries, lower bounds 0).
    static func firingInstance(_ seed: UInt64) -> CompiledLP {
        let lp = tighteningInstance(seed)
        var rng = SeededGenerator(seed: seed &+ 0x5EED_0022)
        // `lp.c` is the stored (minimisation) cost, the negative of the model's profit; the
        // model's own coefficient of a column that is not flipped is `-c`, that of a flipped
        // one is `c`.
        let own = (0..<lp.n).map { j in rng.chance(0.5) ? lp.c[j] : -lp.c[j] }
        var ru = lp.ru
        ru[rng.integer(in: 0...(lp.m - 1))] = 0
        return lp.withObjective(own).withRowBounds(rl: lp.rl, ru: ru)
    }

    /// The same comparison on the second family, built so that each of the three rules fires
    /// on a good part of the instances. Without M1: with it, M1 meets the forcing row first
    /// in every pass (`x ≤ (0 − 0)/a` fixes its columns at their lower bound) and P3 never
    /// has a row left to force; the three rules of this step then stand alone.
    @Test func boundRulesKeepTheOptimumWhereTheyFire() {
        var tally = BoundRuleTally()
        for seed in 0..<UInt64(Self.tighteningCount) {
            Self.compareBoundRules(Self.firingInstance(seed), seed: seed, family: "family 2", rules: Self.withoutM1, into: &tally)
        }
        print("PRE-22.4 boundRulesKeepTheOptimumWhereTheyFire: \(tally.summary)")
        #expect(tally.failed == 0)
        let quarter = (Self.tighteningCount + 3) / 4
        #expect(tally.redundantOn >= quarter, "P2 fired on \(tally.redundantOn) of \(tally.instances)")
        #expect(tally.forcingOn >= quarter, "P3 fired on \(tally.forcingOn) of \(tally.instances)")
        #expect(tally.dominatedOn >= quarter, "P4 fired on \(tally.dominatedOn) of \(tally.instances)")
    }

    // MARK: - PRE-22.5: the three rules in the `.boundsOnly` pass

    /// `−3 ≤ x + y ≤ 5` and `x − y = 0` with x, y in [0, 1]. The first row cannot bind. The
    /// equation locks both columns both ways and implies no tighter bound: P4 and M1 have
    /// nothing to do, and the run shows P2 alone.
    static let runRedundantModel = denseLP(
        rows: [[1, 1], [1, -1]], rl: [-3, 0], ru: [5, 0], c: [1, 2], xl: [0, 0], xu: [1, 1])

    /// `max x + y` s.t. `x + y ≤ 3` with x in [1, 1 + 2⁻¹¹] and y in [2, 2 + 2⁻¹¹]: forcing at
    /// upper. The ranges are below M1's improvement threshold (1e-3·max(1, range)), so M1
    /// leaves the columns, and the row keeps them from rising, so P4 does: the fixing is P3's.
    static let narrowForcingModel = denseLP(
        rows: [[1, 1]], rl: [-inf], ru: [3], c: [-1, -1], xl: [1, 2], xu: [1 + 1.0 / 2048, 2 + 1.0 / 2048])

    /// `min x − y − z + 2.5` s.t. `x + y + z ≤ 8`, x in [3, 7], y, z in [0, 3]. x is dominated
    /// at 3; with x there the row still reaches 9, so it stays, and it keeps y and z.
    static let runDominatedModel = denseLP(
        rows: [[1, 1, 1]], rl: [-inf], ru: [8], c: [1, -1, -1], xl: [3, 0, 0], xu: [7, 3, 3], c0: 2.5)

    /// A default run of mode `.boundsOnly` frees a redundant row: every row and column
    /// stays, the mapping is the identity, nothing is removed.
    @Test func aDefaultRunFreesARedundantRow() {
        let lp = Self.runRedundantModel
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.m == 2 && pre.reduced.n == 2)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.rl == [-inf, 0] && pre.reduced.ru == [inf, 0])
        #expect(pre.reduced.xl == lp.xl && pre.reduced.xu == lp.xu && pre.reduced.a == lp.a && pre.reduced.c == lp.c)
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.rowsRemoved == 0)
        #expect(pre.statistics.columnsRemoved == 0 && pre.statistics.boundsTightened == 0)
        #expect(pre.statistics.fired(.forcingRows) == 0 && pre.statistics.fired(.dominatedColumns) == 0)
        #expect(pre.usedRulesBeyondV01 && pre.expandPrimal([0.5, 0.5]) == [0.5, 0.5])
        // Without the member the rule is not applied.
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.redundantRows)))
        #expect(without.reduced.rl == lp.rl && without.reduced.ru == lp.ru)
        #expect(without.statistics.fired(.redundantRows) == 0 && without.statistics.boundsTightened == 0)
        // Mode `.full` does what it did: the row is removed.
        let full = Presolve.run(lp, mode: .full, options: .init(rules: [.redundantRows]))
        #expect(full.rowOrigin == [1] && full.columnOrigin == [0, 1] && !full.isIdentityMapping)
        #expect(full.statistics.fired(.redundantRows) == 1 && full.statistics.rowsRemoved == 1)
    }

    /// A default run of mode `.boundsOnly` fixes the columns of a forcing row through their
    /// bounds; in the next pass the row is redundant and P2 frees it.
    @Test func aDefaultRunFixesTheColumnsOfAForcingRow() {
        let lp = Self.narrowForcingModel
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 2)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.xl == [1, 2] && pre.reduced.xu == [1, 2])
        #expect(pre.reduced.rl == [-inf] && pre.reduced.ru == [inf])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.boundsTightened == 2)
        #expect(pre.statistics.rowsRemoved == 0 && pre.statistics.columnsRemoved == 0)
        #expect(pre.statistics.fired(.redundantRows) == 1 && pre.statistics.fired(.dominatedColumns) == 0)
        #expect(pre.statistics.fired(.boundTightening) == 0)
        // Without the member the rule is not applied, and nothing else takes its place.
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.forcingRows)))
        #expect(without.reduced.xl == lp.xl && without.reduced.xu == lp.xu && without.reduced.ru == [3])
        #expect(without.statistics.fired(.forcingRows) == 0 && without.statistics.boundsTightened == 0)
        // Mode `.full` does what it did: the row and its columns are removed.
        let full = Presolve.run(lp, mode: .full, options: .init(rules: [.forcingRows]))
        #expect(full.outcome == .solved && full.expandPrimal([]) == [1, 2])
        #expect(full.statistics.fired(.forcingRows) == 1 && full.statistics.rowsRemoved == 1)
        #expect(full.statistics.columnsRemoved == 2)
    }

    /// Where M1 can tighten, it meets a forcing row first: on `forcingModel` (x in [1, 4],
    /// y in [2, 5] under `x + y ≤ 3`) M1 takes x ≤ 3 − 2 and y ≤ 3 − 1, P2 frees both rows in
    /// the same pass, and P3 finds no row left to force. Without M1 the fixing is P3's.
    @Test func inADefaultRunM1MeetsAForcingRowFirst() {
        let lp = Self.forcingModel
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.xl == [1, 2] && pre.reduced.xu == [1, 2])
        #expect(pre.statistics.fired(.boundTightening) == 2 && pre.statistics.fired(.forcingRows) == 0)
        #expect(pre.statistics.fired(.redundantRows) == 2 && pre.reduced.ru == [inf, inf])
        let withoutM1 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Self.withoutM1))
        #expect(withoutM1.reduced.xl == [1, 2] && withoutM1.reduced.xu == [1, 2])
        #expect(withoutM1.statistics.fired(.forcingRows) == 1 && withoutM1.statistics.fired(.redundantRows) == 2)
        #expect(withoutM1.reduced.ru == [inf, inf] && withoutM1.isIdentityMapping)
    }

    /// A default run of mode `.boundsOnly` fixes a dominated column through its bounds, and
    /// hands on the record of a column that improves forever.
    @Test func aDefaultRunFixesADominatedColumn() {
        let lp = Self.runDominatedModel
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1 && pre.reduced.n == 3)
        #expect(pre.isIdentityMapping && pre.removedRows == 0 && pre.removedColumns == 0)
        #expect(pre.reduced.xl == [3, 0, 0] && pre.reduced.xu == [3, 3, 3])
        #expect(pre.reduced.rl == lp.rl && pre.reduced.ru == lp.ru && pre.reduced.c0 == 2.5 && pre.reduced.c == lp.c)
        #expect(pre.statistics.fired(.dominatedColumns) == 1 && pre.statistics.boundsTightened == 1)
        #expect(pre.statistics.rowsRemoved == 0 && pre.statistics.columnsRemoved == 0)
        #expect(pre.statistics.fired(.redundantRows) == 0 && pre.statistics.fired(.forcingRows) == 0)
        #expect(pre.statistics.fired(.boundTightening) == 0 && pre.unboundedColumn == nil)
        // Without the member the rule is not applied.
        let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.dominatedColumns)))
        #expect(without.reduced.xl == lp.xl && without.reduced.xu == lp.xu)
        #expect(without.statistics.fired(.dominatedColumns) == 0 && without.statistics.boundsTightened == 0)
        // Mode `.full` does what it did: the column is removed, its value in the row and in c0.
        let full = Presolve.run(lp, mode: .full, options: .init(rules: [.dominatedColumns]))
        #expect(full.columnOrigin == [1, 2] && full.rowOrigin == [0] && full.reduced.ru == [5] && full.reduced.c0 == 5.5)
        #expect(full.statistics.fired(.dominatedColumns) == 1 && full.statistics.columnsRemoved == 1)
        // A column that improves forever (`fallingModel`: the row reaches 8 at most and is
        // freed, y is then fixed at 3, x has no lower bound): recorded, and the run goes on.
        let falling = Presolve.run(Self.fallingModel, mode: .boundsOnly)
        #expect(falling.outcome == .reduced && falling.unboundedColumn == 0 && falling.unboundedDirection == -1)
        #expect(falling.reduced.xl == [-inf, 3] && falling.reduced.xu == [5, 3] && falling.isIdentityMapping)
        let unrecorded = Presolve.run(
            Self.fallingModel, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.dominatedColumns)))
        #expect(unrecorded.unboundedColumn == nil)
    }

    /// The passes end where the rules feed one another. `max x + y + z` s.t. `x + y ≤ 3`,
    /// `x + z ≤ 4`, x in [1, 1 + 2⁻¹¹], y in [2, 2 + 2⁻¹¹], z in [0, 3]. Pass 1: the first row
    /// is forcing and P3 fixes x = 1, y = 2. Pass 2: both rows are redundant over the fixed
    /// box (3 ≤ 3, 1 + 3 ≤ 4) and P2 frees them; z, which the second row held, is then
    /// dominated and P4 fixes it at 3. Pass 3 changes nothing. So two passes do all of it,
    /// and the result is the same under every limit from 2 on.
    @Test func thePassesEndWhereTheRulesFeedOneAnother() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [-inf, -inf], ru: [3, 4], c: [-1, -1, -1], xl: [1, 2, 0],
            xu: [1 + 1.0 / 2048, 2 + 1.0 / 2048, 3])
        let pre = Self.run(lp, rules: .all)
        #expect(pre.outcome == .reduced && pre.isIdentityMapping)
        #expect(pre.reduced.xl == [1, 2, 3] && pre.reduced.xu == [1, 2, 3])
        #expect(pre.reduced.rl == [-inf, -inf] && pre.reduced.ru == [inf, inf])
        #expect(pre.statistics.fired(.forcingRows) == 1 && pre.statistics.fired(.redundantRows) == 2)
        #expect(pre.statistics.fired(.dominatedColumns) == 1 && pre.statistics.boundsTightened == 3)
        #expect(pre.statistics.fired(.boundTightening) == 0)
        for limit in [2, 3, 100] {
            let other = Self.run(lp, rules: .all, maxPasses: limit)
            #expect(other.reduced == pre.reduced && other.statistics == pre.statistics, "limit \(limit)")
        }
        // One pass: P3 alone has fired.
        let cut = Self.run(lp, rules: .all, maxPasses: 1)
        #expect(cut.reduced.xl == [1, 2, 0] && cut.reduced.xu == [1, 2, 3] && cut.reduced.ru == [3, 4])
        #expect(cut.statistics.fired(.forcingRows) == 1 && cut.statistics.fired(.redundantRows) == 0)
        #expect(cut.statistics.fired(.dominatedColumns) == 0)
    }

    /// The comparison of PRE-22.4 through `Presolve.run` in mode `.boundsOnly`: the optimum
    /// by enumeration is the same, to 1e-9, before and after. The first family with the
    /// default rules; the second with the default rules and with M1 taken out (with M1 in the
    /// pass it meets the forcing rows first). The line printed says on how many instances
    /// each rule fired. Without M1 each of the three rules fires on a quarter of the second
    /// family at least, as by hand in PRE-22.4.
    @Test(arguments: ["family 1, default rules", "family 2, default rules", "family 2, without M1"])
    func boundRulesKeepTheOptimumInARun(_ which: String) {
        var tally = BoundRuleTally()
        let second = which.hasPrefix("family 2")
        let rules = which.hasSuffix("without M1") ? Self.withoutM1 : Rules.all
        for seed in 0..<UInt64(Self.tighteningCount) {
            let lp = second ? Self.firingInstance(seed) : Self.tighteningInstance(seed)
            Self.compareBoundRulesInARun(lp, seed: seed, family: which, rules: rules, into: &tally)
        }
        print("PRE-22.5 boundRulesKeepTheOptimumInARun, \(which): \(tally.summary); M1 fired on \(tally.tighteningOn) instances")
        #expect(tally.failed == 0)
        if which == "family 2, without M1" {
            let quarter = (Self.tighteningCount + 3) / 4
            #expect(tally.redundantOn >= quarter, "P2 fired on \(tally.redundantOn) of \(tally.instances)")
            #expect(tally.forcingOn >= quarter, "P3 fired on \(tally.forcingOn) of \(tally.instances)")
            #expect(tally.dominatedOn >= quarter, "P4 fired on \(tally.dominatedOn) of \(tally.instances)")
        }
    }
}

// MARK: - MPR-01.1: mode `.reduceMILP` (specification v0.2 §7.7)

extension PresolveMILPTests {
    /// The planted linear programs of the tests of mode `.full` (`PresolveTests`, PRE-17.3:
    /// its `plantingBase` and `everyPlantInstance`, which are private there), by the same
    /// calls: a constructed base, six planted rows of every kind, then fourteen planted
    /// columns of every kind. No integer column.
    static func plantedLP(_ seed: UInt64) -> CompiledLP { plantedInstance(seed).lp }

    /// The planted linear program `seed` with what the generator knows of it: an optimal
    /// point, its objective and the plants (step MPR-01.3 reads them).
    static func plantedInstance(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: seed &+ 500, kinds: PlantedColumnKind.everyKind)
    }

    /// How many planted linear programs the tests of this step read: the 50 of PRE-17.3.
    static let plantedLPCount: UInt64 = 50

    /// The default rules without M1. M1 does nothing in mode `.full` and joins the pass of
    /// mode `.reduceMILP` in step MPR-01.3, so the two modes are compared bit for bit under
    /// this set: with it they stay the same run on a linear program. Since PRE-23.5 M3
    /// (integer rows) is a default rule of the same kind (nothing in mode `.full`, a rule of
    /// the pass of mode `.reduceMILP`) and is taken out with M1: the set is the one these
    /// tests were written for.
    static let sharedByBothRemovingModes = Rules.all.subtracting([.boundTightening, .integerRows])

    /// The row of the specification: on a planted linear program without integer columns
    /// `.reduceMILP` and `.full` give the same reduced dimensions, and something was removed.
    /// Under the rules the two modes share, `.all` less `.boundTightening`: since step
    /// MPR-01.3 M1 is in the pass of `.reduceMILP` and not in that of `.full`, and under the
    /// default rules the two are no longer the same run (until that step this test ran both
    /// with the default rules; `theDefaultsOfTheTwoRemovingModesOnALinearProgram` has the
    /// measurement).
    @Test func reduceMILPIsAMode() {
        var removed = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            #expect(!lp.hasIntegerColumns, "seed \(seed)")
            let options = Presolve.Options(rules: Self.sharedByBothRemovingModes)
            let full = Presolve.run(lp, mode: .full, options: options)
            let milp = Presolve.run(lp, mode: .reduceMILP, options: options)
            #expect(milp.outcome == full.outcome, "seed \(seed)")
            #expect(milp.reduced.m == full.reduced.m, "seed \(seed): \(milp.reduced.m) rows, mode .full \(full.reduced.m)")
            #expect(milp.reduced.n == full.reduced.n, "seed \(seed): \(milp.reduced.n) columns, mode .full \(full.reduced.n)")
            removed += milp.removedRows + milp.removedColumns
        }
        print("MPR-01.1 reduceMILPIsAMode: \(Self.plantedLPCount) planted LPs, \(removed) rows and columns removed in all in mode .reduceMILP")
        #expect(removed > 0)
    }

    /// The bits of a list of doubles, so that −0.0 and 0.0, and two NaNs, compare as bits.
    static func bits(_ values: [Double]) -> [UInt64] { values.map(\.bitPattern) }

    /// Whether two presolves of one problem are the same, bit for bit: outcome, the rows and
    /// columns kept, the reduced problem (bounds, row bounds, costs, constant, matrix),
    /// the statistics and the record of a column that improves forever.
    static func sameBits(_ a: Presolve, _ b: Presolve) -> Bool {
        a.outcome == b.outcome && a.columnOrigin == b.columnOrigin && a.rowOrigin == b.rowOrigin
            && bits(a.reduced.xl) == bits(b.reduced.xl) && bits(a.reduced.xu) == bits(b.reduced.xu)
            && bits(a.reduced.rl) == bits(b.reduced.rl) && bits(a.reduced.ru) == bits(b.reduced.ru)
            && bits(a.reduced.c) == bits(b.reduced.c) && a.reduced.c0.bitPattern == b.reduced.c0.bitPattern
            && a.reduced.a.colStart == b.reduced.a.colStart && a.reduced.a.rowIndex == b.reduced.a.rowIndex
            && bits(a.reduced.a.values) == bits(b.reduced.a.values)
            && a.reduced.integerColumns == b.reduced.integerColumns
            && a.statistics == b.statistics && a.unboundedColumn == b.unboundedColumn
            && a.unboundedDirection == b.unboundedDirection && a.usedRulesBeyondV01 == b.usedRulesBeyondV01
            && a.isIdentityMapping == b.isIdentityMapping
    }

    /// The steps and the removed values a workspace ends its passes with, as text: a step
    /// prints every number it carries, a double in the shortest form that reads back as the
    /// same double.
    /// `near`: the reading of rule P8 for a near multiple; `nil` is the default's.
    static func stepsAfterThePasses(
        _ lp: CompiledLP, mode: Presolve.Mode, rules: Rules, near: Presolve.Options.NearDuplicateColumns? = nil
    ) -> String {
        var options = Presolve.Options(rules: rules)
        if let near { options.nearDuplicateColumns = near }
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: options)
        let halt = ws.runPasses(stop: { false })
        return "\(String(describing: halt)) \(ws.steps) \(ws.removedValue)"
    }

    /// Reading 1 of the step: on a linear program `.reduceMILP` is the run of mode `.full`,
    /// bit for bit: the reduced problem (bounds, matrix), the mapping, the statistics, and
    /// the steps the passes record. On the 50 planted linear programs.
    @Test func reduceMILPOnALinearProgramIsTheRunOfModeFull() {
        var steps = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            let options = Presolve.Options(rules: Self.sharedByBothRemovingModes)
            let full = Presolve.run(lp, mode: .full, options: options)
            let milp = Presolve.run(lp, mode: .reduceMILP, options: options)
            #expect(Self.sameBits(milp, full), "seed \(seed)")
            #expect(!milp.isIdentityMapping, "seed \(seed): nothing recorded")
            let fullSteps = Self.stepsAfterThePasses(lp, mode: .full, rules: Self.sharedByBothRemovingModes)
            let milpSteps = Self.stepsAfterThePasses(lp, mode: .reduceMILP, rules: Self.sharedByBothRemovingModes)
            #expect(milpSteps == fullSteps, "seed \(seed): the steps differ")
            steps += milpSteps.count
        }
        print("MPR-01.1 reduceMILPOnALinearProgramIsTheRunOfModeFull: \(Self.plantedLPCount) planted LPs, \(steps) characters of steps compared")
    }

    /// `.reduceMILP` removes rows and columns of a problem with integer columns as `.full`
    /// does: on the instances of `firingInstance` (pure integer, with dominated columns and
    /// a forcing row) the two modes give the same presolve, bit for bit, and remove something.
    @Test func reduceMILPRemovesRowsAndColumnsOfAMILP() {
        var removed = 0
        for seed in 0..<UInt64(Self.tighteningCount) {
            let lp = Self.firingInstance(seed)
            let options = Presolve.Options(rules: Self.sharedByBothRemovingModes)
            let full = Presolve.run(lp, mode: .full, options: options)
            let milp = Presolve.run(lp, mode: .reduceMILP, options: options)
            #expect(Self.sameBits(milp, full), "seed \(seed)")
            removed += milp.removedRows + milp.removedColumns
        }
        print("MPR-01.1 reduceMILPRemovesRowsAndColumnsOfAMILP: \(Self.tighteningCount) instances, \(removed) rows and columns removed in all")
        #expect(removed > 0)
    }

    /// `Rules.milp` is `.all` plus doubleton equations.
    @Test func theRulesOfReduceMILP() {
        #expect(Rules.milp == Rules.all.union(.doubletonEquations))
        #expect(Rules.milp.contains(.doubletonEquations))
        #expect(Rules.milp.isSuperset(of: .all))
        #expect(!Rules.all.contains(.doubletonEquations))
    }

    /// Modes `.full` and `.boundsOnly` are what they were: `.boundsOnly` keeps every row and
    /// column of a planted linear program, `.off` is the identity.
    @Test func theOtherModesAreUnchangedByTheNewCase() {
        let lp = Self.plantedLP(3)
        let bounds = Presolve.run(lp, mode: .boundsOnly)
        #expect(bounds.reduced.m == lp.m && bounds.reduced.n == lp.n)
        #expect(bounds.isIdentityMapping)
        #expect(Presolve.run(lp, mode: .off).reduced == lp)
        #expect(Presolve.run(lp, mode: .full).removedRows + Presolve.run(lp, mode: .full).removedColumns > 0)
    }
}

// MARK: - MPR-01.2: the rule table of §7.7, `allows(_:column:)`

extension PresolveMILPTests {
    /// The table of §7.7 as the workspace says it: every member of `Options.Rules` may take a
    /// continuous column; an integer column is refused by P5, P6 and P8 and by no other
    /// member. The same in every mode.
    @Test func theRuleTableOfReduceMILP() {
        // Column 0 is an integer column, column 1 a continuous one.
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [1, 1], xl: [0, 0], xu: [3, 3], integer: [0])
        let continuousOnly: Rules = [.slackColumns, .freeColumnSingletons, .duplicateColumns]
        for mode in [Presolve.Mode.boundsOnly, .full, .reduceMILP] {
            let ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: .milp))
            for bit in 0..<16 {
                let rule = Rules(rawValue: 1 << UInt32(bit))
                #expect(ws.allows(rule, column: 1), "mode \(mode), bit \(bit): a continuous column")
                #expect(
                    ws.allows(rule, column: 0) == !continuousOnly.contains(rule),
                    "mode \(mode), bit \(bit): an integer column")
            }
        }
        // By name: the members the table lists.
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        let always: [Rules] = [
            .fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding, .redundantRows,
            .forcingRows, .dominatedColumns, .duplicateRows, .boundTightening, .integerRows,
            .coefficientTightening, .doubletonEquations,
        ]
        for rule in always { #expect(ws.allows(rule, column: 0), "member \(rule.rawValue)") }
        for rule in [Rules.slackColumns, .freeColumnSingletons, .duplicateColumns] {
            #expect(!ws.allows(rule, column: 0), "member \(rule.rawValue)")
        }
    }

    /// A model with one plant for each of P5, P6 and P8, the planted columns integer or
    /// continuous as `integer` says (columns 0 and 1 are integer columns in every variant):
    ///
    ///     min x0 + x1 + f + d1 + 2·d2
    ///     R0:  x0 + x1 + s        = 5      s in [0, 3], no cost: a slack (P5)
    ///     R1:  x0 − x1 + f        = 1      f without bounds, in this row alone (P6)
    ///     R2:  x0 + d1 + 2·d2     ≤ 6      d2 = 2·d1 in both rows, at twice the cost (P8)
    ///     R3:  x1 + d1 + 2·d2     ≥ 2
    ///
    /// x0, x1 in [0, 4], d1 in [0, 3], d2 in [0, 2]. Columns: x0, x1, s, f, d1, d2. No other
    /// rule takes a planted column: every one has a row that keeps it from falling (P4), no
    /// row is redundant, forcing, a singleton or a multiple of another, and no bound that
    /// the rows imply fixes a column.
    static func substitutionPlants(integer: [Int32]) -> CompiledLP {
        denseLP(
            rows: [[1, 1, 1, 0, 0, 0], [1, -1, 0, 1, 0, 0], [1, 0, 0, 0, 1, 2], [0, 1, 0, 0, 1, 2]],
            rl: [5, 1, -inf, 2], ru: [5, 1, 6, inf], c: [1, 1, 0, 1, 1, 2],
            xl: [0, 0, 0, -inf, 0, 0], xu: [4, 4, 3, inf, 3, 2], integer: integer)
    }

    /// The row of the specification: a pure-integer model with a planted slack, a planted
    /// free singleton and planted duplicate columns keeps them; the same plants on
    /// continuous columns are removed. In both modes that remove. And of a duplicate pair
    /// with one integer column neither is taken.
    @Test func integerColumnsAreNotSubstituted() {
        for mode in [Presolve.Mode.full, .reduceMILP] {
            // Every column an integer column: the plants stay.
            let integer = Presolve.run(
                Self.substitutionPlants(integer: [0, 1, 2, 3, 4, 5]), mode: mode, options: .init(rules: .milp))
            #expect(integer.outcome == .reduced, "mode \(mode)")
            for plant in [2, 3, 4, 5] {
                #expect(integer.columnOrigin.contains(Int32(plant)), "mode \(mode): integer column \(plant) left")
            }
            #expect(integer.statistics.fired(.slackColumns) == 0, "mode \(mode)")
            #expect(integer.statistics.fired(.freeColumnSingletons) == 0, "mode \(mode)")
            #expect(integer.statistics.fired(.duplicateColumns) == 0, "mode \(mode)")

            // The planted columns continuous: the slack, the free singleton and the multiple leave.
            let continuous = Presolve.run(
                Self.substitutionPlants(integer: [0, 1]), mode: mode, options: .init(rules: .milp))
            #expect(continuous.outcome == .reduced, "mode \(mode)")
            for plant in [2, 3, 5] {
                #expect(!continuous.columnOrigin.contains(Int32(plant)), "mode \(mode): continuous column \(plant) stayed")
            }
            #expect(continuous.statistics.fired(.slackColumns) == 1, "mode \(mode)")
            #expect(continuous.statistics.fired(.freeColumnSingletons) == 1, "mode \(mode)")
            #expect(continuous.statistics.fired(.duplicateColumns) == 1, "mode \(mode)")

            // A duplicate pair of which one column is an integer column: both stay.
            for mixed in [[0, 1, 4], [0, 1, 5]] as [[Int32]] {
                let pre = Presolve.run(Self.substitutionPlants(integer: mixed), mode: mode, options: .init(rules: .milp))
                #expect(pre.columnOrigin.contains(4) && pre.columnOrigin.contains(5), "mode \(mode), integer \(mixed)")
                #expect(pre.statistics.fired(.duplicateColumns) == 0, "mode \(mode), integer \(mixed)")
            }
        }
    }
}

// MARK: - MPR-01.3: the pass of mode `.reduceMILP` (M1 after P1)

extension PresolveMILPTests {
    /// `min −x − y`, R0: `2x + 3y ≤ 12.5`, R1: `x − y ≥ −2.5`, x and y in [0, 10]; x is an
    /// integer column when `integer`. Only M1 has something to do: R0 gives x ≤ 6.25 (6 for
    /// an integer column) and y ≤ 12.5/3; no row is redundant or forcing, no column is
    /// dominated, a singleton or a multiple of another.
    static func tightenedOnly(integer: Bool) -> CompiledLP {
        denseLP(
            rows: [[2, 3], [1, -1]], rl: [-inf, -2.5], ru: [12.5, inf], c: [-1, -1], xl: [0, 0], xu: [10, 10],
            integer: integer ? [0] : [])
    }

    /// Decision 2 of the step: M1 is in the pass of mode `.reduceMILP` on every problem, a
    /// linear program too, and stays out of mode `.full`.
    @Test func m1RunsInThePassOfReduceMILPAndStaysOutOfModeFull() {
        for integer in [true, false] {
            let lp = Self.tightenedOnly(integer: integer)
            let milp = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            #expect(milp.outcome == .reduced, "integer \(integer): \(milp.outcome)")
            #expect(milp.reduced.m == 2 && milp.reduced.n == 2, "integer \(integer)")
            #expect(milp.reduced.xl == [0, 0], "integer \(integer): \(milp.reduced.xl)")
            #expect(milp.reduced.xu == [integer ? 6 : 6.25, 12.5 / 3], "integer \(integer): \(milp.reduced.xu)")
            #expect(milp.statistics.fired(.boundTightening) > 0, "integer \(integer)")
            #expect(milp.statistics.boundsTightened == 2, "integer \(integer): \(milp.statistics.boundsTightened)")
            // Without the member: nothing is tightened.
            let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Self.sharedByBothRemovingModes))
            #expect(without.reduced.xu == [10, 10] && without.statistics.fired(.boundTightening) == 0, "integer \(integer)")
            // Mode `.full` with the member named: nothing, as before the step.
            let full = Presolve.run(lp, mode: .full, options: .init(rules: .milp))
            #expect(full.reduced.xu == [10, 10] && full.statistics.fired(.boundTightening) == 0, "integer \(integer)")
        }
    }

    /// `min xj + xk + y`, R0: `y − xj − xk ≥ −1.5`, R1: `xj + xk + 2y ≥ 1.5`, xj in [0, 10],
    /// xk in [1, 2], y an integer in [0, 5]. xj and xk are the same column at the same cost:
    /// P8 merges them into z = xj + xk in [1, 12]. The optimum is 1.5, at (0.5, 1, 0): with
    /// y = 0 the rows leave z = 1.5, and y ≥ 1 costs 2 or more.
    static func mergedBesideAnIntegerColumn() -> CompiledLP {
        denseLP(
            rows: [[-1, -1, 1], [1, 1, 2]], rl: [-1.5, 1.5], ru: [inf, inf], c: [1, 1, 1], xl: [0, 1, 0],
            xu: [10, 2, 5], integer: [2])
    }

    /// The optimum of a small problem with at most one continuous column and bounded integer
    /// columns, by enumeration of the integer columns; the continuous column takes the end
    /// of what its bounds and the rows leave it that its cost prefers. `nil` when no point
    /// is found, and with an issue when the problem has two continuous columns or more. For the reduced problems of the hand models of this step.
    static func smallOptimum(_ lp: CompiledLP) -> (x: [Double], objective: Double)? {
        let mask = lp.integerMask()
        let integers = (0..<lp.n).filter { mask[$0] }
        let continuous = (0..<lp.n).filter { !mask[$0] }
        guard continuous.count <= 1 else {
            Issue.record("smallOptimum: \(continuous.count) continuous columns, at most one is enumerated")
            return nil
        }
        var dense = [[Double]](repeating: [Double](repeating: 0, count: lp.n), count: lp.m)
        for j in 0..<lp.n {
            for p in lp.a.range(ofColumn: j) { dense[Int(lp.a.rowIndex[p])][j] = lp.a.values[p] }
        }
        var best: (x: [Double], objective: Double)? = nil
        var x = [Double](repeating: 0, count: lp.n)
        func leaf() {
            if let k = continuous.first {
                var lower = lp.xl[k]
                var upper = lp.xu[k]
                for i in 0..<lp.m {
                    var rest = 0.0
                    for j in 0..<lp.n where j != k { rest += dense[i][j] * x[j] }
                    let a = dense[i][k]
                    if a == 0 {
                        if rest < lp.rl[i] - 1e-9 || rest > lp.ru[i] + 1e-9 { return }
                        continue
                    }
                    let p = (lp.rl[i] - rest) / a
                    let q = (lp.ru[i] - rest) / a
                    lower = Swift.max(lower, Swift.min(p, q))
                    upper = Swift.min(upper, Swift.max(p, q))
                }
                guard lower <= upper + 1e-9 else { return }
                x[k] = lp.c[k] >= 0 ? lower : upper
                guard x[k].isFinite else { return }
            } else if lp.maxViolation(at: x).rows > 1e-9 {
                return
            }
            let value = lp.internalObjective(at: x)
            if best == nil || value < best!.objective { best = (x, value) }
        }
        func visit(_ depth: Int) {
            guard depth < integers.count else {
                leaf()
                return
            }
            let j = integers[depth]
            var v = lp.xl[j].rounded(.up)
            while v <= lp.xu[j] {
                x[j] = v
                visit(depth + 1)
                v += 1
            }
        }
        visit(0)
        return best
    }

    /// The optimum of what `pre` leaves of `lp` (`smallOptimum`), expanded: a point of `lp`
    /// to 1e-9 with the objective `objective`, the optimum of `lp`.
    static func expectTheReducedOptimumExpands(_ pre: Presolve, of lp: CompiledLP, objective: Double, _ what: String) {
        if case .infeasible(let reason) = pre.outcome {
            Issue.record("\(what): declared infeasible: \(reason)")
            return
        }
        guard let best = smallOptimum(pre.reduced) else {
            Issue.record("\(what): the reduced problem has no point")
            return
        }
        let x = pre.expandPrimal(best.x)
        let violation = lp.maxViolation(at: x)
        #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(what): the expanded optimum \(x): \(violation)")
        let value = lp.internalObjective(at: x)
        #expect(abs(value - objective) <= 1e-9, "\(what): the expanded optimum \(x) has the objective \(value), the optimum is \(objective)")
    }

    /// Decision 1 of the step: in a mode that removes, M1 takes the reading `.column`
    /// whatever `Options.boundTighteningTolerance` says; in mode `.boundsOnly` the option
    /// reads as it did. The reading `.row` feeds a propagator over the problem as given,
    /// which is wrong once P8 has merged two columns: on `mergedBesideAnIntegerColumn` it
    /// reads the merged column's bounds [1, 12] as xj's and adds xk's own [1, 2], finds
    /// xj + xk ≥ 2 and with R0 y ≥ 1, which cuts off the optimum (0.5, 1, 0).
    @Test func inARemovingModeM1TakesTheColumnReading() {
        let lp = Self.tightenedOnly(integer: true)
        let column = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp, boundTighteningTolerance: .column))
        let row = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp, boundTighteningTolerance: .row))
        #expect(Self.sameBits(row, column))
        #expect(row.reduced.xu == [6, 12.5 / 3], "\(row.reduced.xu)")
        // Mode `.boundsOnly`: the reading `.row` leaves a continuous column its bounds.
        let boundsRow = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .milp, boundTighteningTolerance: .row))
        let boundsColumn = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .milp, boundTighteningTolerance: .column))
        #expect(boundsRow.reduced.xu == [6, 10], "\(boundsRow.reduced.xu)")
        #expect(boundsColumn.reduced.xu == [6, 12.5 / 3], "\(boundsColumn.reduced.xu)")

        let merged = Self.mergedBesideAnIntegerColumn()
        let pre = Presolve.run(merged, mode: .reduceMILP, options: .init(rules: .milp, boundTighteningTolerance: .row))
        #expect(pre.statistics.fired(.duplicateColumns) == 1, "P8 fired \(pre.statistics.fired(.duplicateColumns))")
        let kept = pre.reducePrimal([0.5, 1, 0])
        let inReduced = pre.reduced.maxViolation(at: kept)
        #expect(
            inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9,
            "(0.5, 1, 0) is cut off: \(inReduced), bounds \(pre.reduced.xl) to \(pre.reduced.xu)")
        Self.expectTheReducedOptimumExpands(pre, of: merged, objective: 1.5, "the merged model, reading .row")
    }

    /// The columns P6 took, in the order of the steps.
    static func freeSingletons(_ steps: [Presolve.Step]) -> [Int] {
        steps.compactMap { step in
            guard case .freeColumnSingleton(let column, _, _, _, _) = step else { return nil }
            return column
        }
    }

    /// The model of `PresolveTests.withdrawnAndFeasible(eps:)` (PRE-12.3; private there), by
    /// its numbers: P6 takes x0 as implied free in the first pass, the row `x1 + x2 ≥ 6 + eps`
    /// with x2 = 5 then moves x1 to 1 + eps, outside what P6 read, and the promise of x0
    /// does not hold.
    static func withdrawnAndFeasible(eps: Double) -> CompiledLP {
        let r = 1e6
        return denseLP(
            rows: [[1, r, 0, 1], [0, 1, 1, 0], [0, 0, 1, 0]], rl: [r + 1, 6 + eps, 5], ru: [r + 1, inf, 5],
            c: [1, 2 * r, 0, 0.5], xl: [0, 0, 0, 0], xu: [r + 1, 1, 10, 1])
    }

    /// Decision 3 (a): the check of the implied free promises at the end of a run runs in
    /// mode `.reduceMILP` as in mode `.full`: the first run is withdrawn and the second run
    /// is the same, bit for bit. With M1 in the pass x0 stays in the problem as well.
    @Test func theImpliedFreePromiseIsAskedInModeReduceMILP() {
        let lp = Self.withdrawnAndFeasible(eps: 5e-8)
        let shared = Presolve.Options(rules: Self.sharedByBothRemovingModes)
        for mode in [Presolve.Mode.full, .reduceMILP] {
            var first = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: shared)
            let halt = first.runPasses(stop: { false })
            #expect(halt == nil, "mode \(mode): \(String(describing: halt))")
            #expect(Self.freeSingletons(first.steps) == [0], "mode \(mode): \(Self.freeSingletons(first.steps))")
            #expect(!first.impliedFreePromisesHold(), "mode \(mode)")
        }
        let full = Presolve.run(lp, mode: .full, options: shared)
        let milp = Presolve.run(lp, mode: .reduceMILP, options: shared)
        #expect(Self.sameBits(milp, full))
        #expect(milp.outcome == .reduced, "\(milp.outcome)")
        #expect(milp.statistics.fired(.freeColumnSingletons) == 0 && milp.columnOrigin == [0, 3], "\(milp.columnOrigin)")
        // (MPR-03.6: `Rules.milp` without the doubleton equations, the rule set this was
        // written with. With that member the rule takes what the passes leave of this
        // model and the run ends `.solved`:
        // `theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum`.)
        let withM1 = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
        #expect(withM1.outcome == .reduced, "\(withM1.outcome)")
        #expect(
            withM1.statistics.fired(.freeColumnSingletons) == 0 && withM1.columnOrigin.contains(0),
            "with M1: P6 fired \(withM1.statistics.fired(.freeColumnSingletons)), columns \(withM1.columnOrigin)")
    }

    /// `min 2·xj + xk + y`, R0: `3·xj − xk − 2y = 1`, R1: `xk + y ≥ 1.5`, xj in [0, 100],
    /// xk in [0, 3], y an integer in [0, 2]. R0 implies xj in [1/3, 8/3]: M1 writes both
    /// ends, and P6 then takes xj, in R0 alone, as implied free through R0. The optimum is
    /// 19/6 at (5/6, 1.5, 0).
    static func tightenedThenTaken() -> CompiledLP {
        denseLP(
            rows: [[3, -1, -2], [0, 1, 1]], rl: [1, 1.5], ru: [1, inf], c: [2, 1, 1], xl: [0, 0, 0],
            xu: [100, 3, 2], integer: [2])
    }

    /// `min 0.5·xj − 2·xk + y`, R0: `xj + xk = 5`, R1: `xk − 2y ≤ 1`, xj in [0, 10], xk in
    /// [0, 100], y an integer in [0, 3]. The circular case: M1 takes xk ≤ 5 from R0 and
    /// xj ≥ 0, and xj ≤ 5 from xk ≥ 0; P6 then finds xj implied free through R0 over xk in
    /// [0, 5], a bound that came from xj's own. Without M1 xj is not implied free (xk may be
    /// 100). The optimum is −8 at (0, 5, 2), where xk ≤ 5 binds: without that bound in the
    /// reduced problem xk = 7 with y = 3 would cost −12 and come back with xj = −2.
    static func tightenedThroughTheColumnItself() -> CompiledLP {
        denseLP(
            rows: [[1, 1, 0], [0, 1, -2]], rl: [5, -inf], ru: [5, 1], c: [0.5, -2, 1], xl: [0, 0, 0],
            xu: [10, 100, 3], integer: [2])
    }

    /// Decision 3 (b): M1 in front of P6. M1 tightens column j from row i, P6 then takes j
    /// as implied free through the same row; the optimum of the reduced problem expands to
    /// an optimum of the model.
    @Test func m1InFrontOfP6KeepsTheOptimum() {
        let options = Presolve.Options(rules: .milp)
        // M1 writes both ends of xj from R0, then P6 takes xj through R0.
        let a = Self.tightenedThenTaken()
        var ws = PresolveWorkspace(a, tolerances: .default, mode: .reduceMILP, options: options)
        let halt = ws.runPasses(stop: { false })
        #expect(halt == nil, "\(String(describing: halt))")
        #expect(abs(ws.xl[0] - 1.0 / 3) <= 1e-12 && abs(ws.xu[0] - 8.0 / 3) <= 1e-12, "xj left with [\(ws.xl[0]), \(ws.xu[0])]")
        #expect(Self.freeSingletons(ws.steps) == [0], "\(Self.freeSingletons(ws.steps))")
        #expect(ws.impliedFreePromisesHold())
        let preA = Presolve.run(a, mode: .reduceMILP, options: options)
        #expect(preA.statistics.fired(.boundTightening) > 0 && preA.statistics.fired(.freeColumnSingletons) == 1)
        Self.expectTheReducedOptimumExpands(preA, of: a, objective: 19.0 / 6, "M1 then P6 through the same row")

        // The circular case.
        let b = Self.tightenedThroughTheColumnItself()
        let preB = Presolve.run(b, mode: .reduceMILP, options: options)
        #expect(preB.statistics.fired(.freeColumnSingletons) == 1 && !preB.columnOrigin.contains(0), "\(preB.columnOrigin)")
        #expect(preB.reduced.n == 2 && preB.reduced.xu.first == 5, "\(preB.reduced.xu)")
        Self.expectTheReducedOptimumExpands(preB, of: b, objective: -8, "the circular case")
        // Mode `.full`, without M1: xj is not implied free and stays.
        // MPR-04.4: since that step mode `.full` runs the doubleton rule where the rules name
        // it, and R0 is a doubleton equation. The expectation keeps what it pinned and names
        // the rule set without the member; its twin with the rule on follows.
        let withoutTheMember = Presolve.Options(rules: Presolve.Options.Rules.milp.subtracting(.doubletonEquations))
        let full = Presolve.run(b, mode: .full, options: withoutTheMember)
        #expect(full.columnOrigin.contains(0) && full.statistics.fired(.freeColumnSingletons) == 0, "\(full.columnOrigin)")
        let fullWithTheRule = Presolve.run(b, mode: .full, options: options)
        #expect(
            fullWithTheRule.columnOrigin == [1, 2] && fullWithTheRule.statistics.fired(.doubletonEquations) == 1
                && fullWithTheRule.statistics.fired(.freeColumnSingletons) == 0,
            "\(fullWithTheRule.columnOrigin), the doubleton rule \(fullWithTheRule.statistics.fired(.doubletonEquations)) times")
    }

    /// The planted linear program `seed` (`plantedLP`) with integer marks: every column that
    /// no plant made and that no planted duplicate is a multiple of, whose value at the
    /// known point is whole and whose finite bounds are whole, is an integer column. No
    /// bound is moved, so the known point is a point of the mixed-integer problem and still
    /// an optimum of it; the planted columns and the sources of the duplicates stay
    /// continuous, so every plant can fire as on the linear program. Returns the problem,
    /// the known point and how many columns were marked.
    static func plantedMILP(_ seed: UInt64) -> (lp: CompiledLP, primal: [Double], marks: Int) {
        let planted = plantedInstance(seed)
        let lp = planted.lp
        var continuous = Set(planted.plantedColumns.map(\.index))
        for column in planted.plantedColumns { if let source = column.source { continuous.insert(source) } }
        func whole(_ v: Double) -> Bool { v.isInfinite || v == v.rounded() }
        var marks: [Int32] = []
        for j in 0..<lp.n where !continuous.contains(j) {
            if planted.primal[j] == planted.primal[j].rounded(), whole(lp.xl[j]), whole(lp.xu[j]) { marks.append(Int32(j)) }
        }
        let marked = CompiledLP(
            a: lp.a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: marks, names: lp.names, scaling: lp.scaling, transpose: lp.aT)
        return (marked, planted.primal, marks.count)
    }

    /// The row of the specification: 50 planted MILPs reach a fixed point within 20 passes
    /// in mode `.reduceMILP` under `Rules.milp`: the passes end because one changed nothing
    /// (`changed` is false), and 40 passes give the same result, bit for bit. Something is
    /// removed on most of them, and M1 fires. Where the known point, taken to the reduced
    /// problem, is a point of it, its expansion is a point of the model with the known
    /// objective (the Core tests have no engine: the known point is expanded, as in
    /// PRE-17.3); where it is not, nothing is said, and the count is printed.
    @Test func theMILPPassReachesAFixedPoint() {
        var removedOn = 0, removed = 0, marks = 0, withIntegers = 0, tightened = 0, judged = 0
        for seed in 0..<Self.plantedLPCount {
            let (lp, primal, marked) = Self.plantedMILP(seed)
            marks += marked
            if lp.hasIntegerColumns { withIntegers += 1 }
            let options = Presolve.Options(rules: .milp, maxPasses: 20)
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: options)
            let halt = ws.runPasses(stop: { false })
            #expect(halt == nil, "seed \(seed): the run ended with \(String(describing: halt))")
            #expect(!ws.changed, "seed \(seed): the 20 passes ran out with a change in the last one")
            let pre = Presolve.run(lp, mode: .reduceMILP, options: options)
            if case .infeasible(let reason) = pre.outcome {
                Issue.record("seed \(seed): a feasible problem was declared infeasible: \(reason)")
                continue
            }
            let longer = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp, maxPasses: 40))
            #expect(Self.sameBits(pre, longer), "seed \(seed): 20 passes and 40 passes give different results")
            if pre.removedRows + pre.removedColumns > 0 { removedOn += 1 }
            removed += pre.removedRows + pre.removedColumns
            tightened += pre.statistics.fired(.boundTightening)

            let reducedX = pre.reducePrimal(primal)
            let inReduced = pre.reduced.maxViolation(at: reducedX)
            guard inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9 else { continue }
            judged += 1
            let x = pre.expandPrimal(reducedX)
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): the expanded point: \(violation)")
            #expect(abs(lp.internalObjective(at: x) - lp.internalObjective(at: primal)) <= 1e-9, "seed \(seed): objective")
        }
        print("MPR-01.3 theMILPPassReachesAFixedPoint: \(Self.plantedLPCount) planted MILPs (\(withIntegers) with integer columns, \(marks) marks in all), something removed on \(removedOn), \(removed) rows and columns removed in all, M1 fired \(tightened) times, the known point judged on \(judged)")
        #expect(withIntegers == Int(Self.plantedLPCount), "\(withIntegers) of \(Self.plantedLPCount) have an integer column")
        #expect(removedOn > Int(Self.plantedLPCount) / 2, "something removed on \(removedOn)")
        #expect(tightened > 0, "M1 never fired")
    }

    /// The measurement of the step (decision 2): the 50 planted linear programs under each
    /// removing mode's own rules, `.all` in mode `.full` and `Rules.milp` in mode
    /// `.reduceMILP`. They are no longer the same run: M1 is in the pass of `.reduceMILP`
    /// and not in that of `.full`. Asserted: both runs end without calling the problem
    /// infeasible; M1 fires in `.reduceMILP` and never in `.full`; and where the known
    /// point, taken to the reduced problem, is a point of it, its expansion is a point of
    /// the model with the known objective, in mode `.full` on every instance (PRE-17.3).
    /// Printed: on how many the reduced dimensions differ, what each mode removes.
    @Test func theDefaultsOfTheTwoRemovingModesOnALinearProgram() {
        var differ = 0
        var removed = [0, 0], fired = [0, 0], judged = [0, 0]
        for seed in 0..<Self.plantedLPCount {
            let planted = Self.plantedInstance(seed)
            let lp = planted.lp
            let known = lp.internalObjective(at: planted.primal)
            let runs = [Presolve.run(lp, mode: .full), Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))]
            for (k, pre) in runs.enumerated() {
                if case .infeasible(let reason) = pre.outcome {
                    Issue.record("seed \(seed), run \(k): a feasible problem was declared infeasible: \(reason)")
                    continue
                }
                removed[k] += pre.removedRows + pre.removedColumns
                fired[k] += pre.statistics.fired(.boundTightening)
                let reducedX = pre.reducePrimal(planted.primal)
                let inReduced = pre.reduced.maxViolation(at: reducedX)
                guard inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9 else { continue }
                judged[k] += 1
                let x = pre.expandPrimal(reducedX)
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed), run \(k): the expanded point: \(violation)")
                #expect(abs(lp.internalObjective(at: x) - known) <= 1e-9, "seed \(seed), run \(k): objective")
            }
            if runs[0].reduced.m != runs[1].reduced.m || runs[0].reduced.n != runs[1].reduced.n { differ += 1 }
        }
        print("MPR-01.3 theDefaultsOfTheTwoRemovingModesOnALinearProgram: \(Self.plantedLPCount) planted LPs, reduced dimensions differ on \(differ); removed in all: mode .full \(removed[0]), mode .reduceMILP \(removed[1]); M1 fired: \(fired[0]) and \(fired[1]); the known point judged on \(judged[0]) and \(judged[1])")
        #expect(fired[0] == 0, "M1 fired \(fired[0]) times in mode .full")
        #expect(fired[1] > 0, "M1 never fired in mode .reduceMILP")
        #expect(judged[0] == Int(Self.plantedLPCount), "mode .full: the known point judged on \(judged[0])")
    }
}

// MARK: - MPR-01.4: an integer column leaves only at a whole value

extension PresolveMILPTests {
    /// `Rules.milp` without integer rounding and without M1 (which rounds the bounds it
    /// gives an integer column itself): under these rules a path that removes a column
    /// with a value meets a bound that is not whole, and the two removing modes are the
    /// same run.
    /// Since PRE-23.5 also without M3 (integer rows), a default rule that acts in mode
    /// `.reduceMILP` alone and rounds the row of `forcedAt(0.5)` before the forcing row is
    /// seen: the set is the one these tests were written for.
    static let fixingPathsBare = Rules.milp.subtracting([.integerRounding, .boundTightening, .integerRows])

    /// The two modes that remove.
    static let removingModes: [Presolve.Mode] = [.full, .reduceMILP]

    /// The point a run leaves when every kept column sits at its lower bound: the removed
    /// columns at the values they left with.
    static func leftAt(_ pre: Presolve) -> [Double] { pre.expandPrimal(pre.reduced.xl) }

    /// `min x − y`, `x + y ≤ 10`, `x − y ≤ 2`, x fixed at `v`, y in [0, 4].
    static func fixedAt(_ v: Double, integer: [Int32] = [0, 1]) -> CompiledLP {
        denseLP(
            rows: [[1, 1], [1, -1]], rl: [-inf, -inf], ru: [10, 2], c: [1, -1], xl: [v, 0], xu: [v, 4],
            integer: integer)
    }

    /// `min −x − y`, `x + y ≤ l`, `−5 ≤ x − y ≤ 5`, x in [l, 3], y in [0, 3]: the first row
    /// holds only with x at l and y at 0, exactly.
    static func forcedAt(_ l: Double, integer: [Int32] = [0, 1]) -> CompiledLP {
        denseLP(
            rows: [[1, 1], [1, -1]], rl: [-inf, -5], ru: [l, 5], c: [-1, -1], xl: [l, 0], xu: [3, 3],
            integer: integer)
    }

    /// `min x + y`, `x + y ≤ 10`, `1 ≤ y ≤ 2.5` as a row, x in [l, 3], y in [0, 3]: no row
    /// keeps x from falling to l; y falls to 1 once its row has become its bounds.
    static func dominatedAt(_ l: Double, integer: [Int32] = [0, 1]) -> CompiledLP {
        denseLP(
            rows: [[1, 1], [0, 1]], rl: [-inf, 1], ru: [10, 2.5], c: [1, 1], xl: [l, 0], xu: [3, 3],
            integer: integer)
    }

    /// `min −x + y + z`, `1 ≤ y + z ≤ 3`, `y − z ≤ 1`: x, in [lower, upper], is in no row.
    static func withoutRows(lower: Double = 0, upper: Double, integer: [Int32] = [0, 1, 2]) -> CompiledLP {
        denseLP(
            rows: [[0, 1, 1], [0, 1, -1]], rl: [1, -inf], ru: [3, 1], c: [-1, 1, 1], xl: [lower, 0, 0],
            xu: [upper, 3, 3], integer: integer)
    }

    /// Fixed columns (rule 1): an integer column fixed at a value that is not whole by
    /// `integerSnap` ends the run as infeasible, the reason naming the column and the
    /// value, as the same model ends with integer rounding among the rules; within the
    /// snap it leaves at the whole number; a whole value leaves as before.
    @Test func aFixedIntegerColumnLeavesAtAWholeValueOrTheRunIsInfeasible() {
        for mode in Self.removingModes {
            for v in [2.5, 2 + 5e-7] {
                let pre = Self.run(Self.fixedAt(v), mode: mode, rules: Self.fixingPathsBare)
                let reason = Self.infeasibleReason(pre) ?? ""
                #expect(Self.infeasibleReason(pre) != nil, "mode \(mode), fixed at \(v): \(pre.outcome)")
                #expect(reason.contains("x1") && reason.contains("\(v)"), "mode \(mode), fixed at \(v): the reason is \"\(reason)\"")
                let rounding = Self.run(Self.fixedAt(v), mode: mode, rules: .milp)
                #expect(Self.infeasibleReason(rounding) != nil, "mode \(mode), fixed at \(v), integer rounding on: \(rounding.outcome)")
            }
            let near = Self.run(Self.fixedAt(2 + 1e-10), mode: mode, rules: Self.fixingPathsBare)
            #expect(near.outcome == .solved && Self.leftAt(near) == [2, 4], "mode \(mode), 2 + 1e-10: \(near.outcome)")
            let whole = Self.run(Self.fixedAt(2), mode: mode, rules: Self.fixingPathsBare)
            #expect(whole.outcome == .solved && Self.leftAt(whole) == [2, 4], "mode \(mode), 2: \(whole.outcome)")
            #expect(whole.statistics.fired(.fixedColumns) == 1, "mode \(mode)")
            // A continuous column beside an integer one is not asked.
            let continuous = Self.run(Self.fixedAt(2.5, integer: [1]), mode: mode, rules: Self.fixingPathsBare)
            #expect(continuous.outcome == .solved && Self.leftAt(continuous) == [2.5, 4], "mode \(mode), continuous: \(continuous.outcome)")
        }
    }

    /// P3: a forcing row that would fix an integer column at a value that is not whole is
    /// left alone, nothing removed and no firing; within the snap the column leaves at the
    /// whole number; a whole value leaves as before.
    @Test func aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction() {
        for mode in Self.removingModes {
            let half = Self.run(Self.forcedAt(0.5), mode: mode, rules: Self.fixingPathsBare)
            #expect(half.outcome == .reduced, "mode \(mode): \(half.outcome)")
            #expect(
                half.statistics.fired(.forcingRows) == 0 && half.columnOrigin == [0, 1] && half.rowOrigin.contains(0),
                "mode \(mode): P3 fired \(half.statistics.fired(.forcingRows)), columns \(half.columnOrigin), rows \(half.rowOrigin)")
            let near = Self.run(Self.forcedAt(1 + 1e-10), mode: mode, rules: Self.fixingPathsBare)
            #expect(near.statistics.fired(.forcingRows) == 1, "mode \(mode), 1 + 1e-10")
            #expect(near.outcome == .solved && Self.leftAt(near) == [1, 0], "mode \(mode), 1 + 1e-10: \(near.outcome)")
            let whole = Self.run(Self.forcedAt(1), mode: mode, rules: Self.fixingPathsBare)
            #expect(whole.statistics.fired(.forcingRows) == 1, "mode \(mode), 1")
            #expect(whole.outcome == .solved && Self.leftAt(whole) == [1, 0], "mode \(mode), 1: \(whole.outcome)")
            let continuous = Self.run(Self.forcedAt(0.5, integer: [1]), mode: mode, rules: Self.fixingPathsBare)
            #expect(continuous.statistics.fired(.forcingRows) == 1, "mode \(mode), continuous")
            #expect(continuous.outcome == .solved && Self.leftAt(continuous) == [0.5, 0], "mode \(mode), continuous: \(continuous.outcome)")
        }
    }

    /// P4: a dominated integer column is not taken at a bound that is not whole and stays
    /// in the problem (rule 4 does not take it either, once it has no row left); within
    /// the snap it leaves at the whole number; a whole bound is taken as before.
    @Test func aDominatedIntegerColumnIsNotTakenAtABoundThatIsNotWhole() {
        for mode in Self.removingModes {
            let half = Self.run(Self.dominatedAt(0.5), mode: mode, rules: Self.fixingPathsBare)
            #expect(half.outcome == .reduced, "mode \(mode): \(half.outcome)")
            #expect(half.columnOrigin == [0] && half.reduced.xl == [0.5], "mode \(mode): columns \(half.columnOrigin), bounds from \(half.reduced.xl)")
            #expect(
                half.statistics.fired(.dominatedColumns) == 1 && half.statistics.fired(.emptyColumns) == 0,
                "mode \(mode): P4 fired \(half.statistics.fired(.dominatedColumns)), rule 4 \(half.statistics.fired(.emptyColumns))")
            let near = Self.run(Self.dominatedAt(1 + 1e-10), mode: mode, rules: Self.fixingPathsBare)
            #expect(near.outcome == .solved && Self.leftAt(near) == [1, 1], "mode \(mode), 1 + 1e-10: \(near.outcome)")
            let whole = Self.run(Self.dominatedAt(1), mode: mode, rules: Self.fixingPathsBare)
            #expect(whole.outcome == .solved && Self.leftAt(whole) == [1, 1], "mode \(mode), 1: \(whole.outcome)")
            #expect(whole.statistics.fired(.dominatedColumns) == 2, "mode \(mode), 1")
            let continuous = Self.run(Self.dominatedAt(0.5, integer: [1]), mode: mode, rules: Self.fixingPathsBare)
            #expect(continuous.outcome == .solved && Self.leftAt(continuous) == [0.5, 1], "mode \(mode), continuous: \(continuous.outcome)")
        }
    }

    /// Rule 4, without P4 among the rules (P4 meets a column without rows first): an
    /// integer column without rows is not taken at a bound that is not whole and stays;
    /// within the snap it leaves at the whole number; a whole bound is taken as before.
    /// The same where the cost improves forever and the column is parked at its other bound.
    @Test func anIntegerColumnWithoutRowsIsNotTakenAtABoundThatIsNotWhole() {
        let rules = Self.fixingPathsBare.subtracting(.dominatedColumns)
        for mode in Self.removingModes {
            let half = Self.run(Self.withoutRows(upper: 2.5), mode: mode, rules: rules)
            #expect(half.columnOrigin.contains(0) && half.statistics.fired(.emptyColumns) == 0, "mode \(mode): columns \(half.columnOrigin)")
            let near = Self.run(Self.withoutRows(upper: 2 + 1e-10), mode: mode, rules: rules)
            #expect(!near.columnOrigin.contains(0) && Self.leftAt(near)[0] == 2, "mode \(mode), 2 + 1e-10: \(Self.leftAt(near))")
            let whole = Self.run(Self.withoutRows(upper: 2), mode: mode, rules: rules)
            #expect(!whole.columnOrigin.contains(0) && Self.leftAt(whole)[0] == 2, "mode \(mode), 2: \(Self.leftAt(whole))")
            #expect(whole.statistics.fired(.emptyColumns) == 1, "mode \(mode), 2")
            let continuous = Self.run(Self.withoutRows(upper: 2.5, integer: [1, 2]), mode: mode, rules: rules)
            #expect(!continuous.columnOrigin.contains(0) && Self.leftAt(continuous)[0] == 2.5, "mode \(mode), continuous: \(Self.leftAt(continuous))")
            // The cost improves forever: parked at the lower bound.
            let forever = Self.run(Self.withoutRows(lower: 0.5, upper: inf), mode: mode, rules: rules)
            #expect(forever.columnOrigin.contains(0) && forever.unboundedColumn == nil, "mode \(mode), forever from 0.5: columns \(forever.columnOrigin)")
            let foreverWhole = Self.run(Self.withoutRows(lower: 0, upper: inf), mode: mode, rules: rules)
            #expect(
                !foreverWhole.columnOrigin.contains(0) && foreverWhole.unboundedColumn == 0 && Self.leftAt(foreverWhole)[0] == 0,
                "mode \(mode), forever from 0: columns \(foreverWhole.columnOrigin)")
        }
    }

    /// FNV-1a over the bytes of `text`, continued in `hash`.
    static func fingerprint(_ text: String, into hash: inout UInt64) {
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
    }

    /// A linear program is not asked: the four paths on the same models without an integer
    /// mark leave at the values that are not whole, and the 50 planted linear programs give
    /// the bits they gave before the step, in mode `.full` under `.all` and in mode
    /// `.reduceMILP` under `Rules.milp`: the steps and removed values of the passes and
    /// the reduced problem, as one fingerprint, measured on the code of step MPR-01.3.
    @Test func aLinearProgramIsNotAskedForWholeValues() {
        for mode in Self.removingModes {
            let fixed = Self.run(Self.fixedAt(2.5, integer: []), mode: mode, rules: Self.fixingPathsBare)
            #expect(Self.leftAt(fixed) == [2.5, 4], "mode \(mode): \(Self.leftAt(fixed))")
            let forced = Self.run(Self.forcedAt(0.5, integer: []), mode: mode, rules: Self.fixingPathsBare)
            #expect(forced.statistics.fired(.forcingRows) == 1 && Self.leftAt(forced) == [0.5, 0], "mode \(mode): \(Self.leftAt(forced))")
            let dominated = Self.run(Self.dominatedAt(0.5, integer: []), mode: mode, rules: Self.fixingPathsBare)
            #expect(Self.leftAt(dominated) == [0.5, 1], "mode \(mode): \(Self.leftAt(dominated))")
            let empty = Self.run(
                Self.withoutRows(upper: 2.5, integer: []), mode: mode, rules: Self.fixingPathsBare.subtracting(.dominatedColumns))
            #expect(!empty.columnOrigin.contains(0) && Self.leftAt(empty)[0] == 2.5, "mode \(mode): \(Self.leftAt(empty))")
        }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            // (MPR-03.6: the doubleton equations joined the pass of mode `.reduceMILP` after
            // the number below was recorded; the run keeps the rule set it was recorded with,
            // `Rules.milp` without that member, and the number is unchanged. With the
            // member: `theFingerprintOfTheLinearProgramsWithTheDoubletonRule`.)
            // (§13.17 item 106: since 2026-12-25 rule P8 leaves a near multiple of a column to
            // the engine by default, after the number below was recorded; the run keeps the
            // reading it was recorded with, `.acceptedInsideRange`, and the number is
            // unchanged. By the default:
            // `theFingerprintOfTheLinearProgramsWithTheDoubletonRule`.)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.milp.subtracting(.doubletonEquations))] {
                Self.fingerprint(Self.stepsAfterThePasses(lp, mode: mode, rules: rules, near: .acceptedInsideRange), into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules, nearDuplicateColumns: .acceptedInsideRange))
                Self.fingerprint(
                    "\(pre.outcome) \(pre.columnOrigin) \(pre.rowOrigin) \(Self.bits(pre.reduced.xl)) \(Self.bits(pre.reduced.xu)) \(Self.bits(pre.reduced.rl)) \(Self.bits(pre.reduced.ru)) \(Self.bits(pre.reduced.c)) \(pre.reduced.c0.bitPattern)",
                    into: &hash)
            }
        }
        print("MPR-01.4 aLinearProgramIsNotAskedForWholeValues: the fingerprint of the 50 planted LPs is \(hash)")
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // Before it the fingerprint was 9_989_463_277_006_734_977.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 14_661_878_456_770_001_027.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): rule
        // M1 reads the end of a column from the other columns of its row at the ends they were
        // moved out from, not at their working bounds, and in mode `.reduceMILP` that end is
        // where a rule puts a column that it fixes. On planted LP 26 a number of the reduced
        // problem and the values of seven expanded columns move,
        // by no more than 1e-14 of the larger of 1 and their size; no outcome and no structure
        // changes, and the runs of mode `.full` give the bits they gave. With the old reading
        // the number is the old one.
        // Before it the fingerprint was 9_223_896_255_330_409_704.
        // Repair of 2026-12-24 (finding C of the closing review of PRE-15): no column is recorded as
        // improving forever for a cost that is no more than what was rounded in its numbers.
        // The planted problems 15, 22, 37 and 46 had such a record; every other line is what it was.
        // Before it the fingerprint was 7_533_905_587_073_755_051.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward.
        // Before it the fingerprint was 14_298_396_319_440_483_243.
        #expect(hash == 1_872_376_764_310_312_957, "the fingerprint is \(hash)")
    }

    /// The `seed`-th instance of the row's test: `firingInstance(seed)` (a small pure-integer
    /// `randomMILP` with dominated columns and a forcing row) with two bounds that are not
    /// whole. A seeded column loses half a unit of its upper bound; a second, different
    /// one gets the lower bound 0.5 where the point with that column at 1 and every other
    /// at 0 holds every row, and loses half a unit of its upper bound otherwise. Either the
    /// origin or that point is a point of the instance, so it is feasible; it stays pure
    /// integer and small, for the enumeration of step MPR-01.5.
    static func leavingInstance(_ seed: UInt64) -> CompiledLP {
        let lp = firingInstance(seed)
        var rng = SeededGenerator(seed: seed &+ 0x5EED_0041)
        var xl = lp.xl
        var xu = lp.xu
        let first = rng.integer(in: 0...(lp.n - 1))
        xu[first] -= 0.5
        let second = (first + rng.integer(in: 1...(lp.n - 1))) % lp.n
        var alone = [Double](repeating: 0, count: lp.n)
        alone[second] = 1
        if xu[second] >= 1 && lp.maxViolation(at: alone).rows == 0 { xl[second] = 0.5 } else { xu[second] -= 0.5 }
        return lp.withColumnBounds(xl: xl, xu: xu)
    }

    /// The row of the specification: on 200 small `randomMILP` instances with plants (40 in
    /// debug) every removed integer column has a whole `removedValue`, in mode
    /// `.reduceMILP` under `Rules.milp` and under `Rules.milp` less `.integerRounding`.
    /// Every instance has a point (by enumeration), and no run calls one infeasible.
    @Test func integerColumnsLeaveAtIntegers() {
        for (label, rules) in [("Rules.milp", Rules.milp), ("Rules.milp less .integerRounding", Rules.milp.subtracting(.integerRounding))] {
            var removed = 0, notWhole = 0, onInstances = 0, halts = 0, lowerPlants = 0, kept = 0
            for seed in 0..<UInt64(Self.tighteningCount) {
                let lp = Self.leavingInstance(seed)
                #expect(lp.integerColumns.count == lp.n, "seed \(seed): not pure integer")
                if lp.xl.contains(0.5) { lowerPlants += 1 }
                if rules == .milp { #expect(IntegerEnumeration.optimum(of: lp) != nil, "seed \(seed): the instance has no point") }
                var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
                if let halt = ws.runPasses(stop: { false }) {
                    Issue.record("\(label), seed \(seed): an instance with a point ended with \(halt)")
                    halts += 1
                    continue
                }
                var here = 0
                for j in 0..<lp.n {
                    guard !ws.columnActive[j] else {
                        kept += 1
                        continue
                    }
                    removed += 1
                    let value = ws.removedValue[j]
                    if value != value.rounded() { here += 1 }
                    #expect(value == value.rounded(), "\(label), seed \(seed): integer column \(j) left at \(value)")
                }
                notWhole += here
                if here > 0 { onInstances += 1 }
            }
            print("MPR-01.4 integerColumnsLeaveAtIntegers [\(label)]: \(Self.tighteningCount) instances (\(lowerPlants) with a lower bound 0.5), \(removed) integer columns removed and \(kept) kept, \(notWhole) left at a value that is not whole on \(onInstances) instances, \(halts) halts")
            #expect(removed > 0, "\(label): no column was removed")
        }
    }
}

// MARK: - MPR-01.5: the primal postsolve by enumeration

extension PresolveMILPTests {
    /// The row: on the instances of `integerColumnsLeaveAtIntegers` (200, 40 in debug), in mode
    /// `.reduceMILP` under `Rules.milp` and, as a second tally, under `Rules.milp` less
    /// `.integerRounding`, `expandPrimal` of `IntegerEnumeration.optimum` of the reduced
    /// problem (of `[]` where the run is `.solved`) is integral, has `maxViolation` at most
    /// 1e-9 on the original and has the original's optimal objective to 1e-9; a run that
    /// ends `.infeasible` is one where the enumeration of the original finds no point.
    @Test func theReducedOptimumExpandsToAnOptimum() {
        let tolerance = 1e-9
        for (label, rules) in [("Rules.milp", Rules.milp), ("Rules.milp less .integerRounding", Rules.milp.subtracting(.integerRounding))] {
            var reducedCount = 0, solvedCount = 0, infeasibleCount = 0, unbounded = 0, compared = 0
            var rowsRemoved = 0, columnsRemoved = 0, failed = 0
            for seed in 0..<UInt64(Self.tighteningCount) {
                let lp = Self.leavingInstance(seed)
                let size = "\(lp.m) rows, \(lp.n) columns"
                let truth = IntegerEnumeration.optimum(of: lp)
                let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
                rowsRemoved += lp.m - pre.reduced.m
                columnsRemoved += lp.n - pre.reduced.n
                if pre.unboundedColumn != nil { unbounded += 1 }
                let point: [Double]
                switch pre.outcome {
                case .infeasible(let reason):
                    infeasibleCount += 1
                    #expect(truth == nil, "\(label), seed \(seed) (\(size)): the run says infeasible (\(reason)), the enumeration has the optimum \(truth?.objective ?? .nan)")
                    if truth != nil { failed += 1 }
                    continue
                case .solved:
                    solvedCount += 1
                    point = pre.expandPrimal([])
                case .reduced:
                    reducedCount += 1
                    guard let inner = IntegerEnumeration.optimum(of: pre.reduced) else {
                        #expect(Bool(false), "\(label), seed \(seed) (\(size)): the reduced problem (\(pre.reduced.m) rows, \(pre.reduced.n) columns) has no enumerated optimum, the original has \(truth?.objective ?? .nan)")
                        failed += 1
                        continue
                    }
                    point = pre.expandPrimal(inner.point)
                }
                guard let truth else {
                    #expect(Bool(false), "\(label), seed \(seed) (\(size)): the original has no enumerated optimum, the run is \(pre.outcome)")
                    failed += 1
                    continue
                }
                compared += 1
                var ok = true
                let objective = lp.objective(at: point)
                if !(abs(objective - truth.objective) <= tolerance) {
                    ok = false
                    #expect(Bool(false), "\(label), seed \(seed) (\(size)): objective \(objective) at \(point), the optimum is \(truth.objective), off by \(objective - truth.objective)")
                }
                if let j = point.indices.first(where: { point[$0] != point[$0].rounded() }) {
                    ok = false
                    #expect(Bool(false), "\(label), seed \(seed) (\(size)): column \(j) of the expanded point is \(point[j])")
                }
                let violation = lp.maxViolation(at: point)
                if !(violation.bounds <= tolerance && violation.rows <= tolerance) {
                    ok = false
                    #expect(Bool(false), "\(label), seed \(seed) (\(size)): maxViolation \(violation) at \(point)")
                }
                if !ok { failed += 1 }
            }
            print("MPR-01.5 theReducedOptimumExpandsToAnOptimum [\(label)]: \(Self.tighteningCount) instances: \(reducedCount) reduced, \(solvedCount) solved, \(infeasibleCount) infeasible, \(unbounded) with an unbounded column; \(rowsRemoved) rows and \(columnsRemoved) columns removed in all; \(compared) compared, \(failed) failed")
            #expect(compared > 0 && rowsRemoved + columnsRemoved > 0, "\(label): nothing was compared or removed")
        }
    }
}

// MARK: - MPR-01.6: `Presolve.hasDualPostsolve`; infeasible and unbounded as in mode `.full`

extension PresolveMILPTests {
    /// x an integer in [0.2, 0.8] beside y: no whole value. Integer rounding makes the
    /// bounds [1, 0] in the first pass, in every mode.
    static func noWholeValue() -> CompiledLP {
        denseLP(rows: [[1, 1]], rl: [-inf], ru: [4], c: [1, 1], xl: [0.2, 0], xu: [0.8, 3], integer: [0, 1])
    }

    /// `x + y ≥ 5` over integers x, y in [0, 2]: the row cannot hold (P1).
    static func rowThatCannotHold() -> CompiledLP {
        denseLP(
            rows: [[1, 1], [1, -1]], rl: [5, -inf], ru: [inf, 1], c: [1, 1], xl: [0, 0], xu: [2, 2], integer: [0, 1])
    }

    /// `min −x + y − z`, R0: `y + z − x ≤ 3`, R1: `y ≥ 1`, x ≥ 0 without an upper bound, y and
    /// z in [0, 5]: no row keeps x from rising and its cost improves forever (P4 records
    /// it); z keeps R0 in the problem, so x stays in the reduced problem.
    static func risesForever(integer: [Int32]) -> CompiledLP {
        denseLP(
            rows: [[-1, 1, 1], [0, 1, 0]], rl: [-inf, 1], ru: [3, inf], c: [-1, 1, -1], xl: [0, 0, 0],
            xu: [inf, 5, 5], integer: integer)
    }

    /// The row of the specification: `hasDualPostsolve` is false for a result of mode
    /// `.reduceMILP` and true otherwise. Whatever the rules, the outcome and the run that
    /// gave the result (the second run after a withdrawn implied free column included).
    @Test func reduceMILPHasNoDualPostsolve() {
        let models = [Self.plantedLP(3), Self.substitutionPlants(integer: [0, 1]), Self.tightenedOnly(integer: true)]
        for (k, lp) in models.enumerated() {
            for mode in [Presolve.Mode.off, .boundsOnly, .full] {
                #expect(Presolve.run(lp, mode: mode, options: .init(rules: .milp)).hasDualPostsolve, "model \(k), mode \(mode)")
            }
            #expect(Presolve.identity(lp).hasDualPostsolve, "model \(k), the identity")
            #expect(!Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp)).hasDualPostsolve, "model \(k), Rules.milp")
            #expect(
                !Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Self.sharedByBothRemovingModes)).hasDualPostsolve,
                "model \(k), without M1")
            #expect(Presolve.run(lp, mode: .reduceMILP, stop: { false })?.hasDualPostsolve == false, "model \(k), with a stop question")
        }
        // An infeasible result.
        let milp = Presolve.run(Self.noWholeValue(), mode: .reduceMILP, options: .init(rules: .milp))
        #expect(Self.infeasibleReason(milp) != nil && !milp.hasDualPostsolve, "\(milp.outcome)")
        let full = Presolve.run(Self.noWholeValue(), mode: .full, options: .init(rules: .milp))
        #expect(Self.infeasibleReason(full) != nil && full.hasDualPostsolve, "\(full.outcome)")
        // The result of a second run (PRE-12.3: the first one is withdrawn).
        // (MPR-03.6: `Rules.milp` without the doubleton equations, the rule set this was
        // written with; with that member the run of this model ends `.solved`, still
        // without a dual postsolve:
        // `theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum`.)
        let second = Presolve.run(
            Self.withdrawnAndFeasible(eps: 5e-8), mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
        #expect(second.outcome == .reduced && !second.hasDualPostsolve, "\(second.outcome)")
        #expect(Presolve.run(Self.withdrawnAndFeasible(eps: 5e-8), mode: .full).hasDualPostsolve)
    }

    /// The row of the specification: an infeasible MILP is caught by the presolve in mode
    /// `.reduceMILP` as in mode `.full`, on models where both modes meet the same case: the
    /// same reason text, and a result that reduces nothing.
    @Test func anInfeasibleMILPIsCaughtByPresolve() {
        let models = [
            ("an integer column without a whole value", Self.noWholeValue(), "x1"),
            ("a row that cannot hold", Self.rowThatCannotHold(), "c1"),
            ("an integer column fixed at 2.5", Self.fixedAt(2.5), "x1"),
        ]
        for (name, lp, named) in models {
            #expect(IntegerEnumeration.optimum(of: lp) == nil, "\(name): the enumeration finds a point")
            let full = Presolve.run(lp, mode: .full, options: .init(rules: .milp))
            let milp = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            let reason = Self.infeasibleReason(milp)
            #expect(reason != nil, "\(name): \(milp.outcome)")
            #expect(reason?.contains(named) == true, "\(name): the reason is \(reason ?? "none")")
            #expect(milp.outcome == full.outcome, "\(name): \(milp.outcome), mode .full: \(full.outcome)")
            #expect(milp.reduced == lp && milp.isIdentityMapping, "\(name): an infeasible result reduces nothing")
            #expect(milp.statistics == full.statistics && milp.unboundedColumn == nil, "\(name)")
        }
    }

    /// The row of the specification: a column that improves the objective without bound is
    /// recorded in mode `.reduceMILP` as in mode `.full`: the same column and direction,
    /// for rule 4 (a column without rows, removed and parked) and for P4 (a column no row
    /// keeps from an infinite bound, which stays), integer and continuous.
    @Test func anUnboundedColumnIsRecordedInReduceMILP() {
        let models: [(String, CompiledLP, Bool)] = [
            ("without rows, integer", Self.withoutRows(lower: 0, upper: inf), false),
            ("without rows, continuous", Self.withoutRows(lower: 0, upper: inf, integer: [1, 2]), false),
            ("no row in the way, integer", Self.risesForever(integer: [0, 1, 2]), true),
            ("no row in the way, continuous", Self.risesForever(integer: [1, 2]), true),
        ]
        for (name, lp, stays) in models {
            let full = Presolve.run(lp, mode: .full, options: .init(rules: .milp))
            let milp = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            #expect(milp.unboundedColumn == 0 && milp.unboundedDirection == 1, "\(name): \(String(describing: milp.unboundedColumn)), \(milp.unboundedDirection)")
            #expect(
                milp.unboundedColumn == full.unboundedColumn && milp.unboundedDirection == full.unboundedDirection,
                "\(name): mode .full \(String(describing: full.unboundedColumn)), \(full.unboundedDirection)")
            #expect(milp.outcome == .reduced && full.outcome == .reduced, "\(name): \(milp.outcome), \(full.outcome)")
            #expect(milp.columnOrigin.contains(0) == stays && full.columnOrigin.contains(0) == stays, "\(name): columns \(milp.columnOrigin), mode .full \(full.columnOrigin)")
        }
    }

    /// Reading 6 of the group, what `expandDual` and `expandBasis` do on a result of mode
    /// `.reduceMILP` (neither is changed by the group; MPR-02 will call `expandBasis`):
    ///
    /// - where M1 did not fire (here: the rules without it) the result has the steps of
    ///   mode `.full`, and both functions return what they return for that mode's result,
    ///   bit for bit, on the 50 planted linear programs;
    /// - where M1 fired they still return vectors of the model's shape: a basis with
    ///   `n + m` statuses of which m are basic, m duals. On the planted LPs and MILPs.
    ///
    /// What they return is not then a dual or an optimal basis of the model: the two
    /// failing tests of `ReduceMILPFindingTests` have the case.
    @Test func whatExpandDualAndExpandBasisDoOnAReduceMILPResult() {
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            let shared = Presolve.Options(rules: Self.sharedByBothRemovingModes)
            let full = Presolve.run(lp, mode: .full, options: shared)
            let milp = Presolve.run(lp, mode: .reduceMILP, options: shared)
            let reduced = milp.reduced
            let y = (0..<reduced.m).map { Double($0 % 7) - 3 }
            let x = (0..<reduced.n).map { j in reduced.xl[j].isFinite ? reduced.xl[j] : (reduced.xu[j].isFinite ? reduced.xu[j] : 0) }
            let basis = Basis.allLogical(for: reduced)
            #expect(Self.bits(milp.expandDual(y)) == Self.bits(full.expandDual(y)), "seed \(seed): duals")
            #expect(Self.bits(milp.expandDual(y, objective: false)) == Self.bits(full.expandDual(y, objective: false)), "seed \(seed): a ray")
            #expect(milp.expandBasis(basis) == full.expandBasis(basis), "seed \(seed): basis")
            #expect(milp.expandBasis(basis, duals: y, primal: x) == full.expandBasis(basis, duals: y, primal: x), "seed \(seed): basis with duals and a point")

            for (name, model) in [("LP", lp), ("MILP", Self.plantedMILP(seed).lp)] {
                let pre = Presolve.run(model, mode: .reduceMILP, options: .init(rules: .milp))
                let expanded = pre.expandBasis(Basis.allLogical(for: pre.reduced))
                #expect(expanded.status.count == model.n + model.m && expanded.basic.count == model.m, "seed \(seed), \(name)")
                #expect(expanded.status.filter { $0 == .basic }.count == model.m, "seed \(seed), \(name): basic statuses")
                #expect(pre.expandDual([Double](repeating: 0, count: pre.reduced.m)).count == model.m, "seed \(seed), \(name): duals")
            }
        }
    }
}

// MARK: - PRE-09 finding 5, settled by MPR-01.4

extension PresolveMILPTests {
    /// Author of PRE-09, finding 5. §7.2 (amended 2026-12-12 from the proof): an integer
    /// column is fixed at a whole value; at a stored bound that is not whole the fixing is
    /// wrong for the integer problem (`fix_at_fractional_l_wrong` in
    /// `verification/lean/DominatedColumns.lean`). Before MPR-01.4, with `.integerRounding`
    /// not among the rules, nothing rounded the bound and P4 took it as stored: `min x − y`,
    /// `x + y ≤ 8`, x integer in [0.5, 7.5], y in [0, 3] came out solved at (0.5, 3); 1 is
    /// right. The fixed columns and the forcing rows took a stored bound the same way.
    /// Since MPR-01.4 (`leavingValue`) P4 does not take the column at 0.5 and it stays in
    /// the problem. The test was in `PresolveReviewFindingTests`, failing on purpose, until
    /// that step; step MPR-01.6 moved it here, its assertion unchanged.
    @Test func anIntegerColumnIsNotFixedAtABoundThatIsNotWhole() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [8], c: [1, -1], xl: [0.5, 0], xu: [7.5, 3], integer: [0])
        let rules = Presolve.Options.Rules.all.union(.dominatedColumns).subtracting(.integerRounding)
        let pre = Presolve.run(lp, options: .init(rules: rules))
        let x = pre.expandPrimal([Double](repeating: 0, count: pre.reduced.n))
        #expect(pre.columnOrigin.contains(0) || x[0] == x[0].rounded())
    }
}

// MARK: - PRE-23 (M3 of §7.3): integer rows

extension PresolveMILPTests {
    /// A workspace under `.integerRows` alone that has done nothing yet.
    static func integerRowsWorkspace(_ lp: CompiledLP, mode: Presolve.Mode = .boundsOnly) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: .integerRows))
    }

    // MARK: PRE-23.1: the scale of a row

    /// The row's four examples: 1 for `2x + 4y`, 10 for `0.5x + 1.5y`, `nil` for `x/3 + y`
    /// and for a row with a continuous column (z, column 2).
    @Test func integerScalesAreFound() {
        let lp = denseLP(
            rows: [[2, 4, 0], [0.5, 1.5, 0], [1.0 / 3, 1, 0], [2, 4, 1]], rl: [-inf, -inf, -inf, -inf],
            ru: [7, 7, 7, 7], c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 10, 10], integer: [0, 1])
        let ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerScale(row: 0) == 1)
        #expect(ws.integerScale(row: 1) == 10)
        #expect(ws.integerScale(row: 2) == nil)
        #expect(ws.integerScale(row: 3) == nil)
    }

    /// A coefficient that is integral only within 1e-9 has no scale: `2x + (4 + 1e-10)·y`
    /// is the row of `R7a_near_integral_coefficient` (`verification/lean/IntegerRows.lean`),
    /// on which a rounding loses a point. The row's wording, "integral to 1e-9", gives 1.
    @Test func aCoefficientIntegralOnlyWithinTheToleranceHasNoScale() {
        let lp = denseLP(
            rows: [[2, 4 + 1e-10], [2, 4], [2, 4 - 1e-12]], rl: [-inf, -inf, -inf], ru: [7, 7, 7], c: [0, 0],
            xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerScale(row: 0) == nil)
        #expect(ws.integerScale(row: 1) == 1)
        #expect(ws.integerScale(row: 2) == nil)
    }

    /// What "integral" is tested on: the scaled coefficient as a real number, not its double.
    /// `0.1 · 10 == 1.0` holds in doubles, because the product rounds; the double 0.1 is not
    /// a tenth, and the product is not 1 (its remainder, which a fused multiply-add gives
    /// exactly, is not 0). So `0.1x + 0.3y` has no scale, and neither has 0.07 (whose
    /// product with 100 is not even 7 in doubles). The fractions a double holds exactly,
    /// the halves, quarters, eighths of the row's own example, have one: 1/64 is the
    /// smallest that 10⁶ makes whole.
    @Test func theScaleIsOfTheCoefficientItselfNotOfItsRoundedProduct() {
        #expect(0.1 * 10 == 1.0)
        #expect((-1.0).addingProduct(0.1, 10) != 0)
        #expect(0.07 * 100 != 7.0)
        #expect(0.5 * 10 == 5.0 && (-5.0).addingProduct(0.5, 10) == 0)
        #expect(1.5 * 10 == 15.0 && (-15.0).addingProduct(1.5, 10) == 0)
        let lp = denseLP(
            rows: [[0.1, 0.3], [0.25, 0.75], [0.125, 1], [0.015625, 1], [0.0078125, 1], [0.07, 1], [-0.5, 3]],
            rl: [Double](repeating: -inf, count: 7), ru: [Double](repeating: 7, count: 7), c: [0, 0],
            xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerScale(row: 0) == nil)
        #expect(ws.integerScale(row: 1) == 100)
        #expect(ws.integerScale(row: 2) == 1000)
        #expect(ws.integerScale(row: 3) == 1_000_000)
        #expect(ws.integerScale(row: 4) == nil)          // 1/128 needs 10⁷
        #expect(ws.integerScale(row: 5) == nil)
        #expect(ws.integerScale(row: 6) == 10)
    }

    /// "Active columns" are the columns the workspace still has in the row: a column that
    /// has left is not asked, one that is fixed and still there (mode `.boundsOnly`) is. A
    /// row without an active column has no scale.
    @Test func scalesReadTheColumnsTheWorkspaceStillHas() {
        // Columns x, y (integer), z (continuous, fixed at 3), w (integer).
        let lp = denseLP(
            rows: [[2, 4, 1, 0], [0.5, 0, 0, 2], [0, 0, 0, 0], [0, 0, 1, 0]], rl: [-inf, -inf, -inf, -inf],
            ru: [7, 7, 7, 7], c: [0, 0, 0, 0], xl: [0, 0, 3, 0], xu: [10, 10, 3, 10], integer: [0, 1, 3])
        var ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerScale(row: 0) == nil)          // z is fixed, and still a column of the row
        #expect(ws.integerScale(row: 1) == 10)
        #expect(ws.integerScale(row: 2) == nil)          // no entry at all
        #expect(ws.integerScale(row: 3) == nil)
        ws.deactivate(column: 2)                          // z leaves
        #expect(ws.integerScale(row: 0) == 1)
        #expect(ws.integerScale(row: 3) == nil)          // no active column left
        ws.deactivate(column: 0)                          // x leaves, and its half with it
        #expect(ws.integerScale(row: 1) == 1)
        #expect(ws.integerScale(row: 0) == 1)
    }

    // MARK: PRE-23.2: the divisor of a row

    /// The row's three examples: 2 for `2x + 4y`, 5 for `0.5x + 1.5y` at scale 10, 1 for
    /// `2x + 3y` (`R6_examples`).
    @Test func divisorsAreFound() {
        let lp = denseLP(
            rows: [[2, 4], [0.5, 1.5], [2, 3]], rl: [-inf, -inf, -inf], ru: [7, 7, 7], c: [0, 0],
            xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let ws = Self.integerRowsWorkspace(lp)
        #expect(ws.rowDivisor(row: 0, scale: 1) == 2)
        #expect(ws.rowDivisor(row: 1, scale: 10) == 5)
        #expect(ws.rowDivisor(row: 2, scale: 1) == 1)
    }

    /// The divisor is of the magnitudes, of the active columns, at whatever scale makes
    /// the entries whole: at a scale ten times the smallest it is ten times as large, and
    /// in the row's own units the same (`R3_multiple_divisor`).
    @Test func divisorsAreOfTheMagnitudesOfTheActiveEntries() {
        let lp = denseLP(
            rows: [[-6, 9, 0], [12, 0, 0], [6, -10, 15], [0.5, 1.5, 0], [0, 0, 0]],
            rl: [Double](repeating: -inf, count: 5), ru: [Double](repeating: 7, count: 5), c: [0, 0, 0],
            xl: [0, 0, 0], xu: [10, 10, 10], integer: [0, 1, 2])
        var ws = Self.integerRowsWorkspace(lp)
        #expect(ws.rowDivisor(row: 0, scale: 1) == 3)
        #expect(ws.rowDivisor(row: 1, scale: 1) == 12)
        #expect(ws.rowDivisor(row: 2, scale: 1) == 1)
        #expect(ws.rowDivisor(row: 3, scale: 100) == 50)
        #expect(ws.rowDivisor(row: 4, scale: 1) == nil)        // no entry: nothing to divide by
        ws.deactivate(column: 1)
        #expect(ws.rowDivisor(row: 0, scale: 1) == 6)
        #expect(ws.rowDivisor(row: 2, scale: 1) == 3)
    }

    /// Euclid runs on `Int64`, and a double holds every whole number only below 2⁵³: a
    /// scaled entry of that magnitude or more gives `nil`, and nothing traps. So does an
    /// entry that the scale given does not make whole, and a scale that is not above 0.
    @Test func aRowWhoseScaledEntriesAreNotExactWholeNumbersHasNoDivisor() {
        let large = 9_007_199_254_740_992.0                   // 2⁵³
        let lp = denseLP(
            rows: [[large - 2, 2], [large, 2], [1e300, 2], [1e16, 2], [0.5, 1.5], [0.1, 0.3]],
            rl: [Double](repeating: -inf, count: 6), ru: [Double](repeating: 7, count: 6), c: [0, 0],
            xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let ws = Self.integerRowsWorkspace(lp)
        #expect(ws.rowDivisor(row: 0, scale: 1) == 2)          // 2⁵³ − 2 is still exact
        #expect(ws.rowDivisor(row: 1, scale: 1) == nil)
        #expect(ws.rowDivisor(row: 2, scale: 1) == nil)
        #expect(ws.rowDivisor(row: 3, scale: 1) == nil)
        #expect(ws.rowDivisor(row: 0, scale: 10) == nil)       // the scale takes it beyond 2⁵³
        #expect(ws.rowDivisor(row: 4, scale: 1) == nil)        // a half is not whole
        #expect(ws.rowDivisor(row: 4, scale: 10) == 5)
        #expect(ws.rowDivisor(row: 5, scale: 10) == nil)       // 0.1 · 10 is 1 in doubles only
        for scale in [0.0, -10.0, Double.nan, Double.infinity] {
            #expect(ws.rowDivisor(row: 4, scale: scale) == nil, "scale \(scale)")
        }
    }

    // MARK: PRE-23.3: the rounding

    /// One row `rl ≤ Σ a_j·x_j ≤ ru` over integer columns in [0, 10].
    static func integerRow(_ coefficients: [Double], _ rl: Double, _ ru: Double) -> CompiledLP {
        let n = coefficients.count
        return denseLP(
            rows: [coefficients], rl: [rl], ru: [ru], c: [Double](repeating: 0, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 10, count: n),
            integer: (0..<n).map { Int32($0) })
    }

    /// The bounds of the one row after `integerRows()` on a fresh workspace.
    static func roundedBounds(_ coefficients: [Double], _ rl: Double, _ ru: Double) -> [Double] {
        var ws = integerRowsWorkspace(integerRow(coefficients, rl, ru))
        #expect(ws.integerRows() == nil)
        return [ws.rl[0], ws.ru[0]]
    }

    /// The row's example: `2x + 4y ≤ 7` over integers becomes `≤ 6` (`R3_attained_examples`,
    /// `R6_examples`). One firing, one bound counted, another pass asked for; a second call
    /// finds the row where the rule left it. In the modes: `.boundsOnly` and `.reduceMILP`
    /// round the row, `.full` leaves it.
    @Test func anIntegerRowIsRounded() {
        let lp = Self.integerRow([2, 4], -inf, 7)
        var ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerRows() == nil)
        #expect(ws.rl == [-inf] && ws.ru == [6])
        #expect(ws.changed)
        #expect(ws.statistics.fired(.integerRows) == 1 && ws.statistics.boundsTightened == 1)
        #expect(ws.steps.isEmpty && ws.xl == [0, 0] && ws.xu == [10, 10])
        ws.changed = false
        #expect(ws.integerRows() == nil)
        #expect(ws.ru == [6] && !ws.changed && ws.statistics.fired(.integerRows) == 1)

        for mode in [Presolve.Mode.boundsOnly, .reduceMILP] {
            let pre = Presolve.run(lp, mode: mode, options: .init(rules: .integerRows))
            #expect(pre.outcome == .reduced && pre.reduced.ru == [6] && pre.reduced.rl == [-inf], "mode \(mode)")
            #expect(pre.statistics.fired(.integerRows) == 1 && pre.isIdentityMapping, "mode \(mode)")
        }
        let full = Presolve.run(lp, mode: .full, options: .init(rules: .integerRows))
        #expect(full.reduced.ru == [7] && full.statistics.fired(.integerRows) == 0)
    }

    /// Without `.integerRows` among the rules nothing changes; the member alone is enough.
    @Test func integerRowsAreGatedByTheirRule() {
        let lp = Self.integerRow([2, 4], -inf, 7)
        for rules in [Rules.all.subtracting(.integerRows), Rules.v01, []] {
            var ws = Self.workspace(lp, rules: rules)
            #expect(ws.integerRows() == nil)
            #expect(ws.ru == [7] && !ws.changed && ws.statistics.fired(.integerRows) == 0)
            // (The other rules may free the row; what is asked is that M3 did not fire.)
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules))
            #expect(pre.statistics.fired(.integerRows) == 0)
        }
        var only = Self.workspace(lp, rules: .integerRows)
        #expect(only.integerRows() == nil)
        #expect(only.ru == [6])
    }

    /// Both sides are rounded inward, each for itself; a side at its infinity stays there,
    /// and a side at a multiple already is not written. In the row's own units: g = 1/2 for
    /// `0.5x + 1.5y` (`R3_attained_examples`: 7.3 becomes 7).
    @Test func bothSidesOfARowAreRounded() {
        #expect(Self.roundedBounds([2, 4], 3, 7) == [4, 6])
        #expect(Self.roundedBounds([2, 4], 3, inf) == [4, inf])
        #expect(Self.roundedBounds([2, 4], -7, inf) == [-6, inf])
        #expect(Self.roundedBounds([2, 4], -inf, -7) == [-inf, -8])
        #expect(Self.roundedBounds([0.5, 1.5], 0.2, 7.3) == [0.5, 7])
        #expect(Self.roundedBounds([2, 3], 2.5, 7.5) == [3, 7])
        #expect(Self.roundedBounds([6, -9, 15], -inf, 10) == [-inf, 9])
        // A range row counts both ends in one firing.
        var ws = Self.integerRowsWorkspace(Self.integerRow([2, 4], 3, 7))
        #expect(ws.integerRows() == nil)
        #expect(ws.statistics.fired(.integerRows) == 1 && ws.statistics.boundsTightened == 2)
        // At multiples already, or free: no firing, no other pass.
        for (rl, ru) in [(4.0, 6.0), (-inf, inf), (-inf, 6.0)] {
            var still = Self.integerRowsWorkspace(Self.integerRow([2, 4], rl, ru))
            #expect(still.integerRows() == nil)
            #expect(still.rl == [rl] && still.ru == [ru] && !still.changed, "\(rl), \(ru)")
            #expect(still.statistics.fired(.integerRows) == 0)
        }
        // A quotient of 2⁵³ or more is not known to the unit: the side is left alone.
        #expect(Self.roundedBounds([2, 4], -inf, 3e16) == [-inf, 3e16])
        #expect(Self.roundedBounds([2, 4], -inf, 1e15 + 1) == [-inf, 1e15])
    }

    /// The snap of 1e-9 on the quotient reads a bound just below a multiple as that
    /// multiple, which lies outside the bound as given (`R5b_example`: with g = 10⁶ and
    /// ru = 2999999.9995 the formula gives 3000000). The rule writes an end only where it is
    /// tighter, so such a row keeps its bound (`R5b_min_keeps`); and an end is written only
    /// where it moves by more than a thousandth of g.
    @Test func theSnapNeverLoosensARow() {
        #expect(Self.roundedBounds([1e6, 2e6], -inf, 2999999.9995) == [-inf, 2999999.9995])
        #expect(Self.roundedBounds([1e6, 2e6], 2000000.0005, inf) == [2000000.0005, inf])
        #expect(Self.roundedBounds([1e6, 2e6], -inf, 2999999) == [-inf, 2e6])
        #expect(Self.roundedBounds([1e6, 2e6], 2000001, inf) == [3e6, inf])
        #expect(Self.roundedBounds([2, 4], -inf, 6.001) == [-inf, 6.001])
        #expect(Self.roundedBounds([2, 4], -inf, 6.01) == [-inf, 6])
        // A side inside the snap of a multiple, the other rounded to that multiple: the
        // rounded end stops at the side as given, and the row's bounds do not cross.
        let below = 6 - 1e-10
        #expect(Self.roundedBounds([2, 4], 5, below) == [below, below])
        let above = 6 + 1e-10
        #expect(Self.roundedBounds([2, 4], above, 7) == [above, above])
    }

    /// The bound that is rounded is the shifted one (`R7c_shift`, `R7c_example`): in
    /// `2x + 4y + w ≤ 7.5` with the continuous w fixed at 0.5, a mode that removes has
    /// taken w out (7.5 − 0.5 = 7) and the row over x and y is rounded to 6, which is 6.5
    /// with w put back; 7.5 itself is not rounded to 6. In mode `.boundsOnly` w stays a
    /// column of the row, and the row is left alone. An integer column fixed at 1 likewise:
    /// `2x + 4y + 3v ≤ 10` is `2x + 4y ≤ 7`, then `≤ 6`, once v has left, and with v in
    /// the row its divisor is 1 and 10 stays.
    @Test func theShiftedBoundIsWhatIsRounded() {
        let rules: Rules = [.integerRows, .fixedColumns]
        let continuous = denseLP(
            rows: [[2, 4, 1]], rl: [-inf], ru: [7.5], c: [0, 0, 0], xl: [0, 0, 0.5], xu: [10, 10, 0.5],
            integer: [0, 1])
        let removed = Presolve.run(continuous, mode: .reduceMILP, options: .init(rules: rules))
        #expect(removed.outcome == .reduced && removed.reduced.n == 2 && removed.reduced.ru == [6])
        #expect(removed.expandPrimal([1, 1]) == [1, 1, 0.5])
        let kept = Presolve.run(continuous, mode: .boundsOnly, options: .init(rules: rules))
        #expect(kept.reduced.ru == [7.5] && kept.statistics.fired(.integerRows) == 0)

        let integer = denseLP(
            rows: [[2, 4, 3]], rl: [-inf], ru: [10], c: [0, 0, 0], xl: [0, 0, 1], xu: [10, 10, 1],
            integer: [0, 1, 2])
        let without = Presolve.run(integer, mode: .reduceMILP, options: .init(rules: rules))
        #expect(without.reduced.n == 2 && without.reduced.ru == [6])
        let with = Presolve.run(integer, mode: .boundsOnly, options: .init(rules: rules))
        #expect(with.reduced.ru == [10] && with.statistics.fired(.integerRows) == 0)
    }

    // MARK: PRE-23.4: a row that cannot hold, and the rows the rule leaves alone

    /// The reason `integerRows()` gives for the one row `rl ≤ Σ a_j·x_j ≤ ru`, and the
    /// bounds it leaves.
    static func integerRowVerdict(_ coefficients: [Double], _ rl: Double, _ ru: Double) -> (reason: String?, bounds: [Double]) {
        var ws = integerRowsWorkspace(integerRow(coefficients, rl, ru))
        let reason = ws.integerRows()
        #expect(ws.statistics.fired(.integerRows) == 0 || reason == nil)     // a verdict is not a firing
        return (reason, [ws.rl[0], ws.ru[0]])
    }

    /// The row's example, `2x + 4y = 7` (`R4_example`): the rounded bounds are 8 and 6,
    /// no multiple of 2 lies between 7 and 7, and the run is infeasible, in the two modes
    /// the rule runs in. The reason names the row. Not in mode `.full`, and not without the
    /// rule.
    @Test func anIntegerRowThatCannotHoldIsInfeasible() {
        let verdict = Self.integerRowVerdict([2, 4], 7, 7)
        #expect(verdict.reason != nil)
        #expect(verdict.reason?.contains("row c1 cannot hold") == true)
        #expect(verdict.bounds == [7, 7])
        let lp = Self.integerRow([2, 4], 7, 7)
        for mode in [Presolve.Mode.boundsOnly, .reduceMILP] {
            let pre = Presolve.run(lp, mode: mode, options: .init(rules: .integerRows))
            #expect(Self.infeasibleReason(pre)?.contains("integer rows") == true, "mode \(mode)")
        }
        #expect(Self.infeasibleReason(Presolve.run(lp, mode: .full, options: .init(rules: .integerRows))) == nil)
        #expect(Self.infeasibleReason(Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .v01))) == nil)

        // A range without a multiple, in the row's own units too.
        #expect(Self.integerRowVerdict([2, 4], 4.5, 5.5).reason != nil)
        #expect(Self.integerRowVerdict([2, 4], 6.5, 7).reason != nil)
        #expect(Self.integerRowVerdict([0.5, 1.5], 7.25, 7.25).reason != nil)
        #expect(Self.integerRowVerdict([2, 3], 6.5, 6.75).reason != nil)
        // A multiple between the bounds, or at one: no verdict.
        #expect(Self.integerRowVerdict([2, 4], 6, 6).reason == nil)
        #expect(Self.integerRowVerdict([0.5, 1.5], 7.5, 7.5).reason == nil)
        #expect(Self.integerRowVerdict([2, 4], 5.5, 6.5).reason == nil)
        #expect(Self.integerRowVerdict([2, 4], 5.5, 6.5).bounds == [6, 6])
        // With the snap the claim is still sound (`R4_infeasible_tolerance`), and a bound
        // inside the snap of a multiple is that multiple: no verdict, and the row stays.
        let near = 6 + 1e-10
        #expect(Self.integerRowVerdict([2, 4], near, near).reason == nil)
        #expect(Self.integerRowVerdict([2, 4], near, near).bounds == [near, near])
        // One side alone never crosses.
        #expect(Self.integerRowVerdict([2, 4], 7, inf).reason == nil)

        // On the shifted bounds: `2x + 4y + w = 7.5` with w fixed at 0.5 is `2x + 4y = 7`
        // once w has left.
        let shifted = denseLP(
            rows: [[2, 4, 1]], rl: [7.5], ru: [7.5], c: [0, 0, 0], xl: [0, 0, 0.5], xu: [10, 10, 0.5],
            integer: [0, 1])
        let rules: Rules = [.integerRows, .fixedColumns]
        #expect(Self.infeasibleReason(Presolve.run(shifted, mode: .reduceMILP, options: .init(rules: rules))) != nil)
        #expect(Self.infeasibleReason(Presolve.run(shifted, mode: .boundsOnly, options: .init(rules: rules))) == nil)
    }

    /// A row with a continuous active column is left alone: `2x + 4y + z ≤ 7` holds at
    /// (1, 1, 1), which `≤ 6` cuts off (`R7b_continuous_column`), and `2x + 4y + z = 7`
    /// is not infeasible. "Active" is every column the workspace still has with a stored
    /// entry in the row: a continuous column whose stored entry is 0 keeps the row from the
    /// rule too.
    @Test func rowsWithAContinuousColumnAreLeftAlone() {
        let lp = denseLP(
            rows: [[2, 4, 1], [2, 4, 0], [2, 4, 1], [2, 4, -0.5]], rl: [-inf, -inf, 7, 3], ru: [7, 7, 7, 7],
            c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 10, 10], integer: [0, 1])
        var ws = Self.integerRowsWorkspace(lp)
        #expect(ws.integerRows() == nil)
        #expect(ws.rl == [-inf, -inf, 7, 3] && ws.ru == [7, 6, 7, 7])
        #expect(ws.statistics.fired(.integerRows) == 1)
        for mode in [Presolve.Mode.boundsOnly, .reduceMILP] {
            let pre = Presolve.run(lp, mode: mode, options: .init(rules: .integerRows))
            #expect(pre.outcome == .reduced && pre.reduced.ru == [7, 6, 7, 7] && pre.reduced.rl == [-inf, -inf, 7, 3], "mode \(mode)")
        }

        // A stored entry of 0 in a continuous column (the matrix is built entry by entry:
        // `fromTriplets` keeps zeros out).
        let a = SparseCSC(rows: 1, cols: 3, colStart: [0, 1, 2, 3], rowIndex: [0, 0, 0], values: [2, 4, 0])
        let zero = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 10, 10], rl: [-inf], ru: [7], integerColumns: [0, 1])
        #expect(zero.aT.values.count == 3)
        var stored = Self.integerRowsWorkspace(zero)
        #expect(stored.integerScale(row: 0) == nil)
        #expect(stored.integerRows() == nil)
        #expect(stored.ru == [7] && stored.statistics.fired(.integerRows) == 0)
        // The same entry in an integer column changes nothing: the divisor is of 2 and 4.
        let whole = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 10, 10], rl: [-inf], ru: [7], integerColumns: [0, 1, 2])
        var all = Self.integerRowsWorkspace(whole)
        #expect(all.integerRows() == nil)
        #expect(all.ru == [6])
    }

    // MARK: PRE-23.4b: the snap is the feasibility tolerance in the row's own units

    /// The default rules with M3 named: the member joins `.all` in PRE-23.5.
    static let withM3 = Rules.all.union(.integerRows)

    /// A bound that lies off a multiple of g by no more than the feasibility tolerance
    /// (1e-7 by default) is read as that multiple: a point there is one the search admits,
    /// and the rule neither cuts it off nor calls the model infeasible. With the snap of
    /// row PRE-23.3 as written (1e-9 on the quotient alone) the first model, an integer x in
    /// [2, 3] under `x ≥ 3 + 1.6e-9`, came out infeasible (the row was rounded to `x ≥ 4`)
    /// and the second, `0.5x + 1.5y ≤ 7 − 8e-10`, lost the three points at 7.
    @Test func aBoundWithinTheFeasibilityToleranceOfAMultipleIsThatMultiple() {
        let single = denseLP(rows: [[1]], rl: [3 + 1.6e-9], ru: [inf], c: [1], xl: [2], xu: [3], integer: [0])
        let pre = Presolve.run(single, mode: .boundsOnly, options: .init(rules: Self.withM3))
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        #expect(pre.reduced.xl == [3] && pre.reduced.xu == [3])
        #expect(Self.roundedBounds([1], 3 + 1.6e-9, inf) == [3 + 1.6e-9, inf])

        let lp = denseLP(
            rows: [[0.5, 1.5]], rl: [-inf], ru: [7 - 8e-10], c: [0, 0], xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let rounded = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
        let before = IntegerEnumeration.feasiblePoints(of: lp)
        let after = IntegerEnumeration.feasiblePoints(of: rounded.reduced)
        #expect(before?.count == 40 && after?.count == 40, "\(before?.count ?? -1) points before, \(after?.count ?? -1) after")
        #expect(rounded.reduced.ru == [7 - 8e-10])

        // An equation 1e-8 off a multiple is not infeasible, and stays as it is.
        let near = 6 + 1e-8
        #expect(Self.integerRowVerdict([2, 4], near, near).reason == nil)
        #expect(Self.integerRowVerdict([2, 4], near, near).bounds == [near, near])
        #expect(Self.roundedBounds([2, 4], -inf, 6 - 1e-8) == [-inf, 6 - 1e-8])
        #expect(Self.roundedBounds([2, 4], 6 + 1e-8, inf) == [6 + 1e-8, inf])
    }

    /// Beyond the tolerance the rule is what it was: the row's own examples (`2x + 4y ≤ 7`
    /// becomes `≤ 6`, `2x + 4y = 7` is infeasible), a row 1e-6 off a multiple (ten
    /// tolerances) is rounded a whole step or is infeasible, and for a large g, where the
    /// tolerance in the row's units is below 1e-9 of g, the snap is the row's 1e-9.
    @Test func aBoundBeyondTheToleranceIsRoundedAsBefore() {
        #expect(Self.roundedBounds([2, 4], -inf, 7) == [-inf, 6])
        #expect(Self.integerRowVerdict([2, 4], 7, 7).reason != nil)
        #expect(Self.integerRowVerdict([2, 4], 6 + 1e-6, 6 + 1e-6).reason != nil)
        let off = Self.integerRow([2, 4], 6 + 1e-6, 6 + 1e-6)
        #expect(Self.infeasibleReason(Presolve.run(off, mode: .boundsOnly, options: .init(rules: Self.withM3))) != nil)
        #expect(Self.roundedBounds([2, 4], -inf, 6 - 1e-6) == [-inf, 4])
        // Was [-inf, 6.5] until 2026-12-24: 7 − 1e-6 is read as 7 in the search and in CP-SAT (HiGHS 1.16.1: 6.5 with
        // its presolve, 7 without), and is left as it is here.
        #expect(Self.roundedBounds([0.5, 1.5], -inf, 7 - 1e-6) == [-inf, 7 - 1e-6])
        #expect(Self.roundedBounds([0.5, 1.5], -inf, 7 - 2e-6) == [-inf, 6.5])
        #expect(Self.roundedBounds([1e6, 2e6], -inf, 2999999.9995) == [-inf, 2999999.9995])
        #expect(Self.roundedBounds([1e6, 2e6], -inf, 2999999.5) == [-inf, 2e6])
    }

    /// Where the tolerance is a whole step of the row or more (tolerance / g ≥ 1) every
    /// bound is within the tolerance of a multiple on both sides, and the rule leaves the
    /// row alone: no end is written and no verdict is given. g = 1/64 under a tolerance of
    /// 0.02; under the default tolerance the same row is rounded.
    @Test func aRowWhoseStepIsWithinTheToleranceIsLeftAlone() {
        var loose = Tolerances()
        loose.primalFeasibility = 0.02
        let lp = Self.integerRow([0.015625, 0.03125], 0.02, 7.02)
        var ws = PresolveWorkspace(lp, tolerances: loose, mode: .boundsOnly, options: .init(rules: .integerRows))
        #expect(ws.integerRows() == nil)
        #expect(ws.rl == [0.02] && ws.ru == [7.02] && ws.statistics.fired(.integerRows) == 0)
        let equation = Self.integerRow([0.015625, 0.03125], 0.02, 0.02)
        var judged = PresolveWorkspace(equation, tolerances: loose, mode: .boundsOnly, options: .init(rules: .integerRows))
        #expect(judged.integerRows() == nil)
        // The control, under the default tolerance: 0.02 · 64 = 1.28 and 7.02 · 64 = 449.28.
        #expect(Self.roundedBounds([0.015625, 0.03125], 0.02, 7.02) == [0.03125, 7.015625])
        #expect(Self.integerRowVerdict([0.015625, 0.03125], 0.02, 0.02).reason != nil)
    }

    // MARK: PRE-23.5: the member joins `.all`; validity by enumeration

    /// `.integerRows` is among the default rules and those of mode `.reduceMILP`: a default
    /// run of the two modes the rule runs in rounds `2x + 4y ≤ 7` (max x + y), and the
    /// default presolve of mode `.full` does what it did.
    @Test func integerRowsAreAmongTheDefaultRules() {
        #expect(Rules.all.contains(.integerRows))
        #expect(Rules.milp.contains(.integerRows))
        #expect(Presolve.Options().rules.contains(.integerRows))
        #expect(!Rules.v01.contains(.integerRows))
        let lp = denseLP(rows: [[2, 4]], rl: [-inf], ru: [7], c: [-1, -1], xl: [0, 0], xu: [10, 10], integer: [0, 1])
        let bounds = Presolve.run(lp, mode: .boundsOnly)
        #expect(bounds.statistics.fired(.integerRows) == 1)
        #expect(bounds.outcome == .reduced && bounds.reduced.ru == [6])
        let reduce = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(reduce.statistics.fired(.integerRows) == 1)
        #expect(Presolve.run(lp).statistics.fired(.integerRows) == 0)
    }

    /// `lp` with its first row tripled and 1 added to the bound: `3·(a·x) ≤ 3·ru + 1`. Over
    /// integers that is `a·x ≤ ru + 1/3`, the row as it was, so the model has the points it
    /// had; the row's divisor is 3 or a multiple, and its bound is no multiple of 3.
    static func plantedIntegerRow(_ lp: CompiledLP) -> CompiledLP {
        var values = lp.a.values
        for p in values.indices where lp.a.rowIndex[p] == 0 { values[p] *= 3 }
        var ru = lp.ru
        ru[0] = 3 * ru[0] + 1
        let a = SparseCSC(
            rows: lp.a.rows, cols: lp.a.cols, colStart: lp.a.colStart, rowIndex: lp.a.rowIndex, values: values)
        return CompiledLP(
            a: a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: ru,
            integerColumns: lp.integerColumns)
    }

    /// Row PRE-23.5: the root presolve with M3 keeps every integer point. On the models
    /// and seeds of `tighteningKeepsEveryIntegerPoint` (`randomMILP`, integral data), under
    /// the rules of that test (the default rules and M1 less P4, which keeps an optimum and
    /// not every point): the feasible points of the presolved model, by enumeration, are
    /// those of the model as given. The same run without `.integerRows` is the comparison:
    /// the test counts the models on which the two runs differ, and fails when there is
    /// none, since a rule that never fires keeps every point. Each model is also run with a
    /// planted row (`plantedIntegerRow`), on which the rule has something to round. The
    /// count over all 200 models of the family is taken without enumeration.
    @Test func integerRowsKeepEveryIntegerPoint() {
        let on = Self.withM1.subtracting(.dominatedColumns)
        let off = on.subtracting(.integerRows)
        func run(_ lp: CompiledLP, _ rules: Rules) -> Presolve {
            Presolve.run(lp, mode: .boundsOnly, options: .init(rules: rules))
        }
        func differ(_ a: Presolve, _ b: Presolve) -> Bool {
            a.outcome != b.outcome || a.reduced.rl != b.reduced.rl || a.reduced.ru != b.reduced.ru
                || a.reduced.xl != b.reduced.xl || a.reduced.xu != b.reduced.xu
        }
        var failed = 0
        var total = 0
        var changed = 0
        var firedOn = 0
        var plantedFired = 0
        for seed in 0..<UInt64(Self.tighteningCount) {
            let lp = Self.tighteningInstance(seed)
            guard let before = IntegerEnumeration.feasiblePoints(of: lp) else {
                Issue.record("seed \(seed): no list for the model as given")
                failed += 1
                continue
            }
            total += before.count
            let with = run(lp, on)
            let without = run(lp, off)
            let planted = run(Self.plantedIntegerRow(lp), on)
            for (name, pre) in [("with M3", with), ("the planted row, with M3", planted)] {
                guard pre.outcome == .reduced, let after = IntegerEnumeration.feasiblePoints(of: pre.reduced) else {
                    Issue.record("seed \(seed), \(name): outcome \(pre.outcome), or no list")
                    failed += 1
                    continue
                }
                if after != before {
                    Issue.record("seed \(seed), \(name): \(before.count) points before, \(after.count) after")
                    failed += 1
                }
            }
            if with.statistics.fired(.integerRows) > 0 { firedOn += 1 }
            if planted.statistics.fired(.integerRows) > 0 { plantedFired += 1 }
            if differ(with, without) {
                changed += 1
                // The comparison: the run without the rule keeps the points too.
                if without.outcome != .reduced || IntegerEnumeration.feasiblePoints(of: without.reduced) != before {
                    Issue.record("seed \(seed), without M3: the points are not those of the model")
                    failed += 1
                }
            }
        }
        // All 200 models of the family, without enumeration: on how many the rule changes
        // the presolved model.
        var changedOf200 = 0
        var firedOf200 = 0
        var endsOf200 = 0
        for seed in 0..<UInt64(200) {
            let lp = Self.tighteningInstance(seed)
            let with = run(lp, on)
            let without = run(lp, off)
            if differ(with, without) { changedOf200 += 1 }
            if with.statistics.fired(.integerRows) > 0 { firedOf200 += 1 }
            endsOf200 += with.statistics.boundsTightened - without.statistics.boundsTightened
        }
        print(
            "PRE-23.5 integerRowsKeepEveryIntegerPoint: \(Self.tighteningCount) instances enumerated, \(failed) failed,",
            "\(total) feasible points in all, M3 changed the presolved model on \(changed) and fired on \(firedOn),",
            "on \(plantedFired) with the planted row; of the family's 200 models M3 changed \(changedOf200)",
            "and fired on \(firedOf200) (bounds counted with M3 less without: \(endsOf200))")
        #expect(failed == 0)
        #expect(changed > 0, "M3 changed none of the \(Self.tighteningCount) models enumerated: the test proves nothing")
        #expect(changedOf200 > 0, "M3 changed none of the 200 models")
        #expect(plantedFired > 0, "M3 fired on no planted row")
    }
}
