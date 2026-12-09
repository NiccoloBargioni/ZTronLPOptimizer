*Saved by the orchestrating session from the author's final message (a sub-agent's write of a report file is refused).*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.2/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `baseline.txt`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and full logs in `logs/`. There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok`, and the checkout was not touched. Replayed on pristine copies of the two files, the kit gives the same bytes as the scratch final state.

# STB-05.2 — `removePhaseOneBounds()`

## Built

- **Code:** `removePhaseOneBounds()` in `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, lines 155-191 (doc 155-174, 17 lines of code). The only anchor in `Sources` is the first doc line of `perturbCosts`; no line of STB-05.1 is an anchor.
- **Tests:** four, appended at the end of `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` as `extension DualPhaseOneTests` (lines 206-311, 74 lines of code).
- **Append instead of replacement:** the tests are an append at end of file, not a string replacement, so the fix cycle of STB-05.1 can change its tests without breaking the kit. `edit.py` asserts first that the file ends with the suite's closing brace and that `@Suite struct DualPhaseOneTests`, `fiveKinds(c:)` and `engine(on:structuralBasis:)` are each there once.

## Decisions

1. **The code branches on the kind, not on "sat at 0".** The two are the same on every state the boxes allow:
   - For a lower-only, upper-only, free or fixed true bound, `nonbasicStatus(_:preferred:)` returns one status whatever is preferred and wherever the variable sat. That is the status the row names.
   - A boxed nonbasic always sat at 0 (its box is [0, 0]) and takes the sign of d: at lower if d ≥ 0, at upper if d < 0, no tolerance (`removal_boxed_status_by_sign`).
   - *Other reading:* test `x[j] == 0`. It differs only for a boxed nonbasic that is not at 0, where it would give the preferred or nearest bound, which is the refuted rule.
   - A free nonbasic never sits at 0 under the boxes (its ends are ±1000); the row's "free `.free`" is what `nonbasicStatus` gives it.
2. **A fixed one (true lower = upper) gets `.fixed`**, not a bound by the sign of d. The row names "boxed" only; `.fixed` is the engine's status for that kind and has no sign rule.
3. **The others** (nonbasics that did not sit at 0):

   | Sat | Gets | Objective 0 | Objective < 0 |
   |---|---|---|---|
   | lower-only at 1 (d ≤ 0) | `.atLower`, at its true lower bound | d = 0: dual feasible | d < 0 stays: infeasible by −d |
   | upper-only at −1 (d ≥ 0) | `.atUpper`, at its true upper bound | d = 0: dual feasible | d > 0 stays: infeasible by d |
   | free at ±1000 | `.free`, at 0 | d = 0: dual feasible | d ≠ 0 stays: infeasible by \|d\| |

   The objective-0 column is `removal_keeps_status_rule_unless_boxed`. In the other column no status could repair the variable: its true bounds allow one only.
4. **"Recompute x_B" without a factorization: the basic values are left as they are, stale** (`if hasFactor { computePrimals() }`, as `conclude` and `leaveFace` do).
   - Bounds, statuses, nonbasic values and the flag are restored all the same.
   - I did not factor there: the function would have to throw, and `refactorize` may repair the basis, which changes it.
   - It can happen in a real run: `runDual` returns `.iterationLimit` right after an update failed, because `exchange` lowers `hasFactor` and the limit is checked before the refactorization.
   - STB-05.3 has to factor before it recomputes the duals in any case.
5. **`guard phaseOneBounds`:** without the boxes the function does nothing, as `removeArtificialBounds` does.
6. **`d` is read as it is.** After a run that perturbed or shifted costs it is not that of the true costs; STB-05.3 recomputes the duals and flips.
7. **`restoreTrueData` is unchanged.** It stays the restoration of an interrupted run: boxed to the bound nearest to 0, no recompute.

## Tests (`swift test --filter DualPhaseOneTests`: 12 tests, 1 suite)

| Test | Against the stub | Shows |
|---|---|---|
| `removingRestoresTheTrueBounds` (the row's) | red, 42 issues | Three cases × nonbasic columns and nonbasic logicals. Cases 1-2: the ones that sat at 0, with the boxed one at d = 0 (`.atLower`) and d = −1e-9 (`.atUpper`). Case 3: the others, placed at 1000, 1, −1 on reduced costs that are 0 at the removal, with the boxed one at d = −3. In all three the objective is 0, the ten bounds are true, statuses and values are as named, the flag is down, and `restoreDualFeasibilityByFlipping()` is (0, no flip). The hash line is a guard. |
| `removingFromANegativeObjectiveGivesTheStartBack` | red, 8 issues | Costs (3, −2, 5, 1, −1) on both bases, objective −3007 and −3020. Install, `computePrimals`, then removal give back the start: statuses, bounds, hash, and the values to 1e-9, so x_B was recomputed. The infeasibility that no flip repairs is the one before the boxes: 5, and 15 on the structural basis. |
| `withoutAFactorizationTheBasicValuesAreLeftAsTheyAre` | red, 3 issues | With `hasFactor = false`, the basic values stay (−999, −1, −1, 0, 0) bit for bit; the nonbasic ones are (0, 2, 3, −4, 5); bounds are true, flag down. |
| `removingWithoutTheBoxesChangesNothing` | **guard** | A boxed column at lower with d = −3 and no boxes in place: statuses and values unchanged. |

A boxed nonbasic left on the bound nearest to 0 fails cases 2 and 3 of the row's test: by its status, and in case 3 also by the flip. The eight tests of STB-05.1 stay green.

## Findings

None.

## Numbers

- **Baseline** (checkout with STB-05.1): 256 tests, 46 suites, 121 issues (89 known). Failing suites: the four that fail on purpose and `PhaseOneBoundsFindingTests`.
- **Final state:** 260 tests, 46 suites, 121 issues (89 known). No failing line differs from the baseline.
- **`swift build --build-tests -Xswiftc -warnings-as-errors`:** `Build complete!`, no warning.

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| `swift test --filter ZTronLPSimplexTests` (baseline) | 101.7 |
| `swift test --filter DualPhaseOneTests` after `tests` + `stub` (red, 53 issues) | 31.1 |
| `swift test --filter DualPhaseOneTests` after `final` (green, 12 of 12) | 25.2 |
| `swift test --filter ZTronLPSimplexTests` (final state) | 21.1 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 55.4 |

## What no test shows

- No run calls the function yet. The states are made by hand: install, then `d` set as pivots would leave it.
- The guard test and the hash line were not seen red.
- Reduced costs that are not numbers, and scaled engines.
- Only `ZTronLPSimplexTests` was run.
