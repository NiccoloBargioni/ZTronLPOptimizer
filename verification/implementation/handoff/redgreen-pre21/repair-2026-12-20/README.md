# PRE-21: the repair of rule M1 and step 21.6 (2026-12-20)

On the owner's word of 2026-12-20: "Resume PRE-21.6 from specification, and then run the due
review. There were 4 problems from MIPS failing. If that can be fixed now (not in the future
checklist), it should be." The session read it as the go-ahead for (a) and (b) of
specification §13.17 item 42, the causes of the four wrong answers of branch and bound, and
took (c), the parameter, for the tests that lose their situation (its own reading).
**Nothing is committed** but the Lean file's section, which the owner's rule on Lean files
covers and which is still to be committed by explicit path.

## What was built, in order

1. **HiGHS first.** `highs-source/rounding-lines.txt`: HiGHS rounds an integer column's
   tightened bound as `floor(value + feastol)` and `ceil(value − feastol)`, in its presolve
   (`HPresolve.cpp`) and in its search (`HighsDomain.cpp`). `HighsDomain-changeBound-excerpt.txt`:
   a bound that crosses the column's other bound by no more than the tolerance is moved
   onto that bound; beyond it the node is infeasible.
2. **Exact arithmetic.** `snap-probe.py`, `snap-probe.txt` (fractions; 20,000 models per
   range). Exact integer points cut off: the row's 1e-9, 26 to 54 of 20,000 in every range
   from 1e7 on; the tolerance alone (HiGHS), 44 to 52 from 1e9 on; the tolerance with rule
   6's term (item 42 (a) as offered), 41 and 44 from 1e10 on; with two units in the last
   place as a third term (as built), none up to 1e12. Points within the tolerance of the
   row: kept at coefficient 1 and above by every snap but the row's; cut off behind
   coefficients below 1 by all of them (2,634 of 20,000 for coefficients in [0.05, 1],
   18,279 of 20,000 in [0.001, 0.05], as built).
3. **Lean.** `verification/lean/BoundTightening.lean`, section 8 (9 theorems; Opus 5.5 ·
   high, 67,890 tokens, 35 s; compiled by the session with the 4.36.0 binary, exit 0:
   `lean-compile-4.36.0.txt`). `snap_fails_when_tolerance_and_error_add_up` is where the
   claim stops: a snap that covers the tolerance and the rounding each alone does not cover
   their sum.
4. **Tests before the code.** `Tests/ZTronLPCoreTests/BoundTighteningRepairTests.swift`
   (6 tests) and the three finding tests of 2026-12-15: 8 of 9 tests red against the rule as
   rows 21.2 and 21.4 had it, 33 issues (`red-before-the-repair.log`); 26 tests of the four
   suites green after (`green-after-the-repair.log`), the three finding tests unchanged.
5. **The code.** `PresolveRules+MILP.swift`: `boundTighteningSnap(_:)` = max(feasibility
   tolerance, `integerSnap(value)`, 2 ulp of the value); `boundTightening()` skips a row of
   one active column where `rules` holds `.singletonRows`. `Constants.swift`: the constant
   `boundTighteningIntegerSnap` is gone. One older expectation changed
   (`integerBoundsRoundInward`: 3 − 2e-9 now gives 3, and the mirror).
6. **Step 21.6**, rehearsed on the whole suite in a scratch copy before it touched the
   checkout, then applied through the journal (178 s with its build; filter
   `PresolveMILPTests`, 19 of 19): `step6-from-the-kit.diff` (the kit of 2026-12-14 as a
   patch; the kit's files were older than the checkout and were not copied), `parameter.py`
   (`BranchAndBound.presolveRules`, default `.all`), `six-tests.py` and `five-cut-tests.py`
   (eleven older tests keep their model and assertions and ask for the root presolve without
   M1), `Tests/ZTronLPBranchAndBoundTests/BoundTighteningAnswerTests.swift` (new).

## What the rehearsal showed

`whole-suite/`: the checkout before step 6 (the repair in, the rule not among the defaults)
and the scratch copy with step 6, run side by side; then the checkout after step 6.

- **The four wrong answers of 2026-12-15 are gone:** `ScaledSearchToleranceFindingTests`,
  the two tests of `RowAgainstABoundEngineTests`, `ReviewPRE16GroupBranchAndBoundFindingTests`
  pass with the rule among the defaults (`ten-names-checkout.log`, `ten-names-after-2.log`).
- The six tests of item 42 (4), and five tests of the cut loop the December rehearsal could
  not know (the loop was wired into the search on 2026-12-18), lose their situation; all
  eleven are brought up to date through the parameter.
- **Two runs with cuts on newly fail, by item 48's failure** (the tree gives up on a point
  that is integral only within the tolerance; open, the owner: "Leave for the sweep"):
  `MIPLIBCorpusTests.egoutWithCutsDeterministicIsOptimal` (an incumbent of 620.1, the optimum
  is 568.1, status `.numericalFailure`) and "aggregation 11" of
  `MIRCutTests.mirCutsAreValidInTheLoop`. One older red name is green in both whole-suite
  runs after the step: `theSearchWithGomoryAndMIREnds`. Cuts are off by default, so no
  default answer is concerned. Neither test was edited.
- **Corrected after the last whole-suite run: `egoutWithTheDefaultCutsAndDualNodes` did not
  turn green.** It was green in the run after step 6 and red again in the last run (item
  48's failure, another path, an incumbent of 626.8), and green four times of four alone
  (`egout-alone-4-runs.txt`). Its search runs on several workers, so its path differs from
  run to run and under load; a single green run of it says nothing about the step.
- **A limit of the repair, kept red** (`BoundTighteningSmallCoefficientFindingTests`): the
  snap is the tolerance in the column's units; behind a coefficient of 0.05 a point that
  misses the row by 2e-8 is cut off and branch and bound answers 0 with M1 and −1 without.
  HiGHS 1.16.1 does the same at its own tolerance (`highs-small-coefficient.txt`: 0 with its
  presolve, −1 without). Offered, not built: the tolerance divided by the coefficient's
  magnitude where that is below 1, behind a switch.

## The group's review and the repair of its finding (the same day)

Opus 5.5 · high, in its own copy; 222,593 tokens, 15.4 minutes. **Critical 0, high 1, medium
1, low 1**; the report and every file: `handoff/review-pre21/group/`.

- **High, repaired:** in a row whose other columns are fixed (`1000·z + f ≥ 1001.000001`,
  f = 1, z ≤ 1) M1 wrote a crossing of 1e-9, the column went to the midpoint, the row was
  missed by 5e-7 there and the default search gave up; without M1, and in HiGHS, the answer
  is optimal. Lean first (`BoundTightening.lean` section 9, 9 theorems; Opus 5.5 · high,
  70,370 tokens, 42 s; compiled by the session, exit 0), the test red
  (`review-finding-1-red.log`), then the code: in `tighten`, one end replaced and crossing
  the other within the tolerance, a continuous column takes the row's value at both ends.
  Green: `review-finding-1-green.log` (the reds left in that log are the two open findings
  and two older names of `RowAgainstABoundEngineTests`).
- The reviewer's gap test was changed by the session: after the repair the default search
  answers optimal on all five of its cases, and on three of them the search without M1 does
  not (`highs-fixed-neighbour-1e6.txt`: HiGHS answers infeasible with its presolve and
  optimal without on one of them).
- **Medium, open, red:** `BoundTighteningLargeMagnitudeFindingTests`. **Low, open:**
  `rootCuts` does not take `presolveRules`.
- Release build (the scratch copy, 5.6 minutes with its build): the rule's suites, 28 tests,
  pass; 200 instances, 216,066 points unchanged, M1 fires on 169.

## Costs

Sub-agents: 360,853 tokens (two Lean rounds, 67,890 and 70,370; the review, 222,593). Whole
suite five times (two side by side in the rehearsal, which made five corpus tests run into
their time limits; then the checkout after step 6 and after the review's repair). About
three hours from the owner's message to the last run, without a stop to ask.

## The last whole-suite run, and a mistake of the session's in its own test

The whole suite on the checkout after the review's repair
(`whole-suite/whole-suite-checkout-final.log.gz`, `whole-suite/checkout-final.red.txt`): 283
failing names, the 280 of the run after step 6 and three more:

- `theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude()`: the review's finding 2, red on
  purpose.
- `egoutWithTheDefaultCutsAndDualNodes()`: see above, a search on several workers whose
  result differs from run to run.
- `aCrossingWithinTheToleranceTakesTheRowsValue()`: **the session's own test of the review's
  repair, wrong in its second half.** It took `1000·z + f ≤ 0.999999` (z in [0, 1], f = 1)
  for the mirror of its first model; that row has size 1, not 1001, and the activity test P1
  ends the run on it before M1 is reached, with M1 and without. The failure is already in
  `review-finding-1-green.log` (the name of that file is wrong on this point: the session
  read the two finding tests in it and not the run's last line). Corrected: the second half
  now uses z in [1, 2] and `1000·z + f ≤ 1000.999999`, which reaches the branch of `tighten`
  where the upper end is replaced (not tested until then) and passes; the other model is
  pinned by a test of its own, `aRowTheActivityTestRefusesIsRefusedWithoutM1Too`.
  `repair-tests-after-the-test-correction.log`: 9 tests of 9. No source line changed. **The
  whole suite was not run again after this correction** (a test file only): the expected
  count is 282, not measured.

HiGHS 1.16.1 on the two models as linear programs (`mirror-highs/`): "Infeasible" on both,
with and without its presolve. M1 runs under branch and bound only, where HiGHS admits a row
missed by 1e-6 (the review's model with an integer column: optimal both ways), so this does
not contradict the repair; a search on a model without integer columns goes through M1 too
and would answer where HiGHS's simplex does not. Not built into a test of branch and bound.

Release build after the review's repair and the test's correction (the scratch copy level
with the checkout, filter `BoundTightening|PresolveMILPTests`;
`release-after-the-review-repair.log`): the core suites 31 tests of 31; the suites of branch
and bound 12 tests in 8 suites, of which two fail, both on purpose
(`theAnswerDoesNotDependOnM1BehindASmallCoefficient`,
`theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude`).
