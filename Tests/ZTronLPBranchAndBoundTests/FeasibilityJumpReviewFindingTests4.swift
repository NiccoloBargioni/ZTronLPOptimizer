import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the review of group FJ-04 (the run under a work budget, the restarts, the acceptance,
/// determinism and a deadline of Feasibility Jump, specification v0.2 §8.3) found. Each test
/// says what should hold and fails on the code as it stands.
@Suite struct FeasibilityJumpReviewFindingTests4 {
    // Seen: `stepWorkLimit` (FeasibilityJump.swift, lines 176–180) is samples + n + m + 4·nnz,
    // and the doc comments of `run(budget:gate:)` (lines 254–255) and of `searchRecord` (lines
    // 335–336) say the work at return is below the budget plus that limit. The bound needs that
    // no column has two stored entries in one row (`reports/lean-report.md`, `step_le_D`,
    // `dup_counterexample`); `jump(column:to:)` (line 448) walks a row once for every stored
    // entry of the moved column in it. The public `SparseCSC.init` (SparseCSC.swift, lines
    // 18–28) accepts repeated entries and `CompiledLP.init` takes them.
    // Input: a 1×1 matrix whose one column holds 7 stored entries 1 in row 0, 7 ≤ row ≤ 7,
    // x continuous in [0, 10], cost 0, from 0, seed 0. The first step adds 71 against a limit
    // of 55 (one move 64); a run of budget 8 returns at 78, above 8 + 55 = 63.
    @Test func oneStepAddsNoMoreThanItsLimitWhenAColumnRepeatsARow() async {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 7], rowIndex: [Int32](repeating: 0, count: 7), values: [Double](repeating: 1, count: 7))
        let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [10], rl: [7], ru: [7])
        #expect(lp.nnz == 7 && lp.aT.nnz == 7)
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        let limit = engine.stepWorkLimit
        let before = engine.work
        let kind = engine.step()
        #expect(kind == .moved)
        #expect(engine.work - before <= limit, "the first step added \(engine.work - before), the limit is \(limit)")

        var running = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        var gate = WorkGate(deadline: .none)
        let end = await running.run(budget: 8, gate: &gate)
        #expect(running.work <= 8 + running.stepWorkLimit, "the run of budget 8 ended (\(end)) at \(running.work), above 8 + \(running.stepWorkLimit)")
    }

    // Seen: `run(budget:gate:)` (FeasibilityJump.swift, lines 282–286) keeps a candidate when it
    // improves on the last one the run kept, admitted or not; `searchRecord` (lines 364–370)
    // asks `IncumbentRule.admits` only afterwards. A run whose first candidate the rule refuses
    // keeps no later candidate that is not better than it by 1e-4, admitted or not, and every
    // restart starts from that refused point (line 373) and finds it again first. The run
    // calls a row satisfied within `primalFeasibility` absolute (line 830); the rule measures
    // a row in its own units (`IncumbentRule.swift`, line 54), here 1000 times tighter.
    // Input: x binary cost −1, y in [0, 1] cost −1e-6, v in [0, 1] cost 1, u in [0, 0];
    // x ≥ 1; −0.001x + 0.001y ≥ −0.001 + 5e-8; 0.001y − 0.001v + u ≤ 0; default start 0, seed 0,
    // effort 0.01. Step 1 moves x to 1; at (1, 0, 0, 0) the second row is 5e-8 short, within the
    // run's tolerance, so step 2 stores it as the run's first candidate (objective −1), which
    // the rule refuses (5e-8 against 1e-10). Step 3 moves y to 5e-5 and step 4 stores
    // (1, 5e-5, 0, 0) (objective −1 − 5e-11), which the rule admits; it is not better by 1e-4,
    // so no run keeps it. The search returns no point.
    @Test func anAdmissiblePointARunStoresIsNotLostBehindARefusedOne() async {
        let infinity = Double.infinity
        let lp = denseMIP(
            c: [-1, -1e-6, 1, 0], rows: [[1, 0, 0, 0], [-0.001, 0.001, 0, 0], [0, 0.001, -0.001, 1]],
            rl: [1, -0.001 + 5e-8, -infinity], ru: [infinity, infinity, 0], xl: [0, 0, 0, 0], xu: [1, 1, 1, 0],
            integer: [0])
        let feasibility = Tolerances.default.primalFeasibility
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        let kinds = (0..<4).map { _ in engine.step() }
        #expect(kinds == [.moved, .candidate, .moved, .candidate], "the steps were \(kinds)")
        #expect(!IncumbentRule.admits([1, 0, 0, 0], on: lp, feasibility: feasibility), "the first candidate is admitted")
        let second = engine.candidate
        #expect(second != nil && IncumbentRule.admits(second!.values, on: lp, feasibility: feasibility), "the second candidate \(String(describing: second)) is not admitted")

        var gate = WorkGate(deadline: .none)
        let record = await FeasibilityJump.searchRecord(lp: lp, seed: 0, effort: 0.01, gate: &gate)
        #expect(!record.candidates.isEmpty, "the search returned no point after \(record.runs.count) runs; an admitted point of objective \(second?.objective ?? .nan) was stored by run 0")
    }
}
