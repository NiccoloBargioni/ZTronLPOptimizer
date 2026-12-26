# rep-def04c: repair of F2 to F9 of the group review of DEF-04 (author: claude-opus-5-6)

State (18:53 UTC, held): F2 to F9 repaired, built and tested; all four kits taken; `REP-final` can be applied. Open: one finding test and some wording, written, not built (`HELD.md`).

## To say first
1. Three older expectations are red after the repair, by the coordinator's correction of F6 (a relaxation worse than the reference is a
   conflict, neither tick nor cross). Proof that "wrong" is a wrong expectation: shiftreg5-1, `InteriorPoint()` 520.8398881238 against
   `=opt= 520.2562364680399`; every exact point of the relaxation is worth at least 32552493/62500 = 520.839888 (exact rational bound from
   HiGHS's row multipliers rounded to 10 decimals: `S/logs/exact-bound-shiftreg5-1.txt`, `S/authors/scratch/exact_bound.py`). Left as they are, each with a green twin in
   `test_rep_def04c_verdict.py` that keeps every other line of it:
   - `test_a_relaxations_optimum_beyond_a_known_point_is_not_a_tick` (group findings, F6's own test: its line "no tick" passes, "wrong" does not)
   - `test_a_healthy_answer_keeps_its_tick_under_every_reference` (group confirmations, one of its 14 assertion lines)
   - `test_the_rules_of_ben_01_6` (step 7 confirmations, one case of 34)
2. One cell beyond the letter of the brief (F6b): an LP engine's `unbounded` / `infeasibleOrUnbounded` on an integer model beside a best-known
   value: "✗" -> "↑" (a claim to check). Reason: supportcase35's right answer "unbounded" was "✗". Cost: six HEAD records of
   `InteriorPoint()` "infeasibleOrUnbounded" lose their "✗" too; HiGHS has an optimum for at least two of the six relaxations (milo-v12-6-r1-75-1, gsvm2rl11) and a
   feasible point at the time limit for eva1aprime5x5opt, so those answers were wrong. One condition in `against_reference` to take back.
3. compare.py: a conflict that only B has is listed as a regression (exit 1); one that both have is not (shiftreg5-1 has it in every run that ends).

## Cells that changed (444 of 5,200 combinations of `cells.py`; 320 of them F8)
All for an LP engine on a model with integer columns, unless F8.
| finding | reference | answer | before | after |
|---|---|---|---|---|
| F6 | best | optimal, worse than the value | `✓ bound`, ok, bound | `? (conflict with the reference)`, conflict, conflict |
| F6 (coordinator) | opt | optimal, worse than the value | `✗ bound`, wrong, wrong | the same new mark |
| F5 | inf | unbounded | `✗`, wrong, wrong | `?`, unchecked, nothing |
| F9 | inf | infeasibleOrUnbounded | `✓`, ok, nothing | `?`, unchecked, nothing |
| F6b | best | unbounded, infeasibleOrUnbounded | `✗`, wrong, wrong | `↑`, claim, nothing |
| (count) | unkn | unbounded | solved | nothing |
| F8 | any | optimal or feasible without a point | tick, claim, stopped or ? | `? (no point)`, unchecked, unchecked; a ✗ and a conflict stay, with the mark |

Real records: 22 of 14,581 change (`S/logs/records-changed.txt`): supportcase35 11 (10 false ticks -> conflict, 1 right "unbounded" ✗ -> ↑), shiftreg5-1 2 (✗ -> conflict),
F9's three (✓ -> ?), F6b's six (✗ -> ↑). The reviewer's 36 records: none.

## Findings outside the brief (red, not repaired; `test_rep_def04c_findings.py`)
- Low: `=unkn=` against infeasible / unbounded / infeasibleOrUnbounded: the cell says "✗", the category `unchecked`.
- Low: shiftreg5-1's reference is not exact, so a search with a proven optimum there would be "✗". No record has one.

## HiGHS 1.16.1 on the relaxations (S/logs/highs-relaxations.txt)
misc04inf optimal 2656.424; neos-3631363-vilnia optimal 38.4719; control30-5-10-4, bley_xs1, bley_xs1noM not read by HiGHS (matrix values above 1e15); cdma "Not Set";
milo-v12-6-r1-75-1 optimal 669700.76; gsvm2rl11 optimal 916.367; eva1aprime5x5opt feasible -497.248 at 50 s.

## F7: selftest-check.sh, 50 of 50 (40 before)
Ten cases more, files in `selftest/more/` (a subfolder, because `test_everyWantedLineIsAnAnswerOfOneKind` pins the exact list of reasons over `selftest/*.json` and one new
case is a rejection): model m4 (free and fixed layout) with the points good, zero-good, zero-objective (6 cases) and four files that are refused (4 cases). check_solution.py unchanged.
All 12 broken checkers of the review are noticed (3 before), each of the nine by the case meant for it; the 19 older ones still are. Time of the script, median of three runs each: 2.5 s with 40 cases, 3.2 s with 50.
Tests: `test_rep_def04c_selftest.py` (6). Healthy: `test_theSelftestPrints50Of50FromAnotherFolder`. Defect: `test_theSelftestIsRedForEachOfTheTwelveCheckersOfTheReview`.
Red by design (they pin 40), with twins: `test_theSelftestPrints40Of40FromAnotherFolder`, `test_theSelftestIsRedForACheckerThatLostOneThing` (test_rep_def04_selftest.py),
`test_the_forty_cases_notice_three_broken_checkers_of_the_reviews_own` (group confirmations).

## F2, F3, F4: the portfolio
Files: `Portfolio.swift` (hunks below), new `PortfolioFinalCheck.swift` (96 lines, internal), `AnySolutionAnalysis.concrete` (package, 4 lines in `Analysis.swift` after line 135),
tests `PortfolioRepairTests.swift` (14) with the family in `PortfolioRepairModels.swift`.

What the portfolio does with the point of each status:
| status | checked | why |
|---|---|---|
| optimal, feasible | yes; refused: the failure | the point is the answer |
| unbounded | yes, as before; refused: `.infeasibleOrUnbounded` (before: the failure) | the point is half of the claim, the ray (checked by the engine) the other half; see the measurement |
| infeasible | no | the point the simplex ended on; the claim is the engine's dual ray (or crossed bounds) |
| infeasibleOrUnbounded | no | no strategy returns a point with it |
| noSolution | no | where the engine was when it was stopped |
| numericalFailure | no | the strategy's own message stays |
A claim without a point goes on as before (the search on a pure LP and the interior point say "unbounded" without one).

**Where I bent the brief (F2).** The brief names `.optimal` and `.feasible` as the statuses that claim a point. For `.unbounded` I first built that letter (not checked, handed on) and
measured it (temporary probe, `S/logs/hold-probe.log`): 600 LPs of the review's family `lpwide` with one more column that is a ray, both simplex methods.
- Right "unbounded" answers whose point the check refuses: 1 of 1,192 at the default tolerances, 4 of 1,194 at 10 times, 8 of 1,194 at 100 times, 30 of 1,199 at 1,000 times them. So
  checking as today loses healthy answers (rule 1).
- Wrong ones (two rows more that contradict each other by a gap relative to their side, 300 models, both methods): at the default tolerances the simplex says "unbounded" in 44 of 600
  runs at a gap of 1e-6, 16 at 1e-5, 6 at 1e-4; the check refuses 39, 16 and 6 of them. At 100 times: 230, 110, 44 and 6 (gap 1e-2), refused 199, 110, 44 and 6. So the letter lets wrong
  answers leave as right that today's portfolio stops (rule 2). The engine's defect behind it is known: finding F4 of STB-01, with its own tests; no new finding.
- Built: the check stays; a refused point takes the claim back to `.infeasibleOrUnbounded`, which is right in both cases, with the event and the warning; the ray stays in the winner's analysis.
- To take back: `.unbounded` out of `FinalCheck.claimsAPoint` (the letter), or `status(withoutThePointOf:)` to the failure alone (as today).
- `SolveStatus.infeasibleOrUnbounded` (`Status.swift` line 11) says "Two engines answer this": one sentence for the portfolio belongs there. Not written: that file has moved in the repository
  since my base, and a kit holds whole files.

F4, how the brief's sentence is read: a search's own check counts only where the record's `violation` is that of its point on the portfolio's problem; it is then asked again
what has no tolerance of the strategy's in it (count, finite, whole numbers, objective; `feasibility: .infinity`). A plain "not checked again" would hand on a search's answer to another
problem (`aSearchsAnswerToAnotherProblemIsRefused`, four cases, each `.optimal` with `finalChecks == 1`), which is refused today.
Cost: one more pass over the matrix for a search's answer, 3.4 ms for 1e6 nonzeros beside 7.0 ms of the incumbent rule's own pass; in a stopped race one check for each refused incumbent.

rep-def00's waiting scripts: `edit_h1.py` applies after this repair as it is, `edit_h3.py` with one anchor changed (the warnings line now says "one line for each event of the final check"),
ready as `S/authors/scratch/edit_h3_after_f3.py`; rehearsed on a copy, not compiled.
README line 328 (row `Portfolio`) says "of two feasible results the better objective": add "whose point passes the final check". Not in my write scope.

### Tests of F2, F3, F4 (hold 2, 18:46 to 18:49 UTC; `S/logs/hold2.log`, `swift-red2.log`, `swift-letter.log`, `swift-green2.log`)
- Portfolio as it came: 13 red names, the review's four (`anInfeasibleLPStaysInfeasibleThroughAPortfolioOfTheSimplex`, `aMemberStoppedByItsIterationLimitStaysStoppedThroughAPortfolio`,
  `aStoppedRaceWhoseBestPointIsRefusedKeepsTheHealthyPointOfTheOtherMember`, `aPointThatPassedItsSearchsFinalCheckPassesThePortfolios`) and nine of my 14. Repaired: 34 tests in 7 suites green.
- With the letter of the brief for `.unbounded`: `anUnboundedAnswerToAModelWithoutAPointDoesNotLeaveAsRight` red (68 issues with its stub twin).
- F2 healthy `anAnswerThatClaimsNoPointGoesThroughAsItCame`, `theSimplexGivesItsOwnAnswerThroughAPortfolio`, `everyLPStrategyKeepsItsStatusThroughAPortfolio`,
  `aRightUnboundedAnswerIsNeverTurnedIntoAFailure`; defect `anAnswerThatClaimsAPointOutsideTheProblemIsRefused`, `anUnboundedAnswerToAModelWithoutAPointDoesNotLeaveAsRight`;
  the rule of both `aRefusedPointTakesUnboundedBackToInfeasibleOrUnbounded`.
- F3 healthy `aStoppedRaceReturnsTheBestPointThatPasses`, `aStoppedRaceWithAHealthyBestPointHasNoEvent`; defect `aStoppedRaceWithoutAHealthyPointIsAFailure`; left as it was `aConcludedRaceDoesNotTurnToAnotherStrategy`.
- F4 healthy `aPointItsSearchCheckedPassesHoweverTheSearchIsWrapped`; defect `aSearchsAnswerToAnotherProblemIsRefused`; left as it was `aPointNobodyCheckedIsHeldToTheDefaultTolerance`.

### Hunks of `Portfolio.swift` in the kit (new-file lines)
32-43, 45-49, 172-174, 177, 181, 193, 196-213, 215-216, 248-249, 263-264, 267-269, 281-283, 290. (With the wording of `scratch/next`: 2 more from line 215 on.)
The repository's `Portfolio.swift`, `Analysis.swift` and the four scripts are still those of my base (compared at 18:43 UTC).

### The whole target
`ZTronLPOptimizerTests` once on `REP-final`: 114 tests, 10 red names. Before: 100 tests, 13 red names = the 9 of rep-def00's run on a tree without my change and the review's 4 (red in `S/logs/red-before.log`).
- Gone: the review's 4.
- New: `anOptimalPointStaysInsideLargeIntegerBounds` ("Automatic, max x in [1e9, 1e9 + 100]: optimal 1000000001"). Not mine: it depends on which strategy wins a race, was red with the same line in
  rep-tre1's run *before* its change, and the specification lists it (item 62, line 8975).
- The other 9: `aPortfolioReportsTheEventsOfTheOthers`, `automaticAnswersALargeEquationAsBeforeTheGroup`, `automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`,
  `automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid`, `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`, `theDesignSaysThatThePortfolioTakesTheFirstConclusion`,
  `theLoadOfTheChoiceIsInsideTheLimitAndCancellable`, `theRowThreeModelsAreWhatTheAuthorSays`, `theRunnerRecordsWhatThePortfolioRan`.
- The other tests that run a portfolio (`L10EventOrderTests`, `L10ThrowingExitTests`, `IllConditionedTests`): green.

### Finding outside the brief (medium; test written, not built, so not in the kit)
`theSearchsUnboundedAnswerToAnLPHasAPointToCheck`: on a pure LP `BranchAndBound` says "unbounded" without the root's point, so neither its own final check nor the portfolio's has one to look at. On 150 models
that have a ray and no point (gap 1e-5) it does so once, alone and through a portfolio. Smallest repair seen: hand on the root's point (`BranchAndBound.swift`, not mine to touch).
`Automatic()` alone says "unbounded" on 3 of the 150 (1 at 1e-4): the engine's known F4 of STB-01; an LP goes through no portfolio there.

## Not checked
The merge with rep-def00 is not compiled. No mutant build for a plain "not checked again" (F4). Panel, sweep, release runner and the reviewer's chain not run.

## Not mine, seen on the machine
Two orphaned `python3` processes of another project (PIDs 53721 and 57864, `coverage_gate.py` under `/Users/admin/Documents/ZTronDSP-handoff`), running since 16:25 and 16:28 local time. Not stopped.
