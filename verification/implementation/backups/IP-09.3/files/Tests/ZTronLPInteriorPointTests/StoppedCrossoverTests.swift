import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

// README §2.5: `InteriorPoint` never returns `.feasible`; a limit or a cancellation gives
// `.noSolution`. The simplex that finishes a run of the interior point (crossover-lite, or the
// run that decides a stall) reports `.feasible(stoppedBy:)` when it is stopped at a feasible
// vertex. These tests keep that record from becoming the strategy's answer.

/// The model of finding A3-04, 68 × 908 for (8, 30): a Hilbert equality block H·x = H·1, on
/// which the interior point stalls, beside an assignment block with tied costs, on which the
/// simplex that finishes from the last iterate needs pivots.
private func stallPlusAssignment(hilbert order: Int, assignment size: Int) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    var c: [Double] = []
    var b: [Double] = []
    for i in 0..<order {
        var sum = 0.0
        for j in 0..<order {
            let value = 1 / Double(i + j + 1)
            entries.append((i, j, value))
            sum += value
        }
        b.append(sum)
    }
    // The Hilbert matrix is symmetric: the cost of column j is the sum of row j.
    c.append(contentsOf: b)
    for i in 0..<size {
        for j in 0..<size {
            let column = order + i * size + j
            c.append(Double((i * 7 + j * 3) % 4))
            entries.append((order + i, column, 1))
            entries.append((order + size + j, column, 1))
        }
    }
    b.append(contentsOf: [Double](repeating: 1, count: 2 * size))
    let n = c.count
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: order + 2 * size, cols: n, entries), c: c,
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n), rl: b, ru: b)
}

@Suite struct StoppedCrossoverTests {
    /// Time limits spread over the length of a free run: some land in the interior point,
    /// some in the simplex that finishes the stall.
    @Test func aLimitInsideTheFinishingSimplexIsNeverAnsweredFeasible() async throws {
        let lp = stallPlusAssignment(hilbert: 8, assignment: 30)
        let strategy = InteriorPoint()
        _ = try await strategy.solve(lp)  // the first solve pays one-time costs
        let free = try await strategy.solve(lp)
        // The scan means something only when the simplex finished a stalled run.
        try #require(free.status == .optimal && free.crossover != nil, "free run: \(free.status)")
        #expect(free.warnings.contains { $0.contains("stalled") }, "the interior point did not stall on this model")

        var seen: [(limit: Double, status: SolveStatus)] = []
        for _ in 0..<2 {
            for k in 1...30 {
                let limit = free.seconds * Double(k) / 30
                var context = SolveContext()
                context.timeLimit = limit
                let analysis = try await strategy.solve(lp, context: context)
                seen.append((limit, analysis.status))
            }
        }
        // A limit is a result: the run finished, or it says the limit stopped it.
        for (limit, status) in seen {
            #expect(status == .optimal || status.stopReason == .timeLimit, "limit \(limit) s: \(status)")
        }
        withKnownIssue("A3-04, B3-06: a limit inside the finishing simplex is answered .feasible", isIntermittent: true) {
            for (limit, status) in seen {
                if case .feasible = status {
                    Issue.record("limit \(limit) s: \(status); README §2.5: InteriorPoint never returns .feasible")
                }
            }
        }
    }
}

@Suite struct StoppedCrossoverRecordTests {
    @Test func aFeasibleStopRecordIsAnsweredAsNoSolutionWithTheSameReason() {
        for reason in [StopReason.timeLimit, .cancelled, .iterationLimit] {
            let record = SolveRecord(
                status: .feasible(stoppedBy: reason), objectiveValue: 20.5, bound: 12.5, primal: [1, 0],
                seconds: 0.25, warnings: ["w"])
            let (answer, note) = InteriorPoint.answer(forCrossover: record)
            #expect(answer.status == .noSolution(stoppedBy: reason))
            #expect(!answer.status.hasSolution)
            #expect(answer.primal == nil)
            #expect(answer.objectiveValue == nil)
            // What the simplex proved or measured is kept.
            #expect(answer.bound == 12.5)
            #expect(answer.seconds == 0.25)
            #expect(answer.warnings == ["w"])
            #expect(note?.contains("`crossover`") == true)
            #expect(note?.contains("\(reason)") == true)
        }
    }

    @Test func everyOtherRecordIsAnsweredAsItIs() {
        let statuses: [SolveStatus] = [
            .optimal, .infeasible, .unbounded, .infeasibleOrUnbounded, .noSolution(stoppedBy: .timeLimit),
            .noSolution(stoppedBy: .cancelled), .numericalFailure("singular basis"),
        ]
        for status in statuses {
            let record = SolveRecord(
                status: status, objectiveValue: 3, bound: 3, primal: [1, 2], dual: [0.5], reducedCosts: [0, 0],
                seconds: 0.5, warnings: ["w"])
            let (answer, note) = InteriorPoint.answer(forCrossover: record)
            #expect(note == nil)
            #expect(answer.status == status)
            #expect(answer.objectiveValue == 3)
            #expect(answer.bound == 3)
            #expect(answer.primal == [1, 2])
            #expect(answer.dual == [0.5])
            #expect(answer.reducedCosts == [0, 0])
            #expect(answer.warnings == ["w"])
        }
    }
}
