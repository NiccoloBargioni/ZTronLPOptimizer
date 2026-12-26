// The `Portfolio` composite strategy (specification §11.2, §11.3).

import ZTronLPBranchAndBound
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
/// they were reported.
///
/// The final check (specification v0.2 §13.4): where the winner claims a point of the problem
/// (`.optimal`, `.feasible`, `.unbounded`), the portfolio checks it against the problem it was
/// given before it returns it, with the check a search makes on its own answer (`FinalCheck`):
/// the point is admitted by the rule that admits an incumbent, at the default feasibility
/// tolerance (`Tolerances().primalFeasibility`: a portfolio does not know its strategies' own),
/// or is within what the independent checker accepts, 1e-6 for an integer column among it, and
/// the objective the winner reports is the problem's at the point to one part in a billion or
/// to the rounding of a plain sum. The point of a search that made this check itself is not
/// held to the default tolerance again. The point an infeasible, a stopped or a failed run
/// ended on is no claim, and is handed on as it came.
///
/// A point that fails is not returned: the status is
/// `numericalFailure("the returned point failed its final check")`, without point or
/// objective, and `defenses` has a `.finalCheckFailed` event behind the winner's own. Of an
/// `.unbounded` answer the ray is left, and the status is `.infeasibleOrUnbounded`. If no
/// strategy concluded, the incumbents are checked in the order above and the first that
/// passes is returned, with an event for each better one that was refused; the answer is the
/// failure only where none passes. If the winner concluded and its point fails, the
/// portfolio does not turn to another strategy then: the others were stopped when the winner
/// concluded.
///
/// A strategy does not wait for the listener: what a slow listener has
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
        try await solve(problem, standingFor: nil, context: context)
    }

    /// The same for a `problem` that stands for `given`, the one the caller has: `Automatic`
    /// hands its two members one reading of a model whose sides they would read in two ways
    /// (`CPSAT.withWholeSides`). The strategies solve `problem`; the final check of the answer
    /// and the violation the analysis states are on `given`. `nil`: they are the same.
    func solve(
        _ problem: CompiledLP, standingFor given: CompiledLP?, context: SolveContext
    ) async throws -> PortfolioAnalysis {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        // What an optimum beyond the check is called (`BeyondTheCheck`) is asked of this solve:
        // the members run by the default, so a member's optimum is the conclusion it was, and the
        // name goes to the portfolio's answer at the end.
        let (name, context) = context.takingTheName()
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

        // The first conclusive result in order of arrival; otherwise everything that came
        // back, the best first, whatever order it came back in.
        var order: [Int] = []
        for (position, item) in entries.enumerated() {
            if case .analysis(let analysis) = item.entry, isConclusive(analysis.status) {
                order = [position]
                break
            }
        }
        if order.isEmpty {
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
            var ranked: [(rank: Int, key: Double, index: Int, position: Int)] = []
            for (position, item) in entries.enumerated() {
                guard case .analysis(let analysis) = item.entry else { continue }
                ranked.append((rank(analysis.status), key(analysis), item.index, position))
            }
            order = ranked.sorted { $0 < $1 }.map(\.position)
        }

        // The final check of the point about to be returned, against the problem the portfolio
        // was given (specification v0.2 §13.4, row DEF-04.10; `FinalCheck.refusal(of:on:)`).
        // Where nobody concluded, a refused incumbent gives way to the next best one. Where
        // every one is refused the answer is the failure, with the best one as the winner.
        var winnerPosition = order.first
        var finalCheck = DefenseLog()
        var refused = false
        for candidate in order {
            guard case .analysis(let analysis) = entries[candidate].entry, FinalCheck.claimsAPoint(analysis.status) else { break }
            guard let reason = FinalCheck.refusal(of: analysis, on: given ?? problem) else {
                winnerPosition = candidate
                refused = false
                break
            }
            finalCheck.record(.finalCheckFailed, "\(analysis.engine): \(reason)")
            refused = true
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
        var analysis = PortfolioAnalysis(base: winner, winner: winner.engine, others: others, seconds: secondsSince(started))
        analysis.finalCheck = finalCheck
        analysis.refused = refused
        if let given, winner.violation != nil, let point = winner.primal {
            analysis.violationAsGiven = Violation(of: point, on: given)
        }
        // The winner's optimum under the name that was asked for, on the problem the caller has
        // and by the measure of the final check above. A refused point has the failure's status.
        let named = winner.status.named(name) {
            !refused && (winner.primal.map { FinalCheck.isBeyondTheCheck($0, on: given ?? problem) } ?? false)
        }
        if named != winner.status { analysis.statusByName = named }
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
    /// What the portfolio's final check recorded (specification v0.2 §13.4), for each point it
    /// refused, in the order in which it looked at them: the strategy and the reason, as a
    /// `.finalCheckFailed` event.
    var finalCheck = DefenseLog()
    /// Whether the final check refused the winner's point. It can be `false` beside an event of
    /// `finalCheck`: that is then a better incumbent's, and the winner's point passed.
    var refused = false
    /// The violation of the winner's point on the problem the caller has, where the strategies
    /// were given another that stands for it (`Portfolio.solve(_:standingFor:context:)`).
    var violationAsGiven: Violation?
    /// The status of an optimum of the winner whose point is beyond the check, where the
    /// portfolio was asked for a status of its own (`BeyondTheCheck.statusOfItsOwn`):
    /// `.feasible(stoppedBy: .pointBeyondTheCheck)`. `nil` in every other case. The winner ran by
    /// the default, and `base` keeps the status it ended with.
    var statusByName: SolveStatus?

    public init(base: AnySolutionAnalysis, winner: String, others: [(strategy: String, status: SolveStatus)], seconds: Double) {
        self.base = base
        self.winner = winner
        self.others = others
        totalSeconds = seconds
    }

    /// The wall-clock time of the whole portfolio, which overrides the winner's own.
    public var seconds: Double { totalSeconds }

    /// The winner's status; where the final check refused the winner's point, what is left of
    /// it: the numerical failure, and for `.unbounded` the status `.infeasibleOrUnbounded`.
    public var status: SolveStatus {
        refused ? FinalCheck.status(withoutThePointOf: base.status) : statusByName ?? base.status
    }
    /// The winner's objective; none with a refused point.
    public var objectiveValue: Double? { refused ? nil : base.objectiveValue }
    /// The winner's point; none where the final check refused it.
    public var primal: [Double]? { refused ? nil : base.primal }
    /// The violation of the winner's point; none with a refused point.
    public var violation: Violation? { refused ? nil : violationAsGiven ?? base.violation }
    /// The winner's warnings, then one line for each event of the final check.
    public var warnings: [String] { base.warnings + finalCheck.warnings }
    /// The winner's events, then the final check's.
    public var defenses: [DefenseEvent] { base.defenses + finalCheck.events }

    public var finalBasis: Basis? { base.finalBasis }
}
