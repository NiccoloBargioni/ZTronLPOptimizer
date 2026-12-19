    /// The trail (§8.2; PRP-02.1): one entry for every change of a column's working bounds,
    /// in the order of the changes, with the column and both of its bounds as they were
    /// before the change. A change is one call of `install`: a tightening that moves both
    /// sides of a column is one entry, and so is a `fix`, so the height counts the changes
    /// and not the sides moved. A call that changes nothing leaves no entry.
    public private(set) var trail: [(column: Int32, lower: Double, upper: Double)] = []
    /// The queues that `mark()` found with rows on them, each with the height of the trail
    /// it was taken at: ascending in height, at most one a height. `undo(to:)` puts the one
    /// of its mark back.
    private var savedQueues: [(height: Int, rows: [Int])] = []
    /// What `activity` held for the rows of a changed column before the change (PRP-02.3):
    /// beside each entry of the trail, one saved row for each stored entry of its column, in
    /// the column's order. `undo(to:)` writes them back, the last first.
    private var savedActivities: [RowActivity.SavedRow] = []
