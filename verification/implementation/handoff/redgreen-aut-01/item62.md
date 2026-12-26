62. **What group AUT-01 leaves open: a wrong point in the default strategy, the author's
    readings, and the review's** (`Automatic` runs a portfolio of branch and bound and
    CP-SAT on pure-integer models that CP-SAT accepts, built 2026-12-22 by Fable 5.2 ·
    high, step 5 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner was away and
    had said to go on without asking, so each reading below was taken by the author or
    the session and is told here once; no finding is repaired). No Lean file: the group
    states no new mathematical claim. **This group changes what the default strategy does
    on every pure-integer model that CP-SAT accepts, with two threads or more.** Papers:
    `verification/implementation/handoff/redgreen-aut-01`, `handoff/review-aut-01`.
    (a) **Two findings in the default strategy, both from CP-SAT's older behaviour that
    this group brings into `Automatic()` (two threads or more); kept red, not repaired;
    the group is applied as its rows say and can be taken out by restoring
    `Sources/ZTronLPCPSAT/CPSAT.swift`, `Sources/ZTronLPOptimizer/Automatic.swift` and the
    three test files.** *(a1), graded critical by the review: a row within the feasibility
    tolerance of a whole number is read differently by the two members, and the answer
    depends on which is first.* `x + y = 5 − 4e-9` over x, y in 0…5, maximize x + 2y:
    branch and bound alone (the old default, and `Automatic` at one thread) and the
    enumeration oracle (allowance 5e-9) answer `.optimal` 10 at (0, 5); CP-SAT rounds a
    fractional side inward with an absolute snap of 1e-9 (`CPModel.swift` 183–192,
    395–400), reads x + y ≤ 4 and x + y ≥ 5 and answers `.infeasible`; `Automatic()`
    answered `.infeasible` in 84 of 100 solves at 2 threads and 93 of 100 at 8; with the
    `≤` row it answered `.optimal` 8 in 92 of 100 at 8 threads. On 200 random rows with a
    side 1e-10 to 9e-10 (relative) off a whole activity CP-SAT said `.infeasible` on 24
    models that branch and bound solved. (The session's note: in exact arithmetic the
    equality has no integer point and the `≤` row's optimum is 8, so CP-SAT's reading is
    the exact one and branch and bound's is the package's reading within its tolerance;
    what is wrong for a user is that the default's answer now changes from run to run,
    and that it is no longer the old default's. The family of items 57 (f), 58 (g).)
    `ReviewAUT01FindingTests/automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`.
    *(a2), graded high: the optimum of a large integer box is lost.* CP-SAT stops at
    incumbent − bound ≤ 1e-4·|incumbent| (`ZTronLPCPSAT/Portfolio.swift` 110–120) and the
    portfolio takes the first conclusive answer: "max x, x integer in [1e10, 1e10 + 100]"
    is answered `.optimal` at 1e10 + 1 with an honest bound (off from 1e6 up to 1e12 when
    maximizing; minimizing is exact; 20 of 20 serial runs at 2 threads, 19 of 20 at 8).
    `CPSAT()` alone and `Portfolio([BranchAndBound, CPSAT])` alone did this before the
    group, and the documented gap allows it (`Status.swift:5`, README risk 10), but the
    old default's exact optimum is lost and `Automatic` has no gap setting a caller can
    tighten; the existing `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds`
    is red since the group
    (`ReviewAUT01FindingTests/automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid`).
    (b) *Row AUT-01.3's test model is proved by neither member (the author's finding, kept
    red):* on `2·Σx_i = 41` over 40 binaries `Automatic()` as the portfolio (2 and 8
    threads), `CPSAT()` alone and branch and bound alone all end `.noSolution(.timeLimit)`
    at 2 s in debug: CP-SAT's loader rounds the row to Σ ≤ 20 and Σ ≥ 21 and never
    compares the two sides (`AutomaticPortfolioFindingTests/cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`:
    32,548 conflicts, 8 workers, 2 s). The row's test is built on another model
    (`2x − 2y = 1` over two integers in 0…100,000, which CP-SAT proves in 0.07 s and
    branch and bound does not in 2 s). Other reading: keep the row's model and repair the
    loader in `CPModel.swift`, which is not this group's file.
    (c) *The one-thread warning* is the first of `warnings` and also a `.warning` event
    right after `.started`. Other reading: `warnings` only.
    (d) *"Two threads"* is written as the portfolio's member count, not a literal 2 (lint
    rule D14). Other reading: a named constant.
    (e) *`choice(for:)` loads the model as CP-SAT does before the solve starts:* outside
    the time limit, before `.started`, and `CPSAT().solve` loads it again; with one thread
    the load only decides that the warning is due. Measured per load in debug:
    `k1mushroom` (1.7 M nonzeros) 2.45 s, `neos-4754521-awarau` (255,386 rows) 2.77 s. This
    is the row's letter; handing the loaded model on needs changes the rows do not ask for.
    (f) *Row 3's test sets `context.threads`* (2 and 8): with the default context it would
    depend on the machine's core count.
    (g) *Lost on the portfolio path (by the author's reading):* the search's analysis and
    `finalBasis` when CP-SAT wins; half the threads and half the memory limit for branch
    and bound; run-to-run identity of point, winner and events (`Automatic` has no
    `deterministic` setting).
    (h) *Row AUT-01.5 is not met as worded:* `swift test --filter ZTronLPOptimizerTests`
    has two failing names, both findings kept red ((a) and (b)); step 5 brought
    `AutomaticTests.runsTheChosenEngineAndErasesItsAnalysis` up to date (it sets
    `context.threads` and asserts both sides) and added
    `aMixedModelRunsBranchAndBoundAloneAtAnyThreadCount`. Sentences for group X-03:
    `README.md:47` and `:327`, `HANDBOOK.md:84` still say what `Automatic` ran before.
    (i) *The review (Opus 5.5 · high, the whole group; 329,765 tokens, 25.2 min): 5
    findings, none repaired:* (a1) and (a2) above; **medium, rule L1:** the load of (e) is
    outside the time limit, before `.started`, cannot be cancelled and is paid at one
    thread too: on 600,000 nonzeros with a limit of 0.1 s `Automatic` returns after 4.0 s
    where branch and bound returns after 2.0 s, and a cancel 0.05 s in returns after 3.6 s
    (`theLoadOfTheChoiceIsInsideTheLimitAndCancellable`); **medium:** the runner
    (`Scripts/miplib/Sources/Runner/main.swift` 117–127) does not look inside a
    `PortfolioAnalysis`, so at the sweep's 2 threads `Automatic`'s records lose the node,
    LP and root-bound counters and the winner, and its comment at line 118 is false
    (`theRunnerRecordsWhatThePortfolioRan`); **low:** §9.4 says the portfolio picks its
    answer "without regard to which finished first", and it takes the first conclusive
    answer to arrive (`theDesignSaysThatThePortfolioTakesTheFirstConclusion`; the
    sentence is the design's and is left as it is). *Its judgements:* on 4,150 seeded
    models with ordinary integer data, each by branch and bound, CP-SAT and `Automatic`
    at 2 and 8 threads against the enumeration oracle: no wrong answer; mixed, refused
    and LP models at 1, 2 and 8 threads are unchanged, and the one-thread search is the
    old one field by field; events: one `.started` first, one `.finished` last, no
    incumbent better than the optimum; the readings (b), (c), (d), (f) are sound, (e) is
    not (the finding above); row 3's model fails for the author's reason and one more
    (the LP propagator relaxes the unrounded row, `LPRelaxation.swift` 116–117). Two
    mutants got past the group's tests (the portfolio built without `cuts`; the cut
    summary dropped) and are caught by the review's 6 green confirmations. *Seen outside
    the group, not filed:* branch and bound alone ends `.numericalFailure` on 55 of the
    200 near-integer rows.
    *Not checked:* a release build; the runner rebuilt with the group (the sweep and the
    panel run it with 2 threads, so `Automatic()` there is now the portfolio with one
    thread per member); the MIPLIB corpus tests; the portfolio path on a large model
    (cancellation latency, a slow listener, the memory halves); the M0 milestone on the
    sweep.
