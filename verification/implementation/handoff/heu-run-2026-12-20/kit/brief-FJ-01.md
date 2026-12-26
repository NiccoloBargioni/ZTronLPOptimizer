# Brief: group FJ-01 — Feasibility Jump: state and incremental activities (steps FJ-01.1 to FJ-01.5)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fj`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fj`
  (a cold build of it may still be running when you start: `swift` then waits for it).
- **Design:** §8.1 and §8.3 of `SPECIFICATION-v0.2.md` (lines 2597–2623 and 2806–2837).
- **Rows:** `grep -n "^| FJ-01" SPECIFICATION-v0.2.md` (the group header is two lines above
  the first). Build FJ-01.1, 01.2, 01.3, 01.4, 01.5, in that order, one at a time.
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` (new; the folder is new)
  - `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (new; `@Suite struct FeasibilityJumpTests`)
  - your section of `Sources/ZTronLPBranchAndBound/Constants.swift`, opened by
    `// MARK: - Feasibility Jump (§8.3)`
  - the findings suite, only if you find a defect (COMMON.md, "What is found on the way"):
    `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift`
    (`@Suite struct FeasibilityJumpFindingTests`; the step filter does not match it)
- **The filter:** `swift test --filter FeasibilityJumpTests`
- **Snap after each step** (k = 1…5):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FJ-01.k Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-01.k/`.

## What exists that you will call or imitate

- `CompiledLP` (`Sources/ZTronLPCore/Model/CompiledLP.swift`): the matrix `a` by columns
  (`colStart`, `rowIndex`, `values`), bounds `xl`, `xu`, row sides `rl`, `ru`, costs in
  minimization form, `integerColumns`, `n`, `m`, `nnz`. Look there for how a row-wise view
  (the transpose) is obtained before writing one.
- `Tolerances` (`Sources/ZTronLPCore`): `primalFeasibility` is the feasibility tolerance,
  `integrality` the integrality tolerance.
- `IncumbentRule.admits` (`Sources/ZTronLPBranchAndBound/IncumbentRule.swift`): what a point
  must pass in the end (FJ-04.3 calls it; nothing in FJ-01 does).
- The mixer row FJ-01.5 names is inside `roundingHeuristic`,
  `Sources/ZTronLPBranchAndBound/TreeSearch.swift` (about line 460). Leave that code as it is.
- Test models: `InstanceGenerator.randomMILP` and `SeededGenerator` in
  `Sources/ZTronLPTestSupport/Generators.swift`; `denseMIP` as other tests of the target use it
  (`Tests/ZTronLPBranchAndBoundTests/HeuristicIncumbentTests.swift`). The 20 random models of the
  rows should include integer and continuous columns, free and one-sided bounds, and ranged,
  one-sided and equality rows; a private generator in the test file may be needed for that.

## What later groups will do with this file (read their rows, build none of it)

FJ-02 (jump values from the rows' intervals and the weights), FJ-03 (scores, the sampled move,
weight bumps, `step()`), FJ-04 (`run(budget:gate:)`, `search(lp:seed:effort:gate:)`,
acceptance by `admits`), FPR-02.2 (a run started from a given assignment, `start:`). Lay the
state out so that those rows fit without reshaping it: arrays indexed by column and by row,
`work` counted in nonzeros visited, nothing that reads a clock.

The type is internal (`struct FeasibilityJump`), not public: no row asks for a public name.
