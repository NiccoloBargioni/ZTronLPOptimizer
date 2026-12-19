# What became of the findings of the five step reviews of CUT-20

2026-12-18. The reviews (Opus 5.5 · high, one a step) read the step's own cut of the files,
which is byte for byte what the step put into the checkout (`refs/steps/CUT-20.k`). 23 findings,
none critical or high: 16 settled, 7 open. Nothing in the code was changed: the settled ones are
sentences corrected (comments only; `kit/settle.py`) and tests added. Each open one has a test
that fails on purpose in `MIRCutReviewFindingTests`; each closed test gap has a green test in
`MIRCutTests+ReviewGaps.swift` and the mutant it fails on in
`handoff/redgreen-cut20/cut20-review-mutants.tsv` (16 mutants, run in a scratch copy: each is
killed by its new test, 13 of them pass every test there was before).

| Review | Finding | Grade | What became of it |
|---|---|---|---|
| 20.1 | 1. A point admitted with a tolerance on a bound is cut off by many times that tolerance (a dropped term by c′·E) | medium | **Open.** Confirmed on the code: `z − x ≤ 0.9` gives `z − 10x ≤ 0`, missed by 1e-8 at (0, −1e-9); `z + 1e9·x ≤ 0.5` gives `z ≤ 0`, missed by 1 at (1, −1e-9); a variable upper bound missed by its row's 1e-9 gives 1e-8 where 4e-9 is allowed. `aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat` (fails). §13.17 item 50 (a). |
| 20.1 | 2. Two sentences false for a NaN weight | low | Settled: both corrected. |
| 20.1 | 3. The doc says `mirRow` gives no row for a NaN weight before `mirRow` exists | low | Settled by step 2: `mirRow` refuses it and `outsideTheWindowThereIsNoRow` asks for that. |
| 20.1 | 4. "The smallest one above 0" is 1e-300 in the test; a mutant that drops subnormal coefficients below 0 passes | low | Settled: sentence corrected; `theSmallestNegativeCoefficientStays` (mutant killed). |
| 20.2 | 1. The witness test cannot fail for most single roundings turned the other way | medium | Settled: `eachRoundingOfTheRowIsOnItsOwnSide`, the reviewer's eight rows with bounds from exact fractions (`model/gaps.py`); eight mutants, each passes the step's tests and is killed. |
| 20.2 | 2. The "uncertain" branch of `quotientDownward` is never run | medium | Settled: `aQuotientWhoseRemainderUnderflowsIsSteppedDown` (mutant killed). |
| 20.2 | 3. Decimal sides at the window's ends are refused: 74 of 100 rows `x̄ ≤ k + 0.95`, 74 of 100 `x̄ ≤ k + 0.05` | medium or low | **Open** (the owner's choice: a window with a hair, or as it is). Confirmed in the model and on the code. The doc's reason corrected; `decimalSidesAtTheWindowsEndsAreMostlyRefused` pins what is built; `aDecimalSideAtTheWindowsEndIsRounded` (fails). Item 50 (b). |
| 20.2 | 4. "What is given away" is wrong twice | low | Settled: rewritten, the reviewer's numbers checked in the model (2⁵⁰ + 0.5 against 2⁵⁰ + 0.643; 5.8e-7). |
| 20.2 | 5. `quotientDownward` "never above" is false where the quotient overflows (+∞) | low | Settled: the sentence corrected; every caller refuses what is not finite. No code change. |
| 20.3 | 1. The doc of `MIRPoint` names `point(of:x:lp:)`, which does not exist | low | Settled by step 6, which builds it. |
| 20.3 | 2. The example of "not transitive" is wrong in part; `+∞` as a value | low | Settled: both sentences corrected. |
| 20.3 | 3. "Strictly between" with no tolerance lets the noise of an LP solve give divisors | low | **Open** (the row's letter is what is built). `aValueThatIsNoiseAtABoundGivesNoDivisor` (fails); `whichTermsGiveADivisor` pins what is built. Item 50 (c). |
| 20.3 | 4. `min` for `max` in the tolerance passes every test; "practically unpinnable" | low | Settled, and the claim refuted by the attempt: a search found 2,649 pairs of doubles that tell the two apart (`model/tolerance_side.py`); `theDivisorToleranceIsRelativeToTheLarger` (mutant killed). |
| 20.4 | 1. The tie rule also chooses which divisor is divided, which can lose a better cut; in doubles a tie of decimals is decided by the last bit | medium | **Open** (the owner's choice). Confirmed: on `0.9x̄₁ − x̄₂ + 1.2x̄₃ ≤ 1.8` the efficacies are 1.5833333333333328 and 1.5833333333333333 and the smaller divisor is taken. `divisorsThatGiveOneRowAreATie` (fails); `amongEqualEfficaciesTheLargerDivisorWins` pins what is built. Item 50 (d). |
| 20.4 | 2. An efficacy of 0 or below is no answer, so the pass of step 5 cannot keep a change that raises a rounding which is not yet violated | medium | **Open** (the owner's choice). Confirmed with a row the reviewer did not have: `−0.5x̄₁ + 1.3x̄₂ + 3x̄₃ ≤ 2.6` at (1.75, 0.875, 0.5) needs two terms turned (−0.2376, −0.0559, then 0.2652) and gets nothing; 28 of 60,000 random rows. `aRowThatNeedsTwoTermsTurnedGetsItsCut` (fails). Item 50 (e). |
| 20.4 | 3. Three mutants of the halving pass | low | Settled: `theBestOfTheListIsDividedByTwoFourAndEight` (the reviewer's row; three mutants killed, one of them passes every earlier test, two also fail a test of step 6). |
| 20.4 | 4. "A row without a coefficient cuts nothing off" | low | Settled: corrected. |
| 20.4 | 5. The norm overflows above 1.34e154 and the row is passed over | low | **Open.** `aRowWithAHugeCoefficientHasAnEfficacy` (fails); the doc now says it. Item 50 (f). |
| 20.4 | 6. The doc of "nothing is divided" gives two of the reasons | low | Settled: the others added. |
| 20.5 | 1. The pass costs the square of the number of terms, with no cap | medium | **Open.** Measured in a debug build: 100 terms 0.11 s, 400 terms 1.4 s, 800 terms 7 s. `thePassIsNotQuadraticInTheTerms` (fails); the doc's cost line now says it. Item 50 (g). |
| 20.5 | 2. "A term at a multiple of the divisor … is not kept" is false | low | Settled: corrected with the step's own row as the example. |
| 20.5 | 3. The upward-rounding test passes for one fused rounding to nearest | low | Settled: `theSideOfATurnedRowIsAboveOneFusedRounding` (`0.1x̄ ≤ 1`, R = 3: 0.7000000000000001; mutant killed). |
| 20.5 | 4. No test exercises the 1e-9 gain | low | Settled, and not a gap as measured: the mutant `> held` fails `complementingNeverLowersTheEfficacy` (863 of 60,000 random rows rise by rounding alone). `aRiseWithinTheGainIsNotKept` holds one such row by hand. |

Counts for the journal: 20.1: 4 findings, 3 settled; 20.2: 5, 4; 20.3: 4, 3; 20.4: 6, 3; 20.5: 4, 3.

Reviewers' costs: 20.1 100,663 tokens, 3.0 min; 20.2 121,158, 7.5 min; 20.3 94,416, 2.5 min;
20.4 116,800, 6.9 min; 20.5 120,875, 5.2 min. Together 553,912 tokens, 25.1 minutes.
