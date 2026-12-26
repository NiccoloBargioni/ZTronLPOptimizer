[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
SPX-04.5c — snapped, about 250 seconds of work (322 s wall, the suite, lint and four record runs included). Step folder: /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.5c

The cause of the two moved records is the restart of the primal pricing weights, as step 5's author guessed. No engine code changed: every changed source line is a doc comment (checked by diff against the step-4 snap), and the first 932 lines of `HotStartTests.swift` are as step 5 left them.

**1. The three sentences, as written**

`keepFactorization`, basic values and duals: the reviewer's text, unchanged. I checked it against `runDual` (Dual 379–381), `runDualFromAnyStart` (Driver 1274–1276) and `runPrimal` (Primal 713–715, limit test 729, phase-1 duals 774) and it is exact.
> The basic values, the duals and the reduced costs are not touched here. The dual method computes all three at its start. The primal method computes the basic values, and the duals only when its start is primal feasible; its phase-1 duals come at its first pass, after the limit test. So a primal run stopped at a limit of 0 on an infeasible start returns the multipliers the engine held.

`keepFactorization`, the dual weights: not the reviewer's sentence, which is not exact in three places.
- "exact only": 1 is also the norm at any other basis whose inverse has rows of norm 1.
- "exact": the loop rounds, and clips every weight at 1e-4 from below (Dual 655–656).
- "began": the weights are set to 1 again during an engine's life (a loaded basis, the crashes, `repairBasis`, `refine`'s restore, `reinstate`), so what counts is where they were last set to 1.

Written:
> They are the dual loop's running values for the squared norms of the rows of B⁻¹, position by position in the engine's order: the norms themselves, as far as rounding and the loop's lower clip allow, when they were last set to 1 at the all-logical basis, where 1 is the norm of every row; set to 1 at another basis they need not be the norms. They read no bound, cost or nonbasic status, so the parent's serve the child.

`dualWeightsStale`: the reviewer's first half, with the parenthesis replaced by the one place it happens. Every reset of `dse` to 1 clears the flag except the one that ends crossover's push (Crossover 232); I listed all eleven sites.
> True when basic columns may have been exchanged without `dse` since the weights were last set to 1: the primal method and the push of crossover exchange them so, the dual method updates the weights at each of its pivots. It also stays true after the reset to 1 that ends the push of crossover, which costs one more reset.

The rest of that comment is unchanged.

**2. The settled test**

`aHotStartKeepsTheEnginesDualWeightsWhichAreTheRowNormsWhenTheyBeganAtTheAllLogicalBasis`, at the end of `HotStartTests.swift` under `// MARK: - Settled findings`. Same model and measure as the reviewer's test (seed 11, dual, perturbation off). It asserts:
- Control: the root engine's weights, begun at the all-logical basis, are within 1e-6 of the squared row norms of B⁻¹.
- A hot start on that engine keeps them bit for bit, and their distance from the norms is unchanged.
- After a cold start from the root's basis and a dual solve of the child, the hot start of its own child keeps those weights bit for bit too.
- Those weights are not the norms: the worst relative miss is above 0.5. I assert the bound only and did not print the value; the reviewer measured 0.9999.

It was green at once, as intended, and I ran no mutant on it. `HotStartTests`: 22 tests pass, 0 warnings (`green.log`).

**3. The two records**

| Run of `BranchAndBoundCutWiringTests` | seed 7003, primal | random 10×40, primal |
|---|---|---|
| As built | 54 (record 56) | 3241 (record 3190), both variants |
| Mutant a: hot start keeps `devex` | 56 | 3190 |

- As built the suite fails with 3 issues; under mutant a all 18 tests pass.
- Mutants b (a plus stale dual weights kept) and c (b plus the old order-sensitive condition) also pass, but both contain a, so they separate nothing. The dual-weight reset and the wider hot condition are not needed to explain the numbers; neither was tested on its own.
- Each mutant was put back and checked with `cmp` against the step-4 snap. The runs were made before the comment edits, on identical code. Logs and diffs: `records-as-built.log`, `records-mutant-{a,b,c}.log` and `.diff`.
- I did not edit the test file.

**HiGHS has the restart.** `HEkkPrimal::solve` calls `initialiseSolve()` at every solve (`HEkkPrimal.cpp` line 22), which for Devex, the default, calls `initialiseDevexFramework()` (lines 403–421 and 2279–2286): all weights to 1, a new reference set, iteration count to 0.

**I would keep the restart** and re-record the two numbers. It is HiGHS's pick, it makes a hot start prepare what a cold start prepares (which `aHotStartPreparesWhatAColdStartPrepares` asserts), and the two records moved in opposite directions (2 fewer of 56, 51 more of 3190), so they are no speed evidence either way. If the owner wants it decided by measurement, a switch between the two is possible; I did not build one.

**4. Other checks**
- Whole `ZTronLPSimplexTests`: 548 tests, 196 issues (69 known). 34 tests record an issue: the same 33 as step 4 plus step 5's `aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`. `HotStartFindingTests` is red with 3 issues, as intended.
- Lint in the lane: exit 1 with the same 18 lines as step 4.
- Snap: 7 files, each equal to the lane.

**Noticed**
- In this run's suite log the summary line of `aLargeTermRowIsMetAfterThePass` is missing, though its two issue lines are there as in step 4. Counting "failed after" lines gives 33, not 34; count by tests that recorded an issue instead.
- The reviewer's failing test `aPrimalChildStoppedAtItsStartReturnsTheMultipliersOfItsStart` (review of step 4) is about the second sentence, now corrected. You asked for a settled test for the first sentence only, so it has none.
