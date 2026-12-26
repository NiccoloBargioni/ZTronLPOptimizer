# Brief: step MPR-01.5 (test only): the primal postsolve by enumeration

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr01`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (built; steps
  MPR-01.1 to 01.4 are in it: `Presolve.Mode.reduceMILP`, `Options.Rules.milp`).
- **Write only** in `PKG/Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (add an extension
  at the end, `// MARK: - MPR-01.5: the primal postsolve by enumeration`), in `S/logs` and
  `S/authors`. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command
  that changes anything, no download, no sub-agent, no background job.
- The row: "**Test only: the primal postsolve by enumeration.** Done when
  `theReducedOptimumExpandsToAnOptimum`: on the 200 instances `expandPrimal` of
  `IntegerEnumeration.optimum` of the reduced problem is integral, has `maxViolation` ≤ 1e-9
  on the original and the original's optimal objective to 1e-9."
- "The 200 instances" are those of step 4's test `integerColumnsLeaveAtIntegers` in the same
  file (200 in release, 40 in debug, by the count that test uses): use the same generator
  and plants, do not make new ones. Read that test and the helpers around it first, and
  `Sources/ZTronLPTestSupport/Enumeration.swift` for `IntegerEnumeration.optimum` (what it
  returns for an infeasible or an unbounded problem, its limits on size).
- For each instance: `Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))`;
  by outcome: `.infeasible` → the enumeration of the original must say infeasible too;
  `.solved` → `expandPrimal([])` is the point; `.reduced` → the enumeration's optimum of
  `pre.reduced`, expanded. Then the three checks of the row, against the enumeration of the
  original (objective of the original at the expanded point, compared with the original's
  optimum to 1e-9; integrality on the original's integer columns; `maxViolation` on the
  original ≤ 1e-9 on bounds and rows). An instance with an unbounded column
  (`pre.unboundedColumn != nil`) is counted and compared as the code documents it. Print
  one summary line (how many instances, how many of each outcome, how many rows and columns
  were removed in all, how many compared), so a run that compares nothing is seen.
- **Do not bend the test to pass.** If an instance fails, the test stays as the row words
  it, and you report the seed, the model's size, what differs and by how much (that is a
  finding about the code, not yours to repair). Do not loosen 1e-9, do not skip instances.
- See it fail once for the right reason: run it against a deliberately wrong expectation
  of yours in a scratch edit (for instance comparing with the optimum plus 1), keep that
  output as `S/logs/MPR-01.5-red.log`, restore, then the real run
  `cd PKG && swift test --filter ZTronLPCoreTests.PresolveMILPTests > S/logs/MPR-01.5-green.log 2>&1`
  and the same with `-c release` (`S/logs/MPR-01.5-release.log`; the release build takes a
  few minutes the first time). Read the last line of each ("Test run with N tests …").
- Clock: 5 minutes is the package, 8 a hard stop (not counting the release build): if the
  test is not written and run by then, stop and report where it stands.
- When green: `zsh S/snap.sh MPR-01.5`.
- Your final message is the report: the clock, the summary line of the debug and of the
  release run, the test count of the filter, anything that failed with its seed, what you
  did not check.

## Added after step 4 was built (this holds where it differs from the text above)

- The instances of step 4's test are `PresolveMILPTests.leavingInstance(seed)` for
  `seed in 0..<UInt64(tighteningCount)` (pure integer, small, two bounds that are not whole
  planted). Run the comparison under `Rules.milp` (the row's case) and, as a second tally
  in the same test, under `Rules.milp` less `.integerRounding` (there columns stay at
  bounds that are not whole; the enumeration of the reduced problem handles that as it
  handles any bounds).
- The filter has 80 tests today; with yours 81.
- **Your final message: at most 30 lines** (the clock, the summary lines of the debug and
  the release run, the test counts, anything that failed with its seed, what you did not
  check). Put anything longer in `S/authors/report-01.5.md`.
