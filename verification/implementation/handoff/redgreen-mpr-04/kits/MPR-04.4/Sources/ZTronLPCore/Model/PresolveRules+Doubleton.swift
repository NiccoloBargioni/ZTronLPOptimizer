// Rule "doubleton equations" of specification v0.2 §7.8 (group MPR-03).
//
// A doubleton equation is an equality row with two columns left in it:
//
//     a_j·x_j + a_k·x_k = b      which holds exactly when      x_j = p − q·x_k,
//                                                              p = b / a_j,  q = a_k / a_j
//
// (`D1_row_iff_substitution` in `verification/lean/DoubletonEquations.lean`; the file's
// sections D1 to D9 are cited below by number).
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
// Which column leaves (§7.8, rows MPR-03.3):
//
// - of a continuous and an integer column, the continuous one, never the integer one (D6
//   (e): removing the integer column gains a point);
// - of two continuous columns, the one with fewer entries in other active rows, then the
//   one with the lower index;
// - of two integer columns, one for which `a_k/a_j` and `b/a_j` are whole (the pair then
//   keeps integrality: D6 (b)); both roles are tried, in the order of two continuous
//   columns (D6 (d): `2·x_j + x_k = 3` must not remove x_j and may remove x_k). No role:
//   no doubleton, and NOT an infeasible row (`2·x_j + 3·x_k = 5` holds at (1, 1)). A
//   whole q with a p that is not whole means no integer point (D6 (c)); the rule says
//   nothing there either, and M3 finds the row (`2·x + 4·y = 7`: tested);
// - a column that leaves has at most `doubletonMaxColumn` entries in other active rows,
//   and `allows(.doubletonEquations, column:)` is asked for it (MPR-01).
//
// "Whole" in doubles is two tests (`doubletonIntegrality`), because the first alone is
// refuted: with p̂ and q̂ the rounded quotients and |x_k| ≤ M, the point (p̂ − q̂·x_k, x_k)
// misses the row by up to `|a_j|·(|q − q̂|·M + |p − p̂|)`, attained
// (`D8_rounded_row_miss`, `D8_rounded_row_miss_attained`).
//
// 1. The row's test: `|q − q̂| ≤ 1e-9` and `|p − p̂| ≤ 1e-9`, absolute, with q̂ not 0.
// 2. The miss: `d = |q − q̂|·M + |p − p̂|` over the working box of x_k is below 1/2 (so
//    that p̂ − q̂·x_k is the whole number nearest to the row's value: D8) and `|a_j|·d` is
//    at most the feasibility tolerance. A box that is not bounded has no M: there the
//    pair is taken only where both quotients are whole numbers as doubles compute them.
//
// The two distances are measured by fused residuals, `|a_k − q̂·a_j| / |a_j|`, which are
// exact but for one rounding each; `q − q̂` formed from the rounded quotient would be 0 for
// every ratio within half a unit in the last place of a whole number.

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
        /// The second test (D8): what the rounded pair misses the row by over the box of
        /// x_k is below half a unit and within the feasibility tolerance.
        let missIsTolerated: Bool

        var accepted: Bool { ratiosAreWhole && missIsTolerated }
    }

    /// `CoreConstants.doubletonMaxColumn`, 4.
    static let doubletonMaxColumn = CoreConstants.doubletonMaxColumn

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
        // product, over |a_j|.
        let ratioMiss = Swift.abs((-keptCoefficient).addingProduct(wholeQ, removedCoefficient))
            / Swift.abs(removedCoefficient)
        let constantMiss = Swift.abs((-rhs).addingProduct(wholeP, removedCoefficient)) / Swift.abs(removedCoefficient)
        let whole =
            wholeQ != 0 && ratioMiss <= Self.doubletonIntegralRatio && constantMiss <= Self.doubletonIntegralRatio
        let reach = Swift.max(Swift.abs(xl[kept]), Swift.abs(xu[kept]))
        let tolerated: Bool
        if reach.isFinite {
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
    /// O(the row's stored entries), no allocation for a row nobody edited.
    ///
    /// - Precondition: `row` is a row of the problem.
    func doubleton(row: Int) -> Doubleton? {
        guard rowActive[row], rowCount[row] == 2 else { return nil }
        let b = rl[row]
        guard b == ru[row], b.isFinite else { return nil }
        var first: (column: Int, value: Double)?
        var second: (column: Int, value: Double)?
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            if first == nil {
                first = (Int(entry.column), entry.value)
            } else if second == nil {
                second = (Int(entry.column), entry.value)
            } else {
                return nil
            }
        }
        guard let first, let second, first.column != second.column else { return nil }
        for entry in [first, second] {
            guard entry.value.isFinite, entry.value != 0, xl[entry.column] < xu[entry.column] else { return nil }
        }
        // The order in which the two roles are tried: fewer entries in other active rows
        // first, then the lower index. (Both columns have the entry of this row.)
        let firstLeaves =
            columnCount[first.column] != columnCount[second.column]
            ? columnCount[first.column] < columnCount[second.column] : first.column < second.column
        for (removed, kept) in firstLeaves ? [(first, second), (second, first)] : [(second, first), (first, second)] {
            let j = removed.column
            let k = kept.column
            guard allows(.doubletonEquations, column: j), columnCount[j] - 1 <= Self.doubletonMaxColumn else {
                continue
            }
            if isInteger[j] {
                // Never the integer column of a mixed pair (D6 (e)).
                guard isInteger[k] else { continue }
                let test = doubletonIntegrality(
                    removedCoefficient: removed.value, keptCoefficient: kept.value, rhs: b, kept: k)
                guard test.accepted else { continue }
                return Doubleton(
                    row: row, removed: j, kept: k, removedCoefficient: removed.value,
                    keptCoefficient: kept.value, rhs: b, constant: test.constant, ratio: test.ratio, integral: true)
            }
            let q = kept.value / removed.value
            let p = b / removed.value
            // A quotient that overflowed, or underflowed to 0, is none to substitute with.
            guard q.isFinite, q != 0, p.isFinite else { continue }
            return Doubleton(
                row: row, removed: j, kept: k, removedCoefficient: removed.value, keptCoefficient: kept.value,
                rhs: b, constant: p, ratio: q, integral: false)
        }
        return nil
    }
}

// MARK: - MPR-03.4: the bounds of the column that leaves

//
// x_j leaves with its bounds, and x_k has to keep it inside them: `l_j ≤ p − q·x_k ≤ u_j`.
// Which bound of x_j gives which end of x_k depends on the sign of q = a_k/a_j
// (`D4_upper_gives_lower_pos`, `D4_lower_gives_upper_pos`, `D4_lower_gives_lower_neg`,
// `D4_upper_gives_upper_neg`):
//
//     q > 0:   x_k ≥ (b − a_j·u_j) / a_k   from the UPPER bound of x_j,
//              x_k ≤ (b − a_j·l_j) / a_k   from its lower bound;
//     q < 0:   x_k ≥ (b − a_j·l_j) / a_k   from the lower bound of x_j,
//              x_k ≤ (b − a_j·u_j) / a_k   from its upper bound.
//
// An infinite bound of x_j gives no end (`D4_infinite_bound_no_end`). The ends are
// intersected with x_k's own bounds; where the two are equal the bound stays x_k's own
// (the step remembers which column supplied each end, for the basis of MPR-04).
//
// In doubles. A continuous end is the plain quotient, one fused product and one division:
// it can lie either side of the exact end by about two units in its last place, as the
// bound of a singleton row does. Inside, the reduced problem loses the points of that
// sliver; outside, x_j leaves its bound by |q| times the error when x_k sits on the end
// (D9 (e)): at a bound of 1 some 4e-16·|q|, far inside the feasibility tolerance for
// any ratio the rule's 1e8 limit lets through. Nothing is added or taken to cover it.
//
// An integer x_k has its end rounded inward to a whole number, after the snap the
// workspace uses for every integer bound (`integerSnap`): an end computed as
// 3.0000000000000004 is 3, not 4. Without the snap `0.1·x + 0.7·y = 2.5` with x ≤ 4 would
// lose y = 3, its only point (D9 (e): an end too tight loses points; tested). For two
// integer columns the ends are `(p̂ − bound) / q̂`, those of the substitution the rule
// makes.
//
// An end that is not a finite number (an overflow) is none the rule can write: the row is
// then not taken.

extension PresolveWorkspace {
    /// The box of x_k once it stands for x_j as well: its own bounds, each replaced by the
    /// end a bound of x_j gives it where that is strictly tighter.
    struct DoubletonBounds: Sendable, Equatable {
        let lower: Double
        let upper: Double
        /// Whether the lower end is the one a bound of the removed column gives (`false`:
        /// the kept column's own bound, also where the two are equal).
        let lowerFromRemoved: Bool
        /// The same for the upper end.
        let upperFromRemoved: Bool
    }

    /// The bounds x_k gets from `doubleton`, as described above this extension, or `nil`
    /// where an end overflows. Reads the working bounds of both columns and changes
    /// nothing. O(1).
    func doubletonBounds(_ doubleton: Doubleton) -> DoubletonBounds? {
        let j = doubleton.removed
        let k = doubleton.kept
        // The end of x_k that the bound `bound` of x_j gives; `nil`: an infinite bound, no end.
        func end(_ bound: Double) -> Double? {
            guard bound.isFinite else { return nil }
            return doubleton.integral
                ? (doubleton.constant - bound) / doubleton.ratio
                : doubleton.rhs.addingProduct(-doubleton.removedCoefficient, bound) / doubleton.keptCoefficient
        }
        let positive = doubleton.ratio > 0
        let lowerEnd = end(positive ? xu[j] : xl[j])
        let upperEnd = end(positive ? xl[j] : xu[j])
        // An end that overflowed is none to write.
        if let lowerEnd, !lowerEnd.isFinite { return nil }
        if let upperEnd, !upperEnd.isFinite { return nil }
        var lower = xl[k]
        var upper = xu[k]
        var lowerFromRemoved = false
        var upperFromRemoved = false
        if var value = lowerEnd {
            if isInteger[k] { value = (value - integerSnap(value)).rounded(.up) }
            if value > lower {
                lower = value
                lowerFromRemoved = true
            }
        }
        if var value = upperEnd {
            if isInteger[k] { value = (value + integerSnap(value)).rounded(.down) }
            if value < upper {
                upper = value
                upperFromRemoved = true
            }
        }
        return DoubletonBounds(
            lower: lower, upper: upper, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved)
    }

    /// Writes `bounds` as the working bounds of the column that stays
    /// (`setBounds(column:lower:upper:)`, so the activity follows), and has the workspace
    /// judge them (`normalizeBounds`): bounds that cross by more than its rule allows end
    /// the run, and the reason comes back. Counts nothing and records nothing: the caller
    /// counts the ends that moved.
    mutating func moveBounds(_ doubleton: Doubleton, to bounds: DoubletonBounds) -> String? {
        let k = doubleton.kept
        if bounds.lowerFromRemoved || bounds.upperFromRemoved {
            setBounds(column: k, lower: bounds.lower, upper: bounds.upper)
        }
        return normalizeBounds(k)
    }
}

// MARK: - MPR-03.5: the substitution

//
// With `x_j = p − q·x_k` the column x_j and its equation leave the problem
// (`D5_reduced_feasible_of_feasible`, `D5_expanded_feasible_of_reduced`,
// `D5_optimal_of_reduced_optimal`: the two problems have the same points, values,
// infeasibility and optimum, for any number of other rows and columns):
//
// - another row r of x_j, `… + a_rj·x_j + a_rk·x_k + …`, becomes
//   `… + (a_rk − a_rj·q)·x_k + …` with both bounds less `a_rj·p` (`D2_other_row`,
//   `D2_bounds_shift`). The coefficient is written through the overlay
//   (`setEntry(row:column:to:)`): an entry x_k has in r changes, one it has not is fill
//   (`D2_fill`), and one that cancels is dropped (`D2_cancellation`); the bounds through
//   `substitute(row:coefficient:value:valueRounding:)`, which accounts the rounding;
// - the cost: `c_k − c_j·q`, and `c_j·p` to the constant (`D3_cost`);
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
//   written as 0 where `Presolve.Options.zeroCost` says so;
// - the shift of a row bound, `a_rj·p`, carries the rounding of p: what the quotient
//   `b / a_j` rounded away (a fused residual, 0 for exact data), and what the equation's
//   own bound had accumulated, over |a_j|. Both go into the row's rounding numbers with
//   the product's own.
//
// The 1e8 limit (§7.8: "no new coefficient differs from the old ones of its row by more
// than 1e8 in ratio"; a judgement, D9 (d)). Read here: a coefficient the substitution
// writes into row r (changed or new, not one that is dropped or left as it is) is compared
// in magnitude with the smallest and the largest entry the row has in the columns still
// in the problem before the substitution, the entry of x_j among them; more than 1e8 times
// the smallest, or less than the largest over 1e8, and the substitution is not made.
//
// **Everything is decided before the first write.** `substitute(doubleton:)` computes the
// bounds, every new coefficient, every shift and the cost, refuses where one of them is not
// finite or breaks the limit, and only then writes. A refusal has changed nothing. Bounds
// that cross are the one verdict that comes after a write: the run ends there.

extension PresolveWorkspace {
    /// What `substitute(doubleton:)` did.
    enum DoubletonOutcome: Sendable, Equatable {
        /// The row and the column have left, the step is recorded.
        case substituted
        /// The substitution was not made, and nothing has changed.
        case refused(DoubletonRefusal)
        /// The bounds the kept column takes over cross: the problem has no point.
        case infeasible(String)
    }

    /// Why a substitution was not made.
    enum DoubletonRefusal: Sendable, Equatable {
        /// A coefficient it would write into `row` breaks the 1e8 limit.
        case coefficientRatio(row: Int)
        /// A number it would write is not finite (a coefficient, a row bound's shift, a
        /// cost, an end of a bound).
        case notFinite
    }

    /// `CoreConstants.doubletonCoefficientRatio`, 1e8.
    static let doubletonCoefficientRatio = CoreConstants.doubletonCoefficientRatio
    /// `CoreConstants.doubletonCancellationUnits`, 4.
    static let doubletonCancellationUnits = CoreConstants.doubletonCancellationUnits
    /// `CoreConstants.doubletonWorkPerEntry`, 20, and `doubletonWorkFloor`, 10,000.
    static let doubletonWorkPerEntry = CoreConstants.doubletonWorkPerEntry
    static let doubletonWorkFloor = CoreConstants.doubletonWorkFloor

    /// Makes the substitution of `doubleton` (the header above says what it is), or refuses
    /// it and changes nothing. `work` is raised by the entries read.
    ///
    /// On `.substituted`: the row and the removed column are out of the problem, the other
    /// rows of the column, the cost and the bounds of the kept column are rewritten, the
    /// step is recorded with the ends that moved as `boundsTightened`, and `changed` is
    /// set. On `.infeasible` the workspace is not to be used further.
    ///
    /// - Precondition: `doubleton` is what `doubleton(row:)` answers for the workspace as
    ///   it stands.
    mutating func substitute(doubleton: Doubleton, work: inout Int) -> DoubletonOutcome {
        let i = doubleton.row
        let j = doubleton.removed
        let k = doubleton.kept
        let p = doubleton.constant
        let q = doubleton.ratio

        // --- What will be written. Nothing is written yet. ---
        guard let bounds = doubletonBounds(doubleton) else { return .refused(.notFinite) }
        // The other rows of x_j: its entry there, and the entry x_k gets (`nil`: none).
        var rows: [(row: Int, removedEntry: Double, keptEntry: Double?)] = []
        var storedZeros: [Int] = []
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
            // the largest magnitude among the columns still in the problem.
            var old: Double?
            var met = false
            var smallest = Double.infinity
            var largest = 0.0
            let stored = entries(ofRow: r)
            work += stored.count
            for other in stored {
                let column = Int(other.column)
                if column == k && !met {
                    old = other.value
                    met = true
                }
                if columnActive[column] && other.value != 0 {
                    smallest = Swift.min(smallest, Swift.abs(other.value))
                    largest = Swift.max(largest, Swift.abs(other.value))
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
                // A coefficient the row gets: the 1e8 limit, against the entries it has.
                // Written so that a NaN among them refuses.
                let limit = Self.doubletonCoefficientRatio
                guard Swift.abs(value) <= limit * smallest, largest <= limit * Swift.abs(value) else {
                    return .refused(.coefficientRatio(row: r))
                }
            }
            rows.append((r, entry.value, new))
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

        // --- The writes. ---
        let keptLower = xl[k]
        let keptUpper = xu[k]
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
        // The record, made once the bounds of x_k have moved: it holds the box of x_k on
        // both sides of the step (MPR-04.3).
        let written = Presolve.DoubletonRecord(
            removedCoefficient: doubleton.removedCoefficient, keptCoefficient: doubleton.keptCoefficient,
            rhs: doubleton.rhs, constant: p, ratio: q, integral: doubleton.integral, cost: cost,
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
            substitute(row: planned.row, coefficient: planned.removedEntry, value: p, valueRounding: constantRounding)
        }
        for r in storedZeros { substitute(row: r, coefficient: 0, value: 0) }
        c[k] = keptCost
        c0 = constant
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

    /// The doubleton equations, one pass over the rows (§7.8; in the pass of mode
    /// `.reduceMILP` after P6, §7.4: `runPasses` calls it there since MPR-03.6, when the
    /// primal postsolve of the step came). Returns a reason where the problem has no point.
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
    /// - A substitution that is refused leaves the row for the engine, and the pass goes on.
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
            guard let found = doubleton(row: i) else { continue }
            if case .infeasible(let reason) = substitute(doubleton: found, work: &work) { return reason }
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
    /// over the n stored entries of the column. No named tolerance. A d'_k that is not a
    /// number or is infinite leans on neither end.
    ///
    /// With `objective: false`, for a dual ray, the costs are left out, as in `expandDual`.
    /// O(stored entries of the column).
    func doubletonLean(
        kept: Int, y: [Double], objective: Bool = true
    ) -> (reducedCost: Double, lower: Bool, upper: Bool) {
        singletonClaim(column: kept, tightenedLower: true, tightenedUpper: true, y: y, objective: objective)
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
    ///
    /// The walk writes the second formula as the first one's dual plus `d'_k / a_k`, with
    /// the entry `a_k` the step recorded: the reduced cost of the kept column falls by
    /// `a_k` per unit of the equation's dual (`Y1_identity`), also where an earlier
    /// substitution changed that entry, which the column of the problem as given does not
    /// show.
    ///
    /// The one rule of `expandDual` and of the basis expansion with duals, on the same
    /// number, so that the two write the same duals.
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
    ///   both are the removed column's.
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
