// What CP-SAT does once its incumbent is within the relative gap (repair of the finding
// `automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid`, specification v0.2 §13.17
// item 62 (a)): it goes on for the whole steps of the objective that are left, for at most as
// much work again. Until then it stopped there: "max x over [1e10, 1e10 + 100]" was `.optimal`
// at 1e10 + 1.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

@Suite struct ClosingTheGapTests {
    private let strategies: [(name: String, strategy: CPSAT)] = [
        ("deterministic", CPSAT(deterministic: true)),
        ("deterministic, no LP propagator", CPSAT(lpPropagator: false, deterministic: true)),
        ("4 workers", CPSAT(workers: 4)),
    ]

    /// `rows` against their upper sides over integer columns in [low, low + width].
    private func model(
        cost: [Double], low: Double, width: Double, rows: [(coefficients: [Double], upper: Double)] = [], constant: Double = 0
    ) -> CompiledLP {
        let n = cost.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.coefficients.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n), sense: .maximize,
            xl: [Double](repeating: low, count: n), xu: [Double](repeating: low + width, count: n),
            rl: rows.map { _ in -.infinity }, ru: rows.map { $0.upper }, integerColumns: (0..<n).map { Int32($0) }
        ).withObjective(cost, constant: constant)
    }

    /// `pigeons` pigeons and one hole fewer: the most pigeons that find a hole of their own, plus
    /// ten million. The optimum is ten million and the number of holes; that one more is
    /// impossible takes a search over the clauses of the model exponentially many steps, and the
    /// bound it knows until then is the box's, ten million and one for each pair of pigeon and
    /// hole, within the relative gap (1,000) of every point.
    private func pigeonhole(pigeons: Int) -> CompiledLP {
        let holes = pigeons - 1
        func column(_ pigeon: Int, _ hole: Int) -> Int { pigeon * holes + hole }
        var rows: [(coefficients: [Double], upper: Double)] = []
        func add(_ columns: [Int]) {
            var row = [Double](repeating: 0, count: pigeons * holes)
            for j in columns { row[j] = 1 }
            rows.append((row, 1))
        }
        for p in 0..<pigeons {
            for h in 0..<holes { for g in 0..<h { add([column(p, g), column(p, h)]) } }
        }
        for h in 0..<holes {
            for p in 0..<pigeons { for q in 0..<p { add([column(q, h), column(p, h)]) } }
        }
        return model(cost: [Double](repeating: 1, count: pigeons * holes), low: 0, width: 1, rows: rows, constant: 10_000_000)
    }

    // MARK: The defect

    /// Boxes, a row across them, ranges that one step per incumbent does not cross: `.optimal`
    /// is the optimum and the bound equals it. HiGHS 1.16 (gap 0): low + 100, 2·low + 150,
    /// low + 10⁷, 6000003703, 3.5002.
    @Test func theStepsWithinTheGapAreClosed() async throws {
        var models: [(name: String, lp: CompiledLP, optimum: Double)] = []
        for low in [1e6, 1e9, 1e10, 1e12] {
            models.append(("box at \(low)", model(cost: [1], low: low, width: 100), low + 100))
            models.append((
                "row at \(low)", model(cost: [1, 1], low: low, width: 100, rows: [([1, 1], 2 * low + 150)]), 2 * low + 150))
        }
        models.append(("ten million steps", model(cost: [1], low: 1e12, width: 1e7), 1e12 + 1e7))
        models.append((
            "three columns",
            model(cost: [3, -2, 5], low: 1e9, width: 1000, rows: [([1, 1, 1], 3e9 + 1777), ([2, -1, 3], 4e9 + 2222)]), 6_000_003_703))
        models.append(("steps of 1e-6", model(cost: [0.000001], low: 0, width: 200, constant: 3.5), 3.5 + 200.0 / 1e6))
        for (name, lp, optimum) in models {
            for (label, strategy) in strategies {
                let analysis = try await strategy.solve(lp)
                #expect(
                    analysis.status == .optimal && analysis.objectiveValue == optimum && analysis.bound == optimum,
                    "\(name), \(label): \(analysis.status) \(String(describing: analysis.objectiveValue)), bound \(String(describing: analysis.bound))")
            }
        }
    }

    // MARK: Control: the search still ends

    /// A gap that cannot be closed at once costs a bounded amount of work and ends as before,
    /// `.optimal` within the relative gap with the proven bound in `bound`. (Before, this model
    /// was answered 10000000 with that bound: no pigeon in a hole.) The twin of
    /// `BoundOnOptimalTests.withinTheGapTheBoundIsTheProvenBound`, whose model (3.5 ± 1e-6·x over
    /// [0, 200]) is now answered with its optimum: maximizing 3.5002, where it was 3.500001 with
    /// the bound 3.5002.
    @Test func withinAGapThatDoesNotCloseTheBoundIsStillTheProvenBound() async throws {
        let analysis = try await CPSAT(lpPropagator: false, deterministic: true).solve(pigeonhole(pigeons: 12))
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 10_000_011)
        #expect(analysis.bound == 10_000_132)
        // A few hundred propagations to the first incumbent, then at most as many as
        // `closingPropagations`, plus the stride of the last `propagate`.
        let most = CPSATConstants.closingPropagations + 2 * CPSATConstants.propagationStride
        #expect(analysis.propagations <= most, "\(analysis.propagations) propagations")
        #expect(analysis.propagations >= CPSATConstants.closingPropagations, "the gap was closed: the model is no control")
    }

    /// The same model twice: the work within the gap is counted, not timed, so a deterministic
    /// run stays one. With five pigeons the search finds the proof within its allowance, and the
    /// bound is the objective.
    @Test func aDeterministicRunStaysOneWithinTheGap() async throws {
        let strategy = CPSAT(lpPropagator: false, deterministic: true)
        let first = try await strategy.solve(pigeonhole(pigeons: 5))
        let second = try await strategy.solve(pigeonhole(pigeons: 5))
        #expect(first.status == .optimal && first.objectiveValue == 10_000_004 && first.bound == 10_000_004)
        #expect(first.primal == second.primal && first.bound == second.bound)
        #expect(first.propagations == second.propagations && first.conflicts == second.conflicts)
        #expect(first.decisions == second.decisions && first.restarts == second.restarts)
    }

    /// A search that is stopped within the gap answers as it did when it ended there: every
    /// point of this model is within the gap of the bound, so the first one is `.optimal`.
    /// Without a clock: the cancellation comes with the first incumbent, and whether it or the
    /// allowance ends the search the answer is the same.
    @Test func aCancellationWithinTheGapStillAnswersOptimal() async throws {
        let lp = pigeonhole(pigeons: 12)
        var context = SolveContext()
        let events = context.makeEventStream()
        let solveContext = context
        let task = Task { try await CPSAT(lpPropagator: false, deterministic: true).solve(lp, context: solveContext) }
        for await event in events {
            if case .newIncumbent = event { break }
            if event.isFinished { break }
        }
        task.cancel()
        let analysis = try await task.value
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.bound == 10_000_132)
        let objective = try #require(analysis.objectiveValue)
        #expect(objective >= 10_000_000 && objective <= 10_000_011)
    }

    /// The rule of the store: within the gap the workers are told, and only a closed gap stops
    /// them. (`GapRuleTests` has the store that stops within the gap.)
    @Test func theStoreStopsWhenTheGapIsClosed() async throws {
        let model = try CPModel(CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [1], xl: [0], xu: [100_000], rl: [], ru: [], integerColumns: [0]))
        let shared = SharedSearchState()
        let store = IncumbentStore(
            model: model, shared: shared, sink: EventSink(nil), relativeGap: 1e-4, searchesOnWithinTheGap: true)
        #expect(await store.offer(objective: 30_000, values: [30_000], worker: 0, conflicts: 0))
        await store.reportBound(29_996)
        #expect(await store.snapshot().gapReached == false && !shared.isWithinTheGap)
        await store.reportBound(29_998)
        #expect(await store.snapshot().gapReached && shared.isWithinTheGap && !shared.stop.isSet)
        #expect(await store.offer(objective: 29_998, values: [29_998], worker: 0, conflicts: 0))
        #expect(await store.snapshot().gapReached && shared.stop.isSet)
    }
}
