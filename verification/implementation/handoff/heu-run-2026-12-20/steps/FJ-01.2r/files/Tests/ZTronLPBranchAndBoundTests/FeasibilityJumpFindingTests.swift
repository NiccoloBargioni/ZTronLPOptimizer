import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// What was found while the state of Feasibility Jump was built (specification v0.2, group
/// FJ-01). Each test says what should hold and fails on the code as it stands.
@Suite struct FeasibilityJumpFindingTests {
    // Seen: `violation(row:)` (Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift,
    // lines 122 to 125) is 0 up to the feasibility tolerance and the whole distance above it, as
    // row FJ-01.2 asks ("zero within the feasibility tolerance"), so it jumps by the tolerance
    // and is not convex in a column's value. §8.3 states that the weighted violation is convex
    // and piecewise linear in one column, and the jump value of FJ-02.3 walks its slope on that.
    // Input: x ≤ 1 on a continuous x in [0, 2], at x = 1 + 0.5e-7, 1 + 2e-7 and half way
    // between: the violations are 0, 2e-7 and 1.25e-7, and 1.25e-7 is above their mean, 1e-7.
    @Test func aRowsViolationIsConvexInAColumnsValue() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [1], xl: [0], xu: [2], integer: [])
        let tolerance = Tolerances.default.primalFeasibility
        func violation(at x: Double) -> Double {
            FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [x]).violation(row: 0)
        }
        let left = 1 + tolerance / 2
        let right = 1 + 2 * tolerance
        let between = violation(at: (left + right) / 2)
        let mean = (violation(at: left) + violation(at: right)) / 2
        #expect(between <= mean, "the violation half way is \(between), above the mean of the ends, \(mean)")
    }

    // Seen: `move(column:to:)` (the same file, line 117) adds the weighted change of each row's
    // violation to `weightedViolation`, and the rounding of those sums stays in the total: after
    // two moves that cancel, the running total is 7.1e-15 where the total computed anew from the
    // activities is 0. A caller that keeps the best total seen reads the same point as two.
    // Input: 0.1x + 0.3y ≤ 1 and 0.7x − 0.2y ≤ 2 on x, y in [0, 100], from (0, 0): x moves to
    // 84.7399882769051 and back to 0. Both activities are 0 again, exactly.
    @Test func theRunningWeightedViolationIsTheOneComputedAnew() {
        let lp = denseMIP(
            c: [0, 0], rows: [[0.1, 0.3], [0.7, -0.2]], rl: [-.infinity, -.infinity], ru: [1, 2], xu: [100, 100],
            integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        engine.move(column: 0, to: 84.7399882769051)
        #expect(engine.violatedRows.count == 2)
        engine.move(column: 0, to: 0)
        #expect(engine.activity == [0, 0])
        let running = engine.weightedViolation
        engine.refreshTotals()
        #expect(running == engine.weightedViolation, "the running total is \(running) and the one computed anew \(engine.weightedViolation)")
    }

    // Seen: the state a run's generator starts from (the same file, line 86) is
    // `seed ^ (run &* 0x9E37_79B9_7F4A_7C15)`, as row FJ-01.5 gives it, and every draw adds that
    // same constant to the state. With seed 0, the default of `BranchAndBound`, the state of run
    // r is r times the constant, so run r + 1 draws what run r draws, one draw later: the runs
    // of §8.3 ("one generator per run") share one stream.
    // Input: seed 0, runs 0 and 1: the draws 2 to 100 of run 0 are the draws 1 to 99 of run 1.
    @Test func twoRunsOfOneSeedDoNotShareTheirDraws() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [0], ru: [1], xu: [1], integer: [0])
        var first = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0).generator
        var second = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 1).generator
        let earlier = (0..<100).map { _ in first.nextUniform() }
        let later = (0..<99).map { _ in second.nextUniform() }
        #expect(Array(earlier.dropFirst()) != later, "run 1 draws the numbers of run 0 from its second draw on")
    }
}
