# The review of group CUT-12 (2026-12-17; Opus 5.5 · high, 193,258 tokens, 24.8 minutes). The reviewer's report, as received and saved by the session; its scratch files are beside this one

## CUT-12 review ("The loop")

**Verdict**
1. I found no wrong answers. About 6,300 fuzzed models (mixed, shifted, equality rows, wide scale, huge, fixed and free bounds, free rows, maximization, an objective constant, a start of −∞) gave no invalid cut, no bound above the optimum and no false `infeasible`.
2. The tests miss things. 6 of 26 mutants survive `CutTests`. Two of them change behaviour that matters: covers handed feasibility 0, which cuts an admitted integer optimum, and the loop going on after an infeasible round.
3. CUT-14 will need data the result does not carry: the bound of each round (CUT-14.4) and the duals or reduced costs of the last re-solve (CUT-14.2).

### Findings (most severe first)

**F1 — medium — test gap that hides a wrong answer.** `CutLoop.swift:205`, `feasibility: tolerances.primalFeasibility`. (ran)
- Mutant M21 sets it to 0. All 370 `CutTests` still pass.
- What M21 breaks: on max 8a+11b+6c+4d with 5a+7b+4c+3d ≤ 16 − 5e-8 over binaries, the point (1,1,1,0) is admitted at 1e-7 with value 25. Under M21 the loop cuts it off and the bound drops below 25.
- The as-built code keeps it.
- Killing test `reviewKillCoversKeepAnAdmittedPoint` in `pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewKillerTests.swift`: passes on the as-built code, fails on M21 with 3 issues.
- No test of the group checks a point that is admitted but not exactly feasible.

**F2 — medium — the stop on an infeasible round is not tested.** `CutLoop.swift:308`. (ran)
- Mutant M24 (`return stalled < stalledRounds`, dropping `!result.infeasible`) survives.
- `anInfeasibleCutLPIsReported` passes only because its second round finds no cut.
- Under M24 the loop keeps separating at the end point of an infeasible run and adds rounds; the counts and iterations come out wrong.
- Killing test `reviewKillAnInfeasibleRoundEndsTheLoop` (a stub separator that gives a new cut each round) expects 1 round. It fails on M24, which gives 3.

**F3 — medium — CUT-14 is blocked by the shape of the result.** `CutLoopResult` (`CutLoop.swift:136-155`). (read)
- CUT-14.4 must emit `.boundImproved` once per improving round, in increasing order. The result and `CutSummary` hold only the final bound and the before/after pair. There is no list of round bounds and no callback.
- CUT-14.2 takes "root objective, x and reduced costs from its last re-solve". The result has no `y` and no reduced costs.
- CUT-14 lists only `BranchAndBound.swift` as its file. It will have to change `CutLoop.swift` or solve the LP once more.

**F4 — low — `minEfficacy` is not tested as passed on.** `CutLoop.swift:201`, `:205`. (ran)
- Mutants M19 and M20 hard-code 1e-5 for the Gomory and the cover separator; both survive.
- `theSeparatorsAreTheOnesSwitchedOn` only ever uses the default.
- Killing test `reviewKillEfficacyIsPassedOn` (efficacy 0 and 0.3) kills both.

**F5 — low — separation is not under the gate and costs more than the re-solve.** (ran, debug build only)
- On a generated 600 × 900 model (5 entries per column, integers in [0, 3]), one round's time outside the re-solve:

  | Part | Time |
  |---|---|
  | Gomory separation, 100 rows tried | 0.83 s (1 cut; 98 refused `.cleaned`, 1 `.fraction`) |
  | Propagation | 0.022 s |
  | Bounds of [A −I] | 0.0014 s |
  | Covers | 0.0025 s |
  | Pool and selection | 4e-5 s |
  | `augmented` | 0.002 s |
  | Re-solve, for comparison | 0.15 s |

- The full loop there: 6 rounds, 7 cuts, 7.8 s.
- On 2000 × 3000: separation took 2.7 s and all 100 rows were refused (the root solve alone took 187 s in debug).
- Nothing in it is quadratic: it is O(limit · (nnz + m + n)) per round. But the time goes into deriving dense cuts that are then thrown away (the cost sits in CUT-07), and the loop pays it every round.
- The deadline can be overrun by one separation plus one propagation.

**F6 — low — `rootBoundBefore` against CUT-14.5.** `CutLoop.swift:318`. (read, inference)
- `rootBoundBefore` is the `objective` handed in.
- The parameter doc tells the caller to pass "the checked bound of the root LP". If CUT-14 does that, CUT-14.5's check (`analysis.root.objectiveValue` equals `rootBoundBefore` to 1e-9) fails wherever the box penalty separates the checked bound from the objective.
- Either the doc should tell the caller to pass the objective, or CUT-14.5's test is wrong.

**F7 — low — two stall cases.** `CutLoop.swift:306`. (read)
- If the bound stays at −∞ (a start of −∞ and every round's `dualBound` nil), `−∞ − (−∞)` is NaN. The round is then not stalled and the counter resets, so the stall rule never fires and the loop runs to `maxRounds`.
- If the start bound is above every round's bound, every round counts as stalled, so the loop stops after 3 rounds however much the LP objective rises.

**F8 — low — doc sentences stated as fact that are unproved.** (read)
- `CutLoopResult.bound` "A lower bound on the optimum of lp": it rests on L4 (the box) and on an `objective` that is "a bound up to rounding only". This is the known issue, but the sentence states it flatly.
- `CutLoopResult.infeasible` "The cuts hold at every integer point, so the integer problem has none": the cuts hold at exact integer points, not at every point the search admits, and the infeasibility is the engine's verdict at its tolerance.
- Row CUT-12.1's "(they hold at every feasible point)" is wrong. The code doc's "integer points" is right, and more precisely it is "points the incumbent rule admits".

**F9 — low.** (read)
- Cut rows are named `cut<k>`, so a model with its own row named `cut1` gets a duplicate name.
- `GomoryRefusal`, `CutSummary.gomoryRowsRefused` and the public mutating `count(refused:)` add public surface that §6.8 does not list.

### Answers 1–7

**1. Code against the rows and §6.3**
- CUT-12.1 to 12.5 are met.
- The propagation is lazy: it runs once, inside the first round after `gate.check`, and only when Gomory cuts are on. It uses `10·nnz` work, which matches §8.8. On `.infeasible` the problem's own bounds come back; a crossed column gets its own pair.
- The re-solve budget is 4 · max(1,000, 10·(m+n)) of the augmented LP.
- §6.3's dropping of slack cuts is left to CUT-13, as planned.
- Doc comments: see F8. The rest checked true, including "`lpIterations` counts a thrown-away run" (M17 is killed).

**On the choices the session made**
- `tolerances` without a default: right.
- `objective` in the minimization form: fine, but see F6.
- The sense of the two root bounds: consistent with `CutSummary`.
- Counting finished rounds only, and an infeasible round counted as finished: consistent with each other.
- `.numericalFailure`, `.unbounded` and `.cutoff` ending like the budget: fine.
- How the loop ended is not in the result: acceptable for CUT-14.3, which needs only `infeasible`; the per-round bounds and duals are the real gap (F3).
- Stall measured on the bound after the round: the mutant using the bound before (M10) is practically equivalent.
- Covers cut with the LP's own bounds: costs strength only. For example, a column of upper bound 40 that the rows bring to 1 never becomes a binary for the covers. Not measured.
- `GomoryRefusal` public: F9.

**2. Validity (ran)**
- Fuzz in `pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewFuzzTests.swift` (`FUZZ_COUNT`, `FUZZ_KINDS=hard`). Seeds come from `model(k, kind:)` and `model2`.

  | Fuzz set | Models solved | With a round | Gomory cuts applied | Covers applied | Infeasible loops | No integer point | Worst bound excess (rel.) |
  |---|---|---|---|---|---|---|---|
  | Kinds 0–2: mixed with 1–2 continuous columns; negative and shifted lower bounds; equality and range rows; fractional sides and coefficients; coefficients 1e-3 to 1e3; a column of upper bound 40 the rows bound; sides off by 0.5 | 4,265 | 1,252 | 2,229 | 81 | 97 | 123 | 1.2e-8 |
  | `hard` kinds: integer column bounds of 1e6, 1e9, 1e15 or 1e20 capped by a row; fixed columns; free rows; a free continuous column tied by an equation; continuous bounds of ±1e7 | 2,000 | 284 | 549 | 8 | — | — | 6e-13 |

- Every model had a random sense and objective constant, and was run from its objective and from −∞.
- The reference was `IntegerEnumeration` for pure models. For mixed ones, `mixedOptimum` does not exist in TestSupport, so I enumerated the integer assignments and solved the continuous LP for each.
- For each assignment, the restricted LP with the cuts kept the same optimum to 1e-6.
- Result: 0 cuts violated by more than 1e-7 (worst 0.0), 0 restricted optima lost, 0 false `infeasible`.
- The exactness of the propagated bounds (read from `Propagation.swift`): they are looser than exact. Integer bounds are read out by τ and continuous ones by the row's allowance, so the Gomory derivation stays valid at exact integer points. F1 is the one place where the tolerance decides, and the as-built code is right there.

**3. Ways the loop ends (ran)**
- In every fuzz run: `basis.status.count == n+m`, basic count == m, `lp.m == m0 + cuts.count`, row names unique, applied == cuts. 0 failures.
- The ends covered by the group's tests: no round, `maxRounds`, infeasible, budget, numerical failure, stall, a stop before a round, a stop in a re-solve.
- On infeasible, `x` and `basis` are those of the infeasible run, as documented.
- The loop cannot run forever: every `true` return adds a round, capped by `maxRounds`. The deadline overrun is F5.
- A stop in the last round's re-solve: read only, it follows the same path.

**4. Stall**: F7. With `dualBound == nil`, the bound is unchanged and the round counts as stalled (unless the bound is −∞). Bounds that go down count as stalled through the max. Near 0 the threshold is 1e-4 absolute, tested. Huge bounds: the threshold is relative, fine.

**5. Determinism (ran)**: bit-identical results (x, basis, bound, cuts, LP) on all 6,265 fuzz models with `threads = 1` against nil.

**6. Cost (ran, debug)**: F5. The separator dominates, not the loop's own code.

**7. Mutants**: 26 on `CutLoop.swift`, plus a baseline that passes. 20 killed by `CutTests`:

| Mutant | Killed by |
|---|---|
| M01 no propagation | `aRoundIsMadeOfItsParts`, `propagatedBoundsCanCostTheCutOfARow` |
| M03 crossed rule | `aColumnWhosePropagatedBoundsCrossKeepsItsOwn` |
| M04 `maxRounds` `<=` | `theLoopStopsAtMaxRounds` and others |
| M05 budget round kept | `aResolveAtItsBudget…`, `aResolveThatFails…` |
| M06 infeasible round not kept | `anInfeasibleCutLPIsReported` |
| M07 no max of bounds | `theLargerBoundIsKept`, validity test |
| M08 stall no reset | `aRoundThatMovesTheBound…` |
| M09 stall count `<=` | the stall tests |
| M11 no gate check | `aStopInsideTheLoop…` |
| M12 catch rethrows | both stop tests |
| M13 numbering | `theResultBelongsTogether…` |
| M14 separated counts | `aRoundIsMadeOfItsParts` |
| M15 refusals dropped | `aRoundIsMadeOfItsParts` |
| M16, M26 root bounds' sense | `oneRoundRaisesTheBound`, `theLargerBoundIsKept` |
| M17 `lpIterations` | `aResolveAtItsBudget…` |
| M18 limit | `theSeparatorsAreTheOnesSwitchedOn` |
| M22 `.infeasible` propagation used | `contradictoryRows…`, validity test |
| M23 `iterationLimit` dropped | `aResolveAtItsBudget…` |
| M25 applied counts | several |

Survivors:
- **M19, M20** (efficacy): killed by my test (F4).
- **M21** (cover feasibility 0): killed by my test (F1).
- **M24** (go on after infeasible): killed by my test (F2).
- **M02** (propagate on the LP with cuts every round): equivalent on 52 models with my test `reviewKillPropagationOnceOnTheGivenLP`, which does not kill it. Not a finding.
- **M10** (stall threshold on the bound before): near-equivalent. Not a finding.

Logs are in `/private/tmp/claude-501/s/522377819227/scratchpad/review/work/mut/` (`summary.txt`, `killsummary.txt`). `CutLoop.swift` was restored after the mutants (diff is empty).

### Not checked
- Release-build timings.
- The Lean file was not recompiled.
- No targeted test of a stop inside the last allowed round.
- Fuzz models were at most 6 columns and 5 rows; nothing big for validity.
- I did not tabulate how many rounds each fuzz model ran, so I cannot say how much "cuts of cuts" (several rounds deep) was covered.
- No model with an equation whose integer points are admitted only at the tolerance, beyond F1's knapsack.
- Whether the `.unbounded` and `.cutoff` re-solve outcomes can happen (read only).

Scratch files left in the package copy: `pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewFuzzTests.swift`, `ReviewKillerTests.swift`, `ReviewCostTests.swift` (the last runs only when `COST_SIZE` is set).
