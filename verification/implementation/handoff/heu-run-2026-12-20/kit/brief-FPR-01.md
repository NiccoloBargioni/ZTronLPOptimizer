# Brief: group FPR-01 — Fix and propagate: orders and the dive (steps FPR-01.1 to FPR-01.5)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fpr`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fpr`
  (a cold build of it may still be running when you start: `swift` then waits for it; another
  agent is building in a different copy at the same time, so a build can take a few minutes).
- **Design:** §8.1 and §8.4 of `SPECIFICATION-v0.2.md` (lines 2597–2623 and 2839–2862), and
  of §8.2 only what a caller of the propagator relies on.
- **Rows:** `grep -n "^| FPR-01" SPECIFICATION-v0.2.md`, with the group header and its *Note*
  just above. Build FPR-01.1, 01.2, 01.3, 01.4, 01.5, in that order, one at a time.
  **Do not build FPR-01.6** (a test-only step for another agent) or anything of FPR-02.
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift` (new; the folder is new)
  - `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (new; `@Suite struct FixPropagateRepairTests`)
  - your section of `Sources/ZTronLPBranchAndBound/Constants.swift`, opened by
    `// MARK: - Fix, propagate, repair (§8.4)`, if you need a named constant
  - the findings suite, only if you find a defect (COMMON.md, "What is found on the way"):
    `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift`
    (`@Suite struct FixPropagateRepairFindingTests`; the step filter does not match it)
- **The filter:** `swift test --filter FixPropagateRepairTests`
- **Snap after each step** (k = 1…5):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fpr FPR-01.k Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FPR-01.k/`.

## The propagator you call (read before step 4)

`LinearPropagator` in `Sources/ZTronLPCore/Model/Propagation.swift`: `init(_ lp:tolerances:)`,
`propagate(workLimit:) -> Result` (`.consistent`, `.infeasible(row:)`, `.limit`),
`fix(column:value:)`, `setBounds(column:lower:upper:)`, `lower`, `upper`, `work`,
`mutating mark() -> Int`, `mutating undo(to:)`; `CompiledLP.lockCounts()`. What a caller can
rely on, and how the trail is to be called, is written up in the checkout's notes (read only):
`/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/NOTES.md`, lines 6691–6730
("The propagator") and 7478–7545 ("The trail and undo"). The points that bind you:

1. **Propagate to `.consistent` before the first `mark()` of a dive.** A mark taken with rows
   queued has them queued again by every `undo(to:)` to it, ahead of the next probe.
2. **Hand `undo(to:)` only a value that `mark()` returned, and not a spent one.** The code does
   not check it (an open finding; not yours to repair).
3. An integer column's working bounds are integers as the incumbent rule reads them, which can
   differ from `lp.xl` / `lp.xu` (2.9999995 is read as 3). "Inside its bounds" in the rows'
   tests means the bounds of the problem as `IncumbentRule.admits` would accept them; fix a
   column at the propagator's working bound.
4. `.limit` and `.consistent` say nothing about feasibility; `.infeasible` is sound.
5. The work limit of row 4 (100·nnz over the whole dive) is counted on the propagator's `work`.

## Shape

An internal type of your choosing (`struct FixPropagateRepair` holding the problem, its lock
counts and a propagator, with `preferredDown`, `order` and `dive` as the rows name them);
`FixPropagateRepair.run(lp:seed:effort:context:gate:)` of FPR-02.4 will be added to it later,
so read the rows of FPR-02 for what they will call, and build none of it. Nothing public.
`repairMode` and the "complete assignment" of rows 4 and 5: every integer column has a value
(continuous columns are completed later, by an LP, in FPR-02.1); say in the doc comment what
the continuous entries of `assignment` hold.

The set-covering models of row 4 and the double-failure model of row 5 are built by private
generators in the test file. Rows that say "N models (debug M)": read N in a release build and
M in a debug build (`#if DEBUG`), as other tests of the package do.
