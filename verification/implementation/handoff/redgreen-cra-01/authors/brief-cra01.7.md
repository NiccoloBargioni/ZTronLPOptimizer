# Brief: step CRA-01.7 (test only): the penalty crash is deterministic and approaches feasibility

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/cra01`, PKG = `S/pkg` (built;
  steps CRA-01.1 to 01.6 are in it: the internal `struct PenaltyCrash` in
  `Sources/ZTronLPSimplex/PenaltyCrash.swift`: `init(lp:)`, `residual`, `value()`,
  `proposedStep`, `moveColumn`, `sweep(gate:)`, `run(gate:)`).
- **Write only** in `PKG/Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift` (add an
  extension at the end, `// MARK: - CRA-01.7: determinism and quality`), in `S/logs` and
  `S/authors`. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command
  that changes anything, no download, no sub-agent, no background job, nothing in `/tmp`.
- The row: "**Test only: determinism and quality on
  `InstanceGenerator.constructedSuite(count: 50, seed: 7)` (debug: 10).** Done when
  `theCrashIsDeterministic`: two runs give identical `x`, bit for bit.
  `theCrashApproachesFeasibility`: on at least 45 of 50 (debug 9 of 10) the largest row
  violation is ≤ 1e-2·(1 + largest finite row bound magnitude); the count is printed."
- Read first: the author's report `S/authors/report-cra01.md` (what was built, its open
  choices, how the tests of step 6 call `run(gate:)` and make a `WorkGate`), the tests
  already in `PenaltyCrashTests.swift` and their helpers, and
  `Sources/ZTronLPTestSupport/Generators.swift` (`constructedSuite`: each instance has
  `lp`, a constructed optimal `primal`, `objective`).
- `theCrashIsDeterministic`: for every instance of the suite, two fresh `PenaltyCrash`
  values run to the end give the same `x` bit for bit (`bitPattern`), the same `work`,
  the same final `mu`; and (a second claim, say it apart) a run under 1 and under 8
  threads of the test's own (two tasks running the same instance at once) gives the same
  bits: the type must not depend on what runs beside it.
- `theCrashApproachesFeasibility`: for every instance, the largest row violation of the
  returned point (`max_i |residual_i|`, computed by the test itself from
  `lp.rowActivity(x)` and the row's range, not from the type's own `residual`) against
  `1e-2·(1 + largest finite row bound magnitude)`; also assert, for every instance, that
  the point is inside the column bounds (exactly). Count the instances within the bound;
  the row asks at least 45 of 50 in release and 9 of 10 in debug. **Print one summary
  line**: instances, within the bound, the worst ratio (violation over the allowed
  amount) and its seed or index, the median ratio, the total `work` over the total
  nonzeros (the row's schedule: between 30 and 120).
- **Do not bend the test to pass.** If fewer than 45 of 50 (9 of 10) are within the bound,
  the test stays as the row words it and stays red: report the count, the worst
  instances (index, size, kind: degenerate, free columns, range rows: `k % 10` in the
  generator tells), their violation and the allowed amount, and what the constructed
  optimum's own violation is on them (0, by construction: say it). That is a finding
  about the crash or about the row's number, not yours to repair. Do not change the
  generator, the seed or the bound.
- See it fail once for the right reason: run each test against a deliberately wrong
  expectation of yours in a scratch edit (for instance a bound of 1e-12 instead of 1e-2;
  comparing `x` with a run on a model whose first cost differs), keep that output as
  `S/logs/CRA-01.7-red.log`, restore, then the real run
  `cd PKG && swift test --filter ZTronLPSimplexTests.PenaltyCrashTests > S/logs/CRA-01.7-green.log 2>&1`
  and the same with `-c release` (`S/logs/CRA-01.7-release.log`; the row's 50 instances
  are the release count: use `#if DEBUG` as the target's other tests with a debug count
  do). Read the last line of each ("Test run with N tests …") and the summary line.
- Clock: 5 minutes is the package, 8 a hard stop (not counting the release build, which
  can take long on this machine today: other agents are building): if the tests are not
  written and run in debug by then, stop and report where they stand.
- When the debug run and the release run are done (green, or red for the reason above):
  `zsh S/snap.sh CRA-01.7`.
- **Your final message: at most 30 lines** (the clock, the summary lines of the debug and
  the release run, the test counts, anything that failed with its instance, what you did
  not check). Put anything longer in `S/authors/report-cra01.7.md`.
