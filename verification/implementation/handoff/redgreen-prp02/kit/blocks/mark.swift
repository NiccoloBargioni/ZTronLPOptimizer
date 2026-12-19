    // MARK: - The trail and undo (PRP-02)

    /// The height of the trail: the number of changes of bounds that have been made and not
    /// undone. Hand it to `undo(to:)` to take back what comes after.
    ///
    /// When rows are queued, the queue is saved with the mark: those rows have not been
    /// looked at with the bounds of this height (a new propagator, a column set or fixed
    /// since the last propagation, a propagation that ended `.limit` or `.infeasible`), and
    /// `undo(to:)` has to leave them queued. That is why the function is mutating. With an
    /// empty queue, the case after `.consistent`, nothing is saved and nothing changes. Of
    /// two marks at one height the queue of the first is kept: at one height rows only leave
    /// the queue, so it holds the queue of the second. A propagation that ends `.consistent`
    /// at the height of a saved queue drops it: its rows have been looked at.
    ///
    /// - Returns: `trail.count`.
    public mutating func mark() -> Int {
        let height = trail.count
        if !queue.isEmpty && savedQueues.last?.height != height {
            savedQueues.append((height, queue.rows))
        }
        return height
    }

