# Review of group STB-06 (cost perturbation from the start; clean-up without a fixed cap, STB-06.1 to STB-06.5)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row of STB-06.5 names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-06.5` (its paths under `tree/` are that snapshot's) and the group's diff. Its script is in `models/` beside this file.*

---

**Counts:** 1 defect, 0 unsound claims, 2 test gaps, 2 wording. The group does what rows STB-06.1 to 06.5 and §4.6 say. Decisions 3, 5 and 6 go beyond the rows; each is sound as built. One conflict is for the owner: §3.3 and §12.3 make the change of default the decision of gate G6, but row 06.5 makes it now.

I worked from the frozen tree. Arithmetic is in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-06-5-group/work/checks.py`. No mutation was run: "sure" below means by trace.

## Findings, most severe first

**1. Test gap: the warning for a long clean-up has three surviving mutants, and the bound warning is never seen.**
- Where: `SimplexEngine+Driver.swift:562-567, 600, 615`.
- Three one-line mutants pass all 32 tests (sure):
  - (a) at :600 or :615, `iterations: iterations - first` becomes `iterations: iterations` (the run's total, not the clean-up's).
    - Order 80 then warns "took 759" (169 + 590). The test only checks the suffix, so it passes.
    - Order 20 totals 105 and stays silent, as the test expects.
  - (b) at :563, `Self.longCleanUp(rows: m)` becomes `Self.longCleanUpIterations`. With m = 160 both give 500. (The mutant `rows: m + n` would be caught: 656 > 590.)
  - (c) at :564, `taken > threshold` becomes `>=`. No clean-up of exactly 500 exists in the tests.
  - Also surviving: deleting :600, or labelling it `"cost"`. No test has a bound clean-up of more than 500.
- Tests that would show it:
  - `aLongCleanUpIsNotAFailure` asserts the warning's count equals `cleanUpLengths(nearTies(80), .dual).cleanUp` (590). This kills (a).
  - A new `theLongCleanUpThresholdReadsTheEnginesRows` calls `warnIfLong(cleanUpAfter:"cost", iterations:)` directly on an engine with m = 6,000 (threshold 600). It expects no warning at 600 and exactly one at 601. This kills (b) and (c).
  - `aLongBoundCleanUpWarns` on `boundTies(600)` under `.always`, primal, should give a bound clean-up of about 600 pivots (one per block, by the helper's own doc comment). It asserts one "after bound perturbation took 600" warning. This is *suspected*: the author said no such model exists, but this helper scales to one.
- Repair: tests only.

**2. Defect (low; old code, now reached by the default): a stopped run that was perturbed at its start is reported as dual feasible.**
- Where: `conclude`, `SimplexEngine+Driver.swift:1422-1439`.
- *Traced:* `restoreTrueData` puts back the true costs but leaves `d` and `y` as the perturbed ones. Line 1439 then judges `dualFeasible` from the stale `d`.
- Example: beaconfd stopped at 20 iterations under `.automatic`.
  - The outcome says `dualFeasible == true`.
  - For the true costs, a column at lower with perturbed d in [0, δ) has true d < 0, by up to 1e-6·(1+|c|), which is above the 1e-7 tolerance.
  - The checked bound (§4.4, `SimplexEngine.swift:845-848`) correctly refuses it, so no public answer is wrong. `dualFeasible` is a package field and nothing in Sources reads it (only `Simplex.swift:588` sets it).
- But `StartPerturbationFindingTests.swift:43` asserts this stale `true` as the premise of finding 2. A repair of `conclude` would turn that premise red.
- Test: on the beaconfd stop at 20 under `.automatic`, recompute the reduced costs on the true costs and assert that `outcome.dualFeasible` equals "dual infeasibility ≤ tol" for them.
- Smallest repair: in `conclude`, call `computeDualsAsync()` after `restoreTrueData` when costs were perturbed. Cost: one recomputation of the duals per stopped run, and nothing for a run that ends optimal.

**3. Wording: three texts now say more than the code does.**
- **README line 173** says the clean-up may add up to 500 iterations. It now adds none past the cap. Only the refinement pass still can: `refine`'s budget is `iterations + min(500, …)` (Driver:924).
- **README line 308** lists three cases of `Simplex.Perturbation`; there are four, and the default is not named.
- **The doc of the case** (`Simplex.swift:43-46`) says the dual method perturbs "before its first iteration… of its start basis". When dual phase 1 runs first, the start is the phase-2 entry (after phase-1 dual iterations) or the fallback's entered basis. "Neither is a run with a cutoff" is exact.
- **The doc of `dualStartPending`** (`SimplexEngine.swift:238-240`) omits that `prepare(.incremental)` lowers it (Driver:421).
- Repair: text. Cost: none.

**4. Wording: a node's start through `Simplex.solve` can still be perturbed, in the unscaled second run.**
- Where: `Simplex.swift:386-387`, *traced*.
- The second run of §4.2 starts from `.basis(first.basis)`. A solve from `.incremental` whose scaled answer fails the unscaled check gets a second run that is perturbed when its share is above 0.30. At an optimal, dual-degenerate basis it usually is.
- The case's doc ("a run that starts from `WarmStart.incremental` … is not perturbed") then holds for the engine run, not for the solve.
- Test (suspected scenario): call `secondRun` with a `first` from a node start and assert the second engine's `startPerturbations == 0`. Or reword the doc.
- Repair: pass `.incremental(parent: first.basis, changes: [])` when the solve's start was `.incremental`. Cost to a healthy case: none.

**5. Test gap: stall use sites and the suppression clause.**
- Sure: at `SimplexEngine+Primal.swift:804`, `waitsForAStall` reverted to `== .onStall` survives. The rule never fires on degen2; the author says so.
- Suspected: one of `SimplexEngine+Dual.swift:671` or `:686` reverted survives. Which of the two answers the planted stall is unknown.
- Suspected: dropping `!suppressPerturbation` at Dual:379 survives. No test reaches an entry under suppression while the start is still pending: a `.primal` run whose refinement pass takes the dual method.
- Test: a primal run under `.automatic` whose `refine` takes the dual method, asserting `startPerturbations == 0`.

## Found sound
- **A: every entry of `runDual`.** Perturbation needs `dualStartPending` (set only in `run`, Driver:450, before `prepare`) and lowers it first, so "once per run" holds. Nothing leaks into the next run: the flag and the counter are reset at Driver:447-450.

  | Entry | Perturbed under `.automatic`? | Why |
  |---|---|---|
  | First entry of a cold run (Driver:1202) | yes | flag up |
  | Under the phase-1 boxes (Dual:290) | no | `!phaseOneBounds` keeps the flag up |
  | Phase 2 after phase 1 (Driver:1223) | yes | first entry outside the boxes |
  | ±1e6 fallback (Driver:1244) | yes; no in a run with a cutoff | flag false from Driver:450 |
  | Bound clean-up (Driver:596) | no | flag lowered at :592 |
  | `secondOpinion` after a primal run | yes | the dual method's first start |
  | `secondOpinion` after a dual run | not applicable | the primal method follows |
  | `repeatUnbounded` | in practice no | flag already down; or, after a primal path, its start is dual infeasible again and goes to the primal method |
  | `refine` | no | under suppression; lowers the flag |
  | Second pass of a crossover face run | no | flag down after the face pass |
  | Node or hot start (`.incremental`) | no | lowered in `prepare` (Driver:421) |
  | `.basis` start (§4.2 second run, interior-point node root) | yes | read as a cold start |

  A stop or failure thrown mid-run is concluded with true data.
- **B: who passes a cutoff, and decision 3.**
  - Cutoffs come from tree nodes (TreeSearch:186, 545), the interior-point node worker (NodeLPStrategy:294) and CP-SAT's relaxation (LPRelaxation:309), all `.incremental`. The other source is the public `SimplexEngine.solve(…cutoff:)`. Probes and the branch-and-bound root (NodeLPStrategy:200) pass none.
  - So decision 3 binds only direct engine callers. Root LPs are perturbed.
  - It cannot be bypassed: the flag is only ever raised in `run`. A `.cutoff` is never declared under perturbed costs (Dual:425).
- **C: decision 6, a clean-up cut at the run's iteration limit.**
  - Cost clean-up cut: true costs and bounds, x primal feasible, true d, `lastMethod == .primal`, so `dualFeasible` false and `primalFeasible` true. The public status is `.feasible(stoppedBy: .iterationLimit)` with a checked bound.
  - Bound clean-up cut: true bounds, d dual feasible, x primal infeasible, a valid bound.
  - What callers make of it: a node gets `.limit` and is retried at ×4, then `SearchFailure`. A probe gets the checked bound. `refine` declines the pass and returns to its start.
  - Yes, something now ends `.iterationLimit` that used to finish: a clean-up that ended within 500 iterations past the limit. Nothing measures this: the target runs compare pass/fail only, and the default comparison sets no limits.
- **D: decision 5.** `.incremental(parent:changes: [])` differs from `.basis` only in the flag: `resetBoundsToProblem` is a no-op on a fresh engine, `applyBoundChanges([])` returns at once, and the presolve mapping is identical. The one exception is finding 4.
- **F: which public answers lose a bound.** `Simplex.solve` (and `Automatic`'s `Simplex(.dual)`) stopped after one or more pivots by `maxIterations`, a time limit or cancellation, and `SimplexEngine.solve` likewise. Nothing is wrong, only weaker.
  - At 0 pivots the multipliers are unchanged, so the bound stays.
  - The branch-and-bound root's stop path re-solves with time limit 0 and loses nothing.
  - Nodes and probes are not affected.
  - The crossover is not affected: it uses `.primal`.
- **G: the warning.**
  - Text: "the clean-up after cost|bound perturbation took N iterations, more than the T past which it is reported".
  - It is given once per clean-up that returns past max(500, m/10), with m the engine's (presolved) rows, including one cut at the cap.
  - It is not given on a throw.
  - A run can emit several: both clean-ups of one `drive`, the face pass, a repeat, a second opinion.
  - It reaches `warnings`, hence the solve record (`SimplexEngine.swift:385`; `Simplex.swift` merges both runs), and the listener (`warn`, `SimplexEngine.swift:813-816`).
- **The tolerance hypothesis.** A worst-case d = −tol at a column of cost 0 gets +5e-7 at least:
  - tol 1e-7 gives 4e-7 (feasible);
  - tol 5e-7 gives exactly 0;
  - tol 1e-6 gives −5e-7, still within the tolerance, as before (`checks.py`).
  
  The code adds no hazard there, and the `demonstration_` test is right to repair nothing.
- **The share against the Lean file.** It is a single division in doubles; 3.0/10.0 == 0.30 exactly. The integer rule agrees for every N up to 2,000. The amounts match `delta` and `AmountOK` (`nextRandom` is in [0, 1)).
- Every clean-up loop still ticks the gate (Dual:401).
- **H:** the other mutants named in your brief are caught: `>` → `>=` on the share (by `threeOfTenDoNotPerturbAndFourOfTenDo`); the population; removing Dual:378, Driver:421, :450 or :592; the clean-up's limit read as `iterations + 500`. The other 23 tests have no surviving one-line mutant I could find.
- **I:** nothing outside `ZTronLPSimplex` passes `perturbation:` or switches over the enum. The tests that do name cases compile, since none switches.

## For later steps of the group
- STB-07's bound shifts (§4.7) inside the cost clean-up are taken off by `runPrimalCleanup` (Driver:1173) with no dual clean-up after them. In `drive` the bound block runs before the cost block (Driver:589, 606).
- With the hook set, the clean-up's limit `first + budget` ignores `cap` (Driver:595, 610). That is harmless for tests, but `Int.max` overflows.
- `aDualStallIsAnsweredUnderAutomatic` and `aNodeStartFollowsOnStall` need a new `.off` witness if the stall inside the ±1e6 boxes is repaired.
- §3.3 says the source-breaking new case goes into "the README's API risk". The README has no such entry yet; that is work for X-03.

## For the owner
- **The default and gate G6.** §3.3 and §12.3 make `.automatic` as the default G6's decision, but row STB-06.5 switches it before G6 runs. Which rules?
- **E: the share cannot see ties.** At a cold start the reduced costs are the costs, so the rule perturbs only on zero costs.
  - The assignment LP with every cost 1 takes n(n+1)/2 iterations (36, 210, 820, 1,830, 3,240 at orders 8 to 80) against 12 to 157 under `.always`; at order 80 that is 14 s against 0.14 s.
  - So the rule as §4.6 words it cannot catch an LP whose start is degenerate in ties.
  - The smallest rule that catches ties: the share of perturbable nonbasic columns (at lower or at upper) whose reduced cost equals another's within tol·(1+|d|), above 0.30, measured once at the same place. Cost-1 assignment gives 64 of 64; random costs in [1, 10] give about 0.
- **E: the share's population.** Fixed and free nonbasics are counted, but `perturbCosts` leaves them alone and a fixed column never enters.
  - Four fixed zero-cost columns among ten, with six movable columns of distinct costs: 0.4, perturbed for nothing.
  - Seven fixed columns with nonzero costs and three movable columns of cost 0: 0.3, not perturbed, though every column that can enter is degenerate.
  - This matters for branch and bound's engine, which has no presolve, and for nonbasic equality-row logicals after phase 1. Count only at-lower and at-upper columns?
- **Under the default branch-and-bound engine, the start rule never runs at the root.** The default engine (`Simplex(.primal)`, and `Automatic` for integer models) solves the root with the primal method. §4.6's motivation (panel relaxations degenerate from the first pivot) is then served only when `Simplex(.dual)` is the engine.
- **CP-SAT's relaxation is never perturbed at its start.** It starts every look as `.incremental`, including its cold first one from the all-logical basis. Intended?
- **Finding test 2 asks for a bound that may not exist.** It asks a perturbed stop to carry a bound, but the perturbed multipliers are not dual feasible for the true costs, so the §4.4 bound need not exist. Should the finding instead ask for the bound of the true-cost duals of the stop's basis?
- **Decision 6 is unmeasured on branch and bound.** How many node LPs, dives and probes now end `.limit` instead of finishing within the old 500-iteration overrun? Worth one panel count before G6.
