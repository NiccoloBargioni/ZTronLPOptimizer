*Saved by the orchestrating session from the fix agent's final message.*

---

# Fix cycle for the review of STB-05.2 (removing the phase-1 boxes): REPORT

Both wording findings are corrected, and every item has a green test. All 12 mutants of the review's table F are killed by the existing tests. The equivalent mutant survives, as the review said. There was no defect to repair, so there is no red test and no code change.

- **Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.2/` (`tests.patch`, `sources.patch`, `base/`, `records/`).
- **Scratch copy:** `/private/tmp/claude-501/s/550132051203/scratchpad/pkg3`, re-synced from the checkout before I started.
- **Checkout:** not touched. `DualPhaseOneTests.swift` not touched.
- **Source change:** only doc-comment lines of `removePhaseOneBounds` in `SimplexEngine+Dual.swift`. No code line changed.

| # | Finding | Kind | What I did | Test(s), file | Red record | Green record | Lean |
|---|---|---|---|---|---|---|---|
| 1 | The removal doc's "objective is 0" leaves out two hypotheses of `removal_keeps_status_rule_unless_boxed`: the costs `d` belongs to, no constant, and every nonbasic with d ≠ 0 sitting where the sign of d asks | wording | **Sentence corrected** as the reviewer proposed. It now says: "If cᵀx, for the costs `d` belongs to and without the constant, is 0 at a vertex where every nonbasic sits as `installPhaseOneBounds` or an optimal dual run leaves it (each one with d ≠ 0 at the end of its box the sign of d asks for)…". It adds: "`objectiveValue()` is not that number: it uses the true costs and adds the constant `lp.c0`." | `PhaseOneBoundsTests.demonstration_theObjectiveValueUnderTheBoxesCarriesTheConstant`: `fiveKinds` with c0 = 5 and costs (0, 2, −3, 1, −1), which are dual feasible for the true bounds. Under the boxes cᵀx is 0 and `objectiveValue()` is 5; after the removal nothing is left to flip. | none (a demonstration is green by design) | `records/items1-5-green.txt` | none |
| 2 | "the method that runs next factors the basis and computes them" is true only of `runDual`/`runPrimal` | wording | **Sentence corrected**: "…stale: the caller must factor the basis (`refactorize`, which may repair it) and recompute x_B and d before reading them. `computeDuals` does not check `hasFactor`: it solves with whatever factors `factor` holds, which after a failed update are not the basis's." **A demonstration was possible**, made by hand through the real `exchange` (details below the table). | `PhaseOneBoundsTests.demonstration_computeDualsSolvesWithTheOldFactorsAfterAFailedUpdate` | none | `records/items1-5-green.txt` | none |
| 3 | Table F: 12 mutants "red in the test named", plus 1 equivalent | found sound, traced but not run | **All 13 run**, each alone, against `--filter 'DualPhaseOneTests\|PhaseOneBoundsTests'` (23 tests); the file was restored byte for byte each time (sha256 checked). All 12 are killed by the tests the review names, at the lines it names. F13 (`preferred: .atLower`) survives, as the review says it must. **No test gap.** | `records/mutants.tsv` | `records/mutant-F01.txt` to `records/mutant-F13.txt` | none | none |
| 3+ | The two hash lines, which the review counted as red only by trace | extra check | Each dropped alone: both killed by the new hash test (H1: 4 issues, H2: 16 issues) | `records/mutants.tsv` | `records/mutant-H1.txt`, `records/mutant-H2.txt` | none | none |
| 4a | After the removal the basis hash equals `rebuildHash()`'s, for the (before, after) status pairs the row's tests do not reach | found sound, no test | **Green test.** Made by hand: under the boxes, every nonbasic of the five kinds gets each of the 4 statuses, with d = ±1, on columns and on logicals. The hash equals `rebuildHash()` in every case, and the test asserts that **all 16 pairs** were reached (the row's tests reach 9). | `PhaseOneBoundsTests.theHashFollowsEveryPairOfStatusesOnRemoval` | none | `records/items1-5-green.txt` | none |
| 4b | On removal, a boxed column with d = −0.0 goes `.atLower`; with d = NaN it goes `.atUpper` | found sound, no test | **Green test for −0.0**: lower bound −4 for the column, −2 for the logical; it checks that the input really is −0.0. **Green demonstration for NaN**: upper bound 6 for the column, 9 for the logical. | `PhaseOneBoundsTests.aBoxedOneWithAReducedCostOfMinusZeroGoesToItsLowerBound`, `PhaseOneBoundsTests.demonstration_aBoxedOneWithAReducedCostThatIsNotANumberGoesToItsUpperBound` | none | `records/items1-5-green.txt` | cites `removal_boxed_status_by_sign` (existing) |
| 5 | For the owner: a boxed column with d = −1e-12, inside the dual tolerance, goes to its upper bound | demonstration only | **Green demonstration of today's behaviour**, no repair. With d = −1e-12 and the tolerance 1e-7, the column goes `.atUpper` at 6 (the logical at 9). It sat at 0 in its box, and its lower bound (−4, or −2) is nearer. | `PhaseOneBoundsTests.demonstration_aBoxedOneWithATinyNegativeReducedCostGoesToItsUpperBound` | none | `records/items1-5-green.txt` | none |

**How the item 2 demonstration works.**
- Under the boxes I set `alpha` to zeros and call `exchange(q: 0, r: 0, …)`. It returns false, `hasFactor` is false, and `head[0]` is 0, so the factorization refused the update.
- After `removePhaseOneBounds()`, `computeDuals()` solves with the slack basis's old factors: d₁ = 1 and d₅ = −3.
- After `refactorize()`, `computeDuals()` gives the basis's own values: d₁ = −5 and d₅ = 3.
- What it does not show: the engine path (`runDual` stopping at its iteration limit after a failed exchange). That test is STB-05.3's (`phaseOneRecomputesDualsOnAFactoredBasis`).

## Files changed (in the patches)
- `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`: the doc comment of `removePhaseOneBounds` (base lines 166-174), two paragraphs rewritten. Doc lines only; the function now starts 6 lines lower (line 181 instead of 175).
- `Tests/ZTronLPSimplexTests/PhaseOneBoundsTests.swift`: one extension appended with 6 tests and a private helper `removal(d:logicals:)`. The 5 existing tests are unchanged.
- Kit only: `records/mutate.py` and `records/mutate_hash.py` (the mutant runners), plus the records.

## Commands and counts (scratch copy)
- **Baseline, before any edit** (scratch identical to base): `swift test --filter ZTronLPSimplexTests` gave 264 tests in 46 suites, 120 issues including 89 known. Failing suites (issues): CheckedDualBoundFinding (13), LargeTermRowFinding (8), ResidualRefinementFinding (7), RoundingFloorWarningFinding (3). Record: `records/baseline.txt`.
- **Red run:** none. The cycle has no defect.
- **Tests-only state:** `tests.patch` alone compiles against the base sources (no new declaration). Its results equal the green run below, because the source patch changes only comments.
- **Green:** `swift test --filter PhaseOneBoundsTests` gave 11 of 11 passing, 0 warnings in the file.
- **Mutants:**
  - `python3 -I records/mutate.py <pkg3> <records>`: 13 runs, each with `--filter 'DualPhaseOneTests|PhaseOneBoundsTests'`.
  - `python3 -I records/mutate_hash.py <pkg3> <records>`: 2 runs, each with `--filter PhaseOneBoundsTests`.
  - The file's sha256 after all runs matches the one taken before.
- **Target:** `swift test --filter ZTronLPSimplexTests` gave 270 tests in 46 suites, 120 issues including 89 known. It fails only in the same four finding suites, with the baseline counts. `DualPhaseOneTests` and `PhaseOneBoundsTests` pass. Record: `records/target-simplex.txt`.
- **Warnings-as-errors build, run last:** `swift build --build-tests -Xswiftc -warnings-as-errors` exits 0 with no warning or error lines. Record: `records/werror.txt`.
- **Dry runs in the checkout:** `patch -p1 --dry-run < tests.patch` and `patch -p1 --dry-run < sources.patch` both exit 0. Nothing is deleted, so `-E` is not needed this time.
- **Checkout unchanged since my sync:** `SimplexEngine+Dual.swift`, `PhaseOneBoundsTests.swift` and `DualPhaseOneTests.swift` (12 tests) are byte-identical to `base/`.

## Lean
None: no new mathematics was needed. The −0.0 test cites the existing `removal_boxed_status_by_sign`.

## What a healthy case pays
Nothing. The source change is comments only.

## Beyond the brief (list only, no repair)
- Each mutant is killed by the old tests alone, but the new tests alone let F04, F06, F07, F08, F09 and F12 through.
- F03 and F11 kill the new hash test only through its pair count (fixed columns stop being `.fixed`), not through a hash mismatch.
- The review's line numbers (and those in `mutants.tsv`) are base lines. In the patched file, `removePhaseOneBounds`'s code is 6 lines lower. The author's next kit inserts code after that function; `patch` applies with an offset, but a kit cut from the old base will report fuzz or offset there.

## What no test shows
- The engine path of finding 2 (`runDual` returning `.iterationLimit` right after a failed `exchange`, then the removal, then recomputing duals) is not run; that is STB-05.3's test. The demonstration builds the state by hand through the real `exchange`.
- The demonstration of finding 1 shows the constant `c0`. It does not show the other half of the sentence: that after a stall perturbation `d` belongs to the perturbed `cost`.
- NaN and d = −1e-12 are demonstrations of today's behaviour. Which bound the column should take when |d| is within the tolerance is the owner's question.
- No test here covers a scaled engine.
