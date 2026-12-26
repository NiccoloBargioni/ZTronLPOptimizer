// Dual proofs (specification v0.2 §8.9): the rows the search keeps from the node LPs it closed.

import ZTronLPCore
import ZTronLPNumerics

/// One row of the dual-proof pool, read as `Σ coefficients[t]·x[columns[t]] ≥ constant` over
/// the structural columns of the search problem (§8.9; row TRE-02.2).
///
/// **Form.** `columns` is strictly ascending and `coefficients[t]` belongs to `columns[t]`;
/// `fromRay(_:lp:)` stores no coefficient that is exactly zero.
struct DualProofRow: Sendable, Equatable {
    /// Structural columns, strictly ascending.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`.
    var coefficients: [Double]
    /// The right-hand side of the `≥`; of a row that reads the cutoff the ρ of
    /// `Σ coefficients·x ≤ U − ρ`.
    var constant: Double
    /// False for the row of a Farkas ray, which holds as it stands. True for the row of a node
    /// closed by its bound (`fromCutoff`), which is read as `Σ coefficients·x ≤ U − constant`
    /// at the cutoff U of the moment (`atLeastForm(cutoff:)`; `cutoffShare` for the rest).
    var usesCutoff: Bool
    /// The id of the node at which the row was last of use; the pool writes it.
    var lastActive: Int
    /// By how much a point that `IncumbentRule.admits` may miss the row beyond what
    /// `LinearPropagator.tightenExtra` gives its terms and its columns: over the rows it is a
    /// sum of, |multiplier| times what the point may miss each of them by. `fromRay` and
    /// `fromCutoff` set it and `cleaned` takes it from `constant`, so a row in a pool has 0.
    var allowance = 0.0
    /// Θ ≥ 0 of a row that reads the cutoff, which is `Σ coefficients·x ≤ (1 + Θ)·U − constant`:
    /// what the columns that only the cutoff bounds cost (`fromCutoff`). It is of the size of a
    /// rounding, 0 for most rows and for every row of a ray.
    var cutoffShare = 0.0

    /// The same terms, constants and marks. `allowance` is not compared: it says how the row
    /// is to be read, not which row it is.
    static func == (a: DualProofRow, b: DualProofRow) -> Bool {
        a.columns == b.columns && a.coefficients == b.coefficients && a.constant == b.constant
            && a.usesCutoff == b.usesCutoff && a.cutoffShare == b.cutoffShare && a.lastActive == b.lastActive
    }

    /// The row `(Aᵀy)·x ≥ Σ (y⁺·rl − y⁻·ru)` of the multipliers `y`, one for each row of `lp`:
    /// a positive multiplier takes its row's lower bound and a negative one its upper bound,
    /// the convention of `CompiledLP.farkasCheck`. `usesCutoff` is false and `lastActive` 0.
    ///
    /// **What the row is good for** (`verification/lean/DualProofs.lean`, `R1_row`): it holds
    /// at every point that satisfies the rows of `lp`, for any `y` for which it exists. No
    /// column bound enters and no certificate is asked for: whether `y` closes a box is
    /// `farkasCheck`'s question, and the caller's. With the cut rows of the search among the
    /// rows of `lp` the row holds at every integer-feasible point (`R3b_with_cuts`), which is
    /// why `lp` has to be the problem the multipliers were computed on: a `y` that has not
    /// one entry for each row of `lp` gives no row (cut rows in the coefficients and not in
    /// the constant, or the other way round, give a row that cuts feasible points:
    /// `R3b_rho_without_cut_cuts_a_point`).
    ///
    /// **At a point that satisfies the rows only within their tolerances** the row holds
    /// within the sum of |y_i| times what the point misses row i by, and no smaller number
    /// that depends on these alone will do (`verification/lean/RowTolerance.lean`,
    /// `T1_sum_of_rows`, `T1_attained`); one tolerance for the whole sum is not enough
    /// (`T1_one_tolerance_is_not_enough`). `allowance` is that sum for the points that
    /// `IncumbentRule.admits` with the tolerance `feasibility`, which has to be the search's;
    /// `misses` says how much a row can be missed by, often not at all. The rule also allows a
    /// row a share of the size of its terms. That of the terms the sum still has is given where
    /// the row is read (`T8_stored_row`, `T8_kept`); that of a column that cancels in the sum no
    /// number of the row shows (`T7_the_terms_after_cancelling_are_not_enough`), so it is in
    /// `allowance`, for values up to `dualProofCancelledReach` in absolute value.
    ///
    /// **A multiplier on a bound the row has not** (`R1d_missing_bound`): no constant exists.
    /// One that is negligible, at most `CompiledLP.farkasNegligible` of the largest multiplier
    /// in absolute value, is set to zero first, in the coefficients and in the constant alike
    /// (the same rule and the same threshold as in `farkasCheck`, so that the row built is
    /// the row checked); any other gives `nil`. So does a multiplier that is not finite and a
    /// result that is not.
    ///
    /// **Arithmetic.** Each coefficient and the constant are compensated sums
    /// (`ZTronLPNumerics.CompensatedSum`), rounded once to a double: the stored row is the
    /// exact one up to about one unit in the last place of each number, and nothing here
    /// widens it for that (`cleaned` does). A coefficient that comes out exactly zero is not
    /// stored. O(nonzeros + m + n).
    static func fromRay(
        _ y: [Double], lp: CompiledLP, feasibility: Double = Tolerances.default.primalFeasibility
    ) -> DualProofRow? {
        let (n, m) = (lp.n, lp.m)
        guard y.count == m else { return nil }
        var largest = 0.0
        for value in y {
            guard value.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(value))
        }
        let negligible = CompiledLP.farkasNegligible * largest

        var used = y
        var constant = CompensatedSum()
        for i in 0..<m where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else {
                guard Swift.abs(y[i]) <= negligible else { return nil }
                used[i] = 0
                continue
            }
            constant.addProduct(y[i], bound)
        }
        guard constant.value.isFinite else { return nil }

        let misses = misses(ofRowsIn: used, lp: lp, feasibility: Swift.max(0, feasibility))
        var allowance = 0.0
        func allow(_ amount: Double) { allowance = (allowance + amount.nextUp).nextUp }
        for i in 0..<m where misses[i].fixed > 0 { allow(Swift.abs(used[i]) * misses[i].fixed) }

        var columns: [Int32] = []
        var coefficients: [Double] = []
        for j in 0..<n {
            var sum = CompensatedSum()
            // Σ |a_ij·y_i| over the rows whose miss grows with their terms.
            var size = 0.0
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                sum.addProduct(lp.a.values[p], used[i])
                if misses[i].growsWithTerms { size += Swift.abs(lp.a.values[p] * used[i]) }
            }
            let coefficient = sum.value
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(Int32(j))
                coefficients.append(coefficient)
            }
            let cancelled = size - Swift.abs(coefficient)
            if cancelled > 0 {
                let reach = Swift.min(
                    Swift.max(Swift.abs(lp.xl[j]), Swift.abs(lp.xu[j])), BranchAndBoundConstants.dualProofCancelledReach)
                allow(cancelled * (2 * BranchAndBoundConstants.roundoff * reach))
            }
        }
        return DualProofRow(
            columns: columns, coefficients: coefficients, constant: constant.value, usesCutoff: false, lastActive: 0,
            allowance: allowance)
    }

    /// The row `d·x ≤ U − ρ` of a node the search closed by its bound (§8.9; row TRE-03.1),
    /// stored as the coefficients `d = c − Aᵀy` on the structural columns and the constant
    /// `ρ = c0 + Σ (y⁺·rl − y⁻·ru)`, with `usesCutoff` true and `lastActive` 0. U is the cutoff
    /// of the moment the row is read (`atLeastForm(cutoff:)`); none is stored.
    ///
    /// **What the row is good for** (`verification/lean/DualProofs.lean`, `R6_weak_duality`):
    /// `c·x + c0 ≥ ρ + d·x` at every point that satisfies the rows of `lp`, for any `y` for
    /// which ρ exists. No sign of d, no optimality and no column bound is asked for. So a
    /// point with an objective of at most U has `d·x ≤ U − ρ` (`R6a_row_at_any_cutoff`), for
    /// the cutoff of the day the row was made and for every later one. `lp` has to be the
    /// problem the multipliers belong to, its cut rows included (`R6f_with_cuts`); the bounds
    /// of a node are no part of ρ (`R6g_node_bounds_in_rho`) and the objective's constant is
    /// (`R6_objective_constant`).
    ///
    /// **`reducedCosts` is not read.** d is built from the costs and the matrix of `lp` and
    /// from the multipliers that ρ is built from, by compensated sums. What an engine reports
    /// as its reduced costs can belong to other costs than `lp.c` (perturbed or shifted ones)
    /// or to other multipliers, and the row of such numbers cuts off points below the cutoff
    /// (`R6e_reported_reduced_costs_cut_a_point`; rebuilt, it does not: `R6e_reported_repaired`).
    /// The parameter is the one of row TRE-03.1 and says what the caller holds.
    ///
    /// **A multiplier on a side its row has not** (`R6e_missing_bound`) is set to zero, in d
    /// and in ρ alike, whatever its size: the row of the multipliers that are left is as valid
    /// as any (`R6_weak_duality` asks nothing of `y`), and only weaker. This is the rule of
    /// `CompiledLP.checkedReducedCosts` and not the one of `fromRay`, which refuses: a ray is a
    /// claim that is checked as it was made, and here nothing is claimed. `nil` for a `y` that
    /// has not one entry for each row of `lp` or holds a value that is not finite, and for a
    /// result that is not finite.
    ///
    /// **At a point that satisfies the rows only within their tolerances.** The row is the sum
    /// of the rows of `lp`, each with its multiplier, and of the objective row `c·x + c0 ≤ U`
    /// (`verification/lean/RowTolerance.lean`, `T1_sum_of_rows`, `T8_stored_row`). `allowance`
    /// is, for the rows, what `fromRay` gives them. The objective row is missed by the
    /// rounding of the sum the search values a point with (`CompiledLP.internalObjective`, a
    /// plain sum: at most (n + 1)·2⁻⁵³ of |c0| + Σ|c_j·x_j|): 2·`roundoff`·|c0| is in
    /// `allowance`, and |c_j| counts in the size of column j before its terms cancel, as the
    /// term of a row does whose miss grows with its terms. That share passes 2·`roundoff` at
    /// 4·10⁴ columns. The code charges twice the share, so from 2·10⁴ columns on it charges
    /// what twice the share has above 2·`roundoff`, for each cost at the reach of its column.
    ///
    /// **A term that is nothing but rounding leaves the row here.** The d_j of a basic column
    /// is 0 but for the rounding of y, and −1e-17·x_j on a column without an upper bound has
    /// no least value: the row would say nothing, however good the rest of it is. *Rounding*
    /// is |d_j| ≤ `dualProofRoundingUnits`·2⁻⁵²·(|c_j| + Σ|a_ij·y_i|), over all rows, or less
    /// than the `dualProofDropRatio` of the row's largest term, which `cleaned` would drop.
    /// The term is paid for at a value it does not pass, and ρ falls by as much:
    /// 1. **At the bound the rows imply** (`CompiledLP.impliedColumnBounds`), where the column
    ///    has none of its own on that side. These are bounds of the whole problem, from its
    ///    rows and column bounds and from no cutoff and no node: they hold at every point of
    ///    `lp`, so the row still holds wherever the pool is read
    ///    (`verification/lean/CutoffRowRounding.lean`, `K1_implied`; a bound of a node is not
    ///    one, `K1_a_bound_of_a_node_is_not_one`). They are made at the default tolerances: in a
    ///    search with a wider `feasibility` a point can pass one by the difference, and what that
    ///    adds is multiplied by the rounding d_j.
    /// 2. **At the bound the cutoff implies**, where the rows imply none, or one that lies beyond
    ///    `dualProofCancelledReach` and farther out than this one. Of a point worth at most U each
    ///    c_j·x_j is at most U less the least values of the other costs' terms, so a cost
    ///    c_j ≠ 0 bounds x_j on one side when every cost has a least value (`K2_term`,
    ///    `K2_drop_one`). U is not known here and falls later, so what the columns cost is
    ///    stored as a share Θ of it, `cutoffShare`: the largest weight·1/|c_j| over them and
    ///    not the sum, for they share one objective (`K3_share`, `K4_stored_row`; a payment
    ///    fixed at the cutoff of the day is wrong, `K4_a_payment_of_an_older_cutoff_cuts_a_point`).
    /// 3. **A term that neither pays for stays**, and `cleaned` refuses the row: that of a column
    ///    without an implied bound when it has no cost (`K2_cost_zero_gets_nothing`), or when a
    ///    cost of the problem has no least value (`K2_needs_every_least_value`), as in blend and
    ///    share2b of netlib, which keep no row. A term above the measure stays too: it says
    ///    something, and is not taken out on a guess.
    ///
    /// A term of rounding on a side that has its bound leaves at that bound when `cleaned`
    /// would keep it: beside costs of 1e6 it is 1e-10 and more, and the row would be refused
    /// for the span of its terms. A row of nothing but rounding keeps such terms.
    ///
    /// **The reach of a column whose terms cancel** is the larger absolute value of its bounds.
    /// A column that lacks one has the implied ones. Where they leave it beyond
    /// `dualProofCancelledReach`, it is paid for at the bound the cutoff implies, as under 2,
    /// unless that costs the row more than `dualProofAffordablePayment` of its constant and more
    /// than `dualProofCancelledReach` would. What is left, and a column that has both its bounds,
    /// is paid for up to `dualProofCancelledReach`.
    ///
    /// **The points the row keeps**, cleaned (`cleaned`) and read through
    /// `LinearPropagator.tightenExtra`: every point that `IncumbentRule.admits` with the
    /// tolerance `feasibility` and whose objective, as `internalObjective` computes it, is at
    /// most the cutoff the row is read at; in a column paid for up to `dualProofCancelledReach`
    /// and with a bound beyond it or none, for values up to it in absolute value.
    ///
    /// O(nonzeros + m + n).
    static func fromCutoff(
        y: [Double], reducedCosts: [Double], lp: CompiledLP, feasibility: Double = Tolerances.default.primalFeasibility
    ) -> DualProofRow? {
        let (n, m) = (lp.n, lp.m)
        guard y.count == m else { return nil }
        var used = y
        var constant = CompensatedSum()
        constant.add(lp.c0)
        for i in 0..<m where y[i] != 0 {
            guard y[i].isFinite else { return nil }
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            guard bound.isFinite else {
                used[i] = 0
                continue
            }
            constant.addProduct(y[i], bound)
        }
        guard constant.value.isFinite else { return nil }

        let roundoff = BranchAndBoundConstants.roundoff
        let misses = misses(ofRowsIn: used, lp: lp, feasibility: Swift.max(0, feasibility))
        var allowance = 0.0
        func allow(_ amount: Double) { allowance = (allowance + amount.nextUp).nextUp }
        for i in 0..<m where misses[i].fixed > 0 { allow(Swift.abs(used[i]) * misses[i].fixed) }
        if lp.c0 != 0 { allow(2 * roundoff * Swift.abs(lp.c0)) }
        // The rounding of the objective's sum beyond the 2·roundoff a column is charged anyway.
        let excess = Swift.max(0, Double(n + 2) * Double.ulpOfOne - 2 * roundoff)

        var columns: [Int32] = []
        var coefficients: [Double] = []
        var noted: [NotedColumn] = []
        for j in 0..<n {
            var sum = CompensatedSum()
            sum.add(lp.c[j])
            // |c_j| + Σ |a_ij·y_i|: over the rows whose miss grows with their terms, and over all.
            var size = Swift.abs(lp.c[j])
            var whole = size
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                sum.addProduct(-lp.a.values[p], used[i])
                let term = Swift.abs(lp.a.values[p] * used[i])
                whole += term
                if misses[i].growsWithTerms { size += term }
            }
            let coefficient = sum.value
            guard coefficient.isFinite else { return nil }
            if coefficient != 0 {
                columns.append(Int32(j))
                coefficients.append(coefficient)
            }
            let cancelled = size - Swift.abs(coefficient)
            // Noted for `payForRounding`: the term where it is nothing but rounding, and a column
            // that lacks a bound, whose reach is not known here.
            let isRounding =
                Swift.abs(coefficient) <= BranchAndBoundConstants.dualProofRoundingUnits * Double.ulpOfOne * whole
            let isOpen = !(lp.xl[j].isFinite && lp.xu[j].isFinite)
            if isOpen || (isRounding && coefficient != 0) {
                noted.append(
                    NotedColumn(
                        column: j, term: coefficient != 0 ? columns.count - 1 : nil, isRounding: isRounding,
                        weight: isOpen ? 2 * roundoff * Swift.max(0, cancelled) + excess * Swift.abs(lp.c[j]) : 0))
            }
            guard !isOpen, cancelled > 0 || (excess > 0 && lp.c[j] != 0) else { continue }
            let reach = Swift.min(
                Swift.max(Swift.abs(lp.xl[j]), Swift.abs(lp.xu[j])), BranchAndBoundConstants.dualProofCancelledReach)
            if cancelled > 0 { allow(cancelled * (2 * roundoff * reach)) }
            if excess > 0 { allow(excess * Swift.abs(lp.c[j]) * reach) }
        }
        var row = DualProofRow(
            columns: columns, coefficients: coefficients, constant: constant.value, usesCutoff: true, lastActive: 0,
            allowance: allowance)
        if !noted.isEmpty { row.payForRounding(noted, lp: lp, feasibility: Swift.max(0, feasibility)) }
        guard row.constant.isFinite, row.allowance.isFinite, row.cutoffShare.isFinite else { return nil }
        return row
    }

    /// A column that `fromCutoff` leaves to `payForRounding`: one that lacks a bound, or whose
    /// term is nothing but rounding.
    private struct NotedColumn {
        var column: Int
        /// Where its term stands in the row; `nil` for a column that is not in it.
        var term: Int?
        /// Whether the term is within the rounding of what it is a sum of.
        var isRounding: Bool
        /// Of a column that lacks a bound: what an admitted point may miss the row by for each
        /// unit of |x_j|. 0 for any other, which has been paid for.
        var weight: Double
    }

    /// The end of `fromCutoff`: takes out the terms that are nothing but rounding, and pays for
    /// them and for the reach of the columns that lack a bound. What is done and what it stands
    /// on is said there. O(n + noted).
    private mutating func payForRounding(_ noted: [NotedColumn], lp: CompiledLP, feasibility: Double) {
        let roundoff = BranchAndBoundConstants.roundoff
        let farthest = BranchAndBoundConstants.dualProofCancelledReach
        let lacksBound = noted.contains { !(lp.xl[$0.column].isFinite && lp.xu[$0.column].isFinite) }
        // Bounds of every point of `lp`: its own, and those its rows imply, which are no wider.
        let implied = lacksBound ? lp.impliedColumnBounds : nil
        func lower(_ j: Int) -> Double { Swift.max(lp.xl[j], implied?.lower[j] ?? -Double.infinity) }
        func upper(_ j: Int) -> Double { Swift.min(lp.xu[j], implied?.upper[j] ?? Double.infinity) }
        // The end at which c_j·x_j is least, as far out as an admitted point may lie; for c_j ≠ 0.
        func end(_ j: Int) -> Double {
            let bound = lp.c[j] > 0 ? lower(j) : upper(j)
            let room = feasibility + roundoff * Swift.abs(bound)
            return lp.c[j] > 0 ? (bound - room).nextDown : (bound + room).nextUp
        }
        // c0 + Σ min c_k·x_k; −∞ where a cost has no least value.
        let floor = lacksBound ? Self.leastObjective(of: lp, at: end) : -Double.infinity
        // The largest |x_j| of a point worth at most ρ; +∞ where the cutoff does not bound x_j.
        let rho = constant
        func reachOfTheCutoff(_ j: Int) -> Double {
            guard lp.c[j] != 0, floor.isFinite else { return Double.infinity }
            return Swift.abs(end(j)) + Swift.max(0, rho - floor) / Swift.abs(lp.c[j])
        }

        let small = BranchAndBoundConstants.dualProofDropRatio * coefficients.reduce(0) { Swift.max($0, Swift.abs($1)) }
        let affordable = BranchAndBoundConstants.dualProofAffordablePayment * (1 + Swift.abs(rho))
        let saysMore = noted.reduce(0) { $0 + ($1.term != nil && $1.isRounding ? 1 : 0) } < columns.count
        var paid = 0.0
        func pay(_ amount: Double) { paid = (paid + amount.nextUp).nextUp }
        var share = 0.0
        for entry in noted {
            let j = entry.column
            // What the column costs for each unit of |x_j|, where the cutoff bounds it.
            var weight = 0.0
            if let t = entry.term {
                let d = coefficients[t]
                let hasBound = (d > 0 ? lp.xl[j] : lp.xu[j]).isFinite
                let bound = d > 0 ? lower(j) : upper(j)
                let isSmall = Swift.abs(d) < small
                // Where the column has its bound, `cleaned` drops the small ones.
                if hasBound ? entry.isRounding && !isSmall && saysMore : entry.isRounding || isSmall {
                    let reach = Swift.abs(bound) <= farthest ? Double.infinity : reachOfTheCutoff(j)
                    if reach < Swift.abs(bound), !hasBound {
                        weight = Swift.abs(d) * (1 + 8 * roundoff)
                        coefficients[t] = 0
                    } else if bound.isFinite {
                        // d·x_j ≥ d·bound, so ρ + d·bound with the term gone.
                        constant = Cut.loweredBound(constant, dropping: -d, at: bound)
                        pay(Swift.abs(d) * (feasibility + 8 * roundoff * Swift.abs(bound)))
                        coefficients[t] = 0
                    }
                }
            }
            if entry.weight > 0 {
                let reach = Swift.max(Swift.abs(lower(j)), Swift.abs(upper(j)))
                let cost = 2 * entry.weight * reachOfTheCutoff(j)
                if reach > farthest, cost <= Swift.max(affordable, entry.weight * farthest) {
                    weight += entry.weight
                } else {
                    pay(entry.weight * Swift.min(reach, farthest))
                }
            }
            if weight > 0 {
                share = Swift.max(share, (weight / Swift.abs(lp.c[j])).nextUp)
                pay(weight * Swift.abs(end(j)))
            }
        }
        if share > 0 {
            // Twice the share: for the rounding of the operations here and of the objective.
            cutoffShare = 2 * share
            pay(cutoffShare * Swift.max(0, -floor))
        }
        if paid > 0 { allowance = (allowance + paid).nextUp }
        let kept = columns.indices.filter { coefficients[$0] != 0 }
        guard kept.count < columns.count else { return }
        columns = kept.map { columns[$0] }
        coefficients = kept.map { coefficients[$0] }
    }

    /// c0 + Σ c_k·end(k) over the columns with a cost, less twice what the search's plain sum of
    /// an objective can be off by at values of that size: at most the objective of every point
    /// whose c_k·x_k are at least those. −∞ where an end is not finite. O(n).
    private static func leastObjective(of lp: CompiledLP, at end: (Int) -> Double) -> Double {
        var (sum, size) = (CompensatedSum(), Swift.abs(lp.c0))
        sum.add(lp.c0)
        for k in 0..<lp.n where lp.c[k] != 0 {
            let value = end(k)
            guard value.isFinite else { return -Double.infinity }
            sum.addProduct(lp.c[k], value)
            size += Swift.abs(lp.c[k] * value)
        }
        let least = sum.value - 2 * Double(lp.n + 2) * Double.ulpOfOne * size
        return least.isFinite ? least.nextDown : -Double.infinity
    }

    /// The row as the propagation reads rows, `Σ coefficients[t]·x[columns[t]] ≥ constant`
    /// (row TRE-03.1). A row that reads the cutoff, `d·x ≤ U − ρ`, is `(−d)·x ≥ ρ − U` at
    /// `cutoff` = U (`verification/lean/DualProofs.lean`, `R6d_at_least_form`,
    /// `R6d_same_test`): it holds at the points of the rows whose objective is at most U
    /// (`R6a_row_at_any_cutoff`), so U has to be a cutoff of the search, the current one or an
    /// older one. With a `cutoffShare` Θ the constant is ρ − (1 + Θ)·U
    /// (`verification/lean/CutoffRowRounding.lean`, `K4_read_at_any_cutoff`). It is rounded
    /// downward; with `+∞` for U it is `−∞` and the row says nothing. A row that does not read
    /// the cutoff is returned as it is. O(terms).
    func atLeastForm(cutoff: Double) -> (columns: [Int32], coefficients: [Double], constant: Double) {
        guard usesCutoff else { return (columns, coefficients, constant) }
        var least = (constant - cutoff).nextDown
        if cutoffShare != 0 { least = (least - (cutoffShare * cutoff).nextUp).nextDown }
        return (columns, coefficients.map { -$0 }, least)
    }

    /// What a point that `IncumbentRule.admits` may miss each row of `lp` by, on the side its
    /// multiplier in `used` leans on: `fixed`, and where `growsWithTerms` also 2·`roundoff`
    /// times the size Σ|a_ij·x_j| of the row's terms at the point. (0, false) for a multiplier
    /// of 0.
    ///
    /// - **Any row:** the rule's own number, τ·u + `roundoff`·Σ|a_ij·x_j| with τ =
    ///   `feasibility` and u the smaller of 1 and the row's largest coefficient; the second
    ///   `roundoff` is for the rounding of the rule's sums, (terms + 3)·2⁻⁵³ of the same size,
    ///   which is less for a row of up to 2·10⁴ terms.
    /// - **A row of whole multiples:** every column integer and every coefficient a whole
    ///   multiple of one number g. The rule asks for whole values, so the activity is a
    ///   multiple of g (`IntegerRows.lean`, `R1_multiple`), and of the multiples of g within
    ///   the rule's number the one farthest outside the bound says what can be missed
    ///   (`RowTolerance.lean`, `T9_row_lower`, `T9_row_upper`). That is 0 where the next multiple
    ///   lies farther out, as with whole coefficients and a whole bound: the rows of most pure
    ///   integer models lose nothing of their strength. It is 5e-8 for x ≥ 3.00000005
    ///   (`T9_a_whole_row_can_be_missed`). The size of the terms is taken at the bounds of the
    ///   columns; with a column without a bound the row is under the first point.
    ///
    /// g is Euclid's on the doubles themselves, exact because the remainder of two doubles is.
    /// One below τ in the row's unit would spare less than itself and is not looked for.
    /// O(nonzeros + n) and at most some hundred remainders more for a row.
    private static func misses(
        ofRowsIn used: [Double], lp: CompiledLP, feasibility tau: Double
    ) -> [(fixed: Double, growsWithTerms: Bool)] {
        let roundoff = BranchAndBoundConstants.roundoff
        let isInteger = lp.integerMask()
        // Of each row: its largest coefficient, g (NaN: none), Σ |a_ij|·max(|xl_j|, |xu_j|).
        var largest = [Double](repeating: 0, count: lp.m)
        var step = [Double](repeating: 0, count: lp.m)
        var size = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            let reach = Swift.max(Swift.abs(lp.xl[j]), Swift.abs(lp.xu[j]))
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let (i, a) = (Int(lp.a.rowIndex[p]), Swift.abs(lp.a.values[p]))
                guard used[i] != 0, a > 0 else { continue }
                largest[i] = Swift.max(largest[i], a)
                guard isInteger[j], !step[i].isNaN else {
                    step[i] = .nan
                    continue
                }
                step[i] = commonStep(a, step[i], atLeast: tau * Swift.min(1, a))
                size[i] += a * reach
            }
        }
        return (0..<lp.m).map { i in
            guard used[i] != 0 else { return (0, false) }
            let fixed = tau * (largest[i] > 0 ? Swift.min(1, largest[i]) : 1)
            let most = (fixed + 2 * roundoff * size[i]).nextUp
            guard step[i] > 0, most.isFinite else { return (fixed, true) }
            // `least ≤ a·x`: the row, or its mirror image for a negative multiplier.
            let least = used[i] > 0 ? lp.rl[i] : -lp.ru[i]
            let count = ((least - most).nextDown / step[i]).nextDown.rounded(.up)
            let miss = least.addingProduct(-step[i], count)
            return miss <= fixed ? (miss > 0 ? miss.nextUp : 0, false) : (fixed, true)
        }
    }

    /// The largest number of which `a` > 0 and `b` ≥ 0 are both whole multiples, by Euclid,
    /// exactly; NaN when it is below `floor`.
    private static func commonStep(_ a: Double, _ b: Double, atLeast floor: Double) -> Double {
        var (a, b) = (a, b)
        while b > 0 {
            (a, b) = (b, a.truncatingRemainder(dividingBy: b))
            if b > 0, b < floor { return .nan }
        }
        return a
    }

    /// The row made fit for the pool, or `nil` when it is not kept (§8.9; row TRE-02.3). `n` is
    /// the number of structural columns of the search problem; `globalLower` and `globalUpper`
    /// hold one bound for each of them.
    ///
    /// 1. **Small terms leave** (the rule of row CUT-03.4). A coefficient below
    ///    `dualProofDropRatio` (1e-12) of the row's largest in absolute value is dropped, and
    ///    the constant falls by the largest value the term takes: `a·globalUpper[j]` for a
    ///    positive `a`, `a·globalLower[j]` for a negative one. The row without the term then
    ///    holds wherever the row held and the bound holds (`DualProofs.lean`, `R4a_drop`).
    ///    Without that bound there is no such value and the result is `nil`
    ///    (`R4d_missing_bound`); the other end is not read, and with it the row would be wrong
    ///    (`R4c_wrong_end`). The move is rounded downward (`Cut.loweredBound`). A stored zero is
    ///    no term and leaves without a bound being read.
    /// 2. **Wide or dense rows are refused.** `nil` when more than
    ///    max(`dualProofSupportFloor`, n / `dualProofSupportDivisor`) = max(50, n/5) terms are
    ///    left, or when the largest coefficient left is more than `dualProofMaximumSpan` (1e8)
    ///    times the smallest: both a judgement on what a propagation is given, not a matter
    ///    of validity (`R8_any_subset`: a row that is not kept loses nothing).
    /// 3. **The constant falls**, which keeps the row valid (`R4b_relaxation`): first by
    ///    `allowance`, for the points that satisfy the rows only within their tolerances; then,
    ///    after the drops, by the larger of
    ///    - `dualProofRelaxation`·(1 + |constant|) = 1e-9·(1 + |constant|), far above the
    ///      rounding of the constant, and
    ///    - what the coefficients' rounding can move the row by, which the constant does not
    ///      bound where large terms cancel (`RowTolerance.lean`,
    ///      `T5_the_constant_does_not_bound_it`): `dualProofCoefficientRounding`·Σ|a|·M over the
    ///      terms kept, M the larger absolute value of the column's two bounds
    ///      (`T5_relative`). Up to M = 1/`roundoff` = 4.5e11 only, so that a very large bound does
    ///      not cost the row its strength, and nothing for a column without one: where the
    ///      row is read the term is given more than its rounding, at the bound read there
    ///      (`T8_kept`). To it comes, for a term dropped at the bound b, 8·`roundoff`·|a·b|,
    ///      twice what the rows and the column allow for the size of the term and more
    ///      (`T8_dropped`; the feasibility tolerance of its column, 1e-12 of the row's largest
    ///      coefficient or less, is left to the one the propagation gives every row).
    ///
    ///    The larger of the two and not both: each is at least twice what it is there for
    ///    (`T6_larger_pays_for_both`).
    ///
    /// `nil` also for a row that has a number that is not finite, for a row without a term
    /// and for bounds that do not reach a dropped column. `usesCutoff` and `lastActive` pass
    /// through; `allowance` is 0, it is in the constant.
    ///
    /// **Which bounds.** The result holds at the points at which the row held **and** the
    /// bounds read in step 1 hold. For a row of a ray, which holds at every feasible point
    /// (`usesCutoff == false`), they have to be bounds of every feasible point: the search
    /// problem's own, or tightened ones that were derived without the cutoff. A bound that
    /// holds only for points better than the incumbent gives a row that can fail at a
    /// feasible point, the incumbent itself among them (`R4e_cutoff_bound_breaks_enumeration`).
    ///
    /// **A row that reads the cutoff** (`usesCutoff`, row TRE-03.1), `d·x ≤ U − ρ`, is cleaned
    /// as the row `(−d)·x ≥ ρ − U` that it is, whatever U: a small term leaves at the least
    /// value `d_j·x_j` takes, which is the other end than above, and ρ falls by everything the
    /// constant falls by above; the relaxation is taken of ρ, once, and not again when the
    /// cutoff falls (`R7_cleaned_point`, `R7a_later_cutoff`, `R7b_relaxations`). The bounds
    /// read have to hold at every point the row is to keep: those of the search problem, or
    /// ones valid for every point with an objective of at most the cutoffs to come; a bound
    /// valid only strictly below a cutoff is not one (`R7_strict_box_fails_at_the_cutoff`).
    /// `cutoffShare` passes through: it moves the constant and no term. A row of `fromCutoff`
    /// comes without the terms of rounding whose bound is missing, as far as they could be paid
    /// for there; one that is left ends here, as in any row (`R4d_missing_bound`).
    ///
    /// **Not kept.** The cleaned row is weaker than the row: it may no longer be violated on
    /// the box of the node whose ray it came from (`R4g_cleaned_row_may_not_close`).
    func cleaned(globalLower: [Double], globalUpper: [Double], n: Int) -> DualProofRow? {
        if usesCutoff {
            // d·x ≤ U − ρ is (−d)·x ≥ ρ − U, whatever U: cleaned as that row, without U.
            var mirrored = self
            mirrored.usesCutoff = false
            for t in mirrored.coefficients.indices { mirrored.coefficients[t] = -mirrored.coefficients[t] }
            guard var kept = mirrored.cleaned(globalLower: globalLower, globalUpper: globalUpper, n: n) else { return nil }
            for t in kept.coefficients.indices { kept.coefficients[t] = -kept.coefficients[t] }
            kept.usesCutoff = true
            kept.cutoffShare = cutoffShare
            return kept
        }
        guard constant.isFinite, columns.count == coefficients.count else { return nil }
        var largest = 0.0
        for a in coefficients {
            guard a.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(a))
        }
        guard largest > 0 else { return nil }
        let floor = BranchAndBoundConstants.dualProofDropRatio * largest

        let roundoff = BranchAndBoundConstants.roundoff
        var kept = DualProofRow(
            columns: [], coefficients: [], constant: constant, usesCutoff: usesCutoff, lastActive: lastActive)
        if allowance != 0 { kept.constant = (constant - allowance).nextDown }
        var smallest = largest
        var rounding = 0.0
        for t in columns.indices {
            let a = coefficients[t]
            if a == 0 { continue }
            let j = Int(columns[t])
            let hasBounds = j >= 0 && j < globalLower.count && j < globalUpper.count
            if Swift.abs(a) >= floor {
                kept.columns.append(columns[t])
                kept.coefficients.append(a)
                smallest = Swift.min(smallest, Swift.abs(a))
                let reach = hasBounds ? Swift.max(Swift.abs(globalLower[j]), Swift.abs(globalUpper[j])) : Double.infinity
                if reach.isFinite {
                    rounding +=
                        BranchAndBoundConstants.dualProofCoefficientRounding * Swift.abs(a) * Swift.min(reach, 1 / roundoff)
                }
                continue
            }
            guard hasBounds else { return nil }
            let bound = a > 0 ? globalUpper[j] : globalLower[j]
            guard bound.isFinite else { return nil }
            kept.constant = Cut.loweredBound(kept.constant, dropping: a, at: bound)
            rounding += 8 * roundoff * Swift.abs(a * bound)
        }
        guard kept.constant.isFinite else { return nil }
        let support = Swift.max(
            BranchAndBoundConstants.dualProofSupportFloor, n / BranchAndBoundConstants.dualProofSupportDivisor)
        guard kept.columns.count <= support else { return nil }
        guard largest <= BranchAndBoundConstants.dualProofMaximumSpan * smallest else { return nil }
        kept.constant -= Swift.max(
            BranchAndBoundConstants.dualProofRelaxation * (1 + Swift.abs(kept.constant)), rounding)
        guard kept.constant.isFinite else { return nil }
        return kept
    }

    /// Whether the row, read at `cutoff`, has no point in the box `lower ≤ x ≤ upper` (row
    /// TRE-03.3). For a row that reads the cutoff: the least value of `Σ coefficients·x` over
    /// the box is above `(1 + cutoffShare)·cutoff − constant` (`verification/lean/DualProofs.lean`,
    /// `R6c_kept_rule`). For any other row: the largest activity is below `constant`, and the
    /// cutoff is not read. Plain sums in doubles and no tolerance: this decides which rows are
    /// worth keeping, which is no matter of validity (`R8_any_subset`). False where a term
    /// has no bound on the side that is read, and for a cutoff of `+∞`.
    func excludes(lower: [Double], upper: [Double], cutoff: Double) -> Bool {
        guard usesCutoff else { return largestActivity(lower: lower, upper: upper) < constant }
        var least = 0.0
        for t in columns.indices {
            let a = coefficients[t]
            least += a * (a > 0 ? lower[Int(columns[t])] : upper[Int(columns[t])])
        }
        return least > cutoff - constant + (cutoffShare != 0 ? cutoffShare * cutoff : 0)
    }

    /// `Σ coefficients[t]·x[columns[t]]` at `x`, one value for each structural column. A row
    /// that does not read the cutoff holds at `x` when this is at least `constant`; one that
    /// does holds, at the cutoff U, when this is at most `(1 + cutoffShare)·U − constant`. A
    /// plain sum in doubles.
    func activity(at x: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices { total += coefficients[t] * x[Int(columns[t])] }
        return total
    }

    /// The largest activity over the box `lower ≤ x ≤ upper`: each term at the upper bound of
    /// its column for a positive coefficient and at the lower bound for a negative one. A
    /// plain sum in doubles, `+∞` where a term has no bound on that side. A box on which it
    /// is below `constant` holds no point of a row that does not read the cutoff; of one that
    /// does it says nothing by itself (`excludes(lower:upper:cutoff:)` takes the least one).
    func largestActivity(lower: [Double], upper: [Double]) -> Double {
        var total = 0.0
        for t in columns.indices {
            let a = coefficients[t]
            total += a * (a > 0 ? upper[Int(columns[t])] : lower[Int(columns[t])])
        }
        return total
    }
}

/// The dual-proof rows of one search (specification v0.2 §8.9; row TRE-02.4). A struct: the
/// `SearchTree` actor owns the one of its search, and a worker reads a copy.
struct DualProofPool: Sendable {
    /// The pool holds at most this many rows.
    let capacity: Int
    /// The rows, in slots. A row keeps its slot until a row before it leaves by `age(now:)`.
    private(set) var rows: [DualProofRow] = []
    /// How many times the set of rows has changed: one for every row taken and one for every
    /// `age(now:)` that removed a row. A mark of `markActive(ids:node:at:)` does not count, so
    /// that a worker's copy stays current while the rows are the same.
    private(set) var version = 0
    /// `ids[k]` names the row in slot `k`: the value of `version` when the row was taken,
    /// which no other row of this pool ever has. A worker says by these which rows of its
    /// copy were of use, and the pool finds them wherever they are by then, or not at all.
    private(set) var ids: [Int] = []
    /// `uses[k]`: when the row in slot `k` was last of use, on the clock of whoever owns the
    /// pool. A search counts the nodes it has handed out. The id of a node is no clock: it says
    /// when the node was made, and one made early can be handed out last. Where no clock is
    /// given, the id is all there is and stands for it.
    private(set) var uses: [Int] = []

    init(capacity: Int = BranchAndBoundConstants.dualProofPoolCapacity) {
        self.capacity = capacity
    }

    /// `DualProofPool.idleLimit`: the nodes after which an idle row leaves (§8.9; `age(now:)`).
    static let idleLimit = BranchAndBoundConstants.dualProofIdleLimit

    /// Adds `row`, found at node `node`, and returns whether the pool took it.
    ///
    /// - **Refused**, with nothing changed (not `version`, not the stored row's
    ///   `lastActive`): a row equal to a stored one (`equal`), a row with a number that is
    ///   not finite or with other than one coefficient for each column, and any row in a pool
    ///   without capacity.
    /// - **Taken**: the row is stored with `lastActive = node`, the node that found it, as of
    ///   use at `clock` (`uses`). In a pool that holds `capacity` rows it takes the slot of the
    ///   row that has been idle longest, the one with the smallest entry of `uses` (of several,
    ///   the lowest slot); every other row keeps its slot. `version` rises by one.
    ///
    /// The pool does not ask whether a row is valid. Refusing or dropping a row loses
    /// nothing a search may rely on (`verification/lean/DualProofs.lean`, `R8_any_subset`).
    /// O(rows · terms) for the comparison.
    @discardableResult
    mutating func add(_ row: DualProofRow, node: Int, at clock: Int? = nil) -> Bool {
        guard capacity > 0, row.columns.count == row.coefficients.count, row.constant.isFinite,
              row.coefficients.allSatisfy(\.isFinite)
        else { return false }
        if rows.contains(where: { Self.equal($0, row) }) { return false }
        var stored = row
        stored.lastActive = node
        version += 1
        if rows.count < capacity {
            rows.append(stored)
            ids.append(version)
            uses.append(clock ?? node)
        } else {
            var slot = 0
            for k in uses.indices where uses[k] < uses[slot] { slot = k }
            rows[slot] = stored
            ids[slot] = version
            uses[slot] = clock ?? node
        }
        return true
    }

    /// Writes `node` as `lastActive` of the rows named by `active` (`ids`), the rows that
    /// closed node `node` or tightened a bound at it (row TRE-02.7), and `clock` as the time of
    /// it (`uses`). A row that has left the pool since is skipped, and so is one that was of
    /// use later than `clock`. Without a clock the mark is made now: at `node`, or at the latest
    /// use in the pool where that is later. `version` stays. O(active · rows).
    mutating func markActive(ids active: [Int], node: Int, at clock: Int? = nil) {
        let now = clock ?? Swift.max(node, uses.max() ?? node)
        for id in active {
            guard let slot = ids.firstIndex(of: id), uses[slot] <= now else { continue }
            uses[slot] = now
            rows[slot].lastActive = node
        }
    }

    /// Lets the idle rows go (§8.9; row TRE-03.5): every row that was last of use `idleLimit`
    /// or more before `clock` is removed (`uses`), `clock` being how many nodes the tree has
    /// handed out. A row that closed a node or moved a bound less than `idleLimit` nodes ago
    /// stays (`markActive(ids:node:at:)`), whatever the ids of the nodes are. The rows that stay
    /// keep their order and their ids and move to the lowest slots. `version` rises by one when
    /// a row left, so that a worker's copy follows, and stays otherwise. A row that leaves takes
    /// nothing a search may rely on with it (`verification/lean/DualProofs.lean`,
    /// `R8_any_subset`). O(rows).
    mutating func age(now clock: Int) {
        var kept = 0
        for slot in rows.indices where clock - uses[slot] < Self.idleLimit {
            if kept != slot {
                rows[kept] = rows[slot]
                ids[kept] = ids[slot]
                uses[kept] = uses[slot]
            }
            kept += 1
        }
        guard kept < rows.count else { return }
        rows.removeSubrange(kept...)
        ids.removeSubrange(kept...)
        uses.removeSubrange(kept...)
        version += 1
    }

    /// Whether `a` and `b` are one row for the pool: the same `usesCutoff`, the same columns,
    /// and, each row divided by its largest coefficient in absolute value, coefficients that
    /// differ by at most `dualProofDuplicateTolerance` (1e-9) and constants that differ by at
    /// most that times the larger of 1 and their sizes. A row times a positive factor is the
    /// same set of points and the same row here; the mirrored row is another. Two rows that
    /// read the cutoff are divided by one number, the larger of their largest coefficients:
    /// a multiple of such a row is another row, since the cutoff is not multiplied.
    /// `lastActive` is not compared, nor is `cutoffShare`: of two rows that differ in it alone
    /// the pool keeps the one it has. Rows without a term are one row when their constants are
    /// equal.
    static func equal(_ a: DualProofRow, _ b: DualProofRow) -> Bool {
        guard a.usesCutoff == b.usesCutoff, a.columns == b.columns, a.coefficients.count == b.coefficients.count
        else { return false }
        func scale(_ row: DualProofRow) -> Double {
            row.coefficients.reduce(0) { Swift.max($0, Swift.abs($1)) }
        }
        var (sa, sb) = (scale(a), scale(b))
        guard sa > 0, sb > 0 else { return sa == sb && a.constant == b.constant }
        // A row that reads the cutoff is not the row of its multiples: twice d·x ≤ U − ρ is
        // 2d·x ≤ 2U − 2ρ, and 2d·x ≤ U − 2ρ is another row. Two of them are compared as they
        // stand, on one scale.
        if a.usesCutoff { (sa, sb) = (Swift.max(sa, sb), Swift.max(sa, sb)) }
        let tolerance = BranchAndBoundConstants.dualProofDuplicateTolerance
        for t in a.coefficients.indices {
            guard Swift.abs(a.coefficients[t] / sa - b.coefficients[t] / sb) <= tolerance else { return false }
        }
        let (ca, cb) = (a.constant / sa, b.constant / sb)
        return Swift.abs(ca - cb) <= tolerance * Swift.max(1, Swift.abs(ca), Swift.abs(cb))
    }
}
