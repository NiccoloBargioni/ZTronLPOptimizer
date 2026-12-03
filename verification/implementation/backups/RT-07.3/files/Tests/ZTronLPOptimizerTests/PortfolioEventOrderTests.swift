import Foundation
import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// The events of a portfolio (finding B6-04): the listener is called for one event at a time,
// and every listener chained on one context records the same sequence. The strategies are
// stand-ins that report as the engines do, through an `EventSink` of their own.

/// Reports `.started`, runs `script` on its sink, reports `.finished`, returns `status`.
private struct Reporter: SolverStrategy {
    let name: String
    var status: SolveStatus = .noSolution(stoppedBy: .iterationLimit)
    let script: @Sendable (EventSink) async -> Void

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: name, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        await script(sink)
        await sink.finish(status: status, seconds: 0)
        return SolveRecord(status: status, objectiveValue: status == .optimal ? 0 : nil)
    }
}

/// A strategy that reports 200 numbered warnings and stops without a conclusion.
private func talker(_ name: String) -> Reporter {
    Reporter(name: name) { sink in
        for k in 0..<200 {
            await sink.warn("\(name) \(k)")
            if k % 16 == 0 { await Task.yield() }
        }
    }
}

/// Suspends until `flag` is raised, for 10 seconds at most.
private func wait(for flag: StopFlag) async {
    let start = Deadline.now
    while !flag.isSet, secondsSince(start) < 10 {
        try? await Task.sleep(nanoseconds: 500_000)
    }
}

private func warnings(_ events: [SolverEvent]) -> [String] {
    events.compactMap { event -> String? in
        if case .warning(let text) = event { return text }
        return nil
    }
}

private func problem() -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [1], xl: [0], xu: [1],
        rl: [0], ru: [1])
}

@Suite struct PortfolioEventOrderTests {
    /// A recorder, a listener that keeps its call for "A" open until strategy B has reported,
    /// a recorder. The held call occupies one core.
    @Test(.enabled(if: ProcessInfo.processInfo.activeProcessorCount >= 2, "needs two cores"))
    func theListenerIsNeverCalledForTwoEventsAtOnce() async throws {
        let insideA = StopFlag()
        let leftA = StopFlag()
        let release = StopFlag()
        let overlap = StopFlag()
        let first = EventRecorder()
        var holding = first.context
        let inner = holding.progress
        holding.progress = { event in
            inner?(event)
            guard case .warning(let text) = event else { return }
            if text == "A" {
                insideA.set()
                // Held until B has reported; 10 s at most, so that nothing can hang.
                let start = Deadline.now
                while !release.isSet, secondsSince(start) < 10 {}
                leftA.set()
            } else if text == "B", insideA.isSet, !leftA.isSet {
                overlap.set()
            }
        }
        let last = EventRecorder(context: holding)
        var context = last.context
        context.threads = 2

        let a = Reporter(name: "A") { sink in await sink.warn("A") }
        let b = Reporter(name: "B") { sink in
            await wait(for: insideA)
            await sink.warn("B")
            release.set()
        }
        _ = try await Portfolio([a, b]).solve(problem(), context: context)
        let heardFirst = await first.finish()
        let heardLast = await last.finish()

        #expect(heardFirst.count == 4 && heardLast.count == 4)
        #expect(warnings(heardFirst) == ["A", "B"])
        #expect(heardFirst.last?.isFinished == true && heardLast.last?.isFinished == true)
        withKnownIssue("B6-04: two strategies of a portfolio call the listener at the same time") {
            #expect(!overlap.isSet, "the listener was entered for B while its call for A had not returned")
            #expect(warnings(heardLast) == warnings(heardFirst), "the last listener heard \(warnings(heardLast))")
        }
    }

    /// A portfolio inside a portfolio, three strategies reporting at once, two recorders.
    @Test func everyListenerOfTheContextRecordsTheSameSequence() async throws {
        let first = EventRecorder()
        let last = EventRecorder(context: first.context)
        var context = last.context
        context.threads = 4
        let portfolio = Portfolio([Portfolio([talker("a"), talker("b")]), talker("c")])
        _ = try await portfolio.solve(problem(), context: context)
        let heardFirst = await first.finish()
        let heardLast = await last.finish()

        // Control: nothing is lost and every strategy's events keep their order.
        for heard in [heardFirst, heardLast] {
            #expect(heard.count == 602 && heard.filter(\.isFinished).count == 1 && heard.last?.isFinished == true)
            if heard.count == 602, case .started = heard[0] {} else { Issue.record("no .started first") }
            for name in ["a", "b", "c"] {
                #expect(warnings(heard).filter { $0.hasPrefix(name + " ") } == (0..<200).map { "\(name) \($0)" }, "strategy \(name)")
            }
        }
        withKnownIssue("B6-04: chained listeners record different interleavings", isIntermittent: true) {
            #expect(heardFirst == heardLast)
        }
    }
}

extension PortfolioEventOrderTests {
    /// The relay itself: eight tasks report at once; one sequence comes out, complete when
    /// `close()` returns, each task's events in order, nothing after the close.
    @Test func theRelayDeliversEverythingInOneSequence() async {
        let recorder = EventRecorder()
        let sink = EventSink(recorder.context.progress)
        let relay = EventRelay(into: sink)
        let report = relay.callback
        await withTaskGroup(of: Void.self) { group in
            for task in 0..<8 {
                group.addTask {
                    for k in 0..<200 {
                        report(.warning("\(task) \(k)"))
                        if k % 32 == 0 { await Task.yield() }
                    }
                }
            }
        }
        await relay.close()
        #expect(await sink.warnings.count == 1_600)
        report(.warning("late"))
        await sink.finish(status: .optimal, seconds: 0)
        let events = await recorder.finish()
        #expect(events.count == 1_601 && events.last?.isFinished == true)
        for task in 0..<8 {
            #expect(warnings(events).filter { $0.hasPrefix("\(task) ") } == (0..<200).map { "\(task) \($0)" }, "task \(task)")
        }
    }

    /// Control: the caller cancels the portfolio; what both strategies report on their way
    /// out still arrives, complete and before `.finished`.
    @Test func eventsReportedWhileStoppingAreStillDelivered() async throws {
        let recorder = EventRecorder()
        var context = recorder.context
        context.threads = 2
        let running = StopFlag()
        let stoppers = ["x", "y"].map { name in
            Reporter(name: name, status: .noSolution(stoppedBy: .cancelled)) { sink in
                running.set()
                let start = Deadline.now
                while !Task.isCancelled, secondsSince(start) < 10 { await Task.yield() }
                for k in 0..<50 { await sink.warn("\(name) stopping \(k)") }
            }
        }
        let cancelledContext = context
        let task = Task { try await Portfolio(stoppers).solve(problem(), context: cancelledContext) }
        await wait(for: running)
        task.cancel()
        let stopped = try await task.value
        #expect(stopped.status == .noSolution(stoppedBy: .cancelled))
        let events = await recorder.finish()
        #expect(events.count == 102 && events.last?.isFinished == true)
        for name in ["x", "y"] {
            #expect(warnings(events).filter { $0.hasPrefix(name) } == (0..<50).map { "\(name) stopping \($0)" })
        }
    }
}
