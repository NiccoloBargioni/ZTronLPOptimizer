# Review of step CUT-19.3 (`MIRBase`, `MIRCuts.mirBases`)

The row's review: one Opus 5.5 · high agent, read-only, on frozen copies of `refs/steps/CUT-19.3`
(`brief.md` and `step.diff` beside this file). 2026-12-18; 89,029 tokens, 13 tool calls,
2.2 minutes. The agent returned its report as its final message; the session saved it here,
unchanged below. The session's grading of each finding, and what was done, follows it.

## The reviewer's report

Review of CUT-19.3 (MIRBase, MIRCuts.mirBases, and the CUT-19.3 section of MIRCutTests.swift). I reviewed the frozen copies under /private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/after/ only by reading them, and checked the arithmetic with python3 -I. I wrote nothing in the project. There are no critical or high findings: the code returns the row's sides exactly and in the stated order. The issues are a missing safety check that the sibling cut code has, a test gap behind a false test comment, and some doc wording.

FINDINGS (most severe first)

1. MEDIUM: no `lp.scaling == nil` precondition, unlike every sibling cut function.
   - Where: MIRCuts.swift, `mirBases(row:lp:)`, around lines 60–62 (the precondition only checks the row index).
   - What the siblings do: GomoryCuts.integerFlags, GomoryCuts.logicalIsInteger and KnapsackCoverCuts.knapsackRow (lines 319 and 750) all `precondition(lp.scaling == nil, …)`. Their reason: in a scaled copy, column j is x_j/s_j, which is not an integer where x_j is.
   - What happens here: `mirBases` accepts the scaled working copy silently. It returns bases over scaled columns, with coefficients that are a_ij·r_i·s_j rather than the problem's own.
   - Today this is harmless because nothing calls it. From CUT-20 on, rounding a base built on a scaled integer column gives a cut that can remove integer-feasible points. That is the critical class the brief names, and it would reach the user if the search ever passes the scaled copy.
   - Smallest case: row x + y ≤ 1.5, x integer in [0,1], column scale s_x = 2. The scaled column x' = x/2 takes the values 0 and 0.5, so treating x' as an integer column and rounding is unsound.
   - Established by reading the sibling code. I did not construct a CompiledLP with scaling.
   - Fix: add the same precondition and a "- Precondition: `lp.scaling == nil`" line in the doc. Test it with an exit test or a debug assertion check, as the siblings do (if they have one).

2. MEDIUM (test gap, plus a false test comment): the branch that skips zero entries is never run by any test.
   - Where: test file, `whatARowDoesNotGiveABaseFor`. The comment says "Row 0: 0·x + 3y ≤ 5 with the zero stored."
   - The zero is not stored. `SparseCSC.fromTriplets` (ZTronLPCore/Model/SparseCSC.swift, about lines 79–127) drops exact zeros: `if total != 0 { append }`. `denseMIP` (BranchAndBoundTests.swift line 19) filters with `where v != 0` before that. So no test matrix ever holds a stored 0 or −0.0. I checked that `0.0 + -0.0 != 0` is False, so a stored −0.0 is also dropped.
   - Surviving mutant: delete the line `if a == 0 { continue }` in MIRCuts.swift (inside the loop). All three tests still pass:
     - Row 0 of that test still yields columns [1], coefficients [3], rhs 5.
     - Rows 3 and 4 of `aRangedRowGivesTwoBases` have no stored zero either.
   - Brief claim 1 ("not exactly 0") and the type's "no coefficient is exactly 0" therefore have no test that fails when broken.
   - Fix: build the SparseCSC with the memberwise initializer, for example
     `SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [0, 3])`.
     Add one case with `-0.0` stored. Either let `CompiledLP` transpose it, or pass `transpose:`. Then correct the comment.

3. LOW: `isWellFormed` is never tested on its own, and its doc says less than the type promises.
   - Where: MIRCuts.swift, `isWellFormed`, around lines 22–25.
   - The doc: "The form the type promises: as many coefficients as columns, columns strictly ascending." The type's own doc (around line 11) also promises "no coefficient is exactly 0", so the check covers only part of the promise. The sentence is copied from Cut.isWellFormed, where Cut's form section does not list the zero rule.
   - Does the zero gap matter? Not for anything `mirBases` produces, since it filters zeros. For a base built by hand, a zero term would mean:
     - §6.10 step 4: |a′_j| = 0 becomes a divisor candidate, giving δ = 0 and β = ±∞ or NaN. The f-in-[0.05, 0.95] test then rejects it (NaN comparisons are false). That is wasted work, not a wrong cut.
     - §6.10 step 1: a zero term on a column with an infinite bound on the side needed disqualifies the whole row. That is a healthy row refused, but only for hand-built bases.
   - Recommendation: either add `&& !coefficients.contains(0)` (cheap, O(len)), or reword the doc to "the part of the form that can be checked in O(1) per term: …".
   - Surviving mutants, since the test only calls `isWellFormed` on `mirBases` output, which is always well-formed:
     - `var isWellFormed: Bool { true }`
     - dropping the `zip(…).allSatisfy` clause
     - dropping the count clause

     A single `#expect(!MIRBase(columns: [1, 0], coefficients: [1, 1], rhs: 0).isWellFormed)`, plus one with mismatched counts, kills them.

4. LOW (test gap): there is no test with `rl = +∞` or `ru = −∞`.
   - Surviving mutants:
     - `if lp.rl[i].isFinite` → `if lp.rl[i] > -.infinity` (NaN still fails, so test row 3 does not catch it)
     - `if lp.ru[i].isFinite` → `if lp.ru[i] < .infinity`
   - With such a mutant, rl = +∞ gives a base `Σ(−a)x ≤ −∞`: a non-finite rhs, which is a trap for the substitution and rounding steps.
   - The current code is right here: a side of +∞ or −∞ is "no side", and dropping it is a valid relaxation.
   - Fix: add rows with `rl = +inf, ru = 2` and `rl = 1, ru = -inf`, expecting one base each.

5. LOW (docs say more than the code does).
   a. The enum doc (lines about 29–35) says "Each function returns the inequality it was given in other variables, or nothing … the sums and products are to nearest, so a substituted row is the base up to rounding." Only `mirBases` exists. It is not given an inequality, it returns up to two, and it has no sums or products. The text describes CUT-19.5/19.6. Say "will" or move it to those steps.
   b. The MIRBase doc ("a base built by hand must keep it, because the substitutions read one term per column") also refers to code that does not exist yet. That is acceptable as intent, but it is not a fact about the current code.
   c. The "Assumes" sentence says aT is the transpose "as `CompiledLP` builds it". `CompiledLP.init` accepts a handed-in `transpose:` and does not check it. GomoryCuts words this exactly: "which `CompiledLP` builds itself unless it is handed one." Copy that wording.
   d. The Validity paragraph says "together they are the row". That is not true for the cases the code deliberately reduces: a NaN side gives one base, and an infinite or NaN entry gives none. Each reduction is a valid relaxation, so nothing is wrong, but the sentence should say "or a relaxation of it (a NaN side, a non-finite entry)".
   e. Nothing promises that a base's coefficients and rhs are finite. `mirBases` does establish it, and the later steps will rely on it. Worth one clause in MIRBase's Form section.

6. LOW (note, not a defect): `mirBases` does not check its output's form. The siblings `assert(isWellFormed)` in debug builds (Cut.swift lines 152 and 288). An `assert(bases.allSatisfy(\.isWellFormed))` before the return would catch a handed-in transpose with unsorted or duplicate columns in debug builds. Cost is O(row length).

CHECKED AND FOUND SOUND

- Exactness:
  - The coefficients are the stored values; `map { -$0 }` and `-lp.rl[i]` are exact negations.
  - `−0.0`: `a == 0` is true for −0.0, so it is skipped. rl = 0 gives rhs −0.0, which compares equal to 0.0 under Double `==`, so Equatable on MIRBase is not disturbed (checked in Python).
  - Evaluated in floating point in the same order, Σ(−a_j)x_j equals −Σa_jx_j exactly, because round-to-nearest commutes with negation. So B1/B2 hold for the bases in doubles, not only in rationals. Python: 0 mismatches in 100,000 random 5-term sums with magnitudes from 1e-8 to 1e11.
- Order: the upper side comes first. Mutants that swap the sides are killed by row 0 of `aRangedRowGivesTwoBases`. Terms are in ascending column order, since `transposed()` walks j ascending. Iterating in reverse is killed by the `[0, 1]` expectations.
- Mutants killed:
  - negating only the coefficients (rhs = rl): killed by row 0 (expects −1) and row 4 (expects 2)
  - negating only the side: killed by rows 0, 2 and 4
  - skipping a non-finite entry instead of returning `[]` (`continue`): killed by rows 1 and 2 of the second test
  - `guard !a.isNaN`: killed by row 1
  - `guard !a.isInfinite`: killed by row 2
  - `ru.isFinite` → `!ru.isNaN`: killed by the free row
  - the NaN-side handling: killed by row 3
- Non-finite entries: NaN reaches the guard (`NaN == 0` is false), and `fromTriplets` keeps a NaN (`0.0 + nan != 0` is true), so the test is real.
- "A row with an infinite or NaN entry gives no base": I agree that this is right. Reading the row without that entry would claim an inequality the row does not state, for example `y ≤ 5` from `∞·x + y ≤ 5`, which is invalid wherever x > 0. Returning nothing is always valid. No healthy row is refused: the MPS reader throws on a non-finite coefficient (MPSFormat.swift line 350), and `appendingRows` has a precondition against them (CompiledLP.swift line 362).
- A base without a term (0 ≤ rhs) is harmless for §6.10 as written:
  - Aggregation starts only from a row holding a fractional integer column, and only adds rows in which a continuous column appears, so it never picks an empty row.
  - Steps 1–4 on an empty base give no divisor candidates, hence no cut.
  - Such a base with rhs < 0 (e.g. 1 ≤ empty row) only says the model is infeasible. It is still valid, so it is not a trap, as long as CUT-20 does not divide by an empty candidate set.
- Lean: `B1_bases_hold` (rl ≤ S ≤ ru → S ≤ ru ∧ −S ≤ −rl) and `B2_bases_give_row` (the converse) say what the doc cites. The step Σ(−a)x = −Σax is not in the Lean file; it is trivial and holds exactly in floats as shown above.
- The tests' expected values match the rows. The property test (integer data, 200 draws) checks `rowHolds == basesHold` and the base count per kind of side, and requires both outcomes in the sample.
- Cost is O(row length), as stated. The precondition on the row index is right.

NOT CHECKED

- Whether the search will hand MIR the scaled or the unscaled copy: that is for CUT-21 onward, and it is the reason for finding 1.
- I did not run or compile anything, and did not run the mutants. Every surviving or killed mutant above is established by reading the tests against the code.
- The Lean file beyond the B theorems (V, C, I, S, O), and the open findings of CUT-19.1 and 19.2, which were out of scope.
- Whether the checkout's MIRCuts.swift still matches the frozen copy.

## The session's grading, and what was done (2026-12-18)

Nothing critical or high, by the reviewer and by me; no fix cycle, and no code line changed.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | medium | low | **open** | `mirBases` does not stop on a scaled copy. Where I differ: the reviewer could not see steps 5 and 6, whose two substitutions hold `precondition(lp.scaling == nil)`, and `variableUpperBounds` of step 4 holds it too; every way from a base to a rounded row passes one of them, so the unsound cut of the reviewer's example cannot be built. What is missing is the stop at the first function, where the mistake is made. The doc now says what happens. Failing exit test `MIRCutReviewFindingTests.theBasesOfAScaledProblemAreRefused`. |
| 2 | medium | medium, a gap and a false comment | settled | The row's test `whatARowDoesNotGiveABaseFor` now stores its zero (the matrix by its arrays) and says so; `aStoredNegativeZeroIsNoTerm` for −0.0 on both sides. |
| 3 | low | low | settled | `whatAWellFormedBaseIs`; the doc of `isWellFormed` now says which part of the form it checks. The check itself is unchanged (a zero coefficient is not looked for). |
| 4 | low | low, a gap | settled | `aSideThatIsInfiniteEitherWayIsNoSide`. |
| 5 | low | low, sentences | settled | (a) the enum's validity paragraph names what each function does; (c), (d), (e) corrected; (b) is intent, true at the group's end. |
| 6 | low, a note | low | **open** | No `assert` of the result's form. Failing exit test `aTransposeOutOfOrderStopsADebugBuild` (debug builds only). |

Recorded in the journal as 6 findings, 4 fixed.

**The gaps, measured.** `redgreen-cut19/cut19.3-mutants.txt` (table `cut19.3-mutants.json`): 6
changes to `MIRCuts.swift`. With each one the tests as they were before the review pass and a
new test fails (for the zero entry also the row's test, now that its zero is stored).

**After the review.** `redgreen-cut19/cut19.3-after-review.log`: `MIRCutTests` 26 of 26;
`MIRCutReviewFindingTests` 6 tests failing on purpose, 6 issues.
