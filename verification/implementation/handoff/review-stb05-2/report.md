# Review of STB-05.2 (the removal of the phase-1 boxes)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.2` (its paths under `tree/` are that snapshot's). Its script is in `models/` beside this file.*

---

**Counts: 0 defects, 0 unsound claims, 0 test gaps, 2 wording items.** The step does what row STB-05.2 and §4.5 ask.
- Every one-line mutant you listed, and the others I tried, fails at least one of the 12 tests. The one exception is `preferred: .atLower`, which behaves exactly like the original and so cannot fail a test (see F).
- All the numbers the tests expect were redone exactly. Script: `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-2/work/redo_numbers.py`.

## Findings

1. **Wording. The doc's "objective is 0 ⇒ every status keeps its sign rule" leaves out two of the Lean theorem's hypotheses.** `tree/Sources/ZTronLPSimplex/SimplexEngine+Dual.swift:165-168`.
   - *What is missing (traced):* `removal_keeps_status_rule_unless_boxed` assumes `hp` and takes `dot c x` for the costs `c` that `d` belongs to.
     - `hp`: every nonbasic with d ≠ 0 sits at the end of its box that the sign of d asks for.
     - `objectiveValue()` (`SimplexEngine.swift:729-733`) is a different number: it uses `trueCost` and adds `lp.c0`.
   - *Scenario:* `fiveKinds` with c0 = 5 and a dual-feasible end of phase 1.
     - `objectiveValue()` returns 5, not 0, so a caller that reads the doc literally concludes "not dual feasible".
     - After a stall perturbation (Dual:516/531), `d` belongs to the perturbed `cost`, and an objective of 0 under the true costs says nothing about the sign of that `d`.
   - The install doc (line 129) does say "for the costs `d` belongs to"; the removal doc does not.
   - **Test:** none (wording only).
   - **Repair:** write "if cᵀx, for the costs `d` belongs to and without the constant, is 0 at a vertex where every nonbasic sits as `installPhaseOneBounds` or an optimal dual run leaves it". Costs nothing.

2. **Wording. "the method that runs next factors the basis and computes them" (lines 170-172) is true of `runDual` and `runPrimal`, but not of the next step row STB-05.3 names ("remove, recompute duals").**
   - *Traced:* `computeDuals` (`SimplexEngine.swift:555-566`) and `computeDualsAsync` (`Primal.swift:72-76`) call `factor.btran` without checking `hasFactor`.
   - *Scenario:* `runDual` returns `.iterationLimit` right after `exchange` failed (`Primal.swift:539-541`; the limit is checked at `Dual.swift:248`, before the refactor at 250).
     - Here `head` is already the new basis and `factor` still holds the old one plus its etas.
     - Removal leaves x_B stale, as documented. The duals recomputed next come from factors that are not the basis's.
   - **Test (STB-05.3's):**
     - Name: `phaseOneRecomputesDualsOnAFactoredBasis`.
     - Setup: on `fiveKinds(c: [3, -2, 5, 1, -1])` with the slack basis, force the update failure at the last allowed iteration (a fault hook).
     - Assertion: after `runDualPhaseOne`, `d[j] == cost[j] − a_jᵀy` to 1e-9 for every nonbasic, with y computed after a fresh `refactorize()`.
   - **Repair:**
     - Doc: "the caller must factor the basis (`refactorize`, which may repair it) and recompute x_B and d before reading them".
     - In STB-05.3: `if !hasFactor { try refactorize() }`, then `computePrimals()`, then compute the duals.
     - Healthy cases pay nothing.

## Found sound

**Your questions A to F**

- **A, branching on the kind instead of "sat at 0".** The two readings agree on every state the boxes allow (traced, `Dual.swift:182-183`).
  - **Lower-only, upper-only, free:** they reach `nonbasicStatus`, and its answer does not depend on `preferred` or on x. It gives `.atLower`, `.atUpper` or `.free`.
  - **Fixed** (also a boxed column made equal by a node, since `trueLower`/`trueUpper` carry node bounds): `lower == upper` gives `boxed` false, and `nonbasicStatus` returns `.fixed` at line 396. That matches the `.fixed` the install gave it.
  - **Boxed:** its box is [0, 0], so x = 0 whatever its status was. `exchange` makes it `.fixed` (`Primal:534`), and so do `repairBasis` and `installSlackBasis`. It always "sat at 0".
  - **`.free` before the call:** unreachable under the boxes. The dual method only gives `.atLower`/`.atUpper` (Dual:488) or `.fixed`. If it were reached, `nonbasicStatus(preferred: .free)` still gives the one status of the kind, and the hash is right (no token to remove).
  - **Basic at the removal:** its bounds are restored (178-179, before the `pos` guard), its status and hash are untouched, and x_B is recomputed.
- **B, the `x[j]` read.** `nonbasicStatus`'s nearest-bound branch (`SimplexEngine.swift:404-406`) cannot be reached from this function.
  - The call happens only when `!boxed`: either lo == up (returns at 396) or one side is infinite (so `hasLower && hasUpper` is false). With NaN bounds every comparison is false, so it is also unreachable.
  - So x is never read here. `repairBasis` likewise never reaches the x branch (preferred `.atLower`).
- **C, the hash, all 16 (before, after) pairs.**
  - Rule: remove the token if before is `.atUpper`, add it if after is `.atUpper` (184/186). That is exactly what `rebuildHash` (`SimplexEngine.swift:380-390`) counts for a nonbasic. `.atUpper`→`.atUpper` cancels out, which is correct. Basics are untouched.
  - Pairs the tests exercise: `.atLower`→`.free/.atLower/.atUpper`, `.atUpper`→`.free/.atLower/.atUpper`, `.fixed`→`.atLower/.atUpper/.fixed`.
  - Dropping either hash line makes line 254 (case 2, or case 1) and line 279 red. You can count the hash line as seen red by mutation trace.
- **D, the value of d.**
  - NaN gives `.atUpper`, at a finite bound. −0.0 gives `.atLower`, as the Lean d = 0 and the install do. Neither is harmful, because STB-05.3 recomputes d and flips, and a flip always repairs a boxed column.
  - The doc requires "the reduced costs of the basis" (162-163) but does not say for which costs. At a return from `runDual` that is `cost`.
    - Cost shifts cannot happen under the boxes: every nonbasic has two finite bounds, so it flips first.
    - The stall/`.always` perturbation can make `cost` differ from `trueCost` (see finding 1).
- **E, without a factorization.**
  - The doc states it (170-172). `runDual` (Dual:227-228), `runPrimal` (Primal:630-631) and `runDualFromAnyStart` (Driver:1056-1057) refactor if needed and call `computePrimals` unconditionally.
  - `conclude` reads x_B only under `hasFactor &&` (Driver:1248).
  - `installArtificialBounds` (the fallback of STB-05.6) does not read x_B.
- **F, mutants, each red in the test named** (traced against the 12 tests):

  | Mutant | Red in |
  |---|---|
  | `>` for `>=` | test 1, case 0 (boxed column, d = 0) |
  | a tolerance `>= -tol` (tol = 1e-7, `Strategy.swift:12`) | test 1, case 1 (d = −1e-9) |
  | `lower != upper` dropped | test 1, kind 4 (expects `.fixed`) |
  | bounds restored only for nonbasics | 246, 280, 300 |
  | `placeNonbasic` dropped | 251 |
  | flag left up | 245, 298 |
  | `computePrimals` dropped | 278 (start x_B is (2, 8, 7, 1, 5), the box vertex's is (−999, −1, −1, 0, 0)) |
  | `computePrimals` unconditional | 298 (the factor is still the slack basis's, so x_B would become (2, 8, 7, 1, 5)) |
  | `guard phaseOneBounds` dropped | 309 (boxed column 3 at −4 with d = −3 would move to 6) |
  | boxed rule taken from `nonbasicStatus` (nearest to 0) | test 1, cases 1 and 2 |
  | `\|\|` for `&&` in `boxed` | test 1 (the upper-only column goes to −∞, the fixed one is not `.fixed`) |
  | upper-bound term dropped from `boxed` | 279 (lower-only column with d = −2 goes to +∞) |

  - `preferred: .atLower` for `preferred: before` cannot fail any test, because on the one-sided, free and fixed kinds `nonbasicStatus` ignores `preferred`. It is not a test gap.
- **The numbers, redone exactly (Fraction):**
  - **Slack basis:** x_N in the boxes is (−1000, 1, −1, 0, 0), so x_B = (−999, −1, −1, 0, 0) and cᵀx = −3007.
  - **Structural basis:** y = (3, −5, 15, 16, −17), the logicals sit at (−1000, 1, −1, 0, 0), x = (−1003, 3, −1, 0, 0), and cᵀx = −3020.
  - **After removal:**
    - columns: (0, 2, 3, −4, 5) with statuses (`.free`, `.atLower`, `.atUpper`, `.atLower`, `.fixed`);
    - logicals: (0, 3, 7, −2, 4).
  - **Unweighted infeasibility left after flips:** max(3, 2, 5) = 5 and max(3, 5, 15) = 15. The boxed column (d = 1) and the boxed logical (d = 16) go to lower, so nothing is flipped.
  - **Test 1, case 2:** Σ d·x = 0·1000 + 0·1 + 0·(−1) + (−3)·0 + 2·0 = 0. Every case satisfies the Lean `hp`.

**Other checks**

- **Lean match.** Line 183 is `removal_boxed_status_by_sign` (`0 ≤ d` gives lower, otherwise upper, no tolerance). The other kinds match `Allowed`, and `.fixed` is the engine's single status for a Lean "boxed" with lo = hi.
- **Run evidence.** The red run had 3 of the 4 new tests red. The whole target fails only in the five suites that fail on purpose (121 issues, 89 known), the same as the baseline.

## For later steps of the group

- **STB-05.3, the factor:** after removal, refactor if `!hasFactor` before computing duals (finding 2). `refactorize` sets `hasFactor` without calling `computePrimals`. If a stop or failure comes between them, `conclude` (Driver:1248) reads a stale x_B as current, because the flags are already down and nothing recomputes it.
- **STB-05.3, after the flips:** removal, then recomputing duals, then `restoreDualFeasibilityByFlipping` can flip boxed columns. x_B is then stale again (`flipped`): call `computePrimals` before `runDual`.
- **STB-05.3, the duals:** set `cost = trueCost` (and lower `costsPerturbed`) before recomputing the duals. Otherwise a stall perturbation (Dual:516/531) decides `.dualFeasible`. Decide by the flips on the true costs, not by `objectiveValue()`, which includes `lp.c0`.
- **STB-05.3/05.6, the order of removals:** remove the phase-1 boxes before anything installs the ±1e6 boxes. `installArtificialBounds` tests `lower == -inf`, so it sees no infinite bound while the phase-1 boxes are on.
- **Scaled engines:** the removal is correct in scaled space (a positive scale keeps the sign of d), but no test covers it. STB-05.3's family should include one.

## For the owner

- When |d| ≤ the dual tolerance, both bounds of a boxed column are dual feasible. Should the removal then take the bound nearest to 0 or to its primal value, rather than lower by the sign? Today d = −1e-12 sends the column to upper, which can enlarge phase 2's primal infeasibility.
- Should `removePhaseOneBounds` itself factor when `!hasFactor` (it would have to throw, and the factorization may repair the basis), instead of leaving that to every caller?
