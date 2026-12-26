66. **What group CRA-01 leaves open: the author's readings and the review's seven findings**
    (the sweeps of the penalty crash, the internal `PenaltyCrash`, built 2026-12-22 by
    Fable 5.2 · high, step 7 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner
    was away and had said to go on without asking, so each reading below was taken by
    the author and is told here once). Proofs first: `verification/lean/PenaltyCrash.lean`
    (e4640520). Nothing calls the type yet (CRA-02 will); `CrashKind.penalty` is not a
    default. No critical and no high finding; **nothing repaired**; every finding is a
    failing test in `ReviewCRA01FindingTests` (7 tests, 9 issues), the confirmations
    green in `ReviewCRA01ConfirmationTests` (7 tests).
    (a) *The start point (row 1), to the letter:* the bound nearer zero even when 0 is
    inside the box, the finite bound of a one-sided column. The review would take the
    other reading (0 whenever 0 is in the box), because of finding (c)'s second case.
    (b) *What `work` counts (rows 4 to 6):* only the passes that write `activity`; the
    pass that reads a column for g and H is not counted. **Finding, low:** the entries
    visited are 60 to 150 per nonzero against the 30 to 120 counted, so §5.15's "about
    30·nnz … 120·nnz at most" is met by the count and not by the work
    (`theWorkCountsTheEntriesVisited`).
    (c) **Finding, medium: the kept row activity drifts from A·x.** `activity` is a
    running sum that is never read anew from `x`: off by 4.4e-4 relative on a wide-scale
    LP (6 of 60 seeds over 1e-9); with a column in [−1e19, ∞) started at −1e19 (reading
    (a)) another column's move of 10 is absorbed, and a row `x₀ + x₁ ≤ 5` is violated by
    5 while `residual` reads 0; at activities near 1e15 the measured change of h is 6.4e4
    from the true one against an allowance of 7.8e-7. The reviewer's repair: recompute
    `activity` at each round's end (`theKeptActivityStaysTheRowActivity`).
    (d) **Finding, medium: a time limit is seen once per sweep (rule L1).** One sweep of
    999,502 entries takes 2.9 to 3.5 s in debug; a deadline was overshot by 3.1 to 6.9 s.
    The reviewer's repair: `gate.tick()` per column
    (`aDeadlineThatPassesDuringASweepIsSeen`).
    (e) **Finding, medium, wording:** two sentences of `proposedStep`'s doc are false
    ("H = 0 means no violated row" fails when Σa²/μ underflows with a violated row; "a
    multiplier that is not zero" alone does not change the model's exactness)
    (`theDocOfTheStepSaysWhenHIsZeroAndWhenTheModelIsExact`).
    (f) **Finding, low: row 7's count is met by one on its seed and not on another.**
    Seed 7: 46 of 50 within the bound (the row asks 45); seeds 1 to 10: 48, 46, 48, 41,
    47, 47, 46, 49, 46, 46. The four over the bound are held back by the number of
    sweeps, not by dropped moves: with 6 × 20 sweeps all four are within it
    (`theFeasibilityCountHoldsOnAnotherSeed`).
    (g) **Finding, low:** the undo writes back in forward order, so a column that holds
    a row twice (a matrix built by the memberwise initializer) is left with a wrong
    activity (`anUndoRestoresARowHeldTwice`). **Finding, low, wording:** a test comment
    names residuals "1e8, 1, −1e8" where the test has 2²⁷, 1, 2²⁷
    (`theCompensationTestNamesItsResiduals`).
    (h) *Other readings, judged sound by the review:* a compensated running value of h
    with `resetRunningValue()` after every change of λ or μ (a member the rows do not
    name); the half step's 0.5 as `penaltyCrashRetryFactor` in `Constants.swift`; the
    multiplier update after the last round too (row 6's test asks the final μ); a column
    with H = 0 whose preferred bound is infinite stays; the objective constant is not in
    h. **"h never rises" (§5.15) holds up to the allowance of row 4 only**: over 28,380
    moves of the review h never rose beyond it (worst 0.56 of it); the rule "half once,
    then drop" leaves a column where a smaller step would lower h (pinned by a test, as
    the proofs say).
    (i) *Not run:* anything of the review in release; the whole Simplex target; whether
    the point helps the primal simplex (that is CRA-02's measurement). Step 7's journal
    time (614 s) is a failed build of the session's, not the step's (about one minute).
