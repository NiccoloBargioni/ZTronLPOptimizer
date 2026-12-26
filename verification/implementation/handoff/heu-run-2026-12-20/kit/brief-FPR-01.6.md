# Brief: step FPR-01.6 — a test-only step (group FPR-01, fix and propagate)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fpr`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fpr`
  (built; the group's steps FPR-01.1 to FPR-01.5 are in it, green).
- **The row:** `grep -n "^| FPR-01.6" SPECIFICATION-v0.2.md`. Design: §8.4 (lines 2839–2862).
- **You add one test and nothing else:** `divesAreDeterministic`, in
  `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (the suite
  `FixPropagateRepairTests` exists; append to it, reuse its private helpers `Row`,
  `model(rows:cost:lower:upper:integer:)`, `coveringModel(seed:)`,
  `integerColumnsAreInside(_:of:)`). **You do not change
  `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift`** except for the one
  temporary change of the red run below, put back at once.
- **What the test asks (the row):** on 30 models the same (strategy, attempt, seed) gives the
  same assignment bit for bit (compare `bitPattern`s, both `assignment` and `repairMode`,
  two separate values of `FixPropagateRepair` built from the same problem); a work limit of
  1 still returns a complete assignment (every entry finite, every integer column integral
  and inside the problem's bounds as `integerColumnsAreInside` reads them). Use models of
  more than one kind (the covering models, and models with equality and knapsack rows and a
  few continuous columns, so that both attempts and all three strategies do different
  things): a test on models where every dive is the same dive proves little. Say in the
  test's comment what the 30 are.
- **What the previous author left for you** (its report): `FixPropagateRepair` is immutable
  after `init` and `dive(strategy:attempt:seed:workLimit:)` is a pure function of its
  arguments; `repairMode` has three causes (a double failure, the work limit, a root
  propagation that is not `.consistent`); with a work limit of 1 the root propagation ends
  `.limit`, every integer column gets its preferred bound and `repairMode` is true; attempt 1
  can repeat attempt 0 when a strategy's keys are all distinct; `seed` is not read at
  attempt 0; continuous entries hold the working lower bound (else upper, else 0).
- **The red run of a test-only step:** show that the test can fail. Make one temporary change
  in the source in your copy (for example let the tie-break read something that differs
  between two values, or leave one integer entry unset under a limit of 1), run the filter,
  keep the output as `red.log`, then put the source back and check it:
  `cmp Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FPR-01.5/files/Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift`
  must print nothing. Say in your report which change it was and how many issues it gave.
- **The filter:** `swift test --filter FixPropagateRepairTests` (6 tests must pass at the end).
- **Snap:**
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fpr FPR-01.6 Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift'`
  Logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FPR-01.6/`.
- The findings suite, if you find a defect: `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift`
  (it exists, with one test of the previous author; add yours below it).

Your final message is the report COMMON.md describes, for this one step.
