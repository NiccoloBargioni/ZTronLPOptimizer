import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// Rule L10 on the exits that throw: `.finished` is the last event and is delivered exactly
// once also when a solve ends with a `SolverError` — a model that does not compile on the typed
// path, a model its strategy rejects, a portfolio whose strategies all reject it.

private enum Pick: LPVariable {
    case x, y
}

@Suite struct L10ThrowingExitTests {
    /// What a solve delivered to a callback and to an event stream chained on the same
    /// context, and the error it threw.
    struct Exit {
        var events: [SolverEvent]
        /// `nil` when the stream was not read because nothing had ended it.
        var streamed: [SolverEvent]?
        var error: SolverError?
    }

    func exit(_ body: (SolveContext) async throws -> Void) async -> Exit {
        var context = SolveContext()
        let stream = context.makeEventStream()
        let recorder = EventRecorder(context: context)
        var thrown: SolverError? = nil
        do {
            try await body(recorder.context)
        } catch let error as SolverError {
            thrown = error
        } catch {
            Issue.record("threw \(error), which is not a SolverError")
        }
        let events = await recorder.finish()
        var streamed: [SolverEvent]? = nil
        // The stream ends after `.finished`. Without one, reading it would never return.
        if events.contains(where: \.isFinished) {
            var all: [SolverEvent] = []
            for await event in stream { all.append(event) }
            streamed = all
        }
        return Exit(events: events, streamed: streamed, error: thrown)
    }

    /// The typed solve of `strategy` on models that do not compile.
    func rejectedAtCompileTime<S: SolverStrategy>(_ strategy: S) async {
        let models: [(String, LPModel<Pick>)] = [
            ("a NaN coefficient", LPModel<Pick>().minimizing(Pick.x + Double.nan * Pick.y).subjectTo(Pick.x + Pick.y >= 1)),
            ("a constant constraint", LPModel<Pick>().minimizing(Pick.x).subjectTo(LinearExpr<Pick>(0) <= -1)),
        ]
        for (what, model) in models {
            let label = "\(strategy.engineName), \(what)"
            let result = await exit { context in _ = try await strategy.solve(model, context: context) }
            guard case .invalidModel(let diagnostic)? = result.error else {
                Issue.record("\(label): expected SolverError.invalidModel, got \(String(describing: result.error))")
                continue
            }
            #expect(LivenessHarness.finishesExactlyOnce(result.events), "\(label): \(result.events)")
            #expect(result.events.count == 2, "\(label): \(result.events)")
            #expect(result.events.first == .started(engine: strategy.engineName, rows: 0, columns: 0, nonzeros: 0), "\(label)")
            if case .finished(let status, _)? = result.events.last {
                #expect(status == .numericalFailure("invalid model: \(diagnostic.message)"), "\(label)")
            }
            #expect(result.streamed == result.events, "\(label): the event stream did not end")
        }
    }

    @Test func aModelThatDoesNotCompileFinishesOnceWithEveryStrategy() async {
        await rejectedAtCompileTime(Simplex(.primal))
        await rejectedAtCompileTime(Simplex(.dual))
        await rejectedAtCompileTime(InteriorPoint())
        await rejectedAtCompileTime(BranchAndBound())
        await rejectedAtCompileTime(BranchAndBound(engine: InteriorPoint()))
        await rejectedAtCompileTime(CPSAT())
        await rejectedAtCompileTime(Automatic())
        await rejectedAtCompileTime(Portfolio([Simplex(.dual), InteriorPoint()]))
        await rejectedAtCompileTime(Portfolio([]))
        await rejectedAtCompileTime(Conditioned(Simplex(.dual)))
        await rejectedAtCompileTime(Conditioned(Portfolio([Automatic(), CPSAT()])))
    }

    /// The exits that throw from inside a strategy: it reports its own `.started` and
    /// `.finished` and then throws `.unsupported`.
    @Test func aModelItsStrategyRejectsFinishesOnce() async throws {
        // Continuous columns: CP-SAT rejects both, and an empty portfolio rejects everything.
        let lp = try NetlibFixtures.load("afiro")
        let model = LPModel<Pick>().minimizing(Pick.x + Pick.y).subjectTo(Pick.x + 2 * Pick.y >= 1)

        func rejected<S: SolverStrategy>(_ strategy: S, typed: Bool) async {
            let label = "\(strategy.engineName)\(typed ? ", typed" : "")"
            let result = await exit { context in
                if typed {
                    _ = try await strategy.solve(model, context: context)
                } else {
                    _ = try await strategy.solve(lp, context: context)
                }
            }
            guard case .unsupported? = result.error else {
                Issue.record("\(label): expected SolverError.unsupported, got \(String(describing: result.error))")
                return
            }
            #expect(LivenessHarness.finishesExactlyOnce(result.events), "\(label): \(result.events)")
            let starts = result.events.filter { if case .started = $0 { return true } else { return false } }
            #expect(starts.count == 1, "\(label)")
            if case .started(let engine, let rows, _, _)? = result.events.first {
                #expect(engine == strategy.engineName && rows > 0, "\(label)")
            } else {
                Issue.record("\(label): the first event is not .started")
            }
            #expect(result.streamed == result.events, "\(label): the event stream did not end")
        }
        await rejected(CPSAT(), typed: false)
        await rejected(CPSAT(lpPropagator: false), typed: true)
        await rejected(Conditioned(CPSAT()), typed: false)
        await rejected(Conditioned(CPSAT()), typed: true)
        await rejected(Portfolio([CPSAT(), CPSAT(workers: 1)]), typed: false)
        await rejected(Portfolio([]), typed: true)
        await rejected(Conditioned(Portfolio([CPSAT()])), typed: false)
        await rejected(Portfolio([Portfolio([]), CPSAT()]), typed: false)

        // One strategy rejects the model and another concludes: no throw, one `.finished`.
        let mixed = await exit { context in
            let analysis = try await Portfolio([CPSAT(), Simplex(.dual)]).solve(lp, context: context)
            #expect(analysis.status == .optimal)
        }
        #expect(mixed.error == nil && LivenessHarness.finishesExactlyOnce(mixed.events))
        #expect(mixed.streamed != nil)
    }
}
