import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// What the review of group FJ-01 (the state of Feasibility Jump, specification v0.2 §8.3)
/// found. Each test says what should hold and fails on the code as it stands.
@Suite struct FeasibilityJumpReviewFindingTests {
    // Seen: `FeasibilityJump.init` (Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift,
    // line 64) keeps an integer column between `ceil(xl)` and `floor(xu)` exactly. HiGHS widens
    // both by its tolerance first (`HighsFeasibilityJump.cpp`: `std::ceil(lower - feastol)`,
    // `std::floor(upper + feastol)`), and `IncumbentRule.admits` meets a column bound within the
    // feasibility tolerance. So an integer the incumbent rule accepts is out of the run's reach.
    // Input: x integer on [0, 3 − 1e-9], the row x ≥ 2.5. The point x = 3 is admitted, and it
    // is the only admitted point; the run started from it moves x to 2, where the row is
    // violated, and no value the run may give x satisfies the row.
    @Test func anIntegerWithinTheToleranceOfABoundIsAValueOfTheColumn() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [2.5], ru: [.infinity], xl: [0], xu: [3 - 1e-9], integer: [0])
        let feasibility = Tolerances.default.primalFeasibility
        #expect(IncumbentRule.admits([3], on: lp, feasibility: feasibility), "the incumbent rule admits x = 3")
        let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [3])
        #expect(engine.values == [3], "the start x = 3 became \(engine.values)")
        #expect(engine.violatedRows.isEmpty, "the rows \(engine.violatedRows) are violated at the start")
    }

    // Seen: the doc comment of `FeasibilityJump` (the same file, lines 6–7) says the state has
    // "a value for every column, inside its bounds and integral on the integer columns". An
    // integer column with no integer between its bounds stands at `floor(xu)`, below its lower
    // bound (line 64; the comment of `init`, line 49, says so), and a continuous column with
    // crossed bounds stands at `xu`, below `xl` (line 62).
    // Input: an integer column on [1.2, 1.8] (it gets 1) and a continuous one on [2, 1] (it
    // gets 1).
    @Test func everyValueOfTheStateIsInsideItsBounds() {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [0], ru: [10], xl: [1.2, 2], xu: [1.8, 1], integer: [0])
        let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        for j in 0..<lp.n {
            #expect(
                lp.xl[j] <= engine.values[j] && engine.values[j] <= lp.xu[j],
                "column \(j) is at \(engine.values[j]), outside [\(lp.xl[j]), \(lp.xu[j])]")
        }
    }

    // Seen: `move(column:to:)` (the same file, lines 108–121) takes a value that is not finite
    // and adds `a·(value − old)` to each activity. A move to +∞ makes the activity +∞; the next
    // move adds −∞ and the activity is NaN for good. `violation(row:)` of a NaN activity is NaN
    // (line 128), NaN is not above the tolerance, and the row leaves `violatedRows` although
    // it is violated: the list then reads "no row is violated", the signal of a candidate.
    // Input: x ≥ 0 continuous, the row x ≤ 1; x moves to +∞ (inside the bounds [0, +∞]) and
    // then to 5. The activity is NaN, not 5, and the violated list is empty, not [0].
    @Test func aMoveToANonFiniteValueLeavesTheStateCurrent() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [1], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        engine.move(column: 0, to: .infinity)
        engine.move(column: 0, to: 5)
        #expect(engine.activity == [5], "the activity after the moves is \(engine.activity)")
        #expect(engine.violatedRows == [0], "the violated rows are \(engine.violatedRows) at x = 5 on x ≤ 1")
    }
}
