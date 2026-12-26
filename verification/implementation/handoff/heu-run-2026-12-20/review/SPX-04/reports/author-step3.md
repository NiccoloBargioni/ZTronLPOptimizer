[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
## SPX-04.3 — built, green, snapped. Stopped here; step 4 not started.

**At the top, as you asked:** I touched one more engine file, `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift` (two lines, 888–889: the primal loop marks the dual weights stale after its exchange). It is in the snap. The snap command I ran is yours with that path added.

**Three things about how the step went:**
- I wrote the code before the tests. The red run was then made against a stub put in afterwards (`prepare` as in step 2, `keepFactorization` with an empty body), and the code was restored from a saved copy.
- One expectation of my own weights test failed in the first green run: I had assumed primal pivots leave `devex` different from 1, and on this model they do not. It was a non-vacuity check of the test, not a promise of the code; I replaced it by planting `engine.devex[0] = 7`. `red.log` predates that edit.
- The first red attempt did not compile (`#expect` on a bare engine property).

**Seconds:** code, tests, red and green took 278 s; the first snap came at 289 s. Reading after the resume took 108 s. Reading before the pause was cut off and I cannot time it; it was the larger part. The suite runs afterwards were about 310 s of machine time.

---

## 1. What the cold path establishes, and what the hot path does with each

**Set by `run` before `prepare`, identical on both paths**
- `iterations`, `phase1Iterations`, `startPerturbations`, `refactorizations`, `artificialBoundInstalls`, `consecutiveResidualFailures`, `blandRemaining`, `fragilePivots` to 0; warnings and both rays cleared; taboo list cleared; `lastMethod`; `dualStartPending = (cutoff == nil)`.

**`restoreTrueData()`, first line of `prepare`, identical on both paths**
- If a bound perturbation, a shift, the ±1e6 boxes or the phase-1 boxes are up: working bounds back to the true ones, nonbasic statuses refitted and placed, hash rebuilt, flags down.
- If `costsPerturbed`: `cost = trueCost`. A cost shift sets that flag itself (`SimplexEngine+Dual.swift` 744).
- After any concluded run these are already down, because `conclude` calls the same function.

**The `.incremental` case, identical on both paths**
- `dualStartPending = false`.
- `resetBoundsToProblem()`. It now stands before the branch; it is the same call the cold path made before `loadBasis`.
- `applyBoundChanges(changes)` after the branch.

**What `loadBasis` sets, item by item**
- **`head`, `pos`, basic statuses.** Cold rebuilds them in the parent's listed order. Hot keeps the engine's: same set by `holdsBasicSet`, engine's order. `parent.basic` is never read on the hot path.
- **Factorization.** Cold drops it; the method's start refactors (update count 0, `iterationsSinceResidualCheck = 0`). Hot keeps it with its updates. `factor.needsRefactor` is tested at the top of the first loop pass of either method, before the first pivot.
- **`iterationsSinceResidualCheck`.** Hot keeps it. It counts pivots since these factors were last checked, so the check comes no later than on a cold start.
- **Nonbasic statuses and values.** Hot uses the same expression as cold, over every nonbasic column: `nonbasicStatus(j, preferred: parent.status[j])`, then `placeNonbasic(j)`.
- **`basisHash`.** `rebuildHash()` on both.
- **`dse`.** Cold sets 1. Hot keeps the weights when every exchange since they were last set to 1 updated them, and sets 1 otherwise (point 3 below). The weights are the squared row norms of B⁻¹ in the engine's order; they read no bound, cost or nonbasic status.
- **`devex`.** `resetPricingWeights()` on both.
- **x_B, y, d, `phase1Pricing`.** Neither path computes them in `prepare`. `runDualFromAnyStart`, `runDual` and `runPrimal` each recompute them at their start from the nonbasic values and `cost`.

**Carried by both paths alike (neither touches them)**
- `cost` after the restore, `tol` (put back by `defer` and by `refine`), `suppressPerturbation` (same), `rng`, `partialSection`, the scratch vectors, the cycle history and stall references (set at each method's start).

**By how the engine's last run ended**
- **Optimal, cut off, at a limit, stopped:** stops happen at `gate.tick()`, at the top of a loop pass, so `head`, `pos` and the factorization agree. `conclude` has taken off any perturbation or boxes. A limit can leave a basis that is neither primal nor dual feasible; `runDualFromAnyStart` takes any start.
- **Infeasible or unbounded:** the basis is the one the claim was made on, or the one the second opinion ended on; the outcome's basis is the engine's either way.
- **After a refinement:** either fresh factors of the returned basis (hot), or `hasFactor == false` (cold).
- **Numerical failure:** `refactorize` throws only after `installSlackBasis`, so `hasFactor` is false; other failures are thrown at a loop top.
- **After primal pivots:** `dualWeightsStale` is up, so the weights begin again from 1.
- **Crossed bounds on a hot start:** the run returns before any method. The factorization is kept, x_B is not recomputed, and nothing reads it before the next method start.

---

## 2. What was built

In `SimplexEngine+Driver.swift`:
```swift
mutating func keepFactorization(takingStatusesOf parent: Basis)
```
and in `prepare`, `.incremental`:
```swift
resetBoundsToProblem()
if holdsBasicSet(of: parent) { hotStarts += 1; keepFactorization(takingStatusesOf: parent) }
else { coldStarts += 1; loadBasis(parent) }
applyBoundChanges(changes)
```

In `SimplexEngine.swift`:
```swift
var dualWeightsStale = false
```
- **Set true:** the primal loop after its exchange (`SimplexEngine+Primal.swift` 889); `run` before `pushDuals`.
- **Set false:** wherever my two files set every `dse[k]` to 1 (`installSlackBasis`, `repairBasis`, cold `loadBasis`, both crashes, `refine`'s restore, `reinstate`) and the hot path's own reset.
- **Not cleared:** the crossover's reset in `SimplexEngine+Crossover.swift` 232, a file I did not touch. The flag can stay up there, which costs one needless reset.

The counters' doc comments are rewritten as you said: they count starts of LPs from `.incremental`, not nodes.

## 3. The DSE decision, as HiGHS does it

Read:
- `HEkkDual.cpp` 132–183: weights are kept only under `has_dual_steepest_edge_weights`; otherwise unit weights.
- `HEkkPrimal.cpp` 395–401 and 1507–1510: the primal updates the dual weights when they exist, and assigns 1 when they do not.
- `HEkkPrimal.cpp` 403–421: primal edge weights begin afresh at every solve.
- `HEkk.cpp` 302–309: a new basis drops the flag.

So: valid weights are kept, invalid ones begin from 1, and the primal weights begin again at each start.

Where this engine differs:
- HiGHS's primal maintains the dual weights at each pivot; this engine marks them stale and restarts them. Maintaining them is a feature the row does not name.
- Without weights at a near-optimal start HiGHS switches to dual Devex; this engine restarts its own recurrence from 1, as its cold start does.
- HiGHS computes exact weights for a far-from-optimal non-logical basis; this engine never does.

## 4. Tests

`swift test --filter HotStartTests`.
- **Red:** 88 issues in 7 tests (60 of them the hot and cold counts of the row's 30 nodes).
- **Green:** 12 tests in the suite passed, no warnings.

Mine:
- **`aChildSolvedHotEqualsTheChildSolvedCold`** (`.dual`): 30 nodes over random MILPs of varying size, down and up in turn. Each asserts the start was hot and the reference cold, same status, objective to 1e-9, x to 1e-7. The hot child's basis is loaded on a fresh engine with limit 0 and found primal and dual feasible at the same objective. Both optimal and infeasible endings occur.
- **`everyIncrementalStartIsCountedOnce`** (both methods): step 2's test restated as the amended row says.
- **`aParentListedInAnotherOrderStartsHot`:** `basic` reversed; 0 refactorizations at the start; the engine's `head` changes in exactly one position after one pivot; the factorization still solves with it; answer equals cold.
- **`aChildAfterALimitOrACutoffEqualsTheChildSolvedCold`.**
- **`aHotChildWithoutAFeasiblePointIsInfeasible`:** infeasible with a dual ray, as cold; the next node's answer is right.
- **`theSameRunsOnTwoEnginesAreTheSameToTheLastBit`:** five runs, hot and cold mixed; outcomes, bases and counts identical bit for bit.
- **`weightsLeftBehindByPrimalPivotsBeginAgainFromOne`:** kept exactly after dual pivots; stale after a primal child; 1 at the next hot start; primal weights reset.

**What I changed in the reviewer's `aNodeStartIsCountedHoweverItsRunEnds`:**
- One paragraph added to its comment.
- A second engine `other` that never solved the root.
- After the crossed start: `engine.hotStarts == 1`, `engine.coldStarts == 0` (was `coldStarts == 1`); on `other`, `.infeasible` with `coldStarts == 1`, `hotStarts == 0`.
- After the one-iteration start: `engine.hotStarts == 2`, `coldStarts == 0` (was 2 and 0 the other way); on `other`, `coldStarts == 2`, `hotStarts == 0`.
- Nothing else.

## 5. `loadBasis`'s shortcut and the open finding

- From `.incremental` with a basis the engine returned, the hot path now comes first and the shortcut is not reached.
- It is still reached from `.basis`, and from `.incremental` only with a basis whose two fields disagree.
- The step-1 finding is unchanged and still red. I refreshed the line numbers in its comment (117, 127 to 150).

## 6. The whole simplex target, and determinism

- **After:** 537 tests, 33 failing, 194 issues (69 known).
- **Before** (step-2 files put back, then step 3 restored and checked against the snap's hashes): 531 tests, the same 33 names with the same issue counts.
- The only difference is my 6 new tests. `simplex-suite.log` has both tails and the list.
- `DeterminismAcrossThreadsTests` and `L5LimitRetryTests` pass on the step-3 state. I did not run the rest of the branch-and-bound target.

## 7. Beside the row's letter

- **Behaviour change for a child solved right after its parent.** Until now the shortcut kept `devex`, and kept `dse` even after primal pivots. Now `devex` restarts at every hot start and stale `dse` restarts. Answers are unaffected; pivot choices of a `.primal` node engine can change.
- The row's test also checks x and the returned basis.

## 8. Noticed on the way

- A hot start can end `.cutoff` at its first pass on values from factors that carry earlier updates, as any mid-run cutoff does. The bound that leaves the run is the checked one; DEF-03's sampled cold re-solves are the planned defence.
- `nonbasicStatus` (`SimplexEngine.swift` about line 463) picks the bound nearest the engine's current `x[j]` when the parent's status does not fit. A column the parent calls fixed is boxed between `resetBoundsToProblem` and `applyBoundChanges`, so its placement can depend on the previous run. This is on both paths, and the child's own changes normally fix it again.
- Lint in the copy shows the same 18 lines as before, none in my files.

## 9. For the next authors

- A new site that exchanges basic columns without updating `dse` must set `dualWeightsStale`; one that sets every weight to 1 should clear it.
- SPX-05.4's snapshot should save the flag with the weights.
- x_B is recomputed at each method's start, not in `prepare`; DEF-03.5's hook has to act there.
- DEF-03's `forceColdStart` and `hotStartsAllowed` belong in the `if holdsBasicSet(of: parent)` of `prepare`.
- The row's test takes `[Simplex.Method.dual]`; step 4 adds `.primal` there.

Everything is in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.3` (`files/`, `sha256`, `red.log`, `green.log`, `simplex-suite.log`, `determinism-and-l5.log`).
