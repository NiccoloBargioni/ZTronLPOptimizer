# Brief: group SPX-04 — Node hot start (steps SPX-04.1 to SPX-04.4)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

**This is a critical group: one step at a time, and you stop after each.** Build the step you
are told to build, snap it, and end with your report for that step. A reviewer on another
model then reads the step. You are resumed with its findings and the word to go on. Do not
start the next step on your own.

- **Lane:** `spx`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/spx`
  (a cold build of it may still be running when you start: `swift` then waits for it; two
  other agents build other copies at the same time, so a build can take a few minutes).
- **Design:** §5.11 of `SPECIFICATION-v0.2.md` (lines 1261–1274; the paragraph "Probes" is
  group SPX-05 and not yours).
- **Rows:** `grep -n "^| SPX-04" SPECIFICATION-v0.2.md`, with the group header two lines above.
  Yours are SPX-04.1, 04.2, 04.3 and 04.4 (04.5 is a test-only step for another agent).
- **Files (yours alone):**
  - `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`
  - `Sources/ZTronLPSimplex/SimplexEngine.swift`
  - `Tests/ZTronLPSimplexTests/HotStartTests.swift` (new; `@Suite struct HotStartTests`;
    the target is imported with `@testable import ZTronLPSimplex`)
  - a section of `Sources/ZTronLPSimplex/Constants.swift` (`enum SimplexConstants`), opened by
    `// MARK: - Node hot start (§5.11)`, only if you need a named constant
  - the findings suite, only if you find a defect (COMMON.md, "What is found on the way"):
    `Tests/ZTronLPSimplexTests/HotStartFindingTests.swift` (`@Suite struct HotStartFindingTests`;
    the step filter does not match it)
- **The filter:** `swift test --filter HotStartTests`. A change to the simplex target rebuilds
  every target above it: expect a minute or more per build, and count your 8 minutes on your
  own work, not on a build that waits for another agent's.
- **Snap after the step** (k = 1…4):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh spx SPX-04.k Sources/ZTronLPSimplex/SimplexEngine+Driver.swift Sources/ZTronLPSimplex/SimplexEngine.swift Tests/ZTronLPSimplexTests/HotStartTests.swift Sources/ZTronLPSimplex/Constants.swift '?Tests/ZTronLPSimplexTests/HotStartFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.k/`.

## Where the code is

- `SimplexEngine` (`Sources/ZTronLPSimplex/SimplexEngine.swift`): `head`, `pos`, `hasFactor`,
  `basisHash` and its tokens, `status`, `dse`, `applyBoundChanges`, the `package var` counters
  near the top (the form rows 2 and 5 mean by "package counters"), `refactorizations`.
- `prepare(_ warmStart:)` in `SimplexEngine+Driver.swift` (about line 406): the
  `.incremental(parent:changes:)` case is "the start preparation" of the rows. Today it runs
  `resetBoundsToProblem()`, `loadBasis(parent)`, `applyBoundChanges(changes)`; `loadBasis`
  already keeps the factorization when `basis.basic == head` (the same order), and otherwise
  rebuilds `head` and drops the factorization.
- Callers of `.incremental`: the node workers of `Simplex` as a `NodeLPStrategy`
  (`Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`) and the strong-branching probes
  (`TreeSearch.swift`). You change none of them.
- `Tests/ZTronLPSimplexTests/WarmStartTests.swift` shows how tests drive an engine by hand.
  `Tests/ZTronLPLivenessTests/L5LimitRetryTests.swift` is the test row 4 says must pass
  unchanged (`swift test --filter L5LimitRetryTests`).

## What each row must not break

- Row 2 changes no path: only the counters. Its test asserts that every incremental start is
  counted cold; row 3 then changes that test's expectation only where the row says so (state
  it in your report if a test of row 2 has to change in row 3, and why).
- Row 3: everything the engine recomputes after the hot path must be what a cold start would
  have computed for the same basis: x_B from the new bounds, the reduced costs, the dual
  start flags of `.incremental` (`dualStartPending = false`), perturbation and shift state
  left by the previous run (`restoreTrueData()` runs first: read what it restores and what it
  leaves), the taboo list, the pricing weights of the primal method. If a piece of state is
  kept from the previous run and you cannot say why that is right for the child, that is the
  kind of claim COMMON.md's Lean section is about: stop and report it.
- Determinism: `BranchAndBound(deterministic: true)` must stay byte-identical from run to run.
  A hot start may change pivot sequences against a cold start; it must not make a run depend
  on timing. Say in your report what you checked.
- The comparison of rows 3 and 4 ("same status, objective to 1e-9") is against the same child
  solved cold (a fresh engine, `.basis(parent)` then the bound change, or `.incremental` on an
  engine without the parent's factorization).

## The report for a step

As COMMON.md says, for the one step: seconds, snapped or not, the declarations as written, the
tests with red and green counts, anything beyond the row's letter. Add: every piece of engine
state the hot path keeps and every piece it recomputes, as a list (the reviewer checks it
against the code), and what you read in HiGHS, if anything (`highs/simplex/HEkk.cpp`,
`HEkkDual.cpp`: how a hot start keeps the factorization and the dual edge weights).
