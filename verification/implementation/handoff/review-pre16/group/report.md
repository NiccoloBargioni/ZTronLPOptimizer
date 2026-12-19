<!-- The final message of the reviewer (Fable 5.2 · xhigh), saved by the session as it came back,
     2026-12-14. 260,814 tokens, 62 tool calls, 19.8 minutes. The reviewer worked in a scratch
     folder (/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/group); its files
     are copied beside this one: findings/, gaps/, confirmations/, mutants/, logs/. The brief
     is brief.md. What the session did with it is at the end, under "The session's notes". -->

## Closing review of group PRE-16 (rule P8 by default, the repair of `impliedFreePromisesHold()`, the rule on bounds that cross)

**Findings: 0 critical, 2 high, 2 medium, 2 low. Gaps closed: 2.**

**Can the group stand?** Rule P8 among the default rules: yes on what I ran, with no wrong answer found. The rule on bounds that cross as built: not as it is, because the interior point and the branch and bound take the presolve's "infeasible" as their answer and now call models infeasible that both simplex methods and HiGHS call optimal.

I worked for about 20 minutes. `pkg/Sources` is as found: every mutant was restored and the mutated files compare equal to the copies in `after/`. My test files were removed from `pkg/Tests` after the runs; each compiled and ran inside the target it names.

Everything below is under `/private/tmp/claude-501/s/665872153694/scratchpad/pre16/review/group`.

### Findings

**F1, high. The interior point with its default options answers "infeasible" on models that have a point within the tolerances.**
- **Where:** `PresolveWorkspace.singletonRows()` judges a row against a bound of the model in the row's units and takes the bound as exact. `InteriorPoint.solve`, `case .infeasible`, hands that on with `plain(.infeasible)`.
- **Smallest example:** `1000·z ≥ 1000.000001`, 0 ≤ z ≤ 1, beside w ≥ 0 and `z + w ≥ 0`, costs 1.
- **Measured:**

| Solver | Answer |
|---|---|
| Presolve | infeasible ("column x1 has lower bound 1.000000001 above upper bound 1.0") |
| Simplex, dual and primal, with presolve | optimal at z = 1.000000001 after a second run; the bound is missed by 1e-9 |
| Interior point without presolve | optimal |
| Interior point, default | **infeasible** |
| HiGHS 1.16.1, with and without its presolve | optimal |

- **Same result on:** `2·z ≥ 2 + 1.5e-7` with z ≤ 1 (bound missed by 7.5e-8), and the known exception's own model `1e6·z ≥ 1e6 + 0.05`.
- **Second mechanism, the order of two rows:** `z = 0.333333333` and `3e6·z = 1e6` on z ≥ 0. With the scaled row first the interior point answers optimal at z = 1/3, missing 3.3e-10. With the other row first it answers infeasible. The simplex answers optimal in both orders.
- **Before the rule:** these were one value, the midpoint. That is by reading the removed code; `crossing/probe-old-rule.log` line 34 shows the simplex only.
- **Why high and not critical:** no exact point exists; the models are feasible only by granting a tolerance.
- **Test:** `findings/ReviewPRE16GroupInteriorPointFindingTests.swift` (target ZTronLPInteriorPointTests), tests `theInteriorPointAnswersAsTheSimplexOnARowAgainstABound` and `theInteriorPointAnswersTheSameInBothOrdersOfTwoRows`, both red.

**F2, high. The branch and bound with its default options answers "infeasible" on the same kind of model.**
- **Where:** `BranchAndBound.solve` runs `Presolve.run(problem, mode: .boundsOnly)` at the root and returns `.infeasible` on its word ("bound tightening found the model infeasible"), whatever the root problem answers.
- **Example:** min z + w + i with `1000·z ≥ 1000.000001`, `z + w ≥ 0`, `i + w ≥ 1.5`, 0 ≤ z ≤ 1, w ≥ 0, i integer in [0, 3].
- **Measured:** the simplex on the relaxation answers optimal; `BranchAndBound()` answers infeasible.
- **Test:** `findings/ReviewPRE16GroupBranchAndBoundFindingTests.swift` (target ZTronLPBranchAndBoundTests), red.

**F3, medium. The presolve's verdict on two rows of one column depends on the order of the rows.**
- **Where:** `singletonRows()`. The first row makes a box of zero width and the second is refused at its end; a point that misses the first row within the tolerance is never considered.
- **Measured on the model of F1:** unscaled row first gives infeasible; scaled row first gives "solved", z = 1/3, miss 3.33e-10.
- **Consequence for the simplex:** in the first order it pays a second run and returns z = 0.333333333, missing the scaled row by 1e-3 with a warning; in the other order the miss is 3.3e-10.
- **HiGHS:** its presolve answers the same two ways (infeasible, optimal), so this is "the same pick". It is a finding because the package's own engines then disagree with one another.
- **Test:** `findings/ReviewPRE16GroupCrossedBoundsFindingTests.swift` (target ZTronLPCoreTests), red.
- **Decision for the owner:** that file's second test, `aRowAgainstABoundMissedByLessThanTheToleranceIsNotInfeasible`, states the opposite of the pinned exception for coefficients 1000 and 2. If the exception stays at the presolve, the engine tests of F1 and F2 are what remains.

**F4, medium. An "infeasible" of the interior point lost its certificate with step 6 ("Known already" 9, judged).**
- **Example:** `x + y = 1e8`, `x + y = 1e8 + 1`, x, y ≥ 0. P8 merges, the presolve says infeasible, and `InteriorPoint()` returns `.infeasible` with `crossover == nil`, so no dual ray.
- **Comparison:** the simplex on the same model returns infeasible with a dual ray.
- **Judgement:** a caller that read `crossover?.dualRay` on the default solve had a ray before step 6 and has none now. The changed test pins the loss rather than showing it.
- **Test:** `anInfeasibleAnswerStillComesWithItsCertificate` in `findings/ReviewPRE16GroupInteriorPointFindingTests.swift`, red.

**F5, low, wording.** The third exception in `crossing/README.md` and "Known already" 7 says "large coefficient" and "infeasible here".
- It holds for every coefficient above 1: measured with 2 and with 1000.
- "Infeasible here" is true of the presolve, the interior point and the branch and bound. Both simplex methods answer optimal; `CrossedBoundsEngineNoteTests` already pins that.

**F6, low.** Under the mutant that takes `.duplicateColumns` out of `.all`, `duplicateColumnsAreInTheDefaultRules` does not fail: it traps ("Index out of range") and takes the test process with it (`logs/mutant-M5-duplicate-columns-out-of-all.log`).

### Gaps

Mutants were run against a filter (`PresolveTests`, the PRE16 and step-review suites, the CrossedBound suites), not the whole suite. "No test notices" means no test in that filter.

- **G1. `present[removed] = true` taken away** (`mutants/M1-removed-column-left-out.diff`).
  - 274 tests pass on the mutant.
  - New test: `gaps/ReviewPRE16GroupGapTests.swift`, `theRemovedColumnOfAMergeIsReadInARowTakenBefore`. `x_k + x_f = 1` with x_k in [0.5, 1] and x_f in [0, 0.5], then j and k merge. On the mutant the promise is called broken and the run keeps 3 × 3 instead of 2 × 1.
  - This answers the question in "Known already" 2: yes, there is still a problem on which the reading of the removed column matters, in the direction of a lost reduction.
  - Logs: `logs/findings-and-gaps-on-the-code.log`, `logs/mutant-M1-removed-column-left-out.log`.
- **G2. `askingWhetherARowHoldsChangesNothing` compares only the six arrays `singletonRowHolds` itself saves.**
  - Mutant: `substitute` also writes `rlWidening` (`mutants/M6-substitute-writes-one-more-thing.diff`). The test on file passes.
  - New test: `gaps/ReviewPRE16GroupWorkspaceGapTests.swift`, which reads the rest of the workspace and the tolerances; it fails on the mutant.
  - Logs: `logs/gap2-and-cost-on-the-code.log`, `logs/mutant-M6-substitute-writes-one-more-thing.log`.

**Not gaps (a test on file notices):**

| Mutant | Noticed by |
|---|---|
| M2, kept lower bound not restored | `noFirstRunOfThePlantedImpliedFamilyIsWithdrawn` |
| M3, kept upper bound not restored; M4, kept column read with the merged range | `aPromiseOverTheKeptColumnIsNotCalledBroken`, `anImpliedFreeColumnTakenBeforeAMergeKeepsItsPromise` |
| M5, `.duplicateColumns` out of `.all` | `duplicateColumnsAreInTheDefaultRules` (by trapping, F6) |
| M7, row judged at the far end | `aRowAgainstABoundOfTheModel`, `noEmptyRowThatHoldsIsRefused`, `theColumnIsFixedInsideItsBounds` |
| M8, relative tolerance again | five tests of `CrossedBoundsRuleTests` and `CrossedBoundTests` |
| M9, a row's own crossing not judged | `aRowWithOneColumnWhoseOwnBoundsCross` |
| M10, split with the wrong sign | `postsolvedDualsAreOptimalOnConstructedProblems`, at the objective and the optimality violation, on 2 issues only |

M10 shows the exception in the invariant test does not blind it to a wrong split. `duplicateColumnsAreInTheDefaultRules` passes on M10.

### Confirmations

**Run:**
- **P8 through the engines** (`confirmations/ReviewPRE16GroupRandomDuplicatesTests.swift`, `logs/random-duplicates.log`). 600 small random problems with planted multiples: ratios of both signs, costs in ratio or not, boxes of every kind. P8 fired on 363 (764 firings). Both simplex methods and the interior point agreed with the dual simplex without presolve on all 1,800 answers: status, objective to 1e-6, point's miss at most 1e-6. No refused presolve ray.
- **Hand-made P8 models** (`confirmations/ReviewPRE16GroupEngineMeasurementTests.swift`, `logs/engines-measurement.log`). x⁺ − x⁻ free merged, λ < 0, three multiples, a merge and a domination in one call: same objective with and without presolve, miss 0, no warnings.
- **Integer columns** (`integerColumnsAreLeftAlone` in `confirmations/ReviewPRE16GroupCostMeasurementTests.swift`).
  - Two integer multiples stay and the continuous pair merges.
  - An integer and a continuous multiple: no firing.
  - Mode `.boundsOnly`: 0 firings.
  - Read: node problems use `Simplex(.dual, presolve: false)`. So the branch and bound meets P8 only through an interior-point root.
  - On one mixed model, `BranchAndBound()` and `BranchAndBound(engine: InteriorPoint())` both gave −9.5.
- **Netlib** (`confirmations/ReviewPRE16GroupNetlibMeasurementTests.swift`, `logs/netlib-measurement.log`). P8 fires on 2 of 13 (scagr7 once, beaconfd 5 times). The dual simplex reaches the same objective with and without presolve on all 13, with no second run and no warning. Presolve time in all: 55.8 ms with the rule, 39.2 ms without (debug build).
- **Cost** (`confirmations/ReviewPRE16GroupCostMeasurementTests.swift`). n columns that are all multiples of one another in two rows: 7.1, 14.2, 30.2, 58.7 ms for n = 500 to 4,000 with P8, against 2.4 to 19.7 ms without. Linear, about three times the presolve without the rule. No input found on which the passes do not end.
- **HiGHS on my seven models:** `logs/highs-on-the-reviewers-models.log`, models in `logs/highs-reviewers-models/`.
- **The floor seen from another side.** `1e12·f + z = 1e12 + 3 units` with f = 1 and z ≤ 1e-9 is "solved" here with a miss of 3.66e-4, and infeasible in HiGHS both ways. This is the known first exception, not a new finding.

**Read, not run:**
- **The reading in "Known already" 8 is right.** `Simplex.solve`, `case .infeasible`, warns "solving without presolve for the certificate" and returns that run's answer. On the analogue I ran, the engine accepts because its answer check is relative to the size of the row's terms: its warning says a row is exceeded by 1e-3 "within the feasibility tolerance relative to the size of the row's terms".
- **`substitute` writes exactly the six numbers `singletonRowHolds` saves.**
- **No bound crosses inside the presolve by rounding.** `mergedBounds`, `substitute` and `widen` are monotone; the duplicate rows move the removed end onto the kept one. A working column bound is written in only four places.
- **The repair of `impliedFreePromisesHold()`.** I found no problem on which it calls a broken promise kept.
  - Its doc comment is true of the code; the two arrays are copied only on a first write.
  - Chains, a removed column that was kept earlier, and a kept column that left later all read the right box.
  - A merged column taken by P6 comes back at most τ outside its range, and the split then misses P6's row by at most |a|·τ ≤ 1e-7.
  - Since the rule on bounds that cross, I see no rule that loosens a bound after the first pass, so a held promise cannot become broken. The check's only visible effect would then be a lost reduction when it misreads.
- **The proofs.** `SingletonRowAtTheBoxEnd.lean` takes the box as exact. The code's box can be the zero-width result of an earlier row, or a model bound that engines and HiGHS let be missed by the tolerance. No theorem covers that, and it is the root of F1 to F3.
- **Red lists.** No test is red with the group that was green before step 6, by the two lists in `logs/`.

### Not checked

- **Item 1:** each step against its row.
- **Item 6:** the fifteen changed tests and nine pins one by one. I read only the exception, which is wider than needed: any column with reduced cost 0 on any seed where P8 fired, dominations included.
- **Item 4:** `expandDual` through a merge with costs in ratio only within the dual tolerance; warm starts through a merge; duals and bases beyond what the random run's status and objective show.
- **Planted family:** `duplicateColumnInstance` and seed 29 through the branch and bound.
- **Propagation at nodes:** whether a continuous bound tightened there can cross by rounding above 2²⁹ and be refused by `crossedTrueBound()` under the absolute tolerance. That is where I would look next.
- **Edges:** NaN, overflow and quotient edges of the rule; the tests of `crossing.diff` that were brought up to date.
- **Before-state:** I did not run the code before the rule.
- **Whole suite:** not run.

---

## The session's notes (2026-12-14, not the reviewer's)

- Every test file of the reviewer was read by the session, copied into the target it names and run on the checkout (`logs/session-rerun-on-the-checkout.log`): the three finding files are red as reported (six tests, eleven issues), the two gap files and the four measurement files are green.
- F6 had no test: the session wrote one (`findings/ReviewPRE16GroupTestFindingTests.swift`, red; `logs/session-f6-test-on-the-checkout.log`). The trap is `preDown.expandPrimal([])` on an outcome that is not `.solved`, read in the mutant's log.
- F5 is a finding about the session's own sentences. They are left as written and the measured fact is recorded beside them (specification §7.2 and §13.17 item 37, (8)).
- The two mutants behind the gap tests were run again by the session in its own scratch copy (`logs/session-mutants-rerun.txt`). M1: the new test `theRemovedColumnOfAMergeIsReadInARowTakenBefore` fails and the four older tests of the promise pass, as reported. M6: the new test `askingWhetherARowHoldsChangesNothingElseEither` fails and `askingWhetherARowHoldsChangesNothing` passes, as reported; **one more test on file fails on M6, `CrossedBoundsRuleTests.whereThePackageAnswersOtherwiseThanHiGHS` (1 issue), which the report does not say**: the mutant was noticed by a test on file, though not by the test written for the claim.
- Journal: `step.py review PRE-16.6 --by "Fable 5.2" --effort xhigh --findings 6 --fixed 0`.
- Nothing is repaired. F1 and F2 rest on a choice the session made inside the owner's "we make the same pick" (a row against a bound of the model judged strictly, where HiGHS lets the bound be missed by the tolerance): it is put to the owner.
- **Later the same day: F1 (its first half) and F2 repaired, on the owner's word ("Yes, make the same pick as HiGHS there too").** A row against a bound of a column that is not fixed is read in the column's units, as HiGHS's presolve reads it; record in `../../redgreen-crossed-bounds/README.md`, the last section. Green since: `theInteriorPointAnswersAsTheSimplexOnARowAgainstABound`, the test of F2, `aRowAgainstABoundMissedByLessThanTheToleranceIsNotInfeasible`. Still red: F3 (two names), F4, F6. That the interior point and the branch and bound take the presolve's word is as it was. The whole suite on the checkout after the change: 181 red names.
