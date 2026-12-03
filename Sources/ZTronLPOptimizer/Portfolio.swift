// The `Portfolio` composite strategy (specification §11.2, §11.3).

import ZTronLPCore
import ZTronLPMetal
import ZTronLPNumerics

/// Composite: runs every strategy concurrently on the same problem, returns the first to
/// finish, cancels the rest.
///
/// "Finish" means reach a conclusion: `.optimal`, `.infeasible` or `.unbounded`. A strategy
/// that merely stops (a limit, a numerical failure, a model it does not support) does not win
/// while another one is still working. If none concludes, the best of what came back is
/// returned: a result with an incumbent before one that could not tell infeasible from
/// unbounded, before one without a solution, before a failure; of two incumbents the one with
/// the better objective in the model's sense; and of what is still equal the result of the
/// strategy listed first. Which result arrived first plays no part in that.
///
/// Threads and memory: the memory budget of the run is split evenly between the strategies,
/// and so are the threads when there is at least one for each. With fewer threads than
/// strategies only as many run at a time as there are threads, on one thread each, in the
/// order of the list: a strategy that has to wait starts when one before it returns without
/// a conclusion, with what is left of the time limit, and does not start at all once another
/// has concluded (it is then listed as `.noSolution(stoppedBy: .cancelled)`).
///
/// Events: the portfolio reports one `.started` and one `.finished`. Everything else the
/// strategies report goes through one queue: the listener is called for one event at a time,
/// every listener of the context sees the same sequence, and in it the events of one strategy
/// keep their order; events of different strategies are interleaved in the order in which
/// they were reported. A strategy does not wait for the listener: what a slow listener has
/// not taken yet is kept and delivered before `.finished`, which comes after every strategy
/// has returned and is the last event (rule L10).
public struct Portfolio: SolverStrategy {
    public let strategies: [any SolverStrategy]

    public init(_ strategies: [any SolverStrategy]) {
        self.strategies = strategies
    }

    public var engineName: String {
        "Portfolio(" + strategies.map { $0.engineName }.joined(separator: ", ") + ")"
    }

    /// How `threads` threads are shared by `count` strategies: how many of them run at the same
    /// time, and how many threads each of those is given. `running · threadsEach` never exceeds
    /// `threads`, so a portfolio stays within `SolveContext.threads` as a whole. With a thread
    /// for every strategy all of them run at once on `threads / count` each; with fewer, only
    /// `threads` of them do, on one thread each, and the others wait for one to return.
    package static func share(threads: Int, among count: Int) -> (running: Int, threadsEach: Int) {
        let threads = Swift.max(1, threads)
        let count = Swift.max(1, count)
        return (Swift.min(count, threads), Swift.max(1, threads / count))
    }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> PortfolioAnalysis {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        guard !strategies.isEmpty else {
            // A thrown error is an exit path too: `.finished` still closes the event sequence.
            let error = SolverError.unsupported("a portfolio needs at least one strategy")
            await sink.finish(status: .numericalFailure("\(error)"), seconds: secondsSince(started))
            throw error
        }

        // Each strategy is a nested solve: same listener, without its own start and finish.
        // They report from tasks of their own, so their events go through one relay into this
        // solve's sink, which calls the listener for one event at a time.
        let relay: EventRelay? = sink.hasListener ? EventRelay(into: sink) : nil
        var child = context.attachingMetal()
        if let relay { child.progress = relay.callback }
        child = child.nested()
        let count = strategies.count
        let share = Self.share(threads: context.resolvedThreads, among: count)
        child.threads = share.threadsEach
        // What a strategy that has to wait for a thread still has of the time limit.
        let deadline = Deadline.after(seconds: context.timeLimit)
        child.memoryBudgetBytes = MemoryBudget.resolve(context) / count

        /// What one strategy produced: its analysis, or the error it threw.
        enum Entry: Sendable {
            case analysis(AnySolutionAnalysis)
            case failure(String, SolverError?)
        }
        func run<S: SolverStrategy>(_ strategy: S, _ context: SolveContext) async -> Entry {
            do {
                return .analysis(AnySolutionAnalysis(try await strategy.solve(problem, context: context), engine: strategy.engineName))
            } catch let error as SolverError {
                return .failure(strategy.engineName, error)
            } catch {
                return .failure(strategy.engineName, nil)
            }
        }
        func isConclusive(_ status: SolveStatus) -> Bool {
            switch status {
            case .optimal, .infeasible, .unbounded: return true
            default: return false
            }
        }
        /// Lower is better among inconclusive results.
        func rank(_ status: SolveStatus) -> Int {
            switch status {
            case .optimal, .infeasible, .unbounded: return 0
            case .feasible: return 1
            case .infeasibleOrUnbounded: return 2
            case .noSolution: return 3
            case .numericalFailure: return 4
            }
        }

        let childContext = child
        let all = strategies
        let entries: [(index: Int, entry: Entry)] = await withTaskGroup(of: (Int, Entry).self) { group in
            // The first `share.running` strategies of the list start together.
            var next = 0
            while next < share.running {
                let index = next
                let strategy = all[index]
                group.addTask { (index, await run(strategy, childContext)) }
                next += 1
            }
            var collected: [(index: Int, entry: Entry)] = []
            var decided = false
            for await (index, entry) in group {
                collected.append((index, entry))
                if !decided, case .analysis(let analysis) = entry, isConclusive(analysis.status) {
                    // The winner: everyone else is told to stop, and returns with what it has.
                    decided = true
                    group.cancelAll()
                }
                // A strategy that was waiting for a thread takes the place of the one that
                // returned, with what is left of the time limit. After a conclusion none starts.
                if !decided, next < all.count {
                    let index = next
                    let strategy = all[index]
                    var late = childContext
                    if let remaining = deadline.remainingSeconds { late.timeLimit = remaining }
                    let lateContext = late
                    group.addTask { (index, await run(strategy, lateContext)) }
                    next += 1
                }
            }
            return collected
        }
        // Every strategy has returned: wait until the listener has what they reported.
        // `.finished` follows on both paths below.
        await relay?.close()

        // The first conclusive result in order of arrival; otherwise the best of what came
        // back, whatever order it came back in.
        var winnerPosition: Int? = nil
        for (position, item) in entries.enumerated() {
            if case .analysis(let analysis) = item.entry, isConclusive(analysis.status) {
                winnerPosition = position
                break
            }
        }
        if winnerPosition == nil {
            // First the status class. Then, for two incumbents, the objective in the model's
            // sense, as a quantity to minimize; an incumbent without a finite objective comes
            // after every one that has it. What is still equal goes to the strategy listed
            // first, so nothing here depends on the order of arrival.
            let flip: Double = problem.sense == .maximize ? -1 : 1
            func key(_ analysis: AnySolutionAnalysis) -> Double {
                guard rank(analysis.status) == 1, let objective = analysis.objectiveValue, objective.isFinite else {
                    return .infinity
                }
                return flip * objective
            }
            var best: (rank: Int, key: Double, index: Int)? = nil
            for (position, item) in entries.enumerated() {
                guard case .analysis(let analysis) = item.entry else { continue }
                let candidate = (rank: rank(analysis.status), key: key(analysis), index: item.index)
                if let held = best, held < candidate { continue }
                best = candidate
                winnerPosition = position
            }
        }
        guard let position = winnerPosition, case .analysis(let winner) = entries[position].entry else {
            // Nobody produced an analysis: every strategy threw. Report the first error.
            let seconds = secondsSince(started)
            var first: SolverError = .unsupported("no strategy of the portfolio could run")
            for item in entries.sorted(by: { $0.index < $1.index }) {
                if case .failure(_, let error?) = item.entry {
                    first = error
                    break
                }
            }
            await sink.finish(status: .numericalFailure("\(first)"), seconds: seconds)
            throw first
        }

        // Every other strategy, in the order of the list.
        var returned = [Entry?](repeating: nil, count: count)
        for item in entries { returned[item.index] = item.entry }
        var others: [(strategy: String, status: SolveStatus)] = []
        for index in 0..<count where index != entries[position].index {
            switch returned[index] {
            case .analysis(let analysis)?: others.append((analysis.engine, analysis.status))
            case .failure(let name, let error)?:
                others.append((name, .numericalFailure(error.map { "\($0)" } ?? "the strategy failed")))
            case nil:
                // It never started: the conclusion came before a thread was free for it. The
                // portfolio stopped it like every other loser, so it is reported like one.
                others.append((strategies[index].engineName, .noSolution(stoppedBy: .cancelled)))
            }
        }
        let analysis = PortfolioAnalysis(base: winner, winner: winner.engine, others: others, seconds: secondsSince(started))
        await sink.finish(status: analysis.status, seconds: analysis.seconds)
        return analysis
    }
}

/// The analysis of a portfolio: the winner's own analysis (its status, objective, point and
/// bound) plus the statuses of the other strategies, in the order of `Portfolio.strategies`.
public struct PortfolioAnalysis: AnalysisDecorator, BasisProviding {
    /// The winner.
    public let base: AnySolutionAnalysis
    public let winner: String
    public let others: [(strategy: String, status: SolveStatus)]
    private let totalSeconds: Double

    public init(base: AnySolutionAnalysis, winner: String, others: [(strategy: String, status: SolveStatus)], seconds: Double) {
        self.base = base
        self.winner = winner
        self.others = others
        totalSeconds = seconds
    }

    /// The wall-clock time of the whole portfolio, which overrides the winner's own.
    public var seconds: Double { totalSeconds }

    public var finalBasis: Basis? { base.finalBasis }
}
