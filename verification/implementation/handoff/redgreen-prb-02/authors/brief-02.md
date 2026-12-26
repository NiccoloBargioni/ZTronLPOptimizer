# Brief: group PRB-02 (the clique table), steps 1 to 5

You build five steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort;
step 6 is a test-only step for another author: do not write it). The owner is away and has
said to go on without asking: **do not stop to ask.** Where a row's letter does not hold on
the code, take the reading nearest to the row that is safe (never a wrong answer, never a
healthy case refused), build it, and put it first in your report as an open choice with the
other reading named. Stop only where every reading would build on an unproved mathematical
claim, or where a step is not green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/prb02`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, group PRB-01 (probing) in; built in debug).
  `S/base` is the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §7.9; the rows in §12 under "##### PRB-02";
  `verification/implementation/NOTES.md`, the last sections, for what probing built and
  decided). No git command that changes anything. No downloads. Do not call `lean`, `lake`
  or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh PRB-02.k`. Finish a
  step before you start the next; do not go back into an earlier step's code after its kit
  except to build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/PRB-02.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPCoreTests/CliqueTableTests.swift` (suite
  `CliqueTableTests`). Commands: `cd PKG && swift test --filter ZTronLPCoreTests.CliqueTableTests`;
  at each kit that filter passes in full. After step 5 also run
  `--filter ZTronLPCoreTests.ProbingTests` and `--filter ZTronLPCoreTests.PresolveMILPTests`
  (they pass as before), then the whole Core target (`--filter ZTronLPCoreTests`, log
  `S/logs/core-after-02.5.log`), comparing failing names with before:
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` against
  `S/logs/core-names-before.txt` (make that file from a run before step 1; the names in it
  fail on purpose: findings kept red). `swift build --build-tests` once after step 5.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a tuning constant (`mergeLimit` = 32) may stand only in a file named
  `Constants.swift` (`Sources/ZTronLPCore/Constants.swift`; tests are exempt).
- Build what the rows say. Add nothing they do not ask for. **A presolve run in a mode
  other than `.reduceMILP` has `cliqueTable == nil` and is otherwise unchanged by one bit;
  a `.reduceMILP` run is unchanged in everything but the new property** (a test of yours
  compares the rest of the result on a few models before and after).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are
  `verification/lean/CliqueTable.lean` (in the repository; its report is
  `S/lean/REPORT.md`: read it first). What it settles for the code:
  - C1: a row with entries +1 on Pos and −1 on Neg over columns with bounds 0 and 1 is a
    clique on its ≤ side when `ru + |Neg| = 1` (Neg complemented), on its ≥ side when
    `|Pos| − rl = 1` (Pos complemented). The count test is unsound for a coefficient that is
    not ±1 (`sign_test_unsound_minus_two`, `sign_test_unsound_half`): **test the entries for
    being exactly +1 or −1**, and the columns for being binary (integer, working bounds
    exactly 0 and 1): a column wider than 0 to 1 breaks it (`wide_neg_not_exclusive`,
    `continuous_pos_not_exclusive`), and a fractional column breaks the merge (C2 (a)).
  - C2: literals of 0/1 value that are pairwise exclusive are a clique, **for a list
    without repetition** (`repeated_literal_counterexample`): a stored clique holds each
    literal once; `add` must remove a repeated literal or refuse the clique (say which; a
    clique that holds both x and x̄ is valid and fixes its other literals at 0: the row's
    `add` does not exclude it; say what you do with it).
  - C3: `adjacent(a, a)` is false; `adjacent(a, ā)` is true.
  - C4: a clique contained in another, **different** one can be removed without losing an
    adjacency (`share_without_contained`; with C = D it is false:
    `share_lost_when_C_is_D`): the removal must never remove the last copy.
  - C5: a clique valid for the problem as given is valid in reduced column indices when
    its columns survive; an edge with a literal on a removed column is dropped
    (`removed_edge_example`: nothing false is claimed by dropping it).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPCoreTests/CliqueTableFindingTests.swift` (suite
  `CliqueTableFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-02.md`, so a stop loses
  nothing. **Your final message is at most 60 lines**: open choices first, then per step one
  or two lines (clock, tests red/green, what was built), findings, names against before,
  what you did not check. Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

1. `Literal` exists already (group PRB-01): find it, do not declare it again. "Lowest
   literal index first" (row 4) needs one total order on literals: (column, complemented)
   with the plain literal before the complemented one, the same order the sorted cliques
   use; say it in a doc comment.
2. Row 3's `addRows(of lp:)` reads a `CompiledLP`: rows over binary columns only (every
   entry of the row), entries exactly ±1, at least two entries; an equality row can give a
   clique from each side (`x + y = 1` gives {x, y} and {x̄, ȳ}); a row side that is
   infinite gives none from that side. The count test is on doubles that are whole
   numbers: compare exactly.
3. Row 4's `mergeEdges()`: "grows each such clique by literals adjacent to all its members,
   lowest literal index first, at most `mergeLimit` = 32 tried". The result must not depend
   on the order in which edges were added (the row's test says so for a triangle and a
   path): make the order of work a function of the sorted table, not of insertion. The
   candidates are literals of the table; a literal is never added to a clique that holds
   it or (your choice, said in the report) its complement.
4. Row 5: the probing edges are in the index space group PRB-01 stores them in (read
   `PresolveWorkspace.probingEdges` and PRB-01's notes); translate to reduced column
   indices with the result's column map; drop an edge with a literal on a removed column,
   and (soundness, C1/C2) an edge with a literal whose column is not binary in the reduced
   problem. `Presolve.cliqueTable` is `nil` in the other modes, and present (possibly
   empty) after a `.reduceMILP` run, with or without `.probing` in the rules.
5. Determinism: no dictionary iteration decides an order; sorted arrays throughout.

## Added when the brief was handed over

- Group PRB-01 as built (its report: `/private/tmp/claude-501/s/642156962994/scratchpad/prb01/authors/report-01.md`,
  "Open choices" first): `public struct Literal: Sendable, Hashable` with `var column: Int32`,
  `var complemented: Bool` and a public init, in
  `Sources/ZTronLPCore/Model/PresolveRules+Probing.swift`; `Rules.probing = 1 << 16`;
  `PresolveWorkspace.probingEdges: [(Literal, Literal)]` (internal), **in the workspace's
  column indices** (the problem as given), filled by `probeAll()`, which mode `.reduceMILP`
  runs after the pass loop when the rules hold `.probing`, followed by one more pass.
  **`Presolve` (the result) does not carry the edges**: row 5 builds the table where the
  workspace still has them (`assemble()` in `PresolveWorkspace.swift` is where `reduced`,
  `columnOrigin` and `rowOrigin` are made; `columnOrigin[k]` is the original index of
  reduced column k) and stores it in the result as `public let cliqueTable: CliqueTable?`.
  The same implication found from both of its columns is in `probingEdges` twice, as two
  edges: the table stores a clique once.
- An edge was valid when it was found, on a column pair that was binary then; the pass
  after probing can fix or remove either column. Row 5 says to drop an edge on a removed
  column; also drop one whose column is no longer binary in the reduced problem.
- `Statistics.counts` grows at the first firing of a rule's bit (PRB-01's choice 10): do
  not add a statistic.
- Known, not to be reported again: `Tests/ZTronLPCoreTests/ProbingFindingTests.swift` (one
  test red on purpose).
