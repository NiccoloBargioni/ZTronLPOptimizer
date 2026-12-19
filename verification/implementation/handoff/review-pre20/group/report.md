# Review of group PRE-20 (interior-point round trips)

Reviewer: Opus 5.5 at medium effort, 2026-12-14, 22:55 to 23:08 on its own clock (115,921
tokens). The reviewer cannot write a report file; the session wrote this one from the
reviewer's final message, with the session's rerun at the end. Nothing was repaired. The
reviewer's copy of the sources is the checkout's, file for file, and the group's test file
is as applied.

**Counts: critical 0, high 1, medium 0, low 1. 1 gap closed by a green test, 1
confirmation test kept. No wrong answer of the solver found.** (The finding's test file
calls it "medium" in its header; the reviewer's report calls it high. The report's word is
recorded here.)

## Findings

**1 (high by the reviewer's report: a claim of the row's test that does not hold). Step
3's instances are not all of a unique optimum.** Where: the recipe
`uniqueOptimumInstance` and the doc comment of `interiorPointAndSimplexAgreeOnUniqueOptima`.
The recipe is the session's choice, not the row's.

- **Not unique on 12 of 300.** Checked independently of the two engines' default solves:
  with the objective held to 1e-9 relative of the known optimum, the dual simplex without
  presolve minimizes and maximizes each column. On seeds 3, 6, 36, 37, 42, 67, 113, 163,
  265, 269, 282 and 288 a column moves; the first five are in the debug count of 60.
- **What moves.** In every case a planted `dominated` column that sits at its bound with
  reduced cost 0 under the known duals. It moves by 0.25 to 1.50 (seed 42: 1.50; seed 3:
  0.65).
- **The test passes because of the presolve.** The presolve fixes that column, so both
  engines land on the known point. Without presolve they do not:

  | Solve without presolve | Distance from the known point |
  |---|---|
  | `InteriorPoint(presolve: false)` | 0.32 (seed 36), 1.50 (42), 0.98 (269) |
  | `Simplex(.dual, presolve: false)` | 0.25 (seed 6), 1.30 (288) |
  | `InteriorPoint(crossover: .none, presolve: false)` | 0.13 to 0.51 on all 12 |

- **What is false.** The comment says agreement with the known point "shows the optimum is
  the unique one". On these seeds it does not, and the row's premise ("where the optimum
  is unique") is not met there.
- **What holds.** A sufficient test of uniqueness (full column rank of the held rows over
  the columns free to move; held: a nonzero dual, or an equality row) passes on the other
  288. Strict complementarity fails only through planted columns: 12 `dominated`, 19
  `impliedFreeSingleton`, 7 `boundedSingleton`; only the `dominated` ones widen the optimal
  face.
- Test: `InteriorPointUniqueOptimaFindingTests/theOptimumOfStepThreesInstanceIsUnique(_:)`,
  red on purpose: 5 issues, on seeds 3, 6, 36, 37, 42.

**2 (low). Second solves are counted as round trips.** In 20.1, 20.2 and 20.4 the answers
that were solved again without presolve (5 of 60; 12 of 300) count as compared. In 20.4
such an answer compares the run without presolve with itself, so the round trip is not
tested on those instances. The count is printed; no comment says what it means. No test.

## Gap closed: no test of the group reads the duals

The reviewer broke the postsolve one rule at a time in its copy, each behind an
environment switch, in one build (`logs/breaks.txt`), and undid every break:

| Break | What turned red |
|---|---|
| 1. A slack column's value + 0.5 | 20.3 (120 issues) and 20.4 (54 issues, violation 1.70). 20.1 and 20.2 stayed green: every answer was still optimal. |
| 3. A dominated column's basis status set to basic | the test process crashed, so it shows. |
| 4. A forcing row's dual set to 0 | none of the four. |
| 5. A singleton row's dual not restored | none of the four. |
| 2. A duplicate row's dual never moved to the removed row | nothing, the reviewer's test included: it seems to change nothing measurable on the family. |

The crossover does not repair the duals: `Simplex.postsolved` takes them from `expandDual`.

- Test: `InteriorPointPresolveDualGapTests/theDualsWithPresolveProveTheObjectiveOnTheModelAsGiven`:
  the duals returned with presolve must prove the objective on the model as given (the
  checked bound of `CompiledLP.dualBound` within 1e-7 relative), second solves left out.
  Green unbroken: 55 of 60 answers checked, worst 1.4e-14 (on 300: 288 checked, 3.4e-14).
  Red under break 4 (22 issues) and break 5 (27 issues).

## Confirmed

- The copied builder (`everyPlantInstance`, `listsEveryKind`, `plantedFamily`) matches the
  simplex target's line for line.
- The tolerances are the rows': 1e-7·max(1, |objective|), and a violation of 1e-6 against
  the model as given.
- **The count of 300**, in a debug build with the count set to 300 and set back
  (`logs/count-300-run.txt`): all four tests green. 20.1: 300 optimal, 12 second solves.
  20.2: 2.8e-14. 20.3: 6.3e-14 between the engines, 5.4e-14 from the known point. 20.4:
  1.7e-14, violation 2.3e-13. The session's numbers.
- **Without crossover**, `InteriorPoint(crossover: .none)` with presolve on and off on the
  family of 300: all optimal, nothing beyond the tolerances; worst objective difference
  8.9e-9, violation 7.3e-8, dual gap 9.6e-9: margins of about 10, far tighter than with
  the light crossover. Kept: `InteriorPointNoCrossoverRoundTripTests/presolveKeepsTheAnswerWithoutCrossover`,
  green (on 60: 6.1e-9, 2.0e-8, 6.3e-9).
- Step 3's recipe without crossover, 300 seeds: at most 8.3e-8 from the known point; with
  the light crossover at most 5.0e-14.

## Not looked at

The netlib instances and other scalings; whether step 3 could make a claim on the family
itself (agreement after the duplicated columns are summed); the second reason for optima
that are not unique in step 3's comment (the proportional duplicate); a release build (the
count of 300 ran in a debug build).

## The session's rerun (23:09)

The three test files filed in `Tests/ZTronLPInteriorPointTests/` as delivered and run on the
checkout with the reviewer's filter: 7 tests in 4 suites, the finding red (5 issues: seeds
3, 6, 36, 37, 42; the columns move by 0.65, 0.25, 0.32, 0.37, 1.50), 6 green
(`logs/checkout-rerun.log`). The project's lint has its two older lines only.

**The session's note on finding 1.** The recipe was the session's, and so was the mistake:
its probes measured "both engines return the known point" with the presolve on in both,
which is exactly what hides a column the presolve fixes. Asked without presolve, or of the
optimal face as the reviewer did, the 12 seeds show.
