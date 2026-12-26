114. **The ends that mode `.reduceMILP` hands to the engine (row 16 of the open high
    findings; item 100 (g)): repaired and proven. Behind `presolve: .reduce` the end of a
    continuous column goes to the engine as far in as it is known, and no further** (pass
    `rep-row16`, brief `rep-row16.md`; Opus 5.6 at max effort, 20:38 to 21:53 UTC on
    2026-12-25; its kit, 11 files, 5 of them sources, is kept in `rep-row16/kit/`; proven
    by the session 21:57 to 22:36 UTC, in the checkout since 22:39 UTC; papers
    `handoff/run-2026-12-23/rep-row16/` and `row16/`; Lean `verification/lean/KnownEnds.lean`).
    (a) **What was wrong.** Item 100 hands the ends that the root presolve notes to the
    engine as they were computed, in mode `.boundsOnly`. Where the presolve removes rows
    and columns the reduced problem kept them moved outward, and behind a cost that was
    an optimum that no point has: −15.52 for −9.3 (seed 47958 of the family in
    `ReviewMPR03GroupTests`), −7.81 for −3.27 (69954)
    (`PlainEndsRepairFindingTests/aReducedSearchHasNoValueThatNoPointHas`, 7 seeds).
    (b) **Measured by the session before anything was built** (`row16/measure.out`): to
    hand every noted end on there as well (one line) turns the 7 cases green and moves 40
    of 122,400 answers, 37 of them nearer to the optimum as typed, and it turns seed 94423
    from `.optimal`, HiGHS's value, into `.infeasible` and seed 5911 into `.feasible` with
    a miss of 0.0016. The pass found why: those ends are known less well than the
    tolerance in their rows (5911: 6.8e-8, 4.8 tolerances; 94423: 1.3e-6 and 5.9e-6).
    (c) **What was built**, all in `Sources/ZTronLPCore/Model/`. In mode `.reduceMILP`
    every noted end carries what it is known to (`PlainEnd.known`): what the numbers of
    its row leave open, and what the ends it was computed from are known to, times the
    ratio of the entries. `handedOnEnd(column:atUpper:)`: an end known to at most a
    hundredth of the tolerance over the column's largest entry, the limit that mode
    `.boundsOnly` has, goes on as computed; one known less well is moved out by that
    much, never outside the working bound; one that the run did not take
    (`PlainEnd.isKept`, a doubleton equation) is not handed on (seed 64504: 3.3567 for
    0.4192 in a helper solve otherwise). Mode `.boundsOnly`, the default search's, notes
    no such number and is as it was. No public declaration and no constant is new.
    (d) **Proven by the session.** Every changed source line read. Five mutants, each
    built and asked the kit's filter (232 tests in 5 suites; 4 red names with the kit): the
    hand-on taken out, 13 red names, the finding's 7 cases among them; every end handed on
    as computed, 8; a coarse end given the working bound, 5; the limit without the
    column's largest entry, 5; an end that was not taken handed on, 6; no name that had to
    be red was green. The whole lists against those of item 113: Simplex 93,
    InteriorPoint 15, CPSAT 3, pins 1, Numerics 27, the same names; Core 122 → 123 (new:
    the test of (e) 1); search target 309 → 311 (two names, green alone); Optimizer 14 →
    16 (gone: the finding; new: the two tests of (e) 3 and a clock test that is red alone
    too and known to flip); Integration 4 → 2. The family's 122,400 results of the pass's
    last build, compared by the session with its own run of before: behind `.reduce` no
    status changes (5,729 lines differ, 16 answers by more than 1e-9 by the pass's count,
    each nearer in both readings; with primal nodes 1,341 and 4), 14 models are no longer
    marked wrong, and every solve without `.reduce` has the same text but for seeds 22036
    and 47534, `.feasible` in the session's run of before only (the pass puts that down to
    the 60 s limit under load: an inference). In the checkout the filter has the lane's 4
    names and the lint its 91 lines. `KnownEnds.lean`: 9 theorems, compiled by the session
    with the 4.36.0 binary without a warning or an error. The kit as handed in was not
    what the pass's last build had compiled (comments in three sources, expectations in
    the tests): the proof built and tested it as handed in.
    (e) **Left open, each said to the owner.** 1. A test that was green is red and was
    left unedited: `ReviewMPR04Step3ConfirmationTests/everyOptimalReducedBasisExpandsToAnOptimalBasis`,
    case `exact: false`: 7 of 1,138 bases expanded without duals are not optimal outside
    what the test's helper reads as "the fixed case" (two recorded ends a few units in the
    last place apart are one value in the reduced problem now, and the kept column is
    `.fixed`). With duals it holds, and the only caller in the sources passes duals. Low
    by the session; three ways in the pass's report, section 6 (a twin, the helper, or
    the record written too), none built. 2. Six fingerprints of reduced problems were
    read again by the pass. With the hand-on taken out the session finds five of the eight
    numbers at their old values and three at neither the old nor the new one
    (`PresolveMILPTests.swift:2400`, and both numbers of the first fingerprint with the
    doubleton rule): something beside the hand-on moves a reduced problem of mode
    `.reduceMILP`, and it is not traced (perhaps the row's doubts, which are now walked
    at a continuous column too). What it does to answers is inside the family comparison
    of (d). 3. **Older, high, behind the option, not repaired** (row 21 of the open high
    findings): `.infeasible` behind `presolve: .reduce` on models that have a point: seed
    94423 with primal nodes, the family's seed 78427 (the default search has
    233099979.125), 2 of 200 siblings of 94423 with dual nodes
    (`ReducedEndsFindingTests`: `thePrimalNodesFindThePointBehindLargeSidesToo`,
    `behindLargeSidesNoAnswerIsLost`, and `theReducedSearchFindsThePointOfSeed78427`,
    added by the session; red on purpose). Likely cause, by the pass's replica of rule M1:
    in mode `.reduceMILP` the rule moves an end out by what the run rounded and not by
    what the numbers of its row leave open, 5e-5 behind sides of 2.3e10; the box leaves
    out the one point on 72 of those 200 siblings. The same test has 83 of 200 siblings of
    5911 `.feasible` without a proof (low). 4. Of the 37 better answers of the one-line
    change 16 are kept; the other 21 answer as before, at most 5.4e-7 off (71104:
    2.4e-6). 5. Not checked: a release build, the presolve's own time, a MIPLIB answer
    before and after, the pass's own tests on the state before it (their red is from a
    build with a temporary switch, and from the session's mutants).
