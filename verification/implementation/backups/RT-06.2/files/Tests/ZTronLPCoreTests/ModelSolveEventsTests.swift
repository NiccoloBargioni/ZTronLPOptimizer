// The typed `solve(_:context:)` on an `LPModel` and rule L10: a model that does not compile is
// an exit path of the solve too, so its events end with `.finished` and an event stream ends.

import Testing
import ZTronLPCore
import ZTronLPTestSupport

/// A strategy that reports the way the engines do: `.started` and `.finished`, through an
/// `EventSink`.
private struct Reporting: SolverStrategy {
    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        await sink.finish(status: .optimal, seconds: 0)
        return SolveRecord(status: .optimal, objectiveValue: 0, primal: [Double](repeating: 0, count: problem.n))
    }
}

/// What one typed solve delivered: to a callback, to a stream chained on the same context, and
/// to its caller.
private struct Outcome {
    var delivered: [SolverEvent] = []
    /// `nil` when the stream was not read because nothing had ended it.
    var streamed: [SolverEvent]? = nil
    var diagnostic: ModelDiagnostic? = nil
    var status: SolveStatus? = nil
}

private func run(_ model: LPModel<XY>) async -> Outcome {
    var outcome = Outcome()
    var context = SolveContext()
    let stream = context.makeEventStream()
    let recorder = EventRecorder(context: context)
    do {
        outcome.status = try await Reporting().solve(model, context: recorder.context).status
    } catch SolverError.invalidModel(let diagnostic) {
        outcome.diagnostic = diagnostic
    } catch {
        Issue.record("solve threw \(error)")
    }
    outcome.delivered = await recorder.finish()
    // The stream ends after `.finished`. Without one, reading it would never return.
    if outcome.delivered.contains(where: \.isFinished) {
        var streamed: [SolverEvent] = []
        for await event in stream { streamed.append(event) }
        outcome.streamed = streamed
    }
    return outcome
}

@Suite struct ModelSolveEventsTests {
    /// Models `compile()` rejects, one per kind of error an app is likely to make.
    static var broken: [(label: String, model: LPModel<XY>)] {
        [
            ("a NaN objective coefficient", LPModel<XY>().minimizing(XY.x + Double.nan * XY.y).subjectTo(XY.x + XY.y >= 1)),
            ("a constant constraint that excludes zero", LPModel<XY>().minimizing(XY.x).subjectTo(LinearExpr<XY>(0) <= -1)),
            ("crossed variable bounds", LPModel<XY>().minimizing(XY.x).bounding(.x, Bounds(lower: 3, upper: 1))),
            (
                "a duplicate constraint name",
                LPModel<XY>().subjectTo {
                    (XY.x + XY.y >= 1).named("r")
                    (XY.x - XY.y <= 4).named("r")
                }
            ),
        ]
    }

    @Test func aModelThatDoesNotCompileStillFinishesOnce() async {
        for (label, model) in Self.broken {
            let outcome = await run(model)
            // The caller gets the compile error, as before.
            guard let diagnostic = outcome.diagnostic else {
                Issue.record("\(label): no SolverError.invalidModel was thrown")
                continue
            }
            #expect(diagnostic.severity == .error, "\(label)")
            withKnownIssue("A6-06: a compile error leaves the typed solve without .started or .finished") {
                #expect(outcome.delivered.count == 2, "\(label): \(outcome.delivered)")
                // No problem exists, so `.started` has no sizes to report.
                #expect(outcome.delivered.first == .started(engine: "Reporting", rows: 0, columns: 0, nonzeros: 0), "\(label)")
                if case .finished(let status, let seconds)? = outcome.delivered.last {
                    #expect(status == .numericalFailure("invalid model: \(diagnostic.message)"), "\(label)")
                    #expect(seconds >= 0 && seconds < 60, "\(label)")
                } else {
                    Issue.record("\(label): the last event is \(String(describing: outcome.delivered.last))")
                }
                // An `AsyncStream` consumer comes to an end, with the same events.
                #expect(outcome.streamed == outcome.delivered, "\(label): the stream was not ended")
            }
        }
    }

    /// Control: a model that compiles reports exactly what its strategy reports.
    @Test func aModelThatCompilesReportsWhatItsStrategyReports() async {
        let model = LPModel<XY>().minimizing(XY.x + 2 * XY.y).subjectTo(XY.x + XY.y >= 1)
        let outcome = await run(model)
        #expect(outcome.status == .optimal && outcome.diagnostic == nil)
        let expected: [SolverEvent] = [
            .started(engine: "Reporting", rows: 1, columns: 2, nonzeros: 2), .finished(status: .optimal, seconds: 0),
        ]
        #expect(outcome.delivered == expected)
        #expect(outcome.streamed == expected)
    }

    /// Control: without a listener the error is thrown all the same.
    @Test func withoutAListenerTheCompileErrorIsThrownAsBefore() async {
        for (label, model) in Self.broken {
            do {
                _ = try await Reporting().solve(model)
                Issue.record("\(label): nothing was thrown")
            } catch SolverError.invalidModel(let diagnostic) {
                #expect(diagnostic.severity == .error, "\(label)")
            } catch {
                Issue.record("\(label): threw \(error)")
            }
        }
    }
}
