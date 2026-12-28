# Repair pass rep-def01h2: finding H2 of the group review of DEF-01 (the presolve audit names a step of a healthy solve)

Model: claude-opus-5-6. Lane: /private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg, base S/base (the checkout of 2026-12-28, 02:00 UTC).
Started 02:00 UTC, to be handed back by 04:05 UTC.

## 1. Before (02:01 to 02:03 UTC, the sources unchanged, the session's build)

Filter `CarriedMiss|ReviewDEF01Group|Audit|PostsolveFault|netlibIsNotSolvedAgain`: S/logs/filter-before.log, 10 red names in
S/logs/filter-before-names.txt; load 21 to 37, 131 s wall for all targets.

* `theAuditNamesNoStepOfAHealthySolveOverEightDecades(s:)`: red on all 8 seeds. The step named is the first one undone on six
  (220, 322, 499, 721, 748, 871) and a later one on two (199: step 9 of 19; 745: step 6 of 20). On each seed the number quoted is the
  reduced answer's own miss on the reduced problem with the reduced costs its duals give, to the last digit.
* Planted faults of the hook on the review's 40 instances (`theHookAtEveryStepKind`), counted again today: default rules 237 of 237
  faults named at their step (duplicate row 1, forcing row 17, free column singleton 194, singleton row 25); `.milp` rules 33 of 276
  (forcing row 3, free column singleton 25, singleton row 5), the other 243 on presolves that keep no snapshots (a doubleton equation).

## 2. The candidates, measured before a source file was changed (02:06 to 02:07 UTC, build 1, load 15 to 23)

A diagnostic test file (not in the kit) makes the replay again with four rules, on the package's own functions; its "today" names the
same step as `Presolve.auditedExpand` on 60 of 60 programs. Logs: S/logs/probe-1a.log, S/logs/probe-1b.log; build S/logs/build-1-probe.log
(the first attempt at it stopped after 5 s at a compile error in my diagnostic file; I count both as one build).

* today: the code. gate: the reduced answer is asked with the reduced costs its duals give, and nothing is replayed where it misses
  (the patch of the pass of 2026-12-24). whole: the answer after each step is allowed what the reduced answer missed, carried through
  the steps undone (`Presolve.carriedMisses` of the steps from k on). step: it is allowed what the answer before that one step missed.

| family | replayed | today | gate | whole | step |
|---|---|---|---|---|---|
| the 8 seeds of the finding (dual) | 8 | 8 named | 0 | 0 | 0 |
| the review's 300 (3s+1, dual) | 300 | 8 | 0 | 0 | 0 |
| other seeds 5,000..<6,667 over 4, 6, 8 decades (even dual, odd primal) | 993 of 997 | 41 | 10 | 11 | 11 |

Planted faults that today's replay names (turned duals of the hook), same step / another step / none:

| family | today | gate | whole | step |
|---|---|---|---|---|
| hook family, default rules | 237 | 237/0/0 | 237/0/0 | 237/0/0 |
| hook family, `.milp` | 33 | 33/0/0 | 33/0/0 | 33/0/0 |
| other seeds 7,000..<7,300, default rules | 1738 | 1646/0/92 | 1656/31/51 | 1656/31/51 |
| other seeds 7,300..<7,500, `.milp` | 573 | 534/0/39 | 550/8/15 | 550/8/15 |

Of the 105 (31 + 51 + 8 + 15) that `whole` names elsewhere or not, 103 are faults beside which today's replay names an innocent step
that it names without the fault as well, and 2 (s7346 under `.milp`, s7091) are such an innocent miss that lies on the fault's own step
(the same number with every other fault). Moved values and duals (by 1e-3 and 1e-5): 39,188 seen today, 39,188 seen by `whole` and `step`.

`gate` is out: it replays nothing where the reduced answer misses, so a real fault beside such an answer is not named.
`whole` and `step` agree everywhere; `whole` is the simpler one. It still names a step on 11 of the 993 healthy ones:

* a dominated column whose reduced cost is of the wrong sign by what the wrong-signed duals of its rows are worth: 5466, 6666, 6224;
* a singleton row whose side is a rounded difference of large numbers (the rule moved the bound outward by the accounted rounding):
  5149, 5295, 6020, 5720;
* a redundant row behind such sides or behind a value outside its bound: 6071, 6541;
* the split of a merged column that cut off more than 1e-6: 5948, 5399.

## 3. The first form of the repair (build 2, 02:28 to 02:33 UTC, load 2 to 6): right on every healthy solve, blind to one fault

Form: the answer is measured as today, and where it violates a second time with what the reduced answer missed taken out of the question
(its wrong duals left out, its wrong reduced costs taken off the costs, room for what a value beyond its bound does to the rows). Kept as
S/authors/scratch/first-form/Presolve+Audit.swift.txt; it is not in the kit. Logs: S/logs/build-2.log (stopped at a compile error in my
diagnostic file), S/logs/build-2b.log, S/logs/probe-2.log.

* Healthy: 0 named on the 8 seeds, on the review's 300 and on 1,020 other LPs over 4, 6, 8 decades (seeds 5,000..<6,700; today's replay
  names 41 of them, `whole` of section 2 names 11).
* The judge for a fault: the same answer expanded without the fault, which the replay has not. The fault "shows" at the first step after
  which the answer misses more at some place than the one without the fault, beyond the allowance.

| faults | show | today at that step | this form at that step | none |
|---|---|---|---|---|
| hook family, default | 237 | 237 | 237 | 0 |
| hook family, `.milp` | 33 | 33 | 33 | 0 |
| 7,000..<7,300 default | 1671 | 1627 (44 at an innocent step) | 1670 | 1 |
| 7,300..<7,500 `.milp` | 539 | 517 (22 at an innocent step) | 539 | 0 |
| beside the answers that miss (19 programs) | 83 | 8 (75 at an innocent step) | 83 | 0 |

  Faults that show nowhere (a dual of 0 or next to it turned): today's replay names an innocent step on 67 + 34 + 128 of them, this form on 0.
* The one that is lost (seed 7124, step 22, a singleton row) and one more in the pass of 2026-12-24's own test (seed 2596, step 3): the dual
  that is turned is made of nothing but the miss of the reduced answer (the reduced cost of a basic column over the entry), so with the miss taken
  out it is 0, and 0 turned is 0. The answer after the step misses twice what it was given: the brief asks for its name. So this form does not
  go into the kit.

What stands behind the 11 healthy programs that `whole` names, by the numbers (`ZZ BEHIND` in probe-2.log):

* 6666: the row's dual is −7.199e-10, of the wrong sign, the dominated column has −3.0247e9 there: 2.1776 of the wrong sign, less its cost 0.4666,
  is the 1.7110 that is measured. 5466: 4.49e-11 times 3135.27 is 1.408e-07. 6224: 1.44e-17 times 2.97e13 is 4.29e-04.
* 5295: the row's side 10.34375 is left of two terms of 1.63e14 (a unit in the last place of their sum is 0.0625); the rule gives the column an end that
  misses it by 0.2650, 4.2 units. 5149: 4.2 units of 0.0039; 6020: 4.4 of 0.0078; 5720: 4.9 of 2.98e-08.
* 6071: x12 is 7.58e-12 below 0 and has the entry 730,810 in the redundant row: 5.54e-06. 6541: 6.97e-10 times 24,699 is 1.72e-05.
* 5948: z is 7.01e-14 below 0 and has the entry 1.81e7: 1.27e-06 cut off by the split. 5399: 1.72e-16 times 1.06e12 is 1.82e-04.

## 4. The form in the kit (builds 3 and 4, 02:41 to 02:54 UTC, load 2 to 7)

A step at which the answer violates (today's measure, unchanged) is asked two more questions and is named where the answer to either is yes:

1. Does the answer violate without what the reduced answer missed? (the first form, section 3)
2. Has it a column with a wrong reduced cost that is another than the one the step was handed, by more than the allowance? "Handed": the duals of
   the replay one step before with the costs of the state after the step. A column that the step itself puts on a bound (fixed, empty, dominated,
   forced) and that is on none carries nothing.

Why 2: a singleton row claims the reduced cost of its column wherever the column is (`singletonClaim` reads its sign, not its value), so for a
basic column with 0.0038 of the wrong sign (seed 7124) the dual is made of the miss alone, and without the miss there is nothing to turn. Turned, it
leaves the column twice what the step was handed. The clause on the bound came from my own extra faults: seed 7223, a dominated column recorded a
part in 1024 off its bound, whose reduced cost 7.6e-07 is all miss.

Logs: S/logs/build-3.log, S/logs/probe-3.log (form without the clause on the bound: 4,227 of 4,229 below), S/logs/build-4.log, S/logs/probe-4.log,
S/logs/probe-4-new-seeds.log (seeds that no design decision has seen).

### Healthy programs: steps named

| family | programs (replayed) | before | after |
|---|---|---|---|
| the finding's 8 seeds (dual) | 8 (8) | 8 | 0 |
| the review's 300 (3s+1, dual) | 300 (300) | 8 | 0 |
| 5,000..<6,700 over 4, 6, 8 decades (even dual, odd primal) | 1,020 (1,016) | 41 | 0 |
| 20,000..<25,000 the same, new seeds | 3,000 (2,978) | 120 | 0 |

### Turned duals (`postsolveFault = .flipDual`)

"Shows": the first step after which the answer misses more than the same answer without the fault, place by place, beyond the allowance.

| family | show | before: at that step / at another / none | after: at that step |
|---|---|---|---|
| hook family, default rules | 237 | 237 / 0 / 0 | 237 |
| hook family, `.milp` (35 of 40 without snapshots) | 33 | 33 / 0 / 0 | 33 |
| 7,000..<7,300 default | 1,671 | 1,627 / 44 / 0 | 1,671 |
| 7,300..<7,500 `.milp` (90 of 200 without snapshots) | 539 | 517 / 22 / 0 | 539 |
| 19 programs whose reduced answer misses | 83 | 8 / 75 / 0 | 83 |
| 30,000..<30,300 default, new seeds | 1,623 | 1,581 / 42 / 0 | 1,623 |
| 30,300..<30,500 `.milp`, new seeds | 613 | 611 / 2 / 0 | 613 |

Turned duals that show nowhere (a dual of 0, or worth less than the allowance): before 67 + 34 + 128 + 71 + 15 of them had an innocent step named
(the one that is named without the fault too), after 0. So of what the replay named before, the names that are gone are these 315 false alarms, and
185 more moved from an innocent step to the one where the fault shows.

### Steps recorded wrong (not asked for: a value or a ratio off by a part in 1024, a forcing row at its other side, a dual left on the wrong row, a
singleton row that claims nothing)

| seeds | broken | show | before at that step | after at that step | named where nothing shows |
|---|---|---|---|---|---|
| 7,000..<7,300 | 5,903 | 4,229 | 4,111 | 4,228 | 0 |
| 30,000..<30,300 (new) | 5,892 | 4,229 | 4,113 | 4,229 | 0 |

The one that is not named (7124, step 22, a singleton row made to claim nothing): the step hands on the 0.0038 that the reduced answer had missed at
that column, where it should have taken it away. It adds nothing, so by the brief's line it is not named; before, an innocent step (25) was.

## 5. After (its own hold, 02:54 to 02:57 UTC, load 5 to 7)

Filter `CarriedMiss|ReviewDEF01Group|Audit|PostsolveFault|netlibIsNotSolvedAgain` (my probe skipped): 10 red names before, 9 after. Gone:
theAuditNamesNoStepOfAHealthySolveOverEightDecades (all 8 seeds). New: none. theReplayNamesTheFaultyStepBesideADoubletonEquation stays red, as the
brief expects (no snapshots are kept with a doubleton step). Logs: S/logs/filter-after.log, S/logs/filter-after-names.txt.

## 6. What the other steps at the end of a solve see (items 107, 112, 115, 116)

Nothing of theirs is moved. `auditedExpand` has one caller, `Simplex.certifiedAfterPostsolve` (Simplex+UnscaledCheck.swift:361), and is asked only
where the context has the `.presolve` audit and the answer is optimal. Without the audit no line that I changed runs. With it, a healthy solve that was
ended there as a failure now goes on to the measure and to the steps behind it (`pastTheCertificate`, `withWhatForcingRowsGaveUp`,
`unlessItFallsForEver`), as the same solve without the audit does: the audited solve is the plain one bit for bit (status, primal, dual, objective,
basis statuses, iterations, second solves) on the 1,320 programs of my tests.

The interior point asks no replay (no call of `auditedExpand` in Sources/ZTronLPInteriorPoint), so H2 cannot be met there, and
InteriorPoint+CertifiedPostsolve.swift is not changed; the owed test underTheAuditTheInteriorPointNamesTheFaultyStep stays red for that reason.

## 7. A defect beside H2 (not in the brief; not repaired)

Two healthy programs with a known optimum end without an answer in the default solve, no audit asked: 6541 with `Simplex(.primal)`
(numericalFailure "primal feasibility could not be maintained"; without presolve optimal and right to 7.6e-16) and 6224 with `Simplex(.dual)` (iteration
limit; without presolve the iteration limit too). Both after a second solve. My grade: high for 6541 (an instance of finding H1, whose repair counted none
left on 1,800 programs), and for 6224 the engine's own failure on that program comes first. Bare failing test:
Tests/ZTronLPSimplexTests/SecondSolveLostAnswerFindingTests.swift, aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms. Red output: section 8.

## 8. The whole simplex target, the kit and the proof

* Whole simplex target after the change (build 4, its own hold, 02:57 to 03:02 UTC, 282 s, load 4 to 9): 98 red names, 99 in the list of before.
  Gone: theAuditNamesNoStepOfAHealthySolveOverEightDecades. New: none. Logs: S/logs/whole-simplex-after.log, S/logs/whole-simplex-after-names.txt.
* Kit: S/kits/REP-final (snap.sh): Sources/ZTronLPCore/Model/Presolve+Audit.swift, Tests/ZTronLPSimplexTests/PresolveAuditCarriedTests.swift,
  Tests/ZTronLPSimplexTests/SecondSolveLostAnswerFindingTests.swift. The two lines "DELETED … .DS_Store" in its files.txt are Finder files that
  S/base has and PKG has not; nothing is to be deleted for them.
* Proof run (build 5, 03:02 to 03:07 UTC, load 4 to 6): Presolve+Audit.swift as in S/base, my tests kept. Red: the finding's test (8 seeds) and 11 of
  mine: aRowBehindAValueBeyondItsBoundIsNotItsStepsDoing, aSideLeftOfLargeTermsIsNotItsStepsDoing, aStepRecordedWrongIsNamedWhereItShows (1 of
  4 chunks), aTurnedDualIsNamedWhereItShows (1 of 4 families), aTurnedDualThatIsMadeOfAMissIsNamed,
  aWrongSignBehindADominatedColumnIsNotItsStepsDoing, noStepIsNamedOnTheReviews300Programs (3 of 3), noStepIsNamedWhereAStepMakesTheMissLarger (11
  of 11), noStepOfAHealthySolveIsNamedOverFourToEightDecades (10 of 10 chunks, 41 programs), theAuditNamesNoStepForWhatWasCarried,
  whatASplitCutsOffIsNotItsStepsDoing. Green there: aColumnThatIsPutOffItsBoundIsNamedBesideAMiss. It holds the clause on the bound in question 2, which
  the base has no need of; build 3, without that clause, lost such a fault (seed 7223, S/logs/probe-3.log), but this test itself was never seen
  red. Logs: S/logs/build-5-proof.log, S/logs/proof-without-the-fix.log, S/logs/proof-without-the-fix-names.txt.
* After the proof run the kit's source was put back into PKG, the diagnostic files were deleted, and each of the kit's files compares equal with PKG. PKG's
  .build is that of the proof run, older than its sources.
* Changed after the last build of each file, comments only (the code lines are equal, the three files parse): one comment line of
  Presolve+Audit.swift, and the comments of the two test files.

What the proof run showed about my own test: the family `decades` of aTurnedDualIsNamedWhereItShows is green on the base too. The helper it uses
(`ReviewDEF01Group.reducedAnswer`) solves the reduced problem alone and gives reduced costs made of the duals, so the programs whose answer misses are
left out by the test's own guard. The numbers of section 4 are not touched by that: my probe took the engine's own answer (`SimplexOutcome`), as a solve
does. In the suite a turned dual beside such an answer is in theAuditNamesNoStepForWhatWasCarried (112 of them, 2596 step 3 with them) and in
aTurnedDualThatIsMadeOfAMissIsNamed. The comments say so now. To make the family stronger: take the reduced answer from
`SimplexEngine.run` as CertifiedPostsolveTests.swift:76 does. Not done: it is code, and the builds of the brief are used up.

## 9. Healthy programs that lose their answer (a defect beside H2, in the base too; not repaired)

Counted in the proof build with a diagnostic that is not in the kit (S/authors/scratch/ZZCountLostTests.swift.txt), default solve, no audit, on the
4,020 programs of seeds 5,000..<6,700 and 20,000..<25,000 over 4, 6, 8 decades (even seeds dual, odd primal): 18 solved a second time, 19 without their
optimum, none with a wrong one. 18 of the 19 are over 8 decades. 12 of the 19 are solved right without presolve: 6121, 6541, 22424, 23146, 5372, 21595,
20374, 23421, 23774, 20895, 20022, 24722. The other 7: 20172, 21045, 24597, 24997 ("an unbounded ray could not be verified", with presolve and
without), 20497 (iteration limit; without presolve the ray), 6224, 23498 (iteration limit, with presolve and without). Lines `ZZ LOST` in S/logs/proof-without-the-fix.log. Grade by the rules' scale: high (a failure in the default). Most (9 of the 12)
stop at the iteration limit on the presolved problem, with no second solve, so this is mostly not finding H1.
Bare failing test: aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms (6541 and 6224), red in the same log.

## 10. Decisions taken alone

* The replay does not compare with `carried` as the brief words it. Measured first (section 2): that form names 11 of the 993 healthy programs replayed, because a step
  can make a miss of any size of a small one, and needs a formula per rule. The form in the kit reaches the brief's line, and more.
* The number that a failure quotes stays today's, the answer as it stands.
* The first form (one question) was measured, found blind to two faults and not kept.
* Steps recorded wrong were measured beside the hook's faults, and stay as a test on 100 programs.

## 11. Not checked

* The Lean file is not compiled (S/lean/ReplayWithoutTheMisses.lean).
* No whole target but the simplex one was run. The changed file is read by nothing but the audit; the filter ran in every target.
* No corpus model was solved under the audit. By its form the repair names a step only where the replay of before named one too.
* A presolve with a doubleton step keeps no snapshots, and 90 of 200 and 76 of 200 programs under `.milp` were not replayed for that, before and after.
* The room that a singleton row gets for the rounding of its side counts units in the last place; that count is measured, not proved.

## 12. Builds

7 calls of `swift build`: two stopped at a compile error in my diagnostic file (before build 1, after 5 s; build 2, after 139 s) and were started again,
so builds 1 to 4 and the proof run's. The new suite takes about 80 s in a debug build at a load of 5 (the slowest test 77 s).
