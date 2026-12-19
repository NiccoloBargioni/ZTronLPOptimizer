
// MARK: - CUT-21.5: the cuts of an aggregation

extension MIRCuts {
    /// The most rows an aggregation adds to the row it starts from (§6.10, "Aggregation";
    /// 4, `BranchAndBoundConstants.mirMaxAggregation`).
    static let maxAggregation = BranchAndBoundConstants.mirMaxAggregation
    /// By how much the point must violate a cut for the cut to be returned: by more than
    /// this (1e-6, `BranchAndBoundConstants.mirMinViolation`).
    static let minViolation = BranchAndBoundConstants.mirMinViolation

    /// The mixed-integer rounding cuts of the aggregation that starts from `start` (§6.10,
    /// "Aggregation"): those that `x` violates by more than `minViolation`, in the order
    /// they are found.
    ///
    /// **The steps.** `mirCut` on the start base. Then, at most `maxAggregation` times:
    /// `columnToCancel` names a continuous column of the base strictly between its bounds,
    /// `partner` a row not yet used that cancels it and is tight at `x`, `aggregate` adds
    /// that row, and `mirCut` is tried on the base that results. The aggregation ends where
    /// one of the three gives nothing: no column to cancel, no row for the column that was
    /// named (the next farthest column is not tried: §13.17, item 51), or an aggregate that
    /// cannot be stored. The rows used are the start row and each row added; none is added
    /// twice.
    ///
    /// **What is returned.** Every cut of those `mirCut` calls whose violation at `x`
    /// (`Cut.violation(at:)`, on the structural columns) is above `minViolation`, as
    /// `mirCut` returned it: not cleaned, with `efficacy` 0 (`Cut.clean` is the caller's,
    /// CUT-22). Two bases of one aggregation can give the same cut, and it is then returned
    /// twice.
    ///
    /// **Validity.** Each base of the aggregation is implied by the rows used and the
    /// bounds of the columns (`S6_stored_base_implied` of
    /// `verification/lean/MIRAggregation.lean`, by induction over the rows added), and each
    /// cut by its base, its bounds and the rows the variable upper bounds were read from
    /// (`mirCut`). The point, the tightness of the rows and the order decide which cuts
    /// are found, never whether one holds. As `mirCut`'s, the cuts are for exact points.
    ///
    /// Cost: at most `maxAggregation` + 1 calls of `mirCut`, each on a base that can be as
    /// long as the rows used together; and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - start: a row of `lp` and one of its sides, as `startRows(lp:x:)` returns them.
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - vubs: the variable upper bounds of `lp`, as `variableUpperBounds(of:)` gives them.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`. As in
    ///     `substituteContinuous`.
    /// - Precondition: as `substituteContinuous`, with `start.base` as the base; `start.row`
    ///   is a row of `lp`.
    static func aggregatedMIRCuts(
        start: (row: Int, base: MIRBase), x: [Double], lp: CompiledLP,
        vubs: [Int32: (binary: Int32, bound: Double)], integer: [Bool]? = nil
    ) -> [Cut] {
        precondition(0 <= start.row && start.row < lp.m, "MIRCuts: row \(start.row) of \(lp.m)")
        let flags = integer ?? lp.integerMask()
        var cuts: [Cut] = []
        var base = start.base
        var used: Set<Int> = [start.row]
        var added = 0
        while true {
            if let cut = mirCut(base: base, x: x, lp: lp, vubs: vubs, integer: flags), cut.violation(at: x) > minViolation {
                cuts.append(cut)
            }
            guard added < maxAggregation,
                let column = columnToCancel(base, x: x, lp: lp, integer: flags),
                let found = partner(for: column, in: base, used: used, x: x, lp: lp),
                let next = aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: column, lp: lp)
            else { break }
            used.insert(found.row)
            base = next
            added += 1
        }
        return cuts
    }
}
