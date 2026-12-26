# Review of SPX-01.6 (the residual check by need in the dual loop)

Reviewer: claude-opus-5-6. 2026-12-22. Debug builds only. Read and built in `step6/tree` alone.
Tests: `tree/Tests/ZTronLPSimplexTests/ReviewSPX01Step6Tests.swift` (a copy beside this file),
output in `review.log` (17 tests: 5 red, F1 to F5; 12 green). Paths below are under `Sources/ZTronLPSimplex/`.

"Base check" below is the deleted branch put back as a mutant
(`|| iterationsSinceResidualCheck >= 50`), in the same build, chosen at run time.

## What the removed check was worth

**On real arithmetic: nothing that I could find. On a planted error: a wrong answer.**

1. 350 seeded runs (RAN; 175 LPs of 60 to 92 rows, unscaled and with the geometric scaling,
   iteration limit 1,200 and so no refinement): rows over 8 decades, columns over 8 decades, rows
   parallel to 1e-4 .. 1e-9, degenerate, both spreads with parallel rows, both spreads with
   dual phase 1, nearly contradictory rows.

   | | step 6 | base check back |
   |---|---|---|
   | status different | 0 | |
   | objective different by more than 1e-7 | 0 | |
   | trace hash different | 0 | |
   | iterations | 110,850 | 110,850 |
   | residual checks | 5,697 | 6,574 |
   | largest residual max abs(Ax - s) at the end (scaled space) | 4.05e-5 (both spreads) | the same |
   | largest dual infeasibility at an optimum | 0 | 0 |

   Statuses: 250 optimal, 16 infeasible, 60 iteration limit, 24 numerical failure, in both runs.
   In a third run the base check only looked: **due 877 times, it would have failed 0 times.**
   The largest residual seen on updated factors (every 10 updates) was 0.30 of the check's limit
   (nearly contradictory rows), 0.24 (parallel rows); on the families without parallel rows at
   most 1e-4. 120 more runs with rows parallel to 1e-8 .. 1e-11: due 94 times, failed 0.
   netlib, dual, 13 instances, unscaled and scaled: due 32 times, failed 0, largest 7.3e-5.
2. The flag that replaces it: 206 pivots below 1e-7 in 98,934 (0.2%), **0 on netlib** with either
   scaling. So on netlib no check of the dual loop looks at values the updates left. The checks
   after a factorization and at a conclusion follow `computePrimals()`: they see new values, never
   the drifted ones, which are replaced and not judged.
3. Under a planted relative error in every forward solve on updated factors (23 LPs, geometric
   scaling, limit 1,500), step 6 against the base check:

   | error | iterations, no cutoff | false `.cutoff`, cutoff 1e-3 above the optimum |
   |---|---|---|
   | 1e-9, 1e-8 | equal | 0 / 0 |
   | 3e-8 | 2,589 / 2,131 | 4 / 3 |
   | 1e-7 | 3,257 / 3,020 | 3 / 0 |
   | 3e-7 | 5,205 / 4,752 | 4 / 2 |
   | 1e-6 and more | equal (the pivot agreement test refactors first) | 0 / 0 |

   False cutoffs 11 against 5 of 69 runs: the author's finding, with a size. Without a
   cutoff every `.optimal` satisfied the rows to 4e-9. Two LPs with parallel rows (1e-9 and 1e-7
   apart) still ended on another objective: one by 2 to 4% in both runs, one by 0.03% with step 6 only
   (error 1e-7, after 773 iterations); at that violation I take it for a point within the tolerance.
4. The interval: dense LU 100 updates (earlier when an eta grows past 1e7 or the etas pass m²
   entries), sparse QR 50. With the sparse QR (over 1,500 rows) the factorization came before the
   old check could: **above 1,500 rows this step removes nothing and saves nothing** (read).

## Findings

### F1. High. `.optimal` on values no check has seen, wrong where the base was right (RAN)
`SimplexEngine+Dual.swift`, the exit `r < 0` ("return .optimal", line 737).
Test: `anOptimalAnswerOfTheDualLoopSatisfiesTheRowsAfterItsVerificationsAreSpent`.
After 8 verifications in one call the exit asks nothing. Plant: 95 rows, the 8 verifications spent
by iteration 8, one bad solve at pivot 9, no other. Step 6: `.optimal`, objective **42.5 for an
optimum of 47.5, 10 rows violated by 1**, 85 iterations. With the base check: the check due at
iteration 58 finds it, optimal 47.5 after 95 iterations, no violation.
- Not critical, because the error is planted; no natural run gave a wrong answer.
- The exit itself is reached naturally: 6 times in the 350 runs, all with an acceptable residual.
- A whole solve is not exposed: `refine` factors afresh and repairs it (green control). Runs with an
  iteration limit or a cutoff (nodes, probes) have no such pass.
- The hole is older (specification §13.17 item 21 (c), "no hook, so no test shows it"); the step
  makes its window 100 pivots instead of 50. With an error in the last 50 pivots the base is
  wrong too. The report names the exit as read, not tested; this is the test.
- Smallest repair (not built): the condition the primal loop has had since STB-07,
  `updatesSinceRefactor > 0 && keptAt != iterations && (verifications < 8 || !residualIsAcceptable())`
  and then `forceRefactor`; the same test before `return .cutoff` would close the author's finding.
  One check a conclusion, no cost per iteration.

### F2. Medium. The factorization a run starts with has no check after it (RAN)
`SimplexEngine+Dual.swift`, entry of `runDual` (`if !hasFactor { try refactorize() }`,
`computePrimals()`), and the comment at the `residualCheckDue` branch, "the one after each
factorization", which is false for it; design §5.10: "after every refactorization".
Test: `theFactorizationADualRunStartsWithIsFollowedByAResidualCheck`: 60 iterations, 1
factorization, 0 checks; with the base check 1. The check at 50 was the first of a cold run.
Repair: raise `residualCheckDue` at the entry, or say "after a factorization built inside the loop".

### F3. High by the brief's scale, older than the step. A flag set by the last pivot is not served before an iteration limit's answer (RAN)
`runDual` and `runPrimal`: `if iterations >= iterationLimit { return .iterationLimit }` stands
before the check. Test: `aPointIsNotCalledFeasibleWhileAResidualCheckIsDue`: stopped after a pivot of
1e-8 whose solve was off by 1e-8, the outcome is `.feasible(stoppedBy: .iterationLimit)`,
`primalFeasible` true, with two rows violated by 1 and the check still due. The error is planted,
and the base run answers the same (RAN with the mutant). A stop signal from `gate.tick()` has the
same order (read). `.optimal`, `.infeasible` and `.cutoff` are answered after the flag is served (read;
0 of 350 runs ended with it set).
Repair: in `conclude`, do not call a point feasible while `residualCheckDue`, or check there.

### F4. Low, older than the step. The crossover push raises no flag (RAN)
`SimplexEngine+Crossover.swift` about line 221: `pushDuals` pivots down to 1e-9.
Test: `aSmallPivotOfTheCrossoverPushMakesACheckDue`: one pivot on 1e-8, no check due. Before, its
iterations counted towards the check at 50 of the dual run that follows; now the dual loop does not
read that count. That run recomputes its values at entry, so the loss is small. Repair: one line.

### F5. Critical by the scale of the follow-up task, low to medium in my own view. `Simplex()` by default returns multipliers with a wrong sign beyond 1e-6 (RAN)
Older than the step: the same with `.afterRefactoring` and without presolve.
Test: `theMultipliersOfADefaultOptimalAnswerHaveTheRightSigns` (two LPs, both red).
On a column without an upper bound c - A'y is negative by 2.03e-6 of its largest term (kind 2, seed 23,
84 rows, one of the 250) and by 1.64e-6 (seed 275 at 30 rows, the smallest found). In absolute
terms -5.4e-6 at worst on the first, 6.3 times 1e-7 of the sum of the column's terms.
- How often: 1 of 165 default optimal answers on the 175 LPs (the primal method: 0 there); 2 of 61 at
  30 rows, 0 of 244 at 20, 40, 50 and 60 rows; 0 of 3,790 at 2 to 24 rows.
- Why I would grade it lower: the columns named have x inside their bounds, so the cost should be 0 and
  what is seen fits rounding in y (multipliers of 3e8, condition 7e11); the rows hold to rounding; the
  primal and dual objectives agree to 1.3e-7 relative; on seed 23 the solve warns of the ill-conditioned
  basis. The objective is not wrong; the multipliers are, slightly. The grade is the coordinator's to settle.
- Unscaled, seed 23 ends in a numerical failure, without a point.

## The 18 of 250 answers that differ from the primal method (follow-up, RAN)

**The optimum of these LPs moves with the tolerance. None of the 18 is a wrong answer.** Measured
with compensated sums on the LP as given (`opt-all.log`, `opt-small.log`, `opt-mini.log`):

1. Over the 250 optimal answers of the dual engine driven by hand: 0 points and 0 multipliers beyond
   1e-6 relative, 0 open gaps. The same for the primal answers they were compared with.
2. The cause is the refinement, not the method. With the iteration limit of 1,200 (no `refine`) the
   dual **and the primal** method give the low value; without it both give the high one. Seed 10 of the
   family with both spreads, the 23% case: 202.872 and 264.853 by either method, with either
   conclusion. `Simplex()` gives the high value, presolve on or off, and warns that going on at 1e-10
   moved the solution. On the five LPs looked at with scaling off, runs mostly end without an answer.
3. The size: for multipliers y of the refined answer, c x >= D(y) - sum |y_i| miss_i. In all 18 the
   difference is within that worth of the misses actually made (61.9 against 87.5 in the 23% case,
   misses of 2e-8 relative, multipliers up to 3e8). Misses of the full tolerance would allow 3.85e3.
4. `Simplex()` on the 175 LPs: 165 optimal, 0 off the primal method's value; 8 infeasible by both
   methods; 2 numerical failures (kind 2, seeds 4 and 10; on seed 4 `.primal` is optimal).
5. Smallest: two rows. min x + 2y, x + y = 1, x + (1 + 1e-9) y = 1 + 1e-9 has the one point (0, 1), value
   2; a limited run answers (1, 0), value 1.000000001, which misses a row by 1e-9. From the family: 4 rows,
   18.218 against 29.275. Pinned: `twoOptimalAnswersDifferByNoMoreThanTheirMissedRowsAreWorth` (green).

What it means for a caller: a run with an iteration limit (a node's kind of run) can report a value far
below the exact optimum of such an LP, with no warning. A lower value is the safe side for a node's bound.

**Outside the 250, smaller LPs of the same families (3,790 optimal answers each, `yard.log`).** No test:
- Engine by hand with a limit: 4 answers fail 1e-6 relative on the original LP, two by a row (1.2e-5, 12
  rows; 7.8e-6, 6 rows; both spreads with parallel rows), two by a reduced cost's sign (0.66 and 0.081).
  The worst row is met to 3.5e-8 in the scaled space, where the engine's tolerance applies. An earlier
  search (`opt-small.log`) shows a few more. I did not follow what branch and bound does with such a point.
- `Simplex()`: 12 answers miss a row by more than 1e-6 relative (up to 5.6e-4), every one by less than 1e-7
  absolute: rows whose terms are tiny. That is the package's absolute tolerance, not counted as wrong.
- The yardstick for a row is the largest of its terms, its side and 1/(its scale factor). I added the last
  after the first run showed ratios near 1 on rows that are almost 0; the count over the 250 uses it.

## What stands between a drifted value and each answer of the dual loop (read, unless said)

| answer | what stands |
|---|---|
| `.optimal` | recomputed values and a check, 8 times a call; then nothing (F1). Whole solves: `refine` |
| `.infeasible` | the same 8, then in every case the Farkas check of the ray against the true bounds: no drift passes it. In the 350 runs the 16 "infeasible" were confirmed by the primal method (RAN) |
| `.unbounded` | not an answer of this loop; the primal loop checks the residual and the ray |
| `.cutoff` | nothing (the author's finding). The tree closes a node on the checked dual bound only: with a planted false cutoff that bound stayed at or below the optimum (RAN, `theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum`) |
| iteration limit | nothing; its dual bound is a checked one; its `primalFeasible` is not (F3) |

## Checked and found sound (green tests)

- The pin: 26 hashes unchanged, 82 checks in all, as reported (the author's before-table sums to 96).
- The flag: one pivot site in the dual loop, shared by the long step, a fragile pivot and one after a
  rejected row; there is no flip-only iteration in it. Fragile pivots force a factorization, which
  lowers the flag (read). Exactly 1e-7 is not small, one ulp less is. The pivot is that of the
  scaled matrix. The flag goes into the next hot start and is lowered by a cold one, by `refactorize`
  and by `refineResidual`.
- The check it brings repairs values and duals before the next row is chosen.
- The re-read hot-start test says what the code does (RAN: iteration 105, 98 updates, 2
  factorizations), and the old expectations are kept in comments. Worst case now: a value spoilt at
  the first pivot is seen after 100 pivots (`theNextFactorizationIsTheBackstopOfABadValue`), before 50.
- 24 LPs of 110 rows (71 to 142 iterations, 8 decades, half with parallel rows): same answer as with a
  factorization every 25 updates and as the primal method.

## Mutants (one build, chosen at run time; `DualLoopTests`, `HotStartTests`, `DualPhaseOneTests`)

| mutant | the group's tests | mine |
|---|---|---|
| the due check never served | killed (`aSmallPivotStillTriggersTheResidualCheck`) | killed |
| the check after a factorization in the loop removed | killed by `theResidualCheckComesDueAcrossHotStarts` alone | killed |
| `<=` for `<` at the threshold | survives | killed |
| duals not recomputed after a due check fails | survives | killed |
| the flag reset at the start of a run | survives | killed |
| `refineResidual` does not lower the flag | survives | killed |

So the row's test is not green with the flag never served.

## Seen beside the step, no finding of it

- Unscaled LPs with columns over 8 decades often run into the iteration limit in the dual method
  (60 of 350 runs, and 24 of 24 in a first draft of my model at 2,000 iterations), where the primal
  method on the scaled LP is optimal. Same with the base check.
- `DualPhaseOneTests` sets the counter to 49 to no effect after this step; step 7 corrects it.

## Not checked

- No release build; no measurement of the time the step saves.
- No whole target; branch and bound and CP-SAT not run, their handling of `.cutoff` read only.
- The sparse QR not run. LPs of more than 110 rows only in the planted model (150) and on netlib.
- The primal loop only where it reads the flag (step 7 has its own review).
- The compile on the state after step 7 was not made. From a search of the kit: the names I use
  (`residualCheckDue`, `residualChecks`, `residualIsAcceptable`, `refineResidual`, `pushDuals`,
  `DualLoopTests.traced`, `.strategy`, `.aColumnForEachRow`) are untouched or present there; the
  counter `iterationsSinceResidualCheck`, which step 7 removes, is not used.

## State of the tree

The five sources are back and equal to `step6/scratch` (`cmp`). The measuring test files are out of the
tree, kept in `step6/harness/` (`RVOptimumTests.swift.txt` is the follow-up's) with the script of the mutants. Logs: `family.log`, `hunt.log`,
`drift.log`, `drift2.log`, `h1.log` (netlib), `m*-*.log`, `rev2-m6.log` (mutants), `rev-m1.log` (F1 and F2 with the base check).
