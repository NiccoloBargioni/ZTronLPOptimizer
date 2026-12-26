# Review of step DEF-01.3 (model: claude-opus-5-6)

Test file: `Tests/ZTronLPSimplexTests/ReviewDEF01Step3Tests.swift` (in the tree; copy here). Last run: `review.log`
(`swift test --skip-build --filter ReviewDEF01Step3`: 15 tests, 11 green, 4 red = 4 finding tests).
The tree holds all eight steps, so steps 4 and 5 run in these tests.

## Findings
**Critical: none.**

**High 1 (narrow reach). A problem that arrives with scale factors of its own is never measured, though presolve ran.**
`Simplex+UnscaledCheck.swift:113` (`original.scaling == nil`). RAN.
Tests `aWrongPostsolveOfAProblemThatArrivesScaledIsNoticed`, `aProblemThatArrivesScaledIsMeasuredAfterItsPostsolve`.
Planted seed 0 through `Scaler.scale(…, .geometricEquilibration)`, hook `.flipDual` on step 9 of 28: `.optimal`, 0 checks,
no warning, and the answer violates (complementarity 10.66 against a limit of about 1e-7). A presolve that runs hands on a
reduced problem with `scaling: nil` (`PresolveWorkspace.swift:1715`), so the answer is in the numbers of the problem that
arrived. §4.2 says this itself: only "when the problem arrives scaled and the presolve is off" is the answer in another
space, and presolve off is already excluded by `isIdentityMapping`. So the guard excludes only the measurable case, and
the comment "which no measure reads (`resolved`)" is false. High by the brief's rule (a violation passes); in practice
it needs a caller who hands in a scaled `CompiledLP`: I found no such call inside the package (read), and the default
answer is only wrong if the postsolve is.
Smallest repair: drop the condition. Mutant D did that: both tests turn green, no other selected test turns red. But that
is not enough for step 4: its second solve then ran in the space before the factors ("optimal with a bound exceeded by
12.01") and the wrong answer was kept, with a warning. Measure AND solve again on a copy of `original` with `scaling: nil`.
Seen in step 6: the same guard, `InteriorPoint+CertifiedPostsolve.swift:91` (read, not run).

**Medium 2. The documentation of `SimplexAnalysis.postsolveChecks` is false** ("1 for an optimal answer of a solve whose
presolve recorded a step"). RAN, `theCountIsWhatItsDocumentationSays`: planted seed 15 is optimal, its presolve recorded
steps, count 0 (the answer is the second run's, without presolve). Also false for finding 1. The count is right, the
sentence is not. Repair: "…whose answer came through that presolve's postsolve". `measuredAfterPostsolve` says it right.
The same test shows the row's "Done when" is not met as written (author's open choice 3).

**Low 3. An answer that cannot be measured is counted as measured.** RAN (direct call),
`anAnswerThatCannotBeMeasuredIsNotCountedAsMeasured`: a record without duals gives count 1, violation nil, which reads
"measured, and holds", while the function's comment says such a record "is not measured". The same nil comes back for
arrays or statuses of the wrong length (read). No solve is known to end so: an engine optimum always has duals
(`hasDualPoint`). Repair: count only when the measure ran, or treat a misfit as a violation.

**Low 4. Two mutants the step's own test does not see** (RAN, below): "nothing is ever found" (B) and "measured at the
default tolerances, not the caller's" (C). B is killed by tests of steps 4 and 5. C survived every test of the group I ran.
Both are now killed by the confirmation suite (`aViolationIsKeptOnTheRecord`, `theCallersTolerancesAreTheLimit`), so no red test.

## The row, clause by clause
| Clause | |
|---|---|
| in `Simplex.solveReduced` | met, and also in the `.solved` branch of `solve` (needed: 1,156 of 1,504 measured small answers are presolve's alone) |
| when presolve removed something | met differently: "recorded a step"; not for a problem that arrives scaled (finding 1) |
| and the answer is `.optimal` | met |
| measure expanded x, y, d and basis on `original` | met; caller's tolerances, minimization form, a node's bound changes included |
| count `postsolveChecks` | met (findings 2, 3) |
| keep the violation | met |
| no change of the answer | met: point, duals, reduced costs, basis, iterations, warnings bit for bit (dual and primal, at least 60 solves) |
| 60 planted: `postsolveChecks == 1` per solve | NOT met as written: 0 on 5 seeds (author's count; seed 15 RAN by me) |
| no violation found | met |
| objectives unchanged to 1e-12 | met |

## Open choices
- 3 (count 0 where the answer was not expanded): keep; the row's sentence should be changed, not the code.
- 3 (no recorded step is not measured): keep; in mode `.full` I found no bound change without a step (read).
- 3 (own scale factors not measured): do not keep (finding 1).
- `.solved` branch measured too: keep.

## Confirmed (all RAN, green)
- No false alarm: 1,500 small integer LPs × 2 methods (1,506 optimal, 1,504 measured, 786 maximizations; the other 1,494
  unbounded), status and objective equal to presolve off; 240 planted LPs spread over 0 to 3 decades, dual method: 236
  measured, 0 violations; 20 planted at 100× and 0.01× the tolerances: none.
- The limit from both sides (removed column at 3: +2.9e-7 clean, +3.2e-7 caught; reduced cost -0.9e-7 / -3.2e-7), NaN caught.
- `DualLoopTests` (the pins), `ScalingOptimalityTests`, `UnscaledViolationTests`, `everyPresolvedSolveIsMeasuredOnce`: 27 tests, passed
  (`scratch/pins.log`), on the clean tree rebuilt after the mutants.
- Not counted: identity presolve, presolve off, infeasible, unbounded, iteration limit.
- Cost, debug: one measure 6.8 ms after a 3.5 s solve (100×200, 4,088 entries); 37 ms after 38 s (200×400, run1.log). It is
  not in the record's `seconds` (read).

## Mutants (one build, chosen by an environment variable; `scratch/mut-*.log`)
| | step's `everyPresolvedSolveIsMeasuredOnce` | steps 4 and 5's tests | mine |
|---|---|---|---|
| A: duals not turned for a maximization | red (48) | red | red |
| B: the measure always finds nothing | **survives** | red | red |
| C: default tolerances instead of the caller's | **survives** | **survives** | red |
| D: no `scaling == nil` condition (the repair of finding 1) | green | green | findings 1 green |

## Not checked
Netlib (author's 26 answers) and the whole Simplex target; the mutant "`.solved` branch not measured"
(the author's seed 56 should catch it, not run); time limits; the primal method on the badly scaled family.
The small family is weak on engine-solved models: 348 of its 1,504 measured answers came through a reduced engine run.
