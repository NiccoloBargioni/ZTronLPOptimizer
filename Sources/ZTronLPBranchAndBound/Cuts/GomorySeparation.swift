// The separation round of §6.5 (CUT-07): which rows of the tableau are tried, and in what order
// (CUT-07.1), and the round that tries them (CUT-07.2).

import ZTronLPCore
import ZTronLPNumerics

extension GomoryCuts {
    /// The columns of `[A −I]` whose tableau rows a separation round tries, in the order it
    /// tries them (§6.5: "most fractional first"): structural columns `0..<n`, the logical of
    /// row i at `n + i`. The array holds no column twice and may be empty.
    ///
    /// **Which columns.** Those `basis.status` marks `.basic` and `integerFlags(of: lp)` flags
    /// integer: an integer structural column, or the logical of a row whose coefficients are
    /// integers on integer columns (`logicalIsInteger`). It is the flag `gomoryCut` tests with
    /// its default `integer`, so no candidate is a row it refuses as `.continuousBasicColumn`.
    ///
    /// **Its value.** The one `Tableau.row(ofBasicColumn:)` reports as the row's `value`:
    /// `x[j]` for a structural column, the activity `a_i·x` of its row for a logical, the
    /// activities by the same `lp.rowActivity(x)`, so that the doubles are the same. No
    /// factorization is built here.
    ///
    /// **Its fraction.** f₀ = `gomoryFraction(value)`, and a column is a candidate when that
    /// is not `nil`: f₀ in [`minFraction`, `maxFraction`] to `fractionSlack`. A value that is
    /// NaN or infinite gives none. This f₀ ranks the row and is not the f₀ of its cut, which
    /// `shifted` computes from the bounds: a candidate's row can still be refused there.
    ///
    /// **The order.** By the key `(d, column)`, ascending, where d is the distance of f₀ from
    /// 0.5 counted in whole multiples of `fractionSlack`, rounded to the nearest. The distance
    /// itself would not do: fractions that are equal on paper differ in their last digits as
    /// doubles (3.4 − 3 and 7.6 − 7 are 0.1 from 0.5 on paper, 0.9e-16 more and 3.6e-16 less in doubles), and the
    /// order of such a pair would be an accident of the integer parts. "Equal within a
    /// tolerance" would not do either: it does not chain (a = b and b = c without a = c), so
    /// it is no order and a sort by it has no defined result. The key is a pair of integers,
    /// compared exactly: a total order, the same on every call. Two distances less than half
    /// a slack apart can still fall on the two sides of a rounding boundary and be ordered by
    /// it; they are never ordered against a distance more than one slack away.
    ///
    /// **Assumes** that `basis` is a basis of this `lp` (`n + m` statuses; the count is
    /// checked) and `x` the point of that basis. Neither optimality nor feasibility is used,
    /// and `basis.basic` is not read: like `Tableau`, this reads `basis.status`.
    ///
    /// Cost: O(n + m + nnz) for the flags (when they are not handed in) and the activities,
    /// and O(k·log k) for the sort of the k candidates; two arrays of n + m and m entries.
    ///
    /// - Parameter integer: `nil` for `integerFlags(of: lp)`. A caller that has built the
    ///   flags hands them in so that they are not built twice, and then promises that they
    ///   are one flag per column of `[A −I]`, n + m of them (checked), and the flags it
    ///   hands to `gomoryCut` for these rows: with other flags a candidate can be a row that
    ///   `gomoryCut` refuses as `.continuousBasicColumn`.
    /// - Precondition: `lp.scaling == nil` (that of `integerFlags(of:)`); `x.count == lp.n`;
    ///   `basis.status.count == lp.n + lp.m`; `integer`, when given, has `lp.n + lp.m` flags.
    static func gomoryCandidates(lp: CompiledLP, basis: Basis, x: [Double], integer: [Bool]? = nil) -> [Int32] {
        precondition(x.count == lp.n, "GomoryCuts: one value per structural column, \(x.count) given for \(lp.n)")
        precondition(
            basis.status.count == lp.n + lp.m,
            "GomoryCuts: the basis has \(basis.status.count) statuses, the problem \(lp.n) + \(lp.m) columns")
        let n = lp.n
        let flags = integer ?? integerFlags(of: lp)
        precondition(flags.count == n + lp.m, "GomoryCuts: \(flags.count) integer flags for \(n) + \(lp.m) columns")
        let activity = lp.rowActivity(x)                // one sweep over the entries of A
        var keyed: [(distance: Int, column: Int32)] = []
        for j in basis.status.indices where basis.status[j] == .basic && flags[j] {
            let value = j < n ? x[j] : activity[j - n]
            guard let fraction = gomoryFraction(value) else { continue }
            // The fraction is finite and within the range, to the slack: the quotient is at
            // most 0.49 / fractionSlack + 1, far inside Int.
            let distance = ((fraction - 0.5).magnitude / fractionSlack).rounded()
            keyed.append((Int(distance), Int32(j)))
        }
        keyed.sort { $0.distance != $1.distance ? $0.distance < $1.distance : $0.column < $1.column }
        return keyed.map { $0.column }
    }

/// A separation round of §6.5: the Gomory cuts of the first `limit` candidate rows, and
    /// beside them the refusal of every row tried that gave none.
    ///
    /// **What is tried.** The rows of the columns of `gomoryCandidates(lp:basis:x:)`, in that
    /// order, the first `min(limit, candidates.count)` of them: `limit` counts the rows
    /// **tried**, not the cuts, and a `limit` of 0 or less tries none. Each row is
    /// `Tableau.row(ofBasicColumn:)` of one tableau and goes through
    /// `gomoryCut(fromRow:lp:basis:x:bounds:integer:minEfficacy:)` with one set of bounds
    /// (`bounds`, or `bounds(of: lp)` for `nil`, built once) and one set of integer flags
    /// (`integerFlags(of: lp)`, built once, the ones the candidates were chosen with).
    ///
    /// **What is returned.** `cuts`: the cut of every row that gave one, as `gomoryCut`
    /// returned it, in the order tried. `refused`: the refusal of every row that gave none,
    /// in the order tried (§6.5 step 3: a refusal is counted, never silent). So
    /// `cuts.count + refused.count` is the number of rows tried. Nothing else is done to a
    /// cut here: no sorting and no selection among them (§6.7). What holds of each cut is
    /// what `gomoryCut` guarantees, within the bounds it was handed.
    ///
    /// **A basis that cannot be factored.** `Tableau(lp:basis:x:)` throws then, no row can
    /// be read, and both arrays are empty. This one case is not counted: it is not a refusal
    /// of a row, and the result does not tell it from a round with no candidate.
    ///
    /// **`.noTerm`.** A row refused as `.noTerm` has every term left with an exact integer
    /// coefficient on an integer-valued t and a right-hand side whose fraction is in the
    /// range: an integer would equal a number that is not one, so no integer point within
    /// the bounds satisfies the row (`N3_row_by_min` of `verification/lean/GomoryNoTerm.lean`;
    /// `N5_e_equal_f` there is why the `.trivial` refusal has to come before it). To the
    /// row's relaxation the problem at hand has no integer point. The separator does not
    /// conclude that: the row is counted in `refused` as `.noTerm`, like any other refusal,
    /// and what is made of it is the caller's.
    ///
    /// **Assumes** what `gomoryCandidates` and `gomoryCut` assume: `basis` is a basis of this
    /// `lp` and `x` the point of that basis, the problem is not scaled, and `bounds`, when
    /// given, holds the bounds of the n + m columns of `[A −I]` under which the cuts are
    /// wanted (a node's bounds give cuts of that node, not of the tree). Optimality is not
    /// used. `minEfficacy` is handed to every row as it is.
    ///
    /// Cost: O(n + m + nnz) and a sort for the candidates; then, if a row is tried, one
    /// factorization of the basis and one `bounds(of:)` (when `bounds` is `nil`), and per row
    /// tried one `Tableau.row(ofBasicColumn:)` and what `gomoryCut` costs. With no row to try
    /// nothing is factored.
    ///
    /// - Precondition: those of `gomoryCandidates`.
    static func gomoryCuts(
        lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil, limit: Int, minEfficacy: Double
    ) -> (cuts: [Cut], refused: [Refusal]) {
        var gate = WorkGate(deadline: .none)
        return gomoryCuts(
            lp: lp, basis: basis, x: x, bounds: bounds, limit: limit, minEfficacy: minEfficacy, gate: &gate)
    }

    /// `gomoryCuts` under a gate (specification v0.2 §6.8, row CUT-16.1): after each row tried,
    /// a stop that `gate` reports (`pendingStop`: cancellation, a raised flag, the deadline) ends
    /// the separation, and what the rows tried gave is returned. Nothing is thrown: the loop
    /// finds the stop at its next check. (`tick()` suspends, and a separator does not; the
    /// gate's `pendingStop` is what code that cannot suspend asks.)
    static func gomoryCuts(
        lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds? = nil, limit: Int, minEfficacy: Double,
        gate: inout WorkGate
    ) -> (cuts: [Cut], refused: [Refusal]) {
        let flags = integerFlags(of: lp)
        let tried = gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags).prefix(max(limit, 0))
        guard !tried.isEmpty, let tableau = try? Tableau(lp: lp, basis: basis, x: x) else { return ([], []) }
        let bounds = bounds ?? GomoryCuts.bounds(of: lp)
        var (cuts, refused): ([Cut], [Refusal]) = ([], [])
        for column in tried {
            let row = tableau.row(ofBasicColumn: Int(column))
            switch gomoryCut(
                fromRow: row, lp: lp, basis: basis, x: x, bounds: bounds, integer: flags, minEfficacy: minEfficacy)
            {
            case .success(let cut): cuts.append(cut)
            case .failure(let refusal): refused.append(refusal)
            }
            if gate.pendingStop != nil { break }
        }
        return (cuts, refused)
    }
}
