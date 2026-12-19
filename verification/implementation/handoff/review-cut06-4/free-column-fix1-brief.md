# Fix cycle 1 of a high finding of CUT-06.4 (Gomory cuts: a rounding error on a column without bounds)

You repair one defect in a Swift package, tests first. Work **only** in the scratch copy
`/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix` (a full copy of the package as it is
now; build and test there with `swift test --filter …`). Do not write anywhere else except your
delivery folder (below). `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you (the
specification and the Lean files are there). Do not commit, do not download anything, do not start
other agents. Aim for 30 minutes; hand back at 45 minutes whatever the state, saying what is left.

## What the code is
`Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift` builds Gomory mixed-integer cuts with a proof
of validity (specification `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` §6.5
step 4 and rows CUT-06.1 to CUT-06.4, near line 4216). The last function, `gomoryCut(fromRow:…)`:
1. `gomoryRow` gives the cut on shifted variables, Σ γ_j·t_j ≥ 1 − relaxation, every γ_j a double
   ≥ 0 and every t_j ≥ 0 at every point within `bounds`: for a structural column `x_j − l_j` or
   `u_j − x_j`; for the logical of row i (column n + i of the term) `r_i(x) − bound` or
   `bound − r_i(x)`, with r_i(x) = Σ_k a_ik·x_k (`Term.atUpper`, `Term.bound`).
2. `Substitution` (`substituteStructurals`, `substituteLogicals`) writes it on the structural
   columns: Σ c_k·x_k ≥ ρ + C. It holds the computed `coefficient[k]` = ĉ_k with
   `coefficientError[k]` = E_k ≥ |c_k − ĉ_k| for the exact c_k, and `constant` = Ĉ with
   `constantError`. A term on a logical puts γ·a_ik on **every** column of its row.
3. `weakenedCut(of:row:bounds:)` moves every coefficient with E_k ≠ 0 to the weak side and pays
   with the column's bound (`F4c_all_columns_rounded`, `verification/lean/GomorySubstitution.lean`).
   **A column without a finite bound has no weak side: `.unbounded(column:)`.**
4. `Cut.clean` (`Cut.swift`, §6.7): among other things it returns `nil` (→ `.cleaned`) when a
   coefficient below `Cut.floorRatio` × the largest magnitude sits on a column without a finite
   bound.
Read the docs of these four and of `Tableau.sumUpward`, `productUpward`, `quotientUpward`
(`Tableau.swift`) first.

## The defect (high; one red test exists)
A free column (both bounds infinite) that a logical's row touches almost always carries a rounding
error of 2⁻⁵⁵ or so, and the whole cut is refused. Measured on 3,000 generated mixed-integer
problems at the simplex optimum: 213 of the 1,554 rows `gomoryRow` accepts are refused this way,
each on a free **basic** structural column (the row's own free integer column among them); in 163
the coefficient on the free column is an ordinary one, in 50 it is below 1e-3 of the largest (23
of them a cancellation to rounding noise). 155 of 1,025 MIPLIB 2017 instances declare a free column.

Red test: `aRowThatTouchesAFreeColumnKeepsItsCut` in
`Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (a suite of tests that fail on
purpose, one per open finding: 47 tests, 69 issues today). It fails with
`.unbounded(column: 1)`. **Do not edit that file.**

## The repair, decided; build exactly this
**The rounding on a free column is paid by raising the multiplier of a row that holds the column.**
A row side `t = σ·(Σ_j a_ij·x_j − b) ≥ 0` (σ = +1 with b the row's finite lower bound, σ = −1 with
b its finite upper bound) may be added to the left side of a valid cut with any multiplier δ ≥ 0.
Choosing the stored coefficient c′ of the free column k on the side `s = sign(σ·a_ik)` of ĉ_k, at
least E_k away, makes `δ = (c′ − c_k)/(σ·a_ik)` a number in `[0, Δ]`, `Δ = (|c′ − ĉ_k| + E_k)/|a_ik|`,
for which the exact coefficient of the new cut on k **is** c′: no error is left on the free column.
Every other column j of that row and the constant get the unknown δ·σ·a_ij (δ·σ·b): their error
bounds grow by Δ·|a_ij| (Δ·|b|), and `weakenedCut` pays those with the columns' bounds as it does
today. Proved in `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/GomoryFreeColumn.lean`
(read it; cite its theorem names in the docs you write, **only names that are in the file when you
read it**): `R1_delta_nonneg`, `R2_delta_bound`, `R3_exact_on_the_column`, `R4_other_column`,
`R4_constant`, `R5_cut_holds`, `R5_slack`, `R6_no_cost_at_the_side` (a side that is tight at the LP
point costs no violation there), `R7_zero_entry_keeps_a_column` (a column made exact stays exact
when a later row has no entry on it), `R8_wrong_side_fails` (the side matters: the wrong one gives
an invalid cut), `R9_cut_holds_list`, `R10_free_column_paid_by_a_row` (the whole step),
`R11_known_sign_reaches_zero` (R10 with c′ = 0: a coefficient whose sign is known is brought to
exactly 0 by a row of the needed direction), `R12_two_pays_reach_zero` and
`R12_two_pays_reach_zero_mirror` (two rows of opposite directions bring a coefficient of unknown
sign to exactly 0: first to a stored H beyond the interval, then from H to 0),
`R13_repeated_entries`, `R13_repeated_entries_list` (a column that a row holds in several entries
is charged Δ·|a| per entry).

### One new step
A mutating method of `Substitution` (suggested: `payFreeColumns(of gomory: GomoryRow, lp:
CompiledLP, bounds: Bounds) -> Refusal?`, `nil` when nothing is left unpaid; keep to the file's
naming if you find a better one), called in `gomoryCut` after `substituteLogicals` and before
`weakenedCut`; a refusal it returns is the result of `gomoryCut`. `weakenedCut`, `Cut.clean`, the
two substitution steps, `gomoryRow` and everything before it **do not change in code**
(`weakenedCut` keeps its own `.unbounded` for a caller that hands it an unpaid column).

Definitions (n = `lp.n`, m = `lp.m`):
- Column k < n is **free** when `bounds.lower[k] == -.infinity && bounds.upper[k] == .infinity`.
- `largest` = the largest `abs(coefficient[k])` over all columns, taken **once, before any change**;
  `floor = Cut.floorRatio * largest` (the threshold `clean` will apply, to the last roundings).
- A **side** of row i is `(σ: +1, b: bounds.lower[n + i])` when that bound is finite and
  `(σ: −1, b: bounds.upper[n + i])` when that one is; a row has none, one or two (an equality row
  has two, of opposite directions).
- A side **holds** column k with entry a when row i has exactly one entry on column k and it is
  finite and not 0 (read the row from `lp.aT`, as `substituteLogicals` does; a row with two
  entries on k is not used for k). Its **direction** on k is s = +1 when σ·a > 0, −1 when σ·a < 0.
- A side is **of the cut** when `gomory.terms` has a term on column n + i with
  `atUpper == (σ == −1)`. Such a side is tight at the LP point.
- `paid[k]`: set when free column k has been made exact.
- A side is **usable** for k when it holds k and its row has no entry ≠ 0 on any other column m
  with `paid[m]` (R7: a paid column must stay exact).
- Candidates for k: the sides of the rows of column k in `lp.a` (every row that holds k), each
  finite side. **Preference** among usable sides: a side of the cut before any other; then the
  larger |a|; then the lower row; then the lower side before the upper.

`pay(k, side (i, σ, b, a), to c′)`; the caller guarantees `s·(c′ − ĉ_k) ≥ E_k` exactly:
- `distance` = |c′ − ĉ_k| upward: `Tableau.sumUpward(c′, -ĉ_k)` when s > 0,
  `Tableau.sumUpward(ĉ_k, -c′)` when s < 0;
- `Δ = Tableau.quotientUpward(Tableau.sumUpward(distance, E_k), abs(a))`;
- for every entry (j, v) of row i with j ≠ k and v ≠ 0:
  `coefficientError[j] = Tableau.sumUpward(coefficientError[j], Tableau.productUpward(Δ, abs(v)))`
  (one addition per entry; a column the cut did not hold gets an error and so becomes a column of
  the cut, by `columns`);
- `constantError = Tableau.sumUpward(constantError, Tableau.productUpward(Δ, abs(b)))`;
- `coefficient[k] = c′`, `coefficientError[k] = 0`.
A Δ or a sum that is not finite is left to flow into the errors: `weakenedCut` refuses it as
`.notFinite`.

The loop:
```
repeat
    k = the lowest free column with coefficientError[k] != 0        (none: return nil)
    if ĉ_k is not finite, or E_k is not finite, or E_k < 0:  return .notFinite
    up   = the preferred usable side for k with direction +1 (if any)
    down = the preferred usable side for k with direction −1 (if any)
    if neither:  return .unbounded(column: k)
    high = Tableau.sumUpward(ĉ_k, E_k)              // ≥ ĉ_k + E_k
    low  = -Tableau.sumUpward(-ĉ_k, E_k)            // ≤ ĉ_k − E_k
    if Tableau.sumUpward(abs(ĉ_k), E_k) < floor:    // a coefficient `clean` would refuse on a free column: bring it to exactly 0
        if low >= 0, and down exists:        pay(k, down, to: 0)                      // R11
        else if high <= 0, and up exists:    pay(k, up, to: 0)                        // R11
        else if low < 0 && high > 0, and both exist:
                                             pay(k, up, to: high); pay(k, down, to: 0)   // R12
    if k was not brought to 0:
        side = the preferred usable side of both directions together
        pay(k, side, to: its direction is +1 ? high : low)                            // R10
    paid[k] = true
```
Notes on it:
- After `pay(k, up, to: high)` the coefficient is exactly `high > 0` with error 0, so the second
  pay's condition holds (`(−1)·(0 − high) ≥ 0`); `up` and `down` may be the two sides of one
  equality row.
- A small coefficient whose needed direction no row offers is paid the ordinary way and kept;
  `clean` then decides (today it refuses it, by §6.7; that is not this repair's business).
- A row used for k may hold another free column: that column gets an error and is paid in its turn
  (the loop finds it, also when its index is below k), by a row without an entry on k. When there
  is none: `.unbounded(column:)` with **that** column.
- Every pass pays one column and a paid column never gets an error again, so the loop ends after
  at most as many passes as there are free columns.
- Free columns with error 0 are never touched unless a row used touches them. Columns with one or
  two finite bounds are never paid here: `weakenedCut` pays them, with the errors as they are after
  this step.
- No new constant, no threshold besides `floor`, no `.nextUp`/`.nextDown` beyond what the three
  helpers do.

Why it is valid (say it in the doc, with the names): each pay is `R10_free_column_paid_by_a_row`
applied to the cut as it stands (the exact cut after the earlier pays), with the row's side, which
holds at every point within `bounds`; `R4_other_column`/`R4_constant` give the new error bounds
for any Δ at or above the exact one (every operation of Δ and of the spread is rounded upward);
`R7_zero_entry_keeps_a_column` keeps earlier paid columns exact; then `F4c_all_columns_rounded`
applies to what is left exactly as before.

## Order of work (tests first; the owner's rule)
1. Read the code and the Lean file. Run the red test and save the log (it must fail with
   `.unbounded(column: 1)`).
2. Write the tests of the new step **before** it, in a **new file**
   `Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift` as `extension CutTests` (another
   agent is adding a test to `CutTests.swift` at the same time: do not edit `CutTests.swift`,
   `CutTests+ReviewGaps.swift` or `CutReviewFindingTests.swift`; helpers that are `private` in
   those files are not visible to you: write your own, with names that cannot clash, e.g. a
   `free` prefix). Show them red against a stub that pays nothing and returns `nil` (save the
   stub as a diff and the red log). On the step itself, with hand-built `Substitution`s, rows and
   small problems (`denseMIP` in `BranchAndBoundTests.swift` builds one; bounds by
   `GomoryCuts.bounds(of:)` or by hand), every expected double **derived in the comment**
   (dyadic inputs make the arithmetic exact; add one case with a rounding in Δ and one with a
   rounding in the spread, so that "upward" is held: nearest must fail the test):
   - one free column, an ordinary coefficient, one side of the cut: c′, the error 0, every other
     column's new error, the constant's; the four combinations of σ and the sign of a (the
     direction); the stored coefficient lies on the right side by at least E (compare with
     `R8_wrong_side_fails`);
   - a small coefficient of known sign: brought to exactly 0 by a side of the needed direction
     (both signs); with only the other direction: paid the ordinary way and kept;
   - a small coefficient whose interval holds 0: two pays, exactly 0, both rows' columns charged;
     with one direction only: ordinary;
   - an equality row offers both directions; a row with two entries on k is not used; an entry
     0 is not an entry;
   - preference: a side of the cut before a row outside the cut (a basic logical's row); the
     larger |a|; the lower row;
   - two free columns: the second is paid by a row without an entry on the first; a row used for
     the first that holds the second raises the second's error before it is paid; when the only
     rows of the second hold the first: `.unbounded(column: second)`;
   - no row with a finite side holds the column: `.unbounded(column:)`; a coefficient or an error
     that is not finite: `.notFinite`; no free column with an error: the substitution is unchanged
     bit for bit; a free column with error 0 that no row used touches keeps its numbers;
   - a column with a finite bound is never paid here, whatever its error.
   At the level of `gomoryCut` (your own small models; say for each the LP point, the basis and
   why the row is accepted):
   - the model of the red test and at least 20 more of its family (vary the entries and sides so
     that the free column's coefficient is a cancellation in some and an ordinary one in others,
     the free column is the row's own integer column in some, and a side outside the cut is needed
     in some): a cut comes back, is violated at the LP point (say by how much, and assert it), and
     `violation(at:)` is ≤ 1e-9 at every feasible point of a grid with the integer columns integer
     (build the grid from the rows, as `theCutOfARowWithAMissHoldsAtEveryFeasiblePoint` in
     `CutTests.swift` does; a point far out on the free column must be among them, e.g. 1e6 and
     −1e6 where the rows allow it: that is where a wrong coefficient on a free column shows).
3. Build the step and the call. Tests of `CutTests` whose numbers move are **re-derived, not
   weakened**: list each with old → new and the reason (I expect none: no existing test has a free
   column with an error that reaches `gomoryCut`'s result, except
   `theCutsOfTheNetlibProblemsEndToEnd`, whose problems have no free column: its counts must not
   move at all; if one moves, stop and report).
4. `aRowThatTouchesAFreeColumnKeepsItsCut` must pass **unchanged**. Every other test of
   `CutReviewFindingTests` must still fail as before; name every difference in issues or messages
   (your doc edits may touch tests that read the source: report, do not edit).
5. Docs (plain sentences: what is guaranteed, what is assumed, the cost, the Lean names): the new
   step; `gomoryCut` (its steps and the paragraph "What is guaranteed"); `Refusal.unbounded` (it
   has two sources now: the row's case, and a rounding error on a column without bounds that no
   row can pay); the sentence of `weakenedCut`'s doc on a column without a bound; the type doc of
   `Substitution` if it lists the steps. Add a `Cost` line: what the step walks.

## Hard rules
- Validity first. If the repair as specified can give an invalid cut, **stop and report** with a
  failing test; do not design a different repair. The same if it refuses a row that gets its cut
  today.
- No literal constants (the package lints them: `bash Scripts/lint.sh` from the package root; in
  this copy it shows three known lines about `Cuts/Cuts.swift` and two about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift`, and nothing else may appear).
- If a finding turns up on the way, write a failing test for it in your new file under a clearly
  named `// MARK: findings` at the end, mark it with `withKnownIssue` so that the suite stays
  green, and report it first in your final message; do not fix it unless it blocks you.
- Keep to the files' style.

## Done means
- `swift build --build-tests -Xswiftc -warnings-as-errors` complete.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: green (160 tests today, plus yours).
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests'`: 46 failing, the red
  test passing.
- Deliver to `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-free-fix1/`:
  `files/` (a copy, same relative paths under `Sources/…` and `Tests/…`, of every file you changed
  or added), `red-finding.log` (step 1), `red-stub.diff` and `red-new-tests.log` (step 2),
  `green.log` and `findings.log` (the two filters after the change), `lint.log`, one `.diff` per
  changed file against `/Users/admin/Documents/ZTronLPOptimizer` (`diff -u`).
- Final message (plain text, it is all I see; do not write a report file): what you changed per
  file with line counts; the signature of the step; each new test with its hand values and their
  derivation in a line each; the models of the cut-level tests with the violation of each cut;
  anything that moved; anything you found; anything not done; the minutes it took.
