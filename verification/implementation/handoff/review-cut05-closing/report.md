# Closing review of group CUT-05 (CUT-05.7 to CUT-05.16): the Gomory cut of a whole row

Reviewer: Fable 5.2 · xhigh, a fresh agent, with a package copy of its own that it could build,
run and mutate (167,092 tokens, 88 tool calls, 33.9 minutes). Brief: `BRIEF.md` beside this
file. The agent cannot write files outside its scratch folders: this is its final message,
saved by the session, with the session's part at the end. Its scripts are in `models/`:
`ClosingScratchTests.swift.txt` (the generator and the dump of problems, rows and cuts in bit
patterns), `ClosingScratchTests2.swift.txt` (instances A, B, B2, C and the netlib pass),
`check.py` (the check in exact fractions), `mutants.py` and `mutants.log` (66 mutants),
`analyze.py`, `analyze2.py`, `show.py`, `check-run1.txt`, `check-run2.txt`, `scratch-run2.log`.
The dumps themselves (250 MB) stayed in the session's scratch folder and are rebuilt by the
generator from the seeds 20261212 and 777.

## Verdict (the reviewer's)

For validity the group is done: no invalid cut in 2,405,642 exact evaluations, all 66 seam
mutants are killed by `CutTests`, and the five Lean files compile clean. For "a healthy input is
not refused" and "the cut is worth having" it is not done. Two things must be settled before
CUT-06: (1) the §6.7 rule of `Cut.clean` (the owner's open choice), which by the package's own
measurement costs 46 of 620 netlib cuts their whole violation and leaves 216 too dense, and (2)
the row of a free integer basic column, which today eliminates its own column from its own row
or is refused (finding 1, new, 65% of such rows lost on plain problems). Findings 3, 4 and 5 are
new, reachable and medium; they need red tests and can be decided with CUT-06/07. No finding is
critical.

## Findings (most severe first)

**1. high · the code** (between `row(ofBasicColumn:)`, `shifted.takesNoPart` and `eliminate`).
New; the open test on the docs of the shift grades one sentence of it "low, wording".
A basic integer column with no finite bound takes no part only when its entry is exactly an
integer (low = error = 0). The row's own entry is "1 with the rounding of the solve" in most
rows, so the own column is sent to `eliminate`: the row is eliminated against itself (the cut
is then about other columns, or the fraction collapses) or refused `.unbounded`.
Instance (ran, B): `denseMIP(c: [1,1], rows: [[3,1]], rl: [7.5], ru: [7.5], xl: [-inf, 0],
xu: [inf, 10], integer: [0])`; `Basis(status: [.basic, .atLower, .fixed], basic: [0])`;
x = [2.5, 0]; the product's own factorization. ρ = [0.3333333333333333]; the row is x0:
(1.0, low −5.551115123125783e-17, 0), x1: 0.3333333333333333, logical 0: −0.3333333333333333.
Result: `.failure(.fraction)` although x0 = 2.5. With xl[0] = 0, xu[0] = 10 the same row gives
a cut with f₀ = 0.4999999999999999, one term on x1 with γ 0.6666666666666669, violated by
0.9999999999999988. Same outcome with a second row (B2: free → `.fraction`; [−1000, 1000] →
violated by 0.9999999999997778).
Counts (ran, 12,000 generated problems, simplex optimum, own factorization, x_j fractional in
[0.01, 0.99], "plain" problems = finite bounds below 1e6, coefficients in [1e-3, 1e3]): own
column free: 643 rows → 228 cuts violated by ≥ 0.99, 10 by ≥ 0.5, 12 by > 0, 225 cuts not
violated at all, refused 104 `.fraction`, 58 `.unbounded`, 6 `.noTerm`. Own column with an
integral bound, same problems: 2,907 of 2,940 rows give a cut violated by ≥ 0.99 (24 `.noTerm`,
9 `.unbounded`). In the first 3,000 problems the own entry was not exactly (1, 0, 0) in 231 of
323 such rows (72%); with the entry exactly 1: 60 cuts, 28 `.fraction`, 3 `.noTerm`,
1 `.unbounded`.
Why high: the group's goal 2 ("a cut for every basic integer column whose fraction is in
range") fails for a whole class of columns on a correctly factored 1×1 basis, and most of the
loss is silent (a cut that is not violated, or `.fraction`). Limit: only integer columns with
neither bound finite; how ordinary that is on the MIPLIB sweep set would decide high against
medium (not counted).
Closing test (red today): the inputs of B; expected `.success`, fraction 0.5 to 1e-12, a term
on column 1 at its lower bound 0 with γ 2/3 to 1e-9, relaxation ≤ 1e-9, left side at x below
0.01.

**2. high · the specification and the code** (known, open: the owner's open choice of
CUT-05.14; graded here from the whole chain).
`Cut.clean` (§6.7) drops or raises every coefficient below 2e-6 of the largest "for whatever it
costs". The passing measurement `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`
asserts: of 620 netlib cuts violated by 1, the rule leaves 322 with more than 99%, 562 with
more than 50%, 46 lose everything (israel 32, stocfor1 6, kb2 4, scagr7 4), 216 are too dense
for the support limit.
Ran: the reviewer's own netlib pass (`netlibRefusalsAndViolations`): 1,045 rows, 620 cuts all
violated by ≥ 0.99 before §6.7, 416 `.fraction`, 9 `.noTerm` (stocfor1 7, beaconfd 2), 0
`.unbounded`, 365 cuts carry a logical raised to the floor: identical to the test's first
half. The second half (322/562/46/216) was not recomputed; it is asserted by a test that
passes.
Is the problem stated rightly and completely by the measurement and the three failing tests?
Rightly, yes. Completely, no:
(a) the measurement is a preview computed inside the test; nothing in the suite runs
`Cut.clean` on a cut built from a real row (CUT-06 is not built), so the 46 and the 216 are a
forecast;
(b) the same rule lives in `settleSmallTerms` for logicals ("raised whatever the raise costs")
and has no failing test: finding 3;
(c) the density half (216 of 620) is only held by
`coefficientsRaisedForNothingDoNotCostTheCutItsSupport`, graded "low; the row's own rule".
From the whole chain it is one third of the cuts of ordinary problems and belongs to this
finding at its grade;
(d) the "kept" branch of fix cycle 1 (a structural term without a range keeps its γ) only
defers the loss to `Cut.clean`.

**3. medium · the code** (between `eliminate`, fix cycle 1 and `settleSmallTerms`). New.
`eliminate` takes the row with the largest |a_ik| and does not look at whether that row's
logical is basic. The logical then gets the entry q, becomes a term on the basic logical of
another row (which fix cycle 1 had removed from every row), has no range, and is raised to the
floor at floor × its distance. §6.5 step 3 ("the basic logical of another row has no term:
step 1") is false after an elimination.
Instance (ran, C): `denseMIP(c: [1,1,1,1,1], rows: [[1,1,0.25,0,0],[0,3,0,-1,0],[0,5,0,0,1]],
rl: [2.5,0,-inf], ru: [2.5,0,5e6], xl: [0,-inf,0,0,0], xu: [10,inf,10,1e9,10],
integer: [0,2])`; status [.basic,.basic,.atLower,.atLower,.atLower,.fixed,.fixed,.basic],
basic [0,1,7]; x = [2.5,0,0,0,0]. The row of x0 has 5.551115123125783e-17 on the free basic
x1. Result: terms x2 0.5000000000555113, x3 0.6666666667406815, x4 1.333333333481363e-06, and
column 7 (the logical of row 2, at upper 5e6, t* = 5e6) 1.333333333481363e-06: left side 6.67,
violation −5.67. With 2 for the 5 (row 1, an equality, is then taken): terms 0.5 and
0.6666666666666667, violated by 1.0.
Counts (ran): 177 of 6,195 generated cuts (simplex optimum, own factorization) carry a term on
a basic logical of another row; 112 lose ≥ 0.5 to it. Most of those are the eliminated own
column of finding 1; with a bounded integral own column it is the largest loss in 15 cuts, all
on problems with bounds or coefficients beyond 1e6, and 0 of 2,907 on plain problems (a noise
entry needs a slack of about 5e3 to cost 1%, 5e5 to cost everything). Netlib: 0.
Closing test: the inputs of C with the 5; expected: violated at the LP point by ≥ 0.99.

**4. medium · the code and the specification.** New.
`isInteger` of a term is flag and bound integral. An integer column measured from a bound that
is not an integer is treated as continuous, in its own row too, where it gets γ = 1/f₀ or
1/(1 − f₀) and takes the whole violation. Neither the doc of `bounds(of:)` nor row CUT-05.9
says the caller must round integer bounds; `gomoryRow` reads `lp.xl`/`lp.xu` by default.
(Presolve and propagation round them; a call without presolve or with the caller's bounds does
not.) The doc of `coefficients` says the cut is useless for a non-integer basic column; the
same is true, unsaid, here.
Instance (ran, A): `denseMIP(c: [1,1], rows: [[2,1]], rl: [4.6], ru: [4.6], xl: [0.5, 0],
xu: [10,10], integer: [0])`; basis [.basic, .atLower, .fixed], basic [0]; x = [2.3, 0]. Result:
f₀ 0.7999999999999998, terms x0 γ 1.2500000000000004 (bound 0.5, t* 1.8) and x1
0.6250000000000002: violation −1.25. With xl[0] = 1.0: f₀ 0.2999999999999998, one term x1
1.6666666666666679, violated by 1.0.
Counts (ran): 307 of 307 such cuts are not violated (219 of 219 on plain problems), 21
`.fraction`.
Closing test: the inputs of A with 0.5; expected: violated by ≥ 0.99 at the LP point (every
integer point has x0 ≥ 1).

**5. medium · the code** (three variants of one thing; two are known and open, one is new).
An entry that is the noise of the solve on a column without a bound refuses the row as
`.unbounded` when no row eliminates it. Known:
`aNoiseEntryOnALogicalWithoutABoundDoesNotCostTheRow`,
`aMultiplierSetToZeroDoesNotGiveAColumnWithoutABoundAnEntry`. New variant: a basic free
structural column whose exact entry is 0, with another free column in each of its rows.
Instance (ran, generated, seed 20261212 id 2008): rows [1,−4,0,0,−2/3] = −13; [3,0,1,−1,0] in
[−0.99, 1/3]; [0,2,0,−1/3,0]; [3,−0.875,0,4,0] ≥ 27.38501; x0 in [1,4], x1 free, x2 ≤ 9, x3 in
[4,11], x4 free, all integer; x1..x4 basic. The row of x2 (= −7.787) has 4.625929269271485e-18
on x4; the only row of x4 also holds the free x1: `.unbounded(column: 4)`. Also ids 1142, 583.
Counts (ran): 9 of 521 plain rows with an integral own bound and another free column (1.7%);
18 over all magnitudes. Netlib: 0. A count of `.unbounded` on the MIPLIB sweep set would decide
whether the three together are high.

**6. medium · the specification and the wording of a test** (M-1 and L-1 of the first review,
closed in part).
At ranges or distances of 1e12 to 1e15 a correctly factored row still loses much or is refused
`.trivial`. §6.5 step 3 gives "0.2 on a range of 2e15"; that is the figure for γ = 1.1e-16, and
γ is the noise divided by min(f₀, 1 − f₀).
Instances (ran): seed 20261212 id 1362 column 1: basic x0 in ±1e15 with entry noise −1.18e-16,
f₀ = 0.80: dropped 1.19, `.trivial`. id 218 column 4: integer column with lower bound
−999999999999995 at x = −30000000001.83, own entry (1.0, low −5.55e-17): γ 4.99e-16 × distance
9.9997e14 = 0.499, violation 0.50. id 833 column 0: 0.087 lost the same way.
Counts (ran, problems with bounds or coefficients beyond 1e6, integral own bound): 1,250 of
1,423 cuts violated by ≥ 0.99; 173 weaker (largest loss on the own column 59, the relaxation
54, another basic structural column 36, a basic logical 15, nonbasic 9); 23 rows `.trivial`.
The test `aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds` shows 1e9 on 30 LPs and
1e9/1e12/1e15 on one model; its name promises more. Refusal here is "where the relaxed cut says
nothing", so goal 2 holds by its letter.

**7. medium · test gap** (M-4 of the first review, closed in part).
No test in the package runs the chain to a cut on generated problems and checks it at
enumerated feasible points; validity at chain level is tested on three hand models and the
netlib violation counts. The unit tests do hold every seam mutated, but findings 1, 3, 4 and 5
are behaviours no mutant can show, and only a generated run found them. 13 guards are held by
exactly one test each (M20, M16: `everyColumnOfTheRowIsShifted`; M28, S04, T07:
`aRowMadeTrivialByWhatItDroppedIsRefused`; M38, M39, S07: `aRowThatCannotBeShiftedSaysWhy`;
S10: `theEliminationMovesEveryColumnOfItsRowAndPaysForItsQuotient`; S15:
`aSmallTermIsDroppedOrRaisedByItsCost`; S19: `whatTheSumOfTheRightHandSideLostIsInItsError`;
S28, S29: `theCutOfARowKeepsWhatTheShiftGave`).
Closing test: on the suite's generated problems (and a few with a free integer column, a
fractional integer bound, two free columns in one row), for the own factorization and for a
factorization that is off, every `gomoryRow` success is checked at every integer point of the
box (150 points at most) with the left side evaluated with its remainders, as CUT-05.16 does:
expected no point below 1 − relaxation, and on the own factorization a violation ≥ 0.99 at the
LP point for every row whose own column has a bound.

**8. low · the code.** `Refusal.continuousBasicColumn` and `.cleaned` are returned by no code
and asserted by no test (reserved for CUT-06.3/06.4 by the row; the doc of `Refusal` should say
so). `Shifted.Term.isBasic` is written at `GomoryCuts.swift:708` and read by no product code
(tests only).

**9. low · wording.** (a) The doc of `Tableau.rho`: "`row(ofBasicColumn:)` hands out what this
one gives on the basic columns"; since fix cycle 1 the row uses ρ with the components of basic
logicals at 0. (b) `CutTests.swift:2845` still says "The published cut" (L-2: the name was
changed, the comment not). (c) §6.5 step 3 in two places, see findings 3 and 6. (d)
`Cut.exactProductFloor` 2⁻⁹¹⁸ and `Tableau.smallestCertifiedProduct` 2⁻⁹⁶⁸ name the same fact
with two numbers (neither wrong).

**10. low · observation for CUT-07.** `.noTerm` with the fraction in range means the row says
"an integer equals a non-integer": no integer point exists, to the relaxation. It is counted as
a refusal like the others (24 plain generated rows; the 9 on netlib come from flagging every
column integer).

## Answers 1 to 9

1. **End to end against exact arithmetic (ran).** The package's own code through a scratch
   Swift test, bit patterns dumped, checked in Python fractions. Two seeds (20261212 and 777):
   12,000 problems (n 2–6, m 1–4; bounds finite, one-sided, free, equal, fractional; bounds
   1e9–1e15 and coefficients 1e-6–1e6 profiles; rows =, range, ≤, ≥, free), 127,329
   basis/solve variants (simplex optimum and 2 random bases; own factorization and
   factorizations of a matrix off by 1e-13, 1e-8, 1e-3, 0.3 through
   `Tableau.init(lp:basis:x:scaled:factorization:)`), 90,619 cuts, 519,088 exact feasible
   mixed-integer points, 58,769 cuts with at least one point, 2,405,642 evaluations of
   Σ γ·t ≥ 1 − relaxation, 57,751 tight to 1e-9. Violations: 0. The `Bounds` object held at
   every point: 0 violations. The other 31,850 cuts had no feasible point found and were
   checked for form only (γ finite and positive, 0 ≤ relaxation < 1). The check has teeth for
   gross errors (22 of the 66 mutants give violations, e.g. sign of a logical entry 14,872) and
   is blind to last-place rounding omissions (the other 44 are caught by unit tests only).
2. **Seams.** Multipliers at 0 against `eliminate`: finding 3 (ran). Bounds: `shifted`, `range`
   and `distance` read one `Bounds` object; `Cut.clean` takes its own arrays, and any valid
   bounds keep the cut valid (reasoned). Integer flags against integral bound: sound (mutant
   without the bound test: 2,800 violations, 7 tests), with the cost of finding 4. Kept small
   term against `Cut.clean`: finding 2(d). `relaxation` against `.trivial`: consistent;
   `coefficients` refuses valueError ≥ room, `gomoryRow` refuses relaxation ≥ 1, sum upward.
   Refusal sites: `.fraction` 727; `.unbounded` 670; `.crossedBounds` 665, 673; `.notFinite`
   662, 726, 949, 953, 1145; `.trivial` 942, 1150; `.noTerm` 957; each has a test that fails
   when the site is mutated; `.continuousBasicColumn`, `.cleaned`: none (finding 8).
3. **Lean.** Ran: all five files compile with `/opt/homebrew/bin/lean`, exit 0, no error, no
   `sorry`; 237 axiom lines, only `propext`, `Classical.choice`, `Quot.sound`. All 93 theorem
   names cited in the three sources and `Constants.swift` exist. Reasoned, by reading the
   statements of W2b, W3*, W5, W6c, W9–W11, F1*, F2*, G4*, G5 and the B file against the code:
   the hypotheses are established; several eliminations do not interfere. Held by tests and
   not by Lean: the floating-point layer (two-sum, FMA remainder, upward helpers; the docs say
   so) and the outward rounding of `RowActivity`. The other cited theorems were checked by
   name only.
4. **First closing review.** H-1 closed (the redesign; `theGapOfTheFirstDesignIsClosed`,
   `theRowOfASolveThatIsOffStillGivesAValidCut`; the off-solve runs: 0 violations). M-1 closed
   in part (finding 6). M-2 not closed, moved to §6.7 (finding 2). M-3 closed
   (`GomoryRow.relaxation`, `basicColumn`, `bounds:`, `integer:`). M-4 closed in part (finding
   7). L-1 closed in part (finding 6). L-2 closed in part (finding 9b; the validity tolerance
   is still 1e-12). L-3 closed (the sentences are gone from the sources and the notes). L-4
   moot (`rowError` left the code; `sumUpward` to nearest fails 21 tests).
5. **Healthy input refused, cuts lost.** On plain problems with a bounded integral own column
   the chain delivers: 2,907 of 2,940 generated rows and 620 of 620 netlib cuts violated by
   ≥ 0.99. The losses are findings 1 (free integer own column), 2 (§6.7, forecast), 3, 4, 5, 6.
6. **Open findings as a set.** Ran `CutReviewFindingTests`: 32 tests, all fail as meant (42
   issues). None is critical. Grades that the whole chain changes: the three §6.7 tests plus
   `coefficientsRaisedForNothingDoNotCostTheCutItsSupport` are high together (finding 2); the
   middle sentence of `theDocsOfTheShiftOnADistanceOnAnIntegerEntryAndOnARefusal` is not
   wording but finding 1, high; the two `.unbounded` noise tests are medium with the new
   variant (finding 5). The others stand as graded, including CUT-05.7 finding 1 at low (the
   answer is +∞ and a refusal, never a wrong number) and the equal-bounds choice (a range of 0
   is dropped at no cost).
7. **Mutants (ran).** 66 mutants in the package copy, each with the filter `CutTests` and the
   exact check on 1,000 problems, source restored after each: 0 survive. By place:
   `row`/Tableau helpers 9, `eliminate` 11, `bounds` 2, flags 2, `shifted` 17,
   `coefficients`/divisors 9, `settleSmallTerms` 6, `gomoryRow` 7, `Cut.clean` 4. Names,
   changes and failing tests: `models/mutants.log`.
8. **Docs.** Finding 9, the missing caller obligation of finding 4, the over-promising test
   name of finding 6.
9. **Anything else.** Finding 10. The check found nothing where a solve is off by 1e-3 or 0.3
   either, but there 43% and 77% of cuts are not violated at the LP point, which is expected.

**Not checked by the reviewer:** `Cut.clean` on a cut built from a real row (no such chain
exists yet); the 322/562/46/216 preview independently; any MIPLIB instance; problems above
n = 6, m = 4 in the exact check; validity of the 31,850 cuts without a found point; the Lean
statements of the cited theorems beyond those named; `RowActivity` internals; runs with
presolve on; `CutTests+ReviewGaps.swift` and the single-step review reports in full; how common
free integer columns and several free columns per row are on the sweep set.

## What the session did (2026-12-12)

Every instance of the report was reproduced in the checkout before anything was changed
(`../redgreen-cut05/cut05-closing-finding-tests-checkout.log`). Finding 1 is high by the
session's reading too (a correct 1×1 basis is refused or loses its cut) and was repaired, Lean
first, in two fix cycles on an Opus 5.5 agent at max effort. Finding 2 is the owner's choice
and stays open. Nothing else was changed in the sources.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | high, new | repaired: `GomoryCuts.scaledToOwnColumn` divides the row by its own entry (`fix-cycle-1.md`); where the scaled row is refused as `.unbounded`, `gomoryRow` takes the cut of the row as it came (`fix-cycle-2.md`). Lean: `verification/lean/GomoryOwnColumn.lean`, N1 to N5, 24 theorems, compiled by the session (`../redgreen-cut05/lean-GomoryOwnColumn-compile.txt`). The two red tests are green and in `CutTests+ReviewGaps.swift` |
| 1a | high, found by fix cycle 1 | repaired by cycle 2: an exactly integer entry on another integer column without a bound is no longer exact after the division, and a row that had a cut was refused as `.unbounded` (a model built by hand; no generated row). `anIntegerEntryOnAnotherFreeIntegerColumnKeepsTheRowItsCut` was red after cycle 1 and is green |
| 1b | medium, found by the session | open, failing: `aNoiseEntryBesideAnOwnColumnWithAFarBoundDoesNotMoveTheFraction` (generated problem 459, the one row of 2,263 that had a cut violated by 0.99 before the repair and is refused after it; the test passes on the code before the repair: `../redgreen-cut05/cut05-closing-fix1-row459-before-the-fix.log`). The cause is findings 5 and 6: a noise entry on a basic column without a bound is eliminated, which moves the entry of the own column by 5.55e-17, and on a column measured from −1e15 that moves β by 0.0555 |
| 2 | high, known | open, the owner's choice (the rule of §6.7); four failing tests; a forecast until CUT-06.4 measures it |
| 3 | medium | open, failing: `anEliminationLeavesNoTermOnTheBasicLogicalOfAnotherRow`. §6.5 step 3 corrected |
| 4 | medium | open, failing: `anIntegerColumnWithABoundThatIsNotAnIntegerHasACutThatIsViolated`. Noted on row CUT-05.9 as undecided (round in `bounds(of:)`, or the caller's duty) |
| 5 | medium | open, failing: `aNoiseEntryOnABasicColumnWithoutABoundDoesNotCostTheRow` and the two known ones |
| 6 | medium | open, failing: `aCorrectlyFactoredBasisKeepsItsCutWithRangesOf1e15`. The part that was the own column's rounding (id 218 column 4, 0.5 lost) is repaired with finding 1. §6.5 step 3 corrected: the figures were for a γ of 1.1e-16, and γ is the noise over f₀ or 1 − f₀ |
| 7 | medium, test gap | closed: `theCutsOfGeneratedProblemsHoldAtEveryIntegerPointOfTheirBoxes` (600 generated pure-integer problems; the product's own factorization and three that are off by 1e-8, 1e-3 and 0.3; every cut at every feasible integer point of its box to 1e-9; on the own factorization with every column bounded a violation of 0.99 or more and no refusal but `.fraction` and `.noTerm`). It fails under a wrong sign of a logical's entry and under an integer column measured from a non-integer bound (`../redgreen-cut05/cut05-closing-gap7-mutants.txt`) |
| 8 | low | open, failing: `everyRefusalIsReturnedAndEveryFieldOfATermIsRead` (the two refusals wait for CUT-06.3 and CUT-06.4) |
| 9 | low, wording | (a), (b) open, failing: `theDocOfRhoAndACommentOfTheTextbookExample`; (c) corrected in §6.5; (d) nothing done |
| 10 | low | confirmed green: `aRowWithItsFractionInRangeAndNoTermHasNoIntegerPoint`; noted on row CUT-07.2 |

Journal: 12 findings (the report's ten, 1a and 1b), 4 settled (1, 1a, 7, 10), 8 open.

**How the repair was checked** (`../redgreen-cut05/cut05-closing-fix1-*`, `cut05-closing-fix2-*`).
- The reviewer's exact check on its 3,000 problems (seed 20261212), run by the session on the
  repaired code: 22,463 cuts, 683,610 evaluations at feasible integer points in fractions, 0
  violations (before the repair: 0 as well).
- Row by row, the product's own factorization at the optimum, before → after: 2,263 rows, 2,057
  unchanged, 178 better (90 cuts the point did not violate and 40 `.fraction` refusals became
  cuts violated by 0.99 or more; 10 `.unbounded` likewise), 28 worse. Of the 28: 21 cuts that
  the point did not violate are now `.fraction` (the column is at an integer; the old cut came
  from the row eliminated against itself); 5 are `.noTerm` (no integer point; three of them had
  a "cut" with a γ of 2⁻⁵³ on the own column and nothing else); 1 is `.fraction` at 0.0016 from
  an integer (the old fraction was the rounding of the own entry times 1e15); 1 is finding 1b.
- With a solve that is off the picture is the same (off by 1e-8: 330 better, 77 worse, of which
  68 are non-violated cuts now refused for their fraction).
- Cycle 2 changes 2 rows of the random bases (`.unbounded` → a cut violated by 0.99) and nothing
  else.
- Mutants of the repair: 16 in `scaledToOwnColumn` after cycle 1, of which three in the error
  bound survived (the error of the measured residual, its low part, the division upward) and
  one was taken as equivalent; cycle 2 added a hand-value test for each of the three, and the
  early return is now observable. After cycle 2: 20 mutants (the 16 and four of the second try),
  each fails a test (`../redgreen-cut05/cut05-closing-fix2-mutants.txt`).
- The fix agent's own exact check: all 986 scaled rows of the 30 LPs and netlib, 364,244
  entries, each stored (C, low, E) holds the exact quotient (`models/fix1-exact.py`).

**What moved in the recorded measurements** (re-recorded in the tests by the fix agent): netlib
89,477 → 89,003 terms, 54,269 → 53,802 left for §6.7; the preview of §6.7 322/562/46/216 →
321/560/46/215; the 70 problems 36 → 34 refused, 184 → 186 cuts, 118 → 123 violated; the largest
relaxation on the 30 LPs 1.48e-4 → 1.21e-4. Rows whose own entry was not exactly (1, 0, 0): 890
of 1,538 on netlib, 96 of 140 on the 30 LPs. No `.unbounded` on netlib, the 70 problems or the
30 LPs, so no cut there is that of the row as it came.

**How common finding 1 is on the sweep set** (the session's scan,
`miplib-free-integer-columns.tsv`, `models/scan-free-integer-columns.py`): of the 1,025 MIPLIB
2017 instances of 30 MB or less (40 larger ones not read; the MPS conventions simplified) 6
have integer columns without a bound, 11,747 columns: neos-3594536-henty 9,932, supportcase42
1,026, tokyometro 478, ns1631475 211, neos-5125849-lopori 60, neos-4984115-canche 40.

**Tidied with it.** `theDocsOfTheShiftOnADistanceOnAnIntegerEntryAndOnARefusal` is now
`theDocsOfTheShiftOnADistanceAndOnARefusal`: its middle sentence (which the report reads as
finding 1) was a doc sentence that the fix corrected, and `aRowThatCannotBeShiftedSaysWhy` and
`everyColumnOfTheRowIsShifted` hold the behaviour.

Checkout after it: `CutTests` 145 of 145; `CutReviewFindingTests` 39 failing on purpose, 53
issues (`../redgreen-cut05/cut05-closing-fix2-both-suites-checkout.log`); the package builds
with warnings as errors. The whole `swift test` after the repair fails only in the seven
suites of findings kept failing on purpose, the same as before the review, and 224 suites
pass (`../redgreen-cut05/checkpoint-after-closing-fix-whole-swift-test.txt`; it ran before the
wording finding above was tidied and so shows 54 issues for the cut findings).

Cost: the review 167,092 tokens, 88 tool calls, 33.9 minutes; the Lean file 141,312 tokens, 4.5
minutes; fix cycle 1 670,206 tokens, 134 tool calls, 45.5 minutes; fix cycle 2 830,332 tokens,
45 tool calls, 21.9 minutes.
