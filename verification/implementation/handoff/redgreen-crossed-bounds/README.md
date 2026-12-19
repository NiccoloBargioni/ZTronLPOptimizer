# Bounds that cross, and a row that asks for a value outside its column's bounds

2026-12-14. The owner's word, on the question of §13.17 item 37 (6) (what two rows' bounds
that cross may be read as): "(B) but I'm not an expert in this domain. We have HiGHS as
open source on GitHub to compare against, what about that? And we make the same pick".

## What HiGHS does

Source (master branch, read by a sub-agent; `HPresolve.cpp` verbatim for its first 159,620
of 212,623 characters, `HPresolveUtils.cpp` whole): the tolerance is
`primal_feasibility_tolerance`, 1e-7 by default, taken as an **absolute** number.
`checkColBounds`: bounds that cross by more than it are infeasible. A column fixed by an
equation with one column is substituted, and the other rows on it are then judged as rows
with no column left, in the row's own units.

Run (HiGHS 1.16.1, `/opt/homebrew/bin/highs`, each model with `--presolve on` and `off`;
the models are in `highs/`):

| model | HiGHS | the package since the change |
|---|---|---|
| `z = 1e8`, `z = 1e8 + 1` | infeasible | infeasible |
| `z = 1e6`, `z = 1e6 + 0.01` | infeasible | infeasible |
| `x + y = 1e8`, `x + y = 1e8 + 1` | infeasible | infeasible (with and without P8) |
| `z = 1`, `z = 1 + 5e-8` | optimal | one value |
| `z = 1`, `z = 1 + 1.5e-7` | infeasible | infeasible |
| `z = 1`, `z = 1 + 2e-7` | infeasible | infeasible |
| `z = 1e8`, `z = 1e8 + 4.47e-8` | optimal | one value |
| `z = 1e8`, `z = 1e8 + 2.09e-7` | infeasible | infeasible |
| `3z = 3e8`, `7z = 7e8 + 7` | infeasible | infeasible |
| `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` (either order) | infeasible | infeasible |
| `0.001·z = 1`, `0.001·z = 1 + 5e-8` | optimal | one value |
| `0.001·z = 1`, `0.001·z = 1 + 2e-7` | infeasible | infeasible |
| `3z = 3`, `7z = 7 + 7e-8` | optimal | one value |
| `3z = 3`, `7z = 7 + 7e-7` | infeasible | infeasible |
| `0.1·z = 1e8`, `0.7·z = 7e8` (either order; feasible in intent, z = 1e9) | optimal | one value |
| `0.7·z ≥ 7e8` with `z ≤ 1e9` | optimal | one value |
| a column given with bounds crossed by 5e-8 at 1, 4.47e-8 at 1e8, one unit at 1 | optimal | one value (midpoint) |
| a column given with bounds crossed by 2e-7 at 1, by 1 at 1e8 | infeasible | infeasible |
| **`z = 1e12`, `z = 1e12 + 1.2e-4`** (one unit in the last place); four units | infeasible | **one value** |
| **`0.1·z = 1e11`, `0.7·z = 7e11`** (feasible in intent, z = 1e12) | optimal with presolve; infeasible without | **one value** |
| **`0.7·z = 7e11`, `0.1·z = 1e11`** (the same, other order) | infeasible | **one value** |
| **`1e6·z ≥ 1e6 + 0.05` with `z ≤ 1`** | optimal | **infeasible** |

The four rows in bold are where the package answers otherwise, each pinned by
`CrossedBoundsRuleTests.whereThePackageAnswersOtherwiseThanHiGHS`:

- From 2²⁷ on, four units in the last place are more than 1e-7. The check of a row with no
  column left reads up to four units of what was moved as rounding (the rounding floor of
  §4.3, the owner's decision of 2026-12-12 for that check, so that data that is feasible in
  intent is not refused; `noEmptyRowThatHoldsIsRefused`). HiGHS has no such floor and
  answers differently with and without its own presolve on the model that is feasible in
  intent.
- A row against a bound of the model with a large coefficient: HiGHS lets the bound be
  missed by 5e-8; the package keeps the model's bounds and judges the row, missed by 0.05.

## What was built

1. `CompiledLP.boundsCross`: `lower − upper > tolerance` (was `tolerance·(1 + |lower|)`).
   The one definition: both engines, the simplex driver, P5 and `normalizeBounds` read it.
2. `PresolveWorkspace.singletonRows()`: a row that asks its column for a value outside the
   column's bounds is judged with the column at the end of its bounds nearest to the row,
   as the row with no column left that it is there (`singletonRowHolds`, `emptyRowViolation`).
   It holds: the column is fixed at that end. It does not: infeasible. A row whose own
   bounds cross beyond the definition: infeasible. An integer column under the integer
   rounding keeps the path it had.

The first build was (1) alone. It turned `noEmptyRowThatHoldsIsRefused` red (6 of 2,000
healthy rows refused: a crossing of one unit in the last place at 1.7e10) and disagreed
with HiGHS on 5 of 13 models (`exact-singleton-row-at-the-box-end.out.txt`, part 3); the
rule in the row's own units agrees on 12 of 13, the thirteenth being the model on which
HiGHS answers both ways.

## Applied to the checkout (2026-12-14, 14:13 to 14:20)

By the five scripts below, each first run with `check` (every anchor found once), then the
two new test files copied in; `diff -rq` of the checkout against the scratch copy the rule
was built in: no difference. Then step PRE-16.6 from its kit, rebuilt on top of this rule
(`handoff/redgreen-pre16/step6-kit/`, ten files; the journal: 41 s).

| Run | Red names |
|---|---|
| the checkout before this work | 178, and three `PRE166…Finding…` tests filed after that run: 181 |
| scratch copy, part 1 alone | 183 (`whole-suite-scratch-first-rule.red.txt`) |
| scratch copy, the rule as built, the older tests not yet brought up to date | 182 (`whole-suite-scratch-final-rule.red.txt`) |
| scratch copy, the rule and the tests | 177 (`whole-suite-scratch-final-rule-tests-updated.red.txt`) |
| scratch copy, the rule and step 16.6 | 175 (`whole-suite-scratch-rule-and-step6.red.txt`; one measurement test not yet brought up to date) |
| **the checkout, the rule and step 16.6** | **174** (`whole-suite-checkout-rule-and-step6.red.txt`, `.log.gz`) |

Against the 178: red now and not then, two (`CrossedBoundsEngineFindingTests`, on purpose);
green now and red then, six (the two tests of §13.17 item 27 (b), the four of the promise
of an implied free column over a merge). No compiler warning in the tests' build that was
not there before.

## What the engines answer (not changed by this work)

`CrossedBoundsEngineNoteTests` pins the simplex's answers on fifteen of the models, with and
without presolve. Two findings are held red in `CrossedBoundsEngineFindingTests`, both the
same with the rule as it was (`probe-old-rule.log`):

- `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05`: "optimal" by both methods, with presolve too (the
  presolve says "infeasible"; the answer that comes back is the engine's). HiGHS: infeasible.
- `0.1·z = 1e8`, `0.7·z = 7e8` and `0.001·z = 1`, `0.001·z = 1 + 5e-8`: "infeasible" without
  presolve. HiGHS: optimal.

The interior point was not run on these models.

## Files

- `exact-crossed-bounds.py`, `.out.txt`: exact arithmetic for (1).
- `exact-singleton-row-at-the-box-end.py`, `.out.txt`: exact arithmetic for (2).
- `verification/lean/CrossedBounds.lean` (11 theorems), `SingletonRowAtTheBoxEnd.lean`
  (13 theorems): compiled clean by the session (`lean-*-compile.txt`, both empty).
- `crossed-edits.py`, `crossed-edits-2.py`: the source change, in the order applied.
- `test-edits.py`, `test-edits-2.py`, `test-edits-3.py`: the older tests that pinned the
  rule as it was, in the order applied. Each takes `<package root> check|write`.
- The two new test files are in the package: `Tests/ZTronLPCoreTests/CrossedBoundsRuleTests.swift`,
  `Tests/ZTronLPSimplexTests/CrossedBoundsEngineTests.swift`.
- `red-before-the-change-*.log`: the tests red before; `green-*.log`, `whole-suite-*`: after;
  `checkout-after-the-rule-before-step6-filter.log`, `scratch-step6-on-the-rule-filter.log`:
  the filtered runs between the two applications.
- `probe-old-rule.log`: the simplex on the models with the rule as it was.
- `highs/`: the models (`*.lp`); `healthy/` and `more/` are the later two batches.

## A row against a bound that is not a fixed value (2026-12-14, 16:52 onward)

The closing review of group PRE-16 found the second difference from HiGHS above (a row
against a bound of the model, judged in the row's units with the column at the end of its
bounds) wrong: findings F1 and F2, the interior point and the branch and bound answering
"infeasible" on `1000·z ≥ 1000.000001` with z ≤ 1. It was the session's choice, not the
owner's. Put to the owner; the owner's word: **"Yes, make the same pick as HiGHS there too"**.

### What HiGHS does there

`highs/between/run-between.py`: 504 models, each run with and without HiGHS's presolve, with a
solution file. Seven families, bounds 1 and 1e4, coefficients 1e-3, 0.5, 1, 2, 1e3, 1e6, and
the row asking for 1e-9, 5e-8, 9e-8, 1.2e-7, 2e-7 or 1e-6 more than the bound allows, in the
column's units. `highs/between/models/table.tsv` has every answer, with the gap in exact
arithmetic on the doubles of the model in both units, and whether the verdict came from the
presolve (HiGHS prints "Problem status detected on presolve") or from its simplex afterwards.

| family (72 models each) | HiGHS's presolve says "infeasible" | HiGHS's answer with its presolve | without it |
|---|---|---|---|
| `a·z ≥ a·u + d`, z ≤ u | 36: exactly the gaps above 1e-7 in the column's units | the same 36 | the same 36 |
| `a·z = a·u + d`, z ≤ u | the same 36 | the same 36 | the same 36 |
| `−a·z ≤ −(a·u + d)`, z ≤ u | the same 36 | the same 36 | the same 36 |
| `z ≤ u` by a row, then `a·z ≥ a·u + d` | the same 36 | the same 36 | the same 36 |
| `a·z ≤ a·u − d`, z ≥ u (the mirror image) | the same 36 | 50: those, and 14 from its simplex | 40 |
| the column fixed in the model at u, `a·z ≥ a·u + d` | 41: exactly those with the row missed by more than 1e-7 of its own units | the same 41 | 40 |
| `z = u` by a row, then `a·z ≥ a·u + d` | 26 | 40 | 44 |

- **A column that is not fixed** (the first five families, 360 models): HiGHS's presolve reads
  the gap in the column's units, whatever the coefficient, and calls the model infeasible
  where it is more than 1e-7. Otherwise it reduces the model to nothing.
- Where it reduces, it puts the column at its lower bound as it then stands: the row's value
  for a row that asked for more than the upper bound (all 36 such models of the first
  family), the model's own bound for a row that asked for less than the lower bound (all 22
  of the fifth that it answers "optimal").
- **The fifth family is where HiGHS answers a model and its mirror image differently.** On
  14 models the gap is within 1e-7 in the column's units and the row would be missed by more
  than 1e-7 of its own units at the bound (coefficients 2, 1e3, 1e6). Its presolve reads one
  value and leaves the column at the bound; its log then says "Solving the original LP from
  the solution after postsolve" and its simplex answers "infeasible". On the mirror images
  (first family) the column is at the row's value and the answer is "optimal".
- **A column that is fixed**: judged in the row's units, as built on 2026-12-14 and not
  changed now.
- Large magnitudes (`highs/between/run-large.py`, 64 models, `summary-large.txt`): HiGHS
  compares `value > fl(bound + 1e-7)`. At 1e9 that reads one unit in the last place (1.19e-7)
  as one value and two as infeasible; at 1e12 one unit is infeasible. `0.7·z ≥ 7e11` with
  z ≤ 1e12, feasible in intent, is "infeasible" with its presolve and "unknown" without.

### The rule as built, and applied to the checkout

`PresolveWorkspace.singletonRows()`, for a row that asks its column for a value outside the
column's bounds:

- the column is not fixed, and the gap in the column's units is at most the feasibility
  tolerance: **the column takes the row's value**. The row holds; the bound is missed by the
  gap;
- the column is not fixed, the gap is more than the tolerance, at most four units in the last
  place of the bound, and the row holds with the column at the end of its bounds (the check
  of a row with no column left): the rounding of the data. The column is fixed at that end.
  This is more than the tolerance from 2²⁷ on only;
- the column is fixed: as before, the row is judged in its own units at the column's value;
- otherwise infeasible.

`exact-row-against-a-bound.py` (`.out.txt`): the rule gives the verdict of HiGHS's presolve on
360 of the 360 models; the reading built before gave it on 235 (it refused 76 that HiGHS's
presolve reads as one value, and read 49 as one value that HiGHS's presolve refuses). Of
200,000 rows that are feasible in intent (`a·z ≥ fl(a·U)` with z ≤ U), 8,709 ask for a value
one unit in the last place outside the bounds; the rule refuses none, the plain tolerance
without the floor would refuse 4,094, the form HiGHS evaluates 3,860.

`verification/lean/SingletonRowAgainstABound.lean`: 17 theorems over the rationals, written by
an Opus 5.5 · high agent (66,148 tokens, 80 s) and compiled clean by the session
(`lean-SingletonRowAgainstABound-compile.txt`: the axiom lines only). Among them: a point
within the tolerance of the bounds that holds the row exists exactly where the gap is within
the tolerance (`point_within_tolerance_iff`); the row's value is the one that misses the bound
least; the two readings differ both ways (two theorems with the numbers of F1 and of a small
coefficient); another row of the model loses at most its coefficient times the gap.

### Where the column also stands in another row

The whole suite on the scratch copy with the change (183 red names,
`whole-suite-scratch-row-against-a-bound.*`) turned four older tests red. Each pinned "the
column stays at its bound", the reading built earlier that day:
`PresolveTests.thePromiseOfAnImpliedFreeColumnIsAskedOverTheFinalBounds`,
`PresolveTests.aRowThatAsksForMoreThanItsBoundNoLongerWithdrawsTheFirstRun`,
`PRE16NoteTests.thePointOutsideItsBoundsByRuleSet` and
`ReviewPRE16Step2FindingTests.aPromiseOverTheRemovedColumnHoldsSinceTheColumnStaysInsideItsBounds`.
With the row's value taken, a second row of the column sees a value outside the column's
bounds, and with a large coefficient it moves another column by a large multiple of the gap.
The grid above has no such model: there the column stands in its own row only.

HiGHS on the models of those tests (`highs/between/run-neighbours.py`: four models, eps =
1e-9, 1e-8, 5e-8, 9e-8, 2e-7; `models-neighbours/neighbours.txt`), and the seven solves here
before and with the change (a probe in the scratch copy, eps = 1e-8 and 5e-8:
`neighbours-engines-before.log`, `neighbours-engines-after.log`,
`NeighboursEngineProbe.swift.txt`). x1 is in [0, 1] and the row asks it for 1 + eps. "3" are
the solves through the whole presolve (both simplex methods and the interior point), "4" the
same three without presolve and the branch and bound.

| model | HiGHS, with / without its presolve (eps up to 9e-8) | here before the change | here with it |
|---|---|---|---|
| `x0 + 1e6·x1 = 1e6`, `x1 ≥ 1 + eps`, x0 ≥ 0 | infeasible / infeasible | 3 optimal, 4 infeasible | 7 infeasible |
| the same, the row through `x1 + x2 ≥ 6 + eps`, `x2 = 5` | infeasible / infeasible | 3 optimal, 4 infeasible | 7 infeasible |
| a third column in the equation: `x0 + 1e6·x1 + x3 = 1e6 + 1`, x3 in [0, 1] | optimal / optimal, x1 = 1 + eps | 3 optimal at x1 = 1, 4 infeasible | 3 optimal at x1 = 1 + eps (HiGHS's point), 4 infeasible |
| the model of the review of PRE-16.2: `x1 + 1e-4·x2 = 1`, `x1 − x3 ≥ 1 + eps` | infeasible / optimal | eps 1e-8: 7 optimal; 5e-8: 3 optimal, 4 infeasible | the same |

- On the first two the change gives the answer of HiGHS, and the seven solves agree where
  they did not: `RowAgainstABoundEngineTests.everyEngineAnswersInfeasibleWhereAnEquationCannotFollowTheRowsValue`
  (red on the checkout before the change: `red-before-row-against-a-bound-engines-2.log`).
  Each of the two has a point that misses the row by eps and nothing else (x1 = 1, x0 = 0);
  HiGHS does not take it, with or without its presolve.
- On the last two the verdicts are as they were. The solves without presolve and the branch
  and bound answer "infeasible" where HiGHS answers "optimal" (on the third model both
  ways). **Held red:** `RowAgainstABoundEngineFindingTests.whereTheColumnStandsInAnotherRowTheEnginesGiveOneAnswer`,
  the same eight disagreements before and with the change.
- With the rules of the review of PRE-16.2 (v0.1, P4, P6, P8: not the default rules) the
  presolve answers "infeasible" on the fourth model again, as HiGHS's presolve does; with
  the default rules it answers "solved", x1 = 1 + 1e-8. **The finding of that review is red
  again**, under a new name: `ReviewPRE16Step2FindingTests.aBrokenPromiseOverTheRemovedColumnDoesNotMakeTheModelInfeasible`.
- The four tests were brought up to date by `test-edits-5.py`; two have a new name
  (`aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun` in `PresolveTests`, and the finding
  just named).
- An option, offered and not built: keep the column at its bound where the row holds there
  within its own tolerance, and take the row's value only where it does not. The verdicts on
  the 360 models of the grid would stay; the first two models here would stay "optimal",
  which is not what HiGHS answers.

### Where the answers still differ from HiGHS

1. The rounding floor, as before: from 2²⁷ on, up to four units in the last place are read as
   rounding. `0.7·z ≥ 7e11` with z ≤ 1e12 is one value here. Pinned in
   `CrossedBoundsRuleTests.whereThePackageAnswersOtherwiseThanHiGHS` and
   `RowAgainstABoundTests.fromTwoToThe27thOnFourUnitsAreRounding`.
2. The 14 models of the fifth family: one value here, the row's, and all seven solves answer
   "optimal" (`RowAgainstABoundEngineTests`), as HiGHS does on their mirror images.

### What every engine answers

`RowAgainstABoundEngineTests` (target ZTronLPBranchAndBoundTests) asks seven solves for each
model: both simplex methods and the interior point, each with and without presolve, and the
branch and bound.

- The models of F1 and F2 and two mirror images (gap within the tolerance): seven times
  "optimal". Before the change the interior point and the branch and bound answered
  "infeasible" on all five.
- Five models with the gap beyond the tolerance, four of them with a small coefficient, so
  that the row would be missed by less than 1e-7 of its own units at the bound: seven times
  "infeasible", the solves without presolve too. Before the change the three solves through
  the whole presolve (both simplex methods and the interior point) answered "optimal" on the
  four.
- `0.7·z ≥ 7e11` with z ≤ 1e12: seven times "optimal" at z = 1e12.
- **A finding, held red** (`RowAgainstABoundEngineFindingTests`, two models): on a column that
  is fixed in the model the seven solves do not give one answer. The same six disagreements
  before and after the change (`red-before-row-against-a-bound-checkout.log`).

### The whole suite, and the files

The whole suite on the checkout with the change, 17:32 to 17:39: 181 red names (the 174 of the last whole run, four of the review's seven (F3 twice, F4, F6) and three findings held red since: two engine findings, both older than the change, and the finding of the review of step 16.2, red again;
`whole-suite-checkout-row-against-a-bound.*`). The list tool (`review-pre10/red.py`) gave
180: it missed `theRuleIsTheSolvesOwnTolerances(_:)`, one of the 174, whose issue lines
were garbled by the parallel output and whose line "with 2 test cases failed after" it does
not read. The list on file was made with that line read too.

- `highs/between/`: `run-between.py`, `models/` (with `table.tsv`), `summary.txt`;
  `run-large.py`, `models-large/`, `summary-large.txt`; `run-neighbours.py`,
  `models-neighbours/`.
- `exact-row-against-a-bound.py`, `exact-row-against-a-bound.out.txt`;
  `lean-SingletonRowAgainstABound-compile.txt`.
- `row-against-a-bound-edits.py`: the change to the sources (nine edits in four files);
  `row-against-a-bound.sources.diff`: the same as a diff (`patch -R -p1` takes it back).
  `test-edits-4.py`: `CrossedBoundsRuleTests` and a line in the three finding files of the
  review; `test-edits-5.py`: the four older tests.
- `red-before-row-against-a-bound-core.log` (scratch), `-checkout.log`, `-engines-2.log`
  (checkout): the new tests before the change.
- Not done: no review of this change, no mutants. The interior point and the branch and
  bound were asked on the models named here and no others.
