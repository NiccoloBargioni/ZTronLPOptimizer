# What became of the findings of the five step reviews of CUT-21

2026-12-18. The reviews (Opus 5.5 · high, one a step) read the step's own cut of the files,
which is byte for byte what the step put into the checkout (`refs/steps/CUT-21.k`; the driver
compared the two before each review was recorded). 24 findings, none critical or high:
17 settled, 7 open. Nothing in the code was changed: the settled ones are sentences corrected
(comments only; `handoff/redgreen-cut21/kit/settle.py`, ten passages) and tests added
(`kit/settle_tests.py`). Each open one has a test that fails on purpose in
`MIRCutReviewFindingTests` and a letter in §13.17, item 51; each closed test gap has a green test
in `MIRCutTests+ReviewGaps.swift` and the mutant it fails on in
`handoff/redgreen-cut21/cut21-review-mutants.tsv` (16 mutants, run in a scratch copy: 13 are
killed by their new test, 12 of them pass every test there was before; 3 cannot be told from
the code by any test, and the table says so).

The findings keep the labels of the reports (M medium, L low).

| Review | Finding | What became of it |
|---|---|---|
| 21.1 | M1. Tightness reads the side alone, `1e-6·max(1, abs(rhs))`: a tight row with terms of 1e10 and a side of 0 is refused for the rounding of the point | **Open** (the row's letter is what is built). Confirmed on the code with the reviewer's row: the slack is 3.05e-5 as summed and 1.03e-5 in exact fractions, half a unit in the last place of t. `aTightRowWithLargeTermsIsAStartRow` (fails); the doc of `isTight` now says it. Item 51 (a). HiGHS: a slack within `feastol`, absolute. |
| 21.1 | L1. `max(1, rhs)` without the absolute value passes every test | Settled: `theToleranceOfASideBelowZeroReadsItsSize` (mutant killed). |
| 21.1 | L2. `<` for `<=` in `isTight` passes every test | Settled: `aSlackOfExactlyTheToleranceIsTight` (mutant killed). |
| 21.1 | L3. `>=` for `>` on the fractionality passes every test | Settled: `aDistanceOfExactlyTheToleranceIsNotFractional` (mutant killed). |
| 21.1 | L4. `theRowCountsByItsMostFractionalColumn` cannot fail for a row counted by its first column | Settled: `theColumnARowCountsByNeedNotBeItsFirst` (the mutant "first fractional integer column" passes every older test and is killed; the mutant "last integer column" was already killed by the older test). |
| 21.1 | L5. "A value that is not finite makes its rows not tight" is true of a NaN only | Settled: the comment corrected, the doc of `isTight` says what an infinite value does, `anInfiniteValueIsReadAsTheSlackItGives` shows it. |
| 21.1 | L6. The cost line leaves out the sort | Settled: corrected (O(k·log k) for the k sides kept). |
| 21.1 | L7. "Fractional" is a fixed 1e-6, whatever integrality tolerance the search was given | **Open.** `aColumnTheSearchBranchesOnIsFractional` (fails); the doc of `minFractionality` now says it. Item 51 (b). For CUT-22, which calls `startRows` and knows the tolerance. |
| 21.2 | M1. Simple bounds only: a column on its variable upper bound is named first | **Open** (the reading the step named). HiGHS, read from its source, measures the distance from the variable bound it chose and passes over a column that is on it (`handoff/redgreen-cut21/highs-source.md`, B). `aColumnOnItsVariableBoundIsNotTheOneToCancel` (fails); `aColumnOnItsVariableBoundIsCancelledAllTheSame` pins what is built. Item 51 (c). |
| 21.2 | L1. Neither `>=` on the two distances can be caught | Settled: `aDistanceOfExactlyTheToleranceIsNotBetweenTheBounds`. The reviewer's one input for both does not do it (with one comparison changed the other still refuses); two inputs, [0, 4] and [−1, 2e-6] at 1e-6, and both mutants are killed. |
| 21.2 | L2. The registry entry of `mirBoundDistance` names `mirMaxAggregation`, which does not exist | Settled by step 5, which adds it. |
| 21.2 | L3. §13.17 has no item 51 | Settled: written with the group's records. |
| 21.3 | M1. An equality is passed over unless its cancelling side is tight; §6.10 says "an equality or tight at x*" | **Open** (the row's letter, "has a side, tight at x*", is what is built). Confirmed: the reviewer's point gives `nil`. `anEqualityIsAPartnerWhateverItsSlack` (fails); the doc of `partner` corrected ("always qualifies" was too much). Item 51 (d). HiGHS takes an equality without asking. |
| 21.3 | M2. On a free column the row with the fewest entries is taken though its quotient is no double, and `aggregate` then refuses it; a row that cancels exactly is not tried | **Open.** Confirmed with a model of my own in which the cut is there to be found: `onAFreeColumnARowThatCancelsExactlyIsUsed` (fails: nothing is returned; through the exact row the cut is violated by 0.5). Item 51 (e). |
| 21.3 | M3. Nothing limits the multiplier (a row with an entry of 1e-9 is the partner, with 1e9) | **Open** (the specification is silent). HiGHS passes over a row whose weight is outside [1e-6, 1e6] (`highs-source.md`, D). `aRowWithATinyEntryIsNotThePartner` (fails). Item 51 (f). |
| 21.3 | L1. "Rounded to a side where the quotient is no double" is false for tiny numbers, which are stepped though exact | Settled: the sentence says it now. |
| 21.3 | L2. No test for a multiplier that underflows, nor for the guards `own != 0`, `own.isFinite`, `entry.isFinite` | Settled: `aMultiplierThatUnderflowsGivesNoPartner` kills the mutant without `multiplier > 0`. The other three mutants cannot be told from the code: the test asks for `nil` on a coefficient of 0, an infinite one and a row with an infinite entry, and gets it with each guard left out (the multiplier is 0 or infinite and refused as such; the row has no base). The reviewer had said so of `entry.isFinite`; it holds for all three. |
| 21.4 | M1. `max(0, −xl)` replaced by `−xl` passes every test and cuts off a point | Settled: `aLowerBoundAboveZeroIsOwedNothing`, the reviewer's model, with the point (0, 1, −0.3) kept by the aggregate with the slack 3·2⁻⁵⁶ (two mutants killed: `−xl` and `abs(xl)`). The same change in the residue's price is not pinned: there it stores a lower side that is still implied wherever the residue is exact, as the reviewer says. |
| 21.4 | M2. The side stored to nearest passes every test | Settled: `theSideIsStoredNotBelowASumThatIsNoDouble` (0.1 + 0.7, stored as 0.8 and not as 0.7999999999999999; mutant killed). |
| 21.4 | L3. A free column refuses the whole aggregate, which can end a chain early | Settled as a note for CUT-22 (NOTES.md, the group's section) and in item 51 (e); no price exists on a free column (`S8a_free_residue` to `S8c_no_lower_bound`), and `aFreeColumnGivesAnAggregateOnlyWhereNothingIsRounded` pins it. |
| 21.5 | M1. A coefficient that is a rounding residue (2⁻⁵³ on a column that cancels on paper) is named as the next column, and the aggregation ends | **Open.** Confirmed with the reviewer's model: `aRoundingResidueIsNotTheNextColumnToCancel` (fails: column 2 is named, not w). The doc of `aggregate` now says that nothing is dropped for being small. Item 51 (g). HiGHS drops a coefficient below 1e-9 from the aggregate (`highs-source.md`, F). |
| 21.5 | L2. `>=` for `>` on the violation passes every test | Settled: `aCutViolatedByExactlyTheThresholdIsNotReturned` (`z ≤ 0.5` at 1e-6: the violation is the threshold itself; mutant killed). |
| 21.5 | L3. The start row left out of the rows used passes every test | Settled: `theStartRowIsNotAddedToItself` (an equality to start from, whose other side would cancel the column; mutant killed). |
| 21.5 | L4. The doc of `twoAggregationsThroughTheStock` cites `E6_two_periods` for a cut the theorem does not state | Settled: the doc now says which cut E6 is (`2y₁ + y₂ ≥ 2` here) and that the test's cut follows from it for binaries. |

Counts for the journal: 21.1: 8 findings, 6 settled; 21.2: 4, 3; 21.3: 5, 2; 21.4: 3, 3;
21.5: 4, 3.

Reviewers' costs: 21.1 99,282 tokens, 4.0 min; 21.2 87,173, 4.1 min; 21.3 95,949, 3.3 min;
21.4 133,928, 5.7 min; 21.5 117,867, 4.3 min. Together 534,199 tokens, 21.4 minutes.
