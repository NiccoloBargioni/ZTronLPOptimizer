# Closing review of group STB-05 (dual phase 1 by the boxed subproblem, STB-05.1 to STB-05.7)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Fable 5.2 · xhigh, as the row of STB-05.7 names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.7` (its paths under `tree/` are that snapshot's) and the group's diff. Its scripts (a Python re-implementation of the dual loop and of phase 1, with numpy) are in `models/` beside this file. The repair of the stall on `israel` it was told of (a limit of phase 1's own with the fallback from where phase 1 left) had been replaced, before this report arrived, by the one its finding 1 asks for: the fallback restarts from the basis the start was entered with.*

---

**7 findings: 3 defects, 1 unsound claim, 2 test gaps, 1 wording. 6 are NEW; 1 extends the known israel finding (a third failing setting, and the cause).** Rows STB-05.1 to 05.6 are built as they and §4.5 say, and the six fix cycles are in the snapshot. The group as a whole falls short of §4.5 and its rows in three places:
- the fallback of §4.5's last sentence is reached only through a test's hook (known);
- row STB-05.7's "Done when" is not met (the simplex target fails in `PhaseOneStallFindingTests`);
- "an `.incremental` start never enters phase 1" is a measurement, and it was made on node LPs of another kind than branch and bound's (finding 4).

I ran no Swift. "Computed" below means a Python re-implementation of `runDual`, `runDualPhaseOne` and the two installs with numpy linear algebra (`dualsim.py`), not the package. It reproduces four of the author's measurements on netlib, without presolve and scaling:
- israel's objective is −1 within the first 100 pivots and never moves;
- `.onStall` ends israel's phase 1 after 1,335 pivots (measured 1,325);
- the ±1e6 start from the all-logical basis ends optimal at −896,644.82 after 242 pivots (measured 228);
- stocfor1's phase 1 takes 125 pivots, 0.55 × (m + n).

Line numbers are the snapshot's, under `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-7-group/tree/`; "Dual", "Driver" and "Primal" are `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `+Driver.swift` and `+Primal.swift`. Scripts are in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-7-group/work/`.

## Findings, most severe first

**1. NEW · defect. The ±1e6 fallback starts from the basis phase 1 stopped on; after a stalled phase 1 that is the stalled basis, and the boxed run stalls on it too.**
- **Where:** Driver:1183-1190 (the install follows `runDualPhaseOne`'s return directly); Dual:272.
- **Why it matters now:** `REPORT.md` says a limit with the fallback behind it "would solve this case: the fallback needs 228 iterations". That 228 was measured with the hook at 0, the one value where the two bases are the same.
- **Scenario** (computed, `israel_fallback.py`, `israel_fallback_clean.py`): israel, `.off`, phase 1 stopped after 1, 5 or 316 (= m + n) pivots.
  - Handed on: one dual infeasibility (the logical of row B174, d = +1) and 136 of 142 nonbasic reduced costs at 0.
  - The boxes put that logical at −1e6. The boxed run's objective is −1,000,000 at every sample for the next 5,684 to 19,684 pivots, and the run ends at the iteration limit.

  | Setting | ±1e6 run from phase 1's basis | ±1e6 run with the entry basis put back |
  |---|---|---|
  | `.off` | no end | optimal after 242 |
  | `.onStall` | optimal after 1,210 to 1,309 more (316 + 1,309 is more than today's 1,499) | optimal after 242 |
  | `.always` | optimal after 289 more | not computed |

- **Should return:** optimal, about 228 pivots after the fallback begins.
- **Test:** `theFallbackSolvesIsraelFromWherePhaseOneStopped`. israel with `Simplex(.dual, perturbation: .off, maxIterations: 5_000, presolve: false, scaling: .none)`, through `dualRun(lp, strategy, phaseOneIterationLimit: 1)` and `: 316`. Assert `status == .optimal && installs == 1`.
- **Smallest repair:** keep `head` and the statuses of the call. When phase 1 ends at a limit of its own, put them back (one refactorization) before `installArtificialBounds`.
- **Cost to a healthy case:** a phase 1 that was only slow loses its pivots. To spare it, put the basis back only when the subproblem's objective did not grow.

**2. KNOWN for `.off` and `.onStall` (STB-05.7's finding); NEW for `.always` and for the cause · defect. Under the boxes `perturbation: .always` behaves as `.off`: israel ends at its cap.**
- **Where:** Dual:318 (excluded at the start), Dual:605 and 620 (both stall rules ask for `.onStall`).
- **Traced:** these are the only readers of the setting in `runDual`, so an `.always` run makes the `.off` run's pivots. That is the author's 5,000 of 5,000 pivots in phase 1 and `noSolution(stoppedBy: .iterationLimit)`. Before the group the ±1e6 run perturbed at its start. `phaseOneEndsOnIsrael` has no `.always` argument.
- **Cause** (computed, `trace_israel.py`, `israel_bland.py`):
  - Row B174 is the cost row but for five columns. Under the boxes its logical holds the subproblem's objective, −3,593 in a box [−1, 0], so it is the most violated row and is taken first.
  - Its ratio test is an 84-way tie at ratio 1. The dual step of 1 makes all 84 reduced costs 0 at once, and the logical leaves at −1 with d = +1: the one infeasibility left, objective −1.
  - From there every ratio test ties at 0. Of the next 599 pivots, 100 have a dual step of exactly 0 and 499 one under 1e-9.
  - Nothing breaks the ties. There is no perturbation. Bland's rule needs an exact repeat of basis and at-upper set among 64, which happened once in 3,000 pivots because the long step flips 6.7 columns a pivot on boxes of width 1.
- **Ruled out:**
  - `rowMax` and the [0, 0] boxes: israel has no boxed or fixed column or row.
  - The steepest-edge weights: with weights of 1 the stall is the same.
  - The subproblem as such: with Bland's row choice from the first pivot, phase 1 ends `.dualFeasible` after 5 pivots and never touches B174. The stall is the plateau the first pivot enters.
- **Test:** add `.always` to the arguments of `phaseOneEndsOnIsrael`.
- **Smallest repair:** let `.always` perturb under the boxes by dropping `!phaseOneBounds` at Dual:318. `theSubproblemIsNotPerturbedAtItsStart` then asserts the opposite.
  - Computed (`israel_repair.py`, `israel_totals.py`, `netlib_phase1.py`): israel's phase 1 ends `.dualFeasible` after 125 pivots (148 to 371 with three other seeds), with nothing left on the true costs. With phase 2 the total is 258, against 242 for the ±1e6 start.
  - The six healthy netlib runs take 11, 17, 95, 116, 78, 118 pivots against 12, 20, 82, 125, 78, 118 unperturbed.
- **Cost to a healthy case:** the verdict is taken after the true costs are back, so a perturbation residue above 1e-7 would read `.dualInfeasible` and send the run to the primal method. That happened in none of 14 computed runs.

**3. NEW · test gap. Nothing takes a node's bounds through the removal.**
- **Where:** Dual:192-193.
- **Mutant that passes every test:** `lower[j] = j < n ? lp.xl[j] : lp.rl[j - n]` (and the upper line alike), which restores the problem's bounds in place of the true ones.
- **Why it survives (traced):** `theBoxIsChosenByTheTrueBounds` stops after the install, none of the 2,273 node LPs enters phase 1, and every other `.incremental` start in the suites is from an optimal basis.
- **What it would do:** a node that did enter phase 1 would be solved on the root's bounds from the removal on, with every flag down.
- **Test:** `aNodeThatEntersPhaseOneKeepsItsBounds`.
  - Model: minimize −x + 2y, x − y ≤ 1, x + y ≥ 1, x, y ≥ 0, no scaling.
  - Call: `run(method: .dual, warmStart: .incremental(parent: Basis.allLogical(for: lp), changes: [BoundChange(column: 1, lower: 0.25, upper: 3)]), cutoff: nil, iterationLimit: 100, …)`.
  - Assert: `.optimal`, x = (1.25, 0.25), objective −0.75, `phase1Iterations > 0`, no install, `lower[1] == 0.25 && upper[1] == 3`.
  - The mutant returns (1, 0) and −1, the root's optimum (`node_bounds_test_numbers.py`, exact).
- **Repair:** the test only; the code is right.

**4. NEW · unsound claim. The walk's node LPs are whole solves, not "each solved as branch and bound solves it".**
- **Where:** `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift:892-900`, `:927`.
- **Traced:** the walk calls `run(…, cutoff: nil, iterationLimit: nil)`, so every node ends with the refinement pass (Driver:525): a fresh factorization, and pivots at 1e-10 wherever a reduced cost was only within 1e-7.
- Branch and bound always passes an iteration limit (`TreeSearch.swift:184-187`, `:544-546`; `NodeLPStrategy.swift:210-213`), so none of its node LPs is refined.
- **Consequence:** the route into phase 1 that the review of STB-05.5 names for a healthy parent (a reduced cost inside the band that the child's factorization pushes past it) is the one refined parents cannot show.
- **Other differences from a real search:** 20 of the 40 models have every column boxed and only ≤ rows; there is no cutoff; one engine; about 60 node LPs a model.
- **Test:** the same walk through `Simplex.solveNode` with `iterationLimit: max(1_000, 10 * (m + n))` and a cutoff, counted as now.
- **Repair:** change the sentence or the call. No cost.

**5. NEW · defect (an old line at a new place of call; low). After a phase 1 that stopped, `installArtificialBounds` moves nonbasics onto ±1e6 that nothing asks to move.**
- **Where:** Dual:98 (`d[j] >= 0 ? .atLower : .atUpper`: no tolerance, and no regard for which end is the true bound).
- **Scenario** (computed, `israel_artificial_placement.py`): israel, phase 1 stopped after 316 pivots.
  - 1 nonbasic is dual infeasible beyond the tolerance, yet 72 of 142 go onto an artificial bound.
  - 56 of them are row logicals that `removePhaseOneBounds` had just put on their true upper bound, with a reduced cost of 0 up to rounding.
  - The largest basic value is then 8.4e7. From the all-logical start, the 24 placed are exactly the 24 that are dual infeasible.
- **Test:** `theFallbackMovesOnlyWhatIsDualInfeasible`. A family LP with the hook at 3; after the install, every nonbasic with |d| ≤ the dual tolerance sits where the removal left it.
- **Smallest repair:** a nonbasic whose reduced cost is within the dual tolerance keeps its status.
- **Cost to a healthy case:** from the all-logical start, only a reduced cost in (−1e-7, 0) is placed differently; STB-05.6's differential record may change there.

**6. NEW · test gap. Nothing shows that phase 2 and the primal hand-over run under the run's cap and not under phase 1's limit.**
- **Where:** Driver:1180, 1182.
- **Mutant that passes every test:** `iterationLimit: limit` in either call.
- **Why it survives (traced):** in every test with the hook, phase 1 stops at it or the hook is at least what is left of the cap. It is hook-only today; with a limit of phase 1's own it is every run.
- **Test:** `phaseTwoRunsUnderTheRunsCap`. A family LP whose run makes p phase-1 pivots and at least 2 more; hook p + 1, cap 10,000. Assert `.optimal`, the same iteration count as without the hook, no install.

**7. NEW · wording.**
- `Sources/ZTronLPSimplex/Simplex.swift:35`: `.always` is documented "From the first iteration." That is not so under the boxes.
- `DualPhaseOneTests.swift:688-689`: "That phase 1 ran is what its iterations and the absence of the ±1e6 boxes say". `phase1Iterations` also counts the primal method's own phase 1 (Primal:746, 780), and both models start primal infeasible, so a run sent straight to the primal method shows the same two numbers.
- Row STB-05.3: "a stall may still perturb" holds under `.onStall` only.

## Found sound

- Every normal return of `runDualPhaseOne` leaves true bounds, true costs, both flags down, a factored basis with its x_B and d, and no dual ray (Dual:264-275).
- A stop or failure under the boxes ends on the true bounds in every pass: `conclude` (Driver:1368), `leaveFace` first when a face is in place (Driver:530, 536), `refine`'s own catch (Driver:914), and the next run's `prepare` (Driver:407).
- No claim leaves phase 1. `.unbounded` comes only from the primal method through `unboundedIsVerified` (Driver:497), and `.infeasible` through `certifyInfeasibility` (Driver:506).
- The boxes are read from the true bounds, a node's included (Dual:146), and restored to them (Dual:192).
- The cutoff is not read under the boxes (Dual:359), is the run's in phase 2 (Driver:1180), and is absent in the primal hand-over.
- In branch and bound, the third attempt starts from the root state, which stays dual feasible (`TreeSearch.swift:183`).
- A probe stopped in phase 1 hands on the checked bound of its multipliers (`NodeLPStrategy.swift:183`). `outcome.dualFeasible` is read by nothing in `Sources`.
- `refine`'s dual pass starts dual feasible on the d it measured (Driver:892). Any end but optimal puts the start back (Driver:909-924).
- The hash after install and removal is what `rebuildHash` counts (Dual:155-157, 198-200).
- `cap − iterations` is evaluated only under the hook, and a start entered past the cap returns at once (Driver:1175-1184).
- The two unbounded models check exactly (`unbounded_models.py`):
  - subproblem minima −1/2 at (1/2, 1/2) and −1 at (1, 1, 0);
  - handed-on points (1, 0), feasible, and (0, −1, 0), not;
  - ray (1, 1).
- The family has 20 LPs (k = 0…20 without 17), 9 scaled and 5 with ranged rows.
- The report's sums hold:
  - 1,809 + 464 = 2,273;
  - 4,790 − 3,291 = 1,499 and 3,357 − 3,129 = 228;
  - 163 + 172 = 335;
  - 328 + the 3 tests of STB-05.6's fix cycle = the record's 331.
- "Enters phase 1" in the walk repeats the start's own lines in order (prepare, factor, values, duals, flips, remaining above the tolerance, primal infeasible), so an entry with no pivot would be counted.
- Lean against code: `boxLo`/`boxHi` is Dual:146-151, `place` is Dual:154, the removal by sign is Dual:197, and the verdict is `DualOK` at the dual tolerance (Dual:273-275). The Lean file does not model that the dual method reaches the subproblem's optimum.
- Healthy netlib phase-1 runs (computed): 12, 20, 82, 125, 78, 118 pivots, all `.dualFeasible`; the largest is 0.55 × (m + n).
- The six fix cycles are in the snapshot as recorded: `SimplexEngine+Crossover.swift:58`; `SimplexEngine.swift:38-41`, `167-169`; Dual:88-91, 127, 174-188, 220-225, 238-240, 255-258; Driver:1151-1157, 1198-1202.

## On the israel repair

- **As described, it does not solve israel under `.off`**, and it makes the default slower than today (finding 1). The fallback has to start from the basis phase 1 was called on; then it is 316 + 228.
- **The number.** m + n is 1.8 times the largest healthy run of seven (stocfor1, 125 of 228) and has not been measured on the panel. On israel it spends 316 pivots on a stall that begins at pivot 2.
- **Budget against stall test.** The subproblem's objective only grows and is at most 0, so "no growth for W pivots" tells a stalled run from a slow one, which a count cannot. Keep m + n as the backstop that §13.6 asks for. For m + n above 1,000, say which fires first: the budget or the 1,000-pivot perturbation.
- **A healthy but slow phase 1.** As built, the fallback keeps its pivots but pays finding 5's placements. With the entry basis put back, it loses at most m + n pivots.
- **Perturbing instead.** I would perturb wherever the strategy allows it:
  - at the start of the subproblem, israel takes 125 pivots in phase 1 and 258 in all, and the healthy runs are unchanged;
  - with a stall window of 100 under `.onStall`, 379 and 518;
  - `.off` cannot be perturbed, so it needs the stall test and the restart.

## For the owner

- Should the subproblem's costs be perturbed (at its start under `.always` and §4.6's `.automatic`, on a short window under `.onStall`)? That reverses STB-05.3's "solved on the costs as they are". israel's start has 53 of 142 reduced costs at 0, 37%.
- After a perturbed subproblem, should the verdict be taken on the true costs (today), or on the perturbed costs, carried into phase 2 and removed by `drive`'s clean-up?
- Should the fallback start from the basis phase 1 was called on, or from where it stopped?
- From what is the phase-1 budget set, and does it get its entries in §4.9 and §13.6?
- What is §4.5's acceptance? The start through phase 1 took more iterations on every corpus measured (family 335 against 326; netlib without israel 3,291 against 3,129; slower in 9 runs, faster in 1). The size of the values is measured nowhere but in two demonstrations.
- Should a boxed nonbasic whose reduced cost is within the tolerance, exactly 0 included, go back to the bound it was on before the boxes? This extends the question from the review of STB-05.2, for warm starts.
- Should row STB-05.7's sentence become the measured one, measured on `Simplex.solveNode`?
