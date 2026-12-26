# Report: group MPR-01, author's run 1 (steps 1 and 2 built; stopped at step 3 before any code)

**Where it stands.** Steps MPR-01.1 and MPR-01.2 are built, green and kitted. **Step
MPR-01.3 is stopped at its reading, before any code, as reading 3 of the brief says: a path of
`boundTightening()` is not right where columns have been removed.** Step MPR-01.4 is not
started (its kit would have to follow step 3's). The package is exactly kit `MPR-01.2`
(compared file by file); the filter passes with 68 tests; no background job, no sub-agent, no
git command. One slip against the write rule: while assembling this report a shell line
copied the report to a temporary file in `/tmp` and deleted it again; nothing else was
written outside `PKG/Sources`, `PKG/Tests`, `S/logs`, `S/authors`.

Paths: S = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr01`,
PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`.

## First: the Lean report, and reading 5

**The Lean report (`S/lean/REPORT.md`) refutes nothing as worded.** G1 to G5 hold. The three
statements it shows false are the ones the table already excludes, and I built on the true
ones:

- P6 on an integer column is wrong (`p6_integer_counterexample`), P8 with both columns
  integer is wrong (`p8_both_integer_counterexample`), P8 with one integer and one
  continuous column is wrong (`p8_mixed_counterexample`). So in step 2 P8 asks `allows` for
  **both** columns of a pair, and a test holds a mixed pair in place.
- Not built on: G2 (d) with the test's tolerance τ > 0 (REPORT §3 says it is not linked).
  Nothing in steps 1 and 2 needs it. Step 3 would (see the third point under step 3).

**Reading 5: the expanded optimum misses the first row, in both removing modes. A finding.**
The model of §13.17 item 57 (b) (`freedThenLoosened`, copied by its numbers), with its
integer mark:

| Mode | Kept | Expanded optimum | First row `1e6·x0 + x1 ≤ 1e6 + 1` |
|---|---|---|---|
| `.full`, default rules (today, before step 1) | columns 2, 3; row 2 | (1.00000005, 1, 1, 0.5) | missed by 0.05 |
| `.reduceMILP`, `Rules.milp` (after step 1) | the same | the same | missed by 0.05 |

P2 fired once and P4 twice in both. The optimum of the reduced problem is by hand (the three
rows share no column; x2 + x3 = 1.5). Two bare failing tests, nothing repaired, in
`PKG/Tests/ZTronLPCoreTests/ReduceMILPFindingTests.swift` (suite `ReduceMILPFindingTests`):
`theExpandedOptimumHoldsTheFreedRowInModeFull` and
`theExpandedOptimumHoldsTheFreedRowInModeReduceMILP`. Red output: `S/logs/reading5-full-red.log`
(before step 1) and `S/logs/reading5-red.log` (both). So redefining `removing` is not enough:
nothing judges a removed row again in a removing mode, as NOTES expected.

## Step MPR-01.1 — `Presolve.Mode.reduceMILP`, `Rules.milp`

- **Clock:** 02:07:29 to 02:11:11 (3 min 42 s), kit `MPR-01.1` (4 files).
- **Tests** (appended to `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`, extension
  "MPR-01.1"), written first and run against the stub (the case exists, `removing` unchanged
  so it behaves like `.boundsOnly`; `Rules.milp = []`):
  - `reduceMILPIsAMode` (the row's test: 50 planted LPs of PRE-17.3, same reduced rows and
    columns as `.full`, something removed);
  - `reduceMILPOnALinearProgramIsTheRunOfModeFull` (reading 1: outcome, mapping, bounds,
    row bounds, costs, constant, matrix, statistics compared as bits; the steps and the
    removed values of a workspace after its passes compared as text);
  - `reduceMILPRemovesRowsAndColumnsOfAMILP` (the 40 `firingInstance` models: same bits as
    `.full`, something removed);
  - `theRulesOfReduceMILP` (`Rules.milp == .all ∪ .doubletonEquations`);
  - `theOtherModesAreUnchangedByTheNewCase` (**a confirmation**: green against the stub).
  - **Red** (`logs/MPR-01.1-red.log`): 66 tests, 4 failed, 289 issues: the four tests above
    except the confirmation; `reduceMILPIsAMode` printed "0 rows and columns removed".
  - **Green** (`logs/MPR-01.1-green.log`): 66 tests passed (61 of before and 5 new).
    `reduceMILPIsAMode`: 1738 rows and columns removed on the 50 LPs; the MILP test: 353 on 40.
- **Built:** `case reduceMILP` in `Presolve.Mode` (documented, with the note that it is
  source-breaking for an exhaustive switch); `Options.Rules.milp` (public, documented);
  `PresolveWorkspace.removing = mode == .full || mode == .reduceMILP`. Comments of
  `Presolve.run` and of `removing` say "the modes that remove". Nothing else: no file of the
  package switches over `Mode` (every reader compares with `==` or reads `removing`), so no
  other source changed. M1 is untouched (`!removing`: it does nothing in `.reduceMILP` yet).
- **`swift build --build-tests`:** exit 0 (`logs/MPR-01.1-build-all.log`).
- **Lint:** the same 7 lines as before (`logs/lint-before.txt`, `logs/lint-after-01.1.txt`).
- **One thing about reading 1 and step 3.** The bit-for-bit tests name the rule set
  `.all` less `.boundTightening`. At this step that is the default run in both modes (M1
  does nothing where `removing` is true). Once M1 runs in `.reduceMILP` (step 3) and not in
  `.full`, the two modes cannot be the same run on a linear program under the default
  rules; under this set they stay so. The row's own test, `reduceMILPIsAMode`, uses the
  default rules as the row words it.

## Step MPR-01.2 — the rule table of §7.7, `allows(_:column:)`

- **Clock:** 02:12:47 to 02:14:36 (1 min 49 s), kit `MPR-01.2` (7 files).
- **Tests** (extension "MPR-01.2" of `PresolveMILPTests.swift`), written first and run against
  a stub in which `allows` answers `true` for everything and P5, P6 and P8 already ask it:
  - `theRuleTableOfReduceMILP`: each of the 16 members on a continuous and on an integer
    column, in modes `.boundsOnly`, `.full`, `.reduceMILP`; and the members by name;
  - `integerColumnsAreNotSubstituted` (the row's test), on a model of 4 rows and 6 columns
    worked by hand (`substitutionPlants`): all columns integer, the slack, the free
    singleton and both duplicate columns stay and P5, P6, P8 fire 0 times; the plants
    continuous, the three leave and each rule fires once; a duplicate pair with one integer
    column (either one) stays. In modes `.full` and `.reduceMILP`, rules `.milp`.
  - **Red** (`logs/MPR-01.2-red.log`): 68 tests, failed with 32 issues: 12 in the table
    test, 20 in the row's test (the integer slack, free singleton and duplicate were
    substituted). The 66 tests of before passed against the stub: none of them reads these
    guards.
  - **Green** (`logs/MPR-01.2-green.log`): 68 tests passed.
- **Built:** `PresolveWorkspace.allows(_ rule:column:)` (internal) and
  `PresolveWorkspace.rulesOfContinuousColumns` in `PresolveWorkspace.swift`;
  `!isInteger[column] || rule` holds none of P5, P6, P8. The five places that read
  `!isInteger[…]` ask it instead: `slackEntry(column:)` (P5), `freeSingletonEntry(column:)`
  (P6), and for P8 `columnKey(column:)`, `columnsAreProportional(_:_:)` (both columns of the
  pair: Lean G3) and the loop of `duplicateColumnPairs()`. Same behaviour in every mode.
- **Lint:** the same 7 lines as before (`logs/lint-after-01.2.txt`).
- **Not built:** nothing of the row is left out. M1 to M4 and doubletons are in the table
  as "any column"; M3, M4 and doubletons have no rule to ask it yet.

## Step MPR-01.3 — STOPPED at the reading, no code, no kit

Reading 3 asks: before the code, read what `boundTightening()` assumes; if a path is not
right where rows and columns have been removed, say so and stop. One path is not right, and
two more things need a word before this step can be built.

**1. The reading `.row` of M1 is wrong in a removing mode after P8 has merged two columns.**
`boundTighteningByTheRowsAllowance()` makes a `LinearPropagator` over the problem **as
given** and gives it the working bounds of the active columns only. Its comment says why
that is right: "in mode `.boundsOnly` every row and column stays". In a removing mode, after
a merge, the kept column's working bounds are the range of `z = x_j + λ·x_k`, and the removed
column keeps the bounds of the problem as given: the propagator counts x_k twice.

- Shown without building step 3 (`S/authors/scratch/RowReadingDemoScratchTests.swift`, run
  once and removed from the package; output `S/logs/step3-row-reading-demo.log`):
  `min xj + xk + y`, `y − xj − xk ≥ −1.5`, `xj + xk + 2y ≥ 1.5`, xj in [0, 10], xk in [1, 2],
  y an integer in [0, 5]. Mode `.full` today merges xk into xj (P8 fired once; the kept
  column has [1, 12]). The propagator fed as that function feeds it answers `consistent`
  with **y ≥ 1**. The point (0.5, 1, 0) has violation 0 on the model as given, objective 1.5;
  with y ≥ 1 the best is 2 (by hand).
- It needs `Options.boundTighteningTolerance == .row`, which is not the default.
- The other removals do not break that function as far as I read: a removed fixed, forced,
  dominated, slack or free-singleton column keeps the bounds of the problem as given in the
  propagator, which is a wider box, and a removed row is still a row of the model.
- **The default reading `.column` I found right** where rows and columns have been removed:
  it reads `rowActive`, `columnActive`, `rowCount` and the activity, which `deactivate`,
  `substitute` and `widen` keep in step with the working row bounds, and a merged column is
  one column there. It records no step and the primal postsolve needs none.
- I did not choose among the ways out (the reading `.row` does nothing in a removing mode;
  it falls back to `.column` there; its propagator is built over the working problem): the
  rows name none, and the brief says to stop.

**2. Row 1's test and row 3's pass cannot both hold on the planted LPs.** Measured with a
scratch edit of M1's gate (reverted; `S/logs/step3-scratch-m1-in-the-pass.log`,
`S/logs/step3-scratch-m1-what-differs.log`): with M1 in the pass of `.reduceMILP` and not of
`.full`, `reduceMILPIsAMode` (default rules, as the row words it) fails with 56 issues:
**41 of the 50 planted LPs end with other reduced dimensions than mode `.full`.** In all,
1682 rows and columns removed against 1738; it goes both ways (seed 26: 2×5 against 13×15;
seed 41: 9×15 against 3×6). Firings, `.reduceMILP` less `.full`, over the 50: M1 +1203,
P2 +143, P3 −78, P4 +16. The other 67 tests of the filter pass in that state, the two
bit-for-bit tests among them (they leave M1 out). Either the row's test names a rule set
without M1, or M1 stays out of a linear program: not mine to choose.

- The same measurement for the row's own question: all 50 planted LPs were at a fixed point
  after 20 passes, and the result with 20 passes was the result with 40. These are LPs; the
  50 planted MILPs of the row were not built.

**3. M1 in front of P6 in one pass is a case P6's own header asks to be answered first**
(`PresolveRules+FreeColumnSingletons.swift`, "Circularity": "A rule that tightens by
activity in a mode where P6 runs has to answer this first"). In exact arithmetic
`p6_expands_implied_box` answers it (the hypothesis is over the reduced problem's box, which
holds M1's bounds as bounds). With the test's tolerance τ > 0 the Lean report says the link
is not proved. I did not build on it.

## Step MPR-01.4 — not started; what the reading found

No code, no test in the package, no kit. Reading 4 asks to find out first what each path
does today with a value that is not whole. Done as a scratch run
(`S/authors/scratch/FractionalFixingScratchTests.swift`, removed from the package; output
`S/logs/step4-scratch-fractional-paths.log`), modes `.full` and `.reduceMILP` alike:

| Path, integer column | With `.integerRounding` (in `.all`, `.milp`) | Without it |
|---|---|---|
| fixed at 2.5 | `.infeasible`, "column x1 has lower bound 3.0 above upper bound 2.0" | leaves at 2.5 |
| fixed at 2 + 5e-7 | `.infeasible`, the same reason | leaves at 2.0000005 |
| fixed at 2 + 1e-10 | leaves at 2 | leaves at 2.0000000001 |
| P3, forced at 0.5 | `.infeasible` (P1, after the rounding) | leaves at 0.5 |
| P4, dominated at 0.5 | leaves at 1 | leaves at 0.5 |
| P4 after a singleton row `2x ≥ 1` | leaves at 1 | leaves at 0.5 |
| column without rows, bound 2.5 (P4 takes it before rule 4 does) | leaves at 2 | leaves at 2.5 |

- **With the default rules every path already leaves at a whole value or answers
  `.infeasible`:** the bounds of an integer column are rounded before each of them
  takes it. So the row's test on the 200
  instances under `Rules.milp` would be green before any code: a confirmation. The step's
  code matters only where `.integerRounding` is not among the rules.
- **For P4 the row's "answers `.infeasible`" is false, and I would not build it.** A
  dominated integer column at a bound of 0.5 has the whole value 1 next to it:
  `fix_at_fractional_l_loses_optimum` in `BoundRulesAsBounds.lean` is that model. G4 (a)
  proves "no point" for **equal** bounds only. What is proved for P4 is leaving the column
  alone (`leave_alone_keeps_opt`, what `dominatedColumnsAsBounds()` does) or fixing at the
  ceiling of a lower bound (`fix_at_ceil_keeps_opt`; the floor mirror is not stated). The
  same holds for a column without rows (rule 4).
- **For P3 it holds for an exactly forcing row** (`forcing_up_fractional_no_mfeasible`). For
  a row forcing within a slack the proved test is `|a_ij|·|x_j − β_j| ≤ d`
  (`slack_bounds_distance`): no point only where no whole value lies within `reach/|a_ij|`
  of the bound.
- **For fixed columns it holds** (G4 (a)). One thing the row leaves open: a value farther
  from a whole number than `integerSnap` (1e-9 relative) and within
  `Tolerances.integrality` (1e-6). The row says not infeasible there; with rounding on, the
  presolve answers `.infeasible` there today (the row 2 + 5e-7 above).

## The Core target, lint, state

- **Core target after step 2** (`swift test --filter ZTronLPCoreTests`,
  `S/logs/core-after-01.2.log`): 1037 tests, 71 failing names
  (`S/logs/core-names-after-01.2.txt`): the 69 of `core-names-before.txt` and the two finding
  tests of reading 5. Nothing else changed. (Run after step 2 because the run stops here;
  the brief asks for it after step 4.)
- **Lint:** the same 7 lines before and after both steps; none in a file of mine.
- **Kits:** `S/kits/MPR-01.1` (4 files), `S/kits/MPR-01.2` (7 files). No kit for steps 3, 4.
- **Scratch:** three test files in `S/authors/scratch`, each copied into the package for one
  run and removed; the scratch edit of M1's gate was reverted from the kit and the base.

## Not checked

- No release build: every run above is debug (40 instances where a count depends on it).
- The other test targets were built (`swift build --build-tests`, exit 0) and not run.
- The reading `.column` of M1 in a removing mode was read, and run once in scratch on the 50
  planted LPs for dimensions and fixed points; no validity check by enumeration, no MILP.
- The demonstration of the reading `.row` feeds a propagator by hand as the function would;
  the function itself was not run in a removing mode.
- The second and third run of `Presolve.run` (implied free promises) in `.reduceMILP`: not
  tested apart from what the 50 planted LPs exercise.
- `expandDual`, `expandBasis` on a `.reduceMILP` result: step 6's, not looked at.
- No review, no mutation run.

---

# Run 2 (after `authors/decisions-01.md`): steps MPR-01.3 and MPR-01.4

The decisions were read and built as written. For both steps the reading of the code, the
models (worked by hand) and the wording of the tests came before the clock; the clock runs
from the first file written into the package to the kit.

## Step MPR-01.3 — the pass of `.reduceMILP`: M1 after P1 (built, kit made)

- **Clock:** 02:36:54 to 02:39:39 (2 min 45 s), kit `MPR-01.3` (8 files).
- **Tests** (extension "MPR-01.3" of `PresolveMILPTests.swift`), written first and run
  against a stub: the workspace knows mode `.reduceMILP` (`tightensWhereItRemoves`), and
  `boundTightening()` lets only the reading `.row` into that mode (decision 1's red state);
  with the default reading M1 does nothing there, as before the step.
  - `m1RunsInThePassOfReduceMILPAndStaysOutOfModeFull` (decision 2): on `2x + 3y ≤ 12.5`,
    `x − y ≥ −2.5` over [0, 10]², x integer and x continuous (a linear program): mode
    `.reduceMILP` under `Rules.milp` leaves xu = [6, 12.5/3] and [6.25, 12.5/3], 2 bounds
    tightened; without the member nothing; mode `.full` with the member nothing.
  - `inARemovingModeM1TakesTheColumnReading` (decision 1): on that model `.row` and
    `.column` give the same presolve bit for bit in mode `.reduceMILP`; in mode
    `.boundsOnly` the option reads as it did (`.row`: xu = [6, 10]; `.column`:
    [6, 12.5/3]); and the demonstration model (`mergedBesideAnIntegerColumn`) through
    `Presolve.run(…, mode: .reduceMILP, …boundTighteningTolerance: .row)`: P8 fires once,
    (0.5, 1, 0) taken to the reduced problem is a point of it, and the optimum of the
    reduced problem expands to a point of the model with the objective 1.5.
  - `theImpliedFreePromiseIsAskedInModeReduceMILP` (decision 3 (a)): the model of
    `PresolveTests.withdrawnAndFeasible(eps: 5e-8)` (PRE-12.3, private there: copied by its
    numbers). In modes `.full` and `.reduceMILP` under the shared rules the first run takes
    x0 and `impliedFreePromisesHold()` answers false; `Presolve.run` gives the same
    presolve in both, bit for bit (outcome `.reduced`, P6 fired 0, columns [0, 3]); under
    `Rules.milp`, with M1 in the pass, x0 is in the reduced problem as well.
  - `m1InFrontOfP6KeepsTheOptimum` (decision 3 (b)), two models: (A)
    `3·xj − xk − 2y = 1` with xj in [0, 100]: M1 writes xj's two ends [1/3, 8/3] from the
    row and P6 then takes xj through the same row; (B) the circular case, `xj + xk = 5`,
    `xk − 2y ≤ 1`: M1 takes xk ≤ 5 from xj ≥ 0, P6 then finds xj implied free over xk in
    [0, 5]; the optimum −8 has xk = 5, so the reduced problem needs that bound (without
    it: xk = 7, y = 3, objective −12, xj = −2). For both: the optimum of the reduced
    problem, expanded, has `maxViolation` ≤ 1e-9 on the model and the model's optimal
    objective (19/6 and −8, by hand). In mode `.full` xj of (B) stays.
  - `theMILPPassReachesAFixedPoint` (the row's test): 50 planted MILPs, `Rules.milp`, mode
    `.reduceMILP`: no halt, `changed` false after `maxPasses: 20`, `Presolve.run` with 20
    and with 40 passes the same bit for bit (`sameBits`: outcome, mapping, reduced problem,
    statistics), something removed on more than half, M1 fired at least once.
  - `theDefaultsOfTheTwoRemovingModesOnALinearProgram` (decision 2's measurement): the 50
    planted LPs under `.all` in mode `.full` and under `Rules.milp` in mode `.reduceMILP`.
  - `reduceMILPIsAMode` (row 1's test) brought up to date, see below.
  - **Red** (`logs/MPR-01.3-red.log`): 74 tests, 5 failed with 17 issues:
    `m1RunsInThePass…` 6 (nothing tightened), `inARemovingMode…` 3 (`.row` and `.column`
    differ; xu = [6, 10]; and on the merged model **the expanded optimum of the reduced
    problem is (0, 1, 1) with the objective 2.0, the optimum is 1.5**: the reading `.row`
    in a removing mode loses the optimum, shown through `Presolve.run`), `m1InFrontOfP6…`
    6, `theMILPPass…` 1 and `theDefaults…` 1 (M1 never fired).
    Green before the code, so **confirmations**: `theImpliedFreePromiseIsAskedInModeReduceMILP`
    (the check has run in `.reduceMILP` since step 1; with M1 its last expectation is new
    ground and passed after the code) and `reduceMILPIsAMode` in its new form.
    A first red run stopped on a `precondition` of my own helper `smallOptimum` (two
    continuous columns in a reduced problem under the stub); I replaced it by a recorded
    issue and ran again; the log kept is the second run's (same path, the first is
    overwritten).
  - **Green** (`logs/MPR-01.3-green.log`): 74 tests passed.
- **`reduceMILPIsAMode`, old and new.** Old (step 1): both modes run with the default
  rules, same outcome and reduced dimensions on the 50 planted LPs. New: both run with
  `sharedByBothRemovingModes` (`.all` less `.boundTightening`), same assertions. The step
  is the reason: under the default rules the two modes are no longer the same run.
- **The measurement** (printed by `theDefaultsOf…`): the reduced dimensions differ on 41 of
  the 50 planted LPs; removed in all 1738 (mode `.full`) and 1682 (mode `.reduceMILP`);
  M1 fired 0 and 1368 times. Asserted: neither run calls a problem infeasible; M1 fires in
  `.reduceMILP` and never in `.full`; the known point of the generator, taken to the
  reduced problem (`reducePrimal`) and expanded, has `maxViolation` ≤ 1e-9 on the model
  and the known objective to 1e-9. The Core tests have no engine: the means is the known
  point, as in PRE-17.3. That last check is written "where the reduced known point is a
  point of the reduced problem" (a rule that fixes a column at another optimum than the
  known one would make the known point say nothing); it applied on 50 of 50 in both modes.
- **How the MILPs were planted** (`plantedMILP(seed)`): the planted LP `seed` of PRE-17.3;
  an integer mark on every column that no plant made and that no planted duplicate is a
  multiple of, whose value at the known point is whole and whose finite bounds are whole.
  No bound is moved (so nothing had to be rounded): the known point is a point of the MILP
  and still an optimum; the planted columns and the duplicates' sources stay continuous, so
  the plants of P5, P6 and P8 can fire as on the LP. 274 marks over the 50 (3 to 12 a
  model before the sources were left out), every model has at least one. Result: something
  removed on 50 of 50, 1744 rows and columns in all, M1 fired 1361 times, the known point
  judged and held on 50 of 50.
- **Built:**
  - `PresolveWorkspace.tightensWhereItRemoves` (stored, internal): true in mode
    `.reduceMILP` alone.
  - `boundTightening()` (`PresolveRules+MILP.swift`): the gate is
    `rules.contains(.boundTightening), !removing || tightensWhereItRemoves`; the reading
    `.row` is taken only where `!removing`. Doc comments there, at
    `boundTighteningByTheRowsAllowance()`, at `Options.boundTighteningTolerance`, at
    `Rules.boundTightening` and at `Mode.reduceMILP` (`Presolve.swift`) say so.
  - `runPasses` (`PresolveWorkspace.swift`): three bracketed comments and nothing else, M3
    after the fixed columns, doubletons after P6, M4 after the hashing rules.
  - P6's "Circularity" paragraph (`PresolveRules+FreeColumnSingletons.swift`): what
    answers it in mode `.reduceMILP` (the bounds M1 writes are bounds of the reduced
    problem; `p6_expands_implied_box`), what is not proved (anything with the tolerances),
    and the guard (`impliedFreePromisesHold()`).
  - What I read before the code, as the brief asks: M1 skips rows and columns that have
    left (`rowActive`, `columnActive`), `rowCount` is the active count, and the activity
    `tighten` reads is the one the removing rules keep (`deactivate(column:)`: a removed
    column counts as [0, 0], its value is in `rl`, `ru`), which P1, P2 and P6 already read
    in mode `.full`. Only the path `.row` was not right in a removing mode.
- **HiGHS** (`HPresolve.cpp`: `updateColImpliedBounds`, `changeImplColUpper/Lower`,
  `isImpliedFree`, `colLowerSource`/`colUpperSource`): it keeps a column's implied bounds
  in arrays of their own beside the column bounds, each with the row it came from, and
  computes them from the residual activity over the columns' own bounds
  (`HighsLinearSumBounds::getResidualSumLowerOrig`: `sumLowerOrig` with `varLower`,
  `varUpper`, not the implied ones), so an implied bound does not rest on another implied
  bound; in a MIP it writes one into the column bounds only
  for an integer column, or where the row is a cut row. A column is
  implied free when both implied bounds are within the feasibility tolerance of its
  bounds, and the implied bounds a row gave are dropped when that row changes or leaves
  (`resetColImpliedBoundsDerivedFromRow`). The package writes every bound M1 finds, a
  continuous column's too, into the working box with no source kept, P6 computes the
  implied range from the row over that box when it runs, and the check at the end of the
  run asks again over the final box.
- **Lint:** the same 7 lines as before (`logs/lint-after-01.3.txt`).
- **No finding in this step:** (b) is green on both models.
- **Not built, not shown:** nothing with the tolerances is proved for M1 in front of P6
  (the decision says so; the two models are exact cases). The expectation "(0.5, 1, 0) is
  not cut off" did not fail under the stub: there y, once at [1, 5], was fixed and removed,
  and `reducePrimal` no longer shows it; the expectation on the expanded optimum is the one
  that was red. In `theImpliedFreePromise…` under `Rules.milp` only the result is asserted
  (x0 stays, P6 fired 0), not that the first run was withdrawn.

## Step MPR-01.4 — an integer column leaves only at a whole value (built, kit made)

- **Clock:** 02:45:12 to 02:47:29 (2 min 17 s), kit `MPR-01.4` (10 files).
- **Before the clock, on the code of kit `MPR-01.3`** (a scratch test, copied into the
  package for one run and removed; `authors/scratch/Step4BeforeScratchTests.swift`,
  `logs/step4-scratch-before.log`): the fingerprint of the 50 planted LPs
  (9989463277006734977), and what the row's instance family shows on all 200 instances:
  under `Rules.milp` 1189 integer columns removed, 0 at a value that is not whole; under
  `Rules.milp` less `.integerRounding` 1174 removed, **64 at a value that is not whole, on
  58 instances**; every one of the 200 has a point (by enumeration), no run halts.
- **Tests** (extension "MPR-01.4" of `PresolveMILPTests.swift`), written first and run
  against the code of step 3 (no new declaration is read, so the stub is the code as it
  was). The path tests run under `fixingPathsBare` (`Rules.milp` less `.integerRounding`
  and less `.boundTightening`, so that a path meets a bound that is not whole and both
  removing modes are the same run), in modes `.full` and `.reduceMILP`:
  - `aFixedIntegerColumnLeavesAtAWholeValueOrTheRunIsInfeasible`: x fixed at 2.5 and at
    2 + 5e-7: `.infeasible`, the reason has "x1" and the value, and the same model is
    infeasible with integer rounding on; at 2 + 1e-10: leaves at 2 exactly; at 2: as
    before; x continuous at 2.5 beside an integer column: leaves at 2.5.
  - `aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction`: `x + y ≤ 0.5` with
    x in [0.5, 3]: P3 fires 0 times, both columns and the row stay; at 1 + 1e-10: P3
    fires, x leaves at 1 exactly; at 1: as before; x continuous at 0.5: as before.
  - `aDominatedIntegerColumnIsNotTakenAtABoundThatIsNotWhole`: x dominated at 0.5: stays
    (columns [0], lower bound 0.5), P4 fires once (y), rule 4 does not take x either once
    it has no row; at 1 + 1e-10: leaves at 1; at 1: as before (P4 fires twice);
    continuous: at 0.5.
  - `anIntegerColumnWithoutRowsIsNotTakenAtABoundThatIsNotWhole` (rule 4, P4 out of the
    rules, since P4 meets such a column first): upper bound 2.5: stays; 2 + 1e-10: leaves
    at 2; 2: as before; continuous: at 2.5; a cost that improves forever with the column
    parked at 0.5: stays and no `unboundedColumn`; parked at 0: recorded and removed as
    before.
  - `aLinearProgramIsNotAskedForWholeValues`: the four models without an integer mark
    leave at 2.5, 0.5, 0.5, 2.5; and the 50 planted LPs, mode `.full` under `.all` and
    mode `.reduceMILP` under `Rules.milp`: one FNV-1a fingerprint over the text of the
    steps and removed values of the passes, the outcome, the mapping and the bits of the
    reduced bounds, row bounds, costs and constant, asserted equal to the number measured
    before the step.
  - `integerColumnsLeaveAtIntegers` (the row's test): `tighteningCount` instances (40 in
    debug, 200 in release) of `leavingInstance(seed)`, mode `.reduceMILP`, under
    `Rules.milp` and under `Rules.milp` less `.integerRounding`: every instance is pure
    integer and has a point (enumeration), no run halts, and every removed column's
    `removedValue` (the workspace's, after the passes) equals its `rounded()`.
  - **Red** (`logs/MPR-01.4-red.log`): 80 tests, 5 failed with 39 issues: fixed 10,
    forcing 6, dominated 8, without rows 6, the row's test 9. The row's test showed, on
    the 40: under `Rules.milp` 258 removed, 0 not whole (**a confirmation**, as found in
    run 1); under `Rules.milp` less `.integerRounding` 252 removed, **9 left at a value
    that is not whole, on 9 instances** (red, as the decision expected).
    Green before the code, so **a confirmation**: `aLinearProgramIsNotAskedForWholeValues`
    (it says "as before", and was).
  - **Green** (`logs/MPR-01.4-green.log`): 80 tests passed. The row's test: 258 removed
    and 12 kept under `Rules.milp`; 242 removed and 28 kept without integer rounding (10
    more columns stay than before the code), 0 not whole, 0 halts. The fingerprint is the
    same number.
- **The instances** (`leavingInstance(seed)`): `firingInstance(seed)` (the small
  pure-integer `randomMILP` with cost flips and one row at 0, which plants dominated
  columns and a forcing row) with two bounds that are not whole: a seeded column loses half
  a unit of its upper bound; a second, different column gets the lower bound 0.5 where the
  point with that column at 1 and the others at 0 holds every row (13 of the first 40, 74
  of the 200), and loses half a unit of its upper bound otherwise. The origin or that
  point is a point of the instance. I added these two bounds because the data of
  `firingInstance` is whole: without them no path meets a value that is not whole and the
  row's test says nothing with or without the code. For step 5: the instances stay pure
  integer and small; under `Rules.milp` integer rounding makes every bound whole in the
  first pass.
- **Built:**
  - `PresolveWorkspace.leavingValue(column:_:)` (`PresolveWorkspace.swift`, internal):
    `value` for a continuous column; for an integer column the nearest whole number where
    `|value − whole| ≤ integerSnap(value)`, else `nil`. The one judgement of the four
    paths.
  - `fixedColumns()`: `nil` there ends the run, reason `"integer column <name> is fixed at
    <value>, which is not a whole number"`; within the snap the column is set to the whole
    number (`setBounds`) and leaves there.
  - `forcingRows()` (the removing form, `PresolveRules+ForcingRows.swift`): where the
    problem has integer columns, each forced value goes through `leavingValue`; one `nil`
    and the row is left alone (nothing removed, no firing); a snapped value replaces the
    one in the step's list.
  - `dominatedColumns()` (the removing form, `PresolveRules+DominatedColumns.swift`):
    `nil` and the column is not taken, no firing; else it leaves at the value returned.
  - `emptyColumns()` (rule 4): the same, for the bound the cost prefers and for the bound
    a column is parked at when its cost improves forever; `unboundedColumn` is now
    written after that judgement, so a column that stays records nothing. For a column
    that leaves the order of the writes is the only change.
  - The forms of mode `.boundsOnly` (`forcingRowsAsBounds()`, `dominatedColumnsAsBounds()`)
    are untouched. P8's two removals take continuous columns only (step 2), P5 and P6 too:
    the four paths above are every place that writes `removedValue` for an integer column.
- **Not built, as decided:** "answers `.infeasible`" for P3 and P4 (the row of the
  specification says it for every path; built only for fixed columns, where it is proved).
  **The gap between `integerSnap` and `Tolerances.integrality`, reported, not built:**
  the row says "integral within `Tolerances.integrality`" (1e-6); the judgement built is
  `integerSnap`'s, `min(1e-9·max(1, |v|), integrality)`. A value between the two, such as
  2 + 5e-7, is not whole for the presolve: fixed there, the run is infeasible (with and
  without integer rounding, alike), while a search that reads integrality at 1e-6 would
  take 2.0000005 for the integer 2. Nothing proved decides between the two readings.
- **Lint:** the same 7 lines as before (`logs/lint-after-01.4.txt`).

## After step 4: the Core target, the release run, lint, state

- **Core target** (`swift test --filter ZTronLPCoreTests`, `logs/core-after-01.4.log`): 1049
  tests in 105 suites, **70 failing names** (`logs/core-names-after-01.4.txt`) against the
  69 of `core-names-before.txt`:
  - added, mine, red on purpose: `theExpandedOptimumHoldsTheFreedRowInModeFull`,
    `theExpandedOptimumHoldsTheFreedRowInModeReduceMILP` (reading 5, run 1);
  - **gone from the list: `anIntegerColumnIsNotFixedAtABoundThatIsNotWhole`**
    (`PresolveReviewFindingTests`, PRE-09 finding 5, one of the 69 that fail on purpose):
    it asks that mode `.full` without integer rounding does not take an integer column at
    0.5 through P4, which is what step 4 built, so it passes now. I did not touch the
    file; its comment "today: removed at 0.5" is no longer true and is the session's to
    bring up to date.
  - No other name changed. No new finding of mine in steps 3 and 4.
- **Release run** of the suite (`swift test -c release --filter
  ZTronLPCoreTests.PresolveMILPTests`, `logs/MPR-01.4-release.log`): 80 tests passed. The
  row's test on the 200 instances: under `Rules.milp` 1189 columns removed and 101 kept;
  under `Rules.milp` less `.integerRounding` 1104 removed and 186 kept (before the code:
  1174 removed, 64 of them not whole); 0 not whole, 0 halts, 74 instances with a lower
  bound 0.5. The fingerprint of the planted LPs is the same number in the release build.
  (The command ran past the tool's three minutes and was moved to the background by the
  harness; I waited for it to end. Nothing of mine is running.)
- **Every target builds** (`swift build --build-tests`, `logs/MPR-01.4-build-all.log`).
- **Lint:** 7 lines before, the same 7 after steps 3 and 4; none in my files.
- **State:** the package equals kit `MPR-01.4` file by file (10 files differ from `base`);
  no scratch file in it; kits `MPR-01.1` to `MPR-01.4` exist, in order. Written outside the
  package: `logs/*`, `authors/report-01.md`, `authors/scratch/*` only. Nothing in `/tmp`,
  nothing in the repository, no git command, no `lean`, no sub-agent.

## Not checked (run 2)

- The test targets other than Core were built, not run: steps 3 and 4 change what mode
  `.full` does on a problem with integer columns when integer rounding is not among the
  rules (P3 leaves a row, P4 and rule 4 leave a column, a fixed column can end the run),
  and nothing outside Core was run against that.
- M1 in front of P6 with the tolerances: two exact models, no proof, no model on which a
  crossing settled by M1 meets an implied free column (the guard for that is the check at
  the end of the run, tested on the PRE-12.3 model only).
- The forms of mode `.boundsOnly` judge "whole" exactly (`value != value.rounded()`), the
  removing forms now with `integerSnap`: at 2 + 1e-10 the first leaves a row or column
  alone and the second takes the column at 2. Not asked for, not changed, not tested.
- A column P4 leaves at a bound that is not whole could be fixed at the next whole number
  (`fix_at_ceil_keeps_opt`); the decision says leave it, and that is what is built.
- The fingerprint of "a linear program is unchanged" covers the 50 planted LPs: steps,
  removed values, outcome, mapping, reduced bounds, row bounds and costs; not the reduced
  matrix and not the statistics (the tests of steps 1 and PRE-17 read those and pass).
- The known point of a planted instance is expanded, not a solved optimum (no engine in the
  Core tests); the hand models of step 3 are solved by a small enumeration of mine
  (`smallOptimum`: integer columns enumerated, at most one continuous column), which is
  test code that nothing else checks.
- Step 5 and step 6 are not started.

---

# Run 3 (after `authors/decisions-01.6.md`): step MPR-01.6

The package held kit `MPR-01.5` when I began (checked file by file). The reading, a scratch
test of what the postsolve functions do (`authors/scratch/Step6BeforeScratchTests.swift`,
`logs/step6-scratch-before.log`, copied into the package for one run and removed) and the
wording of the tests came before the clock; the clock runs from the first file written
into the package to the kit.

## Step MPR-01.6 — `Presolve.hasDualPostsolve` (built, kit made)

- **Clock:** 03:10:11 to 03:12:57 (2 min 46 s), kit `MPR-01.6` (11 files).
- **Tests** (extension "MPR-01.6" of `PresolveMILPTests.swift`), written first and run
  against a stub in which the property exists and is true for every result:
  - `reduceMILPHasNoDualPostsolve` (the row): on a planted LP, `substitutionPlants` and
    `tightenedOnly`: true in modes `.off`, `.boundsOnly`, `.full` and for `identity`; false
    in mode `.reduceMILP` under `Rules.milp`, under the rules without M1, and through the
    `run` that takes a stop question; false for an infeasible result of `.reduceMILP` (true
    for `.full`'s); false for the result of a second run (the PRE-12.3 model, where the
    first run is withdrawn).
  - `anInfeasibleMILPIsCaughtByPresolve` (the row): three models on which both modes meet
    the same case (an integer column in [0.2, 0.8]; `x + y ≥ 5` over [0, 2]²; an integer
    column fixed at 2.5): the enumeration finds no point; `.reduceMILP` answers
    `.infeasible` with the reason naming the column or row, the same outcome value (so the
    same reason text) as `.full`, the reduced problem is the model, the mapping the
    identity, the statistics those of `.full`.
  - `anUnboundedColumnIsRecordedInReduceMILP` (the row): rule 4 (a column without rows
    whose cost improves forever: removed, parked at 0) and P4 (a column no row keeps from
    an infinite bound: stays), each integer and continuous: `unboundedColumn == 0`,
    `unboundedDirection == 1` in `.reduceMILP`, equal to `.full`'s, and the column leaves or
    stays alike in both.
  - `whatExpandDualAndExpandBasisDoOnAReduceMILPResult` (decision 2, what holds): on the 50
    planted LPs under the rules without M1, `expandDual` (duals and a ray) and `expandBasis`
    (without and with duals and a point) return for the `.reduceMILP` result what they
    return for the `.full` result, bit for bit; under `Rules.milp`, with M1 firing, on the
    50 planted LPs and the 50 planted MILPs, the expanded all-logical basis has n + m
    statuses of which m are basic and m entries in `basic`, and `expandDual` returns m
    values.
  - `anIntegerColumnIsNotFixedAtABoundThatIsNotWhole`, moved here (decision 3), see below.
  - **Red** (`logs/MPR-01.6-red.log`): 86 tests, 1 failed with 11 issues, all in
    `reduceMILPHasNoDualPostsolve` (every expectation on a `.reduceMILP` result).
    Green before the code, so **confirmations**: `anInfeasibleMILPIsCaughtByPresolve` and
    `anUnboundedColumnIsRecordedInReduceMILP` (the modes share the paths that report these;
    nothing had to be built for that half of the row),
    `whatExpandDualAndExpandBasisDoOnAReduceMILPResult`, and the moved test.
  - **Green** (`logs/MPR-01.6-green.log`): 86 tests passed.
- **Built:** `Presolve.hasDualPostsolve` (public stored property, documented;
  `Presolve.swift`), a parameter of the internal memberwise initializer with the default
  true. False in two places: `PresolveWorkspace.assemble()` for a run that removes in mode
  `.reduceMILP` (`!tightensWhereItRemoves`), and `Presolve.infeasible(_:_:mode:)` (private;
  it now takes the mode, its four callers in `run` pass it). `expandDual` and `expandBasis`
  are not changed. **Who reads the property today: nobody** (no use in `Sources`); MPR-02
  will.
- **Decision 2, the answer.** Neither function looks at the mode: both walk the recorded
  steps. Found by the scratch test first, then written as tests:
  - *What MPR-02 can rely on* (green, the test above): where M1 did not fire
    (`statistics.fired(.boundTightening) == 0`) a `.reduceMILP` result has the steps of
    mode `.full` and both functions return what they return there. Where M1 fired, the
    shape still holds: m duals, a basis with m basic entries, no trap on the 100 planted
    models. `expandPrimal` is the mode's own and is what steps 3 to 5 test.
  - *What it cannot rely on* (**two findings, bare failing tests in
    `ReduceMILPFindingTests`**, model `2x + 3y ≤ 12.5`, `x − y ≥ −2.5` over [0, 10]², an LP,
    on which M1 writes x ≤ 6.25 and no step is recorded):
    `theExpandedDualsOfAReduceMILPResultAreDualsOfTheModel`: the pair x = (6.25, 0),
    y = (−1/3, 0) is optimal for the reduced problem (`optimalityViolation` 0) and comes
    back unchanged, off by 0.333 on the model (x has the reduced cost −1/3 and is not at a
    bound of the model);
    `theExpandedBasisOfAReduceMILPResultNamesAPointOfTheModel`: the optimal basis "x at
    upper, R0 at upper, y and R1's logical basic" comes back unchanged, and on the model
    "x at upper" is 10: its vertex is (10, −2.5), outside y ≥ 0 by 2.5. Both return
    silently. Red output: `logs/MPR-01.6-finding-suites-after.log`.
    So for `finalBasis`: the expanded basis of a `.reduceMILP` result is a start for an
    engine on the original problem (right count), not an optimal basis and not always a
    feasible one, when M1 fired; the duals are not duals of the original.
    `hasDualPostsolve == false` is the flag that says so; nothing enforces it.
- **Decision 3, the moved test.** `anIntegerColumnIsNotFixedAtABoundThatIsNotWhole` is out
  of `PresolveReviewFindingTests.swift` and in `PresolveMILPTests.swift` under
  `// MARK: - PRE-09 finding 5, settled by MPR-01.4`: the model, the rules and the
  assertion are the same characters; the doc comment says "Before MPR-01.4 …" and where the
  test was; the trailing comment "today: removed at 0.5" is gone. The finding suite's
  header does not count its tests (nothing to correct). The suite before
  (`logs/MPR-01.6-finding-suite-before.log`): 26 tests, 23 failing, 3 passing; after
  (`logs/MPR-01.6-finding-suites-after.log`, run with `ReduceMILPFindingTests`): the same
  names less this one (25 tests, 23 failing, 2 passing), nothing else moved.
- **Lint:** the same 7 lines as before (`logs/lint-after-01.6.txt`).

## After step 6

- **Core target** (`logs/core-after-01.6.log`): 1056 tests in 105 suites, **72 failing
  names** (`logs/core-names-after-01.6.txt`) against the 69 of `core-names-before.txt`:
  one gone (`anIntegerColumnIsNotFixedAtABoundThatIsNotWhole`, settled by step 4 and now in
  the filter), four added, all mine and red on purpose: the two of reading 5
  (`theExpandedOptimumHoldsTheFreedRowInModeFull`, `…InModeReduceMILP`) and the two of this
  step. No other name changed.
- **Release run of the filter** (`logs/MPR-01.6-release.log`): 86 tests passed; step 5's
  test on the 200 instances: 200 compared, 0 failed under both rule sets; the fingerprint of
  the planted LPs is the same number. (Moved to the background by the harness after three
  minutes; I waited for it. Nothing of mine is running.)
- **Every target builds** (`logs/MPR-01.6-build-all.log`).
- **State:** the package equals kit `MPR-01.6` file by file; no scratch file in it. Written
  outside the package: `logs/*`, `authors/report-01.md`, `authors/scratch/*`. Nothing in
  `/tmp`, nothing in the repository, no git command, no `lean`, no sub-agent.

## Not checked (run 3)

- The test targets other than Core were built, not run.
- The two findings rest on one hand model and on a pair and a basis I chose (an engine may
  return the other optimal duals of that degenerate vertex, which do expand rightly); no
  engine was run, the Core tests have none.
- Mode `.boundsOnly` answers `hasDualPostsolve == true`, as the row says, although M1 and
  the bound forms of P3 and P4 tighten bounds there with no step either and `expandDual`
  returns its argument: not asked, not tested.
- `expandDual` and `expandBasis` on a `.reduceMILP` result with M1 fired were tested for
  shape with the all-logical basis and zero duals only, and `expandPrimalRay` not at all.
- A fixed value snapped by step 4 (2 + 1e-10 to 2) in the dual postsolve of mode `.full`:
  not looked at.
