import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What was found while the state of Feasibility Jump was built (specification v0.2, group
/// FJ-01). Each test says what should hold and fails on the code as it stands. A test leaves
/// this file when its finding is repaired or decided (`aRowsViolationIsConvexInAColumnsValue`
/// left on 2026-12-20 for `FeasibilityJumpTests`: row FJ-01.2 was amended, §13.17 item 54 (c)).
@Suite struct FeasibilityJumpFindingTests {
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

    // Found while the jump values were built (group FJ-02).

    // Seen: `breakpoints(column:)` (`FeasibilityJump.swift`, its loop over the column) gives a
    // row whose lower side is above its upper side its two ends as breakpoints, as it does for
    // a row in order, and the walk of `jumpValue(continuous:)` then counts the row by the sum
    // of its distances from the two ends: level between them. The row's violation,
    // max(rl − activity, activity − ru, 0), has its least value half way between them instead.
    // The model the walk rests on assumes the sides in order (`FeasibilityJump.lean`, `B_split`
    // and `Ordered`), and `CompiledLP` accepts sides that are crossed (`CrossedBounds.swift`,
    // lines 3 to 7). The score stays what the move gains; the jump value is not where the
    // column's function is least.
    // Input: 6 ≤ x ≤ 2 on x in [0, 10], from 0: the jump value is 2, where the violation is 4;
    // at 4 the violation is 2.
    @Test func theJumpValueOfACrossedRowIsWhereItsViolationIsLeast() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [6], ru: [2], xl: [0], xu: [10], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        engine.recompute(column: 0)
        #expect(engine.jumpValue == [4], "the jump value is \(engine.jumpValue) and the violation is least at 4")
    }

    // Seen: `jumpValue(continuous:)` takes a stretch for level when the slope it has summed is
    // exactly 0. The base slope subtracts the products w·abs(a) of the rows with a lower end in
    // the column's order and the walk adds them back one by one, so on the stretch where no
    // row is violated the sum is 0 only up to rounding: here it is −1.1e-16, the walk goes on
    // to the far end of the stretch, and the tie rule of row FJ-02.5 (the value nearest the
    // current one) is not applied. With the weights 0.7, 0.1 and 0.3 the sum is +5.6e-17 and the
    // value is the near end, 3. Both ends are least values, so the score is right (0); the
    // stored jump value is not the row's.
    // Input: x ≥ 1 at weight 0.1, x ≥ 2 at 0.2, x ≥ 3 at 0.3 and x ≤ 8 at 1, x in [0, 10] at 5:
    // no row is violated on [3, 8] and the jump value is 8.
    @Test func aStretchWithNoViolatedRowKeepsTheCurrentValue() {
        let infinity = Double.infinity
        let lp = denseMIP(
            c: [0], rows: [[1], [1], [1], [1]], rl: [1, 2, 3, -infinity], ru: [infinity, infinity, infinity, 8],
            xl: [0], xu: [10], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [5])
        engine.weights = [0.1, 0.2, 0.3, 1]
        engine.refreshTotals()
        engine.recompute(column: 0)
        #expect(engine.jumpValue == [5], "the jump value is \(engine.jumpValue) from 5, with no row violated on [3, 8]")
    }

    // Found while the run under a budget was built (group FJ-04).

    // Seen: `move(column:to:)` adds the change of each row's violation to `unitViolation` in the
    // pass that keeps `weightedViolation`, and the rounding of those sums stays in it as it
    // does there (the first test of this file). `run(budget:gate:)` counts a quarter of its
    // budget from the last step after which `unitViolation` was below every value before it,
    // so the rounding alone can make a point the run has been at a new best, or keep a return
    // to the best point from being one.
    // Input: that test's. 0.1x + 0.3y ≤ 1 and 0.7x − 0.2y ≤ 2 on x, y in [0, 100], from (0, 0):
    // x moves to 84.7399882769051 and back to 0. Both activities are 0 again, exactly, and the
    // running violation at unit weights is 7.1e-15 where the one computed anew is 0.
    @Test func theRunningUnitViolationIsTheOneComputedAnew() {
        let lp = denseMIP(
            c: [0, 0], rows: [[0.1, 0.3], [0.7, -0.2]], rl: [-.infinity, -.infinity], ru: [1, 2], xu: [100, 100],
            integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        #expect(engine.unitViolation == 0 && engine.bestUnitViolation == 0)
        engine.move(column: 0, to: 84.7399882769051)
        engine.move(column: 0, to: 0)
        #expect(engine.activity == [0, 0])
        let running = engine.unitViolation
        engine.refreshTotals()
        #expect(running == engine.unitViolation, "the running violation is \(running) and the one computed anew \(engine.unitViolation)")
    }

    // Seen: row FJ-04.5 asks that a search with a deadline of 50 ms on a model of at least
    // 200,000 nonzeros returns within `LatencyBounds` of the deadline. It does not. The gate is
    // asked before every step (`run(budget:gate:)`), but a step is not cut short, and on this
    // model one step is long: the engine's start and the first step (every column recomputed)
    // take 1.3 s in a debug build, and every later step about 0.6 s (a move recomputes each
    // column of each row of the moved column, and the rows are dense). The search returns when
    // the step it is in is over.
    // Input: `InstanceGenerator.randomMILP(rows: 500, columns: 900, seed: 20)`, 225,317
    // nonzeros, effort 100, seeds 0 to 4. `LatencyBounds.max` (`ZTronLPLivenessTests`, which that
    // target does not export; it is 0.8 s in a debug build and 0.2 s in an optimized one, times
    // the instrumentation scale) is copied here as `latencyBound`.
    // Measured, ms after the deadline, five searches each. Debug: 1584.6, 1737.8, 1762.4, 1859.0,
    // 1726.0 in a first run and 947.6, 949.7, 940.4, 938.4, 941.7 in a second, against a bound of
    // 800: the test fails. Release: 10.2, 2.6, 9.5, 10.1, 3.2 against 200 (and 5.0, 4.9, 4.9, 6.5,
    // 35.2 in the green test of the suite beside the row's, which holds in both builds): in an
    // optimized build the row's test passes, so the finding is that of the unoptimized build.
    @Test func aDeadlineEndsTheRun() async {
        #if DEBUG
        let latencyBound = 0.800 * LivenessHarness.instrumentationScale
        #else
        let latencyBound = 0.200 * LivenessHarness.instrumentationScale
        #endif
        let lp = InstanceGenerator.randomMILP(rows: 500, columns: 900, seed: 20, integerFraction: 1, upper: 1)
        #expect(lp.nnz >= 200_000, "the model has \(lp.nnz) nonzeros")
        let feasibility = Tolerances.default.primalFeasibility
        var latencies: [Double] = []
        for attempt in 0..<5 {
            let deadline = Deadline.after(seconds: 0.050)
            var gate = WorkGate(deadline: deadline)
            let list = await FeasibilityJump.search(lp: lp, seed: UInt64(attempt), effort: 100, gate: &gate)
            let late = Double(Int64(bitPattern: Deadline.now &- (deadline.uptimeNanoseconds ?? 0))) / 1e9
            latencies.append(late)
            #expect(late <= latencyBound, "attempt \(attempt): the search returned \(late * 1000) ms after its deadline, bound \(latencyBound * 1000) ms")
            for (place, found) in list.enumerated() {
                #expect(IncumbentRule.admits(found.values, on: lp, feasibility: feasibility), "attempt \(attempt), candidate \(place) is not admitted")
            }
        }
        print("aDeadlineEndsTheRun: ms after the deadline \(latencies.map { String(format: "%.1f", $0 * 1000) }), bound \(latencyBound * 1000) ms")
    }
}
