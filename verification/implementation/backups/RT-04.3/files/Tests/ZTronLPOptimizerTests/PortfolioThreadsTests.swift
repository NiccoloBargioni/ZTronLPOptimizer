import Testing
import ZTronLPOptimizer

// `SolveContext.threads` and a portfolio: the strategies that run at the same time, times the
// threads each of them is given, must stay within it. The strategies here are stand-ins that
// count themselves, so the test measures the portfolio's own concurrency and nothing of the
// machine's.

/// Counts the strategies of one portfolio that are inside `solve` at the same time.
private actor MemberMeter {
    private var running = 0
    private(set) var peak = 0
    private(set) var entries = 0
    /// The thread count each strategy was given, in the order they started.
    private(set) var threadsGiven: [Int] = []
    /// The time limit each strategy was given, in the order they started.
    private(set) var limitsGiven: [Double?] = []

    /// Registers a strategy that has started; returns how many started before it.
    func enter(_ context: SolveContext) -> Int {
        running += 1
        entries += 1
        if running > peak { peak = running }
        threadsGiven.append(context.resolvedThreads)
        limitsGiven.append(context.timeLimit)
        return entries - 1
    }

    func leave() {
        running -= 1
    }
}

/// A strategy that holds its place until more strategies have been running at once than
/// `allowed`, or until `patience` seconds have passed, and then returns `status`. Only the first
/// `allowed` strategies to start wait; the rest return at once.
private struct Occupant: SolverStrategy {
    let name: String
    let meter: MemberMeter
    let allowed: Int
    var status: SolveStatus = .noSolution(stoppedBy: .iterationLimit)
    var patience = 2.0

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        let before = await meter.enter(context)
        if before < allowed {
            let start = Deadline.now
            while await meter.peak <= allowed, secondsSince(start) < patience {
                try? await Task.sleep(nanoseconds: 2_000_000)
            }
        }
        await meter.leave()
        return SolveRecord(status: status)
    }
}

/// min x, 0 ≤ x ≤ 1: the stand-ins never look at it.
private let anyProblem = CompiledLP(
    a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [1], xl: [0], xu: [1],
    rl: [0], ru: [1])

@Suite struct PortfolioThreadsTests {
    @Test func withOneThreadTheStrategiesRunOneAtATime() async throws {
        let meter = MemberMeter()
        let portfolio = Portfolio((0..<3).map { Occupant(name: "member \($0)", meter: meter, allowed: 1) })
        var context = SolveContext()
        context.threads = 1
        let analysis = try await portfolio.solve(anyProblem, context: context)
        #expect(await meter.entries == 3)
        #expect(await meter.threadsGiven == [1, 1, 1])
        let peak = await meter.peak
        withKnownIssue("A6-04/B6-06: a portfolio of three strategies runs all three at once with threads = 1") {
            #expect(peak == 1, "\(peak) strategies ran at the same time with threads = 1")
        }
        #expect(analysis.others.count == 2)
    }

    @Test func moreStrategiesThanThreadsNeverRunMoreThanThreadsAtOnce() async throws {
        let meter = MemberMeter()
        let portfolio = Portfolio((0..<5).map { Occupant(name: "member \($0)", meter: meter, allowed: 2) })
        var context = SolveContext()
        context.threads = 2
        let analysis = try await portfolio.solve(anyProblem, context: context)
        #expect(await meter.entries == 5)
        #expect(await meter.threadsGiven == [1, 1, 1, 1, 1])
        let peak = await meter.peak
        withKnownIssue("A6-04/B6-06: a portfolio of five strategies runs more than two at once with threads = 2") {
            #expect(peak == 2, "\(peak) strategies ran at the same time with threads = 2")
        }
        #expect(analysis.others.count == 4)
    }

    /// Control: with a thread for every strategy the portfolio is the race it always was.
    @Test func withEnoughThreadsEveryStrategyRunsAtOnceWithItsShare() async throws {
        let meter = MemberMeter()
        let portfolio = Portfolio((0..<2).map { Occupant(name: "member \($0)", meter: meter, allowed: 2) })
        var context = SolveContext()
        context.threads = 4
        context.timeLimit = 30
        let analysis = try await portfolio.solve(anyProblem, context: context)
        #expect(await meter.entries == 2)
        #expect(await meter.peak == 2)
        #expect(await meter.threadsGiven == [2, 2])
        #expect(await meter.limitsGiven == [30, 30])
        #expect(analysis.status == .noSolution(stoppedBy: .iterationLimit))
        #expect(analysis.others.count == 1)
    }
}

extension PortfolioThreadsTests {
    /// The split itself, for every size: what runs at once, times the threads each is given,
    /// stays within the thread count; with a thread for every strategy it is the even split
    /// the portfolio always made.
    @Test func theShareOfTheStrategiesNeverExceedsTheThreads() {
        for threads in 1...16 {
            for count in 1...12 {
                let share = Portfolio.share(threads: threads, among: count)
                let label: Comment = "\(count) strategies, \(threads) threads"
                #expect(share.running * share.threadsEach <= threads, label)
                #expect(share.running == min(count, threads), label)
                #expect(share.threadsEach == max(1, threads / count), label)
            }
        }
        // A thread count or a number of strategies below one is taken as one.
        #expect(Portfolio.share(threads: 0, among: 3) == (1, 1))
        #expect(Portfolio.share(threads: -2, among: 0) == (1, 1))
        #expect(Portfolio.share(threads: 8, among: 0) == (1, 8))
    }
}
