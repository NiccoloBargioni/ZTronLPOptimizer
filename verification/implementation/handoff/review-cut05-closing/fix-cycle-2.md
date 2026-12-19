CUT-05 closing review, fix cycle 2: the fallback to the row as it came, plus the three mutant tests

Done as specified. CutTests 144 of 144 green. CutReviewFindingTests: the 38 tests fail exactly as they did before cycle 1. No recorded measurement moved. Build: 0 warnings after a forced rebuild of the touched files. Lint unchanged.

SIGNATURE CHANGE
- `GomoryCuts.scaledToOwnColumn(_:structuralColumns:)` now returns `Tableau.Row?`. It returns `nil` exactly where it returned the row unchanged before. `gomoryRow` reads a non-nil result as "the scaling changed the row".
- New private helper `cutOf(_:lp:basis:x:bounds:integer:)`: the chain shifted → coefficients → settleSmallTerms → dropped finite → relaxation < 1, called on the scaled row and, only on `.unbounded`, on the row as it came.
- `gomoryRow` returns the cut of the row as it came if it has one; otherwise the scaled row's refusal. It now builds `bounds` and the integer flags once for both calls, behind the same `lp.scaling == nil` precondition that `shifted` has.
- Docs updated:
  - `gomoryRow`: a paragraph on the fallback, its guarantee ("a row that has a cut without the scaling is never refused as `.unbounded` because of it") and its limit (the cut of the row as it came may be the weaker one).
  - Refusals "of the row the cut is built from"; Guarantees cite `N4_own_column_exempt` and `W1_row_identity`; Cost updated.
  - `scaledToOwnColumn`: `nil` and the fallback.
  - `shifted` step 3: one clause.
- The cycle-1 tests of the function now check `== nil` and unwrap the result with `#require`.

LINES PER FILE, since cycle 1 (cumulative against the repository in brackets)
- GomoryCuts.swift: 1305 → 1342, +60 −23 (repository 1153 → 1342: +193 −9).
- Tableau.swift: unchanged (+3 −1 against the repository).
- CutTests.swift: 6868 → 7067, +226 −27 (+677 −141 against the repository).
- CutTests+ReviewGaps.swift: 862 → 903, +41 (+119 against the repository).
- CutReviewFindingTests.swift: 906 → 865, −41. Against the repository it is now deletions only: −60, the three moved tests.

NEW TESTS (CutTests)
- aRowThatTheScalingMakesUnboundedHasTheCutOfTheRowAsItCame: on the finding's model, `gomoryRow` equals, bit for bit, the chain run in the test on the unscaled row (terms, fraction, valueError, dropped, basicColumn). Terms [x1], f0 0.5. The cut holds (`spare` ≥ 0) at all 91 feasible integer points of the grid (x0 0…10, x3 and x4 −3…3, x2 and x1 from the rows) and is violated at the LP point by at least 0.99.
- aRowRefusedScaledAndAsItCameHasTheRefusalOfTheScaledRow: the same model with x0 free. The row as it came gives `.fraction`; `gomoryRow` gives `.unbounded(column: 3)`, the scaled row's refusal.
- aScaledRowRefusedForAnotherReasonIsNotTriedAsItCame:
  - 3x0 = 7.5 stays `.noTerm`, although the row as it came has a cut.
  - The turned-around model, 3x0 + x1 = 6 with x0 in [−4e15, ∞), basic at 2: scaled, the right-hand side is 4e15 + 2, so `.fraction`. As it came, 4e15·2⁻⁵⁴ = 0.222 moves it, and it has a cut with f0 = 0.778 and terms on x0 and x1. The result stays `.fraction`.
- aRowThatTheScalingLeavesAsItIsIsRefusedOnce: x0 + x1 + x2 = 2.5, own entry exactly (1,0,0), x1 and x2 free. Result `.unbounded(column: 1)`, the same as the chain on the row.

Red against the code as it stood (red-new-tests.log): the first test failed with `.unbounded(column: 3)`. The other three passed; they can only pass before the change, because they pin behaviour the fallback must keep. red-findings.log: the finding test failed with `.unbounded(column: 3)`. After the change it passes unchanged and is moved to the end of CutTests+ReviewGaps.swift, with comment tenses changed and "What should hold" → "What holds".

MUTANTS F6, F7, F8
Three new hand-value tests. Each mutant was applied to GomoryCuts.swift, the whole CutTests filter run, and the file restored (checked with cmp).
- F6 (r not charged) fails `theErrorOfTheMeasuredResidualIsInTheBound`.
  - Input: own (0.75, 3·2⁻⁵⁶, 0), x1 (1, 0, 0). q = fl(4/3) = (4 − 2⁻⁵²)/3.
  - The exact residual 1 − q·A is 2⁻¹⁰⁸. The measured pair cancels to (0, 0) because the low part 2⁻⁵⁴ + 2⁻¹⁰⁸ rounds, so r = 2⁻¹⁰⁸ and C = (q, 0).
  - E = 2⁻¹⁰⁸ / (0.75 − 2⁻⁵³), rounded up = 0x1.5555555555557p-108. Under F6, E = 0, below the exact |1/A − q| ≈ 4.1e-33: an invalid bound.
- F7 (residual low part dropped) fails `theLowPartOfTheMeasuredResidualIsInTheBound`.
  - Input: own (7, −2⁻⁵³, 0), x1 (7, 0, 0). s = fl(1/7), 7s = 1 − 2⁻⁵⁴, C = (1, s·2⁻⁵³).
  - R̂ = 2⁻¹⁰⁷(1 + 2s) = the pair (0x1.4924924924924p-107, 2⁻¹⁶⁰), measured with r = 0. L = 7 − 2⁻⁵⁰.
  - E = 0x1.7829cbc14e5e2p-110. Under F7, E = 0x1.7829cbc14e5e1p-110, below (|R̂| + r)/L, the `N3_measured` bound.
  - It is not below the exact deviation here, because L < |A| leaves slack. Of 64,956 random inputs where F7 changes E, none had r = 0, and none put E below the N3 bound: the upward step of adding r covered the dropped low part. The ten such inputs I found came from a grid of simple numbers.
- F8 (quotient to nearest) fails `theBoundIsDividedByLUpward`, and also the F6 test.
  - Input: own (3, 0, 0), x1 (0, 0, 1). E = 1/3 rounded up = 0x1.5555555555556p-2.
  - Under F8, E = fl(1/3) = 0x1.5555555555555p-2, below 1/3, which the exact coefficient reaches: an invalid bound.
- The early-return mutant you set aside now fails `aRowIsScaledOnlyWhereItsOwnEntryIsKnownAndIsNotOne` (the `nil` check). For `gomoryRow` it is still equivalent: same entries, and a retry repeats the same refusal.
- All hand values were checked in exact fractions (pkgfix/.fix1-work/mutant-hand.py).

MEASUREMENTS: nothing moved
- The measurement helper got the same fallback, at the shift, the only step that can return `.unbounded`. A new SettledRow field `asItCame` is asserted false for every row on netlib and on the 70 problems; every recorded number is as in cycle 1.
- There is no `.unbounded` on netlib (425 refusals: 416 fraction, 9 noTerm) or on the 70 problems (34, all fraction).
- For the 30 LPs, a temporary check, since removed: 180 rows of basic structural columns (the 30 as given and with the widened bounds), all scaled, none of them `.unbounded`.

FINDINGS SUITE
- 38 tests, 53 issues: every issue message is the same as before cycle 1.
- Swift Testing can lose issue lines from its console log when tests run concurrently. My first full run recorded 51–52 of 53 lines, which showed as a spurious difference in theDocOfTheCutOfARowSaysWhichTermsAreLeftOut. Run alone, that test and theDocOfTheSpreadAfterTheCleaning give exactly their baseline issues. The delivered findings.log is a complete run.

Nothing found beyond the above. Not done: the full test suite (as in cycle 1).

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-05-closing-fix2/:
- files/ (the 5 changed files, cumulative)
- GomoryCuts.swift.diff, Tableau.swift.diff, CutTests.swift.diff, CutTests+ReviewGaps.swift.diff, CutReviewFindingTests.swift.diff
- red-findings.log, red-new-tests.log, green.log, findings.log, lint.log
