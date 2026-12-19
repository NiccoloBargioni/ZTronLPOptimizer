# Review of CUT-05.11 (`GomoryCuts.Refusal`, `Shifted`, `shifted(_:lp:basis:x:bounds:integer:)`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.11` against
the step's start snapshot, with the three Lean files; 215,136 tokens, 32 tool calls, 11.5 minutes.
Saved by the orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent
cannot write its report file). The reviewer's harness (`harness.swift`: `shifted` and the Tableau
helpers copied into a stand-alone file, the body unchanged apart from type names, `eliminate`
stubbed to `false`, compiled with `swiftc -O`), its generators and checkers in exact fractions
(`fuzz.py`, `pairfuzz.py`, `ovf.py`, `find_lost.py`) and three mutant sources (`m1.swift`,
`m2.swift`, `m3.swift`) are in `models/`. What the session did with each finding is at the end.

**Verdict.** No defect that can make a cut invalid. The bound used is always finite and one of
the column's own pair. β, δ and f₀ held on every random instance checked against exact
fractions: 290,000 random rows (bounds integral, fractional, 1e15, 2⁵², subnormal, ±0, one-sided,
NaN or equal; entries with low parts and errors; logicals and free integer columns), 200,000
pairs aimed at the fraction itself, 40,000 cases with overflow. The worst ratio
|β* − k − f₀| / δ was **1.0**: δ is reached exactly in the cases where it is exact, and never
exceeded. The checker sees a fault: three mutants compiled and run through it were flagged
(315, 5,367 and 16 bad instances). Five medium test gaps, each a surviving mutant that does make
cuts invalid, and six low findings.

## Findings

**1. medium · test gap.** Mutant: `abs(third)` → `third`. It survives because the only test with
r₃ ≠ 0 is `shift(-0x1p53, 0.3)`, where r₃ = +2⁻⁵⁴, so the `abs` changes nothing. With r₃ < 0, δ
comes out 2·|r₃| short. The pair (2⁵³, −0.2) gives f₀ = 0.8 and r₃ = −2⁻⁵⁴; the mutant's δ is −2⁻⁵⁴,
which is invalid. Test: `shift(-0x1p53, 0.2)` has `fraction == 0.8` and `valueError == 0x1p-54`
(confirmed with the compiled copy).

**2. medium · test gap.** Mutant: `beta.error` left out of δ (`var valueError = entryError`). It
survives because in every test that asserts δ exactly, the sum of β loses nothing; the others
assert only upper bounds (`<= 1e-20`, `<= 1e-15`). Smallest counterexample in doubles: two fixed
columns, entry 0.2 at bound 0.7 and entry −0.7 at bound 2.5. The code's δ is
`0x1.0a3d70a3d70a4p-56`. The mutant gives `0x1.0a3d70a3d70ap-56`, which is below the exact
|β* − n − f₀| = 1.4432899320127036e-17.

**3. medium · test gap.** Mutant: `Tableau.productUpward(e.error, abs(bound))` → `e.error * abs(bound)`,
and separately `abs(bound)` → `bound`. Both survive: every test error sits at a bound where the
product is exact (1, 2.5, 3, 0); no error sits at a negative bound; "Upward: 2⁻⁷⁰·3 and 2⁻¹³⁰·1"
does not tell the two apart, because both products are exact and the step up comes from
`sumUpward`. The fuzz shows the `*` mutant gives δ too small (ratio 1.00000003). Tests: the fixed
logical of row 2 (bound 3) with error 0.7·2⁻⁶⁰: fl(0.7·2⁻⁶⁰·3) = `0x1.0ccccccccccccp-59` rounds
down, so `valueError` must be its `.nextUp`; x₀ basic at −4 with the entry (1, 0, 2⁻⁷⁰):
`valueError` must be 4·2⁻⁷⁰.

**4. medium · test gap.** Mutant: `Tableau.sumUpward` → `+` in the two δ lines
(`sumUpward(beta.error, entryError)` and the loop over the remainders). It survives because
every δ in the tests adds up exactly (for example 2⁻⁶⁰ + 2⁻⁷⁰). The row asks for "all summed
upward", and the mutant leaves δ one ulp short. Test: the hand model with x₁ = (0.5, 2⁻⁶⁰, 2⁻¹²⁰)
must give `valueError == (0x1p-60).nextUp`.

**5. medium · test gap.** Mutant: the term's error built from `e.low` instead of `abs(e.low)`. It
survives because every term in the tests that has a low part has a positive one (x₁ 2⁻⁶⁰; x₃
2⁻⁵⁴/3). A negative low then gives a negative `error`, and CUT-05.12 would lower γ, which makes
the cut invalid. Test: x₁ = (0.5, −2⁻⁶⁰, 0) has a term `error == 0x1p-60`.

**6. low · wording.** `Tableau.swift:709` (doc of `Tableau.Row`) still says "The shift of §6.5
step 2 is that consumer; it is not built yet (CUT-05.11)." This step built it.

**7. low · wording.** In the `shifted` doc, step 6 says f₀ = fl(f − ⌊f⌋) is "the last of which
does nothing unless the low part took f out of [0, 1)". That is false for the pair (−2⁻⁶⁰, 0),
which the step's own test uses: there is no low part, the subtraction of the floor gives d = 1,
f = 1, and the third operation makes f₀ = 0. The outcome, `.fraction`, is right. What is true: it
does nothing unless f, after the first two operations, is outside [0, 1).

**8. low · wording.**
- `Shifted.Term.distance` says "0 for a column at the bound its status names, else its distance
  from `bound` at `x`". The code gives 0 to every `.atLower`/`.atUpper` column, including one
  measured from the other bound because the named one is ±∞ or NaN. Example: x₅ `.atLower` on
  (−∞, 5] at x = 0 gets `distance` 0, while t* = 5. The row and the author's choice say "0 for a
  nonbasic column"; the doc should say the same.
- `Shifted.terms` says "an integer column without a bound whose entry is an integer". It should
  say "exactly an integer (low and error 0)".
- `Refusal` says "A row is refused only where no cut can come of it". That overstates for
  `.fraction`, which refuses f₀ in (0, 0.01) by policy.

**9. low · row (no LP data reaches it).** The row says "`.notFinite` for … a product or a sum
that is not finite". Two sums escape that:
- A term's `error`, |low| + error, is never checked. Entry `0x1p1023`, low `0x1p969`, error
  `0x1.fffffffffffffp1023`, on a column at bound 0, gives `.success` with `term.error = +∞`
  (confirmed with the compiled copy). CUT-05.12 turns that into `.notFinite` later.
- An elimination whose quotient or moved entry overflows ends as `.unbounded`, because
  `eliminate` answers `false` for both reasons.

The refusal is valid either way; only the reason counted is wrong.

**10. low · test gap.** Mutant: drop `e.entry.isFinite`, `e.low.isFinite` or `e.error.isFinite`
from the first guard. Each survives, because the non-finite cases in `brokenEntries` sit only on
bounded columns (x₅, and the fixed logical of row 2), where the sum of β refuses later anyway.
Only `e.error >= 0` is tested before an elimination and before the crossed check. Without
`e.entry.isFinite`, the row (∞, 0, 0) on the free integer x₄ takes no part (∞ == ∞.rounded()) and
the row succeeds. `wholeRow` never hands out an infinite entry with error 0, hence low.

**11. low · test gap.** The doc promises a coefficient that is "never −0", but `Term`'s
synthesized `==` treats −0 and 0 as equal, so the mutant that drops `e.entry == 0 ? 0 :` survives.
Test: an entry (0, 0, 2⁻⁷⁰) at upper has `coefficient.sign == .plus`.

## Answers A–I

- **A.** Holds. Over all the random instances, a*ⱼ was within `term.error` of `coefficient` every
  time. `bound` was always finite and equal to `lower`/`upper` as `atUpper` says, and `range` was
  at least upper − lower exactly (or +∞). Worst ratio 1.0, never above.
- **B.** Holds. Each remainder is an exact two-sum: no overflow is possible, since d ∈ [0, 1], and
  subnormals are exact. The exact identity high + low = integer + f₀ + r₁ + r₂ + r₃ was checked in
  Python. f₀ ∈ [0, 1]; NaN only when δ is already infinite, which is refused first. A result of
  exactly 1 is `nil` from `gomoryFraction`, and when d rounds to 1, f₀ = 0 is also `nil`. For a
  value in [0, 1), `gomoryFraction` hands back the same number.
- **C.** Holds. Every column in the term loop has a finite bound, because columns without one
  were eliminated or take no part. The chosen bound is finite in all paths (named bound ∞/NaN,
  basic or free with one side, NaN value, value outside the bounds). Equal infinite bounds go to
  the no-bound path. `distance` ≥ 0 and is never NaN; it is +∞ only for an infinite coordinate.
- **D.** Holds (W2b). `logicalIsInteger` requires exact, finite integer coefficients on integer
  columns. The row `eliminate` chooses has a bound on every other column and on its logical, so
  no column without a bound enters, leaves or changes, and the snapshot list stays right. The
  second crossed check covers the columns that are brought in. A logical without a bound that
  takes no part is valid and tested.
- **E.** Holds, except finding 9. −0.0 as an error is accepted and harmless; a NaN error is
  refused. δ is finite and ≥ 0. A crossed check with NaN does not fire and the finite side is
  used. The preconditions are checked, except that the row's columns are not checked against
  `lp` (an out-of-range index traps).
- **F.** Every "Done when" claim is asserted as the row words it. The reworded claim matches the
  test: `shift(-3, 0x1p-60)` gives the pair (3, −2⁻⁶⁰), and `shift(0x1p-60, 0)` gives (−2⁻⁶⁰, 0);
  both are `.fraction`.
- **G.** Killed by the step's tests: one remainder not added (any of the three); `abs` dropped
  from r₁ or r₂; the low·(−bound) product dropped; `entryError` not charged for fixed columns;
  `entryError` left out of δ; the term error without |low|; the coefficient not negated at upper;
  the tie taken at upper, or `<` → `<=`; `isInteger` without the bound's integrality or without
  the flag; `takesNoPart` without the flag, without low == 0 or without error == 0; the second
  crossed check dropped; `e.error >= 0` dropped; the first check moved after the eliminations;
  `distance` allowed below 0; `range` rounded to nearest; a `.fixed` column with differing bounds
  treated as fixed; β's sign; the `valueError.isFinite` guard dropped. `lower.isFinite` in
  `isFixed` is an equivalent mutant: equal bounds are finite once a column reaches the loop, so
  it is not a gap. Survivors: findings 1–5, 10 and 11.
- **H.** Findings 6, 7 and 8. The "Guarantees" paragraph and "The point does not decide
  validity" are true as written. The new `sumUpward` doc is true, except that a sum overflowing
  to −∞ is below the exact sum; the doc's "infinite where the computed sum is" covers that.
- **I.** No. `x` and the status only choose which finite bound of the column's own pair is used,
  plus `distance` and `isBasic`; the fixed path needs equal finite bounds. `.atUpper` with an
  infinite upper, `.fixed` with differing bounds, and `.basic` outside its bounds all give valid
  results.

## Not checked by the reviewer

- The Lean files were not re-checked or compiled.
- `eliminate` was stubbed and not fuzzed; it was reviewed with CUT-05.10.
- `bounds(of:)` and `integerFlags(of:)` were read, not fuzzed.
- The mutants were judged by reading the 88 tests, not by running the Swift test suite. The
  compiled copy only confirms that the surviving mutants do make δ or a term error wrong.
- The real sparse `CompiledLP` layout was not used.

## What the session did (2026-12-12)

No source line changed: no finding is critical or high.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | medium, test gap | closed: `aLastOperationOfTheFractionThatRoundsUpIsChargedInMagnitude`; the mutant fails it alone |
| 2 | medium, test gap | closed: `whatTheSumOfTheRightHandSideLostIsInItsError`; the mutant fails it alone. The exact distance was computed again by the session in fractions: above `0x1.0a3d70a3d70a0p-56`, at most `0x1.0a3d70a3d70a4p-56` |
| 3 | medium, test gap | closed: `theErrorOfAnEntryTimesItsBoundGoesUpwardAndInMagnitude`; each of the two mutants fails it alone |
| 4 | medium, test gap | closed: `theErrorOfTheRightHandSideIsSummedUpward` (the loop) and the second case of the test of finding 2 (the first sum); the two lines were run as two mutants, each killed |
| 5 | medium, test gap | closed: `theLowPartOfAnEntryIsInItsTermsErrorInMagnitude`; the mutant fails it alone |
| 6 | low, wording | open: `theDocOfARowNoLongerSaysThatTheShiftIsNotBuilt` fails (it reads the source); CUT-05.15 rewrites that doc |
| 7 | low, wording | open: `withoutALowPartTheFractionIsInRangeAfterItsFirstOperation` fails |
| 8 | low, wording | open: `theDocsOfTheShiftOnADistanceOnAnIntegerEntryAndOnARefusal` fails three times |
| 9 | low, the row | open: `aSumThatIsNotFiniteIsRefusedAsNotFinite` fails twice (a success with a term error of +∞; `.unbounded` for a quotient that overflowed) |
| 10 | low, test gap | closed: `whatIsNotFiniteOnAColumnWithoutABoundIsSeenBeforeAnythingElse`; each of the three mutants fails it alone |
| 11 | low, test gap | closed: `theCoefficientOfATermAtUpperIsNeverMinusZero`; the mutant fails it alone |

The gap tests are in `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (green, in the
filter `CutTests`: 95 of 95 in the checkout), the open ones in `CutReviewFindingTests.swift` (19
tests failing on purpose there, 24 issues). The mutant runs:
`../redgreen-cut05/cut05.11-review-mutants.tsv` and `.json` (eleven mutants, 95 tests each: every
one passes the step's 88 tests and fails only tests added for this review); the checkout run:
`../redgreen-cut05/cut05.11-review-tests-checkout.log`.
