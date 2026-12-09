# STB-08 r2 (kits STB-08.1-r2 to STB-08.4-r2), Sonnet 5.5 · medium

Tree: checkout synced into `pkg2` at 2026-12-09 06:51:43 CET (STB-06, STB-07 and the fix cycles in it), one cold
release build (406 s), kits r2 applied on top. **The machine was under heavy foreign load** (load average 95 to 395 during
the runs; it was a quiet machine at 05:25): every time below is inflated against the first report (supportcase35 27 to 45 s
instead of 17 to 26 s) and the cinca timing/load statements below cannot be "solo". The first kits (`kits/STB-08.N`) are unchanged.

## Commands in the checkout
    for n in 1 2 3 4; do python3 -I <kits>/STB-08.$n-r2/edit.py <checkout> check && for m in tests stub final; do python3 -I <kits>/STB-08.$n-r2/edit.py <checkout> $m; done; done
    swift test -c release --filter MIPLIB2017StabilityTests          # green: 7 tests, about 1.5 min on a loaded machine
    swift test -c release --filter MIPLIB2017StabilityFindingTests   # red on purpose: 3 tests, 4 issues (osun 1, cinca 2 of 5 runs, shiftreg 1)
(The two suites run concurrently when both filters are given together; run the filters one after the other. Kit 1-r2 `check` ok
on the checkout, kits 2 to 4 need the one before; chain verified on pkg2.) The findings file is now created by kit 3-r2.

## What moved between the suites (against the first report)
- `ab67IsNotANumericalFailure`: finding suite -> **main suite**, text unchanged (plus my stop-at-limit expectation). Kit 2-r2.
- `acceptedPointsAreAtTheFloor` case `bley_xs1`: finding suite -> **main suite** (list: neos-585467, bley_xs1). Kit 3-r2.
- Stay in `MIPLIB2017StabilityFindingTests`, unchanged: `acceptedPointsAreAtTheFloor` (`neos-3135526-osun` only),
  `acceptedPointsOfCincaAreAtTheFloorOnEveryRun`, `aStoppedRunClaimsNoBoundAboveTheOptimum`.

## Measurements, tree of 06:51 (release, `InteriorPoint()` or `Simplex(.dual)`, one run each from the suites run whole)
| Instance | Engine | Status | Objective | Iter | Seconds | Violation rows (worst row, floor) | Warnings of note | bound |
|---|---|---|---|---|---|---|---|---|
| supportcase35 | dual | optimal | -76799.99999999997 | 5,595 | 26.7 (44.5 in the first run, load) | n/a | violation 8.9e-8 remains, ill-conditioned | n/a |
| ab67-40-100 | dual | **optimal** (was numericalFailure: the 500 cap) | -11552655490.987179 | 3,399 | 52 to 66 | n/a | "first optimal basis optimal only within the tolerances; pivoting on moved the solution by up to 0.278 (relative, scaled)" | n/a |
| neos-585467 | dual | optimal | -1999711.7958687178 | n/a | 2.5 to 6.3 | 5.82e-11 (R2017, floor 1.86e-9) | none | n/a |
| bley_xs1 | IPM | **optimal** (was numericalFailure) | 2920144.920419706 | n/a | 11.5 to 18.5 | 2.69e-13 (c178, floor 3.6e-12) | "interior point did not converge (primal residual 1.2e14, 0 iterations) … the simplex decided from its last iterate"; "optimal basis ill-conditioned (cond 2.9e8)" | n/a |
| neos-3135526-osun | IPM | optimal | 0.0 | 13 IPM + 93 crossover | 0.5 to 1.2 | **5.375e-5** (R1288, floor 2.7e-20) | none beyond the integer note | 0.0 |
| neos-3421095-cinca | IPM | optimal | 36590350.0 | 37 IPM + 106 to 598 crossover | 0.2 to 2.5 | good runs 1e-11 to 2.7e-11 (floor 4.7e-10); bad runs **47 to 107** (floors 3e-14 to 1.5e-11) | stalled note; on some bad runs also "the vertex of the optimal basis … refinement could not repair it" (no named row) | = objective |
| shiftreg5-1 | IPM, 60 s | optimal | 520.8398881238 | 33 | 60.0 to 60.1 | n/a | "crossover-lite ended with noSolution(stoppedBy: timeLimit); returning the interior solution" | **520.8398881238 (unchanged; optimum 520.2562364680)** |
Seconds of the suites (loaded machine): main 101 s, findings 64 s (the two ran at once).

## neos-3421095-cinca (still differs)
Run-to-run difference remains: 14 runs in one process after the build: 7 bad (rows 47 to 107), 7 good; the five-run test: 2 of 5
bad; the first 9-run diagnostic (load 95): 0 bad; so it depends on timing/load. Where it starts: **in the interior point's
iterate, before the crossover.** Over the 14 runs the IPM does 37 iterations every time, but `finalMu` differs (8e-14 to 9.7e-13),
`dualResidual` differs (1.5e-17 to 1.1e-16) and `primalResidual` differs in the third digit (1.35e-10 to 1.40e-10); the
crossover's iteration count differs 106 to 598 (so it starts from different points), its record's `violation` equals the returned
one, and `bound` = objective. Bad runs have no clear marker in `finalMu` (bad: 8e-14 to 4e-13; good: 1.5e-13 to 9.7e-13). The
returned point is the crossover's vertex (record status optimal, no warning of its own).
## neos-3135526-osun (the record returned)
Always the same: 13 IPM iterations, `crossover` present with status optimal after 93 iterations, no warning in the crossover's
record; the returned analysis' `violation` equals the crossover record's: **the crossover's vertex is returned**, not presolve's
answer and not the interior solution. The point misses R1288 (`>= 0`, activity -5.375e-5, a single term of that size) by 5.4e-5.
That is **outside the relative rule on the problem as given**: tolerance·max(1, t) = 1e-7 with t = 5.4e-5; four rows of the 1,546
are over the rule. The warning of §4.3 is by design only for a point inside the rule (`roundingFloorWarning` returns nil
otherwise), so the missing warning is a symptom: an `optimal` answer that fails the relative rule 537-fold, which neither the
check of §4.1/§4.2 refused nor the record said. Test unchanged, red (1 issue).
## shiftreg5-1
Unchanged: status optimal at 60 s, objective and bound 520.8398881238 against 520.2562364680 (0.584 above), 33 IPM
iterations; red (1 issue).
