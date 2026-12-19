# CUT-05.7: the author's report (extract)

Saved by the orchestrating session on 2026-12-12 from the final message of the group's author
agent (Fable 5.2 · xhigh; a sub-agent cannot write its own report file). The part on what was
built is in the row's "Built" text; this file keeps the part on the later rows, word for word.

## Rows CUT-05.8 to CUT-05.16

Findings 1 and 2a are places where a row as written is short of a true bound.

1. **CUT-05.11, the rounding of the fraction: one 2⁻⁵⁴ is not enough.** f₀ = (high − floor(high)) + low is two operations, and for high in (−0.5, 0) both can round the same way.
   - Checked in exact fractions: the normalized pair high = −(0.25 + 2⁻⁵⁴), low = −0.9·2⁻⁵⁵ computes f₀ = 0.75, and the exact fraction is 0.75 − 1.45·2⁻⁵⁴.
   - Either charge 2⁻⁵⁴ per operation that rounded, or take both remainders with `sumRemainder` and add their magnitudes upward (exact, usually 0, no constant). I would do the second.
   - "Brought into [0, 1)" can also give exactly 1.0 (high an integer, low a tiny negative). `gomoryFraction(1.0)` is `nil`, so it ends as `.fraction`, which is right; the test should have that case.

2. **CUT-05.10, ε.**
   - a. "The remainder of that division, by one FMA" is exact only while q·a_ik is at least 2⁻⁹⁶⁸ in magnitude. Below that, or with a subnormal q, the FMA itself rounds, and "every operation upward" does not cover it. It needs the 05.7 rule: add 2⁻¹⁰⁷⁴ when the product is below `smallestCertifiedProduct`.
   - b. ε is first order, about 1.1e-16·|q|, whenever the eliminated entry is a real entry and not noise. Every column of row i then takes about 1.1e-16·|q·a_ij| into `error`, and δ takes that times |bound_j|: about 1e-7 at bounds of 1e9, about 0.1 at 1e15. That is finding M-1 again on this path. The row's own example does not show it, because its entry is 2⁻⁵⁴ and ε is 1.03e-33. Carrying q as a pair (a second product with fl(rem / a_ik)) would keep it second order. Valid as written; your call.
   - c. Wording only: "a low part within 1e-33 of 2⁻⁵⁴/3". As doubles, low equals `0x1p-54 / 3` exactly, so the test passes. In exact arithmetic the distance is 2⁻¹⁰⁸/3 = 1.03e-33, a hair above 1e-33, so an exact check of the row as worded fails.

3. **CUT-05.8, the identity test needs an evaluator, and I need to know which.** `error` is of the order 1e-32 relative, so "the rounding of evaluating it and s" must itself be bounded at second order, and ρ_i·a_ij·x_j is a product of three doubles.
   - `Tableau.addProduct` / `renormalized` can be that evaluator; its `error` is the bound. The test then leans on the 05.7 code.
   - An independent exact evaluator is new test machinery.

4. **CUT-05.13, how the raise scales (valid, possibly weak).** Raising costs floor·t*, linear in the distance: the row's own case is 1.2e-4 at t* = 30, which is 4e-6·t* at γ_max = 2.
   - The cost falls on every basic column whose entry is not exactly its integer and that has no range. That includes the row's own column, since its computed entry is 1 + noise unless the sum is exact.
   - Summed over such columns, about 2.5e5 of total distance brings the left side at the LP point to 1, and the cut cuts nothing.
   - Models with large `x ≥ 0` values will show this. CUT-05.16's first test, or CUT-18, could record the largest raise cost so that it is counted.

5. **Tie rules differ.** CUT-05.13 raises on a tie (§6.5); CUT-05.14 drops on a tie (§6.7). In 05.13 a tie is mostly a column with range 0 and t* = 0, where raising keeps a term on a column that cannot move and dropping costs γ·0. If the difference is not intended, "drop on a tie where the range is finite" is the cleaner rule.

6. **Smaller notes.**
   - `sumUpward`'s doc says "for x, y ≥ 0". CUT-05.11's `range` = upper − lower, upward, needs it with mixed signs. The function is right for any finite operands; only its doc line needs widening in that step.
   - `RowActivity` counts a contribution above 1e15 as infinite, so at bounds of 1e15 with |a| > 1 a logical gets no activity bound. The row allows that, and the [−1e15, 1e15] model of 05.16 has two equalities, so nothing changes there.
   - `wholeRow` runs `measuredDot` over every structural column, at about three times the arithmetic of `dot` per entry (one FMA and about thirty additions).
   - For structural entries, later steps can test `error` alone: it is +∞ whenever anything in the sum was not finite.

One concern ruled out: whether CUT-05.16's first claim could fail on `.unbounded`. After widening the basic columns, none of the 30 LPs of either seed (0x7AB3, 0x7AB4) keeps a free column, so it cannot.

## What the session decided on them (2026-12-12)

- 1, 2a, 2c: accepted; rows CUT-05.11 and CUT-05.10 are amended once the Lean addendum
  (`verification/lean/GomorySubstitution.lean`, F1 and F2) compiles.
- 3: the evaluator is `Tableau.addProduct` / `renormalized`; no new test machinery.
- 2b, 4, 5: not built unasked. Open choices for the owner, each with a test that measures it
  when its step comes.
- 6: the doc line of `sumUpward` is widened in the step that first uses it with mixed signs.
