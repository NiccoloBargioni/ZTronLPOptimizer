# Review of step DEF-01.6 (k = 6)
Model: claude-opus-5-6. File: `InteriorPoint+CertifiedPostsolve.swift` (CP) and `InteriorPoint.swift` (IP).
Tests: `Tests/ZTronLPInteriorPointTests/ReviewDEF01Step6Tests.swift` in TREE, copy in this folder.
Command: `swift test --skip-build --filter ReviewDEF01Step6FindingTests` (exit 1, 5 of 5 red, 12 issues) and
`... ReviewDEF01Step6ConfirmationTests` (exit 0, 9 of 9 green); output in `review.log`.

## Findings
### Critical: none
Finding 1 returns `.optimal` with default settings for an infeasible model. It is graded high and not critical because
the solve answered `.optimal` before this step too (then without a warning); the step finds the proof and discards it.
Whoever reads the grades strictly may call it critical.

### 1. High (RAN): a certified "infeasible" of the second solve is thrown away
CP, `let repaired = second.status == .optimal && own == nil`. Test `aSecondSolveThatProvesTheModelInfeasibleIsTheAnswer`.
Public API, defaults: K x <= 0, x >= 5e-8, x <= 1, x otherwise free. K = 1e3: `Simplex(.dual)` `.infeasible`; `InteriorPoint()`
`.optimal` at x = 5e-8, row missed by 5e-5 (500 tolerances). K = 1e6: missed by 0.05; here `Simplex(.dual)` answers
`.optimal` (its second run is unscaled, and x near 0 is within tolerance). A third, seeded model misses by 0.025.
In all three the second solve, repeated by the test, ends `.infeasible` with a Farkas ray that `farkasCheck` certifies.
§4.2's table, which §13.1 names and step 4 follows, returns that claim. The wording says "ended infeasible, which is no
better". Row 6 says "the same ... repair"; row 4's own words are "else the first answer", so the row's letter allows
what was built and the design does not.
Exploration (seeded, 3,000 small models near the tolerances, each solved with and without crossover, 6,000 solves,
2,512 measured; scratch/explore.log): 32 repairs on 16 models (8 took the second answer, 8 kept the first; of those 8 the simplex answers `.infeasible` on 4 and `.optimal` on 4). The origin is presolve's
singleton-row rule (it takes the row's value within the tolerance), older than this group.
Smallest repair (not built): treat a second `.infeasible`/`.unbounded` as the answer; `Simplex.solve` returns
these only after its own certificate check. The record then has no point and no duals, `crossover` holds the ray.

### 2. High (RAN): a wrong dual of a model that presolve solves alone passes
CP, `byBounds` (two finite bounds give `.fixed`, no sign is wrong) and no complementarity; IP, the `.solved` branch.
Test `aWrongDualOfAModelThatPresolveSolvesAloneIsFound`: min x, 2 <= x <= 8 as a row, 0 <= x <= 10, `.flipDual(step: 0)`.
`InteriorPoint` returns `.optimal`, y = -1, d = 2 at x = 2, no event; `Simplex(.dual)` with the same hook measures dual 1,
complementarity 2 and repairs. Same for the maximization and for two rows, with either crossover (6 of 6). This is the
one path where a point without a basis can be wrong at all (see 3), and nothing else checks it there. By reading, the
primal side has the same gap: a boxed column fixed at the wrong bound is feasible and has no wrong sign.
The row says "any other point by the primal and dual parts only": built as the row says; the row is too weak for a vertex.
Smallest repair: in `.solved`, measure with `pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: [])` as
`Simplex.solve` does; or ask `InteriorPointCheck` (the duality gap), which is in the target.

### 3. Medium (RAN): without crossover a wrong postsolve is never repaired
IP, `answerRejection` in the acceptance and after convergence, before `certified`. Test
`withoutCrossoverAWrongPostsolveIsRepaired`: 0 of 12 hooked planted instances repaired; all end `.numericalFailure`
after 17 to 20 iterations (clean 8 or 9), with texts that blame conditioning or the point, 0 measured. That older test asks
more than the step's measure (absolute limits and the gap), so for an interior point the measure cannot find anything
beyond rounding at the edge; the same holds for the interior point returned beside a crossover that did not end optimal.
No wrong answer comes out: the solve fails loudly. Row clause "any other point ... the repair" has no effect there.
Smallest repair: where the refused iterate is acceptable on the reduced problem, go to the repair; or say in the
comment and the row that such a point is refused, not repaired.

### 4. Medium (RAN): `crossover: .none` can return a vertex with a basis
IP: `Crossover.none` is documented as "a point, with no vertex and no basis", `InteriorPointAnalysis.crossover` as "when
crossover ran". Test `withoutCrossoverTheAnswerHasNoVertexAndNoBasis` (a repaired model solved by presolve alone).
Smallest repair: one sentence in each of the two comments.

### 5. Low (RAN): the kept answer lacks the second solve's warnings
CP, the `else` branch: `second.warnings` and `second.defenses` are dropped, while the listener hears the warnings (§4.2: the warnings of
both engines; step 4 lists them). Test `theKeptAnswerListsTheWarningsOfTheSecondSolve`, by a direct call.
The second solve's pivots are not in a kept record either (read).

## The row against the code
| Clause | |
|---|---|
| the same check in `InteriorPoint.solve` | met: the four returns that can be optimal go through it |
| a crossover vertex measured with its basis | met (all four parts; a basis without basic entries is found: confirmation) |
| any other point by the primal and dual parts only | met as written; weak (2) and without effect without crossover (3) |
| the same repair | not met for a certified claim (1); differs from step 4 for near answers (below) |
| `Simplex(.dual, presolve: false)` from `.primalPoint(expanded)` | met, at the solve's tolerances, in the time left |
| no event on 30 planted instances | met (28 measured, 2 answered without presolve) |
| with the hook one event, objective within 1e-7 of the simplex's | met on the 28 measured, default crossover |

## Open choices
- Test in a file of its own in the interior-point target: keep.
- 28 of 30, two answered without presolve: keep; nothing was postsolved there.
- Primal part and dual part by the bounds: keep for an interior point, not for a model presolve solved alone (2).
- Default tolerances: keep. No false alarm at 1e-9 to 1e-4, equal and unequal.
- Not listed by the author: step 4 does not repair a miss the reduced answer already had (a near answer of §4.2), step 6
  does. Only reached by handing in such an answer (`demonstration_aNearAnswerIsSolvedAgain`); there the result was better.
  Not a finding; the two engines should follow one rule.
- Not listed: the second solve is scaled (the simplex's default, whatever `InteriorPoint.scaling` says), step 4's is not.
  The row asks for this call.

## Sound
- No false alarm: planted instances at four tolerance sets, both crossovers, scaling on and off (exploration 304 checks on
  20 instances; the kept test has 10). In the 3,000 edge models every repair printed had a primal miss above its limit.
- The sign rule by bounds (lower only, upper only, free, fixed, rows, both senses) and both edges (0.99 and 1.01 limits),
  absolute to 1 and relative beyond; NaN gives an infinite violation.
- A maximization comes back with duals in its own sense. No time left: the first answer unchanged, one event, warned.
- `presolve: false` and an identity presolve are not measured. The hook does not reach the second solve.
- The basis matters: of 28 wrong duals of the row's family the bounds alone would pass 3.

## Mutants (one build, `mutants.log`; the sources were put back and built clean afterwards)
| Mutant | the step's suite | this review's |
|---|---|---|
| M1 a second answer with a violation of its own is taken | survives | survives |
| M2 the duals of a point not flipped for a maximization | killed (`anInteriorPointIsMeasuredByItsPrimalAndDualParts`) | killed |
| M3 the second solve gets the whole time limit again | survives | killed (`withoutTimeLeftTheFirstAnswerIsKept`) |
| M4 no warm start for the second solve | survives | survives |
The four were in one build: a survivor is one whose effect no red test shows. M1 needs a second solve that ends optimal
and still violates; none was found. No test of the step reaches the branch that keeps the first answer.

## Not checked
A release build; netlib with the hook; cancellation during the second solve; a problem with its own scale factors (read
only: the guard is there); the cost of the measure; the interior point as a node engine; the whole test target.
The bounds-only gap on the primal side (finding 2) is by reading.
