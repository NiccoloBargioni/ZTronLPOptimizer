import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// What the review of group FJ-03 (the scores, moves and weights of Feasibility Jump,
/// specification v0.2 §8.3) found. Each test says what should hold and fails on the code as
/// it stands.
@Suite struct FeasibilityJumpReviewFindingTests3 {
    // Seen: `recompute(column:)` (Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift,
    // lines 501–513) stores as the score whatever `0 − change(column:to:)` gives, and
    // `noteScore` (line 545) puts the column into `good` when that is above 0, however small.
    // A jump value that differs from the current value by rounding alone (an interval end
    // recomputed from an activity that carries rounding) then scores a rounding residue, and
    // `step()` (line 242) moves the column by a few units in the last place instead of
    // reaching the local minimum. HiGHS refuses a jump value within `equalityTolerance` (its
    // `epsilon`) of the current value (`feasibilityjump.hh`, `updateValue`, the `eq` tests).
    // Input: 0.3x + 0.3y ≥ 0.7 and −0.7 ≤ 0.3x − 0.3y ≤ 0.7, x and y continuous in [−10, 10],
    // no costs, from (0, 0), seed 0. Step 1 moves x to 2.3333333333333335; no row is violated
    // there (the second row is over its side by 1.1e-16). Step 2 moves y from 0 to 3.7e-16 on
    // the score 1.1e-16, and only step 3 stores the candidate.
    // Measured on 300 random models of 2 to 6 columns and 2 to 8 rows, 5,000 steps each:
    // 101,128 of 555,115 moves (18 %) changed their column by at most 1e-9 relative, in 188
    // models; they took 3,362,448 of 29,607,624 work units (11 %); the longest unbroken run of
    // such moves was 378 steps.
    @Test func aPointWhereOnlyRoundingCanBeGainedIsALocalMinimum() {
        let lp = denseMIP(
            c: [0, 0], rows: [[0.3, 0.3], [0.3, -0.3]], rl: [0.7, -0.7], ru: [.infinity, 0.7], xl: [-10, -10],
            xu: [10, 10], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [0, 0])
        let first = engine.step()
        #expect(first == .moved && engine.values == [2.3333333333333335, 0] && engine.violatedRows.isEmpty)
        let before = engine
        let second = engine.step()
        #expect(
            second == .candidate,
            "step 2 is \(second): y moved from 0 to \(engine.values[1]) on the score \(before.score[1])")
    }

    // Seen: the same residue scores (finding above) let a column move back to the value it
    // left with no local minimum between: `step()` (line 242) moves column 3 from
    // −1.5912650114048146 to −1.5912650114048141 at step 1843 on the score 1.1e-12 and back
    // at step 1844 on the score 3.1e-12, each time the only good column, with a total near
    // −1.5e4. In exact arithmetic every move lowers the total with the weights fixed, so no
    // point can come back before a bump; here one does. The author's suspicion (a stretch
    // whose slope is 0 only up to rounding) is not the mechanism: the sign of that slope does
    // not change as the column moves along the stretch, so it gives one move to the far end
    // and none back. Measured on the 300 models above: 13 such returns in 1,500,000 steps; the
    // run left each cycle after one return, because another column became good or a bump
    // came.
    // Input: the model below (5 columns in [−10, 10], column 4 integer, 6 rows), seed 17,
    // run 0, from the default start, 1,844 steps.
    @Test func noPointComesBackBetweenTwoLocalMinima() {
        let infinity = Double.infinity
        let lp = denseMIP(
            c: [-1.2193670333463609, 0, 0, 0, 1.983907251644935],
            rows: [
                [0.3, 0.2, 0, 0, -2.9], [-1, 0, 1, 3, -0.1], [-1, 1, -0.1, 1, 0], [0.1, 0, 0.1, -0.7, 0],
                [0.2, 0.3, 0, 1, -0.1], [0.3, 0.1, 0, 0, 0.2],
            ],
            rl: [0.10971371230539351, -0.10597074219347924, 4.065905295148667, 2.2381119776692255, -infinity, 1.4944696765082854],
            ru: [2.842042797468186, 0.25350016335852865, 4.065905295148667, infinity, 4.900701313122623, infinity],
            xl: [Double](repeating: -10, count: 5), xu: [Double](repeating: 10, count: 5), integer: [4])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 17, run: 0)
        var seen: [[Double]] = [engine.values]
        for step in 1...1_844 {
            let before = engine
            if engine.step() == .moved {
                let column = (0..<lp.n).first { engine.values[$0] != before.values[$0] } ?? -1
                #expect(
                    !seen.contains(engine.values),
                    "step \(step): column \(column) moved from \(before.values[max(column, 0)]) back to \(engine.values[max(column, 0)]) on the score \(before.score[max(column, 0)]), with no local minimum since that point")
                seen.append(engine.values)
            } else {
                seen = [engine.values]
            }
        }
    }
}
