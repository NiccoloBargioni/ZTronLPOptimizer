// Rule "doubleton equations" of specification v0.2 §7.8 (group MPR-03).
//
// A doubleton equation is an equality row with two columns left in it:
//
//     a_j·x_j + a_k·x_k = b      which holds exactly when      x_j = p − q·x_k,
//                                                              p = b / a_j,  q = a_k / a_j
//
// (`D1_row_iff`, `D1_row_iff_pq` in `verification/lean/DoubletonEquations.lean`; that file's
// sections D1 to D9 are cited below by number). What an error of x_k is worth to the columns
// that left for it, which the tolerances and the rounding below are judged by, is in
// `verification/lean/DoubletonErrors.lean` (sections E1 to E9).
//
// MPR-03.3, this step: `doubleton(row:)` recognises such a row and says which of its two
// columns leaves.
//
// What a doubleton equation is here:
//
// - the row is active and an equation: its two working bounds are equal and finite. An
//   inequality or a range is not one (D9 (f): read as an equation it loses points and the
//   optimum);
// - it has exactly two stored entries in columns that are still in the problem, in two
//   different columns, both finite and not 0. A row with a stored zero beside two entries
//   is not taken (a reduction missed, nothing wrong); a zero entry is no entry to divide by
//   (D9 (a));
// - neither column is fixed (`xl < xu` for both): with a fixed column the row is a
//   singleton row once rule 1 has taken the column, and that rule's.
//
// Which column leaves (§7.8, rows MPR-03.3; the order of two continuous columns since the
// repair of §13.17 item 76 (c)):
//
// - of a continuous and an integer column, the continuous one, never the integer one (D6
//   (e): removing the integer column gains a point);
// - of two continuous columns, the one with fewer entries in other active rows, then the
//   one with the lower index: *the row's order*. **Unless that lets an error grow.** An
//   error of x_k arrives in x_j times |q| (`E1_move`), and in a column that left for x_j
//   before also times the ratio of that step: along a chain the ratios multiply
//   (`E2_step`, `E3_product`). The two roles of a row have the ratios q and 1/q, of which
//   one is at most 1 in magnitude (`E7_role`). Where the first role would bring the growth
//   above `doubletonOrderGrowth` (2, the factor of HiGHS's own choice), the role with the
//   smaller growth goes first (`growth(of:)`), also with a longer column (below); if that
//   one cannot be substituted (the 1e8 limit, for instance), the row's order stands. With no
//   other row for either column the row's order stands as well: x_k is then an empty
//   column, which the presolve puts on one of its ends;
// - of two integer columns, one for which `a_k/a_j` and `b/a_j` are whole (the pair then
//   keeps integrality: D6 (b)); both roles are tried, in the row's order (D6 (d):
//   `2·x_j + x_k = 3` must not remove x_j and may remove x_k). No role: no doubleton, and
//   NOT an infeasible row (`2·x_j + 3·x_k = 5` holds at (1, 1)). A whole q with a p that
//   is not whole means no integer point (D6 (c)); the rule says nothing there either, and
//   M3 finds the row (`2·x + 4·y = 7`: tested);
// - a column that leaves has at most `doubletonMaxColumn` entries in other active rows (at
//   most `doubletonLongestColumn` where it leaves because the other one would let an error
//   grow), and `allows(.doubletonEquations, column:)` is asked for it (MPR-01).
//
// "Whole" in doubles is two tests (`doubletonIntegrality`), because the first alone is
// refuted: with p̂ and q̂ the rounded quotients and |x_k| ≤ M, the point (p̂ − q̂·x_k, x_k)
// misses the row by up to `|a_j|·(|q − q̂|·M + |p − p̂|)`, attained (`D8_rounding`,
// `D8_attained`).
//
// 1. The row's test: `|q − q̂| ≤ 1e-9` and `|p − p̂| ≤ 1e-9`, absolute, with q̂ not 0.
// 2. The miss, one of two ways:
//    - `d = |q − q̂|·M + |p − p̂|` over the working box of x_k is below 1/2 (so that
//      p̂ − q̂·x_k is the whole number nearest to the row's value: D8) and `|a_j|·d` is at
//      most the feasibility tolerance. Only where that box is bounded: else there is no M;
//    - the three numbers are the doubles nearest to numbers in the whole ratio, for all the
//      doubles can say: `|q̂·a_j − a_k|` and `|p̂·a_j − b|` are each at most what half a
//      unit in the last place of the two numbers in it explains (`E9_whole_pair`; tenths
//      always pass: `E9_tenths`). Then the pair is the one the data mean, over any box:
//      `0.1·x + 0.3·y = 0.7` is x = 7 − 3·y. A row in whole numbers has no miss at all.
//
// The distances are measured by fused residuals, `|a_k − q̂·a_j|`, which are exact but for
// one rounding each; `q − q̂` formed from the rounded quotient would be 0 for every ratio
// within half a unit in the last place of a whole number.

extension PresolveWorkspace {
    /// A doubleton equation of the working problem and the roles of its two columns.
    struct Doubleton: Sendable, Equatable {
        /// The row, i.
        let row: Int
        /// The column that leaves the problem, j.
        let removed: Int
        /// The column that stays and stands for both, k.
        let kept: Int
        /// a_j: the entry of the removed column in the row, as the working matrix has it.
        let removedCoefficient: Double
        /// a_k: the entry of the kept column in the row, as the working matrix has it.
        let keptCoefficient: Double
        /// b: the working bound of the row, which is both of its sides.
        let rhs: Double
        /// p of `x_j = p − q·x_k` as the rule uses it: `fl(b / a_j)`; for two integer
        /// columns the whole number that is.
        let constant: Double
        /// q of `x_j = p − q·x_k` as the rule uses it: `fl(a_k / a_j)`; for two integer
        /// columns the whole number that is. Never 0.
        let ratio: Double
        /// Whether both columns are integer. `constant` and `ratio` are then whole.
        let integral: Bool

        /// The value the removed column comes back with where the kept one is at `x`: the
        /// formula of the primal postsolve itself (`Presolve.doubletonValue`), so that what
        /// is judged here is what a user gets.
        func removedValue(at x: Double) -> Double {
            Presolve.doubletonValue(
                kept: x, removedCoefficient: removedCoefficient, keptCoefficient: keptCoefficient, rhs: rhs,
                constant: constant, ratio: ratio, integral: integral)
        }
    }

    /// What the two tests of an integral pair say of one role (x_j removed, x_k kept).
    struct DoubletonIntegrality: Sendable, Equatable {
        /// p̂ and q̂: `b / a_j` and `a_k / a_j` rounded to whole numbers.
        let constant: Double
        let ratio: Double
        /// `|b / a_j − p̂|` and `|a_k / a_j − q̂|`, from fused residuals.
        let constantMiss: Double
        let ratioMiss: Double
        /// The first test, the row's: both within `doubletonIntegralRatio`, and q̂ not 0.
        let ratiosAreWhole: Bool
        /// The second test: over a bounded box of x_k, what the rounded pair misses the row
        /// by (D8) is below half a unit and within the feasibility tolerance; or, over any
        /// box, bounded or not, the three numbers of the row are the doubles nearest to
        /// numbers in the whole ratio (E9). In the second case the miss of the row as stored
        /// has no bound over an unbounded box: it is the rounding of the row's own terms.
        let missIsTolerated: Bool

        var accepted: Bool { ratiosAreWhole && missIsTolerated }
    }

    /// `CoreConstants.doubletonMaxColumn`, 4, and `doubletonLongestColumn`, 100.
    static let doubletonMaxColumn = CoreConstants.doubletonMaxColumn
    static let doubletonLongestColumn = CoreConstants.doubletonLongestColumn

    /// `CoreConstants.doubletonIntegralRatio`, 1e-9.
    static let doubletonIntegralRatio = CoreConstants.doubletonIntegralRatio

    /// The two tests of an integral pair for one role: x_j, with the entry
    /// `removedCoefficient`, leaves, and x_k = `kept`, with the entry `keptCoefficient`,
    /// stays; `rhs` is the row's bound. The header of this file says what they are and why
    /// there are two. Reads the working bounds of x_k. O(1).
    ///
    /// Data that is not finite fails both tests (every comparison with a NaN is false).
    func doubletonIntegrality(
        removedCoefficient: Double, keptCoefficient: Double, rhs: Double, kept: Int
    ) -> DoubletonIntegrality {
        let q = keptCoefficient / removedCoefficient
        let p = rhs / removedCoefficient
        let wholeQ = q.rounded()
        let wholeP = p.rounded()
        // q̂·a_j − a_k and p̂·a_j − b, each exact but for the one rounding of the fused
        // product; over |a_j| they are the two distances.
        let ratioResidual = Swift.abs((-keptCoefficient).addingProduct(wholeQ, removedCoefficient))
        let constantResidual = Swift.abs((-rhs).addingProduct(wholeP, removedCoefficient))
        let ratioMiss = ratioResidual / Swift.abs(removedCoefficient)
        let constantMiss = constantResidual / Swift.abs(removedCoefficient)
        let whole =
            wholeQ != 0 && ratioMiss <= Self.doubletonIntegralRatio && constantMiss <= Self.doubletonIntegralRatio
        // Half a unit in the last place of each number, the kept one's or the bound's own and
        // that of a_j times the whole number (E9).
        let unit = removedCoefficient.ulp
        let isRoundedWholePair =
            ratioResidual <= 0.5 * keptCoefficient.ulp.addingProduct(Swift.abs(wholeQ), unit)
            && constantResidual <= 0.5 * rhs.ulp.addingProduct(Swift.abs(wholeP), unit)
        let reach = Swift.max(Swift.abs(xl[kept]), Swift.abs(xu[kept]))
        let tolerated: Bool
        if isRoundedWholePair {
            tolerated = true
        } else if reach.isFinite {
            let miss = ratioMiss * reach + constantMiss
            tolerated = miss < 0.5 && Swift.abs(removedCoefficient) * miss <= feasibility
        } else {
            tolerated = q == wholeQ && p == wholeP
        }
        return DoubletonIntegrality(
            constant: wholeP, ratio: wholeQ, constantMiss: constantMiss, ratioMiss: ratioMiss,
            ratiosAreWhole: whole, missIsTolerated: tolerated)
    }

    /// Row `row` as a doubleton equation, with the column that leaves and the column that
    /// stays, or `nil` where it is none or no column of it may leave (the header of this
    /// file has the rule). Reads the working problem as it stands (the row through
    /// `entries(ofRow:)`, so with the values an earlier substitution left) and changes
    /// nothing. `nil` never says that the row cannot hold.
    ///
    /// O(the row's stored entries). Only where the growth puts the second role first
    /// (`doubletonOrderGrowth`) that role is judged as a whole (`doubletonPlan`), which reads
    /// the rows of its column.
    ///
    /// - Precondition: `row` is a row of the problem.
    func doubleton(row: Int) -> Doubleton? {
        var work = 0
        return doubleton(row: row, work: &work)
    }

    /// `doubleton(row:)`, with `work` raised by the entries that judging the second role
    /// read.
    func doubleton(row: Int, work: inout Int) -> Doubleton? {
        let roles = doubletonRoles(row: row)
        guard let first = roles.first, let second = roles.second else { return roles.first }
        // The row's order, unless an error would grow past the limit through it and less
        // through the other role. (Two integer columns with two roles have a ratio of ±1,
        // and no error to carry.)
        let growth = self.growth(of: first)
        guard growth > doubletonOrderGrowth, self.growth(of: second) < growth else { return first }
        // Neither column is in another row: the kept one becomes an empty column.
        if columnCount[first.removed] == 1 && columnCount[first.kept] == 1 { return first }
        if case .refused = doubletonPlan(second, work: &work) { return first }
        return second
    }

    /// The roles in which the two columns of row `row` make a doubleton equation and the
    /// removed one may leave, in the row's order: fewer entries in other active rows first,
    /// then the lower index. `second` is `nil` where there is one role or none. The column of
    /// the second role may be longer where the first would let an error grow.
    func doubletonRoles(row: Int) -> (first: Doubleton?, second: Doubleton?) {
        guard rowActive[row], rowCount[row] == 2 else { return (nil, nil) }
        let b = rl[row]
        guard b == ru[row], b.isFinite else { return (nil, nil) }
        var first: (column: Int, value: Double)?
        var second: (column: Int, value: Double)?
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            if first == nil {
                first = (Int(entry.column), entry.value)
            } else if second == nil {
                second = (Int(entry.column), entry.value)
            } else {
                return (nil, nil)
            }
        }
        guard let first, let second, first.column != second.column else { return (nil, nil) }
        for entry in [first, second] {
            guard entry.value.isFinite, entry.value != 0, xl[entry.column] < xu[entry.column] else { return (nil, nil) }
        }
        // (Both columns have the entry of this row.)
        let firstLeaves =
            columnCount[first.column] != columnCount[second.column]
            ? columnCount[first.column] < columnCount[second.column] : first.column < second.column
        let ordered = firstLeaves ? (first, second) : (second, first)
        let most = Self.doubletonMaxColumn
        guard let one = doubletonRole(row: row, removed: ordered.0, kept: ordered.1, rhs: b, most: most) else {
            return (doubletonRole(row: row, removed: ordered.1, kept: ordered.0, rhs: b, most: most), nil)
        }
        // Where an error would grow through the first role, the other column may leave with
        // more entries: each of them is replaced by one of x_j, so the matrix gains none.
        let grows = growth(of: one) > doubletonOrderGrowth
        return (
            one,
            doubletonRole(
                row: row, removed: ordered.1, kept: ordered.0, rhs: b,
                most: grows ? Self.doubletonLongestColumn : most)
        )
    }

    /// One role of a row that is an equation of two columns that can move: `removed` leaves
    /// and `kept` stays; `nil` where that column may not leave, for instance with more than
    /// `most` entries in other active rows.
    private func doubletonRole(
        row: Int, removed: (column: Int, value: Double), kept: (column: Int, value: Double), rhs b: Double, most: Int
    ) -> Doubleton? {
        let j = removed.column
        let k = kept.column
        guard allows(.doubletonEquations, column: j), columnCount[j] - 1 <= most else { return nil }
        if isInteger[j] {
            // Never the integer column of a mixed pair (D6 (e)).
            guard isInteger[k] else { return nil }
            let test = doubletonIntegrality(
                removedCoefficient: removed.value, keptCoefficient: kept.value, rhs: b, kept: k)
            guard test.accepted else { return nil }
            return Doubleton(
                row: row, removed: j, kept: k, removedCoefficient: removed.value, keptCoefficient: kept.value, rhs: b,
                constant: test.constant, ratio: test.ratio, integral: true)
        }
        guard !wholePairsOnly else { return nil }
        let q = kept.value / removed.value
        let p = b / removed.value
        // A quotient that overflowed, or underflowed to 0, is none to substitute with.
        guard q.isFinite, q != 0, p.isFinite else { return nil }
        return Doubleton(
            row: row, removed: j, kept: k, removedCoefficient: removed.value, keptCoefficient: kept.value, rhs: b,
            constant: p, ratio: q, integral: false)
    }
}

// MARK: - What an error of a kept column is worth

//
// The rows and the bounds of the reduced problem are held by an engine to the feasibility
// tolerance, and its numbers are doubles. A column that left through a doubleton equation
// is computed from the one that stayed, and an error of x_k arrives in it times |q|
// (`E1_move`). Nothing looks at it again: its row and its bounds are gone. So three things
// are kept for every column that stands for others (`DoubletonLoad`), and every distance in
// the units of x_k is judged by what it is worth to them:
//
// - **the growth**, by how much an error of the column arrives in the column that it moves
//   most. A column that stands for itself alone has 1. After a step
//   `growth(k) = max(growth(k), |q|·growth(j))` (`E2_step`, which has any number of
//   columns, and trees as well as chains; attained: `E2_attained`). Along a chain that is
//   the product of the ratios (`E3_product`): in `x_t − 10·x_{t+1} = −1` one unit in the
//   last place of the twentieth column is 690 of the first (`E3_each_ratio_refuted`: each
//   ratio is harmless), and the presolve returned an optimum of 24.2 for −53. With every
//   ratio at most 1 nothing grows, at any length (`E3_no_growth`), which is what the order
//   of the roles is for;
// - **the miss**, by how much one of these columns can already lie outside its bounds while
//   the column is inside its own: what the rounded ends left;
// - **the box** the column had after the step: outside of it by d, a column it stands for
//   is out by up to growth·d. With each of its two ends goes what rounding may have moved
//   it by, which the next step along a chain needs (MPR-03.4).
//
// An integer column that stays is whole in every point the postsolve is asked for, so it
// has no error to pass on: its growth stays 1.

extension PresolveWorkspace {
    /// What a column that stands for others carries, as described above this extension.
    struct DoubletonLoad: Sendable, Equatable {
        /// At least 1.
        var growth: Double = 1
        /// At least 0; at most the feasibility tolerance, but for a removed column whose own
        /// bound is so large that its last places are worth more.
        var miss: Double = 0
        var lower: Double = -.infinity
        var upper: Double = .infinity
        /// How far `lower` may lie inside the end the problem means; the same for `upper`.
        var lowerRounding: Double = 0
        var upperRounding: Double = 0
    }

    /// How far the working lower (`isLower`) or upper bound of `column` may lie from the one
    /// the problem means, because of rounding: 0 for the model's own bound (and for an
    /// infinite one), what the last doubleton step measured for a bound that step wrote, and
    /// `CompiledLP.roundingFloorUnits` units in the last place for one that another rule
    /// computed.
    func boundRounding(column: Int, isLower: Bool) -> Double {
        let bound = isLower ? xl[column] : xu[column]
        guard bound.isFinite, bound != (isLower ? lp.xl[column] : lp.xu[column]) else { return 0 }
        if let load = doubletonLoads[column], bound == (isLower ? load.lower : load.upper) {
            return isLower ? load.lowerRounding : load.upperRounding
        }
        return CompiledLP.roundingFloorUnits * bound.ulp
    }

    /// The growth the kept column of `doubleton` would get from the removed one.
    func growth(of doubleton: Doubleton) -> Double {
        isInteger[doubleton.kept]
            ? 1 : Swift.abs(doubleton.ratio) * (doubletonLoads[doubleton.removed]?.growth ?? 1)
    }

    /// By how much `column` may lie outside its bound `bound`: the feasibility tolerance,
    /// or `CompiledLP.roundingFloorUnits` units in the last place of a bound for which that
    /// is more (from 2²⁷ on: as `singletonRows()` reads it). For a column that stands for
    /// others, what is left of the tolerance over its growth.
    func allowedMiss(column: Int, at bound: Double) -> Double {
        guard let load = doubletonLoads[column] else {
            return Swift.max(feasibility, CompiledLP.roundingFloorUnits * bound.ulp)
        }
        return Swift.max(0, feasibility - load.miss) / load.growth
    }

    /// Rule P8 merged column `removed` into column `kept`, which is `z = x_j + ratio·x_k` from
    /// here on, with the range of that as its box: whatever the two carry is z's. An error of
    /// z goes into one of the two parts, whole or over |ratio|
    /// (`Presolve.splitMergedColumn`), and from there on into what that part stands for.
    /// Nothing where neither carries anything.
    mutating func mergeLoads(kept: Int, removed: Int, ratio: Double) {
        // (z costs what the kept column costs, and a unit of the removed one is |ratio| units
        // of z.)
        if let theirs = costLosses.removeValue(forKey: removed) {
            var loss = costLosses[kept] ?? CostLoss(error: 0, smallest: c[kept] == 0 ? .infinity : c[kept].magnitude)
            loss.error = Swift.max(loss.error, theirs.error / Swift.abs(ratio))
            loss.smallest = Swift.min(loss.smallest, theirs.smallest / Swift.abs(ratio))
            costLosses[kept] = loss
        }
        let other = doubletonLoads.removeValue(forKey: removed)
        guard other != nil || doubletonLoads[kept] != nil else { return }
        var load = doubletonLoads[kept] ?? DoubletonLoad()
        if let other {
            load.growth = Swift.max(load.growth, other.growth / Swift.abs(ratio))
            load.miss = Swift.max(load.miss, other.miss)
        }
        // (The merged ends are P8's: not those of the step this box came from.)
        doubletonLoads[kept] = nil
        load.lower = xl[kept]
        load.upper = xu[kept]
        load.lowerRounding = boundRounding(column: kept, isLower: true)
        load.upperRounding = boundRounding(column: kept, isLower: false)
        doubletonLoads[kept] = load
    }

    /// `value` for the column `column`, moved so far that no column it stands for is out of
    /// its bounds by more than the feasibility tolerance: into the box the column had after
    /// the last doubleton step, widened by what is left of the tolerance over the growth.
    /// A column that stands for no other: `value`, bit for bit. For the two rules that may
    /// take a column outside its bounds within the tolerance (`singletonRows()`,
    /// `normalizeBounds(_:)`).
    func withinLoad(column: Int, _ value: Double) -> Double {
        guard let load = doubletonLoads[column] else { return value }
        let room = Swift.max(0, feasibility - load.miss) / load.growth
        return Swift.min(Swift.max(value, load.lower - room), load.upper + room)
    }
}

// MARK: - MPR-03.4: the bounds of the column that leaves

//
// x_j leaves with its bounds, and x_k has to keep it inside them: `l_j ≤ p − q·x_k ≤ u_j`.
// Which bound of x_j gives which end of x_k depends on the sign of q = a_k/a_j
// (`D4_pos_lower`, `D4_pos_upper`, `D4_neg_lower`, `D4_neg_upper`):
//
//     q > 0:   x_k ≥ (b − a_j·u_j) / a_k   from the UPPER bound of x_j,
//              x_k ≤ (b − a_j·l_j) / a_k   from its lower bound;
//     q < 0:   x_k ≥ (b − a_j·l_j) / a_k   from the lower bound of x_j,
//              x_k ≤ (b − a_j·u_j) / a_k   from its upper bound.
//
// An infinite bound of x_j gives no end (`D4_transfer`). The ends are intersected with
// x_k's own bounds; where the two are equal the bound stays x_k's own (the step remembers
// which column supplied each end, for the basis of MPR-04).
//
// In doubles, and with tolerances. **Every distance is judged by what x_j misses**, not by
// its size in the units of x_k: the same 1e-9 of x_k is nothing behind q = 0.01 and 0.1 of
// x_j behind q = 1e8. What x_j misses is measured, with the formula that will compute it
// (`Doubleton.removedValue(at:)`), against `allowedMiss(column:at:)`.
//
// - *A continuous end* is the plain quotient, one fused product and one division. With the
//   model's own numbers it lies either side of the exact end by about two units in its last
//   place. The row's bound may have been rounded by earlier substitutions (`rlRounding`),
//   and the bound of x_j by the step that computed it (`boundRounding(column:isLower:)`):
//   over |a_k| that is no longer a matter of last places (`E6_end`), and an end that lies
//   inside the one the problem means cuts off points. In a chain of ratios 0.1, one unit in
//   the last place of x_19 ≤ 0.11111111111111112 was 1.4e-9 of x_11, and 40 of x_0. So
//   the rounding of an end is measured (`endRounding`: 0 for exact data), goes with it to
//   the next step, and an end it has moved by more than `CompiledLP.roundingFloorUnits` of
//   its last places, or by more than `coarseEnd` of the column, is taken that much further
//   out. What x_j misses for that is |q| times
//   as much (D9 (e), `E1_move`): the rounding itself, over |a_j|.
//   In mode `.reduceMILP` two things more are asked of the numbers (item 89). What was
//   rounded when b and the bound of x_j were *stored* counts as well (`storedRounding`), up to
//   half of what x_j may miss: in `0.1·x + 0.003·y = 30000000.0075` with x ≥ 3e8 the quotient
//   gave y ≤ 2.4999995 for the 2.5 of the model, and that was no last place of y either. And
//   an end that is better than x_k's own by no more than it is known to is no better: x_k
//   keeps its own. A lower end raised by 8.3e-15 was 8.3e-7 of a whole column at the top of a
//   chain of ratios 100, and the column lost a value. Each end is noted as it was computed
//   too (`plainLower`, `plainUpper`), for a rule that puts x_k on it (`placed(column:atUpper:)`).
//   Behind a wide box the rule takes any q (MPR-03.5), and a large b rounds at its own size.
//   So x_j is computed at both finite ends of the box before the substitution is made, and
//   where it is out of its bounds by more than it may be, the substitution is not made
//   (`.precision`). Between the ends x_j moves one way, so no value of the box is worse.
// - *An integer x_k* has its end rounded to a whole number. The outermost whole number is
//   taken at which x_j misses its bound by no more than it may, and that is either within
//   M1's snap of the end (`boundTighteningSnap`: the two rules read a whole number alike) or
//   a miss that the rounding of the data explains (`dataRounding`). In exact arithmetic a
//   whole w beyond the end e is one x_j allows exactly when `w ≥ e − τ/|q|`
//   (`E5_whole_iff`, `E5_whole_iff_upper`); a snap of 1e-9 in the units of x_k alone gained
//   points at large q and lost them at small q (`E5_snap_too_loose`, `E5_snap_too_tight`).
//   For two integer columns the ends are `(p̂ − bound) / q̂`, those of the substitution the
//   rule makes, and the miss is 0 or at least 1 (`E5_integral`).
// - *Ends that cross*: x_j's end e and x_k's own bound o, a gap g apart. On e, x_j is on its
//   bound and x_k misses g; on o, x_k is on its bound and x_j misses |q|·g; nothing between
//   does better for both (`E4_between`, `E4_ends`). The one that is missed least is taken,
//   if it may be missed by so much; the midpoint of the two would leave |q|·g/2 to x_j
//   (`E4_midpoint_refuted`) and is taken only where the two are worth the same. Where
//   neither will do, a point exists within both tolerances only if g is at most their sum
//   (`E4_iff`), and what the rounding of the row explains comes on top (`E6_crossing`):
//   beyond that the problem has no point; up to there nothing is said and the row stays.
//
// An end that is not a finite number (an overflow) is none the rule can write: the row is
// then not taken.

extension PresolveWorkspace {
    /// The box of x_k once it stands for x_j as well: its own bounds, each replaced by the
    /// end a bound of x_j gives it where that is strictly tighter. The two can cross:
    /// `settledBox(_:_:)` judges that.
    struct DoubletonBounds: Sendable, Equatable {
        let lower: Double
        let upper: Double
        /// Whether the lower end is the one a bound of the removed column gives (`false`:
        /// the kept column's own bound, also where the two are equal).
        let lowerFromRemoved: Bool
        /// The same for the upper end.
        let upperFromRemoved: Bool
        /// How far rounding may have moved `lower` inward of the end the problem means.
        let lowerRounding: Double
        /// The same for `upper`.
        let upperRounding: Double
        /// The lower end that a bound of the removed column gives as the numbers of the run
        /// have it, where the box of a continuous x_k takes it, moved out or not, or stays
        /// just outside it: for `notePlainEnd(_:column:isLower:)`. No verdict is read against
        /// it.
        var plainLower: Double? = nil
        /// The same for the upper end.
        var plainUpper: Double? = nil
        /// What `plainLower` and `plainUpper` are known to (`PlainEnd.known`).
        var knownLower = 0.0
        var knownUpper = 0.0
    }

    /// An end that a bound of the removed column gives the kept one.
    private struct SuppliedEnd {
        /// The end for the box, moved outward where it is not known well enough.
        var value: Double
        /// How far `value` may still lie inside the end the problem means.
        var rounding = 0.0
        /// The end as the numbers of the run have it.
        var plain: Double
        /// How far `plain` may lie from the end that the numbers of the model give.
        var known = 0.0
        /// How much better than x_k's own it has to be: what it is known to, moved out or not,
        /// and no more than x_j may miss for it.
        var open = 0.0
    }

    /// The box the kept column gets, once ends that cross have been judged.
    enum DoubletonBox: Sendable, Equatable {
        case box(lower: Double, upper: Double)
        /// The ends cross by more than x_j may miss, but by no more than the two tolerances
        /// and the rounding of the row explain together: nothing is known.
        case unclear
        /// The problem has no point; the reason.
        case crossed(String)
    }

    /// The bounds x_k gets from `doubleton`, as described above this extension, or `nil`
    /// where an end overflows. The own bounds of an integer x_k are rounded inward as rule 6
    /// rounds them, where that rule is on. Reads the working bounds of both columns and
    /// changes nothing. O(1).
    func doubletonBounds(_ doubleton: Doubleton) -> DoubletonBounds? {
        let j = doubleton.removed
        let k = doubleton.kept
        // The lower or the upper end of x_k that a bound of x_j gives; `nil`: an infinite
        // bound, no end.
        func end(isLower: Bool) -> SuppliedEnd? {
            let ofLower = isLower != (doubleton.ratio > 0)
            let bound = ofLower ? xl[j] : xu[j]
            guard bound.isFinite else { return nil }
            if doubleton.integral {
                let value = (doubleton.constant - bound) / doubleton.ratio
                return SuppliedEnd(value: value, plain: value)
            }
            let shifted = doubleton.rhs.addingProduct(-doubleton.removedCoefficient, bound)
            let value = shifted / doubleton.keptCoefficient
            // An integer x_k is judged on its whole numbers, by what x_j misses there.
            if isInteger[k] { return SuppliedEnd(value: value, plain: value) }
            var rounding = endRounding(doubleton, ofLower: ofLower, shifted: shifted, value: value)
            var end = SuppliedEnd(value: value, rounding: rounding, plain: value, open: rounding)
            if tightensWhereItRemoves {
                end.plain =
                    doubleton.rhs.addingProduct(-doubleton.removedCoefficient, placed(column: j, atUpper: !ofLower))
                    / doubleton.keptCoefficient
                let kept = doubleton.keptCoefficient.magnitude
                let stored = storedRounding(doubleton, bound: bound)
                end.known =
                    rounding
                    + (stored + doubleton.removedCoefficient.magnitude * plainDoubt(column: j, atUpper: !ofLower)) / kept
                // Half of what x_j may miss: the other half is the engine's.
                let most = 0.5 * allowedMiss(column: j, at: bound) * doubleton.removedCoefficient.magnitude
                end.open = Swift.min(rounding + stored / kept, most / kept).nextUp
                // (A column that stands for others has shared out its tolerance already.)
                if doubletonLoads[j] == nil, stored > coarseEnd * kept { rounding += Swift.min(stored, most) / kept }
            }
            // Below the last places of the end itself there is nothing to gain, unless those
            // are more of the column than `coarseEnd` (an end above 1e6).
            guard rounding > Swift.min(CompiledLP.roundingFloorUnits * value.ulp, coarseEnd) else { return end }
            end.value = isLower ? value - rounding : value + rounding
            end.rounding = Swift.min(rounding, value.ulp)
            return end
        }
        let lowerEnd = end(isLower: true)
        let upperEnd = end(isLower: false)
        // An end that overflowed is none to write.
        if let lowerEnd, !lowerEnd.value.isFinite { return nil }
        if let upperEnd, !upperEnd.value.isFinite { return nil }
        var lower = xl[k]
        var upper = xu[k]
        if isInteger[k] && rules.contains(.integerRounding) {
            if lower > -.infinity { lower = (lower - integerSnap(lower)).rounded(.up) }
            if upper < .infinity { upper = (upper + integerSnap(upper)).rounded(.down) }
        }
        var lowerFromRemoved = false
        var upperFromRemoved = false
        var lowerRounding = isInteger[k] ? 0 : boundRounding(column: k, isLower: true)
        var upperRounding = isInteger[k] ? 0 : boundRounding(column: k, isLower: false)
        var plain: (lower: Double?, upper: Double?) = (nil, nil)
        var known = (lower: 0.0, upper: 0.0)
        // Where x_k keeps its own end although the other is tighter: by no more than that one is
        // known to (mode `.reduceMILP`).
        let keepsOwn = tightensWhereItRemoves && !isInteger[k]
        if let end = lowerEnd {
            let value = isInteger[k] ? wholeEnd(doubleton, end.value, isLower: true) : end.value
            if value > lower {
                if !isInteger[k] { (plain.lower, known.lower) = (end.plain, end.known) }
                if !keepsOwn || value - lower > end.open {
                    (lower, lowerRounding) = (value, end.rounding)
                    lowerFromRemoved = true
                }
            }
        }
        if let end = upperEnd {
            let value = isInteger[k] ? wholeEnd(doubleton, end.value, isLower: false) : end.value
            if value < upper {
                if !isInteger[k] { (plain.upper, known.upper) = (end.plain, end.known) }
                if !keepsOwn || upper - value > end.open {
                    (upper, upperRounding) = (value, end.rounding)
                    upperFromRemoved = true
                }
            }
        }
        return DoubletonBounds(
            lower: lower, upper: upper, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved,
            lowerRounding: lowerRounding, upperRounding: upperRounding, plainLower: plain.lower, plainUpper: plain.upper,
            knownLower: known.lower, knownUpper: known.upper)
    }

    /// What storing b and the bound `bound` of the removed column as doubles left open in the
    /// numerator b − a_j·bound of an end, in the units of the row:
    /// `CompiledLP.roundingFloorUnits` units in the last place of the terms whose number was
    /// rounded (`isStoredExactly(_:)`); 0 where both are held as they were typed. O(1).
    ///
    /// The measure is the row's own: one of a fixed size refused healthy ends. An entry that
    /// was rounded is not asked: behind 0.1 and exact sides of 1.2e8 and 1e9 the plain quotient
    /// is what is wanted (`theNumeratorOfAnEndIsFused`, `aMissWithinTheToleranceIsNoReasonToRefuse`).
    private func storedRounding(_ doubleton: Doubleton, bound: Double) -> Double {
        let a = doubleton.removedCoefficient
        var units = 0.0
        if !Self.isStoredExactly(doubleton.rhs) { units += Swift.max(doubleton.rhs.magnitude, (a * bound).magnitude).ulp }
        if !Self.isStoredExactly(bound) { units += a.magnitude * bound.ulp }
        return CompiledLP.roundingFloorUnits * units
    }

    /// How far the end `value` = `shifted` / a_k of a continuous x_k, with `shifted` = b less
    /// a_j times the lower (`ofLower`) or the upper bound of x_j, may lie from the one the
    /// problem means, in the units of x_k (`E6_end`): what earlier substitutions rounded away
    /// of the row's bound, what the bound of x_j is off by, and what the two operations
    /// rounded; 0 where all of it was exact.
    private func endRounding(_ doubleton: Doubleton, ofLower: Bool, shifted: Double, value: Double) -> Double {
        let j = doubleton.removed
        let a = doubleton.removedCoefficient
        var rounding = Swift.max(rlRounding[doubleton.row], ruRounding[doubleton.row])
        rounding += Swift.abs(a) * boundRounding(column: j, isLower: ofLower)
        // The fused product is off by at most half a unit in its last place.
        let lost = Self.shiftRounding(
            bound: doubleton.rhs, coefficient: a, value: ofLower ? xl[j] : xu[j], valueRounding: 0)
        if lost != 0 { rounding += 0.5 * shifted.ulp }
        rounding += Swift.abs(shifted.addingProduct(-value, doubleton.keptCoefficient))
        return rounding / Swift.abs(doubleton.keptCoefficient)
    }

    /// What the bound of the removed column that supplies the lower (`isLower`) or the upper
    /// end of the kept one says with the kept one at `x`: that bound, by how much the removed
    /// column is beyond it (0 where it is not), and how much of that rounding explains (the
    /// equation's, `dataRounding`, and the bound's own).
    private func missAtEnd(
        _ doubleton: Doubleton, isLower: Bool, at x: Double
    ) -> (bound: Double, miss: Double, explained: Double) {
        let ofLower = isLower != (doubleton.ratio > 0)
        let bound = ofLower ? xl[doubleton.removed] : xu[doubleton.removed]
        let value = doubleton.removedValue(at: x)
        let explained =
            doubleton.integral
            ? 0 : dataRounding(doubleton, at: x) + boundRounding(column: doubleton.removed, isLower: ofLower)
        return (bound, Swift.max(0, ofLower ? bound - value : value - bound), explained)
    }

    /// How far x_j may be from what the equation means when x_k is at `x`, because of
    /// rounding alone: what earlier substitutions rounded away of the row's bound
    /// (`E6_row`), and `CompiledLP.roundingFloorUnits` units in the last place of the
    /// larger of the row's two known terms, for data that was rounded once to doubles (the
    /// floor of §4.3); over |a_j|. 0 for two integer columns, whose p̂ and q̂ are exact by
    /// decision.
    private func dataRounding(_ doubleton: Doubleton, at x: Double) -> Double {
        if doubleton.integral { return 0 }
        let term = Swift.max(Swift.abs(doubleton.rhs), Swift.abs(doubleton.keptCoefficient * x))
        let accumulated = Swift.max(rlRounding[doubleton.row], ruRounding[doubleton.row])
        return (accumulated + CompiledLP.roundingFloorUnits * term.ulp) / Swift.abs(doubleton.removedCoefficient)
    }

    /// The whole number an integer x_k gets for the end `end`, which a bound of x_j gives
    /// it: the outermost one that the header above accepts. O(1): the search starts at the
    /// outermost whole number that could be accepted and goes inward.
    private func wholeEnd(_ doubleton: Doubleton, _ end: Double, isLower: Bool) -> Double {
        let inward = isLower ? 1.0 : -1.0
        let (bound, _, explained) = missAtEnd(doubleton, isLower: isLower, at: end)
        let allowed = allowedMiss(column: doubleton.removed, at: bound)
        let snap = boundTighteningSnap(end)
        // In the units of x_k: as far out as a whole number can be accepted, and what the
        // quotient `end` may itself be off by.
        let reach = Swift.min(allowed, Swift.max(snap * Swift.abs(doubleton.ratio), explained)) / Swift.abs(doubleton.ratio)
        let start = end - inward * (reach + CompiledLP.roundingFloorUnits * end.ulp)
        var whole = start.rounded(isLower ? .up : .down)
        // (Above 2⁵¹ the four units are whole numbers themselves: at most nine of them.)
        for _ in 0..<16 {
            let miss = missAtEnd(doubleton, isLower: isLower, at: whole).miss
            // (Inside the end x_j is inside its bound: a miss of 0, which is accepted.)
            if miss <= allowed && (Swift.abs(end - whole) <= snap || miss <= explained) { break }
            let next = whole + inward
            if next == whole { break }
            whole = next
        }
        return whole
    }

    /// Whether the end of an integer x_k leaves out a whole number that x_j misses by more
    /// than it may, but by no more than rounding explains: the data may mean that point, and
    /// neither keeping it (x_j would come back out of its bounds) nor losing it is right.
    private func hidesAWholeNumber(_ doubleton: Doubleton, _ bounds: DoubletonBounds) -> Bool {
        let k = doubleton.kept
        guard isInteger[k], !doubleton.integral else { return false }
        func hides(_ next: Double, isLower: Bool) -> Bool {
            guard next >= xl[k], next <= xu[k] else { return false }
            let (bound, miss, explained) = missAtEnd(doubleton, isLower: isLower, at: next)
            return miss > allowedMiss(column: doubleton.removed, at: bound) && miss <= explained
        }
        return bounds.lowerFromRemoved && hides(bounds.lower - 1, isLower: true)
            || bounds.upperFromRemoved && hides(bounds.upper + 1, isLower: false)
    }

    /// The box of `bounds`, judged: as it is where the ends do not cross, else as the header
    /// above says. O(1).
    func settledBox(_ doubleton: Doubleton, _ bounds: DoubletonBounds) -> DoubletonBox {
        let lower = bounds.lower
        let upper = bounds.upper
        if lower <= upper { return .box(lower: lower, upper: upper) }
        let k = doubleton.kept
        let crossed = DoubletonBox.crossed(
            "column \(lp.names.column(k)) has lower bound \(lower) above upper bound \(upper)")
        // Two ends of one column: no whole number lies between them. (Two continuous ends of
        // x_j do not cross: `xl < xu`, and each operation that makes them is monotone.)
        guard bounds.lowerFromRemoved != bounds.upperFromRemoved else { return crossed }
        let end = bounds.lowerFromRemoved ? lower : upper
        let own = bounds.lowerFromRemoved ? upper : lower
        let gap = lower - upper
        // x_j with x_k on its own bound; x_k on x_j's end.
        let (bound, removedMiss, explained) = missAtEnd(doubleton, isLower: bounds.lowerFromRemoved, at: own)
        let removedMay = allowedMiss(column: doubleton.removed, at: bound)
        // An integer x_k has whole ends, and misses its bound by nothing or by 1.
        let keptMay = isInteger[k] ? 0 : allowedMiss(column: k, at: own)
        let keptCost = gap * (doubletonLoads[k]?.growth ?? 1)
        let removedCost = removedMiss * (doubletonLoads[doubleton.removed]?.growth ?? 1)
        let endWillDo = gap <= keptMay
        let ownWillDo = removedMiss <= removedMay && (!isInteger[k] || own == own.rounded())
        if endWillDo && ownWillDo && Swift.abs(doubleton.ratio) == 1 && keptCost == gap && removedCost == removedMiss {
            // The gap is worth the same to both: half of it to each.
            let middle = 0.5 * (lower + upper)
            return .box(lower: middle, upper: middle)
        }
        if endWillDo && (!ownWillDo || keptCost <= removedCost) { return .box(lower: end, upper: end) }
        if ownWillDo { return .box(lower: own, upper: own) }
        let ownRounding = bounds.lowerFromRemoved ? bounds.upperRounding : bounds.lowerRounding
        let together = removedMay + Swift.abs(doubleton.ratio) * (keptMay + ownRounding) + explained
        return removedMiss <= together ? .unclear : crossed
    }

    /// Writes `bounds` as the working bounds of the column that stays, judged
    /// (`settledBox(_:_:)`), through `setBounds(column:lower:upper:)`, so the activity
    /// follows. Bounds that cross by more than the rule allows end the run: nothing is
    /// written and the reason comes back. Where nothing is known (`.unclear`) nothing is
    /// written either; `substitute(doubleton:)` has refused such a step before it comes
    /// here. Counts nothing and records nothing: the caller counts the ends that moved.
    mutating func moveBounds(_ doubleton: Doubleton, to bounds: DoubletonBounds) -> String? {
        let k = doubleton.kept
        switch settledBox(doubleton, bounds) {
        case .box(let lower, let upper):
            if lower != xl[k] || upper != xu[k] { setBounds(column: k, lower: lower, upper: upper) }
            return nil
        case .unclear:
            return nil
        case .crossed(let reason):
            return reason
        }
    }
}

// MARK: - MPR-03.5: the substitution

//
// With `x_j = p − q·x_k` the column x_j and its equation leave the problem (`D5a_drop`,
// `D5b_expand`, `D5c_infeasible`, `D5c_values`, `D5c_optimal_expands`: the two problems have
// the same points, values, infeasibility and optimum, for any number of other rows and
// columns):
//
// - another row r of x_j, `… + a_rj·x_j + a_rk·x_k + …`, becomes
//   `… + (a_rk − a_rj·q)·x_k + …` with both bounds less `a_rj·p` (`D2_activity`,
//   `D2_lower`, `D2_upper`). The coefficient is written through the overlay
//   (`setEntry(row:column:to:)`): an entry x_k has in r changes, one it has not is fill
//   (`D2_fill`), and one that cancels is dropped (`D2_cancel`); the bounds through
//   `substitute(row:coefficient:value:valueRounding:)`, which accounts the rounding;
// - the cost: `c_k − c_j·q`, and `c_j·p` to the constant (`D3_objective`);
// - the bounds of x_j become bounds of x_k (MPR-03.4).
//
// In doubles:
//
// - the new coefficient is one fused operation, `fl(a_rk − a_rj·q)`, with q the quotient
//   the row gave, rounded once (for two integer columns the whole number, which is exact
//   by decision). It is dropped where it is exactly 0, **and where its magnitude is at
//   most `doubletonCancellationUnits` (4) rounding units of the product `a_rj·q`**:
//   that much is what the rounding of q and of decimal data leaves of an exact 0
//   (`0.3 − 3·0.1` is 2.8e-17). What dropping costs: an entry that truly is that small
//   is lost, 4.5e-16 of the product at most, times x_k of the row's activity;
// - the cost is P6's update with the same form, `c − q·w` with a rounded quotient
//   (`freeSingletonCost`): a cost that comes out within the rounding of its own update is
//   written as 0 where `Presolve.Options.zeroCost` says so, and what the update rounds away
//   is measured and carried as there (`costLoss`);
// - the shift of a row bound, `a_rj·p`, carries the rounding of p: what the quotient
//   `b / a_j` rounded away (a fused residual, 0 for exact data), and what the equation's
//   own bound had accumulated, over |a_j|. Both go into the row's rounding numbers with
//   the product's own.
//
// The 1e8 limit (§7.8: "no new coefficient differs from the old ones of its row by more
// than 1e8 in ratio"; a judgement, not proved). It is there to keep a row from becoming one
// that an engine cannot scale, so it is read as that: a coefficient the substitution writes
// into row r (changed or new, not one that is dropped or left as it is) is refused where
// the row *as it would be*, without the entry of x_j, spans more than 1e8 between its
// smallest and its largest entry **and** more than it spanned before. A row that the
// model gives with a big M of 1e9 is not made worse by q = ±1, and an entry of x_j that
// leaves with it says nothing about the row that is left.
//
// What the substitution must not lose, `.precision` (item 76 (a) to (c)):
//
// - x_j outside its bounds with x_k inside its box, by more than it may be (MPR-03.4), or
//   by so much that a column which rule P6 took behind it (`ImpliedFreeLoad`) would be;
// - x_j outside its bounds because an engine holds x_k to a tolerance only. That error comes
//   back times the growth, and no row or bound of the reduced problem shows it: with a row
//   and a bound 1e-8 apart at the optimum, columns behind a factor of 1e6 missed their
//   bounds by up to 0.1. Up to `doubletonGrowthLimit` (2) an error of the size of the
//   feasibility tolerance is worth at most twice that to x_j. Behind a larger growth the pair
//   is taken only where the box of x_k is at least 1/2 wide (`errorIsSmall(inBox:_:)`): over a
//   box w wide an error d of x_k is d/w of the range of x_j, whatever q is (`E1_move`), so
//   again at most twice the tolerance, as a part of that range. Not asked where x_k is in no
//   other row any more: it is put on one of its ends then, exactly;
// - x_j too coarse: where an error of x_k is worth more to x_j than to itself (|q| > 1), one
//   unit in the last place of the ends of x_k, times |q|, must stay within what the search
//   admits of a column of x_j's size (the feasibility tolerance and
//   `LinearPropagator.roundoff` times its larger bound); and where x_j already stands for
//   others (a chain) `CompiledLP.roundingFloorUnits` units, times the new growth, within the
//   feasibility tolerance. Beyond that no double x_k gives those columns a value that is
//   right to the tolerance, whatever the engine does: of `x + 8e7·y = 1.818e11` with x in
//   [0, 9] the doubles y are 3.6e-5 of x apart. With x in [0, 1e9] that is nothing;
// - the digits of another row: `a_rj·p` rounds the row's bound at the size of the product,
//   and the row is then off by exactly that (`E8_shift`, `E8_attained`): `x0 + x2 ≤ 10.3`
//   with x0 = 1e10 − x1 becomes `−x1 + x2 ≤ −9999999989.7`, whose last place is worth 1.9e-6.
//   Where the rounding is above the feasibility tolerance, and above
//   `CompiledLP.roundingFloorUnits` units in the last place of what the row had (its bound,
//   the term of x_j at its largest bound), the row would be judged by digits it does not
//   have;
// - the digits of the cost of x_k (`costLossIsSmall`, as in rule P6): beside `c_j·q` = 1e14 a cost
//   of 0.30 is a whole number of sixty-fourths.
//
// Refused in one role, the pair is tried in the other; refused in both, the row stays for
// the engine. So a chain whose ratios all exceed `doubletonOrderGrowth` is folded back: each
// further column leaves for the first one, with a ratio below 1, and no error grows. The 1e8
// limit ends a stretch after eight decimal digits of ratios; its equation stays, and a new
// stretch begins at the next row: of twenty rows `x_t − 10·x_{t+1} = −1` two are left.
//
// **Everything is decided before the first write.** `doubletonPlan` computes the bounds,
// every new coefficient, every shift and the cost and judges them; `substitute(doubleton:)`
// writes what the plan holds, or nothing.

extension PresolveWorkspace {
    /// What `substitute(doubleton:)` did.
    enum DoubletonOutcome: Sendable, Equatable {
        /// The row and the column have left, the step is recorded.
        case substituted
        /// The substitution was not made, and nothing has changed.
        case refused(DoubletonRefusal)
        /// The bounds the kept column takes over cross: the problem has no point. Nothing
        /// has changed; the run ends.
        case infeasible(String)
    }

    /// Why a substitution was not made.
    enum DoubletonRefusal: Sendable, Equatable {
        /// A coefficient it would write into `row` breaks the 1e8 limit.
        case coefficientRatio(row: Int)
        /// A number it would write is not finite (a coefficient, a row bound's shift, a
        /// cost, an end of a bound).
        case notFinite
        /// The doubles of the reduced problem, or the tolerance they are solved to, would not
        /// hold the removed column to its bounds, or another row to its own digits (the
        /// header above has the cases, MPR-03.4 the bounds that nothing can be said of).
        case precision
    }

    /// What `substitute(doubleton:)` writes.
    struct DoubletonPlan: Sendable {
        /// The ends of x_k as the bounds of x_j give them, and the box they settle to.
        var bounds: DoubletonBounds
        var lower: Double
        var upper: Double
        /// The other rows of x_j: its entry there, and the entry x_k gets (`nil`: none).
        var rows: [(row: Int, removedEntry: Double, keptEntry: Double?)]
        /// The other rows in which x_j stores a zero.
        var storedZeros: [Int]
        var keptCost: Double
        var constant: Double
        /// How far p may be from what it stands for.
        var constantRounding: Double
        /// What x_k carries after the step.
        var load: DoubletonLoad
        /// What x_k takes on of the columns that rule P6 took behind x_j, per unit of x_j.
        var behind: ImpliedFreeLoad
        /// What is known of `keptCost`, where x_j has a cost.
        var costLoss: CostLoss?
    }

    /// The plan of a substitution, or why there is none.
    enum DoubletonJudgement: Sendable {
        case plan(DoubletonPlan)
        case refused(DoubletonRefusal)
        case infeasible(String)
    }

    /// `CoreConstants.doubletonCoefficientRatio`, 1e8.
    static let doubletonCoefficientRatio = CoreConstants.doubletonCoefficientRatio
    /// `CoreConstants.doubletonCancellationUnits`, 4.
    static let doubletonCancellationUnits = CoreConstants.doubletonCancellationUnits
    /// `CoreConstants.doubletonWorkPerEntry`, 20, and `doubletonWorkFloor`, 10,000.
    static let doubletonWorkPerEntry = CoreConstants.doubletonWorkPerEntry
    static let doubletonWorkFloor = CoreConstants.doubletonWorkFloor

    /// Computes and judges everything the substitution of `doubleton` would write (the
    /// header above says what it is). Changes nothing. `work` is raised by the entries read.
    ///
    /// - Precondition: `doubleton` is a role of its row for the workspace as it stands.
    func doubletonPlan(_ doubleton: Doubleton, work: inout Int) -> DoubletonJudgement {
        let i = doubleton.row
        let j = doubleton.removed
        let k = doubleton.kept
        let p = doubleton.constant
        let q = doubleton.ratio
        guard let bounds = doubletonBounds(doubleton) else { return .refused(.notFinite) }

        // How far p may be from the quotient it stands for: its own rounding (measured, not
        // bounded: exact data adds nothing to a row's number), and what the equation's
        // bound has accumulated, over |a_j|. For two integer columns p is the whole number
        // the rule decided on, and exact.
        var constantRounding = 0.0
        if !doubleton.integral {
            // p·a_j − b by a fused product: what p is off by, times |a_j|; 0 for exact data.
            let residual = Swift.abs((-doubleton.rhs).addingProduct(p, doubleton.removedCoefficient))
            let accumulated = Swift.max(rlRounding[i], ruRounding[i])
            if residual != 0 || accumulated != 0 {
                constantRounding = ((residual + accumulated) / Swift.abs(doubleton.removedCoefficient)).nextUp
            }
        }

        // The other rows of x_j.
        var rows: [(row: Int, removedEntry: Double, keptEntry: Double?)] = []
        var storedZeros: [Int] = []
        var losesDigits = false
        // The largest finite bound of x_j: with a row's entry, the size of its term there.
        let size = Swift.max(xl[j].isFinite ? Swift.abs(xl[j]) : 0, xu[j].isFinite ? Swift.abs(xu[j]) : 0)
        let removedColumn = entries(ofColumn: j)
        work += removedColumn.count
        for entry in removedColumn {
            let r = Int(entry.row)
            guard rowActive[r], r != i else { continue }
            if entry.value == 0 {
                storedZeros.append(r)
                continue
            }
            let shift = entry.value * p
            let product = entry.value * q
            guard shift.isFinite, product.isFinite else { return .refused(.notFinite) }
            // One walk of the row: the entry x_k has there (the first, where the row is
            // stored twice in its column: the one `setEntry` writes), and the smallest and
            // the largest magnitude among the columns still in the problem, all of them and
            // those of neither column of the pair.
            var old: Double?
            var met = false
            var before = (smallest: Double.infinity, largest: 0.0)
            var after = (smallest: Double.infinity, largest: 0.0)
            let stored = entries(ofRow: r)
            work += stored.count
            for other in stored {
                let column = Int(other.column)
                if column == k && !met {
                    old = other.value
                    met = true
                }
                guard columnActive[column], other.value != 0 else { continue }
                let magnitude = Swift.abs(other.value)
                before = (Swift.min(before.smallest, magnitude), Swift.max(before.largest, magnitude))
                if column != j && column != k {
                    after = (Swift.min(after.smallest, magnitude), Swift.max(after.largest, magnitude))
                }
            }
            // A row that x_j stores twice: its second entry goes on from what the first
            // planned for x_k.
            if let planned = rows.lastIndex(where: { $0.row == r }) { old = rows[planned].keptEntry }
            let value = (old ?? 0).addingProduct(-entry.value, q)
            guard value.isFinite else { return .refused(.notFinite) }
            var new: Double? = value
            let unit = Double.ulpOfOne / 2
            if Swift.abs(value) <= Self.doubletonCancellationUnits * unit * Swift.abs(product) {
                new = nil
            } else if old.map({ $0.bitPattern != value.bitPattern }) ?? true {
                // A coefficient the row gets: the 1e8 limit, on the row as it would be and
                // against the row as it is. Written so that a NaN among them refuses.
                let magnitude = Swift.abs(value)
                let largest = Swift.max(after.largest, magnitude)
                let smallest = Swift.min(after.smallest, magnitude)
                let isWithinTheLimit = largest <= Self.doubletonCoefficientRatio * smallest
                let isNoWorse = largest / smallest <= before.largest / before.smallest
                guard isWithinTheLimit || isNoWorse else { return .refused(.coefficientRatio(row: r)) }
            }
            rows.append((r, entry.value, new))
            // The digits of the row's bounds.
            let given = Swift.abs(entry.value) * size
            for bound in [rl[r], ru[r]] where bound.isFinite {
                let rounding = Self.shiftRounding(
                    bound: bound, coefficient: entry.value, value: p, valueRounding: constantRounding)
                let floor = CompiledLP.roundingFloorUnits * Swift.max(Swift.abs(bound), given).ulp
                if !(rounding <= Swift.max(feasibility, floor)) { losesDigits = true }
            }
        }
        // The cost of x_k and the constant.
        let cost = c[j]
        var keptCost = c[k]
        var constant = c0
        if cost != 0 {
            keptCost = Self.freeSingletonCost(
                c[k], quotient: q, entry: cost, exactQuotient: doubleton.integral, zeroCost: zeroCost)
            constant = c0.addingProduct(cost, p)
            guard keptCost.isFinite, constant.isFinite else { return .refused(.notFinite) }
        }
        // q may be off by what its division left (two integer columns: nothing), c_j by
        // what its own updates rounded.
        var costLoss: CostLoss?
        let costError = costLosses[j]?.error ?? 0
        if cost != 0 || costError != 0 {
            let ratioError =
                doubleton.integral
                ? 0
                : doubleton.keptCoefficient.addingProduct(-q, doubleton.removedCoefficient).magnitude
                    / doubleton.removedCoefficient.magnitude
            costLoss = self.costLoss(
                column: k, factors: (q, cost), productError: ratioError * cost.magnitude + q.magnitude * costError,
                written: keptCost)
        }

        // The box of x_k.
        if hidesAWholeNumber(doubleton, bounds) { return .refused(.precision) }
        let lower: Double
        let upper: Double
        switch settledBox(doubleton, bounds) {
        case .crossed(let reason): return .infeasible(reason)
        case .unclear: return .refused(.precision)
        case .box(let settledLower, let settledUpper): (lower, upper) = (settledLower, settledUpper)
        }
        guard !losesDigits, let load = doubletonLoad(doubleton, bounds, lower: lower, upper: upper),
            let behind = impliedFreeLoad(substituting: doubleton, lower: lower, upper: upper),
            costLoss.map({ costLossIsSmall($0, range: upper - lower) }) ?? true
        else {
            return .refused(.precision)
        }
        return .plan(
            DoubletonPlan(
                bounds: bounds, lower: lower, upper: upper, rows: rows, storedZeros: storedZeros, keptCost: keptCost,
                constant: constant, constantRounding: constantRounding, load: load, behind: behind,
                costLoss: costLoss))
    }

    /// What x_k carries once it stands for x_j as well, with the box `lower`, `upper` that
    /// `bounds` was settled to; or `nil` where x_j, or a column that stands behind it, would
    /// not be held to its bounds (the first three cases of `.precision` in the header above).
    /// O(1).
    private func doubletonLoad(
        _ doubleton: Doubleton, _ bounds: DoubletonBounds, lower: Double, upper: Double
    ) -> DoubletonLoad? {
        let j = doubleton.removed
        let k = doubleton.kept
        let removed = doubletonLoads[j] ?? DoubletonLoad()
        // x_j at the finite ends of the box, as the postsolve will compute it: between them
        // it moves one way.
        var worst = 0.0
        for end in [lower, upper] where end.isFinite {
            let value = doubleton.removedValue(at: end)
            guard !value.isNaN else { return nil }
            for (bound, miss) in [(xl[j], xl[j] - value), (xu[j], value - xu[j])] where bound.isFinite && miss > 0 {
                guard miss <= allowedMiss(column: j, at: bound) else { return nil }
                worst = Swift.max(worst, miss)
            }
        }
        let growth = self.growth(of: doubleton)
        // Where x_k stays in a row an engine holds it to a tolerance only. Without a row it is
        // put on a bound (rule 4), exactly, and may carry what it likes.
        let staysInARow = columnCount[j] > 1 || columnCount[k] > 1
        guard !staysInARow || growth <= doubletonGrowthLimit || errorIsSmall(inBox: lower, upper) else { return nil }
        // A box of one value has nothing left to place in it, and a column that has no bound
        // and stands for none cannot miss one.
        let isBounded = xl[j].isFinite || xu[j].isFinite || removed.growth > 1
        if growth > 1 && lower < upper && isBounded {
            let magnitude = Swift.max(lower.isFinite ? Swift.abs(lower) : 0, upper.isFinite ? Swift.abs(upper) : 0)
            if removed.growth > 1 {
                guard growth * CompiledLP.roundingFloorUnits * magnitude.ulp <= feasibility else { return nil }
            } else {
                let own = Swift.max(xl[j].isFinite ? Swift.abs(xl[j]) : 0, xu[j].isFinite ? Swift.abs(xu[j]) : 0)
                guard growth * magnitude.ulp <= feasibility + LinearPropagator.roundoff * own else { return nil }
            }
        }
        var load = doubletonLoads[k] ?? DoubletonLoad()
        // x_k out of its own bound, where ends that crossed were settled on x_j's.
        let own = Swift.max(0, xl[k] - lower, upper - xu[k])
        load.miss = Swift.max(load.miss + (own > 0 ? load.growth * own : 0), removed.miss + removed.growth * worst)
        load.growth = Swift.max(load.growth, growth)
        load.lower = lower
        load.upper = upper
        // Ends that crossed were settled on one value, which is either's.
        let settled = bounds.lower > bounds.upper
        let larger = Swift.max(bounds.lowerRounding, bounds.upperRounding)
        load.lowerRounding = settled ? larger : bounds.lowerRounding
        load.upperRounding = settled ? larger : bounds.upperRounding
        return load
    }

    /// Whether an engine's tolerance is a small part of the box `lower`, `upper` of a column,
    /// and so of the range that every column it stands for has over that box, whatever the
    /// factor between the two: 1 over `doubletonGrowthLimit` wide or wider. Also for a box
    /// of one value (the column is fixed there, exactly) and without a bound (there is none
    /// to miss); not for a box with one end, which names no range.
    private func errorIsSmall(inBox lower: Double, _ upper: Double) -> Bool {
        if lower.isFinite && upper.isFinite {
            return lower == upper || (upper - lower) * doubletonGrowthLimit >= 1
        }
        return lower.isInfinite && upper.isInfinite
    }

    /// Makes the substitution of `doubleton` (the header above says what it is), or refuses
    /// it and changes nothing. `work` is raised by the entries read.
    ///
    /// On `.substituted`: the row and the removed column are out of the problem, the other
    /// rows of the column, the cost and the bounds of the kept column are rewritten, the
    /// step is recorded with the ends that moved as `boundsTightened`, and `changed` is
    /// set. `.refused` and `.infeasible` have changed nothing.
    ///
    /// - Precondition: `doubleton` is what `doubleton(row:)` answers for the workspace as
    ///   it stands, or the other role of that row.
    mutating func substitute(doubleton: Doubleton, work: inout Int) -> DoubletonOutcome {
        let i = doubleton.row
        let j = doubleton.removed
        let k = doubleton.kept
        let p = doubleton.constant
        let plan: DoubletonPlan
        switch doubletonPlan(doubleton, work: &work) {
        case .refused(let refusal): return .refused(refusal)
        case .infeasible(let reason): return .infeasible(reason)
        case .plan(let made): plan = made
        }
        let bounds = plan.bounds
        let rows = plan.rows
        let keptLower = xl[k]
        let keptUpper = xu[k]
        // (An end of rule M1 stands moved out by all that its numbers leave open, and this row's end by a part of
        // what they do: the one noted behind the bound that goes still counts, as in `singletonRows()`.)
        let earlier = (lower: standingEnd(column: k, atUpper: false), upper: standingEnd(column: k, atUpper: true))
        if plan.lower != keptLower || plan.upper != keptUpper {
            setBounds(column: k, lower: plan.lower, upper: plan.upper)
        }
        // (Ends that crossed were settled at one value: neither is noted then.)
        if let plain = bounds.plainLower, plan.lower == bounds.lower {
            notePlainEnd(
                plain, column: k, isLower: true, known: bounds.knownLower, isKept: !bounds.lowerFromRemoved,
                earlier: earlier.lower)
        }
        if let plain = bounds.plainUpper, plan.upper == bounds.upper {
            notePlainEnd(
                plain, column: k, isLower: false, known: bounds.knownUpper, isKept: !bounds.upperFromRemoved,
                earlier: earlier.upper)
        }
        // The record, made once the bounds of x_k have moved: it holds the box of x_k on
        // both sides of the step (MPR-04.3).
        let written = Presolve.DoubletonRecord(
            removedCoefficient: doubleton.removedCoefficient, keptCoefficient: doubleton.keptCoefficient,
            rhs: doubleton.rhs, constant: p, ratio: doubleton.ratio, integral: doubleton.integral, cost: c[j],
            column: rows.map { Presolve.DoubletonEntry(row: $0.row, coefficient: $0.removedEntry) },
            removedLower: xl[j], removedUpper: xu[j], keptLower: keptLower, keptUpper: keptUpper,
            keptLowerAfter: xl[k], keptUpperAfter: xu[k], lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
        // Each row once for its coefficient (the last plan of a row stored twice holds the
        // whole change), and once per entry of x_j for its bounds and its count.
        for (index, planned) in rows.enumerated() {
            if rows.lastIndex(where: { $0.row == planned.row }) == index {
                // `setEntry` copies the column: its length is work.
                work += entries(ofColumn: k).count
                setEntry(row: planned.row, column: k, to: planned.keptEntry)
            }
            substitute(
                row: planned.row, coefficient: planned.removedEntry, value: p, valueRounding: plan.constantRounding)
        }
        for r in plan.storedZeros { substitute(row: r, coefficient: 0, value: 0) }
        c[k] = plan.keptCost
        if let loss = plan.costLoss { costLosses[k] = loss }
        costLosses.removeValue(forKey: j)
        c0 = plan.constant
        doubletonLoads[k] = plan.load
        doubletonLoads.removeValue(forKey: j)
        // (A whole x_k is never out of its box.)
        if plan.behind != ImpliedFreeLoad(), !isInteger[k] { carry(plan.behind, to: k, ratio: -doubleton.ratio) }
        rowActive[i] = false
        columnCount[k] -= 1
        deactivate(column: j)
        removedValue[j] = 0
        record(
            .doubleton(row: i, removed: j, kept: k, record: written), rule: .doubletonEquations,
            boundsTightened: (bounds.lowerFromRemoved ? 1 : 0) + (bounds.upperFromRemoved ? 1 : 0))
        changed = true
        return .substituted
    }

    /// The doubleton equations, one pass over the rows (§7.8; in the pass of the modes that
    /// remove after P6, §7.4: `runPasses`). Returns a reason where the problem has no point.
    ///
    /// - Gate: nothing happens unless `rules` holds `.doubletonEquations` and the mode
    ///   removes rows and columns (`removing`: `.reduceMILP`, and `.full` since MPR-04.4,
    ///   when the postsolve of the step's duals and basis was there: MPR-04.1 to
    ///   MPR-04.3). A run whose rules do not name the member is presolved as before, bit
    ///   for bit. Not in mode `.boundsOnly`: nothing is removed there.
    /// - The rows are taken in ascending index, each as the workspace stands when its turn
    ///   comes (`doubleton(row:)`), so the result depends on the problem alone:
    ///   - a column that is in two doubleton equations leaves with the first of them (or
    ///     stays, and its partner leaves); the second row then has other columns, and is
    ///     judged with them when its turn comes: often a singleton row or a doubleton of
    ///     the kept column;
    ///   - a chain (x1 with x2 in one equation, x2 with x3 in the next) is followed in this
    ///     one pass where the rows ascend along it: the second equation is read through the
    ///     overlay, with the entries the first substitution left;
    ///   - a row that only becomes a doubleton after its turn waits for the next pass,
    ///     which `changed` asks for.
    /// - A substitution that is refused is tried in the other role, where the row has one;
    ///   refused there too, the row is left for the engine, and the pass goes on.
    /// - The work limit: once the entries read exceed `doubletonWorkPerEntry` times the
    ///   stored entries of the problem plus `doubletonWorkFloor`, no further row is taken
    ///   in this pass.
    mutating func doubletonEquations() -> String? {
        guard removing, rules.contains(.doubletonEquations) else { return nil }
        let limit = Self.doubletonWorkPerEntry * lp.a.nnz + Self.doubletonWorkFloor
        var work = 0
        for i in 0..<lp.m where rowActive[i] && rowCount[i] == 2 {
            if work > limit { break }
            work += lp.aT.count(inColumn: i)
            guard let found = doubleton(row: i, work: &work) else { continue }
            if !found.integral { handsOnComputedEnds = true }
            var outcome = substitute(doubleton: found, work: &work)
            if case .refused = outcome {
                let roles = doubletonRoles(row: i)
                if let other = roles.first?.removed == found.removed ? roles.second : roles.first {
                    outcome = substitute(doubleton: other, work: &work)
                }
            }
            if case .infeasible(let reason) = outcome { return reason }
        }
        return nil
    }
}

// MARK: - MPR-04: the duals of the equations the rule removed
//
// The statements are those of `verification/lean/DoubletonDuals.lean` (sections Y1 to Y9,
// cited by number), in the sign convention of `Presolve.expandDual`: d = c − Aᵀy, a column
// on its lower bound has d ≥ 0 and one on its upper bound d ≤ 0.
//
// With d'_k the reduced cost of the kept column in the problem after the step, every dual
// y_i of the removed equation gives `d_k − q·d_j = d'_k` and leaves every other reduced
// cost as it is (Y1). Two values of y_i are used:
//
//     first formula   y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j     d_j = 0 and d_k = d'_k        (Y2)
//     second formula  y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k     d_k = 0 and d_j = −d'_k / q   (Y3)
//
// The cost and the entries are the working ones the step recorded: an earlier substitution
// or an earlier free column singleton may have changed them, and a row that had left the
// problem by then is not among them.

extension Presolve {
    /// The doubleton steps that a reverse walk over the steps has not undone yet, and the
    /// duals of their equations while they wait (`expandDual`, and the basis expansion
    /// with duals).
    ///
    /// Why they are kept, and not written when the walk reaches the step: the steps undone
    /// in the walk read reduced costs from the costs and the columns of the problem as
    /// given (`singletonClaim`, `forcingDual`). A step recorded after a substitution reads
    /// a problem in which the kept column has the cost `c_k − q·c_j` and the entries
    /// `a_rk − q·a_rj`. With the first formula's dual on the removed equation, the reduced
    /// cost of the kept column in the problem as given is that reduced cost (Y2), and no
    /// other column has an entry in the equation. The first formula depends on the duals
    /// of the other rows of the removed column, so it is computed again whenever one of
    /// them is written (`wrote(row:_:)`): the equation's dual is then right at every
    /// moment of the walk, for every step that reads it, also where the removed column of
    /// one step has an entry in the equation of a later one. (Rule P6 has the same need
    /// and a dual that depends on its step alone: `writeFreeSingletonDuals(into:)`.)
    ///
    /// A problem without a doubleton step has nothing here: every call returns at once,
    /// and nothing is allocated.
    struct PendingDoubletons {
        /// The equation of each doubleton step, in the order the steps were recorded.
        private let rows: [Int]
        /// The record of each.
        private let records: [DoubletonRecord]
        /// For a row: the steps (indices into `rows`, ascending) whose removed column had
        /// an entry there when the step was recorded.
        private let readers: [Int: [Int]]
        /// Whether the costs count (`false` for a dual ray, as in `expandDual`).
        private let objective: Bool
        /// The steps `0..<pending` are not undone yet.
        private var pending: Int
        /// The steps to compute again, a heap with the latest step first, and which of
        /// them it holds.
        private var heap: [Int] = []
        private var queued: [Bool]

        /// O(steps + entries the doubleton steps recorded).
        init(steps: [Step], objective: Bool) {
            var rows: [Int] = []
            var records: [DoubletonRecord] = []
            var readers: [Int: [Int]] = [:]
            for step in steps {
                guard case .doubleton(let row, _, _, let record) = step else { continue }
                for entry in record.column where readers[entry.row]?.last != rows.count {
                    readers[entry.row, default: []].append(rows.count)
                }
                rows.append(row)
                records.append(record)
            }
            self.rows = rows
            self.records = records
            self.readers = readers
            self.objective = objective
            pending = rows.count
            queued = [Bool](repeating: false, count: rows.count)
        }

        /// The first formula for step `index` under the duals `y` (one per row of the
        /// problem as given): the dual of its equation that makes the reduced cost of the
        /// removed column 0. The terms are taken off in the order of the recorded column.
        /// O(entries of the recorded column).
        func firstFormula(_ index: Int, _ y: [Double]) -> Double {
            let record = records[index]
            var sum = objective ? record.cost : 0
            for entry in record.column { sum -= entry.coefficient * y[entry.row] }
            return sum / record.removedCoefficient
        }

        /// Writes the first formula's dual of every step into `y`, the latest step first:
        /// a recorded column holds rows that were active then, so among the equations of
        /// doubleton steps only those of later steps.
        mutating func start(_ y: inout [Double]) {
            var index = rows.count
            while index > 0 {
                index -= 1
                y[rows[index]] = firstFormula(index, y)
            }
        }

        /// The walk has written `y[row]`: the first formula of every waiting step that
        /// reads it is computed again, and where that changes the dual of the step's own
        /// equation, of the steps that read that one. Each step once per call, the latest
        /// first (a step reads only equations of later steps, so its turn comes after
        /// theirs). O(steps computed again × (their recorded entries + log steps)).
        mutating func wrote(row: Int, _ y: inout [Double]) {
            guard pending > 0, let first = readers[row] else { return }
            for index in first where index < pending { push(index) }
            while let index = pop() {
                let value = firstFormula(index, y)
                let target = rows[index]
                if value.bitPattern == y[target].bitPattern { continue }
                y[target] = value
                guard let next = readers[target] else { continue }
                for other in next where other < pending { push(other) }
            }
        }

        /// The walk has reached the latest waiting step: its equation's dual is now the
        /// walk's to decide, and is no longer computed again.
        mutating func leave() {
            if pending > 0 { pending -= 1 }
        }

        private mutating func push(_ index: Int) {
            if queued[index] { return }
            queued[index] = true
            heap.append(index)
            var child = heap.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                if heap[parent] >= heap[child] { break }
                heap.swapAt(parent, child)
                child = parent
            }
        }

        private mutating func pop() -> Int? {
            guard let top = heap.first else { return nil }
            let last = heap.removeLast()
            if !heap.isEmpty {
                heap[0] = last
                var parent = 0
                while true {
                    var largest = parent
                    let left = 2 * parent + 1
                    let right = left + 1
                    if left < heap.count && heap[left] > heap[largest] { largest = left }
                    if right < heap.count && heap[right] > heap[largest] { largest = right }
                    if largest == parent { break }
                    heap.swapAt(parent, largest)
                    parent = largest
                }
            }
            queued[top] = false
            return top
        }
    }
}

// MARK: - MPR-04.2: the second formula

extension Presolve {
    /// The reduced cost of the kept column `kept` of a doubleton step under the duals `y`
    /// (one per row of the problem as given), read when the reverse walk reaches the step:
    /// the step's equation then has the first formula's dual, so this is the reduced cost
    /// d'_k the column has in the problem after the step (`Y2_xj_basic`). And the end
    /// of the column's box in that problem that it leans on: the lower one for d'_k > 0,
    /// the upper one for d'_k < 0.
    ///
    /// "= 0", neither end, is read as `singletonClaim` reads it, by the same function: a
    /// d'_k that is not above the rounding of its own sum, `(n + 1)·ulp(1)·(|c_k| + Σ|a·y|)`
    /// over the n stored entries of the column. No named tolerance here
    /// (`settleDoubletonDual` has one, for the dual alone). A d'_k that is not a number or
    /// is infinite leans on neither end.
    ///
    /// With `objective: false`, for a dual ray, the costs are left out, as in `expandDual`.
    /// O(stored entries of the column).
    func doubletonLean(
        kept: Int, y: [Double], objective: Bool = true
    ) -> (reducedCost: Double, lower: Bool, upper: Bool) {
        singletonClaim(column: kept, tightenedLower: true, tightenedUpper: true, y: y, objective: objective)
    }

    /// The dual of the equation `row` of a doubleton step, settled when the reverse walk
    /// reaches the step (`expandDual`, and the basis expansion with duals: one function, so
    /// that the two write the same duals). It has the first formula's; where the reduced
    /// cost d'_k of the kept column leans on an end that a bound of the removed column gave
    /// (`doubletonDualGoesToRemoved`) it becomes the second formula's. Returns the end d'_k
    /// leans on.
    ///
    /// The walk writes the second formula as the first one's dual plus `d'_k / a_k`, with
    /// the entry `a_k` the step recorded: the reduced cost of the kept column falls by
    /// `a_k` per unit of the equation's dual (`Y1_identity`), also where an earlier
    /// substitution changed that entry, which the column of the problem as given does not
    /// show. The sum rounds at the size of the first formula's dual, that of c_j / a_j, and
    /// what it rounds off stays on the kept column, |a_k| times as large: with a cost of
    /// 1.2e5 and a ratio of 1e3 that was 9.4e-9 where 0 is meant. So d_k is read once more,
    /// and what is left above its rounding is taken off as well.
    ///
    /// **A d'_k within the dual tolerance** can be the engine's error, of the wrong sign for
    /// the end the column rests on. The second formula hands it to the removed column as
    /// `−d'_k / q`: 1/|q| times as large, and along a chain by the product (−1e-9 came back
    /// as 1e-6 for a ratio of 0.001). Where |q| < 1 it stays on the kept column, where it is
    /// within the tolerance. (With |q| ≥ 1 the removed column gets no more of it. A ray has
    /// no scale to hold a tolerance against, so nothing of this applies to one.)
    ///
    /// O(stored entries of the kept column), and `PendingDoubletons.wrote(row:_:)` for each
    /// time the dual is written.
    func settleDoubletonDual(
        row: Int, kept: Int, record: DoubletonRecord, y: inout [Double], waiting: inout PendingDoubletons,
        objective: Bool = true
    ) -> (lower: Bool, upper: Bool) {
        let lean = doubletonLean(kept: kept, y: y, objective: objective)
        let ends = (lower: lean.lower, upper: lean.upper)
        guard Self.doubletonDualGoesToRemoved(leansLower: lean.lower, leansUpper: lean.upper, record: record) else {
            return ends
        }
        if objective && Swift.abs(record.ratio) < 1 && Swift.abs(lean.reducedCost) <= dualFeasibility { return ends }
        y[row] += lean.reducedCost / record.keptCoefficient
        waiting.wrote(row: row, &y)
        let left = doubletonLean(kept: kept, y: y, objective: objective)
        if left.lower || left.upper {
            y[row] += left.reducedCost / record.keptCoefficient
            waiting.wrote(row: row, &y)
        }
        return ends
    }

    /// Whether the dual of a doubleton equation is the second formula's: the end of the
    /// kept column's box that its reduced cost leans on is one a bound of the removed
    /// column gave it. Then `y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k`: the kept column has
    /// the reduced cost 0 and the removed one `−d'_k / q`, of the sign of its bound that
    /// supplied the end, in all four cases of the signs of d'_k and q
    /// (`Y3_transferred`, `Y3_rests_on_its_bound`, `Y3_four_cases` in
    /// `DoubletonDuals.lean`). Otherwise the first formula's dual stays: the end is the
    /// kept column's own bound, or the reduced cost leans on neither end (section Y4 of
    /// the file: the split is needed both ways, and a tie of the suppliers was recorded
    /// as the kept column's own).
    static func doubletonDualGoesToRemoved(leansLower: Bool, leansUpper: Bool, record: DoubletonRecord) -> Bool {
        (leansLower && record.lowerFromRemoved) || (leansUpper && record.upperFromRemoved)
    }
}

// MARK: - MPR-04.3: the basis

extension Presolve {
    /// An end of the kept column's box in the problem after a doubleton step.
    enum DoubletonEnd: Sendable, Equatable {
        case lower
        case upper
    }

    /// The end of its box after a doubleton step that the kept column x_k rests on, for the
    /// basis expansion; `nil` where it rests on none (basic, or free).
    ///
    /// - Where the two ends differ (`keptLowerAfter < keptUpperAfter` in the record), the
    ///   status names the end: `.atLower` the lower one, `.atUpper` the upper one. The
    ///   sign of the reduced cost is not asked: at a vertex it is rounding that could say
    ///   either.
    /// - Where they are one value (the fixed case), or the status is `.fixed`, no status
    ///   names the end. The reduced cost of x_k in the problem after the step does: the
    ///   lower end where it leans there, the upper end where it leans there
    ///   (`leansLower`, `leansUpper`: `doubletonLean`, which also says what "= 0" is).
    ///   Either end keeps the pair optimal for a reduced cost of 0 (`Y8_optimal_basis`
    ///   in `DoubletonDuals.lean` has the ties), and then, or without duals, an end that
    ///   is x_k's own bound is taken where there is one, the lower one first: the removed
    ///   column is then basic and no bound of it has to be named. The lower end where
    ///   both are the removed column's. (The record has the ends that the run worked with.
    ///   Two of them a few units in the last place apart can be one value in the reduced
    ///   problem of mode `.reduceMILP`, which has the ends as they were computed
    ///   (`PresolveWorkspace.handOnPlainEnds()`): the status is `.fixed` there.)
    ///
    /// The supplier of the end then decides which of the two columns is basic
    /// (`lowerFromRemoved`, `upperFromRemoved` in the record: one flag per end, and a tie
    /// of the suppliers recorded as x_k's own).
    static func doubletonEnd(
        status: BasisStatus, leansLower: Bool, leansUpper: Bool, record: DoubletonRecord
    ) -> DoubletonEnd? {
        let oneValue = record.keptLowerAfter == record.keptUpperAfter
        switch status {
        case .basic, .free: return nil
        case .atLower: if !oneValue { return .lower }
        case .atUpper: if !oneValue { return .upper }
        case .fixed: break
        }
        if leansLower { return .lower }
        if leansUpper { return .upper }
        if !record.lowerFromRemoved { return .lower }
        if !record.upperFromRemoved { return .upper }
        return .lower
    }
}
