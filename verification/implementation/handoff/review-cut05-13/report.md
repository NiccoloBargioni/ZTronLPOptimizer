# Review of CUT-05.13 (`GomoryCuts.termFloor`, `coefficients(of:)`, `settleSmallTerms(_:)`, `GomoryRow.relaxation`, `gomoryRow`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.13` against
the step's start snapshot, with the four Lean files; 217,604 tokens, 33 tool calls, 12.3 minutes.
Saved by the orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent
cannot write its report file). The reviewer's compiled copy (`lib.swift`: `settleSmallTerms`,
`relaxation`, the tail of `gomoryRow` and the Tableau helpers, verbatim, with a mutant switch),
its generator (`fuzz/main.swift`), its checker in exact fractions (`check.py`), the step's tests
transcribed with four more against 20 mutants (`mut/main.swift`) and the recomputation of the
hand values (`hand_values.py`) are in `models/`. What the session did with each finding is at
the end.

**Verdict.** No defect in this step can make a cut invalid. 2,250,000 adversarial term lists
(about 1.8 million terms dropped, 0.9 million raised) checked against exact fractions: no
right-hand side above the exact one, no `dropped` below the exact Σγ·R, no term dropped with a
range that is not finite, no cut handed out with a relaxation of 1 or more or with no term. The
author's finding is real and reachable on ordinary LP data: high, kind "the row". Two medium
test gaps and four low items.

## Findings

**1. high · the row.** A noise term on a one-sided basic column is raised to the floor at a cost
of floor × distance, which can take the cut's whole violation (the author's
`aNoiseTermOnABasicColumnFarFromItsBoundDoesNotCostTheCut`).
- Numbers reproduced exactly (`hand_values.py`): f₀ = 0.5 + 1e6·2⁻⁵⁴; the largest γ is
  1.9999999997779554, the floor 3.999999999556e-6; the raised term at the LP point is
  3.9999999996 against a right-hand side of about 1; the term as the formula gives it is
  1.1102e-10.
- The code does what the row says ("the raise … wherever R_j is infinite"). The cut is valid
  and no longer violated, so the efficacy test discards it.
- Which columns reach this: the range is +∞ exactly when one bound of the pair is finite and
  the other infinite or NaN: a structural column with a one-sided bound (the common x ≥ 0), and
  a logical whose row side and activity bound on the same side are both infinite (a ≥ row over
  columns unbounded above gets [rl, +∞) from `bounds(of:)`). `distance` is above 0 only for
  `.basic` columns, `.free` columns that the bounds bound and `.fixed` columns whose bounds
  differ. A column with no finite bound never reaches `settleSmallTerms`. The γ below the floor
  is the residual entry of another basic column or its raise e/M; `measuredDot` gives an error
  above 0 whenever it cannot prove the sum exact, so almost every basic structural column in
  data that is not 0/±1 carries such a term. The loss is Σ(floor − γ_j)·d_j; one column with
  d ≥ about 5e5/γ_max is enough.
- What decides the grade: high if a valid cut that is no longer violated counts as lost; medium
  (strength only) if only refusals count.
- Ways already in the code or the proofs: (a) `eliminate(column:in:lp:bounds:)`: nothing in its
  preconditions asks for a column without a bound. It needs a row i with a_ik ≠ 0 whose logical
  has a finite bound and whose other columns each have one. On the step's model row 1 qualifies
  and no small term is left (reasoned, not run). It fails for logicals (structural only), where
  no row qualifies, and where the moved entries land on columns that themselves have a
  one-sided bound and a distance, which moves the problem. (b) Finite bounds handed in through
  `bounds:` (the root propagator's, as `bounds(of:)` documents): x₁ ≤ K·10/3 makes the range
  finite and the drop costs about 1.6e-6. It needs a bound valid at every integer-feasible point
  and a range of 1e10 or less for a price of 1e-6; `bounds(of:)` derives no structural bound
  itself. (c) Keeping the term at its own γ is valid and costs 1.1e-10, and leaves a spread of
  2e16 that §6.7 rejects. Nothing else applies.

**2. medium · test gap.** `GomoryRow.relaxation` is tested at f₀ = 0.5 alone, where every
quotient by M is exact. Four mutants survive: M replaced by `complement`; by `fraction`; the
quotient to nearest; the sum to nearest. The two divisor mutants make the number `gomoryRow`
refuses by, and CUT-06.4 takes off, too small: an invalid cut. Killing tests: the relaxation at
fraction 0.25 and 0.75 with an error of 0.1 is 0.4; at fraction 0.3 with 0.01 it is
`0x1.1111111111112p-5`; with an error of 2⁻⁵⁶, fraction 0.5 and `dropped` 0.5 it is `0.5.nextUp`.

**3. medium · test gap.** The sum of `dropped` to nearest survives (the test with 1.3e-6 and
1.9e-6 kills only the product mutant). Killing test: `settleSmallTerms` on (range 10, γ 8),
(range 6, distance 6, γ 2⁻³⁰), (range 1, distance 1, γ 2⁻⁸⁴) gives `dropped` =
`0x1.8000000000001p-28`.

**4. low · wording.** "the largest is at most 5e5 times the smallest" (docs of `termFloor` and
of `Constants.termFloor`, "half of `maxDynamism`") is false by rounding: fl(2/1e6) is below
2e-6, and the ratio is 500000.0000000000226. `A3e_spread_2e6` assumes the exact 2/10⁶. "Leaves
a factor of 2 to the back-substitution" is not a bound: §6.7 measures the cut in x.

**5. low · wording.** The text of `settleSmallTerms` on a range of 0: "It is the basic logical
of an equality row" names one instance as the kind; "Its two costs … are both 0" holds only at
a distance of 0.

**6. low · equivalent mutant.** Removing `term.range.isFinite &&` changes nothing: γ·(∞ − d) is
+∞ or NaN and never below the cost of the raise.

**7. low · the row's wording.** "A row is refused only where no cut can come of it" does not
hold for `.trivial` by `dropped`: the raised alternative is a valid cut. It is never violated
at the LP point (each term was dropped because that was the cheaper), so no cut that cuts the
point off is lost.

## Answers A–I

- **A.** Holds. `G4_coefficient`, then `W11_dropped_terms` (t ≤ R for the dropped terms: `range`
  is `sumUpward(upper, −lower)`, at least the exact width; a range of 0 means equal bounds),
  then `G4_relaxed_rhs_general`, plus the monotone step relaxation ≥ S + Σγ·R, which is not in
  Lean and is trivial. Nothing with an infinite or NaN range is dropped.
- **B.** The rounding of the floor and of the costs decides strength only. A term at the floor
  is untouched, a tie raised, a range of 0 dropped at any distance, an infinite range raised at
  any distance. A NaN cost raises; ∞ against ∞ raises; −∞ against +∞ drops, which is valid.
- **C.** Both operations of `relaxation` upward; the order of the refusals as the build states;
  no success with a relaxation that is NaN or 1 or more, or with no term. A healthy row is
  refused only within one rounding of 1, or as in finding 7.
- **D.** `coefficients(of:)` is token for token the old loop. The four changed test calls check
  the claims of CUT-05.12 on the cut before settling; none is weakened.
- **E.** Every claim of "Done when" is asserted as worded. Recomputed exactly: 3.9999920000e-6;
  2.2204458e-7; 0.19985612; the floor 3.99999999999999982e-6; the left side at 30,
  1.2000000000e-4. Not checked: the least slack 5.0e-6 and the 21-point claim.
- **F.** Killed by the step's tests: drop and raise swapped on a tie; `<` → `<=`; the price to
  nearest, by γ·d or by γ·(R − d); the range-0 rule removed; the floor from the smallest or the
  first γ; a raise to `floor.nextDown`; `>=` → `>` on the second `.trivial`; the `.notFinite`
  guard removed; `termFloor` = 1/maxDynamism; the cost of the raise as floor·d; the cost of the
  drop as γ·R. Survivors: findings 2, 3 and 6.
- **G.** Every Lean name cited exists in the file named and says what the doc says. 2 /
  `maxDynamism` is 2e-6, as §6.5 says. Wording: finding 4.
- **H.** Finding 1.
- **I.** No: `x`, the statuses and `distance` only choose between two valid treatments; the
  range depends on the bounds alone. The settled terms do not depend on the order of the input;
  only the last bits of `dropped` can.

## Not checked by the reviewer

- The Swift tests were not run; the model tests were transcribed onto terms, not run through
  `Tableau`. Way (a) of finding 1 is reasoned, not run. No Lean was recompiled.

## What the session did (2026-12-12)

No source line changed for findings 2 to 7. Finding 1 is graded high by the session too.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | high, the row | **repaired by fix cycle 1** (Opus 5.5 at max effort, tests first; `fix-cycle-1.md`): the multipliers of basic logicals are set to 0 in `Tableau.wholeRow`, and a small term on a structural column without a range keeps its γ. Both red tests pass unchanged (netlib: 620 cuts, 0 lost, 0 weakened); eight mutants each fail a test of the cycle |
| 2 | medium, test gap | closed: `theRelaxationDividesByTheSmallerSideAndRoundsUpward`; each of the four mutants passes the step's 108 tests and fails it alone |
| 3 | medium, test gap | closed: `whatTheDroppedTermsTakeOffIsSummedUpward`; the mutant fails it alone |
| 4 | low, wording | settled with fix cycle 1: the docs say what holds and the test, renamed `afterTheSmallTermsTheLargestIsALittleMoreThanHalfAMillionTimesTheSmallest`, asserts it (green, in `CutTests+ReviewGaps.swift`) |
| 5 | low, wording | open: `theDocOfTheSmallTermsOnARangeOfZero` fails twice (it reads the source; its first line shows a structural column of range 0 with a distance dropped) |
| 6 | low, equivalent mutant | nothing to do |
| 7 | low, the row's wording | open: `theDocOfARefusalOnARowMadeTrivialByItsDroppedTerms` fails (it reads the source) |
| 8 | low, the code (found by fix cycle 1) | open: `aMultiplierSetToZeroDoesNotGiveAColumnWithoutABoundAnEntry` fails (two roundings of a solve that cancel exactly; a row that had a cut is refused as `.unbounded`; built by hand, not seen on 1,538 netlib rows or the 70 problems) |

The values of the two gap tests were checked by the session in exact fractions. The gap tests
are in `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (green, in the filter
`CutTests`: 110 of 110 in the checkout when the review closed, 119 of 119 after fix cycle 1),
the open ones in `CutReviewFindingTests.swift` (24 tests failing on purpose there when the
review closed, 23 after fix cycle 1: `../redgreen-cut05/cut05.13-fix1-both-suites-checkout.log`).
Recorded in the journal as 8 findings, 5 settled, 3 open (5, 7, 8). The mutant runs:
`../redgreen-cut05/cut05.13-review-mutants.tsv` and `.json` (five mutants, 110 tests each); the
checkout run: `../redgreen-cut05/cut05.13-review-tests-checkout.log`.
