import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The events of one search reach the listener in the order the search produced them, with any
/// number of workers: no `.boundImproved` after a tighter one, no `.newIncumbent` after a
/// better one, no node count after a larger one.
@Suite struct EventOrderTests {
    /// What a recorded event sequence of a maximization holds, and how much of it arrived late.
    struct Order {
        var boundEvents = 0
        /// Bound events that do not improve on a bound delivered before them.
        var staleBounds = 0
        var staleIncumbents = 0
        var nodeCountsGoingBack = 0

        init(_ events: [SolverEvent]) {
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

    /// One recorded best-bound search: the bound moves at almost every node.
    static func order(threads: Int) async throws -> Order {
        var context = SolveContext()
        context.threads = threads
        let recorder = EventRecorder(context: context)
        let analysis = try await BranchAndBound(engine: Simplex(.dual), nodeSelection: .bestBound)
            .solve(problem, context: recorder.context)
        #expect(analysis.status == .optimal)
        return Order(await recorder.finish())
    }

    /// Control: one worker is one producer, and its events were always in order.
    @Test func oneWorkerDeliversItsEventsInOrder() async throws {
        let order = try await Self.order(threads: 1)
        #expect(order.boundEvents > 100)
        #expect(order.staleBounds == 0 && order.staleIncumbents == 0 && order.nodeCountsGoingBack == 0)
    }

    @Test func eightWorkersDeliverTheirEventsInOrder() async throws {
        var total = Order([])
        for _ in 0..<8 {
            let order = try await Self.order(threads: 8)
            total.boundEvents += order.boundEvents
            total.staleBounds += order.staleBounds
            total.staleIncumbents += order.staleIncumbents
            total.nodeCountsGoingBack += order.nodeCountsGoingBack
        }
        #expect(total.boundEvents > 800)
        #expect(total.staleBounds == 0, "\(total.staleBounds) of \(total.boundEvents) bound events arrived after a tighter one")
        #expect(total.staleIncumbents == 0 && total.nodeCountsGoingBack == 0)
    }
}
