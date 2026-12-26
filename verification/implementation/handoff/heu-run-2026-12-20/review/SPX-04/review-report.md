# Closing review of group SPX-04 (the node hot start, §5.11)

## 1. What I reviewed, what I ran, the verdict

I reviewed the finished group as a whole: `prepare`, `holdsBasicSet(of:)`, `keepFactorization(takingStatusesOf:)` and the conclusion paths of both loops, every caller of `.incremental` in `Sources/`, the tree (`TreeSearch.swift`, `NodeLPStrategy.swift`), §5.11, the five rows, §13.17 item 55 and the three corrected sentences. I wrote 4 test files with 15 tests (12 green, one of them a control, and 3 red on purpose), ran 4 mutants (all put back, checked with `cmp`), and ran the suites in debug and in release.

**Verdict: no defect in the group's code. No critical, no high finding.** A hot start gives the answer of a cold one in every comparison I could build: 1,008 pairs of whole searches, 3,360 deterministic searches over four thread counts, about 18,000 engine runs compared one by one with the same LP solved alone. What I found is one gap (medium, closed by a test) and eight sentences that are false or inexact (low; three have a failing test).

**The copy as delivered does not build**, so nothing ran in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04` itself. Its `Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests+Cuts.swift` is the checkout's version and passes `presolveRules: Self.withoutM1` at 6 call sites; the copy's `BranchAndBound.swift` is the lane's and has no such parameter (8 compile errors, all in that file: `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04/final-copy-attempt.log`, tried again at the end with my files in). I may not write into an existing test file of the copy, so I made a working copy under my review folder, `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04/work`, in which that one file has the 6 arguments removed and nothing else. Its `Sources/` equal the copy's and `after/` (checked with `cmp` and `diff -rq` at the end). **Every result below is from `work/`.** The same file's comment cites §13.17 item 55 (h), which the copy's specification does not have (the checkout's has it).

## 2. Findings, most severe first

Counts: **9 findings on the group** (1 medium, 8 low) and 1 on the delivery (above). Critical 0, high 0, defects 0. **Settled by my own tests: 1** (the gap). Three sentences have a failing test each; five have none (two of those have a green test that holds what is true).

**1. Medium, a gap, closed.** `SimplexEngine+Driver.swift`, `keepFactorization` (lines 78–111): its comment promises that "the count of iterations since its last residual check stay as they are". No test held it. Mutant: `iterationsSinceResidualCheck = 0` added in `keepFactorization`. All 28 tests of `HotStartTests` as the group left it pass on it; the three older finding suites fail as they do without it (8 issues). With the count reset, a plunge of children with fewer than 50 pivots each never reaches the residual check of §6.3. Closed by `HotStartTests.theResidualCheckComesDueAcrossHotStarts` (a solve cut into runs of 7 iterations, the next residual check made to fail once): the check comes by iteration 56 as built, and only at iteration 105 (dual) and 203 (primal) on the mutant. Mutant run: 3 issues in my test, 11 in all (`gap-1-mutant.log`); green after the restore (`gap-1-closed.log`). This matters more once conclusions rest on kept factors (section 4).

**2. Low, a sentence, failing test.** `TreeSearch.swift` line 182: "Rule L5: first attempt, then the budget × 4, then cold from the root state"; the same at lines 10–11 (`SearchFailure.iterationLimit`) and in the comments of `L5LimitRetryTests`. The third attempt is handed the root's basis, and the engine starts hot whenever it holds that basic set. Test: `NodeHotStartReviewFindingTests.theThirdAttemptOfRuleL5StartsCold`, 8 issues (`finding-1.log`): on the worker that solved the root, a child of the root stopped before its first pivot on two attempts starts its third attempt hot, with both methods, on 4 models.
- Can it happen in a real retry? Only when the attempt before left the engine on the root's basic set: a run that fails before its first pivot, or one that walks back. The tree's own limit is at least 1,000 iterations, so I produced it with a limit of 0 through a wrapper engine; I did not build a case with a real numerical failure.
- Does it defeat what L5 is for? No, as far as I can show. The third attempt still starts from the root's basis instead of the parent's, which is what the rule changes. What a hot start keeps over a cold one is the factorization with its updates, the dual weights and the residual-check count; the engine rebuilds the factorization itself on a failed residual check and at the interval, on both paths. Green: `NodeHotStartReviewTests.theThirdAttemptOfRuleL5OnAnEngineThatHoldsTheRootsBasicSetStartsHotAndSolvesTheNode` (the third attempt solves the node; the search ends on the optimum of the undisturbed search).
- Corrected sentence: "Rule L5: first attempt, then the budget × 4, then from the root state in place of the parent's; the engine starts on its factorization when it holds the root's basic set (§5.11) and loads and factors the root's basis otherwise."

**3. Low, a sentence, failing test.** §5.11: "A worker that plunges from a node into its child always takes the hot path." False when a probe ran on the worker's own engine between the two LPs: `TreeSearch.runProbes` uses private engines only from four candidates on in the deterministic mode, and in the free mode only when the budget lends a slot. Test: `NodeHotStartReviewFindingTests.aWorkerThatGoesFromANodeIntoItsChildAlwaysStartsHot`, 2 issues (`finding-2.log`). Measured on 21 small models, one worker, no cuts, no heuristics:

| branching | method | steps into a child | started hot | steps with no probe between | of those hot |
|---|---|---|---|---|---|
| `.mostFractional` | dual | 1,050 | 1,050 | 1,050 | 1,050 |
| `.mostFractional` | primal | 1,048 | 1,048 | 1,048 | 1,048 |
| `.pseudocost(reliability: 4)` | dual | 539 | 315 | 236 | 236 |
| `.pseudocost(reliability: 4)` | primal | 510 | 295 | 211 | 211 |

Green for what holds: `NodeHotStartReviewTests.aWorkerGoingFromANodeIntoItsChildStartsHotWhenNoProbeCameBetween`. Corrected sentence: "A worker that goes from a node into its child takes the hot path when nothing ran on its engine in between; a probe on the worker's own engine that pivots sends the child to the cold path, until the probes of group SPX-05 keep the factorization."

**4. Low, a sentence, failing test.** §5.11 ("the engine keeps `head`, the factorization with its updates, and the DSE weights") and row SPX-04.3 (the same words). The weights are kept only when every exchange since they were last set to 1 updated them; after primal pivots or the push of crossover a hot start sets them to 1 (`keepFactorization`, lines 105–108). The code is right and the author's green test `weightsLeftBehindByPrimalPivotsBeginAgainFromOne` holds it; the two sentences were not corrected. Test: `HotStartReviewFindingTests5.aHotStartKeepsTheDualWeights`, 1 issue (`finding-3.log`: 10 of 10 weights changed). Corrected: "… keeps `head`, the factorization with its updates and, when every exchange since they were last set to 1 updated them, the DSE weights; after primal pivots or the push of crossover they begin again from 1, and the primal pricing weights always do."

**5. Low, a sentence, no test** (which function runs is not visible from outside). `SimplexEngine+Driver.swift` lines 115–116, the comment of `loadBasis`: "If the basis is the one the engine already holds, the factorization is kept — the branch-and-bound hot path." Since SPX-04.3 a node start on a held basic set goes through `keepFactorization` and reaches `loadBasis` only when the set is not held. Corrected: "If `basis.basic` is the engine's `head`, the factorization is kept: a `.basis` start on the basis the engine holds. A node start (`.incremental`) on a held basic set does not come here (`keepFactorization(takingStatusesOf:)`)."

**6. Low, a sentence; a green test holds what is true; one point suspected, not shown.** `TreeSearch.swift` lines 684–687: "so that every probe starts from a fresh factorization of the parent basis". On a private engine, a probe that follows a probe which ended on the parent's basic set starts on the factorization that probe left. Measured over 4,472 probes: 21 ended so, all 21 without a pivot, and the 109 probes I ran after them equal the probes of a fresh engine bit for bit (`HotStartTests.aProbeAfterAProbeThatHeldTheParentsBasicSetIsTheProbeOfAFreshEngine`). Corrected: "… so that every probe starts from a factorization of the parent basis, built for it or kept from the probe before it on the same engine when that probe ended on the parent's basic set, and this worker's engine keeps the node's."
- *Suspected, not shown:* which probe follows which on a private engine depends on the thread count. A probe that pivots and comes back to the parent's basic set would leave updates, the next probe would start hot on them, and its last bits could differ from a cold probe's, against §3.2. I found no such probe in 4,472 (0 "held after pivots"), and 3,360 deterministic searches show no difference. The exposure existed before the group for the same column order (`loadBasis`'s shortcut).

**7. Low, a sentence.** Row SPX-04.5: "`ZTronLPBranchAndBoundTests` passes, its determinism tests included." The target does not pass: 969 tests, 264 issues (28 known) on the group's state (`bnb-target-as-built.log`), against 265 before the group. The same tests fail before and after, in 11 suites, none of them this group's; no new failing test. Corrected: "`ZTronLPBranchAndBoundTests` fails in no test that passed before the group; its determinism tests pass."

**8. Low, a sentence; a green test holds what is true.** §13.17 item 55 (g) and the amendment of row SPX-04.5: "every hot child that pivots builds exactly one factorization". True of those that end optimal or infeasible; a hot child that is cut off builds none (numbers under point 4 in section 3). Corrected: "every hot child that pivots and ends optimal or infeasible builds exactly one factorization; one that is cut off builds none." Item 55 (g) also says the share of hot node starts "is not measured: the counters are not reachable from a branch-and-bound run"; they are, through a wrapper strategy in a test, and the share is under point 4 in section 3. Green: `NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization`.

**9. Low, a sentence.** The comment of `theTreeStartsFromTheNumbersOfTheLoopsLastReSolve` (`BranchAndBoundTests+Cuts.swift`): "The numbers of the two wrong variants named above were measured before that change." I built both variants on the group's state (section 3, point 2): the numbers are the same as the comment's. Corrected: "The numbers of the two wrong variants named above are the same after that change." One more wording, not counted: the comment in `Simplex.solveNode` (`NodeLPStrategy.swift` 253) calls every `.incremental` start a "hot start"; since the group that name belongs to the counted path, which 36% to 44% of node starts do not take.

## 3. The seven points

**Point 1, consumers.** Callers of `.incremental` in `Sources/`: `Simplex.solveNode`, `simplexProbe`, `InteriorPoint.solveNode` (all `NodeLPStrategy.swift`), CP-SAT's `LPRelaxation.swift` 309, and `Simplex.swift` 205–209, 362–366, 472 (fresh engines: always cold).
- The hot path trusts only the engine's own factorization of its own LP. Of the parent it reads which columns are basic and the statuses of the others. An engine's LP is a `let` and never gains rows; the cut loop builds a new engine for each re-solve with `.basis(basis.extended(byRows:))`, and the tree after cuts gets fresh workers. So comparing sets is enough, also when rows were added: a basis of another length is never held.
- Green: `HotStartTests.aParentHeldByItsBasicSetAloneStartsHotAndAParentOfAnotherShapeNever` (a parent with the engine's basic set listed backwards and every nonbasic status replaced starts hot and is solved right; a basis with two more rows or one fewer starts cold with the engine's warning). In 2,016 whole searches no node LP or probe was handed a basis that did not fit.
- The worker of a search without cuts is the engine that solved the root: its first node starts hot.
- L5: finding 2.
- Not run: a search with `InteriorPoint` as node engine, a CP-SAT search (read only; `aStartFromTheBasisTheEngineStoppedOnAnswersAsTheLPSolvedAlone` imitates its pattern on the engine).

**Point 2, whole searches hot against cold.** `NodeHotStartReviewTests.aSearchAnswersTheSameWithEveryStartCold`: 42 models (7 kinds: binary, integer, mixed with fractional data, set covering, two vertex covers, equalities) × 24 settings (both methods, cuts off and on, two branching rules, deterministic with 1 and 4 threads, free with 4) = 1,008 pairs; "cold" drops the factorization before every node LP and probe. Release run (`final-release.log`):
- Status: optimal in all 1,008 pairs, both sides.
- Objective: bit-equal in 1,001; the 7 others are on two models with fractional data, worst relative difference 5.0e-15.
- Bound: differs in 13 pairs, worst 1.0e-4 relative (the gap); no bound of one search passes the objective of the other.
- Nodes: equal in 866 pairs, hot fewer in 69, hot more in 73 (36,148 hot against 35,859 cold in all). Of the 672 deterministic pairs, 16 differ, all with the dual method. LP iterations equal in 741 pairs.
- Hot node starts in the hot searches: 23,683 of 42,070 (56.3%); deterministic only 18,222 of 31,270 (58.3%); hot probes 4,787 of 26,193 (18.3%).
- Debug runs 336 pairs (14 models): green.

Against the path before the group (mutant: `prepare` always calls `loadBasis(parent)`, whose old shortcut keeps the factorization for the same column order; `release-node-review-pregroup-mutant.log`), 672 deterministic searches: status equal in all; objective differs in 10 (primal, worst 1.3e-15); nodes differ in 28 (26 primal, 2 dual); LP iterations differ in 220 (212 primal, 8 dual); 27,264 nodes as built against 27,476. The difference is the restart of the primal pricing weights (item 55 (h) in the checkout's specification).

The target on the group's state: 969 tests, 264 issues (28 known). It agrees with `reports/bnb-failures.diff`: the author's after-run had 267, of which 3 were the two records since recorded anew. Against the before-run: `cutsLoseNoAnswerOnAMixedModel` 6 → 4 issues, `theSearchWithGomoryAndMIREnds` 4 → 5 (it varies from run to run). On the first I looked closer (`explore-item48.log`): seed 7017 with the primal engine and cuts is now optimal, hot and with every start cold alike; 7017 dual and 7020 with both engines still end in the numerical failure, hot and cold alike. Item 48's defect is not repaired; one of its triggers moved with the pricing.

`theTreeStartsFromTheNumbersOfTheLoopsLastReSolve` still does its job. Both wrong variants, built on the group's state, fail it with 6 issues each:
- the tree handed the root LP's reduced costs: seed 7003 takes 3 nodes with both engines (74 and 62 iterations), seed 7001 takes 58 and 54 iterations (`records-variant-A-root-reduced-costs.log`);
- the tree handed the root LP's objective: 3 nodes (74 and 62), and 60 and 56 iterations (`records-variant-B-root-objective.log`).
No test of mine was needed.

**Point 3, determinism.** `NodeHotStartReviewTests.twentyDeterministicRunsOverFourThreadCountsAreOneSearch`: 21 models (degenerate ones included), both methods, cuts off and on, `.pseudocost(reliability: 4)` and `.strong(candidates: 8)`, 20 runs each over 1, 2, 4 and 8 threads, the whole fingerprint of `DeterminismAcrossThreadsTests` (status, objective, bound, solution, nodes, LP iterations, cut summary, incumbent history, events). 3,360 searches in release, 1,120 in debug: 0 differing lines. Nothing critical. One exposure suspected and not shown (finding 6).

**Point 4, the cost: recorded as measured, nothing designed** (at the coordinator's word). `NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization`, release: dual node engine, no cuts, default branching, one worker, on 21 small models and six MIPLIB 3 models (all six optimal).

| model | nodes | node LPs | hot | share | factorizations | per node LP |
|---|---|---|---|---|---|---|
| p0033 | 1,968 | 2,015 | 1,063 | 52.8% | 2,444 | 1.21 |
| flugpl | 9,581 | 9,677 | 7,760 | 80.2% | 7,164 | 0.74 |
| egout | 7,823 | 7,907 | 4,789 | 60.6% | 8,311 | 1.05 |
| stein27 | 4,166 | 4,228 | 2,109 | 49.9% | 4,244 | 1.00 |
| misc03 | 1,213 | 1,252 | 540 | 43.1% | 1,455 | 1.16 |
| p0201 | 334 | 375 | 148 | 39.5% | 477 | 1.27 |
| all, small models included | | 25,997 | 16,691 | 64.2% | 24,788 | 0.95 |

By start and ending, over all 25,997 node LPs:

| start | ending | node LPs | factorizations each |
|---|---|---|---|
| hot, pivoted | optimal | 8,928 | 1 |
| hot, pivoted | infeasible | 770 | 1 |
| hot, pivoted | cut off | 1,964 | 0 |
| hot, no pivot | infeasible | 5,029 | 0 |
| cold, pivoted | optimal | 5,447 | 2 |
| cold, pivoted | infeasible | 337 | 2 |
| cold, pivoted | cut off | 2,428 | 1 |
| cold, no pivot | infeasible | 1,094 | 1 |

- Per hot node LP 0.58 factorizations (9,698 over 16,691 hot node LPs), per cold one 1.62 (15,090 over 9,306). Item 55 (g) is confirmed with the correction of finding 8. Row X-01's "below 0.2" is far: 0.95.
- If the 9,698 hot conclusions kept their factors, 0.95 would become 0.58; the rest is the cold starts, which is group SPX-05's part.
- **On the path before the group the same searches build 24,789 factorizations: one more than the 24,788 as built**, over the same 25,997 node LPs. The group's wider condition (any column order) applied once. This puts a number on item 55 (a).
- HiGHS, as far as I read it: `HEkk::rebuildRefactor` (`HEkk.cpp` 1991–2018) does not refactor without updates, and with `no_unnecessary_rebuild_refactor` (default true, `HighsOptions.h` 1670–1672) keeps the factors for six rebuild reasons, "possibly optimal" among them, unless `factorSolveError()` (`HEkk.cpp` 3855: a random vector of at most 50 nonzeros through FTRAN and BTRAN) is above 1e-8 (`HighsOptions.h` 1676–1680).

**Point 5, what step 5 listed as not tested.** All four closed by green tests in `HotStartTests+ReviewGaps5.swift`, each with the dense LU and the sparse QR factorization and both methods, every run checked against the same LP solved alone:
- `aWorkersSearchOnOneEngineAnswersEveryNodeAsItsLPSolvedAlone` (depth-first with backtracking, up-branches, cutoffs, limits of 2 with a retry). Dual: 1,747 nodes, 945 hot, 448 hot up-branches, 98 infeasible, 527 cut off, 105 at a limit. Primal: 2,058 nodes, 1,114 hot, 516 hot up-branches, 261 infeasible, 281 at a limit. 0 wrong answers; the same counts on both factorizations.
- `aStartFromTheBasisTheEngineStoppedOnAnswersAsTheLPSolvedAlone`: 2,700 runs per case, 2,682 hot. Dual: 427 hot starts on carried updates; hot after a cutoff 517, after "infeasible" 91, after a limit 363. Primal: 317 on carried updates; after "infeasible" 151, after a limit 443. 0 wrong answers.
- `aSolveContinuedFromItsLimitsCarriesItsUpdatesUpToTheInterval` (140 rows, 300 columns): every continuation hot; up to 98 updates carried with the dense LU (interval 100) and 49 with the sparse QR (interval 50); 3 and 5 factorizations over 174 iterations (dual), the optimum of the solve in one run.
- These three are confirmations: I ran no mutant against them. The gap with a mutant is finding 1.

**Point 6, release.** `final-release.log`: `HotStartTests` passes (34 tests: the group's 28 and my 6); `DeterminismAcrossThreadsTests`, `BranchAndBoundDeterminismTests` and `NodeHotStartReviewTests` pass. The only failures are the tests that fail on purpose (result lines in section 6).

**Point 7, comments and specification.**
- The three corrected sentences hold against the code: the basic values and duals at each method's start (`runDual` 379–381, `runPrimal` 713–715, limit test before the phase-1 duals); the dual weights as running values; `dualWeightsStale` (set true at 2 places, `SimplexEngine+Primal.swift` 889 and `SimplexEngine+Driver.swift` 546; cleared at 8; the reset at `SimplexEngine+Crossover.swift` 232 does not clear it, as the sentence says).
- §5.11: findings 3 and 4. "Recomputes x_B" is true of the run (each method at its start), not of `prepare`.
- Rows: findings 4 (SPX-04.3), 7 and 8 (SPX-04.5). The amendments of SPX-04.3 and SPX-04.4 agree with the code and the tests.

## 4. For the step that concludes on kept factors

One paragraph for its brief. Today a conclusion always refactors first, so a hot start begins on factors without updates unless the run before it ended at a limit or a cutoff; after the step, starts on carried updates become the rule (my walk and continued-solve tests cover that state: 427 and 317 such starts, up to 98 updates). `prepare` and `keepFactorization` look at no solve error, and the methods compute x_B (the dual also y and d) on the kept factors at their start with no residual check; the first check comes 50 iterations after the last one, counted across hot starts (finding 1), or at the interval. Three endings already leave on kept factors: the cutoff (the dual loop's test at `SimplexEngine+Dual.swift` 444 reads the running objective), the iteration limit, and "infeasible" without a pivot; their claims rest on the checked bound and on the Farkas check, which do not read the factorization. "Optimal" is the ending that leans on the factors: `conclude(.optimal)` sets `primalFeasible = true` without measuring, and the refactorization before it is what recomputes x_B, y and d and runs `checkResidual`. That check looks at B·x_B against the right-hand side to 1e-6 relative; it is not HiGHS's test solve to 1e-8, and it does not look at the duals, so an error in B⁻ᵀ would show in the optimality test and in the reduced costs handed to reduced-cost fixing, not in that residual. Two tests state today's behaviour and must be restated with the step: `aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations` (left as it is) and my `aHotNodeLPThatPivotsAndConcludesBuildsAFactorization`, which asserts that no hot node LP concludes after pivots with 0 factorizations and that the search builds more than 0.5 per node LP; the same test prints the table of section 3, so it is also the instrument for the step's before and after.

## 5. What I did not check

- Nothing ran in `rev-SPX-04` itself (it does not build); all runs are in `work/`.
- Point 4's design question (what the engine must check to conclude on kept factors): dropped at the coordinator's word; section 4 is what I saw on the way.
- No search with `InteriorPoint` as node engine; no CP-SAT search; no whole search on the sparse QR factorization (engine level only); no MIPLIB 2017 model.
- The MIPLIB 3 measurement: dual engine, no cuts, one worker only. The primal engine and cuts were measured on the small models only (in the 1,008 pairs).
- L5 with a real numerical failure instead of a limit of 0.
- A plunge that reaches the refactorization interval inside a real tree: shown on the engine, not isolated in a search.
- The free mode with several threads: answers only (336 pairs), no determinism claim to check.
- I did not rebuild the author's mutant a (pricing weights kept) for the two records; I compared with the whole path before the group instead.
- No mutants against my confirmation tests other than finding 1's. No lint, no whole-suite run (the rules).
- The "Probes" paragraph of §5.11 (group SPX-05): not built, not reviewed.

## 6. Result lines of the last runs (in `work/`)

Debug (`final-debug.log`, filter `HotStart`):
- `ZTronLPSimplexTests`: "Test run with 39 tests in 5 suites failed … with 9 issues". `HotStartTests` passed (34 tests). The 9 issues: the four older tests that fail on purpose (1 + 3 + 2 + 2) and `aHotStartKeepsTheDualWeights` (1).
- `ZTronLPBranchAndBoundTests`: "Test run with 8 tests in 2 suites failed … with 10 issues". `NodeHotStartReviewTests` passed (6 tests). The 10 issues: `theThirdAttemptOfRuleL5StartsCold` (8), `aWorkerThatGoesFromANodeIntoItsChildAlwaysStartsHot` (2).

Release (`final-release.log`, filter `HotStart|DeterminismAcrossThreadsTests|BranchAndBoundDeterminismTests`):
- `ZTronLPSimplexTests`: 39 tests in 5 suites, 9 issues, the same nine. `HotStartTests` passed.
- `ZTronLPBranchAndBoundTests`: 11 tests in 4 suites, 10 issues, the same ten. `DeterminismAcrossThreadsTests`, `BranchAndBoundDeterminismTests` and `NodeHotStartReviewTests` passed. The counts of sections 2 and 3 that depend on the build (1,008 pairs, 3,360 searches, six MIPLIB 3 models) are from this run.

Whole target in debug with my files in (`final-bnb-target.log`): 977 tests in 77 suites, 274 issues (28 known): the 264 of the group's state and my 10. No other failing test changed.

## 7. Files

Written by me, each also in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04/delivered/` and `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04/written/` under the same relative path, and added to the copy (new files only):
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04/Tests/ZTronLPSimplexTests/HotStartTests+ReviewGaps5.swift` (6 green tests, an extension of `HotStartTests`)
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04/Tests/ZTronLPSimplexTests/HotStartReviewFindingTests5.swift` (1 failing test)
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04/Tests/ZTronLPBranchAndBoundTests/NodeHotStartReviewTests.swift` (6 green tests; the wrapper engines `ObservedSimplex` and `StoppedFirstNodeSimplex`)
- `/private/tmp/claude-501/s/225754098142/scratchpad/heu/rev-SPX-04/Tests/ZTronLPBranchAndBoundTests/NodeHotStartReviewFindingTests.swift` (2 failing tests; it uses the wrappers of the file above)

Under `/private/tmp/claude-501/s/225754098142/scratchpad/heu/review/SPX-04/`:
- this report, `review-report.md`;
- the working copy `work/` with its build folders. The one file in it that I did not write and changed is `work/Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests+Cuts.swift` (6 arguments removed); the copy's own file is untouched, and a copy of it is in `saved/delivered-copy/`;
- `saved/Sources/ZTronLPBranchAndBound/BranchAndBound.swift` (the copy from which the two variants were put back);
- logs: `finding-1.log`, `finding-2.log`, `finding-3.log`, `gap-1-mutant.log`, `gap-1-closed.log`, `records-variant-A-root-reduced-costs.log`, `records-variant-B-root-objective.log`, `release-node-review-pregroup-mutant.log`, `bnb-target-as-built.log` and `.failures`, `final-debug.log`, `final-release.log`, `final-bnb-target.log` and `.failures`, `final-copy-attempt.log`, `explore-item48.log`, and the earlier runs (`baseline-*.log`, `explore-*.log`, `gaps5-run-*.log`, `l5-run-1.log`, `node-review-2.log`, `release-node-review-*.log`, `build-1.log`); `tabulate.py` (the script that counts the hot-against-cold lines).

Mutants, all in `work/` only, each put back and checked with `cmp`: the two variants in `BranchAndBound.swift` (from `saved/`), and two in `SimplexEngine+Driver.swift` (finding 1's, and the path before the group; from `after/`). Nothing in the checkout or in the authors' folders was written.
