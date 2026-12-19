
// MARK: - CUT-21.1: the rows to start from

extension MIRCuts {
    /// How much slack a side of a row may have at the point and count as tight: at most
    /// `rowTightness · max(1, |rhs|)` (§6.10, "Aggregation"; 1e-6,
    /// `BranchAndBoundConstants.mirRowTightness`).
    static let rowTightness = BranchAndBoundConstants.mirRowTightness
    /// How far from an integer the value of an integer column must be to count as
    /// fractional: by more than this (1e-6, `BranchAndBoundConstants.mirMinFractionality`,
    /// the default integrality tolerance of the search).
    static let minFractionality = BranchAndBoundConstants.mirMinFractionality

    /// `rhs − Σ a_j·x_j`: the slack of `base` at `x`, at least 0 where `x` satisfies it.
    /// Summed to nearest in the order of the base: a figure to choose rows by, on which
    /// nothing of a cut's validity rests.
    ///
    /// - Precondition: the columns of `base` index `x`.
    static func slack(of base: MIRBase, at x: [Double]) -> Double {
        var activity = 0.0
        for (t, column) in base.columns.enumerated() { activity += base.coefficients[t] * x[Int(column)] }
        return base.rhs - activity
    }

    /// Whether `base` is tight at `x` (§6.10, "Aggregation"): its slack there is at most
    /// `rowTightness · max(1, |rhs|)`. The test has one side: a base that `x` violates is
    /// tight too, by however much. A slack that is a NaN is not tight.
    ///
    /// - Precondition: as `slack(of:at:)`.
    static func isTight(_ base: MIRBase, at x: [Double]) -> Bool {
        slack(of: base, at: x) <= rowTightness * max(1, abs(base.rhs))
    }

    /// How far `value` is from the nearest integer, or `nil` where it is not finite.
    static func fractionality(_ value: Double) -> Double? {
        value.isFinite ? abs(value - value.rounded()) : nil
    }

    /// The base inequalities the aggregation starts from at `x` (§6.10, "Aggregation"), in
    /// the order they are tried: each side of a problem row that is tight at `x` and holds an
    /// integer column whose value there is fractional, the side with the most fractional
    /// such column first.
    ///
    /// **Which sides.** For every row, each base of `mirBases(row:lp:)` (the upper side,
    /// then the negated lower side) that `isTight` at `x`: so both sides of an equality that
    /// `x` satisfies, and of a ranged row the side `x` is on. Of those, the ones with a term
    /// on a column that is flagged integer and whose `x*` is more than `minFractionality`
    /// from the nearest integer. A row without such a column is left out, whatever its
    /// slack, and so is a row with an entry that is not finite (it has no base).
    ///
    /// **The order.** By the largest distance from an integer among those columns of the
    /// side, the largest first; among equal ones the lower row first, and of one row the
    /// upper side before the lower. "Equal" is read as in the Gomory round
    /// (`GomoryCuts.gomoryCandidates`): the distance is counted in whole multiples of
    /// `GomoryCuts.fractionSlack` (1e-9), rounded to the nearest, so that the key is a pair
    /// of integers and the order a total one. Values that are equally fractional on paper
    /// differ in their last digits as doubles (1.4 − 1 and 3 − 2.6), and without the count
    /// the order of such rows would be an accident of their integer parts.
    ///
    /// **Validity.** None is at stake: every base returned is a side of a row of the problem
    /// as it is stored (`B1_bases_hold` of `verification/lean/MIRSubstitution.lean`), whether
    /// it is tight or not. The list decides which rows are tried, and in what order.
    ///
    /// Cost: O(n + m + nnz): one pass over the rows for the bases and their slacks, and a
    /// sort of those kept.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, of which the structural values are read.
    ///   - integer: one flag per structural column; `nil` for `lp.integerMask()`.
    /// - Precondition: `lp.scaling == nil` (a scaled column is not an integer where the
    ///   problem's is); `x` has at least `lp.n` values; `integer`, when given, has at least
    ///   `lp.n`.
    static func startRows(lp: CompiledLP, x: [Double], integer: [Bool]? = nil) -> [(row: Int, base: MIRBase)] {
        precondition(lp.scaling == nil, "MIRCuts: the problem must be the unscaled one")
        precondition(x.count >= lp.n, "MIRCuts: a point of \(x.count) values for \(lp.n) columns")
        let isInteger = integer ?? lp.integerMask()
        precondition(isInteger.count >= lp.n, "MIRCuts: \(isInteger.count) flags for \(lp.n) columns")
        var keyed: [(units: Int, row: Int, side: Int, base: MIRBase)] = []
        for i in 0..<lp.m {
            for (side, base) in mirBases(row: i, lp: lp).enumerated() where isTight(base, at: x) {
                var most = 0.0
                for column in base.columns where isInteger[Int(column)] {
                    if let distance = fractionality(x[Int(column)]), distance > most { most = distance }
                }
                guard most > minFractionality else { continue }
                // At most 0.5 / fractionSlack: far inside Int.
                keyed.append((Int((most / GomoryCuts.fractionSlack).rounded()), i, side, base))
            }
        }
        keyed.sort {
            if $0.units != $1.units { return $0.units > $1.units }
            return $0.row != $1.row ? $0.row < $1.row : $0.side < $1.side
        }
        return keyed.map { (row: $0.row, base: $0.base) }
    }
}
