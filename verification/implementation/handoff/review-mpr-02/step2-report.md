# Code review of step MPR-02.2 (branch and bound on the reduced problem)

Reviewer: Opus 5.5 · high, this step alone. Tree: `step2/tree` (the package after step 7).
Test file: `step2/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step2Tests.swift`, two
suites: `ReviewMPR02Step2FindingTests`, 4 tests, all red (added at the coordinator's request:
D1 to D3 read the source and fail while the stale words stand, D4 reads the two lines that
build the rule set); `ReviewMPR02Step2ConfirmationTests`, 6 tests (7 cases), all green. Debug,
0.28 s of tests (`step2/review.log`, run 2 at its end).

## Findings

No critical or high finding. The default (`.boundsOnly`) is unchanged by the step: its
branch of `rootPresolve` is the call that stood in `search`, word for word, and with
`reduction == nil` every `reduction?.… ?? x` is `x` (read; and `theDefaultSearchIsWhatItWasBeforeTheGroup`
passes, also under both mutants below).

**D1 — medium — `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift:7-8`.** The protocol's
header says that `lp`, the problem branch and bound hands to `makeWorker`, is "its own working
copy, in the original column space". From this step on, with `presolve: .reduce`, it is the
reduced problem (other columns, other rows, a constant `c0` holding the removed columns'
cost). An author of a third-party engine reads this sentence as the contract. Read, not
run. Repair: "in the column space of the problem the search runs on: the problem as given
with `.boundsOnly`, the presolved one with `.reduce`". Same kind, low: `Presolve.swift:87-88`
(`Mode.boundsOnly`: "Branch and bound uses this") is now true of the default only. Test (red,
both fragments present): `ReviewMPR02Step2FindingTests.theNodeEngineContractNamesTheColumnSpaceOfTheReducedSearch`.

**D2 — medium — `Sources/ZTronLPBranchAndBound/BranchAndBound.swift:310-315` and `:796`.**
`boundTighteningTolerance` is documented as "How the root presolve's rule M1 reads the
tolerance … `.row` takes a bound only where no point the incumbent rule admits lies outside
it", and `rootPresolve` says "`boundTighteningTolerance` is handed on in both". With
`.reduce` it is handed on and not read: mode `.reduceMILP` reads M1 in the column's units
whatever the option says (`Presolve.Options.boundTighteningTolerance`, MPR-01.3). Numbers
(run): on `min −x − y`, `0.05·x + y ≤ 0.05 − 2e-8`, x integer in [0, 1], `.row` with
`.boundsOnly` answers −1 (x = 1), `.row` with `.reduce` answers −0.04999998, the answer of the
default reading. The reduced problem under `.row` is that of `.column`, bit for bit. A caller
who picks `.row` to measure item 42 under `.reduce` measures nothing and is not told. Repair:
one sentence in both doc comments ("not read with `presolve: .reduce`: mode `.reduceMILP`
reads `.column`"), or a warning in `search` when both are set. Tests: red,
`ReviewMPR02Step2FindingTests.theDocOfTheToleranceSwitchSaysThatReduceDoesNotReadIt` (both
fragments present); green, pins the behaviour the doc must say,
`theRowReadingOfM1IsNotReadByTheReducingRun`.

**D3 — low — `BranchAndBound.swift:302`.** `presolveRules`' first sentence still says "The
rules of the root presolve, a run in mode `.boundsOnly`"; the step added the `.reduce` case at
the end of the paragraph. Repair: "a run in mode `.boundsOnly` (with `.reduce`: see below)".
Test (red): `ReviewMPR02Step2FindingTests.theFirstSentenceOfPresolveRulesNamesBothModes`.

**D4 — low, dormant — `BranchAndBound.swift:807-811`.** `.reduce` runs
`Rules.milp.subtracting(Rules.all.subtracting(presolveRules))`. `.doubletonEquations` is in
`milp` and not in `all`, so no value of `presolveRules` can take it out: `presolveRules: []`
("the model as that rule would have left it alone") still runs it under `.reduce`. Today the
member has no rule behind it (MPR-03), so nothing changes; from MPR-03 on a caller cannot
switch the doubleton rule off. Repair: subtract `Rules.milp.subtracting(presolveRules)` when
`presolveRules` names `.doubletonEquations` or state it in the doc. Not observable through a
search before MPR-03 (`statistics.fired(.doubletonEquations)` is 0 whatever the set); the
nearest red test reads the two lines that build the set:
`ReviewMPR02Step2FindingTests.noRuleOfMILPStaysOnWhenTheCallerSwitchesEveryRuleOff`.

## The open choices of this step

- **Tolerances (author's choice 6): the engine's, sound.** The row's literal call runs at
  `Tolerances.default`. Over `Simplex(tolerances: Tolerances().scaled(by: 10))` on
  `min −x − 0.001·y`, `x + y ≤ 1 − 5e-7`: `.boundsOnly` answers −1; `.reduce` with the engine's
  tolerances −1 too (M1's snap is the feasibility tolerance, 1e-6, so x keeps 1); the literal
  reading fixes x at 0 and solves the model, −0.0009999995. So the other reading would make
  the two modes disagree under a scaled engine. Test: `theReducingRunReadsTheEnginesTolerances`.
  Seen, not reported again: without the cost on y (the model of
  `ScaledSearchToleranceFindingTests`), P4 fixes y, the row becomes a singleton, rule 6 rounds
  x's bound with `integerSnap` (1e-9) whatever the tolerances, and `.reduce` answers 0 where
  `.boundsOnly` answers −1 under the scaled engine. That is the known class of §13.17 item 42
  as the review of MPR-01 lists it ("singleton-row integer rounding with `integerSnap`").
- **Rules (part of choice 6): `Rules.milp` less what the caller took out of `.all`.** Sound for
  every rule in `.all` (`aRuleTheCallerSwitchedOffStaysOffInReduce`); the gap is D4.

## Checked and found sound

- **Index spaces (run).** A model whose presolve removes column 1 of 3 (fixed at 2, cost 5,
  maximisation): the reduced problem keeps columns [0, 2], `c0` is −10 (minimisation form);
  the search branches (root LP 21, optimum 20) and answers 20 at (2, 2, 1) with the primal and
  the dual engine, with `cuts: .default`, with four workers, without heuristics, and with
  `InteriorPoint`; bound in [20, 21]. Read: the tree (`columns: lp.n`, pseudocosts), the
  workers (`makeWorker(lp:)`, also the four-worker path through `search.lp`), the cut loop
  (`lp`, then `loop.lp` with the same columns), the kernel evaluator (`searchLP`), the
  objective step, `TreeSearch` all take `lp`/`searchLP`; `.started` takes `problem`; the
  record's `violation` takes the expanded point on `problem`. A caller's warm start is not
  read by the search (author's choice 7; `Simplex.solve` refuses a start of the wrong shape).
  Test: `aColumnRemovedInTheMiddleComesBackInItsPlace`.
- **The family beyond the step's one configuration (run).** The 50 models with the dual engine,
  four non-deterministic workers and (first 12) the interior point at gap 1e-9, and with cuts at
  the default gap: same status and objective as `.boundsOnly`, the model's column count, whole
  integer columns, violation ≤ 1e-9 (≤ 1e-7 with cuts), bound on the right side under both
  senses. Test: `theFamilyAgreesWithCutsWorkersAndTheOtherEngines`. Seen on the way, not this
  step's: at gap 1e-9 with cuts, seed 12 ends `.feasible(stoppedBy: .searchExhausted)` under
  `.boundsOnly` (gap 1.5e-9) and `.optimal` under `.reduce`, both at a point 3.7e-8 off a row
  (within the incumbent rule) and 3e-8 above the exact optimum 20.153846153846153 of the
  maximisation: the cut loop's tolerance, in either mode.
- **Objectives and the constant.** The reduced problem's `c0` holds the removed columns' cost in
  the minimisation form; the engines' objectives and checked bounds include it
  (`CompiledLP.dualBound` adds `c0`); under maximisation `lp.reportedObjective` flips it with
  the same sense (the reduced problem keeps `sense`). Run on the models above in both senses.
- **The objective step on the reduced problem.** It can exist where the problem as given has
  none (a costed continuous column removed), with a constant off its lattice (0.35 against a
  step of 1). The tree's cutoff is the incumbent less one step, a difference, so the offset
  does not matter: 7.35 in both modes, with and without heuristics. Test:
  `anObjectiveStepThatOnlyTheReducedProblemHasKeepsTheOptimum`.
- **An infeasible reducing presolve reduces nothing for the search** (the step's comment):
  status, root point and the one warning are those of `.boundsOnly`. Test:
  `anInfeasibleReducingPresolveLeavesTheSearchOnTheProblemAsGiven`.
- **The step's tests against the row.** `reduceAndBoundsOnlyAgree` meets "done when" as worded
  (50 models, same status, objective to 1e-9, `maxViolation` ≤ 1e-9 on the original), and goes
  beyond it (column count, whole values, the record's violation, the seam). Its models are
  small (2 to 4 rows, at most 15 nodes), one engine, deterministic, no cuts: covered above.

## Mutants

Run together in one build (independent paths), against `ReducedSearchTests` (18 tests),
`ReducedSearchFindingTests` and this file (`step2/scratch/mutants-m4-m5.log`); the source was
put back byte for byte (`cmp` with `step2/scratch/BranchAndBound.swift.orig`: identical).

| Mutant (one line) | Group's tests | Killed by |
|---|---|---|
| M4: `rootPresolve`, `.reduce` branch, `tolerances:` → `.default` | survived (18 of 18 pass: they hand `rootPresolve` the default tolerances) | `theReducingRunReadsTheEnginesTolerances` (6 issues) |
| M5: `reducing && presolveInfeasible == nil ? pre : nil` → `reducing ? pre : nil` | survived (18 of 18) | `anInfeasibleReducingPresolveLeavesTheSearchOnTheProblemAsGiven` (2 issues: the presolved-root warning is added to an infeasible answer) |
| `boundTighteningTolerance:` dropped from the `.reduce` options | not run: equivalent (`.reduceMILP` does not read it, D2) | — |
| `Rules.milp.subtracting(switchedOff)` → `presolveRules` | not run: equivalent until MPR-03 (D4) | — |
| tree path: `incumbent.x` not expanded | not run: killed by the step's `x.count == lp.n` on every model that removes a column | — |

## Not checked

- Steps 3 to 7 as such (admission, objectives, root analysis, outcomes, determinism) beyond
  where this step's lines meet them; the corpus test (step 8) was not run.
- Release build; the whole branch-and-bound target; any other target.
- A third-party engine (its `makeWorker` gets the reduced problem; D1 is about its contract).
- `.reduce` under a time limit, a node limit or a memory budget, and with `deadline` stops in
  the cut loop.
- Large models: every model here has at most 15 columns.
