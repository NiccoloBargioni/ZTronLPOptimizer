# Fix cycle 2 of the free columns: the order of the pays

Cycle 1 (`payFreeColumns`) is verified and is in the repository's checkout. This is the second
and last cycle for the same finding. Same rules as cycle 1: work only in
`/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix`, tests first, nothing committed,
nothing downloaded, no agents. Aim at 25 minutes; hand back at 40 whatever the state.

## What the session measured on cycle 1

- The exact check of the finished cuts on the 3,000 generated problems (all bases, solves on
  and off): 22,200 cuts, 672,957 evaluations at feasible integer points in exact fractions,
  **0 violations**. Every cut that existed before has the same bits.
- Of the 213 rows refused at the product's own optimum: 204 have a cut now, 2 are refused by
  the cleaning, **7 are still `.unbounded`**. At the other bases 2,722 rows won their cut
  and 47 are still refused.
- All 7 have two free columns that share rows, and in each the cut exists by cycle 1's own
  mathematics when the columns are paid in another order (or by another row).

## The finding (same finding, what is left of it; high)

`payFreeColumns` pays the free columns from the lowest index up, and gives each the side it
prefers. A row that holds a paid column cannot be used again. So:

1. Where every row of a free column B holds a free column A of a lower index, A is paid first
   and B is left without a row, although paying B first (through a row that holds A, which
   puts an error on A) and A last (through a row of its own) leaves both exact.
2. Where A has a row of its own but prefers a row that holds B (of the cut, or a larger
   entry), B gets an error it did not have, and B's rows all hold A: refused, although A's
   own row would have left B alone.

The red test is in the copy, in `CutReviewFindingTests.swift`:
`twoFreeColumnsThatShareTheirRowsArePaidInTheOrderThatWorks` (problem 1295 of the generated
ones; it fails with `.unbounded(column: 3)`). It must pass **unchanged**.

The three test files `CutTests.swift`, `CutTests+ReviewGaps.swift` and
`CutReviewFindingTests.swift` in your copy were replaced by the checkout's (one more test in
`CutTests.swift`, your red test of cycle 1 moved to the gap tests, the new red test added).
Do not edit them. Your own file `CutTests+FreeColumns.swift` is yours to change.

## The repair, as decided

The pays themselves do not change (`pay(column:by:to:lp:)`, the targets, the two pays to 0,
the rounding). What changes is which columns are paid in which order, and which rows a column
may use.

Definitions, all inside `payFreeColumns`:

- *Free column*: as now (`isFree`).
- *Candidate row of a free column k*: a row with at least one finite side in which k has
  exactly one stored entry that is not 0, and that entry is finite (as `sides(holding:)` has
  it today, without the test on paid columns).
- *T*, the columns that matter: every free column whose `coefficientError` is not 0; and,
  until nothing is added, every free column that has an entry that is not 0 in a candidate
  row of a column of T.
- *Rank*: start with no column ranked. Repeat: take the lowest column of T that has no rank
  and has a candidate row in which every other free column (entry not 0) has a rank; give it
  the next rank (0, 1, 2, …). Stop when no column qualifies.

The step:

1. If any free column with an error that is not 0 has a coefficient or an error that is not
   finite, or an error below 0: `.notFinite`, before anything else (whichever column it is).
2. If a column of T with an error that is not 0 has no rank: `.unbounded(column:)` with the
   lowest such column. Nothing is changed in that case.
3. Pay in **descending rank** (the column ranked last is paid first). At a column's turn:
   - if its error is 0, it is skipped;
   - its *allowed rows* are its candidate rows in which every other free column has a
     **lower** rank than its own (those columns are paid later and take the error). There is
     at least one, by the ranking;
   - among the sides of the allowed rows: the choice as today (to 0 where the coefficient is
     below the floor and the directions exist, else the preferred side: of the cut, larger
     entry, lower row, lower side);
   - a number that is not finite at a column's turn (an overflow of an earlier pay) is
     `.notFinite`, as today.

Why the cut stays valid whatever the ranking does: an allowed row of a column holds no column
of a higher rank, so no column paid earlier. That is the condition cycle 1 already keeps
(`R7_zero_entry_keeps_a_column`), each pay is `R10_free_column_paid_by_a_row` (with
`R11`/`R12` to 0), and the sum of the pays is `R9_cut_holds_list`. **No new mathematics**, so
no new Lean. Keep a check at the pay that the row holds no paid column (a `precondition` or
the filter that is there), so that validity does not rest on the ranking being right.

Do not write in a doc that the ranking finds an order whenever one exists: it is not proved.
Say what it does.

Cost: today's loop scans all n columns once per paid column. Collect the free columns with an
error once; say the cost of the ranking in the doc's "Cost:" line.

## Tests (red first, in `CutTests+FreeColumns.swift`)

Step level, hand values in dyadic numbers as in cycle 1, each shown red before the change:

- the lower column has the row of its own, the higher one's rows all hold it: the higher is
  paid first, the errors by hand (case 1 above);
- a column with a row of its own beside a preferred row that holds another free column
  without an error: its own row is used and the other column keeps error 0 (case 2);
- a chain of three (C's rows hold B, B's rows hold A, A has its own): order C, B, A;
- a free column outside the errors, pulled in by a row: paid after the column that used the
  row; and where it cannot be ranked, the row is not allowed (another row is used, or
  `.unbounded` on the column with the error, nothing changed);
- two free columns held together by both of their rows only: `.unbounded` with the lowest
  column that has an error; the substitution bit for bit as it was;
- `.notFinite` before `.unbounded`, whichever column comes first.

Expectations of cycle 1's tests that change (a refusal's column, an order): change them and
list every one in your report with the reason.

Cut level: add to the family test rows that are refused today for the order, with the
assertions the family has (refused before the step… here: refused by the step as it is,
a cut with the change, the violation floor, holding at the feasible points). Note that a
hand model with two basic free columns in shared rows is usually refused by `gomoryRow`
itself (`eliminate` needs a row whose other columns all have bounds): that is the row's own
refusal and not this fix. `gomoryRow` accepts when the free columns have no entry in the
tableau row. Two generated problems you can take (rows of `denseMIP`, bounds, statuses in the
order x then logicals, the point of the simplex):

- problem 1295: in the red test.
- problem 788, row of column 4: rows `[[2, 0, 0, -0.1, 0.3333333333333333], [4, 0, 1.5,
  0.6666666666666666, 0.125], [5, 0, -0.625, 0.375, 0], [0, -0.1, 4, 0, 4]]`,
  rl `[-inf, 20.916666666666664, 24, -inf]`, ru `[9.8, 20.916666666666664, 25.48999, inf]`,
  xl `[-999999995.75, -inf, -1, -inf, -inf]`, xu `[1000000004.25, 1000000006, -1, inf, inf]`,
  integer columns 1, 2, 3, 4; statuses `[basic, atUpper, fixed, basic, basic, atUpper, fixed,
  atLower, basic]`; point `[4.097058823529412, 1000000006, -1, 7.705882352941171,
  7.129411764705881]`. Today `.unbounded(column: 4)`.
- problem 860, row of column 1 (case 2): rows `[[1, 0, 1, 4], [0, -2, -0.1,
  0.7000000000000001]]`, rl `[7.75, -9.05]`, ru `[7.75, -6.216666666666667]`,
  xl `[-3.5, -inf, -3.5, -inf]`, xu `[inf, inf, 2.25, inf]`, integer columns 1 and 3;
  statuses `[atLower, basic, atUpper, basic, fixed, atLower]`; point `[-3.5, 5.2, 2.25, 2.25]`.
  Today `.unbounded(column: 1)`.

(If a status name differs in the package, the dump's codes were 0 basic, 1 at lower, 2 at
upper, 4 fixed. Check that each model reproduces the refusal before you use it; if one does
not, say so and leave it out.)

## Docs

The doc of `payFreeColumns` (the order, the allowed rows, the refusals, the cost), the
paragraph of `gomoryCut` on the free columns, `Refusal.unbounded` if its wording on this
source changes. Plain sentences, the Lean names that exist.

## Done

- strict build (`swift build --build-tests -Xswiftc -warnings-as-errors`);
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` green (175 today, plus yours);
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel`:
  53 tests, 52 failing, 77 issues, the red test passing; every other issue as before;
- `theCutsOfTheNetlibProblemsEndToEnd` with its counts unchanged;
- deliver to `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-free-fix2/`:
  `files/Sources/…/GomoryCuts.swift`, `files/Tests/…/CutTests+FreeColumns.swift`, the two
  diffs against cycle 1, `red-finding.log`, `red-new-tests.log`, `red-stub.diff` (if any),
  `green.log`, `findings.log`, `build.log`, `lint.log`.

Report: what changed per file, the new tests with their hand values, every changed
expectation of cycle 1, the cut-level models and their violations, anything you found that is
not in this brief (as a finding, with a failing test in your own file's "MARK: findings"
section), and what is not done.
