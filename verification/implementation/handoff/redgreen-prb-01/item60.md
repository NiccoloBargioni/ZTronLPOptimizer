60. **What group PRB-01 leaves open: the author's readings, one finding of its own, and
    the review's** (probing on binary columns, `Rules.probing`, built 2026-12-22 by
    Fable 5.2 · high, step 7 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner
    was away and had said to go on without asking, so each reading below was taken by the
    author or the session and is told here once; no finding is repaired). Proofs first:
    `verification/lean/Probing.lean` (compiled, committed cf133cf8; **H4 was refuted as
    worded**: replacing a bound by the hull of two branches keeps the points only where the
    hull is no looser than the bound in place, so the row's "when that is tighter" is a
    condition of soundness). The rule is in neither `.all` nor `.milp`: **a run without the
    bit is unchanged to the bit** (the author's hash test over the whole result). Papers:
    `verification/implementation/handoff/redgreen-prb-01`, `handoff/review-prb-01`.
    (a) *Where the propagator stands (the session's reading):* on the working problem
    after the pass loop (`assemble().reduced`, with `columnOrigin` as the map back), not on
    the problem as given: after P8 a propagator over the given problem fixes a column at 0
    falsely on the author's model, where probing keeps the optimum −13
    (`probingStandsOnTheWorkingProblemAndNotOnTheProblemAsGiven`). Cost not measured: one
    assembling and one new propagator per run.
    (b) *Row PRB-01.4's example is not the hull's:* on `z − 2x ≤ 3`, z in [0, 10], z ≤ 5
    comes from the base propagation that the group's note requires before the first mark;
    the hull adds nothing. The test says that, and a second model (`z + 6x ≤ 10` beside it)
    where the hull gives z ≤ 4 against the base's 5.
    (c) *What is written back:* fixings, hull sides and what follows from them by
    propagation (the trail above the base), on continuous columns too; the bounds the base
    propagation itself tightens are not written back. Other reading: write everything and
    count it.
    (d) *Counting:* one firing per conclusion (a fixing, a hull side, an edge); the same
    implication found from both of its columns is two edges.
    (e) *A file the rows do not name was changed:* the gate of P1's activity test
    (`activityTestRuns`, `PresolveRules+Activity.swift`) does not count `.probing`;
    otherwise a v0.1 rule set plus the bit would switch P1's test on in every mode
    (`x + y ≥ 3` over binaries would go from reduced to infeasible).
    (f) *The work limit:* reached at `work ≥ 50·nnz`, so the factor 0 runs nothing, not
    even the base propagation; the factor is a stored property of the workspace that tests
    set through `@testable` (no public option, as the row gives none).
    (g) *"One more pass" is exactly one*, even beyond `maxPasses`, and only when probing
    replaced a bound. Other reading: go on to the fixed point.
    (h) *`stop` is asked before probing and before the pass after it, not inside*; the doc
    of `Presolve.run(…stop:)` still says "about three sweeps" where probing can do 50.
    (i) *Binary* is: integer, working bounds exactly 0 and 1 at the time of the probe
    (`Probing.lean` H7 (b), (c)); `conclude` is handed the integer mask because the
    propagator's is private.
    (j) *`Statistics.counts` grows at the first firing of bit 16* instead of holding 17
    entries (an array of 17 would have changed the printed statistics of every run).
    (k) *A base propagation that ends `.infeasible` ends the run `.infeasible`*, naming
    the row, as M1's `.row` reading does; `.limit` there means no probing. Other reading:
    no probing, and the engine decides. **Finding of the author, kept red:** on
    `0.1·c + x + y ≥ 3e9 + 2 + 1e-5`, c fixed at 3e10, x and y binary, the run without the
    bit is `.reduced` and the run with it is `.infeasible`: the row is missed by 1e-5 where
    the incumbent rule on the model as given allows about 6.7e-3; on the working problem
    the substituted column's magnitude is gone from the allowance
    (`ProbingFindingTests/probingDoesNotCallInfeasibleWhatTheRunWithoutItHandsOn`). The
    family of items 57 (f) and 58 (g); the model of 58 (g) with a binary tied to it gives
    the same result with and without probing
    (`aProbeThatMeetsACrossingInsideTheToleranceConcludesNothing`).
    (l) *Step 7, by enumeration (release, 200 seeded models of 4 to 8 columns, binaries and
    integers in [0, 3]; no model failed):* with `[.fixedColumns, .probing]` 192 reduced, 8
    infeasible (the enumeration agrees); probing fired on 181 models (996 firings) and
    removed 185 more columns than `[.fixedColumns]` alone; 12,841 feasible points, each
    restricted to the kept columns, meet the reduced problem exactly, and `expandPrimal`
    gives each back; 876 edges on 132 models, no feasible point with both literals of an
    edge at 1 (58,198 pairs). With `Rules.milp.union(.probing)`: 87 reduced, 105 solved, 8
    infeasible; 192 optima agree to 1e-9. The edges are read from a run of the workspace's
    passes beside `Presolve.run` (the result does not carry them until PRB-02.5).
    (m) *The review (Opus 5.5 · high, the whole group; 325,498 tokens, 33.3 min): no
    wrong answer found; 3 findings, all medium, all doc comments, each a red test in
    `ReviewPRB01FindingTests`, none corrected.* (1) The doc comment of `probeAll()`
    (`PresolveRules+Probing.swift`) says the base propagation's bounds are not written
    back; they are, for any column a conclusion touched, because the write-back copies
    both of the propagator's bounds (z in [0, 10], `z + y ≤ 5`, `z + 3x ≥ 3`, x fixed at 0
    by probing: z ends in [3, 5], the 5 is the base's; `boundsTightened` is 3 where the
    conclusions moved 2 sides). The result is right; part (c) above is the sentence, and
    it is false as worded (`theBaseBoundsAreWrittenWhereTheDocCommentSaysTheyAreNot`).
    (2) `Presolve.run`'s doc promises "at most about three sweeps" between two questions
    of `stop`; with the bit 50.2 were measured on a chain of 40 binaries (part (h);
    `theThreeSweepsBetweenTwoQuestionsOfStopDoNotHoldWithProbing`). (3) The doc comments
    of `Statistics.boundsTightened` and of `record` list what is counted and do not name
    probing (`theListsOfWhatIsCountedDoNotNameProbing`). *Its judgements:* the index maps
    between the working problem and the given one are right at every use (3000 seeded
    mixed models under `.milp` with the bit, P5, P6 or P8 fired before probing 149, 93 and
    25 times: every optimum equals the oracle's to 1e-9); the 11 readings are sound, with
    two remarks: row PRB-01.4 should take the author's second model as its example (b),
    and the gate change of (e) is needed (without it 3 of the group's tests fail); with
    `maxPasses` 0 one pass still follows probing (43 of 100 models), every point kept; a
    base propagation ending `.infeasible` (k) arose on 0 of 3000 clean models and 0 of
    6000 with noise under `.milp`; no path writes a looser hull side, a side from a probe
    that ended `.limit`, or bounds read after the undo; `undo` only ever gets a live mark;
    no path probes a column that is not binary. On 6000 models with noise of the
    tolerance's size probing changed the result on 11 (worse on 10, better on 1); the 4
    worked out are models whose exact answer differs from the answer within the tolerance,
    and the run with probing gives the exact one; 5 were not worked out; no exact point
    was lost (1037 pure-integer models, 10,712 points). *Mutants:* 23 run; the group's
    tests catch 18; two got past them (a bound crossed inside the tolerance written back;
    the write-back without the intersection with the working bounds) and are caught by two
    of the review's 8 green confirmations; three cannot change a result.
    *Not checked:* the cost of probing on a large model; probing after a restart (§8.11,
    not built); the memory of the trail (item 53 (b)); any MIPLIB model with the bit; the
    whole suite (the Core target after step 6: 1101 tests, the same 74 failing names as
    before, 75 with the finding).
