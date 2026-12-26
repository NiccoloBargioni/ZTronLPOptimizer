# Group review of DEF-04 (row DEF-04.10: "Fable 5.2 · xhigh, the whole group")

Reviewer: claude-fable-5-2, 2026-12-23. Tree: `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (`TREE`).
Nothing was repaired. Every finding is a failing test, every confirmation a passing one.

- Swift: `TREE/Tests/ZTronLPBranchAndBoundTests/ReviewDEF04GroupTests.swift` and
  `TREE/Tests/ZTronLPOptimizerTests/ReviewDEF04GroupTests.swift`, suites `ReviewDEF04GroupFindingTests`
  (7 tests, all red) and `ReviewDEF04GroupConfirmationTests` (8 tests, one with 14 cases, all green).
- Python: `TREE/Scripts/miplib/selftest/test_review_def04_group_findings.py` (4 tests, all red, 12 s) and
  `test_review_def04_group_confirmations.py` (13 tests, all green, 8 s).
- Copies in `tests/`, the review's tools in `tools/`, the output of the last runs in `review.log` (sections 1 to 12).
- Commands: one `swift build --build-tests` (198 s, clean), then `swift test --skip-build --filter ReviewDEF04GroupFindingTests`,
  `--filter ReviewDEF04GroupConfirmationTests`, `--filter PortfolioFinalCheckTests`, `--filter 'FinalCheckTests|FinalCheckRootTests'`
  (the kept tests: 5, 5 and 10 green); `python3 -I <file>` for the Python files.

"RAN" below means the thing was executed and the output is in `review.log`; "read" means the source was read only.

## 1. Findings by grade

### Critical (by the brief's letter: an answer leaves the search as `.optimal` and the checker rejects its point)

**F1. The final check passes points that `check_solution.py` rejects, where a row's terms cancel.** RAN.
`Sources/ZTronLPBranchAndBound/FinalCheck.swift:156`: a point passes when `IncumbentRule.admits` passes it, and that rule
(`IncumbentRule.swift:53`) allows a row `feasibility * unit + 2.2e-12 * Σ|a_ij x_j|`. §13.4 allows `1e-6 * max(1, |side|)`.
Where the terms of a row are more than about 4.5e5 times its side, the first allowance is the wider one. The doc comment of
`FinalCheck` says so itself ("0.02 beside terms of 1e10", line 29); no test held it and it is not among the known findings.

- Counts (review.log section 7): on the review's two families with such rows (`cancel`, 500 LPs; `cancelmip`, 300 mixed
  models; pairs of coefficients of 1e5 to 1e10 against a side of ordinary size) the checker rejects **770 of 3,107 returned
  answers** judged in process, **804** judged as a process on `%.17g` point files against the MPS file the package writes. All
  770 have `admits == true`. On the other nine families (12,456 answers) it rejects **none**.
- Sizes: the median miss is 2.9e-5; the largest are 5.74 (`cancel` 12, dual), 2.17, 1.6, and 1.02 on a mixed model.
- Not every one of these can be met in doubles: with terms of 1e12 a double point cannot hold a row to 1e-6. HiGHS 1.16.1's
  printed point is rejected on 346 of 485 `cancel` models too. But the search's point is far from the best a double can do: on
  `cancel` 12 `Simplex(.dual)` alone misses the row by 2.9e-5 and the search with the same engine by 5.74; on 11 `cancel`
  models and 1 `cancelmip` model HiGHS's point is accepted and the search's is not.
- `Automatic()` returns the same point on the mixed model (row 0 missed by 1.015, limit 1e-6).
- Tests (red): `anOptimumOfAnLPWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`,
  `anOptimumOfAMixedModelWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`,
  `theSearchOfAPureLPReturnsAPointAboutAsCloseAsItsEngineAlone` (BranchAndBound target). Output: "row 2 is missed by 5.74…, the
  checker's limit is 6.7e-06"; "row 0 is missed by 1.015…, the checker's limit is 1e-06"; "the search misses a row by 5.74, its
  engine alone by 2.85e-05".
- Smallest repair seen (not built): the check stays as wide as it is (refusing these answers would refuse healthy ones), and an
  answer that passes by `admits` alone and not by `isAcceptedByTheChecker` (a) on a pure LP is solved whole once and the closer of
  the two points kept, and (b) carries a warning with the measured miss, so that no such answer leaves silently and the panel's
  "✗ point" has a line in the record that explains it. Whether to refuse instead is the owner's decision.

### High

**F2. The portfolio checks a point whatever the winner's status, and turns a right "infeasible" into a numerical failure.** RAN.
`Sources/ZTronLPOptimizer/Portfolio.swift:226`: `if let point = winner.primal`. The simplex returns the point it stopped at with
`.infeasible` and with `.noSolution(stoppedBy: .iterationLimit)` (`Simplex.swift:1096`).
- `Portfolio([Simplex(.dual)])`, `Portfolio([Simplex(.primal)])` and `Portfolio([Automatic()])` on min x + y, x + y <= -1,
  x, y >= 0: alone `.infeasible`, through the portfolio `numericalFailure("the returned point failed its final check")`. With
  `InteriorPoint()` or `BranchAndBound()` as the member the answer stays `.infeasible`; in a race of `Simplex(.dual)` and
  `InteriorPoint()` it depends on the winner (the interior point won 3 of 3 here).
- `Portfolio([Simplex(.dual, maxIterations: 1)])`: alone `.noSolution(stoppedBy: .iterationLimit)`, through the portfolio the failure.
- `Automatic()` alone is not affected: an LP does not go through a portfolio there, and the search returns no point with "infeasible".
- Tests (red): `anInfeasibleLPStaysInfeasibleThroughAPortfolioOfTheSimplex`,
  `aMemberStoppedByItsIterationLimitStaysStoppedThroughAPortfolio` (Optimizer target).
- Smallest repair seen: check only where the status claims a point of the problem (`.optimal`, `.feasible`), one condition at line 226.

**F5. An LP engine's "unbounded" on an integer model the reference proves infeasible is called a contradiction.** RAN.
`Scripts/miplib/verdict.py:197`. The relaxation of an infeasible integer model may have no best point; the same file says so for
an optimum of the relaxation ("?"). An older rule that row DEF-04.7 moved as it was; narrow reach (an `=inf=` instance whose
relaxation is unbounded). Test (red): `test_an_lp_engines_unbounded_on_an_integer_model_proved_infeasible_is_no_contradiction`
("unbounded ✗"). Repair: "?" there, as for the optimum.

**F6. A relaxation's optimum beyond a known point is ticked "✓ bound" when the reference is `=best=`.** RAN.
`Scripts/miplib/verdict.py:217`: `if cuts_off and kind == "opt"`. `=best=` is the value of a known point, so a minimization's
relaxation cannot be worth more. The cell is "107 ✓ bound" against a known point worth 100; with `=opt=` the same numbers are
"✗ bound". An older rule moved as it was. Test (red): `test_a_relaxations_optimum_beyond_a_known_point_is_not_a_tick`.
Repair: `kind in ("opt", "best")`.

### Medium

**F3. A stopped race whose best point is refused loses the healthy point of the other member.** RAN. `Portfolio.swift:226`.
The code's reason for returning the failure is that the others "were stopped when the winner concluded"; where the limit stopped
the race nobody concluded and both members hold a point. Test (red):
`aStoppedRaceWhoseBestPointIsRefusedKeepsTheHealthyPointOfTheOtherMember`. Repair: in a stopped race, check the members' points in
the order of their objectives and return the first that passes.

**F4. The same point passes the search's final check and fails the portfolio's.** RAN. `Portfolio.swift:229`:
`feasibility: Tolerances().primalFeasibility`, whatever the members were built with. A search on
`Simplex(.dual, tolerances: Tolerances().scaled(by: 100))` returns `.optimal` (rows within 5.7e-6) and the portfolio around it
the failure: 1 of 599 `lpwide` models at a scale of 100, 0 of 599 at 10. Test (red):
`aPointThatPassedItsSearchsFinalCheckPassesThePortfolios`. Repair: a `tolerances` parameter of `Portfolio`, or the check skipped
for a member that ran its own (`finalChecks > 0`).

**F7. The 40 cases of `selftest-check.sh` let 9 of 12 more broken checkers through.** RAN (`tools/mutants.py`, review.log
section 9). The class is known from step 5; these are new. The kept unit tests notice all twelve (`tools/mutants2.py`, section
10), and the script the row names does not run them. Test (red, five of the nine):
`test_the_forty_cases_turn_red_for_five_more_broken_checkers`. Repair: five cases, or the script runs the unit tests too.

### Low

**F8. An `optimal` record that came with no point is "✓" on its objective alone.** RAN on a hand-made record; no run produced
one. `verdict.py:246` (`claims_point` needs `violationRows`). Test (red): `test_an_optimum_that_came_with_no_point_is_not_a_tick`.

Seen, no test, no grade (other lanes, or a note):
- A refused portfolio answer keeps the base's `bound`, `dual`, `reducedCosts` and `finalBasis`; `violation` is nil.
- On a file with two sets of bounds the package's reader takes the last value of a column (x <= 4) and HiGHS the first (x <= 1,
  with a warning); with two sets of right-hand sides both merge them. No instance of the samples has two sets. IO lane.
- With `presolve: .reduce` the search says "infeasible" where the default search returns a checker-accepted optimum: `lpbig` 5 of
  400, `mipwide` 4, `mipbig` 3 to 5. Presolve lane.
- Family `hair` (an integer column tied to a continuous one by 2e-7 to 2e-6): all four searches say "infeasible" on 255 of 400
  models, HiGHS on 205; on 50 HiGHS has an optimum the checker accepts. The search holds integers exactly, the checker and HiGHS
  to 1e-6: the author's open choice on exact integrality, seen in numbers.
- `--recheck` does not offer an accepted point to the store.

## 2. Row DEF-04.10, clause by clause

| Clause | Code | Verdict |
|---|---|---|
| "The same check" | `Portfolio.swift:227` calls `FinalCheck.refusal`, the search's function | Holds for the rule. The feasibility handed in differs (F4). |
| "in `Portfolio` on the winner's point" | `if let point = winner.primal`, line 226 | Wider than the row: any point, whatever the status (F2). Only the winner's, also in a stopped race (F3). |
| "against the problem the portfolio was given" | `on: problem`, the argument of `solve` | Holds. A maximization with a constant is compared in the model's sense; a turned sign and a lost constant are refused (`theCheckComparesTheObjectiveInTheModelsSenseWithItsConstant`, green). |
| Done when: a stub `.optimal` with an infeasible point loses to the failure and one event; a clean portfolio records none | `thePortfolioChecksItsWinner` | RAN, green (5 of 5 in `PortfolioFinalCheckTests`). |

What a caller gets when the winner's point is refused: status `numericalFailure("the returned point failed its final check")`,
no point, no objective, one `.finalCheckFailed` event naming the member, one warning; the base's bound and duals stay.
Unbounded stays unbounded with the engine's point; a race stopped at a limit of 0 gives `noSolution(stoppedBy: .timeLimit)`
without an event; a portfolio inside a portfolio hands the failure on (all green confirmations).

The author's open choice "the portfolio's check uses exact integrality" no longer describes the code: after the repair of step 9
the portfolio calls the same rule, so a column at 3 - 9e-7 is accepted and one at 3 - 1.1e-6 refused
(`thePortfoliosRuleIsTheSearchsAfterTheRepair`, green). What is left of the choice is F4.

## 3. Item 2: the final check's repair

### (a) and (b): counts

16,800 searches: 4,200 seeded models, each by `BranchAndBound` on `Simplex(.primal)` and `Simplex(.dual)`, default presolve
and `.reduce`, `deterministic: true`. Families `lpwide`, `mipwide`, `lpbig`, `mipbig`, `third` are the step review's and the
repair's; `tiny`, `wide`, `widemip`, `hair`, `cancel`, `cancelmip` are this review's. The whole table per family and search is
in review.log section 7. Summed:

| | nine families without cancelling rows | `cancel` and `cancelmip` |
|---|---|---|
| searches | 13,600 | 3,200 |
| answers returned (`optimal` or `feasible`) | 12,456 | 3,107 |
| **rejected by the checker** (in process / as a file where run) | **0 / 0** | **770 / 804** |
| returned beyond `admits` and accepted by the checker (the repair's gain) | 79 | 0 |
| failures and refusals | 84 | 89 |
| of them: the refused root point is one the checker accepts | 72 | 2 |
| of them: HiGHS has an optimum the checker accepts | 6 | 4 |

- (a) is F1.
- (b), default search: 8 failures on the nine families (mipwide 1 and 2, mipbig 2 and 3: the tree's own guard, the known
  finding of the repair), each with a root point the checker accepts or a HiGHS optimum. With `.reduce`: 76, of which 65 with a
  root point the checker accepts (the older guard and the tree's guard, both known). No new refusal of a healthy answer by the repaired check itself.
- 13 or 14 answers per search on `cancel` are judged differently as doubles and as `%.17g` text: the checker reads the text.

### (c) the Lean file's hypotheses against the code (read, and `theCheckersRuleInThePackageIsTheCheckersAtItsEdges`, green)

The margin in `isAcceptedByTheChecker` is `((terms + 1) * ulpOfOne)^2 * Σ|a_ij x_j|`, the Lean's; the sum is the compensated
one; the limit is `0.999999e-6 * max(1, |side|)`. A side of 0 gives the absolute 1e-6; a value that is not finite, another
length, a NaN bound are refused. Not covered by a hypothesis: rows of more than 2^25 entries (no guard in the code; not run),
and that the checker reads decimal text while the package judges doubles.

### (d) "infeasible" from the whole solve

RAN: the repair's 2,400 solves reproduce (review.log section 8). 14 end as "infeasible" after the root's point was refused and
the problem solved whole (models 54, 94, 277, 287). On all 14 the engine alone says infeasible, HiGHS 1.16.1 says Infeasible, and
the refused point is rejected by the checker's rule. No right answer is replaced.
`infeasibleFromTheWholeSolveReplacesNoPointOfTheProblem` (14 cases, green). In the 16,800 searches about 50 whole solves ran and
none ended "infeasible". Cost: a pure LP's point is checked twice, three times after a whole solve, and solved twice only when
the root's point is refused (read; `aPureLPWhoseRootPointPassesIsSolvedOnce`, green).
Beside it: 10 of the 2,400 say "infeasible" (by the presolve or the root LP, not the whole solve) where HiGHS has an optimum the
checker accepts, and 32 say "optimal" where HiGHS says infeasible; all within 1e-4 of the edge.

## 4. Item 3: the scripts' repair

- (a) Verdict rules, RAN: every reference with every status, both senses, search and LP engine, three objectives, eight answers
  of the checker (`tools/enum_verdicts.py`; `test_no_point_the_checker_rejects_or_could_not_judge_gets_a_tick`, 510 cells;
  `test_a_healthy_answer_keeps_its_tick_under_every_reference`; `test_a_contradiction_with_the_reference_is_one_whatever_the_checker_says`;
  the objective at the limit both ways). No point with a reason of the checker gets a tick; no healthy answer loses one, except
  F5. Ticks without the checker's accept: "✓ bound" of a relaxation, "(model not read)" (marked), a record the checker was never
  asked about (known, step 7), F6 and F8.
- (b) Store, RAN by its own functions and in the chain: worse, equal and better points for a minimization and a maximization;
  a rejected, cut or short point is never stored; a spoiled stored file is no reference and is replaced; only the default
  collection; two runs at once: the second ends with exit 2 ("one run at a time"). All green.
- (c) Reader: old and new checker on 158 instances of `collection.zip` (size ranks 2 to 949, 2.06 GB of text) and all 10 of
  `miplib3`: the same exit code and a byte-identical `--dump` on all 168; 163 read, 5 not read before or after (INDICATORS);
  **none newly refused**; 530.7 s against 533.5 s. A streaming scan of 26 of the largest files (2 to 97 million lines): one set per
  section, no field on a section line, no line over 400 characters. Four of the largest were not finished (see "Not checked").
- (d) Self-test: F7. Twelve broken checkers; the 40 cases notice 3 (`$` fields as data, an absolute objective limit, integrality
  measured from the whole number below) and miss 9 (the last N row as the objective; a `D` exponent; a reported objective of 0
  untested; a value given twice; a row's limit by its activity; a second `# objective` line; a second set of bounds; a number of
  any length; an upper bound's limit by the lower bound's size). The kept unit tests notice all 12.

## 5. Item 4: the chain on real instances (RAN, review.log section 11)

A tree of the review's own (scripts copied, the release runner, the collection and the `.solu` file linked), six instances
(`gt2`, `22433`, `flugpl`, `p0201`, `flugplinf`, `markshare_4_0`), limit 10 s, 2 at a time.
- Run 1 (`bbdual`, `auto`, `dual`), `--recheck`, run 2 (`bbdual`, `cpsat`, `--reference store`): every record, point file, verdict
  and stored file read with a second evaluator of the review's own (`tools/chain_read.py`) and against HiGHS 1.16.1. All agree:
  the four optima are HiGHS's (21166, 21477, 1201500, 7615), `flugplinf` infeasible, every tick has the checker's accept, the
  checker's objective is the second evaluator's, `--recheck` leaves the 30 records identical, run 2 names the stored reference
  per strategy and leaves the store byte for byte.
- Broken one at a time: the checker's file unreadable: every point "? (point not checked)", restored by `--recheck`. The store
  folder read-only: one line on stderr per offer, records complete, exit 0. A point edited by hand: "✗ point" with reasons `row`
  and `objective`. The runner killed (SIGKILL): "— killed", the other strategy and instance run on. The panel script ended
  (SIGTERM): exit 143, no runner left, the earlier `.jsonl` and points untouched, the label runs again.

## 6. Item 5: independence and the tolerances

`check_solution.py` imports `json`, `re`, `sys`, `fractions`; no float call or literal; `TOLERANCE = Fraction(1, 10**6)`.
`verdict.py` and `run-panel.py` start it as a process and import nothing of it. The Swift check shares no code with it.
(`test_the_checker_shares_nothing_with_the_scripts_around_it`, green.)

| Where | Value | Of what |
|---|---|---|
| `check_solution.py:146` | 1e-6 exactly | bounds and rows times max(1, \|side\|), integrality, objective times max(1, \|reported\|) |
| `verdict.py:53` | 1e-6 * (1 + 1e-9) | record's objective against the point's exact value |
| `verdict.py:50` | 1e-5 | the runner's own measures, only where the checker gave no answer |
| `verdict.py:186` | 1e-4 relative + 1e-6 | answer against the reference (not §13.4's) |
| `BranchAndBound/Constants.swift:50` | 0.999999e-6 | the checker's rule in Swift, below 1e-6 by the Lean's slack |
| `BranchAndBound/Constants.swift:29` | 1e-9 | reported objective against the compensated one (tighter than the checker) |
| `IncumbentRule.swift:53` | feasibility + 2.2e-12 * Σ\|terms\| | the other half of the final check: **the one place that disagrees** (F1) |
| `Portfolio.swift:229` | `Tolerances().primalFeasibility` | the feasibility of that half in the portfolio (F4) |

## 7. Item 6: open ends of the step reviews, the three most dangerous

1. Steps 1 to 5, "the largest instances; the dumps not compared with a second reader": closed for 168 instances by the dump
   comparison, for 26 of the largest by the streaming scan, and for six instances by a second evaluator on real points.
2. Steps 3, 4 and 9, "the checker on a package point; no corpus instance through the final check; no release build": closed by
   the chain (release runner, six instances, 17 accepted points) and by 16,800 searches judged by the checker.
3. Steps 6, 7 and 8, "a kill during the run; a `nan` or an infinity in a point": closed by the SIGKILL and SIGTERM runs and by
   `test_a_value_that_is_no_finite_number_makes_the_point_unread` (exit 2, "? (point not checked)").

## 8. The three decisions taken without the owner

- The final check's wider rule (`admits` or the checker's rule): sound in the direction it was made for (79 answers beyond
  `admits` returned, all accepted by the checker, no healthy answer refused by the check itself); it does not make the check agree
  with the checker, because the `admits` half is wider than the checker on cancelling rows (F1).
- "Infeasible" from the whole solve: sound on everything run (14 of 14 confirmed by the engine alone, HiGHS and the checker).
- Two sets refused by the checker: sound as a refusal (HiGHS and the package read such a file, each in its own way, and the
  cell then says "(model not read)"), and free on the corpus: none of 194 instances looked at has a second set.

## 9. Not checked

- Four of the largest files of the collection in the streaming scan (`neos-4332801-seret`, `hawaiiv10-130`, `dlr2`,
  `neos-4535459-waipa`): the scans were stopped unfinished.
- No Swift mutant was built (one build each on a shared machine); the Swift confirmations were not shown to turn red.
- Rows of more than 2^25 entries; the full and the quick panel at the rows' own limits; `sweep.py`; SIGINT and SIGHUP; a full disk.
- F1 on MIPLIB instances: whether any corpus model has such rows was not measured.
- The Lean file was read against the code, not compiled.

## 10. State of the tree

`TREE/Sources`, `TREE/Tests` and `TREE/Scripts` compare equal to `ref` except the four new test files named at the top. No
source or script of `TREE` was changed at any time (the mutants ran in copies). `TREE/.corpora/miplib2017/panel` and
`solutions` were not written by this review (the chain ran in a tree of its own). Nothing was written into the owner's
repository. No job is left.
