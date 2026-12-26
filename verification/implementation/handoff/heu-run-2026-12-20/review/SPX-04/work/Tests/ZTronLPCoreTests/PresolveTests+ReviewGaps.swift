// Tests added after the reviews of the presolve groups, all passing: the test gaps the
// reviews found, closed (each test is green on the code and red on the mutant its comment
// names); what an author noticed and is shown as it is; and the tests of findings that were
// settled since. Open findings are in PresolveReviewFindingTests.swift, failing on purpose.
// Reports and runs: verification/implementation/handoff/review-pre08-group/,
// review-pre09-group/, review-pre10/.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore

extension PresolveTests {
    private static func pow2(_ k: Int) -> Double { Double(sign: .plus, exponent: k, significand: 1) }

    /// Row (b) of `theSumsOwnRoundingCountsInTheForcingTest` with a fixed column f (0.1 at
    /// 10·2ᵏ: the product is 2ᵏ, its remainder goes into `ruRounding`) and a column q with the
    /// coefficient s, in [0, 1]; after `fixedColumns()`.
    private static func roundedBoundWorkspace(k: Int, s: Double) -> PresolveWorkspace {
        let v = 10.0 * pow2(k)
        let lp = denseLP(
            rows: [[0x1p49, 0x1.0000000000001p-10, 0x1.0000000000001p-5, -(0x1p-5 + 0x1p-10), 0.1, s]],
            rl: [-inf], ru: [0x1p49 + pow2(k)], c: [0, 0, 0, 0, 0, 0], xl: [1, 1, 1, 0, v, 0], xu: [2, 2, 2, 1, v, 1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: [.fixedColumns, .forcingRows]))
        _ = ws.fixedColumns()
        return ws
    }

    /// The row of `theDistanceAndTheRoundingOfTheBoundAreJudgedTogether` with the coefficient
    /// s on its last column; after `fixedColumns()`.
    private static func reachWorkspace(s: Double) -> PresolveWorkspace {
        let lp = denseLP(
            rows: [[1, 0.1, 0.2, s]], rl: [-inf], ru: [0.3], c: [0, 1, 1, 1], xl: [0x1p-56, 1, 1, 0], xu: [0x1p-56, 5, 5, 1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        _ = ws.fixedColumns()
        return ws
    }

    /// Closing review of PRE-08, finding 4, mutant M4a (the gap known since 2026-12-03): "E
    /// not rounded up" — `forcingBoundRounding` returning the plain sum of its two parts.
    /// The substitution of f leaves ru = 2⁴⁹ and its remainder 2⁻⁵⁴ in `ruRounding`; the
    /// sum's allowance is 2⁻⁵⁷(1 + 2⁻⁵) to two units. Their exact sum is 0x1.21p-54 + 2⁻¹⁰⁸,
    /// which rounds down to 0x1.21p-54, and s is chosen so that ρ = fl(1e-10·s) is that
    /// double: E must be the next double up, above ρ, and the row is not forcing.
    @Test func theTwoPartsOfEAreAddedRoundedUp() {
        let s = 0x1.5070b632p-21
        #expect(1e-10 * s == 0x1.21p-54)
        let ws = Self.roundedBoundWorkspace(k: 0, s: s)
        #expect(ws.ru == [0x1p49] && ws.ruRounding == [0x1p-54])
        #expect(ws.activity.minFinite == [0x1p49] && ws.activity.minFiniteLow == [0])
        #expect(ws.activity.minFiniteError == [0x1.0800000000002p-57])
        #expect(ws.forcingAllowances(row: 0, atMinimum: true).range == 0x1.21p-54)
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: true) == 0x1.2100000000001p-54)
        #expect(ws.forcingSide(row: 0) == nil)
    }

    /// Finding 4, mutant M4b: "|d| + E not rounded up" — `isRounding` taking `reach` as the
    /// plain sum. |d| = 2⁻⁵⁵ (the low part), E = 2⁻⁵⁶ (`ruRounding`), and ρ = fl(1e-10·s) is
    /// their sum 0x1.8p-55. The rule takes the sum one double up: not forcing. Three doubles
    /// further up in s it is.
    @Test func theDistanceAndWhatIsNotSeenOfItAreAddedRoundedUp() {
        let s = 0x1.bf08ebp-22
        #expect(1e-10 * s == 0x1.8p-55)
        let ws = Self.reachWorkspace(s: s)
        #expect(ws.ruRounding == [0x1p-56] && ws.activity.minFiniteError == [0])
        #expect((ws.activity.minFinite[0] - ws.ru[0]) + ws.activity.minFiniteLow[0] == 0x1p-55)
        #expect(ws.forcingAllowances(row: 0, atMinimum: true).range == 0x1.8p-55)
        #expect(ws.forcingSide(row: 0) == nil)
        #expect(Self.reachWorkspace(s: s.nextUp.nextUp.nextUp).forcingSide(row: 0) == .upper)
    }

    /// Finding 4, mutant M16: "the lower side reads `ruRounding`" in `forcingBoundRounding`.
    /// The mirror of the first row of `aBoundRoundedBySubstitutionForcesNothingBelowItsRounding`:
    /// `3z + x + 1e-18·w ≥ 0.1 + 0.2`, z fixed at 0.1, x and w in [−1, 0]. rl is left 0 with
    /// 2⁻⁵⁵ of rounding, ru is +∞ and has none; U = 0 meets rl, and the row is not forcing.
    @Test func theLowerSideReadsTheRoundingOfTheLowerBound() {
        let lp = denseLP(
            rows: [[3, 1, 1e-18]], rl: [0.1 + 0.2], ru: [inf], c: [0, 0, 1], xl: [0.1, -1, -1], xu: [0.1, 0, 0])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        #expect(ws.fixedColumns() == nil && ws.rl == [0] && ws.maxActivity(row: 0) == 0)
        #expect(ws.rlRounding == [0x1p-55] && ws.ruRounding == [0])
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: false) == 0x1p-55)
        #expect(ws.forcingSide(row: 0) == nil)
    }

    /// Finding 4, mutants M30a ("ρ without max(1, |b_j|)": the smallest |a_ij| alone) and
    /// M29a ("σ from the contributions alone": the row bound left out).
    /// `x + y ≤ 2000 + 1e-9` with x and y in [1000, 2000]: the slack 1e-9 is within
    /// σ = 1e-12·(2000 + 1e-9) and within ρ = 1e-10·1·1000 = 1e-7 (1e-10 of the bound each
    /// column is fixed at), and above 1e-10·1.
    @Test func theRangeIsRelativeToTheBoundAColumnIsFixedAt() {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [2000 + 1e-9], c: [1, 1], xl: [1000, 1000], xu: [2000, 2000])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(allowed.range == 1e-10 * 1000 && allowed.rounding == 1e-12 * (2000 + 1e-9))
        #expect(ws.forcingSide(row: 0) == .upper)
    }

    /// Finding 4, mutants M29b ("σ from the row bound alone": the contributions left out) and
    /// M30a. `x − y ≤ 1e-9` with x in [1000, 2000] and y in [0, 1000]: L = 0, the terms
    /// cancel, and the slack 1e-9 is 5e-13 of the 2000 the row sums (σ = 2e-9; 1e-12·|ru| is
    /// 1e-21).
    @Test func theRoundingOfARowWhoseTermsCancelIsMeasuredByTheTerms() {
        let lp = denseLP(rows: [[1, -1]], rl: [-inf], ru: [1e-9], c: [1, -1], xl: [1000, 0], xu: [2000, 1000])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(ws.minActivity(row: 0) == 0 && allowed.rounding == 1e-12 * 2000 && allowed.range == 1e-10 * 1000)
        #expect(ws.forcingSide(row: 0) == .upper)
    }

    /// Finding 4, mutant M21: "(entries) for (entries + 1)" in the threshold of
    /// `singletonClaim`. c = 1 and one entry with a·y = 1 − 3·2⁻⁵²: the reduced cost is
    /// 3·2⁻⁵² exactly; the threshold 2·ulp(1)·(2 − 3·2⁻⁵²) = 8.9e-16 is above it, and
    /// 1·ulp(1)·(…) = 4.4e-16 would be below.
    @Test func theClaimCountsTheCostAmongTheTermsOfItsSum() {
        let one = Presolve.identity(denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [1], xl: [0], xu: [1]))
        let claim = one.singletonClaim(column: 0, tightenedLower: true, tightenedUpper: true, y: [1 - 3 * 0x1p-52])
        #expect(claim.reducedCost == 3 * 0x1p-52 && !claim.lower && !claim.upper)
    }

    // MARK: Noticed while group PRE-09 was built (dominated columns): shown as they are

    /// Author of PRE-09, finding 2, shown as it is: the pass asks P4 before the empty
    /// columns (§7.4), so a column in no row that passes P4's test is P4's and not rule 4's.
    /// `min x + 2y` with `x ≤ 5` as a row and x, y in [0, 9]: the singleton row goes, both
    /// columns are then in no row. With P4 they are two firings of P4 and the run has used
    /// a rule beyond v0.1; without it they are two firings of rule 4 and it has not. The
    /// point is the same. Which rule should have them is the owner's choice (the other
    /// reading, P4 leaving a column in no row to rule 4, is not built).
    @Test func demonstration_aColumnInNoRowThatIsDominatedIsTakenByP4() {
        let lp = denseLP(rows: [[1, 0]], rl: [-inf], ru: [5], c: [1, 2], xl: [0, 0], xu: [9, 9])
        let with = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.dominatedColumns)))
        #expect(with.statistics.fired(.emptyColumns) == 0 && with.statistics.fired(.dominatedColumns) == 2)
        #expect(with.usedRulesBeyondV01)
        let without = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.subtracting(.dominatedColumns)))
        #expect(without.statistics.fired(.emptyColumns) == 2 && without.statistics.fired(.dominatedColumns) == 0)
        #expect(!without.usedRulesBeyondV01)
        #expect(with.outcome == .solved && without.outcome == .solved)
        #expect(with.expandPrimal([]) == [0, 0] && without.expandPrimal([]) == [0, 0])
    }

    /// Author of PRE-09, finding 6, shown as it is: the open note "for the MILP presolve"
    /// (a status at a bound that integer rounding moved) is reached through P4 as well.
    /// `min x − y`, `2x ≥ 3`, `x + y ≤ 8`, x integer in [0, 7], y in [0, 3]: the singleton
    /// row makes x ≥ 1.5, P4 rounds it to 2 and fixes x there. The point is (2, 3) and the
    /// first row is at 4, above its bound 3; the basis that comes back has x basic and that
    /// row's logical nonbasic, which names the bound 3. No basis of the relaxation has this
    /// point (x and the row are both strictly inside what the problem as given asks, and
    /// the second row is too): what status such a column takes is the decision of the group
    /// that first removes rows on a MILP (§7.7).
    @Test func demonstration_aBoundThatRoundingMovedLeavesARowNonbasicOffItsBound() {
        let lp = denseLP(
            rows: [[2, 0], [1, 1]], rl: [3, -inf], ru: [inf, 8], c: [1, -1], xl: [0, 0], xu: [7, 3], integer: [0])
        let pre = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.dominatedColumns)))
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [2, 3])
        let basis = pre.expandBasis(Basis(status: [], basic: []))
        #expect(basis.status[0] == .basic && basis.status[1] == .atUpper)
        #expect(basis.status[2] != .basic && basis.status[3] == .basic)
    }

    // MARK: The step review of PRE-10.1 (what a slack is): changes the row's test did not notice

    private static func slackGapWorkspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
    }

    /// One column in one row `0 ≤ x ≤ 5` with coefficient 1, cost `cost`, bounds `[xl, xu]`.
    private static func oneSlackColumn(cost: Double, xl: Double = 0, xu: Double = 1) -> CompiledLP {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [1])
        return CompiledLP(a: a, c: [cost], xl: [xl], xu: [xu], rl: [0], ru: [5])
    }

    /// Step review of PRE-10.1, mutant M1 (a tolerance on the cost, `abs(c) ≤ 1e-9`): a cost
    /// that is small is a cost. §7.2 gives P5 no tolerance.
    @Test func aSmallCostIsACost() {
        for cost in [1e-12, -1e-12, 1e-300, 5e-324] {
            #expect(!Self.slackGapWorkspace(Self.oneSlackColumn(cost: cost)).isSlackSingleton(column: 0), "cost \(cost)")
        }
    }

    /// Step review of PRE-10.1, mutants M2 (a NaN entry not counted) and M3 (an entry that
    /// is not finite skipped): a column with a finite entry in one active row and a NaN or an
    /// infinite entry in another is no slack, in either order of the rows.
    @Test func anEntryThatIsNotFiniteBesideAFiniteOneIsNoSlack() {
        for bad in [Double.nan, .infinity, -.infinity] {
            for values in [[bad, 1.0], [1.0, bad]] {
                let a = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [0, 1], values: values)
                let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [5, 5])
                #expect(!Self.slackGapWorkspace(lp).isSlackSingleton(column: 0), "values \(values)")
            }
        }
    }

    /// Step review of PRE-10.1, mutant M4 (a tolerance on the entry, `abs(v) ≤ 1e-12` taken
    /// for 0): an entry that is small is an entry, so a column with 1e-300 in one row and 1
    /// in another is in two rows; and alone it is the slack's coefficient.
    @Test func aSmallEntryIsAnEntry() {
        for tiny in [1e-14, 1e-300, 5e-324] {
            let a = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [0, 1], values: [tiny, 1])
            let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [5, 5])
            #expect(!Self.slackGapWorkspace(lp).isSlackSingleton(column: 0), "entry \(tiny)")
            let alone = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [tiny])
            let one = CompiledLP(a: alone, c: [0], xl: [0], xu: [1], rl: [0], ru: [5])
            #expect(Self.slackGapWorkspace(one).slackEntry(column: 0)?.coefficient == tiny, "entry \(tiny)")
        }
    }

    /// Step review of PRE-10.1, mutants M5 (bounds that cross refused) and M6 (a column
    /// without a finite bound refused): the step's decision that the column's bounds are no
    /// part of what a slack is. The rule of PRE-10.2 judges them; the test of what a slack
    /// is does not.
    @Test func theBoundsAreNoPartOfWhatASlackIs() {
        let cases: [(Double, Double)] = [
            (-.infinity, .infinity), (-.infinity, 0), (0, .infinity), (1, 0), (.infinity, .infinity),
        ]
        for (xl, xu) in cases {
            let ws = Self.slackGapWorkspace(Self.oneSlackColumn(cost: 0, xl: xl, xu: xu))
            #expect(ws.isSlackSingleton(column: 0), "[\(xl), \(xu)]")
        }
    }

    // MARK: The step review of PRE-10.2 (the widening): lines of `widen` no test of the step noticed

    /// Step review of PRE-10.2, mutant M1 (the number of a side that an infinite bound opens
    /// is not set back to 0): the side is infinite exactly and its number becomes 0, as the
    /// doc of `widen` says. The step's tests meet that branch only on rows whose number is 0
    /// already.
    ///
    ///     1 ≤ x + 0.1·s1 + s2 ≤ 2    s1 in [1, 3], s2 in [0, +∞), no cost on either
    ///
    /// s1 leaves 2⁻⁵⁵ on rl and 1.5·2⁻⁵⁴ on ru (`theRoundingOfAWideningIsAccounted`); s2 then
    /// sends rl to −∞ (a = 1 > 0 takes xu = +∞ off rl) and takes 0 off ru.
    @Test func anInfiniteBoundClearsTheNumberOfTheSideItOpens() {
        let lp = denseLP(rows: [[1, 0.1, 1]], rl: [1], ru: [2], c: [1, 0, 0], xl: [0, 1, 0], xu: [10, 3, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.columnActive == [true, false, false])
        #expect(workspace.rl == [-inf] && workspace.ru == [0x1.e666666666666p+0])
        #expect(
            workspace.rlRounding == [0] && workspace.ruRounding == [0x1.8p-54],
            "\(workspace.rlRounding) \(workspace.ruRounding)")
    }

    /// Step review of PRE-10.2, mutants M2 (a product that overflows leaves the side as it
    /// was) and M3 (the overflow sets the side's number to 0): a product of two finite
    /// factors that overflows. No test of the step had one.
    ///
    ///     1 ≤ x + 1e200·s ≤ 2    s in [0, 1e200], no cost
    ///
    /// a·xu = 1e400 overflows: rl ← 1 − (+∞) = −∞ and its number +∞ (as in `substitute`);
    /// ru ← 2 − 1e200·0 = 2, exact. Not widened, the row would keep x ≥ 1, which
    /// s = 1e-200 does not need.
    @Test func aProductThatOverflowsOpensTheSide() {
        let lp = denseLP(rows: [[1, 1e200]], rl: [1], ru: [2], c: [1, 0], xl: [-10, 0], xu: [10, 1e200])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.columnActive == [true, false])
        #expect(workspace.rl == [-inf] && workspace.ru == [2], "\(workspace.rl) \(workspace.ru)")
        #expect(
            workspace.rlRounding == [inf] && workspace.ruRounding == [0],
            "\(workspace.rlRounding) \(workspace.ruRounding)")
        #expect(workspace.rowCount == [1])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        #expect(pre.reduced.rl == [-inf] && pre.reduced.ru == [2])
    }

    // MARK: The step review of PRE-10.3 (the value of a removed slack): what no test of the step noticed

    /// Step review of PRE-10.3, mutant B (the columns a forcing row fixed are left out of
    /// the activity): a column that P3 fixes after the slack was taken is summed into r.
    /// The widening does not change whether a row is forcing, so the forcing row has to come
    /// from a bound tightened later.
    ///
    ///     row 0: 3 ≤ x + y + s ≤ 3     row 1: 6 ≤ x + z
    ///     x, y in [1, 5] with cost 1; s, z in [0, 4], slacks
    ///
    /// Pass 1: P5 takes s (−1 ≤ x + y ≤ 3) and z (2 ≤ x). Pass 2: the singleton row makes
    /// x ≥ 2, then P3 finds row 0 forcing at its upper side: x = 2, y = 1, recorded after
    /// both slacks. Back: z sees r = 2 = wl and takes 4; s sees r = x + y = 3 = wu and takes
    /// 0; both rows are met exactly. Without the forced columns s sees r = 0 and takes 3:
    /// row 0 at 6.
    @Test func aColumnForcedAfterTheSlackIsInItsActivity() throws {
        let lp = denseLP(
            rows: [[1, 1, 1, 0], [1, 0, 0, 1]], rl: [3, 6], ru: [3, inf], c: [1, 1, 0, 0], xl: [1, 1, 0, 0],
            xu: [5, 5, 4, 4])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: [.singletonRows, .forcingRows, .slackColumns]))
        #expect(workspace.runPasses(stop: { false }) == nil)
        let kinds = workspace.steps.map { step -> String in
            switch step {
            case .slackColumn: "slack"
            case .forcingRow: "forcing"
            case .singletonRow: "singleton"
            default: "other"
            }
        }
        let firstSlack = try #require(kinds.firstIndex(of: "slack"))
        let firstForcing = try #require(kinds.firstIndex(of: "forcing"))
        #expect(firstSlack < firstForcing, "\(kinds)")
        let pre = workspace.assemble()
        let x = pre.expandPrimal(pre.reducePrimal([2, 1, 0, 4]))
        #expect(x == [2, 1, 0, 4], "\(x)")
        #expect(lp.maxViolation(at: x).rows == 0, "\(lp.maxViolation(at: x))")
    }

    /// Step review of PRE-10.3, mutant E (stage 3 returns the plain quotient): the clamp of
    /// stage 3 was seen by no test. The author's rounding test puts r at or below a widened
    /// bound, which stage 1 takes before stage 3 is reached. A case from the reviewer's
    /// fuzz (one in 400,000): an equation, a < 0, r inside the widened row; the plain
    /// quotient is one unit in the last place below the lower bound.
    @Test func theQuotientOfAnEquationIsClampedIntoTheBounds() {
        let lower = -59083.32743375348
        let upper = -58970.98455987724
        let a = -8.152081718959081e-05
        let row = 3.573712050046587
        let r = -1.242809084633166
        #expect((row - r) / a < lower, "the case no longer reaches the clamp: \((row - r) / a)")
        let s = Presolve.slackValue(activity: r, coefficient: a, lower: lower, upper: upper, rowLower: row, rowUpper: row)
        #expect(lower <= s && s <= upper, "s = \(s), plain quotient \((row - r) / a)")
    }

    // MARK: The step review of PRE-10.4 (the dual of a slack's row): what no test of the step noticed

    /// Step review of PRE-10.4, mutant M2 (the dual of the slack's row is scaled by |a|):
    /// every slack of the step's two tests has |a| = 1 (the planted family plants a = −1, the
    /// model by hand has a = ±1), so a dual postsolve that scales y_i by |a| passed them.
    ///
    ///     min ±x    3 ≤ x + a·s ≤ 8    x in [−20, 20], s in [1, 4], s without cost
    ///
    /// a = 2.5: widened −7 ≤ x ≤ 5.5. min x: x = −7, y = 1, s = 4, d_s = −2.5 (upper);
    /// min −x: x = 5.5, y = −1, s = 1, d_s = 2.5 (lower). a = −0.1: widened 3.1 ≤ x ≤ 8.4.
    /// min x: x = 3.1, y = 1, s = 1, d_s = 0.1 (lower); min −x: x = 8.4, y = −1, s = 4,
    /// d_s = −0.1 (upper).
    @Test func aSlackWhoseEntryIsNotOneKeepsTheDualOfItsRow() {
        for (a, cost) in [(2.5, 1.0), (2.5, -1.0), (-0.1, 1.0), (-0.1, -1.0)] {
            let lp = denseLP(rows: [[1, a]], rl: [3], ru: [8], c: [cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
            #expect(pre.columnOrigin == [0] && pre.rowOrigin == [0], "a = \(a)")
            let reducedPoint = cost > 0 ? pre.reduced.rl[0] : pre.reduced.ru[0]
            let x = pre.expandPrimal([reducedPoint])
            let y = pre.expandDual([cost])
            #expect(y == [cost], "a = \(a), cost \(cost): \(y)")
            #expect(optimalityViolation(lp, x: x, y: y) <= 1e-12, "a = \(a), cost \(cost): x \(x) y \(y)")
            #expect(pre.expandDual([cost], objective: false) == [cost], "a = \(a), cost \(cost): ray")
        }
    }

    /// Step review of PRE-10.4, a measurement (no finding): what a reduced point gives back
    /// that sits a tolerance δ inside the widened bound its optimum is on. `x + a·s = 5`,
    /// s in [1, 4], min c·x with the known dual y = c. The slack comes back δ/|a| off the
    /// bound its reduced cost asks, and |d_s| times that distance is |y|·δ, the reduced
    /// pair's own error: the postsolve adds nothing to the product. The distance itself
    /// grows with 1/|a|: with a = 0.001 and δ = 1e-9 the slack is 1e-6 off its bound, which
    /// a check that takes the smaller of distance and reduced cost (`optimalityViolation`)
    /// reads as 1e-6, above the 1e-7 the step's family test allows. That follows from the
    /// value rule of PRE-10.3; it matters to whoever sets a tolerance on engine points.
    @Test func demonstration_aSlackOfASmallEntryIsOffItsBoundByThePointsErrorOverTheEntry() {
        for a in [1.0, -1.0, 0.001, -1000.0] {
            for c in [1.0, 1e6] {
                for delta in [1e-12, 1e-9, 1e-7] {
                    let lp = denseLP(rows: [[1, a]], rl: [5], ru: [5], c: [c, 0], xl: [-1e5, 1], xu: [1e5, 4])
                    let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
                    let x = pre.expandPrimal([pre.reduced.rl[0] + delta])
                    let y = pre.expandDual([c])
                    let d = lp.reducedCosts(forDuals: y)
                    let bound = d[1] > 0 ? lp.xl[1] : lp.xu[1]
                    let distance = abs(x[1] - bound)
                    let expected = delta / abs(a)
                    let label = "a \(a), y \(c), δ \(delta): s \(x[1])"
                    #expect(abs(distance - expected) <= 2e-3 * expected + 4 * bound.ulp, "\(label), distance \(distance)")
                    #expect(
                        abs(abs(d[1]) * distance - c * delta) <= 2e-3 * c * delta + 4 * bound.ulp * abs(d[1]),
                        "\(label), |d|·distance \(abs(d[1]) * distance)")
                    if a == 0.001 && c == 1 && delta == 1e-9 {
                        let violation = optimalityViolation(lp, x: x, y: y)
                        #expect(violation > 1e-7 && violation < 2e-6, "\(label), violation \(violation)")
                    }
                }
            }
        }
    }

    // MARK: The step review of PRE-10.5 (the basis of a removed slack): a gap and what was confirmed

    /// Step review of PRE-10.5, mutants M1 (with the point, the nearer supplier inverted) and
    /// M2 (without it, always the lower side): the branch where the row's logical is `.fixed`
    /// on a widened range was reached by no test that judges it. The author's family test
    /// leaves out the runs whose known point is not a vertex, and those are the runs beside
    /// other rules, where a singleton, a forcing or a relaxed row writes `.fixed` for an
    /// equation of the problem as given. `x + s = 5`, s in [1, 4], x in [−20, 20], v0.1 and
    /// P5: P5 widens the row to `1 ≤ x ≤ 4`, the singleton row makes it x's bounds and writes
    /// the logical `.fixed`; the P5 step must read the side. min x: x = 1, s = 4
    /// (`.atUpper`); max x: x = 4, s = 1 (`.atLower`).
    @Test func aFixedLogicalOnAWidenedRangeReadsTheSide() {
        for (cost, xValue, sValue, sStatus) in [(1.0, 1.0, 4.0, BasisStatus.atUpper), (-1.0, 4.0, 1.0, BasisStatus.atLower)] {
            let lp = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [cost, 0], xl: [-20, 1], xu: [20, 4])
            let pre = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.v01.union(.slackColumns)))
            #expect(pre.outcome == .solved, "cost \(cost): \(pre.outcome)")
            #expect(pre.expandPrimal([]) == [xValue, sValue], "cost \(cost): \(pre.expandPrimal([]))")
            let none = Basis(status: [], basic: [])
            for (name, basis) in [("point", pre.expandBasis(none, primal: [])), ("duals+point", pre.expandBasis(none, duals: [], primal: [])),
                                  ("duals", pre.expandBasis(none, duals: []))] {
                #expect(basis.status[1] == sStatus && basis.status[2] == .fixed, "cost \(cost), \(name): \(basis.status)")
                #expect(basis.status.filter { $0 == .basic }.count == 1, "cost \(cost), \(name)")
            }
        }
    }

    /// Step review of PRE-10.5, a confirmation: a slack whose widened row P2 then removes as
    /// redundant. `3 ≤ x + s ≤ 8`, s in [1, 4], x in [0, 1], min x: the widened `−1 ≤ x ≤ 7`
    /// holds x's range. x = 0, s = 4: with the point the slack is `.atUpper`, the logical
    /// basic.
    @Test func aSlackOfARowThatP2RemovedComesBackWithThePoint() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 1], xu: [1, 4])
        let pre = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.v01.union(.slackColumns)))
        #expect(pre.expandPrimal([]) == [0, 4])
        let none = Basis(status: [], basic: [])
        #expect(pre.expandBasis(none, primal: []).status == [.atLower, .atUpper, .basic])
        #expect(pre.expandBasis(none, duals: [], primal: []).status == [.atLower, .atUpper, .basic])
    }

    /// Step review of PRE-10.5, a confirmation on the reviewer's generated family (seeds 0
    /// to 399, P5 alone, 393 instances), for the two forms with the point: exactly m basic
    /// columns and a basis that factors; every slack's status names its `expandPrimal` value
    /// and every logical the row's activity; the reduced costs from `expandDual` have the
    /// sign of each status; reducing the expanded basis gives the reduced basis back, and
    /// expanding that again gives the expanded one.
    @Test func theBasisFormsWithThePointNameTheValuesOnAGeneratedFamily() {
        var instances = 0, slacks = 0, basicSlacks = 0, alphaRows = 0
        for seed in UInt64(0)..<400 {
            guard let f = SlackBasisFamily.make(seed) else { continue }
            instances += 1
            let full = f.pre.expandPrimal(f.x)
            let act = f.lp.rowActivity(full)
            let yFull = f.pre.expandDual(f.y)
            let d = f.lp.reducedCosts(forDuals: yFull)
            for basis in [f.pre.expandBasis(f.basis, primal: f.x), f.pre.expandBasis(f.basis, duals: f.y, primal: f.x)] {
                #expect(SlackBasisFamily.isFactorable(basis, of: f.lp), "seed \(seed): \(basis.status)")
                for j in f.lp.m..<f.lp.n {
                    slacks += 1
                    if basis.status[j] == .basic { basicSlacks += 1 }
                    #expect(SlackBasisFamily.statusNamesValue(basis.status[j], full[j], f.lp.xl[j], f.lp.xu[j]), "seed \(seed) col \(j): \(basis.status[j]) \(full[j])")
                }
                for i in 0..<f.lp.m {
                    let s = basis.status[f.lp.n + i]
                    if s != .basic { alphaRows += 1 }
                    #expect(SlackBasisFamily.statusNamesValue(s, act[i], f.lp.rl[i], f.lp.ru[i]), "seed \(seed) row \(i): \(s) \(act[i]) [\(f.lp.rl[i]), \(f.lp.ru[i])]")
                }
                for k in 0..<(f.lp.n + f.lp.m) {
                    switch basis.status[k] {
                    case .basic: #expect(abs(d[k]) <= 1e-9, "seed \(seed) \(k) basic d \(d[k])")
                    case .atLower: #expect(d[k] >= -1e-9, "seed \(seed) \(k) atLower d \(d[k])")
                    case .atUpper: #expect(d[k] <= 1e-9, "seed \(seed) \(k) atUpper d \(d[k])")
                    case .free: #expect(abs(d[k]) <= 1e-9)
                    case .fixed: break
                    }
                }
                #expect(f.pre.reduceBasis(basis).status == f.basis.status, "seed \(seed)")
                #expect(f.pre.expandBasis(f.pre.reduceBasis(basis), primal: f.x).status == basis.status, "seed \(seed)")
            }
        }
        #expect(instances > 150 && basicSlacks > 0 && alphaRows > 0, "instances \(instances), slacks \(slacks), basic \(basicSlacks), nonbasic logicals \(alphaRows)")
    }

    /// Step review of PRE-10.5, a confirmation of the point the reviewer of PRE-10.3 raised,
    /// with the logical basic: an equation whose activity is 1e-9 inside the widened bound.
    /// The forms with the point make the slack basic (its value just below 1) and the
    /// logical `.fixed`; the count holds and the basis factors.
    @Test func anEquationJustInsideItsWidenedBoundMakesTheSlackBasic() {
        let lp = denseLP(rows: [[1, 2]], rl: [5], ru: [5], c: [1, 0], xl: [-20, 0], xu: [20, 1])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let x = pre.reduced.rl[0] + 1e-9
        let reduced = Basis(status: [.atLower, .basic], basic: [1])
        let lp2 = denseLP(rows: [[1, 2]], rl: [5], ru: [5], c: [1, 0], xl: [x, 0], xu: [20, 1])
        let pre2 = Presolve.run(lp2, options: .init(rules: [.slackColumns]))
        let value = pre2.expandPrimal([x])[1]
        let basis = pre2.expandBasis(reduced, primal: [x])
        #expect(basis.status == [.atLower, .basic, .fixed] && SlackBasisFamily.isFactorable(basis, of: lp2) && value < 1 && value > 1 - 1e-9)
        _ = pre
    }

    // MARK: Findings of the reviews that were settled: the test of each, now passing

    /// Review of PRE-09, finding W2 (low; settled by PRE-10.2, whose author brought the
    /// sentence up to date when P5 joined the pass). The doc comment of `runPasses(stop:)`
    /// lists the rules of one pass; P4 runs between the singleton rows and the empty rows
    /// since PRE-09.2 and was not in it.
    @Test func theDocOfThePassesNamesP4() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPCore/Model/PresolveWorkspace.swift"), encoding: .utf8)
        let lines = source.components(separatedBy: "\n")
        let k = try #require(lines.firstIndex(where: { $0.contains("mutating func runPasses(") }))
        var doc: [String] = []
        var i = k - 1
        while i >= 0, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("///") {
            doc.insert(lines[i], at: 0)
            i -= 1
        }
        let text = doc.joined(separator: "\n")
        #expect(text.contains("forcing rows (P3)"))
        #expect(text.contains("P4") || text.contains("dominated"), "the doc comment reads: \(text)")
    }

    /// Step review of PRE-10.2, finding F1 (critical: an infeasible problem came out
    /// solved). Settled by the fix cycle of 2026-12-12 on the owner's word ("Repair the
    /// three defects first, then apply step 6"): a widening now keeps what it moved into
    /// each side of the row in that side's own number (`rlWidening`, `ruWidening`), and the
    /// empty-row check and P1's verdict read the side they judge (`shift(row:side:)`). The
    /// three tests that follow were written before the repair, failed on the code as it
    /// stood, and pass unchanged (only the comments that said "today" were reworded). What
    /// they found:
    ///
    /// `widen(row:coefficient:lower:upper:)` adds the larger of its two products to
    /// `rowShift`, and the empty-row check (`emptyRowViolation`) scales its tolerance by that
    /// one number for both sides of the row. The product taken off the lower side
    /// (a·xu = 1e10) so sets the tolerance of the upper side, which moved by a·xl = 0, to
    /// 1e-7·(1 + 1e10 + 200) ≈ 1000.
    ///
    ///     r0: −5 ≤ x + y + s ≤ 0      r1: x = 100     r2: y = 100
    ///     x, y in [−1000, 1000], s in [0, 1e10] with no cost; min x + y
    ///
    /// Infeasible: 200 + s ≤ 0 with s ≥ 0. Pass 1: the singleton rows fix x and y, P5 widens
    /// r0 to [−5 − 1e10, 0]. Pass 2: x and y are substituted, r0 is empty with ru = −200:
    /// 0 ≤ −200 fails by 200 and was let through. Without P5 the run says infeasible.
    @Test func anEmptyRowAfterAWideningIsJudgedAtTheSizeOfItsOwnSide() {
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 0, 0], [0, 1, 0]], rl: [-5, 100, 100], ru: [0, 100, 100], c: [1, 1, 0],
            xl: [-1000, -1000, 0], xu: [1000, 1000, 1e10])
        let without = Presolve.run(lp, options: .init(rules: .v01))
        guard case .infeasible = without.outcome else {
            Issue.record("without P5: \(without.outcome)")
            return
        }
        for (name, rules) in [
            ("v01+P5", Presolve.Options.Rules.v01.union(.slackColumns)),
            ("all+P5", Presolve.Options.Rules.all.union(.slackColumns)),
        ] {
            let with = Presolve.run(lp, options: .init(rules: rules))
            let isInfeasible: Bool
            if case .infeasible = with.outcome { isInfeasible = true } else { isInfeasible = false }
            #expect(                                                           // before the repair: solved, c0 = 200
                isInfeasible,
                "with \(name): \(with.outcome), rows left \(with.reduced.m), columns left \(with.reduced.n), c0 \(with.reduced.c0)")
        }
    }

    /// Step review of PRE-10.2, finding F1, the mechanism on the workspace: after the
    /// widening of `−5 ≤ x + s ≤ 0` by s in [0, 1e10] the upper side has moved by 0, and an
    /// empty row whose upper side misses 0 by 200 was judged at 1e10 and passed.
    @Test func theUpperSideOfAWidenedRowCarriesNoShiftFromTheLowerSide() {
        let lp = denseLP(rows: [[1, 1]], rl: [-5], ru: [0], c: [1, 0], xl: [-1000, 0], xu: [1000, 1e10])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        // x leaves at 200, as a fixed column would: the row is empty with ru = −200.
        workspace.setBounds(column: 0, lower: 200, upper: 200)
        workspace.substitute(row: 0, coefficient: 1, value: 200)
        workspace.deactivate(column: 0)
        #expect(workspace.ru == [-200])
        #expect(workspace.emptyRowViolation(0) != nil, "rowShift \(workspace.rowShift)")   // before the repair: nil
    }

    /// Step review of PRE-10.2, finding F1, on a row that still has columns. The reviewer
    /// read that P1's verdict tolerance takes `rowShift` too, so P1 misses the row, and
    /// expected an engine to find it then ("read, not run"). The session ran it: with the
    /// full rule set the run ended solved as well, with c0 = 200.
    ///
    ///     r0: −5 ≤ x + y + s ≤ 0      r1: x ≥ 100     r2: y ≥ 100
    ///     x, y in [−1000, 1000], s in [0, 1e10] with no cost; min x + y
    ///
    /// Pass 1: the singleton rows raise the lower bounds of x and y to 100, P5 widens r0.
    /// Pass 2, before the repair: the least activity of r0 is 200 against ru = 0; P1 let it
    /// through at a tolerance of ≈ 1000, P2 relaxed the lower side, P4 then fixed x and y at
    /// 100 (nothing holds them from below), and the empty row `0 ≤ −200` passed the
    /// empty-row check as in the first test (counted firings: singleton rows 2, P5 1, P2 1,
    /// P4 2, empty rows 1). Without P5 the presolve says infeasible in pass 2.
    @Test func aWidenedRowThatStillHasColumnsIsJudgedAtTheSizeOfItsOwnSide() {
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 0, 0], [0, 1, 0]], rl: [-5, 100, 100], ru: [0, inf, inf], c: [1, 1, 0],
            xl: [-1000, -1000, 0], xu: [1000, 1000, 1e10])
        let without = Presolve.run(lp, options: .init(rules: .all))
        guard case .infeasible = without.outcome else {
            Issue.record("without P5: \(without.outcome)")
            return
        }
        let with = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.slackColumns)))
        let isInfeasible: Bool
        if case .infeasible = with.outcome { isInfeasible = true } else { isInfeasible = false }
        #expect(
            isInfeasible,
            "with P5: \(with.outcome), rows left \(with.reduced.m), columns left \(with.reduced.n), statistics \(with.statistics)")
    }

    /// Found by the author of PRE-10.6, who ran it once as a temporary test and did not
    /// repair it; settled by the fix cycle of 2026-12-12 on the owner's word. `min −x`,
    /// `x − s = 0`, x ≥ 0, s ≥ 0 (s without cost) is unbounded along (1, 1). With P5 beside
    /// the default rules: P5 takes s (the row becomes `x ≥ 0`), the row goes as a singleton
    /// row, and x is a column in no row that improves forever: the run is solved with
    /// `unboundedColumn = 0`. The ray on that column alone, (1, 0), is no ray of the problem
    /// as given: it breaks the row by 1.
    ///
    /// **This test was changed by the repair, and only in how it builds the ray.** As it
    /// was written before the repair it built the ray as the simplex built it then, by hand:
    /// `expandPrimalRay` of the zero direction, then `unboundedDirection` on the column. No
    /// right repair makes that recipe give a ray (the column alone is none), so the repair
    /// gave the presolve a function for it, `unboundedColumnRay()`, which the simplex now
    /// calls in both places, and the test follows the simplex. The model and what is
    /// expected of the ray are as they were. The old recipe is kept in the next test. The
    /// engine tests of the same defect are unchanged (`theRayOfAnOrdinaryModelHolds`,
    /// `findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace`: red with P5 among the
    /// default rules and no repair, green with the repair).
    @Test func aColumnThatImprovesForeverAfterItsSlackWasTakenHasARayOfTheProblemAsGiven() throws {
        let lp = denseLP(rows: [[1, -1]], rl: [0], ru: [0], c: [-1, 0], xl: [0, 0], xu: [inf, inf])
        #expect(lp.rayCheck([1, 1]) == nil)
        let pre = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.slackColumns)))
        _ = try #require(pre.unboundedColumn, "no improving column was recorded: \(pre.outcome)")
        let ray = try #require(pre.unboundedColumnRay())
        #expect(lp.rayCheck(ray) == nil, "ray \(ray), excess \(String(describing: lp.rayCheck(ray)))")   // before the repair, by hand: [1, 0], 1.0
        #expect(ray == [1, 1])
    }

    /// The recipe of the test above as it was before the repair, kept so that it is not
    /// taken up again: the improving column alone, written by hand over `expandPrimalRay` of
    /// the zero direction, is no ray of the problem as given where a slack was taken out of
    /// a row of the column. It breaks `x − s = 0` by 1. A caller takes `unboundedColumnRay()`.
    @Test func demonstration_theImprovingColumnAloneIsNoRayWhereItsSlackWasTaken() throws {
        let lp = denseLP(rows: [[1, -1]], rl: [0], ru: [0], c: [-1, 0], xl: [0, 0], xu: [inf, inf])
        let pre = Presolve.run(lp, options: .init(rules: Presolve.Options.Rules.all.union(.slackColumns)))
        let j = try #require(pre.unboundedColumn, "no improving column was recorded: \(pre.outcome)")
        var ray = pre.expandPrimalRay([Double](repeating: 0, count: pre.reduced.n))
        ray[j] = pre.unboundedDirection
        #expect(ray == [1, 0])
        #expect(lp.rayCheck(ray) == 1.0, "excess \(String(describing: lp.rayCheck(ray)))")
    }

    /// Closing review of group PRE-10, a gap (mutant `widen-second-slack-overwrites.diff`: the
    /// second widening of a row overwrites the number of the first; no test of the presolve
    /// noticed). Two slacks of one row, taken in one call of the rule: the first moves 1e10 into the
    /// lower side, the second 1, and nothing moves into the upper side.
    ///
    ///     1e10 + 1 + 100 + 2⁻¹⁸ ≤ x + s1 + s2 ≤ 3e10,   s1 in [0, 1e10], s2 in [0, 1]
    ///
    /// The number of the lower side is the sum, 1e10 + 1, as two substituted columns of
    /// those sizes leave `rowShift`; the widened bound is 100 + 2⁻¹⁸ exactly (2⁻¹⁸ is two
    /// units in the last place of 1e10). With x leaving at 100 the empty row is missed by
    /// 2⁻¹⁸ = 3.8e-6 and judged at the size 1e10 + 101: the rounding floor of the side is
    /// 4·2⁻¹⁹ = 2⁻¹⁷ = 7.6e-6, nothing was rounded, the tolerance is 2⁻¹⁷: not refused, as
    /// with one slack (`aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt`). A second widening
    /// that overwrote the first would leave the number 1, the side would be judged at 101,
    /// where the tolerance is 1e-7, and the row would be refused.
    ///
    /// Brought up to date with the empty-row check as revised 2026-12-12 (§4.3): the miss
    /// was 500, judged at 1e-7·(1 + 100 + 1e10 + 1), which that check now refuses.
    @Test func theWideningsOfTwoSlacksOfOneRowAddUp() {
        let lp = denseLP(
            rows: [[1, 1, 1]], rl: [1e10 + 1 + 100 + 0x1p-18], ru: [3e10], c: [1, 0, 0], xl: [-1000, 0, 0],
            xu: [1000, 1e10, 1])
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(!workspace.columnActive[1] && !workspace.columnActive[2])
        #expect(workspace.rl == [100 + 0x1p-18] && workspace.ru == [3e10], "\(workspace.rl) \(workspace.ru)")
        #expect(workspace.shift(row: 0, side: .lower) == 1e10 + 1, "\(workspace.rlWidening)")
        #expect(workspace.shift(row: 0, side: .upper) == 0, "\(workspace.ruWidening)")
        workspace.setBounds(column: 0, lower: 100, upper: 100)
        workspace.substitute(row: 0, coefficient: 1, value: 100)
        workspace.deactivate(column: 0)
        #expect(workspace.rl == [0x1p-18])
        #expect(workspace.emptyRowViolation(0) == nil, "\(String(describing: workspace.emptyRowViolation(0)))")
    }

    // MARK: The empty-row check: what must not be refused (written before the check was made stricter)

    /// Decimal data that holds in intent: `0.1·x + 0.2·y − 0.3·z = 0` with x = y = z fixed at
    /// one value. The doubles 0.1, 0.2 and 0.3 do not sum to 0 (5.6e-17), so in exact
    /// arithmetic on the stored data the row is missed by that times the value: 9.5e-7 at
    /// 2³⁴, where every product is exact and the stored bound of the empty row is −9.5e-7
    /// with an accounted rounding of 4.8e-7. That is the representation of the data, not a
    /// defect of the model: the row passes the empty-row check, as it passed the relative
    /// one (1e-7·(1 + 1.03e10)). A check by the feasibility tolerance and the accounted
    /// rounding alone, without the rounding floor of what was moved (4·ulp(1.03e10) = 7.6e-6),
    /// would refuse it (specification §4.3, §13.17 item 27).
    @Test func decimalDataThatHoldsInIntentPassesTheEmptyRowCheck() {
        for value in [1e10, 17_179_869_184.0, 3e10, 7e9, 1.5e12] {
            let lp = denseLP(
                rows: [[0.1, 0.2, -0.3]], rl: [0], ru: [0], c: [1, 1, 1], xl: [value, value, value],
                xu: [value, value, value])
            for (name, rules) in [("v01", Presolve.Options.Rules.v01), ("all", Presolve.Options.Rules.all)] {
                let pre = Presolve.run(lp, options: .init(rules: rules))
                var isInfeasible = false
                if case .infeasible = pre.outcome { isInfeasible = true }
                #expect(!isInfeasible, "value \(value), rules \(name): \(pre.outcome)")
            }
        }
        // The case that tells the rules apart: the bound left is not 0 and is beyond 1e-7 + its rounding.
        let lp = denseLP(
            rows: [[0.1, 0.2, -0.3]], rl: [0], ru: [0], c: [1, 1, 1], xl: [17_179_869_184, 17_179_869_184, 17_179_869_184],
            xu: [17_179_869_184, 17_179_869_184, 17_179_869_184])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .v01))
        for (j, a) in [0.1, 0.2, -0.3].enumerated() {
            workspace.substitute(row: 0, coefficient: a, value: 17_179_869_184)
            workspace.deactivate(column: j)
        }
        #expect(workspace.ru[0] < 0 && -workspace.ru[0] > 1e-7 + workspace.ruRounding[0], "\(workspace.ru) \(workspace.ruRounding)")
        #expect(workspace.emptyRowViolation(0) == nil)
    }

    // MARK: Review of PRE-11.1 (Opus 5.5 at high effort, 2026-12-12): three changes to
    // `freeSingletonEntry(column:)` that no test noticed. Mutants and the reviewer's runs:
    // verification/implementation/handoff/review-pre11/PRE-11.1/mutants/.

    /// A problem whose first column is free and whose other columns are in [0, 1], all with
    /// cost 1, for the three tests below.
    private static func freeSingletonGapWorkspace(_ a: SparseCSC, rl: [Double], ru: [Double]) -> PresolveWorkspace {
        let n = a.colStart.count - 1
        let lp = CompiledLP(
            a: a, c: [Double](repeating: 1, count: n), xl: [-.infinity] + [Double](repeating: 0, count: n - 1),
            xu: [.infinity] + [Double](repeating: 1, count: n - 1), rl: rl, ru: ru)
        return PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
    }

    /// Mutant M1 (a NaN skipped like a zero). t has NaN in r0 and 1 in r1, both equations:
    /// the NaN is an entry (the header says so), so t has two and is not a free singleton.
    @Test func aNaNBesideAGoodEntryIsCounted() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [.nan, 1, 1, 1])
        #expect(!Self.freeSingletonGapWorkspace(a, rl: [1, 1], ru: [1, 1]).isFreeSingleton(column: 0))
    }

    /// Mutant M2 (rows counted, not entries). t has two stored entries 1 and 2 in r0, an
    /// equation: the author's decision is to refuse it.
    @Test func twoEntriesInOneRowAreRefused() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 2, 3], rowIndex: [0, 0, 0], values: [1, 2, 1])
        #expect(!Self.freeSingletonGapWorkspace(a, rl: [1], ru: [1]).isFreeSingleton(column: 0))
    }

    /// Mutant M3 (a stored −0.0 counted as an entry). t has 2 in r0 and a stored −0.0 in r1,
    /// both equations: −0.0 is a stored zero, no entry, and t is a free singleton of r0.
    @Test func aStoredNegativeZeroIsNoEntry() {
        let a = SparseCSC(rows: 2, cols: 2, colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [2, -0.0, 1, 1])
        let entry = Self.freeSingletonGapWorkspace(a, rl: [1, 1], ru: [1, 1]).freeSingletonEntry(column: 0)
        #expect(entry?.row == 0 && entry?.coefficient == 2)
    }

    /// Confirmation beside finding F1 of the review of PRE-11.1 (an entry whose quotient
    /// overflows passes the predicate): the rule declines the column where it takes the
    /// quotient. `1e-300·t + x = 1`, t free with cost 1e10: q = 1e310 is +∞ in doubles;
    /// nothing fires and every number left is finite.
    @Test func aSingletonWhoseQuotientOverflowsIsNotTaken() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [1e-300, 1e10])
        let lp = CompiledLP(a: a, c: [1e10, 1], xl: [-.infinity, 0], xu: [.infinity, 1], rl: [1], ru: [1])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.statistics.fired(.freeColumnSingletons) == 0)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1)
        #expect(pre.reduced.c.allSatisfy { $0.isFinite } && pre.reduced.c0.isFinite)
    }

    // MARK: Review of PRE-11.2 (Opus 5.5 at high effort, 2026-12-12). Mutant and runs:
    // verification/implementation/handoff/review-pre11/PRE-11.2/mutants/.

    /// Gap G1: the header says the constant is one fused operation, `fl(c0 + q·b)`. No test
    /// of the step sees the difference from two roundings, `c0 + fl(q·b)` (mutant
    /// `M1-constant-two-roundings.diff`): every hand model has dyadic numbers or c0 = 0.
    ///
    ///     min t + 3    3t = 5    t free
    ///
    /// q = fl(1/3); the fused constant is 0x1.2aaaaaaaaaaabp+2 (also the double nearest the
    /// exact 3 + 5/3 = 14/3); two roundings give 0x1.2aaaaaaaaaaaap+2, one unit below.
    @Test func theConstantIsOneFusedOperation() {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [3])
        let lp = CompiledLP(a: a, c: [1], c0: 3, xl: [-.infinity], xu: [.infinity], rl: [5], ru: [5])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.statistics.fired(.freeColumnSingletons) == 1)
        #expect(pre.reduced.c0 == 0x1.2aaaaaaaaaaabp+2, "\(pre.reduced.c0.debugDescription)")
    }

    // MARK: Review of PRE-11.3 (Opus 5.5 at high effort, 2026-12-12). Mutants and runs:
    // verification/implementation/handoff/review-pre11/PRE-11.3/mutants/.

    /// A hand case for the reviewer's mutant M1 (a column removed later by the empty-column
    /// rule not marked present), which the suite kills already. x + t = 5, x in [0, 10]
    /// with cost 1, t free with cost 2. P6 takes t (q = 2): c_x ← 1 − 2·1 = −1, b = 5. x is
    /// then in no row with a cost below 0: the empty-column rule puts it at 10, a step
    /// recorded after P6's. The walk must count x in the row: t = (5 − 10)/1 = −5 and the
    /// row reads 5. Without x: t = 5 and the row reads 15.
    @Test func aRowMateRemovedLaterAsAnEmptyColumnIsInTheSum() {
        let lp = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 2], xl: [0, -inf], xu: [10, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons, .emptyColumns]))
        #expect(pre.columnOrigin.isEmpty && pre.rowOrigin.isEmpty)
        let x = pre.expandPrimal([])
        #expect(x == [10, -5], "expanded \(x)")
        #expect(lp.rowActivity(x) == [5], "row \(lp.rowActivity(x))")
        #expect(lp.internalObjective(at: x) == 0)
    }

    /// Gap 1 (mutant `M5.diff`: `(b − r)/a` written as `b/a − r/a`, which no test of the
    /// suite notices). x + 3t = 1, x in [0, 1], t free with cost 1. From x = 1 − 2⁻⁵² the
    /// difference 1 − x = 2⁻⁵² is exact (Sterbenz), so x_t is that quotient rounded once:
    /// fl(2⁻⁵²/3) = 0x1.5555555555555p-54. `b/a − r/a` gives 0x1p-54, 25 % off, and the row
    /// still reads 1 in doubles: only the value tells the two apart.
    @Test func theValueIsTheQuotientRoundedOnce() {
        let lp = denseLP(rows: [[1, 3]], rl: [1], ru: [1], c: [0, 1], xl: [0, -inf], xu: [1, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.columnOrigin == [0])
        let x = pre.expandPrimal([1 - 0x1p-52])
        #expect(x[1] == 0x1.5555555555555p-54, "t = \(x[1])")
    }

    // MARK: Review of PRE-11.4 (Opus 5.5 at high effort, 2026-12-12). Mutants and runs:
    // verification/implementation/handoff/review-pre11/PRE-11.4/mutants/.

    /// A forcing row recorded after a P6 firing, on a column of the removed equation (the
    /// author's "Not checked"; also what finding L3 of the review of PRE-11.2 asks of the
    /// dual postsolve). Red on the reviewer's mutants M1 (the dual written in the walk) and
    /// M2 (the forcing row reads the duals without P6's).
    ///
    ///              x    t    w
    ///     r0 = 4   1    1    .        costs 5, −1, −1
    ///     r1 ≥ 8   1    .    1        x in [0, 10], t free, w in [0, 2]
    ///     r2 ≤ 6   1    .    .
    ///
    /// Rules P3, singleton rows, P6. Pass 1: r1 is not forcing (max 12); r2 makes xu = 6;
    /// P6 takes t with r0 (q = −1): c_x ← 5 + 1 = 6. Pass 2: r1 is forcing at its lower side
    /// (max activity 6 + 2 = 8): x = 6, w = 2. Nothing is left.
    ///
    /// Back: y_0 = −1/1 = −1, before the walk. r1 is undone first: d⁰_x = 5 − (−1) = 6,
    /// d⁰_w = −1, y_1 = max(0, 6, −1) = 6. r2: d_x = 5 + 1 − 6 = 0, no claim. y = (−1, 6, 0);
    /// d = (0, 0, −7); x = (6, −2, 2), objective 30 + 2 − 2 = 30. Read without y_0 the forcing
    /// row would take 5, and d_x = 1 > 0 would be left on the upper bound x rests on.
    @Test func aForcingRowReadsTheDualOfARemovedEquation() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1], [1, 0, 0]], rl: [4, 8, -.infinity], ru: [4, .infinity, 6],
            c: [5, -1, -1], xl: [0, -.infinity, 0], xu: [10, .infinity, 2])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows, .singletonRows, .freeColumnSingletons]))
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0)
        let x = pre.expandPrimal([])
        let y = pre.expandDual([])
        #expect(x == [6, -2, 2], "x = \(x)")
        #expect(y == [-1, 6, 0], "y = \(y)")
        #expect(lp.reducedCosts(forDuals: y)[0..<3] == [0, 0, -7])
        #expect(optimalityViolation(lp, x: x, y: y) == 0)
    }

    // The test below is finding 1 of the review of PRE-11.4, as the reviewer wrote it: red on
    // the code of PRE-11.4 (verification/implementation/handoff/redgreen-pre11/step4-filed.log),
    // green unchanged since PRE-11.5, which writes the duals of the removed equations before
    // the walk of the basis expansion too.

    /// Review of PRE-11.4, finding 1 (medium). `expandBasis(_:duals:)` rebuilds the duals "as
    /// `expandDual` does", but it never writes the dual c_j / a_ij of a row that rule P6
    /// removed. A singleton row undone in its walk then reads a reduced cost without that
    /// dual and decides a status that the duals `expandDual` returns contradict.
    ///
    ///              z    t
    ///     r0 ≥ 5   1    .          costs 1, 3; z in [0, 5], t free
    ///     r1 = 4   1    1
    ///
    /// Rules: singleton rows and P6. r0 makes the lower bound of z 5 (bounds [5, 5]); P6 takes
    /// t with r1 (q = 3): c_z ← 1 − 3 = −2. Left: z alone, fixed at 5, cost −2.
    /// expandDual: y = (0, 3), d_z = −2: z rests on its upper bound and r0 does not bind.
    /// expandBasis(_:duals:) reads d_z = 1 − 0 = 1 > 0 (y_1 missing), claims it for r0 and
    /// makes z basic with r0's logical `.atLower`.
    @Test func theBasisWithDualsReadsTheDualOfARemovedEquation() {
        let lp = denseLP(
            rows: [[1, 0], [1, 1]], rl: [5, 4], ru: [.infinity, 4], c: [1, 3], xl: [0, -.infinity],
            xu: [5, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.singletonRows, .freeColumnSingletons]))
        #expect(pre.reduced.n == 1 && pre.reduced.m == 0 && pre.reduced.c == [-2])
        let y = pre.expandDual([])
        #expect(y == [0, 3])
        #expect(lp.reducedCosts(forDuals: y)[0] == -2)
        let reducedBasis = Basis(status: [.fixed], basic: [])
        let basis = pre.expandBasis(reducedBasis, duals: [])
        // What the duals of `expandDual` say: z on its upper bound, r0 not binding.
        #expect(basis.status[0] == .atUpper, "z: \(basis.status[0])")
        #expect(basis.status[2] == .basic, "logical of r0: \(basis.status[2])")
    }

    // MARK: Review of PRE-11.5 (Opus 5.5 at high effort, 2026-12-12). Mutant and runs:
    // verification/implementation/handoff/review-pre11/PRE-11.5/mutants/.

    /// Gap G1: the basis expansion with duals writes the P6 duals before its walk, and the
    /// forcing exchange reads them; no test of the step reaches that path (the by-hand case
    /// covers the singleton-row claim only). Mutant M2 (`M2-forcing-reads-no-P6-dual.diff`)
    /// hides the P6 duals from `forcingDual` in `expandedBasis` and every test of the suite
    /// passes.
    ///
    ///              x    w    t
    ///     r0 = 4    1    .    1        costs 0.5, 0, 1;  x in [0, 2], w in [0, 3], t free
    ///     r1 ≤ 0    1    1    .
    ///
    /// r1 is forcing at its upper bound (x = w = 0); P6 takes t with r0, y_0 = 1. Back with
    /// duals: d_x without r1 is 0.5 − 1 = −0.5, ratio −0.5 < 0: y_1 = −0.5 and x enters the
    /// basis, the logical of r1 at its upper bound. (Without y_0 the ratio is 0.5, no
    /// exchange: x at its lower bound with d_x = 0.5 − 1 − 0 = −0.5 < 0, not optimal, and the
    /// logical of r1 basic where `expandDual` gives it −0.5.)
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

    // MARK: The finding of PRE-11.2 (a cost that is 0 in exact arithmetic), settled by the
    // repair of 2026-12-13 (§7.2 as revised: a cost within the accounted rounding of its
    // update is written as 0). The two tests are the review's, moved here unchanged from
    // PresolveReviewFindingTests.swift: red before the repair
    // (handoff/redgreen-pre11/step5-findings.log), green after it
    // (handoff/redgreen-pre11/repair/apply-A.log). The same finding on the planted family
    // stays in the findings suite with 4 of its 12 issues.

    /// The model of the two tests below (review of PRE-11.2, F1, high; found by the author
    /// of the group first, who measured it on the planted family: 12 of 300 presolve runs,
    /// and 9 of 100 problems answered "unbounded" by the simplex with the rule among the
    /// defaults).
    ///
    ///     min x + t    3x + 3t = 6    x ≤ 5 (no lower bound), t free
    ///
    /// On the row t = 2 − x and the objective is 2 at every feasible point: an optimum exists
    /// and no column improves forever. P6 writes c_x = 1 − fl(1/3)·3 = 2⁻⁵⁴, x is left in no
    /// row with a positive cost and xl = −∞, and rule 4 (or P4) records `unboundedColumn = 0`,
    /// the claim the simplex turns into the status `.unbounded`.
    private static func roundingCostLP() -> CompiledLP {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [3, 3])
        return CompiledLP(a: a, c: [1, 1], xl: [-.infinity, -.infinity], xu: [5, .infinity], rl: [6], ru: [6])
    }

    @Test func aCostThatIsZeroInExactArithmeticDoesNotMakeAColumnImproveForever() {
        for rules: Presolve.Options.Rules in [
            [.freeColumnSingletons, .emptyColumns], [.freeColumnSingletons, .dominatedColumns],
            Presolve.Options.Rules.all.union(.freeColumnSingletons),
        ] {
            let pre = Presolve.run(Self.roundingCostLP(), options: .init(rules: rules))
            #expect(pre.unboundedColumn == nil, "rules \(rules.rawValue): column \(String(describing: pre.unboundedColumn)) recorded as improving forever; the optimum is 2")
        }
    }

    /// The same model scaled: entries 7, cost of t 1 (q = fl(1/7)), x ≤ 5, b = 14. The
    /// exact reduced cost of x is 0 again; any nonzero cost written there is rounding.
    @Test func aCostThatIsZeroInExactArithmeticIsWrittenAsZero() {
        for (entry, cost) in [(3.0, 1.0), (7.0, 1.0), (3.0, 0.1), (10.0, 0.3)] {
            let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [entry, entry])
            let lp = CompiledLP(a: a, c: [cost, cost], xl: [-.infinity, -.infinity], xu: [5, .infinity], rl: [2 * entry], ru: [2 * entry])
            let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons, .emptyColumns]))
            #expect(pre.unboundedColumn == nil, "entry \(entry), cost \(cost)")
        }
    }
}
