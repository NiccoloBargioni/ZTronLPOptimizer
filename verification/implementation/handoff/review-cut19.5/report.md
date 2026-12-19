# Review of step CUT-19.5 (`MIRCuts.substituteContinuous`, `ContinuousSubstitution`, `mirVubTightness`)

The row's review: one Opus 5.5 · high agent, read-only, on frozen copies of `refs/steps/CUT-19.5`
(`brief.md` and `step.diff` beside this file). 2026-12-18; 104,907 tokens, 10 tool calls,
3.8 minutes. The agent returned its report as its final message; the session saved it here,
unchanged below. The session's grading of each finding, and what was done, follows it.

## The reviewer's report

Review of CUT-19.5 (`substituteContinuous`, `ContinuousSubstitution`, `vubTightness`, `mirVubTightness`, tests `CUT-19.5`). I read the frozen files under review/19.5/after, the diff, §6.10 (spec lines 1831 to 1872) and C1 to C4 and S1 of MIRSubstitution.lean. I built nothing and ran no Swift. The arithmetic is in Python under /private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/scratch/ (chk.py plus inline probes).

I found no critical or high defect. In exact arithmetic the code does what the row says.

FINDINGS (most severe first)

1. LOW, a hand-off to CUT-20.6. Rounding error is relative to the summands, not to the result. MIRCuts.swift, the `rhs -= a * lower/upper` lines and the integer merge loop.
   - What happens: claim 5 holds (every product and sum is to nearest). But the error of the returned `rhs` and of a merged integer coefficient is about ulp(max |summand|), not ulp(result). The struct does not record how large the summands were.
   - Merge example (Python): own coefficient 1, then gains 1e16 and −1e16 through one binary, summed in the documented order: `(1+1e16)+(-1e16)` = 0.0. The term is then dropped as "exactly 0", although the exact coefficient is 1. With own −1, the stored row lacks the −y term, so it is stronger than the base by up to 1 at y = 1.
   - rhs example: a = 0.1, xl = 1e7+1, b = fl(0.1·xl). The computed rhs′ is 0; the exact one is 1355443/2^55 ≈ 3.8e-11. At xl ≈ 1e9 the error reaches ulp(1e8)/2 ≈ 7.5e-9. That is already above a Gomory-style relaxation of 1e-9·(1+|rhs|) when the final rhs is small. This happens when the continuous terms are dropped in step 2 and so do not come back in step 5.
   - Consequence: if CUT-20.6 copies the Gomory rule (relaxation relative to the cut's own rhs), the error from this step is not covered. CUT-20.6 should scale its relaxation by Σ|a_j·bound_j| and by the gains, which it can recompute from base, vubs and lp.
   - I found no defect of this step against its row.

2. LOW, a doc claim the code does not meet. Constants.swift, `mirVubTightness`.
   - The entry gives its purpose as keeping the substitution "for the columns that sit on their variable bound up to the feasibility tolerance of the LP solve". An absolute 1e-6 on |u·y* − x*| does not do that in two cases:
     a) A tolerance τ on the vub row a_x·x + a_y·y ≤ 0 is τ/|a_x| on x. For the row 0.01x − y ≤ 0 (u = 100), 1e-6 on the row is 1e-4 on x (Python: 1e-6/0.01 = 9.999999999999999e-05).
     b) For u·y* above about 8.6e9, ulp(u·y*) is above 1e-6 (ulp(1e10) = 1.9e-6, ulp(1e11) = 1.5e-5). A point exactly on its bound can then miss the test through rounding alone.
   - This costs strength, not validity, and the row asks for exactly this test. The entry's reason, which the entry itself calls an inference, is the part that is false. It should say that the test is absolute in x and why.

3. LOW, test gap. The tightness boundary `<=` is untested.
   - Surviving mutant: in `substituteContinuous`, `... - x[j]) <= vubTightness` changed to `... - x[j]) < vubTightness`.
   - The tests use only 5e-7, 2e-6 and 0. A point that hits the boundary exactly is easy to build: y* = 0, v* = −1e-6 gives `abs(8*0.0 - (-1e-6)) == 1e-6` → True (Python). Expected `.variableUpperBound`; the mutant gives `.lowerBound`.
   - Do not use 4 − 1e-6 for this: it gives 1.000000000139778e-06, which is not tight.

4. LOW, test gap. The documented summation order is untested.
   - Surviving mutants: in the sort closure, `return second.gained` → `return first.gained` (gains before the own coefficient); or `return $0 < $1` → `return $0 > $1` (gains in reverse base order).
   - Every merge in the tests has two summands, and a two-term float sum does not depend on order.
   - A test that kills both: own 1, gains 1e16 then −1e16. The documented order gives 0, so the column is not stored. Gains first gives 1.

5. LOW, docs that say more than the code does.
   a) `ContinuousSubstitution.integerColumns` says "those of the base, and the binary of every variable upper bound used". A column whose sum is exactly 0 is left out; the test `own` returns `integerColumns: []` although y's bound is used.
   b) `continuousTerms` says "One term per continuous column of the base". A term with coefficient exactly 0 is skipped (`if a == 0 { continue }`). `MIRBase` promises no zeros but does not check it, and the brief notes that hand-built bases can hold anything.
   c) The function doc says "nil also where the right-hand side or a gained coefficient is not finite". The guard is on the sum, so an own integer coefficient that is not finite also gives nil, and so does a continuous coefficient that is not finite (through rhs or a gain; ±inf·bound gives ±inf or NaN). The code is right; the doc says less than it does.

6. LOW, an unstated consistency condition between `integer:` and `vubs`.
   - Nothing ties the flags handed in to the mask that `variableUpperBounds` used.
   - If the flags call a vub's binary continuous and the base holds that binary, the binary comes out twice: as a continuous term (measured from 0 or 1) and in `integerColumns` (its gain).
   - If the flags call a vub's x integer, the bound is silently ignored.
   - Both rows are still the base in exact arithmetic. Validity is kept because the binary really is integer in `lp`. It is worth a precondition line ("integer flags agree with lp.integerMask() on every column of vubs") or an assert.

7. LOW, a precondition not enforced. "Its columns are columns of `lp`" is not checked.
   - A base column j with lp.n ≤ j < x.count, with `isInteger` handed in longer than lp.n and true at j, passes without a trap. It comes out as an integer column that is not a column of lp.
   - Every other out-of-range case traps on an array index (`lp.xl[j]`, `isInteger[j]`) rather than with the precondition's message.
   - A healthy caller (mirBases) never trips either case.

CHECKED AND FOUND SOUND

- Identities. A Fraction replica of the algorithm (chk.py) over a model with all four kinds: two vubs through one binary, a finite box, a [−4, 6] column, and one column with a lower bound only. 2000 random rows × 5 random evaluation points each, checking base slack against substituted slack: 0 mismatches. This is S1, plus C1 (t = x − l, coefficient a, rhs −= a·l), C2 (t = u − x, coefficient −a, rhs −= a·u) and C3 (y gains a·U, t gets −a, rhs unchanged).
- t ≥ 0 wherever the bound it is measured from holds (second halves of C1 to C3). C4 covers u rounded upward.
- Tightness: absolute, as the row says.
  - NaN in x* or y*: the test is false and falls through. Then `x - lower <= upper - x` is false for NaN, so the upper bound is taken if finite, else the lower one, else nil. Every outcome is valid.
  - u·y* overflowing to inf: not tight.
  - Using the vub at x* = 0, y* = 0 loses nothing for validity: the inequality is the same either way, and only the τ/|a_x| exposure already handed to CUT-20 depends on the choice.
- Nearer bound:
  - A tie goes to the lower bound; a fixed column goes to the lower bound.
  - A point outside its bounds still picks one bound, which is valid.
  - With one bound infinite, the finite one is taken.
  - A NaN bound counts as no bound (`isFinite`).
  - A free column gives nil.
  - Replacing `lower.isFinite` with `!lower.isNaN` is an equivalent mutant: the −inf branch always ends in a non-finite rhs, hence nil.
- Merge:
  - The comparator is a total order (column, then own before gained, then index), so the sort's stability is not needed.
  - Output is strictly ascending; the unsorted-order mutant is killed by the `variable` case ([5, 4, 5] against [4, 5]).
  - A binary the base does not hold is added; two columns through one binary are summed; an exact 0 is dropped (killed by `own`, where −3 + 1·3 = 0 is exact because u = quotientUpward(3, 1) = 3).
  - Overflow (inf, or inf − inf = NaN) gives nil.
- Non-finite rhs gives nil.
- Preconditions: the same house convention as GomoryCuts (`scaling == nil`). A healthy caller using mirBases and variableUpperBounds of the same unscaled lp cannot trip them.
- Mutants killed by the tests: tightness dropped (`loose`); tightness made relative (the 4 ± 2e-6 cases); vub priority swapped (0, 0); `<` for `<=` in the nearer-bound rule (tie at 5 and the fixed column); the gain's sign (`variable`, expects 3); rhs not updated for the lower or upper kind (8, −2); the zero sum kept (`own`); flags ignored (`flagged`).
- The row's done-when is met: one hand-built row per kind, coefficients and rhs to 1e-12, and the free column gives nil.
- `vubTightness` equals `mirVubTightness` = 1e-6 and is used exactly as `abs(u·y* − x*) ≤ 1e-6`.

NOT CHECKED

- I did not build or run anything. That the tests pass is taken from the build of the step, not established by me.
- I did not recompile or check the Lean file beyond reading C1 to C4 and S1.
- Whether CUT-20.6's relaxation will actually cover finding 1: CUT-20 is not built. My finding 1 examples show the size of the error, not a wrong cut.
- I did not read CompiledLP's guarantees about NaN bounds, or the test helper `denseMIP` beyond its use here.

## The session's grading, and what was done (2026-12-18)

Nothing critical or high, by the reviewer and by me; no fix cycle, and no code line changed.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | low, a hand-off | low in this step, **medium for CUT-20.6** | settled here, **handed to CUT-20.6** | The doc of `substituteContinuous` now says how large the rounding is (of the size of the summands, and that the row does not say how large they were). `theRoundingOfASubstitutedRowIsOfTheSizeOfItsSummands` pins both of the reviewer's examples, redone in exact fractions: a coefficient whose gains cancel comes to 0 and the binary is left out where the exact coefficient is −1; a side that is exactly 1355443/2⁵⁵ comes to 0. What the relaxation of CUT-20.6 has to be scaled by goes into its notes; a relaxation relative to the cut's own right-hand side, as a Gomory cut's, does not cover it. |
| 2 | low | low, a sentence; **an open choice** | settled (the sentence) | The registry entry of `mirVubTightness` gave a reason that is false; it now says what the number does and where it is not the solve's tolerance. `theTightnessIsAbsoluteInTheColumnsOwnUnit` pins the two cases (a row missed by 1e-6 with a coefficient of 0.01; a column one double below a bound of 2³⁴). The test itself is the row's ("tight at x*", 1e-6, absolute). A scaled tolerance is the other reading; it costs or gains strength, never validity. For the owner, told once. |
| 3 | low | low, a gap | settled | `aColumnExactlyAtTheTightnessIsTight`. |
| 4 | low | low, a gap | settled | `aBinaryIsSummedOwnFirstThenItsGainsInTheOrderOfTheBase`: own 1, gains 1e16 and −(1e16 − 2); the three orders give 2, 4 and 3. (The reviewer's proposed gains, 1e16 and −1e16, give 0 in both of two orders and tell only one mutant.) |
| 5 | low | low, sentences | settled | The three sentences corrected; `zeroTermsAreSkippedAndWhatIsNotFiniteGivesNoForm` covers what they now say (no older test ran the two guards on finite numbers). |
| 6 | low | low, a sentence | settled | The condition is now in the doc of the `integer:` parameter; `aBinaryFlaggedContinuousComesOutTwice` pins what happens when it is not kept. No assert was added. |
| 7 | low | low | **open** | A base column outside the problem is not refused where the point and the flags are longer than the problem. Failing exit test `MIRCutReviewFindingTests.aBaseColumnOutsideTheProblemStopsTheProcess`. |

Recorded in the journal as 7 findings, 6 fixed.

**The gaps, measured.** `redgreen-cut19/cut19.5-mutants.txt` (table `cut19.5-mutants.json`): 8
changes to `MIRCuts.swift`. With 7 of them the tests as they were before the review pass and a
new test fails; the eighth (a tightness relative to the size of `u·y`) fails an older test too.

**After the review.** `redgreen-cut19/cut19.5-after-review.log`: `MIRCutTests` 46 of 46;
`MIRCutReviewFindingTests` 8 tests failing on purpose, 8 issues.

## Added on 2026-12-18, after the closing review of the group

Finding 1 was settled here as a fact handed to CUT-20.6: "the rounding of a substituted row is
of the size of its summands". The closing review of the group (`../review-cut19/report.md`,
finding 1) showed what that rounding does where the bounds are large: the row stored can be
stronger than its base. It was repaired there: the sums are held to second order and stored on
the side on which the row stays implied by the base. So the fact is no longer so, CUT-20.6 owes
the substitution no relaxation of its own, and two tests named above are replaced:
`aBinaryIsSummedOwnFirstThenItsGainsInTheOrderOfTheBase` by
`theCoefficientOfABinaryIsTheExactSumWhereThatIsADouble`, and
`theRoundingOfASubstitutedRowIsOfTheSizeOfItsSummands` by `aSideThatCancelsKeepsWhatIsLeft`.
`MIRCutTests` is 64 tests at the group's close, not the 46 of this report. The second fact
handed on, the absolute tightness, stands.
