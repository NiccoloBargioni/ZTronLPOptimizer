# The review of group CUT-13 (2026-12-18; Opus 5.5 · high, 235,495 tokens, 21.8 minutes). The reviewer's report, as received and saved by the session; its scratch files are in `reviewer-files/`

The reviewer worked on frozen copies in the session's scratch folder, which it calls `V`: the
group's diff (`group.diff`, beside this file), the package before the group and a copy with the
group (`pkgr`). Where the report names a file under `V/`, the copy kept here is in
`reviewer-files/` (Swift and Python files with `.txt` added). The session's own account of each
finding, with what was verified and what was done, is in row CUT-13.4 of the specification.

## 1. Verdict
I found nothing that could give a wrong answer in the search: no critical or high findings. Dropping a cut by its basis status is sound in every way the loop can end, and on 3,001 results of wide scale it lost no more than about 1e-6 relative to a fresh solve of the LP with every cut.
The gaps are small. Six of my mutants survive the group's own tests: five weakened preconditions and kept-cut statuses, and "no dropping after a re-solve that failed". There is also a new crash path, and some doc sentences overreach or leave out the mechanism that actually loses value.
All four of the author's claims reproduced. On claim 3, HiGHS re-solves with `optimizeLp()`, not `run()`.

## 2. Findings

**F1 — low/medium, ran. Five mutants of the preconditions and the kept statuses survive the group's tests.** Lines are in `CutLoop.swift`:
- `bindingCuts` with both preconditions removed (M1, l.360–364). `bindingCutsStopsOnABasisOfAnotherProblem` still passes, but only because an index or range trap stops the process. It passes for a reason other than the one its comment gives.
- The status-count check weakened to `>=` (M2), or `0 <= m` removed (M3). A basis with an extra status, or `originalRows: -1`, then goes through silently.
- `droppingSlackCuts`: `n == lp.n` weakened to `<=` (M4), or `m + cuts == lp.m` weakened to `<=` (M5). The tests only try a wider problem and one with more rows; a narrower problem or one with fewer rows goes through silently.
- Kept logicals given the constant `.atLower` instead of their status (M6). This is invisible to the engine: `nonbasicStatus` maps any nonbasic status of a row with only a lower bound to `.atLower`, which is why the author's planted defect survived 13.3. It still breaks the row's wording.
- Each is now killed by a test in `V/pkgr/Tests/ZTronLPBranchAndBoundTests/ReviewKillerTests.swift`.

**F2 — medium (test gap), ran. No test drops cuts after a re-solve that failed.** Mutant M8 ("no dropping when a re-solve ended at its budget or failed") survives all 392 of the group's tests. Killer: `reviewAResolveAtItsBudgetAfterASlackCutStillDrops`. It runs two rounds whose second cut makes the first slack, then a third round that stops at its budget (`iterationLimit: 2`, two cuts that need two pivots). It expects 2 rounds, `kept == 1` and `lp.m == 3`.

**F3 — low, ran. A loop that runs no round now crashes on a basis of the wrong size.** `bindingCuts` is reached even when there are no cuts, and its count precondition then stops the process. Example: `runCutLoop(maxRounds: 0, basis: Basis(status: [], basic: []))`. Before CUT-13 this came back unchanged. The same happens when the first re-solve fails or a stop comes before round 1. This only happens if the caller misuses the API: the doc asks for "an optimal basis of lp", and every engine's root state has n + m statuses. It is pinned by `reviewALoopWithoutARoundStopsOnABasisOfTheWrongSize`. What would hold instead: return early when `cuts.isEmpty`, or document the stop in `runCutLoop`.

**F4 — low, read and measured. The doc of `droppingSlackCuts` gives the wrong mechanism for what is lost.** The sentence is "A multiplier that is 0 only within a tolerance moves the reduced costs when its row goes (D3's counterexample)…". The engine computes the multiplier of a basic logical from Bᵀy = c_B, so it is 0 up to rounding of the solve, not up to the dual tolerance. The worst I saw at the loop's basis was 5.8e-5 on wide scale (4e-14 in the author's mild models). What the measurements show is the primal side, which the doc never mentions:
- A dropped cut can be violated at the loop's point. I checked this in exact arithmetic (`V/exactcheck.py` on `V/probeM.log`): model 17 by 9.7e-6, model 313 by 2.3e-6, model 500 by 2.1e-5, model 575 by 6.4e-6.
- So the smaller LP's optimum is the loop's own, slightly infeasible value.
- Adding back only the violated dropped cuts restores the cold optimum of the LP with every cut exactly on 17, 500 and 575, and closes about half the gap on 313.
- The author of CUT-14 should be told that the "same optimum" means the loop's value, not that of the LP with every cut, re-solved.

**F5 — low, read. Sentences that overreach.**
- In `droppingSlackCuts`: "It is a lower bound on the integer optimum in any case" contradicts `CutLoop.bound`'s own note (L6: above the optimum on 3 of 4,831 LPs). It is a bound only as far as the bounds of the rounds are.
- The `droppingSlackCuts` precondition says "…or the process stops", but only the counts are checked. A result marked infeasible returns before any check of its basis.
- The `bindingCuts` precondition uses "the `n + m` statuses of `result.lp`" with `m` in a different sense from the parameter `m`.
- "A row whose logical is nonbasic is at its bound": the test plants `.free`, which is not at a bound.
- "original has … its rows but for one a cut" is garbled.

**F6 — low, read. `bindingCuts` returns row indices of `result.lp` (from m on), not indices into `cuts`.** A caller who writes `cuts[i]` gets the wrong cut or a trap. CUT-14 does not need to call it.

## 3. Answers
- **A.** There is no state in which `result.basis` is not optimal (within the engine's tolerances) for `result.lp` while `infeasible` is false:
  - no round: the caller's basis;
  - `maxRounds`, stall, empty selection: the last round's optimal outcome;
  - budget, failure, or a stop at the check or inside a re-solve: the round before;
  - infeasible: returned untouched;
  - `keepingSlackCuts`: no dropping.

  `original` plus `result.cuts` always rebuilds `result.lp`: the same `augmented` chain, names `cut1…K` in order. The `droppingSlackCuts` precondition cannot fire from inside the loop. The `bindingCuts` precondition can, but only on a mis-sized caller basis when no round finished (F3).
- **B.** `basic` keeps its order with the dropped logicals removed, which leaves m + kept entries. The order does not matter: `loadBasis` takes listed entries marked `.basic`, then any others marked `.basic`, then fills with logicals, and `Tableau` ignores `basic`. Mutant M21 (`basic: []`) is invisible to the engine and caught only by the 13.2 tests. The `Int32` handling is fine. A wrong status on a kept logical is invisible (F1, M6).
- **C.** Kept rows are identical: the same `Cut`, and the transpose is rebuilt in ascending order. Bounds `[lower, +∞)`, costs, column bounds, integer columns, sense and `c0` all come from `original`; `scaling` is nil (as for any appended LP). Renaming from `cut1` changes the names of kept cuts. Nothing reads them by name. The open finding that a cut's row can share a name with a problem row (§13.17, item 46) is neither fixed nor made worse.
- **D.** I could not construct a case of more than 1e-6.
  - Probe on 3,001 loop results of wide scale: rows scaled by 10^±6 on `randomMILP`, and constructed LPs with every column integer (`V/reviewer-probes/ReviewProbeD.swift`, `V/probeD-4000.log`). 19,792 cuts dropped, 10,909 kept.
  - (i) The reduced cold optimum was below the full one by at most 7.7e-7 relative; none above 1e-6.
  - (ii) `bound` was never above the reduced cold optimum by more than 1e-9 (worst 2.4e-10).
  - (iii) 10 runs from the reduced basis took more pivots than the control (at most 3); all were optimal.
  - In exact arithmetic (iii) cannot happen, by D1–D5. (i) can be produced artificially, with a large `c0` that cancels the objective, but it is never a loss against the loop's own bound, which already stands on the slightly infeasible point.
  - What CUT-14 would see: a root bound that stays valid; a root LP slightly weaker than a fresh solve of the LP with every cut, by about the tolerance; and occasionally 1–3 pivots at the root.
- **E.**
  - The 13.2 tests compare against a copy of the implementation, so they are strong: M9–M22 all die.
  - `theLoopEndsWithTheDropping` checks `droppingRun` against `droppingSlackCuts(roundsRun)`, so a defect inside `droppingSlackCuts` cancels out there; the direct tests catch it instead.
  - `droppingKeepsTheOptimum` can fail as its doc says: the author's mutants a, g and h, and my M14, all fail it.
  - Its allowance of 1 in 10 is loose against a measured rate of 0.3–0.7%. A regression up to 10% would pass. I found no realistic mutant that lives in that window.
  - The surviving gaps are in F1 and F2.
- **F.** See F4 and F5. The citations otherwise match the Lean statements:
  - D1: nonsingular in the model's sense. D6: needs the basis to have m + k basic entries.
  - D2a: assumes the reduced costs of basic columns are 0. D3: refuted for a tolerance above 0, as stated.
  - D4: needs a nonsingular basis. D5 and D5b: need exact primal and dual feasibility.
  - D8, D9a and D9b are as worded.
- **G.**
  - `keepingSlackCuts` was added without being asked, for the older tests; it defaults to false.
  - `kept` is set in `runCutLoop`, so a direct call of `droppingSlackCuts` leaves a stale `kept`.
  - The test of 13.3 was written to an amended claim, as its doc comment says.
  - The tests live in new files, where the row names `CutTests.swift`.
  - On the index choice of `bindingCuts`, see F6.
- **H.** CUT-14.2 asks for the root objective and reduced costs "from its last re-solve". The result carries no y, no d and no objective. After the dropping, the old reduced costs differ from the reduced LP's by Aᵀy over the dropped rows, with y up to 5.8e-5 measured on wide scale. CUT-14 should do one of two things:
  - Carry y restricted to the m problem rows and the kept cuts, with d unchanged.
  - Or run the engine once on the reduced LP from the reduced basis (0 pivots on more than 99%), which also gives a consistent objective and d.

  The root bound should be `result.bound` (checked), not c·x. The 0-pivot figures are for the loop's engine; the node engine has the search's tolerances and was not measured.

## 4. Mutants (all ran, whole `CutTests` filter; results in `V/mutants-review.jsonl`, runner `V/mutate.py`)
| Mutant | Group's tests | Killed by |
|---|---|---|
| M1 `bindingCuts` preconditions removed | survived | review: extra status, negative count |
| M2 count check `>=` | survived | `reviewBindingCutsStopsOnABasisWithAnExtraStatus` |
| M3 `0<=m` removed | survived | `reviewBindingCutsStopsOnANegativeCount` |
| M4 `n<=lp.n` | survived | `reviewDroppingStopsOnANarrowerProblem` |
| M5 `m+cuts<=lp.m` | survived | `reviewDroppingStopsOnAProblemWithFewerRows` |
| M6 kept status forced to `.atLower` | survived | `reviewAKeptLogicalKeepsItsOwnStatus` |
| M8 no drop after a failed re-solve | survived | `reviewAResolveAtItsBudgetAfterASlackCutStillDrops` |
| M7 drop only after more than one round | killed | `theLoopEndsWithTheDropping` |
| M9 one slack cut tolerated | killed | `onlyBindingCutsRemain` and 4 more |
| M10 `kept` counted before the drop | killed | `theSummaryCountsKeptCuts` and others |
| M11 drop also when `keepingSlackCuts` | killed | 8 older tests |
| M12 / M13 `firstName` 0 / count+1 | killed | `theReducedResultIsTheProblemWithTheBindingCuts` |
| M14 problem statuses one entry late | killed | 4 tests |
| M15 `bindingCuts` from row 0 | killed | crash (index out of range) |
| M16 from row m+1 | killed | `slackCutsAreIdentified` and others |
| M17 infeasible reports `kept` 0 | killed | `anInfeasibleLoopKeepsItsCuts` |
| M18 bound moved one ulp | killed | the reduced-result test, `theLargerBoundIsKept` |
| M19 `basic` sorted | killed | the reduced-result test |
| M20 infeasible guard moved to the loop | killed | `anInfeasibleResultKeepsEveryCut` |
| M21 `basic` emptied | killed | the 13.2 tests only |
| M22 a cut also kept when tight at x | killed | `onlyBindingCutsRemain` |

The package was restored after every run: `CutLoop.swift` matches the copy I made first, and the filter passes 400 of 400 (392 plus my 8).

## 5. Checked and found right
- Lean header versus the cited statements: 10 theorems.
- Dropping in each of the 8 end states.
- Count and order of `basic`.
- That `loadBasis` normalizes statuses.
- `appendingRows` with zero rows.
- Names `cut1…K` across rounds.
- That `Tableau` ignores `basic`.
- That the older direct callers of `runCutLoop` (4) still assert what they meant.

## 6. The author's claims
1. Reproduced: models 17, 313, 500 and 575 checked, with exact violations.
2. Reproduced on my 3,001 results of wide scale (0 above 1e-9).
3. Holds: HiGHS's `removeObsoleteRows` tests only `row_status == kBasic`, and `removeCuts` calls `setBasis` then `optimizeLp()` (source on GitHub; not `run()`).
4. Holds, by the tests and M17 and M20.

The probes are in `V/reviewer-probes/` and are not in the test target.
