# Brief: code review of group MPR-01 (mode `.reduceMILP` and its primal postsolve), the whole group

You are the reviewer the specification names for this group (row MPR-01.6: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr01/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 6, with warm debug and release
  builds. `cd REVIEW/tree && swift test --filter ZTronLPCoreTests.PresolveMILPTests` runs in
  about a minute. Read and build here. To run a mutant you may edit a file under
  `REVIEW/tree/Sources`; you must put every source file back byte for byte (keep the
  originals in `REVIEW/scratch/` and `cmp` at the end; say in the report that you did).
  Run one build at a time.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 6).
- `REVIEW/spec.md`: the group's rows with its Note, and design §7.7, §7.3, §7.4.
- `REVIEW/authors/`: the author's brief, the session's decisions (`decisions-01.md`,
  `decisions-01.6.md`) and the author's report (`report-01.md`, three runs).
- `REVIEW/lean/`: `MILPReduction.lean` (compiled, the group's proofs) and its `REPORT.md`;
  the older proofs are in `REVIEW/tree/verification/lean/` if the tree has them, else cite
  by name.
- `REVIEW/logs/`: the red and green run of each step.
- HiGHS v1.16.1's source: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`
  (`highs/presolve/HPresolve.cpp`); `/opt/homebrew/bin/highs --presolve on|off <model.lp>`
  runs a model. It settles a doubt about what a solver should answer.

## What was built

- **01.1** `Presolve.Mode.reduceMILP`, `Options.Rules.milp`, `removing` true in both
  removing modes.
- **01.2** `PresolveWorkspace.allows(_:column:)`: P5, P6, P8 on continuous columns only (P8:
  both columns of a pair).
- **01.3** M1 (`boundTightening()`) in the pass of `.reduceMILP`
  (`tightensWhereItRemoves`), not of `.full`; in a removing mode the reading `.row` falls
  back to `.column`; the comments for M3, doubletons, M4.
- **01.4** `leavingValue(column:_:)`: an integer column leaves a removing mode only at a
  whole value (`integerSnap`'s judgement); a fixed integer column at a value that is not
  whole ends the run `.infeasible`; P3 leaves the row; P4 and rule 4 leave the column.
- **01.5** a test by enumeration (another agent): `theReducedOptimumExpandsToAnOptimum`.
- **01.6** `Presolve.hasDualPostsolve`; a settled older finding test moved.

## Decided by the session, the owner being away: judge these first, they are the main thing

Each is in `REVIEW/authors/decisions-01.md` with its reason. Say for each whether it is
sound, and what the search of MPR-02 (branch and bound on the reduced problem, incumbents
admitted on the original problem) can and cannot rely on:

1. In a removing mode M1 takes the `.column` reading whatever the option says.
2. M1 runs in `.reduceMILP` on a linear program too; row 1's test now names the rules both
   modes share.
3. M1 in front of P6 in one pass: proved in exact arithmetic only (`p6_expands_implied_box`);
   with the tolerances the guard is the implied-free promise check at the end of a run.
   **Try to break it**: a model where M1 tightens bounds within its tolerance, or a crossing
   inside the tolerance is settled at a midpoint, and P6 then takes a column as implied
   free, so that the expanded optimum of the reduced problem misses the original by more
   than 1e-6 or is not optimal, and the promise check does not see it.
4. Step 4: `integerSnap`'s judgement instead of the row's `Tolerances.integrality`;
   `.infeasible` only for fixed columns; P3, P4 and rule 4 leave the row or column in.
   Is there a path by which an integer column still leaves at a value that is not whole
   (singleton rows with an integer column, a doubleton left by other rules, P8's
   domination, the second run after a withdrawn implied-free promise, `assemble()`,
   `expandPrimal` of a value changed after removal)?
5. A finding the author kept red and the session did not repair
   (`ReduceMILPFindingTests`): on the model of an older finding the expanded optimum misses
   a row that P2 removed, by 0.05, in both removing modes, because nothing judges a removed
   row again at the end. **Do not report it again**; say whether a model exists where
   `.reduceMILP` loses the optimum or a row by a path other than that one.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: critical is
a wrong answer in a default path (mode `.full` on a linear program and mode `.boundsOnly`
are the defaults; `.reduceMILP` is not a default yet, so a wrong answer there is high);
high is an answer lost (a crash, a hang, a false `.infeasible`) or a claim of a row or doc
comment that is false; medium and low below that.

1. **Mode `.full` on a linear program must not have changed by one bit**, and mode
   `.boundsOnly` not at all. The group touched `fixedColumns()`, `forcingRows()`,
   `dominatedColumns()`, `emptyColumns()`, P5, P6, P8's guards and `boundTightening()`'s
   gate. Check by reading the diff and by a run of your own over more than the 50 planted
   LPs (the fingerprint test covers those; it leaves out the reduced matrix and the
   statistics).
2. **Mode `.full` on a problem WITH integer columns changed** (steps 2 to 4 and the repair
   before the group). Who calls it today, and can any caller now get a different answer?
3. **The validity of `.reduceMILP`**: on mixed models (step 5's instances are pure integer
   and small): continuous columns beside integer ones with P5, P6, P8 firing, M1 in the
   pass, equality rows, free columns, infinite bounds, an unbounded column, an infeasible
   model. Compare the expanded optimum of the reduced problem with the optimum of the model
   (by `IntegerEnumeration.optimum`, by HiGHS, or by hand) on a few hundred seeded models of
   your making. A model that fails is worth more than an argument.
4. **`expandPrimal` on a `.reduceMILP` result**: integral on every integer column? Inside
   the original bounds and rows to 1e-9 when the reduced point is feasible to 1e-9? What do
   `expandDual`, `expandBasis`, `expandPrimalRay` do there, and is `hasDualPostsolve` enough
   of a warning?
5. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: `allows` answering true for P8 when only
   one column of the pair is continuous; M1 running in `.full`; `leavingValue` judging with
   1e-6; the `.row` fallback removed; `hasDualPostsolve` true everywhere).
6. **The doc comments and the rows**: a sentence that is false after the group; a row's
   "done when" that the tests do not meet as worded.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   - `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewMPR01FindingTests.swift` (suite
     `ReviewMPR01FindingTests`): one bare failing test per finding that a test can show, red
     on the tree as it is, with a comment that says what fails and by how much;
   - `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewMPR01ConfirmationTests.swift` (suite
     `ReviewMPR01ConfirmationTests`): a green test for each thing you checked and found
     sound that the group's tests do not already pin, and for each surviving mutant a test
     that kills it.
   Run both; keep the output in `REVIEW/logs/review-findings.log`,
   `REVIEW/logs/review-confirmations.log`. Tests in debug must take under a minute in all.
2. **`REVIEW/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then your judgement of the
   five decisions; then what you checked and found sound, with what you ran; then the
   mutants table; then plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per decision, the counts of your two test files, what you did not
   check. No padding: no finding is an answer too.
