120. **`.infeasible` behind `presolve: .reduce` on models that have a point (the findings of
    item 114 (e) 3, row 21 of the open high findings): repaired and proven. A search behind
    `presolve: .reduce` that ends without a proved answer where its presolve worked with an
    end of a column that its numbers know less well than the limit runs once more on the
    problem as given, as with `.boundsOnly`; the first run is what it was, number for
    number. A first repair, which moved such ends out, was built and refused** (first pass
    `rep-reduce21`, brief `rep-reduce21.md`, 10:46 to 12:44 UTC on 2026-12-28, kits
    `REP-final` and `REP-next` in `rep-reduce21/pass/kits/`, not applied; second pass
    `rep-reduce21b`, brief `rep-reduce21b.md`, 12:52 to 14:02 UTC, its kit, 8 files, 5 of
    them sources, is kept in `rep-reduce21b/pass/kits/REP-final/`; both Opus 5.6 at max
    effort; proven by the session 14:10 to 14:51 UTC, in the checkout since 14:53 UTC on
    2026-12-28; papers `handoff/run-2026-12-23/rep-reduce21/` and `rep-reduce21b/`; Lean
    file `verification/lean/SecondRun.lean`).

    (a) **What was wrong.** The findings are the three tests of `ReducedEndsFindingTests`:
    seed 94423 with primal nodes and the family's seed 78427 with both node engines end
    `.infeasible` behind `presolve: .reduce` where the default search has the optimum
    (-23309999993.5625 and 233099979.125), and of 200 siblings of 94423 two lose their
    answer with dual nodes. The cause was a likely one in item 114 and is established now,
    in the package and not in a replica (first pass): in mode `.reduceMILP` rule M1 moves
    the end of a continuous column that it computes from a row out by what the run rounded,
    and not by what the numbers of the row leave open (`PlainEnd.known`). Beside sides of
    2.3e10 that is 5e-5 of the column. On 94423 the upper end of x3 is computed from row 2
    as 0.3749974568684896 where the one value that x3 has is 0.375, and it is known to
    5.1e-5; on 78427 the end of x3 from row 4 is 2.249995867411296 for 2.25, and rule P6
    then removes x6 and row 4 with it. The reduced problem has no point, and the search says
    so of the model. The engine is not at fault: item 114 gives it the end as computed only
    where that is known well enough, but the rules of the presolve work with the end before
    that.

    (b) **The first form, built and refused.** The first pass wrote such an end moved out by
    what it is open by and let the rules work with that (kit `REP-final`, 6 sources of
    `Sources/ZTronLPCore/Model/`; `OpenEnds.lean`, 13 theorems, compiled by the session
    without a warning). It turns the three findings green and leaves the default search
    number for number on the seeds 0 to 122,399. Behind `.reduce` with dual nodes 121,602 of
    those answers are identical, 733 move by less than 1e-9, 60 by up to 1e-6 and 2 by more.
    On 122,400 seeds that nobody had run (122,400 to 244,799), which the pass ran after its
    last build, it costs answers that are right today: seed 216511 ends `.optimal` at
    -3.8815231323 where the optimum is -3.8758010864 and the search has it today, seed
    231139 ends `.feasible` at 299999995.339 where it is `.optimal` at 299999994.875 today,
    and seed 68983 moves by 1.24e-6 where 1.14e-6 is allowed. A box that is larger by what
    an end is open by has points that the model does not have, and beside a cost of 1e13
    such a point is worth more than any tolerance of the objective; the pass refuted four
    limits that were to tell the two cases apart (both ends out by four units; by half
    units; every end moved; a limit weighed by the cost, which spoiled ten reduced
    problems), and a further kit, `REP-next`, that repairs the two named seeds was
    type-checked only. The pass reported its own losses first. The session refused the kit
    by the owner's rule that a repair must not cost a healthy case; nothing of it is in the
    checkout, and `OpenEnds.lean` stays in the pass's papers, for nothing here uses it.

    (c) **What was built.** Nothing of the presolve's numbers changes, and the first search
    behind `.reduce` is the search of before. 1. The note. The presolve says whether it
    worked with a bound of a continuous column that it computed and that its numbers do not
    know to the limit at which item 114 gives the engine an end as computed: what the end is
    known to, times the largest entry of the column or what the columns that stand on it
    through a doubleton equation grow by, is above a hundredth of the feasibility tolerance
    (`PresolveWorkspace.isCoarse(_:column:)`, the test of item 114 under a name;
    `hasWorkedWithACoarseEnd`; `Presolve.restsOnCoarseEnds`, `package`). It is set where
    such an end is noted (`notePlainEnd`), asked again where a doubleton equation gives the
    column of a noted end larger entries (`asksThePlainEndsAgain(ofColumn:)`), and set where
    a row that a column has left gives its last column an end that is not noted
    (`singletonRows()`); it is false where the presolve itself says "infeasible" and in
    every other mode. 2. The second run
    (`Sources/ZTronLPBranchAndBound/SecondReducedRun.swift`, new; called in
    `BranchAndBound.solve`). A search of a caller that ends `.infeasible`,
    `.infeasibleOrUnbounded` or `.feasible(stoppedBy: .searchExhausted)` with the note set
    runs once more on the problem as given with `presolve: .boundsOnly`, the searches inside
    it too, in what is left of the caller's time and nodes; where nothing is left there is
    none. Never run again: a search that ends `.optimal`, `.unbounded` or in a numerical
    failure; one that a limit of the caller, its cancellation or its memory ended, the
    search for a point behind an unbounded root included (`isLeftOpen`); the searches inside
    a search (for any point, for a better one, in certain parts). 3. What is taken
    (`TakenOfTwoRuns.of(first:isAdmitted:second:)`). Behind a first run without a point: the
    second run where it ends `.optimal`, `.feasible`, `.unbounded` or `.infeasible`, and
    where both say `.infeasibleOrUnbounded`; else the first. Behind a first run with a
    point: the second run where it is `.unbounded`, where its point is as good or better, or
    where it has any point and the rule for incumbents does not take the first one on the
    problem as given; the first point, called `.optimal`, where the second run is `.optimal`
    at a worse point and its bound is not above the first point by more than two objectives
    of one answer may differ (`FinalCheck.isBelow`, 1e-6 of the bound); else the first
    answer as it was, and where the first point lies further below the bound of the second
    run than that, one of the two is wrong and nothing is called optimal. A second run that
    a limit or an error ended leaves the first answer. 4. What a caller sees. The nodes and
    the LP iterations of the answer are those of both runs, and one warning says that the
    search ran once more and which run answers. Behind a first run without a point the
    second run reports to a listener as the first did; behind one with a point it is silent,
    and its better points are reported at its end, so that what a listener sees only gets
    better. 5. Declarations. Nothing public is added, renamed or removed.
    `BranchAndBound.presolve` is `public internal(set) var` where it was `public let`, as
    `nodeLimit` is, so that the second run can be a copy of the strategy; a caller reads it
    as before and cannot set it. `runSearch` is internal where it was private.

    (d) **Proof.** 1. The count the form stands on, by the pass on the kit's sources, every
    seed of both samples with both node engines: of the models that were `.optimal` behind
    `.reduce` before (98,538 with dual nodes and 98,529 with primal nodes on the seeds 0 to
    122,399; 98,281 and 98,274 on 122,400 to 244,799), 0 have another status, objective or
    miss after. The seeds that the first form lost or moved are what they were with both
    engines: 216511 at -3.8758010864257812, 231139 at 299999994.8749922, 68983 at
    -1.1428563278345845, and 5347, 69688, 58531, 45679. 2. The default search: 0 of 122,400
    (dual), 40,800 (primal) and 20,400 (`Automatic()`) models differ on either sample, as
    strings of status, objective and miss; by construction too, for only a search behind
    `.reduce` has a presolve to read the note from. 3. The answers that changed: 83 (dual)
    and 85 (primal) on the first sample, 81 and 79 on the second, each now the default
    search's answer within 1e-6: `.infeasibleOrUnbounded` to `.unbounded` 74 and 74, 73 and
    73; `.infeasible` to `.optimal` 78427 with both engines and 94423 with primal nodes;
    `.feasible` to `.optimal` 4 and 4, 6 and 5; the rest `.feasible` before and after with
    an objective as good or better. 4. The findings, unedited:
    `thePrimalNodesFindThePointBehindLargeSidesToo`,
    `theReducedSearchFindsThePointOfSeed78427` and `behindLargeSidesNoAnswerIsLost` (89
    issues to 0) red on the untouched sources and green with the kit. Green with the kit as
    well: the open low finding of item 96 (f),
    `aSideThatIsLeftIsKnownToWhatTheModelsNumbersLeaveOpen` (seed 7063 has its optimum
    -10.05 by the second run). 5. The kit's own tests: `CoarseEndNoteTests` (7),
    `SecondReducedRunTests` (18) and `ReducedAnswersThatStayTests` (4, which hold what is
    right today: the optima of the typed numbers of 231139, 5347, 69688, 58531 and four
    more, the default's optimum of 216511, the answer of 68983, a model without a point).
    Ten mutants, each a change of one line but the first: the pass's nine (the fix taken
    out; the note never set; always set; a run that a limit of the caller ended made again;
    a run that ended `.optimal` made again; the first point lost to a second run without
    one; lost to a second run with a worse one; a first point below the second bound called
    optimal; the second run reducing again), which the pass had seen red through switches in
    one build and had not built as they are, and the session's tenth (line 663 of
    `BranchAndBound.swift` without `!isLeftOpen`: a run whose search for a point a limit of
    the caller left open is made again; the pass had no folder for it and had never seen its
    two tests red). Each was built by the session, without a warning in the kit's files but
    for the variable that the tenth no longer reads, and under each every name that has to
    be red is red: 24 names with the fix out, then 20, 6, 4, 6, 3, 3, 3, 12 and 3, the
    by-catch of (f) 5 among them each time. With the kit the same filter has that one red
    name. 6. The whole lists. Every whole list of the session with the kit against the lists
    of before it (`rep-lost22/prove`): Simplex 103 names and 103, Core 123 and 123,
    InteriorPoint 17 and 17, CPSAT 3 and 3, Numerics 27 and 27, the pins 1 and 1,
    Integration, Conditioning, Liveness and TestSupport 0 and 0, each with no name gone and
    none new; Optimizer 17 and 14 (gone: the three findings and the low finding of item 96
    (f); new: the by-catch); the search 314 and 314, two names gone and two new, all four
    tests that read a clock or count on several workers and flip with the load of the
    machine (gone `searchesWithAnUnresolvedLeafAgree` and
    `theSearchForAPointFindsThePointOfParityModels`; new
    `theObservedEngineIsTheSearchOfSimplexItself`, red in lists before, and
    `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`, which took 71 s in its list
    at a load of 31, was red in three earlier lists of this run and is green alone in 0.3
    s). A first run of the proof, 14:05 to 14:09 UTC, had the ten mutants red and stopped
    before the kit was built: the kit's list named two Finder files of the pass's base as
    deleted; they were taken out of the list, nothing is deleted, and `snap.sh` no longer
    lists such files. 7. Cost, by the pass: second runs on 86 and 88 of 122,400 models of
    the first sample (dual and primal) and on 83 and 81 of the second, none on a model that
    truly has no point; the note is set on 9,990 and 9,983 models, of which 9,903 and 9,899
    end `.optimal` with dual nodes and are not searched again; instructions retired by the
    family behind `.reduce`, a third of each sample, both engines: 0.73 % and 0.74 % more
    than with the fix out. Wall time moved with the load of the machine and says nothing.

    (e) **Lean.** `verification/lean/SecondRun.lean` (6 theorems, written and compiled by
    the pass and compiled again by the session with Lean 4.36.0 without a warning or an
    error; the standard axioms only): a point of a reduced problem whose box is inside the
    model's is a point of the model (`a_reduced_point_is_a_point`); a first point that is no
    worse than the second run's is within the gap that the second run closed
    (`a_better_point_is_within_the_gap`); with a bound of the second run no point beats the
    first one by more than the first lies above the bound (`no_point_beats_it_by_more`); a
    point below a bound contradicts it (`a_point_below_the_bound_contradicts_it`). Refuted:
    that an empty reduced problem shows an empty model
    (`an_empty_reduced_problem_proves_nothing`) and that the best point of the reduced
    problem is the best of the model (`the_best_reduced_point_need_not_be_the_best`). The
    limit of the note is the one of item 114: `a_point_misses_by_no_more_than_the_limit` in
    `KnownEnds.lean`. Where the claims stop: exact arithmetic over Rat, nothing about
    doubles; that the box of the reduced problem is inside the model's is a hypothesis;
    nothing about whether the note is set wherever an end is too far in, which is measured
    in (d) and not proved.

    (f) **Left open, decided alone, not checked.** 1. Where a limit of the caller or an
    error ends the second run, the answer of the first run stands with a warning, an
    unproved `.infeasible` too: that is the answer of before the repair, and the warning
    says that the second run had none; no model of the two samples is such a case. 2. A
    first run that ends in a numerical failure and the searches inside a search are not run
    again; a search for a point inside `.reduce` whose own presolve alone worked with a
    coarse end is as before. 3. 23 models of the two samples stay `.infeasible` behind
    `.reduce` where the default search has an answer (29350, 75057, 169521, 190821
    `.optimal`, 19 others `.feasible`). They carry no note and are not searched again. In
    exact fractions none of them has a point, as typed or as stored (the pass; the session
    did not take it again): the default search's point there is one within the tolerances,
    and the two searches differ at the edge of them. 4. A first run that ends `.optimal`
    behind a coarse end is the answer and is not run again, although the best point of a
    reduced problem need not be the best of the model (the second refuted claim of (e)):
    what such an answer can be off by is the cost of the column times what the end is known
    to (item 114). That it is not off is measured and not proved. Seen by the pass without a
    test, not looked at by the session: of 19,731 models that are `.optimal` behind
    `.reduce` with the note set, 20 differ from the default search by more than 1e-6; on
    those that the pass took in exact fractions (103854, 80824, 45160, 196720, 170944 among
    them) the value behind `.reduce` is the optimum of the typed numbers and the default
    search's is one that only a point within the tolerances has (103854: -30008.18, where
    the default search has -3030008.21). A second run after `.optimal` would have spoiled
    them, which is why there is none; what the default search answers there belongs to the
    class of row 26 and of item 100 and wants a test of its own before anything is built. 5.
    New in the checkout and red on purpose:
    `OnePointThroughPrimalNodesFindingTests/theDefaultSearchFindsTheOnePointThroughPrimalNodes`,
    the by-catch of the first pass (row 26: the default search with primal nodes calls two
    small models infeasible whose typed point is within the tolerance); it is not about the
    presolve and the kit does not repair it. 6. Decided by the pass alone and kept by the
    session: the rule of (c) 3 for a first point below the second bound; nodes and
    iterations summed; the note also for rows left with one column and asked again after a
    doubleton equation; the declaration of `presolve`. 7. Not checked by anyone: the
    interior point as node engine behind `.reduce`; models outside this family, MIPLIB among
    them; a release build; what a model costs that runs twice and is large. 8. Applied with
    `apply-kit.sh`, 14:52 to 15:00 UTC: 8 files, none deleted; Sources and Tests of the
    checkout are those of the lane, file for file; the checkout builds and the release
    runner builds; the filter in the checkout has the lane's one red name, the by-catch, and
    no other; the integration target has the three names of the runner's tests that are red
    in the checkout only, the same as at the applies of items 117 to 119
    (`anUnsetVariableLeavesTheInitializersDefault`, `columnIsTheDefaultReading`,
    `strategiesWithoutCutsCarryNoCutsField`; the lane's runner is not rebuilt by a proof, so
    the lane's list does not show them); the lint of the sources has 91 lines before and
    after.

