# MPR-04.1 to MPR-04.5: report of the author

Model: claude-fable-5-2. Scratch copy: `/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg`.
Kits: `/private/tmp/claude-501/s/149215044765/scratchpad/mpr04/kits`. Logs: `.../mpr04/logs`.
Drafts and the edit lists that were applied: `.../mpr04/authors/scratch` (`apply.py`, `edits_*.py`,
`s*-tests.swift`, `s*-source-append.swift`, `clock.txt`).

## Before the first step

- The tree was MPR-03's kit 7, file for file (`diff -rq` against `S/base`: no difference; no file
  under `Sources` or `Tests` newer than MPR-03's `core-after7.log`). So MPR-03's four `-after7` logs
  are the "before" of this group (copied as `logs/*-before.log`, names in `logs/*-names-before.txt`):
  Core 88 failing names, Simplex 45, Branch and bound 227, Optimizer 9. I did not run the four
  targets again before step 1.
- Lint before: 13 lines (`logs/lint-before.txt`), none in the group's files.
- Method, as MPR-03's author: tests and code drafted as edit lists in `authors/scratch` before a
  step's clock, dry-run (`apply.py <group> --dry`: every replacement must match once), then applied.
  Each step below gives wall time from the first file written to the kit, the seconds of builds and
  test runs inside it, and the difference. Load averages were between 57 and 466 during the steps.

## Design that all five steps share (decided before step 1)

1. **Live first-formula duals.** The steps undone in the reverse walk of `expandDual` and of the
   basis expansion read reduced costs from the costs and columns of the problem as given
   (`singletonClaim`, `forcingDual`). A step recorded after a substitution reads a problem whose kept
   column has the cost `c_k − q·c_j` and the entries `a_rk − q·a_rj`. By Y2 the reduced cost of the
   kept column in the problem as given equals that one exactly when the removed equation carries the
   first formula's dual. That dual depends on the duals of the other rows of the removed column, which
   the walk writes. So: the first formula's dual of every doubleton equation is written before the walk
   (after P6's duals, latest step first) and computed again whenever a dual it reads is written
   (`Presolve.PendingDoubletons` in `PresolveRules+Doubleton.swift`: an index row → steps, a heap that
   takes the latest step first, each step once per write). Without it a singleton row that a
   substitution creates takes a wrong dual (the test `aRowRemovedAfterTheSubstitutionReadsTheReducedCostOfThen`
   shows the pair that is not optimal). A presolve without a doubleton step does nothing new, bit for bit.
2. **Which c_j and which column** (open point of the brief): the working cost and the working entries
   the step recorded (`record.cost`, `record.column`), in the recorded order; a row that had left the
   problem by then is not in the sum. This is how P6 does it ("the working cost when the rule fired").
   Test: `aDoubletonAfterADoubletonTakesTheCostItHadThen` (the cost 3 of the problem as given would
   leave d_j = −1).
3. **Sign convention**: that of `expandDual` (minimization form, d = c − Aᵀy, lower bound d ≥ 0),
   the same as the Lean file.

## MPR-04.1: the first formula (x_j basic)

- **Clock**: 16:35:12 (test file written) to 16:48:37 (kit): 805 s wall, of which 629 s in three
  builds and runs (94 s red, 398 s green, 137 s green again after the re-pin below); 176 s without them.
- **Red** (`logs/MPR-04.1-red.log`, against the unchanged sources, which compile the tests): 3 tests,
  35 issues, all in the new file: `theDoubletonDualZeroesTheRemovedColumn` (the row's test; 30 issues),
  `aRowRemovedAfterTheSubstitutionReadsTheReducedCostOfThen` (3), `aDoubletonAfterADoubletonTakesTheCostItHadThen` (2).
- **Green** (`logs/MPR-04.1-green.log`): `PresolveTests` and `PresolveMILPTests`, 423 tests in 2 suites, passed.
- **Built**: `Presolve.PendingDoubletons` (`PresolveRules+Doubleton.swift`); in `Presolve.swift`
  `expandDual` and the basis expansion with duals start it, tell it of every dual they write
  (duplicate rows, forcing rows, singleton rows) and leave the first formula's dual on the equation at
  the doubleton step. Also for a dual ray (`objective: false`), without the cost. The statuses of the
  basis are still MPR-03's placeholder.
- **Tests continue `PresolveTests` in a file of their own**, `Tests/ZTronLPCoreTests/PresolveTests+Doubleton.swift`
  (an extension of the suite, as MPR-03 did for `PresolveMILPTests`), with helpers of their own: the
  helpers of `PresolveTests.swift` are private to that file.
- **Edits in a test file that is not mine** (`PresolveMILPTests+Doubleton.swift`, MPR-03's):
  - `theDualSideOfADoubletonKeepsTheModelsShape`, line 1492: the pin `duals.first == 0` (the
    placeholder: "the removed equation's the 0 the vector starts with") is gone, `duals.count == 3` stays.
  - `theFingerprintOfProbingsFamiliesWithTheDoubletonRule` (line 1967) and
    `theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule` (line 1993): both hash "everything a
    result shows" (`ProbingTests.whole`), which holds `expandDual` and `expandBasis` on fixed arguments,
    in mode `.reduceMILP` with the rule on. They pinned the placeholder's duals. Seen red in the first
    green run (`logs/MPR-04.1-green-before-repin.log`: 2 issues), then pinned to the measured values
    (8011931385887005692 → 2637653197808260359; 13392836802720092125 → 16210194552157802119), with a
    comment at each that names the step and the old value. **I did not foresee these two; they are
    pinned again in steps 2 and 3, which change the same maps.**
- **Not yet in this kit**: the second formula (a kept column on an end that the removed column
  supplied still gets the first formula: the pair is then not optimal; step 2); the basis statuses
  (step 3); the rule in mode `.full` (step 4). Mode `.reduceMILP` owes no duals (`hasDualPostsolve`);
  the functions do there what they do anywhere and do not trap.
- **Not checked by a hand test**: a write that reaches a waiting step through the equation of another
  waiting step (two levels of `wrote`). The models of this step have one level, or two steps with
  empty recorded columns.

## MPR-04.2: the second formula (a transferred end)

- **Clock**: 16:49:13 to 17:04:50 (kit): 937 s wall, of which 792 s in three builds and runs
  (124 s red, 446 s green, 222 s green again after the re-pin); 145 s without them.
- **Red** (`logs/MPR-04.2-red.log`, the tests against the code of step 1): 4 tests, 39 issues:
  `aTransferredBoundPutsTheDualOnTheRemovedColumn` (the row's test: 8 cases, q > 0 and q < 0, a
  reduced cost of each sign, two vectors of reduced duals; 32 issues), `onlyAnEndThatWasTransferredMovesTheDual` (2),
  `theFixedCaseWithACostThatLeansOnTheTransferredEnd` (3), `aRayThroughATransferredBoundCertifies` (2).
- **A confirmation, green before the code**: `theFixedCaseWithACostThatLeansOnTheOwnEnd` (`exF (−1)`: the
  first formula of step 1 is the right dual there).
- **Green** (`logs/MPR-04.2-green.log`): 428 tests in 2 suites, passed.
- **Built**: `Presolve.doubletonLean(kept:y:objective:)` (d'_k and the end it leans on) and
  `Presolve.doubletonDualGoesToRemoved(leansLower:leansUpper:record:)`; `expandDual` and the basis
  expansion with duals move the equation's dual at the doubleton step, by the same two functions on
  the same number, and tell `PendingDoubletons` of it.
- **Decisions of this step (open points of the brief)**:
  - **Where d'_k comes from**: it is not computed on the reduced problem. It is the reduced cost of the
    kept column in the problem as given under the duals of the walk, with the first formula's dual on
    the equation (`singletonClaim`'s sum): the same number by Y2, and right also where steps recorded
    after the substitution have been undone in between.
  - **What "= 0" is**: `singletonClaim`'s threshold, by calling that function: |d'_k| not above
    `(n + 1)·ulp(1)·(|c_k| + Σ|a·y|)` over the n stored entries of the column. No named tolerance, no
    new constant. A d'_k that is NaN or infinite leans on neither end.
  - **The second formula as written**: `y_i(first) + d'_k / a_k` with the recorded (working) entry a_k,
    not the row's `(c_k − Σ_{r≠i} a_rk·y_r) / a_k` from the column of the problem as given: the two
    agree in exact arithmetic where no earlier substitution changed the entry of x_k in the equation
    (the row's test compares them to 1e-12), and only the first is right where one did.
  - **`expandDual` has no statuses**, so it reads the end off the sign of d'_k (the rule of the Lean
    file's `choose`). The basis expansion writes the same dual (one rule for both, as for singleton
    and duplicate rows) and takes the statuses by the status rule of step 3.
  - **Dual rays** (`objective: false`): the same rule without the costs. `Simplex.solve` never hands
    a ray back through this rule (`usedRulesBeyondV01` is set by the workspace for every rule outside
    `.v01`, this one included, and `certificateSolve` then solves again without presolve).
- **Edits in MPR-03's test file**: the two fingerprints again, measured in the first green run
  (`logs/MPR-04.2-green-before-repin.log`): 1365522022655689651 and 12688595243689602249.
- **Not yet in this kit**: the basis statuses (step 3); the rule in mode `.full` (step 4).

## MPR-04.3: the basis

- **Clock**: 17:05:05 to 17:47:56 (kit): 2571 s wall, of which 2134 s in five builds and runs, all
  slow by load (load averages 285 to 999 while they ran): 488 s red, 1186 s green (a whole rebuild
  after the change in `ZTronLPCore`), 140 s, 119 s and 201 s for three more runs after repairs of
  my own test (below); 437 s without them. At 17:43 I wrote a STOP line into `scratch/clock.txt`
  on a wrong estimate of the time, read the clock (357 s then), corrected the line and went on.
  **The session should know that this step stands at 437 of 480 s only when every build and run
  is left out as slow by load.**
- **Red** (`logs/MPR-04.3-red.log`, against a stub: the four new fields of the record filled with 0,
  the statuses the placeholder of MPR-03): 438 issues in 7 tests: `doubletonsPostsolveTheBasis` (the
  row's test, 372), `theFixedCaseTakesTheEndByTheSignOfTheReducedCost` (36),
  `aTransferredEndMakesTheKeptColumnBasicWithAndWithoutDuals` (16), `theHandModelsExpandedBasisIsOptimal`
  (`Y8_example`, 8), `theStepRecordsTheBoxOfTheKeptColumnOnBothSides` (4), and two of MPR-03's that hold
  the record: `aDoubletonIsSubstituted` (the record pin, which I extended by the four fields) and
  `theFingerprintOfTheLinearProgramsWithTheDoubletonRule` (it hashes the steps' text).
- **Confirmations, green before the code**: `aKeptColumnOffTheTransferredEndsLeavesTheRemovedColumnBasic`,
  `aRowWithoutBoundsLeavesBeforeTheDoubletonPostsolveCouldMeetIt` (point 4: rule P2 removes a row
  without bounds before the rule can meet it), `aRowWithoutBoundsThatReachesTheRuleKeepsItsLogicalAsAHint`.
- **Green** (`logs/MPR-04.3-green.log`): 436 tests in 2 suites, passed.
- **Three runs that were not green, all by my own test `doubletonsPostsolveTheBasis`, none by the code**:
  the test makes the reduced basis from the planted point ("at a bound" means nonbasic).
  (1) `logs/MPR-04.3-green-before-repin.log`: 34 issues on 17 of the 100 seeds: it compared the reduced
  value with the end of the box to the last bit; a transferred end is ulps away from the planted
  value (MPR-03 does not widen continuous ends: 35 values, the farthest by 6.9e-16 relative), so a
  column on its end was named basic with a reduced cost of up to 2.6. Now read to 1e-9 relative.
  (2) `logs/MPR-04.3-green-second-try.log`: 70 issues: my tolerance called an infinite bound "near".
  (3) `logs/MPR-04.3-green-third-try.log`: 2 issues, seed 41: a box whose two ends are ulps apart
  (the fixed case in exact arithmetic); the test named the lower end where the reduced cost leans
  on the upper one. Now the sign of the reduced cost names the end there (3 such boxes).
  **Not checked by a probe: that (3) is what I say it is.** I read it off the rule and the numbers
  (one seed of the degenerate family, both rule sets, a basic column with reduced cost −1.2); the
  repaired test is green.
- **Built**: the record of a doubleton step carries the box of the kept column on both sides of the
  step (`keptLower`, `keptUpper`, `keptLowerAfter`, `keptUpperAfter`: four fields added; the
  supplier per end, `lowerFromRemoved` and `upperFromRemoved`, was there, set only where the
  removed column's bound is strictly tighter, so a tie is recorded as x_k's own).
  `Presolve.doubletonEnd(status:leansLower:leansUpper:record:)`; the `.doubleton` case of the basis
  expansion: x_k basic or free: x_j basic. Otherwise the end: by the status where the two ends of
  the box after the step differ, by the lean of d'_k where they are one value or the status is
  `.fixed`; with no lean (d'_k read as 0, or no duals) an own end first, the lower one first. The
  end supplied by x_j: x_k basic, x_j at its supplying bound (`.fixed` where its bounds are equal).
  Otherwise x_j basic and x_k `.atLower` / `.atUpper` by the end, `.fixed` only where its bounds
  before the step are equal. The logical of the equation: `.fixed`.
- **Measured on the 100 planted instances (two rule sets, 828 doubleton steps), by branch**: x_j
  basic by a basic x_k: 341 (and 1 that comes back free); x_j basic by an own bound of x_k: 289
  (239 lower, 50 upper); transferred end: 197 (x_j at its lower bound 177, at its upper 20); **the
  fixed case (a box of one value): 0**, so it stands on hand-built tests only
  (`theFixedCaseTakesTheEndByTheSignOfTheReducedCost`, `theFixedCaseWithACostThatLeansOn…`). Largest
  |d_j| of a basic removed column 1.8e-15, largest |d_k| of a kept column made basic 3.6e-15
  (the row's 1e-9); dual infeasibility 0, complementarity 7.1e-15; 800 all-logical bases expanded
  to m basic columns that factor.
- **Edits in MPR-03's test file** (`PresolveMILPTests+Doubleton.swift`, lines of kit 3): the record
  pin of `aDoubletonIsSubstituted` (1126: four fields more); `theDualSideOfADoubletonKeepsTheModelsShape`
  (doc 1486, the dual pin of step 1 at 1498, the basis pin at 1504); the three fingerprints
  (1888 to 1891: 7231215727735192011 became 6939562983181824492; 1975 to 1978: now
  4615897507325415909; 2002 to 2005: now 15633766152334128073).
- **Not yet in this kit**: the rule in mode `.full` (step 4); `reduceBasis` does not invert the
  transferred case (a basis of the problem as given, reduced and expanded again, need not be the
  same basis); a search that asks `expandBasis` on a `.reduceMILP` result
  (`BranchAndBound.expandedSimplex`, with the reduced duals) now gets these statuses for a
  doubleton pair instead of "x_j basic" (m basic columns as before).

## MPR-04.4: the rule in mode `.full`, and the round trip through the simplex

- **Clock**: 17:48:37 to 17:55:59 (kit): 442 s, every build and run counted (the machine was not
  slow then): 11 s for a red that did not compile (a missing `import ZTronLPNumerics`), 16 s red,
  85 s first green try, 147 s green.
- **Red** (`logs/MPR-04.4-red.log`; the tests against a rule that does not run in mode `.full`): 82
  issues in the two new tests (`doubletonRoundTrips` 64, `thePointBoxAndTheTransferredEndsRoundTrip` 18).
- **First green try** (`logs/MPR-04.4-green-first-try.log`): 5 issues: seed 29 in both methods (the
  finding below), `m1InFrontOfP6KeepsTheOptimum` (an older pin, below), the two fingerprints of
  MPR-03.6 that hold a run of mode `.full` under `Rules.milp`.
- **Green** (`logs/MPR-04.4-green.log`): `PresolveTests` and `PresolveMILPTests` 436 tests, and
  `ZTronLPSimplexTests.DoubletonRoundTripTests` 2 tests, passed.
- **Built**: the gate of the rule is `removing` (modes `.reduceMILP` and `.full`) and the member in the
  rules (`PresolveRules+Doubleton.swift:533`, doc at 513; `Presolve.swift` docs of the member at 224
  and of `milp` at 266). `Rules.all` does not hold the member: nothing changes for a caller that
  does not name it. New file `Tests/ZTronLPSimplexTests/DoubletonRoundTripTests.swift`.
- **`doubletonRoundTrips`** (30 instances in debug, 100 in release; recipe of MPR-03.7 copied, the
  two must stay the same): `Simplex` takes no presolve options, so the solve with the rule is put
  together in the test as `Simplex.solve` does it (relaxed, `PresolveWorkspace` in mode `.full`
  under `.all` plus the member with the retry without implied-free columns, scaled, the engine,
  `Simplex.postsolved`); it leaves out the second solves of `Simplex.solve`. Asked per instance
  and method: both optimal; objectives within 1e-9 relative to max(1, |objective without
  presolve|) (PRE-19's reading); the postsolved pair optimal to 1e-6; the postsolved basis starts
  `Simplex(method, presolve: false)` at `.optimal` in 0 iterations; the rule took an equation.
  Debug, per method: 121 doubleton steps on 30 instances; largest relative difference 4.8e-15
  (dual), 1.0e-14 (primal); the pair misses optimality by at most 1.8e-14; 0 iterations on every
  instance asked (29 of 30); branches (dual): transferred end 33, own end 40, x_k basic 44; a box
  of one value: 0.
- **`thePointBoxAndTheTransferredEndsRoundTrip`**: 8 hand models (the fixed case with cost +x_k and
  −x_k, `exT` both ways, q < 0 both ways, an own end both ways) under v0.1 and the rule, both
  methods: one step each, 0 iterations each, the fixed case twice.
- **Finding (not repaired, and not the doubleton rule's; a failing test after the kit)**: planted
  instance 29 (a maximization, 4 planted doubletons) has an optimum, and presolve in mode `.full`
  records "a column that improves forever": column 0, direction +1, bounds [−3.91, ∞), a column
  in no doubleton step. **The record is made under the default rules without the rule too** (the
  finding test asks both and both fail: `DoubletonFindingTests.aModelWithAnOptimumGetsNoColumnThatImprovesForever`,
  red output `logs/MPR-04.4-finding-red.log`). The record's ray does not pass the ray check on the
  problem as given, so `Simplex.solve` refuses it and solves again without presolve
  (`presolveRecordIsRefused`): a default solve answers right and pays presolve and a second solve.
  My hand-driven solve does the same check, counts the instance (1 of 30 in debug; at most a tenth
  is allowed) and does not ask the oracle of it: no postsolve is left to ask. So the row's "on
  100 planted instances" holds on those whose presolve stands. Which rule writes the record and
  why: not found out (the statistics of the run are in the red output).
- **The session's question on extreme ratios**: the planted instances have |q| from 0.133 to 6.43:
  **no pair with |q| ≥ 1e4 or ≤ 1e-4 is met** (0 of 121 steps per method), so row 4 measures nothing
  about MPR-03.3 (1) and MPR-03.4 (2). Over all steps the expanded x_j is outside its bounds by at
  most 5.0e-16.
- **Older pins, treated as the session decided for MPR-03.6** (number and assertions kept, the rule
  set named without the member, a twin with the rule on):
  `PresolveMILPTests.swift:2060` `m1InFrontOfP6KeepsTheOptimum` (it pinned that mode `.full` under
  `Rules.milp` keeps x_j of the circular case; twin in the same test: the rule takes x_j, columns
  [1, 2] left, 1 doubleton step, no free column singleton).
  In `PresolveMILPTests+Doubleton.swift`: `theDoubletonRuleRunsInTheRemovingModesAndOnlyWhenNamed` (1337;
  until now `…InModeReduceMILPAloneAndOnlyWhenNamed`, which pinned that mode `.full` never runs the
  rule: renamed, the control now both modes, mode `.full` without the member in the list);
  `theDoubletonRuleRunsInThePassAfterP6` (1842: the loop pinned the bits of mode `.full` under
  `Rules.milp`; now `.boundsOnly` as before, `.full` without the member, and 1 step with it);
  `theFingerprintOfTheLinearProgramsWithTheDoubletonRule` (1885: bits and steps of mode `.full`, now
  without the member); the two fingerprints at 1989 and 2016 (re-pinned: 2587854365497848971 and
  537309761245288596; one of their four runs is mode `.full` under `Rules.milp`).
- **Not in this kit**: `Rules.all` without the member (step 5, not built: the session's word);
  no way for a caller of `Simplex` to name the rule; dual rays through the rule in a solve.

## After kit 4: the four targets, the finding, the netlib probe, the lint

Step 5 was not begun: the session's word during step 4 ("do NOT put the doubleton rule into
`Rules.all` in this run … make no kit MPR-04.5"). Nothing of step 5 was ever written into the
package (two drafts lie in `authors/scratch`: `s5-tests.swift`, `edits_s5_tests.py`). The tree is kit
MPR-04.4 byte for byte (its 6 files compared with `cmp`) plus the finding file
`Tests/ZTronLPCoreTests/DoubletonFindingTests.swift`.

**The four targets on the tree of kit 4** (`logs/<core|simplex|bb|optimizer>-after4.log`, names in
`logs/<target>-names-after4.txt`; "before" is MPR-03's `-after7`):

| target | failing names before | after 4 | new | gone |
|---|---|---|---|---|
| Core | 88 | 89 | `activitiesStayCurrentThroughThePasses` | none |
| Simplex | 45 | 45 | none | none |
| Branch and bound | 227 | 226 | `noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline`, `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine` | `aLimitOfTheCallerLeavesTheOldAnswer`, `aLooseGapStopsEarlyAndReportsIt`, `theSearchForAPointFindsThePointOfParityModels` |
| Optimizer | 9 | 8 | none | `anOptimalPointStaysInsideLargeIntegerBounds` |

- **Core, the one new name: a caller that names the member.** `PresolveActivityTests.swift:395` (PRE-05.4)
  builds its rule set `beyondV01` as v0.1 plus `.doubletonEquations`, "which opens the gate of P1's
  test and does nothing else: by §7.4 doubleton equations run only in mode `.reduceMILP`", and
  `activitiesStayCurrentThroughThePasses` (601) runs it in mode `.full`. Since step 4 the member has a
  rule there: 14 issues on seeds 2, 25 and 42 (lines 641 to 652: the workspace is no longer the one
  of v0.1; lines 618, 619: the counters of infinite contributions against a rebuild over the
  ORIGINAL columns, which a substitution changes). Line 613 (`activityIsCurrent`) holds on all 50.
  **Not edited: the session decides** (another member without a rule in mode `.full`, or the rule
  set per mode). **Not checked: that the workspace's counters are right for the rewritten
  columns** (618, 619 could also be a defect of MPR-03's overlay; the same code runs in mode
  `.reduceMILP`, which this test does not cover).
- **Branch and bound, the two new names are by time**: seconds compared with seconds (off 22.4 s
  against a table of 0.77 s) and a time limit met at δ = 1e-8; both pass alone, twice
  (`logs/after4-rerun-bb-1.log`, `-2.log`). The names that went are of the same kind.

**The netlib probe** (a test appended for one run and taken out again; `logs/MPR-04.4-netlib-probe.log`;
`netlibRoundTrips` of PRE-19 exists and runs the default rules, so it never runs the rule): the 13
instances under `.all` plus the member in mode `.full`, both methods, by the hand-driven solve of
row 4. All 26 optimal; the objective agrees with the solve without presolve to at most 7.7e-16
relative; **the postsolved basis starts the solve without presolve at `.optimal` in 0 iterations
on all 26**; no record refused; the point misses the problem by at most 1.9e-11 (dual method; beaconfd,
where the rule takes nothing). No |q| ≥ 1e4 or ≤ 1e-4 (0.037 to 6.47). One pass of the rule after the
default rules: 0 substitutions refused by the 1e8 limit, 0 not finite, 0 infeasible.

| instance | doubletons | iterations dual: rule / default / no presolve | primal | reduced with / without |
|---|---|---|---|---|
| afiro | 2 | 12 / 14 / 21 | 14 / 16 / 16 | 22x30 / 25x32 |
| sc50a | 11 | 34 / 49 / 49 | 34 / 49 / 49 | 38x37 / 49x48 |
| sc50b | 11 | 38 / 49 / 49 | 38 / 49 / 49 | 37x37 / 48x48 |
| sc105 | 21 | 77 / 99 / 99 | 77 / 99 / 99 | 83x82 / 104x103 |
| kb2 | 2 | 41 / 41 / 42 | 43 / 47 / 58 | 41x34 / 43x36 |
| adlittle | 0 | 82 / 82 / 74 | 110 / 110 / 116 | 53x94 / 53x94 |
| blend | 2 | 93 / 84 / 88 | 93 / 84 / 88 | 67x76 / 69x78 |
| share2b | 0 | 100 / 100 / 103 | 107 / 107 / 106 | 93x79 / 93x79 |
| stocfor1 | 15 | 74 / 90 / 150 | 83 / 89 / 98 | 80x82 / 94x96 |
| scagr7 | 26 | 102 / 151 / 167 | 124 / 141 / 161 | 67x103 / 93x129 |
| beaconfd | 0 | 67 / 67 / 106 | 73 / 73 / 115 | 82x138 / 82x138 |
| israel | 0 | 129 / 129 / 135 | 123 / 123 / 135 | 163x141 / 163x141 |
| degen2 | 16 | 614 / 591 / 577 | 947 / 1013 / 1011 | 427x518 / 443x534 |

106 doubleton equations on 9 of the 13. Factorizations differ by at most one (scagr7 3 against 4,
degen2 9 against 8; dual). The presolve takes 1 to 44 ms with the rule and 1 to 38 ms without, in
a debug build on a loaded machine: no difference I would stand on. The objectives to the last
digit are in the log.

**Lint**: the same 13 lines as before step 1 (`logs/lint-after4.txt`).

**The release run of row 4** (`logs/MPR-04.4-release.log`, once, 724 s with its build; the tree of
kit 4 with the finding file): `DoubletonRoundTripTests` passed, 100 instances, both methods. 411
doubleton steps per method, the rule on all 100; 99 asked and 1 record refused (instance 29, the
finding) per method; **0 iterations from the postsolved basis on all 99, both methods**; largest
relative difference of the objectives 9.2e-15 (dual), 1.8e-14 (primal); the postsolved pair
misses optimality by at most 1.8e-14 and 2.8e-14. Branches (dual, 407 steps asked): transferred
end 109 (x_j at its lower bound 96, upper 13), own end 147 (120, 27), x_k basic 151; primal: 101,
136, 170. A box of one value: 0. |q| from 0.130 to 12.5: none ≥ 1e4 or ≤ 1e-4; the expanded x_j
is outside its bounds by at most 8.9e-16 (dual) and 5.8e-15 (primal).

## Open choices (each built one way; the other way named)

1. **Step 5 is not built** (the session's word). What the netlib probe and the round trips say for
   the decision is above; what MPR-03's reviews found (a tiny pivot, a crossing within the
   tolerance) is met by none of my instances: no |q| outside (0.037, 12.6).
2. **One dual for the equation in both walks.** `expandBasis` with duals writes the dual `expandDual`
   writes (the end by the sign of d'_k), and takes the statuses by the status rule. Where the
   status names a transferred end and d'_k has the other sign by δ, the kept column comes back
   basic with a reduced cost δ (or δ/|q| is left on the removed column where the other end is
   transferred too). The other way: the dual by the status in the basis walk; then the two
   functions can return different duals for the same equation.
3. **"d'_k = 0"** is `singletonClaim`'s rounding threshold of its own sum, no named tolerance. The
   other way (the dual feasibility tolerance) can leave up to tol·max(1, 1/|q|) of infeasibility.
4. **The second formula is the first plus d'_k / a_k with the entry as recorded**, not the row's
   formula over the column of the problem as given (the two differ after an earlier substitution
   in the same column; the row's is then wrong).
5. **Before the reverse walk every doubleton equation holds its first-formula dual, kept current**
   (`PendingDoubletons`: recomputed when the walk writes a dual it reads, latest step first), so the
   older postsolves that read reduced costs from the problem as given see the costs of then. Its
   time on long chains is not measured; a cascade over two levels has no hand test.
6. **Without duals**: the same rule with d'_k read as 0: an own end first, the lower one first;
   the row's "x_j basic" is refuted (`Y7_always_xj_basic_refuted`). In the fixed case without duals
   the basis is feasible and need not be optimal: no zero iterations promised (doc comment).
7. **The record carries four more numbers** (the box of the kept column before and after the step);
   the supplier per end was there. A tie of the suppliers is x_k's own.
8. **A box whose ends are ulps apart** (the fixed case in exact arithmetic; 3 on the planted
   instances, because MPR-03 does not snap continuous ends) is two ends: the status names the end.
9. **`reduceBasis` is not inverted** for the transferred case.
10. **A search on a `.reduceMILP` result** gets these statuses from `expandBasis`
    (`BranchAndBound.expandedSimplex`); Y3 to Y8 are for the LP, nothing is promised for a bound
    rounded for an integer column, and nothing traps.
11. **The round trip does not ask an instance whose presolve record is refused** (it counts it; at
    most a tenth). The other way: the test fails on planted instance 29 until the older finding is
    repaired.
12. **Older pins edited outside MPR-03's file**: `PresolveMILPTests.swift:2060` (with its twin).
    **Not edited**: PRE-05's `activitiesStayCurrentThroughThePasses`, the new failing name of Core.

## What I did not check

- Step 5, the `-after5` runs, and a default solve with the rule.
- A hand test of a P5 or P6 step after a doubleton in the same row (read only: their dual and
  basis postsolves read no row entries; the round trips under `.all` with the rule pass).
- The cause of the third red run of step 3 by a probe; the cause of the record on instance 29.
- Whether the activity counters of the workspace are right after a substitution (PRE-05's test).
- Dual rays through the rule in a solve (`Simplex.solve` solves again without presolve first);
  the second solves of `Simplex.solve` in the round trip.
- Any pair with |q| ≥ 1e4 or ≤ 1e-4; the time of the postsolve.
