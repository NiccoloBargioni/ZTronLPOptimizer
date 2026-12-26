// One sequence for the events of strategies that run at the same time.

import ZTronLPCore

/// Brings the events of several strategies, each reporting from a task of its own, into one
/// sequence for the listener of the enclosing solve.
///
/// A strategy reports through `SolveContext.progress`, a synchronous closure; two strategies
/// given the listener itself would call it at the same time. `callback` only queues the
/// event (a stream's `yield`: it does not suspend and keeps the order of the calls). One
/// task hands the queue, oldest first, to the enclosing solve's `EventSink`: the arrangement
/// of CP-SAT's `SolutionStore`, with a stream because the producers cannot await.
///
/// The queue has no bound: a strategy does not wait for the listener and no event is dropped.
/// The delivering task is not a child of the solve: a cancelled child would stop reading and
/// lose what the strategies report while they stop. `close()` ends it; call it on every path.
package struct EventRelay: Sendable {
    private let continuation: AsyncStream<SolverEvent>.Continuation
    private let delivery: Task<Void, Never>

    package init(into sink: EventSink) {
        let (stream, continuation) = AsyncStream<SolverEvent>.makeStream(bufferingPolicy: .unbounded)
        self.continuation = continuation
        delivery = Task {
            for await event in stream { await sink.emit(event) }
        }
    }

    /// What the strategies are given as `progress`.
    package var callback: @Sendable (SolverEvent) -> Void {
        let continuation = self.continuation
        return { event in _ = continuation.yield(event) }
    }

    /// Returns when everything queued before the call has been delivered. Events handed to
    /// `callback` afterwards are dropped.
    package func close() async {
        continuation.finish()
        await delivery.value
    }
}
