import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Records the events of a solve in the order the listener received them. The `progress`
/// callback is synchronous, so it yields into an unbounded stream.
final class EventTap: Sendable {
    private let stream: AsyncStream<SolverEvent>
    private let continuation: AsyncStream<SolverEvent>.Continuation

    init() {
        var created: AsyncStream<SolverEvent>.Continuation?
        stream = AsyncStream<SolverEvent>(bufferingPolicy: .unbounded) { created = $0 }
        continuation = created!
    }

    var callback: @Sendable (SolverEvent) -> Void {
        let continuation = self.continuation
        return { event in continuation.yield(event) }
    }

    /// Ends the recording and returns everything recorded, in order.
    func finish() async -> [SolverEvent] {
        continuation.finish()
        var all: [SolverEvent] = []
        for await event in stream { all.append(event) }
        return all
    }
}

/// Finding A4-09: the events of one search reach the listener in the order the search
/// produced them, with any number of workers.
@Suite struct EventOrderTests {
    /// How many events of maximizations arrived after an event they do not improve on.
    struct Order {
        var boundEvents = 0
        var staleBounds = 0
        var staleIncumbents = 0
        var nodeCountsGoingBack = 0

        mutating func add(_ events: [SolverEvent]) {
            var bound = Double.infinity          // an upper bound: it only comes down
            var incumbent = -Double.infinity     // the objective only goes up
            var processed = 0
            for event in events {
                switch event {
                case .boundImproved(let value, _):
                    boundEvents += 1
                    if value >= bound { staleBounds += 1 } else { bound = value }
                case .newIncumbent(let value, _, _):
                    if value <= incumbent { staleIncumbents += 1 } else { incumbent = value }
                case .nodes(let count, _):
                    if count < processed { nodeCountsGoingBack += 1 } else { processed = count }
                default:
                    break
                }
            }
        }
    }

    static let problem = InstanceGenerator.randomMILP(rows: 12, columns: 60, seed: 4242, upper: 1)

    /// Best-bound searches with `threads` workers: the bound moves often.
    static func order(threads: Int, runs: Int) async throws -> Order {
        var order = Order()
        for _ in 0..<runs {
            let tap = EventTap()
            var context = SolveContext()
            context.threads = threads
            context.progress = tap.callback
            let analysis = try await BranchAndBound(engine: Simplex(.dual), nodeSelection: .bestBound)
                .solve(problem, context: context)
            #expect(analysis.status == .optimal)
            order.add(await tap.finish())
        }
        return order
    }

    /// Control: one worker is one producer, and its events were always in order.
    @Test func oneWorkerDeliversItsEventsInOrder() async throws {
        let order = try await Self.order(threads: 1, runs: 1)
        #expect(order.boundEvents > 10)
        #expect(order.staleBounds == 0 && order.staleIncumbents == 0 && order.nodeCountsGoingBack == 0)
    }

    @Test func severalWorkersDeliverTheirEventsInOrder() async throws {
        let order = try await Self.order(threads: 4, runs: 6)
        #expect(order.boundEvents > 50)
        #expect(order.staleBounds == 0, "\(order.staleBounds) of \(order.boundEvents) bound events arrived stale")
        #expect(order.staleIncumbents == 0 && order.nodeCountsGoingBack == 0)
    }
}

@Suite struct EventQueueTests {
    /// Eight tasks offer solutions to one tree and deliver. Task t offers −(8·step + t) at each
    /// step, so the first offer of a step is below everything offered before it and at least
    /// 200 offers are accepted. Whatever the interleaving, the listener gets the tree's
    /// incumbent history: every event, once, in the tree's order.
    @Test func concurrentOffersReachTheListenerInTheTreesOrder() async {
        let tap = EventTap()
        let sink = EventSink(tap.callback)
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        await withTaskGroup(of: Void.self) { group in
            for task in 0..<8 {
                group.addTask {
                    for step in 0..<200 {
                        let objective = -Double(step * 8 + task)
                        let accepted = await tree.offerIncumbent(
                            objective: objective, x: [0], node: step, source: "task \(task)", reportedObjective: objective)
                        if accepted != nil { await tree.deliver(to: sink) }
                    }
                }
            }
        }
        var delivered: [Double] = []
        for event in await tap.finish() {
            if case .newIncumbent(let objective, _, _) = event { delivered.append(objective) }
        }
        let history = await tree.incumbentHistory.map(\.objective)
        #expect(delivered == history)
        #expect(history.count >= 200 && history == history.sorted(by: >))
    }
}
