// Parallel portfolio (specification §10.3).
//
// `threads` workers run the core with different seeds and strategies. They share, through
// actors, the incumbent (`IncumbentStore`) and short learned clauses (`ClauseExchange`, LBD ≤ 2
// and ≤ 8 literals, polled at every restart). The only state workers read without hopping to
// an actor is the incumbent's objective, the stop flag and whether the incumbent is within the
// relative gap, all atomics (rule C5).
//
// Why sharing is sound under linear search. A worker derives its clauses from the constraints
// plus its current objective bound `obj ≤ z − 1`, where z is an incumbent that the store
// already holds. Such a clause may cut off solutions, but only solutions of value ≥ z, which
// cannot beat the store's incumbent. So when any worker reaches a contradiction at level 0,
// no solution better than the store's best exists — the store's best is optimal, and if the
// store is empty the model is infeasible — whatever mix of bounds the clauses came from.

import Atomics
import ZTronLPCore
import ZTronLPNumerics

/// What the workers of one solve read on their hot path.
final class SharedSearchState: Sendable {
    /// Raised when the answer is known (a proof, a feasibility solution, the gap closed) and
    /// when a worker has spent what it may spend within the relative gap.
    let stop = StopFlag()
    /// True from the moment the incumbent is within the relative gap of the proven bound. The
    /// workers then close the rest (`CPWorker.closeTheGapIfDue`).
    private let withinTheGap = ManagedAtomic<Bool>(false)
    var isWithinTheGap: Bool { withinTheGap.load(ordering: .acquiring) }
    func gapIsReached() { withinTheGap.store(true, ordering: .releasing) }
    /// The integer objective of the best incumbent; `Int64.max` while there is none.
    let bestObjective = ManagedAtomic<Int64>(Int64.max)

    init() {}
}

/// The best solution found so far, the best proven bound, and the order of the events that
/// announce them.
actor IncumbentStore {
    struct Snapshot: Sendable {
        var objective: Int64?
        var values: [Int64]?
        var worker: Int?
        var incumbents: Int
        var lowerBound: Int64
        /// Whether the incumbent is within the relative gap of the bound: `.optimal` then,
        /// whatever ends the search.
        var gapReached: Bool
    }

    private let model: CPModel
    private let shared: SharedSearchState
    private let sink: EventSink
    private let relativeGap: Double
    private let searchesOnWithinTheGap: Bool

    private var bestObjective: Int64? = nil
    private var bestValues: [Int64]? = nil
    private var bestWorker: Int? = nil
    private var incumbents = 0
    private var lowerBound = Int64.min
    private var gapReached = false

    /// Events wait here until the one task that is draining the queue delivers them, so they
    /// reach the sink in the order the store accepted them even though `offer` suspends.
    private var pendingEvents: [SolverEvent] = []
    private var draining = false

    /// With `searchesOnWithinTheGap`, as in a solve, the store stops the search when the gap is
    /// closed, and says that it is reached (`SharedSearchState.isWithinTheGap`): how long the
    /// search goes on from there is the workers' (`CPWorker.closeTheGapIfDue`). Without, it
    /// stops the search where the gap is reached.
    init(
        model: CPModel, shared: SharedSearchState, sink: EventSink, relativeGap: Double,
        searchesOnWithinTheGap: Bool = false
    ) {
        self.model = model
        self.shared = shared
        self.sink = sink
        self.relativeGap = relativeGap
        self.searchesOnWithinTheGap = searchesOnWithinTheGap
    }

    /// Offers a solution. Returns true when it became the incumbent.
    func offer(objective: Int64, values: [Int64], worker: Int, conflicts: Int) async -> Bool {
        if let best = bestObjective, objective >= best { return false }
        bestObjective = objective
        bestValues = values
        bestWorker = worker
        incumbents += 1
        shared.bestObjective.store(objective, ordering: .releasing)
        pendingEvents.append(
            .newIncumbent(objective: model.reportedObjective(objective), node: conflicts, source: "cpsat[\(worker)]"))
        checkGap()
        await drain()
        return true
    }

    /// Reports a proven lower bound on the integer objective.
    func reportBound(_ bound: Int64) async {
        // A worker's bound holds for the solutions its clauses have not cut off, and a shared
        // clause cuts off only solutions no better than an incumbent this store has held (see
        // the head of the file): the incumbent is the other half of the bound.
        let proven = bestObjective.map { Swift.min(bound, $0) } ?? bound
        guard proven > lowerBound else { return }
        lowerBound = proven
        pendingEvents.append(.boundImproved(bound: model.reportedObjective(proven), gap: currentRelativeGap()))
        checkGap()
        await drain()
    }

    func snapshot() -> Snapshot {
        Snapshot(
            objective: bestObjective, values: bestValues, worker: bestWorker, incumbents: incumbents,
            lowerBound: lowerBound, gapReached: gapReached)
    }

    /// (incumbent − bound) / max(1, |incumbent|) in the model's own units; +∞ without both.
    private func currentRelativeGap() -> Double {
        guard let best = bestObjective, lowerBound > .min else { return .infinity }
        let difference = Double(best - lowerBound) / model.objectiveScale
        return difference / Swift.max(1, Swift.abs(model.reportedObjective(best)))
    }

    /// The gap criterion of §6.5 for an exact objective: the gap is reached when incumbent −
    /// bound is at most relativeGap·|incumbent|, in the model's own units. Both are integers
    /// times the step 1/objectiveScale: while relativeGap·|incumbent| is below one step only a
    /// closed gap reaches it, and the proof is exact. The absolute gap of §6.5 and a floor of 1
    /// under |incumbent| forgive round-off in a floating-point bound; there is none here, and
    /// either would be worth up to 100 whole steps of an objective with decimals.
    ///
    /// Reached is not closed: whole steps of the objective can lie between the two, 99 of them
    /// on "max x over [1e10, 1e10 + 100]", and a better solution at any of them. A search that
    /// goes on within the gap is stopped here once it is closed.
    private func checkGap() {
        guard let best = bestObjective, lowerBound > .min else { return }
        if !gapReached {
            let difference = Double(best - lowerBound) / model.objectiveScale
            let allowed = relativeGap * Swift.abs(model.reportedObjective(best))
            guard difference <= allowed else { return }
            gapReached = true
            shared.gapIsReached()
        }
        if best <= lowerBound || !searchesOnWithinTheGap { shared.stop.set() }
    }

    private func drain() async {
        guard !draining else { return }
        draining = true
        while !pendingEvents.isEmpty {
            let event = pendingEvents.removeFirst()
            await sink.emit(event)
        }
        draining = false
    }
}

/// A bounded buffer of short learned clauses, in the portable bound-literal form.
actor ClauseExchange {
    private var clauses: [(origin: Int, literals: [BoundLiteral])] = []
    /// The sequence number of `clauses[0]`.
    private var firstSequence = 0
    private let capacity: Int

    init(capacity: Int = 4_096) {
        self.capacity = Swift.max(16, capacity)
    }

    /// Publishes a worker's new clauses and returns the ones other workers published since
    /// `cursor`, with the cursor to pass next time. One hop per restart.
    func exchange(
        from worker: Int, outgoing: [[BoundLiteral]], cursor: Int
    ) -> (incoming: [[BoundLiteral]], cursor: Int) {
        var incoming: [[BoundLiteral]] = []
        let begin = Swift.max(cursor, firstSequence) - firstSequence
        if begin < clauses.count {
            for k in begin..<clauses.count where clauses[k].origin != worker {
                incoming.append(clauses[k].literals)
            }
        }
        for literals in outgoing { clauses.append((worker, literals)) }
        let next = firstSequence + clauses.count
        // Drop the oldest half once the buffer is full; a worker that has not polled them yet
        // simply never sees them.
        if clauses.count > capacity {
            let dropped = clauses.count - capacity / 2
            clauses.removeFirst(dropped)
            firstSequence += dropped
        }
        return (incoming, next)
    }
}
