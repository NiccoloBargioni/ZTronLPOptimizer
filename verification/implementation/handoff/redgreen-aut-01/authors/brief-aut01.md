# Brief: group AUT-01 (`Automatic` as a portfolio on integer models), steps 1 to 4

You build four steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort;
step 5 is a test-only step for another author: do not write it). The owner is away and has
said to go on without asking: **do not stop to ask.** Where a row's letter does not hold on
the code, take the reading nearest to the row that is safe (never a wrong answer, never a
healthy case refused), build it, and put it first in your report as an open choice with the
other reading named. Stop only where a step is not green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/aut01`. The package is
  PKG = `S/pkg` (its `Sources` and `Tests` are the repository's as of now; built in debug;
  it is a copy of your own: another author builds a different copy at the same time, so a
  build can be slower than usual; note it, it does not count against a step's clock).
  `S/base` is the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §9.4; the rows in §12 under "##### AUT-01";
  `verification/implementation/NOTES.md` for what earlier groups left). No git command
  that changes anything. No downloads.
- **One kit per step:** right after a step is green run `zsh S/snap.sh AUT-01.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/AUT-01.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPOptimizerTests/AutomaticPortfolioTests.swift` (suite
  `AutomaticPortfolioTests`). Commands:
  `cd PKG && swift test --filter ZTronLPOptimizerTests.AutomaticPortfolioTests`; at each
  kit that filter passes in full. Before step 1 run the whole target
  (`--filter ZTronLPOptimizerTests`, log `S/logs/opt-before.log`) and list its failing
  names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/opt-names-before.txt` (names in it fail on purpose: findings kept red).
  After step 4 run it again (`S/logs/opt-after-01.4.log`) and compare. **Step 5 belongs
  to another author ("the facade's existing tests, with their expectations for integer
  models brought up to date"): you do not edit an existing test whose expectation your
  steps change; you list each one in the report by name with what it expected and what it
  gets now, so step 5 has its list.** The one exception is a test that no longer compiles.
- `swift build --build-tests` once after step 2 (a new case of `Automatic.Choice` breaks
  every `switch` over it: find them all, in `Sources`, `Tests` and
  `Scripts/miplib/Sources`; the runner is not in your kit: if it needs a change to
  compile, say so in the report and do not make it) and after step 4.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant may stand only in a file named
  `Constants.swift` (tests are exempt as the existing tests are).
- Build what the rows say. Add nothing they do not ask for.
- **A defect you notice in code that is not your step's** (in `Portfolio`, `CPSAT`, the
  loader): finish and snap your step, then one bare failing test in
  `Tests/ZTronLPOptimizerTests/AutomaticPortfolioFindingTests.swift` (suite
  `AutomaticPortfolioFindingTests`), its red output in `S/logs`, named in the report, no
  repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-aut01.md`, so a stop
  loses nothing. **Your final message is at most 60 lines**: open choices first, then per
  step one or two lines (clock, tests red/green, what was built), the list for step 5,
  findings, names against before, what you did not check. Everything longer is in the
  report file.

## The rows (read them in the specification; the points below are what they do not say)

1. **This group changes what the default strategy does on a pure-integer model that
   CP-SAT accepts**: from branch and bound alone to a portfolio of branch and bound and
   CP-SAT (with two threads or more). That is the row's purpose (§9.4: 35 of the 37
   provable problems `Automatic` missed were proved by CP-SAT). What must NOT change: any
   LP (no integer column), any model with an integer and a continuous column, any model
   CP-SAT refuses, and every model at one thread except for the new warning. A test of
   yours says so for the choice (`choice(for:)` on models of each kind, taken before
   step 2) and, on a few small models with `deterministic: true` and `threads = 1`, for the
   answer (same status and objective; the warning is the only difference).
2. **Row 1, `CPSAT.accepts`**: "true when `CPModel(problem)` loads, false when it throws
   `SolverError.unsupported`". Read `Sources/ZTronLPCPSAT/CPModel.swift` (the loader, its
   three `unsupported` throws, and the path that loads a harmless domain and reports
   infeasibility: such a model is ACCEPTED, the loader does not throw). What does the
   loader cost on a large model (it is run once by `choice(for:)` and once more by
   `CPSAT().solve`)? Measure it on the largest pure-integer model you have at hand in the
   corpus (`PKG/.corpora`; say which) and put the number in the report; no repair. Any
   other error the loader can throw: say what `accepts` does with it (the row names only
   `unsupported`; the safe reading is `false`, so branch and bound runs alone).
3. **Row 2**: `choice(for:)` is `public static` and is called by tests and by the runner;
   `.integerPortfolio` is what it returns whatever the thread count (the row's step 4
   decides at solve time). The type's doc comment is to be brought up to date (row 2 says
   so); look for other sentences that say what `Automatic` runs on integer models
   (`Sources/ZTronLPOptimizer`, the doc comments of `Portfolio`, `CPSAT`; README and
   HANDBOOK are group X-03's: list the sentences, do not edit those files).
4. **Row 3**: `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])`: read how
   the existing `.branchAndBound` case builds its `BranchAndBound` (the `cuts` the
   `Automatic` carries, the Metal tier, anything else the facade attaches) and build the
   portfolio's member the same way, so the member is the strategy the old choice ran.
   "Returned as `AnySolutionAnalysis` with the portfolio's engine name, as the other cases
   are": read how the other cases wrap their analysis. What the portfolio does with a
   limit, with threads and memory between members, with events and with cancellation is
   `Portfolio`'s own: change nothing in `Portfolio.swift`. If a property the old path had
   is lost through the portfolio (the basis, the incumbent callback, `deterministic` runs
   being identical, the warm start), say which in the report: a deterministic run that is
   no longer identical from run to run is a finding (a failing test in the finding suite),
   not something to hide.
5. **Row 4**: `context.resolvedThreads` (`Sources/ZTronLPCore/Solve/Strategy.swift`). The
   warning's text is the row's, to the letter. With one thread the run is the old
   `.branchAndBound` path exactly (same call), plus the warning.
6. Other targets call `Automatic()` on integer models too (grep `Automatic(` under
   `Tests` and `Scripts/miplib/Sources`): after step 4 run the filters of the test files
   in other targets that do (`Tests/ZTronLPLivenessTests`, `Tests/ZTronLPIntegrationTests`
   — the corpus tests can be long: run the ones that name `Automatic`, with a bound of
   10 minutes in all), and list what changed, by name, as part of step 5's list. Do not
   edit them.
