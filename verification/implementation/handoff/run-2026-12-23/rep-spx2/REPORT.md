# rep-spx2: second repair pass of the simplex's verdicts

Model: claude-opus-5-6. Started 2026-12-24 00:05 UTC. Lane: `lu/pkg`. (Long form; the short report is the message to the launching agent.)

## Ledger

| what | when (UTC) | result |
|---|---|---|
| lane against the checkout and `S/base` | 00:10 | the same (`diff -rq`), but for two `.DS_Store` files |
| build 1 of 8: the lane as given, with the scratch probe `SPX2ProbeTests` in | 00:27-00:34 | complete, 450 s (`logs/build-before.log`) |
| finding tests on it | 00:34 | 9 red names of 15 tests (`logs/red-before-names.txt`): A, B, C, D, G, the three of E, F |
| the families and the traces on it | 00:35-00:42 | `logs/probe/fam-*-before.jsonl`, `ac-before.jsonl`, `bdefg-before.jsonl` |
| whole Simplex target on it | 00:41-00:49 | 893 tests, 89 red names (`logs/ZTronLPSimplexTests-before-names.txt`): the same set as the newest recorded list (`whole-simplex-after-cutoff-names.txt`); 2 fewer than the 91 of the brief, both repaired since |
| Lean `lean/SideRounding.lean` | 00:37, 00:41 | compiles clean, axioms propext, Classical.choice, Quot.sound |
| build 2: the repair and `RowSideRoundingTests` | 00:50 | failed: my test helpers copied the engine, which is not copyable (`logs/build-2.log`) |
| build 3: the same with the helpers corrected | 00:52-00:57 | complete, 300 s; the finding suite: A, B, C, D and E's default LP green; my own tests red where I had the arithmetic of the expectation wrong (four last places of the side are worth 1.17e-5 in x, whose factor is 1e-5) and on 16 runs that ended in the failure "no dual ray proves it" (`logs/new-1.log`) |
| the families on build 3 | 00:57-00:59 | `logs/probe/fam-*-1.jsonl`, `side-1.jsonl` |
| the launching session: hand back by 02:20 UTC, 5 builds in all | 01:01 | F not started; the engine repair of the checkout (`SimplexEngine+Primal.swift`) is not in this lane |
| build 4 of 5: the pass also decides a claim that neither method proves | 01:02-01:03 | complete, 31 s; `RowSideRoundingTests` 12 of 12 green; the finding suite 4 red names (E twice, F, G); the families: 5 runs of "parallel" went from a failure to an "infeasible" that a point within the tolerance contradicts |
| whole Simplex target on build 4 | 01:07-01:09 | stopped by me after 2 minutes (my own processes, by id): the sources were to change once more |
| build 5 of 5: an "infeasible" of that pass is not used where nobody had a proof | 01:21-01:22 | complete, 41 s; `RowSideRoundingTests` 13 of 13 green; the finding suite the same 4 red names |
| the whole Simplex target on build 5 | 01:24-01:33 | 906 tests, 87 red names (89 before): 3 green now, 1 new, see below |
| the search's recorded filter on build 5 | 01:33-01:41 | its 31 red names, none new |
| the families on build 5 | 01:23, 01:41-01:44 | `logs/probe/fam-*-3.jsonl`, `side-3.jsonl`: the table below; no run became "infeasible" |
| proof suites, interior point, facade, CP-SAT on build 5 | 01:47-01:55 | no red name that this repair brought; see "The neighbours" |
| kit `kits/REP-final` | 01:44 | 5 files, the tree of build 5 without my probe |

## What each finding is (before any source edit)

One cause for A, B, C and D. Both simplex methods end "infeasible" when a basic value is outside a bound by more than 1e-7
(absolute, in the scaled problem) and nothing can move it. The claim is then checked as a Farkas certificate
(`SimplexEngine.certifyInfeasibility`, `CompiledLP.farkasCheck`), in exact arithmetic on the numbers as stored, and it passes: the
stored numbers really have no point. But a stored number is the typed one to its last place, and a row of large numbers is
missed by a few units in the last place at every point it was made for. The package's own measure of a violation has had a
floor for that since STB-04 (`CompiledLP.roundingFloors`, 4 units in the last place of the row's terms); the proof had none.

| letter | the row | the point misses it by | last place of the side | 4 last places of the terms |
|---|---|---|---|---|
| A | `-2.27 x_0 - x_1 + 2.45 x_4 = 2710753696.45` | 3.08e-7 | 4.77e-7 | 1.91e-6 |
| B | `1e-5 x_0 + 79759 x_1 = 159518.00002` | 6.8e-12 | 2.9e-11 | 1.2e-10 |
| C | a row with the side 1206426023697.88 | 9.9e-5 | 2.4e-4 | 9.8e-4 |

A: in the search the node (or the probe) with x_4 = 187886176 fixed: x_1 comes out at -344979226.9999995 against its bound
-344979227. The phase-one verdict says it, the Farkas check signs it (`logs/probe/ac-before.jsonl`). The dual engine escapes
only by its path; without the presolve's rules both say it.
C: the root LP itself, 0 nodes: rule M1 leaves x_4 the range [401905822.0473633, 401905822.0476074] with every other column
fixed, and row 0 asks for a value 1e-4 beside it.
D: the presolved problem says it. x_2 = 19.482051 leaves row 0 (terms of 7.8e5), whose side becomes 5.34; the engine's own check
passes on the reduced numbers, the ray mapped back does not on the model as given, and the solve ends in `numericalFailure`.

## The repair of A, B, C and D

The owner's rule: a defense must not refuse a healthy case; weaken by the measured error. So no refusal is added and no tolerance
is widened for the runs that never claim "infeasible": the proof of "infeasible" gets the floor that the measure of a violation
has.

1. **The amount** (`Simplex.sideRounding`): the side of a row is known to 4 units in the last place of the larger of its terms at
   the point where the claim is made and of the side itself (`CompiledLP.roundingFloorUnits`, the constant of
   `CompiledLP.roundingFloors`), and never to more than the feasibility tolerance relative to max(1, |side|): terms that cancel
   from 1e30 give no licence.
2. **The question** (`SimplexEngine.sidesThatUndoTheClaim`): does the ray still certify with every side moved out by that? If it
   does, the claim stands at once, as before, bit for bit: no extra run, no warning. If it does not, the "infeasible" rests on
   the last places.
3. **The answer** (`SimplexEngine.decideOnMovedSides`): the method that made the claim decides once more, from the same basis, on
   the sides moved out by that amount. What it ends in is the answer. The sides of the problem are put back when the run returns
   (`conclude`), so a node's successor sees nothing of it. A pass that fails leaves the claim as it was, with a warning: the repair
   turns no claim into a failure.
4. **The presolved problem (D)** (`Simplex.reducedClaimIsWithinRounding`, in `solveReduced`): a row that presolve took columns out
   of does not show what its side was known to. So the ray of a reduced problem's "infeasible", mapped back, is asked the same
   question on the model as given; where it proves nothing there, the model is solved without presolve.

What it proves (`lean/SideRounding.lean`, exact arithmetic over Rat; no doubles, and not that the Swift code meets the hypotheses):
`moved_certificate_proves` (a ray that certifies on the moved sides proves that every point misses some row by more than its
amount), `certificate_of_the_moved_rows_proves_the_typed_model` (so no point of the model as typed exists, if each typed number is
within half a last place of the stored one: a claim that is kept is a proof about the typed model too), `typed_point_is_a_point_of_the_moved_rows`
(a point of the typed model is a point of the moved rows: it is not lost). Refuted, and kept as refuted: `exact_certificate_is_no_proof`
(B's own numbers), `half_a_unit_is_not_enough` (A's own row: 1.29 half-units), `the_reduced_row_does_not_know_its_floor` (D),
`a_weak_certificate_decides_nothing`, `the_floor_of_another_point_is_not_enough` (the known limit: the amount is measured at the
engine's point, and a point with larger terms may be missed by more).

5. **A claim that neither method can prove** gets the same pass before the run gives up. Without it 32 of the 2,520 runs
   of the family below still ended in `numericalFailure` on models that have a point (build 3; 54 before any change): their ray is
   worth less than the rounding of its own check. The pass may find a point there, and nothing else: on build 4, where its "infeasible" was used too, 5 runs of the
   family "parallel" (models 220, 226, 1036, 1098) went from a failure to an "infeasible", and all four models have a point that misses
   no row by more than 1.1e-7 relative (exact arithmetic; 226: 4.5e-10). So an "infeasible" of that pass is not used, and
   the run fails as before (`thePassDoesNotProveWhatNeitherMethodCould`, red on build 4 for the dual method). The gate's tests are
   unchanged: where the ray does hold beyond the last places (a planted rejection), the pass is not made.

What moved, all runs against the same runs on the lane as given (`authors/scratch/py/diff.py`, exact judge `judge.py`):

| family | runs | the same bit for bit | what moved |
|---|---|---|---|
| planted (decades 3 to 6) | 9,600 | 9,600 | nothing |
| moved (one number moved, rep-pre2's) | 9,600 | 9,600 | nothing: the 301 models further than 1e-5 from a point (exact) are infeasible in 1,804 of 1,806 runs and a failure in 2, as before |
| lp (lpwide, lpbig) | 4,800 | 4,796 | lpbig 66 infeasible to optimal (2), lpwide 66 failure to optimal (2) |
| mip (mipwide, mipbig) | 4,800 | 4,794 | mipbig 366 and 328 infeasible to optimal (4 LP runs); mipbig 322 (search, dual) 50,012 iterations to 20, the same optimum to 2.7e-11; mipbig 251 the last digits |
| pre21 (PRE-21's generator) | 4,500 | 4,493 | 30111 infeasible to optimal (search, primal), 30056 infeasible to optimal (2 LP runs); 4 searches with other iteration counts, the objective the same bit for bit |
| parallel | 9,000 | 8,948 | 559 failure to unbounded (4 runs, HiGHS the same); 48 runs that fail as before after one more pass (225 iterations more in 10,518) |
| netlib (13 problems) | 52 | 52 | nothing |
| side (new, see below) | 10,080 | 9,622 | 392 infeasible and 54 failures to optimal; 12 with other numbers in the same status |

Every answer that changed misses no row or bound by more than 2e-11 relative to max(1, |side|) (exact arithmetic).

"Side" is a new family (`authors/scratch/py/fixedfam.py`, in `RowSideRoundingTests` too): 420 models of two rows around a point with
values up to 1e6, 1e8, ..., 1e13, the sides the plain double sums at that point. Its worst planted miss is 1.24 last places of the terms.
Before: of 2,520 runs 392 "infeasible" and 54 failures. After: 2,520 optimal, no answer beyond the checker's limit. The same models with every column fixed and
the equality's side moved by 8 or 64 last places: the same answers before and after, "infeasible" from 1e9 up on all of them.

## G: the cause, and the smallest repair (not built: `Sources/ZTronLPBranchAndBound` belongs to another agent at this hour)

The root presolve (mode `.boundsOnly`) frees the row `1000 x_0 + 1000 x_2 >= 0` (rule P2: the bounds imply it). At the node x_1 = 3
the primal simplex ends on (-9.0000015e-8, 3, 0, 1.00000009), inside its tolerance of 1e-7. `IncumbentRule.admits` is asked on the
search's problem (`TreeSearch.swift:587` and `:1061`), where the row has no side any more, and admits it; the final check
(`BranchAndBound.swift:541`) asks the same rule on the model, whose row the point misses by 9e-5, and the search ends in
`numericalFailure`. The dual engine ends on the vertex (0, 3, 0, 1) and escapes only by that.

Smallest repair, in two places of `TreeSearch.swift`: (1) the tree is given the problem with the rows as they were given and the
presolve's column bounds (in mode `.boundsOnly` it has the same rows and columns as `lp`), and lines 587 and 1061 ask
`IncumbentRule.admits` on it; (2) `solveWhole` (line 748) solves that problem under the node's bounds in place of `lp`: with (1)
alone the leaf is refused and its whole solve, without the row, ends on the same point.

Checked without a build: the leaf x_1 = 3 as a model of its own, with the row in place, is answered (-9e-8, 3, 9e-8, 1.00000009),
-2.98999995, by both engines, which is HiGHS's value; and the search without rule M2's rows freed (`presolveRules` without P2 to P4) ends
optimal at -2.99 with both. So (1) and (2) together would end the default search in "optimal".

## E: what the rule of A decides, and what it does not

- `theDefaultLPSolveFindsThePointOfAModelWithACancelledSide` (lpbig 66): decided by the rule itself (4., the ray of the presolved
  problem asked on the model as given), nothing was added for it. Green with both methods: -170350.11407341209, the answer of
  `presolve: false`; exact least distance of the model from a point 7e-17. HiGHS 1.16.1 says "Infeasible" with presolve and without.
- `aRowThatACancelledSideIsLeftOfIsNotProofThatThereIsNoPoint` (`presolve: .reduce`): stays red. The root LP of the reduced problem is
  infeasible with a ray that holds on the reduced row beyond its last places (`the_reduced_row_does_not_know_its_floor`), and the search takes it
  without asking the model: `BranchAndBound.swift:622` in this lane, `:685` in the checkout (`case .infeasible` of the root's outcome). It is not the bound tightening,
  which would leave its own warning. It needs the question of 4. there, and where the answer is yes the search as with `.boundsOnly`, the path that
  `dropped` already takes. Two things stand in the way of a plain call: `Simplex.reducedClaimIsWithinRounding` is internal to `ZTronLPSimplex` and takes a
  `SimplexOutcome`, so the search needs a `package` form of it that takes the ray and the point; and `ReducedRoot.expanded` (`:615` in the
  checkout) drops the ray, so the question has to be asked before it. Not built, not tried.
- `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit` (1.049e-6 for 1e-6): stays red, by decision (item 80); no "infeasible" is in it.

## F: not started (time limit)

`aModelBeyondTheCheckersLimitIsStillCalledInfeasible`: the cause as far as the traces show it. Every point of the relaxation misses a row by 3.44e-6
(exact), more than the checker's 1e-6, and no claim of "infeasible" is made at all: the engine's tolerance is relative to the
terms of a row (3e4 in row c2), so it ends "optimal" at a point 1.15e-3 outside c2, the search refuses that point at its only leaf, and the leaf
stays unresolved. The rule of A neither causes nor cures it. What would keep both sides of the older note: a certificate that
holds with every side moved out by the checker's limit, asked where a leaf is left unresolved (`TreeSearch.leftUnresolved`): one exists
here (3.44e-6 > 1e-6), and none can exist for the three models that have a point within 9e-8. That is the search's file.

## Older than this pass, and not touched: "infeasible" within the tolerance

The repair is about the last places of a row. A model whose stored numbers are out of reach by more than these and by less than the
tolerance is called infeasible as before, with a certificate that is exact. Counted with exact arithmetic, the same before and after, LP
solves: of the 1,500 models of nearly parallel rows about 170 have a point within 1e-7 (relative) and about 100 of these within
1e-9; of the 1,600 moved models 41 to 48, and 8 to 11. HiGHS says "Infeasible" with presolve on the ones I ran it on (220, 226, 1036, 1098).
It is known, and has its failing test (`withoutPresolveARowMissedByLessThanTheToleranceIsNotCalledInfeasible`, whose model of size 1 stays red; its model at
1e8 and `aRowThatNeedsABoundWithinTheToleranceIsNotInfeasible`, at 1e9, are out of reach by last places only and are answered now); the choice is item 80's. The mechanism built here would carry it (the amount is
one function, `Simplex.sideRounding`), and it would also give a point to models that are out of reach by less than the
tolerance and rightly called infeasible today: that is why it is a decision and not part of this repair.

## HiGHS 1.16.1 beside it (`py/highs.py`, MPS files of the doubles with 17 digits, presolve on / off)

| model | HiGHS | the package now |
|---|---|---|
| A, pre21c 30111 (maximised) | Optimal 4119690566.74 / 4119690562.34 | optimal 4119690568.132 with both node engines |
| B | Infeasible / Optimal 2.00000068 | optimal, 1.99998904 (`presolve: false`), as with presolve before |
| C, pre21c 30117 | Infeasible / Infeasible; its relaxation Optimal -110657719.72 both ways | optimal -110657720.25 without P2 to P4, -110657719.75 by default: within the search's gap |
| D, lpwide 66 | Infeasible / Optimal -1703.4731939 | optimal -1703.5011407 |
| E, lpbig 66 | Infeasible / Infeasible | optimal -170350.11407 |
| F | Infeasible / Infeasible | `numericalFailure` (red) |
| G | Optimal -2.98999995 / -2.99 | `numericalFailure` with the primal simplex (red) |
| mipbig 328, relaxation | Optimal -12292.49873 / -12292.49863 | optimal -12292.49943 (was infeasible) |
| mipbig 366, relaxation | Infeasible / Optimal 858429.61849 | optimal 858429.61849 (was infeasible) |
| pre21c 30056, relaxation | Optimal 1129815831.2 both ways | optimal 1129815831.16 (was infeasible) |
| parallel 559 | Unbounded / Unbounded | unbounded (was a failure on 4 of 6 runs) |

## The whole Simplex target, before and after

Before: 893 tests, 89 red names, 281 issues, 460 s (`logs/ZTronLPSimplexTests-before.log`). After: 906 tests (my 13 are new), 87 red names, 281 issues,
551 s at another load (`logs/ZTronLPSimplexTests-after.log`).

Green now, red before (older open findings of the same cause: one unit in the last place over a bound):
- `aRowThatNeedsABoundWithinTheToleranceIsNotInfeasible` (`ReviewSPX04Steps6to9Tests`)
- `theTwoConclusionsGiveTheSameAnswerOnACrossingWithinTheTolerance` (`KeptFactorsFindingTests`)
- `theTwoConclusionsGiveTheSameAnswerOnTheCrossingAtALargeMagnitude` (`KeptFactorsFindingTests`)

Red now, green before:
- `largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays` (`BoundShiftTests.swift:866`), one of its expectations, the count
  `infeasible >= 1 && infeasible <= 4`: it is 0 of 40 now. The three runs it counted had a planted drift and ended "infeasible" with certificates worth
  4e-19 and 7e-17, on instances made around a point; the comment of the test says that these are out of reach by one
  rounding and that the run without the drift calls them optimal. Now they end optimal: the same test asks of every optimal run the
  known optimum within 1e-6 and no violation beyond the tolerances, and no such expectation failed; its other count, 15
  failures, is the same. It is left unedited: no build was left to run a changed pin, and the count is to be read on the merged tree, whose primal
  method has changed. **It has no green twin**: the rules ask for one, and no build was left to compile and run it. The twin is the same test with
  `#expect(infeasible == 0)` in place of that line (not compiled, not run).

Inside the names that were red before (issues counted per test, before and after):
- `theAnswersOnTheModelsRunOnHiGHS` (`CrossedBoundsEngineTests.swift`, a note suite that pins the answers "as they are"): 2 issues before, 8
  now. The 2 are gone (`0.7 z >= 7e8, z <= 1e9` is optimal without presolve, as pinned and as HiGHS says). The 8 are four models, both methods, whose
  pinned answer without presolve was "infeasible" where the package says "optimal" with presolve: `0.1 z = 1e8, 0.7 z = 7e8`; `z = 1e12, z = 1e12 + one unit`;
  `0.1 z = 1e11, 0.7 z = 7e11`; `0.7 z = 7e11, 0.1 z = 1e11`. At z = 1e9 or 1e12 no row is missed by more than one unit in the last place (0.36, 0.37 and
  1.00, exact arithmetic); now both runs say "optimal". HiGHS: optimal on the first both ways; on the third optimal with presolve and infeasible without; infeasible both ways on the second and fourth.
  Left unedited, for the merged tree: the third entry, `false`, of those four lines becomes `true`.
- `withoutPresolveARowMissedByLessThanTheToleranceIsNotCalledInfeasible`: 4 issues before, 2 now (the model at 1e8 is answered; the one at 1 is missed by the
  tolerance and not by last places, and stays).
- every other red test has the same issues as before.

## The search

The recorded filter (`filter-after-cutoff-names.txt`: 34 suites, 31 red names, on the same sources before this repair) on build 5: the same 31 names, none new, and
one issue fewer (`theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy`, 3 to 2) (`logs/bb-filter-after.log`, 439 s). Two more red names in that run,
`aRunIsTheSameEachTimeInOneProcess` and `theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies`, are of the Simplex target, matched by the same
filter words, and red before (`ZTronLPSimplexTests-before-names.txt`).

## The neighbours: the proof's suites, the interior point, the facade

No list of red names was on record for the interior point and the facade when I began. The session's inventory of the checkout
(`handoff/run-2026-12-23/inventory/`, 01:46-01:51 UTC, without this repair and with the newer checkout) is the twin used here. No warning of this repair stands in
the output of any of the three runs.

- Interior point (`logs/ipm-after.log`): 156 tests, 13 red names, 29 issues; the inventory has the same 13 names and 29 issues.
- Suites on proofs and crossed bounds (`logs/bb-gate-after.log`: `ReviewTRE02Step1`, `DualProof`, `RowAgainstABound`, `CrossedBound`, `Infeasib`): 15 red names, every one
  in a recorded list from before. Issue by issue against the last recorded run, 12 are the same; two are the tests of the section on the Simplex target; the third is
  `everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude` (`0.7 z >= 7e11`, z <= 1e12). **It stays red for another reason**: the three solves
  without presolve said "infeasible" and now say "optimal", at z = 999999999999.9994, and the test asks for z = 1e12 exactly. The row is short of its side by 3.86
  last places (6.7e-16 relative). That is decision 2 below: the answer is the optimum over the moved sides and may lie at their far end.
- CP-SAT (`logs/cpsat-after.log`): 1 red name, `theRecordHoldsTheEventsOfTheRelaxationsEngines`, the one of the inventory.
- Facade (`logs/facade-after.log`): 115 tests, 11 red names, 16 issues; the inventory: 11 names, 15 issues. Three differences:
  - `theSearchsUnboundedAnswerToAnLPHasAPointToCheck` is red here and green there. Its five answers are, to the last digit, those of
    `def04c-swift.log` of 23 December, before this repair; the checkout has repaired it since (`s4-own.log`), and my base is older than that.
  - `ordinaryIntegerBoundsAreUnaffected` is green here and red there, and `automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid` has 2 issues here and 1
    there: races between CP-SAT and branch and bound inside `Automatic()`, on models without a single row, so there is no side for this repair to move. Repeated
    six times on the binary of build 5 (`logs/race-1.log` to `race-6.log`): the first test is red in 4 of 6 runs and green in 2, the second has 3 issues in all six, with
    1 to 9 of 10 runs won by CP-SAT at 2 threads and 2 to 5 of 10 at 8.

## The kit, and the merge with the newer checkout

`kits/REP-final`: `Sources/ZTronLPSimplex/SimplexEngine+RowSides.swift` (new), `SimplexEngine+Driver.swift`, `SimplexEngine.swift`, `Simplex.swift`,
`Tests/ZTronLPSimplexTests/RowSideRoundingTests.swift` (new, 13 tests). The Lean file is not in it: `lean/SideRounding.lean`
(compiled clean with the 4.36.0 binary, exit 0, no `sorry`; `logs/lean-SideRounding.log`).
Three-way merge with the checkout (`diff3 -m`): no conflict; no hunk of mine is in `SimplexEngine+Primal.swift`. The merged `ZTronLPSimplex` module type checks
(01:47 UTC, against the engine files the checkout still had at 01:52). The merged tree has not been built or tested.

Two sentences elsewhere are incomplete now and are not mine to write: `README.md:478-480` and the row "`infeasible` | Farkas ray" of the table at
`SPECIFICATION-v0.2.md:482`. In both: a claim whose ray no longer certifies once every row side is moved out by four units in its last place is decided once
more on the moved sides.

## Decided alone

1. The amount: four units in the last place of the larger of the row's terms and its side (the constant of the package's own measure), at most 1e-7 max(1, |side|);
   all rows at once, one pass per run.
2. The answer of that pass is the optimum over the moved sides: B is 1.99998904 and not 2, the value the default solve gave already. Its bound is
   a bound of the model.
3. A pass that fails leaves the claim as it was, "infeasible" with a warning, and not a failure.
4. A claim without any proof gets the pass for the point it may have overlooked; an "infeasible" from it is not used.
5. Where the presolved claim proves nothing on the model as given, one more solve without presolve (its time is not measured).
6. Two fault hooks (`failOnMovedSides`, `stopOnMovedSides`, `package`) for the tests of 3 and of a stop.
7. Two tests with pinned counts and answers are left unedited (above), without green twins: no build was left.

## Not checked

A release build. The merged tree. The whole search and Core targets (the recorded search filter, `HandedOnEndsTests` and `RemovedRowsHoldTests` only). A MIPLIB run. The interior point on
the families: it has the engine's part of the repair (its crossover calls `engine.run`, `InteriorPoint.swift:548`), but not the presolved part, which is in
`Simplex.solveReduced` and which the crossover does not go through. Its mapped-back ray is read by the exact check alone (`:572`), so a model like D or E can still end
there in a failure or in "infeasible". Read in the code, not tried. The engine's other options (parallel dual, other
factorizations) on the families. The time of the extra check on large node LPs.
Unchanged and not looked into: pre21b 20128 (primal, "primal feasibility could not be maintained"), which may be what the checkout's repair of the primal method is about.
