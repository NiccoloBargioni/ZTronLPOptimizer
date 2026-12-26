# Brief: step PRB-02.6 (test only): the clique table by enumeration

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/prb02`,
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (built; steps
  PRB-02.1 to 02.5 are in it: `CliqueTable`, `Presolve.cliqueTable`).
- **Write only** in `PKG/Tests/ZTronLPCoreTests/CliqueTableTests.swift` (add an extension
  at the end, `// MARK: - PRB-02.6: the table by enumeration`), in `S/logs` and
  `S/authors`. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command
  that changes anything, no download, no sub-agent, no background job, nothing in `/tmp`.
- The row: "**Test only: 200 small binary models (debug 40; at most 10 columns, rows with
  coefficients ±1), presolved with `[.fixedColumns, .probing]`.** Done when
  `theTableIsSoundByEnumeration`: for every pair the table calls adjacent, no point of
  `IntegerEnumeration.feasiblePoints` of the reduced problem has both literals at 1; every
  pair inside a packing row is adjacent."
- Read first: the author's report `S/authors/report-02.md` (what the table stores, its
  open choices), the tests already in `CliqueTableTests.swift` and their helpers,
  `Tests/ZTronLPCoreTests/ProbingTests.swift` (the test `probingKeepsEveryFeasiblePoint`
  and its generator `enumerationInstance(seed)`: the same kind of test for the group
  before; reuse its way of building models and of printing a summary), and
  `Sources/ZTronLPTestSupport/Enumeration.swift`.
- The models: 200 in release, 40 in debug, seeded (`SeededGenerator` as the file's other
  tests), at most 10 binary columns, rows with coefficients +1 and −1 only (packing rows
  `x + y + z ≤ 1`, implications `x − y ≤ 0`, covers `x + y ≥ 1`, partitions
  `x + y + z = 1`, and rows that are no cliques such as `x + y + z ≤ 2`), **built so that
  the table is not empty on most of them and probing adds edges on a good part**; feasible
  on most seeds.
- For each model: `Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))`;
  `.infeasible` → the enumeration of the original has no point (count it); otherwise the
  table of the result: (1) for every pair of literals (over the reduced problem's columns,
  both polarities) that `adjacent` answers true for, no point of
  `IntegerEnumeration.feasiblePoints(pre.reduced)` has both literals at 1 (a literal's
  value is x_j, or 1 − x_j when complemented); (2) every pair of literals inside a packing
  row of the reduced problem (a row the row-scan rule of PRB-02.3 takes: say in a comment
  how you recognise one, independently of the table's own scan) is adjacent; (3) every
  stored clique holds each literal once and at least two. Count pairs, cliques by origin
  (`.row`, `.probing`, `.merged`), and models with a table that is not empty.
- Print one summary line (models, infeasible, tables not empty, cliques by origin,
  adjacent pairs checked against how many points, packing pairs checked), so a run that
  compares nothing is seen. If fewer than half the models have a probing or merged clique,
  change the generator, not the test's claims.
- **Do not bend the test to pass.** If a model fails, the test stays as the row words it,
  and you report the seed, the model, the pair and the point (a finding about the code,
  not yours to repair).
- See it fail once for the right reason: run it against a deliberately wrong expectation
  of yours in a scratch edit (for instance asking that no adjacent pair exists), keep that
  output as `S/logs/PRB-02.6-red.log`, restore, then the real run
  `cd PKG && swift test --filter ZTronLPCoreTests.CliqueTableTests > S/logs/PRB-02.6-green.log 2>&1`
  and the same with `-c release` (`S/logs/PRB-02.6-release.log`). Read the last line of
  each ("Test run with N tests …").
- Clock: 5 minutes is the package, 8 a hard stop (not counting the release build): if the
  test is not written and run by then, stop and report where it stands.
- When green: `zsh S/snap.sh PRB-02.6`.
- **Your final message: at most 30 lines** (the clock, the summary lines of the debug and
  the release run, the test counts, anything that failed with its seed, what you did not
  check). Put anything longer in `S/authors/report-02.6.md`.

## Added when the brief was handed over (this holds where it differs from the text above)

- Steps 1 to 5 are built; `CliqueTableTests` has 24 tests today; with yours 25. Leave
  `Tests/ZTronLPCoreTests/CliqueTableFindingTests.swift` alone (one test red on purpose, a
  timing comparison). The author's report: `S/authors/report-02.md` ("Open choices" first).
- `Presolve.cliqueTable` is present after a `.reduceMILP` run (empty when the run is
  infeasible), `nil` in the other modes; `cliquesOf(_:)` is a function; cliques carry an
  origin (`.row`, `.probing`, `.merged`); a clique may hold a literal and its complement
  only if a caller adds one (the presolve's own table never does).
- The author already ran, in scratch, 3000 models with no violation; your test is the
  row's and stays in the package.
