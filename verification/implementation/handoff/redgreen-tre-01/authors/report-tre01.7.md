# Report: step TRE-01.7 (test only), author claude-fable-5-2

Package: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`. Kit:
`/private/tmp/claude-501/s/149215044765/scratchpad/tre01/kits/TRE-01.7` (6 files: the four
source files, byte for byte kit TRE-01.6's by `cmp`; `NodePropagationTests.swift`;
`NodePropagationFindingTests.swift`). No source file was changed.

**Nothing worse than F1 was found.** On 100 models the option changes no definite answer into
another: no optimal against infeasible, no optimum that differs beyond 1e-9.

## The row is met only in this form

The row as worded ("same status and objective to 1e-9" on 100 small MILPs) is **red**: with the
option on, **models 27 and 57 of the family end `.numericalFailure`**, where the search without
it is `.optimal`. Both are mixed models, and they are the very problems of F1's seeds 27 and 57
(the same generator call). I did not measure the cause again; it is F1's as the author of step 6
measured it. Nothing was repaired and the family was not changed.

- `NodePropagationFindingTests/propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`: the row
  as worded, on all 100 models in both builds. Red by one expectation (the status, on 27 and
  57); its other expectations hold (objective to 1e-9 on the 98, the 5% line over all 100, the
  twenty runs).
- `NodePropagationTests/propagationKeepsTheOptimum` (green) pins exactly the measured
  difference, see below.

## What `propagationKeepsTheOptimum` pins

- **The family** (`smallMILP(k)`, k = 1…100 in release, 1…25 in debug): from
  `InstanceGenerator.randomMILP` with the seed k, 6 rows × 18 columns. Every third model
  (k = 3, 6, …) is mixed (each column integer with probability 0.6, in [0, 3], fractional
  data); the others are pure integer in [0, 2] with whole data. That is the suite's two shapes
  in its own proportion of two to one (step 5's twelve models): 67 integer and 33 mixed of 100,
  17 and 8 of 25. The generator has no proportion of its own to take (`integerFraction` is a
  parameter, 1 by default); the choice was made before any run with the option on.
- Each model is searched deterministic with `SearchOptions(nodePropagation: true)` and with
  `.none`, everything else the default (gap 1e-4 relative).
- The search without the option is `.optimal` on every model.
- Where the search with the option does not end `.numericalFailure`: the same status, and,
  both optimal, objectives equal to **1e-9 of max(1, |objective without|)**, on integer and
  mixed models alike. Neither search's bound is past the better of the two incumbents (to the
  same 1e-9).
- **1e-9 against the default gap:** two default searches of a mixed model may keep different
  incumbents inside the gap (step 6: 3.4e-5 on its "mixed 22", which is not a model of this
  family). On this family none does: all 98 models solved both ways agree to 1e-9. So I asked
  1e-9 as worded and did not set the gap to zero or loosen the line. The agreement on the
  mixed models is measured, not guaranteed: a change that makes one search stop elsewhere
  inside the gap would turn this line red without being a defect.
- The models ending `.numericalFailure` with the option on are exactly
  `numericalFailuresMeasured = [27, 57]` (those inside the build's range): one more, or one
  fewer, turns the test red. **Both lie outside the 25 models of a debug run**, so in debug the
  test is the row as worded on 25 models, and only the release run exercises the list.
- Over the models solved both ways: node LPs with the option ≤ 1.05 × without ("node LPs" read
  as the nodes whose LP was solved: nodes processed less nodes closed by propagation); the LP
  iterations are held to the same 1.05; at least one node is closed by propagation.
- Twenty runs with the option on, over 1, 2, 4 and 8 threads, are identical in `fingerprint`
  (status with its message, bits of objective, bound and gap, nodes, open nodes, LP
  iterations, nodes closed by propagation, the point, the incumbent history, the events):
  on the whole family in release, on models 1 to 12 (8 integer, 4 mixed) in debug.

## The sums

| run | models | node LPs off → on | nodes off → on | LP iterations off → on | closed by propagation |
|---|---|---|---|---|---|
| debug, regular test | 25 (all solved both ways) | 2,577 → 1,403 (−46%) | 2,577 → 1,559 | 8,783 → 7,282 (−17%) | 156 |
| debug, as worded | all 100 (27 and 57 included) | 7,257 → 4,458 (−39%) | 7,257 → 4,908 | 29,524 → 25,225 (−15%) | 450 |
| release, regular test | 98 solved both ways (of 100) | 7,232 → 4,449 (−38%) | 7,232 → 4,899 | 29,366 → 25,093 (−15%) | 450 |

## Red and green

- **Red, for the right reason** (`logs/TRE-01.7-red.log`): the test with a stub in the test (the
  "on" search given `.none`): 1 issue, `solvedBothWays.reduce(0) { $0 + $1.closed } > 0`; every
  other line held trivially (2,577 node LPs both ways). The same run holds the first run of the
  as-worded test with the true option: red on models 27 and 57, twenty runs identical on models
  1 to 25.
- **Green** (`logs/TRE-01.7-green.log`): `swift test --filter
  ZTronLPBranchAndBoundTests.NodePropagationTests`, 28 tests in 1 suite passed (27 before); the
  new test takes 57 s of the run in debug on the loaded machine.
- **The finding suite on the kit's tree** (`logs/TRE-01.7-finding-red.log`): 2 tests, 2 issues:
  F1's own test (`failed → [27, 35, 37, 57]`, as before) and the row as worded (27, 57).
- **Release** (`logs/TRE-01.7-release.log`): `swift test -c release --filter
  ZTronLPBranchAndBoundTests.NodePropagationTests`, run once on the kit's tree, 14:16:57 to
  14:42:29: **25.5 minutes, nearly all of it the build** (no warm release build; load average
  about 900); 28 tests in 1 suite passed, the test run itself 10.8 s. On the 100 models: the
  numerical failures with the option on are exactly [27, 57], as measured in debug; 98 solved
  both ways, same status and objective to 1e-9; the twenty runs are identical on all 100
  models, 27 and 57 among them. The as-worded finding test was not run in release.

## Clock

First written line 14:10:21, kit 14:15:50: 329 s on the wall, of which two builds and runs 169 s
(red) + 92 s (green) = 261 s; without them 68 s. Load average 410 to 830 throughout. The reading
(brief, report of steps 1 to 6, suite, generator) was before the clock.

## What I did not check

- The cause of the two failures (taken from F1; the messages of the two statuses were not read).
- A gap of zero, or any setting but the default; `presolve: .reduce`, `cuts`, the dual simplex,
  several workers without `deterministic`.
- Any other size or shape than 6 × 18: every model is a maximization with rows of nonnegative
  coefficients and the point 0, so **no model of the family is infeasible or unbounded**: "the
  same status" is only ever "optimal both ways", and a change of optimal into infeasible would
  show, a change the other way cannot occur here.
- In debug, the twenty runs on models 13 to 25 in the final test (they were identical once, in
  the red run, through the as-worded test); the release run covers all 100.
- The finding suite in release.
- The 5% line per model: it is asked of the sums, as the row says.
- The time the propagation costs: no measurement.
- No review, no mutation run, no lint run (the lint of the earlier steps was not repeated).
