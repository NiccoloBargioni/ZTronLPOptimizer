*Saved by the orchestrating session from the fix agent's final message.*

---

# Fix cycle for the review of STB-05.1 (the boxes of dual phase 1): REPORT

The `pushDuals` defect is repaired, the working-bounds comment is corrected, and every item has its test; all five mutants are killed. The kit is ready to apply: both patches pass a dry run in the checkout.

- **Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.1/` (`tests.patch`, `sources.patch`, `base/`, `records/`).
- **Scratch copy:** `/private/tmp/claude-501/s/550132051203/scratchpad/pkg3`.
- **Checkout:** not touched.
- **REPORT.md is not in the kit.** The harness refused to let me write it, so this message is the report. Please save it there yourself.

| # | Finding | Kind | What I did | Test(s), file | Red record | Green record | Lean |
|---|---|---|---|---|---|---|---|
| 1 | `pushDuals` (`SimplexEngine+Crossover.swift:58`) does not name `phaseOneBounds`, so a push under the boxes reads them as bounds | defect | **Repaired**: `\|\| phaseOneBounds` added to the condition. The finding test went green unchanged in its own file. I then moved it into `PhaseOneBoundsTests` with its body unchanged and deleted `PhaseOneBoundsFindingTests.swift`. Only its doc comment changed: "is not among them" became "was not among them … repaired in the review's fix cycle". | `PhaseOneBoundsTests.pushingDualsStartsFromTheTrueBounds`, `Tests/ZTronLPSimplexTests/PhaseOneBoundsTests.swift` | `records/item1-pushDuals-red.txt`: fails at line 31; the control at line 26 passes. Tests-only state: `records/testsonly-red.txt` | `records/item1-pushDuals-green.txt` (test still in its own file); `records/items1-3-green.txt` (after the move) | none needed |
| 2 | Review finding 1: the sentence "Working bounds: the true bounds, possibly perturbed or made artificially finite." (`SimplexEngine.swift:154`) does not cover the phase-1 boxes | wording | **Sentence corrected** to: "…made artificially finite, or, while `phaseOneBounds` is up, the boxes of dual phase 1, which replace finite true bounds too." | `PhaseOneBoundsTests.demonstration_theBoxesOfDualPhaseOneReplaceAFiniteTrueBound`: column 1 of `fiveKinds` has true bounds [2, ∞) and working bounds [0, 1] under the boxes; of the three flags only `phaseOneBounds` is up | none (a demonstration is green by design) | `records/items1-3-green.txt` | none |
| 3a | A reduced cost of −0.0 is placed `.atLower`, like 0 | found sound, no test | **Green test added**, on columns and on logicals. It checks that the input really is −0.0, and that status and x match those for d = +0. | `PhaseOneBoundsTests.aReducedCostOfMinusZeroIsPlacedLikeZero` | none | `records/items1-3-green.txt` | cites the existing `place` and `placement_is_dual_feasible_in_the_box` |
| 3b | A reduced cost that is NaN is placed `.atUpper` | found sound, no test | **Green demonstration added**, on columns and on logicals: statuses are `.atUpper` three times then `.fixed` twice, and x = (1000, 1, 0, 0, 0) | `PhaseOneBoundsTests.demonstration_aReducedCostThatIsNotANumberIsPlacedAtTheUpperEnd` | none | `records/items1-3-green.txt` | none |
| 3c | Huge finite true bounds (1e300, `greatestFiniteMagnitude`) count as finite | found sound, no test; open question for the owner | **Green demonstration of today's behaviour**, not a claim that it is right (h is 1e300 or gfm, both tested): [−h, ∞) gets [0, 1]; (−∞, h] gets [−1, 0]; [−h, h] gets [0, 0] and is `.fixed`; [2, h] also gets [0, 0] and is `.fixed`. The control [2, ∞) gets [0, 1]. The test also checks that the engine keeps the huge true bounds as given. | `PhaseOneBoundsTests.demonstration_aHugeFiniteTrueBoundCountsAsFinite` | none | `records/items1-3-green.txt` | none |
| 4 | The four reader edits, each removed alone, plus a fifth mutant for the repair of item 1 | test-gap check | **All five are killed** when both suites run, and every file was restored byte for byte (sha256 checked). Details in the mutant list below. | see `records/mutants.tsv` | `records/mutant-M1.txt` to `records/mutant-M5.txt` | none | none |

**Mutants of item 4** (each run on `--filter 'DualPhaseOneTests|PhaseOneBoundsTests'`, 13 tests):
- **M1**, `restoreTrueData`'s condition: 3 of the 8 `DualPhaseOneTests` fail (`theTrueDataComesBackFromTheBoxes`, `aStoppedRunIsConcludedOnTheTrueBounds`, `theNextRunSolvesTheTrueProblem`), and so does the moved test.
- **M2**, the lowering of the flag in `restoreTrueData`: 2 of 8 fail (`theTrueDataComesBackFromTheBoxes`, `aStoppedRunIsConcludedOnTheTrueBounds`).
- **M3**, `conclude`'s condition: 1 of 8 fails (`aStoppedRunIsConcludedOnTheTrueBounds`).
- **M4**, the cutoff test in `runDual`: 1 of 8 fails (`aCutoffDoesNotEndARunUnderTheBoxes`).
- **M5**, my repair of item 1: only the moved test fails.

## Files changed or created
- `Sources/ZTronLPSimplex/SimplexEngine+Crossover.swift`: line 58 gets `|| phaseOneBounds` (the repair of item 1).
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: the doc comment on `lower`/`upper` at line 154, now three lines (item 2).
- `Tests/ZTronLPSimplexTests/PhaseOneBoundsTests.swift`: new suite `PhaseOneBoundsTests` with 5 tests. It has private copies of `fiveKinds` and `engine(on:)` and a private helper `placement`.
- `Tests/ZTronLPSimplexTests/PhaseOneBoundsFindingTests.swift`: deleted. **Apply `tests.patch` with `patch -p1 -E < tests.patch`.** Without `-E`, Apple's patch 2.0 leaves a 0-byte file. I checked this on a copy of the base; with `-E` the result matches the scratch tree exactly.
- In the kit only: `records/mutate.py` (runs the mutants) and the `records/*.txt`, `*.log` and `*.tsv` files.
- `DualPhaseOneTests.swift`: not touched.

## Commands and counts (scratch copy)
- **Baseline, before any edit:**
  - `swift test --filter ZTronLPSimplexTests`: 256 tests in 46 suites, 121 issues including 89 known.
  - Failing suites (issues): CheckedDualBoundFinding (13), LargeTermRowFinding (8), ResidualRefinementFinding (7), RoundingFloorWarningFinding (3), PhaseOneBoundsFinding (1).
  - `swift test --filter ZTronLPInteriorPointTests`: 83 tests, passed, 8 known issues.
  - Record: `records/baseline.txt`.
- **Red, item 1:** `swift test --filter PhaseOneBoundsFindingTests`: 1 test, 1 issue, at `PhaseOneBoundsFindingTests.swift:31`.
- **Red, tests-only state** (sources as in the checkout, new test file added): `swift test --filter PhaseOneBoundsTests`: 5 tests; `pushingDualsStartsFromTheTrueBounds` fails (1 issue, line 72), the other 4 pass.
- **Green after the repair:**
  - `swift test --filter PhaseOneBoundsFindingTests`, with the test still in its own file: 1 of 1 passes.
  - After the move, `swift test --filter PhaseOneBoundsTests`: 5 of 5 pass.
- **Mutants:** `python3 -I records/mutate.py <pkg3> <records>`. Results are in `records/mutants.tsv`.
- **Target run, `swift test --filter ZTronLPSimplexTests`:**
  - 260 tests in 46 suites, 120 issues including 89 known.
  - It fails only in the four older finding suites, with the baseline counts: CheckedDualBoundFinding (13), LargeTermRowFinding (8), ResidualRefinementFinding (7), RoundingFloorWarningFinding (3).
  - `DualPhaseOneTests` and `PhaseOneBoundsTests` pass.
  - Record: `records/target-simplex.txt`.
- **`swift test --filter ZTronLPInteriorPointTests`:** 83 tests, passed, 8 known issues, as in the baseline. Record: `records/target-ip.txt`.
- **Warnings-as-errors build, run last:** `swift build --build-tests -Xswiftc -warnings-as-errors` exits 0 with no warning or error lines. Record: `records/werror.txt`.
- **Dry runs in the checkout:** `patch -p1 --dry-run < tests.patch` and `patch -p1 --dry-run < sources.patch` both exit 0.

## Lean
None: no new mathematics was needed. The −0.0 test cites the existing `place` and `placement_is_dual_feasible_in_the_box` (`verification/lean/DualPhaseOne.lean`, lines 262 and 427).

## What a healthy case pays
- **Repair of item 1:** one more Bool read in `pushDuals`. When `phaseOneBounds` is down, nothing changes. The Simplex target run fails in the same suites with the same issue counts as the baseline. The interior-point tests, which use the crossover, pass 83 of 83 with 8 known issues, as before. Nothing is refused.
- **Item 2:** a comment only.

## Beyond the brief (list only, no repair)
- `patch` without `-E` leaves an empty `PhaseOneBoundsFindingTests.swift` behind.
- The moved test is unchanged, so it still calls `DualPhaseOneTests.engine(on:)` and `DualPhaseOneTests.fiveKinds(c:)`.
  - The checkout's `DualPhaseOneTests.swift` has changed since my sync, from the author's appends. Both helpers are still there with the same signatures.
  - A rename there would break the moved test. The private copies in `PhaseOneBoundsTests` could replace those two calls.
- M1 to M4 were measured against the 8-test snapshot of `DualPhaseOneTests.swift` taken at sync time.
- The review's test numbers for the killers of the reader mutants do not match the order of tests in the file (for example "test 5" for the cutoff mutant, which is the 8th test). The killing tests I measured are named in the mutant list above.
- Each suite alone lets some mutants through: M2, M3 and M4 pass `PhaseOneBoundsTests`, and M5 passes `DualPhaseOneTests`. Each is killed when both suites run.

## What no test shows
- No production path reaches `pushDuals` with the boxes in place today. The test calls `pushDuals` directly on an engine left under the boxes. It checks only that the push starts from the true bounds, not how good the push is after `restoreTrueData` re-places each nonbasic at its nearest bound (the review's STB-05.2 note).
- The NaN and huge-bound tests are demonstrations of today's behaviour. Whether a huge finite bound should count as infinite is the owner's open question.
- No test here covers the boxes on a scaled engine.
- The corrected sentence is demonstrated on one column (lower-only, true lower bound 2, working bounds [0, 1]). The boxed and fixed cases ([−4, 6] and [5, 5] becoming [0, 0]) are covered by the existing `phaseOneBoxesFollowTheTable`.
