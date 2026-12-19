# Review of step CUT-09.5 (Opus 5.5 · high, 2026-12-12; 186,828 tokens, 49 tool calls, 22.1 minutes)

The reviewer's report, as it came back.

REVIEW OF CUT-09.5 (`coverCuts`, `KnapsackCoverCuts.minViolation`, `BranchAndBoundConstants.coverMinViolation`)

VERDICT
The round does what the row says. It takes every row and both sides, runs steps 1 to 4, keeps a cut when the violation is above 1e-6 and `clean` accepts it, returns the cuts in a fixed order, and gives the same array on a second call. My own pipeline matched `coverCuts` bit for bit in all 1005 runs, and exact rational checking found 0 violations in 1605 point checks. The serious finding is not in the code of the loop: the cuts are valid only in exact arithmetic. On data that is not exact in decimal, a cut can remove a 0/1 point that `IntegerEnumeration.feasiblePoints` and `CompiledLP.maxViolation` both call feasible, in one case the problem's only feasible point. Beyond that: a real loss of cuts on wide rows from the extension (the author's G, now measured), one test gap (a boundary mutant survives), and the constant, which is correctly entered but never decides at the default settings.

FINDINGS (most severe first)

1. Critical under the package's own idea of a feasible point (the cuts are valid in exact arithmetic) · specification/code (rooted in `knapsackRow`, CUT-08; seen through this step).
   - What: a cover cut can remove a 0/1 point that the package's own checks accept.
     - The knapsack row is built from the exact data with no feasibility tolerance.
     - A point that misses a row by about 1e-16 is accepted by the brief's oracle (`IntegerEnumeration.feasiblePoints`, tolerance 1e-9 relative) and by `CompiledLP.maxViolation`.
     - A cover cut can violate such a point by a whole unit, so no tolerance on the cut helps.
   - Instance 352 of my generator (seed 0x9595), five binaries x0 to x4, two equality rows (rl = ru):
     - Row 0: 2.3333333333333335·x0 − 5·x1 + 3·x2 + 0.6666666666666666·x3 + 3.3333333333333335·x4 = 8.666666666666668.
     - Row 1: −7·x0 + 8·x1 + 3.3333333333333335·x2 + 13·x3 + 6·x4 = 2.3333333333333335.
     - `feasiblePoints` = [(1,0,1,0,1)] only, and `lp.maxViolation(at: [1,0,1,0,1])` = (0, 0).
     - At the LP optimum `coverCuts` returns x0 − x1 + x2 + x3 + x4 ≥ 4. It comes from the lower side of row 0: the cover is {x̄3}, whose weight 0.6666666666666666 exceeds the exact capacity of about 0.66666666666666574; the extension holds the other four items.
     - At (1,0,1,0,1) the cut is violated by 1.
     - Exactly, row 0's activity there is 8.66666666666666696, below rl = 8.66666666666666785 by 8.9e-16. So the cut is exactly valid, yet it removes the only point the package calls feasible: a search using it would report "infeasible".
     - Instance 56 shows the same pattern.
   - Smallest model:
     - Row (2/3)·x + 2·y ≥ 2.0000000000000004 (that is 2 + 2⁻⁵¹), x and y binary, minimise 10x + y.
     - `Simplex(.dual, presolve: false)` gives x* = (0, 1.0000000000000002).
     - `coverCuts(minEfficacy: 1e-5)` gives x + y ≥ 2, violation about 1.
     - `feasiblePoints` = [(0,1), (1,1)]; (0,1) violates the cut by 1, and `maxViolation` there is 4.4e-16.
     - Here the LP optimum is integral to within 2.2e-16 and is still cut off.
   - Test: expect every cut to hold, to 1e-7, at every point of `feasiblePoints`, on this model. It fails now.
   - How I know: ran it (scratch tests `Review95Tests` and `Review95MinimalTests` in the package copy). The exact check of the same instances (Python, Fractions) finds 0 violations, so the cause is the tolerance gap, not a cut that is false.
   - Consequence: CUT-09.6's done-when ("holds to 1e-7 at every point of feasiblePoints") will be red on data that is not exact in decimal.
   - Fix lies outside this step: give the capacity the row's feasibility tolerance in `knapsackRow`. Neither §6.6 nor §6.7 says anything about tolerance for cover cuts. The Gomory relaxation of 1e-9 cannot help a cut violated by a whole unit.

2. High · specification (the author's G, measured, graded here).
   - What: the extension pushes cuts over §6.7's limit of max(100, n/2) terms, and `clean` then rejects them without a trace.
   - Measured on 90 LP optima of wide random knapsacks (n = 150, 300, 600; capacity 0.2, 0.5 or 0.8 of the total weight; 10 each):
     - 12 kept a cut.
     - 66 were rejected for their number of terms:
       - in 51 the minimal cover alone is over the limit, which the specification asks for;
       - in 15 the extension alone is the cause: the cover's own cut would pass `clean`.
   - Smallest model: 200 binaries, Σx ≤ 2.5, x = (1, 1, 0.5, 0, …, 0).
     - Cover {0, 1, 2}; the extension adds all 197 others, giving 200 terms > 100, so the result is [].
     - The cover alone gives x0 + x1 + x2 ≤ 2, which `clean` accepts with efficacy 0.2887.
   - The proof allows cutting the extension short: `V2_extension` holds for any sublist X of the heavy items, with the rest moved to R. §6.6 step 2 ("Add every column with a_j ≥ max over C") forbids it by its letter, so the specification needs an amendment, for example heaviest first up to the limit, or no extension when it would go over.

3. Medium · test gap.
   - Mutant M1 (`violation > minViolation` changed to `>=`) survives all 269 tests.
   - Smallest test that kills it (ran it; it kills M1): `coverLP([[3, 4]], ru: [3.5])` at x = (0, 1e-6), `minEfficacy: 0`.
     - Expected: `[]`. The cut is −y ≥ −0.0 and its violation is exactly 1e-6.
     - At x = (0, (1e-6).nextUp): exactly 1 cut.

4. Low · specification/registry.
   - The author's D holds: at the default `minEfficacy` (1e-5) the constant never decides. A cover cut's norm is at least 1, so efficacy ≥ 1e-5 implies violation ≥ 1e-5 > 1e-6.
   - Proved in core Lean: `work/D.lean`, `D_violation_from_efficacy` and `D_defaults`, compiled with exit 0.
   - What follows for §6.6: its "violated by more than 1e-6" acts only when `minEfficacy` is below about 1e-6. The registry's "Protects:" line describes a protection that never happens at the defaults.
   - The specification should say the 1e-6 test is subsumed when `minEfficacy` ≥ 1e-6, or drop it.

5. Low · cost.
   - All the work of a side is done before the term limit is checked. A dense row (for example a cardinality row over 1M columns) builds, sorts (`Cut.init`) and copies (`clean`'s copy-on-write) a cut of a million terms, only for it to be rejected.
   - The minimal cover's size, plus the extension, is known before the `Cut` is built.

6. Low · wording.
   - The doc's "Validity. Each cut holds at every point that satisfies its row…" is true only in exact arithmetic (see finding 1); it should say so.
   - The registry header still says "These are the ones DEF-14.4 and DEF-14.5 found".
   - A cut with right-hand side 0 is stored with lower = −0.0. Harmless.

7. Low · preconditions.
   - `x.count != lp.n`, bounds shorter than n, and `lp.scaling != nil` each trap through a `precondition`. All three are documented.
   - I grade these low, not medium like `gomoryCuts`' malformed basis: these are structural arguments of the caller (the solver's primal always has n entries), `gomoryCuts` has the same three, and none of them is numerical output.
   - A NaN in the point gives no cut and no trap (tested).

ANSWERS

1. End to end, by my own check.
   - Generator: 600 problems with 3 to 8 columns and 1 to 4 rows.
     - Columns: binaries, general integers, continuous columns with finite or infinite bounds.
     - Coefficients of both signs, including 0.1, 0.7, 1/3, 10/3 and random doubles.
     - Row types: ≤, ≥, ranged and equality.
   - 565 had an optimal LP. Each was also run at a node with about 40% of its binaries fixed, using the node's LP optimum and its bounds handed in. In all, 1005 runs and 419 cuts.
   - Exact check (Fractions; points relaxed per row for the continuous columns, a superset of the feasible set): 1161 points, 1605 point checks, 0 violations, at tolerance 0.
   - Swift check against `IntegerEnumeration.feasiblePoints` (220 pure-integer runs): 533 point checks, 2 violations, both of size 1, both finding 1.

2. The contract.
   - Of 251 fractional root optima, 164 got at least one cut.
   - Of 5030 sides:
     - 1244 have an infinite side;
     - 2680 have a finite side but give no knapsack row (causes inside CUT-08, not broken down);
     - 1106 give a knapsack row; 3 of these have no cover certified;
     - 1103 covers. `minimalCover` gave `nil` 0 times and `coverCut` refused 0 times, so all 1103 gave a cut;
     - 683 cuts were violated by 1e-6 or less;
     - `clean` rejected 1, for efficacy, none for terms;
     - 419 kept.
   - Order (rows, upper side first) and a second call bit-identical: confirmed in all 1005 runs.
   - The row's own test: the comment's derivation is right. Value per weight is 2, 1.75 and 1, so x* = (1, 1, 0.2); the test requires this from the solver; the cut is −y − z ≥ −1, violation 0.2, efficacy 0.2/√2.
   - The test states more than the done-when asks: the exact cut, not just "some cut violated".

3. The constant.
   - Entered as its neighbours are: named user, what it is, a "Protects:" line marked as an inference, value 1e-6.
   - `Scripts/lint.sh` exits 1 only on lines that were already there (C3 and C6 in `UnscaledResolveTests.swift`, C3 in `Sparse.swift`), nothing on `Constants.swift`.
   - D holds and is now proved (finding 4).

4. `clean` on a cover cut.
   - It never changes one: coefficients are ±1, so none is below the floor, and `.knapsackCover` gets no relaxation. Measured 0 changes in 419 kept cuts.
   - The term limit: finding 2.

5. Preconditions and cost.
   - Traps: finding 7.
   - Cost of one call on 1M columns and 100k rows:
     - the integer flags once (1M Bools);
     - with bounds given, two prefix copies of n doubles (about 16 MB); with none, no copy;
     - each finite side reads its row once (ranged and equality rows twice);
     - per side with a knapsack row, about 15 to 18 arrays of the row's or the cover's length, plus a sort of the items and one of the cut's columns.
   - About O(nnz·log L) in all, as the doc says, apart from finding 5.

MUTANTS (15 run, each restored; filter `ZTronLPBranchAndBoundTests.CutTests`)
- M1, `>` to `>=` on the violation: survives (finding 3).
- M2, compare with 0 instead of the constant: killed by `aCoverCutThePointDoesNotViolateIsNotReturned`.
- M3, lower side first: killed by `theCutsComeInTheOrderOfTheRowsUpperSideFirst` (order).
- M4, no lower side: killed by `aLowerSideGivesItsCut` and the order test.
- M5, last row skipped: killed by 6 tests.
- M6, uncleaned cut returned: killed by the efficacy expectations.
- M7, `clean` with `minEfficacy` 0: killed.
- M8, `clean` without the node bounds: survives; equivalent (no coefficient of a cover cut is below the floor, so the bounds are never read).
- M9, node bounds ignored: killed by `theBoundsOfANodeGiveTheCutsOfThatNode`.
- M10, no extension: killed by the order test.
- M11, the grown cover used instead of the minimal one: killed.
- M12, order reversed: killed.
- M13, constant × 10: killed.
- M14, integer flags `nil`: survives; equivalent (cost only).
- M15, at most one cut per row: killed.

DOCS AND PROOF
- No other false sentence found in the doc comments.
- The validity claim rests on `V8_chain` with K1 to K3 as a hypothesis. This is exact-arithmetic validity; nothing in the Lean files covers points that are feasible only to a tolerance (finding 1).
- The claim "clean does not change a cover cut" has no theorem behind it; it is plain from the code.

OTHER STEPS
- `knapsackRow` (CUT-08) is where finding 1's fix lies.
- CUT-09.6's done-when will fail on data that is not exact in decimal (finding 1).

NOT CHECKED
- The package's full test suite.
- The Lean files were not recompiled; only my own `D.lean` was compiled.
- The causes behind the 2680 sides without a knapsack row.
- Timing on a real problem of a million columns (the cost is reasoned, not measured).
- MIPLIB data.

FILES
Scratch tests (in the package copy, not delivered): /private/tmp/claude-501/s/496794050816/scratchpad/pkgr95/Tests/ZTronLPBranchAndBoundTests/ZZReview95Tests.swift
Everything else is in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.5/work/:
- exact.py
- tolcheck.py
- instances.jsonl
- mutate.py
- mutants.txt
- mut/ (the mutant logs)
- D.lean
- r95.log
- lint.log

