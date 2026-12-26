# Brief: step AUT-01.5 (test only): the facade's existing tests brought up to date

You write one step of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. It is a test-only step: you change no file under `Sources`.

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/aut01`, PKG = `S/pkg` (built;
  steps AUT-01.1 to 01.4 are in it: `CPSAT.accepts`, `Automatic.Choice.integerPortfolio`,
  the portfolio of branch and bound and CP-SAT on pure-integer models with two threads or
  more, branch and bound alone with a warning below two).
- **Write only** in `PKG/Tests/ZTronLPOptimizerTests/FacadeTests.swift`, in `S/logs` and
  `S/authors`. Never write into `/Users/admin/Documents/ZTronLPOptimizer`. No git command
  that changes anything, no download, no sub-agent, no background job, nothing in `/tmp`.
- The row: "**Test only: the facade's existing tests, with their expectations for integer
  models brought up to date.** Done when `swift test --filter ZTronLPOptimizerTests`
  passes; `Scripts/lint.sh` holds."
- Read first: the author's report `S/authors/report-aut01.md` (the section with the list
  for step 5, and its open choices), `Sources/ZTronLPOptimizer/Automatic.swift`, and the
  new suite `Tests/ZTronLPOptimizerTests/AutomaticPortfolioTests.swift` (do not edit it).
- What is to change, as the author found it: `AutomaticTests.runsTheChosenEngineAndErasesItsAnalysis`
  (`FacadeTests.swift`, about lines 180 and 181), on `randomMILP(rows: 5, columns: 15, seed: 3)`
  with the default context, expected `engine == "BranchAndBound<Simplex(.primal)>"` and an
  analysis that unwraps to `BranchAndBoundAnalysis<SimplexAnalysis>`; with two threads or
  more it now gets `"Portfolio(BranchAndBound<Simplex(.primal)>, CPSAT)"` and a
  `PortfolioAnalysis`. Bring the expectation up to date **without making it depend on the
  machine's core count**: set `context.threads` yourself, and assert both sides: with two
  threads (or more) the portfolio's name and analysis, with one thread the old name, the
  old unwrap and the warning "one thread: the integer portfolio was not used". Keep every
  other assertion of the test as it is (`.optimal`, `dual == nil`, the LP cases). Look
  through the rest of `FacadeTests.swift` for another expectation about what `Automatic`
  runs on a model with integer columns (a mixed model still runs branch and bound alone:
  an assertion for that stays, and one is worth adding beside the changed test if none is
  there).
- **Do not weaken a test to make it pass.** If an expectation fails for a reason other
  than the new choice (a wrong answer, a missing warning, an analysis that cannot be
  unwrapped where it should), leave it failing and report it: that is a finding about the
  code, not yours to repair.
- See it red first: run `cd PKG && swift test --filter ZTronLPOptimizerTests > S/logs/AUT-01.5-red.log 2>&1`
  before you edit (the author's report says two names fail: the test above, and
  `AutomaticPortfolioFindingTests.cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`, which
  is a finding kept red on purpose: leave it alone, it stays red). Then edit, then
  `S/logs/AUT-01.5-green.log`: "passes" for this step means every test of the target
  passes but that one finding. Then `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:" > S/logs/AUT-01.5-lint.log`
  (the same 9 lines as before the group, none in the files of this group: compare with
  `S/logs` of the author if a before-log is there, else say what the lines are).
- Clock: 5 minutes is the package, 8 a hard stop: if it is not written and run by then,
  stop and report where it stands.
- When green: `zsh S/snap.sh AUT-01.5`.
- **Your final message: at most 30 lines** (the clock, what you changed test by test, the
  last line of the red and of the green run, the lint lines, anything that failed for
  another reason, what you did not check).
