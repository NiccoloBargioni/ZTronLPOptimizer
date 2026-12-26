@N@. **What group AUT-01 leaves open: a wrong point in the default strategy, the author's
    readings, and the review's** (`Automatic` runs a portfolio of branch and bound and
    CP-SAT on pure-integer models that CP-SAT accepts, built 2026-12-22 by Fable 5.2 ·
    high, step 5 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner was away and
    had said to go on without asking, so each reading below was taken by the author or
    the session and is told here once; no finding is repaired). No Lean file: the group
    states no new mathematical claim. **This group changes what the default strategy does
    on every pure-integer model that CP-SAT accepts, with two threads or more.** Papers:
    `verification/implementation/handoff/redgreen-aut-01`, `handoff/review-aut-01`.
@REVIEWFIRST@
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
@REVIEW@
    *Not checked:* a release build; the runner rebuilt with the group (the sweep and the
    panel run it with 2 threads, so `Automatic()` there is now the portfolio with one
    thread per member); the MIPLIB corpus tests; the portfolio path on a large model
    (cancellation latency, a slow listener, the memory halves); the M0 milestone on the
    sweep.
