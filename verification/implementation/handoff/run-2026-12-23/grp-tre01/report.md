# Review of the whole group TRE-01 (global bounds, propagation at the root and in the nodes, and its three repair passes)

Reviewer: claude-fable-5-2, 2026-12-23. Tree reviewed: `G/pkg` (`G` = `/private/tmp/claude-501/s/149215044765/scratchpad/grp/tre01`).
Its sources equal `G/ref` at the end (`diff -rq G/pkg/Sources G/ref/Sources`: no line), and `G/pkg/Tests` differs from `G/ref/Tests`
by one file, `ReviewTRE01GroupTests.swift`. Nothing was written, built or run in the repository. Debug builds only, six of six used:
1 whole build 602 s; 2 failed to compile after 14 s; 3 incremental 35 s; 4 failed to compile after 47 s (a missing import in my
test file); 5 with seven switchable mutants 258 s; 6 on the restored sources 217 s. Every `swift` command ran inside a hold of the
build lock as `g-tre01`, eight holds, the longest 754 s (`G/scratch/lock.log`). HiGHS 1.16.1 ran in `G/scratch` only.

Words used below. **As written**: the model as HiGHS reads it at tolerances 1e-9. **The search's rule**: `IncumbentRule.admits` at
the default `primalFeasibility` 1e-7. **The checker's rule**: `FinalCheck.isAcceptedByTheChecker` (1e-6 of max(1, |side|),
integrality 1e-6). **The gap**: the default 1e-4 relative. **The event**: `DefenseEvent.Kind.pointRulesDisagreed`. **RAN** = measured
by a run of mine, with the command; **read** = from the code or a report only.

The counts come from 31,600 searches of `G/pkg` through one probe test (`G/scratch/ReviewTRE01GroupProbe.swift`, run while it lay in
the tree as `swift test --skip-build --filter ReviewTRE01GroupProbe/job` with a model file and a configuration in the environment;
one line per search in `G/scratch/out/`) and from HiGHS on the same models (`G/scratch/ref/`). The test runs are in `G/review.log`.

**One correction to what I sent with the HOLD.** I wrote "47 answers on 10 models are the optimum of no reading, 36 carry no event".
That count held the 8 answers of model 608, where HiGHS itself answers both ways on the widened model (infeasible at 0.95e-7,
optimal at 0.9e-7). Right is: **39 answers on 10 models, 11 with the event, 28 without.**

## 1. Findings, by grade

### F1. Critical by the letter of the brief, narrow in reach: `.optimal` on a value that is the optimum by no reading of the model

RAN. 1,000 planted mixed models of the step-3 review (`ReviewTRE01Step3.planted(seed:mixed: true)`: every side within 0.9 of the
tolerance of deciding the answer) in 8 deterministic configurations = 8,000 searches, 152 s (`G/scratch/job1.sh`; analysis
`python3 -I -B G/scratch/readings.py plantedmixed out/plantedmixed-1.txt -v`, output `out/plantedmixed-readings.txt`).

- Of 5,095 `.optimal` answers, 3,629 are the optimum as written, 1,398 the optimum of the model widened by the search's rule, 21 that
  of the model widened by the checker's rule, and **39 on 10 models (52, 63, 67, 85, 271, 406, 536, 772, 793, 980) are none of the
  three**: worse, by far more than the gap, than a point that `IncumbentRule` itself admits (8 more, on model 608, are left out
  for the reason above). With every default: 7 of 1,000 models (52, 63, 67, 85, 406, 793, 980). Model 63 answers 8.99999991 and a
  point worth 5.0000006 is admitted; model 52 answers 16.4212698648 and a point worth 12.0000004 is admitted (HiGHS by default
  12.0, as written 22.8158422254).
- **Two `.optimal` values for one model, by the node engine alone:** models 85 and 778 with every default (778: primal
  10.7202093469, dual 4.6926390904, no event on either); models 63 and 155 without presolve rules (63: primal 9.0, dual 5.0).
  Across the eight configurations 20 of 1,000 models have two `.optimal` values further apart than the gap, and 165 are `.optimal`
  in one configuration and `.infeasible` in another.
- Model 63 as the brief asks: `.optimal` 9.0 (primal, primal with propagation; no rules), 5.0 (dual, dual with propagation, dual
  most-fractional; no rules), 8.99999991 with every default (both engines, one node, no event), `.infeasible` from the unscaled
  primal; HiGHS infeasible at both tolerances. Seed 52: 16.4212698648 in seven configurations, each with the event. Seed 155: the
  dual without rules -0.2988060888 with the event, the others and HiGHS 0.0708854761. Seed 183: inside the gap in all eight.
- On my own five edge families (1,200 models, 7,200 searches) 18 answers on 5 models are the optimum of no reading. hair-225
  (6 answers: 6 where the search's rule admits a point worth 4) and edgeinf-175 (1, three workers) are of the kind above.
  **edgeinf-134 (3), cancel-34 (6) and cancel-128 (2), all with the event, show the other face, new since `rep-search3`:**
  `.optimal` on a leaf's point that only the checker's rule accepts and that is not the best point that rule accepts. On the two
  `cancel` models it is better than everything HiGHS has at either tolerance. cancel-34: 12.4820787 in all six configurations,
  HiGHS 21.4612454 at both tolerances, the optimum under the checker's rule 3.3127743. cancel-128 with the primal engine:
  8.9282969 against 29.9282969 and -8.0717242 (the dual ends `.feasible` there, with a warning).

Tests (RAN red in builds 3, 5 and 6; `G/scratch/run-final.log`): `ReviewTRE01GroupFindingTests/oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`
(4 of 4 cases), `…/anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` (7 of 7 seeds; every witness passes `#require` of the rule and
of the checker), `…/aBoundAndASideAHairOffWholeAreReadTwoWaysInOneAnswer` (2 issues, both engines). Green beside them:
`ReviewTRE01GroupConfirmationTests/thePlantedPointsPassTheRuleForIncumbents` (1,000 seeds). **No test for cancel-34 and
cancel-128: I read them out of the analysis after my last build; a test is owed** (the models are in `G/scratch/models/cancel.txt`).

**Which code returns them** (read, and one probe run with the witness points, `out/witness.txt`). Three judges with three tolerances
decide inside one search, and on these models they disagree:

1. the presolve's bound tightening with the default rules: 6 of the 28 answers without an event are given at the root, in one node,
   from the presolved problem (63, 406, 980; on each the LP relaxation of the model as given has the witness's value);
2. the node engine's own "infeasible", which closes a node with nothing kept (`TreeSearch.solveAndExpand`, `case .infeasible`, lines
   308 to 312, and the root): the LP with the integer columns fixed at the witness is infeasible for the primal, the dual and the
   unscaled primal engine on 52, 406 and 793, where the rule admits the witness. 22 of the 28 are of this kind (5 in a tree with the
   default rules, 17 without rules);
3. the rule for incumbents at 1e-7 of the row's unit and, since `rep-search3`, the checker's rule at a leaf: the 11 answers with the
   event (52 seven times, 63 twice, 772 twice), and cancel-34 and cancel-128.

So **28 of the 39 are older code and 11 are the decision of `rep-search3`** (section 5, decision 1). Before `rep-search3`, seeds 52
and 183 ended `.feasible(stoppedBy: .searchExhausted)` at the exact optimum with an honest bound (`rep-tre1b/REPORT.md`, "Finding 1",
whose author wrote that `.optimal` would be wrong there by the package's own rule).

**What limits the grade.** By the brief's letter this is critical: `.optimal` is not the optimum by the package's own rule for
points, by more than the gap, and one model has two optima. Against that: every one of the 39 values lies between the optimum as
written and the optimum of the widened model (7 strictly between; in 32 the model as written is infeasible for HiGHS at 1e-9);
**no `.optimal` answer of the 24,336 in this review is worse than the optimum as written by more than the gap, in any family**;
none of 24,424 returned points is rejected by the checker; and on the five families with nothing on an edge all 11,200 answers
are HiGHS's. The question underneath is the owner's: which reading `.optimal` promises. HiGHS, the reference for such picks,
judges its LPs and its incumbents by one set of tolerances and answers 12.0 on seed 52 and "infeasible" on 63.

### F2. High by the letter, and not in the group's code: the default search fails on a model of 6 columns and 5 rows

RAN. Model 131 of my family `wide` (entries from 0.0008 to 7.4 million in one matrix): `.numericalFailure("the root LP did not finish
within its iteration limit")`, no node, in all 12 searches I ran it in (both engines, deterministic and three workers, both
gaps, with propagation and with cuts). HiGHS: -2.9283112893998 at both tolerances, at a point the checker accepts. 1 of 240 models of that
family, none of the 3,260 other models with integer columns. It is the root LP of the node engine: nothing of TRE-01 has run yet.
Test: `ReviewTRE01GroupFindingTests/theRootLPOfASmallBadlyScaledModelFinishes` (RAN red in build 6, 2 issues, one per engine).

### F3. Medium: a time limit that ends the second solve of a pure LP is reported as a numerical failure, and its point is dropped

RAN (scripted engine) and read (`BranchAndBound.runSearch`, the block for a problem without integer columns). When the root's point
is going to be refused and the second whole solve is stopped by the clock, the answer is "the returned point failed its final
check": with `.feasible(stoppedBy: .timeLimit)` and the optimum in hand the point is lost, and with `.noSolution(stoppedBy:
.timeLimit)` a caller who would give more time is told of a numerical failure. In the tree the same stop is a stop. The green test
`FinalCheckRootTests.aWholeSolveThatIsNoBetterLeavesTheFailure` holds today's answer for both statuses. Medium and not high: it
needs a refused root point and a clock that ends inside the one extra solve, and that solve ran once in my 1,840 pure LP searches.
Test: `…/aPureLPWhoseSecondSolveIsStoppedByTheClockAnswersWithTheStop` (RAN red, 3 issues).

### F4. Medium: the regular test of row TRE-01.7 holds a list that the repairs made false; the row itself holds now

RAN. `NodePropagationTests.numericalFailuresMeasured` is `[27, 57]`, and `propagationKeepsTheOptimum` expects exactly these models to
end `.numericalFailure` with the option on ("a model that joins or leaves this list turns the test red"). Since the repairs both are
`.optimal` with the option, at the objective of the search without it (586.9662419268603, 509.94404496552164; both engines, with
cuts, three workers). A debug run looks at models 1 to 25 and stays green; a release run looks at all 100 and is red by the list
(read: `#expect(failed == Self.numericalFailuresMeasured.filter { models.contains($0) })`; not run in release). The step-6 finding
test `NodePropagationFindingTests/propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays` **passes now** (RAN, build 6, debug, all
100 models: no status and no objective differs, node LPs 7,114 without and 4,469 with, twenty runs alike), so its finding is moot
and its text about 27 and 57 is false. Test: `…/theModelsListedAsFailingWithTheOptionStillFail` (RAN red, 1 issue).

### F5. Low: two clauses of the repairs are held by no stable green test (mutants 1 and 2 live)

RAN (section 7). (a) With "the integer columns of the expanded point are whole" taken out of `TreeSearch.takenAsTheFinalCheckDoes`,
all 118 tests keep their colour. The clause can only act behind `presolve: .reduce`, where the expansion computes integer columns.
(b) With `kept = objective` in place of `min(bound, objective)` in `leftUnresolved`, a leaf whose checked bound is lower than its
point claims the point's value as its bound: no stable green test turns red (`theBoundOfATakenLeafIsAtMostItsPointsObjective` asks
the other direction only); the mutant shows in the issue count of a test that is red anyway (15 to 18). No test written: a test of
either clause is green today, and whether it notices the mutant needs a build I no longer had.

### Seen and not graded (no test)

- `SearchRepairTests/searchesWithAnUnresolvedLeafAgree` is red now and then (3 of my 9 runs of that filter, among them the run on
  the restored sources: two-thread runs both `.optimal` with another objective than the deterministic run). `rep-search3/REPORT.md`
  names it ("by the order of the threads") and gave it a twin; the list of 31 red names does not hold it. Read: with `k: 2` its two
  leaves are worth 0.9999994 and 1, inside the gap of each other, so either may be returned.
- **bigside-77** (8 columns, 3 rows): the four deterministic searches stop at my 30 s limit after 18,000 to 27,000 nodes with
  bounds of 250 to 285 against 515; the two with three workers prove 515 after 85,000 nodes in 17 to 20 s; HiGHS proves 515. A
  debug build and a limit of my own, so I do not call it a search that does not end; it may be that of `SearchEndsFindingTests`.
- **Without proof where HiGHS has the optimum at both tolerances**, family `cancel` at the default gap: 5 of 480 searches
  (`.feasible(stoppedBy: .searchExhausted)`: models 41 and 125 with both engines, 128 with the dual). 54 answers of the review
  carry the warning "a proven bound of … is above the incumbent's objective": a point taken by the checker's rule is better than
  what the rest of the tree proved by the narrower rule, and the search then answers `.feasible`, never `.optimal`. At gap 1e-9:
  39 more (hair 24, cancel 15), honest there, since checked bounds are about 1e-6 loose.
- **HiGHS is no clean reference on the edge families**: on `wide` its presolve calls models infeasible that have an exactly
  feasible point (wide-89, 62, 158), and on planted model 608 it answers both ways within 5 % of one tolerance.

## 2. The repair passes, RAN on families of my own (items 2 (b), 2 (d) and 3 of the brief)

**Edge families, 2 (b):** five families of 240 models (`wide`, `cancel`, `hair`, `bigside`, `edgeinf`; `G/scratch/gen.py`), 6
configurations = 7,200 searches (`python3 -I -B G/scratch/totals.py`; per answer in `out/<family>-analysis.txt` and
`out/<family>-readings.txt`).

| What | Count |
|---|---|
| returned points the checker rejects | 0 |
| `.infeasible` where HiGHS has an accepted optimum at both tolerances | 0 |
| `.optimal` worse than the optimum as written by more than the gap | 0 |
| `.optimal` at HiGHS's value (default or 1e-9) to the gap | 4,924 |
| `.optimal` where HiGHS has no optimum and the point is accepted | 58 |
| `.optimal` better than both HiGHS values, point accepted | 14 |
| `.optimal` worse than an accepted point of HiGHS by default | 102 |
| failures (wide-131, F2) | 6 |

The 102: 62 on `hair` where the search's rule refuses HiGHS's point (the search is right by its rule, HiGHS by the checker's);
24 on hair models 42, 72, 153, 237 where the answer is the optimum as written; 6 are hair-225 (F1); 6 on cancel-191, where
HiGHS's point has an integer column a hair off whole and the package asks integers exactly whole (the known choice);
edgeinf-134 three and edgeinf-175 one (F1). Of the 14 better than HiGHS, the 8 with the event are cancel-34 and cancel-128 (F1).

**Answers with the event**, the planted family and the five edge families, 15,200 searches: 485. 18 at HiGHS's value at 1e-9, 242
at HiGHS's default value only, 180 where HiGHS has no optimum at either tolerance, 35 at a value HiGHS has at neither tolerance
(24 planted, 8 cancel, 3 edgeinf), 10 `.feasible`. The checker's rule is on the side of the returned point in all 485 (it accepts
it); where HiGHS has a better point by default, it accepts that one too.

**Healthy searches lost: 0.** On the five families with nothing on an edge (`mixed` 400 models, `small` 300, `pureint` 200,
`eqmixed` 200, `infeas` 200): 11,200 searches, 9,400 `.optimal` at HiGHS's value and 1,800 `.infeasible` as HiGHS. One event
(mixed-348 with cuts: a leaf the rule for incumbents refused is taken by the checker's rule, and the answer is the optimum
589.7013438318596 of HiGHS and of the search without cuts: the decision rescued a healthy leaf there).

**The second whole solve, 2 (d)** (`count` word of the probe): 0 whole solves in 2,680 searches of `eqmixed`, `pureint`, `mixed`,
`small`, `bigside`; `wide` 14 of 480 searches (16 solves, 43 of 2,034 LP iterations), `cancel` 22 of 480 (52 solves, 201 of 6,953);
pure LPs: 1 second solve in 1,840 searches (lpwide-29, dual, 4 iterations; the answer is HiGHS's). 1,832 of the 1,840 pure LP
answers are HiGHS's to the gap; the 8 others had no second solve. Read: the second answer replaces the first only where it is
closer by the final check's measure. I found no case where it replaces a right answer by a worse one; F3 is the limit ending
inside it.

**`nodePropagation: true` against `.none`, item 3** (`python3 -I -B G/scratch/npcmp.py pureint eqmixed infeas mixed wide hair`):
1,480 models, 4,960 pairs (primal and dual on all six families; with cuts, and with three workers at gap 1e-9, on the first
four) and 1,480 searches with the option run three times.

| What | Count |
|---|---|
| status differs | 0 |
| `.infeasible` with the option, `.optimal` without | 0 |
| both `.optimal`, objective equal to 1e-9 | 3,917 |
| both `.optimal`, inside the default gap but not 1e-9 | 21 |
| both `.infeasible` / both the failure of wide-131 | 1,020 / 2 |
| three runs that are not one search to the bit | 0 of 1,480 |

The 21 are 5 `mixed` models (22, 115, 123, 130, 257) and 2 `hair` models at the default gap; at gap 1e-9 none differs. Nodes closed
by propagation: 1,216. Nodes and LP iterations with the option against without: `pureint` 1,711 / 2,400 and 9,606 / 12,796,
`eqmixed` 2,817 / 4,579 and 16,197 / 21,713, `mixed` 21,337 / 23,927 and 159,074 / 164,633. On the planted mixed family the option
turns admitted models `.infeasible` (5 to 6 models per configuration: the known red
`aModelWithAnAdmittedPointIsNotInfeasibleWithPropagation`, counted, not new).

Green tests (RAN, builds 5 and 6): `ReviewTRE01GroupConfirmationTests/propagationChangesNoAnswerOnTheReviewsFamily` (60 models of a
family no test of the group uses, 12 without a point, 122 nodes closed by propagation),
`…/runsWithTheOptionAreOneSearchAndTheOptionOffIsTheSearchWithoutIt`,
`…/everyOptimalAnswerOnThePlantedModelsIsAPointTheCheckerAccepts` (seeds 1 to 100, both engines, 140 `.optimal` answers),
`…/thePlantedPointsPassTheRuleForIncumbents`.

## 3. The rows against the code after the repairs (read; lines of `G/pkg/Sources/ZTronLPBranchAndBound`)

| Row | Holds | Where, and what differs |
|---|---|---|
| TRE-01.1 | yes | `BranchAndBound.swift` 98 to 123: four flags, all `false`, `static let none`; `search` before `gap` in both initializers (419, 1313). |
| TRE-01.2 | yes | `SearchTree.swift` 238 to 243, 741 to 765. One call raises the version by 1 whichever sides moved. The snapshot also carries the cutoff. |
| TRE-01.3 | yes | `BranchAndBound.swift` 912 to 917 and 1126 to 1136, after the cut loop (844); work limit 10 times the nonzeros (`Constants.swift` 74). The `.infeasible` is the propagator's claim, not confirmed by an LP (the code says so). |
| TRE-01.4 | in substance | `TreeSearch.offer` 949 to 978: `rootFixings(below:)`, then `tightenGlobal(_:below:)`. Since `rep-tre1` it measures from the checked bound, not from the root's `NodeState` as worded. With cuts it fixes nothing (open step finding). |
| TRE-01.5 | yes | `WorkerScratch` 67 to 74; `propagateNode` 465 on: refresh, `mark`, `setBounds` per change, `propagate`, `nil` closes the node. |
| TRE-01.6 | yes | `TreeSearch.swift` 296 to 298: integer tightenings into `changes`, continuous ones into `lpChanges` only. |
| TRE-01.7 | yes, now | RAN in debug on all 100 models (F4): status and objective agree to 1e-9, node LPs fall from 7,114 to 4,469. The regular test of the row is wrong for a release run (F4). |

`propagateRoot`, `merge` and `tightenGlobal(column:lower:upper:)` are byte for byte those of kit TRE-01.7: the repairs did not touch
the group's own functions. The tree holds TRE-02's code beside them (`dualProofs` in `propagateNode`); that group is not mine.

## 4. Cost with the option off, and bit for bit (item 4)

Read, not measured by me (no build of the code before the group within six builds). From the group itself a search with every
option off gets one test `if options.nodePropagation` per node and one more argument of `tree.finish`. From the repairs it gets, per
expanded node, `lp.applying(lpChanges ?? changes).checkedReducedCosts(…)` (one pass over the matrix), `offIntegerColumns`, the test
of `result.isUnproven`, and a whole solve where a node is cut off by a bound more than 1e-6 relative below the cutoff.
`rep-tre1/REPORT.md` measured it: 150 pure integer models, nodes and iterations identical, CPU +2.7 to +7.9 % in a debug build on a
loaded machine, and says "Not measured in release". **Nobody has measured it in release.** RAN: default, `.none` and
`SearchOptions()` give one fingerprint (my confirmation test), which says the option is off by default and says nothing about the
code before the group: bit for bit against that code was not checked.

## 5. The decisions `rep-search3` took alone

1. **A leaf's point is an incumbent where its integer columns are whole and the checker's rule accepts it: the owner must say.**
   It lost no healthy search (0 of 11,200) and rescued one, but it put a third rule for points into one search, and since then
   the search answers `.optimal` on values no reading has: 11 of the 39 of F1, and cancel-34 and cancel-128, where HiGHS agrees
   with itself at both tolerances and the package now says 12.48 for 21.46 and 8.93 for 29.93. I would keep the point and not the
   word `.optimal` while other leaves of the same tree were closed by the narrower rule.
2. **The bound of such a leaf is min(checked bound of the leaf, objective of the point): keep.** No `.optimal` of 24,336 has a bound
   past its objective, and where the rest of the tree proved more than the taken point allows the search answers `.feasible` with
   a warning (54 answers); but the half that matters, that the lower checked bound is the one kept, is held by no stable green
   test (F5).
3. **An LP whose checked bound is more than 1e-6 relative below its objective is solved once more, whole: keep.** It costs nothing
   on healthy families (0 solves in 2,680 searches) and 2 to 3 % of the LP iterations on the two edge families where it runs;
   mutants 3 and 4 are noticed by 8 and 2 tests.
4. **Of two solves of a pure LP the closer one is the answer: keep, and change what a limit inside the second solve returns (F3).**
   It ran once in 1,840 pure LP searches, and the answer was HiGHS's; mutant 5 is noticed by 2 stable tests.
5. **The new public kind `DefenseEvent.Kind.pointRulesDisagreed`: the owner must say.** It is public surface (14 kinds, the
   specification lists 13) and the panel runner needs a line for it. It marked 11 of the 39 answers of F1 and not the other 28,
   so it is a record of decision 1 and not a sign of the class.

## 6. The eleven open findings of the step reviews (item 5)

RAN in build 6 on the restored sources (`swift test --skip-build --filter 'ReviewTRE01Step[1-6]FindingTests|NodePropagationFindingTests'`,
17 tests, 11 red; `G/scratch/run-item5.log`). **All eleven are still red**, ten for their own reason and
`theTheoremNamedForTheWorkLimitExists` in my tree for a file the tree does not hold (read in the repository instead:
`N8_work_limit_stop` is no theorem of `verification/lean/NodePropagation.lean` and `TreeSearch.swift` still names it).

- **Made worse by the repairs: none.** The repairs did not touch the functions the eleven are about (section 3).
- **Made moot by the repairs: none of the eleven.** The six other tests of those suites are green
  (`propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`, `noMixedModelEndsInANumericalFailureWithPropagation`,
  `theGlobalFixingReadsTheReducedCostsOfTheCheckedBound`, `aBoundWrittenWithSevenDecimalsDoesNotEndTheDefaultSearchInAFailure`,
  `anUnboundedModelStaysUnboundedWithPropagation`, `theFixingAtTheNodesKeepsTheOptimumWithTheOptionOff`); the first is the row's
  own, which step 6 wrote red and the repairs turned green (F4).
- **To grade higher: none.** Six are wording (`theOneColumnCallAsksForBoundsThatHoldForEveryPoint`,
  `theDocOfNodePropagationPromisesAFixingAtEveryIncumbent`, `theOptionSaysThatCutsSwitchTheGlobalFixingOff`,
  `theLengthOfANodesChangesIsDescribedAsItIs`, `theCutLoopStillNamesTheRenamedMethod`, `theTheoremNamedForTheWorkLimitExists`), two
  are costs (`theCostOfTheGlobalFixingGrowsWithItsColumns`, `handingBackTheTightenedColumnsIsLinearInThem`), three are behaviour with
  the option on (`thePropagationAtTheRootEndsAtTheDeadline`, `theWarningBlamesNoRowThatHoldsEverywhere`,
  `aRaisedStopEndsTheRunOfNodesClosedByPropagation`). In 4,960 pairs with the option on I met no wrong answer that any of them
  would explain.

## 7. Mutants (item 6)

Seven switchable mutants on the repairs' code (`python3 -I -B G/scratch/mutate.py apply`, each behind `TRE01_MUTANT=<k>`), one
build, then `swift test --skip-build --filter 'SearchRepair|FinalCheckRoot|NodeFixing|CheckedNodeBound|UnverifiedNodeClaim|UnverifiedRootClaim|ReviewTRE01Group(Finding|Confirmation)|ReviewTRE01Step4'`
(118 tests in 17 suites; with no mutant 20 red tests, 95 green, 128 issues; `python3 -I -B G/scratch/mutcmp.py`).
`searchesWithAnUnresolvedLeafAgree` is left out of the counts: it is red now and then without any mutant (section 1).

| Mutant | Green tests that turn red |
|---|---|
| 1. `leftUnresolved` keeps the point's objective, not the minimum with the bound | **0** (F5) |
| 2. the leaf rule without "integer columns whole" | **0** (F5) |
| 3. `isUnproven` always false | 8, among them `anUnprovenLeafIsSolvedOnceMoreWhole`, `thePureLPOfThreeRowsIsAnsweredWithItsOptimum` |
| 4. the `.cutoff` case without the whole solve | 2: `aNodeCutOffWithoutAProofIsSolvedWhole`, `aNodeIsNotCutOffAgainstTheEnginesOwnMultipliers` |
| 5. a pure LP takes the second optimum although it is worse | 2: `theCloserOfTwoPointsIsTheAnswerAndSaysWhatItMisses`, `anUnprovenRootWithoutABetterAnswerIsFeasibleAndNotOptimal` |
| 6. `highest()` is the floor of the room at a bound that is not whole | 6, among them `theNodeRuleDoesNotFixFromABoundThatIsNotWhole` |
| 7. `summary()`: an unresolved leaf without a point is no failure | 2: `aSearchWithALeafBothRulesRefuseAndNoPointIsAFailure`, `theTreeCountsTheUnresolvedLeavesByItsLastIncumbent` |

None of my own tests notices a mutant: they hold answers on models, and no mutant moves those models. The sources were restored
and compared after the runs (`sources equal G/ref`, `G/scratch/job5.out`), and build 6 was made on them.

## 8. What is sound, with counts

- 0 of 24,424 returned points rejected by the checker; 0 of 24,336 `.optimal` answers worse than the optimum as written by more
  than the gap; 0 `.optimal` with a bound past its objective.
- On the five healthy families all 11,200 answers are HiGHS's; no healthy search lost to the repairs, one rescued.
- `nodePropagation`: 0 status changes and 0 lost optima in 4,960 pairs on 1,480 models, with cuts and with three workers; 0 of
  1,480 triple runs differ; row TRE-01.7 holds as worded on its 100 models in debug.
- The second whole solve: 0 on healthy models, 1 in 1,840 pure LPs, 2 to 3 % of the LP iterations on `wide` and `cancel`.
- Five of seven mutants on the repairs' code are noticed by the repairs' own tests.
- Rows TRE-01.1 to TRE-01.6 hold by reading (TRE-01.4 in substance); four confirmation tests green.

## 9. What was not checked, and what is owed

- No release build: every count is of a debug build. `propagationKeepsTheOptimum` was not run in release (F4 is read there).
- The cost against the code before the group, and bit for bit against it (section 4): read only.
- The rows clause by clause: by reading; their own tests were not run again one by one beyond the filters named here.
- `rep-search3/REPORT.md` was read in full; `rep-tre1/REPORT.md` to line 110 and in its cost section; `rep-tre1b/REPORT.md` in its
  headings, "Finding 1" and the measured option. No Lean file was opened beyond a search for theorem names; nothing was compiled.
- Models of more than 18 columns, MIPLIB, and searches longer than 30 s.
- bigside-77, the unproven answers of `cancel` and the test that is red now and then: seen, not followed to their cause.
- The 31 known red names and the finding of `ThinFallSearchFindingTests` were not looked for again.
- **Owed, for want of a seventh build:** a failing test for cancel-34 and cancel-128 (F1), and tests of the two clauses of F5.

## 10. Files

- `G/report.md` (this file), `G/review.log` (the test runs as printed, 1.2 MB), `G/ReviewTRE01GroupTests.swift` (a copy of the
  test file, which stays in `G/pkg/Tests/ZTronLPBranchAndBoundTests/`: suite `ReviewTRE01GroupFindingTests`, 6 tests, 19 issues,
  all red; suite `ReviewTRE01GroupConfirmationTests`, 4 tests, all green).
- `G/scratch/`: the probe (moved out of the tree), the generators and analyses (`tk.py`, `gen.py`, `readings.py`, `totals.py`,
  `npcmp.py`, `witness.py`, `mutate.py`, `mutcmp.py`), the models, HiGHS's answers (`ref/`), one line per search (`out/`), the
  logs, and my note from the hold (`HELD-at-the-hold-of-18-53-UTC.md`, out of date).
- At the end: `diff -rq G/pkg/Sources G/ref/Sources` prints nothing; no job of mine runs; the build lock is not mine.
