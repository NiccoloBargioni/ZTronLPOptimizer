69. **What group UNB-01 leaves open: FOUR HIGH FINDINGS IN THE DEFAULT SEARCH, the
    author's readings, and the other findings** (an unbounded root relaxation is decided
    by a search for a point, §9.5; built 2026-12-22 by Fable 5.2 · high; each step
    reviewed by Opus 5.5 · high, the group by Fable 5.2 · xhigh; the owner was away and
    had said to go on without asking; told here once). Proofs first:
    `verification/lean/UnboundedInteger.lean` (ca93bb42). **Nothing repaired**: every
    finding is a failing test (`ReviewUNB01Step1…4Tests.swift`: 11 issues;
    `ReviewUNB01GroupTests.swift`: 4 red, 10 green). Unchanged elsewhere holds: 600
    models × 11 configurations against the files of before, 5,073 answers identical to
    the bit. The group can be taken out by restoring the files of before the group.
    (a) **High, no limit of its own** (step 3's and the group's): behind a ray that
    passes, the search for a point runs until it ends or the caller's limit does; a
    model with an unbounded relaxation and no integer point may never return (4,155,092
    nodes in 120 s on step 3's model; 5 of 158 unbounded-root models of a generic
    family, 3.2 %; 61 of 99 of a gcd-infeasible kind still open at 2,000 nodes), and
    `Automatic()` is hit exactly as `BranchAndBound()`. Before the group: the answer
    `.infeasibleOrUnbounded` at once; HiGHS never searches behind an unbounded root.
    (b) **High, a point exists and is not found** (step 2's): with the zero objective
    the search wanders on unbounded integer columns: a feasible model of 5 columns,
    24,856 nodes in 10 s without a point; 25 of 731 on one worker (3.4 %).
    (c) **High, a false `.unbounded` by the ray's tolerance** (the group's 1): `rayCheck`
    at 1e-7 passes a direction that is a ray only within the tolerance; a bounded model
    (optimum −1e5) is answered `.unbounded`, and the warning says "prove". Before:
    `.infeasibleOrUnbounded`. A tolerance of 0 would refuse 7 of 567 true answers.
    (d) **High, a false `.unbounded` by the point** (the group's 2 and 3): the point is
    admitted by `IncumbentRule` although it misses an exact row by 1 at values of 1e11
    and more (`2x − 2y = 1`: no integer point), and with `cuts: .default` on a model of
    ordinary numbers a "point" near 1e15 is admitted (1 of 158). **(e) High, not the
    group's, the cause of (d):** `IncumbentRule`'s row allowance (2.2e-12 × the row's
    terms) admits a miss of 1 on an exact row, on bounded models too (`.optimal` at a
    wrong point); not run on the files of before the group.
    (f) *Repairs named by the reviewers, none built:* a budget of 1,000 nodes for the
    search, then the old answer (everything then ends in 0.02 s; it loses 0 to 4
    feasible models of 731 and 2 of 38 infeasibility proofs); costs bounded below on
    the box only for the non-deterministic search; for (c), (d) nothing measured.
    (g) *Medium and low (the step reviews):* doc sentences (step 1: one; step 3:
    `Status.swift` 12–17 and `README.md` 584–585; step 4: `BranchAndBound.swift`
    151–158); the ray tolerance with a wrapper engine (low); the inner search's nodes
    and iterations are reported nowhere (low); `Scripts/miplib/run-panel.py` line 548
    does not check the point of an `unbounded` answer (low).
    (h) *The author's readings (11), judged sound except 1 and 3 above:* at a limit the
    status is `.infeasibleOrUnbounded`; the ray is checked on the problem as given;
    under `presolve: .reduce` nothing changes but a warning; a tree with the option of
    row 1 takes one point; a warning on the new `.infeasible` and in the fallback; the
    answer `.unbounded` carries the point, the ray and one `.newIncumbent` event; the
    seam's `.feasible` gives the undecided answer; the option, the enumeration and the
    seam are `package`.
    (i) *To know:* step 5b brought eight tests of other files up to date (read by the
    group's reviewer: sound); at steps 3 and 4 one old test
    (`anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded`) kept the old expectation
    by the author's design and was skipped in the checkout's check of those two steps
    (it is in step 5's). `aLimitOfTheCallerLeavesTheOldAnswer` measures the test
    process's pool with its 10 s bound. *Not run:* a release run of the review tests;
    the corpus; the 16 problems the corpus lists as unbounded.
