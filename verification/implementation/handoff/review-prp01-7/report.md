# The review of PRP-01.7, as received (2026-12-17)

REVIEW OF PRP-01.7 (Opus 5.5 · high). Output folder: /private/tmp/claude-501/s/522377819227/scratchpad/prp/review7. R was not touched. P was restored: Propagation.swift in P is byte-equal to R's again, and the probe test file was deleted.

FINDINGS
Critical: none. High: none.

Medium: none in the code. One point on the contract for CUT-12, not a defect of this step and not measured:
- The working `lower`/`upper` of a continuous column are not hard bounds for admitted points. By the promise (§8.2, PRP-01.8's measure), an admitted point can lie up to ρ = max(0, τ + r·|b|) outside a tightened bound.
- If the Gomory separator in CUT-12 takes them as exact column bounds, a cut can exclude an admitted point by up to |α_j|·ρ. That excess is not scaled to the rule's row slack τ·min(1, max|α|) + r·M.
- Integer columns are exact, so they are not affected.
- This should go into CUT-12's row or review. No test here, because it is a caller's property.

Low (wording only; the code is right in each case):
L1. SPECIFICATION-v0.2.md:2762, §8.2 "**Locks.**". The main clause is false where a row holds a column twice.
- The clause says "the number of its entries in rows that raising it can violate / that lowering it can violate".
- For `2x − x ≤ 6` it gives up 2 and down 0. The code gives (down 1, up 1), and the test asserts that (PropagationTests.swift:2838–2845, values [2, −1]).
- The parenthetical patches this, but the sentence contradicts itself.
- Correction: "the number of its entries that move their row's activity toward a finite side when it is raised (a_ij > 0 with ru finite, a_ij < 0 with rl finite), and mirrored for lowering; this equals the number of such rows unless a row holds the column twice."
- No test can fail on spec text. The existing [2, −1] assertion is the evidence.

L2. "(at τ = +∞)" is not the only case where an integer reading is infinite. This affects:
- the `readByTheRule` doc, Propagation.swift:~1300
- the same parenthetical in the `init` doc, §8.2 ("at τ = +∞ the rule admits every value") and row PRP-01.1.

At the default, finite τ = 1e-6, an integer column [−DBL_MAX, DBL_MAX] reads as [−∞, +∞]. The reason is that b + (τ + r·|b|) overflows once |b| is within about r of DBL_MAX. A large finite τ does the same (τ = 1e308 with b = 1e308). The behaviour is correct: the rule's own bound test overflows the same way and admits every value.
- Confirmation probe, run green on P and then removed: `aFiniteToleranceReadsTheTopOfTheRangeAsInfinite`, `CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [0], xl: [-M], xu: [M], rl: [], ru: [], integerColumns: [0])`, `LinearPropagator(lp)` → upper == +∞, lower == −∞, with τ finite. Log: review7/probe.log.
- Correction: "(at τ = +∞, or wherever the rule's own b ± (τ + r·|b|) overflows, e.g. |b| = DBL_MAX at any τ ≥ 0)".

L3. The test copies of the rule in PropagationTests+FixFindings.swift:34, +SecondFindings.swift:33 and +Mutants.swift:41 say "verbatim but for one line". In fact two code lines differ:
- the missing overflow `return false`;
- `roundoff` written as `1e4 * Double.ulpOfOne` instead of `BranchAndBoundConstants.roundoff` (the same value, and already different at HEAD). The doc comment differs too.

The conclusion "admits every point the rule admits" is true: the only semantic difference is a removed `return false`. Correction: "verbatim but for the overflow line, which is left out, and r written as its value". No test needed.

L4. In the type doc of Propagation.swift (around lines 44–46) and the `init` doc (around line 235), "Its column is still reported" / "its column is crossed only when …" is loose. `.infeasible(row:)` reports a row, not a column. Correction: "the column still counts as crossed (`crosses`), and `propagate` reports its first stored row". No test needed.

CHECKED AND FOUND RIGHT
- Every expected value of `lockCountsMatchHandComputation`, by hand:
  - x+y≤1; the equality row; the free row; the ranged row 3x−4y;
  - the three-row case (down [2,1,0], up [0,2,1]);
  - stored ±0 and an empty column; no rows; no columns;
  - the six NaN and wrong-way side pairs;
  - NaN and ±∞ coefficients; duplicates [1,5] → (0,2) and [2,−1] → (1,1).
- The baseline test passes (review7/base.log).
- Every sentence of the `lockCounts` doc against the code: the sign tests, `isFinite` on both sides, zero and NaN giving no lock, ±∞ counted by sign, NaN and wrong-way sides giving no lock, entries counted rather than rows, O(n+nnz). All match. The row PRP-01.7 wording matches the code.
- Propagation.swift diff against HEAD, up to "MARK: - Locks": every changed line is `//` or `///`. The only code lines added are `lockCounts`.
- `keeps` (FixFindings, SecondFindings): `== -.infinity` / `== .infinity` skips only a missing bound. A bound infinite the wrong way gives ∞ − room(∞) = NaN, or −∞ + room = NaN, so the comparison is false and the point is not kept, as the new doc says. This holds at τ = −∞ too.
- §8.2, `rowAllowance` and `impliedBounds` doc, and D-U text on the corners where E is +∞, checked against `assembled`:
  - a counted term → +∞ first;
  - the τ-part product, with its factor·τ and ·S overflow at τ > 0;
  - the sum τ part + magnitude part;
  - the magnitude factor ≈ 6.7e-12, so its product cannot overflow, as the second script says;
  - S at τ < 0 is u_i ≤ 1;
  - τ = −∞ gives E = −∞ (then `.infeasible`, which is correct: the rule admits nothing there).
  - The CR3-m2 example (S = 3, S′ = 2, τ = 1e308) overflows as stated.
  - All consistent.
- The NaN-bound text (type doc, `init`, `crosses`): consistent with `crosses`, which tests the wrong-way infinity first.
- The fix pass on paper (part 3):
  - E′ derivation: with the other columns at their far bound, the extra (r+γ)|a_ij|d_j is absorbed by the gain |a_ij|d_j, since r+γ < 1.
  - The k-term in M is covered by the (2r+γ)|N| widening.
  - The rule's rounding of ru+slack is ≤ 2⁻⁵³·|ru| ≲ 2⁻⁵³·M, covered by the spare r.
  - The continuous rooms are in S at τ ≥ 0 and zero at τ < 0, consistent with the max(0, ·) measure.
  - `sidesContradict` is sound. With same-sign sides, rl−ru is exact (Sterbenz) and the rule's two roundings cost ≤ 1 ulp(max), plus about 1e-27 relative, against a margin of 2 ulp(max). With opposite signs it cannot fire at τ ≥ 0.
  - Integer readings: as above.
- I found no point that is admitted inside the promise and excluded, and no false `.infeasible`.
- The promise of PRP-01.1–01.6 against `init`, `readByTheRule`, `crosses` and `sidesContradict`: nothing found missing in what I read.

MUTANTS (all compiled, all killed by `lockCountsMatchHandComputation`; script review7/mutants.py, logs review7/M*.log)
- M1, side swapped for a > 0: killed, 18 issues.
- M2, `ru != .infinity` for `ru.isFinite`: killed, 4 issues (the NaN sides).
- M2b, `ru < .infinity`: killed, 2 issues (ru = −∞).
- M3, `>= 0` for `> 0`: killed, 2 issues (stored zeros).
- M3b, `<= 0` for `< 0`: killed, 2 issues.
- M4, counts by row (a row counted once per direction): killed, 1 issue (x+5x ≤ 6).

LEAN
The claim of the doc comment is proved true for one row with optional sides, entries (column, Int coefficient) with repeats allowed, and δ ≥ 0: `raise_keeps_row` (no up-lock), and the mirror `lower_keeps_row` (no down-lock). The file is review7/LockCounts.lean, 89 lines, core Lean only, with no `sorry`. It was compiled with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean`: exit 0, axioms [propext, Classical.choice, Quot.sound] for both theorems (review7/lean.log).

NOT CHECKED
- `tighten`, `propagate`, `setBounds`/`fix`, `accepted` and RowActivity's outward rounding were not read line by line.
- Decisions D-A to D-T were not read one by one; only D-U and the E-corner text were.
- The PRP-01.8 tests were not checked.
- Rows FPR-01.1 and HEU-02.4 were read only as far as their use of `lockCounts`.
- The IncumbentRule doc sentence ("met only where its magnitude … is finite: where it overflows, … the bound limits nothing") reads ambiguously but is outside this step.
- Because of the time budget, part 3 was done on paper plus the one probe. No hand-made extreme row models were run on the copy.
