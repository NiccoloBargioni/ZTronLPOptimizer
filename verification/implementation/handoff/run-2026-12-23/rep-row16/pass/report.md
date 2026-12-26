# Row 16 of the open high findings (§13.17 item 100 (g)): the ends behind `presolve: .reduce`

Model: `claude-opus-5-6`. Lane PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg`, folder S =
`/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16`. All times UTC, 2026-12-25.

## 0. Read first

1. **A test that was green on S/base is red on this kit**, and I leave it as it is:
   `ReviewMPR04Step3ConfirmationTests/everyOptimalReducedBasisExpandsToAnOptimalBasis(exact:)`, the case `exact: false`, one
   expectation of it (`withoutDualsOffOutsideTheFixedCase == 0`, now 7 of 1,138 bases). Section 6.
2. **The kit is not, byte for byte, what build 5 compiled.** Since then I changed comments in three sources and made edits in six test
   files; none of it was compiled (section 8). The code lines of the sources, comments aside, are compared mechanically: equal.
3. **No build of S/base with my tests exists**: the five builds were used up. What stands in for it, and how it differs from
   S/base, is in section 7.
4. **The repair leaves 94423 as it was, and that is not safe.** Its "optimal" rests on rounding on S/base already; the cause is older,
   is not repaired, and gives wrong "infeasible" answers behind `presolve: .reduce` on models beside it (sections 2 and 12).

## 1. The finding

Mode `.reduceMILP` (`presolve: .reduce`) works with every computed end of a continuous column moved outward, and handed those
ends to the engine; mode `.boundsOnly` hands on the end as computed since item 100. An engine that stops on an end that is out by
d, beside a side that P2 freed, has a point that the model does not have, and pays d times the cost: −15.52 for −9.3 (47958),
−7.81 for −3.27 (69954), −75392.6 for −74994.69 (69414).

## 2. The two models that the one-line change loses

The one-line change hands every noted end on as computed, however little it is known.

**94423** (`.optimal` → `.infeasible`). Rows `0.3·x3 + 3·x4 <= 23310000000.1125` and `15·x3 + 2·x4 = 15540000005.625`; the one
point of the typed numbers is x3 = 0.375, x4 = 7.77e9 (the stored doubles have none, by 3.4e-8 in x3). The run works with x3 in
[0.37493324279785156, 0.3749974568684896] and x4 <= 7770000000.000501. The one-line change moves two of these ends:
x3 >= 0.3749333699544271 (known to 1.3e-6) and x4 <= 7770000000.0005 (known to 5.9e-6), which is 194 and 176 tolerances in the units of
their rows. With these two the engine says "infeasible".

**The upper end of x3, known to 5e-5, is the same number either way and lies 2.5e-6 inside 0.375. So neither box holds a point
exactly**: the first row misses by 5.65e-5, 15 units in the last place of its side (exact arithmetic, `logs/box94423.txt`). The "optimal" of
S/base is a point that misses by 1.4e-5 and 2.9e-5 on sides of 2e10, which the checker accepts: it rests on rounding. Neither of the two
ends that moved is where either run stops. Why the smaller box tips the engine I did not find; that takes a probe inside it, and a build.

**5911** (`.optimal` → `.feasible`). x4 left at 2.5e9 and moved into the side of `−3·x1 − 7·x3 >= −13.75`, handed on as
−13.750000027755577. The upper end of x3 is 2.82142858845847 in the run and 2.8214285714285716 as computed, which is further in
than that row, as it is handed on, asks for: known to 6.8e-8 only. x1 then stops at −1.9999999907, the bound of the tree stays
above its best point, and the search ends without a proof.

**What the two have in common:** every end that the one-line change moves in them is known less well than the tolerance in the units of its
rows (5911: 4.8 tolerances; 94423: 194 and 176) and is handed on as if it were exact. In 5911 that end is where the LP stops. In 94423 it
only tips an answer that rests on rounding.

With the repair everything that the diagnosis prints of the two models (the reduced problem with and without the doubleton rule, its steps,
the solves) is what it was without it: 41 of 41 lines of each, byte for byte, final build (`logs/named-final.log`) against S/base
(`logs/diag42-off.log`, from the binary that stood in PKG before my first build: the session's, S/base with its measuring switch off). In the
family run of the final build `son` and `soff` of both are the text of S/base's run.

Tests: `anEndThatIsKnownTooCoarselyIsNotHandedOnAsComputed` (both models), and
`aCoarseEndBesideAGoodOneKeepsNeitherFromBeingRight`, which puts such an end beside one that has to be handed on: it is red
without the repair **and** red with the one-line change. The first one is green on S/base by nature (S/base hands nothing on) and
guards against the one-line change only.

## 3. The repair

All in `Sources/ZTronLPCore/Model/`. In mode `.reduceMILP` every noted end now carries what it is known to (`PlainEnd.known`: what
the numbers of its row leave open, `endDoubt`, plus what the ends it was computed from are known to, times the ratio of the
entries). `handedOnEnd(column:atUpper:)` decides:

- known to at most `coarseEnd / reach` (1e-9 over the largest entry of the column, `DoubletonLoad.growth` included): the engine
  gets the end as computed. It is the limit that mode `.boundsOnly` has; the constant stands where it stood;
- known less well: the end moved out by what it is known to, never outside the working bound, which it nearly always is;
- an end that the run itself did not take (`PlainEnd.isKept`, a doubleton equation whose transferred end is better than the
  column's own by less than it is known to): the column's own bound.

The third point came from a measurement, not from the brief: with the first two alone the helper solve `ron` of seed **64504** (the
reduced problem presolved again by the default search) went from 0.4191919 to 3.3566919. The equation gave 0.010101020000009148 for
the column's own 0.01010102; handed on, the second presolve multiplied the difference by 1e8 and a whole column had to be 2 and not
1. The one-line change has it too. It is back at 0.4191919 (`logs/fam-final.log`). `son` of that seed, the real solve, never moved.

No public declaration is new, no constant is new. `Sources/ZTronLPBranchAndBound` and `SimplexEngine+Driver.swift` are untouched.

## 4. The limit, and the 37 answers of the one-line change

Factor on the limit at which an answer first changes (46 named models, `logs/named-frac-*.log`; the factors 1 and 100 also on the
whole family, `logs/fam-kit.log`, `logs/fam-frac100.log`; all with build 2, which has no `isKept` yet):

| factor | answers that move there |
|---|---|
| up to 1 | the 16 of section 5 |
| 3 / 10 / 30 | 48486 / 117834 / 20941 |
| 100 (the whole tolerance) | 542, 6126, 36181, 61086, 76904, 116335, 117205 |
| 300 | 1688, 20857, 20887, 52996, 76461, 104905 |
| 1000 | 61795, and **5911 loses its proof** |
| 10000 | 31627, 42007, 44059 |
| 1e5 / 1e6 | **94423 loses its point** / 71104, 100123 |

I kept the limit of `.boundsOnly` (factor 1). The first loss is about 480 limits away. At factor 100 ten more answers would move, by
at most 5.04e-8 of the optimum, with no status lost.

**The 21 of the 37 that are not kept** answer as they do today. Their distance from the typed optimum, relative, as it stays:
542 3e-9, 1688 1.7e-8, 5911 8e-9, 6126 1e-9, 20857 5.5e-9, 20887 3e-9, 20941 3e-9, 31627 5.4e-7, 36181 1.5e-9, 42007 4.6e-7,
48486 7e-8, 52996 2.8e-8, 61086 5.9e-9, 61795 9e-9, 71104 2.4e-6 (as far with the one-line change), 76461 7e-10, 76904 9e-10,
104905 3e-9, 116335 5.9e-9, 117205 5.9e-9, 117834 2e-9. Why each: its end is known to more than the limit allows. What is given up
is 5.4e-7 of an optimum at most, on answers that the checker accepts.

**20887**: the one-line change moves it nearer to the typed optimum (−4.25225) and farther from the stored one
(−4.252250013679266). Its end is known to about 3e-7; it answers as today, so neither reading gets worse.

**The two default answers, 22036 and 47534** (`.feasible` in the session's S/base run, `.optimal` in every other run, mine
included). The default search does not go through the changed path, and `soff` is the same text on the other 122,398 models. Alone
both end in 12 to 21 nodes, five such seeds in 0.18 s together. In the whole family run their result lines come 66,600 to 73,900
lines after their neighbours', near the 60 s `timeLimit` of the family's `context()`. So the clock decided in that one run. **This is an
inference**: no run prints the reason of the stop. I did not find out why solves this small wait so long in that run.

## 5. The family: 122,400 models, final build, line by line (`logs/fam-final.log` against `H/row16/fam-off.log`)

| solve | status changes | values that move by more than 1e-9 | nearer in both readings | farther in either |
|---|---|---|---|---|
| `son` (`presolve: .reduce`, dual nodes) | 0 | 16 | 16 | 0 |
| `sonp` (primal nodes) | 0 | 4 | 4 | 0 |
| `roff`, `ron` (helpers of the test) | 0 | 1, 1 (116286) | 1, 1 | 0 |
| `soff` | 2 (22036, 47534: the clock, above) | the same two | | |
| `soffp`, `xon`, `xdef`, `xno`, `aut` | 0 | 0: the same text on every model | | |

The 16: 7758, 39270, 43855, 47958, 53106, 56310, 62202, 69282, 69414, 69954, 73350, 94650, 109626, 116286, 116886, 119682. Judged
against exact arithmetic over the numbers as typed and as stored, HiGHS beside it: `logs/judge-final-{son,sonp,roff,ron}.txt`.
Not all 16 are exact now: 116286 is still 5.5e-5 off (10002.25366 for 10002.80; HiGHS answers the same 10002.25366).
5,713 more `son` texts differ in their last digits (at most 7.7e-10 relative).
The models that the family's own test flags went from 625 to 611; none is new. Two of the 14 are the clock seeds.

## 6. The test that turns red: `everyOptimalReducedBasisExpandsToAnOptimalBasis(exact: false)`

It runs mode `.reduceMILP` with the doubleton rule alone on 700 seeded instances and expands every optimal basis of the reduced
problem, with duals and without. **With duals nothing changed: no defect** (the first expectation of the test, green). Without duals
the test wants an optimal basis everywhere but in "the fixed case", which its helper reads from the record of the step
(`keptLowerAfter == keptUpperAfter`). S/base: 0 of 1,139 bases outside it; this kit: 7 of 1,138.

Why: the record has the ends that the run worked with. Where those are two values a few units in the last place apart and the ends
as computed are one, the reduced problem now has that one value; the kept column is `.fixed` there and names no end. By reading,
not by a run: `doubletonEnd` returns the end that a status names wherever the record has two values, and only a `.fixed` status gets
past that; the oracle gives `.fixed` exactly where the reduced box is one value (`ReviewMPR04Step3Tests.swift:201`). So all 7 are
of that kind. The tally fits: the bases of the form without duals that are not optimal went from 101 to 108, by the same 7.

What it costs: nothing that I can find in production. `expandBasis(_:)` promises no optimal basis in the fixed case, and the text of
`expandBasis(_:duals:)` counts a `.fixed` status as that case already. Behind mode `.reduceMILP` the only caller in `Sources` is
`BranchAndBound.expandedSimplex`, which passes duals and point.

The helper's reading is too narrow now, but by the rules I do not edit an expectation, and with no build left I could not compile a
twin. Three ways, for the session to choose: (a) the twin in `authors/scratch/twin-fixed-case.swift.txt` (**never compiled**, not in the
kit); (b) in the helper, count a kept column with the status `.fixed` as the fixed case; (c) have `handOnPlainEnds()` write the one
value into the record too, which would also let `reduceBasis` say `.fixed` there: a change of the sources, not tried.

## 7. Proof

**Red before, green after.** The finding's test, which I did not edit, is red on S/base in the session's own list, 7 of 7 cases
(`H/rep-tre01f/prove/whole-Optimizer.log`), and green on the final build (`logs/quick-final.log`, `logs/whole/whole-Optimizer.log`).

For **my own tests** there is no build of S/base (five builds used, section 9). Their red names come from build 2, whose temporary switch
(not in the kit) could leave the hand-on out. It differs from S/base in one thing: `known` was still computed and noted; only the call of
`handOnPlainEnds()` in mode `.reduceMILP` was skipped.

| test | hand-on left out | one-line change | final build |
|---|---|---|---|
| `PlainEndsRepairFindingTests/aReducedSearchHasNoValueThatNoPointHas` (the finding, unedited) | red, 7 of 7 | green | **green** |
| `ReducedEndsTests/aCoarseEndBesideAGoodOneKeepsNeitherFromBeingRight` | red, 2 of 2 | red, 2 of 2 | green |
| `ReducedEndsTests/anEndThatIsKnownTooCoarselyIsNotHandedOnAsComputed` (94423, 5911) | green | red, 2 of 2 | green |
| `ReducedEndsTests/aCostlyColumnThatStaysHasTheValueItsNumbersGive` (240 seeds) | red, 135 of 240 | green | green |
| `ReducedEndsPartsTests/anEndIsHandedOnAsFarInAsItIsKnown`, `whatAnEndIsKnownToGoesOnToTheNextOne` | green | red | green |

Logs: `logs/quick-off.log`, `logs/quick-naive.log`, `logs/quick-final.log`.

**Written after build 2, never seen red by a test run:** `aReducedSearchHasTheOptimumOfTheNumbers` (15 seeds; S/base's own family log
has the wrong value for all 15), `anEndThatTheRunDidNotTakeIsNotHandedOn` (64504; build 2's family run has the wrong value,
3.3566919), `anEndThatWasNotTakenStaysWithTheRun`, `theOtherModeHandsOnWhatItNoted` (holds without the repair too: it guards mode
`.boundsOnly`), `theOtherRulesSayWhatTheirEndsAreKnownTo` (**red in build 5** by two wrong expectations of mine, section 8).
`whatTheNumbersOfARowLeaveOpenIsKept` was red in every variant of build 2 by a wrong expectation of mine; corrected, green in build 5.

**The seeded test that stays**: `aCostlyColumnThatStaysHasTheValueItsNumbersGive`, 240 models, 135 wrong before (at worst by 48 times the
optimum), 0 after; the count of before is in its comment. Its reference is a solve of the package's own (the pinned columns fixed). On the 135
models I checked it outside the package, over fractions (`logs/kept-exact.txt`): it is the optimum of the numbers as stored, within 0.14 of
the test's allowance, on all 135. The optimum of the numbers as typed is another one on 74 of them (a rounded side over a small entry, times
the cost), and on 2 of the 135 the answer without the repair was the nearer one to that.

### Mutants, for the session to build (lines of the kit's `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`)

| | line | replacement | must go red | seen by me |
|---|---|---|---|---|
| M1, the fix out | 2110 | `if !removing { handOnPlainEnds() }` | the finding (7), `aCoarseEnd…` (2), `aCostlyColumn…` (135), `aReducedSearchHasTheOptimumOfTheNumbers` | the first three, build 2 |
| M2, the one-line change | 904 | `return plain` in place of the whole line | `anEndThatIsKnownTooCoarsely…` (2), `aCoarseEnd…` (2), `anEndIsHandedOnAsFarInAsItIsKnown`, `whatAnEndIsKnownToGoesOnToTheNextOne` | build 2 |
| M3, nothing between the two | 905 | `return bound` | `anEndIsHandedOnAsFarInAsItIsKnown` | build 2 |
| M4, the limit without the entry | 904 | `coarseEnd` for `coarseEnd / reach` | `anEndIsHandedOnAsFarInAsItIsKnown` | no |
| M5, kept ends handed on | 898 | without `, !end.isKept` | `anEndThatTheRunDidNotTakeIsNotHandedOn`, `anEndThatWasNotTakenStaysWithTheRun` | the behaviour, build 2 |

**One more check that M1 allows, please make it:** with M1 the six fingerprint tests of section 8 must give their OLD numbers. That would show
that the hand-on is all that moves a reduced problem. I could not measure it.

## 8. What I edited after build 5 (never compiled; parsed only, see section 9)

Sources, comments only: `PresolveWorkspace.swift` (which limits were measured on the whole family and which on named models; what
`handedOnEnd` says of the seeds 94423 and 5911, where my first text explained 94423 wrongly),
`PresolveRules+MILP.swift` (three paragraphs on `known` that a slip in my script had left out), `PresolveRules+Doubleton.swift` (the
fixed case of section 6). The files as build 5 had them are in `authors/scratch/as-built/`.

Tests:
- `ReducedEndsPartsTests/theOtherRulesSayWhatTheirEndsAreKnownTo`: two expectations of my own that were wrong and red in build 5
  (`known > 1e-8` is `> 1e-9`; `&& ws.xu[0] >= end.plain` left out). Build 5 printed known 7.930164969138787e-09, plain
  1.964285718250797, and `handedOnEnd == ws.xu[0]` as true, which meets the corrected form.
- `ReducedEndsTests.swift`: `behindLargeSidesNoAnswerIsLost` moved, its body unchanged, into the suite of what is red on purpose; three
  comments (94423, the siblings, what the reference of the 240 models is).
- **Six pinned fingerprints re-read** (they hash the reduced problem of mode `.reduceMILP`), the old number in a comment, the new one as
  build 5 printed it, twice the same (`logs/whole/whole-Core.log`, `logs/last/pins.log`):

| test | old | new |
|---|---|---|
| `aLinearProgramIsNotAskedForWholeValues` | 14298396319440483243 | 1872376764310312957 |
| `aRunWithoutProbingIsWhatItWasBeforeTheGroup` | 6100282471823076657 | 15309957819030651793 |
| `theRestOfAResultIsWhatItWasBeforeTheGroup` | 6168282622775290378 | 15140982731647966694 |
| `theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule` | 1941551225119268422 | 3632339522255764268 |
| `theFingerprintOfTheLinearProgramsWithTheDoubletonRule` | 9855838984288743104, 16050820296474285822 | 12041487053824390094, 5725806287567443230 |
| `theFingerprintOfProbingsFamiliesWithTheDoubletonRule` | 10438927013596968295, 7017165282659490155 | 4296720008025087306, 17782591771409109908 |

Every other expectation of these six stayed green: the rule fires as often (16 times on 12 models; on 35 of 420), the two readings of P8
differ on as many runs (8) and lines (21). **Which numbers of the reduced problems moved, and by how much, I did not list model by model**,
as the repairs before this one did: it takes a probe and a build.

## 9. Builds and the machine

Five builds, no sixth: 1 failed (a compile error of mine, 13 s), 2 good with the temporary switch (55 s, load 10), 3 failed (a probe of
mine, 6 s), 4 compiled and failed at signing (78 s, load 8.0; a file that build 3 had left in `PKG/.build`, removed by the session), 5
good, the final code (79 s, load 5.7). No temporary switch and no probe is in the kit.

The family: 122,400 models in 146.5 s (load 8.3) against 152.0 s for S/base (load not known to me). Core 66.5 s (load 14.5) against
84.4 s. These are not measurements of the presolve's time, for which I made none; by reading, each row that tightens an end of a
continuous column in mode `.reduceMILP` is walked once more, for its doubts.

## 10. The whole lists, name by name, against `H/rep-tre01f/prove` (S/base)

Build 5, `logs/whole.out`, `logs/whole/whole-<piece>.log`, 21:23 to 21:47 UTC, load averages 2.4 to 14.5.

| piece | red now | new | gone |
|---|---|---|---|
| Core | 130 | the six fingerprints and one expectation set of mine (section 8), `everyOptimalReducedBasisExpandsToAnOptimalBasis` (section 6) | none |
| B&B 1, 4, 6 | 118, 32, 6 | none | none |
| B&B 2 | 70 | `aDeadlineEndsTheRun`, `theObservedEngineIsTheSearchOfSimplexItself` * | none |
| B&B 3 | 31 | `searchesWithAnUnresolvedLeafAgree` * | none |
| B&B 5 | 55 | `theSearchForAPointFindsThePointOfParityModels` * | `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers` * |
| Optimizer | 15 | `thePrimalNodesFindThePointBehindLargeSidesToo`, `behindLargeSidesNoAnswerIsLost` (red on purpose, section 12) | **`aReducedSearchHasNoValueThatNoPointHas`, the finding** |
| Integration | 2 | none | `keptCutsHoldAtTheKnownOptimum`, `keptDualRootCutsHoldAtTheKnownOptimum` * |
| CPSAT, InteriorPoint, Simplex, pins, Numerics | 3, 15, 93, 1, 27 | none | none |
| Conditioning, TestSupport, Liveness | 0, 0, 0 | none | none |

\* on the start file's list of names that turn with the clock and the load. The four new ones asked again, each alone
(`logs/last/alone-*.log`, load 5 to 6):

- `theSearchForAPointFindsThePointOfParityModels` is green alone.
- `aDeadlineEndsTheRun` (956 to 962 ms late, bound 800), `theObservedEngineIsTheSearchOfSimplexItself(_:)` and
  `searchesWithAnUnresolvedLeafAgree` are **red alone too**. I count them as not mine for two reasons: none of the three test files uses
  `presolve: .reduce`, the one mode whose results change; and each was red alone in the session's runs before this repair
  (`H/pre15L/apply/alone-clocks-1.log`, `H/observed-alone-2.log`, `H/rep-row19/prove/alone-new.log`). I did not run them on S/base.

**The number of issues of each name** compared as well (`logs/issue-counts.txt`), since a name that is red on both sides can hide a new
failure. Two such names have more now, and S/base's list is the exception both times:

- `theRowThreeModelsAreWhatTheAuthorSays` 1 → 2: who wins a race of two threads on `2x − 2y = 1`. All 11 other Optimizer lists of the
  session have the second issue; alone it is not there, 5 of 5 (`logs/last/row3-*.log`).
- `anUnresolvedLeafBelowTheIncumbentLeavesTheAnswerUnproven` 3 → 18: 18 in all 7 other lists of the session, and 18 alone.

Every other name that is red on both sides has as many issues as before.

With the edits of section 8 the new names that stay should be `everyOptimalReducedBasisExpandsToAnOptimalBasis(exact:)` and the two that are red
on purpose. That is an expectation: the edits were not built.

## 11. Lean

`lean/KnownEnds.lean` (in S, not in the kit), **written without a compiler; the session compiles it**. The sources cite it as
`verification/lean/KnownEnds.lean`. S1 `the_next_end_is_known_to_the_sum`; H1 `never_outside_the_working_end`; H2
`never_inside_the_end_as_computed`; H3 `a_point_misses_by_no_more_than_the_limit`; H4 `one_limit_for_each_column`; H5
`the_end_as_computed_is_worth_what_it_is_known_to`. Refuted: `an_end_as_computed_may_cut_off_the_only_point`,
`the_limit_is_of_no_use_without_the_entry`, `the_limit_does_not_bound_the_objective`. Exact arithmetic only; nothing about doubles, about
an engine, or about `isKept` (one paragraph of the header says so).

## 12. By-catch, not repaired; bare failing tests in `ReducedEndsFindingTests`, but for the family's seed 78427, which has none for this mode

- **high** (a wrong answer behind an option): model 94423 with **primal** nodes and `presolve: .reduce` is "infeasible";
  `thePrimalNodesFindThePointBehindLargeSidesToo`. Older than this repair: S/base says the same (`logs/diag-off.log`, the
  session's binary with its switch off).
- **high** (the same kind): two of 200 siblings of 94423, seeds 256 and 322 of my generator, are "infeasible" with dual nodes too;
  `behindLargeSidesNoAnswerIsLost`. Not run on S/base. A replica of rule M1 in Python (`authors/scratch/replica_m1.py`), which gives the six
  printed numbers of 94423 bit for bit, has S/base and the kit hand on the same ends for both (`logs/replica-siblings.txt`; 144 of
  the 200 the same, 56 with one end one unit in the last place further in, all 56 answered "optimal"). So I count it as older.
- **The likely cause of both, older than this repair**: in mode `.reduceMILP` rule M1 moves an end out by what the run rounded, and not by
  what the numbers of its row leave open, which behind sides of 2.3e10 is 5e-5. (Mode `.boundsOnly` was repaired in this on 2026-12-24: it
  works with such an end moved out by its doubt and holds it back from the engine.) By the replica the box leaves out the one point of the
  typed numbers on **72 of the 200** siblings of 94423, by 6.4e-7 to 2.5e-6, the same 72 with S/base's ends and with the kit's
  (`logs/siblings-cut.txt`). Two of them end "infeasible"; the other 70 answer "optimal" within the test's allowance. What might repair it:
  M1 in `.reduceMILP` working with such an end moved out by `known`, before P2 reads it. Not tried: it moves what the run works with.
  There is no test on the box itself, only on the answers: I had no build left to compile one.
- **low**: 83 of 200 siblings of 5911 end "feasible", at the typed optimum within 1.3e-6, without a proof to the asked gap of 1e-9; the same
  test. Not run on S/base, and not in the replica. S/base's own family run has eight such losses in family 7, each the same text
  with the kit: 7063, 96199, 32575, 33583, 57895, 110911, 105799 "feasible" (the default search is too on 7063, 33583 and 105799),
  and **78427 "infeasible"** (this one **high**), where the default search has 233099979.125: a third wrong answer of the kind above, in the
  family itself, on S/base as with the kit. **It has no test behind `.reduce`** (`LargeSidesRepairTests.swift:239` has the seed for the other mode): I saw that after the last build. In the form of
  `thePrimalNodesFindThePointBehindLargeSidesToo`, for the session to add (never compiled):
  `@Test func theReducedSearchFindsThePointOfSeed78427() async { let answer = await Support.search(Support.model(78_427), presolve: .reduce); #expect(answer.status == "optimal", "\(answer.text)") }`
- **an observation, no grade**: default solves that take 0.2 s alone can take up to the 60 s of their limit in the parallel family run
  (section 4). Cause not found.

## 13. Not checked

- No build of S/base with my tests; no mutant on the final sources; no build at all of the edits in section 8.
- `isKept` was added after build 2: measured in build 5 only, and what it gives up is not measured apart. The 16 are all kept.
- The Lean file is not compiled.
- Why the engine says "infeasible" for 94423 with the smaller box (section 2).
- That probing and the clique table do not depend on the hand-on is by reading: `probeAll()` runs in the pass loop, before
  `handOnPlainEnds()`, and `CliqueTable.addRows` reads only rows whose columns are all whole with the bounds 0 and 1.
- Whether an end left at the working bound costs an answer on models unlike this family. A costly column whose end is known to more than
  the limit still pays what the end is out by (H5 bounds it for one column; there is no bound without the cost).
- What is known of the value at which a column was fixed does not go into the sides of its rows as a doubt.
- A caller that presolves by hand with `.reduceMILP` and presolves the reduced problem again reads ends as computed (64504 was the one
  case in the family). A kept end merged with an earlier taken end behind the same bound counts as taken, as before.
- No MIPLIB model beside the ones the test lists hold; no release build; no time of the presolve.

## 14. What I decided alone

1. The limit of mode `.boundsOnly` for `.reduceMILP` too, though factor 100 would have moved ten more answers without a loss on this family:
   they gain at most 5e-8, and the reason of the limit (no row misses by more than a hundredth of the tolerance) is the same.
2. The third rule, `isKept`, for 64504, a helper solve and no real search.
3. The two default answers put down to the clock, on indirect evidence.
4. The two "infeasible" siblings put down as older, on a replica and not on a run.
5. `everyOptimalReducedBasisExpandsToAnOptimalBasis` left red and explained, instead of changing its helper.
6. The six fingerprints re-read in the kit, from build 5's own numbers, without a build after it.
7. The comments on 94423 corrected at 21:52, after the lists had run, and parsed again: a wrong explanation should not go into the sources.
