# Group UNB-01 — review of the whole group

Reviewer of the group, 2026-12-22. Tree: `group/tree`. Test file:
`group/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01GroupTests.swift` (14 tests: 4 red in
`ReviewUNB01GroupFindingTests`, 10 green in `ReviewUNB01GroupConfirmationTests`; 10 to 14 s
of tests in debug, 13 to 18 s wall, over five runs; output in `group/review.log`). Nothing is repaired. The findings of
the four step reviews are not repeated; where this report measures them further it says so.

"Ran" means I ran it; "read" means I read the code and did not run it.

## Findings

### 1. High — a bounded model is answered `.unbounded`: the ray is a ray only within the tolerance

- Where: `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` 533 (the call) and 941
  (`problem.rayCheck(ray)` at the default tolerance 1e-7); the warning text at 908–912 says
  "prove the model unbounded". It is the author's open choice 3 ("they differ on 0 of my 9
  models").
- The model: min −1e-6·x, x − w = 0, (1 + δ)·x − w − y ≤ 0, δ = 1e-11, x ≥ 0 integer, w ≥ 0,
  y binary. The rows give δ·x ≤ y ≤ 1, so x ≤ 1e11 and the optimum is −1e5 at (1e11, 1e11, 1);
  that point's rows are exact in doubles and the incumbent rule admits it.
- What happens (ran): `BranchAndBound()`, `BranchAndBound(engine: Simplex(.dual),
  deterministic: true)` and `Automatic()` answer `.unbounded`, point (0, 0, 1), ray (1, 1, 0).
  The ray's activity on the second row is 1.0e-11 where a ray's is at most 0. `rayCheck` at
  the default passes it; `rayCheck(tolerance: 0)` refuses it with the excess 1.0e-11. The
  answer's point moved 1e13 along the answer's ray has the row activity 99 and the incumbent
  rule refuses it. Same for δ = 1e-12, 1e-13, 1e-14 and for cost 1.
- Where the line is: for δ ≥ 1e-10 the answer is `.optimal` (the simplex's second ratio pass
  finds the pivot of size δ and hands over no ray). `rayCheck` itself passes the direction for
  every δ up to 2e-7 (a row's activity against 1e-7 times the row's terms), so it is no second
  line behind the engine: it tolerates, per row, an activity of 1e-7 of the sum of the row's
  terms on the ray scaled to largest entry 1, and per column an entry of 1e-7 against a bound.
- Before the group: `.infeasibleOrUnbounded` (the model is neither, but the status claimed
  less). The LP engines call the relaxation `.unbounded` too; that is not the group's.
- HiGHS 1.16.1 on the same file: "Unbounded" with presolve off (also for δ = 1e-10), "Primal
  infeasible or unbounded" with presolve on. So this is HiGHS's pick as well.
- Smallest repair, three ways, with their price:
  (a) keep the answer and put the measured excess in the warning, without the word "prove"
  where `rayCheck(tolerance: 0)` fails: refuses no healthy case;
  (b) check at tolerance 0: refuses healthy answers. Measured on my family: 7 of 567 true
  `.unbounded` answers have a ray that is exact only after scaling to whole numbers
  (entries such as 92/101);
  (c) a tolerance near rounding (for example 1e-12 of the row's terms) narrows the gap to
  δ below about 2e-12 and still does not close it.
- Test: `aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded` (red). The
  healthy side is pinned green in `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine`.

### 2. High — a model without an integer point is answered `.unbounded`: the "feasible point" misses a row of whole numbers by 1

- Where: `BranchAndBound.swift` 892 (the point is admitted by `IncumbentRule.admits`); the
  cause is in `Sources/ZTronLPBranchAndBound/IncumbentRule.swift`, the row allowance
  `feasibility * unit + roundoff * magnitude[i]` with roundoff = 1e4 ulp = 2.2e-12.
- The model: min −x, 2x − 2y = 1, x, y ≥ 1e12 integer (step 3's model moved away from zero).
  No integer point: the left side is even.
- What happens (ran): `BranchAndBound()` and the deterministic search answer `.unbounded` at
  the root in under 1 ms, point (1e12 + 1, 1e12), on which the row reads 2; the answer's
  `violation.rows` is 1.0. Every term is a whole number below 2^53, so the activity is exact.
  Measured `.unbounded` for bounds 1.2e11, 2e11, 5e11, 1e12, 1e13, 1e15 (the allowance
  reaches 1 at about 1.13e11); at 1e11 the search does not end. Without heuristics the
  search does not end either (the rounding heuristic is what offers the point).
- Before the group: `.infeasibleOrUnbounded`, which is true.
- HiGHS: "Infeasible" (presolve on), "Primal infeasible or unbounded" (presolve off).
- Smallest repair: in the incumbent rule, not in the group (finding 4). In the group alone:
  none that keeps seed 20084 (below), whose true answer rests on a point 6.1e-5 off a row.
- Test: `aPointThatMissesARowOfWholeNumbersByOneDoesNotMakeAModelUnbounded` (red).

### 3. High — the same with ordinary numbers and the default cuts: `.unbounded` at a "point" near 1e15

- Where: `BranchAndBound.swift` 892 again; `cuts: .default` is not the strategy's default
  (`Automatic(cuts: .default)` passes it on).
- The model: seed 434 of my family A, as drawn: six columns, three rows, coefficients between
  0.1 and 5, bounds between −2 and 2 or none. Its first row is
  −0.1·x0 + 0.3·x4 + 0.4·x5 = −1.15 on integer columns: ten times the left side is whole, ten
  times the right side is −11.5, so no integer point comes nearer than 0.05. HiGHS:
  "Infeasible", for the model and for its zero-cost form.
- What happens (ran): `BranchAndBound(cuts: .default, deterministic: true)` answers
  `.unbounded` in 14 ms with the point (0, 0, 1.07e15, 0, −7.57e14, 5.68e14), on which the row
  reads −1.4375. The search for a point went there, and the incumbent rule's allowance
  (2.2e-12 of the row's terms, 4.5e14, so about 1,000) took it. Without cuts the model is not
  decided in 1,500 nodes in the ten other configurations.
- How common: 1 of the 158 models of family A with an unbounded root. None on family C (547
  such models, with an oracle) and none on family B (160), both run with cuts.
- Before the group: `.infeasibleOrUnbounded` with cuts too, which is true.
- Smallest repair: the incumbent rule's (finding 4).
- Test: `withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutIntegerPointsUnbounded` (red).

### 4. Not the group's, and the cause of findings 2 and 3 — the incumbent rule admits a point that misses an exact row by 1

- Where: `IncumbentRule.swift`, the same line. From a row whose terms sum to 4.5e11.
- Ran: min x + y on the rows of finding 2 (the root is not unbounded) is answered `.optimal`
  at (1e12, 1e12); HiGHS: "Infeasible". On my family with an oracle, two models without a
  point are answered `.optimal` with the default cuts, at points near 9e15 (seeds C517,
  C1269 in `group/scratch/oracle-1.txt`); their roots are not unbounded.
- Read, not run on the base files: this path is the one the fingerprints show unchanged, so
  it was so before the group.
- Smallest repair: an allowance that follows the rounding error of the sum (a few ulp times
  the terms: about 1e-3 at 1e12, which refuses a miss of 1 and admits seed 20084's 6.1e-5 at
  5.2e11) in place of 1e4 ulp. That weakens by the measured error and refuses no case I have.
- Test: `theIncumbentRuleRefusesAPointThatMissesAnExactRowByOne` (red).

## The judge-first points

### 1. A false answer

Three, findings 1, 2 and 3. Otherwise none (ran):

- Family C, with an exact oracle (enumeration, a gcd certificate, an exact whole-number ray
  test), 1,500 models, 8 configurations (default, deterministic, dual, `.reduce`, cuts, plain
  branching without heuristics, no presolve rule, interior point), node limit 2,000: 547
  models with an unbounded root. Behind it: feasible → `.unbounded` 230 of 230 in each
  configuration but `.reduce`; infeasible → `.infeasible` 306 or 307, the other 10 or 11
  `.infeasibleOrUnbounded` at the node limit; no false `.unbounded`, no false `.infeasible`.
  With cuts, 5 points of `.unbounded` answers miss a row by 1e-9 to 2.2e-8 on a continuous
  column: within the incumbent rule's 1e-7, not exact.
- Family B (whole numbers, 160 models, 7 configurations) in the test
  `everyDefiniteAnswerBehindAnUnboundedRootCertifiesItself`: 567 `.unbounded`, 72
  `.infeasible`, none wrong.
- Family A has no oracle. Its `.unbounded` points were scanned: one has entries beyond 1e6
  (finding 3); on the others the rule's allowance is its tolerance, 1e-7. Its one model with
  a new `.infeasible` (A7, 7 configurations) is infeasible by HiGHS too.
- Seed 20084: the answer `.unbounded` is true. The model has its anchor, exact to the last
  bit; the ray is the continuous column 5 alone and passes at tolerance 0. The point returned
  without M2 misses a row by 6.1e-5 where the row's terms sum to 5.2e11: one unit in the last
  place (1.2e-16 of the terms). Test `seed20084IsUnboundedAndItsPointIsOneWithinOneUnitInTheLastPlace`.
- Rule P4 with `presolveRules` lacking `.integerRounding` and zero costs: no false
  `.infeasible`. `dominatedColumnsAsBounds` leaves a fractional bound alone (read,
  `PresolveRules+MILP.swift` 619) and both presolve modes return the point (1, 0, 0) (ran).
  Test `withoutIntegerRoundingAFractionalBoundIsNotTakenForAPoint`.

### 2. The search without a limit of its own — what the group does to the default search

Grade for the group: **high**, as the step 3 review graded it, and it reaches the front
door: `Automatic()` chooses `.branchAndBound` for every model with an infinite bound
(`CPSAT.accepts` needs finite bounds), so the facade is hit exactly as `BranchAndBound()` is.
A portfolio of two branch-and-bound members ran to its 1 s limit on step 3's model (ran).

**Which models do not return now without a caller's limit, and returned at once before.**

- *No integer point, and integer columns the rows do not bound.* Step 3's model: 4,155,092
  nodes in 120 s with one node open, so the memory budget (6,144 MB here) has nothing to end
  it with. In
  family A (generic mixed models) 5 of the 158 models with an unbounded root (3.2 %): A32,
  A40, A201, A220, A434; HiGHS calls each infeasible in 0 or 1 nodes. In family B's kind
  without a point, 61 of 99 are open at 2,000 nodes in every configuration (38 proved, the
  longest proof 1,795 nodes).
- *A point exists and the zero-cost search does not find it.* It depends on the number of
  workers. Family B, 731 models with a point, 5,000 nodes: 0 open on 8 workers (the default
  here), 6 on 2, 25 on 1 (3.4 %), 25 with `deterministic: true`. Family A: 1 of 158 (A47,
  deterministic; a parallel run decided it). Step 2's model: with all threads 184, 1,279 or
  2,235 nodes in some runs and none in 221,000 nodes in another; deterministic, none in 3 s.
  The step 2 review measured 2 of 150.

**What a caller sees.** `.started`, then nothing: no `.nodes` event (the search is
silenced), no incumbent, flat memory; at a limit `.finished` with the old answer and the old
warning, and counts of 0 nodes and 0 iterations. Test
`whatACallerSeesOfASearchForAPointThatDoesNotEnd`. Liveness rule L3 words termination "by
finite domains, node limit and gap", so its letter is not broken; before the group these
models returned at once all the same.

**HiGHS.** It never searches behind an unbounded root LP (`highs/mip/HighsMipSolverData.cpp`
2118–2122): "Unbounded" if it already holds a solution, else "Unbounded or infeasible", at
once. Step 3's model: "Infeasible" by presolve; with presolve off "Primal infeasible or
unbounded" after 1 node. Step 2's model: "Primal infeasible or unbounded" with presolve on
and off.

**The repairs, measured** (release, family B and the two reviewers' models; the pinned slice
is in `theSearchForAPointOnTheReviewsFamily` and `theReviewersTwoModelsUnderEachRepair`):

| Repair | Models without a point | Models with a point | Step 3's | Step 2's |
|---|---|---|---|---|
| None (the group) | 61 of 99 open at 2,000 nodes | open: 0 / 6 / 25 of 731 on 8 / 2 / 1 workers, 25 deterministic | does not end | luck with threads; never deterministic |
| A budget of 1,000 nodes, then the old answer | all end; 2 of 38 proofs lost | lost beyond the open ones: 0 / 4 / 1 | old answer after 0.02 s (debug 0.13 s) | old answer |
| Costs bounded below on the box | 60 of 99 open at 2,000 nodes | open: 0 / 0 / 0, at most 423 nodes; **51 deterministic** | does not end | 42 to 46 nodes; never deterministic |
| Both | all end | 0 lost on any worker count; deterministic 52 of 731 undecided | old answer | found; deterministic: old answer |

- The budget is §9.5's third row ("at a limit"), so the table stands. A budget of 100 nodes
  loses 16 of 731 on 8 workers. A node budget is not a time budget: searches of 20,000 nodes
  took 22 to 67 s on deep dives.
- The costs bounded below help the default node selection only. With `deterministic: true`
  (depth first) they make it worse: 51 open against 25. They never end a model without a
  point.
- Smallest repair that keeps the table and the healthy cases: the budget, with zero costs
  kept for the deterministic search and the costs bounded below for the other. Whether the
  budget should bind when the caller gave a limit of their own is the owner's choice.

### 3. Unchanged elsewhere

Sound (ran). Family A, 600 seeded mixed models, 11 configurations (primal and dual, both
presolve modes, cuts off and on, deterministic with 1 and 4 threads, not deterministic with 1
and 4), node limit 1,500, the scratch copy built with the `base/` files and with the group's:
of the answers behind a root that is not unbounded, 5,073 are the same to the last bit
(status, objective, bound, point, nodes, open nodes, LP iterations, incumbents, root
iterations, warnings, events) and 1 to 1e-9 (a parallel run); none differs. 111 of them are
pinned by hash in `answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup`. Behind an
unbounded root: 1,044 lines went from `.infeasibleOrUnbounded` to `.unbounded` (one of them
falsely: finding 3), 7 to `.infeasible` (true).

### 4. Every path to the new code

- Facade and portfolio (ran, `group/scratch/paths-1.txt`): `Automatic()`, with cuts, with 1
  thread, `Conditioned(Automatic())` and portfolios in both orders answer `.unbounded` with
  the point on the group's first model. Not pinned by a test: my test file's target does not
  see the facade.
- `.reduce` against `.boundsOnly`: never a contradiction on 600 + 1,500 + 160 models. `.reduce`
  decides none behind an unbounded root (151 of 600 models differ in being decided).
- Interior point as the ray's source, family C: 230 of 230 feasible models `.unbounded`, 306
  infeasible ones proved and 11 at the node limit; its fractional ray on B3.7 is a ray.
- Warm start: not read by the search (read). Cuts: as above. Node limit 0 and 1: the old
  answer at once (test `nodeLimitsAndARestartOnThePathOfTheSearchForAPoint`). Time limit 0:
  `.noSolution(stoppedBy: .timeLimit)` before the root. Cancellation: the step 3 review's test.
  Threads: 1, 2, 4, 8. A restart: a point found after 1,009 nodes is taken (same test).
- The runner records the point's violations for `.unbounded`; the panel script accepts
  `unbounded` against the solu file's mark (read; the step 4 review's line 548 stands).

### 5. Other targets

Ran in the tree under a 10-minute watchdog, none killed: the liveness target, 27 tests in 12
suites, passed in 142 s; six integration suites that need no corpus (`CertificateTests`,
`ConstructedOptimaCorpusTests`, `CutsDefaultTests`, `IllConditionedGenericObjectiveTests`,
`IllConditionedTests`, `ReadmeHilbertTableTests`), 14 tests passed with 2 known issues; the
facade's target, 69 tests, 1 failed: `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`, a
finding test of group AUT-01 about CP-SAT, red for its own reason. Corpus and runner suites
skipped.

### 6. The open choices, the eight tests of 5b, the load-sensitive test

Open choices:
1. No limit of its own: not sound as a default; point 2.
2. `.infeasibleOrUnbounded` at a limit with the old warning: sound by the table; the answer
   does not say a search was cut short (low, a second warning).
3. The ray at the default tolerance: finding 1; tolerance 0 would refuse healthy answers.
4. The ray checked on the problem as given: sound; the step 3 review's test tells the two apart.
5. Nothing changes under `.reduce`: sound, both answers true.
6. One point and no other with the option: sound; no other search sets it.
7. The two extra warnings: sound.
8. One `.newIncumbent` event, counts 0: sound; the counts are the step 4 review's finding.
9. The seam's `.feasible` gives the undecided answer: sound.
10. `package` access, the interior point's ray from `crossover`: sound.
11. The edits of the old test: sound.

The eight tests of 5b (read, and run as part of nothing: not re-run by me):
1. `infeasibleAndUnboundedModels`: sound; the model is unbounded along (1, 1).
2. `aTrueClaimOfTheRootStands`: sound, and stronger than before.
3. `aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`: sound; every `.reduce`
   line as it was.
4. `theRecordIsReadInTheOriginalColumnsUnderMaximization`: sound.
5. `theDefaultSearchAnswersAsWithoutM1OnMixedModels`: sound; before the group these pairs had
   no point to compare, so nothing is lost.
6. `theRowsReadingAnswersAsWithoutM1OnMixedModels`: the same.
7. `theDefaultSearchAnswersAsWithoutM2OnMixedModels`: sound; the violation rule is kept.
8. `maximisedModelsAnswerAsWithoutM2`: the same as 5.
Their models have every integer column in a box, so none of them can reach a search that
does not end.

`UnboundedRelaxationTests.aLimitOfTheCallerLeavesTheOldAnswer`: the 10 s bound neither hides
nor shows a delay of the search. Ran alone: 0.504 s, twice. Ran alone with 24 busy processes
on the 8 cores: 0.504, 0.504, 0.511 s. So the search keeps a 0.5 s limit within 11 ms on an
oversubscribed machine; the 15.4 s of the whole-target run (not reproduced by me) is the
test process's own pool, shared with 1,186 other tests. It should assert the status, the
warning and `seconds >= 0.4`, and leave the upper bound to the serialized liveness suite.

## Checked and found sound, with what was run

- Unchanged behind a root that is not unbounded: point 3.
- No false answer on families B and C behind an unbounded root: point 1.
- The table's three rows, the ray's check, the point's second admission, the zero costs, the
  option staying in the search for a point: the mutants below. (The second admission is made;
  what it admits is findings 2 and 3.)
- No recursion: a zero-cost ray fails `rayCheck`'s objective test (read; and mutant m5a).
- Seed 20084, rule P4, node limits, a restart, the interior point's ray: tests named above.

## Mutants

17, compiled into the scratch copy (`group/scratch/pkg`) behind one run-time switch and run
with the group's suite, the four step suites and mine. All killed.

| Mutant | Killed by |
|---|---|
| m1a a point answers `.infeasible` | the group's suite (12 tests) |
| m1b `.infeasible` answers the undecided status | `anUnboundedRelaxationWithoutIntegerPointsIsInfeasible`, `aLimitLeavesTheOldAnswer` |
| m1c a limit answers `.infeasible` | the group's and step 3's (7 tests) |
| m2 the ray is not checked | `withoutARayThatPassesTheAnswerIsTheOldOne`, step 3's `theRayIsCheckedOn…` |
| m3 the ray is checked on the presolved problem | step 3's `theRayIsCheckedOnTheProblemAsGivenNotOnThePresolvedOne` alone |
| m4 the point is not admitted again | step 2's `aPointTheProblemAsGivenDoesNotAdmitIsRefused` alone |
| m5a the search keeps the model's costs | does not end (killed by the watchdog at 240 s) |
| m5b every cost 1 | 4 of the group's and step 2's tests; does not end |
| m5c costs 1e-9 times the model's | **only mine**: the group's and the step suites pass; killer `theSearchForAPointHasNoCostAtAll` |
| m6a the option on in every search | 7 tests, the fingerprint pins among them |
| m6b the tree closes at a root incumbent without the option | `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`, `theTreeClosesAtItsFirstIncumbent`, mine |
| m7 the search gets the whole time limit again | step 3's `theSearchForAPointHasWhatIsLeftOfTheCallersTime` alone |
| m8 the search is not silenced | `theFeasibilitySearchIsSilent` and two more |
| m9 a linear program is searched too | step 4's `aLinearProgramKeepsItsUnboundedAnswer` alone |
| m10 every end without a point is `.infeasible` | 6 tests |
| m11 a point that is not admitted answers `.infeasible` | step 2's `aPointTheProblemAsGivenDoesNotAdmitIsRefused` alone |
| m12 the ray of a reduced problem is read | `withoutARayThatPassesTheAnswerIsTheOldOne` |

## Files

The tree's sources were never edited: every mutant and measurement ran in the copy
`group/scratch/pkg`. `cmp` of `BranchAndBound.swift`, `SearchTree.swift` and `TreeSearch.swift`
in the tree against `group/scratch/orig/` is clean, and the copy's two edited files are the
tree's again (`cmp` clean). No git command that writes; no sub-agent; nothing in `/tmp`; no
job left. Three long runs of mine were stopped by me (two measurements, and 24 load processes
that outlived their measurement by 20 s because of a quoting slip; stopped by process id).

## Not checked

- No release run of my test file: the pins were taken in debug builds.
- No corpus, no MIPLIB runner, none of the solu file's 16 unbounded problems.
- The whole branch-and-bound target was not re-run, only the group's suite, the four step
  suites and mine; the eight tests of 5b were read, not re-run.
- The facade and portfolio facts are from scratch runs, not pinned by a test.
- Finding 4 was not run on the base files.
- Whether the search without cuts reaches such far "points" when it runs long enough was not
  measured (seed 434 without cuts: 1,500 nodes only).
- Finding 1 was not run with the interior point as node engine or under `.reduce`.
- Models of 3 to 8 columns only; thread counts 1, 2, 4 and 8 on one 8-core machine.
- HiGHS's source was read at the lines named only.
- The 15.4 s of the load-sensitive test was not reproduced.
