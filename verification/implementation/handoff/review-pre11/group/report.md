# Closing review of group PRE-11 (rule P6, free column singletons, and its two repairs)

Reviewer: Fable 5.2 at xhigh effort, the reviewer row PRE-11.6 names, "the whole group".
2026-12-13; 289,153 tokens, 46 tool uses, 20.1 minutes by the harness. Saved by the session
from the reviewer's final message; the brief is `brief.md` beside this file. The reviewer
worked in a scratch copy and repaired nothing. What the session did with the report is at
the end.

**Findings of this review: critical 0, high 0, medium 1, low 2.** The group can stand: both
repairs do what they claim on everything measured and the reviewer's `pkg/Sources` is as it
found it (checksums of 116 files compared). One thing needs the owner's decision before it
is called closed: the open finding F1 of PRE-11.3 now returns "optimal, objective +∞"
through both engines by default, on constructed data.

Numbers below are measured unless marked "read, not run".

## Findings (each a red test in `findings/`)

**1. Medium. The interior point's second solve starts a new time limit.**
`InteriorPoint.solve` (private `solve`, `InteriorPoint.swift`) computes
`Deadline.after(seconds: context.timeLimit)` itself and is called again for the solve
without presolve. `Simplex.solveReduced` is handed the first deadline.
- Model: `min x − 1e-9·z`, `x + y ≥ 1`, all ≥ 0; time limit 0.3 s; a listener that takes
  0.6 s over the refused-record warning.
- Simplex: `noSolution(stoppedBy: .timeLimit)` after 0.61 s, both methods. Interior point:
  `optimal` after 0.61 s, both crossovers.
- In practice the overrun is what passed before the second solve began (presolve, the ray
  check, the listener), because the interior point asks before it iterates.
- Test: `ReviewPRE11GroupInteriorPointFindingTests.theSecondSolveKeepsTheTimeLimitOfTheFirst`
  (for `Tests/ZTronLPInteriorPointTests`), 2 issues.

**2. Low, wording. "A unit or more in the last place off the product" is not what the
default keeps.** This is in the header of `PresolveRules+FreeColumnSingletons.swift` ("What
the default leaves").
- With `c_k = fl(c_j·w/a)`, one correctly rounded quotient, so at most half a unit off: 526
  of 4,692 small whole-number cases are kept by `.withinAccountedRounding`, 0 by
  `.withinRoundingFloor`. The first: c_j = 1, a = 3, w = 7, c_k = 2.3333333333333335,
  written 2.78e-16.
- Test: `ReviewPRE11GroupCoreFindingTests.aCostHalfAUnitOffItsProductIsNotKeptIfTheHeaderIsRight`
  (for `Tests/ZTronLPCoreTests`), 1 issue. (The test's comment calls it "finding 3".)

**3. Low, the notes. `Presolve.Options.zeroCost` cannot be set by a caller of the
engines.** `Simplex.swift:228` and `InteriorPoint.swift:133` call `Presolve.run` without
options, so both always run the default case. The switch is reached through
`Presolve.run(_:options:)` only. Neither `notes.md` nor §7.2 says so, and "decide later by
measurement" cannot be done through the engines.
- Test: `ReviewPRE11GroupSimplexFindingTests.aCallerOfTheSimplexCanChooseHowAComputedCostIsReadAsZero`
  (for `Tests/ZTronLPSimplexTests`), 1 issue. It reads the stored properties of `Simplex`,
  since there is no API to compile against. (The test's comment calls it "finding 4".)

## Open matters

**A. The red test `findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees`** (16 issues,
measured).
- It holds three things: z's ray is a true ray that `rayCheck` refuses with excess 0 (3
  lines, still green); the answer with presolve is `unbounded` with that ray (8 issues
  now); two known issues that no longer occur (8 "known issue was not recorded").
- With the first place switched off (mutant Z) it is green again, so it pins the old answer.
- The new behaviour is what §4.1 as revised says: optimal, objective 0, with the warning,
  the same as without presolve.
- The author's proposal drops every statement that the answer is wrong in exact
  arithmetic. Smallest change that keeps the finding: keep the three lines; expect the
  warning; call `theTwoAnswersAgree` outside `withKnownIssue`; keep
  `#expect(with.status == .unbounded)` inside a `withKnownIssue` for STB-01 F1.
- `findingF1TheInteriorPointWithdrawsATrueClaim` is green because the four runs with
  presolve are a withdrawn claim again, so its known issue occurs on all eight runs. That
  is the reason the author gives; it marks four correct answers lost, not a gain.

**B. G2's test** asserts nothing on the code as it stands: all six runs leave at the guard.
It still guards: with the first place switched off it is red with 6 issues. What it meant
is held by:
- `PresolveRayCheckEngineTests.aRecordWhoseRayIsRefusedGetsTheAnswerOfTheRunWithoutPresolve`
  (32 issues under Z);
- `PresolveRayCheckMeasurementTests.theThinFallsAreAWithdrawnClaimAgain` (12 under Z);
- `aRecordWhoseRayPassesIsAnsweredUnboundedWithThatRay` for the positive form.

These are all models presolve settles alone. The second place is held only by the planted
family (mutant Y: 8 and 6 issues there).

**C. Open step-review findings through the default engines.**
- **PRE-11.3 F1 reaches the default answer.** `min x + 1e-300·t`, `x + 1e-300·t = 1e9`,
  x ≥ 0, t free. The objective is 1e9 at every feasible point.
  - Default presolve: status optimal, objective +∞, point [0, +∞], no warning, in all four
    settings (simplex dual and primal, interior point lite and none).
  - Without presolve: the simplex gives a numerical failure; the interior point with lite
    gives optimal 1e9.
  - By the brief's scale this is a wrong answer returned as right, on data that must be
    constructed (an entry near 1e-300).
  - Tests: `anOptimalAnswerThroughAFreeSingletonHasAFinitePoint` in both finding files, 4
    issues each.
- **PRE-11.5 F1 reaches the default basis.** `min x + t`, `1 ≤ x + t + 1024·f ≤ 1 + 2⁻⁵²`,
  f = 1. The row's logical is `.fixed` with presolve and `.atLower` without, both methods.
  Status and objective (−1023) are right. Test:
  `theLogicalOfARangeRowIsNotFixedInTheBasisOfTheAnswer`, 2 issues.
- **PRE-11.1 F1: no answer reached.** The predicate has one reader, the rule, which
  declines such a column (read, not run). The three wording findings touch no answer.

**D. The author's deviations.** None is a defect by itself.
- The threshold in three corners: 464,688 exact zeros swept through `freeSingletonCost`
  (16,245 subnormal quotients, 19,845 underflowed to 0); 0 kept.
- A singleton without cost writes nothing as 0: right, and now held through the rule
  (mutant F).
- The interior point's placement: on a refused record beside an infeasible rest that
  presolve does not see, the simplex answers infeasible in one solve without the warning;
  the interior point solves twice and carries the warning. No answer differed in the 12
  models run. Finding 1 is in how the second solve was built, not in the placement.
- The red runs with a temporary line: reproduced with mutants Z and Y, which turn the
  right tests red.

## Repair A
- **Exact zeros:** none kept in the sweep above.
- **Chain through a written zero:** `min t1 + t2 + x`, `3t1 + 3t2 = 6`, `t2 + x = 4` gives
  optimal 2, point [−2, 4, 0], duals [1/3, 0], 2 basic columns for 2 rows, in both engines
  and both rule sets.
- **"The data's own rounding" is right.** In exact rational arithmetic on a hex dump of
  seeds 2, 37 and 66, the recorded column's exact cost after the eliminations is 0.24,
  −0.42 and −0.55 of a unit in the last place of its cost as given. It is not 0 and has
  the sign of the recorded direction. So the record is true of the data as stored; the
  planted optimum holds only up to the rounding of the cost data.
- **A real cost written as 0 that changes an answer:** none found beyond what §13.17 item
  28 (b) states.
- **Lean:** `FreeColumnSingletonCost.lean` (17 theorems) and `FreeColumnSingletons.lean`
  (19) recompile clean, no `sorry`. `RayCheck.lean` was not rerun.

## Repair B
- **No unchecked path found.** Only the two engines read the record; both callers of the
  postsolve ask first; branch and bound presolves in `.boundsOnly`, where P6 does nothing
  (read, not run). There is no `.reduceMILP` in `pkg/Sources`.
- **Second solve:** one refused warning, the integer warning once, one `.started`,
  `.presolved` and `.finished` (interior point, measured). In the simplex the time limit
  holds across both solves.
- **What it costs, two more instances through P6** (the kinds in the notes are complete,
  the examples are not). "Before" is measured with the first place switched off.
  - `min −x + 1e-12·t`, `x + 1e-9·t = 0`: falls by 1.001 per unit of x. Before: unbounded.
    Now: a withdrawn claim, with and without presolve.
  - `min t + (1 − 1e-9)·x`, `t + x = 2`, x ≥ 0. Before: unbounded. Now: optimal 2 with the
    warning.
- **An objective test relative to the fall's own terms** would pass any one-term fall,
  however small. That includes a cost that is noise in the data as given, so presolve on
  and off would disagree again, and the public ray would fail `rayCheck` again (G2). It
  would still refuse the three seeds, whose terms cancel.

## The rule among the defaults
- 14 models × 2 methods and 8 models × 2 crossovers, with and without presolve: status,
  objective and count of basic columns agree everywhere except the overflow model. This
  covers maximization, a chain, an integer row-mate, a tiny entry and costs of 1e10.
- Four warm-start bases with the singleton nonbasic or the wrong count of basic columns:
  optimal −1 each, 2 of 2 basic.
- `PresolveTests`: 204 pass. `PresolveReviewFindingTests`: 39 issues. Both measurement
  suites pass (seeds 2, 37, 66 solved twice).
- The pass order is P4, P5, P6, empty rows, empty columns (read).

## Gaps in the tests, closed
Each has a diff in `mutants/`, a test in `mutants/tests/` that is green on the code
(`logs/review-tests-on-the-code.txt`) and red on the mutant (`logs/mutant-*.txt`). No
existing test noticed any of the six in the suites run (the ray-check and free-singleton
suites of both engines, `SlackColumnsReviewGapTests`, `UnboundedClaimTests`, the 204 of
`PresolveTests`). The whole suite was not run under any mutant.

| Mutant | Change no test noticed | Test that now notices |
|---|---|---|
| A | `postsolved` answers "unbounded" from a refused record | `aCallerOfPostsolvedThatDidNotAskGetsNoUnboundedFromARefusedRecord` (6 issues) |
| B | the second solve drops the warm start | `theSecondSolveStartsFromTheCallersWarmStart` (2) |
| C | the simplex checks at the default tolerance, both places | `presolvesRayIsCheckedAtTheCallersTolerance` (8) |
| D | the interior point repeats the integer warning | `theSecondSolveSaysEachWarningOnce` (4) |
| E | the interior point checks at the default tolerance | `presolvesRayIsCheckedAtTheCallersTolerance` (7) |
| F | `exactQuotient: false` in the rule | `aSingletonWithoutCostWritesNoCostAsZeroThroughTheRule` (2) |

## Not checked
- Models that arrive scaled, and the run without scaling beside a record.
- A limit hit by the first solve at the second place.
- Branch and bound and the automatic solver end to end.
- The kept-sign and near-zero properties in doubles (only the exact zeros were swept).
- Each row's test against its row, and the repaired step-review findings one by one.
- Comments beyond the ones named above.
- The whole suite: the 145 red names after step 6 are read from the session's list, not
  run.

The review's tests were removed from the reviewer's `pkg/Tests` again; the copies are in
`findings/` and `mutants/tests/`. Probes and their outputs are in `probes/`.

---

## What the session did with this report (2026-12-13)

- Nothing was repaired: the owner's word covered the two repairs and step 6. Every finding
  is a failing test put to the owner.
- Filed as the reviewer wrote them, with a header by the session:
  `Tests/ZTronLPCoreTests/ReviewPRE11GroupCoreFindingTests.swift` (1 test, 1 issue),
  `Tests/ZTronLPSimplexTests/ReviewPRE11GroupSimplexFindingTests.swift` (3 tests, 7 issues),
  `Tests/ZTronLPInteriorPointTests/ReviewPRE11GroupInteriorPointFindingTests.swift` (2
  tests, 6 issues): red in the checkout as reported. The three gap files beside them
  (`…CoreGapTests`, `…SimplexGapTests`, `…InteriorPointGapTests`; 7 tests): green in the
  checkout.
- The six mutants A to F were run by the session in the reviewer's copy
  (`session-mutants.txt`): see that file for each run.
- Recorded in the journal: 3 findings, 0 fixed.
