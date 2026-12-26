// The knapsack row of a problem row (specification v0.2 §6.6, CUT-08): one side of a row
// written `Σ w_j·x̂_j ≤ capacity` over binary columns with every weight above 0; and, below
// it, the steps that take a cover cut from it (CUT-09). Nothing here chooses among cuts or
// is called from the search.

import ZTronLPCore
import ZTronLPNumerics

/// One side of a problem row as a knapsack row `Σ w_j·x̂_j ≤ capacity` (§6.6), as
/// `KnapsackCoverCuts.knapsackRow(row:upperSide:lp:bounds:integer:)` returns it.
///
/// - Every item is a binary column of the problem with a weight above 0. `x̂_j` is `x_j`,
///   or `1 − x_j` where `complemented` is set (a binary too: `K4_complement_binary` of
///   `verification/lean/KnapsackRow.lean`).
/// - No column is there twice, and the items are in ascending order of `column`: the order
///   of the row's entries in the matrix. Among items that tie, the first is the lower column.
/// - `capacity` is finite and at least 0, and the weights sum to more than it.
///
/// **Validity.** A row of `knapsackRow` holds at the points that satisfy the problem row
/// exactly (K1 to K3 of `verification/lean/KnapsackRow.lean`). A row of
/// `admittedKnapsackRow` has the same items and a larger capacity, `K`, and holds at every
/// point that the search (`IncumbentRule.admits`) or the oracle of the tests
/// (`IntegerEnumeration.feasiblePoints`) admits, their tests computed in doubles as they are
/// (`T10e_both`, then `T9a_row_holds` of `verification/lean/KnapsackTolerance.lean`): the
/// one the cover cuts are taken from.
struct KnapsackRow: Sendable {
    /// The items: the column, its weight (above 0: the magnitude of the stored coefficient,
    /// exactly), and whether the item is the column's complement `1 − x_j`.
    var items: [(column: Int32, weight: Double, complemented: Bool)]
    /// The right-hand side, rounded upward where it was computed.
    var capacity: Double
}

/// From a problem row to the knapsack row its cover cuts are taken from (§6.6).
///
/// **Validity.** As in `GomoryCuts`: what is returned holds at every point the problem row
/// and the bounds admit, or nothing is returned. `nil` is always valid.
enum KnapsackCoverCuts {
    /// One side of row i of `lp` as a knapsack row, or `nil` where it gives none.
    ///
    /// **The side.** `upperSide`: `Σ a_j·x_j ≤ ru_i`, taken as it is. Otherwise
    /// `rl_i ≤ Σ a_j·x_j`, negated: `Σ (−a_j)·x_j ≤ −rl_i` (`K2_lower_side_negated` of
    /// `verification/lean/KnapsackRow.lean`); below, `a_j` is the coefficient of the side
    /// taken, the negated one for the lower side. Both negations are exact. A ranged row
    /// and an equality row give one knapsack row per side, by two calls.
    ///
    /// **The columns**, in the order of the row's entries in the matrix (ascending column):
    /// - a stored entry that is exactly 0, of either sign, is no item and needs no bound: its
    ///   column is not looked at;
    /// - a **binary** column, which is an integer column (`integer`) whose bounds (`bounds`)
    ///   are exactly 0 and 1: with `a_j > 0` the item `(j, a_j, false)`; with `a_j < 0` the
    ///   item `(j, −a_j, true)` on `1 − x_j`, and `a_j` taken off the capacity (§6.6:
    ///   `x → 1 − x̄`; an identity, `(−a)·(1 − x) = a·x − a`);
    /// - **every other column** (a continuous one, an integer column with other bounds, a
    ///   binary that the bounds handed in have fixed) is replaced by the bound that weakens
    ///   the row: `a_j·l_j` off the capacity for `a_j > 0`, `a_j·u_j` for `a_j < 0`. Not the
    ///   other bound: `K8_other_bound_fails`.
    ///
    /// **Validity.** At every point that satisfies the side of the row exactly and has each
    /// substituted column within the bound used, `Σ w_j·x̂_j ≤ capacity` holds
    /// (`K1_upper_side` for the upper side, `K2_lower_side_knapsack` for the lower). Not at
    /// every point the solver admits: `0.8x + 1.1y ≤ 1.9` gives the capacity 1.9 on the
    /// stored doubles, whose weights exceed it by 2⁻⁵², and (1, 1) is admitted (`T6_examples`
    /// of `verification/lean/KnapsackTolerance.lean`). The row of the admitted points is
    /// `admittedKnapsackRow`, and the cover cuts are taken from that one. The
    /// proof uses neither the bounds of the binaries nor their being integers. The weights
    /// are stored entries or their negations, exact. The capacity is a sum of products,
    /// every product (`productUpward`) and every sum (`Tableau.sumUpward`) rounded upward:
    /// it is never below the exact one, and a larger capacity is a weaker row
    /// (`K3_larger_capacity`). It is never rounded to nearest.
    ///
    /// **`nil`**, each a row without a knapsack, not an error:
    /// - the side has no bound, or is a NaN;
    /// - a stored coefficient that is not 0 is infinite or a NaN, or a bound of its column
    ///   is a NaN (either bound, read or not);
    /// - a column to be substituted has no finite bound on the side that weakens the row;
    /// - the capacity is not finite;
    /// - no binary is left;
    /// - the capacity is below 0: no point within the bounds satisfies the side
    ///   (`K6_negative_capacity`; the stored capacity is not below the exact one, so the
    ///   exact one is below 0 too). That is not concluded here, only no row given;
    /// - the weights sum to at most the capacity: no set of items is a cover
    ///   (`K5_no_cover`), and the row holds at every point of the box (`K5_weights_fit`).
    ///
    /// **The last test and its rounding.** The sum of the weights is rounded upward, so
    /// `nil` is given only where the exact sum is at most the stored capacity, which is
    /// where K5 applies. Where the exact sum is within the rounding of the capacity a row
    /// can be returned that has no cover. The test decides only whether the row is worth
    /// returning. A wrong answer cannot make a later cut invalid, either way: `nil` is no
    /// cut, and a row returned holds by K1 to K3 whatever this test said; that a set of
    /// items is a cover is for the one that takes it to establish from the weights and the
    /// capacity stored.
    ///
    /// **Assumes** that the bounds handed in hold at the points the row is wanted for (a
    /// node's bounds give a row of that node, not of the tree), that `lp.aT` is the
    /// transpose of `lp.a` with each row's entries in ascending column order and no column
    /// twice, as `CompiledLP` builds it, and that `integer` flags integer columns of `lp`.
    ///
    /// Cost: O(length of row i), and O(n) for the flags when they are not handed in.
    ///
    /// - Parameters:
    ///   - bounds: the bounds of the columns, of which the first `lp.n` (the structural
    ///     columns) are read; `nil` for the problem's own, `lp.xl` and `lp.xu`.
    ///   - integer: one flag per structural column, of which the first `lp.n` are read
    ///     (`GomoryCuts.integerFlags(of:)` can be handed in); `nil` for `lp.integerMask()`.
    /// - Precondition: `lp.scaling == nil` (a scaled column is `x_j / s_j`, which is not
    ///   binary where `x_j` is); `0 ≤ i < lp.m`; `bounds` and `integer`, when given, have at
    ///   least `lp.n` entries.
    static func knapsackRow(
        row i: Int, upperSide: Bool, lp: CompiledLP, bounds: GomoryCuts.Bounds? = nil, integer: [Bool]? = nil
    ) -> KnapsackRow? {
        knapsack(row: i, upperSide: upperSide, lp: lp, bounds: bounds, integer: integer, margin: nil)
    }

    /// One side of row i of `lp` as a knapsack row that holds at every point the solver
    /// admits under the feasibility tolerance `feasibility`, or `nil` where it gives none: the
    /// row of `knapsackRow` (the same side, the same items in the same order, the same `nil`
    /// cases, read on the same entries) with a larger capacity `K`, and the row the cover cuts
    /// are taken from (`coverCuts`).
    ///
    /// **The admitted points.** A point the search admits (`IncumbentRule.admits` with this
    /// `feasibility`) or the oracle of the tests lists (`IntegerEnumeration.feasiblePoints`,
    /// its tolerance f₀ = `oracleFeasibility`), within the bounds handed in as those rules
    /// admit a column within its bounds. Both meet the side of the row within a tolerance,
    /// and both take a binary at exactly 0 or 1. Both compute their tests in doubles, to
    /// nearest: the search's row `act′ ≤ fl(b + fl(fl(f·unit) + fl(r·mag′)))` and column
    /// `v ≥ fl(l − fl(f + fl(r·|l|)))`, the oracle's row
    /// `fl(act′ − b) ≤ fl(f₀·max(1, mag′, |b|))` and column `fl(l − v) ≤ f₀`; they admit a
    /// little more than those tolerances computed exactly. The capacity is the one for the
    /// tests as computed (T10 of `verification/lean/KnapsackTolerance.lean`).
    ///
    /// **The capacity**, each operation rounded upward (`Tableau.sumUpward`, `productUpward`;
    /// `U5_up_chain` of `verification/lean/UpwardRounding.lean`: never below the exact one),
    /// with u = 2⁻⁵³ and ulp = `Double.ulpOfOne` = 2u:
    /// - n the stored entries of row i, γ = n·2⁻⁵², η = n·2⁻¹⁰⁷⁴, both exact. These are facts
    ///   about doubles that `verification/lean/KnapsackTolerance.lean` takes as hypotheses
    ///   (D1, D2): the activity both rules compute (n products summed in order) is within
    ///   `γ·mag + η` of the exact one (γ is at least `n·u / (1 − n·u)` for n ≤ 2⁵²; η allows
    ///   for the products that underflow), and the magnitude they compute is at most
    ///   `(1 + γ)·(mag + η)`, `mag = Σ |a_j·x_j|`;
    /// - r′ = 2·r·(1 + ulp) + ulp, r = `IncumbentRule.roundoff`, and f₀′ = f₀·(1 + 2·ulp)
    ///   (`Margin.roundoff`, `Margin.oracle`): at least `2·(1 + u)·r + u/(1 − u)` and
    ///   `f₀·(1 + u)/(1 − u)` (`T10d_constants`), what the two row tests as computed admit
    ///   (`T10a_search_row`, `T10b_oracle_row`) in place of r and f₀;
    /// - ρ′ = γ + max(r′, f₀′)·(1 + γ): the ρ of `T10e_both`, which with `α` below gives one
    ///   inequality at every point either rule as computed admits, `act − ρ′·mag ≤ b + α`
    ///   (`T10e_search`, `T10e_oracle`, then `T10e_both`; `T1c_larger` for the ρ′ and α
    ///   rounded upward), the `hadm` of `T9a_row_holds`; b is the side taken, `ru_i` or
    ///   `−rl_i`, and the lower side is the upper side of the negated row with the same
    ///   magnitude and `|b|` (`T5_lower_side`);
    /// - α = max(f·unit, f₀′·max(1, |b|)) + 3·η, f = `feasibility`, unit = min(1, the largest
    ///   |a| of the row) as `IncumbentRule.admits` takes it. `T10e_both` asks for
    ///   `max(F + 2·eps, f₀′·max(1, |b|)) + 2·η`, F = `fl(f·unit)` as the search computes it
    ///   and eps = 2⁻¹⁰⁷⁵ (the underflow of `fl(r·mag′)`, which its slack counts twice):
    ///   `f·unit` rounded upward is at least F (N4), and `2·eps + 2·η ≤ 3·η` because
    ///   `2·eps = 2⁻¹⁰⁷⁴ ≤ η` in a row of one entry or more (`T10d_constants`; a row without
    ///   entries has no item and gives `nil`);
    /// - a complemented binary of weight w adds `(1 + ρ′)·w` where the row of `knapsackRow`
    ///   adds w;
    /// - a substituted column is taken at its **tolerant** bound β: the bound that weakens
    ///   the row moved outward by `max(f + r·|bound|, f₀′)` (rounded upward, and the move
    ///   rounded outward): not inside the threshold the search computes
    ///   (`T10c_search_lower`, `T10c_search_upper`), nor nearer the bound than the
    ///   `f₀/(1 − u)` the oracle's column test as computed can pass
    ///   (`T10c_oracle_lower`, `T10c_oracle_upper`); it adds `−a_j·β + ρ′·|a_j|·|β|`
    ///   (`T2c_sub_pos`, `T2d_sub_neg`);
    /// - with b, α and those terms, `capAdm` of `T3_admitted_row`, at which every admitted
    ///   point has `(1 − ρ′)·Σ w_j·x̂_j ≤ capAdm`; and `K = capAdm / (1 − ρ′)`, `1 − ρ′`
    ///   rounded downward and the quotient upward (`quotientUpward`), so that
    ///   `capAdm ≤ (1 − ρ′)·K`, and `Σ w_j·x̂_j ≤ K` at every admitted point
    ///   (`T9a_row_holds`).
    ///
    /// The facts about doubles that T10 takes as hypotheses, beside (D1) and (D2): (N1) a
    /// sum or difference computed to nearest is within `u·|exact|` of the exact one (no
    /// underflow error for `+` and `−`); (N2) a product, within `u·|exact| + eps`; (N3) the
    /// error of a computed sum is at most the size of either operand; (N4) rounding is
    /// monotone and leaves a double alone; (N5) the computed activity is at most the
    /// computed magnitude in size. (D1) and (D2) hold where nothing overflows: the rule
    /// accepts no row with a finite bound whose magnitude as computed overflows (nor does the
    /// oracle), and where that magnitude is finite, so is the activity as computed (G3 of
    /// `verification/lean/KnapsackGuards.lean`).
    ///
    /// **Validity.** The cover functions take this row as they take the other: a set whose
    /// weights, summed downward, exceed `K` gives a cut that holds at every admitted point,
    /// with its extension or without (`T9_cover_with_K`). The margin is the tolerance of the
    /// two rules as they compute it, and nothing more.
    ///
    /// **What it costs** (`T7_when_lost`): with nothing complemented or substituted, a set is
    /// a cover here only where its weights exceed b by more than about `ρ′·(the weights) + α`.
    /// At the default `feasibility`, 1e-7, that is 1e-7 on a row whose largest coefficient
    /// is 1 or more (1e-9·|b| from |b| of 100 on), so `0.8x + 1.1y ≤ 1.9` has no cover
    /// (`T9c_examples`) and `3x + 4y + 5z ≤ 8` keeps {y, z}. On whole data the margin is
    /// about 2e-9 of the weights (ρ′ of them, and f₀′·|b|), and a cover that exceeds the
    /// capacity by one unit is lost from a capacity of about 5e8 on (two items whose weights
    /// sum to b + 1, worked in fractions: lost from b = 499,999,889 on; `T7_whole_data` shows
    /// the loss at 1e9 with an α of 1e-9, the one of a side of at most 1).
    ///
    /// **`nil`**, beside the cases of `knapsackRow` (tested on `K`): `feasibility` is not
    /// finite; it is so large that 1 plus the column tolerance at the bound 1, rounded
    /// upward, is not below 2 (below 2, a binary that the search or the oracle admits is 0
    /// or 1, as the theorems take it: G1 of `verification/lean/KnapsackGuards.lean`; with the
    /// tolerance below 1 only, a binary can be admitted at 2); or a hypothesis of the
    /// theorems fails, which needs a row of about 2⁵² entries or more:
    /// `r′·(1 + γ) ≤ 1`, `f₀′·(1 + γ) ≤ 1`, `ρ′ < 1`.
    ///
    /// Assumes what `knapsackRow` assumes. Cost: that of `knapsackRow`, and a few operations
    /// a row.
    ///
    /// - Parameters:
    ///   - feasibility: the feasibility tolerance of the run, which `IncumbentRule.admits` is
    ///     given (`Tolerances().primalFeasibility` by default, 1e-7).
    ///   - bounds, integer: as for `knapsackRow`.
    /// - Precondition: those of `knapsackRow`.
    static func admittedKnapsackRow(
        row i: Int, upperSide: Bool, lp: CompiledLP, feasibility: Double, bounds: GomoryCuts.Bounds? = nil,
        integer: [Bool]? = nil
    ) -> KnapsackRow? {
        guard let margin = Margin(feasibility: feasibility, entries: lp.aT.range(ofColumn: i).count) else {
            return nil
        }
        return knapsack(row: i, upperSide: upperSide, lp: lp, bounds: bounds, integer: integer, margin: margin)
    }

    /// The tolerance of the oracle of the tests, f₀ (`IntegerEnumeration.feasibilityTolerance`,
    /// 1e-9; `BranchAndBoundConstants.coverOracleFeasibility`).
    static let oracleFeasibility = BranchAndBoundConstants.coverOracleFeasibility

    /// What the capacity of `admittedKnapsackRow` adds to that of `knapsackRow`, for a row of
    /// `entries` stored entries, or `nil` where a hypothesis of the theorems fails. Not
    /// private, so that the tests can read its constants; nothing else uses it.
    ///
    /// With u = 2⁻⁵³ and ulp = `Double.ulpOfOne` = 2u, the two constants of the rules as they
    /// are computed (T10 of `verification/lean/KnapsackTolerance.lean`), each worked from the
    /// rule's own constant with every operation rounded upward:
    struct Margin {
        /// r′ = 2·r·(1 + ulp) + ulp, r = `IncumbentRule.roundoff` (2·r and 1 + ulp are exact):
        /// at least `2·(1 + u)·r + u/(1 − u)` (`T10d_constants`), the `r′` of `T10e_search`.
        /// The search's row test as it is computed, `act′ ≤ fl(b + fl(fl(f·unit) +
        /// fl(r·mag′)))`, admits up to `(2·(1 + u)·r + u/(1 − u))·mag′` beyond the side and
        /// `fl(f·unit) + 2·eps` (`T10a_search_row`), not `r·mag′`.
        static let roundoff = Tableau.sumUpward(
            KnapsackCoverCuts.productUpward(2 * IncumbentRule.roundoff, 1 + Double.ulpOfOne), Double.ulpOfOne)
        /// f₀′ = f₀·(1 + 2·ulp), f₀ = `oracleFeasibility` (1 + 2·ulp is exact): at least
        /// `f₀·(1 + u)/(1 − u)` (`T10d_constants`), the `f₀′` of `T10e_oracle`: the oracle's
        /// row test as it is computed, `fl(act′ − b) ≤ fl(f₀·max(1, mag′, |b|))`, admits up to
        /// `f₀·(1 + u)/(1 − u)·max(1, mag′, |b|)` (`T10b_oracle_row`). So at least
        /// `f₀/(1 − u)` too, how far outside a bound its column test as computed,
        /// `fl(l − v) ≤ f₀`, admits a value (`T10c_oracle_lower`, `T10c_oracle_upper`).
        static let oracle = KnapsackCoverCuts.productUpward(
            KnapsackCoverCuts.oracleFeasibility, 1 + 2 * Double.ulpOfOne)

        /// f, the feasibility tolerance of the run.
        let feasibility: Double
        /// ρ′, rounded upward from γ + max(r′, f₀′)·(1 + γ): at least the ρ of `T10e_both`,
        /// below 1.
        let rho: Double
        /// 1 + ρ′ rounded upward.
        let onePlusRho: Double
        /// 1 − ρ′ rounded downward: above 0.
        let oneMinusRho: Double
        /// 3·η = 3n·2⁻¹⁰⁷⁴, exact (3n is a whole number below 2⁵³: a row has fewer than 2³¹
        /// entries). At least `2·eps + 2·η`, eps = 2⁻¹⁰⁷⁵, where `2·eps ≤ η`, which is a row of
        /// one entry or more (`T10d_constants`).
        let underflow: Double

        init?(feasibility f: Double, entries: Int) {
            let (r1, f01) = (Margin.roundoff, Margin.oracle)
            // (B): a binary is 0 or 1 at an admitted point, by the search's column test and by
            // the oracle's, while 1 plus the column tolerance at the bound 1 (the larger of
            // those at 0 and 1), rounded upward, is below 2 (G1 of
            // `verification/lean/KnapsackGuards.lean`). The tolerance below 1 is not enough:
            // the search computes 1 plus its own to nearest, and 1 + (1 − 2⁻⁵³) rounds to 2.
            guard f.isFinite,
                Tableau.sumUpward(1, KnapsackCoverCuts.columnTolerance(of: 1, feasibility: f)) < 2
            else { return nil }
            let n = Double(entries)
            let gamma = n * Double.ulpOfOne
            let onePlusGamma = Tableau.sumUpward(1, gamma)
            // The hypotheses `r′·(1 + γ) ≤ 1` of `T10e_search` and `f₀′·(1 + γ) ≤ 1` of
            // `T10e_oracle`, on upper bounds of their sides.
            guard KnapsackCoverCuts.productUpward(r1, onePlusGamma) <= 1,
                KnapsackCoverCuts.productUpward(f01, onePlusGamma) <= 1
            else { return nil }
            let rho = Tableau.sumUpward(gamma, KnapsackCoverCuts.productUpward(Swift.max(r1, f01), onePlusGamma))
            guard rho < 1 else { return nil }
            feasibility = f
            self.rho = rho
            onePlusRho = Tableau.sumUpward(1, rho)
            oneMinusRho = KnapsackCoverCuts.sumDownward(1, -rho)
            underflow = 3 * n * Double.leastNonzeroMagnitude
        }
    }

    /// How far outside `bound` a column of an admitted point can lie: `max(f + r·|bound|, f₀′)`,
    /// f₀′ = `Margin.oracle`, rounded upward. The search's part is its own tolerance with
    /// every operation rounded upward where the rule's are rounded to nearest: a bound moved
    /// outward by it is never past a value the search admits (`T10c_search_lower`,
    /// `T10c_search_upper`). The oracle's part, f₀′, is at least the `f₀/(1 − u)` by which
    /// its column test as computed can pass the bound (`T10c_oracle_lower`,
    /// `T10c_oracle_upper`), not the f₀ it is given.
    private static func columnTolerance(of bound: Double, feasibility f: Double) -> Double {
        Swift.max(Tableau.sumUpward(f, productUpward(IncumbentRule.roundoff, abs(bound))), Margin.oracle)
    }

    /// `x / y` rounded upward, for `y > 0`: the computed quotient, which is the nearest double
    /// to the exact one (a fact about doubles, the one `UpwardRounding.lean` takes of a
    /// product), stepped up to the next double. Never below the exact quotient, and at most
    /// one unit in the last place above its upward rounding. Infinite or not a number where
    /// the quotient is.
    static func quotientUpward(_ x: Double, _ y: Double) -> Double {
        (x / y).nextUp
    }

    /// The core of `knapsackRow` (`margin` nil: the row on the stored numbers) and of
    /// `admittedKnapsackRow` (the row of the admitted points).
    private static func knapsack(
        row i: Int, upperSide: Bool, lp: CompiledLP, bounds: GomoryCuts.Bounds?, integer: [Bool]?, margin: Margin?
    ) -> KnapsackRow? {
        precondition(lp.scaling == nil, "KnapsackCoverCuts: the problem must be the unscaled one")
        precondition(i >= 0 && i < lp.m, "KnapsackCoverCuts: no such row")
        let (lower, upper) = (bounds?.lower ?? lp.xl, bounds?.upper ?? lp.xu)
        let flags = integer ?? lp.integerMask()
        precondition(
            lower.count >= lp.n && upper.count >= lp.n, "KnapsackCoverCuts: one pair of bounds per structural column")
        precondition(flags.count >= lp.n, "KnapsackCoverCuts: one integer flag per structural column")
        let side = upperSide ? lp.ru[i] : lp.rl[i]
        guard side.isFinite else { return nil }
        var capacity = upperSide ? side : -side
        var items: [(column: Int32, weight: Double, complemented: Bool)] = []
        // The largest |a| of the row, as `IncumbentRule.admits` takes it for its unit.
        var largest = 0.0
        for p in lp.aT.range(ofColumn: i) {
            let j = Int(lp.aT.rowIndex[p])
            let a = upperSide ? lp.aT.values[p] : -lp.aT.values[p]
            if a == 0 { continue }
            let (l, u) = (lower[j], upper[j])
            guard a.isFinite, !l.isNaN, !u.isNaN else { return nil }
            largest = max(largest, abs(a))
            if flags[j] && l == 0 && u == 1 {
                if a > 0 {
                    items.append((Int32(j), a, false))
                } else {
                    // x_j = 1 − x̄_j: a_j·x_j = a_j + (−a_j)·x̄_j, and a_j goes to the right;
                    // for the admitted points (1 + ρ′)·(−a_j) (`T2b_binary_neg`).
                    items.append((Int32(j), -a, true))
                    capacity = Tableau.sumUpward(capacity, margin.map { productUpward($0.onePlusRho, -a) } ?? -a)
                }
            } else {
                var bound = a > 0 ? l : u
                guard bound.isFinite else { return nil }
                if let margin {
                    // The tolerant bound β, and ρ′·|a_j|·|β| (`T2c_sub_pos`, `T2d_sub_neg`).
                    let tolerance = columnTolerance(of: bound, feasibility: margin.feasibility)
                    bound = a > 0 ? sumDownward(bound, -tolerance) : Tableau.sumUpward(bound, tolerance)
                    capacity = Tableau.sumUpward(capacity, productUpward(productUpward(margin.rho, abs(a)), abs(bound)))
                }
                capacity = Tableau.sumUpward(capacity, productUpward(-a, bound))
            }
        }
        if let margin {
            // α = max(f·unit, f₀′·max(1, |b|)) + 3·η, then K = capAdm / (1 − ρ′) (`T10e_both`,
            // `T9a_row_holds`); a capAdm below 0 stays so. f·unit rounded upward is at least
            // the `fl(f·unit)` the search computes (N4). A row without entries has η = 0, below
            // the 2·eps that 3·η stands for; it has no item either, and gives `nil` below.
            let unit = largest > 0 ? min(1, largest) : 1
            let alpha = Tableau.sumUpward(
                max(productUpward(margin.feasibility, unit), productUpward(Margin.oracle, max(1, abs(side)))),
                margin.underflow)
            capacity = Tableau.sumUpward(capacity, alpha)
            if capacity >= 0 { capacity = quotientUpward(capacity, margin.oneMinusRho) }
        }
        // What is not finite stays so through every later sum: one test, here.
        guard capacity.isFinite, capacity >= 0, !items.isEmpty else { return nil }
        var total = items[0].weight
        for item in items.dropFirst() { total = Tableau.sumUpward(total, item.weight) }
        guard total > capacity else { return nil }
        return KnapsackRow(items: items, capacity: capacity)
    }

    /// `x·y` rounded upward, for finite factors of either sign: never below the exact
    /// product. `Tableau.productUpward` with the sign: the computed product where the
    /// multiplication was exact or rounded up, the next double above it where it rounded
    /// down, which the remainder says (one fused multiply-add). A product whose magnitude is
    /// below `Tableau.smallestCertifiedProduct` and whose factors are not zero is stepped up
    /// without asking. A product that overflowed is `+∞`, or the most negative finite
    /// double; not a number where the computed product is.
    ///
    /// The exact part is `verification/lean/UpwardRounding.lean`, which names the facts
    /// about doubles it rests on as hypotheses: the computed product is the nearest double
    /// (the exact one is not above the midpoint to its upper neighbour), and the remainder
    /// of the fused multiply-add is exact from `Tableau.smallestCertifiedProduct` up. With
    /// them the rule is right whatever the signs (`U1_step_up_safe`,
    /// `U2_remainder_decides`); below that magnitude the remainder can compute to 0 where
    /// the product did (`U3_tiny_product`), which is why the step is taken without asking.
    /// A capacity made of such products and of `Tableau.sumUpward` is not below the exact
    /// one (`U5_up_chain`), which is the hypothesis of `K3_larger_capacity`; the weights
    /// summed upward that fit the capacity leave no cover (`U7_no_cover`), and weights
    /// summed upward that exceed it do not prove one (`U7_upward_total_not_a_cover`).
    static func productUpward(_ x: Double, _ y: Double) -> Double {
        let p = x * y
        if x == 0 || y == 0 { return p }
        return ((-p).addingProduct(x, y) > 0 || p.magnitude < Tableau.smallestCertifiedProduct) ? p.nextUp : p
    }

    // MARK: CUT-09: a cover of the knapsack row, and its cut (§6.6 steps 1 to 3)

    /// `x + y` rounded downward: the negation of the upward sum of the negations
    /// (`Tableau.sumUpward`; both negations are exact), so never above the exact sum, for
    /// operands of either sign (`U4b_downward_sum` of `verification/lean/UpwardRounding.lean`),
    /// and the exact sum where that is a double. A chain of them over weights, begun at 0, is
    /// not above the exact sum of the weights (`U6_down_chain`): the hypothesis `s ≤ wsum C`
    /// of `V4_certified_cover` (`verification/lean/KnapsackCover.lean`). Every "the weights
    /// exceed the capacity" of the steps below is decided on such a sum, against the stored
    /// capacity, which is not below the exact one: a "yes" is then a cover of the exact row.
    /// A sum to nearest or upward can say "yes" where the exact weights equal the capacity
    /// (`V4_nearest_is_not_enough`, `V4_upward_is_not_enough`), and the cut of such a set is
    /// not valid. A wrong "no" (the exact weights exceed the capacity by less than the
    /// rounding took) loses a cut and nothing else. Infinite or not a number where the
    /// computed sum is.
    static func sumDownward(_ x: Double, _ y: Double) -> Double {
        -Tableau.sumUpward(-x, -y)
    }

    /// `x̂` of an item at the point `x`: `x[column]`, or `1 − x[column]` for a complemented
    /// item, to nearest. It orders the items (steps 1 and 2) and decides nothing else.
    private static func value(
        of item: (column: Int32, weight: Double, complemented: Bool), at x: [Double]
    ) -> Double {
        item.complemented ? 1 - x[Int(item.column)] : x[Int(item.column)]
    }

    /// Step 1 of §6.6 (CUT-09.1): a cover of `k` grown towards the point `x`, as positions in
    /// `k.items` **in the order the items were taken**, or `nil` where none is certified.
    ///
    /// **The order.** By the key `(1 − x̂_j) / weight_j`, ascending, in doubles to nearest;
    /// equal keys by the lower column; equal columns (a row built by hand, or a matrix that
    /// holds an entry twice) by the lower position. A total order of the positions: the same
    /// call gives the same array. Items are taken by position, never by column. The key can
    /// be infinite (a subnormal weight) or below 0 (a point a little outside [0, 1], as an LP
    /// solver returns it): the order is still total. It decides which cover is found, never
    /// whether the result is one.
    ///
    /// **The test.** Items are taken until the weights taken, summed downward at every
    /// addition in the order taken (`sumDownward`), exceed `k.capacity`. That sum is not
    /// above the exact one and the stored capacity not below the exact one, so what is
    /// returned is a cover of the exact row (`V4_certified_cover`); growing in any order
    /// gives a cover where the test can be passed at all (`V6_grow_is_cover`). The last item
    /// taken is the one that passed the test. A capacity of 0 makes the first item a cover.
    ///
    /// **`nil`**: the items ran out first (also for a row whose exact weights exceed the
    /// capacity by less than the rounding took, which `knapsackRow` can return: its own test
    /// rounds upward); or a key is not a number, which is a NaN in the point at an item (or,
    /// in a row built by hand, a NaN weight, `0 / 0` or `∞ / ∞`). No cover is looked for
    /// from a point that is none, and no order is made of keys that have none.
    ///
    /// The example of the row is `V9a_example`: `3x + 4y + 5z ≤ 8` at (1, 1, 0.2) gives
    /// positions 0, 1, 2. Cost: a sort of the items and one addition per item taken.
    ///
    /// - Precondition: `x` has a value at every column of `k` (the point over the structural
    ///   columns of the problem the row was taken from).
    static func greedyCover(_ k: KnapsackRow, x: [Double]) -> [Int]? {
        var order: [(key: Double, column: Int32, position: Int)] = []
        order.reserveCapacity(k.items.count)
        for (position, item) in k.items.enumerated() {
            let key = (1 - value(of: item, at: x)) / item.weight
            guard !key.isNaN else { return nil }
            order.append((key, item.column, position))
        }
        order.sort {
            if $0.key != $1.key { return $0.key < $1.key }
            return $0.column != $1.column ? $0.column < $1.column : $0.position < $1.position
        }
        var cover: [Int] = []
        var weight = 0.0
        for entry in order {
            cover.append(entry.position)
            weight = sumDownward(weight, k.items[entry.position].weight)
            if weight > k.capacity { return cover }
        }
        return nil
    }

    /// Step 1 of §6.6, the drop (CUT-09.2): the items of `cover` that one pass keeps, as
    /// positions in `k.items` **in the order `cover` has them**, or `nil` for a NaN in the
    /// point at an item of the cover.
    ///
    /// **The pass** (`V5_one_pass_minimal` of `verification/lean/KnapsackCover.lean`). The
    /// items of the cover are visited once, the largest `1 − x̂_j` first (in doubles to
    /// nearest; equal ones by the lower column, then the lower position, then the earlier
    /// place in `cover`: a total order). An item is dropped when the weights of what is kept
    /// and of what is still to be visited, without it, exceed the capacity; the pass goes on
    /// past an item it cannot drop. A pass that stopped there would not be minimal (weights
    /// 5, 1, 1 and capacity 5: `V5_stopping_is_not_minimal`).
    ///
    /// **Each test** is on a lower bound of those weights: the weights kept so far, summed
    /// downward as they were kept, and the weights still to be visited, summed downward from
    /// the last visited to the next, added downward (`sumDownward`; `U6_down_chain` for each
    /// of the two, `U4b_downward_sum` for their sum). One addition per item before the pass
    /// and at most two per item in it, after the sort.
    ///
    /// **What comes out.** A set inside `cover`. It is certified a cover by the last test
    /// that dropped an item (`V4_certified_cover`: the set that test weighed is the result,
    /// every later item being kept; `passT_from_cover` of
    /// `verification/lean/KnapsackCoverReview.lean`: a pass whose every "yes" is true of the
    /// exact weights returns a cover, and `V5_one_pass_minimal` is about exact sums only).
    /// If no item was dropped it is `cover` itself, in the
    /// same order, and is a cover on the word of whoever gave it: `greedyCover`'s test for
    /// what it returns. Nothing is tested again here: a `cover` that is none comes back as
    /// it is, and `coverCut` refuses it. It is **minimal** for the exact weights wherever the
    /// sums are exact (whole weights below 2⁵³: removing any one item brings the weights to
    /// at most the capacity). Where they round, an item is kept when the lower bound without
    /// it does not exceed the capacity, though the exact weights may by less than the
    /// rounding: minimal for the downward sums, a cover all the same. Minimality is for
    /// strength: the cut of any cover is valid (`V1_cover`).
    ///
    /// The example of the row is `V9a_example`: on `3x + 4y + 5z ≤ 8` at (1, 1, 0.2) the
    /// order is z, x, y; z is kept (3 + 4 ≤ 8), x dropped (5 + 4 > 8), y kept: {y, z}.
    ///
    /// - Precondition: every entry of `cover` is a position of `k.items`, none twice (a
    ///   position given twice is weighed twice); `x` has a value at every column of the cover.
    static func minimalCover(_ k: KnapsackRow, cover: [Int], x: [Double]) -> [Int]? {
        var slack: [Double] = []
        slack.reserveCapacity(cover.count)
        for position in cover {
            let s = 1 - value(of: k.items[position], at: x)
            guard !s.isNaN else { return nil }
            slack.append(s)
        }
        // The places of `cover` in the order of the visit.
        let visit = cover.indices.sorted { s, t in
            if slack[s] != slack[t] { return slack[s] > slack[t] }
            let (a, b) = (k.items[cover[s]].column, k.items[cover[t]].column)
            if a != b { return a < b }
            return cover[s] != cover[t] ? cover[s] < cover[t] : s < t
        }
        // after[v]: a lower bound of the weights of the items visited from the v-th on.
        var after = [Double](repeating: 0, count: cover.count + 1)
        for v in visit.indices.reversed() {
            after[v] = sumDownward(after[v + 1], k.items[cover[visit[v]]].weight)
        }
        var kept = 0.0
        var keep = [Bool](repeating: true, count: cover.count)
        for v in visit.indices {
            if sumDownward(kept, after[v + 1]) > k.capacity {
                keep[visit[v]] = false
            } else {
                kept = sumDownward(kept, k.items[cover[visit[v]]].weight)
            }
        }
        return cover.indices.filter { keep[$0] }.map { cover[$0] }
    }

    /// Step 2 of §6.6 (CUT-09.3): the extension of `cover`, as **the items added only**:
    /// every position of `k.items` that is not in `cover` and whose weight is at least the
    /// largest weight in the cover, **in ascending position**. The extended set E(C) is
    /// `cover` followed by what is returned; `coverCut` takes the two apart, because the
    /// right-hand side of the cut counts the cover alone.
    ///
    /// Weights are stored doubles and are compared exactly: an item exactly as heavy as the
    /// cover's heaviest is added. A complemented item is added like any other (the cut is in
    /// the knapsack's own variables x̂; `coverCut` maps it back). Items go by position: an
    /// item of the cover is never added, another item on the same column can be. No position
    /// is returned twice. An empty cover has no largest weight and nothing is added.
    ///
    /// The cut of a cover with these items is valid without the cover being minimal
    /// (`V2_extension` of `verification/lean/KnapsackCover.lean`); the example of the row is
    /// `V9b_example`: on `5a + 5b + 6c + 9d ≤ 10` with the cover {a, c} the largest weight is
    /// 6, and d (9) is added, b (5) is not. That `cover` is a cover is not looked at here.
    ///
    /// Cost: O(items of the row).
    ///
    /// - Precondition: every entry of `cover` is a position of `k.items`.
    static func extended(_ k: KnapsackRow, cover: [Int]) -> [Int] {
        guard !cover.isEmpty else { return [] }
        var inCover = [Bool](repeating: false, count: k.items.count)
        var heaviest = -Double.infinity
        for position in cover {
            inCover[position] = true
            heaviest = max(heaviest, k.items[position].weight)
        }
        return k.items.indices.filter { !inCover[$0] && k.items[$0].weight >= heaviest }
    }

    /// Step 3 of §6.6 (CUT-09.4): the cut of a cover and its extension,
    /// `Σ_{E(C)} x̂_j ≤ size(C) − 1` with E(C) the items of `cover` and of `extension`, in
    /// the problem's variables, or `nil` where it cannot be shown valid from what it is given.
    ///
    /// **Mapped back** (`V7_map_back` of `verification/lean/KnapsackCover.lean`): x̂ = x for
    /// an item that is not complemented and 1 − x for a complemented one, whose 1 goes to the
    /// right. The coefficient is +1 for an item not complemented and −1 for a complemented
    /// one, and the right-hand side `size(C) − 1 − (the number of complemented items of
    /// E(C))`: whole numbers, exact in doubles. It is built with
    /// `Cut(columns:coefficients:atMost:family: .knapsackCover)`, which stores the negation
    /// (`Σ −a_j·x_j ≥ −rhs`), sums the coefficients of a column that two items share (the
    /// identity is over items, `V7_map_back`) and stores no zero: a column held once plain
    /// and once complemented leaves the cut, and a cut can come back without a term.
    ///
    /// **Validity.** With `k` a knapsack row of a problem row (`knapsackRow`), the cut holds
    /// at every point of that row, within the bounds the row was taken under, whose binaries
    /// are 0 or 1 (`V8_chain`: `V4_certified_cover`, then `V2_extension`, or `V1_cover`
    /// without an extension, then `V7_map_back`; the theorems take the row as the cover, the
    /// extension and the rest in that order, and its sum is the same in the order of the
    /// positions: `lsum_perm` of `verification/lean/KnapsackCoverReview.lean`). With `k` a row
    /// of `admittedKnapsackRow`, it holds at every point the solver admits
    /// (`T9_cover_with_K` of `verification/lean/KnapsackTolerance.lean`). The cover need
    /// not be minimal. The cut does
    /// not hold at fractional points (`V3_fractional_point`): that is what it is for.
    ///
    /// **`nil`**, one defense for each hypothesis of `V8_chain` that the arguments could
    /// break (never a trap: what is handed in is data):
    /// - a position, of `cover` or of `extension`, that is not one of `k.items`;
    /// - a position given twice, in `cover`, in `extension`, or once in each (the cut counts
    ///   items, and `size(C)` would count one twice);
    /// - `cover` is not certified a cover: its weights, summed downward at every addition in
    ///   the order given (`sumDownward`; `U6_down_chain`), do not exceed `k.capacity`
    ///   (`V4_certified_cover`; a capacity or a weight that is a NaN certifies nothing). The
    ///   sum is taken here again whatever certified the set before: for a cover of
    ///   `greedyCover` that `minimalCover` left whole it is the same sum in the same order.
    ///   For one that `minimalCover` shortened it is another lower bound of the same weights
    ///   than the one that pass took, and where the weights exceed the capacity by less than
    ///   the rounding the two can differ: then `nil` here, a cut lost and none invalid. Not
    ///   on whole weights below 2⁵³, whose sums are exact;
    /// - an item of `extension` is lighter than the heaviest item of `cover` (`hmX` of
    ///   `V2_extension`; compared exactly);
    /// - a weight of the row, of any item, is below 0 or a NaN (`hR` and `hm0`; no row of
    ///   `knapsackRow` has one).
    ///
    /// Not defended, because nothing here can see it: that `k` is the knapsack row of the
    /// problem the cut goes into, and that its items are binary columns there.
    ///
    /// The example of the row is `V9c_example`: `3x − 2y ≤ 2` is `3x + 2ȳ ≤ 4`, the cover
    /// {x, ȳ} gives x + ȳ ≤ 1, which is `x − y ≤ 0`. Cost: O(items of the row).
    static func coverCut(_ k: KnapsackRow, cover: [Int], extension added: [Int]) -> Cut? {
        guard k.items.allSatisfy({ $0.weight >= 0 }) else { return nil }
        var seen = [Bool](repeating: false, count: k.items.count)
        var (weight, heaviest) = (0.0, 0.0)
        for position in cover {
            guard position >= 0, position < k.items.count, !seen[position] else { return nil }
            seen[position] = true
            weight = sumDownward(weight, k.items[position].weight)
            heaviest = max(heaviest, k.items[position].weight)
        }
        guard weight > k.capacity else { return nil }
        for position in added {
            guard position >= 0, position < k.items.count, !seen[position] else { return nil }
            guard k.items[position].weight >= heaviest else { return nil }
            seen[position] = true
        }
        var columns: [Int32] = []
        var coefficients: [Double] = []
        var complemented = 0
        for position in cover + added {
            let item = k.items[position]
            columns.append(item.column)
            coefficients.append(item.complemented ? -1 : 1)
            if item.complemented { complemented += 1 }
        }
        return Cut(
            columns: columns, coefficients: coefficients, atMost: Double(cover.count - 1 - complemented),
            family: .knapsackCover)
    }

    /// §6.6 step 3: a cover cut is kept when the point violates it by more than this,
    /// `violation(at: x) > minViolation` (1e-6; `BranchAndBoundConstants.coverMinViolation`).
    /// A test of the violation itself, beside the efficacy that `Cut.clean` tests: a cut
    /// that the point satisfies, or violates by the tolerance of an LP solve, is not one.
    static let minViolation = BranchAndBoundConstants.coverMinViolation

    /// A round of cover cuts (§6.6, CUT-09.5): for every row of `lp` and each of its two
    /// sides, the knapsack row of the admitted points (`admittedKnapsackRow`, under
    /// `feasibility`), its cover grown towards `x` (`greedyCover`), the minimal cover
    /// (`minimalCover`), its extension (`extended`) and the cut (`coverCut`); a cut is
    /// **kept** when `cut.violation(at: x) > minViolation` and
    /// `Cut.clean(against:minEfficacy:at:lower:upper:)` does not reject it (§6.7).
    ///
    /// **The limit on the terms** (§6.7: `max(Cut.supportFloor, lp.n / 2)`) is looked at
    /// before the cut is built. Where the cover and its extension make more terms than the
    /// limit, the cut of the cover alone is offered instead (`V1_cover`; `V2_extension` with
    /// no item added); where the cover alone makes more, `clean` rejects its cut and the side
    /// gives none. The terms are counted as `coverCut` makes them: one per item, which is
    /// exact where no two items share a column, and otherwise (a matrix that holds an entry
    /// of the row twice) the columns whose coefficients, +1 or −1 an item, do not sum to 0.
    /// So the extension is dropped only where `clean` would reject the cut with it, and the
    /// cut of the cover alone is left to `clean`: no cut that `clean` would keep is lost to
    /// the count.
    ///
    /// **What is returned.** The cuts kept, as `clean` returned them (so with the efficacy
    /// at `x` that selection orders by; `clean` does not relax a `.knapsackCover` cut and
    /// has no coefficient of a cover cut to drop or raise, every one being ±1), **in the
    /// order of the rows, the upper side of a row before its lower side**. At most one cut a
    /// side. Nothing here depends on anything but the arguments: the same call gives the
    /// same array. Nothing is chosen among the cuts and no two are compared (§6.7's
    /// selection is not here): the same cut can come from two rows.
    ///
    /// **Validity.** No cut is violated at a point that the search admits
    /// (`IncumbentRule.admits` with this `feasibility`) or that the oracle of the tests lists
    /// (`IntegerEnumeration.feasiblePoints`), within the bounds handed in: the knapsack row
    /// holds there, the two rules' tests computed in doubles as they are (`admittedKnapsackRow`,
    /// `T10e_both` and `T9a_row_holds` of `verification/lean/KnapsackTolerance.lean`), and so
    /// does the cut of a cover certified against it, with its extension or without
    /// (`T9_cover_with_K`, then `V7_map_back` of `verification/lean/KnapsackCover.lean`).
    /// Those theorems take as hypotheses the facts about doubles named at
    /// `admittedKnapsackRow` ((D1), (D2), and (N1) to (N5) of T10). With the bounds of a node handed
    /// in, the cuts are that node's, not the tree's: a binary the node has fixed is no item,
    /// and its bound is in the capacity. What the margin costs: a cover is certified only
    /// where its weights exceed the side by more than the tolerance of the rules (about
    /// `ρ′·(the weights) + α`, `T7_when_lost`): `0.8x + 1.1y ≤ 1.9` gives no cut, and on
    /// whole data a cover by one unit is lost from a capacity of about 5e8 on.
    ///
    /// **A side gives no cut**, silently (nothing is counted, unlike a Gomory round): it has
    /// no knapsack row; no cover is certified (`greedyCover` can answer `nil` for a row
    /// `admittedKnapsackRow` returned, and so for a NaN of `x` at an item); `coverCut`
    /// refuses; the point does not violate the cut by more than `minViolation` (a NaN
    /// violation is not more); or `clean` rejects it (the cover alone makes more than
    /// `max(Cut.supportFloor, n / 2)` terms, an efficacy below `minEfficacy`, no term left).
    ///
    /// Cost of one call: the integer flags once, O(n) (`lp.integerMask()`, handed to every
    /// `admittedKnapsackRow`: built per row they would cost rows × columns), and the bounds
    /// handed in copied once to their first n entries, which is what `clean` takes; then per
    /// row and side with a bound, the row's entries read once, O(length of the row), and
    /// where a knapsack row comes back a sort of its items, a sort of the cover, and
    /// O(length) for the extension, the count of its terms, the cut and its cleaning.
    /// O(nnz·log(longest row)) in all; no factorization, no basis.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, one value per structural column.
    ///   - bounds: as for `gomoryCuts`: the bounds under which the cuts are wanted, of which
    ///     the first `lp.n` (the structural columns) are read; `nil` for the problem's own.
    ///   - feasibility: the feasibility tolerance of the run (`IncumbentRule.admits`; by
    ///     default `Tolerances().primalFeasibility`, 1e-7). No default here: a run with a
    ///     larger tolerance admits more points, and the margin follows it.
    ///   - minEfficacy: handed to `clean` as it is.
    /// - Precondition: `lp.scaling == nil` (that of `knapsackRow`); `x.count == lp.n`;
    ///   `bounds`, when given, has at least `lp.n` lower and `lp.n` upper bounds.
    static func coverCuts(
        lp: CompiledLP, x: [Double], bounds: GomoryCuts.Bounds? = nil, feasibility: Double, minEfficacy: Double
    ) -> [Cut] {
        var gate = WorkGate(deadline: .none)
        return coverCuts(
            lp: lp, x: x, bounds: bounds, feasibility: feasibility, minEfficacy: minEfficacy, gate: &gate)
    }

    /// `coverCuts` under a gate (specification v0.2 §6.8, row CUT-16.1): after each row tried, a
    /// stop that `gate` reports (`pendingStop`) ends the separation with the cuts found so far.
    /// Nothing is thrown; the loop finds the stop at its next check.
    static func coverCuts(
        lp: CompiledLP, x: [Double], bounds: GomoryCuts.Bounds? = nil, feasibility: Double, minEfficacy: Double,
        gate: inout WorkGate
    ) -> [Cut] {
        precondition(lp.scaling == nil, "KnapsackCoverCuts: the problem must be the unscaled one")
        precondition(
            x.count == lp.n, "KnapsackCoverCuts: one value per structural column, \(x.count) given for \(lp.n)")
        if let bounds {
            precondition(
                bounds.lower.count >= lp.n && bounds.upper.count >= lp.n,
                "KnapsackCoverCuts: one pair of bounds per structural column")
        }
        let flags = lp.integerMask()
        let lower = bounds.map { Array($0.lower.prefix(lp.n)) }
        let upper = bounds.map { Array($0.upper.prefix(lp.n)) }
        let limit = max(Cut.supportFloor, lp.n / 2)
        var cuts: [Cut] = []
        for i in 0..<lp.m {
            for upperSide in [true, false] {
                guard
                    let k = admittedKnapsackRow(
                        row: i, upperSide: upperSide, lp: lp, feasibility: feasibility, bounds: bounds, integer: flags),
                    let grown = greedyCover(k, x: x),
                    let cover = minimalCover(k, cover: grown, x: x)
                else { continue }
                let added = extended(k, cover: cover)
                let withExtension = cover.count + added.count <= limit || termCount(k, of: cover + added) <= limit
                guard let cut = coverCut(k, cover: cover, extension: withExtension ? added : []),
                    cut.violation(at: x) > minViolation,
                    let kept = cut.clean(against: lp, minEfficacy: minEfficacy, at: x, lower: lower, upper: upper)
                else { continue }
                cuts.append(kept)
            }
            if gate.pendingStop != nil { break }
        }
        return cuts
    }

    /// The number of terms of the cut `coverCut` makes of the items at `positions`: the
    /// columns on which their coefficients, +1 for an item and −1 for a complemented one, do
    /// not sum to 0 (`Cut(columns:coefficients:atMost:family:)` sums them and stores no zero).
    /// One per item where no two items share a column. Cost: O(positions).
    ///
    /// - Precondition: every entry of `positions` is a position of `k.items`.
    static func termCount(_ k: KnapsackRow, of positions: [Int]) -> Int {
        var sum: [Int32: Int] = [:]
        for position in positions {
            sum[k.items[position].column, default: 0] += k.items[position].complemented ? -1 : 1
        }
        return sum.values.filter { $0 != 0 }.count
    }
}
