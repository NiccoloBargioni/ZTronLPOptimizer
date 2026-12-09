*The fix agent's report, saved by the orchestrating session from its final message.*

---

## Fix cycle: the first stall rule of each simplex loop — repaired

The finding reproduced in both loops. No measured run changed after the repair, so by your decision rule I built it. Two code lines changed, one in each loop.

**Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stall-rule/`
- Contents: `tests.patch`, `sources.patch`, `mutants.tsv`, and `records/` (red, green, baselines, `measurement-table.tsv`, and the measurement test saved as `measure-stall-rule-test.swift.txt`).
- Both patches dry-run clean in the checkout.
- `tests.patch` alone builds on base; that is the red state.
- Drift at the cut: three new files in `Tests/ZTronLPIntegrationTests` (MIPLIB2017…). I don't run that target and the patches don't touch those files, so the patches are the same.

### The finding

| | |
|---|---|
| Red test | `Tests/ZTronLPSimplexTests/StallRuleTests.swift`, suite `StallRuleFindingTests`: 4 failures out of 4. Arguments `.onStall` and `.automatic`, for the dual loop (costs perturbed by pivot 1,100) and the primal loop (bounds perturbed by pivot 1,100). Record: `records/stall-rule-red.txt` |
| Witnesses | Built for both loops. Each LP has 2,000 rows and 2,000 columns. Rows 0..1,199 each hold one column x_i; rows 1,200..1,999 each hold a column z_k with row bounds [0, ∞), whose logical stays basic at 0, so 0.4 of the basic variables sit on a bound at every vertex. |
| Dual witness ("covering") | x_i ≥ 1. The dual method makes one pivot per row from the all-logical basis, and the objective grows by at least 100 at every check. |
| Primal witness ("packing") | Minimise −Σc·x with x_i ≤ 1. The primal method's objective falls by at least 100 at every check. |
| Checks on the witnesses (green) | `theDualWitnessGrowsAtEveryCheck` and `thePrimalWitnessFallsAtEveryCheck` run under `.off`: share of basics on a bound above 0.3 at all 11 checks, optimal after 1,200 pivots at ±Σc_i. |
| Repair | Dual: `!(progress <= best + 1e-9·(1+|best|))`. Primal: `!(progress >= best − 1e-9·(1+|best|))`. The first check now counts as progress, as in the dual loop's second rule. Both lines carry a comment. |
| Green | The four red cases pass unchanged and now sit in `StallRuleTests` (I checked they are byte-identical). The `StallRuleFindingTests` suite is gone. |
| Mutants | V0 (dual repair reverted) is killed only by `theDualLoopDoesNotPerturbARunThatKeepsGrowing`. V1 (primal repair reverted) is killed only by `thePrimalLoopDoesNotPerturbARunThatKeepsFalling`. Each file was restored byte for byte (sha256 matches). |
| NaN fact | No Lean, as you said. `demonstration_aReferenceAtInfinityGivesANaNThreshold` (green) shows that ∓∞ ± 1e-9·(1+∞) is NaN, so `>` / `<` never hold against it and `!(<=)` / `!(>=)` always do. |

### Measurement before the repair (192 runs, `records/measurement-table.tsv`)

**Result: all 192 runs are identical before and after the repair — same status (all optimal), same objective to the last printed digit, same iterations.**

Runs covered:
- **Netlib:** 13 models × {dual, primal} × {default, no presolve and no scaling} × {`.onStall`, `.automatic`} = 104.
- **The family:** 20 LPs × {presolve, none} × 2 settings = 80.
- **Planted LP, seed 1356:** dense LU with equilibration, and sparse QR unscaled, × 2 settings = 4. They stay at 1,749 / 1,749 / 187 / 89 iterations.
- **The two witnesses through `Simplex.solve`:** 1,200 iterations either way. The early perturbation leaves no trace in their answer; only the engine's flag shows it, which is what the tests assert.

### Existing tests whose result changed
None.
- These all still pass: `aDualStallIsAnsweredUnderAutomatic`, `aNodeStartFollowsOnStall`, all of `DualStallTests`, and `thePrimalMethodRunsAsUnderOnStall`.
- Their cold-start counts are unchanged (from the measurement above).
- I did not measure the node runs of `aNodeStartFollowsOnStall` separately; its equalities hold.

### Edits outside the two stall rules
Both are in my own text from the last cycle, which the repair made false:
- The doc of `phaseOneBudgetFactor` in `SimplexEngine+Dual.swift`: both rules now count pivots without growth, and with m + n ≤ 1,000 the budget always comes first.
- `PhaseOneRunTests.swift`: I removed `demonstration_theFirstStallRuleOfTheDualLoopSeesNoGrowthFromItsStart`, which the new demonstration supersedes, and corrected one sentence in the doc of the israel stall demonstration.

I did not touch `Simplex.swift`. With the repair, the doc of `.onStall` there is now true as written.

### Runs (`swift test --filter …`), baseline → after

| Target | Baseline | After |
|---|---|---|
| Simplex | 409 tests, 116 issues (89 known). Failing: `LargeTermRowFinding`, `BoundShiftFinding`, `StartPerturbationFinding`, `CheckedDualBoundFinding` | 413 tests (+5, −1), 116 issues (89 known). The set of failing tests is identical. |
| Branch and bound | 234 tests, 29 issues (28 known), `RootPointLengthFinding` | Same |
| Interior point | 86 passed, 8 known | Same |
| Liveness | 26 tests, 1 issue: `L8PoolStarvationTests/aTimerKeepsTickingWhileEveryCoreSolves`, p99 55.3 ms > 50 ms | The same test failed in the full run (p99 59.8 ms); run alone it passed |

The warnings-as-errors build: exit 0, 0 warnings.

### What a healthy case pays
Nothing measured.

### Beyond the brief
The dual loop's first rule has no `!suppressPerturbation` guard; the second rule and the primal rule have one.
- Its reach: the guarded pass is `refine`, whose budget is at most 500 pivots unless a test's hook raises it. With the repair, the rule cannot fire before 1,001 pivots.
- I have neither tested nor changed this.

### What no test shows
- A run whose answer the old rule changed: none among the 192 runs. The defect showed only as the perturbation flag on long, degenerate runs that were still improving.
- The primal rule's reset at the start of phase 2 is unchanged and was not tested.
