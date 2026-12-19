# Closing review of group CUT-06 (Fable 5.2 · xhigh, 2026-12-12): the reviewer's report

Recovered from the reviewer's hand-back. The brief is `brief.md` beside this file; the reviewer's programs are in `models/`.

CLOSING REVIEW OF GROUP CUT-06 (gomoryRow -> substitution -> payFreeColumns -> weakenedCut -> Cut.clean)

VERDICT
No invalid cut: 52,366 finished cuts from my own generator hold in exact arithmetic, on points and on rays, and the code establishes the hypotheses of every theorem it cites. The group is not done on "a healthy input is not refused". An exact small coefficient on a free column is never brought to 0 although a row could do it (new, high, contradicts §6.5 step 4 as amended). The two known failing tests understate what fix cycle 1 leaves: 4.7% of accepted candidate rows at the product's optimum are `.unbounded` on my problems, and a third class (no order of single pays, a combination of rows needed) is stated by neither test. Before CUT-07: repair finding 1, decide the order of the pays, close the validity-relevant test gap M41 and the bounds-seam gaps, and let CUT-07 tell the causes of `.cleaned` apart.

FINDINGS

1. high · the code / the specification. `payFreeColumns` looks only at free columns whose `coefficientError != 0` (the `while let k = ... first(where:)` condition). A free column whose coefficient is exact (E = 0) and below the floor is left alone even where a side of the needed direction exists; `Cut.clean` then rejects the whole cut (`.cleaned`). The spec ("a coefficient below the floor of §6.7 is brought to exactly 0 where the rows allow it"), step 3 of the function's doc and the doc of `gomoryCut` say otherwise.
   - Two sources seen: an exact residue of cancelling logical terms (generated problem 8, seed 2026: −2⁻⁵² on a free integer column, E = 0, floor 1.5e-5); and a small term of a fixed logical dropped by `settleSmallTerms` (range 0), which leaves the other row's contribution uncancelled (problem 2874).
   - Instance, run, reduced from 2874 to three columns: y0 continuous ≤ −7 (no lower bound), y1 integer in [−3, 2], y2 free. Rows: `−5.000000000000004e-10·y0 + y1 + 1e-09·y2 ≤ 1.5`; `−0.5·y0 + y2 = 0`. Status: y0 atUpper, y1 basic, y2 basic, s0 atUpper, s1 fixed; point (−7, 1.5, −3.5). Row of y1: `gomoryRow` accepts (terms y0 γ 8.27e-25 at upper −7, s0 γ 2 at upper 1.5). Before the pay c = (1e-9, −2, −2e-9), E = (0, 0, 0). Today `gomoryCut(minEfficacy: 0)` returns `.cleaned`. Expected: cut `−2·y1 ≥ −2.0000000030000002`, columns [1], violated at the point by 0.9999999969999998. The equality row's lower side raises y2 to 0.
   - Measured (seed 2026, 4,000 problems, all bases): 303 of 754 `.cleaned` rows get a cut when exact small coefficients are also brought to 0; 39 of 87 among candidate rows at the product's optimum. The 332 new or changed cuts have 0 exact violations.
   - The naive change is not a pure win: 44 `.cleaned` become `.unbounded` and 11 existing cuts are lost, because zeroing through a shared row charges another free column. It needs "try, else keep".
   - Lean basis: `R11_known_sign_reaches_zero` at E = 0. I wrote and compiled `C1_exact_coefficient_reaches_zero` in `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06-closing/work/lean/ClosingC1.lean` (core Lean 4.36; axioms propext, Classical.choice, Quot.sound).

2. high · the code / the specification (what the two known failing tests leave unsaid). On problems where free columns share rows, the leftover `.unbounded` is far larger than "7 of 213".
   - Candidate rows (fractional basic value) at the product's optimum, exact solve, seed 2026: 2,387 accepted, 2,188 cuts, 112 `.unbounded` (4.7%), 87 `.cleaned` (3.6%).
   - Of the 112, 79 get a cut under another order of the columns or with "a row that holds no other unpaid free column first". All bases: 606 of 841, plus 102 of 754 `.cleaned`; those 708 cuts have 0 exact violations. This is the class `aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother` states; the grade high is right.
   - 33 of the 112 (235 of 841 over all bases) have no order of single pays at all. In 226 of the 235 the sided rows have full column rank on the free columns (exact rank), so a combination of rows could pay; 9 are rank deficient, truly without rows. Neither failing test states the full-rank class, and the spec's "rejected only where no row is left to pay with" is false for it.
   - Instance, run (problem 48, seed 2026): n = 6, m = 2. r0 = [−1.7000000000000002, −5, 0, 0.1, 0, −0.30000000000000004] in [−3.8700000000000014, 3.1299999999999986]; r1 = [1.8571428571428572, −1.7000000000000002, 1.8571428571428572, −1.7000000000000002, 0, 0.30000000000000004] = 13.404285714285715. xl = [−∞, −4.75, −4.75, 1.5499999999999998, −4, −∞], xu = [∞, 2.5, ∞, ∞, −4, ∞]; x0 integer. Status: x0 basic, x1 to x3 atLower, x4 fixed, x5 basic, s0 atUpper, s1 fixed; x = (−25.386363636363672, −4.75, −4.75, 1.5499999999999998, −4, 213.1060606060608). Row of x0: accepted, then `.unbounded(column: 5)`. Both rows hold both free columns.
   - Smaller instance of the same class, traced, not run through the order experiment (problem 150): `4·x0 − 0.1875·x1` in [10.75, 10.86]; `−0.14285714285714285·x1` free row; `−2·x0 + 2.6666666666666665·x1 + 1.6666666666666667·x2 ≤ 15.866666666666667`; x0 free, x1 free integer, x2 ≤ 7.75; x0, x1, s1 basic, x2, s0, s2 atUpper; x = (2.8676720647773277, 3.257004048582996, 7.75). Row of x1: `.unbounded(column: 0)`.
   - Repair I see: (a) both orders tried in turn, as the session proposed; my numbers support it. (b) For the full-rank class, a joint pay with targets ĉ + Mᵀμ, μ ≥ |M⁻ᵀ|·E componentwise, rounded outward. I reason this is sound; it is not proved in Lean and not built.
   - Leaving out the terms of fixed logicals before the substitution (sound by `A3a_drop`, R = 0) does not help: 4 rows won, 4 lost, 16,017 cuts with 0 violations.
   - `anExactTinyCoefficient…` states its case (problem 1295) rightly, but its name covers only the case no row can bring to 0. Finding 1 is the case a row can.

3. medium · the code (seam of the two floors). `payFreeColumns` decides "small" by |ĉ| + E against `floorRatio` times the largest coefficient before any change. `Cut.clean` decides by the stored coefficient against the floor of the weakened cut, after the largest has moved outward by its error and the free column has moved to low or high.
   - Instance, run by hand: coefficient = [3750000.0000000014, −7.500000000000003] (the second is exactly `Cut.floorRatio` times the first), coefficientError = [6.471623237302992e-11, 0], column 0 in [0, ∞), column 1 free, no logical terms. `payFreeColumns` returns nil and changes nothing; `weakenedCut` gives [3750000.000000002, −7.500000000000003]; `clean` returns nil. The cut is lost to one ulp of the floor.
   - Measured: 39 of 754 `.cleaned` rows had a free column not small by the pay's test and small for the cleaning. My generator's round numbers (0.75 against 375000) overstate how often.
   - Also reasoned, not run: the window |ĉ| < floor ≤ |ĉ| + E paid to `low`, which can be wide after an earlier pay charged the column.
   - Test to write: the hand instance above; expected a cut, or the column at 0.

4. medium · test gap, validity-relevant (M41). In the known-sign branch, paying to 0 by `preferred` instead of `down` survives all 175 tests; with a preferred side that raises it is δ < 0, an invalid pay.
   - Smallest test, run: lp rows [[1, 1]] = 4, x0 in [0, 10] integer, x1 free. Substitution coefficient = [1, 0x1p-30], coefficientError = [0, 0x1p-60]; GomoryRow without terms.
   - Expected after `payFreeColumns`: nil, coefficient [1, 0], coefficientError [0x1p-30 + 0x1p-60, 0], constantError 0x1p-28 + 0x1p-58.

5. medium · test gap, the seam of the bounds (M34, M35, M44). The pay or `weakenedCut` given `bounds(of: lp)` instead of the bounds handed in, and `clean` given `lp.xu`, all survive. `theCleaningIsGivenTheBoundsHandedIn…` uses a node whose upper bounds equal the problem's. The code is right by reading, and 6,636 cuts under node bounds tighter than the problem's have 0 exact violations.
   - Test design, not run: for a problem with a column free (or with xu = ∞) in `lp` and bounded in the bounds handed in, `gomoryCut(…, bounds: bounds(of: lp, lower: nl, upper: nu))` must equal bit for bit the result on the same problem declared with (nl, nu). The mutants give `.unbounded(column:)` or other numbers.

6. medium · test gaps in the repair (survivors, each with its smallest test). All are on a hand-built Substitution; "eq row" is an equality row = 3 on the free column, which has both sides.
   - M03 (floor doubled): coefficient [1, 3e-6], E [0, 0x1p-70], eq row [[0, 1]]. Expected coefficient[1] == 3e-6 + 0x1p-70; mutant 0. Reasoned.
   - M19, M20 (high or low to nearest), run: coefficient [4, 1], E [0, 0x1p-53], row [[0, 1]] ≥ 0: expected 1 + 0x1p-52. With E 0x1p-54 and row ≤ 0: expected 1 − 0x1p-53.
   - M21 (floor test without E): coefficient [1, 1e-6], E [0, 1.5e-6], eq row. Expected `Tableau.sumUpward(1e-6, 1.5e-6)`; mutant 0. Reasoned.
   - M22 (`low > 0`): coefficient [1, 0x1p-60], E [0, 0x1p-60], eq row [[0, 1]]. Expected 0; mutant 0x1p-59. Reasoned.
   - M23 (`high < 0`): coefficient [1, −0x1p-60], same E, eq row [[0, −1]]. Expected 0; mutant −0x1p-59. Reasoned.
   - M43 (largest taken from the first coefficient only): coefficient [0.5, 1e6, 1], E [0, 0, 0x1p-52], columns 0 and 1 in [0, 10], column 2 free, eq row [[0, 0, 1]]. Expected coefficient[2] == 0; mutant 1 + 0x1p-52. Reasoned.

7. medium · design, for CUT-07. `.cleaned` hides six causes: a small coefficient on a free column, `lower` −∞, an empty cut, dynamism, support, efficacy before or after the relaxation. On my problems the first is nearly all of them (the generator has n ≤ 7); on netlib 219 of 232 are support. `.unbounded(column:)` has two sources and a structural index is ambiguous between them. An empty cut with a right-hand side above 0 (5 seen), which says what `noTerm` says, arrives as `.cleaned`. CUT-07.2 counts refusals and is told to settle `noTerm`; it cannot do so for these, nor can the sweep count the cuts lost to free columns.

8. medium · strength, seen from the whole (CUT-05's rule, not CUT-06's code). A row whose own integer column is measured from a bound that is not an integer gives a cut the LP point does not violate. On tame problems (bounds, entries and |x| within 1e3), 25 of 950 candidate cuts at the optimum are not violated; 23 are rows of basic integer logicals, 2 are an ill-conditioned basis (near-duplicate rows, γ of 8e8).
   - Traced (problem 3402): rows `x0 ≤ 6.01`; `2.6666666666666665·x0 ≤ 16.01`; `−1.75·x0 + 2·x1 ≥ −10.7`; `0.14285714285714285·x0 + 1.3·x1 ≥ 1.7771428571428571`; `x0 ≤ 6.5`. x0 free integer, x1 in [−0.35, 4.4]. Status: x0, x1, s0, s2, s4 basic, s1 atUpper, s3 atLower; x = (6.003750000000001, 0.7072802197802197). The row of s4 (flagged integer, upper bound 6.5) gives `−4.000225012656964·x0 ≥ −24.016350919739256`, that is x0 ≤ 6.00375, the LP point itself (violation −2.5e-8).
   - I traced only this one of the 23. Such rows spend CUT-07's budget if logicals are candidates.

9. medium · Lean gaps (true claims without a theorem).
   - The chain as a whole: no theorem takes G4, F3a, R10 to R12, F4c and A4d to "the cut returned holds"; each link feeds the next in prose only (the doc of `gomoryCut`, "What is guaranteed").
   - Several pays in sequence on different columns ("each pay is R10 applied to the exact cut after the pays before it", doc of `payFreeColumns`): R10 is one pay, R7 one entry; the induction, including a free column charged before its own pay, is prose.
   - Δ rounded upward still bounds: trivial, unproved.
   - `1 + C` and `base − off` rounded down by the remainder's sign (`weakenedCut`): floating point, held by tests only.
   - `payFreeColumns` does not cite `A2b_lower` / `A2b_upper` for the side it reads from `Bounds`.

10. medium · cost. One call costs O(n) whatever the cut's size. Debug build, m = 1000, rows of n/1000 entries, per call:
    - n = 1e5: tableau row 39 ms, `gomoryRow` 0.14 ms, `gomoryCut` 33 ms.
    - n = 1e6: tableau row 398 ms, `gomoryRow` 1.2 ms, `gomoryCut` 330 ms (cut of 999 terms); 949 ms when `bounds` is nil, since `bounds(of:)` is rebuilt (1,054 ms once).
    - What does not scale: two dense arrays of n per cut, the `largest` scan, the `paid` array, `first(where:)` over n per pass, `columns` over n, and two `Array(bounds…[..<n])` copies for `clean`. 100 cuts a round at n = 1e6 is 33 s in debug; release not measured.

11. low · equivalent mutants and wording.
    - M36 (the pay's refusal ignored) survives because `weakenedCut` returns the same refusal for the same column: the branch is redundant for the result. M40 (no `!= 0` filter when charging) is equivalent.
    - M07 and M39 (a row with a paid column used; `paid` not set) are caught only as a hang of the test run, not by an assertion.
    - Docs false of the code: step 3 of `payFreeColumns` and the paragraph "The free columns are paid first" of `gomoryCut` (findings 1 and 3); the doc of `Substitution` ("makes the coefficient of every column without a finite bound exact": only those with an error, and it may refuse); spec §6.5 step 4, last two sentences (findings 1 and 2).
    - Every theorem name the docs cite exists in the Lean files and says what is claimed.

ANSWERS

1. End to end. Own generator and exact checker.
   - Problems: 13,000 (seeds 2026 and 777), 2 to 7 columns, 1 to 5 rows, ten shapes: chains and cycles of free columns, an integer free column, one-sided rows, tiny and huge entries, bounds of 1e9 to 1e15, every row holding every free column, near-duplicate rows, and a shape where a one-sided column's entry cancels through the rows that define the free columns, so the cut must be flat along a ray.
   - Cases: 109,514 (the product's optimum for two objectives, random bases, node bounds with the node's optimum, each also with a factorization off by 1e-13 to 1e-2).
   - Results: 57,164 rows accepted by `gomoryRow`; 52,366 finished cuts, of which 25,346 from off solves and 6,636 under node bounds.
   - Check: 309,485 exact minimizations of the cut over all continuous columns for sampled integer assignments (near and up to 1e12 away), and 52,366 exact LPs over the recession cone. 0 violations.
   - Power of the checker: with `lower` raised by 1e-6·(1 + |lower|) it flags 711 of 806 cuts; with free coefficients multiplied by 1 + 1e-16 it flags 356 violations on the 4,000-problem dump, with 1 + 1e-12 it flags 3,271.
   - Limit: integer assignments are sampled, not enumerated.

2. Seams.
   - A term's bound, the pay's sides, the weak side and the cleaning all read the same `bounds` object. `lp.a` is used only to find rows; entries and counts come from `lp.aT`.
   - `payFreeColumns` leaves errors only on columns with a bound or refuses; a free column it did not pay has E = 0 (finding 1 is what that misses).
   - The two floors differ (finding 3).
   - Refusals: `.continuousBasicColumn` (guard; tested); `gomoryRow`'s passed on (`.fraction` and `.crossedBounds` tested); `.unbounded` and `.notFinite` of the pay (step tests; M17 and M18 killed); those of `weakenedCut` (step tests); `.cleaned` (tested).
   - `weakenedCut`'s `.unbounded` is reachable through `gomoryCut` only for a NaN or one-sided-infinite pair, or as the duplicate of the pay's refusal. I found no `gomoryCut`-level test for the first; grep only.
   - Telling sources apart: no (finding 7).

3. Lean against the code. The code meets the hypotheses at every place I read: F3a (signs, constant), R10 (targets outward, on the side's direction, E away), R2 (distance, sum and quotient upward), R4 and R13 (every entry charged upward), R7 (rows with a non-zero entry on a paid column excluded), R11 (branch tests on outward-rounded low and high), R12 (H = high > 0, then exact), F4a to F4c, G4, A4d. `GomoryFreeColumn.lean` recompiles clean. Gaps: finding 9. New: `ClosingC1.lean`.

4. Step reviews. I took the findings and their states from `spec.md`; I did not read the four reports in full. The gap tests named there all exist in `CutTests+ReviewGaps.swift`.
   - 06.1: findings 1, 2, 3, 7 closed (`whatASubstitutionRoundsAway…`), 8 confirmed; 4, 5, 6 open, low, agreed.
   - 06.2: 1 to 3 closed (three tests); 4 closed in part by `payFreeColumns`, with more left than the two failing tests say (findings 1 and 2); 5 to 7 open, low.
   - 06.3: 1 to 3 closed (`theFlagOfABasicLogical…`); 4, 6, 7 open, low; 5 settled; 8 I grade medium for CUT-07.2 (finding 7).
   - 06.4: 1 and 2 open, medium, agreed; 3 closed; 4 closed in part (M44: the upper bounds are held by no test); 5 to 7 open, low.

5. Refused healthy input. Netlib: not re-measured beyond the lane's test passing; the row's record stands (620 accepted, 388 cuts, 232 `.cleaned`, 219 for support, no free column). Generated: findings 1 to 3. What is left `.unbounded` is mostly not truly without a row: 72% another order or row, 27% a combination, 1% none.

6. Open findings. `CutReviewFindingTests`: 54 tests fail, 79 issues, as stated; 15 tests carry CUT-06 marks. I read the comment of the 1295 test only; the other grades I took from `spec.md`. I would raise none to critical. High: the two free-column tests, confirmed by measurement. The empty-cut part of `theDocsOnANodesBoundsAndOnAnEmptyCut` I would grade medium.

7. Mutants. 44 run in a separate copy (source restored, diff empty): 31 killed (2 by a hang), 13 survive: M03, M19 to M23, M34 to M36, M40, M41, M43, M44. Tests in findings 4 to 6; M36 and M40 are equivalent.

8. Docs. Finding 11.

9. Cost. Finding 10.

10. Anything else. Findings 3 and 8. Nothing further that makes a cut invalid.

NOT CHECKED
- The four step reports in full, and each failing test's comment.
- Netlib and MIPLIB instances beyond the lane's test.
- A release build for the cost.
- A scaled problem, NaN bounds, and magnitudes near overflow through `gomoryCut`.
- Exhaustive integer enumeration.
- The joint pay of finding 2: not proved, not built.
- The tests marked "reasoned" in finding 6, and the test design of finding 5, were not run.
- The interior of `gomoryRow` (CUT-05).

FILES
- Generator, dump, experiments, cost and hand instances: `/private/tmp/claude-501/s/496794050816/scratchpad/pkgreview6/Tests/ZTronLPBranchAndBoundTests/Closing06ScratchTests.swift`
- The package copy's `GomoryCuts.swift` now carries three experiment switches, default off (`c6Rank`, `c6AvoidFree`, `c6ZeroExact`); the lane filter is still 175 green. The delivered text is `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06-closing/work/GomoryCuts.asdelivered.swift`.
- In `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06-closing/work/`: `check06.py` (exact checker), `dump.jsonl`, `dump2.jsonl`, `dump-alt.jsonl`, `dump-order.jsonl`, `dump-zero.jsonl`, `dump-why.jsonl`, `mutants.py`, `mutants-result.txt`, `pkgmut/` (mutation copy), `lean/ClosingC1.lean`, `findings-run.log`.
