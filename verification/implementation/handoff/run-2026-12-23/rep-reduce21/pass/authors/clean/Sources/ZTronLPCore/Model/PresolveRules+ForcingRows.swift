// Rule P3 of specification v0.2 §7.2: forcing rows.
//
// A row whose upper bound is the least it can take over the working bounds of its columns
// holds only with every column at the bound that attains L_i: the row is forcing at its upper
// side. Symmetrically a row whose lower bound is the most it can take, U_i, is forcing at the
// lower side, with every column at the bound that attains U_i.
//
// The test (§7.2 P3). With d the distance from the row bound to the activity bound,
//
//     forcing at upper:   d = L_i − ru,   |d| ≤ σ,   |d| + E ≤ ρ   and   rl ≤ L_i + τ
//     forcing at lower:   d = rl − U_i,   |d| ≤ σ,   |d| + E ≤ ρ   and   ru ≥ U_i − τ
//
// and a slack is the rounding of the row's own numbers or costs nothing else anything ("A slack
// that the data state", below).
//
// d > 0 is a row missed at its best point, d < 0 a row with slack. Either is allowed to be
// rounding and nothing else, because the rule gives something up on both sides.
//
// - The slack side (d < 0): the row has room, and the points that use it are feasible.
//   Fixing the columns cuts them off, and that loss is not a tolerance on the row: a slack
//   s is a range s/|a_ij| of column j, which a small coefficient makes large, and each
//   other row k of the column loses |a_kj|·s/|a_ij| of what it could take. `x + y ≤ 5e-8`
//   with `10x − v ≥ 5e-7`, x, y, v in [0, 1], is feasible at x = 5e-8, v = 0 and infeasible
//   with x = 0. `min −w` s.t. `x + 1e-6·w ≤ 1000 + 9e-10` with x in [1000, 2000] and w in
//   [0, 1] has the optimum w = 9e-4, not 0, though the slack is a relative 9e-13 of what the
//   row sums; with the coefficient 1e-10 the optimum is w = 1.
// - The missed side (d > 0): the row is violated at every point of the box, least at the
//   point the rule fixes, and by d there. As a violation of the row that is small. But the
//   row comes back from postsolve with the dual d⁰_j/a_ij (the last section of this file),
//   and the pair it returns then has |y_i|·d between its two objectives. `x + y ≤ −5e-8`
//   with x, y in [0, 1] and c = (−1, 2) comes back with y = −1 and a dual objective of
//   5e-8 over the point (0, 0), whose objective is 0; in `x + 1e-6·w ≤ −5e-8` with the cost
//   −1 on w the dual is −1e6 and the gap 0.05. No tolerance in the row's units bounds that
//   product; one in the columns' units does.
//
// So the distance is measured twice.
//
// - σ, in the row's units: `forcingSlackRatio` (1e-12) × the largest of the row bound's
//   magnitude and Σ_j |a_ij·b_j| over the active columns, b_j the working bound that
//   attains the activity bound. What a bound computed as a sum of the row's own terms
//   carries. With every magnitude 0 the test is exact.
// - ρ, the same distance as a range of each column: `forcingRangeRatio` (1e-10) × the
//   smallest |a_ij|·max(1, |b_j|) over the active columns with a_ij ≠ 0. Within ρ the
//   distance is at most 1e-10·max(1, |b_j|) of any column j: the room the fixing takes
//   from the column where the row has slack, and where it is missed a dual objective at
//   most 1e-10·|d⁰_j|·max(1, |b_j|) off (|y_i| = |d⁰_j|/|a_ij| for the column that attains
//   the dual). Against ρ the distance is taken with what is not seen of it, |d| + E (E
//   below, the sum rounded up): the true distance to the bound the model wrote is within
//   E of the d computed, so |d| + E bounds it, and it is the true one that is a range of
//   the columns. The two are judged together and not each against ρ: with each at most ρ
//   the true distance could be 2ρ.
//
// A row further from its bound than σ or ρ is not forcing. Unless P1 calls it infeasible
// it stays as it is, for the engine to judge: `x + y + z ≥ 1e8 + 7` with z fixed at 1e8
// and x, y ≤ 1 is short by 5 at its best point and P1 gives no verdict on it (its
// tolerance counts the 1e8); `1e-8·x + 1e-8·y ≤ −1e-8` with x, y in [0, 1] says x + y ≤ −1
// once an engine has scaled it and passes P1's cheap test (1e-7 against 1e-8).
//
// The test must see what it tests: a d of rounding size is not read off two doubles.
//
// - L_i and U_i are double-double sums (`RowActivity`) of exact products: each product
//   a_ij·b_j enters with its own remainder, so what the pair holds is the sum of the
//   products and not of their rounded values. d takes the low part, with its sign:
//   d = (L_high − ru) + L_low at upper, d = (rl − U_high) − U_low at lower.
//   `x + 1e-14·w ≤ 1000` with x in [1000, 2000] and w in [−1, 1] has L = 1000 − 1e-14, whose
//   high part is 1000 and meets the bound; the slack is all of w ≤ 0, and it is in the low
//   part. `0.1·x + 1e-12·w ≤ fl(0.1·3)` with x in [3, 10] has the slack 2⁻⁵⁵ in the
//   remainder of one product, and it is the room of w up to 2.8e-5.
// - E, what is not seen of d (`forcingBoundRounding(row:atMinimum:)`), in two parts. The
//   rounding that substitutions have left in the row bound: the workspace accumulates it
//   where a fixed column's product leaves a row bound, from the exact remainders of the
//   product and of the difference. The d computed is within E of the true one, so the test
//   takes |d| + E for the distance where it is a range of the columns (ρ above):
//   `3z + x + 1e-18·w ≤ 0.30000000000000004` with z fixed at 0.1 has the stored bound 0 and
//   L = 0, and really is `x + 1e-18·w ≤ 2.8e-17`; E is that 2.8e-17. It is 0 for a row
//   nothing was substituted into and for exact data: `300000·z + x + y ≤ 300000` with z
//   fixed at 1 is `x + y ≤ 0` exactly, and forcing.
//   And what the sum itself has lost (PRE-08.6): a double-double is not exact either, a
//   contribution that enters or leaves rounds in the low part, and `RowActivity` keeps
//   the magnitudes of those roundings per row and side. The allowance of the side tested
//   is added. `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹` with x, y in [1, 2], z in [−5, 1] and
//   w in [0, 1] reads L = 2⁴⁹ where it is 2⁴⁹ − 2⁻⁶⁰: the slack is the room of z, and E
//   is that 2⁻⁶⁰ against ρ = 8.7e-29. The allowance is 0 while the sums are exact, and a
//   sum that has rounded is judged like any E, against ρ: not refused for it.
//
// A slack that the data state (the closing review of group PRE-08, finding 1). Within ρ the range
// that the fixing takes from column j is small for the column. Another row k has |a_kj| times as much
// of it, the objective |c_j| times: `x + y ≤ 1000 + 9e-11` with x in [1000, 2000] and y in [0, 1] is
// within σ and ρ, and beside `1e12·y − v ≥ 50` the 9e-11 of y are 90 of what that row asks for; with
// y at 0 no v ≥ 0 holds it. The rows beside the forcing one cannot be asked how much of it they can
// do without. A tolerance on what they lose is too wide, whatever it is, because a chain of rows
// multiplies it again (`w ≤ 1000·y` loses 9e-8 and `v ≤ 1e9·w` then 90: `a_chain_multiplies_it` in
// `verification/lean/ForcingSlack.lean`); and it is too narrow, because a row that is forcing as
// written has a slack of a part of a unit in its last place as often as not, and where coefficients
// are spread over eight decades a row beside it makes much of that. Of 4,333 forcing rows in 1,995
// planted problems such a tolerance refused 403, and nine problems lost their optimum to the engine.
// So the row is asked, and a slack is given up in two cases:
//
// - it is within what rounding leaves open of the row's own numbers (`openDistance(row:atMinimum:)`),
//   a few units in the last place of its terms, and only where they can have been rounded: whether
//   the model means the slack cannot be read off the row then. A row that is forcing as written in
//   decimals is always within it, and so is one whose bound was summed in doubles from its terms;
//   the 4,333 are, with a slack of at most one such unit. The distance by which this run itself
//   moved the ends of the columns outward, for what they are not known to, is counted with it;
// - or nothing else loses anything (`nothingElseLoses(row:atMinimum:slack:)`): no finite side of
//   another row and not the cost leads any of the columns away from the bound it goes to. Each point
//   of the problem has one then with the columns on these bounds that holds every other row as it did
//   and costs no more: a chain of rows, of any length, has nothing to multiply. The objective alone
//   is the end of every chain, and where its value is known it may lose a part in 1e10 of that.
//
// Any other row with slack stays for the engine. What this still gives up is a slack of the size
// of rounding that the data do state, beside numbers that can have been rounded; it can be multiplied
// (`aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`), and an answer that stands on such a
// row is asked again by its duals (the postsolve's part below, "Where that gap is no rounding"). It makes no
// problem infeasible in mode `.full`: a run that took a row with slack has that verdict checked
// without this rule (`handsOnComputedEnds`, `Presolve.verdict`).
//
// Before any of this the first test, O(1), with P1's tolerance: |d| at most the feasibility
// tolerance × the largest of 1, the magnitudes of the row's bounds and the range U_i − L_i where
// it is finite. It spares the measures, which walk the row, on every other row, and it admits
// none: a row it passes is still measured. With the plain tolerance in its place it refused
// rows of large terms that are forcing as written (the closing review, finding 2: 101 of 2,000
// with coefficients of 1e3 to 1e6). It is there for rounding: what it can still refuse is a row
// that passes σ and ρ, whose terms are more than 1e5 times all three of these magnitudes.
//
// The other side of the row (`rl ≤ L_i + τ`): the forced point must satisfy the whole row,
// not one bound of it. τ is P2's `removalTolerance(row:)`, the feasibility tolerance times
// the smaller of 1 and the largest coefficient magnitude of the row over its active
// columns: what a point may miss a row by where no solve looks at the row again. Absolute,
// never grown by the row's bounds, by `rowShift` or by the contributions (its doc says
// why): `−1e9 ≤ x + y ≤ 50` with x, y in [0, 100] is not forcing, though a τ of 1e-7·1e9
// would find `0 ≥ 50 − 100`. Row bounds that cross, `0.5 ≤ x + y ≤ 0` with x, y in [0, 1],
// have L_i = ru and no verdict of P1 (L_i is not above ru, U_i = 2 is not below rl), and
// the point x = y = 0 misses rl by 0.5: not forcing, the engine judges the row. An
// infinite other side asks nothing. τ is used for nothing else in this rule. One thing goes
// before it: where the terms are so large that rounding leaves more than τ open
// (`openDistance(row:atMinimum:)`), the point may miss the other side by that, up to P1's tolerance
// for the row. `6.04e6·x + 99.6e6·y = 7890680000` with x ≥ 68 and y ≥ 75.1 is forcing as
// written, and in doubles its least is 5.7e-7 below the side it has to reach.
//
// P1's verdict (`activityViolation(row:)`): a row P1 calls infeasible is never forcing. The
// conditions above already keep such a row out (|d| ≤ σ is 1e-12 of a magnitude of which P1's
// verdict lets the feasibility tolerance pass, and the forced point misses the other side by no
// more than P1's tolerance), so the question is a guard that states the rule and costs O(1)
// on a row that passed the first test; it is not asked of the other rows.
//
// A side whose activity reads ∓∞ (an infinite contribution, or one too large to be summed) is
// unknown and never forcing; a side whose row bound is infinite forces nothing. So on a
// forcing side every active column of the row has a finite bound where the activity bound is
// attained.
//
// Both sides at once. Both tests can hold only where the row's bounds and its two activity
// bounds all meet within τ, σ and ρ: columns that are fixed (and not substituted, because
// `.fixedColumns` is off) or row bounds that cross by less than τ. The upper side wins (it
// is tested first): the columns are recorded at the bounds that attain L_i. With
// `.redundantRows` on such a row never reaches P3: both its sides are redundant and P2
// removes it whole.
//
// What P2 leaves. A row that is forcing on one side has its other side redundant. With
// `.redundantRows` on, P2 runs first and has relaxed that side (a `.relaxedRowSide` step) or
// found it infinite; with it off P3 sees the row whole.
//
// The reduction. Rows with two or more active columns, the line P1's test and P2 draw (a row
// with one belongs to the singleton-row rule, which has its own dual postsolve; a row with
// none to the empty-row rule). The row is removed, and every active column of it is fixed at
// the working bound that attains the activity bound — forcing at upper: `xl_j` where
// `a_ij > 0`, `xu_j` where `a_ij < 0`; mirrored at lower — and removed as `fixedColumns()`
// removes a fixed column: its value goes into the bounds of its other active rows and into
// their `rowShift`, its cost into `c0`, and it leaves the activity. A stored zero forces
// nothing: its column stays and only loses the row from its count. Fixing is tightening, so
// what earlier rules judged over the box (P2's removals and relaxed sides, earlier forcing
// rows) stays as it was. What the fixing gives up: where the row has slack, the points that
// used it, which is of each column at most 1e-10·max(1, |bound|) and of the row a relative
// 1e-12 of what it sums, and no more than rounding where anything else would lose by it; where the
// row is missed, nothing on the row (no point of the box
// does better than the fixed one, which misses it by that little) and in the dual what the
// last section of this file bounds. Either is the rounding of the bounds themselves and
// not a tolerance on the model.
//
// Integer columns. Integer rounding runs first in every pass, and in mode `.full` nothing
// changes a bound of an active column between it and this rule, so with `.integerRounding`
// on the bound an integer column is fixed at is an integer. With it off the presolve treats
// the column as v0.1 does a fixed one: whatever its bound is. That alone does not keep the
// rule from losing an integer point: ρ is relative to the bound, and from |b_j| ≥ 1e10 on a
// distance of rounding size can be a whole step of an integer column (the review of group
// PRE-22, finding 1). So an integer column is fixed only where its step is above what the
// distance can be, `|a_ij| > |d| + E` (`forcingFixes(_:reach:)`, which names the proofs):
// in mode `.boundsOnly` a column that fails it is left out of the fixing, in mode `.full`
// its row is left alone. An exactly forcing row (d = 0, E = 0) fixes every column.
//
// In mode `.full` the row and its columns are removed, as this file describes. In mode
// `.boundsOnly` nothing is removed: there `forcingRows()` hands over to
// `forcingRowsAsBounds()` (`PresolveRules+MILP.swift`, M2 of §7.3, group PRE-22), which
// fixes the columns through their bounds and keeps the row; it reads the same test
// (`forcingSide(row:)`) and the same values (`forcedColumns(row:atUpper:)`).
//
// Postsolve (`Presolve.expandPrimal`, `expandDual`, `expandedBasis`; the row's dual is
// PRE-08.2's and is derived in the last section of this file, the basis exchange is
// PRE-08.3's). The step `.forcingRow(row:atUpper:columns:)` lists every forced column with
// its coefficient, the value it took and whether that is its lower bound. Each column gets
// that value and the status `.atLower` or `.atUpper` — never `.fixed`: the original problem
// does not fix it —, the row the dual of §7.2, and the basis one basic column more for the
// one row more: the row's logical or, where the expansion has the duals and the row's dual
// is finite and not 0, the forced column that attains it, with the logical nonbasic at the
// forced bound (the last section of this file). Where the step sits among the steps of its
// pass:
//
// - values: the step writes the values of its own columns, and a column is removed once.
//   No dependence on the order;
// - the dual depends on the order, as it must: the walk is the reduction run backwards,
//   and the dual is that of the problem the step was applied to. It is computed from the
//   duals restored so far. Every row that shares a forced column and was removed after
//   this one (the later steps, undone first: the singleton rows of the same pass among
//   them) has its dual by then, and the rows of the reduced problem have theirs from the
//   start; a row removed before this one is not a row of that problem and still reads 0
//   (the last section says why that is the right sum). What v0.1's steps rely on is kept:
//   a singleton-row step computes the reduced cost of its column from every dual restored
//   when it is undone, and this row's dual is one of them. The forcing row takes from a
//   column's reduced cost only what puts the forced columns on their sides, never a
//   singleton row's share: what is left on the side of a bound that a singleton row made
//   is there for that row to claim, the last and tightest first, as before;
// - statuses: the step writes those of its columns and of its own logical. A forced column
//   is in no later step (it is gone: a row left with it alone is an empty row, not a
//   singleton, and it is never an empty column). It can be in an earlier one, undone after
//   this: a singleton row that tightened the bound the column was then forced onto. That
//   step reads the status written here, as it reads a status of the reduced basis: the
//   column on the bound the row created becomes basic and the row's logical nonbasic, which
//   keeps the count (the original problem has no such bound; the last and tightest of
//   several such rows claims the column). A column forced onto a bound of its own, or onto
//   the side a singleton row did not tighten, keeps `.atLower` or `.atUpper`. The column
//   that this step made basic (it attains a dual that is not 0) is read as basic by such a
//   step: it stays basic, the singleton row keeps its own logical basic, and the row
//   claims nothing of a reduced cost that is 0 by construction. The count stays: this row
//   has the column, that row its logical;
// - the row's own earlier step, if `.redundantRows` is on: `.relaxedRowSide` for the side
//   opposite to the forcing one. It rewrites the logical only where it is nonbasic at the
//   kept side of an original equation. The forcing row's step writes `.fixed` itself when
//   it makes the logical of an equation nonbasic (with `.redundantRows` off there is no
//   relaxed-side step to do it), and the relaxed-side step then finds `.fixed` and leaves
//   it;
// - empty columns: a forced column is never one (it is gone). A column that becomes empty
//   later in the pass — one with a stored zero in this row, or one whose other rows the
//   substituted values turned into singleton or empty rows — goes to the bound its cost
//   prefers, as after any removed row: its reduced cost is its cost less what its
//   singleton rows claim. The dual of this row changes the reduced cost of the forced
//   columns only: a stored zero takes nothing from it.
//
// `reducePrimal` and `reduceBasis` drop the forced columns and the row: neither is in the
// reduced problem.

extension PresolveWorkspace {
    /// Rule P3: every active row with two or more active columns that is forcing
    /// (`forcingSide(row:)`) is removed, and each active column of it is fixed at the working
    /// bound that attains the row's activity bound and removed. Recorded as
    /// `.forcingRow(row:atUpper:columns:)`.
    ///
    /// Forcing at upper, a column with `a_ij > 0` goes to its lower bound and one with
    /// `a_ij < 0` to its upper bound; forcing at lower the other way round. Each is removed
    /// as `fixedColumns()` removes a fixed column: every other active row of the column
    /// takes its entry through `substitute(row:coefficient:value:)` (the bounds move by
    /// `a·value`, `rowShift` grows by `|a·value|`, `rowCount` goes down by one, and what the
    /// arithmetic rounds is accumulated); `c0` takes `c_j·value`; the column leaves the
    /// activity (its working bounds stay the range it had: nothing reads them again);
    /// `removedValue` keeps the value for `expandPrimal`. A stored zero in the row forces
    /// nothing: that column stays and its `columnCount` goes down by one.
    ///
    /// Rows are judged in index order with the activity as it is then: a row that shares a
    /// column with an earlier forcing row is judged with that column substituted.
    ///
    /// One firing of `.forcingRows` is one row removed with the columns it fixed;
    /// `Statistics.rowsRemoved` counts the row and `columnsRemoved` the columns.
    ///
    /// **A row with an integer column whose step the distance can reach is left alone**
    /// (`|a_ij| ≤ reach`, `forcingFixes(_:reach:)`): the row is forcing for that column only
    /// up to a slack that admits its next whole value, and here a column cannot be left
    /// out of the removal. Nothing is removed, no firing. A row without such a column, and
    /// every row of a problem with no integer column, is treated as before.
    ///
    /// **A row that would fix an integer column at a value that is not whole is left alone
    /// too** (MPR-01.4, `leavingValue`: not within `integerSnap` of a whole number):
    /// nothing is removed, no firing. Exactly forcing, such a row leaves no mixed-integer
    /// point (`forcing_up_fractional_no_mfeasible` in `verification/lean/MILPReduction.lean`)
    /// and the engine finds that; within a slack "no point" is not proved, so the rule
    /// does not say it. Within the snap the column leaves at the whole number, and the
    /// step carries that value.
    ///
    /// **A row taken with slack** makes "infeasible" a verdict to be checked, in mode `.full`
    /// (`handsOnComputedEnds`): the slack is of the size of rounding where anything can lose by it, and
    /// the rows beside can multiply that. (In mode `.reduceMILP` the flag also moves the ends that
    /// rows of one column give, and is left to the rules that compute one.)
    ///
    /// - Gate: `rules` holds `.forcingRows`. Where rows and columns may be removed (mode
    ///   `.full`) the rule is as said here; where they may not (mode `.boundsOnly`) this
    ///   function calls `forcingRowsAsBounds()` and does nothing else: the columns are fixed
    ///   through their bounds, the row stays, no step is recorded (PRE-22.5).
    ///
    /// O(rows), plus for each forcing row one walk of the row and of each of its columns.
    mutating func forcingRows() {
        guard removing else { return forcingRowsAsBounds() }
        guard rules.contains(.forcingRows) else { return }
        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {
            guard let side = forcingSide(row: i) else { continue }
            let atUpper = side == .upper
            // A finite activity bound has only finite contributions, so this never trips;
            // if it did, the row would be left to the engine.
            guard var forced = forcedColumns(row: i, atUpper: atUpper) else { continue }
            // An integer column whose step the row's distance can reach is not forced
            // (`forcingFixes(_:reach:)`). Here the row goes with all of its columns, so
            // none can be left out: the row is left alone. A linear program is not asked.
            if lp.hasIntegerColumns {
                let reach = forcingReach(row: i, atMinimum: atUpper)
                guard forced.allSatisfy({ forcingFixes($0, reach: reach) }) else { continue }
                // MPR-01.4: an integer column leaves at a whole value only (`leavingValue`).
                // Within the snap of a whole number it leaves there; where one would leave
                // at any other value the row is left alone, as `forcingRowsAsBounds()`
                // leaves it.
                var whole = true
                for k in forced.indices {
                    guard let value = leavingValue(column: forced[k].column, forced[k].value) else {
                        whole = false
                        break
                    }
                    if value != forced[k].value {
                        forced[k] = Presolve.ForcedColumn(
                            column: forced[k].column, coefficient: forced[k].coefficient, value: value,
                            atLower: forced[k].atLower)
                    }
                }
                guard whole else { continue }
            }

            if !tightensWhereItRemoves && forcingSlack(row: i, atMinimum: atUpper) > 0 { handsOnComputedEnds = true }
            // The row goes first: the columns then move their values into the other rows.
            rowActive[i] = false
            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                columnCount[Int(entry.column)] -= 1
            }
            for column in forced {
                let j = column.column
                // How far the value lies from the bound that made the row forcing: the other
                // rows know it, as in `dominatedColumns()`.
                let moved = isInteger[j] ? 0 : placedRounding(column.value, column: j, atUpper: !column.atLower)
                // No `setBounds` to the value first: nothing reads the working bounds of a
                // removed column, and `deactivate` takes the column out of the activity from
                // the bounds it has (as for an empty column, which also leaves with a range).
                for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                    substitute(row: Int(entry.row), coefficient: entry.value, value: column.value, valueRounding: moved)
                }
                c0 += c[j] * column.value
                deactivate(column: j)
                // The primal postsolve: `expandPrimal` gives the column the bound it took.
                removedValue[j] = column.value
            }
            record(.forcingRow(row: i, atUpper: atUpper, columns: forced), rule: .forcingRows)
            changed = true
        }
    }

    /// The columns that the active row `row`, forcing on the side given, fixes, and where:
    /// each active column with a nonzero stored entry, at the working bound that attains
    /// the row's activity bound. Forcing at upper (`atUpper`), a column with `a_ij > 0` goes
    /// to its lower bound and one with `a_ij < 0` to its upper bound; forcing at lower the
    /// other way round. In the row's stored order. A stored zero forces nothing and is not
    /// listed. `nil` when one of those bounds is not finite (a finite activity bound has
    /// only finite contributions, so that does not happen on a side `forcingSide(row:)`
    /// gave). Where such a bound stands moved outward (mode `.reduceMILP`), the end it was moved
    /// out from, if the row holds there too (`onPlainEnds(_:)`).
    ///
    /// The one place that chooses the bound, read by both forms of the rule: `forcingRows()`
    /// where the row and its columns are removed, `forcingRowsAsBounds()` where they are
    /// kept. Reads the working bounds as they stand and changes nothing. O(row length);
    /// allocates the list.
    func forcedColumns(row i: Int, atUpper: Bool) -> [Presolve.ForcedColumn]? {
        var forced: [Presolve.ForcedColumn] = []
        forced.reserveCapacity(rowCount[i])
        for entry in entries(ofRow: i) {
            let j = Int(entry.column)
            let coefficient = entry.value
            guard columnActive[j], coefficient != 0 else { continue }
            let atLower = (coefficient > 0) == atUpper
            let value = atLower ? xl[j] : xu[j]
            guard value.isFinite else { return nil }
            forced.append(Presolve.ForcedColumn(column: j, coefficient: coefficient, value: value, atLower: atLower))
        }
        return onPlainEnds(forced, row: i, atUpper: atUpper)
    }

    /// The columns `forced` of one row, each at the end its working bound was moved out from
    /// (`placed(column:atUpper:)`, mode `.reduceMILP`), where the row, which leaves with them,
    /// holds there as before: its terms then move by no more than `coarseEnd` together.
    /// `forced` as it is otherwise, unless rule M1 has moved one of the bounds out by all that the numbers of
    /// its row leave open (`coarsePlainEnd(column:atUpper:)`): then each column goes as far towards its end as
    /// computed as the row holds, the same share of the way for all. It is no further out of the end that
    /// the model gives it than that is open by, and no further in than the other columns of the row
    /// are out (`a_forced_column_is_near_its_end` in `verification/lean/OpenEnds.lean`); at the working
    /// bound it would be out by four units of the terms. One walk of the row, and of its columns.
    private func onPlainEnds(_ forced: [Presolve.ForcedColumn], row: Int, atUpper: Bool) -> [Presolve.ForcedColumn] {
        guard !plainLowerEnds.isEmpty || !plainUpperEnds.isEmpty else { return forced }
        var moved = 0.0
        var isCoarse = false
        let near = forced.map { column -> Presolve.ForcedColumn in
            let value = placed(column: column.column, atUpper: !column.atLower)
            isCoarse = isCoarse || coarsePlainEnd(column: column.column, atUpper: !column.atLower) != nil
            moved += Swift.abs(column.coefficient * (value - column.value))
            return Presolve.ForcedColumn(
                column: column.column, coefficient: column.coefficient, value: value, atLower: column.atLower)
        }
        if moved <= coarseEnd { return near }
        guard isCoarse else { return forced }
        let slack = forcingSlack(row: row, atMinimum: atUpper)
        if slack >= moved { return near }
        return zip(forced, near).map { working, plain in
            Presolve.ForcedColumn(
                column: working.column, coefficient: working.coefficient,
                value: working.value + slack / moved * (plain.value - working.value), atLower: working.atLower)
        }
    }

    /// σ's ratio: the distance between a row bound and an activity bound that is rounding
    /// in the row's units, relative to the row's magnitude: 1e-12.
    ///
    /// P3 gives something up on either side of the row bound (the header says what), so no
    /// tolerance of the model applies to the distance: only the rounding of the row bound
    /// and of the working bounds may be ignored. 1e-12 relative is some thousand units in the
    /// last place of the larger of the row bound and the summed contributions: above what a
    /// bound computed as a sum or a quotient carries, far below anything a model states.
    /// (The name is from the slack side, where the allowance began; it is the same on the
    /// missed side.)
    ///
    /// The magnitude is the largest of the row bound's and Σ_j |a_ij·bound_j| over the active
    /// columns at the attaining bounds, with no floor of 1 (a row of zeros is tested
    /// exactly) and without `rowShift`: two substituted columns that cancel, `+1e8` and
    /// `−1e8`, would widen the allowance of a row whose bound is 7. Narrower is the safe
    /// direction here; what substitution rounded is `forcingBoundRounding(row:atMinimum:)`'s.
    static let forcingSlackRatio = CoreConstants.forcingSlackRatio

    /// ρ's ratio: the distance between a row bound and an activity bound that is rounding
    /// as a range of a column, relative to the bound the column is fixed at: 1e-10.
    ///
    /// The distance d is a range |d|/|a_ij| of column j, and that is the unit in which P3's
    /// two losses are counted: the room the fixing takes from the column where the row has
    /// slack, and, through the dual d⁰_j/a_ij that postsolve gives the row, the gap
    /// |d⁰_j|·|d|/|a_ij| between the two objectives where the row is missed. σ does not see
    /// it: a coefficient of 1e-6 makes a distance of 1e-12 of the row a range of 1e-6 of the
    /// column. So the range itself is held to rounding: at most
    /// `forcingRangeRatio`·max(1, |b_j|) for every column, which is |d| ≤ ρ with ρ the ratio
    /// × the smallest |a_ij|·max(1, |b_j|).
    ///
    /// Why 1e-10, and why max(1, |b_j|):
    ///
    /// - it is relative to the bound b_j the column is fixed at, because that is where the
    ///   rounding of a working bound comes from (a singleton row's quotient, a midpoint), and
    ///   absolute below 1, as a bound of 0 has no magnitude to be relative to. The form is
    ///   that of the relative term of `integerSnap(_:)`;
    /// - 1e-10 is some 4e5 units in the last place of the bound: above the few that a bound
    ///   computed by the presolve carries, so that a row which is forcing but for rounding is
    ///   found;
    /// - and it is below the tolerances the presolve applies to the value of a column, at
    ///   their defaults: the feasibility tolerance (1e-7) and `integerSnap`, which is no less.
    ///   The room given up in a column is below what those resolve, and the dual objective
    ///   moves by at most 1e-10·|d⁰_j|·max(1, |b_j|): a relative 1e-10 of |d⁰_j·b_j|, the
    ///   size of the column's own term there (1e-10·|d⁰_j| where the bound is below 1).
    ///
    /// Narrower is the safe direction: the cost is a forcing row that is left to the engine.
    static let forcingRangeRatio = CoreConstants.forcingRangeRatio

    /// σ and ρ of P3's test for one side of the active row `row`, from one walk of the row.
    ///
    /// - `rounding`, σ: `forcingSlackRatio` × the largest of the magnitude of the row bound
    ///   on the side tested (`ru` when `atMinimum`, else `rl`) and the sum of `|a_ij·b_j|`
    ///   over the active columns, b_j the working bound that attains the activity bound (L_i
    ///   when `atMinimum`, else U_i).
    /// - `range`, ρ: `forcingRangeRatio` × the smallest `|a_ij|·max(1, |b_j|)` over the active
    ///   columns with a_ij ≠ 0. `+∞` for a row that has none: a row of stored zeros fixes no
    ///   column, there is no range to give up, and σ alone decides (exactly: the activity
    ///   bound and the sum are 0, so only a row bound of 0 passes).
    ///
    /// O(row length); allocates only for an edited row, whose entries the overlay has.
    /// `forcingSide(row:)` calls it only for a side that passed the first test.
    ///
    /// - Precondition: the row is active and the activity bound of that side is finite (so
    ///   every b_j is).
    func forcingAllowances(row: Int, atMinimum: Bool) -> (rounding: Double, range: Double) {
        precondition(rowActive[row], "a removed row has no allowance")
        var contributions = 0.0
        var smallest = Double.infinity
        for entry in entries(ofRow: row) {
            let j = Int(entry.column)
            let a = entry.value
            guard columnActive[j], a != 0 else { continue }
            // As in `RowActivity`: a > 0 meets the lower bound in the minimum and the upper
            // bound in the maximum, a < 0 the other way round.
            let bound = (a > 0) == atMinimum ? xl[j] : xu[j]
            contributions += Swift.abs(a * bound)
            smallest = Swift.min(smallest, Swift.abs(a) * Swift.max(1.0, Swift.abs(bound)))
        }
        let rowBound = atMinimum ? ru[row] : rl[row]
        return (
            Self.forcingSlackRatio * Swift.max(Swift.abs(rowBound), contributions),
            Self.forcingRangeRatio * smallest
        )
    }

    /// E of P3's test: a bound on the rounding that substitutions have left in the working
    /// bound of row `row` on the side tested (`ru` when `atMinimum`, else `rl`), and on what
    /// the activity sum of that side has lost. The first part is a bound on
    /// the distance of the stored bound from the model's bound less the exact products of
    /// the substituted entries.
    ///
    /// It is what the workspace has accumulated for that bound, `ruRounding[row]` or
    /// `rlRounding[row]`: `substitute(row:coefficient:value:)`, the one place where a fixed
    /// column's product leaves a row bound, adds the magnitude of the exact remainder of
    /// each product (by FMA) and of each difference (by an error-free sum), rounding the
    /// sum up. Nothing is added here: the number is never below the true sum, and it
    /// covers a product that underflows. So E is
    ///
    /// - 0 for a row nothing was substituted into, and for one whose substitutions were all
    ///   exact (integers, dyadic fractions, values of 0, stored zeros), whatever their size:
    ///   a knapsack row of large integers whose capacity is used up is forcing;
    /// - the rounding that did happen otherwise, summed in magnitude (remainders of opposite
    ///   signs do not cancel in it);
    /// - `+∞` where a product or a difference was not finite: never forcing.
    ///
    /// To it is added what the activity sum itself has lost (PRE-08.6): L_i and U_i are
    /// double-double sums, each contribution that enters or leaves rounds in the low part,
    /// and `RowActivity` accumulates the magnitudes of those roundings per row and side
    /// (`minFiniteError` for L_i, the side tested at upper; `maxFiniteError` for U_i). The
    /// exact sum lies within that allowance of the one read, so d does too. It is 0 while
    /// everything has summed exactly and it never shrinks. The two are added with the sum
    /// rounded up (`nextUp`, unless one of them is 0 and the sum exact). In
    /// `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹` (x, y in [1, 2], z in [−5, 1], w in [0, 1])
    /// the sum reads 2⁴⁹ where L is 2⁴⁹ − 2⁻⁶⁰: the slack is all the room of z, and it is
    /// in the allowance, 2⁻⁶⁰ against ρ = 8.7e-29. A sum is not refused for having rounded:
    /// the allowance is judged like the rest of E, against ρ.
    ///
    /// Not in E: the rounding of the model's own numbers (a bound read from a decimal). The
    /// model is what its doubles say.
    ///
    /// A later rule that changes a row bound by arithmetic has to leave its rounding in the
    /// same two arrays (`substitute` says how), or keep its rows from P3.
    ///
    /// O(1).
    func forcingBoundRounding(row: Int, atMinimum: Bool) -> Double {
        let ofTheBound = atMinimum ? ruRounding[row] : rlRounding[row]
        let ofTheSum = atMinimum ? activity.minFiniteError[row] : activity.maxFiniteError[row]
        return ofTheBound == 0 || ofTheSum == 0 ? ofTheBound + ofTheSum : (ofTheBound + ofTheSum).nextUp
    }

    /// The side on which the active row `row` is forcing (rule P3, §7.2), or `nil`. With d the
    /// distance from the row bound to the activity bound, positive where the row is missed
    /// at its best point and negative where it has slack:
    ///
    ///     .upper when   d = L_i − ru,   |d| ≤ σ,   |d| + E ≤ ρ   and   rl ≤ L_i + τ
    ///     .lower when   d = rl − U_i,   |d| ≤ σ,   |d| + E ≤ ρ   and   ru ≥ U_i − τ
    ///
    /// and a slack is within what rounding leaves open of the row's numbers
    /// (`openDistance(row:atMinimum:)`), or nothing else loses anything by the fixing
    /// (`nothingElseLoses(row:atMinimum:slack:)`).
    ///
    /// σ and ρ are rounding in the row's units and as a range of each column
    /// (`forcingAllowances(row:atMinimum:)`), E is what substitution has left in the row
    /// bound (`forcingBoundRounding(row:atMinimum:)`: the d computed is within E of the true
    /// one, so `|d| + E`, rounded up, is what the true distance can be), and τ is the
    /// absolute `removalTolerance(row:)`, for the row's other side at the forced point and
    /// for nothing else (or what rounding leaves open of a row of large terms, where that is more and
    /// within P1's tolerance: `takesItsColumns(row:atMinimum:)`). When both hold the answer is
    /// `.upper`.
    ///
    /// d is taken with the low part of the activity's double-double sum, which holds the
    /// remainders of the products too: `(L_high − ru) + L_low` at upper and
    /// `(rl − U_high) − U_low` at lower, the low part with the sign the activity bound has in
    /// d. Where the two doubles are within a factor of 2 the difference is exact, and a
    /// distance that the high part rounds away is seen. The other side is compared with τ on the
    /// high part, which is not of rounding size, and with what rounding leaves open on both.
    ///
    /// Never forcing: a side whose activity bound reads ∓∞ (unknown); a side whose row bound
    /// is infinite; a row further from its bound than rounding, on either side (P1 or the
    /// engine judges it); a row whose distance, with what substitution has rounded in its
    /// bound, can be more than ρ; a row whose other side the forced point misses by more
    /// than τ; a row with a slack that the data state and that something else would lose by; a row
    /// P1's verdict calls infeasible (`activityViolation(row:)`: implied by the conditions before
    /// it, and asked as a guard).
    ///
    /// The first test (§7.2 P3 names it): |d| of each side against P1's tolerance for the row
    /// (`rowMagnitudeTolerance(row:)`: the feasibility tolerance × the largest of 1 and the
    /// magnitudes of the row's bounds) or against the feasibility tolerance × the range of the
    /// row's activity, if that is finite and more: large terms that cancel leave the bounds of a
    /// row small. With it the other side, against P1's tolerance alone. Only a row with a side that
    /// passes is put to P1 and measured. The test is there to spare the walks of the measures on
    /// every other row, and it takes none: E is not in it, ρ asks for E.
    ///
    /// Reads the activity and changes nothing; says nothing about how many active columns the
    /// row has (the rule asks about rows with two or more). O(1) for a row that fails the
    /// first test, else up to three walks of the row (and P1's where its cheap test trips), and
    /// for a stated slack what `nothingElseLoses(row:atMinimum:slack:)` costs. Allocates only for an
    /// edited row, whose entries the overlay has.
    ///
    /// - Precondition: the row is active.
    func forcingSide(row: Int) -> RowSide? {
        precondition(rowActive[row], "a removed row forces nothing")
        let least = minActivity(row: row)
        let most = maxActivity(row: row)
        // d of each side: not finite where the row bound is infinite or the activity bound
        // unknown, so that no comparison below passes.
        let upperDistance = forcingDistance(row: row, atMinimum: true)
        let lowerDistance = forcingDistance(row: row, atMinimum: false)
        // The first test of §7.2 P3: P1's tolerance does not tell the two bounds apart. It spares
        // the measures of the distance (walks of the row) on every other row and takes none: a
        // side that passes here is still measured by σ and by ρ below.
        let apart = rowMagnitudeTolerance(row: row)
        let range = most - least
        let near = Swift.max(apart, range.isFinite ? feasibility * range : 0)
        let upperCandidate = Swift.abs(upperDistance) <= near && rl[row] <= least + apart
        let lowerCandidate = Swift.abs(lowerDistance) <= near && ru[row] >= most - apart
        guard upperCandidate || lowerCandidate else { return nil }
        guard activityViolation(row: row) == nil else { return nil }
        if upperCandidate && isRounding(upperDistance, row: row, atMinimum: true)
            && takesItsColumns(row: row, atMinimum: true) {
            return .upper
        }
        if lowerCandidate && isRounding(lowerDistance, row: row, atMinimum: false)
            && takesItsColumns(row: row, atMinimum: false) {
            return .lower
        }
        return nil
    }

    /// d of P3's test on one side of the active row `row`, as `forcingSide(row:)` reads it:
    /// `(L_high − ru) + L_low` when `atMinimum` (the upper side), `(rl − U_high) − U_low`
    /// else (the lower side): the low part with the sign the activity bound has in d. Positive
    /// where the row is missed at its best point, negative where it has slack. The one place that
    /// forms it. Not finite (`±∞` or a NaN) where the row bound of that side is infinite or the
    /// activity bound is not known. O(1).
    private func forcingDistance(row: Int, atMinimum: Bool) -> Double {
        atMinimum
            ? (minActivity(row: row) - ru[row]) + activity.minFiniteLow[row]
            : (rl[row] - maxActivity(row: row)) - activity.maxFiniteLow[row]
    }

    /// What the true distance of P3's test can be on one side of the active row `row`:
    /// `|d| + E`, with d the distance read (`forcingDistance(row:atMinimum:)`) and E what
    /// is not seen of it (`forcingBoundRounding(row:atMinimum:)`), the sum rounded up
    /// (`nextUp`, unless a term is 0 and the sum exact). The number `isRounding` compares
    /// with ρ, from the same lines: one source for the test and for the step of an integer
    /// column (`forcingFixes(_:reach:)`). `+∞` or a NaN where d or E is not finite; for a
    /// side `forcingSide(row:)` gave it is finite and at most ρ. O(1).
    ///
    /// - Precondition: the row is active.
    func forcingReach(row: Int, atMinimum: Bool) -> Double {
        forcingReach(ofDistance: forcingDistance(row: row, atMinimum: atMinimum), row: row, atMinimum: atMinimum)
    }

    /// `|distance| + E`, rounded up: a sum with 0 is exact; any other is rounded up.
    private func forcingReach(ofDistance distance: Double, row: Int, atMinimum: Bool) -> Double {
        let seen = Swift.abs(distance)
        let unseen = forcingBoundRounding(row: row, atMinimum: atMinimum)
        return seen == 0 || unseen == 0 ? seen + unseen : (seen + unseen).nextUp
    }

    /// Whether a forcing row whose true distance is at most `reach`
    /// (`forcingReach(row:atMinimum:)`) fixes the column `forced`: every continuous column,
    /// as before, and an integer column only where its step in the row is above the reach,
    /// `|a_ij| > reach`, strictly.
    ///
    /// Why. A row with a slack d fixes an integer column at the bound β_j only where no
    /// other whole value fits: every point of the box that satisfies the side has
    /// `|a_ij|·|x_j − β_j| ≤ d` (`slack_bounds_distance`), so with x_j and β_j whole and
    /// `d < |a_ij|` it is `x_j = β_j` (`slack_below_step_forces_integer`), and fixing those
    /// columns keeps the mixed-integer points and the optimum
    /// (`fixing_forced_integers_same_mfeasible`, `fixing_forced_integers_keeps_opt`, with
    /// β_j inside the column's own bounds). At `d = |a_ij|` the next whole value satisfies
    /// the row and the fixing loses it (`slack_equal_step_not_forced`): the comparison is
    /// strict. The d the test reads is within E of the true one, so `|d| + E < |a_ij|` is
    /// what shows it (`seen_plus_unseen_bounds_slack`); all in
    /// `verification/lean/BoundRulesAsBounds.lean`, section E. ρ does not say it: it is
    /// relative to the bound, and from `|b_j| ≥ 1e10` on it admits a whole step
    /// (`5e-8·x + y ≤ 101000 + 9e-8` with x an integer in [2e10, 2e10 + 1]: the slack 9e-8
    /// is 1.8 steps of x). False for a reach that is a NaN. An exactly forcing row has the
    /// reach 0 and fixes every column. O(1).
    func forcingFixes(_ forced: Presolve.ForcedColumn, reach: Double) -> Bool {
        !isInteger[forced.column] || Swift.abs(forced.coefficient) > reach
    }

    /// Whether `distance`, the d of P3's test on one side of the active row `row`, is
    /// rounding and can be seen to be: `|d| ≤ σ` and `|d| + E ≤ ρ`, the sum rounded up
    /// (`nextUp`, unless a term is 0 and the sum exact) so that its own rounding never lets
    /// a row in. E is what is not seen of d (`forcingBoundRounding(row:atMinimum:)`), so
    /// `|d| + E` bounds the true distance, the one that is a range of the columns. False
    /// for a NaN and for an E of `+∞`. One walk of the row.
    private func isRounding(_ distance: Double, row: Int, atMinimum: Bool) -> Bool {
        let allowed = forcingAllowances(row: row, atMinimum: atMinimum)
        // What the true distance can be.
        let reach = forcingReach(ofDistance: distance, row: row, atMinimum: atMinimum)
        return Swift.abs(distance) <= allowed.rounding && reach <= allowed.range
    }

    // MARK: A slack that the data state

    /// Whether the active row `row`, on one side within σ and ρ of its bound, may take its columns
    /// with it. Two things are asked. The forced point holds the row's other side: within τ
    /// (`removalTolerance(row:)`), or within what rounding leaves open of the row's numbers, up to
    /// P1's tolerance for the row. And the slack, if there is one, is of the size of that rounding and
    /// of what the columns' ends are not known to, or nothing else loses anything (the header says why
    /// nothing between the two will do).
    ///
    /// Up to two walks of the row, and what `nothingElseLoses(row:atMinimum:slack:)` costs for a
    /// slack that is more than that.
    private func takesItsColumns(row: Int, atMinimum: Bool) -> Bool {
        let removal = removalTolerance(row: row)
        let holds = atMinimum
            ? rl[row] <= minActivity(row: row) + removal : ru[row] >= maxActivity(row: row) - removal
        let slack = forcingSlack(row: row, atMinimum: atMinimum)
        if holds && slack == 0 { return true }
        let open = openDistance(row: row, atMinimum: atMinimum)
        if !holds {
            let missed = atMinimum
                ? (rl[row] - minActivity(row: row)) - activity.minFiniteLow[row]
                : (maxActivity(row: row) - ru[row]) + activity.maxFiniteLow[row]
            guard missed <= Swift.min(open.numbers, rowMagnitudeTolerance(row: row)) else { return false }
        }
        return slack <= open.numbers + open.ends || nothingElseLoses(row: row, atMinimum: atMinimum, slack: slack)
    }

    /// The slack of the active row `row` on one side, as the working problem has it: −d and what the
    /// activity sum has lost, rounded up, and 0 where that is not positive
    /// (`forcingDistance(row:atMinimum:)`, `RowActivity`). What substitutions have rounded in the row
    /// bound is not in it: the problem that is handed on has the bound as it stands, and a row left
    /// alone would not get that back. O(1).
    private func forcingSlack(row: Int, atMinimum: Bool) -> Double {
        let distance = forcingDistance(row: row, atMinimum: atMinimum)
        let lost = atMinimum ? activity.minFiniteError[row] : activity.maxFiniteError[row]
        guard distance < lost else { return 0 }
        return distance == 0 || lost == 0 ? lost - distance : (lost - distance).nextUp
    }

    /// What is left open of the distance between the activity bound and the row bound of the active
    /// row `row` on one side: how far apart the two can be in a row that is forcing in the numbers
    /// its doubles stand for.
    ///
    /// `numbers`, for the rounding of the row's own numbers, is the sum of
    ///
    /// - `CompiledLP.roundingFloorUnits`, 4, or one for each entry of the row where that is more, units
    ///   in the last place of the sum of the magnitudes of all terms of the row, Σ_j |a_ij·b_j| over the
    ///   active columns and `shift(row:side:)` for those that have left. A term of two numbers that
    ///   are each off by a relative u = 2⁻⁵³ is off by at most (2u + u²)·|a_ij·b_j|, which is three
    ///   units with the rounding of the bound (`a_row_forcing_as_written_has_a_slack_of_rounding` in
    ///   `verification/lean/ForcingSlack2.lean`); and a bound that was summed in doubles from the
    ///   products of m columns is off by m·u of the sum, less than m units. It is 0 where a double
    ///   holds every one of these numbers as it was typed (`isStoredExactly(_:)`);
    /// - half a unit in the last place of the row bound, and what substitutions have rounded in it.
    ///
    /// So in a row of exact numbers one unit in the last place of the bound is a slack that the data
    /// state.
    ///
    /// `ends` is what this run has put into the activity bound itself: the bounds b_j that a rule moved
    /// outward for what they are not known to, each by its distance from the end as it was computed
    /// (`placed(column:atUpper:)`) and by what is noted against it (`xlDoubt`, `xuDoubt`).
    ///
    /// One walk of the row.
    private func openDistance(row: Int, atMinimum: Bool) -> (numbers: Double, ends: Double) {
        var terms = shift(row: row, side: atMinimum ? .upper : .lower)
        var units = 0.0
        var ends = 0.0
        var areExact = true
        for entry in entries(ofRow: row) where entry.value != 0 {
            let j = Int(entry.column)
            let atLower = (entry.value > 0) == atMinimum
            let bound = atLower ? xl[j] : xu[j]
            units += 1
            // A column that has left may have had no bound there.
            areExact = areExact && Self.isStoredExactly(entry.value) && (!bound.isFinite || Self.isStoredExactly(bound))
            guard columnActive[j] else { continue }
            terms += Swift.abs(entry.value * bound)
            ends += entry.value.magnitude * (bound - placed(column: j, atUpper: !atLower)).magnitude
            ends += termDoubt(column: j, coefficient: entry.value, atMinimum: atMinimum).outside
        }
        let ofTheTerms = areExact ? 0 : Swift.max(CompiledLP.roundingFloorUnits, units) * terms.ulp
        let ofTheBound = atMinimum ? ru[row].ulp / 2 + ruRounding[row] : rl[row].ulp / 2 + rlRounding[row]
        return (ofTheTerms + ofTheBound, ends)
    }

    /// Whether nothing else of the problem loses anything where the columns of the active row `row`,
    /// forcing on one side with the slack `slack`, go to the bounds that attain its activity bound: for
    /// none of them does the way there lead away from a finite side of another active row or from where
    /// the working cost leads. These are the locks of rule P4 without those of the row itself. A point
    /// of the problem with the columns moved to these bounds then holds every other row as it did and
    /// costs no more (`nothing_is_left_to_multiply` in `verification/lean/ForcingSlack2.lean`).
    ///
    /// **The objective may lose a part in 1e10 of its value where that is known.** No row stands behind it
    /// that could multiply the loss. All the columns together cost it at most slack·max_j |c_j|/|a_ij| over
    /// the columns that it leads away (`the_other_way_round` in `verification/lean/ForcingSlack.lean`),
    /// and its value is known where no other active column with a cost has a range: that loss is
    /// then held to `forcingRangeRatio` of the value. `min −x + y` over `5e-8·x + y ≤ 101000 + 9e-8`, x in
    /// [2e10, 2e10 + 1] and y ≥ 1e5, is −19999900001, and −19999900000 with x at 2e10: the same to a part
    /// in 1e10. Beside a z of 2e10 with the cost 1 the two are 99999 and 100000.
    ///
    /// Not asked: a column whose bounds are one number, which does not move, and an integer column,
    /// which is fixed only where its next whole value does not fit (`forcingFixes(_:reach:)`).
    ///
    /// Changes nothing. The row, and the entries of its columns up to the first that loses; all columns
    /// besides where the objective alone does.
    private func nothingElseLoses(row i: Int, atMinimum: Bool, slack: Double) -> Bool {
        var costOfASlackOfOne = 0.0
        var value = c0
        var withACost = 0
        for entry in entries(ofRow: i) where columnActive[Int(entry.column)] && entry.value != 0 {
            let j = Int(entry.column)
            if xl[j] == xu[j] { continue }
            let goesDown = (entry.value > 0) == atMinimum
            if c[j] != 0 {
                value += c[j] * (goesDown ? xl[j] : xu[j])
                withACost += 1
            }
            if isInteger[j] { continue }
            if goesDown ? c[j] < 0 : c[j] > 0 {
                costOfASlackOfOne = Swift.max(costOfASlackOfOne, (c[j] / entry.value).magnitude)
            }
            for other in entries(ofColumn: j) where other.value != 0 {
                let k = Int(other.row)
                guard k != i, rowActive[k] else { continue }
                // The activity of row k falls on the way, or it rises.
                if (other.value > 0) == goesDown ? rl[k].isFinite : ru[k].isFinite { return false }
            }
        }
        guard costOfASlackOfOne > 0 else { return true }
        for j in 0..<lp.n where columnActive[j] && c[j] != 0 {
            if xl[j] == xu[j] {
                value += c[j] * xl[j]
            } else {
                withACost -= 1
                if withACost < 0 { return false }
            }
        }
        return costOfASlackOfOne * slack <= Self.forcingRangeRatio * value.magnitude
    }
}

// MARK: - Postsolve: duals and basis (group PRE-08)
//
// Signs, as the package has them in its minimization form (read from the code, not from a
// textbook):
//
// - the reduced cost is d_j = c_j − Σ_k a_kj·y_k (`CompiledLP.reducedCosts(forDuals:)`; the
//   singleton-row case of `Presolve.expandDual` subtracts the same terms), and the reduced
//   cost of the logical of row k is y_k (logical form [A −I], v0.1 §5.5);
// - a column that is nonbasic at its lower bound has d_j ≥ 0, one at its upper bound
//   d_j ≤ 0 (the singleton-row case hands a row the reduced cost of its column when the
//   row made the lower bound and d_j > 0, or the upper bound and d_j < 0);
// - a row active at its lower side has y_k ≥ 0, one at its upper side y_k ≤ 0 (v0.2 §3.2;
//   in `theDualOfARemovedSingletonRowComesFromTheReducedCost` the row `x − z ≤ 1`, on its
//   bound, gets −1).
//
// The dual of a forcing row i, derived from these. With d⁰_j the reduced cost of a forced
// column j before row i has a dual (`reducedCostWithoutRow`), d_j = d⁰_j − a_ij·y_i.
//
//   Forcing at upper. The row is `a_i·x ≤ ru` with every column at the bound that makes
//   the activity least, so y_i ≤ 0, and
//     a_ij > 0: x_j at its lower bound, d_j ≥ 0  ⟺  a_ij·y_i ≤ d⁰_j  ⟺  y_i ≤ d⁰_j / a_ij
//     a_ij < 0: x_j at its upper bound, d_j ≤ 0  ⟺  a_ij·y_i ≥ d⁰_j  ⟺  y_i ≤ d⁰_j / a_ij
//   (dividing by a negative a_ij turns the inequality round). Each forced column bounds
//   y_i from above, so every y_i ≤ min(0, min_j d⁰_j / a_ij) leaves each d_j on its side.
//   §7.2 takes the one nearest to 0, y_i = min(0, min_j d⁰_j / a_ij).
//
//   Forcing at lower. The row is `a_i·x ≥ rl` with every column at the bound that makes
//   the activity most, so y_i ≥ 0, and
//     a_ij > 0: x_j at its upper bound, d_j ≤ 0  ⟺  y_i ≥ d⁰_j / a_ij
//     a_ij < 0: x_j at its lower bound, d_j ≥ 0  ⟺  y_i ≥ d⁰_j / a_ij
//   so every y_i ≥ max(0, max_j d⁰_j / a_ij) does, and the one nearest to 0 is
//   y_i = max(0, max_j d⁰_j / a_ij).
//
// Both are the formula of §7.2 P3, for either sign of the coefficient.
//
// Why the value nearest to 0, when every value beyond it is dual feasible too: it is the
// only one that comes with a basis. Where y_i ≠ 0 the logical of row i must be nonbasic
// (its reduced cost is y_i), so a forced column must be basic in its place, with d_j = 0.
// The nearest value gives one, the column that attains the minimum (the maximum); any
// value beyond it gives none, and the basis is left with m − 1 basic columns. The row
// `x₁ − 2x₂ ≤ −4` with x₁ in [0, 3], x₂ in [0, 2] and c = (3, 1) is forcing at upper
// (x₁ = 0, x₂ = 2): the ratios are (3, −½), y = −½ gives d = (3.5, 0) and x₂ is basic;
// y = −5 gives d = (8, −9), both on their sides, and no column for the basis.
//
// Which duals d⁰_j reads. The postsolve undoes the steps in reverse. Let P be the problem
// the forcing step was applied to: the original one after the steps recorded before it.
// When the step is undone, the vector of duals the walk carries, indexed by original row,
// holds
//
//   - the duals of the reduced problem, in the rows it kept;
//   - the duals restored so far, in the rows that later steps removed (undone before);
//   - 0 in the rows that earlier steps removed (undone after), and 0 in row i.
//
// The rows of the first two kinds are the rows of P other than i, and their duals are those
// of P with row i removed and the forced columns substituted: the pair the walk has rebuilt
// up to here. The rows of the third kind are not rows of P. What one of them did to a
// forced column is in P as a bound of that column (a singleton row) or as nothing (a
// redundant or an empty row; an earlier forcing row took its columns with it). So the sum
// over every k ≠ i of the original column, with this vector, is the sum over the rows of P,
// and d⁰_j is the reduced cost of column j in P short of row i's term: what the derivation
// above needs. Two cases of a forced column j that is also in a singleton row k:
//
//   - k removed earlier (it made a bound of j: the one j was then forced onto, or the
//     other one). Its dual is still 0 here, rightly: in P that bound is the column's own.
//     The step of k is undone after this one, computes the reduced cost of j with y_i in
//     it, and claims what is left on the side of its bound. Where j attained the minimum
//     nothing is left: d_j = 0 by construction. The arithmetic does not say so: `a·(d⁰/a)`
//     need not be `d⁰` (−1 + 49·fl(1/49) is −1.1e-16), and the step would hand that
//     rounding, over its own coefficient, to row k. Over a coefficient of 1e-10 it is a
//     dual of 1e-6, on a row that has slack where the bound it made is the column's other
//     one. The same holds for a column that ties the minimum without attaining it (the
//     attaining one is the lowest index): its d_j is 0 by construction too. So a
//     singleton-row step claims only a reduced cost above the rounding of its own sum,
//     (entries + 1) × ulp(1) × (|c_j| + Σ_k |a_kj·y_k|) (`Presolve.singletonClaim`, for
//     `expandDual` and the basis expansion alike): −1.1e-16 is below the 1.3e-15 of that
//     column, and nothing has to be remembered about who attained what. On a forced
//     column whose reduced cost is not 0 the step claims as before.
//   - k removed later (the forced columns left k with one column, another one). k is a row
//     of P; its step is undone before this one, and the dual it claimed from its own column
//     enters d⁰_j through the entry a_kj of the original column.
//
// What the distance d of the rule's test costs here (§7.2: the row is forcing within σ and
// ρ of its bound, not exactly). The forced point misses the row by d, or leaves it a slack
// of −d, and the pair that postsolve returns has y_i·(row bound − activity bound) between
// its two objectives: the dual objective is |y_i|·d above the objective of the point where
// the row is missed and |y_i|·|d| below it where the row has slack. With j the column that
// attains the dual and b_j the bound it took,
//
//     |y_i|·|d|  =  |d⁰_j|/|a_ij| · |d|  ≤  |d⁰_j|/|a_ij| · ρ  ≤  1e-10·|d⁰_j|·max(1, |b_j|)
//
// because ρ is 1e-10 × the smallest |a_ij|·max(1, |b_j|) of the row
// (`PresolveWorkspace.forcingRangeRatio`): a relative 1e-10 of |d⁰_j·b_j|, the size of that
// column's own term in the dual objective (1e-10·|d⁰_j| where the bound is below 1). A
// tolerance in the row's units gives no such bound (|y_i| grows as 1/|a_ij|), which is
// why the test has none on d.
//
// Rays (`expandDual(_:objective: false)`). A dual ray proves infeasibility by leaning on
// bounds: a positive entry on the lower bound of its row and a negative one on the upper
// bound, and, with −Σ_k a_kj·y_k in the place of a reduced cost, a positive one on the
// lower bound of column j and a negative one on its upper bound (`CompiledLP.farkasCheck`,
// whose z is the negative of that). These are the sign rules above with c = 0. A ray of
// the reduced problem leans on the bound each forced column took, because the values are
// in its row bounds. So the row gets the same formula with d⁰_j = −Σ_{k≠i} a_kj·y_k: the
// entry nearest to 0 that keeps every forced column leaning on the bound it took. With 0
// in the row's place a forced column whose −Σ has the other sign would lean on its other
// bound, which the reduced problem never used and which may not exist: the mapped ray
// would prove nothing. The value of the proof moves by y_i·(row bound − activity bound),
// the same product as above: nothing for a row that is forcing exactly, up by |y_i|·d
// where the row is missed, down by |y_i|·|d| where it has its rounding of slack, and by at
// most 1e-10·|d⁰_j|·max(1, |b_j|) either way. A proof thinner than that can be lost in
// the mapping. What holds in any case: a mapped ray that no longer certifies loses the
// answer and never gives a wrong certificate, because `farkasCheck` judges the ray on the
// numbers of the original problem. (§7.5 does not require this mapping.)
//
// Where that gap is no rounding (§13.17 item 101; `lossOfForcedRows(at:duals:)`). ρ bounds the gap by the
// reduced cost d⁰_j, and another row of column j can make d⁰_j as large as its coefficient: with
// `0.1·x + y ≤ 100.00000000000004`, x ≥ 1000, and `v ≤ 5e14·y` behind it, `min −v` has d⁰_y = −5e14, and the
// slack of 3.7e-14 is 18.54 between the two objectives. The point holds every bound and the duals every sign,
// so no measure of feasibility sees it, and the optimum of the problem is 18.54 better than the
// point. The rule cannot tell such a row from one that is forcing as written (the first header, "A
// slack that the data state"); the duals can, once they are there. By weak duality no point of the problem is
// better than the objective less Σ_i |y_i|·s_i over the forcing rows (`the_floor_of_an_answer` in
// `verification/lean/ForcedLoss.lean`), and a problem can have one that much better
// (`the_floor_is_reached`) or none at all (`a_loss_can_be_none`). So an answer with more than
// `allowedForcedLoss(objective:)` in that sum is asked again, without the rule: by `Presolve.run` where
// it solved the problem alone, and by the engine, which starts from the basis of the answer, in every
// case (`Simplex.withWhatForcingRowsGaveUp`). In that basis the attaining column is basic and the row
// nonbasic, so its vertex is the one that uses the slack.
//
// What the minimum runs over (`forcingDual`): the forced columns of the step. A stored
// zero of the row is not among them (the rule fixes no column by it), and a coefficient 0
// would be left out: its reduced cost does not depend on y_i, and it cannot be divided by.
// With no column to run over the dual is 0. Comparisons are exact: the dual is 0 unless a
// ratio lies strictly beyond 0, and of equal ratios the lowest column attains it, in
// whatever order the columns are listed. A ratio
// that is not a number makes the dual NaN, and one that is infinite on the binding side
// makes it infinite (`forcingDual` says why neither is hidden).
//
// The basis (PRE-08.3; `Presolve.expandBasis(_:duals:)`). The reduced cost of the row's
// logical is y_i, so the logical cannot be basic where y_i is not 0, and the column that
// attains y_i has the reduced cost 0 and can. The expansion with duals calls `forcingDual`
// on the vector it carries, which is the vector of `expandDual` entry for entry (the same
// values to start from, the same steps, the same two functions), so the dual and the
// attaining column are the same bits in both. Then:
//
//   - the dual is finite and not 0: the attaining column becomes `.basic` and the row's
//     logical nonbasic at the forced bound, `.atUpper` for a row forcing at upper and
//     `.atLower` at lower, `.fixed` where the original row is an equation (rl = ru). One
//     column for one: the count stays m;
//   - the dual is 0: no column attains it, and the logical stays basic. Every forced
//     column is on its side already;
//   - the dual is NaN: no column attains it (`attaining` is nil), the logical stays basic;
//   - the dual is ±∞: a column attains it and is not taken. The dual is not representable
//     (a ratio that overflowed, or the echo of a dual that was infinite already, which
//     says nothing about this row), and no basis can be called optimal for it. The
//     logical stays basic, and the dual vector shows the ∞. (The size of the pivot is not
//     the reason: a dual that is huge and finite is exchanged like any other.)
//
// The basis stays nonsingular. Undone in the order of the walk, every step that brings a
// row back brings one basic column with it, and the determinant of the basis is the one
// before times a number that is not 0:
//
//   - the row's own logical: a column with one entry, in that row. Times ∓1, whatever the
//     columns that are basic already have in the row (a redundant row, a singleton row
//     whose column is basic);
//   - a column j with the entry a_ij ≠ 0 in the row, by the exchange here or where a
//     singleton row carries its column. No column that is basic already has an entry in
//     the row other than a stored zero: the columns that were active when the row was
//     removed are its forced columns, all nonbasic until now (for a singleton row, its
//     one column), and stored zeros. Times a_ij, whatever column j has in the other rows.
//
// The row also has entries in columns that earlier steps substituted. They are not in the
// basis at this point of the walk; they come back later, nonbasic or by the exchange of
// their own row, and what they have in this row then stands above the diagonal. Put the
// rows that came back with their own logical first, then the reduced basis, then the
// other rows with their columns in the order of the walk: the matrix is block triangular.
//
// A singleton row of the attaining column that is undone later finds the column basic. It
// leaves it so, keeps its own logical basic, and claims nothing of the column's reduced
// cost, which is 0 by construction and rounding as computed (`Presolve.singletonClaim`,
// the rule it shares with `expandDual`). A singleton row of another forced column is
// undone as before.
//
// Without duals (PRE-08.4; `expandBasis(_:)`) `forcingDual` is not called: a vector of
// zeros would make a dual out of the costs alone. The logical stays basic and every forced
// column is nonbasic on the bound it took, or basic for the singleton row that made that
// bound. That has m basic columns and is nonsingular whenever the reduced basis is, by the
// argument above (the row brings its own logical), and its forced columns stand on the
// values of `expandPrimal`. Where the row's dual is not 0 it is not dual feasible, the
// logical being basic with that reduced cost: a hint, which the engine that starts from it
// repairs (§7.6).

extension Presolve {
    /// d⁰_j: the reduced cost of the original column `column` before row `row` has a dual,
    ///
    ///     d⁰_j = c_j − Σ_{k ≠ row} a_kj·y_k
    ///
    /// in the sign convention of `CompiledLP.reducedCosts(forDuals:)`: once the row has the
    /// dual y_i the column's reduced cost is `d⁰_j − a_ij·y_i`. The postsolve of a forcing
    /// row (rule P3) takes the row's dual and the column to make basic from the d⁰_j of the
    /// columns the row fixed.
    ///
    /// `y` must be the row duals of the original problem, one entry per original row, as the
    /// reverse walk over the steps holds them when the step that removed `row` is undone:
    /// the duals of the reduced problem in the rows it kept, the duals already restored in
    /// the rows that later steps removed, and 0 in the rows that earlier steps removed
    /// (they are not rows of the problem that step was applied to; the header of this
    /// section says why that is the right sum). Not the duals of the reduced problem as an
    /// engine returns them (`reduced.m` entries). The entry of `row` itself is not read,
    /// whatever it holds: the result is the same before and after the row's dual is written.
    ///
    /// With `objective: false` the cost is left out, `−Σ_{k ≠ row} a_kj·y_k`: the "reduced
    /// cost" of a dual ray, as in `expandDual(_:objective:)`.
    ///
    /// The terms are subtracted in the order of the stored column, as
    /// `reducedCosts(forDuals:)` and the singleton-row case of `expandDual` subtract them.
    /// What that gives, and what it does not:
    ///
    /// - two calls with the same arguments give the same bits, so `expandDual` and the basis
    ///   expansion, which carry the same vector, read the same d⁰_j;
    /// - where `y[row]` is 0 the result is what `reducedCosts(forDuals:)` gives the column:
    ///   the same operations in the same order, the skipped term being an exact ±0 (only
    ///   the sign of a result that is zero can differ);
    /// - once the row has a dual, `d⁰_j − a_ij·y_i` is in general *not* bit-identical to
    ///   the reduced cost that a later step or `reducedCosts(forDuals:)` computes with y_i
    ///   in place: there the row's term is subtracted at its position in the column, not
    ///   last, and `a·(d/a)` need not be `d`. In particular the column that attains the
    ///   row's dual has a recomputed reduced cost of rounding size, not an exact 0, and
    ///   so has a column that ties it: a singleton row undone later claims no reduced cost
    ///   of that size (`singletonClaim`; the header says what for).
    ///
    /// A stored zero contributes 0; every stored entry of the column in `row` is skipped.
    ///
    /// O(stored entries of the column); no allocation.
    ///
    /// - Precondition: `y.count == original.m`, and `column` and `row` are a column and a row
    ///   of the original problem.
    func reducedCostWithoutRow(column: Int, row: Int, y: [Double], objective: Bool = true) -> Double {
        precondition(y.count == original.m, "the duals are those of the original rows")
        precondition(column >= 0 && column < original.n, "not a column of the original problem")
        precondition(row >= 0 && row < original.m, "not a row of the original problem")
        let a = original.a
        var reducedCost = objective ? original.c[column] : 0
        for p in a.colStart[column]..<a.colStart[column + 1] where Int(a.rowIndex[p]) != row {
            reducedCost -= a.values[p] * y[Int(a.rowIndex[p])]
        }
        return reducedCost
    }

    /// The dual of the removed forcing row `row` (rule P3, §7.2) and the column that attains
    /// it:
    ///
    ///     forcing at upper (`atUpper`):   y_i = min(0, min_j d⁰_j / a_ij)
    ///     forcing at lower:               y_i = max(0, max_j d⁰_j / a_ij)
    ///
    /// over the forced columns j of `columns`, with d⁰_j from
    /// `reducedCostWithoutRow(column:row:y:objective:)`. It is the value nearest to 0 that
    /// leaves the reduced cost `d⁰_j − a_ij·y_i` of every forced column on the side of the
    /// bound the column took: ≥ 0 on its lower bound, ≤ 0 on its upper one (derived in the
    /// header of this section, for both sides and both signs of a_ij). The dual is ≤ 0 at
    /// upper and ≥ 0 at lower, the sign of a row active on that side.
    ///
    /// `attaining` is the column whose ratio the dual is: its reduced cost becomes 0, up to
    /// the rounding of `a·(d⁰/a)`, and it is the column a basis takes in the place of the
    /// row's logical. It is `nil` when the dual is 0: no ratio lies strictly beyond 0,
    /// every forced column is on its side already, and the logical stays basic. (And when
    /// the dual is not a number: below.)
    /// Comparisons are exact, with no tolerance: of equal ratios the lowest column index
    /// attains, in whatever order `columns` lists them (the rule records them in ascending
    /// order; the function does not rely on it).
    ///
    /// What is not a finite number stays visible, and no column attains what is not a
    /// number:
    ///
    /// - a ratio that is NaN (a NaN or `∞ − ∞` in `y` or the costs) makes the result
    ///   `(NaN, nil)`, whatever the other columns say: the duals handed in are garbage, and
    ///   a 0 or a finite ratio in their place would hide it;
    /// - a ratio that is ±∞ (an infinite d⁰_j, or a finite one over a coefficient so small
    ///   that the quotient overflows: −1 over 1e-310) is compared like any other. On the
    ///   side that binds it is the result, with its column: the dual is not representable,
    ///   and the caller's finite check sees ±∞. On the other side it bounds nothing and is
    ///   passed over, as the finite ratio it stands for would be.
    ///
    /// What does not enter the minimum: a column with the coefficient 0. The rule records
    /// none (a stored zero fixes no column); its reduced cost does not depend on y_i, and
    /// it cannot be divided by. With no column left to run over the result is `(0, nil)`.
    ///
    /// `y` is the vector `reducedCostWithoutRow` asks for: the row duals of the original
    /// problem as the reverse walk holds them when this row's step is undone. It must hold
    /// duals: a vector of zeros that stands for "no duals were given" would make a dual out
    /// of the costs alone, so the expansion of a basis from statuses must not call this.
    /// With `objective: false` the costs are left out and the result is the row's entry of
    /// a dual ray (the header says why the same formula maps a ray).
    ///
    /// The one place that computes this dual. `expandDual` calls it, and so does the basis
    /// expansion with duals (`expandBasis(_:duals:)`), on the same vector: the two agree
    /// bit for bit. The basis takes `attaining` only for a dual that is finite and not 0.
    ///
    /// O(stored entries of the forced columns); no allocation.
    ///
    /// - Precondition: `y.count == original.m`; `row` and the columns are a row and columns
    ///   of the original problem.
    func forcingDual(
        row: Int, atUpper: Bool, columns: [ForcedColumn], y: [Double], objective: Bool = true
    ) -> (dual: Double, attaining: Int?) {
        precondition(y.count == original.m, "the duals are those of the original rows")
        var dual = 0.0
        var attaining: Int? = nil
        for forced in columns where forced.coefficient != 0 {
            let ratio =
                reducedCostWithoutRow(column: forced.column, row: row, y: y, objective: objective) / forced.coefficient
            // Garbage in stays visible: a NaN would compare false below and leave the dual
            // of the other columns, or 0, in its place.
            if ratio.isNaN { return (.nan, nil) }
            // Strictly beyond the best so far: a ratio of 0 never replaces the 0 the scan
            // starts from. Of equal ratios the lowest column attains, whatever the order of
            // the list (nothing attains a dual of 0: `attaining` is nil there and stays so).
            if atUpper ? ratio < dual : ratio > dual {
                dual = ratio
                attaining = forced.column
            } else if ratio == dual, let lowest = attaining, forced.column < lowest {
                attaining = forced.column
            }
        }
        return (dual, attaining)
    }

    // MARK: What the slack of forcing rows is worth

    /// What the forcing rows of this presolve can have cost the answer `x` with the row duals `y`, both of
    /// the original problem: Σ_i |y_i|·s_i over the rows that rule P3 removed, s_i the slack that `x` leaves on
    /// the side the row was forcing at. 0 for a presolve without such a row. The signs of `y` are not read.
    ///
    /// Where the rest of the pair is complementary, that sum is what lies between its two objectives, and no
    /// point of the problem is better than `x` by more (`the_floor_of_an_answer` in
    /// `verification/lean/ForcedLoss.lean`). It need not be lost: another row can stand in the way
    /// (`a_loss_can_be_none` there), and the duals do not say.
    ///
    /// The rule may have taken a row that stands for another one, and the slack is then not on the row
    /// itself. Where a row had been merged into it (rule P7) and gave the side, the dual is on that row, and
    /// it is read too. Where a slack column had been taken out of it (rule P5), that column makes up the
    /// slack in the answer, and the row is read with the column at the bound that its side counted with.
    ///
    /// The slack is of the size of the rounding of the row's terms, so it is summed as one sum that starts
    /// with the side and keeps what each step rounds away: as the difference of the side and a rounded
    /// activity it would be right to no digit. It counts only where it is there as well when the terms are
    /// taken from the side in plain doubles, as an engine computes it. A slack that is not there then is in the
    /// rounding of a product, and the row is forcing as written: 0.7·1000 is 700 in doubles, and
    /// `0.7·x + y ≤ 700` leaves y nothing at x = 1000, though the double that 0.7 is stored as is less than 0.7 and
    /// makes a slack of 4.4e-14. HiGHS 1.16.1 answers so too, whatever row stands behind y.
    /// O(stored entries + rows + steps), and O(1) for a presolve without a forcing row.
    package func lossOfForcedRows(at x: [Double], duals y: [Double]) -> Double {
        // An answer that does not fit the problem is none of it, and is not measured.
        guard statistics.fired(.forcingRows) > 0, x.count == original.n, y.count == original.m else { return 0 }
        var x = x
        // The side that a row leans on: 1 the upper, −1 the lower one, 0 a row that none of this is about.
        var side = [Double](repeating: 0, count: original.m)
        for step in steps.reversed() {
            switch step {
            case .forcingRow(let row, let atUpper, _):
                side[row] = atUpper ? 1 : -1
            case .duplicateRow(let kept, let removed, let ratio, _, _) where side[kept] != 0:
                side[removed] = ratio > 0 ? side[kept] : -side[kept]
            case .slackColumn(let column, let row, let coefficient, let lower, let upper, _, _) where side[row] != 0:
                x[column] = side[row] * coefficient > 0 ? lower : upper
            default:
                break
            }
        }
        var place = [Int32](repeating: -1, count: original.m)
        var forced: [(row: Int, left: CompensatedSum, inDoubles: Double)] = []
        for i in 0..<original.m where side[i] != 0 && y[i] != 0 {
            let bound = side[i] > 0 ? original.ru[i] : original.rl[i]
            guard bound.isFinite else { continue }
            var left = CompensatedSum()
            left.add(bound)
            place[i] = Int32(forced.count)
            forced.append((i, left, bound))
        }
        guard !forced.isEmpty else { return 0 }
        let a = original.a
        for j in 0..<original.n where x[j] != 0 {
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let k = Int(place[Int(a.rowIndex[p])])
                guard k >= 0 else { continue }
                forced[k].left.add(-a.values[p], times: x[j])
                forced[k].inDoubles -= a.values[p] * x[j]
            }
        }
        var loss = 0.0
        for (row, left, inDoubles) in forced where side[row] * inDoubles > 0 {
            loss += Swift.abs(y[row]) * Swift.max(0, side[row] * left.value)
        }
        return loss
    }

    /// The `lossOfForcedRows(at:duals:)` up to which an answer with the objective `objective` stands as it is:
    /// `CoreConstants.forcedLossTolerance` times max(1, |objective|).
    package static func allowedForcedLoss(objective: Double) -> Double {
        CoreConstants.forcedLossTolerance * Swift.max(1, Swift.abs(objective))
    }

    /// The least objective, in the minimization form, that the row duals `y` of the answer `x` leave open, where
    /// `x` is worse than that by more than `allowedForcedLoss(objective:)`; `nil` where the answer stands. Where
    /// a run of this presolve found one already, that one (`forcedFloor`).
    package func floorOfForcedRows(at x: [Double], duals y: [Double]) -> Double? {
        if let forcedFloor { return forcedFloor }
        let loss = lossOfForcedRows(at: x, duals: y)
        // Less than this is allowed at any objective: nearly every answer ends here.
        guard loss > CoreConstants.forcedLossTolerance else { return nil }
        let objective = original.internalObjective(at: x)
        return loss > Self.allowedForcedLoss(objective: objective) ? objective - loss : nil
    }

    /// Whether an answer with the objective `second` takes the place of one with `first`, whose duals leave
    /// `floor` open (`floorOfForcedRows(at:duals:)`; all three in the minimization form): it is nearer to the floor by
    /// more than `allowedForcedLoss(objective:)`. So a second answer that is no better changes nothing, and
    /// neither does one that is farther beyond the floor than the first is above it: no point is beyond the
    /// floor, and an engine finds one there only within its tolerances.
    package static func isNearer(_ second: Double, than first: Double, to floor: Double) -> Bool {
        Swift.abs(second - floor) + allowedForcedLoss(objective: first) < Swift.abs(first - floor)
    }
}
