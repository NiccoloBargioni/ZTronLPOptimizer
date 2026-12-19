# Closing review of group PRE-08 (forcing rows: duals and basis)

Reviewer: a fresh Fable 5.2 agent at xhigh effort, 2026-12-12, read-only on the repository,
with a private copy of the package to build and mutate in. About 30 minutes of work
(52 tool calls). The agent's report came back as its final message; the session saved it
here (a sub-agent's own write of a report file is not delivered). The reviewer's probes
are in `probes/` beside this file (the two large dumps are left out: they are rebuilt by
`Pre08Probes.swift`); `probe/` holds what the reviewer of 2026-12-03 had written before it
was stopped. What the session did with each finding is in `session-account.md`.

## 1. Verdict

- Findings: 0 critical, 2 high, 4 medium, 1 low (five wording items in one).
- Reduction: can be wrong on constructed data (finding 1: a feasible problem is returned
  infeasible, another is solved whole with objective 0 where -90 is feasible). Otherwise it
  only misses: 0 of 1,721 rows that are exactly forcing on the doubles were declined, and
  0 of 13,360 rows taken lie beyond rho on the true numbers.
- Dual and basis: no wrong one found. 0 bad in 33,006 problems solved whole on the real
  code (optimal pair, m basics, factorable, statuses and signs), three rule sets, both
  forms of `expandBasis`.

## 2. Findings

**1. High (constructed data; the designed measure, now in the default rules). rho gives up
a slack the data state, and another row multiplies it.**
Place: `PresolveRules+ForcingRows.swift:349` (rho), `:482-489` (`isRounding`).
A slack below rho = 1e-10 x min |a| x max(1, |b|) is treated as rounding even when it is
the data. A second row with a large coefficient turns the lost range into a wrong verdict.
Same mechanism as the open item of the notes ("Proofs and open items added on
2026-12-03"), but with no singleton row involved, and reached by plain `Presolve.run(lp)`
since PRE-08.6 put the rule in `.all`.
Example (run in Swift, `probes/a_designed_loss.out`): `ru0 = 1000 + 9e-11`
(0x1.f400000000318p+9, slack 9.00399754755199e-11); sigma = 1.00000000000009e-09,
rho = 1e-10, side `.upper`.
- (a) rows `[[1,1,0],[0,1e12,-1]]`, rl `[-inf, 50]`, ru `[ru0, inf]`, c `[0,0,1]`,
  xl `[1000,0,0]`, xu `[2000,1,100]`. The point (1000, 9.004e-11, 40) has violation (0, 0).
  Expected: not infeasible. Actual:
  `infeasible("column x3 has lower bound 0.0 above upper bound -50.0")`.
- (b) rows `[[1,1,0],[0,-1e12,1]]`, ru `[ru0, 0]`, c `[0,0,-1]`, same bounds. The point
  (1000, 9.004e-11, 90) has violation (0, 0) and objective -90. Actual: solved whole,
  x = [1000, 0, 0], objective 0.
Proposed test: `aSlackTheDataStateIsNotGivenUpWhereAnotherRowMultipliesIt`; fails on the
code as it stands (2 issues).
Whether this is a defect or the accepted price of rho is the owner's call; I did not check
whether specification section 7.2 states the consequence.

**2. High by the owner's healthy-case rule; medium if only rows exactly forcing on the
doubles count. The first test refuses rows that pass both measures.**
Place: `PresolveRules+ForcingRows.swift:458-459`.
`abs(upperMiss) <= feasibility` compares the high parts only. With terms of 2^29 or more,
one ulp of L is already above 1e-7, so a row whose exact L is half an ulp off the bound is
refused, although sigma and rho would take it. The comments at `:85`, `:435`, `:456` and
the specification say it "can refuse"; the share is what is new.
Example (run in Swift, `probes/first_test_row_none.out`): rows
`[[-87_300_000, -25_700_000]]`, rl `[-inf]`, ru `[-1_071_690_000]`, xl `[-2, 33.7]`,
xu `[0, 41.7]`, rules `[.forcingRows]`. Forcing as written in decimals. On the doubles the
true slack is 7.30437932361383e-08; the high part is off by 2^-23 = 1.19e-7;
sigma = 1.0716900000000001e-3, rho = 8.73e-3, E = 0. Expected `.upper`, actual `nil`.
Measured share (2,000 single-row LPs per family, `probes/f_decimal.dump`, exact analysis
with Fractions):

| Family | Declined by the first test | Of those within sigma and rho on the true numbers |
|---|---|---|
| large0 (coefficients 1e3 to 1e6, no fixed column) | 101 (5.05%) | 101 |
| large1 (same, one fixed column) | 127 | 124 of the family's 129 declines |
| verywide0 | 59 | 3 |
| verywide1 | 173 | 10 |

Rows exactly forcing on the doubles: 0 declined of 1,620 decimal and 101 planted.
Proposed test: `aRowOfLargeTermsWithinBothMeasuresIsForcing`
(`forcingSide(row: 0) == .upper`); fails now, passes with the first test dropped.
A repair I measured but did not apply as a fix: candidate if
`|miss| <= feasibility || |miss| <= rowMagnitudeTolerance(row:)`. All 92 tests still pass,
the defect test passes, large0 declines go 101 to 0, large1 129 to 5, and 0 of the 13,231
rows then taken lie beyond rho on the true numbers (`probes/f_decimal_F1.dump`).

**3. Medium (documented in the notes; share measured). sigma leaves out what was
substituted.**
Place: `PresolveRules+ForcingRows.swift:353`.
sigma is 1e-12 x max(|row bound|, sum |a.b|) of what remains. After an inexact
substitution the remainder can be tiny, so a rounding of 1e-16 of what the row summed
fails sigma.
Example (run in Swift): rows `[[0.1, 1, 1]]`, ru `[0.3]`, xl `[3,0,0]`, xu `[3,1,1]`,
rules v01 + forcingRows. After `fixedColumns()`: ru = -2^-54, L = 0, d = 5.55e-17,
sigma = 1e-12 x 2^-54 = 5.6e-29, rho = 1e-10, `rowShift` = 0.1 x 3. Expected `.upper`,
actual `nil`.
Declined by sigma alone among decimal-forcing rows with one fixed column: narrow1 10 of
2,000, wide1 38, verywide1 104, large1 2. With `rowShift` in sigma's magnitude (Python on
the dump, `probes/f_sigma_shift.py`; not built): 10 of 10, 21 of 38, 29 of 104 and 2 of 2
would be taken, none beyond rho on the true numbers (largest 0.945 rho).
Proposed test: `aRowLeftByAnInexactSubstitutionIsForcing`; fails now.

**4. Medium. Seven mutants on core logic survive the 92 tests.**
Each was run against all of `PresolveTests` and survived; each proposed test passes on the
code as it stands and fails under its mutant (run: `probes/mutants.out`, `mutants2.out`,
`kills.out`).

| Mutant (one line) | Place | Kill test |
|---|---|---|
| M4a: `return ofTheBound + ofTheSum` (E not rounded up; the known gap) | ForcingRows.swift:400 | `theTwoPartsOfEAreAddedRoundedUp` |
| M4b: `let reach = seen + unseen` | ForcingRows.swift:487 | `theDistanceAndWhatIsNotSeenOfItAreAddedRoundedUp` |
| M16: `let ofTheBound = ruRounding[row]` on both sides | ForcingRows.swift:398 | `theLowerSideReadsTheRoundingOfTheLowerBound` |
| M21: `Double(entries)` for `Double(entries + 1)` | Presolve.swift:524 | `theClaimCountsTheCostAmongTheTermsOfItsSum` |
| M29a: sigma = ratio x contributions (row bound left out) | ForcingRows.swift:353 | `theRangeIsRelativeToTheBoundAColumnIsFixedAt` (by its sigma pin) |
| M29b: sigma = ratio x \|row bound\| (contributions left out) | ForcingRows.swift:353 | `theRoundingOfARowWhoseTermsCancelIsMeasuredByTheTerms` |
| M30a: rho without max(1, \|b\|) | ForcingRows.swift:349 | both of the two above |

Data of the kill for the known gap (M4a): row
`[2^49, 0x1.0000000000001p-10, 0x1.0000000000001p-5, -(2^-5 + 2^-10), 0.1, s] <= 2^49 + 1`
with `s = 0x1.5070b632p-21`, xl `[1,1,1,0,10,0]`, xu `[2,2,2,1,10,1]`, rules
`[.fixedColumns, .forcingRows]`, after `fixedColumns()`. Then `ruRounding == [0x1p-54]`,
`minFiniteError == [0x1.0800000000002p-57]`, rho = 0x1.21p-54. The exact sum of the two
parts exceeds rho by 2^-108 and the plain sum rounds down to rho. Assertions:
`forcingBoundRounding(row: 0, atMinimum: true) == 0x1.2100000000001p-54` and
`forcingSide(row: 0) == nil`. Under M4a the row is taken.
The other data are in `probes/Pre08Probes.swift`: M4b uses row `[1, 0.1, 0.2, s] <= 0.3`
with `s = 0x1.bf08ebp-22`; M16 uses rows `[[3, 1, 1e-18]]`, rl `[0.1 + 0.2]`,
xl `[0.1,-1,-1]`, xu `[0.1,0,0]`; M21 uses `singletonClaim` on `[[1]]`, c `[1]`,
`y: [1 - 3 * 0x1p-52]`.

**5. Medium. The random invariant suite does not test P3.**
`postsolveInvariantsHoldOnRandomProblems`: 0 forcing firings on 0 of its 60 problems
(re-measured). Only the constructed suite and the planted family exercise the rule. A
generator that does fire it is `solvedFuzz` in `probes/Pre08Probes.swift` (singleton rows
first, then rows built forcing on the effective bounds): 6,532 of 11,726 solved problems
had a forcing row, 358 had two or more.

**6. Medium. Sentences in the notes' "Forcing rows (PRE-07, P3)" that are false today**
(they would mislead the author of PRE-09 to PRE-11):
- "`.forcingRows` is not in `.all` until PRE-08.6 (`forcingRowsAreNotYetInTheDefaultRules`
  pins it ...)". True: it is in `.all`; `forcingRowsAreInTheDefaultRules` pins it.
- "`.upper` when `ru - sigma <= L <= ru + tau` ... sigma =
  `forcingSlackAllowance(row:atMinimum:)`". True: `.upper` when |d_high| <= feasibility, P1
  does not object, `rl <= L + tau`, |d| <= sigma and |d| + E <= rho, with
  d = (L_high - ru) + L_low. Both signs of d get sigma and rho; tau is for the other side
  only. The function is `forcingAllowances(row:atMinimum:)`; no `forcingSlackAllowance`
  exists.
- "the cheap test also caps a slack at `feasibility`". True: it compares high parts, so it
  refused a true slack of 7.3e-8 (finding 2) and admits a true distance up to half an ulp
  of L.
- "The two sides are not symmetric and must not be merged. Missed by <= tau costs a row
  violation". True: a slack and a miss are both held to sigma and rho.
- "A row with all magnitudes 0 is tested exactly." True: the computed d must be 0; the true
  distance can be E away (instance narrow1-1: taken with sigma = 0, computed d = 0, true
  d = E = 3.55e-15, rho = 3.66e-9).
- "Postsolve today: ... `expandDual` writes the placeholder 0 ... the logical `.basic`".
  True: `expandDual` writes the dual of section 7.2; with duals `expandedBasis` exchanges
  the attaining column with the logical when the dual is finite and not 0, and writes
  `full[row]`.
- (equality rows). True, from reading plus mutant M3: the forcing step writes `.fixed` on
  an original equation itself, with `.redundantRows` on or off.
- "... becomes `.basic` when that earlier singleton step is undone ... in both forms of
  `expandBasis`". True: with duals, not when that column attained the forcing dual; it is
  already basic and the singleton's logical stays basic.
- The reviewer's item 1 and "Expectations that pin the placeholder" are history; PRE-08.2
  and 08.3 did them.

**7. Low. Wording.**
- `Presolve.swift:28` "logical is basic until PRE-08.3" is stale. True: nonbasic on the
  forced side when duals are given and the dual is not 0; basic otherwise.
- `PresolveRules+ForcingRows.swift:69` and `:412` "the d computed is within E of the true
  one". True up to the rounding of the two operations that form d: exceeded in 268 decimal
  states and 1 planted state, by at most 1.3e-15 of |d| and 4.5e-10 of rho; no row was
  taken because of it (`probes/f_cover.py`).
- `ForcingRows.swift:151`, `Presolve.swift:238, 546, 627` "never `.fixed`: the original
  problem does not fix it". False when `.fixedColumns` is off and the forced column has
  xl == xu. Reasoning only, not run.
- The brief says the later diff moves two literals; it moves five (`forcingSlackRatio`,
  `forcingRangeRatio`, `exactRemainderFloor`, `largestSummedContribution`,
  `smallestExactProduct`), all with the same values in `Constants.swift`, so no behaviour
  changes.
- Thin kills: "tie branch deleted" dies by one assertion (`PresolveTests.swift:3636`);
  "sigma dropped" dies only in `forcingSidesAreRecognised`.

## 3. Answers A to I

- **A (soundness of the test).** No row taken beyond rho on the true numbers: 0 of 365
  planted and 0 of 12,995 decimal. 82 decimal rows have true |d| > sigma with computed
  |d| <= sigma; that is by design, since sigma tests the computed d and E bounds the
  difference. Upper wins: the mutant "lower wins" is killed by 3 tests. The first test
  against P1's tau is finding 2; rho's price is finding 1. The P1 guard is implied (its
  removal survives, an equivalent mutant).
- **B (the dual).** Right. Min/max swapped fails 2,748 expectations. Hand numbers
  reproduced exactly with Fractions: [5, -2, 5.5] and [27, -32, 13]; y = -5 with
  d = [12, 0, 8]; y = 3 with d = [8, -2, 0]; header example y = -1/2 with d = (7/2, 0);
  0.3 - 0.1 x 3 = -2^-54. Non-finite ratios, read in the code: NaN gives (NaN, nil), an
  infinite dual stays visible and makes no exchange (dropping `dual.isFinite` is killed).
  Singleton-made bounds and chained rows: 0 bad in the fuzz, including 708 chained
  problems. Gap: the `entries + 1` threshold (finding 4).
- **C (the basis exchange).** Right: m basics, factorable, nonbasic statuses on the stated
  bounds, signs consistent, 0 bad. `.fixed` on an equation is killed by 4 tests; the
  lowest-index tie by 4 tests (the deleted tie branch by 1).
- **D (`expandBasis` without duals).** Right: logical basic; forced columns at their bound;
  the exception (column on a singleton-made bound becomes basic, the singleton's logical
  nonbasic) holds. Same fuzz, 0 bad.
- **E (PRE-08.6).** Both examples reproduced exactly (`probes/e_examples.py`): (a)
  allowance 0x1.0000000000002p-60 above rho = 8.67e-29, not forcing, exact
  L - ru = -2^-60; (b) allowance 0x1.0800000000002p-57 = 7.156e-18 under rho = 9.77e-14,
  forcing, so a sum is not refused for having rounded. Dropping the allowance is killed.
  The known gap is closed by `theTwoPartsOfEAreAddedRoundedUp` (finding 4).
- **F (healthy input).** Exactly forcing on the doubles: 0 declined of 1,721. Forcing as
  written in decimals: 3,005 of 16,000 declined, most because the doubles themselves put
  the row beyond rho; 307 were within sigma and rho on the true numbers (findings 2 and 3).
  The random suite fires P3 0 times (finding 5). The constructed suite does test the dual:
  the sign mutant fails it with 38 issues. Its 21 firings on 19 of 120 were not
  re-measured.
- **G (rules for PRE-09 to PRE-11).**
  1. Write a row bound only through `substitute` or `relax`, or accumulate the rounding
     into `rlRounding`/`ruRounding`, or P3's E is wrong.
  2. Change column bounds only through `setBounds`, and only tighten them; a rule that
     widens must argue every earlier removal again.
  3. A rounding given up into a column bound is invisible to P3; record it or keep such
     columns out of forcing rows.
  4. `forcingDual` and `singletonClaim` read `original.c`; a rule that changes costs must
     say which costs postsolve reads.
  5. Postsolve assumes a forced column appears in no later step and every returning row
     brings one basic column.
  6. A new step case goes into all four exhaustive switches.
  7. A rule that fixes columns from an activity bound uses sigma, rho and E; tau is for the
     other side only.
  8. `.boundsOnly` must stay the identity, or `removing` is redefined.
  The false sentences are finding 6.
- **H (`.boundsOnly`).** The rule does nothing: identity mapping,
  `fired(.forcingRows) == 0`, bounds unchanged, `usedRulesBeyondV01 == false` (run,
  `probes/h_boundsonly.out`). Sound.
- **I (the tests).** 92 pass unmutated. 18 of the first 21 mutants and "lower wins" are
  killed; the seven in finding 4 survive, plus two expected survivors (P1 guard dropped;
  first test dropped). I read in full the PRE-08.6 test, the two invariant suites,
  `forcingRowsPostsolveToAnOptimalPair`, `withoutDualsTheForcingLogicalIsBasic` and the two
  hand-number tests. The rows' "Done when" for 08.3 to 08.5 were not compared line by line.

## 4. Confirmations

- The private copy's sources and tests were byte-identical to the checkout's files before
  the reviewer mutated them (`cmp`).
- 359 planted firings, as the journal says.
- Planted family: 3,835 row states, 0 exactly forcing declined, 0 within the measures
  declined, 0 taken beyond sigma or rho.
- Solved-whole fuzz on the real code (`probes/bcd_solved_fuzz.out`), 0 bad in each:

| Rule set | Solved whole | With a forcing row | Nonzero forcing duals |
|---|---|---|---|
| `.all` | 11,726 | 6,532 | 5,075 |
| `.v01 + .forcingRows` | 10,875 | 6,358 | 4,944 |
| forcing, singleton, empty rows, empty columns | 10,405 | 8,142 | 6,615 |

- A miss within rho is taken with a violation of that size: `x + y <= 1000 - 9e-11` gives
  violation 9.0e-11.

## 5. Not checked

- The 21 firings on 19 of 120 constructed problems.
- The 70 nonzero duals on 36 planted instances (only the test's thresholds pass).
- Any problem not solved whole, with an engine behind the presolve.
- Rays, beyond the existing test dying under the sign mutant.
- The group's diff line by line (the files as they stand were read).
- `PresolveBasisTests`, `RowActivityTests`, `PresolveActivityTests`.
- "Done when" of rows 08.3 to 08.5 against their test bodies.
- The earlier reviewer's Python port (`probe/mutate.py`) was run, 0 bad of 6,091, but not
  verified line by line.
- Integer rounding and midpoint collapse with forcing rows.
- "never `.fixed`" with `.fixedColumns` off (not run).
- The dump of the planted family under the measured repair was not diffed against the
  unmutated dump (same size).
