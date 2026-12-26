# Brief: group PRB-01 (probing on binary columns), steps 1 to 6

You build six steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at high effort;
step 7 is a test-only step for another author: do not write it). The owner is away and has
said to go on without asking: **do not stop to ask.** Where a row's letter does not hold on
the code, take the reading nearest to the row that is safe (never a wrong answer, never a
healthy case refused), build it, and put it first in your report as an open choice with the
other reading named. Stop only where every reading would build on an unproved mathematical
claim, or where a step is not green at its hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/prb01`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, groups MPR-01 and MPR-02 in; built in debug).
  `S/base` is the copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §7.9; the rows in §12 under "##### PRB-01";
  `verification/implementation/NOTES.md`, sections "The trail and undo (PRP-02.1 to
  PRP-02.4)" (how to call mark and undo: read it before step 2), "Mode `.reduceMILP`" and
  "The repair of PRE-22's review"). No git command that changes anything. No downloads. Do
  not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh PRB-01.k`. Finish a
  step before you start the next; do not go back into an earlier step's code after its kit
  except to build the next step on it.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock; a build that other
  work on the machine slows down counts: plan small steps). If a step is not green at 8
  minutes: stop, make no kit for it, report. Note the clock at each step's start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/PRB-01.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The new suite is `Tests/ZTronLPCoreTests/ProbingTests.swift` (suite `ProbingTests`).
  Commands: `cd PKG && swift test --filter ZTronLPCoreTests.ProbingTests`; at each kit that
  filter passes in full. After steps 1 and 6 also run
  `swift test --filter ZTronLPCoreTests.PresolveMILPTests` and
  `--filter ZTronLPCoreTests.PresolveTests` (they must pass as before: 86 tests and the
  second's count before you start; `theRuleSetsAreConsistent` passes unchanged), and after
  step 6 the whole Core target (`--filter ZTronLPCoreTests`, log
  `S/logs/core-after-01.6.log`), comparing failing names with before:
  `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>` against
  `S/logs/core-names-before.txt` (make that file from a run before step 1; the names in it
  fail on purpose: findings kept red). `swift build --build-tests` once after step 1.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal like `1e-9` or `50` as a tuning constant may stand only in a
  file named `Constants.swift` (`probingWorkFactor` goes into
  `Sources/ZTronLPCore/Constants.swift`; tests are exempt as the existing tests are).
- Build what the rows say. Add nothing they do not ask for (no new option beyond the
  row's, no switch, no statistic beyond `fired(.probing)`). **A run without `.probing` in
  its rules must not change by one bit**, in every mode (a test of yours says so on a few
  models, comparing the whole `Presolve` result of `Rules.milp` before and after the group;
  `.probing` is in neither `.all` nor `.milp`).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are
  `verification/lean/Probing.lean` (in the repository; its report is
  `S/lean/REPORT.md`: read it first, it says what holds, what was refuted and where the
  claims stop): H2 both probes infeasible, H3 one infeasible, H4 the hull, H5 implications
  are edges, H6 the chain; they are about mixed-integer feasible points in exact
  arithmetic, on a column that is integer with bounds exactly 0 and 1.
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPCoreTests/ProbingFindingTests.swift` (suite
  `ProbingFindingTests`), its red output in `S/logs`, named in the report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-01.md`, so a stop loses
  nothing. **Your final message is at most 60 lines**: open choices first, then per step one
  or two lines (clock, tests red/green, what was built), findings, names against before,
  what you did not check. Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

Files the rows name: `Sources/ZTronLPCore/Model/PresolveRules+Probing.swift` (new),
`Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/ProbingTests.swift`
(new); `PresolveWorkspace.swift` for the workspace's `probingEdges` and the call after the
pass loop.

1. **Which problem the propagator stands on (steps 2 to 6).** `LinearPropagator(_ lp:)` is
   built on a `CompiledLP`. In mode `.reduceMILP` the working problem is NOT the problem as
   given: rows and columns have been removed, columns merged (P8), costs and sides changed
   (P5, P6). Group MPR-01 measured this on M1's `.row` reading: a propagator over the
   problem as given counts a merged column twice and loses the optimum (§13.17 item 58
   (a)). So `probeAll()` must stand on the working problem after the pass loop (its active
   rows and columns, working bounds and sides, working entries), with a map back to the
   workspace's column indices. How you get that problem is yours to choose (the
   workspace's own assembling of the reduced problem is the obvious source); say in the
   report what you chose, and write a test with a model on which P8 or P6 fires before
   probing and the propagator over the given problem would conclude something false.
   Steps 2 to 5 are functions on a `LinearPropagator` and can be tested on one built
   directly on a small `CompiledLP`.
2. **Edges are in the workspace's column indices** (the given problem's): PRB-02.5 will
   translate them to reduced indices and drop an edge on a removed column.
3. **"Binary"** is: active, integer, working bounds exactly 0 and 1 (in the propagator at
   the time of the probe: a column a conclusion has fixed is no longer probed, and no edge
   is made to a column that was already fixed before the probe; H5 needs the partner's
   bounds 0 and 1, and the clique table (PRB-02) holds literals of binary columns only, so
   an integer partner with other bounds or a continuous one gives no edge).
4. **Before the first mark, propagate the base to `.consistent`** (NOTES, "How to call it",
   point 1). If that propagation ends `.limit`: no probing at all (nothing is concluded,
   the run goes on as without the rule). If it ends `.infeasible`: read what M1's `.row`
   reading does today when its propagator answers `.infeasible`
   (`PresolveRules+MILP.swift`) and do the same; say which in the report. Whether the
   bounds that this base propagation tightens (beyond what the pass loop's M1 found) are
   written back to the workspace is an open choice: the nearest reading to the rows is that
   probing writes back what probing concluded (fixings, hulls) and what follows from it by
   propagation; if writing back everything is simpler and is counted honestly in
   `boundsTightened`, say so as an open choice.
5. **`conclude` when one probe is infeasible** (row 3): `fix` at the other value, then
   `propagate`. If that propagation is `.infeasible`, both values are infeasible: the
   presolve ends `.infeasible`, naming the column. If it ends `.limit`, stop probing (the
   base is no longer consistent: no mark may be taken on it for a probe); what was
   concluded so far stays. A probe that ended `.limit` concludes nothing by itself (rows 2
   and 4); with one probe `.infeasible` and the other `.limit`, row 3 still fixes (H3 asks
   nothing of the other probe).
6. **The hull (row 4)** for a column whose bounds changed in both probes, the probed column
   itself excepted; through the propagator's `accepted(new:old:range:integer:lowerSide:)`
   and `setBounds`, then `propagate` (same three outcomes as in point 5). A column changed
   in one probe only keeps its bounds (the hull with the base bound is the base bound).
7. **Work (row 6):** `probeAll()` stops when the propagator's `work`, counted from the
   start of `probeAll()`, passes `probingWorkFactor` × nnz of the problem it stands on; the
   per-probe `workLimit` is what is left. With the factor 0 no probe runs, and the reduced
   problem equals the one without the rule (row 6's second test: compare the whole result).
   For the test the factor must be reachable: the row gives no option for it and you add
   none to the public interface; an internal knob on the workspace that tests set through
   `@testable import` is the nearest reading (say so as an open choice).
8. **What probing writes into the workspace, and the postsolve.** A fixing and a hull are
   bound changes (like M1: no step; the pass after probing removes a fixed column with the
   fixed-column rule's own step, at a whole value: `leavingValue(column:_:)`). Count each
   replaced bound in `boundsTightened` as M1 does, and `fired(.probing)` once per
   conclusion (a fixing, a hull side, an edge: say which you count). Mode `.reduceMILP`
   only: in `.boundsOnly` and `.full` the bit does nothing (say so in the doc comment; a
   test). `hasDualPostsolve` is false in the mode already.
9. **Infeasibility is the propagator's judgement** (bounds crossing by more than the
   tolerance, a row's activity beyond its side by more than its allowance). Known and not
   to be reported again: a crossing inside the tolerance is settled by moving a column out
   of its box by up to the tolerance, and a large coefficient elsewhere turns that into a
   lost point (§13.17 items 57 (f) and 58 (g); `Probing.lean` H7 (d) says in arithmetic
   what it costs). Probing inherits it. **Write one test** in `ProbingFindingTests` or
   `ProbingTests`, whichever its result says, that runs the model of item 58 (g)
   (`Tests/ZTronLPBranchAndBoundTests/ReviewMPR01SearchFindingTests.swift`,
   `ReviewMPR01Models.crossingSettledByM1`, with a binary column added that the rows tie
   to x0 so that a probe meets the crossing) through `.reduceMILP` with and without
   `.probing`, and says what each expanded optimum is.
10. **Determinism:** the order of row 1 (longest column first, ties to the lower index; the
    length is the count of active entries of the working problem), one propagator, no
    dictionary iteration, no clock.
11. Row 1's `Literal` is `public struct Literal: Sendable, Hashable` with
    `column: Int32`, `complemented: Bool`, in Core (its own small file or the rule's file:
    PRB-02's `CliqueTable.swift` will use it).

## Added when the brief was handed over

- `verification/lean/Probing.lean` is in the repository (compiled, committed cf133cf8); its
  report is `S/lean/REPORT.md`. **H4 was refuted as worded**: replacing a column's bound by
  the hull keeps the points only where the hull is no looser than the bound in place
  (`hull_loosening_counterexample`; `hull_upper_keeps`, `hull_lower_keeps` carry that
  condition). So row 4's "when that is tighter" is a condition of soundness, not of
  economy: a side is replaced only where the hull is strictly tighter than the working
  bound, one side at a time (`accepted` returning a value is that test; never write a hull
  side that `accepted` refused).
- H5 does not use the partner's integrality, only its bounds 0 and 1; the table still
  takes binary partners only (point 3).
- H7 (b), (c): a continuous column and an integer column with bounds other than 0 and 1
  must not be probed (point 3's "binary" is a condition of soundness).
- Six reviewers of the group before may still be building on this machine when you start:
  a build can take several minutes. Read and plan first; start a step's clock only with
  its first written file.
