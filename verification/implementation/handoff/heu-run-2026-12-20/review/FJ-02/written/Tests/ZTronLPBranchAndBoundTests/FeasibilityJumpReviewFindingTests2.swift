import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// What the review of group FJ-02 (the jump values and scores of Feasibility Jump,
/// specification v0.2 §8.3, rows FJ-02.1 to FJ-02.6) found. Each test says what should hold
/// and fails on the code as it stands.
@Suite struct FeasibilityJumpReviewFindingTests2 {
    // Seen: `jumpValue(continuous:)` (Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift,
    // `breakpoints(column:)` line 196 and the walk, lines 241 to 247) keeps the slope as one
    // running sum of the products w·abs(a). When the weights are more than 2⁵³ apart, the small
    // product is lost in the large one: the base slope −1e17 − 1 is −1e17, and after the end of
    // the heavy row the slope reads exactly 0 where it is −1. The walk takes [5, 7] for a level
    // stretch of least values and returns its end nearest the current value, 5, where the light
    // row is still violated by 2; at 7 no row is violated. From 5 the jump value is 5 and the
    // score 0, so the column is not in the set of positive scores (FJ-03.1) although moving it
    // to 7 gains 2: the column waits for a weight bump of the light row by more than half an
    // ulp of 1e17 (8). In a run that bump is the next local minimum, since the increment then is
    // of the order of the heavy weights; the spread itself comes from a row satisfied since the
    // start (weight 1, rescaled with the others at 1e20) beside rows bumped some 3,700 times.
    // The same loss reaches the integer jump value, whose p is this walk's.
    // Input: x in [0, 10], the rows x ≥ 5 at weight 1e17 and x ≥ 7 at weight 1, from 0 and
    // from 5; continuous and integer.
    @Test func theJumpValueIsLeastWhenTheWeightsAreFarApart() {
        let infinity = Double.infinity
        for integer in [false, true] {
            let label = integer ? "integer" : "continuous"
            let lp = denseMIP(
                c: [0], rows: [[1], [1]], rl: [5, 7], ru: [infinity, infinity], xl: [0], xu: [10],
                integer: integer ? [0] : [])
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
            engine.weights = [1e17, 1]
            engine.refreshTotals()
            engine.recompute(column: 0)
            #expect(engine.jumpValue == [7], "\(label), from 0: the jump value is \(engine.jumpValue), the least value is at 7")
            engine.move(column: 0, to: 5)
            engine.recompute(column: 0)
            #expect(engine.violatedRows == [1])
            #expect(engine.score == [2], "\(label), from 5: the score is \(engine.score); moving to 7 gains 2")
        }
    }

    // Seen: `recompute(column:)` (the same file, lines 325 to 336) stores a positive score for
    // a column that was just moved to its own jump value, with nothing else changed. The end
    // of the equality row is recomputed from the activity the move left, (2.6 − rest)/0.5 with
    // rest = activity − 0.5·x, and comes out one ulp away from the value the column has; moving
    // there lowers the computed violation by a rounding residue, and the score is that. In exact
    // arithmetic the column is at its minimum and the score is 0. A positive score puts the
    // column into the set FJ-03.1 keeps, so a run can spend moves of one ulp where it should be
    // at a local minimum and bump the weights. Measured: in 100 greedy descents on random models
    // with 3 to 8 rows and columns, 478 moves had a score below 1e-9; every descent ended. HiGHS
    // never offers a value within its equality tolerance (1e-5) of the current one
    // (`JumpMove::updateValue`, the tests `eq(bestValue, varIncumbentValue, equalityTolerance)`).
    // Input: 0.5x + 0.5y = 2.6 and 0.5x − 0.5y ≤ 3 on x, y in [−10, 10], from (0, 1.1).
    @Test func aColumnAtItsJumpValueHasNoPositiveScore() {
        let lp = denseMIP(
            c: [0, 0], rows: [[0.5, 0.5], [0.5, -0.5]], rl: [2.6, -.infinity], ru: [2.6, 3], xl: [-10, -10],
            xu: [10, 10], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [0, 1.1])
        engine.recompute(column: 0)
        let first = engine.jumpValue[0]
        #expect(engine.score[0] > 0, "the first move gains \(engine.score[0])")
        engine.move(column: 0, to: first)
        engine.recompute(column: 0)
        #expect(
            engine.score[0] <= 0,
            "after the move to \(first) the jump value is \(engine.jumpValue[0]) and the score \(engine.score[0])")
    }
}
