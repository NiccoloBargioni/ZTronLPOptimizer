# Brief: step PRB-01.7 (test only): probing by enumeration

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/prb01`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (built; steps
  PRB-01.1 to 01.6 are in it: `Presolve.Options.Rules.probing`, a rule of mode
  `.reduceMILP` that is in neither `.all` nor `.milp`).
- **Write only** in `PKG/Tests/ZTronLPCoreTests/ProbingTests.swift` (add an extension at
  the end, `// MARK: - PRB-01.7: probing by enumeration`), in `S/logs` and `S/authors`.
  Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command that changes
  anything, no download, no sub-agent, no background job, nothing in `/tmp`.
- The row: "**Test only: 200 small models (debug 40; at most 8 columns, binaries and
  integers in [0, 3]).** Done when `probingKeepsEveryFeasiblePoint`: with
  `[.fixedColumns, .probing]` every enumerated feasible point, reduced, is feasible for the
  reduced problem; with `.milp.union(.probing)` the reduced optimum expands to the
  original's optimum to 1e-9."
- Read first: the author's report `S/authors/report-01.md` (what probing concludes, where
  it writes, its open choices), the tests already in `ProbingTests.swift` and their
  helpers, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (the test
  `theReducedOptimumExpandsToAnOptimum` and the generator `leavingInstance(seed)`: the same
  kind of test for the mode without probing; reuse its way of comparing), and
  `Sources/ZTronLPTestSupport/Enumeration.swift` (`IntegerEnumeration.feasiblePoints`,
  `IntegerEnumeration.optimum`: what they return for an infeasible or an unbounded problem,
  their limits on size).
- The models: 200 in release, 40 in debug (the count the file's other seeded tests use for
  "N (debug M)"), seeded, at most 8 columns, each column a binary or an integer in [0, 3],
  a few rows with small integer coefficients, **built so that probing has something to
  find on a good part of them** (packing rows `x + y ≤ 1`, implications `x − y ≤ 0`,
  covers `x + y ≥ 1`, a row tying an integer column to a binary such as `z − 2x ≤ 1`),
  feasible on most seeds and infeasible on some. Use the package's seeded generator
  (`SplitMix64` or what the file's other tests use), no `SystemRandomNumberGenerator`.
- Part 1, `[.fixedColumns, .probing]` in mode `.reduceMILP`: for each model, by outcome:
  `.infeasible` → the enumeration of the original has no feasible point; otherwise every
  point of `IntegerEnumeration.feasiblePoints(original)`, restricted to the columns the
  result keeps (the result's column map), satisfies the reduced problem's bounds and rows
  (exactly: these are small integers), and each removed column's value in that point
  equals the value `expandPrimal` gives it. Count the points compared.
- Part 2, `Rules.milp.union(.probing)` in mode `.reduceMILP`: `.infeasible` → the
  enumeration says infeasible too; `.solved` → `expandPrimal([])`; else the enumeration's
  optimum of the reduced problem, expanded: integral on the original's integer columns,
  `maxViolation` ≤ 1e-9 on the original, the original's optimal objective to 1e-9.
- Print one summary line (models, outcomes, how often `statistics.fired(.probing)` was
  positive, how many points and optima were compared), so a run that compares nothing or
  on which probing never fires is seen. If probing fires on fewer than a quarter of the
  models, change the generator, not the test's claims.
- **Do not bend the test to pass.** If a model fails, the test stays as the row words it,
  and you report the seed, the model, what differs and by how much (that is a finding
  about the code, not yours to repair). Do not loosen 1e-9, do not skip models.
- See it fail once for the right reason: run it against a deliberately wrong expectation
  of yours in a scratch edit (for instance comparing with the optimum plus 1), keep that
  output as `S/logs/PRB-01.7-red.log`, restore, then the real run
  `cd PKG && swift test --filter ZTronLPCoreTests.ProbingTests > S/logs/PRB-01.7-green.log 2>&1`
  and the same with `-c release` (`S/logs/PRB-01.7-release.log`; the release build takes
  several minutes the first time). Read the last line of each ("Test run with N tests …").
- Clock: 5 minutes is the package, 8 a hard stop (not counting the release build): if the
  test is not written and run by then, stop and report where it stands.
- When green: `zsh S/snap.sh PRB-01.7`.
- **Your final message: at most 30 lines** (the clock, the summary lines of the debug and
  the release run, the test counts, anything that failed with its seed, what you did not
  check). Put anything longer in `S/authors/report-01.7.md`.

## Added when the brief was handed over (this holds where it differs from the text above)

- Steps 1 to 6 are built; `ProbingTests` has 36 tests today; with yours 37. The author's
  report is `S/authors/report-01.md` ("Open choices" 1 to 11 first). Leave
  `Tests/ZTronLPCoreTests/ProbingFindingTests.swift` alone (one test red on purpose).
- `probeAll()` stands on the working problem after the pass loop, and probing writes back
  fixings, hull sides and what follows from them; `fired(.probing)` counts one per
  conclusion (a fixing, a hull side, an edge). The author's own 60 seeded mixed models kept
  only about 4 binaries after the passes and say little about probing: **your generator
  has to leave probing something to do**, most of all in Part 1, where the rules are
  `[.fixedColumns, .probing]` alone (no singleton rows, no bound tightening: probing and
  its base propagation do the work). Print how often probing fired, by kind if the
  statistics let you tell (fixings, hull sides, edges), and how many models ended
  `.infeasible`.
- Part 1 also checks the edges: for every pair in the workspace's or result's probing
  edges that you can reach from a test (read how `ProbingTests` reads `probingEdges`;
  `Presolve` may not carry them: then run the workspace as those tests do), no enumerated
  feasible point of the original has both literals at 1 (a literal's value is x_j, or
  1 − x_j when complemented).
- Known and not yours to report again: with `.probing` a model that misses a row by less
  than the model's own allowance can be called `.infeasible` by the base propagation
  (`ProbingFindingTests`). Your models have small integer data, where that does not arise;
  if a model of yours is called `.infeasible` and the enumeration finds a point, that IS a
  finding: report its seed.
