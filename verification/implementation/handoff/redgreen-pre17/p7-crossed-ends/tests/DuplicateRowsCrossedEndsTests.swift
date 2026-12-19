// Rule P7 (duplicate rows) where the ends of two parallel rows cross, and the end a near
// multiple gives: the rule as repaired on 2026-12-14 on the owner's word ("Repair duplicate
// row findings"), after the critical finding of the review of PRE-14.2 and the high finding
// of the review of PRE-14.5. Exact arithmetic: `handoff/redgreen-pre17/exact-crossed-ends.py`;
// proof: `verification/lean/DuplicateRowsCrossedEnds.lean`; HiGHS 1.16.1 on 2,160 pairs:
// `handoff/redgreen-pre17/highs/parallel/table.tsv`.
//
// The rule:
// - a near multiple that is not a rounded multiple is merged where twice its deviation E is
//   within the removed row's removal tolerance, and each end it gives is moved out by
//   E/|λ|: the end is then implied by the removed row, and a verdict of any rule on it is a
//   verdict on the removed row;
// - ends that cross by a gap g are moved onto the kept row's end only where g is within the
//   kept row's removal tolerance and |λ|·g (plus 2E for a near multiple) within the removed
//   row's;
// - the run is infeasible only where g is beyond the verdict's tolerance in both rows'
//   units, max(τ of the kept row, τ of the removed row/|λ|);
// - between the two, both rows are left.

import Testing
@testable import ZTronLPCore

@Suite struct DuplicateRowsCrossedEndsTests {
    static func run(_ lp: CompiledLP, rules: Presolve.Options.Rules = [.duplicateRows]) -> Presolve {
        Presolve.run(lp, options: Presolve.Options(rules: rules))
    }

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// Two rows `scale·(x + y) ≤ 0` and `scale·(x + y) ≥ scale·gap`, x, y in [-1, 1].
    static func pair(scale: Double, gap: Double) -> CompiledLP {
        denseLP(
            rows: [[scale, scale], [scale, scale]], rl: [-inf, scale * gap], ru: [0, inf], c: [1, 1], xl: [-1, -1],
            xu: [1, 1])
    }

    // MARK: The verdict

    /// `1000x + 1000y ≥ 9e-5` kept and `x + y ≤ 0` removed: the gap is 9e-5 in the kept
    /// row's units and 9e-8 in the removed row's. At x + y = 9e-8 the kept row holds
    /// exactly and the removed one within the tolerance; all seven solves answer "optimal"
    /// (`DuplicateRowsCrossedEndsEngineTests`). The rule read the gap in the kept row's
    /// units alone and called the model infeasible (`kept_units_alone_not_enough`).
    @Test func theVerdictNeedsAGapBeyondTheToleranceInBothRowsUnits() {
        let lp = denseLP(
            rows: [[1000, 1000], [1, 1]], rl: [9e-5, -inf], ru: [inf, 0], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let pre = Self.run(lp)
        #expect(!Self.isInfeasible(pre), "\(pre.outcome)")
        #expect(pre.reduced.m == 2, "both rows stay")
    }

    /// The same two rows with a gap of 2e-4 and 2e-7: beyond the tolerance in both units.
    @Test func aGapBeyondBothTolerancesIsInfeasibleInEitherOrder() {
        let first = denseLP(
            rows: [[1000, 1000], [1, 1]], rl: [2e-4, -inf], ru: [inf, 0], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let second = denseLP(
            rows: [[1, 1], [1000, 1000]], rl: [-inf, 2e-4], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        #expect(Self.isInfeasible(Self.run(first)))
        #expect(Self.isInfeasible(Self.run(second)))
    }

    /// Rows of one scale: infeasible exactly where the gap is above 1e-7 in the rows' own
    /// units, which is where HiGHS's presolve says so (288 of 288 runs).
    @Test(arguments: [1e-9, 5e-8, 9e-8, 1.2e-7, 1.5e-7, 2.2e-7, 1e-6])
    func onRowsOfOneScaleTheVerdictIsThatOfHiGHS(gap: Double) {
        #expect(Self.isInfeasible(Self.run(Self.pair(scale: 1, gap: gap))) == (gap > 1e-7), "scale 1")
        #expect(Self.isInfeasible(Self.run(Self.pair(scale: 1000, gap: gap))), "scale 1000: 1000 times the gap is above 1e-7")
        #expect(!Self.isInfeasible(Self.run(Self.pair(scale: 1e-3, gap: gap))), "scale 0.001: the gap is below 1e-7 there")
    }

    // MARK: The move, and what lies between it and the verdict

    /// `−1e6 ≤ x + y ≤ 0` and `x + y ≥ 0.09`: the gap is within 1e-7 times the far end and
    /// far beyond 1e-7. Not moved (`wide_move_breaks_the_removed_row`) and not this rule's
    /// verdict: both rows stay as they are, for the rules and the solve that follow.
    @Test func aGapWithinTheWideToleranceAloneLeavesBothRows() {
        let lp = denseLP(
            rows: [[1, 1], [1, 1]], rl: [-1e6, 0.09], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let pre = Self.run(lp)
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        #expect(pre.reduced.m == 2)
        #expect(pre.reduced.rl == [-1e6, 0.09] && pre.reduced.ru == [0, inf], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
    }

    /// `x + y ≤ 0` and `1000x + 1000y ≥ 9e-5`: a gap of 9e-8 in the kept row's units is
    /// 9e-5 in the removed row's. Not moved; both rows stay.
    @Test func aGapBeyondTheRemovedRowsToleranceIsNotMoved() {
        let lp = denseLP(
            rows: [[1, 1], [1000, 1000]], rl: [-inf, 9e-5], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let pre = Self.run(lp)
        #expect(pre.outcome == .reduced, "\(pre.outcome)")
        #expect(pre.reduced.m == 2)
    }

    /// Within both removal tolerances the removed row's end is moved onto the kept row's,
    /// as before: an equality, and the removed row within its tolerance at its points.
    @Test func aGapWithinBothRemovalTolerancesIsMoved() {
        let lp = Self.pair(scale: 1, gap: 5e-8)
        let pre = Self.run(lp)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1, "\(pre.outcome)")
        #expect(pre.reduced.rl == [0] && pre.reduced.ru == [0], "[\(pre.reduced.rl), \(pre.reduced.ru)]")
        #expect(lp.maxViolation(at: pre.expandPrimal([0.25, -0.25])).rows <= 1e-7)
    }

    /// The removal tolerance of a row whose entries are all below 1 is smaller than 1e-7
    /// by its largest entry: on `0.001x + 0.001y` it is 1e-10. A gap of 5e-11 in the rows'
    /// units is moved, one of 5e-10 is not (and is far below the verdict's 1e-7).
    @Test func theMoveIsJudgedByTheRemovalToleranceOfEachRow() {
        let moved = Self.run(Self.pair(scale: 1e-3, gap: 5e-8))
        #expect(moved.outcome == .reduced && moved.reduced.m == 1, "\(moved.outcome)")
        let left = Self.run(Self.pair(scale: 1e-3, gap: 5e-7))
        #expect(left.outcome == .reduced && left.reduced.m == 2, "\(left.outcome), \(left.reduced.m) rows")
    }

    // MARK: The end a near multiple gives

    /// `1e6x + 1e6y ∈ [−1, 1]` and `x + (1 − 5e-11)y ≤ 5e-7`, y in [0, 1]: a near multiple
    /// with E = 5e-11. The removed row says `1e6x + 1e6y ≤ 0.5 + 5e-5·y`, so the end the
    /// kept row takes is 0.5 + E/|λ| = 0.50005 (`relaxed_upper_pos`), not 0.5.
    @Test func anEndFromANearMultipleIsMovedOutByItsDeviation() {
        let lp = denseLP(
            rows: [[1e6, 1e6], [1, 1 - 5e-11]], rl: [-1, -inf], ru: [1, 5e-7], c: [0, 0], xl: [-1, 0], xu: [1, 1])
        let pre = Self.run(lp)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1, "\(pre.outcome)")
        #expect(pre.reduced.rl == [-1])
        let upper = pre.reduced.ru.first ?? .nan
        #expect(upper > 0.50005 && upper < 0.500051, "\(upper)")
        // A point at that end is within twice the deviation of the removed row (`merged_point_upper_pos`).
        #expect(lp.maxViolation(at: pre.expandPrimal([upper / 1e6 - 1, 1])).rows <= 1e-7)
    }

    /// The merge test of a near multiple: twice the deviation within the removed row's
    /// removal tolerance. `x + y ≤ 5` and `x + (1 − d)y ≤ 5` with y in [0, 1000]: E = 1000d.
    @Test func aNearMultipleIsMergedWhereTwiceItsDeviationIsWithinTheTolerance() {
        func rows(_ d: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1], [1, 1 - d]], rl: [-inf, -inf], ru: [5, 5], c: [1, 1], xl: [-1000, 0], xu: [1000, 1000])
        }
        let merged = Self.run(rows(4e-11))
        #expect(merged.outcome == .reduced && merged.reduced.m == 1, "E = 4e-8: \(merged.outcome), \(merged.reduced.m) rows")
        let left = Self.run(rows(8e-11))
        #expect(left.outcome == .reduced && left.reduced.m == 2, "E = 8e-8: \(left.outcome), \(left.reduced.m) rows")
    }

    /// The chain of the review of PRE-14.5 ends as one row with the two ends the three rows
    /// give it: 0.500001 from the exact multiple and 0.50005 from the near one.
    @Test func theChainOfTheReviewBecomesOneRow() {
        let pre = Self.run(PRE145ChainVerdictFindingTests.lp)
        #expect(pre.outcome == .reduced && pre.reduced.m == 1, "\(pre.outcome)")
        let (lower, upper) = (pre.reduced.rl.first ?? .nan, pre.reduced.ru.first ?? .nan)
        #expect(lower == 1.000002 / 2 && upper > 0.50005 && upper < 0.500051, "[\(lower), \(upper)]")
    }

    /// An end from a near multiple read by another rule. `1e6x + 1e6y ≤ 10` and
    /// `x + (1 − 5e-11)y ≤ 5e-7` with x ≥ 5.0003e-7 − 0.9 and y in [0.9, 1]: the least
    /// activity of the first row is 0.50003, above the end 0.5 the merge used to store,
    /// and the run ended as infeasible two rules later. The point (5.0003e-7 − 0.9, 0.9)
    /// satisfies both rows, and all seven solves answer "optimal".
    @Test func anEndFromANearMultipleReadByAnotherRuleDoesNotMakeTheModelInfeasible() {
        let lp = denseLP(
            rows: [[1e6, 1e6], [1, 1 - 5e-11]], rl: [-inf, -inf], ru: [10, 5e-7], c: [0, 0],
            xl: [5.0003e-7 - 0.9, 0.9], xu: [1, 1])
        #expect(lp.maxViolation(at: [5.0003e-7 - 0.9, 0.9]).rows == 0)
        let pre = Self.run(lp, rules: Presolve.Options.Rules.all.union([.duplicateRows]))
        #expect(!Self.isInfeasible(pre), "\(pre.outcome)")
    }
}
