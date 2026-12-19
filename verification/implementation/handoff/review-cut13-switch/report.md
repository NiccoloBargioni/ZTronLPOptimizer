# Review of the switch `Cuts.afterDropping` (§13.17 item 47, way C)

- **When:** 2026-12-18, after the switch was applied to the checkout.
- **By:** Opus 5.5 · high (a sub-agent of the session that built the switch), as row CUT-13.4 names
  for its group. 141,078 tokens, 30 tool uses, 13.8 minutes.
- **What it read:** frozen copies of the diff of the two source files (`../redgreen-cut13/switch/switch.diff`),
  the two files, the 8 tests of `CutTests+SolvedAgain.swift`, and the caller in `BranchAndBound.swift`
  (another group's, for context). It ran its mutants in a scratch copy of the package, debug builds.
- **Its files:** `reviewer-files/` (its three tests as it wrote them, and one line for each of its
  mutant and kill runs).

The report below is as the reviewer handed it back. What the session did with each finding follows
it.

---

## Findings (most severe first)

**1. Medium: one dangerous mutant and four others survive the 416-test cut suite.**
- **`infeas` survives.** I changed `solvedAgain` so that an `.infeasible` outcome sets `result.infeasible = true`. All 416 tests still pass. In the search this means `BranchAndBound.swift:353` returns `.infeasible` for the whole problem.
- **`nogate` survives** (the `gate.check()` removed).
- **`always`, `keepall` and `infeasrun` survive.** These run the solve where no cut went, with `keepingSlackCuts`, or on an infeasible result.
- **Why they survive.** On the generator's results, a 0-pivot solve from the same basis gives the same bits. The engine's own tick catches a stop whenever the gate's countdown is 1, which is always so in the tests.
- **Effect on the test docs.** The claim in `solvingAgainLeavesTheLPTheCutsAndTheBound` that "where no cut went there is no second solve" is not tested.
- **What I wrote.** Three killer tests, all green on the real code (419 tests passed, `out/final-real.log`):
  - `anInfeasibleSolveAfterTheDroppingProvesNothing` builds a result by hand whose LP the engine reports `.infeasible`. It kills `infeas`: "Expectation failed: !after.infeasible" (`out/k-infeas.log`).
  - `aStopIsSeenBeforeTheSolveWhateverTheGatesCountdown` warms the gate's stride with 8 quick checks, then raises the flag. It kills `nogate`: lines 50–51 of the test file fail (`out/k-nogate.log`).
  - `theSolveRunsOnlyWhereACutWent` uses `WorkGate(checkEvery: 1)`, so `gate.checks` does not depend on the clock. It asserts equal check counts under both settings where no cut went, with `keepingSlackCuts`, and for a loop that ends infeasible. It kills `always` (lines 103 and 125), `keepall` (line 108) and `infeasrun` (line 125). This is white-box, because `checks` exists for the liveness tests, but it is the only thing these mutants change.
- **File:** `out/CutTests+SolvedAgainReview.swift`.

**2. Low–medium: under the switch, the LP handed back can hold a slack cut.**
- I probed 19 results with `bindingCuts(of: again, …)`. On result 18 only 2 of the 3 kept cuts are binding at the returned basis.
- `solvedAgain`'s doc says this ("a cut whose logical is basic after this solve stays a row").
- These docs do not say it:
  - the `CutLoopResult` header, "without those that are slack at the end";
  - `runCutLoop`'s doc;
  - `summary.kept`.
- Under the default, every kept cut is binding at `basis`. Under the switch, the tree searches an LP with a row that is slack at its root basis.
- I found no correctness consequence, but no test states the new invariant. Either drop again after the solve, or document it in `CutLoopResult`.

**3. Low: nothing guarantees `bound ≤ objective` under the switch, and I found no harm if it fails.**
- The switch lowers `objective`; on result 18 the gap `objective − bound` goes from 6.8e-6 (default) to 3.6e-6. It never went negative on the 19 results I probed.
- I followed it into the tree:
  - Reduced-cost fixing uses `cutoff − parent.objective` (`TreeSearch.swift:387`). A lower objective fixes less, which is safe.
  - An integral root takes `min(bound, pointObjective)` (`TreeSearch.swift:271`), which is safe.
  - Children take `max(bound, probed)`. `bound` holds for integer points whichever cuts went.
  - Strong-branching gains are clamped at 0.
- So leaving `bound` alone is right. If it ends above `objective`, the root breaks the STB-03.5 rule (node bound = min(objective, checked)) by that amount. The default can do the same at rounding size.
- The default's reduced-cost fixing reads the objective of the LP with every cut. That can be up to 4.2e-7 above the smaller LP's optimum, which is the over-fixing direction. The switch removes that.

**4. Low: `nolimit` survives and I found no killer.**
- The wiring passes the loop's `iterationLimit` (the budget of one re-solve) to the extra solve, and no test pins that.
- Probe on the moving root, limits 1 to 100:
  - limits up to 4 leave no round finished;
  - from 5 up the rounds finish and the extra solve needs only 2 pivots.
- So the generator cannot tell the two apart. It needs a hand-built LP.

**5. Low: no way to reach the switch from outside the module.** `Cuts(` is built only inside `Sources/ZTronLPBranchAndBound/Cuts/`. Nothing in Sources or Scripts can toggle it, so the measurement that "decides later" has no driver yet.

**Checked and correct:**
- **Default path:** the same as before. The diff adds only `let rows` and a `break`. The `swap` and `defon` mutants are killed by older tests (`theLoopEndsWithTheDropping`, `aStoppedLoopDropsItsSlackCutsToo`).
- **Consistency of what is handed back:** `basis`, `x` and `reducedCosts` come from one `resolve` of `result.lp`. In the probe, the reduced costs had length n+m on all 19.
- **Iterations:** pivots are counted once (`iter2` is killed). A stopped solve loses its count, as the docs say.
- **Stop handling:** a stop is never thrown, and the gate check comes before the solve.
- **Summary:** `rootBoundAfter`, `roundBounds` and `bound` still agree.

## Mutants (whole cut suite, debug build)

| Mutant | Fate |
|---|---|
| gate check removed (`nogate`) | **survived** → killed by my countdown test |
| `catch is StopSignal` rethrows (`nocatch`) | killed: aSolveThatDoesNotEnd…, aStopInTheSolve… |
| lpIterations not added (`noiter`) | killed: aSolveThatDoesNotEnd…, theRootThatMoves… |
| lpIterations added twice (`iter2`) | killed: same two |
| `.iterationLimit` taken (`takelimit`) | killed: aSolveThatDoesNotEnd… |
| every non-stop outcome taken (`takeall`) | killed: aSolveThatDoesNotEnd… |
| `.infeasible` sets `infeasible` (`infeas`) | **survived** → killed by anInfeasibleSolve… |
| x not set / basis not set / objective not set / reducedCosts not set | each killed only by theRootThatMoves… (one LP) |
| solve's dualBound taken (`takebound`), or max with it (`maxbound`) | killed: solvingAgainLeaves…, theRootThatMoves… |
| solve also when no cut went (`always`) | **survived** → killed by theSolveRunsOnly… |
| solve also with keepingSlackCuts (`keepall`) | **survived** → killed by theSolveRunsOnly… |
| solve also for an infeasible result (`infeasrun`) | **survived** → killed by theSolveRunsOnly… |
| `iterationLimit` not passed (`nolimit`) | **survived**, no killer |
| cases swapped (`swap`) | killed: 4 tests, 2 of them older |
| init ignores the switch (`initignore`) | killed: theLastResolveStands…, +2 |
| `normalized` resets it (`normreset`) | killed: same |
| init default flipped (`defon`) | killed: 5 tests |

## Doc sentences

- **`CutLoopResult.x`, "the engine's optimum of `lp`":** overstated. It is a `resolve` outcome, which gets no second look. `resolve`'s own doc calls such a point "a point to separate, not one to accept" (rows missed by up to 9.7).
- **`CutLoopResult` header:**
  - "without those that are slack at the end" is false under the switch (finding 2).
  - "`x` is the point of `basis` … as far as `droppingSlackCuts` says": `droppingSlackCuts` is no longer what decides that.
- **`reducedCosts` field doc, unchanged:** "That re-solve had every cut of the rounds" and "`droppingSlackCuts` takes out the entries…" are false under the switch where a cut went. Only the `objective` doc corrects this.
- **`objective`, "the objective of the last re-solve … the LP with every cut":** amended by the added sentence, but left contradictory.
- **`Cuts.none`, "Numeric limits keep their defaults":** it does not mention that `afterDropping` also keeps its default.
- **Tests' doc, "no second solve" where no cut went:** not tested before finding 1.
- **`BranchAndBound.swift:362–364`, "the last re-solve of the loop … the basis that is left of its own":** stale under the switch. That file is not under review.
- **The HiGHS claim (`removeObsoleteRows` solving again):** I cannot check it without the source.
- **"CUT-13.2 is the specification's row" and "one of another 30":** I did not check these against the spec or the release log. The 1.75 move and the 2 pivots are confirmed by the passing test.

## Not checked

- Release build.
- More than 19 results for the slack-cut probe.
- Whether `bound > objective` ever happens.
- The engine's behaviour on `.unbounded` and `.numericalFailure` outcomes of the extra solve, beyond the `takeall` mutant.
- Uses of `== .default` on `Cuts` outside the module.
- Thread or concurrency effects.

## Housekeeping

- The originals were backed up to `out/orig/`.
- Both source files are restored; I diffed them against the frozen copies and they are the same.
- My test file is removed from the package (its copy is in `out/`).
- The copy was rebuilt, and the cut suite passes 416/416.

---

## What the session did with it (2026-12-18)

No line of code was changed for the review: three tests were added, one failing test, and
comments were corrected.

| Finding | Severity | Settled? | What was done |
|---|---|---|---|
| 1 | medium | yes | The reviewer's three tests are in `CutTests+ReviewGaps.swift`: their assertions are as it wrote them, their docs name the finding and the mutants, and the separator of the third is written as one expression. The session planted the five mutants again in its scratch copy: each passes the eight tests of the switch and fails one of the three (`../redgreen-cut13/switch/review-mutants.jsonl`). The sentence of the test doc that claimed what was not tested now points to the test that tests it. |
| 2 | low to medium | **open** | Measured again on the 599 loop results: 1 of the 577 that lost a cut is handed back with a cut that is slack at its basis (8 of 9 binding), beside result 18 of the test's 30. The failing test is `underTheSwitchEveryCutHandedBackIsBinding` in `CutReviewFindingTests`; the docs of `CutLoopResult`, of `runCutLoop` and of `Cuts.AfterDropping.solvedAgain` now say it. Whether the loop drops a second time after the solve is the owner's choice (§13.17, item 47). |
| 3 | low | yes | Nothing to change, as the reviewer says. `theSolveEndsAtTheOptimumOfTheSmallerLP` holds `bound − objective ≤ 1e-9` on the results it reads; on the 577 the bound was above the objective by 5.8e-16 of it at worst. |
| 4 | low | **open** | No test: in exact arithmetic the solve after the dropping needs no pivot from an optimal basis (`D5`), so a loop whose rounds fit a budget that its last solve exceeds has to come from rounding, and none of the 599 results or the 30 of the test is one: the solve takes one pivot at most on the 599, and on the root that moves it takes two where no round finishes on a budget under five (the reviewer's probe). The unit test of `solvedAgain` holds what a budget does once it is passed. |
| 5 | low | **open** | True of the cuts as a whole: no script and no other target builds a `Cuts` value. The switch is public (`Cuts.init(afterDropping:)`, `BranchAndBound(cuts:)`); the runner of the sweep needs an option for it when the measurement is designed. |

Doc sentences: the five of `CutLoop.swift` and `Cuts.swift` are corrected
(`../redgreen-cut13/switch/docs2.py.txt`). The comment in `BranchAndBound.swift` ("the root of the
tree is the last re-solve of the loop") is another group's file, open in another session while this
was written: left, and noted for it in `NOTES.md`. The HiGHS sentence stands on the source read of
2026-12-17 (§13.17, item 47); the reviewer could not check it.

Checks after it, on the checkout: `CutTests` 419 of 419; with `BranchAndBoundCutWiringTests` and
`CutOptionsTests` 443 of 443; `CutReviewFindingTests` 102 tests, all fail on purpose, 142 issues.
