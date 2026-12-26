import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

// What the review of group FJ-01 added to `FeasibilityJumpTests`: checks that an error in the
// state of Feasibility Jump would pass every test of the group without.

extension FeasibilityJumpTests {
    // Gap 1: the integer start is rounded to the nearest integer (row FJ-01.1, the comment of
    // `init`). `theStartPointIsInsideTheBounds` accepts any integer less than 1 from the
    // clamped start, so a start rounded down (or up) passes it.
    @Test func anIntegerStartIsRoundedToTheNearestInteger() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [100], xl: [0], xu: [10], integer: [0])
        for (start, nearest) in [(2.7, 3.0), (2.2, 2.0), (6.9, 7.0), (6.1, 6.0)] {
            let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [start])
            #expect(engine.values == [nearest], "the start \(start) became \(engine.values)")
        }
    }

    // Gap 2: a row is violated when its violation is above the feasibility tolerance, not when
    // it equals it (row FJ-01.2; HiGHS `score < -violationTolerance`; `IncumbentRule.admits`
    // meets a row within the tolerance). The tests of the group try a violation of half and
    // of twice the tolerance only.
    @Test func aViolationEqualToTheToleranceIsNotViolated() {
        let tolerance = Tolerances.default.primalFeasibility
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [0], xl: [0], xu: [1], integer: [])
        let atStart = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [tolerance])
        #expect(atStart.violation(row: 0) == tolerance)
        #expect(atStart.violatedRows.isEmpty, "a violation equal to the tolerance is listed at the start")
        var moved = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        #expect(moved.values == [0])
        moved.move(column: 0, to: tolerance)
        #expect(moved.violation(row: 0) == tolerance)
        #expect(moved.violatedRows.isEmpty, "a violation equal to the tolerance is listed after a move")
        moved.move(column: 0, to: 2 * tolerance)
        #expect(moved.violatedRows == [0])
    }

    // Gap 3: of two bounds as near to zero, the default start takes the lower one (the comment
    // of `init`). The random models of the group never have two bounds of equal magnitude.
    @Test func theDefaultStartTakesTheLowerOfTwoBoundsAsNearToZero() {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-10], ru: [10], xl: [-3, -2.5], xu: [3, 2.5], integer: [1])
        let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        #expect(engine.values == [-3, -2], "the default start is \(engine.values)")
    }
}
