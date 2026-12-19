# Fix cycle of PRE-10: the author's report (2026-12-12)

The report of the author of group PRE-10 (Fable 5.2 at xhigh effort) on the fix cycle the
owner asked for ("Repair the three defects first, then apply step 6"), as it was handed
back to the session. The author could not write a report file into its kits; this is its
final message, with the paths rewritten to this folder (`REPAIR-kit/`, `PRE-10.6-kit/`,
`RED-with-step6/`). Cost: 286,976 tokens, 66 tool calls, 25.1 minutes for both phases.
What the session checked of it is in the rows PRE-10.2, 10.3, 10.5, 10.6 and in
`../../redgreen-pre10/repair/`.

## Not as the brief asks

1. **Neither kit has a `report.md`.** The harness refused the file; this message is the
   report of both kits.
2. **The "before" runs of the three whole suites are not the author's.** It compared with
   the session's `whole-after-10.5.log`.
3. **Step 6 leaves 7 tests red that were not red before** (5 simplex, 2 interior point),
   listed below. None is a wrong answer as far as the author read them, but they are red
   and none was edited.
4. **The red run with step 6 covers four tests, not the ray suite.** The two basis tests of
   C and the two existing ray tests were red before any repair. `SlackColumnsRayEngineTests`
   was written after the patch was taken out, so it was only seen red on a stub, with the
   rule switched on by its option.
5. **Two derivations of the author were wrong and were corrected after the red run of B.**
   In `aRayOfTheReducedProblemMovesTheSlacksOfItsRows`, y had no cost and so was itself a
   slack, and the author expected `rayCheck([2, 1, 0])` to be 1 where it is 1/2 (measured
   on the scaled ray). The corrected test was not run again on the stub; no code changed
   for it.
6. **The two tests the brief asks for A are mostly green before the repair.** The
   comparisons with the fixed-column rule and the verdicts held before; only the lines that
   read the new per-side numbers were red (41, 8 and 1 expectations). The three finding
   tests are the red tests of the defect.
7. **P1 still does not refuse the review's second model itself.**
   `rowMagnitudeTolerance(row:)` takes the largest bound magnitude over both sides, and a
   widened bound of −5 − 1e10 is among them. It does not read `rowShift` and a wide P1
   refuses nothing, so the author left it; the empty-row check gives the verdict. Which
   rule gives it the author read, not printed.
8. **An overflowing product differs between the two rules; unchanged, read not run.**
   `substitute` makes `rowShift` +∞ (no empty row is refused afterwards); the widening
   sends the side to ∓∞ and keeps 0 for it.
9. **"Same tolerance as the fixed-column rule" is bit for bit only for a sum of at most two
   terms.** A side reads `rowShift` plus its own number, so three or more terms in another
   order can differ by a rounding. Not tested beyond two.
10. **The simplex now calls the forms of `expandBasis` with the point, so F2 and F3 of the
    review of 10.5 are on the engine's path.** They were not in this cycle and their
    finding tests are still red. The author's engine test passes at 1e-9, but its entries
    are 0.5 to 7; the small entry of F2 (1e-6) is not in it.

## What was built

### A: each side of a row is judged at what was moved into that side

Files: `PresolveWorkspace.swift`, `PresolveRules+Activity.swift`.

- `rowShift` keeps its name, type and meaning (what substitutions moved into both bounds).
  Beside it are `rlWidening` and `ruWidening`: what widenings moved into each bound alone.
- `widen` adds each side's product magnitude to that side's number and no longer touches
  `rowShift`. A side that is or becomes infinite keeps nothing.
- `shift(row:side:)` is `rowShift[row]` plus that side's number. A row no widening touched
  reads `rowShift[row]` bit for bit on both sides.
- Readers of `rowShift` in `Sources/`, and what each reads now:
  - `emptyRowViolation` (called by `emptyRows`) reads `emptyRowTolerance(row:side:)` =
    `feasibility·(1 + shift(row:side:))`: the lower side's for `rl ≤ 0`, the upper side's
    for `0 ≤ ru`.
  - `activityVerdictTolerance(row:atMinimum:)` (called twice by `activityInfeasibility`,
    P1) reads the upper side for `L > ru + τ` and the lower side for `U < rl − τ`.
  - There is no other reader. `substitute` is the only writer of `rowShift`, `widen` of the
    two new numbers.
- The other reading ("a widening adds nothing") was not built. It would fail
  `aFixedSlackLeavesItsRowAsTheFixedColumnRuleDoes` for the 41 of 49 pairs with a·v ≠ 0.
  It would also refuse the four healthy cases of
  `aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt` (a miss of 500 on a side moved by 1e10).
- The author's own tests that pinned one number for both sides were brought up to date:
  `aSlackIsRemovedAndItsRowWidened` (was `rowShift == [8]`; now 8 and 2 by side, `rowShift`
  0), `theRoundingOfAWideningIsAccounted`, `aStoredZeroOfASlackLeavesItsRowWithTheColumn`,
  `aSlackWithAnInfiniteBoundOpensItsRow`.

### C: the simplex passes the point with the basis

Files: `Simplex.swift` (three call sites), doc comments in `Presolve.swift`.

- `postsolvedWithRoundingFloorWarning` expands the basis with `outcome.x` whenever the
  outcome has a point. A run that failed numerically keeps the forms without it.
- Confirmed in the code: an engine outcome is unscaled and of the engine's problem
  (`SimplexEngine.swift`), that problem is `pre.reduced` (also after the second run), and
  the answer's point is `pre.expandPrimal(outcome.x)`. So the point is the reduced
  problem's own, in the space of the basis.
- The two calls on the solved path pass the empty point (the reduced problem has no
  column).
- Every caller of `expandBasis` in `Sources/` is one of these three. The interior point's
  crossover goes through the same function. Branch and bound presolves in `.boundsOnly`,
  an identity mapping.
- The forms without the point stay. Their doc comments now say they give a hint for a slack
  in a row that is not an equation and that an engine passes the point. Their two finding
  tests stay red, as the brief says.

### B: a removed slack moves with a ray

Files: `Presolve.swift`, `Simplex.swift`. Written after the session's message that the
proof compiled.

- `Presolve.slackRay(activity:coefficient:rowLower:rowUpper:)` is the proof's `slackRay`.
- `expandPrimalRay` walks the steps in reverse and gives each removed slack that direction.
  It shares the walk and the `present` flags with `expandPrimal` (`undoSlackColumns`).
- `Presolve.unboundedColumnRay()` returns the presolve's own ray, or `nil` when no column
  was recorded. The simplex uses it in the two places that built the ray by hand.
- Doc comments cite `slack_ray_good`, `slack_ray_row_zero`, `slack_ray_recession`, and for
  the dual ray (a comment only) `slack_farkas_pos`, `slack_farkas_neg`.
- **ρ is compared with exactly 0, no tolerance.** That is the proved rule, and the
  specification gives no tolerance. The consequence is in the doc comment: a ρ that is a
  rounding on the wrong side of 0 is cancelled too, so the slack moves by that rounding
  over |a|, also against a bound. The measured worst excess is below.
- **The interior point builds no ray from `unboundedColumn`.** It answers "unbounded" with
  a point and no ray (`InteriorPoint.swift`, two places). Nothing was changed there.

## Tests, red and green

| Run | Log | Result |
|---|---|---|
| Before any repair, step 6 applied | `RED-with-step6/red.log` | 4 tests, all red |
| A red (stub of the new names) | `REPAIR-kit/red-A.log` | 7 of the author's tests and the 3 finding tests red |
| B red (A and C repaired, `slackRay` returning 0) | `REPAIR-kit/red-B.log` | 3 presolve tests and 1 engine test red |
| Green, `--filter ZTronLPCoreTests.PresolveTests` | `REPAIR-kit/green.log` | 154 pass |
| Finding suite | `REPAIR-kit/findings-after.log` | 3 pass (the three of A), 18 fail |
| New engine suites and the two existing ray tests | `REPAIR-kit/green-engine.log` | 8 pass (2 known issues, as before) |
| Step 6, `PresolveTests` | `PRE-10.6-kit/green.log` | 156 pass |

- In the red run with step 6, P5 fired 805 times on 352 of 400 problems and 193 statuses
  per method did not name their value.
- In the red run of B, 223 of 300 rays were refused with P5 alone and 252 of 337 with every
  rule and P5.
- New tests in `PresolveTests.swift`: A: `aFixedSlackLeavesItsRowAsTheFixedColumnRuleDoes`,
  `aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt`,
  `theVerdictOfP1ReadsWhatMovedIntoTheSideItJudges`; B:
  `aSlackTakesTheDirectionItsRowAsksOfIt`,
  `aRayOfTheReducedProblemMovesTheSlacksOfItsRows`,
  `theRayOfAnImprovingColumnMovesTheSlacksOfItsRows`.
- New suites in `Tests/ZTronLPSimplexTests/`: `SlackColumnsBasisEngineTests.swift` (C) and
  `SlackColumnsRayEngineTests.swift` (B, primal and dual rays).

## The three whole suites (the author's runs in its scratch copy)

| Suite | Before (the session's log) | Repair, no step 6 | With step 6 |
|---|---|---|---|
| Core | 615 tests, 60 issues (18 known) | 621 tests, 56 issues (18 known) | 623 tests, 56 issues (18 known) |
| Simplex | 440 tests, 117 issues (85 known) | 446 tests, 117 issues (85 known) | 446 tests, 116 issues (69 known) |
| Interior point | 90 tests, 8 known issues | no test with an issue | 9 issues (4 known) |

### Tests red with step 6 and not before

Read from the tests and the rule, not instrumented. In each model the column y (or v) has
no cost and one row, so P5 now takes it by default.

1. `aPresolveThatRunsHandsOnAProblemWithoutFactors` (`UnboundedClaimTests.swift:1523`): it
   expects the presolve to change nothing on its model (`isIdentityMapping`, same sizes,
   same matrix). Its line about scale factors still passes.
2. `theRuleDoesNotCarryOverFromWhatPresolveLeaves` (`:1396`): it pins what the presolve
   leaves of `k·y ≥ 0`, `e·x + y = 1` (one singleton row removed, 1 × 2 left). After that
   row y is a slack and goes.
3. `findingF5APublicRayIsNotCheckedOnTheProblemAsGiven` (`:1447`): known issue not
   recorded, both methods. The wrong ray no longer comes back with presolve on.
4. `findingF2AToleratedCrossingIsAnEnginesOwnClaim` (`:1479`): known issue not recorded
   with presolve on, both methods. The answer is no longer "unbounded" there.
5. `findingAColumnThatMayNotEnterIsReadAsOptimality` (`UnenterableColumnTests.swift:59`):
   known issue not recorded 4 times. With presolve on the answer is the optimum.
6. `findingF1TheInteriorPointWithdrawsATrueClaim` (`CrossoverUnboundedClaimTests.swift:126`):
   known issue not recorded 4 times (the four models with presolve on). The answer is
   `.unbounded`, the true claim.
7. `onTheReviewsModelTheInteriorPointAnswersUnbounded` (`:211`): it pins that the answer is
   `.unbounded` and that it is the crossover simplex's, with a ray that passes `rayCheck`.
   With step 6, v and y are slacks and the presolve settles the model alone (w fixed, x the
   improving column). The interior point then answers `.unbounded` on its solved path, with
   a point, no crossover and no ray. The status expectation passes;
   `#require(analysis.crossover?.primalRay)` fails at line 223.

## Measurements (`REPAIR-kit/measure-rays.log`; the same for both methods)

| Family, rule set | Result |
|---|---|
| 300 unbounded problems, P5 alone | 300 engine rays, 0 refused, a removed slack moves in 223, worst excess at tolerance 0: 1.1e-16 |
| 300 unbounded problems, every rule and P5 | 52 engine rays and 285 of the presolve, 0 refused, a slack moves in 252, worst excess 1.1e-16 |
| 300 infeasible problems, P5 alone | 282 reach the engine and all certify with `farkasCheck`; 18 are the presolve's own verdict |
| 300 infeasible problems, every rule and P5 | 277 certify, 0 do not, 23 verdicts of the presolve |
| 400 problems with slacks in rows that are not equations, default presolve with step 6 | 193 wrong statuses per method before the repair, 0 after |

`Scripts/lint.sh` on the final state gives the same lines as after PRE-10.5. No
negative-exponent literal was added in `Sources/`.

## Open, by the author's account

- The seven newly red tests.
- The interior point returns no ray when the presolve settles an unbounded model, and step
  6 makes that path more frequent. `unboundedColumnRay()` now exists, but the interior
  point's answer has no place for it outside a crossover.
- Points 7 to 10 above.

## Not checked by the author

- The three suites on the base state by its own run.
- Targets other than Core, Simplex and Interior point.
- Rays where a slack has a small entry (the family's entries are 0.5 to 2.5).
- A basis from a run that failed numerically.
