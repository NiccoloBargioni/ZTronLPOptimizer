
    /// Puts new working bounds on one column and keeps `activity` and the number of
    /// crossed columns current with them: the activity by an update from the bounds as they
    /// were (`RowActivity.update` trusts its `from`). The one place where a working bound
    /// is tightened. The bounds as they were go on the trail first, and beside them what
    /// `activity` holds for each row of the column, for `undo(to:)` to write back. The queue
    /// is the caller's business.
    private mutating func install(column: Int, lower newLower: Double, upper newUpper: Double) {
        let old = (lower: lower[column], upper: upper[column])
        trail.append((Int32(column), old.lower, old.upper))
        for p in lp.a.range(ofColumn: column) {
            savedActivities.append(activity.saved(row: Int(lp.a.rowIndex[p])))
        }
        write(column: column, lower: newLower, upper: newUpper)
        activity.update(column: column, from: old, to: (newLower, newUpper))
    }

    /// Writes the working bounds of one column and keeps the number of crossed columns
    /// current: the one place that does (PRP-01.5), for a tightening and for an undo alike.
    /// The activity and the trail are the caller's business.
    private mutating func write(column: Int, lower newLower: Double, upper newUpper: Double) {
        let old = (lower: lower[column], upper: upper[column])
        lower[column] = newLower
        upper[column] = newUpper
        let integer = isInteger[column]
        let feasibility = tolerances.primalFeasibility
        let wasCrossed = Self.crosses(lower: old.lower, upper: old.upper, integer: integer, tolerance: feasibility)
        let isCrossed = Self.crosses(lower: newLower, upper: newUpper, integer: integer, tolerance: feasibility)
        if isCrossed != wasCrossed { crossedColumns += isCrossed ? 1 : -1 }
    }
