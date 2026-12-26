# Brief: group DEF-00 (the audit switch and the defense record), steps 1 to 6

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-author.md` first: it is
part of this brief.

- GROUP = `DEF-00`. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (a warm
  debug build of an older state: the first build recompiles much),
  S = `/private/tmp/claude-501/s/149215044765/scratchpad/def00`.
- Read: `R/SPECIFICATION-v0.2.md`: the rows under "##### DEF-00" (line 5558) with the
  group's note (the thirteen kinds), design §13.0; then the rows of DEF-01 and DEF-04
  right after, so that you see who reads your types next (do not build them).
- Files: the rows': `Sources/ZTronLPCore/Solve/Strategy.swift`, `Analysis.swift`,
  `DefenseLog.swift` (new), `Sources/ZTronLPSimplex/Simplex.swift`,
  `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPCoreTests/DefenseRecordTests.swift`
  (new, suite `DefenseRecordTests`). Rows 5 and 6 name tests in two other test targets: a
  new file in each (`Tests/ZTronLPSimplexTests/DefenseRecordSimplexTests.swift`,
  `Tests/ZTronLPBranchAndBoundTests/DefenseRecordSearchTests.swift`; list this as an open
  choice). **`SearchTree.swift` is being edited by another lane too: keep your change
  there to one contiguous block (the new member and method) plus the lines of
  `finished(…)` you must touch, and list the line ranges in the report.** Row 5 names
  `SimplexEngine.defenseLog` and `SimplexEngine.faults.plantedDefense`: the engine's files
  (`Sources/ZTronLPSimplex/SimplexEngine*.swift`) are another lane's too: add only the
  stored property and the hook, in one block, and list the lines.
- Commands: `cd PKG && swift test --filter ZTronLPCoreTests.DefenseRecordTests` (step 5:
  `ZTronLPSimplexTests.DefenseRecordSimplexTests`; step 6:
  `ZTronLPBranchAndBoundTests.DefenseRecordSearchTests`); at each kit the step's filter
  passes in full. Row 6 also asks that `Scripts/lint.sh` passes: run
  `cd PKG && zsh Scripts/lint.sh` if the script is in PKG, else
  `R/Scripts/lint.sh` is not to be run (it reads the repository): say which you did.
- Whole targets before step 1 and after step 6: `--filter ZTronLPCoreTests`, `--filter
  ZTronLPSimplexTests`, `--filter ZTronLPBranchAndBoundTests`.
- Nothing here changes a solve: `defenses` is empty and no warning is added unless an event
  is recorded; "every existing call site compiles unchanged" (row 3) means exactly that:
  no edit to any other call site.
- Finding file, if needed: `Tests/ZTronLPCoreTests/DefenseRecordFindingTests.swift`.
