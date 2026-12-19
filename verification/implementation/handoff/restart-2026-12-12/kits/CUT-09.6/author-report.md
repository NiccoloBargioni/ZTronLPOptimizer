# CUT-09.6: the author's report (Fable 5.2 · high; 85,661 tokens, 8 tool calls, 8.0 minutes). Handed back incomplete at the budget; NOT verified by the session, NOT applied to the checkout

CUT-09.6 handed back at the 8-minute stop (about 7.5 minutes used). The test is written and passes in a debug build, but the step is not complete: stub (b) does not turn the 40-instance debug run red, and four deliverables are missing.

## What the test does
`coverCutsAreValidByEnumeration` is at the end of the `extension CutTests` in `Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`. There is no source change.

- **Instances:** 200 in a release build and 40 in a debug build (`#if DEBUG`), from seed `0x0C07_0906`, each with 4 to 8 binaries and 1 to 3 rows.
- **Rows:** built in integer thousandths and divided by 1000 once. Weights are whole (1 to 9), one decimal (0.1 to 4.0) or two decimals (0.01 to 3.00). An entry is absent with chance 0.2 and negative with chance 0.3.
- **Capacities:** with chance 0.5 the sum of a subset of the weights, otherwise a multiple of the row's unit plus half a unit, which no subset sums to.
- **Sides:** `≤` with chance 0.5, negated to `≥` with chance 0.25, both sides finite with chance 0.25.
- **Objective:** maximized, and it pushes each column the way the first row weighs it with chance 0.85. Where the first row's capacity is a subset sum it instead fills that subset with chance 0.7.
- **Check:** the LP optimum comes from `Simplex(.dual, presolve: false)`, the cuts from `coverCuts(lp:x:feasibility: 1e-7, minEfficacy: 1e-5)`. Every cut is checked at every point of `IntegerEnumeration.feasiblePoints(of:)` with `violation(at:) <= 1e-7`.
- **Failure message:** names the instance index, its rows, bounds and objective, the LP optimum, the cut and the point.
- **Not passing empty:** four floor expectations, set at 80% of the measured counts.

## Measured counts
| Run | Instances | Relaxations solved | With an oracle point | Fractional optimum | Cuts | Points checked |
|---|---|---|---|---|---|---|
| Debug, final instances, real code | 40 | 38 | 34 | 32 | 43 | 777 |
| 200 instances, final instances, debug build under stub (b) | 200 | 192 | 177 | 135 | 184 | 4035 |
| Release build, earlier instances, real code | 200 | 191 | 176 | 163 | 242 | 5548 |

- **Release counts are not measured for the final file.** The release floors in the file (141 / 108 / 147 / 3228) come from the second row, which ran under stub (b) in a debug build, not on the real code. The doc comment says so.
- **The third row is stale.** It is the only real release run (`rel-probe.txt`), and it predates the objective change.

## Red runs
- **(a) right-hand side one unit smaller:** red with 565 issues at 40 instances in debug (`red-a.log`, `stub-a.diff`). This run used the first version of the instances and was not rerun after the objective change.
- **(b) `knapsackRow` for `admittedKnapsackRow`:** not red at 40 instances in debug, on either version of the instances (`red-b.log` is a passing run). It is red with 1 issue when the debug branch is temporarily set to 200 instances (`red-b-200-debug.log`).
  - The failure is instance 160, whose third row is `1.1x0 + 2.7x1 + 3.4x4 + 3.4x5 ≤ 3.8` stored as a `≥` row.
  - The cut `x0 + x1 + x4 + x5 ≤ 1` is violated by 1.0 at the point (1, 1, 0, 1, 0, 0).
  - So the generator reaches the defect about once in 200 instances, and the debug run does not reach it. The instances still need changing so that the first 40 hit it; my one attempt (steering the objective to the subset) did not do it.

The source is restored; `KnapsackCoverCuts.swift` compares byte-identical to the original. No cut failed on the code as it is.

## Choices the row left open
- Seed, 4 to 8 binaries, weight ranges, and the chances for absent entries, negative entries, subset capacities and sides.
- Thousandths as the construction unit, so that the half-unit capacities are exact.
- Maximization, with the objective tied to the first row only.
- Instances whose relaxation is not optimal are skipped after enumeration (2 of 40).
- "Fractional" means some coordinate more than 1e-6 from an integer.
- Floors at 80% of the measured counts rather than exact counts.

## Not done
- `green.log` (the whole `CutTests` filter), `release.log` and `build.log` (`-warnings-as-errors`) were not produced.
- The final file was run only as the single test in debug, where it passes.
- Stub (a) was not rerun on the final instances.
- The release floors were not checked in a release build.

## Left behind
- `/private/tmp/claude-501/s/496794050816/scratchpad/pkg/.build-rel` is a release build directory I created with `--scratch-path` so the release build could run beside the debug one. It can be deleted.
- `Cover.orig.swift` and `Knapsack.orig.swift` in the kit directory are the pre-edit copies of the test file and the source.

Files are in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09.6/`:
- `files/Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`
- `red-a.log`
- `red-b.log`
- `red-b-200-debug.log`
- `stub-a.diff`
- `stub-b.diff`
- `rel-probe.txt`
