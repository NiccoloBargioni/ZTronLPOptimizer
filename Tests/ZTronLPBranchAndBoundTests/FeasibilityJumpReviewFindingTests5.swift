import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the review of repair FJ-04.R1 (Feasibility Jump: the objective of a candidate and the
/// gate's look by work, specification v0.2 §8.3) found. Each test says what should hold and
/// fails on the code as it stands.
@Suite struct FeasibilityJumpReviewFindingTests5 {
    // Seen: the forced look of `run(budget:gate:)` (FeasibilityJump.swift, lines 286–295)
    // counts work from `checkedAt`, a local of each run that starts at 0, and a run forces a
    // look only once its own `work` reaches `checkInterval` before a step. A run that ends
    // (stalled or at its budget) below that never forces one, and the next run starts its
    // count again: a chain of short runs passes with the gate's own count alone, however much
    // work the chain does, and the admits passes and engine starts between the runs pass with
    // it. Such a chain is what every search ends with once a run has found a feasible point:
    // each later run starts feasible, can never lower its unit violation below 0, and stalls
    // after a quarter of what is left.
    // Input: 2,000 binaries of cost +1, one row x0 ≤ 1 (nnz 1); start 0 is feasible; every step
    // is a candidate step of 2,002 work. Effort 0.039 (budget 39,007): 9 runs of 5, 4, 3, 2, 2,
    // 1, 1, 1, 1 steps (20 in all), none reaching 10,000 work before a step. The gate has a
    // long count (127 ticks first, so its stride is 64) and its stop flag is raised before the
    // search: the search does all 9 runs, about 41,000 work, and ends at its budget, where the
    // rule's aim is a stop within `checkInterval` work and one step (12,030 here).
    @Test func aRaisedStopEndsTheSearchWithinTheIntervalAndAStepAcrossRestarts() async {
        let n = 2_000
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, [(0, 0, 1)]), c: [Double](repeating: 1, count: n),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), rl: [-.infinity], ru: [1],
            integerColumns: (0..<n).map { Int32($0) })
        let limit = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0).stepWorkLimit
        let flag = StopFlag()
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        for _ in 0..<127 { try? await gate.tick() }
        let checksBefore = gate.checks
        flag.set()
        let record = await FeasibilityJump.searchRecord(lp: lp, seed: 0, effort: 0.039, gate: &gate)
        let total = record.runs.reduce(0) { $0 + $1.work }
        #expect(
            record.runs.last?.end == .stopped && total < FeasibilityJump.checkInterval + limit,
            "with the stop flag raised the search did \(record.runs.count) runs and \(total) work (allowed \(FeasibilityJump.checkInterval + limit)), the last ended \(String(describing: record.runs.last?.end)); gate checks \(checksBefore) before, \(gate.checks) after; runs \(record.runs.map(\.work))")
    }
}
