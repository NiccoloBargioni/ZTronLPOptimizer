# Brief: group CUT-23 (clique cuts), steps 1 to 5

You build five steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort;
step 6 is a test-only step for another author: do not write it). The owner is away and has
said to go on without asking: **do not stop to ask.** Where a row's letter does not hold on
the code, take the reading nearest to the row that is safe (never a wrong answer, never a
healthy case refused), build it, and put it first in your report as an open choice with the
other reading named. Stop only where every reading would build on an unproved mathematical
claim, or where a step is not green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/cut23`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, groups MPR-02, PRB-01 and PRB-02 in; built in
  debug). `S/base` is the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `PKG/Scripts/miplib` (the runner, row 5),
  `S/logs` and `S/authors`** (nothing in `/tmp`; scratch probes go to `S/authors/scratch/`).
  Never write into `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the
  specification is `SPECIFICATION-v0.2.md` there; design §6.11 and the cut loop's sections
  of §6; the rows in §12 under "##### CUT-23"; `verification/implementation/NOTES.md`, the
  last sections: the search on the reduced problem, probing, the clique table, and the
  sections of the cuts lane (CUT-19 to CUT-22) for how a family is added to the loop). No
  git command that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh CUT-23.k` (a file
  you change under `Scripts/miplib` is not seen by `snap.sh`: copy it into the kit folder
  yourself under the same relative path and add its path to the kit's `files.txt`, and say
  so in the report). Finish a step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/CUT-23.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPBranchAndBoundTests/CliqueCutTests.swift` (suite
  `CliqueCutTests`). Commands: `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.CliqueCutTests`;
  at each kit that filter passes in full. After steps 1 and 5 run the whole target
  (`--filter ZTronLPBranchAndBoundTests`, log `S/logs/bb-after-23.k.log`) and compare
  failing names with before:
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` against
  `S/logs/bb-names-before.txt` (make that file from a run before step 1; the names in it
  fail on purpose: findings kept red; two wall-clock tests of Feasibility Jump come and go
  with the machine's load). `swift build --build-tests` once after step 1 and after step 5
  (a new case of `CutFamily` breaks every `switch` over it: find them all). After step 5
  also build the runner (`cd PKG/Scripts/miplib && swift build`) and run the tests that
  cover its cut names (`--filter RunnerCuts` in the integration target).
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant (0.05, 1e-6) may stand only in a file
  named `Constants.swift` (`Sources/ZTronLPBranchAndBound/Constants.swift`; tests are
  exempt as the existing tests are).
- Build what the rows say. Add nothing they do not ask for. **`Cuts.default.clique` is
  false, and a search without it must not change by one bit** (a test of yours says so on a
  few models with the other families on and off: same `primal`, `nodesProcessed`,
  `lpIterations`, same cut summary, with `deterministic: true`, numbers taken before
  step 1).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are
  `verification/lean/CliqueCuts.lean` (report: `S/lean/REPORT.md`, read it first) and
  `CliqueTable.lean`. What they settle for the code:
  - K1: a clique's cut is `Σ_plain x − Σ_complemented x ≤ 1 − (number complemented)`
    (`clique_iff_cut`; the row's three examples).
  - K2: a list of literals without repetition, pairwise adjacent in a VALID table, on
    BINARY columns (integer, bounds 0 and 1) gives a cut that holds at every mixed-integer
    feasible point (`growClique_cut_valid`); the greedy walk keeps the invariant in any
    order. The "not the complement of a member" test is not needed for validity (a clique
    with x and x̄ gives a fixing of the others, not a sum cut): the row has it, keep it.
  - K4: a clique contained in a row clique adds nothing where the row holds
    (`contained_adds_nothing`), for a clique without repetition.
  - K5: one wrong edge in the table cuts off a feasible point; three literals on columns
    that are not binary do too. So the table's literals must be on columns that are binary
    **in the problem the cut loop runs on** (see point 2 below).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPBranchAndBoundTests/CliqueCutFindingTests.swift`
  (suite `CliqueCutFindingTests`), its red output in `S/logs`, named in the report, no
  repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-23.md`, so a stop loses
  nothing. **Your final message is at most 60 lines**: open choices first, then per step one
  or two lines (clock, tests red/green, what was built), findings, names against before,
  what you did not check. Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

1. **Which problem, which indices (row 5).** Under `presolve: .reduce` the tree and the
   cut loop run on the reduced problem, and `pre.cliqueTable` is in reduced column
   indices: it fits as it is. Under the default `.boundsOnly` the presolve gives no table
   (`cliqueTable` is `nil` outside mode `.reduceMILP`): the loop builds one, once, by
   `addRows(of:)` on the problem it runs on. Say in the report which problem that is
   exactly (with or without cut rows already appended; a cut row is a valid inequality, so
   a clique read from one is valid, but "built once" should mean once per search, from the
   root's problem) and that no table is built or read when `options.clique` is false.
2. **Binary columns.** The table from `addRows(of:)` holds literals of columns that are
   binary in the problem scanned. A table handed in from the presolve was built on the
   reduced problem's columns as they were at the end of the presolve; the search may
   tighten bounds (a column fixed at a node): a cut that was valid stays valid (global
   validity), and a literal of a fixed column simply has value 0 or 1.
3. **Row 4's skip** needs "seen before" to be a property of the set of literals, not of
   the order found (sort the clique before comparing); "contained in a clique of origin
   `.row`" uses the table's origins as PRB-02 built them (read `CliqueTable.swift`).
4. **Row 4's `limit`** and the order of seeds decide which cuts are kept: by the order of
   row 1 (decreasing value, ties by (column, complemented)); deterministic, no dictionary
   iteration.
5. **Row 5**: the summary counts `.clique` like the other families; the pool, the
   selection, the rounds and the stalling rule are the loop's own: change none of them.
   `runCutLoop(… cliques: CliqueTable? = nil)`: a defaulted parameter at the end, so every
   caller compiles unchanged. The runner accepts the name `clique`; a test of the runner
   (`anUnknownNameIsAnErrorThatNamesIt`) uses `clique` today as its example of an UNKNOWN
   name: give that test another unknown name (its claim stays), and say so in the report.
6. The row's K5 example (row 4) is a maximisation given as ten rows over five binaries;
   the LP optimum 2.5 at the half point is the relaxation's (not proved in Lean: the test
   computes it with the package's simplex).

## Added when the brief was handed over (this holds where it differs from the text above)

- Groups PRB-01 and PRB-02 as built (reports:
  `/private/tmp/claude-501/s/642156962994/scratchpad/prb01/authors/report-01.md`,
  `/private/tmp/claude-501/s/642156962994/scratchpad/prb02/authors/report-02.md`, "Open
  choices" first in each): `public struct Literal: Sendable, Hashable` (`column: Int32`,
  `complemented: Bool`) in `Sources/ZTronLPCore/Model/PresolveRules+Probing.swift`;
  `public struct CliqueTable: Sendable` in `Sources/ZTronLPCore/Model/CliqueTable.swift`:
  `cliques: [[Literal]]` (each sorted, a literal once, at least two), `origins: [Origin]`
  by clique id (`.row`, `.probing`, `.merged`), `init()`, `add(_:origin:)`,
  `cliquesOf(_ literal:) -> [Int]` (a function, the ids ascending), `adjacent(_:_:)` (a
  literal and its complement are adjacent, a literal and itself are not),
  `addRows(of lp: CompiledLP)`, `add(edges:)`, `mergeEdges()`;
  `Presolve.cliqueTable: CliqueTable?` (present after a `.reduceMILP` run, in reduced
  column indices; `nil` in the other modes). The presolve's table is only there when the
  search runs with `presolve: .reduce` (the default is `.boundsOnly`), and it holds
  probing cliques only when the rules hold `.probing` (they do not by default).
- **What the table promises and what it does not** (so your separator is safe on any table
  a caller can make): `add` stores a clique that holds x and x̄ if a caller adds one (the
  presolve's own table never does); such a clique is valid but its sum cut is not the
  row's formula of K1 for a list without repetition of columns, so `growClique`'s "not the
  complement of a member" keeps your cliques free of it, and a table clique used for the
  "seen before / contained in a row clique" test may still hold one. `mergeEdges` removes
  contained cliques of EVERY origin, so after a merge a row's clique can be gone and the
  larger one that contains it can have origin `.merged`: "contained in a clique of origin
  `.row`" then no longer skips the row's own cut. That costs a cut that adds nothing
  (`CliqueCuts.lean` K4), never a wrong one: build the row's letter, and say in the report
  what you saw on your models.
- A cost you should know: the author's finding of PRB-02 (the table is quadratic in the
  cliques that share their lowest literal). `addRows(of:)` on the loop's problem is where
  the default search would pay it when `clique` is on: measure the time of building the
  table on your largest test model and say it; no repair.
- Known, failing on purpose, not to be reported again: the finding suites of earlier
  groups (`…FindingTests`), among them `CliqueTableFindingTests`, `ProbingFindingTests`,
  `ReviewPRB01FindingTests`, `ReviewMPR02…`, and in this target the cut lane's own.
- The runner (`PKG/Scripts/miplib/Sources/Runner/main.swift`) is the same as the
  repository's today; `S/base/Scripts/miplib` is a copy of it for reference. The test that
  uses `clique` as an unknown name is
  `Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift` (`anUnknownNameIsAnError…`).
- Another agent (a reviewer) builds a different copy of the package on this machine while
  you work: a build can be slower than usual; it does not count against a step's clock
  if you note it.
