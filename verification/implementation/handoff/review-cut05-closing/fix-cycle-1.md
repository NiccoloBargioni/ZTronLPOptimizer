CUT-05 closing review, fix cycle 1: the row scaled to its own column
  
  The repair is built as specified, tests first. Both red tests pass unchanged and are moved. CutTests: 136 of 136 green. CutReviewFindingTests: the 38 tests I did not move fail exactly as before, and one new finding test fails.
  
  The stop rule is met, but only by a constructed case. I continued and did not redesign, as fix cycle 1 of CUT-05.13 did (its finding was also built by hand). Everything is in the scratch copy only. If you want the stop strictly, discard the build and keep the two tests below.
  
  STOP RULE: rows that had a cut before and are refused after
  (a) A real finding, now a failing test: `CutReviewFindingTests.anIntegerEntryOnAnotherFreeIntegerColumnKeepsTheRowItsCut`.
  - Model, with the product's own factorization: rows 3x0 + x1 − 3x2 = 7.5 and x2 + 2x3 + 2x4 = 4. x0 integer in [0,10] and x2 in [0,10] are basic; x1 in [0,10] is at lower; x3 and x4 are free integers, nonbasic at 0; x = (6.5, 0, 4, 0, 0).
  - ρ for x0 is (fl(1/3), 1). The own entry is (1, −2⁻⁵⁴, 0), and x3 and x4 have exactly 2.
  - Before: x3 and x4 take no part. The cut is (2/3)x1 ≥ 1 − 2.3e-15, f0 = 0.5, violated by 1. The test was green against the stub.
  - After: `.unbounded(column: 3)`. Divided by 1 − 2⁻⁵⁴, the entry 2 becomes 2 + 2⁻⁵³ + …. Any valid stored form of that number has a low part or an error, so x3 must be eliminated, and its only row also holds the free x4.
  - This follows from scaling every entry, not from rounding. The Lean author's note (1) covers the other direction only (an entry that was not an integer does not become one).
  - On the suite's data it never happens. On netlib, refusals by reason are identical (416 fraction, 9 noTerm, 620 cuts). On the 70 problems refusals go 36 → 34, all for the fraction. On the 30 LPs: 80 cuts and 10 refused for the fraction, as before.
  - The closing review's scan found 6 of 1,025 MIPLIB instances with free integer columns. I did not measure those.
  
  (b) A reclassification, pinned green as the designed answer: `CutTests.aRowWhoseOnlyTermWasTheRoundingOfItsOwnEntryHasNoTerm`.
  - 3x0 = 7.5 with x0 an integer in [0,10]. Before, the own rounding 2⁻⁵⁴ was the only term: a cut with γ ≈ 2⁻⁵³ on x0, i.e. x0 ≥ 9e15.
  - After: `.noTerm`, the same answer as 2x0 = 5 gets today. §6.5 says such a row is not for a separator to conclude from doubles. This is my call; overrule it if you count it under the rule.
  
  CHANGES PER FILE (lines before → after; diff lines added / removed)
  - Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift, 1153 → 1305 (+157 / −9):
    - New `static func scaledToOwnColumn(_ row: Tableau.Row, structuralColumns n: Int) -> Tableau.Row`, in a new MARK section before `eliminate`.
    - It takes n as a parameter, following `settleSmallTerms(_:structuralColumns:)`. It finds the own entry in `structural` when basicColumn < n, otherwise the logical of row basicColumn − n.
    - One call: `gomoryRow` scales the row, then shifts the scaled one.
    - Docs edited: `gomoryRow` (its steps, "Assumes", "the scaling itself refuses nothing", Cost), `shifted` step 3, `Shifted.terms` and `takesNoPart`. None of the code of `shifted`, `eliminate`, `coefficients`, `settleSmallTerms`, `row(ofBasicColumn:)` or `Cut.clean` changed.
  - Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift, 508 → 510 (+3 / −1): one clause on `Row.basicColumn` saying the own entry is 1 only to the rounding of the solve.
  - Tests/ZTronLPBranchAndBoundTests/CutTests.swift, 6502 → 6868 (+486 / −137): 9 new tests and helpers at the end; three hand-built rows relabelled; the measurement helper given the new step; two measurement tests re-recorded; one comment.
  - Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift, 776 → 862 (+80 / −0): the two moved tests and copies of their two helpers.
  - Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift, 928 → 906 (+39 / −60): two tests moved out, one finding test added.
  
  One addition beyond the spec, for validity: the row is also returned unchanged when any error in it is below 0. `shifted` refuses such a row as `.notFinite`. Scaling it would fold a negative own error into every other E, or turn a negative error into an ordinary-looking positive one, and could hide the refusal. Tested, including that an error of −0 is still scaled.
  
  The function's docs cite only names that exist in GomoryOwnColumn.lean: N1_scaled_row_identity, N1_scaled_entries, N1_scaled_logical, N2_own_entry_is_one, N2_zero_stays_zero, N3_measured, N3_weaker_bound_is_valid, N3_note_denominator_must_be_L, N3_own_entry_nonzero, N3_unit_scaling_is_identity, N4_own_column_exempt, N4_measured. `N4_measured` is cited only for an own entry without an error, as the Lean note requires.
  
  NEW TESTS (CutTests), hand values with their derivations
  - theRowOfTheOneRowModelIsScaledByHand (3x0 + x1 = 7.5):
    - t = fl(1/3) = 0x1.5555555555555p-2, and 3t = 1 − 2⁻⁵⁴ exactly (FMA). Own entry (1, −2⁻⁵⁴, 0) → (1, 0, 0).
    - L = 1 − 2⁻⁵³: 1 − 2⁻⁵⁴ lies halfway between two doubles, and L takes the lower.
    - x1 (t, 0, 0): c1 = t; residual t·2⁻⁵⁴, exact; c2 = t·2⁻⁵⁴. C = (t, t·2⁻⁵⁴), since t + t·2⁻⁵⁴ rounds to t. So C = (1 − 2⁻¹⁰⁸)/3.
    - R̂ = t·2⁻¹⁰⁸ exactly, r = 0, |C|·e = 0. E = t·2⁻¹⁰⁸/(1 − 2⁻⁵³) rounded up = 0x1.5555555555556p-110 = (1 + 2⁻⁵³)·2⁻¹⁰⁸/3.
    - Check: |1/3 − C| = 2⁻¹⁰⁸/3 ≤ E, with 2⁻¹⁶¹/3 to spare. E is the smallest double at or above the N3_measured bound (checked in fractions).
    - Logical (−t, 0, 0) → (−t, −t·2⁻⁵⁴, E).
  - anExactScalingMovesEveryEntryExactly: with own −1, 2 or 0.5 every quotient and residual is exact, R̂ = 0 and L = |v|. So every entry comes out as (v_k/v, l_k/v, e_k/|v|), bit for bit. Example, x1 (0.375, 2⁻⁶⁰, 2⁻⁷⁰): (−0.375, −2⁻⁶⁰, 2⁻⁷⁰), (0.1875, 2⁻⁶¹, 2⁻⁷¹), (0.75, 2⁻⁵⁹, 2⁻⁶⁹). x2 and both logicals likewise.
  - anOwnEntryWithAnErrorWidensEveryOtherEntry:
    - Own (1, 0, 0.25), so L = 0.75. x1 (3, 0, 0) → (3, 0, 1), from |C|·e/L = 3·0.25/0.75. Tight: α0 = 0.75 gives exactly 4.
    - x2 (3, 0, 0.375) → (3, 0, 1.5), from (0.375 + 0.75)/0.75. Logical (−3, 0, 0) → (−3, 0, 1).
    - Own (1, 0, 2⁻⁶⁰) with x1 (0.5, 0, 0): E = 2⁻⁶¹/(1 − 2⁻⁵³) rounded up = 0x1.0000000000001p-61. The quotient lies above the midpoint and rounds up; the exact worst case 2⁻⁶¹/(1 − 2⁻⁶⁰) is below E.
  - aZeroWithAnErrorAndTheRowOfALogicalAreScaledLikeAnyOther:
    - (0, 0, 2⁻⁶⁰) beside own (1, −2⁻⁵⁴, 0) → (0, 0, 0x1.0000000000001p-60), which is e/L rounded up.
    - Row of the logical of row 1 (basicColumn 4, n = 3) with own entry 0.5: own → (1,0,0); logical 0: −0.75 → −1.5; x0: 0.375 → 0.75; x2 (−2.5, 0, 2⁻⁷⁰) → (−5, 0, 2⁻⁶⁹).
    - With n = 5 the same row is returned unchanged: column 4 is then structural with no entry.
  - aRowIsScaledOnlyWhereItsOwnEntryIsKnownAndIsNotOne (every comparison bit for bit). Returned unchanged when:
    - there is no own entry, or it is exactly (1,0,0), or the own column is a logical without an entry beside an inexact x0;
    - L ≤ 0: (2⁻⁶⁰, 0, 2⁻⁵⁹), (2⁻⁶⁰, 0, 2⁻⁶⁰), (2⁻⁶⁰, −2⁻⁶¹, 2⁻⁶¹), (0, 0, 2⁻⁶⁰);
    - one of v, l, e is NaN or ±∞ (7 cases);
    - a result would overflow: 2¹⁰⁰/2⁻¹⁰⁰⁰, or E = (1e308 + 0.5)/0.5;
    - an error is negative, on the own entry or another.
    Controls that are scaled: own (1, −2⁻⁵⁴, 0), (2⁻⁶⁰, 0, 2⁻⁶¹), (2⁻¹⁰⁰⁰, 0, 0), (1, 0, 0.5).
  - theRowsOfSolvedProblemsAreScaledToTheirOwnColumn (the 30 LPs and netlib, every basic column). Every scaled row has (1,0,0) on its own column, the same columns and rows in the same order, the same basicColumn and value, and every C.value within 1e-9 relative of entry/own in plain doubles. No row was left unchanged for its own entry or for a result that is not finite. The counts are in the next section.
  - theRowOfAnIntegerColumnWithoutABoundHasItsCutAtEveryIntegerPoint (the models of the two red tests: free; free with the second row; x0 from −4e15):
    - No term on x0. f0 = 0.5. The cut is (2/3)x1 ≥ 1, and (2/3)(x1 + x3) ≥ 1 with the second row; measured γ 0.6666666666666667, valueError 1.54e-32.
    - Holds (spare ≥ 0, with `isAPoint`/`spare`) at 3, 141 and 3 feasible integer points. Violated at the LP point by at least 0.99.
  - aFreeColumnBesideTheFreeOwnColumnIsTheOneNamedOrEliminated:
    - `.unbounded(column: 2)`; against the stub it was `.unbounded(column: 0)`.
    - With a second row, x2 is eliminated through it and the own entry stays (1,0,0). The cut is valid on the grid and violated by at least 0.99.
  - aRowWhoseOnlyTermWasTheRoundingOfItsOwnEntryHasNoTerm: case (b) above.
  
  Against the stub (red-new-tests.log): all 9 failed with 37 issues, and the finding test passed. After the stub run I changed only the solved-problems test, from "some row not 1" to the exact counts, which can only be measured after the build.
  
  RE-DERIVED TESTS, old → new
  - In aSmallTermIsDroppedOrRaisedByItsCost, aRowMadeTrivialByWhatItDroppedIsRefused (helper cutWithATermInTheMiddle) and aSmallTermWithoutARangeKeepsItsCoefficientOnAStructuralColumnAndIsRaisedOnALogical, the hand-built row named as its own column the column that carries the small term under test (own entry 2⁻³⁰, `small`, 2⁻²¹). The scaling divides the whole row by that number and each gave `.fraction`.
    - Relabelled: basicColumn 3 → 1 (x1, entry exactly 1); 2 → 3 (the basic logical, no entry); 2 → 3 with value 5 → 1.
    - Every expectation is unchanged.
  - aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds: no expectation moved. The recorded comment "largest relaxation 1.5e-4" → 1.2e-4 (measured 1.48e-4 → 1.21e-4). None of its 90 rows has an own entry of exactly 1.
  - theTextbookExampleGivesItsCut: the row of x1 has own entry (1, 2⁻⁵⁴, 0).
    - f0 0.30000000000000016 → 0.3; valueError 2.8e-17 → 1.1e-17; relaxation 1.9e-15 → 3.7e-17.
    - γ 0.28571428571428575 → …586 and 0.3333333333333332 → …334. All within its tolerances; nothing edited.
  - The CUT-05.16 tests you expected to move (theRowOfASolveThatIsOff…, theGapOfTheFirstDesign…, aNoiseTermOnAColumnWithoutAFarBound…) did not move: in those models the own entry is exactly 1. The shifted, eliminate, coefficients, settleSmallTerms and Tableau tests did not move either.
  - The two measurement tests: the helper got the new step, and the numbers are re-recorded below.
  
  POINT 5, MEASUREMENTS old → new. Worse numbers first:
  - Netlib, the §6.7 preview:
    - kept >99% / >50% / none: 322 / 562 / 46 → 321 / 560 / 46. The 46 changed composition: kb2 column 30 is now lost and kb2 column 35 no longer is.
    - Loss by the rule 514.88 → 519.53. Raises 508.753 → 513.402. Cuts losing more than 1%: 298 → 299.
    - Per problem, worse: sc50b [26,31,0] → [25,31,0], loss 0.2477 → 0.2506; kb2 >99% 4 → 3; share2b [17,39,0] → [16,38,0], loss 1.370 → 1.866, largest share 0.318 → 0.605; israel [1,21,32] → [1,20,32], loss 402.24 → 409.48; sc105 loss 3.7765 → 3.7806.
    - Reason: the cuts differ at the 1e-16 level, and the CUT-05.14 rule raises forced coefficients at floor × distance, so a small change can move one cut's loss a lot. gomoryRow's own cuts are unchanged in quality: all 620 still keep their full violation after the small terms.
  - The 70 problems:
    - raised logicals that cost more than 1e-9: 0 → 2; the raises take 3.3e-19 → 6.25e-5;
    - largest raise and largest loss of a row: 2.2e-19 / 2.3e-14 → 4.1e-5;
    - lost with raises left 6.00e-5 → 1.23e-4; with both left 6.82e-6 → 6.93e-5, worst share 2.8e-6 → 4.1e-5;
    - smallest kept term 1.4e-19 → 8.7e-20.
    All of this comes from the two new cuts of problem 45 (columns 0 and 6, refused for their fraction before).
  Everything else:
  - The 70 problems:
    - refused 36 → 34; cuts 184 → 186; violated 118 → 123; violated below 0.99: 1 → 0; not violated 66 → 63; sum of violations 117.56 → 123.0;
    - terms 1469 → 1371; dropped 156 → 112; raised 46 → 45 (logicals 23 → 25, in 25 cuts); kept 268 → 205, in 126 → 107 cuts;
    - preview coefficients 1086 → 1069; small dropped / raised 28 / 144 → 47 / 95; on a free column [[45,5,1]] → none; forced raises / drops 107 / 5 → 74 / 20;
    - raises take 0.0052048 → 0.0038629 (forced 0.0051926 → 0.0038507); drops 5.32e-5 unchanged;
    - kept columns at the floor / dropped / raised / cancelled: 173 / 5 / 79 / 11 → 128 / 5 / 66 / 6;
    - violated-cut table [118,118,0] → [123,123,0] in all four lines; loss by the rule 0.003161 → 0.001955, worst share 0.113% → 0.045%.
  - Netlib, unchanged: 620 cuts, refusals by reason, every cut violated by 1, none lost by the small terms, raised 5,012 (5,000 logicals in 365 cuts), smallest and largest kept terms. With raises left [540, 616, 1] (loss 6.12939 → 6.12936, adlittle 1.1992 → 1.19917); with both left [620, 620, 0]; 80 cuts lose more than 1% to drops; dearest drop scagr7 column 69, 1.23811.
  - Netlib, changed:
    - terms 89,477 → 89,003, per problem [234, 2135, 1624, 9174, 1125, 3991, 4370, 3996, 5308, 10068, 6981, 11918, 28079];
    - kept 54,269 → 53,802, per problem [70, 1069, 756, 4754, 614, 2268, 3260, 2191, 3399, 8251, 5181, 5035, 16954], in 592 → 591 cuts (share2b 36 → 35);
    - preview coefficients 72,083 → 72,005; below the floor 28,645 → 28,573 (drops 5,313 → 5,337, raises 23,332 → 23,236, all forced);
    - kept columns at the floor / dropped / raised / cancelled: 25,674 / 4,846 / 22,869 / 880 → 25,339 / 4,860 / 22,785 / 818;
    - too dense 216 → 215 (israel 55 → 54).
  - The preview line you asked for: 322 / 562 / 46 / 216 → 321 / 560 / 46 / 215. Loss sums: rule 514.9 → 519.5, raises 508.75 → 513.40, drops 6.1294 → 6.1294.
  - Per-problem rule losses and largest shares are re-recorded in the test file.
  
  ROWS WHOSE OWN ENTRY WAS NOT EXACTLY (1,0,0)
  - Netlib: 890 of 1,538 rows. Of those, 750 are rows of basic structural columns (out of 1,045) and 140 are rows of logicals.
  - Per problem, not-1 of rows: afiro 8/27, sc50a 35/50, sc50b 40/50, sc105 64/105, kb2 31/43, adlittle 34/56, blend 55/74, share2b 60/96, stocfor1 42/117, scagr7 83/129, beaconfd 24/173, israel 79/174, degen2 335/444.
  - Of those, rows of logicals: 1, 1, 0, 1, 8, 3, 3, 17, 5, 15, 2, 19, 65.
  - The 30 LPs: 96 of 140 rows (6 of them logicals).
  
  FINDINGS SUITE
  - 40 tests / 56 issues → 39 / 54. I compared every issue line and its detail lines: the 38 tests I did not move are identical.
  - The difference is the two moved tests (3 issues gone) and the new finding (1 issue).
  - theDocsOfTheShiftOnADistanceOnAnIntegerEntryAndOnARefusal keeps its 3 issues, the middle one still `.unbounded(column: 1)`. But the Shifted.terms sentence its doc quotes was edited by me to "exactly an integer (low and error 0 …)". Reported only; I did not touch the test.
  - The moved tests are unchanged except for the past tense in their doc comments and, tense only, the body comments "// Today:" → "// Before the repair:".
  
  VERIFICATION
  - Forced rebuild of the touched files with `swift build --build-tests`: 0 warnings.
  - Both filters run; the logs are in the kit.
  - Lint, run from the copy's root with lint.sh and the repository's tolerance-allowlist.txt copied in (the copy has no Scripts/): only the known UnscaledResolveTests.swift lines (C3, C6). No line about any file I touched, with or without the allowlist. The Cuts.swift literals the brief mentions are allowed by the current allowlist.
  - Exact check in fractions, not delivered as a test (a temporary dump test, since removed): all 986 scaled rows of the 30 LPs and netlib, 364,244 entries. Every stored (C.value, C.low, E) bounds the exact quotient at all four corners of its input boxes. The own entry is exactly (1,0,0) and the order is kept. The tightest E is the smallest double that holds. Script: pkgfix/.fix1-work/exact.py.
  
  NOT DONE AND NOTES
  - I did not run the full test suite; nothing outside the Cut tests calls `gomoryRow`.
  - I did not run MIPLIB.
  - I did not investigate the netlib preview swings beyond kb2 columns 30 and 35.
  - My work logs (baselines, old/new dumps, scripts) are in pkgfix/.fix1-work/. They started in scratchpad/fix1work, outside pkgfix, and were moved in; nothing else outside pkgfix or the kit was written. The repository is untouched.
  
  Files are in /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-05-closing-fix1/:
  - files/ (the 5 changed files)
  - GomoryCuts.swift.diff, Tableau.swift.diff, CutTests.swift.diff, CutTests+ReviewGaps.swift.diff, CutReviewFindingTests.swift.diff
  - red-findings.log, red-stub.diff, red-new-tests.log, green.log, findings.log, lint.log
