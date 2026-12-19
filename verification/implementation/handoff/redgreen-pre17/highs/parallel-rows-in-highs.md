# What HiGHS does with two parallel rows whose ends cross (2026-12-14)

Read for the repair of the two findings of rule P7 ("Repair duplicate row findings then
PRE-17"). HiGHS 1.16.1, the installed binary (`/opt/homebrew/bin/highs`) and its source at
the tag `v1.16.1`.

## The source

`highs/presolve/HPresolveParallelRowsAndCols.cpp`, function
`HPresolve::detectParallelRowsAndCols`, the part for rows (read in the browser pane from
`raw.githubusercontent.com/ERGO-Code/HiGHS/v1.16.1/…`; in this release the function is no
longer in `HPresolve.cpp`, which is why two fetches of that file found nothing). In my
words:

- **Which rows are parallel.** Rows of one hash bucket; `rowScale` is the quotient of the
  two rows' largest entries; every entry of the candidate must equal `rowScale` times the
  other row's entry to within `small_matrix_value` (1e-9, absolute). Nothing is kept of the
  difference: a near multiple is merged as if it were exact.
- **Which row stays.** The candidate already in the bucket (`parallelRowCand`) stays; row
  `i`, the one being looked at, is deleted. The ends of row `i` are multiplied by
  `rowScale` into the kept row's units.
- **The verdict.** Where the scaled end of row `i` is tighter than the kept row's and lies
  beyond the kept row's other end by more than `primal_feastol`, the presolve returns
  "primal infeasible". The tolerance is absolute (1e-7) and in the kept row's units; the
  deleted row's units are not looked at.
- **Within the tolerance.** The scaled end is set to the kept row's other end: the kept
  row becomes an equality at its own end. This is the move of the first finding.
- Then `duplicateRow(…)` goes on the postsolve stack and row `i` is deleted.

## The runs

`run-parallel-rows.py` → `parallel/table.tsv`: 2,160 models, each with and without the
presolve. Family A: `a·(p·x) ≤ a·U` and `b·(p·x) ≥ b·(U + g)` for three patterns p, eleven
pairs of scales (a, b) from 1e-3 to 1e6, eight gaps g from 1e-9 to 1e-6, both orders of the
two rows, minimize and maximize. **The half with U = 1e6 is not usable**: x and y are in
[−10, 10], so those models are infeasible by their bounds; my mistake in the grid. What
follows is the half with U = 0 (1,056 models).

- **Rows of one scale (288 models):** the presolve says infeasible exactly where the gap is
  above 1e-7 in the rows' own units: scale 1 from g = 1.2e-7 on, scale 1000 at every g (the
  gap is 1000·g there), scale 0.001 at no g. Without the presolve the answer is the same.
- **Rows of two scales (768 models):** the answer depends on which row comes first and on
  the direction of the objective, and is not monotone in the gap in one case
  (a = 0.001, b = 1000, the lower row first, minimize: infeasible from the presolve at
  g ≤ 9e-8, optimal from g = 1.2e-7 on). On 18 models the presolve says infeasible where
  HiGHS without its presolve answers optimal (`1000x + 1000y ≥ 9e-5` first, `x + y ≤ 0`
  second: the gap is 9e-5 in the kept row's units and 9e-8 in the other's). On 18 others
  the presolve gives no verdict and the simplex that follows says infeasible.
- Where the presolve moves an end and the point it brings back breaks the deleted row,
  HiGHS's answer is still that of the solve without presolve (it solves again after the
  postsolve). This package has no such second solve after a presolve's own move.
- Family C (48 models), a near multiple `x + (1 − d)y`: HiGHS's answers agree with and
  without presolve on all 48. Every model with a point in exact terms is "optimal" (9);
  those without one are "infeasible" (30), except at a gap of 5e-8, inside the tolerance,
  where they are "optimal" too (9).

The three models of the two findings (`run-pre14-findings.py`, `models/pre14-findings.txt`):
gap 0.09 under a far end of −1e6: infeasible, from the presolve; ratio 1000 with a gap of
9e-8: optimal both ways, at x + y = 9e-8; the chain: optimal both ways.

## What the repair takes from it, and what it does not

- Taken: on rows of one scale, the verdict (absolute, above 1e-7 in the rows' units). The
  rule as repaired agrees with HiGHS's presolve on 288 of 288 (`exact-crossed-ends.py`,
  part 1).
- Not taken, and mine: on rows of two scales HiGHS's verdict reads the kept row's units
  alone. The rule as repaired asks for a gap beyond the tolerance in both rows' units, so
  that the answer does not change with the order of the rows. It gives a verdict on 240 of
  the 768 (all infeasible in HiGHS both ways) and leaves the pair on the rest. On no model
  does it say infeasible where HiGHS without its presolve answers optimal (the rule as it
  was: 114).
- Not taken, and mine: the move. HiGHS moves wherever the gap is within 1e-7 in the kept
  row's units. The rule as repaired moves only where both rows stay within their own
  removal tolerance; otherwise it leaves both rows.
- Not taken, and mine: the near multiple. HiGHS merges within 1e-9 and keeps nothing. The
  rule keeps its merge test (now with twice the deviation) and moves the end out by the
  deviation.
