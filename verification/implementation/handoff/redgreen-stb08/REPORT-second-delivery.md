*The STB-08 author's report for its second delivery, saved by the orchestrating session from its final message.*

---

The four r2 kits are in `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-08.1-r2/` to `STB-08.4-r2/`. I synced `pkg2` from the checkout at 2026-12-09 06:51:43 CET, with STB-06, STB-07 and the fix cycles in it. I did one cold release build (406 s) and re-measured everything. The first kits `kits/STB-08.1` to `STB-08.4` are unchanged.

The machine was under heavy foreign load while I measured (load average 95 to 395), so every time is inflated. `supportcase35` took 27 to 45 s against 17 to 26 s before. Nothing was run "solo", and I did not run each test alone: each test ran alone inside its serialized suite, and the two suites ran at once.

Not redone: `target.txt` (the whole integration target), and the `-Xswiftc -warnings-as-errors` build. The files are byte-identical to the 05:25 build, which was clean, and the unflagged 06:51 build printed no warning. The red evidence in `red.txt` comes from the first run, since the test texts did not change. `REPORT.md` is the same in all four folders.

## What moved
- **To `MIPLIB2017StabilityTests` (the row's suite), text unchanged:**
  - `ab67IsNotANumericalFailure` (kit 2-r2).
  - The `bley_xs1` case of `acceptedPointsAreAtTheFloor` (kit 3-r2, which now runs `neos-585467` and `bley_xs1`).
- **Still in `MIPLIB2017StabilityFindingTests`, unchanged:**
  - `acceptedPointsAreAtTheFloor` for `neos-3135526-osun` only.
  - `acceptedPointsOfCincaAreAtTheFloorOnEveryRun`.
  - `aStoppedRunClaimsNoBoundAboveTheOptimum`.
- **The findings file** is now created by kit 3-r2 instead of kit 2.
- **Kit 2-r2** adds `supportcase35IsBounded` and `ab67IsNotANumericalFailure` to the main suite.

## Commands in the checkout
```
for n in 1 2 3 4; do python3 -I <kits>/STB-08.$n-r2/edit.py <checkout> check && for m in tests stub final; do python3 -I <kits>/STB-08.$n-r2/edit.py <checkout> $m; done; done
swift test -c release --filter MIPLIB2017StabilityTests          # green: 7 tests
swift test -c release --filter MIPLIB2017StabilityFindingTests   # red on purpose: 3 tests, 4 issues
```
Run the two filters one after the other, not together. The chain applies on `pkg2`. On the checkout, kit 1-r2 `check` passes and kits 2 to 4 need the one before.

## Measurements (tree of 06:51, release)
| Instance | Engine | Status | Objective | Iterations | Seconds | Violation (rows) | Notes |
|---|---|---|---|---|---|---|---|
| `supportcase35` | dual | optimal | −76799.99999999997 | 5,595 | 27 to 45 | n/a | warning: a violation of 8.9e-8 remains |
| `ab67-40-100` | dual | optimal (was numericalFailure) | −11552655490.987179 | 3,399 | 52 to 66 | n/a | warning: pivoting on moved the solution by 0.278 relative |
| `neos-585467` | dual | optimal | −1999711.7958687178 | n/a | 2.5 to 6.3 | 5.8e-11, floor 1.9e-9 | no warning |
| `bley_xs1` | IPM | optimal (was numericalFailure) | 2920144.920419706 | n/a | 11.5 to 18.5 | 2.7e-13 (c178), floor 3.6e-12 | warnings: did not converge at 0 iterations, the simplex decided from its last iterate; ill-conditioned basis, condition 2.9e8 |
| `neos-3135526-osun` | IPM | optimal | 0.0 | 13 IPM + 93 crossover | 0.5 to 1.2 | 5.375e-5 (R1288), floor 2.7e-20 | no warning |
| `neos-3421095-cinca` | IPM | optimal | 36590350.0 | 37 IPM + 106 to 598 crossover | 0.2 to 2.5 | good runs about 1e-11, floor 4.7e-10; bad runs 47 to 107 | stalled note; some bad runs also say "vertex of the optimal basis … refinement could not repair it" |
| `shiftreg5-1` | IPM, 60 s | optimal | 520.8398881238 | 33 | 60.0 to 60.1 | n/a | `bound` is 520.8398881238 against the optimum 520.2562364680 |

On `shiftreg5-1`, crossover-lite ended with `noSolution(stoppedBy: timeLimit)` and the interior solution was returned.

Main suite 101 s, finding suite 64 s.

## `neos-3421095-cinca` still differs from run to run
- Over 14 runs in one process, 7 were bad (excess 47 to 107) and 7 good. The five-run test had 2 of 5 bad. A first 9-run diagnostic under load average 95 had 0 bad, so it depends on timing or load.
- **The difference is already in the interior point's iterate, before the crossover.** The IPM does 37 iterations every time. Across the 14 runs:
  - `finalMu` varies from 8e-14 to 9.7e-13.
  - `dualResidual` varies from 1.5e-17 to 1.1e-16.
  - `primalResidual` varies in the third digit, 1.35e-10 to 1.40e-10.
  - The crossover then takes 106 to 598 iterations.
- Bad runs show no clear marker in `finalMu`.
- The returned point is the crossover's vertex (status optimal, no warning of its own), with `bound` equal to the objective.

## `neos-3135526-osun`
- The crossover's vertex is returned. It is the same on every run: 13 IPM iterations, then a crossover with status optimal after 93 iterations and no warning in its record. The returned `violation` equals the crossover record's.
- It is not presolve's own answer and not the interior solution.
- R1288 (`≥ 0`, activity −5.375e-5, a single term of that size) is missed by 5.4e-5. That is outside the relative rule on the problem as given: tolerance × max(1, t) = 1e-7 against t = 5.4e-5. Four of 1,546 rows are over that rule.
- The §4.3 warning is withheld by design for a point outside the rule. So the missing warning is a symptom: an `optimal` answer that fails the relative rule 537-fold and was neither refused nor flagged.

## `shiftreg5-1`
Unchanged question and row. It still fails, with the new numbers in the table above.
