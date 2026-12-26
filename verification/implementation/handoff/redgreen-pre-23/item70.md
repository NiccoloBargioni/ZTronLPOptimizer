70. **What group PRE-23 leaves open: the snap, the author's readings, the review's
    findings, and what the rule moved in other groups' tests** (presolve rule M3: a row
    of integer columns whose coefficients are g times whole numbers has its sides
    rounded to multiples of g; built 2026-12-22 by Fable 5.2 · high, reviewed by Opus
    5.5 · high; the owner was away for the build and had said to go on without asking;
    told here once). Proofs first: `verification/lean/IntegerRows.lean` (c167ae7f).
    **The rule is in `PresolveRules.all`: every default run on an integer model goes
    through it.** The review: no exact integer point is lost and no exact `.infeasible`
    is false (4,000 models against an exact oracle; `BranchAndBound()` with and without
    the rule on 300 models: 0 differences; 14 mutants). **Nothing repaired** after the
    build; findings are failing tests in `ReviewPRE23FindingTests` (Core),
    `ReviewPRE23SearchFindingTests`, `ReviewPRE23AutomaticTests` and the author's
    `PresolveIntegerRowsFindingTests`, `IntegerRowsSearchFindingTests`.
    (a) **A decision taken while the owner was away: the snap is not the row's 1e-9
    alone.** With 1e-9 (row PRE-23.3) the rule calls integer x in [2, 3] with
    `x ≥ 3 + 1.6e-9` infeasible, far inside the feasibility tolerance of 1e-7. Built
    (step 4b, inside the author's own step, before anything was applied): the larger of
    1e-9 and the feasibility tolerance in the row's units (tolerance / g); a row is
    left alone where that reaches 1. The proofs cover any snap in [0, 1). **HiGHS** takes
    its tolerance on the quotient (`floor(rhs·scale + primal_feastol)`, `HPresolve.cpp`
    l. 3106–3116): the same for g = 1, more forgiving for g > 1, less for g < 1; a
    one-line change, no switch built. The row's sentence stands and a test fails on it
    (`rowPRE233SaysTheSnapIsTheToleranceInTheRowsUnits`).
    (b) **Finding A, medium: the snap has no term for the size of the bound.** Maximize
    x subject to `x + y = 1e8 − 5e-7`, x and y integer in [0, 2e8]: with the rule the
    root presolve answers `.infeasible` (exactly right: x + y is whole), without it the
    search answers the optimum 1e8, and `Automatic()` answers `.infeasible` too; rule
    6, M1 and `IncumbentRule` all allow more at large values. HiGHS: optimal 1e8 at its
    default tolerance, infeasible at 1e-7. Repair named, an open choice: the snap from
    `boundTighteningSnap(bound) / g` (covered by the proofs below 1), or say in the row
    that the rule is exact at any magnitude.
    (c) *Exact integrality (the author's reading of "integral to 1e-9"):* a coefficient
    counts only if its scaled value is whole exactly, so 0.1, 0.3, 0.07 get no scale
    (R7 (a) of the proofs: a tolerance loses a point at large values). The review: sound;
    of 200 rows with decimals 4 get a scale where a decimal reading would round 22: a
    missed chance, low. **Finding B, low, wording:** row PRE-23.1 still says "integral to
    1e-9". **Finding C, low, wording:** §7.4's pass order does not name M3. **Finding D,
    low, no test:** the guard for a snap of 1 or more does nothing (min/max already
    blocks every write there).
    (d) **What the rule moved in other groups' tests.** Step 5b gave 8 tests the rule
    set they were recorded with and 4 a model the rule does not decide (all judged
    sound). Left red by design: the optimizer's `theRowThreeModelsAreWhatTheAuthorSays`
    (item 62's pin that branch and bound alone does not prove `2x − 2y = 1`
    infeasible: it now does). **UNB-01's review suites (item 69) went from 15 issues to
    29: every changed test changed because the rule decides its model at the root, and
    every new answer is right; the files are not edited.** Two finding tests the rule
    turned green without their defect repaired have red twins in the review's file
    (UNB-01's false `.unbounded` by a point, on `2x − 2y + s = 1`; item 59's
    `theLastBoundEventIsNotAboveTheAnswersBound`). Owed: give UNB-01's tests that need
    an endless search the model behind a continuous column; give its hash test the rule
    set without `.integerRows`; move the floor of its certification test.
    (e) *The author's own findings, red:* P1's reason after a rounded row names a wrong
    activity (low); the search prefixes an M3 verdict with "bound tightening found the
    model infeasible" (low). *Other readings, sound:* an end is written only if it
    moves by more than 1e-3 of g; a rounded end stops at the row's other side; a fixed
    continuous column keeps a row out in `.boundsOnly`; nothing in `.full`; no
    postsolve record. *Not run:* a release build; MIPLIB; the whole package.
