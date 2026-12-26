import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The two findings of the review of group FJ-04 that were repaired: a candidate's objective is
// the cost of its point, summed anew when the point is stored, and a run makes its gate look
// after a fixed amount of work, not only every so many steps. Each test is the reviewer's, as
// written while it failed; its comment says what was seen before the repair.

extension FeasibilityJumpTests {
    // Seen: a returned candidate's `objective` is the run's running `objective`
    // (Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift, line 505, kept up by
    // `move(column:to:)`, line 414: `objective += c·delta`), not c·x of its values. A column
    // that goes out to a large value and comes back leaves the rounding of the large value in
    // the sum: x in [0.3, ∞) with cost 1 jumps from 0.3 to 1e15 (to satisfy the row) and later
    // back to 0.3 (the objective weight pulls it down, z repairs the row); the delta
    // 0.3 − 1e15 rounds to −999999999999999.75, and the objective at (0.3, 1) is 0.25 where
    // c·x is 0.3. The point passes `IncumbentRule.admits`; its objective is not the point's.
    // `Candidate`'s doc says "c·x there"; `searchRecord` orders the list and applies the 1e-4
    // rule on the running value too.
    // Input: x + 2e15·z ≥ 1e15, x continuous in [0.3, ∞) with cost 1, z binary with cost 0,
    // default start (0.3, 0), seeds 0 to 9, effort 0.001.
    @Test func aCandidatesObjectiveIsTheCostOfItsPoint() async {
        let lp = denseMIP(
            c: [1, 0], rows: [[1, 2e15]], rl: [1e15], ru: [.infinity], xl: [0.3, 0], xu: [.infinity, 1], integer: [1])
        for seed in 0..<10 {
            var gate = WorkGate(deadline: .none)
            let list = await FeasibilityJump.search(lp: lp, seed: UInt64(seed), effort: 0.001, gate: &gate)
            #expect(!list.isEmpty, "seed \(seed): no point")
            for (place, found) in list.enumerated() {
                #expect(IncumbentRule.admits(found.values, on: lp, feasibility: Tolerances.default.primalFeasibility))
                let direct = lp.internalObjective(at: found.values) - lp.c0
                #expect(
                    abs(found.objective - direct) <= 1e-9 * max(1, abs(direct)),
                    "seed \(seed), candidate \(place) at \(found.values): the objective is \(found.objective), c·x is \(direct)")
            }
        }
    }

    // Seen: `run(budget:gate:)` (FeasibilityJump.swift, line 273) ticks the gate once per step,
    // and `WorkGate` checks only every `stride` ticks, a stride it doubles up to 64 while the
    // intervals are short and shrinks only at the next check (WorkGate.swift, `check()`). The
    // steps of one run differ in cost by four orders of magnitude: a move of a column with one
    // entry costs 28 work, a candidate step recomputes every column (n + nnz + 1). After a
    // stretch of cheap moves the stride is long, and the candidate steps that follow run up to
    // a whole stride before the gate looks at the clock: the search returns many steps after
    // its deadline, not one.
    // Input: `reviewFindingModel()`: 25,000 packing rows of 8 entries over 50,000 binaries of
    // cost +1 (never moved), and 257 binaries of cost 0, each alone in a row s ≥ 1: 200,257
    // nonzeros; from 0, seed 0, effort 100. Steps 1 to 257 move one s each; every later step is
    // a candidate step. The deadline is put three and a half candidate steps after the first
    // candidate step begins (timed by hand on the same model; in an optimized build the 257
    // moves take about a millisecond, less than the noise of the first step). The bound asserted is the authors' own
    // (`aDeadlineReturnsTheCandidatesFoundSoFar`): twice the longest uncuttable stretch and 50 ms.
    @Test func aDeadlineEndsTheSearchWithinAStepAfterCheapSteps() async {
        let lp = reviewFindingModel()
        #expect(lp.nnz >= 200_000, "the model has \(lp.nnz) nonzeros")
        // By hand: when the first candidate step begins, and what one costs.
        var counting = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        var moves = 0
        while counting.step() == .moved { moves += 1 }
        let before = Deadline.now
        #expect(counting.step() == .candidate)
        let candidateStep = Double(Deadline.now - before) / 1e9
        #expect(moves == 257, "\(moves) moves before the first candidate")
        let begun = Deadline.now
        var timed = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        for _ in 0..<moves { _ = timed.step() }
        let transition = Deadline.now - begun

        #if DEBUG
        let latencyBound = 0.800 * LivenessHarness.instrumentationScale
        #else
        let latencyBound = 0.200 * LivenessHarness.instrumentationScale
        #endif
        let allowed = 2 * candidateStep + 0.050
        let start = Deadline.now
        let deadline = Deadline(uptimeNanoseconds: start + transition + UInt64(candidateStep * 3.5e9))
        var gate = WorkGate(deadline: deadline)
        let record = await FeasibilityJump.searchRecord(lp: lp, seed: 0, effort: 100, gate: &gate)
        let late = Double(Int64(bitPattern: Deadline.now &- (deadline.uptimeNanoseconds ?? 0))) / 1e9
        print("aDeadlineEndsTheSearchWithinAStepAfterCheapSteps: nnz \(lp.nnz), transition \(Double(transition) / 1e6) ms, candidate step \(candidateStep * 1000) ms, returned \(late * 1000) ms after the deadline (\(late / candidateStep) candidate steps), LatencyBounds.max \(latencyBound * 1000) ms, gate checks \(gate.checks), runs \(record.runs)")
        #expect(late <= allowed, "the search returned \(late * 1000) ms after its deadline, \(late / candidateStep) candidate steps of \(candidateStep * 1000) ms; allowed \(allowed * 1000) ms")
    }
}

/// 25,000 packing rows of 8 entries over 50,000 binaries of cost +1, every row Σ a·x ≤ 0.4·Σ a,
/// and 257 binaries of cost 0, each alone in a row s ≥ 1 (violated at the start).
private func reviewFindingModel() -> CompiledLP {
    let rows = 25_000
    let columns = 50_000
    let cheap = 257
    var entries: [(row: Int, col: Int, value: Double)] = []
    var state: UInt64 = 12_345
    func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state >> 33
    }
    var rl = [Double](repeating: -.infinity, count: rows + cheap)
    var ru = [Double](repeating: 0, count: rows + cheap)
    for i in 0..<rows {
        var used: [Int] = []
        var sum = 0.0
        while used.count < 8 {
            let j = Int(next() % UInt64(columns))
            if !used.contains(j) {
                used.append(j)
                let v = Double(1 + next() % 20)
                entries.append((i, j, v))
                sum += v
            }
        }
        ru[i] = (0.4 * sum).rounded(.down)
    }
    for k in 0..<cheap {
        entries.append((rows + k, columns + k, 1))
        rl[rows + k] = 1
        ru[rows + k] = .infinity
    }
    let n = columns + cheap
    let c = [Double](repeating: 1, count: columns) + [Double](repeating: 0, count: cheap)
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows + cheap, cols: n, entries), c: c,
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), rl: rl, ru: ru,
        integerColumns: (0..<n).map { Int32($0) })
}
