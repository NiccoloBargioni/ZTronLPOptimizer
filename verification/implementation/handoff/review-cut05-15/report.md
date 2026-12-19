# Review of CUT-05.15: the first design leaves the code

Reviewer: Opus 5.5 · high, a fresh agent, read-only, on frozen copies of `refs/steps/CUT-05.15`
against its start snapshot (410,266 tokens, 70 tool calls, 14.9 minutes). The agent cannot
write files outside its scratch folder: this is its final message, saved by the session and
shortened where it repeats itself, with the session's part at the end. Its scripts are in
`models/`: `subseq.py`, `difcode.py`, `blocks.py` (the staying code line by line), `lean.py`
(the cited theorem names), `g/gamma.swift` and `g/e.swift` (copies of `gammaUpward` for the
sweeps and the hand values).

**Verdict.** The code that stays is unchanged: no line was edited or added except the rename
`wholeRow` → `row`. Everything the row lists is gone, and so are the two unlisted items, which
nothing that stays reads. No Lean name cited in the sources is missing, and the paragraph on
the multipliers of the basic logicals is intact. The weak point is the tests: the main real-LP
check of the shift was ported in a much weaker form without need, and a mutant that touches
validity (finding 2) has no test at a negative bound in the step's file. Several exact error
values became bounds, and two tolerances were widened. Nothing critical; the row's grep
criterion holds.

## Findings

**1. medium · weakened test.** `expectShiftMatchesDense` (used by
`theRightHandSideComesFromTheBounds`) lost three checks on the 40 real LPs, none forced:
(i) that every non-fixed entry of the row reaches the shift, with its error (now: finiteness,
`error ≥ 0`, `isBasic`); (ii) the identity at an interior point off the bounds, to 1e-9 (now:
at the LP point only, mod 1, to 1e-6·size, where every nonbasic t is 0, so no nonbasic
coefficient or flip is exercised on real data); (iii) a row refused exactly when it had an
entry on a free column (now any `.fraction` refusal passes; the guard against vacuity is
"shifted > 10, compared > 10"). Smallest closing test: on rows where every column has a bound,
the terms' columns equal the row's columns less the fixed ones and those that take no part;
`term.error == sumUpward(|low|, error)`; `coefficient == ±entry` by `atUpper`; for two
interior points, Σ a′·(t(p1) − t(p2)) = Σ α·(p1 − p2) to 1e-9·size; the `.fraction` refusals
counted and checked against the dense reference's fraction.

**2. medium · test gap, validity-relevant, needs a run.** Mutant in `shifted`:
`productUpward(e.error, abs(bound))` → `productUpward(e.error, bound)`. No assertion in the
step's file on `valueError` for a term that carries an error at a negative bound (the sub-case
`fromLower` of `anEntryWithinItsRoundingBoundIsKeptWithItsBound` asserts the term only). Under
the mutant `valueError` there drops from 10.5·ulp to about 2.5·ulp: under-reported, the cut
relaxed too little. Closing test: `fromLower.valueError == 10.5 * ulp`. The step did not cause
the gap.

**3. low · weakened test.** The two non-dyadic sweeps of `gammaUpward` went from 4u to 8u. Run
with copies of the functions: 0 failures at 4u in either (1,302 cases each). For the integer
formula 4u can fail on other inputs (a = 0.4868336249948721, f0 = 0.3938463740786398: 2.17 ulps
above the exact γ, the reference 1.83 below); for the continuous one no failing input in 2×10⁷
draws (worst 3.9986u). Not needed for these inputs, justified in general.

**4. low · weakened test, partly forced.** `theTextbookExampleGivesItsCut`: tightness at
(1, 3) from 1e-12 to 1e-4, with `relaxation ≤ 1e-4` (noise terms are raised to the floor). The
1e-12 claim is still held, on the cut before the small terms, by
`theCutOfAWholeRowCarriesItsBasicTerms`.

**5. low · weakened test, not forced.** Exact error values became bounds: the hand two-row
case of `theRightHandSideComesFromTheBounds` (`valueError ≤ 1e-14`, term errors `≤ 1e-15`) and
the noise case of `anEntryWithin…` (`valueError ≥ productUpward(onX3.error, 1e6)`).

**6. low · weakened test.** `expectRowsMatchDense`: the tolerance for a zero reference is
1e-8·max(largest, 1), was 1e-8·largest: on the diagonal row of `aBadlyScaledBasisIsFactored`
(largest 1e-6) 1e-8 instead of 1e-14. Only the zeros on basic columns need the wider one.

**7. low · test, unreachable corner.** The dropped sub-case of a (0, 0, 0) entry on a free
column. The behaviour changed: such an entry is now eliminated and charged 2⁻¹⁰⁷⁴ where it was
treated as absent. Valid. Neither `row(ofBasicColumn:)` nor `eliminate` produces such a
triple, and no test pins either behaviour.

**8. low · wording.** The doc of `gomoryFraction` says that what `shifted` hands in lies in
[0, 1), "where the floor is 0". `shifted` can hand in exactly 1.0 (β = (3, −1e-17)), and its
own doc says so. The outcome, `.fraction`, is right.

**9. low · wording, stale.** `Constants.swift`: `smallestCertifiedProduct` "Protects: a row's
error from a remainder that rounded to 0". The row error is gone.

**10. low · test gap.** Nothing now builds a `Tableau` at a point that is not finite (the
removed `theRowErrorWeighsAMissByTheBasicValue` did): a precondition asking for a finite point
would go unseen.

**11. low · the row.** The row says the removed claims are "proved again in CUT-05.8 and
CUT-05.16"; no test of CUT-05.16 existed in the copies, and the scenario of 30 LPs with basic
bounds widened to ±1e9 was run nowhere at that point.

## Answers A to H (shortened by the session; the numbers are the reviewer's)

- **A. Staying code.** Every non-comment line of the new files is a non-comment line of the
  old ones, in order (Tableau 157 of 239, GomoryCuts 336 of 446, Constants 15 of 17); every
  deleted region is a whole declaration with balanced braces; the only changed code line is
  the rename. `Cut.swift` identical.
- **B. Removed.** Everything the row lists; also `fractionRounding` and the private
  `rowError(ofRho:position:)`, whose only readers left too. No removed name in the code or
  docs of the new sources.
- **C. The seven removed tests.** Each claim either died with the design or is held elsewhere
  (`sumsAndProductsAreRoundedUpward`, the type of `row`, `theCutOfAWholeRowCarriesItsBasicTerms`,
  `theWholeRowIsAnIdentity`, `rhoIsARowOfTheInverse`, `aBadlyScaledBasisIsFactored`,
  `everyColumnOfTheRowIsShifted`, `aRowThatCannotBeShiftedSaysWhy`), with two exceptions:
  findings 10 and 11.
- **D. The 26 ported tests.** 9 stronger, 12 the same claim (changes forced by the second
  design: a fraction in the right-hand side, crossed bounds, tightened logicals), 5 with a
  weakening (findings 1, 3, 4, 5, 6, 7).
- **E. Hand values.** All checked against exact rationals with copies of the functions: each
  a true upper bound of the exact γ, none a sign of a defect. The step up below 2⁻⁹⁶⁸ is
  needed as a class (`tiny / 0.67` gives `tiny` with a remainder that rounds to 0) and blind
  on exact quotients ((tiny, 0.5) gives 3·tiny for 2·tiny). The `.trivial` refusal in
  `aProductThatUnderflowsIsNotAnExactZero` is right: the exact row, eliminated, is 0 = 0.
- **F. Test-local copies.** `firstOrderDot` and the two `nearestGamma` are token for token
  the removed bodies.
- **G. Docs and Lean.** 86 distinct theorem names cited in the three sources (89 citations,
  the author counted 95), all in the Lean files; the paragraph on the basic logicals intact
  with its seven names. No sentence still describes the first design, apart from 8 and 9.
- **H. Mutants, reasoned.** H1: `Tableau.init` asks for a finite point. H2: a (0, 0, 0) entry
  is passed over by the elimination. H3: finding 2.

**Not checked by the reviewer:** the package's tests were not run; the two other test files
and the journal were not in the copies ("ReviewGaps may already kill H3"); whether the
registry of constants, the lint's allowlist or the specification's table of constants name
`fractionRounding` or `hopelessRowError`.

## What the session did (2026-12-12)

No source line changed. No finding is critical or high. The weakened ports were restored by
the author (Fable 5.2 · xhigh, tests only, 6 minutes; `CutTests.swift` −37 +217), no restored
assertion failed, and the session ran the mutants before and after
(`../redgreen-cut05/cut05.15-review-mutants.tsv`).

| Finding | Grade | Outcome |
|---|---|---|
| 1 | medium, weakened test | restored: `expectShiftMatchesDense` checks again that every entry reaches the shift with its error and its sign, the identity at two interior points to 1e-9, and each `.fraction` refusal against the dense reference; measured 141 rows shifted, 131 compared, 44 refused for their fraction and all 44 checked, none `.unbounded` (asserted with floors of 135, 125, 40, 40 and exactly 0) |
| 2 | medium, test gap | was closed already, by a test the reviewer did not have: the mutant fails `theErrorOfAnEntryTimesItsBoundGoesUpwardAndInMagnitude` (`CutTests+ReviewGaps.swift`, from the review of CUT-05.11). The assertion `valueError == 10.5 * ulp` is added as well and fails on the mutant too |
| 3 | low, weakened test | restored: 4u in both sweeps, 0 failures; the comments say that it holds on these inputs |
| 4 | low, partly forced | nothing to do: the claim is held by `theCutOfAWholeRowCarriesItsBasicTerms` |
| 5 | low, weakened test | restored: the values are exact again, against a sum measured in the test (`measuredRightHandSide`) |
| 6 | low, weakened test | restored: 1e-8·largest for the zeros on nonbasic columns |
| 7 | low, corner | pinned in `aFreeNonbasicColumnIsEliminatedOrRefused`: the entry is eliminated and charged; the mutant that passes it over survived before and fails that test now |
| 8 | low, wording | open: `theDocOfTheFractionOnWhatTheShiftHandsIn` fails (it reads the source) |
| 9 | low, wording | open: `theDocOfTheSmallestCertifiedProductNamesWhatItProtectsNow` fails (it reads the source) |
| 10 | low, test gap | closed in `theValueIsThePointsCoordinateNotTheRowsRightHandSide`: tableaus at [0.5, nan], [nan, 1], [0.5, inf]; the mutant that asks for a finite point survived before and traps the test process now |
| 11 | low, the row | settled by CUT-05.16: `aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds` runs the 30 LPs with the basic bounds widened to ±1e9 |

Checked by the session beyond the reviewer's copies: `fractionRounding` and `hopelessRowError`
are named nowhere in the sources, the scripts or the lint's allowlist; in the specification
only in rows CUT-04.4 and CUT-05.15 (history). The whole package builds with warnings as
errors after the step.

Checkout after it: `CutTests` 124 of 124; `CutReviewFindingTests` 32 failing on purpose, 42
issues (`../redgreen-cut05/cut05.15-review-tests-checkout.log`). Recorded in the journal as 11
findings, 9 settled, 2 open (8, 9).

One observation of the author's while restoring, pinned as the code gives it and not a
finding of the review: a coordinate that is not a number on a basic column gives its term a
`distance` of 0, measured from its lower bound.
