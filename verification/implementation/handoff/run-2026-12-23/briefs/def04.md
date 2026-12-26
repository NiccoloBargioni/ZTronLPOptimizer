# Brief: group DEF-04 (D4: the independent checker and the solution store), steps 1 to 10

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-author.md` first: it is
part of this brief.

- GROUP = `DEF-04`. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (the
  repository's state of today with group DEF-00 on top: `AuditOptions`, `DefenseEvent`,
  `SolveRecord.defenses`, `DefenseLog`, `SearchTree.recordDefense`; a warm debug build),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/def04`. Here `PKG/Scripts` is part
  of your tree too (it is the repository's `Scripts`), and **the kit tool for this group is**
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/snap_scripts.sh <S> <PKG> DEF-04.<k>`
  (it also takes the files under `PKG/Scripts`).
- Read: `R/SPECIFICATION-v0.2.md`: the rows under "##### DEF-04" (line 5613) with the
  group's note, design §13.4 and §13.0; the rows of BEN-01 (its step 6 holds the verdict
  rules that `verdict.py` takes over) and of DEF-00; the report of DEF-00's author
  `/private/tmp/claude-501/s/149215044765/scratchpad/def00/authors/report.md`;
  `PKG/Scripts/miplib/run-panel.py`, `compare.py`, `sweep.py`, `Sources/Runner/main.swift`
  as they are; how `MPSFormat` (`PKG/Sources/ZTronLPCore/IO/MPSFormat.swift`) documents the
  default bounds of a marker-integer column (row 3) — **read it for the documented
  behaviour only: the checker imports nothing from the package and shares no code with
  it** (that independence is the point of the group: do not port the package's parser).
- The corpus: `PKG/.corpora` is the lane's own folder: `collection.zip`, the `.solu` file and
  `miplib3` are links into the repository's (read-only for you); `panel/` and the store
  `solutions/` are real folders in the lane: what `run-panel.py` writes stays in the lane.
  **Never run a script of `R/Scripts` and never pass a path under R as an output.** The
  runner is its own package (`PKG/Scripts/miplib`, a release build: its first build takes
  long on the loaded machine; that time is not on a step's clock; say the seconds).
- Steps 1 to 5 are Python only (`python3 -I`; the standard library only; every number a
  `fractions.Fraction` from its text). The hand-written files of rows 1 to 5 go under
  `PKG/Scripts/miplib/selftest/`. Steps 6 to 8 are the runner and the panel scripts. Steps
  9 and 10 are the package: `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
  (**another lane edits this file now: keep your change to one contiguous block in the
  function that ends the search plus the counter's declaration, and list the line ranges
  in the report**), `Sources/ZTronLPOptimizer/Portfolio.swift`,
  `Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift` (new, suite `FinalCheckTests`),
  and for row 10 a new file `Tests/ZTronLPOptimizerTests/PortfolioFinalCheckTests.swift`
  (list as an open choice).
- The note of the group: `sweep.py` (BEN-03) landed first, so your step 7 makes the one-line
  change that lets it take its verdicts through `verdict.py`; `test_watchdog.py` and
  `runner-findings-selftest.sh` must still pass (run them before step 1 and after step 8).
- Each "Done when" is a command with a stated output: run exactly it (from `PKG`), keep its
  output in `S/logs/DEF-04.<k>-green.log`; red first: the same command before the code
  (`-red.log`). Where a row's command needs an instance (`gt2`, `22433`): they are in the
  panels' files; if one is not in this corpus, say so and use the nearest the panel
  offers, as an open choice.
- Whole test targets before step 9 and after step 10: `--filter ZTronLPBranchAndBoundTests`
  and `--filter ZTronLPOptimizerTests`. **The final check must not refuse a healthy answer**
  (the owner's rule): row 9's tolerance (1e-9 relative for the recomputed objective; the
  incumbent rule on the problem as given) is what the row says; measure on the 50 small
  MILPs of the row and on every model of the two whole targets how far the largest honest
  difference is from the limit, and report it; an existing test whose answer the new check
  turns into a failure is a finding to report first (do not edit that test).
- Each of steps 1 to 9 is reviewed alone afterwards from its kit, and the group by a fresh
  reviewer.
- Finding file, if needed: `Tests/ZTronLPBranchAndBoundTests/FinalCheckFindingTests.swift`
  (Swift) or a line in the report with the command that shows it (scripts).
