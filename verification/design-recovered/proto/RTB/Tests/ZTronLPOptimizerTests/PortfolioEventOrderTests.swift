import Foundation
import Testing
import ZTronLPOptimizer

// The events of a portfolio: the listener is called for one event at a time, and every
// listener chained on one context sees the same sequence. The strategies here are stand-ins
// that report the way the engines do, through an `EventSink` of their own, at moments the test
// fixes.

/// A strategy that reports through its own `EventSink`, runs `script` and returns `status`.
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

/// Collects what a `@Sendable` callback receives, in the order it received it.
private struct Log: Sendable {
    private let stream: AsyncStream<SolverEvent>
    private let continuation: AsyncStream<SolverEvent>.Continuation

    init() {
        var created: AsyncStream<SolverEvent>.Continuation?
        stream = AsyncStream<SolverEvent>(bufferingPolicy: .unbounded) { created = $0 }
        continuation = created!
    }

    func add(_ event: SolverEvent) {
        continuation.yield(event)
    }

    /// Ends the log and returns everything in it.
    func finish() async -> [SolverEvent] {
        continuation.finish()
        var all: [SolverEvent] = []
        for await event in stream { all.append(event) }
        return all
    }
}

/// Suspends until `flag` is raised, for `limit` seconds at most.
private func wait(for flag: StopFlag, limit: Double = 10) async {
    let start = Deadline.now
    while !flag.isSet, secondsSince(start) < limit {
        try? await Task.sleep(nanoseconds: 500_000)
    }
}

private func warnings(_ events: [SolverEvent]) -> [String] {
    events.compactMap { if case .warning(let text) = $0 { return text } else { return nil } }
}

private let anyProblem = CompiledLP(
    a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [1], xl: [0], xu: [1],
    rl: [0], ru: [1])

@Suite struct PortfolioEventOrderTests {
    /// Strategy A reports; while the listener is still inside that call, strategy B reports.
    /// Two cores are needed to show it: the held call occupies one.
    @Test(.enabled(if: ProcessInfo.processInfo.activeProcessorCount >= 2, "needs two cores"))
    func theListenerIsNeverCalledForTwoEventsAtOnce() async throws {
        let insideA = StopFlag()
        let leftA = StopFlag()
        let release = StopFlag()
        let overlap = StopFlag()
        let log = Log()

        var context = SolveContext()
        context.progress = { event in
            log.add(event)
            guard case .warning(let text) = event else { return }
            if text == "A" {
                insideA.set()
                // Hold this call open until B has reported (10 s at most: nothing may hang).
                let start = Deadline.now
                while !release.isSet, secondsSince(start) < 10 {}
                leftA.set()
            } else if text == "B", insideA.isSet, !leftA.isSet {
                overlap.set()
            }
        }
        // A second listener, chained behind the first one.
        let stream = context.makeEventStream()

        let a = Reporter(name: "A") { sink in await sink.warn("A") }
        let b = Reporter(name: "B") { sink in
            await wait(for: insideA)
            await sink.warn("B")
            release.set()
        }
        _ = try await Portfolio([a, b]).solve(anyProblem, context: context)

        let first = await log.finish()
        var second: [SolverEvent] = []
        for await event in stream { second.append(event) }

        #expect(first.count == 4 && second.count == 4)
        #expect(warnings(first) == ["A", "B"])
        if case .started(let engine, _, _, _) = first[0] { #expect(engine == "Portfolio(A, B)") } else {
            Issue.record("the first event is \(first[0])")
        }
        #expect(first.last?.isFinished == true && second.last?.isFinished == true)
        withKnownIssue("B6-04: two strategies of a portfolio call the listener at the same time") {
            #expect(!overlap.isSet, "the listener was called for B while its call for A had not returned")
            #expect(warnings(second) == warnings(first), "the stream saw \(warnings(second)), the callback \(warnings(first))")
        }
    }

    /// Control: every event a strategy reports is delivered, each strategy's in its own order,
    /// between the portfolio's `.started` and `.finished`.
    @Test func everyEventOfEveryStrategyArrivesInItsOwnOrder() async throws {
        let log = Log()
        var context = SolveContext()
        context.progress = { log.add($0) }
        let members = ["a", "b", "c"].map { name in
            Reporter(name: name) { sink in
                for k in 0..<200 {
                    await sink.warn("\(name) \(k)")
                    if k % 16 == 0 { await Task.yield() }
                }
            }
        }
        let analysis = try await Portfolio(members).solve(anyProblem, context: context)
        let events = await log.finish()
        #expect(events.count == 602)
        if case .started = events.first {} else { Issue.record("the first event is not .started") }
        #expect(events.filter(\.isFinished).count == 1 && events.last == .finished(status: analysis.status, seconds: analysis.seconds))
        let texts = warnings(events)
        for name in ["a", "b", "c"] {
            #expect(texts.filter { $0.hasPrefix(name + " ") } == (0..<200).map { "\(name) \($0)" }, "strategy \(name)")
        }
    }

    /// Control: what the losers report while they stop still reaches the listener, before
    /// `.finished`; so does what a cancelled portfolio's strategies report on their way out.
    @Test func eventsReportedWhileStoppingAreStillDelivered() async throws {
        // A concludes; B notices the cancellation, reports, and returns.
        let log = Log()
        var context = SolveContext()
        context.progress = { log.add($0) }
        let winner = Reporter(name: "winner", status: .optimal) { sink in await sink.warn("winner done") }
        let loser = Reporter(name: "loser", status: .noSolution(stoppedBy: .cancelled)) { sink in
            let start = Deadline.now
            while !Task.isCancelled, secondsSince(start) < 10 { await Task.yield() }
            for k in 0..<50 { await sink.warn("loser stopping \(k)") }
        }
        let analysis = try await Portfolio([winner, loser]).solve(anyProblem, context: context)
        #expect(analysis.status == .optimal && analysis.winner == "winner")
        let events = await log.finish()
        #expect(warnings(events) == ["winner done"] + (0..<50).map { "loser stopping \($0)" })
        #expect(events.last?.isFinished == true)

        // The caller cancels the portfolio: both strategies report on their way out.
        let second = Log()
        var cancelled = SolveContext()
        cancelled.progress = { second.add($0) }
        let running = StopFlag()
        let stoppers = ["x", "y"].map { name in
            Reporter(name: name, status: .noSolution(stoppedBy: .cancelled)) { sink in
                running.set()
                let start = Deadline.now
                while !Task.isCancelled, secondsSince(start) < 10 { await Task.yield() }
                for k in 0..<50 { await sink.warn("\(name) stopping \(k)") }
            }
        }
        let cancelledContext = cancelled
        let task = Task { try await Portfolio(stoppers).solve(anyProblem, context: cancelledContext) }
        await wait(for: running)
        task.cancel()
        let stopped = try await task.value
        #expect(stopped.status == .noSolution(stoppedBy: .cancelled))
        let tail = await second.finish()
        #expect(tail.count == 102 && tail.last?.isFinished == true)
        for name in ["x", "y"] {
            #expect(warnings(tail).filter { $0.hasPrefix(name) } == (0..<50).map { "\(name) stopping \($0)" })
        }
    }
}
