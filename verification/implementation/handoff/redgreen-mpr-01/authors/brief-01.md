# Brief: group MPR-01 (mode `.reduceMILP` and its primal postsolve), steps 1, 2, 3, 4 and 6

You build five steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort).
Step 5 (a test by enumeration) is another agent's, between your steps 4 and 6: after step
4's kit, STOP and report; you will be asked to go on with step 6.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr01`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now; it is built, debug). `S/base` is the copy
  `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`.** Never write
  into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there, design §7.7, §7.3, §7.4; rows in §12 under "MPR-01"). No
  git command that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh MPR-01.1` (then
  `.2`, `.3`, `.4`, later `.6`). A kit is a snapshot of every changed file, so finish a
  step before you start the next and do not go back into an earlier step's code after its
  kit, except to build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop.** If a step is not green 8
  minutes after you started it, stop, make no kit for it, and report where it stands. Note
  the clock (`date +%H:%M:%S`) at the start and the end of each step. Reading before the
  first step is on no step's clock: read first (the files below, and `S/lean/REPORT.md`).
- **Test first, seen red, then green.** For each step write its tests first and run them
  against a stub that compiles and does nothing (for step 1: the new case exists and
  behaves like `.boundsOnly`); keep the output (`… > S/logs/MPR-01.k-red.log`), say in the
  report what the red run showed; then the code; then green (`S/logs/MPR-01.k-green.log`).
  Do not use `#require` in a test that has to be seen red in full. A test that is green
  before the code is a confirmation: say so by name.
- Commands: `cd PKG && swift test --filter ZTronLPCoreTests.PresolveMILPTests 2>&1 | tail -40`.
  Read the last line ("Test run with N tests … passed/failed"). The filter must pass in
  full at each kit (61 tests pass today). At the end of step 4, and again of step 6, run
  the Core target once (`--filter ZTronLPCoreTests`, log `S/logs/core-after-01.k.log`) and
  compare failing names with before: `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  against `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/repair/logs/core-names-before.txt`
  (69 names fail on purpose there: findings kept red). Also build everything once
  (`swift build --build-tests`) after step 1: a new enum case must not break another target.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new may appear in
  your files. Rule D14: a numeric literal like `1e-9` may stand only in a file named
  `Constants.swift` (tests are exempt as the existing tests are).
- Build what the rows say, as read below. Where a row or a reading does not hold on the
  code, do not bend a test or a rule to make it pass: stop and report it. Add nothing the
  rows do not ask for (no new option, no switch, no extra rule, no new statistic).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file
  named below is not built on:** stop and report it.
- **A defect you notice on the way** (in code that is not your step's): finish and snap
  your step, then write one bare failing test for it in a suite of its own,
  `Tests/ZTronLPCoreTests/ReduceMILPFindingTests.swift` (suite `ReduceMILPFindingTests`,
  which the filter above does not match), keep its red output in `S/logs`, name it in the
  report, and repair nothing. Written between steps, outside a step's 8 minutes.
- Do not refuse a healthy case: a guard you add must leave every case it does not need to
  stop as it was, and a test says so.
- Start no sub-agent, no review, no mutation run; leave no background job.
- After each kit append that step's section to `S/authors/report-01.md`, so a stop loses
  nothing. Your final message is that report.

## What is there (read these before step 1)

- `Sources/ZTronLPCore/Model/Presolve.swift`: `Presolve.Mode` (`.off`, `.boundsOnly`,
  `.full`), `Options.Rules` (members `integerRows`, `coefficientTightening`,
  `doubletonEquations` exist and have **no rule behind them yet**: M3 is group PRE-23, M4
  is PRE-24, doubletons are MPR-03; none is built), `Rules.all`, `Outcome`, `run`,
  `expandPrimal`, `unboundedColumn`, `removedValue`.
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: `removing = mode == .full` (line
  158), `runPasses` (line 1083) with the order of a pass and its long comment, `assemble()`,
  `integerSnap(_:)` (line 552), `fixedColumns()`.
- The rules: `PresolveRules+*.swift`. P5 (`SlackColumns`), P6 (`FreeColumnSingletons`) and
  P8 (`DuplicateColumns`) already refuse an integer column (`!isInteger[j]`). M1
  (`boundTightening()` in `PresolveRules+MILP.swift`) is gated `!removing` because mode
  `.full` owes a dual postsolve; `.reduceMILP` owes none.
- `verification/implementation/NOTES.md`, section "The repair of PRE-22's review" (the
  last section): what changed in the presolve on 2026-12-22, and a paragraph for MPR-01.
- Tests: `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (its helpers `tighteningInstance`,
  `firingInstance`, `compareBoundRules`, `tighteningCount`: 200 in release, 40 in debug);
  `ZTronLPTestSupport` has `Generators.randomMILP` and `IntegerEnumeration.optimum`.
- The proofs: `S/lean/REPORT.md` (file `S/lean/MILPReduction.lean`, compiled), and in the
  repository `verification/lean/SlackColumns.lean`, `BoundRulesAsBounds.lean`,
  `DominatedColumns.lean`. If the report says a statement was refuted, the report's true
  statement is what you build, and you say so first in your report.

## The rows (specification v0.2, §12), and how to read them

*Note of the group:* `Presolve.Mode.reduceMILP` is a new case of a public enum:
source-breaking for a client that switches exhaustively.

| Step | Do | Done when |
|---|---|---|
| MPR-01.1 | `Presolve.Mode.reduceMILP`; `Rules.milp` = `.all` plus `.doubletonEquations`; every `switch` over `Mode` compiles, with `.reduceMILP` removing rows and columns like `.full`. | `reduceMILPIsAMode`: on a planted LP without integer columns `.reduceMILP` and `.full` give the same reduced dimensions. |
| MPR-01.2 | The rule table of §7.7 as `allows(_ rule:column:)`: v0.1 rules, P2, P3, P4, P7, M1 to M4 and doubletons always; P5, P6 and P8 only on continuous columns. | `integerColumnsAreNotSubstituted`: a pure-integer model with planted slack, free-singleton and duplicate columns keeps them; the same plants on continuous columns are removed. |
| MPR-01.3 | The pass of `.reduceMILP`: the order of §7.4 with M3 after integer rounding, M1 after P1, M4 last. | `theMILPPassReachesAFixedPoint`: 50 planted MILPs reach a fixed point within 20 passes. |
| MPR-01.4 | An integer column leaves only at an integral value: every fixing path (fixed columns, P3, P4) snaps with `integerSnap` and answers `.infeasible` when the value is not integral within `Tolerances.integrality`. | `integerColumnsLeaveAtIntegers`: on 200 small `randomMILP` instances with plants (40 in debug) every removed integer column has an integral `removedValue`. |
| MPR-01.6 | `Presolve.hasDualPostsolve`: false in `.reduceMILP`, true otherwise; `.infeasible` and `unboundedColumn` are reported as in `.full`. | `reduceMILPHasNoDualPostsolve`, `anInfeasibleMILPIsCaughtByPresolve` and `anUnboundedColumnIsRecordedInReduceMILP` pass; filter `PresolveMILPTests`. |

Readings (where a reading fails on the code, stop and report):

1. **Step 1.** `removing` is true in `.reduceMILP`. `Rules.milp` is public, documented.
   M1 stays as it is in this step (it joins the pass in step 3). The test of the row, plus:
   `.reduceMILP` on a linear program gives the same reduced problem as `.full`, bit for
   bit (bounds, matrix, steps), on the planted LPs the existing tests of mode `.full` use;
   `.full` and `.boundsOnly` are unchanged (the 61 tests).
2. **Step 2.** `allows(_:column:)` is a method of the workspace (internal), the one place
   that says whether a rule may take a column in the current mode; P5, P6 and P8 ask it
   where they now read `!isInteger[...]` (same behaviour in every mode: those guards are
   there already, so this step is the table as one function, its tests, and the row's
   test). For P8 both columns of a pair must be continuous (Lean G3).
3. **Step 3.** In `.reduceMILP` a pass is: integer rounding and fixed columns; [M3's place:
   nothing yet]; P1; M1; P2 and P3; singleton rows; P4; P5 and P6; [doubletons' place:
   nothing yet]; empty rows and columns; P7; P8; [M4's place: nothing yet]. So this step
   lets M1 run in `.reduceMILP` (it records no step and needs none for a primal postsolve),
   keeps it out of `.full`, and marks the three places with a comment and nothing else.
   Before the code, read what `boundTightening()` assumes (active rows and columns,
   `rowCount`, the propagator's reading `boundTighteningTolerance == .row`): if a path of
   it is not right where rows and columns have been removed, say so and stop. The row's
   test needs a way to see "a fixed point within 20 passes" without a new declaration:
   `Options.maxPasses` 20 against 40 giving the same result is one.
4. **Step 4.** The paths by which an integer column leaves in a removing mode:
   `fixedColumns()`, `forcingRows()` (mode `.full`'s form), `dominatedColumns()`, and
   whatever else removes a column with a value. Each: the value snapped with
   `integerSnap`; if it is not integral within `Tolerances.integrality`, the run answers
   `.infeasible` with a reason that names the column (Lean G4 (a): exact for equal bounds;
   read G4 (b), (c) for what a snap costs a row). First find out by tests what each path
   does today on a fractional value (`.full` on a problem with integer marks): the two
   existing guards of `forcingRowsAsBounds()` (a fractional forced value: the row is left
   alone) are the `.boundsOnly` behaviour and stay. Where the row's "answers `.infeasible`"
   and the existing behaviour of `.full` on a linear program could differ, a linear
   program is not asked (no integer column: nothing to snap).
5. **Before step 1, one test of the paragraph for MPR-01 in NOTES:** the model of §13.17
   item 57 (b) (in `Tests/ZTronLPBranchAndBoundTests/ReviewPRE22SearchFindingTests.swift`,
   `ReviewPRE22Models`; copy its numbers) through `Presolve.run(lp, mode: .full)` with its
   integer mark today, and, once step 1 exists, through `.reduceMILP`: does the expanded
   optimum of the reduced problem (by `IntegerEnumeration.optimum` or by hand: the model is
   tiny) satisfy the first row of the model? If it misses it, that is a finding: a bare
   failing test in `ReduceMILPFindingTests`, no repair, first in your report. (In a
   removing mode nothing judges a removed row again at the end; the search of MPR-02 admits
   an incumbent on the original problem, which is the net under it.)
6. **Step 6** (after step 5, when asked). `hasDualPostsolve` is a public property of
   `Presolve`. Say in the report who reads it today (nobody yet: MPR-02 will) and what
   `expandDual`/`expandBasis` do when called on a `.reduceMILP` result (they are not
   changed in this step unless a row says so; if they would return something wrong
   silently, that is a finding test, not a repair).

## The report (`S/authors/report-01.md`, and the same text handed back)

First: anything the Lean report refuted and what you built instead, and the result of
reading 5. Then per step: the clock, the tests by name with red and green counts and log
paths, what was built (functions, files), what was not built and why. Then: the Core
target's names against before; lint; what you did not check.
