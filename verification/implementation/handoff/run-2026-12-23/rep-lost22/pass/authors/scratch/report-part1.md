# Pass rep-lost22: healthy programs that end without an answer in the default LP solve (row 22)

Model: claude-opus-5-6. Started 07:09 UTC on 2026-12-28, hand back by 09:13 UTC. PKG = run/lane/pkg, S = run/rep-lost22.

## 0. In short

- **Source files changed**, all in `Sources/ZTronLPSimplex`, nothing public: `Simplex+ProvedAnswers.swift` (new: the two steps of the repair),
  `Simplex.swift` (377 to 381, 457 to 466 and 586 to 591: where they are asked), `Simplex+UnscaledCheck.swift` (323 and 426: the same in the second
  solve after the postsolve), `Constants.swift` (127 to 141: two constants).
- **The finding is green.** 15 of the 19 lost programs are answered (one cause, repaired); 4 are of another cause and have a bare failing test.
- Of 11,640 default solves of healthy programs 67 had no answer before and 11 have none now; the 56 new answers are the planted optima (worst
  2.8e-14 off), none of the 11,573 others is lost, and one moved, by 7.6e-16.
- Time of the default on that family +2.8 % (iterations +1.6 %), almost all of it one solve that fails before and after; the netlib fixtures: no
  iteration more. No test that was green before is red. Kit: S/kits/REP-final (4 sources, 7 test files).
- Defects met and left, with bare failing tests: section 7. Three of them are wrong answers by the letter of the rules; all are as they were before.

## 1. The 19 sorted by cause (sources as they were; S/logs/before/anatomy-*.txt, trace-*.txt, S/logs/highs-19.txt)

The brief expected "a presolved problem that needs more iterations than the plain one is allowed". It is not that: on every
one of the programs that stop at the limit the scaled run of the presolved problem ends **optimal within 7 to 27
iterations** (5372 19, 20022 23, 20374 19, 20497 26, 20895 20, 21595 12, 22424 15, 23421 23, 23774 27, 24722 18, 6121 7,
23146 16; without presolve 6224 32, 23498 25). The 50,000 iterations are those of the run that comes after it: specification v0.2 §4.2 solves the
problem again without scaling where the scaled answer misses the unscaled problem by more than the tolerance, and that run
goes in a circle until its own limit (`Simplex.iterationCap`: `maxIterations ?? max(50_000, 100 (m + n))`, so 50,000), or ends
in a failure. The scaled answer is then not returned either, because it misses by more than 10 tolerances.

| seed | method | presolved | scaled run misses by (bound / sign) | what ends the run without scaling | second solve after the postsolve | without presolve | HiGHS 1.16.1 |
|---|---|---|---|---|---|---|---|
| 5372 | dual | 18x21 | 0 / 2.1e-6 | limit (50,019 it.) | none | optimal, right | "Unbounded" (wrong, without its presolve too) |
| 20022 | dual | 19x22 | 0 / 6.1e-5 | limit | none | optimal, right | optimal, right |
| 20374 | dual | 13x20 | 10.7 / 0 | limit | none | optimal, right | "Infeasible" (wrong, without its presolve too) |
| 20497 | primal | 16x29 | 0 / 1.1e-4 | limit | none | "unbounded" that no ray proves | optimal, right |
| 20895 | primal | 16x17 | 4.5e-5 / 0 | limit | none | optimal, right | optimal, right |
| 21595 | primal | 13x15 | 3.8e-3 / 0 | limit | none | optimal, right | optimal, right |
| 22424 | dual | 14x24 | 0.105 / 0 | limit | none | optimal, right | optimal, right |
| 23421 | primal | 12x24 | 0.223 / 0 | limit | none | optimal, right | optimal, right |
| 23774 | dual | 20x32 | 4.0e-5 / 0 | limit | none | optimal, right | optimal, right |
| 24722 | dual | 17x23 | 0.068 / 0 | limit | none | optimal, right | optimal, right |
| 6121 | primal | 10x20 | 0 / 0.453 | "primal feasibility could not be maintained" | none | optimal, right | optimal, right |
| 23146 | dual | 18x27 | 0.022 / 0 | optimal, but misses by 1.5e-3: "neither ... holds" | none | optimal, right | optimal, right |
| 6541 | primal | 15x20 | in the second solve: 1.7e-5 / 0 | in the second solve: "primal feasibility ..." | 1 | optimal, right | optimal, right |
| 6224 | dual | 15x24 | in the second solve: 0 / 2.5e-5 | in the second solve: limit | 1 | limit (the same place) | optimal, right |
| 23498 | dual | 17x20 | solved again without presolve for the certificate of an "infeasible"; there 914 / 0 | there: limit | none | limit (the same place) | "Infeasible" (wrong); right without its presolve |
| 20172 | dual | 10x16 | - | - | none | "unbounded" that no ray proves | "Infeasible" (wrong); no answer without its presolve |
| 21045 | primal | 14x29 | - | - | none | "unbounded" that no ray proves | optimal, right |
| 24597 | primal | 8x18 | - | - | none | "unbounded" that no ray proves | "infeasible or unbounded" (wrong); right without its presolve |
| 24997 | primal | 12x25 | - | - | none | "unbounded" that no ray proves | optimal, right |

**Class 1, 15 of the 19** (the first 15 rows): the run without scaling of §4.2 ends without an answer and takes the scaled
one with it; 12 in the solve of the presolved problem, 3 in a solve without presolve that a later step of the solve makes.
**Class 2, 4 of the 19** (the last four): the engine calls a program with an optimum unbounded, no ray proves it, and the solve
ends in that failure, with presolve and without.

In a circle means: the same objective and the same infeasibility at every 100th iteration, often with a refactorization at
each one (S/logs/before/trace-*.txt). The run starts at the optimum of the scaled problem, leaves it for the small miss that
is left, and with one absolute tolerance for numbers of every size it does not find back.

## 2. What was tried before a source line changed (S/logs/before/candidates-*.txt, authors/scratch/ZZLost22CandidateTests.swift.txt)

At every place where a solve makes the run without scaling (1,619 places on the 5,820 programs of the brief and 6,000 fresh ones,
seeds 100,000 to 114,999 over 6 and 8 decades; both methods, presolved and not) ten other runs were asked. At 419 of the places
the run without scaling left no optimum (128 presolved, 291 not). T9 = the solve's method on the scaled problem, on from the
basis of the scaled answer, at the feasibility tolerance 1e-9; T11 = the same at 1e-11; O = the other method from the start;
OE = the other method, scaled by equilibration alone. "Proved" = `Simplex.holdsByTheCheck`: the checker's rule accepts the point
and the duals put a floor under the objective within 1e-6 of it.

| taken | presolved, of 128 | not presolved, of 291 | wrong |
|---|---|---|---|
| T9, proved | 74 | | 0 |
| then T11, proved | 27 more | | 0 |
| then O, proved | 18 more | | 0 |
| then OE, proved | 2 more, 121 in all | 240 in all | 0 |
| the same four, "clean" by the measure too | 122 | 280 | 0 here; one of 1,200 at the places that have an answer today is 3.7e-6 off |

So only proved answers are taken. An answer that is optimal by the engine's word alone is off by up to 1.2e-4 at some of the places.
The scaled answer itself (kept where it is proved) would give none on presolved problems and one on the others: left out.

