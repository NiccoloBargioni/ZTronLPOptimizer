import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPSimplex

// Review of group DEF-00 (specification v0.2 §13.0): the simplex engine's log.

private let reviewDEF00Planted = DefenseEvent(kind: .finalCheckFailed, detail: "planted by the fault hook")

private func reviewDEF00Simplex(_ method: Simplex.Method = .dual) -> Simplex {
    var strategy = Simplex(method)
    strategy.faults.plantedDefense = true
    return strategy
}

/// Infeasible, with a row given twice: presolve reduces it by a rule beyond v0.1, so the
/// problem as given is solved again without presolve for its certificate.
private func reviewDEF00TwiceSolved() -> CompiledLP {
    let inf = Double.infinity
    let entries: [(row: Int, col: Int, value: Double)] = [
        (row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1), (row: 1, col: 0, value: 2),
        (row: 1, col: 1, value: 2), (row: 2, col: 0, value: 1), (row: 2, col: 1, value: 2),
    ]
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 3, cols: 2, entries), c: [0, 0], xl: [0, 0], xu: [inf, inf],
        rl: [3, 6, -inf], ru: [inf, inf, 1])
}

private actor ReviewDEF00Warnings {
    private(set) var texts: [String] = []
    func add(_ text: String) { texts.append(text) }
}

@Suite struct ReviewDEF00GroupFindingTests {
    /// A solve that is stopped while it sets up its second solve (`solveReduced` →
    /// `stoppedInSetUp`) keeps the events of the first one.
    @Test func aStopInTheSecondSolvesSetUpKeepsTheEventsOfTheFirst() async throws {
        let lp = reviewDEF00TwiceSolved()
        let second = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        var context = SolveContext()
        context.progress = { event in
            // Called on the solve's own task: the stop is seen by the scaling that follows.
            if case .warning(let text) = event, text == second { withUnsafeCurrentTask { $0?.cancel() } }
        }
        let run = context
        let analysis = try await Task { try await reviewDEF00Simplex().solve(lp, context: run) }.value
        #expect(analysis.status == .noSolution(stoppedBy: .cancelled))
        #expect(analysis.warnings.contains(second))
        #expect(analysis.defenses == [reviewDEF00Planted], "\(analysis.defenses), \(analysis.warnings)")
    }

    /// `SimplexEngine.solve`, public, and `analysis(from:)`, which gives branch and bound its
    /// root analysis, report the engine's events.
    @Test func theEnginesOwnAnalysisReportsItsEvents() async throws {
        let lp = try NetlibFixtures.load("afiro")
        var engine = Simplex().makeEngine(for: lp, context: SolveContext())
        engine.faults.plantedDefense = true
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        let analysis = try await engine.solve(method: .dual, warmStart: .none, gate: &gate)
        #expect(engine.defenseLog.events == [reviewDEF00Planted])
        #expect(analysis.defenses == [reviewDEF00Planted])
    }

    /// The hooks of a `Simplex` ("set on the engine of a solve") are on the engines it makes
    /// for a search too.
    @Test func theHooksReachTheEnginesOfASearch() throws {
        let engine = reviewDEF00Simplex().makeEngine(for: try NetlibFixtures.load("afiro"), context: SolveContext())
        #expect(engine.faults.plantedDefense)
    }

    /// The listener of a solve hears the warning of a defense, as it hears every other warning
    /// of `Simplex`.
    @Test func theListenerHearsTheWarningOfADefense() async throws {
        let (stream, continuation) = AsyncStream<String>.makeStream()
        var context = SolveContext()
        context.progress = { event in
            if case .warning(let text) = event { continuation.yield(text) }
            if event.isFinished { continuation.finish() }
        }
        let analysis = try await reviewDEF00Simplex().solve(mixedRowLP(k: 20, c1: 1).lp, context: context)
        var heard: [String] = []
        for await text in stream { heard.append(text) }
        // The solve has a warning of another kind, and the listener has that one.
        #expect(analysis.warnings.contains { !$0.hasPrefix("defense: ") && heard.contains($0) })
        for text in analysis.warnings { #expect(heard.contains(text), "not heard: \(text)") }
    }
}

@Suite struct ReviewDEF00GroupConfirmationTests {
    /// The second, unscaled run: the first run's events come first, then those of the second
    /// engine. Red without `merge(engine.defenseLog)` in `secondRun`, which the group's own
    /// tests do not notice.
    @Test func theSecondRunAddsItsOwnEventsToTheFirsts() async throws {
        let lp = mixedRowLP(k: 20, c1: 1).lp
        let strategy = Simplex()
        var engine = strategy.engine(on: Scaler.scale(lp, mode: .geometricEquilibration), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        var first = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        first.defenses.record(.invalidCut, "of the first run")
        var faults = SimplexFaultInjection()
        faults.plantedDefense = true
        let outcome = try await strategy.secondRun(
            first: first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: faults)
        #expect(outcome.defenses.events == [DefenseEvent(kind: .invalidCut, detail: "of the first run"), reviewDEF00Planted])
    }

    /// The solve again without presolve: one event, one line, whether it fired once or twice.
    @Test func theSolveWithoutPresolveReportsAnEventOnce() async throws {
        let second = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        for method in [Simplex.Method.dual, .primal] {
            let analysis = try await reviewDEF00Simplex(method).solve(reviewDEF00TwiceSolved())
            #expect(analysis.status == .infeasible)
            #expect(analysis.warnings.filter { $0 == second }.count == 1)
            #expect(analysis.defenses == [reviewDEF00Planted])
            #expect(analysis.warnings.filter { $0.hasPrefix("defense: ") }.count == 1)
        }
    }

    /// A solve that ends by a limit keeps the events recorded before it.
    @Test func aLimitKeepsTheEvents() async throws {
        var strategy = Simplex(maxIterations: 1)
        strategy.faults.plantedDefense = true
        let analysis = try await strategy.solve(try NetlibFixtures.load("adlittle"))
        #expect(analysis.status != .optimal)
        #expect(analysis.defenses == [reviewDEF00Planted], "\(analysis.status)")
    }

    /// The same value solves twice: each record has its own events, and a solve with the hook
    /// off afterwards has none.
    @Test func oneSolvesEventsAreNotInTheNext() async throws {
        let lp = try NetlibFixtures.load("afiro")
        var strategy = reviewDEF00Simplex()
        for _ in 0..<2 { #expect(try await strategy.solve(lp).defenses == [reviewDEF00Planted]) }
        strategy.faults.plantedDefense = false
        #expect(try await strategy.solve(lp).defenses.isEmpty)
    }

    /// An engine kept for several runs has its log over its life, a repeat once.
    @Test func aKeptEngineKeepsItsLogOverItsLife() async throws {
        var engine = Simplex().makeEngine(for: try NetlibFixtures.load("afiro"), context: SolveContext())
        engine.faults.plantedDefense = true
        var gate = WorkGate(deadline: Deadline.after(seconds: nil))
        for _ in 0..<3 {
            _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        }
        engine.faults.plantedDefense = false
        _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(engine.defenseLog.events == [reviewDEF00Planted])
        #expect(engine.defenseLog.dropped == 0)
    }

    /// 200 seeded LPs, both methods: a recorded event changes nothing of the answer by one bit
    /// but its own warning line.
    @Test func anEventChangesNothingElseOfTheAnswer() async throws {
        for seed in 0..<200 {
            let lp = InstanceGenerator.randomMILP(
                rows: 4 + seed % 9, columns: 6 + seed % 13, seed: UInt64(seed), integralData: seed % 2 == 0).relaxed()
            let method: Simplex.Method = seed % 4 < 2 ? .dual : .primal
            let with = try await reviewDEF00Simplex(method).solve(lp)
            let without = try await Simplex(method).solve(lp)
            #expect(with.defenses.count == 1 || with.iterations == 0)
            #expect(without.defenses.isEmpty)
            #expect(with.warnings.filter { !$0.hasPrefix("defense: ") } == without.warnings, "seed \(seed)")
            #expect(with.status == without.status && with.iterations == without.iterations, "seed \(seed)")
            #expect(with.objectiveValue?.bitPattern == without.objectiveValue?.bitPattern, "seed \(seed)")
            #expect(with.primal == without.primal && with.dual == without.dual, "seed \(seed)")
        }
    }
}
