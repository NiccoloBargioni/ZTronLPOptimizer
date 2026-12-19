    /// Takes back every change of bounds above `mark`, the last one first: after it the
    /// working bounds are those the propagator had when `mark()` returned `mark`, bit for
    /// bit, the trail has that height again, and the same mark can be undone to again.
    /// The activities are brought back by an update from the bounds as they are to the
    /// bounds as they were.
    ///
    /// The queue is emptied: what was queued since the mark was queued for changes that are
    /// gone. When `mark()` saved a queue at this height, its rows are queued again, in their
    /// order, because nobody has looked at them with these bounds. A crossing row that
    /// `propagate(workLimit:)` reported is forgotten when no column is crossed any more.
    /// `work` grows by the stored entries of each column put back.
    ///
    /// - Parameter mark: A value that `mark()` returned and that is not above the height of
    ///   the trail (a mark is spent once the trail has been undone below it). Anything else
    ///   stops the process: it is a mistake of the caller's that no answer would repair.
    public mutating func undo(to mark: Int) {
        precondition(
            mark >= 0 && mark <= trail.count,
            "LinearPropagator.undo: \(mark) is not a mark of this trail (its height is \(trail.count))")
        while trail.count > mark {
            let entry = trail.removeLast()
            let column = Int(entry.column)
            work += lp.a.range(ofColumn: column).count
            let current = (lower: lower[column], upper: upper[column])
            write(column: column, lower: entry.lower, upper: entry.upper)
            activity.update(column: column, from: current, to: (entry.lower, entry.upper))
        }
        queue.removeAll()
        while let saved = savedQueues.last, saved.height > mark { savedQueues.removeLast() }
        if let saved = savedQueues.last, saved.height == mark {
            for row in saved.rows { queue.enqueue(row) }
        }
        if crossedColumns == 0 { crossingRow = nil }
    }

