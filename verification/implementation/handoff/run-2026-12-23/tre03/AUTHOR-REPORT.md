# Group TRE-03, the author's report (model claude-fable-5-2)

Before the steps: `swift build --build-tests` 1,764 s, exit 0 (`logs/build0.log`). The whole target
`ZTronLPBranchAndBoundTests` before: 1,577 s, 1,470 tests, 256 names fail
(`logs/ZTronLPBranchAndBoundTests-names-before.txt`). The machine's load average was 400 to 1,000.

The tests are in `Tests/ZTronLPBranchAndBoundTests/DualProofCutoffTests.swift`, suite
`DualProofCutoffTests` nested in an extension of `DualProofTests`: a suite of that name at the top
level is not named by the filter `DualProofTests` of the rows; nested, both filters name it.

## TRE-03.1: the row of a node closed by its bound

Clock: first file 12:43:03 UTC, kit 13:04:17, 1,274 s, of which builds and runs 1,059 s (703 s for the
build with the stub alone); own time about 3.6 minutes.
Red `logs/TRE-03.1-red.log` (9 of 9 tests fail against a stub that returns no row), green
`logs/TRE-03.1-green.log` (filter `DualProofTests`: 31 of 31, the fingerprint test of the option
off among them).

Built, all in `DualProofPool.swift`:
- `DualProofRow.fromCutoff(y:reducedCosts:lp:feasibility:)`: coefficients d = c − Aᵀy, constant
  ρ = c0 + Σ(y⁺·rl − y⁻·ru), compensated sums, `usesCutoff` true.
- `atLeastForm(cutoff:)`: (−d, ρ − U), the constant rounded downward; a ray row as it is.
- `cleaned` for a row that reads the cutoff: cleaned as the row (−d)·x ≥ ρ − U, so a small term
  leaves at the least value of d_j·x_j (the other end than for a ray row; `R7_cleaned_point`).

Where the row as written and the proofs differ (each built the proofs' way):
1. **`reducedCosts` is not read** (`R6e_reported_reduced_costs_cut_a_point`, `R6e_reported_repaired`;
   Lean report section 3 point 1). d is rebuilt from `lp.c`, the matrix and the multipliers ρ is
   built from. The parameter stays, as the row names it.
2. **A multiplier on a side its row has not is set to zero whatever its size**, in d and ρ alike
   (`R6e_missing_bound`; valid for any y by `R6_weak_duality`). `fromRay` refuses such a row unless
   the multiplier is negligible; here refusing would lose a healthy row, and nothing is claimed
   that a check could fail. This is the rule of `CompiledLP.checkedReducedCosts`.
3. **The allowance covers the objective row too** (`T1_sum_of_rows`, `T8_stored_row`): beside what
   `fromRay` gives the rows, 2·roundoff·|c0|, and |c_j| counts in the size of column j before its
   terms cancel. Above 2·10⁴ columns the rounding of the objective's plain sum passes 2·roundoff and
   the excess is charged for each cost at its column's reach (capped at 1e6, as for the rows).
   **The points the row keeps**: every point `IncumbentRule.admits` at the search's tolerance whose
   objective, as `CompiledLP.internalObjective` computes it, is at most the cutoff the row is read
   at (in columns whose terms cancel in d: for values up to 1e6, the limit the repair of item 79 (a)
   left open). Measured: 3,000 problems with a point at the edge of the rule, the cutoff at the
   point's own value: 2,977 seen, 0 lost; read without the allowance 409 are lost.
   The cost: on a pure integer model with whole rows the allowance is 2·roundoff·(|c0| + Σ of the
   cancelled part of |c_j| times the reach), about 1e-10 for binaries with costs up to 5, beside a
   relaxation of 1e-9·(1 + |ρ|) that `cleaned` takes anyway.

Confirmations (green before the code): none; all nine tests were red.
A premise I had wrong and corrected before the kit: the by-hand test
`aPointAtTheEdgeOfARowIsKeptAtItsOwnValue` first read the row on the box of the point itself,
where the columns' own room hides the defect; the box is now one the point lies outside of by
9.9e-8, as in the edge test of the repair.

## TRE-03.2: the engine's duals after a node LP

Clock: first file 13:05:08 UTC, kit 13:21:01, 953 s, of which builds and runs 913 s (builds 602 s,
149 s and 112 s; runs 14 s and 36 s); own time under 2 minutes.
Red `logs/TRE-03.2-red.log` (271 issues: no pair after 146 nodes cut off and 124 optimal ones),
green `logs/TRE-03.2-green.log` (13 of 13 with the tests of step 1 and the fingerprint test).

Built, in `NodeLPStrategy.swift`: the requirement `lastDuals(_:)` with a default of `nil`, and
`Simplex.lastDuals`: `(y, d)` of the engine's last outcome when the run ended `.optimal` or
`.cutoff`, unscaled, n + m reduced costs (the structural columns first, as in
`NodeLPResult.Outcome.optimal`). No accessor of the engine was needed: `SimplexEngine.lastOutcome`
is `package` already. The interior point's node engine keeps the default.
The test: every child of the root of the knapsack and of ten packing models, with a cutoff a
millionth above the root: d = c − Aᵀy to 1e-9 after each node, and after each of the 146 cut off
the row built from y alone proves the cutoff on the node's box (ρ + min d·x ≥ U − 1e-6), which is
what says the multipliers lean on the sides the rows have. No pair before the first run, after an
infeasible node, and from an engine that keeps the default.
Confirmation (green before the code): the last part, an engine that keeps the default reports none.
The infeasible case was added after the red run (the models of the loop gave no infeasible node);
it was not seen red by itself.

## TRE-03.3: a node closed by its bound feeds the pool

Clock: first file 13:22:01 UTC, kit 13:42:54, 1,253 s, of which builds and runs about 1,130 s (builds
170 s (failed: one type error in a test helper of mine), 80 s, 430 s, 62 s, 68 s; runs 10 s, 210 s,
100 s); own time about 4 minutes, the code written while the build with the stub ran.
Red `logs/TRE-03.3-red.log` (3 of 3 fail against a stub that keeps nothing), green
`logs/TRE-03.3-green.log` (suites `DualProof…` and `ReviewTRE02…`, 128 tests) and
`logs/TRE-03.3-green2.log` (the six tests touched after it, the fingerprint test among them).

Built:
- `TreeSearch.keepCutoffProof(y:reducedCosts:node:changes:cutoff:)` in the new file
  `TreeSearch+CutoffProofs.swift`: `fromCutoff` on `lp` (cut rows included, `R6f_with_cuts`), kept
  if at the cutoff the row has no point in the node's box (`R6c_kept_rule`), cleaned at the bounds
  of `lp` itself, **the kept test once more on the cleaned row** (`R4g_cleaned_row_may_not_close`;
  Lean report point 11), `SearchTree.addProof`.
- Two calls in `TreeSearch.solveAndExpand`: at `.cutoff` with `engine.lastDuals`, and at `.optimal`
  with a bound at or above the cutoff, with the multipliers read from the reduced costs of the
  logical columns (when the result has n + m of them).
- `DualProofRow.excludes(lower:upper:cutoff:)`; `SearchTree.cutoffProofsAdded` and the field of
  the same name in `TreeSummary` (`proofsAdded` counts both kinds).
- `DualProofPool.equal`: two rows that read the cutoff are compared on one scale. The pool
  treated a row and its positive multiples as one row, which is right for a ray row and not for
  d·x ≤ U − ρ, since U is not multiplied. Without it a healthy row was refused (never a wrong one
  kept). Ray rows are compared as before, bit for bit.

Open choices of this step:
4. **Cleaning at the problem's own bounds**, not at the tree's global bounds (as TRE-02 does, its
   open choice 3e): the global bounds hold only strictly below the cutoff they were written under,
   and a row cleaned at them can fail at a point of exactly that value
   (`R7_strict_box_fails_at_the_cutoff`; Lean report point 12).
5. **Closings that make no row**: a node closed by the bound it came with (no LP), and the closings
   inside `expand` (after an incumbent found at the node itself, after strong branching). Only the
   two places of the row are built.
6. The cost with the option on: every node closed by its bound now costs O(nonzeros + m + n) and a
   call of the tree, where it cost nothing.

Tests of TRE-02 changed, each because it asserted that a pool holds ray rows only, which was
true until this step: `DualProofTests.rayRowsHoldAtEveryFeasiblePoint` (the count of rows that
read the cutoff is no longer asserted to be 0), `DualProofTests.aNodeThatUsedExtraRowsLeavesNoBoundBehind`
(counts the ray rows), `ReviewTRE02Step6.threeWorkersFeedOnePoolWithValidRows` (a row that reads
the cutoff is checked as ρ + d·x ≤ c·x + c0 at every feasible point, to 1e-7: green, three workers).
Confirmations: none; the three tests were red. My own test read `proofs(ifNewerThan: -1)` as `nil`
for an empty pool, which it is not; corrected before the kit.
Seen in passing, not mine: `aVeryLargeBoundCostsItsColumnNoTightening` and
`theTolerancesAreThoseOfTheDocumentation` of `ZTronLPCoreTests` (`ReviewTRE02Step5Tests.swift`) fail
in this copy; `Sources/ZTronLPCore` and `Tests/ZTronLPCoreTests` are identical to `S/base`.
Measured in the test: 11 searches (the knapsack, ten packing models) add 7 rows, 5 read the cutoff.

## TRE-03.4: a cutoff row is read at the cutoff of the moment

Clock: first file 13:43:14 UTC, kit 13:50:00, about 410 s, of which builds and runs about 330 s
(builds 119 s and 19 s; runs 25 s and 170 s); own time about 1.5 minutes, the code written while
the build with the stub ran.
Red `logs/TRE-03.4-red.log` (`theCutoffRowTightensWithTheIncumbent`: 17 issues), green
`logs/TRE-03.4-green.log` (suites `DualProof…` and `ReviewTRE02…`: 130 tests of this target, no
failing name that was not failing before; the fingerprint test among them).

Built, in `TreeSearch.propagateNode` (the pass of TRE-02.7): a row with `usesCutoff` goes through
`tightenExtra` in the form `atLeastForm(cutoff: currentCutoff())`, the cutoff read for each row
each time; skipped while the cutoff is infinite. Ray rows take the path they took, bit for bit.
- **A node hands over the cutoff, not +∞** (`R4e_close`, `R4e_tighten`; Lean report point 8), when
  a cutoff row closed it, when another row or the propagation closed it on a bound a cutoff row
  had moved, and, with `nodePropagation`, when a cutoff row moved bounds the node keeps:
  `WorkerScratch.proofCutoff`, reset by `process` for each node and read by it after
  `solveAndExpand` (`pruned = min(pruned, handedOver(cutoff))`; under an objective step nothing,
  as for every other closing at the cutoff). A probe or a dive that closes on a cutoff row counts
  for its node. With `dualProofs` alone and a node that stays open nothing is handed over, since
  nothing of the row is kept.
- `SearchTree.nodesClosedByCutoffProofs` (and in `TreeSummary`), through a new parameter
  `closedBelowCutoff` of `markProofsActive` with a default: a count for the measurement, read by
  no decision.

Confirmation (green before the code): `searchesThatReadCutoffRowsReachTheOptimum` (17 searches
with each of the two settings, each at the optimum of the enumeration). What the code changed
there: with `dualProofs` alone 111 nodes before and 99 after, 6 nodes closed with a cutoff row;
beside `nodePropagation` 79 and 71, 3 nodes.

## TRE-03.5: ageing, and the order of the rows in a deterministic search

Clock: first file 13:50:45 UTC, kit 13:58:56, 491 s, of which builds and runs about 400 s (builds
38 s (failed: an expectation the test macro refuses), 60 s and 84 s; runs 10 s and 213 s); own
time about 1.5 minutes, the code written while the build with the stub ran.
Red `logs/TRE-03.5-red.log` (3 tests fail, 23 issues), green `logs/TRE-03.5-green.log` (134 tests
of this target, no failing name that was not failing before; the fingerprint test among them).

Built:
- `DualProofPool.age(now:)`: removes the rows with `now − lastActive ≥ idleLimit` (500), keeps
  the order and the ids of the others, raises `version` by one when a row left.
- `SearchTree`: a count of the nodes handed out, at the three places that hand one out (`next()`,
  the dive in `absorb`, `wake()`); at every 100th (`BranchAndBoundConstants.dualProofAgeingInterval`,
  new, in `Constants.swift`) `proofPool.age(now:)` with that node's id.
- `SearchTree.addProof` in a deterministic tree: a row offered for a node that is out is held and
  enters the pool in `finish` of that node, after the rows offered for it before; dropped in
  `abandon`. A row for a node that is not out is taken at once (the root, the tests of TRE-02).

**What makes the order of `addProof` independent of the workers' timing.** Two things, the
first of which is enough today: (1) a deterministic search has one worker
(`BranchAndBound.swift` line 497, `workerCount = deterministic ? 1 : threads`), which offers the
rows of a node before it finishes that node and takes the next one after; (2) the pool of a
deterministic tree changes only inside `finish`, node by node in the order the nodes finish,
with each node's rows in the order they were found, so what a node reads of the pool is a
function of the sequence of finished nodes and of nothing a second worker's call could reorder.
The marks (`markProofsActive`) are not held: with one worker they arrive in node order; with
more than one deterministic worker, which does not exist, they would have to be held too.

Open choice of this step:
7. **`now` is the id of the node handed out**, as the row writes `node − lastActive`. Ids count
   nodes created, about two for a node processed, and a best-bound search hands out old ids
   after new ones (the difference is then negative and nothing leaves). "Idle for 500 nodes" is
   therefore about 250 processed nodes in a dive. The other reading, the count of nodes handed
   out, needs `lastActive` on the same scale; not built.

Confirmation (green before the code): `deterministicRunsWithDualProofsAreIdentical`: twenty runs
of six models with each setting agree on status, objective, bound, nodes, LP iterations,
`proofsAdded` and the rows' ids and marks, on the rig and through `BranchAndBound`, and a run with
two threads reaches the same optimum. It was green before because of (1).

## TRE-03.6: the rows hold at every better point (test only)

Clock: first file 13:59:20 UTC, kit 14:22:52, 1,424 s, of which the whole-target run 647 s (not
counted), builds 184 s, 21 s and 34 s, runs 117 s, 109 s, 30 s and 54 s; own time about 3.8 minutes
(the test and the hook, then the two names of the whole-target run).
Red `logs/TRE-03.6-red.log` (20 issues: the hook recorded nothing), green
`logs/TRE-03.6-green.log`; after the names, `logs/TRE-03.6-names.log`.

Built: the test hook, in `SearchTree`: `recordCutoffProofs()` switches `cutoffProofLog` on, and
then every row that reads the cutoff is recorded as the pool takes it, with the cutoff that
closed its node (a new parameter `cutoff` of `addProof` with a default; `keepCutoffProof` passes
it). No decision reads it; off, nothing is kept.
The test `cutoffRowsHoldAtEveryBetterPoint`: 100 models (25 in a debug build; only the debug
build was run), the families of TRE-02.8 with seeds 201 and on, half under an objective step of 1,
with `dualProofs` alone and with both options. Debug run: 14 rows on 12 models alone, 8 rows on 6
models with both; every row holds at its recorded cutoff at every enumerated point at or below it.
**The row's check as worded has almost nothing to look at**: of the 14 rows one has an enumerated
point at or below its cutoff (a row is added when a node is cut off, usually after the best point
is known, and then no feasible point lies below the cutoff). So the test also checks, at every
feasible point, ρ + d·x ≤ c·x + c0 to 1e-7, which is the row read at each point's own value
(`R6a_row_at_any_cutoff`): worst −1.0e-9 (the rows are tight to their relaxation at the best
point), no miss. And each search ends at the enumeration's optimum. Teeth: the objective row with
a constant too high by one is seen missed by 1 on every model.

The whole target after (`logs/ZTronLPBranchAndBoundTests-after.log`, 641 s at a load average of 30
to 60, against 1,559 s before at 400 to 1,000): 1,490 tests, 253 failing names against 256.
- New, 2: `theFlagsWithoutCodeChangeNothingBesidePropagation` (review of TRE-01.1): it asserted
  that `dualProofs` beside `nodePropagation` changes three searches by no bit, true until rows
  TRE-03.3 and 4. **Test changed**: `dualProofs` taken out of its set of flags without code
  (`restarts` and `symmetry` stay); what `dualProofs` does to those three searches is in my test
  `theSearchesOfTheFlagsTestKeepTheirAnswerWithDualProofs` (same status and objective; nodes 62,
  30, 54 without and 48, 26, 34 with; a confirmation, green at its first run).
  `theSearchForAPointFindsThePointOfParityModels` (review of UNB-01.2): a time limit of 10 s, the
  default search without the option, `.undecided` in the whole run; passes alone
  (`logs/TRE-03-names-alone.log`).
- Gone, 5: `withBothOptionsOnTheModelsOfTheRowsTestLeaveRowsToCheck` (a finding of TRE-02.8: with
  both options the pools hold no ray row to check) went green because it counted every row of
  the pool and the pools now hold rows that read the cutoff: the finding is not settled. **Test
  changed** to count the rows that do not read the cutoff: red again, as before.
  `aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded`: a time limit of 5 s;
  alone it fails as before. `aLimitOfTheCallerLeavesTheOldAnswer` (asserts seconds),
  `aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` (a time limit of 120 s) and
  `theObservedEngineIsTheSearchOfSimplexItself(_:)` (event for event; no option of this group):
  they failed in the run before under the load and pass now, in the whole run and alone.
So against before: 256 names, minus the three that failed by the clock, 253, the same names.
The two tests changed after the whole run were rerun with the fingerprint test (`TRE-03.6-names.log`).

## The measurement beside row 6: the option on against off

Probe `authors/scratch/TRE03ProbeTests.swift` (in no kit; it was in the package for one build and
one run after the last kit and is taken out again), log `logs/TRE-03-probe.log` (one line a model).
Debug build. 300 mixed models of the TRE-02 reviews (planted 1 to 100, mixedCycles 1 to 100, the
first 100 `randomMILP(rows: 5, columns: 12, integerFraction: 0.45, upper: 2)` with at most 7 integer
columns) and 100 pure integer models (knapsacks 1 to 50, cycles 1 to 50 of the same reviews; 39
have no point). Through `BranchAndBound` (dual simplex, most-fractional branching, no heuristics,
deterministic, gap 1e-9), the reference an enumeration (an LP for each assignment of the integer
columns on the mixed models; every point on the pure ones).

**Status and objective: no difference.** 400 models times 4 settings: every status is the
reference's and every value within 1e-6 relative of it; against the option off the values differ
by at most 1.4e-13. No model has more nodes with the option than without. HiGHS was not run: there
was no difference to explain.

| models | setting | nodes | LP iterations | closed before their LP |
|---|---|---|---|---|
| mixed, 300 | off | 2,312 | 3,392 | 0 |
| | dualProofs | 2,290 | 3,221 | 384 |
| | nodePropagation | 2,162 | 3,222 | 246 |
| | both | 1,910 | 2,988 | 345 |
| pure integer, 100 | off | 707 | 1,027 | 0 |
| | dualProofs | 583 | 786 | 122 |
| | nodePropagation | 469 | 719 | 86 |
| | both | 392 | 610 | 105 |

The rows, from the tree's own summary on the test rig (the same searches at the default gap 1e-4;
372 of the 400 have an optimal root and are searched):

| models | setting | nodes | proofsAdded | of them usesCutoff | nodes closed with a cutoff row |
|---|---|---|---|---|---|
| mixed, 300 | dualProofs | 2,441 | 524 | 350 on 217 models | 98 on 65 models |
| | both | 2,000 | 312 | 254 on 176 models | 86 on 48 models |
| pure integer, 72 | dualProofs | 710 | 148 | 61 on 34 models | 74 on 12 models |
| | both | 458 | 51 | 33 on 26 models | 32 on 12 models |

So cutoff rows do close nodes: 4 % of the nodes of the mixed models and 10 % of those of the pure
integer ones are closed before their LP with a cutoff row among the rows of use. The table of the
option on against off also holds what the ray rows of TRE-02 do; the part of this group seen in
the tests of TRE-02 run before and after: 60 mixed models, 60 nodes closed by the pool before and
64 after; 200 pure integer models, 1,168 node LPs before and 1,087 after (1,659 with the option off).
On the rig one model (randomMILP 98) ends at −246.3716 against the optimum −246.3915 at every
setting, the option off included: 8.1e-5 relative, inside the rig's default gap of 1e-4.
Times are not reported: the models ran side by side on a loaded machine.

No finding test was written: I noticed no defect in code of other steps (no
`CutoffProofFindingTests.swift`).
