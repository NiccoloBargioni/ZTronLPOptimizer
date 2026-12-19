# Review of CUT-05.10 (`GomoryCuts.eliminate`, `Tableau.quotientUpward`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.10` against
the step's start snapshot, with the three Lean files; 186,874 tokens, 40 tool calls, 12.8 minutes.
Saved by the orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent
cannot write its report file). The reviewer's harnesses (`port.py`, an exact port of `eliminate`
with an exact FMA; `fuzz.py`, `grid.py`, `quot.py`, `quot_half.py`, `check.swift`) are in `models/`.
What the session did with each finding is at the end.

**Verdict.** No defect that can make a cut invalid in the code as it stands. Fuzzing in exact
arithmetic never broke the bound, and every path that returns `false` leaves the row untouched.
The real gaps are in the tests: several mutants that would make cuts invalid passed all 78 tests.

## Findings

**1. medium · test gap: ε can go negative under three sign mutants, and no test notices.**
In every test the pivot is positive whenever ε is not 0, the division remainder is never negative,
and the eliminated entry's low part is only +2⁻⁶⁰. The only negative pivot is −3 in the `three`
model, where q = −2 is exact and ε = 0. Each mutant below survives and lowers every error it
touches, so cuts become invalid. All three use the LP `x0 + c·x1 + 0.5·x2 ≤ 8` (x0 in [0, 5], x1
free, x2 ≥ 0), run through the exact port:
- (a) Pivot sign. Mutant: `quotientUpward(numerator, abs(pivot))` → `quotientUpward(numerator, pivot)`.
  Case: c = −3, row `[(1, 1, 0, 0)]`. Real: x0's error is `0x1.5555555555556p-56`. Mutant:
  `-0x1.5555555555553p-56`.
- (b) Remainder sign. Mutant: `abs(remainder)` → `remainder`. Case: c = 10, entry 1, so q̂ = fl(0.1)
  rounds up and the remainder is negative (confirmed in Swift). Real: `0x1.999999999999ap-58`.
  Mutant: `-0x1.9999999999998p-58`.
- (c) Low-part sign. Mutant: `abs(eliminated.low)` → `eliminated.low`. Case: c = 3, entry
  `(6, -0x1p-60, 0)`. Real: `0x1.5555555555556p-62`. Mutant: `-0x1.5555555555553p-62`.
- Tests to add: these three cases, each asserting the exact errors above (and that every error is ≥ 0).

**2. medium · test gap: skipping `Tableau.renormalized` in `moved` survives.** The mutant returns
`(high, low, sumUpward(error, slack))` directly. No test has a move where the high parts cancel
and leave a low part, and the non-finite refusals still fire because `addProduct` already sets
`error = ∞`.
- Case (same LP, c = 3): structural `[(0, 2, 0x1p-60, 0), (1, 6, 0, 0)]`, logical `[(0, -2, 0x1p-60, 0)]`.
- Real: x0 and the logical are `(0x1p-60, 0, 0)`. Mutant: `(0, 0x1p-60, 0)`.
- The mutant keeps validity but breaks "entry is the double nearest to the sum" and |low| ≤ ulp/2,
  which `Row` promises and CUT-05.11 reads.

**3. medium · test gap: the position of the logical of row i is not checked.** Mutant:
`logical.insert(..., at: position)` → `logical.append(...)`.
- It survives because the only test that checks logical order (`map(\.row) == [0, 1]` in the spec
  test) eliminates through the last row. `throughRow0` would produce `[1, 0]` under the mutant, but
  it only looks entries up with `onLogical`.
- An unsorted list breaks the next `eliminate`: `firstIndex { $0.row >= i }` misses the logical
  that is there, and a second entry for the same logical gets inserted.

**4. low (needs data no model has) · test gap: the "product below 2⁻⁹⁶⁸" reason for u is never
tested on its own.** Mutant: `remainderIsExact = q.isNormal` (drops the product condition)
survives. Every test that needs u has either q = 0 or a subnormal q, and `isNormal` catches both.
So the test comment "the 2⁻¹⁰⁷⁴ of a remainder that is not exact, for either of its two reasons"
overstates what is covered.
- Smallest counterexample: entry `0x1p-1021`, pivot `0x1.5555555555555p-302`. Then q̂ = `0x1.8p-720`
  (normal), q̂·a = 2⁻¹⁰²¹, the FMA remainder is 0, but the exact remainder is 2⁻¹⁰⁷⁵. Confirmed with
  `swiftc`. Mutant ε = 0 while |q − q̂| = 1.5e-233; the real ε is 3.02e-233.
- It needs a whole-row entry below 4e-292.

**5. low · defect (unreachable from compiled models): duplicate (i, k) entries in a hand-built
`SparseCSC` give an invalid row.** The choice takes one stored entry as a_ik, and the `aT` filter
drops all of column k's entries in row i. Example: column 1 stored as rows [0, 0] with values
[1, 2] and entry 3 → pivot 2, q = 1.5, but the true a_ik is 3, so x1's exact coefficient is −1.5
and it has been removed. Duplicates of j ≠ k are handled (the `while` loop), so the code is
inconsistent with itself. The `SparseCSC` initializer does not refuse duplicates, but `compile()`
and `appendingRows` merge them. The "Assumes" list does not name this.

**6. low · wording: "the largest |a_ik| … (the smallest quotient and the smallest ε)" in the
`eliminate` doc.** The ε part is false. In the step's own example, row 0 (a = 1) gives ε = 0
(q = 2⁻⁵⁴ exactly, as the `sideless` case asserts), while the chosen row 1 gives (2⁻¹⁰⁸/3)↑.

**7. low · wording: `Row` doc, "Its `low` is no longer 0 on a logical".** False: the low part
stays 0 whenever −ρ_i + q̂ is exact (the step's own tests expect `[2, 0, 0]` and `[-2, 0, 0]`).
True statement: it can be other than 0.

**8. low · wording: three doc sentences say more than the code does.**
- `Row.structural`: "A column is absent only when its three numbers are 0 … exact coefficient 0
  for this ρ (every product … zero factor, or the sum cancelled …)" was not updated. After
  `eliminate`, column k is absent for neither reason, and the multiplier is ρ − q·e_i with a
  rational q.
- `eliminate` doc: "u = 2⁻¹⁰⁷⁴ where that remainder is not exact" and "below that it has rounded".
  In fact u is charged wherever exactness is not certified, and that remainder may be exact.
- `quotientUpward`: "Infinite … where the computed quotient is". It is also +∞ when the computed
  quotient is `greatestFiniteMagnitude` and rounded down; `eliminate` refuses that case anyway.

**9. low · test: the identity check rewritten as `abs(left.value + left.low) <= left.bound` is the
same check as before.** `leftSide` returns a renormalized pair, so fl(value + low) == value bit for
bit (confirmed in Swift). The exact pair is still not compared. It is harmless but does not do
what the change suggests. The spec test also mixes `abs(dropped.value) > dropped.bound` with
value + low elsewhere.

## Answers A–I

- **A. Holds.** `eliminate` ported with its helpers to Python with an exact FMA (the port
  reproduces the test numbers bit for bit, e.g. x3 = `[fl(1/3), 2⁻⁵⁴/3, (2⁻¹⁰⁸/3)↑]` and the
  `6·2⁻¹⁰⁷⁴` case). 380k random instances (≈336k eliminations, ≈115k of them with an uncertified
  remainder) plus a 117,600-case corner grid (entries 2⁻⁵⁴, 1, 0.3, 1e9, 1e300, subnormal, and 0
  with an error; pivots ±3, ±fl(1/3), ±1e-300, 1e300, subnormal, 2⁹⁰, 2⁻⁶⁰⁰/3; cancellations to 0,
  subnormal q̂, q̂ = 0 with an error, columns with and without entries), each checked at
  θ ∈ {−err_k, 0, +err_k} and at α_j at both ends: 0 violations. Untouched entries stay the same,
  and output is always finite, sorted and has errors ≥ 0. Worst ratio (true distance / error) is
  1.0: the bound is attained exactly, never exceeded (e.g. entry 6 with error 3 over a = 3). The
  same fuzz catches mutants (a), (b), (c) and the `isNormal` mutant at once.
- **B. Holds.** `quotientUpward` is never below the exact quotient, and always q̂ or its next double
  up (300k pairs, including subnormal and zero cases). The remainder was exact in all 167,724
  certified cases with both signs of the divisor; where it is not certified, it was off by ≤ 2⁻¹⁰⁷⁵.
- **C. Holds** by reading, and by the tests for NaN, one-sided bounds and ties. A stored zero for
  column k is skipped; a stored zero for another column is ignored; NaN is not a bound; one finite
  side is a bound; a crossed pair counts as bounded (CUT-05.11 refuses it); `-0.0` counts as zero;
  the logical is read at n + i; ties go to the lowest i. The only exception is duplicate entries
  (finding 5).
- **D. Holds.** Every `return false` comes before the two final writes. Entries that are moved are
  checked after `renormalized`, which also covers a NaN error with a zero factor. It cannot return
  true with a non-finite number it wrote, nor with only some columns moved.
- **E. Holds** for the merge (fuzz asserted ascending, duplicate-free lists). A (0, 0, 0) result
  means an exact coefficient of 0, so leaving the row is valid. `basicColumn` and `value` are
  untouched. The logical's order is not tested (finding 3).
- **F. Met.** Each claim is asserted, mostly more strongly than the row words it (exact ε rather
  than "≤ 1e-32"), including the 5 points with x1 = ±1e12 and the three refusals.
- **G. Killed** by the step's tests: u dropped; `quotientUpward` → `/`; `productUpward` → `*`; no ε
  on a new column; no ε on the logical; logical moved by −q̂; `|low_k|` or `error_k` dropped; tie to
  the highest i; signed `a_ik` in the choice; NaN accepted as a bound; row written before the
  logical's finiteness check. **Surviving:** findings 1–4.
- **H.** See findings 6–8. The sentences on which of the three numbers can fail to be finite, and
  the advice to test all three, are true.
- **I.** The "40 problems, 5 points each" count matches the code (30 + 10, and 200 points
  asserted). The `value + low` change adds nothing (finding 9).

## Not checked by the reviewer

- No `swift build` or `swift test` (not allowed). Mutant survival came from reading the tests,
  with the values computed in the port.
- Lean files not recompiled; only the F2 statements read.
- Inputs the function assumes away: unsorted rows, negative errors.
- `RowActivity` handling of NaN and large bounds: taken from its doc only.
- The CUT-05.11 consumer.

## What the session did (2026-12-12)

No source line changed: no finding is critical or high.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | medium, test gap | closed: `whatAQuotientMayBeOffByIsTakenInMagnitude`; the three mutants were run, each passes the step's 78 tests and fails this one alone |
| 2 | medium, test gap | closed: `aMoveThatCancelsTheHighPartsLeavesThePairInOrder`; the mutant fails it alone |
| 3 | medium, test gap | closed: `theLogicalOfTheEliminatingRowGoesToItsPlace`; the mutant fails it alone |
| 4 | low, test gap | closed: `aNormalQuotientWhoseProductIsBelowTheCertifiedRangeIsPaidFor`; the mutant fails it alone |
| 5 | low, defect out of reach | open: `aCoefficientStoredInTwoPartsIsEliminatedThroughItsSum` fails (x₀ gets −1.5, not −1) |
| 6 | low, wording | open: `theRowWithTheLargestCoefficientGivesTheSmallestEpsilon` fails |
| 7 | low, wording | open: `theLowPartOfALogicalThatWasMovedIsNotZero` fails |
| 8 | low, wording | two sentences open: `theDocsOfTheEliminationOnAnAbsentColumnAndOnTheChargeOfU` fails twice. The third sentence did not hold (below) |
| 9 | low, a test | open: `addingTheLowPartOfARenormalizedPairChangesTheNumberCompared` fails |

The gap tests are in `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (green, in the
filter `CutTests`: 83 of 83 in the checkout), the open ones in `CutReviewFindingTests.swift` (13
tests failing on purpose there, 15 issues). The mutant runs: `../redgreen-cut05/cut05.10-review-mutants.tsv`
and `.json` (six mutants, 83 tests each, one failing test each); the checkout run:
`../redgreen-cut05/cut05.10-review-tests-checkout.log`.

**Finding 8, third sentence: not confirmed.** `Tableau.quotientUpward` steps up from a quotient
that rounded down. A quotient of two doubles cannot round down to the largest double: with
x = k·2ᵃ and y = m·2ᵇ, k and m integers below 2⁵³, an exact quotient between the largest double
and the half step above it asks for 0 < (m − k)/m < 2⁻⁵³, and (m − k)/m is at least 1/m > 2⁻⁵³.
The "not to be trusted" step does not apply there either (the product of the quotient with y is
at least 2⁻⁵⁰). So the function is infinite exactly where the computed quotient is, as its doc
says. `aQuotientRoundedUpwardIsInfiniteOnlyWhereTheQuotientIs` (green) samples 2,000 pairs at the
top of the range, on both sides of it. This is arithmetic by the session, not a Lean statement:
it is about one doc sentence and no code rests on it.
