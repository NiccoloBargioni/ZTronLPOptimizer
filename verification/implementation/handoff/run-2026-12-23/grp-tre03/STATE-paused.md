# Group review TRE-03: state at the pause (2026-12-24, about 09:10 UTC)

Reviewer: claude-fable-5-2, sub-agent. Paused on the coordinator's message; nothing is finished.
Builds used: **2 of 5** (build 1, the tree as received, 696 s; build 2, with my test file, 46 s).
No source of TREE was changed at any time (`cmp` of `DualProofPool.swift` against `G/ref`: same). No mutant was applied.
No finding has a failing test yet: the suite `ReviewTRE03GroupFindingTests` in TREE is empty.

## Where things are

- `TREE/Tests/ZTronLPBranchAndBoundTests/ReviewTRE03GroupTests.swift`: the file of build 2 (13 confirmation tests,
  no finding test). Copy: `G/scratch/ReviewTRE03GroupTests.build2.swift`.
- `G/scratch/edit3.py` and `G/scratch/tail3.swift`: the draft of build 3, **not applied, never compiled**.
  `python3 -I edit3.py <test file> tail3.swift` replaces the two suites and adds shards (`TRE03G_SHARDS`), key=value
  tallies, "not ended" counted only where the option is alone in it, three finding tests, one measurement of the race
  of three workers. One test of the draft is wrong and must go before it is used:
  `withTheOptionTheSearchEndsWhereTwoFreeColumnsStandInTheRowsAsTheirDifference` (see S2: with one worker the option
  does not end those searches either).
- `G/scratch/mutants.py`: six mutants of `DualProofPool.swift` behind `TRE03G_MUTANT`, tried on a scratch copy only.
- `G/scratch/highs_check.py`, `G/scratch/mps/` (200 mixed models written by run 2b; HiGHS not run on them yet).
- Logs: `G/scratch/build1.log`, `build2.log`, `run2a.log` (N = 6), `run2b.log` (N = 200), and the tallies of both runs
  in `G/scratch/notes-run2a-2b.txt` (lines `G3|…`; lines 1 to 40 are run 2a). `G/review.log` holds both runs as printed.
- `G/report.md` is not written.

## What was read (no run)

Specification §8.9, rows TRE-03.1 to .6, §13.17 items 87, 90, 91; `DualProofPool.swift` whole;
`TreeSearch+CutoffProofs.swift`; `TreeSearch.swift` 40 to 930; `SearchTree.swift`; `IncumbentRule.swift`;
`IntegerRows.swift` 205 to 388; `FinalCheck.swift` 140 to 200; `NodeLPStrategy.swift`; `Propagation.swift`
(`tightenExtra`); the repair's report (`rep-tre3-REPORT-final5.md`) and the sixth pass's (`rep-search6-papers/report.md`
§5, §10); the twins in `WholeRowsRepairTests.swift` 818 to 905.

Conclusions by reading, each still to be written into the report as "read":

- Point 2, the repair against its theorems: `fromCutoff` and `cleaned` read only the bounds of `TreeSearch.lp` and
  `lp.impliedColumnBounds`, never a node's box and never the cutoff (K1 met); `leastObjective` is −∞ as soon as one cost
  column has no finite end, and then no share is taken (K2 "needs every least value" met); a cost-zero column gets
  reach ∞, so nothing (met). The payment `2·share·U + 2·share·max(0, −floor)` covers `share·(U − floor)` for every
  U ≥ floor and grows with the cutoff read; the largest share over the columns is the right one, not the sum.
- Point 3 / DEF-01 N1: a row made from a node whose bound is above its LP optimum cannot be wrong for that reason:
  the row is weak duality for any multipliers, and the keep test reads the row, not the node's bound.
- Point 5, the hand-merged `.cutoff` case: `lastDuals` is read right after the one `solveNode` run of that worker with
  nothing between. A row is also offered for a node that is then not closed (low, wording of row TRE-03.3).
- Point 9: second-search drafts carry `leavesProofsAlone` and no origin, so they never read the pool and end; "once"
  is kept in the actor by the origin's id; in `leftUnresolved`, `searchedAgain` stands before `integerRowRefusal`;
  `expand` closes `.noPoint` only where `proofOrigin == nil`.
- The twins: `thePooledRowKeepsEveryPointOfTheWiderRule` and `pointsOfTheWiderRuleAreKeptWhereOnlyTheCutoffBoundsTheColumns`
  take `IncumbentRule.admits(…, modelRows: 0)` as premise, the wider rule, a superset of what is admitted now: they ask
  the right thing of a cutoff row. Neither they nor the red originals ask about a point taken by the checker's rule on
  a row with a continuous column (item 90 (g)).

## What was run

Run 2a (N = 6, 13 tests, 08:55 UTC) and run 2b (N = 200, the same 13 tests, from 08:58 UTC), both
`swift test --skip-build --filter ReviewTRE03GroupConfirmationTests` in TREE on build 2. Numbers of run 2b:

| Check | Size | Result |
|---|---|---|
| Rows of any multipliers (`fromCutoff`, `cleaned`, read through `tightenExtra`) | 400 models, 5,600 vectors, 5,443 rows kept (464 with a share), 357,325 row-point pairs | 0 boxes of an admitted point closed |
| Answers, mixed, one worker; three workers | 400 pairs each | 0 changed, 0 off the enumeration |
| Answers, pure, one worker | 400 pairs, nodes 42,252 → 41,876 | 0 changed; 4 models not ended, with and without alike (S2) |
| Answers, pure, three workers | 400 pairs, nodes 42,056 → 26,718 | 4 "changed", all the option ending where the base did not (S2) |
| Edge families, `dualProofs` alone against none, one worker | 800 pairs, nodes 10,631 → 9,411 | 0 changed, 0 bounds above a value |
| Edge families, both against `nodePropagation`, one worker | 1,200 pairs, nodes 9,141 → 8,348 | 1 changed (better), 0 bounds above a value |
| The same two with three workers | 800 and 1,200 pairs | 22 and 27 changed (S1) |
| Duals after a node LP ended at the cutoff | 226 node LPs, 219 rows | d = c − Aᵀy to 1e-9, rows hold at every point |
| Determinism, three runs to the bit | 1,200 searches each for 1 and for 3 threads asked | 0 differing |
| Answers on a reduced problem (`presolve: .reduce`), one worker | 800 pairs, nodes 34,566 → 33,908 | 0 changed; 3 models not ended, with and without alike (S2) |

**Run 2b did not end and I stopped it myself at 09:11:48 UTC** (my own test helper, pid 93066, after 13 min 38 s of
the hold; the lock was released at once and is free). The three "rows by enumeration" tests (dual, primal, interior
point) have no result at N = 200: they search in the rig of `NodePropagationTests`, which has no node limit and no
deadline, and so they never come back from the models of S2 (seed 28 is the first). That is a fault of my test, to
mend in build 3 (a node limit in `ReviewTRE03Group.searched`, or kind 4 left out of those three tests). At N = 6
(run 2a) those tests had 15 rows on 36 searches, 0 rows that cut and 0 wrong optima: **point 3's row check by
enumeration stands at 6 models, not 1,500.**

State of the tree at the pause, checked at 09:12 UTC: `diff -rq TREE/Sources G/ref/Sources` prints nothing; no process
of mine is left; lock `g-tre03` free.

## Findings and suspicions so far

None is established. None has a failing test. In the order I would follow them up:

**S1. With three workers the search answers `.optimal` at a value worse than a point another run of the same model
returns. Suspicion; critical by the brief's grades if it is not already known; seen with the option OFF too.**
Evidence (run 2b, the edge cycles of the review of TRE-02, three workers, not deterministic, `G/scratch/notes-run2a-2b.txt`):
- option off, `.optimal` at the worse value: edgeCycle 92 dual (−8.4, the other run −10.8), 72 primal (−25.4 against
  −29.6), 76 dual (−25.7 against −26.6), 124 primal (−19.2 against −20.5), 156 primal (−24.5 against −26.2): 5 cases;
- option on, `.optimal` at the worse value: edgeCycle 88 three times (−17.6 against −21.2: `dualProofs` alone with the
  dual simplex, both options with the dual and with the primal), 146 twice (−9.0 against −12.2), 92 primal, 76 primal,
  72 dual, 136 dual (−24.3 against −27.6): 9 cases;
- with one worker, deterministic: 0 of 800 and 1 of 1,200 pairs differ (edgeCycle 51, both ends `feasible`, the option
  better by 0.2).
What I do not know yet: whether the better point is one the checker accepts in each case (it came back as an answer,
so it passed the final check of its own run); whether this is item 90 (g), the three closings that the sixth pass left
uncovered, or one of the findings of the group review of TRE-02 (both on the "known" list); and whether the option
makes it more frequent (9 against 5 says nothing: no pair "the same search twice" has been run, which item 77 (i)
asks for before a difference between two runs is called a finding). The test for that measurement is drafted
(`withThreeWorkersTheOptionMovesAnAnswerAsOftenAsASecondRunDoes` in `tail3.swift`); a bare failing test is not written.
The option alone is not shown to be at fault: with one worker it changed no value for the worse in 2,000 pairs.

**S2. The search does not end on a pure model of six integer columns in which two free columns without a cost stand
in the rows only as their difference. Suspicion; high ("a solve does not end"), in the default search with every
option off, older than the group; may belong to a known class.**
Evidence (run 2b, my family's kind 4, node limit 5,000, enumeration as the reference): one worker, no option:
pure 28 `noSolution(nodeLimit)` (optimum −3), 64 `feasible(nodeLimit)` at 1.0 (optimum 1.0), 76 `noSolution(nodeLimit)`
(optimum 2), 112 `noSolution(nodeLimit)` (optimum −12); with `dualProofs` and with both options the same. Three workers:
28, 64, 100, 112 without the option; with it 100 and 112 ended `.optimal` at the optimum. No wrong value anywhere.
Not checked: whether item 69 (UNB-01, four high findings in the default search) or the class of
`UnboundedRelaxationTests/aLimitOfTheCallerLeavesTheOldAnswer` already names it; what HiGHS does; whether a larger
node limit ends it. The test is drafted (`theDefaultSearchEndsWhereTwoFreeColumnsStandInTheRowsAsTheirDifference`,
seeds 64 and 112), not compiled, not seen red.

**S3. Medium, wording (read).** §8.9 and row TRE-03.1 say the pool stores (d, ρ) and `atLeastForm(cutoff:)` returns
(−d, ρ − U); the code stores a share Θ (`cutoffShare`) and reads d·x ≤ (1 + Θ)·U − ρ, and rounding-size terms leave d.
Row TRE-03.5 says a row leaves at `node − lastActive ≥ idleLimit`, "in node order"; the code ages by
`clock − uses[slot]`, the clock being the nodes handed out. `fromCutoff` has a further parameter `feasibility:`.
Test drafted (`theRowsOfTheSpecificationSayHowAStoredRowIsReadAndWhenItLeaves`), not compiled. TREE holds no copy of
the specification, so `ReviewTRE02Group.source` must find it or the test fails for the wrong reason: check first.

**S4. Low (read).** A node below an origin keeps the origin's node and its parent state alive and
`Node.approximateBytes` does not count it. The sixth pass lists this among its decisions taken alone: it is a
judgment for the report ("the owner must say") more than a new finding. Test drafted
(`aNodeCountsTheStateThatItsOriginKeepsAlive`), not compiled; its `Node` initializer is written from memory.

**S5. Low (read).** The merged `.cutoff` case offers a row for a node that is then solved whole and not closed:
valid, but not row TRE-03.3's "closed by its bound".

**S6. Cost not measured (arithmetic only).** A full pool is 1,000 rows of up to max(50, n/5) terms at 12 bytes:
about 240 MB at n = 100,000, and each worker's copy shares it only until the pool changes. Row TRE-03.6 asks for a
measurement; none was made.

Seen and counted apart, known or the base's, the same with and without the option: on the edge cycles with one worker,
9 of 200 seeds end in `numericalFailure` ("… gave no point either"; the class of the known
`oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure`), and 31 of 400 edge models end `feasible(searchExhausted)`
(item 90 (e)).

## What I was about to do

1. Apply `edit3.py` with `tail3.swift` (minus the wrong twin), build 3, run the sharded suites at N = 1,500 for the
   rows and the answers with each engine (`TRE03G_ENGINE=dual|primal|interior`), so that point 3's 1,500 models are met.
2. S1: the same search twice with three workers against the pair with and without the option; then one seed
   (edgeCycle 88) by hand: is the −21.2 point accepted by `FinalCheck`, which closing lost it, is it item 90 (g).
   If the option is at fault or the base is and it is not known: a bare failing test, seen red.
3. S2: compare with item 69 and the UNB tests, run HiGHS on the two models (`cd G/scratch` first), write the test.
4. HiGHS on the 200 mixed models in `G/scratch/mps` (`python3 -I highs_check.py mps notes-run2a-2b.txt`).
5. Point 4 in a long search (rows come and go), point 6 (`TRE03G_COST=1`, same hold with the option off).
6. Point 7, the step reviews' open findings (item 87 (f)): not started.
7. Last build: the six mutants, which tests notice; restore `DualProofPool.swift` from `G/ref` and `cmp`.
8. `G/report.md` with the judgment of each decision taken alone (the repair's 1e-6 payment, the flat reach not built,
   M2 and M3 left, rows of rays; the sixth pass's §10 list; the merge by hand), `G/review.log`, the copy of the test file.

Not checked at all so far: a release build, MIPLIB, bound events, `presolve: .reduce` beyond 24 pairs, cuts beside
the option, the primal simplex and the interior point beyond N = 6 in whole solves.
