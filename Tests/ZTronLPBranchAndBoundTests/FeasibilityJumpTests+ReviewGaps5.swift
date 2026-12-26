import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Gaps the review of repair FJ-04.R1 closed: an error in the repair that every test of
// `FeasibilityJumpTests` passed before.

extension FeasibilityJumpTests {
    // The forced look of `run(budget:gate:)` counts the run's start: `checkedAt` starts at 0,
    // not at the start's `work` (lp.nnz). On a model of `checkInterval` stored entries a stop
    // raised before the search, with the gate's own count long (127 ticks first, stride 64),
    // ends run 0 before its first step, at the start's work. Counting from the start's work
    // instead (`var checkedAt = work`) lets the first step, a recomputation of every column and
    // a candidate (about 3·nnz), run past the stop.
    // Input: `checkInterval` binaries of cost +1, each alone in a row x_j ≤ 1; start 0 is
    // feasible; effort 1.
    @Test func aStopBeforeTheSearchEndsTheFirstRunAtItsStartWhenTheStartReachesTheInterval() async {
        let n = FeasibilityJump.checkInterval
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: n, cols: n, (0..<n).map { (row: $0, col: $0, value: 1.0) }),
            c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: -.infinity, count: n), ru: [Double](repeating: 1, count: n),
            integerColumns: (0..<n).map { Int32($0) })
        #expect(lp.nnz == n)
        let flag = StopFlag()
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        for _ in 0..<127 { try? await gate.tick() }
        flag.set()
        let record = await FeasibilityJump.searchRecord(lp: lp, seed: 0, effort: 1, gate: &gate)
        #expect(
            record.runs == [FeasibilityJump.RunRecord(index: 0, work: lp.nnz, end: .stopped)],
            "runs \(record.runs)")
        #expect(record.candidates.isEmpty, "\(record.candidates.count) candidates after a stop before any step")
    }
}
