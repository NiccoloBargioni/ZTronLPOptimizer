*Saved by the orchestrating session from the fix agent's hand-back of its second round.*

---

# STB-06 fix cycle, round 2

The primal stall rule and the dual window rule now have true-stall witnesses that kill their mutants. The dual loop's first rule has no witness: its mutant is equivalent everywhere a solve can reach, and it survives the whole simplex target. No source line had to change: `sources.patch` is empty and `tests.patch` (258 lines) passes the dry run on the checkout as of 07:52.

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb06-group-r2/`. Its base is the checkout of 07:52 (STB-07's latest repairs included).

## What changed in the two tests
Both old tests are removed; they relied on the NaN firing. Three tests replace them in `Tests/ZTronLPSimplexTests/StartPerturbationTests.swift`. Each runs `.onStall` and `.automatic` concurrently to pivot 1,100, then compares the two ends (iterations, cost, bounds, basis, x and the random stream).

Two new LP builders:
- **`zeroCostCovering`**: rows x_i ≥ 1, each column alone in its row, every cost 0, so the objective is 0 at every vertex and the stall is true by construction. Optional rows z_k ≥ 0 keep basics on a bound.
- **`degenerateChain`**: min −x_0, with x_{j−1} − x_j ≤ 0 for j = 1…1,200 and x_1200 ≤ 1. Under `.off` it makes 1,200 pivots of step 0, then one flip to −1 (1,201 iterations).

| Site | Test | Witness | Time alone |
|---|---|---|---|
| Primal rule (`Primal.swift:920`) | `thePrimalStallRuleAnswersUnderAutomatic` | `degenerateChain(1_200)`: objective 0, share 1 at pivot 1,100. The rule fires and `.automatic` equals `.onStall`. | 9.4 s |
| Dual second rule, window (`Dual.swift:711`) | `theDualStallWindowRuleAnswersUnderAutomatic` | `zeroCostCovering(1_200, 0)`: share 0, so only this rule can answer. Objective 0; `.automatic` equals `.onStall`. | 8.7 s |
| Dual first rule (`Dual.swift:696`) | `theFirstDualStallRuleTakesTheRunOfOnStallWithoutAWitness` | No witness. On `zeroCostCovering(1_200, 800)` (share 0.4) the rule fires and `.automatic` equals `.onStall`. The doc says plainly that the site is without a witness. | 11.6 s |

**Why the first dual rule has no witness:**
- The second rule tracks growth exactly as the first does: same reference, same 1e-9, same 1,000 pivots from the same start.
- So wherever the first rule fires, the second fires at the same check with the same draws. Nothing differs afterwards.
- The two rules part only under `suppressPerturbation`, which the second honours and the first does not.
- A solve sets that flag around the dual loop only in `refine`'s dual pass. Its budget is at most 500 iterations, so it ends before pivot 1,100, the first check at which either rule can fire.

**Seeds** (one mutant planted at a time):
- Under the first-rule mutant, nothing changes on any seed or construction.
- Under the window-rule mutant, `.automatic` runs into the 8,000 limit on seeds 1356, 354 and 478; with the rule in place it ends at 1,749, 1,259 and 1,260.
- So all three seeds are answered by the window rule, and none reaches the first rule.
- The constructed LP is the cheaper witness, because it needs no `.off` run to show the stall.
- `aDualStallIsAnsweredUnderAutomatic` (seed 1356) also kills the window mutant.

## Moved test
`aDualFeasibleStopCarriesABoundUnderPerturbedCosts` now sits in `CheckedDualBoundTests`, next to its `.onStall` sibling, with its body unchanged.
- **Old doc:** "FINDING (a cost of the checked bound). With costs perturbed from the first iteration, 24 of the 25 stops the engine calls dual feasible carry no bound; before the step each carried its objective. The cause is not looked into: the multipliers held are those of the perturbed costs, and "dual feasible" is said of them."
- **New doc:** "With costs perturbed from the first iteration (`.always`), no stop the engine calls dual feasible is left without a bound either: 29 of the 90 runs stop on a basis called dual feasible, and each of the 29 carries one. A run concluded with its costs still perturbed has its multipliers and reduced costs recomputed on the true costs (`conclude`, review of group STB-06, finding 2), and the bound and "dual feasible" are said of those." It then says where the test came from: it failed in `CheckedDualBoundFindingTests` while the multipliers were those of the perturbed costs, with 25 of 29 such stops without a bound when the review measured it.

## Mutant table
Recorded in `records/mutants.tsv`.

| Mutant (`waitsForAStall` → `== .onStall` unless noted) | Line | Result | Killing tests |
|---|---|---|---|
| Primal rule | `Primal.swift:920` (903 on the 07:26 tree) | killed on both trees | `thePrimalStallRuleAnswersUnderAutomatic` |
| Dual first rule | `Dual.swift:696` | survives `StartPerturbationTests` (45 tests) and the whole `ZTronLPSimplexTests` target | none; the target shows the same 23 failures as unmutated |
| Dual window rule | `Dual.swift:711` | killed | `theDualStallWindowRuleAnswersUnderAutomatic`, `aDualStallIsAnsweredUnderAutomatic`, `aNodeStartFollowsOnStall` |
| Start rule without `!suppressPerturbation` | `Dual.swift:398` | killed | `theRefinementPassOfAPrimalRunIsNotTheDualMethodsStart` |

Every file's sha was restored after each mutant run.

## Counts
**Filter:** `swift test --filter 'StartPerturbationTests|StartPerturbationFindingTests|PhaseOneRunTests|DualPhaseOneTests|CheckedDualBound|UnscaledResolveTests|SecondRunTests|StallRuleTests|DualStallTests'`
- 180 tests in 14 suites, 16 issues of which 3 are known.
- Only `CheckedDualBoundFindingTests` (12) and `StartPerturbationFindingTests` (1, the assignment finding kept red) fail.
- Same result on the 07:26 tree and after re-syncing to 07:52.

**`ZTronLPSimplexTests` target:**

| Tree | Tests | Issues (known) | Failing suites |
|---|---|---|---|
| 07:26 | 425 in 50 suites | 112 (89) | `StartPerturbationFindingTests` 1, `LargeTermRowFindingTests` 8, `CheckedDualBoundFindingTests` 12, `BoundShiftFindingTests` 2 |
| 07:52 | 434 in 49 suites | 106 (85) | the same, without `BoundShiftFindingTests` (gone with STB-07's repair) |

Nothing else of the kit leaned on the old firing: the only suite that changed is `StartPerturbationTests`, whose two failing tests are now replaced and pass.

## Dry run
`cd /Users/admin/Documents/ZTronLPOptimizer && patch -p1 -E --no-backup-if-mismatch --dry-run < tests.patch` exits 0. It patches `CheckedDualBoundTests.swift` and `StartPerturbationTests.swift`. A drift check after the last re-sync found no change.
