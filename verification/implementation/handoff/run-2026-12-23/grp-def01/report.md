# Group review of DEF-01 (defense D1, the certified postsolve), row DEF-01.8

Reviewer: `claude-fable-5-2`, 2026-12-24, 04:23 to 05:50 UTC. Everything was built and run in
`/private/tmp/claude-501/s/149215044765/scratchpad/grp/tre02/pkg` (TREE, the owner's checkout as of 04:22 UTC), debug only, every
`swift` command inside a hold of the build lock under the name `g-def01`. Nothing was run in the owner's checkout and nothing was repaired.

**Builds: 5 of 5.** Builds 1 and 2 failed on my own test files (a missing import, a wrong helper name); builds 3, 4 and 5 succeeded.
**Every build had five mutants compiled into three source files behind an environment switch (`DEF01_MUTANT`) that was off in every run
that is counted here.** The three files were put back from `G/ref` after the last build (`diff -r TREE/Sources G/ref/Sources` empty at 05:42 UTC, while the last runs, which build nothing, were still going; the three diffs are kept in `G/scratch/mutant-*.diff`);
there was no build after that, so the binaries in TREE's `.build` still hold the switched-off mutants.

"RAN" means a command of this review printed the numbers; "read" means the code or a document was read and nothing was run.
The commands are in `G/review.log` as they were run; the long outputs are in `G/scratch/out-*.txt`.

## Findings

### Critical

None found in the group's code. Two things for the session to grade itself:

- H1 (b) below: an answer that leaves as optimal and that the checker's rule refuses, where the answer it replaced passed.
- **N1, beside the group and not graded by me: a node engine hands over a bound above the optimum of its node's LP.**
  Found by the audit of point 2, RAN twice (holds 4 and 6, the same numbers). `hard_parallel_35`, node engine `Simplex(.primal)`: at one
  optimal node the engine's optimum is 185.508605542464 and the bound handed over 185.50860271530678 (`Simplex(.dual)` at that node:
  185.50863145676846). The node's LP, written to `G/scratch/exact/par35node.mps`, is worth **185.3278381**: by GLPK's exact rational
  simplex, by both solves of the package without presolve (185.32783814839317), and by HiGHS (185.32783816), whose final basis is
  exactly dual feasible with multipliers below 0.48 and has the exact value 185.327838148381. So this LP is not ill-conditioned at its
  optimum and the bound is 0.18 (1e-3 relative) above what a point of the node costs. A second node, `hard_both8Parallel_35` with the
  dual engine: bound 222.2917979351312, exact optimum 222.2763766. On two other nodes that the audit flagged the exact optimum is above
  the bound and the audit's reference was the wrong one. **No wrong final answer was seen**: all 8 searches on `hard_parallel_35` end
  optimal at 186.58446717, HiGHS says 186.58446705, and over both runs no optimal search is apart from HiGHS by more than 1e-4.
  The engine's own optimum is above as well, with the primal and with the dual node engine alike (with the dual engine the bound
  handed over at that node was not flagged, only the optimum), so it is the node engine's answer on that node and not only a bound made
  from it. The cause was not looked for (no build was left), and neither was whether the
  certified postsolve has any part in it: the node engine's own solve does not go through presolve. It may belong to the passes that
  are not mine (the search's fifth repair pass, `dualProofs`); I report the evidence and leave the grade and the owner of it to the session.
  Test: `ZTronLPBranchAndBoundTests.ReviewDEF01GroupFindingTests/noBoundOfAnOptimalNodeIsAboveTheNodesOptimum`, **written after the
  last build: not compiled and not run**; its body is the compiled audit's own lines for that one search. The compiled audit test
  prints these notes and asserts only that no node was cut off below its cutoff.

### High

**H1. The second solve loses healthy answers, and where it returns one it can be the worse by the checker's rule.**
Tests: `ZTronLPSimplexTests.ReviewDEF01GroupFindingTests/aHealthyAnswerIsNotLostToTheSecondSolve(chunk:)` (8 cases, red) and
`ZTronLPInteriorPointTests.ReviewDEF01GroupFindingTests/aHealthyInteriorAnswerIsNotLostToTheSecondSolve` (red, RAN in hold 6: 160 LPs, 12 second solves, 11 right, 1 lost).
RAN (hold 4, `swift test --skip-build --filter 'ZTronLPSimplexTests\.ReviewDEF01GroupFindingTests'`, 151 s; red again on all 8 cases in hold 6 with the last build):
800 healthy seeded LPs with a known optimum whose coefficients spread over 6 and 8 decades, `Simplex(.primal)` and `Simplex(.dual)` by turns.

- (a) 45 solves are measured as a violation and solved a second time. **17 of the 45 end without an answer**: 16 as
  `noSolution(iterationLimit)`, 1 as the failure "neither the answer of the presolve's postsolve nor the run …"; all 17 are among the
  400 LPs over 8 decades. On 15 of the 17 the first answer, which the solve threw away, has the known optimum to 1e-9 and misses
  nothing by the checker's rule (on the other 2 it is itself refused by that rule, by 9.8e-4 and 2.5e-4), and
  `Simplex(method, presolve: false)` answers 15 of the 17 models right.
- (b) Of the 28 that return an answer 25 are right; **2 return as optimal a point that the checker's rule (1e-6·max(1, |bound|)) refuses,
  where the first answer missed nothing**: seed 871 misses by 0.0034, seed 1398 by 2.95e-5 (objective right to 3e-12). One more (seed 1672)
  is refused by that rule before and after alike (0.0625).
- (c) On 44 of the 45 the `complementarity` that is measured on the problem as given is, digit for digit, what the reduced answer
  violates on the reduced problem (seed 473: 0.0078125 both). The postsolve added nothing: the measure fires on what the engine's own
  answer carries, which the gate of the repair (decision E) was meant to pass.
- The interior point with its default crossover, 160 of the same LPs (RAN, hold 4): 12 second solves, 11 right, 1 lost.
- On the 1,200 LPs over 0, 2 and 4 decades: no second solve at all (RAN twice).

Cause (read, `Simplex+UnscaledCheck.swift` 262–372, `Simplex.swift` near 651): `Simplex.accounts(carried, for:)` holds the measured
`complementarity` against `carriedMissFactor`·`carried.dual`, and the carried answer's dual part is 0 here (its miss is in the
complementarity part), so the gate does not open; it is also asked only where the first answer is near and the reduced problem has no
scaling of its own. The second solve then runs without presolve **and without scaling** with the default
iteration limit, on models that the scaled solve does in a few hundred iterations.
This makes the known low finding `theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst` ("a scaled second solve was not tried") a high one,
and it is what the owner's rule "a defense must not refuse healthy cases" is about: 17 of 400 healthy LPs over 8 decades get no answer
because of the defense (and 5 of 400 over 6 decades are solved twice for nothing).
Why (b) is not graded critical here: the objective is right and the miss is inside the engine's own rule for a row (1e-7 of the sum of
its terms), which is older than the group (L2). By the brief's words "wrong answer leaves as right" it could be read as critical; the
session should grade it.

**H2. Under the `.presolve` audit a healthy solve ends as a numerical failure that names an innocent step.**
Test: `ZTronLPSimplexTests.ReviewDEF01GroupFindingTests/theAuditNamesNoStepOfAHealthySolveOverEightDecades(s:)` (8 cases, all red; RAN in hold 6 with the last build, `--filter 'ZTronLPSimplexTests\.ReviewDEF01Group(Finding|Confirmation)Tests/(aHealthy|rowDEF|aMovedMerged|theAuditNames|healthySolves|theHookAt|aMovedValue)'`, 252 s).
RAN (hold 3, the 300-LP run `theAuditNamesNoStepOfAHealthySolve`, 173 s): of 300 healthy LPs solved by `Simplex(.dual)` with
`context.audit = [.presolve]`, 8 end as `.numericalFailure("presolve audit: …")` (seeds 199, 220, 322, 499, 721, 745, 748, 871, all over
8 decades: 8 of 60; none of the other 240). The number the failure quotes is the reduced answer's own complementarity on the reduced
problem (seed 322: 0.11649601520791691 both; seed 220: 2.063168115795655e-05 both), and the step it names is the last one on 6 of the 8
(step 18 of 19 `duplicateColumns`, 20 of 21 `singletonRows`, 21 of 22 `fixedColumns`, 22 of 23 `slackColumns`, 18 of 19 `dominatedColumns`,
17 of 18 `redundantRows`), which is the one the replay undoes first. Read (`Presolve+Audit.swift`): `auditedExpand` tests the reduced answer with the engine's
reduced costs and every later problem with reduced costs made afresh from the duals, so what the reduced answer carries is laid on the
first step that is undone. On the other 292 the audited answer is bit for bit the plain one. Only with the audit switched on.

**H3 (beside the group: the engine's claim, not the certified postsolve). Healthy LPs over 8 decades end as "an unbounded ray could not be verified".**
Test: `ZTronLPSimplexTests.ReviewDEF01GroupFindingTests/aHealthyModelIsNotLeftWithoutAnAnswerForARayThatProvesNothing(s:)` (seeds 47, 397, 1422, 1747, red).
RAN (holds 3 and 4): 6 of the 2,000 healthy LPs (all among the 400 over 8 decades) end as
`numericalFailure("an unbounded ray could not be verified")`; measured 0, second solves 0, so D1 never ran; the same models are optimal
and right with `presolve: false`. The engine calls a bounded reduced problem unbounded, its ray does not pass the check on the problem as
given, and the solve ends there. Where it meets this group: such an answer is never measured, as row DEF-01.3 says. I did not look
whether a red test of another group already names it.

### Medium

**M1. The interior point keeps the audit's snapshots and nothing reads them (rows DEF-01.7 and DEF-01.8 hold for `Simplex` only).**
Test: `ZTronLPInteriorPointTests.ReviewDEF01GroupFindingTests/underTheAuditTheInteriorPointNamesTheFaultyStep` (red).
RAN (hold 4, `--filter 'ZTronLPInteriorPointTests\.ReviewDEF01Group'`, 93 s): 11 planted faults that the interior point's solve sees; under
the audit a step is named on 0 of them and all 11 are solved again without a name. Read: `auditedExpand` has one caller,
`Simplex.certifiedAfterPostsolve`. The repair of the step-7 review's finding 2 added `presolveOptions.auditing(context.audit)`, and the
reviewer's test `theInteriorPointHandsTheAuditToItsPresolve` looks for that text in the source: it is green and the thing it names
(an audit through the interior point) does not exist. By the brief's grades a green test with the thing it names broken is high; I put it
here because that test is the step review's and its text says only "hands the audit to its presolve".

**M2. Row DEF-01.4 says "else the first answer with a warning"; the code never returns a far first answer** (known in §13.17 item 84,
which leaves the row as it is; the test is new). Test: `ZTronLPSimplexTests.ReviewDEF01GroupFindingTests/rowDEF014SaysWhatTheSecondSolveReturns` (red, RAN). Read: see "the rows against the code".

**M3. §4.2 (SPECIFICATION-v0.2.md 599–602) says of `supportcase35` "The relaxation's optimum is −76,800 … answers correctly".**
RAN (04:47 UTC, after `cd G/scratch`, HiGHS 1.16.1 on the relaxation, three ways: simplex without presolve, simplex with presolve, ipm):
"Model status: Unbounded" each time (−76,800 is where its simplex stopped). The code, which answers unbounded with a ray in whole numbers,
is right and the sentence is wrong. Item 84 lists the line as untrue; this is the model that says which side is right. No test (a
sentence about a corpus file; the runs are in `G/scratch/notes.log`). The other lines item 84 lists were not read against the code.

**M4. The measure of an answer without a basis asks two parts that do not make an optimum** (row DEF-01.6; the step-6 review's finding 3,
known and still red; one more model). Test: `ZTronLPInteriorPointTests.ReviewDEF01GroupFindingTests/anInteriorAnswerThatIsNoOptimumDoesNotPassTheMeasure`
(red, RAN): minimize x0 + x1 over [0, 1]² with one loose row; the answer (0.5, 0.5) with duals 0 costs 1 where the optimum is 0, and the
measure passes it. Not worse than the step review found: with the hook and no crossover, 129 planted faults, none seen, and none of the
129 answers left as optimal with duals that are no optimal duals (RAN).

### Low

**L1. Row DEF-01.5 names `expandDuals`; the function is `expandDual`.** Test `rowDEF015NamesTheFunctionTheHookIsIn` (red, RAN).

**L2. The measure passes a moved value that the checker refuses, under the `.milp` rules** (older than the group: the primal part's rule
for a row). Test: `aMovedMergedColumnIsSeenUnderTheMILPRules(seed:)` (seeds 27, 35, red). RAN (holds 3 and 4): of 777 column values of a
clean answer moved by 1e-3·max(1, |x|) and refused by the checker's rule or by the objective, 773 are seen and 4 pass, all four a column of
a merged pair: an equation is missed by 0.0021 to 0.0142 where its terms sum to 73,283 and 4,924,373. The measure allows a row 1e-7 of
the sum of its terms; the quotients' room there is 0 and 7.7e-9, so it is not the repair's take-back (the four pass without quotients too).

**L3 (beside the group). Two searches of one model contradict each other by the package's own rules.**
Test: `ZTronLPBranchAndBoundTests.ReviewDEF01GroupFindingTests/theBoundOfASearchIsNotAboveThePointOfAnother` (red, RAN alone in hold 6, 100 s:
bound 167.7706586895406 of the primal search, point 159.68350908983203 of the dual one).
RAN (hold 4, the audit's searches): on `hard_both8Parallel_33` the search with `Simplex(.primal)` as node engine ends feasible at the node
limit with the point 172.385 and the bound 167.7707; with `Simplex(.dual)` it ends with the point 159.684 (search exhausted, no bound).
HiGHS at a gap of 0 says 155.280. The exact judge (GLPK 5.0, exact rational simplex): the relaxation of the model as written is worth
167.7681401, so nothing costs less, and with the 16 whole values of HiGHS's answer fixed the model has no point. The cheaper points exist
only within tolerances. Not a wrong bound in exact arithmetic; which answer a caller gets depends on the node engine.

**L4. The hook of DEF-01.5 has no fault for seven step kinds and none of a value at any kind** (read and RAN: `restoredDualRow(of:)` is
nil for `fixedColumn`, `emptyColumn`, `emptyRow`, `relaxedRowSide`, `dominatedColumn`, `mergedColumn`, `slackColumn`: 422 of the 931 steps
of the 40 instances). The review moved values by hand instead (below). No test of its own: the counts are printed by `theHookAtEveryStepKind`.

**L5. No replay where the presolve has a doubleton step** (the `.milp` rules; read `PresolveWorkspace+Snapshots.swift` 17–22, and RAN: of
271 faults under `.milp` that the solve sees and repairs, the replay names the step on 33 and has no snapshots on 238). The silence is
wider than the known finding `anAuditPastTheBudgetSaysThatItDidNotRun` says: the audit also says nothing in mode other than `.full`,
with a doubleton step, with a recorded unbounded column, and where the plain measure refuses the reduced answer. No new test (the
known one covers the budget; the counts are printed by `theHookAtEveryStepKind(milp: true)`).

## The rows against the code

Read against TREE as of 04:22 UTC; where a row was also run, the finding says so.

| Row | What the code does | Verdict |
|---|---|---|
| DEF-01.1 | `OptimalityViolation` has the four parts; `Simplex.unscaledViolation` forwards to `CompiledLP.optimalityViolation` and reads its primal and dual part (`Simplex+UnscaledCheck.swift` 38–50). The function has a sixth parameter the row does not name, `quotients: PostsolveQuotients? = nil` (the repair, A and `REP-cutoff`). | holds; the signature in the row is one parameter short (low, no test: the parameter has a default and the row's call compiles) |
| DEF-01.2 | `basicCount` = basic entries − m; `complementarity` as the row says **when `quotients` is nil**. With quotients, which is how every solve asks, three kinds of reduced cost are taken back before the test (`MeasuredAnswer.takeBack`: a slack's or merged column's value within its quotient's rounding, a singleton row's dual within its column's allowance, a basic row's dual that is nothing to its columns). | holds for the function; what a solve certifies is the pair (x, y′) with those duals at 0, and it returns (x, y) — see the measurement "plain measure" below |
| DEF-01.3 | Measured in `certifiedAfterPostsolve` / `measuredAfterPostsolve`, called from `solveReduced` where steps were recorded (`!pre.isIdentityMapping`), also for a model that presolve solved alone. An answer that left through `refusedPresolveRay` (second run without presolve) is not measured: count 0, as the group's test says. | holds |
| DEF-01.4 | Not what the row says, four ways (the repair's D, E, F): a first answer that is not near (`nearMissFactor` = 10) is never returned; a second run that a limit ended on a point that holds is `.optimal` (`optimalAtItsLimit`); a claim of the second run that its certificate proves is the answer; a miss the reduced answer already carried, times `carriedMissFactor` = 2, is not solved again. | **sentence false** (medium; known in §13.17 item 84, which leaves the row; test `rowDEF014SaysWhatTheSecondSolveReturns`) |
| DEF-01.5 | `Presolve.Options.postsolveFault`, `.flipDual(step:)`, applied in `expandDual` (the row says `expandDuals`: no such function). `Presolve.restoredDualRow(of:)` is nil for seven step kinds (`fixedColumn`, `emptyColumn`, `emptyRow`, `relaxedRowSide`, `dominatedColumn`, `mergedColumn`, `slackColumn`): the hook has no fault for them, and none of a value at any kind. | holds as far as it goes; name wrong (low, `rowDEF015NamesTheFunctionTheHookIsIn`); "step 0" is the step-5 review's known finding |
| DEF-01.6 | As the row says: a crossover vertex with its basis (all four parts), any other point "by the primal and dual parts only", statuses made up from the bounds. The repair is `Simplex(.dual, presolve: false)` from the point. | holds; the row's measure of a point without a basis has no test that ties the duals to the point (the step-6 review's finding 3, red, known; one more model here) |
| DEF-01.7 | Snapshots under `.presolve`, while steps × (m + n) ≤ 50,000,000 **and** in mode `.full` **and** with no doubleton equation among the steps (`PresolveWorkspace.swift` 271, `PresolveWorkspace+Snapshots.swift` 17–22). The interior point's presolve keeps them too since the repair. | holds; the two further conditions are not in the row (the first is in the code's own comment) |
| DEF-01.8 | `auditedExpand(x:y:d:basis:tolerances:)` replays from the last step to the first and names the first that fails; `Simplex.certifiedAfterPostsolve` ends as `.numericalFailure` with step, rule and violation. Returns nil without a word in three cases: no snapshots, a recorded unbounded column, a reduced answer that the plain measure refuses. **`InteriorPoint` never calls it.** | holds for `Simplex`; not for the interior point (finding below) |

## What is sound, with counts

- **Point 2, the searches.** RAN (hold 4, `--filter '…/noNodeIsCutOffBelowItsCutoffAndNoReferenceIsLost'`): 543 searches ended (both node
  engines, with and without the default cuts, 1 and 3 workers; ill-conditioned models of the SPX-01 review at seeds 30 to 38 and 18 healthy
  mixed models), 20,900 node LPs, **2,326 ended by the cutoff, none of them below its cutoff** by two solves of the node's LP without
  presolve. RAN again in hold 6 with the last build (the test green, 142 s; a search has 60 s there, a reference solve 5 s and 3,000
  iterations, `both8Parallel` 33 left out because its searches took minutes each): **640 searches, 24,332 node LPs, 2,578 ended by the
  cutoff, none below its cutoff**; 6,302 optimal nodes checked. Every `.cutoff` was checked, and every third optimal node.
- **Every answer and bound of those 543 against HiGHS 1.16.1** (RAN 05:30 UTC, `cd G/scratch; python3 -I highs_bounds.py hold4-audit`, gap 0,
  81 models): 337 searches end optimal and none is apart from HiGHS by more than 1e-4 relative; a bound beyond HiGHS's optimum on 2
  searches, both on the model of L3, where exact arithmetic sides with the bound. The 640 searches of hold 6 (RAN 05:40 UTC, 80 models):
  404 optimal, none apart from HiGHS, no bound beyond HiGHS's optimum.
- **What the audit could not judge.** On three models (`both8Parallel` 33 and 35, `parallel` 35) the reference itself is no judge: 47
  bounds and 50 node optima "above the reference", 20 references through presolve apart from those without, 6 lost, and 8 pairs of plain
  solves apart from each other (155.84 against 146.51 on one node). One such node LP was judged exactly (`G/scratch/exact/`, RAN):
  the exact optimum is 222.311970372973 (GLPK exact); the node engine and both solves without presolve say 222.28629, both solves
  through presolve and the certified postsolve 222.20441, HiGHS 222.20441 or 222.23045 by its settings; the basis HiGHS ends with has the
  exact value 222.204414030487, is exactly dual feasible and misses one row by 2.4e-11. So every answer in doubles is below the exact
  optimum, a bound among them is no error, and a miss of 2.4e-11 on one row is worth 0.107 in the objective. In hold 6 the audit
  wrote the flagged node LPs to files with the bound in the name, and the exact simplex judged all 15 (4 distinct LPs,
  `G/scratch/exact/above-judged.txt`): on 2 the bound is below the exact optimum, on 2 it is above (N1). In hold 6: 16 bounds and 20
  node optima above the reference, 8 references apart, 36 second solves among 8,620 references, none lost.
- **Point 3, planted faults with the hook, default rules** (RAN, holds 3 and 4, 40 instances, 931 steps): turning the dual leaves duals
  that are no optimal duals at 237 steps (freeColumnSingleton 194, singletonRow 25, forcingRow 17, duplicateRow 1); the solve sees all 237
  (a second solve), the answer that leaves is right on all 237, and with the audit the replay names the right step on 237 of 237.
  Under `.milp`: 271 (with doubleton 64), all seen and right.
- **Point 3, moved values at the seven kinds that give a column its value back** (RAN): default rules 751 moved values that the
  checker's rule or the objective refuses, 751 seen (dominatedColumn 196, mergedColumn 190, freeColumnSingleton 175, forcingRow 92,
  slackColumn 79, fixedColumn 15, emptyColumn 4). Under `.milp` 773 of 777 (L2).
- **Point 3, healthy LPs** (RAN, hold 3, 179 s): 2,000 seeded LPs with a known optimum: 1,977 optimal, **none of them off the known
  optimum**, 1,955 measured, 45 second solves (0 on the 1,200 over 0 to 4 decades, 5 at 6 decades, 40 at 8). The 23 without an answer are
  H1 (17) and H3 (6).
- **Point 3 and 7, netlib** (RAN alone, hold 6, `--filter '…/netlibIsNotSolvedAgain'`, 16 s, the test green): the 13 netlib files of the
  fixtures (afiro to degen2) by both methods, 26 solves: all optimal within 1.4e-11 relative of the reference value, each measured once,
  **no second solve**; the solves took 11.90 s and the measures alone 0.0185 s, 0.16 % (debug build).
- **The take-back of `REP-cutoff` is what keeps healthy roots** (RAN, hold 3, 7 s; again hold 6): 420 root relaxations of the
  ill-conditioned models: 420 optimal, 188 measured, 0 second solves; the measure without the take-back refuses 8 of the optimal answers
  (complementarity 1.2e-7 to 1.6e-4), whose duals are within 1.4e-8 relative of the point by weak duality.
- **Point 5, the interior point with its crossover** (RAN, hold 4): 194 planted faults, 189 seen, 187 right after the second solve, 5 not
  seen and none of the 5 leaves as optimal with duals that are no optimal duals. Healthy, 240 LPs over 0 to 4 decades (RAN, hold 6, the test green, `--filter 'ZTronLPInteriorPointTests\.ReviewDEF01Group'`, 43 s): with the crossover 233 optimal, 228 measured, no second solve; without crossover 224 optimal, 219 measured, no second solve; no optimal answer off the known optimum either way. The 7 and 16 that are not optimal are failures of the crossover and of the interior point itself (no measure ran), not of D1; over 6 and 8 decades the interior point without crossover gives up on 112 more of 160 (hold 4), which this review did not look into.
- **Point 6, the audit off** (RAN, hold 3): `Presolve.run(…).snapshots == nil` on all 300; the audited answer bit for bit the plain one on
  292 of 300 (the 8 are H2). RAN again in hold 6 as the green test `theAuditNamesNoStepOfAHealthySolve` on the 180 LPs over 0 to 4 decades: no step named, no other answer.
- **Point 6, memory** (RAN, arrays counted, not a memory tool): a transport model of 100,000 entries (450 rows, 50,000 columns) with 100
  steps keeps 101 snapshots, 127,022,650 bytes (1.26 MB a step); the budget of row DEF-01.7 allows 991 steps on it, 1.25 GB. Run alone (hold 6, 6 s): the presolve took 0.96 s with the snapshots and 1.23 s without (one run each, debug), so keeping them costs no time that shows.
- **Point 7, cost** (RAN alone, hold 6, `--filter '…/theMeasureCostsLittleBesideTheSolve'`, 44 s, the test green; debug build): on 200 seeded LPs the solves take 39.46 s and the measures alone 0.0272 s, 0.07 %; on a model of 100,000 entries one measure takes 0.118 s. On netlib 0.16 % (above). What the defense costs where it fires is the second solve: on the LPs of H1 it is the whole iteration limit.

## The mutants

Five, each a one-line change behind `DEF01_MUTANT`, run in hold 5 against
`CertifiedPostsolve|ReviewDEF01Step|ReviewDEF01GroupFaultConfirmationTests|ChosenAnswer|KeptAnswer|UnboundedAfterRefusedRay|UnboundedClaimTwin|noNodeIsCutOffBelowItsCutoff\(`
(base run: 24 red names, all known or this review's). "Notice" = red with the mutant and green without. RAN.

| Mutant | Tests that notice |
|---|---|
| 1. `takeBack` sets the dual of every basic row to 0, not only where it is nothing to its columns (`Presolve+PostsolveQuotients.swift`) | 6: `aDualThatIsWorthSomethingIsFoundAmongLargeMultipliers`, `aDualThatIsWorthSomethingToAColumnIsFound`, `aFarAnswerIsNotReturnedBesideASecondSolveAtItsLimit`, `aLooseRowsDualFromBeyondTheToleranceIsCaught`, `onlyADualThatIsWorthSomethingLeavesUnboundedOpen`, `whatPassesHoldsWithTheMultipliersThatAreZeroOnBasicRows` (run stopped at 150 s) |
| 2. the take-back of `REP-cutoff` skipped | 8: `aDuplicateRowsDualFromWithinToleranceIsNoViolation`, `aNodeWithNearlyParallelRowsKeepsItsOptimum`, `aRoundedDualOnABasicRowIsNoViolation`, `noRootOfTheHardModelsIsSolvedAgain`, `onlyADualThatIsWorthSomethingLeavesUnboundedOpen`, `theSecondSolveOfTheInteriorPointIsTaken`, `whatPassesHoldsWithTheMultipliersThatAreZeroOnBasicRows`, `whatTheDualOfALooseRowHidesOnAColumnIsFoundThere` (run stopped at 150 s) |
| 3. the quotients' room times 1e9 | 1: `aSlackBeyondTheRoundingOfItsRowIsCaught` |
| 4. every first answer counts as near (`Simplex+UnscaledCheck.swift`) | 3: `aFarAnswerIsNotReturnedBesideASecondSolveAtItsLimit`, `aFarPostsolvedAnswerIsNotReturnedAsOptimal`, `aNearSecondAnswerReplacesAFarFirstOne`; the known red `aRepairThatIsNoBetterKeepsThePostsolvedAnswer` turns green |
| 5. `leavesUnboundedOpen` never asked (`Simplex.swift`) | 5: `aDirectionThatARowStopsIsStillRefused`, `aNearAnswerThatLeavesAnUnprovedClaimOpenIsNotKept`, `aNearAnswerThatLeavesTheClaimOpenIsNotReturned`, `aNearAnswerWithNoBoundIsNotKeptBesideARefusedClaim`, `aWithdrawnClaimIsNotAnsweredByAnAnswerThatLeavesItOpen`; the known reds `aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer` and `theRayOfAnUnboundedClaimIsCheckedOnTheProblem` turn green |

All five are noticed. Thin: mutant 3 by one test only. No mutant was made on `carriedMissFactor` or `Simplex.accounts`, the gate H1 is about.

## The decisions taken alone, each judged

1. **A far first answer is not returned beside a second solve at its limit** (the repair's D (1); the solve ends at that limit or in `noPostsolvedAnswerHolds`). **The owner must say.** It is what turns the high finding H1 from a warning into a lost answer: on the review's LPs over 8 decades the first answer was right by the known optimum and by the checker's rule in 15 of the 17 solves that end without one. The other way (the row's "else the first answer with a warning") returns as optimal an answer that the measure calls far, which is what the reviews of step 4 found; neither is right without the next point.
2. **The second solve runs without presolve and without scaling** (the build's choice, kept by the repair; the low finding `theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst` says "a scaled second solve was not tried"). **Change.** It is the remedy that fails: 45 second solves on 800 healthy LPs over 6 and 8 decades, 17 of them end at the iteration limit or in a failure where `Simplex(method, presolve: false)`, which scales, answers right. A second solve that scales and is measured unscaled would be the first thing to try; that finding is no longer low.
3. **`optimalAtItsLimit`: a second run that a limit ended on a point that holds by the whole measure is optimal** (D (2)). **Keep.** The point passed all four parts on the problem as given, which is all that "optimal" means for any other answer; the status only says less than was proved.
4. **`carriedMissFactor` = 2: a miss the reduced answer already carries is not solved again** (E). **Keep the idea, change the formula; the owner must say how.** As built the gate cannot do what it is for on the cases that need it: it holds the measured `complementarity` against the carried *dual* part, and it is asked only where the first answer is near and the reduced problem has no scaling of its own (read). On the review's LPs over 8 decades the reduced answer itself carried the whole violation in 44 of the 45 second solves, and 17 of those ended without an answer (H1). Whether 2 is the right factor nobody measured.
5. **A claim of the second solve that its certificate proves on the problem as given is the answer** (F, simplex and interior point). **Keep.** A certificate checked on the problem as given is stronger than any measure of the first answer.
6. **The quotients' take-back in the measure instead of snapping the slack** (A). **Keep.** Under the default rules every one of 751 moved values that the checker's rule refuses was still seen, at seven step kinds; the room is a bound on a rounding (Lean, `PostsolveQuotients`). What passed under the `.milp` rules is L2, which is the primal part's rule and not the take-back.
7. **The dual of a basic row is set to 0 in the measure, not in the answer** (`REP-cutoff`). **Keep the measure; the owner must say for the answer.** The measure is right about the pair it measures (x, y′); the solve returns (x, y), so a caller who applies `optimalityViolation` as §13.1 words it refuses an answer the solve certified (8 of 420 answers here). Writing the zeros into the returned duals would make the two the same, and changes numbers that leave the engine.
8. **The exact ray in whole numbers (`provingRay`, `wholeRay`) and with it the contract of §4.1** (I). **Keep.** It is a proof and not a tolerance (every sum exact, `ExactRay.swift`), and HiGHS 1.16.1 answers `supportcase35`'s relaxation "Unbounded" three ways (RAN, M3); the sentence of §4.2 that calls −76,800 its optimum is the one that is wrong.
9. **`leavesUnboundedOpen`: a near first answer is refused beside an unproved "unbounded" where one of its duals leans on a side that is not there.** **Keep.** Such duals bound nothing, so the answer does not contradict the claim it stands beside; read, not run by this review.
10. **Presolve's record of an unbounded column is proved in whole numbers only where the fall is above 1e-7 a unit** (item 83). **The owner must say**; not examined by this review beyond reading.
11. **The interior point hands the audit to its presolve** (the repair of step 7's finding 2). **Change.** It made the reviewer's test green by putting the text it greps for into the source: the snapshots are kept and nothing reads them (M1).
12. **The repair was merged without the branch-and-bound target having been run** (the regression of 19:22 to 22:20 UTC). Not a design decision; the lesson is in item 84. This review ran the audit of every `.cutoff` on 543 and then 640 searches: none below its cutoff.

## The step reviews' open findings (§13.17 item 84): worse or moot

- `theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst` (low): **worse**, it is H1.
- Step 7's finding 2 (the interior point and the audit): **not repaired in substance**, M1.
- Step 6's finding 3 (a point without a basis) and `withoutCrossoverAWrongPostsolveIsRepaired`: stand as found; on 129 planted faults
  without crossover none left as a wrong optimal answer.
- `anAuditPastTheBudgetSaysThatItDidNotRun`: stands, and the silence is wider than the budget (L5).
- "The `.presolve` audit still skips answers with such a dual" (item 84): stands (read); beside it the audit now accuses a step where the
  reduced answer carries a complementarity (H2).
- The step-5 finding on "step 0" and the other names of the step lists: not run again by this review.

## What was not checked

- Point 4: only the `supportcase35` sentence. The other lines item 84 lists (212, 483, 529–531, 565–580, 618, 641–642, 676, 3345, 4029,
  6181) were not read against the code.
- Point 6: the time of `auditedExpand` on a large model was not measured; memory is a count of the arrays.
- Point 8: only the findings named above; the full lists of the seven step reviews were not gone through name by name.
- No release build (the rules allow debug only), no whole test target, no run of the §13.4 script itself: "the checker's rule" here is
  my own function of it (1e-6·max(1, |bound|) on bounds and rows).
- The exact judge was used on two models only; no exact optimum of a whole integer model.
- Whether H3 and L3 are already named by a red test of another group; the fifth repair pass of the search, the repair of
  `Automatic()` and the pass on `nodePropagation` were left alone as told.
- Decisions 9 and 10 below were read, not run. Differences between a search with 1 and with 3 workers were not looked at.
- The test `noBoundOfAnOptimalNodeIsAboveTheNodesOptimum` (N1) was written after the last build: not compiled, not run. Two doc comments of compiled tests in the same file were changed after the build as well (words only).
- Point 9 has no mutant on the gate of decision 4, and mutants 1 and 2 were stopped at 150 s, so their lists are of what had been printed by then.

## What went wrong in the review's own run

- The first audit of the searches did not end (references through presolve running to the default 50,000 iterations): I stopped my own
  test process and its helper and gave the references 3,000 iterations.
- In hold 4 the audit was stopped at its 330 s by my hold script; the test's helper process went on for about 50 s, still inside the
  same hold, and ended by itself. The script now stops the helper by its id too.
- To make room for the last build I interrupted my hold script of hold 5 after the fifth mutant; it ended without releasing the lock,
  and I released it by hand at 05:34:19 UTC after seeing that no program of mine was running (the lock named `g-def01` for 25 s with
  nothing behind it).
- Six holds in all, the longest 1,100 s; the last hold released at 05:44:58 UTC. No program of mine is left running.

## Where things are

- `G/report.md` (this), `G/review.log` (every test run as printed, then the notes of the runs of HiGHS and GLPK).
- The test files, in TREE and as copies in `G/`: `Tests/ZTronLPSimplexTests/ReviewDEF01GroupTests.swift`,
  `Tests/ZTronLPBranchAndBoundTests/ReviewDEF01GroupTests.swift`, `Tests/ZTronLPInteriorPointTests/ReviewDEF01GroupTests.swift`
  (suites `ReviewDEF01GroupFindingTests` and `ReviewDEF01GroupConfirmationTests` in each). In the last build the confirmation suites
  are green in all three and every finding test is red, except the one that was not compiled.
- `G/scratch/exact/`: the node LPs and models judged exactly, `certify.py` (fractions), `fixints.py`, `above-judged.txt`.
- `G/scratch/hold4-audit/`, `G/scratch/hold6-audit/`: the audits' own files; `G/scratch/models/`, `G/scratch/nodes/`: the MPS files;
  `G/scratch/mutant-*.diff`: the mutants as they were.
- The tests write their files to `G/scratch` by an absolute path, in three places: whoever takes them into the checkout should change
  `ReviewDEF01GroupSearches.scratch`, `ReviewDEF01GroupAuditedSimplex.scratch` and `ReviewDEF01GroupIP.scratch` first.
