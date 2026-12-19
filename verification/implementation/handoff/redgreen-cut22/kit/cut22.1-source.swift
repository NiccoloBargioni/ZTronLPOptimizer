
// MARK: - CUT-22.1: the separator

extension MIRCuts {
    /// A separation round of §6.10: the mixed-integer rounding cuts of the first `limit`
    /// start rows at `x`, cleaned.
    ///
    /// **What is tried.** The sides of `startRows(lp:x:)`, in that order, the first
    /// `min(limit, their count)` of them: `limit` counts the start rows **tried**, not the
    /// cuts, as the limit of `GomoryCuts.gomoryCuts` does, and a `limit` of 0 or less tries
    /// none. An equality that the point satisfies takes two of the places, one a side. Each
    /// start row goes through `aggregatedMIRCuts(start:x:lp:vubs:integer:)`: its own cut,
    /// then that of each aggregate, up to `maxAggregation` rows added. The variable upper
    /// bounds (`variableUpperBounds(of:)`) and the integer flags are read once a call, and
    /// not at all where no row is tried: a point with every integer column at an integer
    /// has no start row and gives `[]`.
    ///
    /// **What is returned.** Every cut found that `Cut.clean(against:minEfficacy:at:)` lets
    /// pass, as it leaves it, in the order found: by start row, and of one start row by the
    /// number of rows added. So each has the family `.mir`, finite numbers, no term below
    /// the floor of §6.7, the right-hand side relaxed as a Gomory cut's is (§6.10 step 5),
    /// and in `efficacy` its efficacy at `x`, which is at least `minEfficacy`: `clean`
    /// stores it, so no `setEfficacy` follows. **The same cut can come back more than once**
    /// (two bases of one aggregation that round alike, the two sides of an equality, two
    /// start rows that aggregate the same rows): nothing is compared here; `CutPool.add`
    /// keeps one of identical cuts. A cut that is refused, by the rounding or by the
    /// cleaning, is refused silently: nothing is counted, as for a cover.
    ///
    /// **Validity.** Each cut holds at every point of `lp` with its integer columns at
    /// integers, exactly: `aggregatedMIRCuts` says why for the cut as found, and `clean`
    /// returns a cut that holds wherever the one handed in and the bounds of `lp` do. The
    /// rows of `lp` are read as they stand, cuts of earlier rounds among them, and so are
    /// its bounds: with the bounds of a node the cuts are that node's. The point decides
    /// which cuts are found, never whether one holds. **Exact points only**: what a point
    /// that a solver admits with a tolerance can miss such a cut by is in `mirCut`
    /// (specification v0.2 §13.17, item 50 (a)); the relaxation of `clean` is all that is
    /// allowed for it.
    ///
    /// Cost: `startRows` once, which reads every row and sorts the tight ones before the
    /// limit applies; `variableUpperBounds` once; then per start row what
    /// `aggregatedMIRCuts` costs, and one `clean` per cut found.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, one value per structural column.
    ///   - limit: the most start rows to try.
    ///   - minEfficacy: handed to `clean` as it is.
    /// - Precondition: `lp.scaling == nil`; `x.count == lp.n` (what `clean` asks).
    static func mirCuts(lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double) -> [Cut] {
        var gate = WorkGate(deadline: .none)
        return mirCuts(lp: lp, x: x, limit: limit, minEfficacy: minEfficacy, gate: &gate)
    }

    /// `mirCuts` under a gate: after each start row tried, a stop that `gate` reports
    /// (`pendingStop`: a cancellation, a raised flag, the deadline) ends the separation with
    /// the cuts found so far, as in `GomoryCuts.gomoryCuts` and
    /// `KnapsackCoverCuts.coverCuts`. Nothing is thrown; the loop finds the stop at its next
    /// check. One start row is the least that is done between two looks at the gate:
    /// nothing below this function takes one.
    static func mirCuts(
        lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double, gate: inout WorkGate
    ) -> [Cut] {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(x.count == lp.n, "MIRCuts: one value per structural column, \(x.count) given for \(lp.n)")
        guard limit > 0 else { return [] }
        let flags = lp.integerMask()
        let tried = startRows(lp: lp, x: x, integer: flags).prefix(limit)
        guard !tried.isEmpty else { return [] }
        let vubs = variableUpperBounds(of: lp)
        var cuts: [Cut] = []
        for start in tried {
            for cut in aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs, integer: flags) {
                if let kept = cut.clean(against: lp, minEfficacy: minEfficacy, at: x) { cuts.append(kept) }
            }
            if gate.pendingStop != nil { break }
        }
        return cuts
    }
}
