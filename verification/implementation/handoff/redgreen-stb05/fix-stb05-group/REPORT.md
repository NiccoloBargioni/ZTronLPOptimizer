*Saved by the orchestrating session from the fix agent's final message.*

---

## Fix cycle of the STB-05 group's closing review: done

**No code line changed.** `sources.patch` adds 22 doc-comment lines to `SimplexEngine+Dual.swift` and nothing else. All new behaviour checks are tests.

**Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05-group/`
- `tests.patch`, `sources.patch`, `mutants.tsv`, `lean/`, `records/` (measurements are in `records/measurements.txt`).
- Both patches dry-run clean in the checkout.
- `tests.patch` alone builds on base (exit 0).
- **The checkout moved under me three times.** STB-06's `.automatic` landed, then the STB-07 bound shifting, which is now wired into the primal method. Each time I re-synced, rebased and re-applied. The final cut was made at 06:52 with no drift left.

### Findings

| # | What I did | Result | Mutant |
|---|---|---|---|
| 1 | Added `theFallbackSolvesIsraelFromWherePhaseOneStopped`: `.off`, cap 5,000, hook 1 and hook 316. Beyond the reviewer's test, I also assert `iterations == hook + the hook-0 run`. | Green: 229 and 544 iterations, one install. | R0 (restart dropped) kills it at both hooks. At hook 1 the run ends at the cap (5,000). At hook 316 it ends optimal after 4,994, so only my added equality catches it there; the reviewer's model said that run never ends. |
| 2 | Added `.always` to `phaseOneEndsOnIsrael` and `israelFallsBackAtTheBudgetFromItsStart`. Wrote the stall's cause into the israel test's doc, labelled as measured by the reviewer's model, not by the engine. Added `demonstration_israelsSubproblemIsAtMinusOneAtPivots100And300`. | Green. Under `.always` the fallback alone takes 223 and the budget run 539 = 316 + 223; the box run is perturbed at its start. `.automatic` gives the same numbers. The equality assertion holds unchanged. On the engine the subproblem starts at −3,593 and is −1 (within 1e-9) at pivots 100 and 300. | — |
| 3 | Added `aNodeThatEntersPhaseOneKeepsItsBounds`. | Green: optimal at (1.25, 0.25), objective −0.75, 1 phase-1 iteration, no install, y in [0.25, 3]. | N0 (`removePhaseOneBounds` puts back the problem's bounds) is killed **only** by this test; it ends at (1, 0), −1, y in [0, ∞). The branch-and-bound target is unchanged under it. |
| 4 | Added `noNodeLPSolvedAsBranchAndBoundSolvesItEntersPhaseOne`: iteration limit max(1,000, 10(m+n)), cutoff = incumbent − the default gap's slack. Corrected the doc sentence in `DualPhaseOneTests`. | 2,214 node LPs: 0 enter phase 1, 0 have phase-1 iterations, 0 installs. 186 stopped at the cutoff, 0 at the limit, 56 incumbents. No witness. | — |
| 5 | Added `theFallbackMovesOnlyWhatIsDualInfeasible` on israel with the budget. The test rebuilds the fallback from the engine's pieces and checks it against the real run. | Green: 24 nonbasics moved, 24 dual infeasible, 24 both. The rebuilt run then equals the engine's own start: 544 iterations, same basis, same values. | R0 kills it. |
| 6 | Ran the mutants first, then added `phaseTwoRunsUnderTheRunsCap` (15 family LPs, plus the unbounded LP that is handed to the primal method). | Before the new test both mutants died only by accident: the kills depend on the budget being m+n. M6a (phase 2 under phase 1's limit) died in `aDualDegenerateStallIsPerturbed` and a demonstration's control. M6b (the primal hand-over under that limit) died in 7 `UnboundedClaimTests`. With the budget factor at 10, M6b survived every test, and M6a died only in `demonstration_aPhaseOneThatNeedsExactlyItsBudgetFallsBack`. | The new test kills M6a (15 issues) and M6b (1 issue). |
| 7 | Rewrote the comment near line 688 of `DualPhaseOneTests`. Added `demonstration_thePrimalMethodAloneShowsPhaseOneIterationsAndNoInstall`. | Green: run by the primal method alone, both models answer `.unbounded` with phase-1 iterations and no install — the same two numbers. | — |
| 8 | Added a paragraph to the `phaseOneBudgetFactor` doc on which fires first. Added `demonstration_onIsraelTheStallPerturbationComesAfterPivot1100` and `demonstration_theFirstStallRuleOfTheDualLoopSeesNoGrowthFromItsStart`. | With m + n under 1,000 the budget always ends phase 1 first. Above 1,000 the stall perturbation comes first if the subproblem goes 1,000 pivots without growth. On israel the subproblem is not perturbed after 1,099 pivots and is after 1,100. With the hook at 1,000 or 1,100 the run falls back; at 1,400, phase 1 ends on its own after 1,325. | — |

### Files changed
- `Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift`: 9 new tests, `.always` added to two tests, israel docs.
- `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`: two doc comments only.
- `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`: the budget-factor doc only.

### Runs (`swift test --filter …`)
- **Baseline, first tree:** simplex 339 tests, 110 issues (89 known), failing suites `LargeTermRowFindingTests` and `CheckedDualBoundFindingTests`. Branch and bound 234 tests, 29 issues (28 known), failing suite `RootPointLengthFindingTests`.
- **Baseline after STB-06 landed:** simplex 373 tests, 114 issues (89 known), plus `StartPerturbationFindingTests`. Branch and bound unchanged.
- **With the kit on that tree:**
  - the three phase-1 suites: 79 of 79 pass;
  - simplex: 382 tests, 114 issues (89 known), the same suites as its baseline;
  - branch and bound: 234 tests, 29 issues (28 known), the same as its baseline;
  - `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0, no warnings.
- **Live tree with bound shifting:**
  - the three phase-1 suites: 79 of 79 pass;
  - simplex: 409 tests, 116 issues (89 known); only finding suites fail (`LargeTermRow`, `BoundShiftFinding`, `StartPerturbationFinding`, `CheckedDualBoundFinding`). I did not take a baseline of this tree.
- **Mutants:** all re-run on the STB-06 tree with the same results. Every mutated file was restored byte for byte (sha256 SAME in every record).

### Lean
`lean/NodeKeepsItsBounds.lean` compiles clean (exit 0) with only the axioms propext, Classical.choice and Quot.sound. It proves the finding-3 test's numbers:
- `node_optimum`: −3/4 at (5/4, 1/4);
- `root_optimum`: −1 at (1, 0);
- `root_point_is_not_a_node_point`.

### What a healthy case pays
Nothing: no code changed.

### Beyond the brief
- **A defect in `runDual`'s first stall rule, with no red test yet.** The rule starts its growth reference at −∞, so `progress > −∞ + 1e-9(1 + ∞)` compares with NaN and is always false. The rule therefore never sees growth: it fires 1,000 pivots after the call whenever more than 0.3 of the basic variables sit on a bound, even on a run that is still improving. The primal method has the same pattern (reference +∞, Primal ~line 801).
  - Not repaired: that is the body of `runDual`.
  - Only the arithmetic demonstration exists (green).
  - I looked for an engine witness on netlib's 13 models, with and without scaling, and found none. The only dual run that reaches 1,000 pivots is israel's, and its degeneracy at 1,000 is 0.069.
  - The owner's rule wants a red test. That needs a constructed long, degenerate, still-improving dual run; I can build it if asked.
- I strengthened the item-1 test with the iteration equality.
- `Simplex.solveNode` lives in the branch-and-bound module, which the simplex test target does not depend on. The walk makes the same `run` call that `solveNode` makes.

### What no test shows
- The reviewer's cause of the stall (row B174 and the 84-way tie) comes from the model; the engine shows only the plateau values.
- The first stall rule misfiring on a real run.
- A real tree search for item 4: no node selection, no ×4 or cold retries (no node hit the limit), and no cutoff by objective step.
- Finding 5 on a node's warm start, where logicals sit on their true upper bound with d = 0. Only israel's all-logical start is shown; that question stays with the owner.
