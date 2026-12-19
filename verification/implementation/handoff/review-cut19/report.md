# Closing review of group CUT-19 (the base inequality and bound substitution of the MIR cuts)

The row's review (CUT-19.6: "Fable 5.2 · xhigh, the whole group"): one fresh Fable 5.2 · xhigh
agent, read-only, on frozen copies of the group's files after step CUT-19.6 with the tests of the
five per-step reviews (`brief.md` and `group.diff` beside this file; the reviewer's arithmetic
scripts in `reviewer-scratch/`). 2026-12-18; 288,610 tokens, 26 tool calls, 19.5 minutes. The
agent returned its report as its final message; the session saved it here, unchanged below. The
session's grading of each finding, and what was done, follows it.

## The reviewer's report

CLOSING REVIEW OF GROUP CUT-19 (base inequality and bound substitution of the MIR cuts)

Read: the brief, the frozen after/ and before/ files, group.diff, MIRSubstitution.lean (statements), §6.10 and the rows CUT-19.1 to CUT-22.5 of the specification, the report of review-cut19.5 in full and the other four by search. Nothing was built or run in Swift. Arithmetic is in Python (fractions) under /private/tmp/claude-501/s/102467468737/scratchpad/review/group/scratch/ (chk1.py to chk5.py).

In exact arithmetic the code does what the six rows and the brief's claims 1 to 4 say. I found no crash, no hang, and no healthy row refused. The findings below are about rounding, the shape handed to CUT-20, strength, and tests.

FINDINGS

1. CRITICAL by the brief's scale, on extreme data only; known in kind (the hand-off "rounding is of the size of the summands"), new in three respects. MIRCuts.swift lines 431 and 434 (`rhs -= a * upper`, `rhs -= a * lower`).
   - Step 6 has the weakness too, and it reaches a whole unit of ⌊β⌋.
   - Input, in doubles: base `0.1·z + 0.1·x1 − 0.1·x2 ≤ 0.30000000000000004`; z integer in [0, 10]; x1 and x2 integer in [6e15, 6e15 + 10]; point (2.5, 6e15 + 1, 6e15 + 1), which satisfies the base.
   - Expected: b′ = 0.30000000000000004, because the two products cancel exactly. Actual: all three columns are shifted and the stored b′ is 0.25, since `b − 6e14` rounds to a multiple of 1/8.
   - By §6.10 step 3 with δ = 0.1: β = 2.5, f = 0.5 (tried), cut `z̄ + x̄1 − x̄2 ≤ 2`. Undone, that is `z + x1 − x2 ≤ 2`, violated at the point by 0.5.
   - The point (3, 6e15, 6e15) satisfies the base exactly (0.1·3 ≤ b in fractions) and is removed by the cut.
   - §6.7's relaxation of 1e-9·(1 + |rhs|) is 3e-9, and the cleaning changes nothing (coefficients 1, 1, −1).
   - How established: chk5.py replays lines 423 to 439 in doubles and checks the base in fractions.
   - Size: |stored b′ − exact b′| ≤ 2⁻⁵³·Σ_k(|P_k| + |r_k|), with P_k the products taken off and r_k the partial right-hand sides. It held on 20,000 random rows, with the error up to 0.96 of the bound (chk4.py).
   - A floor flip needs an error of at least 0.05·δ, so |a·bound|/δ of about 4.5e14, or 5.6e13 with δ/8. The smallest power of two for the bound in my search was 2⁴⁷ (b = 0.2, δ = 0.0125). Below that the cut's coefficients move by about (error/δ)/(1 − f)².
   - Judgment on the hand-off: I think it is a defect of this group rather than a requirement on CUT-20.
     - The error enters before the floor, so no relaxation of the finished cut relative to its own right-hand side can repair it. This is the case when shifted terms cancel on the way back.
     - The header sentence of `enum MIRCuts`, "The relaxation that pays for that rounding belongs to the cut (§6.10 step 5)", points at a step that as specified does not pay.
     - The repair is exact and cheap here: round `rhs` upward at each product and difference, and the gained coefficient of a binary downward (y ≥ 0). The stored row is then implied by the base in doubles and nothing has to be carried. The package already has `Tableau.productUpward`, `Tableau.sumUpward` and `KnapsackCoverCuts.sumDownward`; I did not verify their behaviour for negative operands. This weakens by the actual error and refuses nothing.

2. MEDIUM. `SubstitutedRow.IntegerTerm` (lines 87 to 99) does not carry the bound x̄ is measured from, so CUT-20 must repeat the outward rounding.
   - CUT-20 needs L or U twice: for x̄* (`divisors(_ r:at:)` and `bestMIRRow(_ r:at:)` take no `lp`), and for undoing onto structural columns in `mirCut`. The term has column, a′, complemented and `upper` = U − L only. The test helper `slack(of:at:lp:)` is already a second copy of the rule.
   - If CUT-20 follows §6.10's letter (`x_j = xu_j − x̄_j`) with the raw bound, the cut is wrong. Input: `2x ≤ 7`, x integer in [0.5, 3.5], point 3.4. Step 6 gives `−2x̄ ≤ −1` with U = 4 (this is the test's own case). δ = 2 gives `−x̄ ≤ −1`. Undone with U = 4: x ≤ 3, which keeps 1, 2, 3. Undone with xu = 3.5: x ≤ 2.5, which removes 3. (chk1.py (c).)
   - Suggested: a field `origin` (L or U) in the term.
   - Flipping one column the other way is possible from the row alone, by arithmetic: a′ → −a′, `complemented` toggled, rhs → rhs − a′·upper, x̄* → upper − x̄*. I checked both directions in exact arithmetic. `substituteIntegers` has no way to be asked for the other choice. Three things CUT-20 must know:
     a) A term with `upper == +∞` cannot be flipped, and "strictly between 0 and upper" is true for it at any x̄* > 0. One-bound columns far from their bound therefore come first in "largest x̄* first".
     b) `upper` is U − L to nearest. For L = −1, U = 2⁵³ it is 2⁵³ where the range is 2⁵³ + 1, so a flipped x̄ is −1 at x = U (chk1.py (b)). For L = −1e308, U = 1e308 it is +∞ though both bounds are finite; the doc says +∞ means "no bound on the other side".
     c) On crossed bounds `upper` is negative (xl = 5, xu = 2 gives −3). When they cross by less than 1, the crossing disappears (xl = 2.6, xu = 2.4 gives L = 2, U = 3, upper = 1). Both are valid, since the model has no point; neither is documented.
   - The flip adds one more rounding of rhs (see finding 1).

3. LOW (strength; my judgment on departure 1). The outward rounding is valid, but it gives away a whole unit on a bound that is a hair outside an integer.
   - Validity confirmed. `rounded(.down)` and `rounded(.up)` are exact and the identity from 2⁵² on. I3 and I4 say what the doc cites them for. x̄ is an integer that is at least 0 at every integer point within less than 1 of the bound.
   - What is lost: xl = 2.9999999999 gives L = 2 and xu = 3.0000000001 gives U = 4. The doc's sentence "on integer bounds, which is what an integer column has but for dirt, that changes nothing" covers only dirt on the tight side.
   - Measured (chk3.py, exact): `3·x1 + 2·x2 ≤ 12.5`, x1 integer in [2.9999999999, 10], x2 integer in [0, 10], point (3, 1.75).
     - L = 2: the best cut over §6.10's divisors and all four complement patterns is `3·x1 + 2·x2 ≤ 12`, efficacy 0.139.
     - L = 3: it is `x1 + x2 ≤ 4`, efficacy 0.530.
     - Both are valid. With L = 2, x1 at its bound also counts as "strictly between its bounds".
   - The package reads such a bound the other way everywhere else:
     - `Propagation.roundedInward`: ceil(bound − tolerance), "a bound within tolerance of an integer is that integer".
     - `PresolveWorkspace.normalizeBounds`: rule 6.
     - The oracle's own `integerBox`, and the comment at Enumeration.swift line 21: "a bound written as 2.9999999999 means 3".
   - `I6_inward_rounding_loses` refutes only inward rounding without a tolerance. L = ⌈xl − τ⌉ and U = ⌊xu + τ⌋ with τ below 0.5 keep x̄ ≥ 0 at every integer point within τ of the bound, agree with the oracle's list for τ ≥ 1e-9, and give 3 for 2.9999999999 and for 3.0000000001.
   - A middle way: snap within τ, and round outward only on a genuinely fractional bound, so that an LP point at 0.5 keeps x̄* ≥ 0.
   - This is an open choice for the owner. If the separator only ever sees bounds after rule 6, the departure is the identity; I did not trace that.

4. LOW. A continuous column flagged integer is not refused anywhere, and the header of `SubstitutedRow` claims "every x̄_j an integer" without the condition.
   - `substituteIntegers` takes whatever `row.integerColumns` holds. The doc of `integer:` in `substituteContinuous` asks for agreement only "on the columns of `vubs`".
   - `aBinaryFlaggedContinuousComesOutTwice` pins the unsafe case: column 2, continuous in [0, 20], comes out as an integer column.
   - Consequence in CUT-20, by hand: `0.5v + 3z ≤ 10.2` with v flagged integer and δ = 0.5 gives β = 20.4 and the cut `v + 6z ≤ 20`. That removes (v, z) = (14.4, 1), a point of the base.
   - This is a caller's mistake; the precondition is missing from both docs. A check against `lp.integerMask()` in step 6 costs O(n).
   - This is not review 19.5's finding 6, which covered the safe direction and the columns of `vubs`.

5. LOW. Test gaps in step 6. Each change below to after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift survives all three test files, by reading.
   a) Line 429, `x[j]` → `x[p]` (the point read by position, not by column). Every hand-built test of step 6 has its integer columns at positions equal to their indices, or a one-bound column whose rule does not read the point. The slack test holds for any choice.
   b) Line 429, `upper - x[j] < x[j] - lower` → `lp.xu[j] - x[j] < x[j] - lp.xl[j]` (nearness from the raw bounds, which is §6.10's letter). The two differ for x in [0, 3.5] at 1.9: the code shifts, the mutant complements (chk1.py (e)). No test has such a point.
   c) Line 440, `continuousTerms: row.continuousTerms` → reversed, or with the coefficient of every `.variableUpperBound` term negated. Claim 4 ("pass through unchanged") is held by the slack test alone, which ignores order and multiplies every such coefficient by exactly 0 (finding 6). No hand-built test of step 6 has a continuous column.
   d) Line 425, `if a == 0 { continue }` deleted. No test hands step 6 a zero coefficient, because `substituteContinuous` never emits one. The doc does not say a zero term is skipped, nor that a free integer column with coefficient 0 does not disqualify.
   e) Line 439, `guard rhs.isFinite` deleted. No test overflows a product in step 6. For example, `1e300·x ≤ 1e308` with x in [−1e10, 0] at −1e10 gives rhs +∞.
   f) Line 428, `let range = upper - lower` without the two `isFinite` tests; and line 429 without `!lower.isFinite ||`. Both differ only for a NaN bound, a bound infinite the wrong way, or an infinite point. "A bound that is infinite or a NaN is no bound" has no test in step 6 on the NaN half.
   g) Lines 418 and 419 deleted (the two preconditions): no exit test. The same holds for lines 309 to 313 of `substituteContinuous`. The sentence in the doc of `mirBases`, "The substitutions refuse one (their precondition), so no rounded row comes of it", rests on them.
   - Not a gap: `.rounded(.down)` → `.towardZero` on line 427 is very probably killed by the random sample (about 8 columns with a negative non-integer lower bound expected). The hand-built test has positive bounds only. I did not replay the generator.

6. LOW. `substitutionPreservesTheSlack` (MIRCutTests.swift lines 928 to 977) compares the slacks only at the point the substitution was made for.
   - There every variable-bound term has t exactly 0. In `substitutionCase`, kind 3: `point[j] = u * point[binary]` in the tight case, and the bound read from the row `x − u·y ≤ 0` is u exactly, so `bound * y − x` is 0. In the other case the column is 0.7·u·y away and goes to its lower bound.
   - So the test fails on a wrong shift, complement, lower or upper bound, and on a wrong gain of the binary. It cannot fail on the coefficient of a variable-bound t. That coefficient is pinned for `substituteContinuous` by the hand tests of step 5 and for the pass through step 6 by nothing.
   - It cannot fail on which of the two integer substitutions is chosen (pinned by hand tests, except 5 a and 5 b), nor on an `upper` that is too large (pinned by hand tests).
   - The row's text says "also holds, at a second point within the bounds"; the test has one point. Evaluating at a second, independent point would close 5 c; the identity holds at every point, feasible or not.
   - In `aFractionalBoundOfAnIntegerColumnIsRoundedOutward`, the loop at lines 815 to 817 checks literals (`value − 0`, `4 − value`) and nothing from the function. It cannot fail whatever the source does.

7. LOW. Two hand-offs to CUT-20 cannot be met from what `variableUpperBounds` returns.
   - The table is `(binary, bound)` per column, as row CUT-19.4 has it. It holds neither the row nor a_x.
   - "x can be above u·y by τ/|a_x| … the cut has to carry that": CUT-20 cannot know |a_x| without scanning the rows again.
   - CUT-20's note wants `Cut.origin` filled "with the source rows and the multipliers". A cut that used a variable bound has that bound's row among its sources.
   - Not a defect of validity; it is something CUT-20 would have to redo.

8. LOW. Sentences that are false or say more than the code.
   - Doc of `substituteIntegers`: nothing on a zero coefficient (5 d) or on a NaN point (the comparison is false, so the column is shifted when both bounds are finite). "complemented … or the lower bound is infinite" needs "and the upper one finite", and "infinite" there includes NaN.
   - Doc of `IntegerTerm.upper`: see 2 b and 2 c.
   - `I5_fractional_bound` is one instance (n = 0, l = −1/2). The doc cites it for the general statement that x − xl is no integer.
   - Header of `SubstitutedRow`: it cites `C3_vub` for t ≥ 0, but the stored bound is the one rounded upward, for which `C4_vub_rounded` is the theorem.
   - Specification, §6.10 last paragraph: "Validity is tested by `IntegerEnumeration.mixedOptimum`: … the largest violation …". That is `worstCutViolation`.
   - Row CUT-19.6: "when x* is nearer to `xl`, else `x = xu − x̄`" complements on a tie; §6.10 and the code shift. That is a third small departure from the row's letter; the nearness measured from L and U rather than xl and xu is a fourth (5 b).
   - On departure 2 I read as you do. §6.10's own rule gives the same result: the infinite side is never the nearer one. Only the row's "`nil` on an infinite bound" is loose.

ANSWERS, CHECKED AND FOUND SOUND

- Step 6, the rule: as claim 1 states it, line by line. A tie shifts (tested). `upper` = U − L or +∞ (tested). Only a column with no finite bound gives `nil`, plus a right-hand side that is not finite.
- Non-finite inputs in step 6:
  - A coefficient that is infinite or a NaN always ends in `nil` (∞·0 is NaN, the rest is ±∞ or NaN, and nothing restores a finite rhs).
  - NaN bounds: xl NaN and xu finite complements from U with upper +∞; the mirror case shifts; both NaN gives `nil`.
  - A point at +∞ complements, at −∞ shifts.
  - No input traps except a column outside the problem, which always stops on `lp.xl[j]`. That is not the silent pass of review 19.5's finding 7.
- The Lean statements say what the comments cite them for, except the two notes in finding 8: B1, B2, V1 to V4, V6, C1 to C4, I1 to I4, I6 to I8, S1 to S3, O1 to O3. S3's `hmerge` is the merge step 5 performs. I8 is the row's example.
- Validity end to end in exact arithmetic: the substituted row is the base, and x̄ ≥ 0 and t ≥ 0 hold at every exact point of the problem. At a solver's points: x̄ ≥ −1e-9 and within 1e-6 of an integer, t ≥ −1e-9 for simple bounds, and the known τ/|a_x| for a variable bound. Rounding enters only in rhs (finding 1) and in the coefficient of a binary that gained (at most 2⁻⁵³ times the sum of its summands and partial sums). Every other coefficient is exact.
- The variable bound's own row no longer cancels exactly because u is rounded upward. With 2-decimal data, 9,254 of 20,000 rows leave a coefficient on y of up to 2.8e-16 relative (chk2.py). It is harmless there: b′/δ is 0 or an integer, f = 0, not tried. Under CUT-21 it arises only for that row itself. CUT-20.3 may still want a floor on δ.
- The oracle: I found no new way for either function to call an invalid cut valid, beyond the three you list (nil for both outcomes, the solver's tolerance, an assignment lost whole).
  - The widened integer box only adds assignments.
  - `withObjective` flips for a maximization model and the function hands it −a, which is pinned by the test in both senses.
  - The odometer and its end are right.
  - With no integer column there is one LP.
  - Step 6's L never exceeds the lowest listed value.
- The fixed-charge example of CUT-20.6 comes out of the pieces by hand: `−x1 − x2 − x3 ≤ −5`, tight bounds, t dropped, y complemented gives `2ȳ1 + 2ȳ2 + 2ȳ3 ≤ 1`; δ = 2 gives Σy ≥ 3.
- `relaxed`, `mirRow`, the complementation pass and the undo of the continuous terms have what they need in `SubstitutedRow` (c′, kind with binary and bound, a′, b′, `upper`). The integer terms do not (finding 2).

NOT CHECKED

- Nothing was compiled or run; that the suites pass is taken from the brief. The Lean file was read, not recompiled.
- The random generator was not replayed, so statements about what the 100 cases contain are by reading and probability.
- Reviews 19.1 to 19.4 were searched for overlap, not read in full.
- Whether the lp the cut loop will pass has been through presolve rule 6 (finding 3 depends on it).
- What HiGHS does with non-integer bounds of integer columns (from memory it rounds inward with its feasibility tolerance in presolve; not looked up).
- `CompiledLP`'s own guarantees on NaN or crossed bounds.
- The efficacy and selection behaviour of CUT-20, which is not built: the cuts in findings 1 to 4 were worked by hand from §6.10 step 3.

## The session's grading, and what was done (2026-12-18)

One finding high by my grading (critical by the reviewer's, "on extreme data only"); repaired
in one fix cycle on an Opus 5.5 · max agent, after the proof and after the failing tests. Seven
medium or low: no code line changed for them.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | critical by the brief's scale, on extreme data only | **high** | **repaired** (1 cycle) | The two substitutions took each product off the side to nearest, so the row stored could be stronger than the base. Reproduced in exact fractions before anything was changed: the reviewer's row (`0.1·z + 0.1·x₁ − 0.1·x₂ ≤ 0.30000000000000004`, x₁ and x₂ integer in [6e15, 6e15 + 10]) came back with the side 0.25, and the point (3, 6e15, 6e15) holds in the base and not in the row stored. Where I differ on the grade: nothing calls the group yet, so no answer is wrong today, and a wrong floor needs products about 5.6e13 times the cut's divisor; but at ordinary big-M sizes the side was already off by more than the lane's relaxation of 1e-9 (a coefficient of 0.3 at an upper bound of 1e9: 1.1e-8), so CUT-20 would have built on it. See "The repair" below. |
| 2 | medium | medium | **open**; the sentences settled | An integer term does not hold the bound it is measured from. CUT-20 has to round outward again and, by §6.10's own letter (`xu − x̄`), would undo a complemented term from 3.5 where the term was measured from 4. The docs of `IntegerTerm` now say so and name the three edges of `upper`; `theUpperOfAnIntegerTermAtItsEdges` pins two of them (`+∞` on an overflow, below 0 on crossed bounds). Failing tests: `anIntegerTermCarriesTheBoundItIsMeasuredFrom`, and for (b) `theUpperOfAnIntegerTermIsNotBelowTheRange` (L = −1, U = 2⁵³: `upper` is 2⁵³, the range is 2⁵³ + 1). A stored value more in a type the row names: the owner's. |
| 3 | low, the owner's choice | low, **the owner's choice** | **open** | Outward rounding gives away a unit on a bound a hair outside an integer (2.9999999999 is read as 2), where the propagator, presolve rule 6 and the oracle's own `integerBox` read 3. Valid either way; the reviewer's measured efficacy is 0.139 against 0.530. HiGHS (`HighsTransformedLp.cpp`, read on 2026-12-18) takes integer bounds as integral and has no rounding of its own here. Failing test `aBoundAHairOutsideAnIntegerIsThatInteger`. Ways: (a) as built; (b) `⌈xl − τ⌉`, `⌊xu + τ⌋` with the package's integrality tolerance, which the Lean file's `I4` to `I6` do not cover as they stand; a switch between the two can be built on the owner's word. |
| 4 | low | low, a sentence | settled | A continuous column flagged integer is not refused. The docs of `SubstitutedRow` and of the `integer:` parameter now say whose condition it is; `aContinuousColumnFlaggedAsAnIntegerIsTakenAsOne` pins what happens. No trap was added: a check against `lp.integerMask()` would refuse an implied-integer column that a caller flags on purpose. |
| 5 | low, gaps | low, gaps | settled | (a) `thePointOfAnIntegerColumnIsReadByItsColumn`; (b) `theNearnessOfAnIntegerColumnIsMeasuredFromTheRoundedBounds`; (c) `theContinuousTermsPassThroughAsTheyAre`; (d) `aZeroTermOfAnIntegerColumnIsNoTerm`; (e) `aSideOfTheIntegerStepThatIsNotFiniteGivesNoRow`; (f) `aBoundOfAnIntegerColumnThatIsNoNumberIsNoBound`; (g) `thePreconditionsOfTheSubstitutionsStopTheProcess` (six exit tests). |
| 6 | low | low, two weak tests | settled | `substitutionPreservesTheSlack` now compares the two slacks at a second point too, away from the first (there a column on its variable bound is off it, so the coefficient of its distance is read); the loop of `aFractionalBoundOfAnIntegerColumnIsRoundedOutward` now reads the rows returned, not literals. The Built text of row CUT-19.6 said "at a second point within the bounds"; until this review there was one point. |
| 7 | low | low | **open** | `variableUpperBounds` returns the binary and the bound, as row CUT-19.4 has it, and neither the row it read nor the column's coefficient there; CUT-20 needs both (`Cut.origin`; the size of τ/|a_x|). Failing test `aVariableUpperBoundCarriesItsRowAndItsCoefficient`. |
| 8 | low, sentences | low, sentences | settled | The docs corrected in `MIRCuts.swift` (nearness from L and U; a NaN point shifts; a zero coefficient is no term; `I5_fractional_bound` is an instance). Two things are the owner's document and are told, not edited: §6.10's last paragraph names `mixedOptimum` where `worstCutViolation` is meant, and row CUT-19.6 complements on a tie by its letter where §6.10 and the code shift. |

Recorded in the journal as 8 findings, 5 fixed (1, 4, 5, 6, 8); 2, 3 and 7 are open.

### The repair of finding 1

- **The pick.** HiGHS holds the same right-hand side in its double-double type and converts
  once, to nearest (`HighsTransformedLp.cpp`, read on 2026-12-18). The package already has that
  accounting with a bound on what it loses (`Tableau.addProduct`, `Tableau.renormalized`,
  proved in `verification/lean/CutAccounting.lean`). The repair uses it and stores each number
  on the side on which the row stays implied by the base: the side upward, the coefficient of
  a binary that gained from a variable upper bound downward. Every other coefficient was
  already the base's or its negation, exactly.
- **Proof first.** Section W of `verification/lean/MIRSubstitution.lean`, 10 theorems
  (`W1_weaker_side` to `W8_cut_of_the_example`), by an Opus 5.5 · high agent (83,500 tokens, 1.3
  minutes), compiled by the session with the 4.36.0 binary: exit 0, 42 theorems in the file,
  axioms `propext`, `Classical.choice`, `Quot.sound` only
  (`redgreen-cut19/lean-MIRSubstitution-compile-W.txt`, brief `lean-brief-W.md`). Committed by
  explicit path as 71575ab2, on the owner's standing rule for Lean files.
- **Tests first.** Five tests, red before the repair with 9 issues
  (`redgreen-cut19/cut19-closing-finding1-red.log`). Two of them replace tests of review
  CUT-19.5 that pinned the old arithmetic (`aBinaryIsSummedOwnFirstThenItsGainsInTheOrderOfTheBase`,
  `theRoundingOfASubstitutedRowIsOfTheSizeOfItsSummands`): what those said is no longer so.
- **The cycle.** One Opus 5.5 · max agent in the scratch copy, on the session's design
  (`fix1-brief.md`, `fix1-report.md`, `fix1-MIRCuts.diff`): 223,474 tokens, 14.1 minutes; one
  file changed. Four of the five tests went green. The fifth was the session's and asked too
  much (the side or the next double); what holds is "never below the exact side", on all 200
  rows, with 192 exact and at most 4.4e-16 above on the others. Its upper clause was corrected
  to the bound the accounting gives; the clause that states the defect is as written. No second
  cycle.
- **Two tests more after it**: `theCoefficientOfABinaryIsTheGreatestDoubleNotAboveTheExactSum`
  and `coefficientsWhoseGainsCancelAreNotAboveTheirOwn` (200 rows: 193 exact, at most 8.9e-16
  below). The second was written because a mutant survived, below.
- **What it changes for a caller.** A side of −0.0 comes back as +0.0. A side that would have
  to step above the largest double gives `nil`. Where nothing rounds, every number is the one
  it was. Cost: per product one `Tableau.addProduct` (a multiplication, a fused multiply-add
  and about thirty additions).
- **What it does not cover.** The variable upper bound itself holds at exact points only
  (review CUT-19.4, finding 2): that is still CUT-20's to pay for.

**The gaps, measured.** `redgreen-cut19/cut19-closing-mutants.txt` (table
`cut19-closing-mutants.json`): 23 changes to `MIRCuts.swift`, 9 of the repair and 14 of findings
5 and 6. With 22 of them the tests as they were before the review pass and a new test fails. One
survived the first run, "a coefficient is stored without the error of the sum": no test had a
coefficient whose sum carries an error. `coefficientsWhoseGainsCancelAreNotAboveTheirOwn` was
written for it and the three coefficient mutants were run again: all three fail it.

**After the review.** `redgreen-cut19/cut19-closing-after-review.log`, in the checkout:
`MIRCutTests` 64 of 64; `MIRCutReviewFindingTests` 12 tests failing on purpose, 15 issues.
