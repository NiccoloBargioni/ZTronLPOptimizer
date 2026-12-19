# Fix cycle 1 of the high finding of CUT-05.13 (Gomory cuts: the small terms)

You repair one defect in a Swift package, tests first. Work **only** in the scratch copy
`/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix` (a full copy of the package; build and
test there with `swift test --filter …`). Do not write anywhere else except your delivery folder
(below). Do not touch `/Users/admin/Documents/ZTronLPOptimizer` (read-only for you: the
specification and the Lean files are there). Do not commit, do not download anything, do not start
other agents.

## What the code is
`Sources/ZTronLPBranchAndBound/Cuts/` builds Gomory mixed-integer cuts with a proof of validity
(specification: `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` §6.5, lines ~1440–1500;
rows CUT-05.7 to CUT-05.13 near line 4160).
- `Tableau.wholeRow(ofBasicColumn:)` (`Tableau.swift`): the row of a multiplier ρ (one `btran`),
  ρᵀ·[A −I]: an entry `(entry, low, error)` by `measuredDot` on every structural column, and
  `(−ρ_i, 0, 0)` on the logical of every row with ρ_i ≠ 0. **Any ρ gives a valid row**
  (`W1_row_identity`, `verification/lean/GomoryWholeRow.lean`).
- `GomoryCuts.shifted` → `coefficients(of:)` → `settleSmallTerms(_:)` → `gomoryRow` (`GomoryCuts.swift`):
  the cut Σ γ_j·t_j ≥ 1 − relaxation, t_j ≥ 0 the distance of column j from the bound it is measured
  from. `settleSmallTerms` handles the terms whose γ is below floor = `termFloor` × the largest γ:
  **dropped** (γ·range comes off the right-hand side; needs a finite range) or **raised** to the
  floor (valid because t ≥ 0). Read the docs of these functions before anything else.

## The defect (high; two red tests exist)
The terms of basic columns are rounding (about 1e-16 of the others). Where such a column has one
infinite bound, the term cannot be dropped, so it is raised to the floor, which costs
floor × (its distance from its bound) of the cut's violation at the LP point, with nothing to hold
it. Measured on the 13 bundled netlib LPs: of 620 cuts, each violated by 1.0 before the small terms,
**63 are no longer violated and 385 lose more than 1%**. 87% of the loss is on **basic logicals**
(slacks of rows that are not tight, up to 896,646 from their side); the rest on basic structural
columns in [l, +∞).

Red tests, both in `Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (a suite of tests
that fail on purpose, one per open finding):
- `theCutsOfTheNetlibProblemsKeepTheirViolationThroughTheSmallTerms` (2 issues today: 63 lost, 385 weakened)
- `aNoiseTermOnABasicColumnFarFromItsBoundDoesNotCostTheCut` (1 issue today)

## The repair: two changes, both decided; build exactly these
Both were measured before you (a probe that simulates the pipeline end to end on netlib: lost cuts
70 → 46, total loss 3171 → 515; the 46 that remain are lost later, in the cleaning of §6.7 in
structural space, which is **not** part of this cycle and not yours to change).

**Change 1 — the multipliers of basic logicals are set to 0.** In `Tableau.wholeRow(ofBasicColumn: j)`,
after `rho(position:)` and before any entry is computed: for every row i whose logical `n + i` is
basic (`position[n + i] >= 0`) and is not the row's own column (`n + i != j`), `rho[i] = 0`. The
entries are then computed from that ρ as today, so the logical of such a row has no entry and the
structural entries no longer carry ρ_i·a_ij.
- Why it is valid: the row of any multiplier is an identity; proved for exactly this construction in
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/GomoryBasicLogicals.lean`
  (`B3_row_identity`, `B2_logical_in`, `B2_entries`; `B4_basic_logical_multiplier`: in the exact
  tableau row that multiplier is 0, so what the solve leaves there is rounding;
  `B4_own_logical_is_not_zero`: the row's own logical has −1 and must stay; `B5_entries_move`,
  `B5_untouched_column`). Cite these names in the docs you change, and only names that exist in
  that file (read it).
- Docs to bring in line: `wholeRow` (its first paragraph and "Zeros"), `Row` (the `logical` list),
  and any other sentence in `Tableau.swift` or `GomoryCuts.swift` that says the basic logicals have
  entries. `rho(position:)` itself stays as it is.

**Change 2 — a small term on a structural column without a range is left as it is.** In
`settleSmallTerms`: a term below the floor whose range is infinite **and whose column is structural**
keeps its own γ (not raised, not dropped, nothing taken off). §6.7 settles that column after the
substitution of the logicals (CUT-06), where it has the coefficient the cut will carry; on netlib
the substitution gives 47% of such columns a coefficient at the floor or above. A **logical** without
a range is raised as today (a logical has no column in the final cut; left as it is, its term would
be spread over the columns of its row, which measured worse). Everything else is unchanged: a range
of 0 is dropped; a finite range is dropped or raised by the cheaper, the raise on a tie.
- `settleSmallTerms` must be told which columns are structural: add a parameter without a default
  (for instance `structuralColumns n: Int`, a column is structural when `column < n`); `gomoryRow`
  passes `lp.n`. Every call in the tests states it.
- Why it is valid: a kept term is a term of the cut with its own coefficient: `W11_dropped_terms`
  (`GomoryWholeRow.lean`) takes any `keep` list whose coefficients are at least γ + e/μ, and the γ of
  `coefficients(of:)` is that (`G4_coefficient`, `GomoryUpward.lean`). No new mathematics.
- What it gives up: the cut of a row can now span more than the floor (a kept term can be 1e-16 of
  the largest). Docs to bring in line: `termFloor` (GomoryCuts.swift and
  `BranchAndBoundConstants.termFloor` in `Constants.swift`: the sentence "the largest is at most 5e5
  times the smallest … leaves a factor of 2 to the back-substitution" is false twice over now; say
  what is true: which terms are at the floor or above, and that the others are left to §6.7; note
  that fl(2/1e6) is below 2e-6, so do not claim "at most 5e5"), `settleSmallTerms`, `GomoryRow`,
  `gomoryRow`.

## Order of work (tests first; the owner's rule)
1. Read the functions and their tests (`Tests/ZTronLPBranchAndBoundTests/CutTests.swift`, 5,900
   lines: search by function name; do not read it whole).
2. Run the two red tests and save the log (they must fail as stated above).
3. Write the new tests of the two changes **before** the changes, in `CutTests.swift` (the suite
   `CutTests`), and show them red against the code as it stands:
   - Change 1: on the netlib problems (see the helper `solvedNetlibProblems()` in `CutTests.swift`)
     no row of a basic structural column has an entry on a basic logical, and every structural entry
     equals `Tableau.measuredDot` of the ρ with those components at 0 (three numbers each); the row
     of a basic **logical** keeps its own entry −ρ_i (near −1… check what it is) and a logical that
     is not basic keeps `(−ρ_i, 0, 0)`; one small hand model where you can make the effect visible
     if you find one (not required: on tiny exact models the solve leaves exactly 0 there).
   - Change 2: on hand-made term lists and on the step's model (rows `x0 + x1 + 0.25·x2 + c·x3` and
     `3·x1 − K·x3`, used by `aSmallTermIsDroppedOrRaisedByItsCost`): a structural term below the
     floor with an infinite range comes back with its own γ whatever its distance, `dropped`
     untouched; a logical one is raised to the floor; finite ranges and a range of 0 behave as
     before; the largest term is never touched.
4. Make the two changes. Then the tests whose expectation the new rule changes are **rewritten for
   the rule, not weakened**: list each with its old and new expectation and the reason. I expect at
   least: in `aSmallTermIsDroppedOrRaisedByItsCost` the three claims "x1 in [0, +∞) … is raised";
   in `theCostsOfASmallTermDecideStrengthNotValidity` "a range that is infinite is raised whatever
   the distance"; whatever reads the entries of a basic logical from `wholeRow`.
5. **Two tests are records of the old rule and are not yours to rewrite:**
   `theCostOfRaisingSmallTermsIsMeasured` and `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`
   (and their helper `smallTerms(of:firstRows:)`). Keep them compiling (pass the new parameter in the
   helper's one call of `settleSmallTerms`), do not change their numbers, and report how many of
   their expectations fail after your changes. Their author re-records them after you.
6. In `CutReviewFindingTests.swift`: the two red tests must pass **unchanged** (do not edit them; if
   one cannot reach its claim, say what the numbers are and why, and stop there). When they pass,
   move them, unchanged but for the doc comment's tense, to the end of
   `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (an extension of `CutTests`; the
   netlib test needs `import ZTronLPSimplex` and `import ZTronLPTestSupport` there). The test
   `afterTheSmallTermsTheLargestIsAtMostHalfAMillionTimesTheSmallest` tests the sentence you must
   rewrite: once the docs say what is true, rewrite that test to assert the new sentence's claim (on
   term lists with a range, and on a logical without one) and move it too if it passes; if the true
   claim is not "at most 5e5", the test asserts the true bound, compared without a product that
   rounds. Every other test of that suite stays as it is and must fail exactly as before (22 other
   tests; say if any changes).

## Hard rules
- Validity first: no change may let a cut's right-hand side rise or a coefficient fall below what
  the proofs cover. If you find that either change, as specified, can produce an invalid cut or
  refuses a row that is accepted today for a reason other than its fraction, **stop and report**
  with a failing test; do not design a different repair.
- No new refusals, no thresholds, no `.nextUp`/`.nextDown` beyond what is there, no literal
  constants (the package lints them: `Scripts/lint.sh` from the package root must show only the
  three known lines about `Cuts/Cuts.swift`).
- Keep to the two files' style: doc comments say what a function guarantees and assumes, in plain
  sentences; no history of the change in the docs beyond one clause.
- If a finding turns up on the way (anything wrong you did not expect), write a failing test for it
  in `CutReviewFindingTests.swift` and report it; do not fix it unless it blocks you.

## Done means
- `swift build` clean of warnings in the files you touched.
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'`: green except the two record tests of
  point 5 (name the failing expectations' count per test).
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests'`: the tests you did not
  move fail exactly as before.
- Deliver to `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-05.13-fix1/`:
  `files/` (a copy, same relative paths, of every file you changed), `red-findings.log` (step 2),
  `red-new-tests.log` (step 3), `green.log` and `findings.log` (the two filters after the changes),
  `lint.log`, one `.diff` per changed file against
  `/Users/admin/Documents/ZTronLPOptimizer` (`diff -u`).
- Final message (plain text, it is all I see): what you changed per file with line counts; each
  rewritten test with old → new expectation; the numbers of the netlib red test before and after
  (cuts, lost, weakened); the failing expectations of the two record tests; anything you found;
  anything not done. Do not write a report file.
