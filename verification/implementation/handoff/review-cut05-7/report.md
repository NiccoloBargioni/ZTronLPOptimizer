# Review of CUT-05.7 (`Tableau.measuredDot`, `addProduct`, `renormalized`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.7` and of
the step's start snapshot; 139,521 tokens, 17 tool calls, 8.3 minutes. Saved by the
orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent cannot write
its report file). The reviewer's sources are in `models/` beside this file (its compiled
binaries and two outputs of 20 MB each, `fuzz.out` and `rem/out.txt`, were not kept).

**Verdict.** No defect that can make a cut invalid. In every case where `error` comes out
finite, it is a true bound. One refused healthy input (it is safe), four test gaps (each with a
surviving mutant that the reviewer reproduced, and each mutant would make the bound invalid),
one weakness in the row's LP property, and some wording.

What the reviewer ran: `core.swift` (the step's functions, copied verbatim); `verify.py` on
150,166 random finite-error results checked exactly with `Fraction`, 0 bad; `spur.py`,
`spur2.py` (the two-sum overflow search, 3 million pairs); `rem/` (399,976 FMA remainders
around and below 2⁻⁹⁶⁸); `cex/` (finding 1); `mut/` (the hand tests copied verbatim, plus 19
mutants); `kill/` (the tests that kill the surviving mutants).

## Findings

**1. High by the rubric's letter (a healthy input is refused); in practice the reach is tiny. Kind: defect, and the Lean hypothesis is not met.**
- `sumRemainder` overflows spuriously when its second operand is exactly ±`greatestFiniteMagnitude`, even though the sum is finite. Then `s − x` rounds to ∓∞.
- Smallest counterexample: `measuredDot([0x1.8p971, -0x1.fffffffffffffp1023], [1, 1])`. `0x1.8p971 + (−greatest)` is the finite `-0x1.ffffffffffffep1023`; `sumRemainder` returns NaN; the code returns `(nan, nan, +inf)`.
- The exact sum is −(2¹⁰²⁴ − 5·2⁹⁷⁰) by `Fraction`, which is the representable pair `(-0x1.ffffffffffffep1023, 0x1p970)`. With the terms in the other order the code returns exactly that pair with `error` 0. So the refusal depends on the order of the terms. `renormalized(high: 0x1.8p971, low: -greatest, error: 0)` also returns `error` = ∞.
- A random search of 3M pairs found spurious overflow only when the second operand is ±greatest, never anywhere else.
- It is safe: the result goes to +∞, never to a wrong finite value. `dot`'s own bound is also +∞ on every such input, because its `M` overflows (the high part must be at least 2⁹⁷⁰ for this to happen). So nothing is lost against `dot`. It needs a term of exactly ±`greatestFiniteMagnitude`.
- Two things are wrong as written: the Lean hypothesis "Two-sum is exact … (no overflow)" is not met for a finite sum; `renormalized`'s list of when `error` is ∞ is incomplete.
- Test that proves it (red now): `#expect(measuredDot([0x1.8p971, -greatest], [1, 1]) == (-0x1.ffffffffffffep1023, 0x1p970, 0))`.

**2. Medium. Kind: test gap. No test has a negative loss into the low part.**
- Surviving mutants: either loss charge of `addProduct` with `abs(...)` removed. All 41 hand assertions still pass (reproduced in `mut/`), because every loss in the hand tests is positive. Both mutants give a negative `error`, which is an invalid bound.
- The LP checks cannot catch them: by reading, `error ≤ dot.error` and the share check both still hold with a negative error. Inequality 1 is not a check against the exact sum (finding 6).
- Tests that kill them (verified): `measuredDot([1, 0x1p-60, -0x1p-120], [1, 1, 1]) == (1, 0x1p-60, 0x1p-120)` (the `noabs2` mutant gives −2⁻¹²⁰); `measuredDot([0x1p60, 1 + ulp], [1, -(1 + ulp)]) == (0x1p60, -(1 + 2*ulp), 0x1p-104)` (the `noabs1` mutant gives −2⁻¹⁰⁴).

**3. Medium. Kind: test gap. No test has a product larger than the high part while the high part's bits are rounded away.**
- Surviving mutant: `let rest = (high - sum) + product`, i.e. Fast2Sum in place of `sumRemainder`. All hand tests pass (reproduced). The LP inequalities compare only against `dot`'s first-order bound, so by reading they cannot see the lost part.
- Kill (verified): `measuredDot([0x1p-60, 1], [1, 1]) == (1, 0x1p-60, 0)`. The mutant gives `(1, 0, 0)`, which is invalid: the true distance is 2⁻⁶⁰ with an error of 0.

**4. Medium. Kind: test gap. No test has a product below 2⁻⁹⁶⁸ whose remainder is large.**
- Surviving mutant: `let remainder = abs(product) < smallestCertifiedProduct ? 0 : (-product).addingProduct(x, y)`. Plausible as a mutant, since the doc says such a remainder is "not to be trusted". All hand tests pass: the only sub-threshold case with a nonzero true remainder (`small`) has a remainder that rounds to 0. The LPs have no products this small.
- The mutant is invalid: for p just below 2⁻⁹⁶⁸ the remainder reaches 2⁻¹⁰²², but only 2⁻¹⁰⁷⁴ is charged.
- Kill (verified): `y = (1 + 0x1p-27) * 0x1p-969`, then `measuredDot([1 + 0x1p-27], [y]) == ((1 + 0x1p-27) * y, 0x1p-1023, tiny)`. The mutant gives low 0, so the distance is 2⁻¹⁰²³ against an error of `tiny`.

**5. Low. Kind: defect / misuse hazard. `addProduct`'s zero-factor path returns before the finiteness check.**
- A state that comes in with `error` = NaN, or negative, or with a non-finite high/low beside a finite `error`, leaves unchanged when only zero-factor products are added. Example: `var e = Double.nan; addProduct(0, 5, …)` leaves `e` NaN.
- The doc promises "+∞, never a NaN". `renormalized` repairs NaN, but a later step that reads `error` directly (e.g. `error > tol` is false for NaN) would not be protected.
- Test that proves it: after `addProduct(0, 5, …)` from `error = .nan`, assert `error == .infinity` (red now).

**6. Low. Kind: row or spec. The LP property in the row is asserted as worded, but it cannot detect an `error` that is too small.**
- `dot.value` is the same `fl(high + p)` chain as `high`, so inequality 1 reduces to |low part| ≤ first-order bound + `error`. Nothing on the 30 LPs compares with the exact sum. Evidence: mutants 2–4 pass it by reading.
- The counts (`rounded`, `withLow`, `withError` > 0) do make it non-vacuous.

**7. Low. Kind: wording.** `measuredDot` doc: "Nothing here is a tolerance or an a-priori bound: `error` is what the low part was seen to lose, and 0 when it lost nothing." What is true: each product below 2⁻⁹⁶⁸ is charged 2⁻¹⁰⁷⁴ a priori. `measuredDot([1], [0x1p-969])` loses nothing and still has `error` = `tiny`.

**8. Low. Kind: wording.** `measuredDot` doc: "Where a product, a sum or a remainder is not finite, ρ and the column included, `error` is +∞." What is true: a non-finite ρ_i in a row with no stored entry in column k is never read, so `error` can stay finite. Correct mathematically, but the sentence says more than the code does.

**9. Low. Kind: wording.** `addProduct` doc says `RowActivity.add` "rounds its allowance upward by a step of `nextUp` on every loss". What is true: `RowActivity.add` sums both losses plainly and does `(allowance + lost.nextUp).nextUp`, i.e. two steps once per product with a nonzero loss.

**10. Low. Kind: wording.** `renormalized` says `error` "is +∞ where the addition overflowed, where a part is not finite, and where `error` came in as a NaN". It is also +∞ where a part is ±greatest and the remainder overflows although `value` is finite (finding 1).

## Answers A–G

- **A.** Yes, where finite. Every finite `error` is a true bound (150k fuzz cases checked with `Fraction`, including subnormal, sub-threshold, near-max, cancelling and zero cases). Every non-finite path checked (0×∞, 0×NaN, NaN or ∞ in ρ or the column, overflow of a product, the high sum, low or `error`, `sumUpward` at greatest or on NaN) ends at +∞. The only flaw is the safe spurious overflow of finding 1.
- **B.** Yes, line for line: `p` = `product`, `r` = `remainder` (FMA), `s` = `sum`, `e` = `rest`, `g` = `gathered`, `t` = `tail`, `l1`, `l2` = the two `sumRemainder` calls, `up1`…`up3` = the three `sumUpward` calls (`up3` the identity with `u` = 0 when certified), the final value and its exact remainder = `renormalized`. The FMA hypothesis holds: the remainder is exact for |p| ≥ 2⁻⁹⁶⁸, including p rounded up to 2⁻⁹⁶⁸ and a subnormal remainder; it is within 2⁻¹⁰⁷⁵ below that, p subnormal or 0 included (by argument and on 400k samples). The two-sum hypothesis is not met for an operand of ±greatest (finding 1). The zero skip is not modelled in Lean, but it is sound: the skipped product is exactly 0.
- **C.** |low| ≤ ulp(value)/2 holds, and value + low = high + low exactly when finite. It cannot return a finite `error` from a non-finite value or low, or from a NaN error.
- **D.** Every hand value in "Done when" is asserted as written, including `dot` = (0, 4·ulp, false). All three LP inequalities are asserted, with non-vacuous counts. Nothing in the row is left unbuilt; the property's weakness is finding 6.
- **E.** All seven named mutants are killed (each loss charge dropped; each `sumUpward` → `+`; `<` → `<=`; subnormal charge dropped; renormalization skipped; `!error.isFinite` line removed; zero skip widened). The survivors are in findings 2–4.
- **F.** Findings 7–10. The other sentences checked hold.
- **G.** Finding 5. Otherwise misuse only produces a non-finite or wrong error from an incoming state that is already invalid (e.g. a negative `error`).

## Not checked (the reviewer's list)

- The 64 Swift tests and the LP test were not run with any mutant: the LP survival claims are by reading. The Lean was not recompiled.
- How CUT-05.8 to 05.12 will consume the result, beyond grepping W1b, W6c and W7.
- The measured counts in the test's comments (1,114 / 840 / 562 / 200).

## What the session did with the findings (2026-12-12)

See the row's text, the journal note of the review and `NOTES.md`. In short: finding 1 graded
low by the session (the answer is +∞, never a wrong number; it takes a term of exactly
±1.8e308; nothing is lost against the first design) and kept as a failing test; findings 2 to 4
closed by tests, each run against its mutant; findings 5 and 7 to 10 kept as failing tests;
finding 6 shown by the mutant runs.
