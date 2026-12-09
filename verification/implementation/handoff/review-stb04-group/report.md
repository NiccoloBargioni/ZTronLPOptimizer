# Closing review of group STB-04 (absolute violations and refinement to the rounding floor, STB-04.1 to STB-04.8)

*Saved by the session that built STB-04.8, from the reviewer's final message (sub-agents return
their findings as text). The text below the next rule is the reviewer's, unchanged. Fable 5.2 ·
xhigh, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-04.8`
(`Sources`, `Tests`) and the group's diff of those folders (20 files, 3,351 lines); 467k tokens,
77 tool calls, 24.4 minutes. Its four Python scripts are under `models/` beside this file. The
paths it gives under `/private/tmp/.../review-stb04-group/tree` are that frozen copy: read them
as the same paths under `refs/steps/STB-04.8`.*

---

**Counts.** 6 findings: 2 defects, 1 unsound claim, 1 test gap, 2 wording. 4 are NEW (findings 2, 3, 5, 6) and 2 are KNOWN (1, 4). Of the 34 review findings the journal counts as open, 30 still stand and 4 no longer do.

Read-only: no Swift, no build, no git. Arithmetic was redone with `python3 -I`; the four scripts are in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/work/`.

**Paths.** The snapshot root is `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree`. Labels used below:
- [D] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`
- [S] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPSimplex/Simplex.swift`
- [C] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPCore/Model/CompiledLP.swift`
- [V] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPCore/Model/Violation.swift`
- [IP] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPInteriorPoint/InteriorPoint.swift`
- [BB] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPBranchAndBound/BranchAndBound.swift`
- [N] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`
- [RT] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Tests/ZTronLPSimplexTests/RefinementTests.swift`
- [CT] = `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Tests/ZTronLPInteriorPointTests/CrossoverRefinementTests.swift`

## Findings, most severe first

**1. KNOWN (review of STB-04.7, finding 1) — defect. The loop moves the basic values after `refine` has judged the vertex, and on three of the four kinds of caller nothing compares them with a bound afterwards.**
- Where: [D]:775, :787, :865 (the loop); `conclude` [D]:1244 takes "optimal" as primal feasible.
- What the group-level trace adds:
  - `Simplex.solve` with scaling measures again ([S]:320, then the second run of §4.2).
  - The crossover does not ([IP]:411-414 goes straight to `postsolved`).
  - The root of branch and bound does not ([N]:198-201, :283; [BB]:294-305).
  - `Simplex(scaling: .none)` does not ([S]:320 is skipped).
  - There the answer is "optimal" with only the general ill-conditioning warning; `roundingFloorWarning` warns of rows only.
- Scenario: rows (1.3113825612459489, 0.7653535352582266) and (1.3162673499331454, 0.7682044123410995), both equal to 4.153472193008351 and 4.16894352454849, basis of both columns.
  - Computed in a Python model of the solve (`known_finding1_model.py`; LU with partial pivoting, not the engine's factorization): the computed vertex is (2.00000085287837, 1.9999985386494343).
  - Two calls return 6.5e-16 and 3.0e-16 and leave (2.0000025554698584, 1.9999956213717538), which is the exact vertex to 5e-17.
  - Column 2 moves by −2.92e-6 in the model; the engine's own failing test measured 2.55e-6.
  - With that column's lower bound on the computed value, the code returns "optimal" with the column 2.5e-6 to 2.9e-6 outside at a tolerance of 1e-7. It should return no basic value outside by more than the tolerance.
  - So the loop does not spoil the vertex: it shows that the accepted basis's exact vertex is outside the tolerance.
- Test: `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds` ([RT]:803) exists and is red. I propose no path-level test for the crossover or the root: a cold start does not reach that basis (the notes say so).
- Smallest repair: in `refineResidual`, copy the basic values first; after the loop, put them back when a basic value is not finite or is outside its working bounds by more than `tol.primalFeasibility`.
  - The finiteness test must be explicit: `primalInfeasibility()` lets a NaN pass, because `Swift.max(lower − NaN, NaN − upper, 0)` is NaN and `NaN > tol` is false ([`SimplexEngine.swift`]:699-700 in the same folder as [D]).
  - This also closes finding 6 of the STB-04.7 review.
  - Cost to a healthy case: m doubles copied and one O(m) pass. No answer accepted before STB-04.7 is refused; a vertex whose refinement crosses a bound keeps its unrefined values.

**2. NEW — unsound claim. The record's row measure, and the "exceeded by" of the warning, are a plain sum whose own rounding can exceed both the row's rounding floor and 1e-6.**
- Where: [C]:188-201 (`maxViolation`), through [C]:179-181 and `SparseCSC.multiply` (`/private/tmp/claude-501/s/550132051203/scratchpad/review-stb04-group/tree/Sources/ZTronLPCore/Model/SparseCSC.swift`:144-155). Read by [V]:35-37, [S]:652-655 and [S]:683-690.
- The engine refines its residual in double-double; the record then measures with a ruler coarser than the floor it is compared with.
- Scenario, computed in doubles and exact fractions (`measure_noise.py`): 47 columns fixed at 1, one row `wide`: 1e12·x0 + 0.1·x1 + … + 0.1·x45 − 1e12·x46 ≥ 4.5.

  | Quantity | Value |
  |---|---|
  | Exact activity | 4.5 + 2.5e-16 (the row holds) |
  | Plain column-ordered sum | 4.4989013671875 |
  | `violation.rows` reported | 0.0010986328125 (should be 0) |
  | Floor of the row | 0.0009765625 |
  | Relative rule allows | 2e5 |

  - So the warning fires for a row that holds: "a bound of row wide is exceeded by 0.0010986328125 …".
  - Mirror case: the same row with ≤ 4.499 is missed by 1.0000000000005838e-3 exactly and reported as 0, with no warning.
  - Wrong row: add `pair`, 1e12·x0 − 1e12·x46 ≥ 5e-4 (missed by exactly 5e-4). The warning names `wide`, which holds.
  - Error of the plain sum in floors of the row: 0.2 at 8 small terms, 1.03 at 41, 3.2 at 128, 12.8 at 512.
- Path, traced and not run: presolve fixes every column and accepts the emptied row within 1e-7·(1 + 2e12), so the answer is the record of `case .solved` ([S]:232-234).
  - Without presolve, the loop makes the engine's own logical exact and the record still reports the plain sum.
- Test: `theRowMeasureIsRightToTheRowsRoundingFloor` (`ViolationTests`), on the model above with x all ones.
  - `Violation(of: x, on: lp).rows <= lp.roundingFloors(at: x)[0]` (today 0.0010986328125 > 0.0009765625).
  - On the mirror row, `rows >= 1e-3 − floor` (today 0).
  - End to end: `Simplex().solve(lp)` carries no rounding floor warning.
- Smallest repair: sum the row activities of `maxViolation` in a compensated sum, and use the same activities at [S]:683.
  - Core cannot import `ZTronLPNumerics` (Numerics depends on Core), so it would be Core's own sum; `FarkasCertificate.swift`:29 has a private one.
  - Cost to a healthy case: that one pass is about 3 to 4 times dearer, once per record. `rows` changes in its last digits. Tests that compare a record with `maxViolation` stay equal, and the exact values 1e-3 and 2e-3 of the warning tests stay exact.

**3. NEW — defect, low (a value measured before it is changed). The number in `refine`'s warning "a violation of … remains" is measured before the pass and printed before the loop moves the answer.**
- Where: [D]:857-862, with the loop after it at :865.
- Same order as the other warning at [D]:823-830, which is mutant (c) of the STB-04.7 review's finding 5.
- Scenario: the model of finding 1 with costs (0, 0), so that the tightened dual tolerance is 1e-10, and the column's bound 5e-9 inside the computed value.
  - The vertex is feasible at 1e-7 and violates by 5e-9 at the tightened tolerance.
  - The pass has nothing to pivot on (both logicals are fixed) and gives up.
  - The warning names 5e-9; the answer is then moved 2.9e-6 outside (model, `known_finding1_model.py`; 2.55e-6 by the engine's measured move).
- Traced by reading plus the Python model. Whether this model takes that exit was not run.
- Test: `theViolationTheWarningNamesIsTheAnswers`: on that run, the number in the warning is at least the largest excess of a basic value after the run.
- Smallest repair: call `refineResidual()` before the two warnings and take their numbers from a fresh measure, or word them "before the final residual correction". No cost to a healthy case.

**4. KNOWN (review of STB-04.7, finding 5 a and b; notes of STB-04.8, "Shown by no test") — test gap. No test tells the residual loop from the rest of the pass on the crossover path, and STB-04.8's tests add nothing at the two exits already known to be unguarded.**
- Where: [CT]:109-129; [D]:775, :865.
- Both sides of [CT]'s bit-for-bit comparison run the same engine code, so a mutant of the engine is the same on both.
- Its two demonstrations (at most 1e-12 and 1e-11) are met by the pass's pivots and fresh factorization alone, by the notes' own numbers.
- Mutants that pass every existing test (by reading, not run):
  - the call at [D]:775 removed;
  - [D]:865 changed to `if !accepted { refineResidual() }`.
- What the tests do kill is a crossover that leaves the whole pass out: the recorded red run has 28 expectations in 3 tests.
- Test without a new hook: `aCrossoverThatKeepsItsBasisEndsOnTheRefinedVertex`. The by-hand crossover engine under `skipRefinement`, then `engine.refineResidual()`; on crossovers whose run with the pass has the same `head` and iteration count, `engine.x` is equal bit for bit and the loop moved it. This is the pattern of [RT] `aRunThatKeepsItsBasisEndsOnTheRefinedVertex`.
- The accepted exit needs a fault hook that leaves out the loop alone. That is test machinery, so the owner's word is needed.

**5. NEW — wording. Row STB-04.8 says the vertex is corrected "before `InteriorPoint+AnswerCheck` measures it"; nothing in that file measures a crossover vertex.**
- Where: `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md`:3133; [IP]:194-197 and :265 (`answerRejection` only with `crossover == .none`, on the interior iterate); [IP]:306-309 and :411-414.
- Scenario: any `InteriorPoint()` solve whose crossover ends optimal. The vertex goes from `engine.run` to `Simplex.postsolved` and into the answer; its only measure is the record's `violation`.
- No test: it is a sentence. The row's "Built" text should say "before `Simplex.postsolved` measures it" and not repeat the claim.

**6. NEW — wording (rule of §3.2, "every tolerance … is a named constant"). Two tolerances of the group are literals.**
- Where: the fall "by a factor of 4" at [D]:693 (`previous / 4`); the 4 of `4·ulp` at [C]:224.
- §4.9 lists `residualRefinementPasses` and `reportThreshold` only.
- Repair: two named constants with their comment, and two rows in §4.9. No cost.

## Known and confirmed still open

**Review of STB-04.1**
- 8 (four tests never seen red): stands.
- 9 (build with warnings as errors): no longer stands for the group's tree. It is recorded as run in a scratch copy at STB-04.7 and STB-04.8 (exit 0, no warning); never run in the checkout.

**Review of STB-04.2**
- 1 (scaled input without presolve mixes two spaces): stands ([S]:184, :792).
- 2 ("measured last" seen by no test): stands.
- 3 (no test that a simplex record without a point has no violation): stands.
- 4 (`case .solved` only checked at (0, 0)): no longer stands. `aLargeTermRowEarnsTheWarning` pins (0, 1e-3) on that record, and one value feeds both records ([S]:232).
- 5 (the switch's control covers three kinds of answer): stands.
- 6 ("`nil` without a primal solution" is ambiguous): stands.
- 7 (the enum's doc says "which has no feasible point"): stands.
- 8 (parts never red): stands.
- 9 (which problem under an incremental warm start): stands ([S]:184-189 against [V]:12-13).

**Review of STB-04.3**
- 2 (the root analysis with the interior engine is measured on the tightened copy): stands ([N]:313).
- 4 (a root point of the wrong length traps): stands ([BB]:242 from :304).

**Review of STB-04.4**
- 1 (presolve's wider rule: optimal, above the threshold, no warning): stands ([S]:230-234; failing test).
- 8 (an infinite coordinate, asymmetric): stands ([S]:679-682; failing test).
- 12 (cost on the warning path): stands ([S]:683-692).

**Review of STB-04.6**
- 1 (the row's claim is false in general): stands.
- 2 (the residual is returned before the correction): stands ([D]:644-666).
- 3 (a correction that is not finite): stands ([D]:663-664; it is finding 6 of the STB-04.7 review).
- 4 (mutants; an expectation that cannot fail): stands in part.
  - (a) no longer stands: in `aLargeTermRowIsMetAfterThePass` and the public demonstration, y is nonbasic at 1 (by reading, not run).
  - (b) to (d) were not re-examined.
  - (e) is now the repair the failing test of the STB-04.7 review's finding 4 asks for.
- 5 (trap of the bit-for-bit stop test): no longer stands; the loop is not on the stop path.
- 6: stands in part. `isFinite` is tested ([D]:693); the loop reads no floor.
- 7 (updated factors): stands (it is finding 4 of the STB-04.7 review).
- 8 (trap for STB-04.8): no longer stands; no call was added.
- 9 (five sentences of the doc comment): stands ([D]:628-643, unchanged).
- 10 (test comments: "math.fsum", "a millionth of its size"): stands ([RT]:229-231, :283).
- 11 (`before > 1000·floor`): stands.
- 12 (what the Lean file takes as given): stands.

**Review of STB-04.7**
- 1: stands (finding 1 above).
- 2 (a row's violation traded for a column's; the infeasible model loses its warning): stands.
- 4 (updates after an accepted pass): stands ([D]:687 asks for `hasFactor` only; failing test).
- 5 (three mutants pass): stands (finding 4 above).
- 6: stands (failing test).
- 8 (tolerances at 1e-10 get no correction): stands ([D]:739).

**Open in the notes, not review findings — all stand**
- The interior point's record never carries the warning ([IP]:414).
- `postsolved`'s warning does not reach a listener ([S]:794-797).
- No test sees which problem branch and bound measures on (mutant: `on: lp` at [BB]:242).
- The three failing tests of `LargeTermRowFindingTests`.
- `.noSolution` answers of the interior point that hold a point.

## Found sound

- **Signs and position mapping of `residualCorrection`** ([D]:644-666) against `computePrimals` and the logical form. In a Python model (`correction_model.py`), from a point off the vertex with a nonbasic structural at 3 and a nonbasic logical at 2, the calls return 8.667, 0, 0, the point ends on the vertex, and the nonbasic values are unchanged.
- **`twoSum`, `twoProduct`, `CompensatedSum`**: exact on 20,000 random pairs; the compensated residual of 2,000 cancelling rows is right to 1e-16 of a floor (`correction_model.py`).
- **Edge sentences of the DoubleDouble doc comments** hold in doubles (`doubledouble_edges.py`): the pair at the top of the range, 2^-500·2^-500, and the error 2^-1073 below the floor.
- **The loop** ([D]:686-696):
  - at most 3 calls;
  - a residual that is not finite ends it before the comparison;
  - a NaN cannot reach it;
  - a residual of 0 takes three calls that change nothing.
- **Where the loop is not called**: where the answer stands on the method's own iterates, and after a stop.
- **The factorization at the three sites** is of the current `head` (fresh at :775 and :787; after `refactorize()` at :856 it is the basis factored before).
- **`conclude` does not recompute the basic values after the loop**: the perturbation flags are false at the three sites ([D]:559-580, :836, :1068-1072).
- **Later readers**: objective and `bound` are taken from the corrected point; duals, reduced costs and the checked bound do not read it; a later warm or hot start recomputes the basic values.
- **Callers that end in the loop**: `Simplex.solve` ([S]:313), the second run ([S]:360), the crossover ([IP]:411-413), the root of branch and bound with either engine ([N]:200, :283).
- **Callers that do not**: nodes, probes, CP-SAT's LP.
- **STB-04.8's claim holds**: the group's diff has no source line of that step; `runCrossover` passes no cutoff, no iteration limit and default faults. The recorded runs: red 28 expectations in 3 tests, green 4 of 4, the interior target 83 tests with `InteriorIllConditionedTests` passing.
- **Record plumbing**:
  - every place that builds a record with a point sets `violation`, except the declared ones (`SimplexEngine.analysis(from:)`, an "infeasible" answer by default);
  - decorators and the erasure forward it;
  - no wrapper replaces the point;
  - no record has a violation without a point.
- **`postsolved` measures after the last change of point and status** ([S]:792 after :769-785).
- **Which problem is measured**: branch and bound and CP-SAT on the problem handed to `solve`; the interior point on its relaxation, which has the same bounds and rows.
- **The warning**:
  - `worst` equals the record's `violation.rows` (same activities, same maximum);
  - the row named is the first of the largest excess, with its own floor and the model's name;
  - `Violation.reportThreshold` is read; there is no literal 1e-6 in the group's sources.
- **Rules of §3.2**: no new `@unchecked Sendable`, no global mutable state, no unbounded loop in the group's sources.
- **Appendix A** lists the new public names.

## For the owner

- Which loop stays (the row's, or the one that keeps only measured points), and which repair of finding 1: the placement before the vertex is judged, or the put-back after the loop.
- Whether the record's measure becomes a compensated sum, or the floor is widened by the measure's own bound (finding 2).
- STB-08.3 runs three of its four instances with `InteriorPoint()`, whose record cannot carry the warning ([IP]:414 hands no `relativeRule`): its "or the record carries the warning" has no way to hold there.
- Whether a crossover vertex and the root of branch and bound get a check on the problem as given; today only `Simplex.solve` with scaling has one (§4.2).
- A fault hook that leaves out the residual loop alone, to close mutant (b) of finding 4.
- Rows STB-04.7 and STB-04.8 test "the largest rounding floor"; §4.3 and STB-08.3 say the row's own.
- The choices already recorded: the STB-04.7 review's findings 2 and 8, the STB-04.3 review's 2 and 4, the STB-04.2 review's 9, and §13.17 item 15 (`InteriorPoint` has no `.measured`).
