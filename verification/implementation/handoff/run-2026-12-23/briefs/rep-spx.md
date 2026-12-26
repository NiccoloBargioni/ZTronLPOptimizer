# Brief: the simplex lane after group SPX-01: tests owed, then the repairs of the residual check

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief.

- PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg` (warm debug build),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-spx`.
- Read: `R/SPECIFICATION-v0.2.md` §13.17 item 77 (all of it) and item 21 (c); the reports
  `R/verification/implementation/handoff/review-spx-01/step6-report.md`, `group-report.md`
  (§8 lists the names that read a clock), `step3-report.md`; the author's report
  `handoff/redgreen-spx-01/authors/report-spx01.md` (steps 6 and 7); design §5.10 and the
  rows under "##### SPX-01".
- Test files to bring in: the eight of `review-spx-01/tests/` (`ReviewSPX01Step<k>Tests.swift`
  and `ReviewSPX01GroupTests.swift` into `Tests/ZTronLPSimplexTests/`,
  `ReviewSPX01GroupSearchTests.swift` into `Tests/ZTronLPBranchAndBoundTests/`). Already in
  PKG: `DualLoopFindingTests.swift`. Expected red before you: step 1: 2, 2: 3, 3: 2 (they
  use a process-wide malloc hook: run them alone), 4: 0, 5: 0, 6: 5, group: 2.
- Whole targets before and after: `--filter ZTronLPSimplexTests` (about 50 names fail on
  purpose), `--filter ZTronLPBranchAndBoundTests` (about 230), `--filter
  ZTronLPOptimizerTests`.
- Your files: `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `SimplexEngine+Primal.swift`,
  `SimplexEngine+Driver.swift`, `SimplexEngine.swift`, the target's `Constants.swift`; the
  test files `DualLoopTests.swift` (part 3 only). **Not yours:** `Simplex.swift` (another
  lane edits it now). New finding tests go into the suite of part 1.

## Part 1: four tests that are owed (kit `REP-77i-tests`), BEFORE any repair

Item 77 (i) names four things older than the group that the group review found and that
have NO test yet. The probes that show them are in
`R/verification/implementation/handoff/review-spx-01/group-logs/` (`probe/`,
`compare_*.py`, `hard-*.log`, `same-*.log`, `search-*.log`). Write each as a bare failing
test (no helper machinery beyond the package's test support; seeded, deterministic where
the thing itself is) in a new file `Tests/ZTronLPBranchAndBoundTests/SimplexOlderFindingTests.swift`
or `Tests/ZTronLPSimplexTests/SimplexOlderFindingTests.swift` by where it lives, suite
`SimplexOlderFindingTests`, each seen red, with one line on what it shows:
(1) a run is not always the same twice in one process (6 of 400 runs on ill-conditioned
LPs differ in the last bits of the objective; one deterministic search with cuts gives one
of two fingerprints); the cause is not established: if a test cannot be made red reliably,
write the attempt, say how often it is red in 20 runs, and say what you ruled out (the
dense LU through LAPACK is suspected: one measurement that confirms or clears it is worth
more than the test); (2) nodes cut off wrongly without a planted error (33 of 14,624
cutoffs on 280 larger mixed models with near-parallel rows, dual engine, the LP optimum
below the cutoff by more than 1e-6); (3) seed 28: the dual search answers `.optimal` 73.618
and the primal one holds an admitted point of 61.654: settle which is right with HiGHS and
write the test for the wrong one; (4) ten numerical failures with the default cuts on six
small mixed models.

## Part 2: repairs (item 77 (b)); kits `REP-77b-optimal`, `REP-77b-limit`

- **High.** After 8 verifications in one call `.optimal` asks nothing more: one bad solve
  gives 42.5 for an optimum of 47.5 with 10 rows violated; and `.cutoff` is answered with 0
  residual checks (the author's `anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen`; 11
  false `.cutoff` in 69 runs with a planted error; part 1's test (2) is the same thing
  without a planted error). The hole is older (item 21 (c)); step 6 widened it from 50 to
  100 pivots. The smallest repair the reviewer saw: the primal loop's residual condition at
  the `.optimal` exit and before `.cutoff`. **The check by need stays** (the rows ask for
  it, and in natural arithmetic the old 50-iteration check was worth nothing on 350 runs):
  do not bring the periodic check back; say what the two added checks cost (residual
  checks per run on netlib and on the reviews' ill-conditioned families, before and
  after), and that the 26 pinned hashes hold.
- **High, older than the step.** An iteration limit right after a small pivot returns
  "feasible" with the check still due (step 6's report names the test).
After the repairs say which of part 1's tests turned green.

## Part 3: two test gaps of step 7 (medium; kit `REP-77h-tests`)

`thePrimalBreakpointBufferIsReused` reads the capacity only and passes with the buffer made
anew at every ratio test; `theKernelScanFillsTheEnginesBuffers` reads three sizes and one
objective and passes with stale arrays (item 77 (h), `group-report.md`). Repair the
author's two tests so that the group review's mutants fail them (the review's green tests
show how); then the review's two red stand-in tests go out of `ReviewSPX01GroupTests.swift`
(say which). The code is right: no source change in this part.

Leave red and say so: item 77 (c) (a wrong-signed reduced cost of 2e-6 relative on 1 of
165, medium), (d), the false sentences except in functions you edit.
