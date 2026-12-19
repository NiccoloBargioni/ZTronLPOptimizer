
// MARK: - CUT-21.2: the column to cancel

extension MIRCuts {
    /// How far from both of its bounds the value of a continuous column must be at the point
    /// for the aggregation to cancel it: by more than this (§6.10, "strictly between its
    /// bounds"; 1e-6, `BranchAndBoundConstants.mirBoundDistance`).
    static let boundDistance = BranchAndBoundConstants.mirBoundDistance

    /// The continuous column of `base` that the aggregation cancels next (§6.10,
    /// "Aggregation"), or `nil` where it holds none to cancel.
    ///
    /// **Which columns.** Those of the base that are not flagged integer and whose `x*` is
    /// more than `boundDistance` from both bounds of `lp`: `x* − xl > boundDistance` and
    /// `xu − x* > boundDistance`, absolute and in the column's own unit. An infinite bound
    /// is infinitely far. A value or a bound that is a NaN passes neither test.
    ///
    /// **Which of them.** The one farthest from its nearer bound, `min(x* − xl, xu − x*)`:
    /// a free column first (its distance is infinite), and among equal distances the lower
    /// column.
    ///
    /// **The bounds are the simple ones.** A column on its variable upper bound `u·y` with
    /// y fractional is strictly between its simple bounds and is cancelled, though the
    /// substitution of `mirCut` would have measured it from that bound (§13.17, item 51).
    ///
    /// **Validity.** None is at stake: the answer decides which row is added next.
    ///
    /// Cost: O(terms), and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`.
    /// - Precondition: the columns of `base` are columns of `lp`; `x` has at least `lp.n`
    ///   values; `integer`, when given, has at least `lp.n`.
    static func columnToCancel(_ base: MIRBase, x: [Double], lp: CompiledLP, integer: [Bool]? = nil) -> Int32? {
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let isInteger = integer ?? lp.integerMask()
        precondition(isInteger.count >= lp.n, "MIRCuts: \(isInteger.count) flags for \(lp.n) columns")
        var best: (column: Int32, distance: Double)?
        for (t, column) in base.columns.enumerated() where base.coefficients[t] != 0 {
            let j = Int(column)
            if isInteger[j] { continue }
            let (below, above) = (x[j] - lp.xl[j], lp.xu[j] - x[j])
            guard below > boundDistance, above > boundDistance else { continue }
            let distance = min(below, above)
            // The columns ascend: a strict comparison keeps the lower column of a tie.
            if best == nil || distance > best!.distance { best = (column, distance) }
        }
        return best?.column
    }
}
