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
func stallPlusAssignment(hilbert order: Int, assignment size: Int) -> CompiledLP {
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
        // What the scan reads for the review of STB-04.3 (finding 1).
        var withoutAPoint: [(limit: Double, status: SolveStatus, violation: Violation?)] = []
        var stoppedCrossovers = 0
        var stoppedAtAFeasibleVertex = 0
        for _ in 0..<2 {
            for k in 1...30 {
                let limit = free.seconds * Double(k) / 30
                var context = SolveContext()
                context.timeLimit = limit
                let analysis = try await strategy.solve(lp, context: context)
                seen.append((limit, analysis.status))
                if analysis.primal == nil { withoutAPoint.append((limit, analysis.status, analysis.violation)) }
                if case .noSolution = analysis.status, let crossover = analysis.crossover {
                    stoppedCrossovers += 1
                    if case .feasible = crossover.status { stoppedAtAFeasibleVertex += 1 }
                }
            }
        }
        // A limit is a result: the run finished, or it says the limit stopped it.
        for (limit, status) in seen {
            #expect(status == .optimal || status.stopReason == .timeLimit, "limit \(limit) s: \(status)")
        }
        do {
            for (limit, status) in seen {
                if case .feasible = status {
                    Issue.record("limit \(limit) s: \(status); README §2.5: InteriorPoint never returns .feasible")
                }
            }
        }
        // Specification v0.2 §4.3: an answer without a point has no violation, wherever the
        // limit stopped the run. The counts say which stops the clock gave on this run; none of
        // them is asserted.
        for (limit, status, violation) in withoutAPoint {
            #expect(violation == nil, "limit \(limit) s: \(status), no point and \(String(describing: violation))")
        }
        print("aLimitInsideTheFinishingSimplexIsNeverAnsweredFeasible: \(withoutAPoint.count) of \(seen.count) answers have no point; \(stoppedCrossovers) are a stopped crossover (.noSolution with `crossover`), \(stoppedAtAFeasibleVertex) of them stopped at a feasible vertex")
    }

    /// Review of STB-04.3, finding 1, end to end and without a clock: the simplex that finishes
    /// a stalled run is stopped at a feasible vertex, its record carries that vertex and its
    /// violation, and the strategy answers `.noSolution` with neither. The stop is a
    /// cancellation at the first event of the simplex's phase 2: on (8, 60) the simplex is then
    /// at least 64 iterations, the longest stride of `WorkGate`, from its end, so its next check
    /// sees it (as in `aStopInTheFinishingSimplexFallsBackToTheIteratesDuals`).
    @Test func aCrossoverStoppedAtAFeasibleVertexIsAnsweredWithoutAPointOrViolation() async throws {
        let lp = stallPlusAssignment(hilbert: 8, assignment: 60)
        var context = SolveContext()
        context.progress = { event in
            if case .simplexIteration(_, _, _, let phase) = event, phase == 2 { withUnsafeCurrentTask { $0?.cancel() } }
        }
        let prepared = context
        // In a task of its own, so that the cancellation ends the solve and not the test.
        let analysis = try await Task { try await InteriorPoint().solve(lp, context: prepared) }.value
        let crossover = try #require(analysis.crossover, "\(analysis.status)")
        try #require(crossover.status == .feasible(stoppedBy: .cancelled), "the simplex: \(crossover.status)")
        #expect(crossover.primal != nil && crossover.violation != nil, "the simplex's record")
        #expect(analysis.status == .noSolution(stoppedBy: .cancelled))
        #expect(analysis.primal == nil)
        #expect(analysis.violation == nil, "\(String(describing: analysis.violation))")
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

    /// Step STB-04.3 (review of STB-04.1, finding 1). The record handed in is the simplex's,
    /// which carries the violation of its point since STB-04.2. The answer of `.noSolution`
    /// has no point, so it has no violation either. A record of any other status is answered
    /// as it is, its violation with it.
    @Test func aStoppedCrossoverHasNoViolation() {
        let violation = Violation(bounds: 0.25, rows: 3e-9)
        for reason in [StopReason.timeLimit, .cancelled, .iterationLimit] {
            let record = SolveRecord(
                status: .feasible(stoppedBy: reason), objectiveValue: 20.5, bound: 12.5, primal: [1, 0],
                seconds: 0.25, warnings: ["w"], violation: violation)
            let (answer, _) = InteriorPoint.answer(forCrossover: record)
            #expect(answer.status == .noSolution(stoppedBy: reason))
            #expect(answer.primal == nil)
            #expect(answer.violation == nil, "\(reason): \(String(describing: answer.violation))")
        }
        let others: [SolveStatus] = [
            .optimal, .infeasible, .unbounded, .infeasibleOrUnbounded, .noSolution(stoppedBy: .timeLimit),
            .noSolution(stoppedBy: .cancelled), .numericalFailure("singular basis"),
        ]
        for status in others {
            let record = SolveRecord(
                status: status, objectiveValue: 3, bound: 3, primal: [1, 2], seconds: 0.5, violation: violation)
            let (answer, _) = InteriorPoint.answer(forCrossover: record)
            #expect(answer.status == status)
            #expect(answer.violation == violation, "\(status)")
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
