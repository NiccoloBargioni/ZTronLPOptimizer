# Measurements for pieces 2 and 3 (2026-12-24, brief rep-limit; nothing in the search or the presolve was changed)

"Limits" = the miss of a bound or a side divided by what the checker of section 13.4 allows there, 1e-6 * max(1, |side|).
Exact = in fractions, on the stored doubles (`scratch/exactlp.py`, a bounded primal simplex with Bland's rule and no tolerance).
HiGHS = 1.16.1, `solution_file` with 17 digits, its point measured in fractions.

## Piece 3: what a point of doubles can reach on LPs whose terms cancel

How a point was built (`scratch/reach.py`): the exact optimal vertex; the columns whose unit in the last place moves some row by
more than a tenth of its allowance ("coarse") are held at doubles within a few units of the vertex; the others ("fine") are chosen by an
exact LP that keeps every row and bound within half of its allowance at the least objective, and are then rounded.

| model | limit on the row | 2^-52 x sum of the row's terms | search's point (dual), limits | exact vertex rounded to doubles, limits | HiGHS (presolve / off), limits | point built from fine columns, limits | its objective, relative to the exact optimum |
|---|---|---|---|---|---|---|---|
| cancel12 | 6.74e-06 | 0.00277 | 8.52e+05 | 4.23 | 300 / 300 | 0.5 | +2.6e-08 |
| cancel3 | 1e-06 | 0.000327 | 127 | 55.3 | 823 / 823 | 36.6 | +0.0028 |
| cancel5 | 1.15e-06 | 0.000244 | 36.7 | 36.7 | 2.96e+03 / 2.96e+03 | 0.5 | -2e-09 |
| cancel14 | 1.65e-06 | 0.000486 | 3.78 | 3.78 | 3.04e+03 / 3.04e+03 | 0.5 | -2.4e-08 |
| cancel21 | 1.48e-06 | 0.00573 | 1.02e+03 | 422 | 1.06e+05 / 1.06e+05 | 260 | -6.8e-07 |
| cancel24 | 1.68e-06 | 0.000248 | 13 | 13 | 2.86e+04 / 2.86e+04 | 0.5 | -1.5e-08 |
| cancel26 | 5.97e-06 | 0.00731 | 163 | 163 | refuses the file: a coefficient of 1.6e15 is above its limit of 1e15 | 116 | -1.7e-16 |
| cancel35 | 4.34e-06 | 0.00302 | 41.4 | 41.4 | 3.36e+04 / 3.36e+04 | 0.5 | -9.8e-10 |
| cancel36 | 7.95e-06 | 0.00201 | 43.9 | 43.9 | 1.78e+03 / 1.78e+03 | 0.513 | -1.1e-07 |
| cancel39 | 1e-06 | 1.29e-05 | 938 | 1.27 | 105 / 105 | 0.502 | -3e-08 |
| cancel47 | 1e-06 | 2.87e-05 | 2.67 | 2.67 | 335 / 335 | 0.5 | -4.8e-07 |

- `cancel12` (the finding's LP): exact optimum -338.7790714558062; the vertex rounded to doubles misses row 2 by 2.85e-5 = 4.23 limits (the
  row's allowance is 6.74e-6). That is where a refinement of the basic solution ends, however exact its residual: a basic solution is one point,
  and its nearest doubles are these. The rounding of the terms alone, 2^-52 times the sum of their sizes, is
  2.77e-3 = 411 limits, so the measure by terms cannot see the difference. With columns 0, 1, 4, 5 held and 2, 3, 6, 7, 8 moved: 7.07e-7 =
  0.5 limits at an objective 2.6e-8 (relative) above the optimum. **So the row can be held in doubles, at a point that is not basic.** The engine
  alone (`Simplex(.dual)`) is at 4.23 limits (the rounded vertex) before piece 1 and after it, the search at 8.5e5.
- `cancelmip187` (the mixed twin): exact optimum 57.828730376280895 with the integers at (2, 0); the vertex rounded: 19.4 limits (9.58e-5); 2^-52
  times the terms 3.45e-3 on row 0. Fine columns 0 and 1, coarse 2 to 5: 0.5 limits at an objective 3e-6 (relative) above the optimum after
  200 choices of the coarse columns (not the best there is). The search is at 1.015 absolute = 1e6 limits.
- All 121 LPs of the family `cancel` (500 models) on which the search's answer is beyond the limit: a point within it was built on 106, on 100 of
  them with an objective within 1e-6 of the optimum; on 11 none was reached this way (3, 21, 26, 52, 163, 181, 218, 238, 303, 388, 444), and 4 have
  no point at all in exact arithmetic (61, 221, 282, 338).
- HiGHS does not reach the limit on these either: 105 to 1.06e5 limits, the same with its presolve off (cancel12 and 39 also at 1e-9
  tolerances: the same points).

## Piece 2: what a certificate over rows moved out by the checker's allowance says

"Least share" = the least multiple of the allowance by which every side of the rows must move out before a point holds (exact LP in the point and
the share). A certificate of the moved rows can exist only below it, and one "over the whole allowance" only where it is above 1.

| model | least share, relaxation | the least distance with the integers whole | HiGHS 1.16.1 (default / presolve off / 1e-9) | the search today (the same after piece 1) |
|---|---|---|---|---|
| 1358 (`aModelBeyondTheCheckersLimitIsStillCalledInfeasible`) | 3.43968 | 3.4397 to 3.4442 limits over x1 = 0 ... 10 | Infeasible / Infeasible / Infeasible | a failure ("a node LP solution rounded to its integers violates the problem ...") |
| 75 (lost by "the obvious change") | 0.000147458 | 1.49e-10 relative = 1.5e-4 limits | Optimal 1.5 / Optimal 1.5 / Infeasible | optimal |
| 481 (the same) | 0.0138462 | 9e-8 relative | Optimal 0 / Optimal 0 / Infeasible | optimal |
| 1104 (the same) | 0.0699975 | 7e-8 relative | Optimal 1e-7 / Optimal 0 / Infeasible | optimal |

- On 1358 the ray that the engine's own unscaled run returns (from the scaled optimum's basis) is positive until the sides are 3.4390583 allowances
  out: it proves in doubles that no point is one the checker accepts. Moving the columns' bounds as well changes nothing here.
- On the three others no certificate over the whole allowance can exist (their least shares are far below 1), so a verdict that asks for one leaves
  them alone. (`Simplex().solve` calls the relaxation of 1104 infeasible: right in exact arithmetic, by 0.07 of the limit.)
- Of the 1,500 integer models of the family the default search ended nine in "a node LP solution rounded to its integers violates the problem" before
  piece 1 and three after it: 335, 395 and 1358. Their least shares are 1.95 (relaxation; 3 with whole integers, search of the exact tree stopped at
  3,000 nodes), 1.66832 and 3.43968: on all three a certificate over the whole allowance exists already for the relaxation, and "infeasible" is right
  by the checker's rule. The six that became optimal (13, 175, 766, 883, 927, 944) have least shares of 0.0467, 0.545, 0.525, 0.65, 0.04995 and
  0.49909 with whole integers, so a point within the limit exists on each.
- On the 15 nearly parallel LPs of the 1,500 whose `Simplex()` optimum was beyond the limit the exact least shares are 13: 0.0467, 42: 0, 132: 0.525,
  235: 1.0888, 335: 1.95, 395: 1.6683, 766: 0.525, 769: 1.1489, 883: 0.65, 884: 0.0498, 927: 0.04995, 944: 0.4991, 971: 0.65, 1311: 0.2247, 1358:
  3.4397. The five above 1 have no point the checker accepts, and the engine's certificates say so with the same numbers.
