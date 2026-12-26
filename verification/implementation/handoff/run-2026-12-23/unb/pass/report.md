# UNB-01, the search for a point behind an unbounded root: repair pass (claude-opus-5-6)

State of this file: final, 02:05 UTC, 2026-12-25. Kit: `S/kits/REP-final`, six files, byte for byte what build 5 compiled.

## What changed

- `Sources/ZTronLPBranchAndBound/PointSearch.swift` (new): `searchForAPoint`, up to three runs with limits on nodes;
  `openIntegerColumns`, `splitIntegerColumns`, `withDistanceAsCost`; `IncumbentRule.canBeRead`,
  `IntegerRow.partsOfTheLeast`; two warnings.
- `BranchAndBound.swift`: `feasibilitySearch` calls it (signature unchanged); the two places that hand a root to it add the
  reason as a second warning; an engine's own point of a pure LP or a relaxation must be readable too; docs.
- `Constants.swift`: 20 nodes for each integer column (first run), 500 for each open one (second), 100,000 (longest run), a range of
  1,000 counts as no end, a hundredth of the least coefficient as the smallest step looked for.

## Finding 1: no end

min -x, 2x - 2y + s = 1: every branch leaves an unbounded box. HiGHS: Infeasible with presolve, "Primal infeasible or
unbounded" without. Now 1,040 nodes, then `.infeasibleOrUnbounded` with a second warning.
A proof by the row alone (2x - 2y is even, no even number in 1/2...1) was measured and not taken: it shows 87 of the 88 infeasible
models, but it answers `.infeasible`, and the finding's test asks for `.infeasibleOrUnbounded`.

## Finding 2: zero costs go outward

Second run: least distance of the open columns from zero, one worker, best bound. 762 of 762 models with a point (HiGHS), at most 421
nodes; with zero costs 740 on one worker in 5,000 nodes. From the root's point: 762 too, 22,494 LP iterations against 19,184.

## Finding 3: a false `.unbounded` with cuts

Seed 434 of family A. The row -0.1a + 0.3b + 0.4c = -1.15 has the step 0.1, so no whole values give -1.15; at b = -7.57e14,
c = 5.68e14 the terms add up to 4.54e14, the rule for incumbents allows 5 units of 2^-52 of that, 0.504, and the sum as
computed, -1.125, is 0.025 off. HiGHS: Infeasible. Now such a point is taken by the rule as before and proves nothing.

## Finding 4: not repaired, by the brief

Green twin `theLineBetweenARayAndNoneIsWhereItWas`.

## What builds 3 and 4 taught

- 1,000 + 2,500 nodes: finding 1's test took 0.96 to 1.00 s of the 1 s it allows, alone. 100 + 2,500: 0.8 to 1.3 s under the
  load of another project's build. So: limits per column, 1,040 nodes for that model.
- Build 4 lost a right answer that no family shows: 13 boxed columns with an open one beside them, `.infeasible` today after 4,071
  nodes, was left open. So: a third run, the first one again with 100,000 nodes, where some column has an end. Test:
  `aTreeThatEndsIsSearchedToItsEnd`. HiGHS without costs: Infeasible.

## What must not move (build 5 against build 2, which has the base sources)

Answers, model by model: 1,457 models, 850 with an unbounded root; limit 3 s, debug.

| setting | `.unbounded` before / after | `.infeasible` | open |
| --- | --- | --- | --- |
| default, 1 worker | 740 / 762 | 25 / 25 | 85 / 63 |
| deterministic, `threads` 1 | 740 / 762 | 25 / 25 | 85 / 63 |
| cuts, 1 worker | 753 / 762 | 26 / 26 | 71 / 62 |
| default, 8 workers (769 models) | 762 / 762 | 3 / 3 | 4 / 4 |
| deterministic, `threads` 8 (769) | 740 / 762 | 3 / 3 | 26 / 4 |

Every change by name, with the answer of HiGHS: `logs/changed-answers5.txt`. Open -> `.unbounded` where HiGHS has a point (21 seeds and `wandering`; with cuts 10 seeds), and seed 434 with cuts from
`.unbounded` to open, where HiGHS says infeasible. None against HiGHS after. No model with a bounded root changed its status or
objective (607 and 590 models).

Time: the models with a bounded root never enter this code, and took 1.11 to 1.15 times as long in the second measurement (the
machine). The 747 that the first run decides: 1.10 to 1.19, the same. The 18 that need the second run: 3.47 -> 3.40 s together with one worker
(six of them slower by more than a fifth, the worst G1.9, 0.17 -> 0.87 s, which has a presolve rule off); with eight workers
0.30 -> 0.67 s together, 10 of the 18 slower by 4 to 90 ms, because the second run has one worker. 50 nodes for each column in the first run
would leave 5 models with a point to it instead of 18 with eight workers, 28 instead of 33 with one (computed from the measured nodes, not built).
**The brief's "no healthy search more than 20 % slower"**: single times of a few ms do not show it either way. With one worker 247 of 765
decided models are over 1.2 times the machine's factor, and so are 195 of the 607 of the control group (bounded roots, never in this
code): 32 % of both. With eight workers it is 61 of 765 (8 %) against 24 of 590 (4 %). What stands out of that noise is the second run: not met
there on single models, 6 with one worker (worst in the default options B0.207, +0.14 s deterministic; G1.9, a rule off, +0.68 s) and 10 with
eight (worst B0.207, +0.09 s). `authors/scratch/slower.py`.

Lists: search filter 216 tests, 40 red names before, 38 after: gone `theReviewersTwoModelsUnderEachRepair` (a clock) and
`withCutsAPointNear1e15...` (finding 3), none new. Facade target whole, 199 tests: the same 14 names.
In the filter run every test takes at least 2.8 s, so the tests with a clock of 1 or 2 s (findings 1 and 2) stay red there, and are green alone.

Red alone by design, green in the lists (slow there): `aLimitOfTheCallerLeavesTheOldAnswer`,
`whatACallerSeesOfASearchForAPointThatDoesNotEnd`; red in both, before because of load, now by design:
`theSearchForAPointHasWhatIsLeftOfTheCallersTime`, `aCancellationEndsTheSearchForAPointWithTheOldAnswer`. All four wait for the model of
finding 1 to run into a limit of 0.3 to 0.5 s, and it ends after 0.2 to 0.3 s. Twins on a model whose tree is long: `theCallersTimeEndsALongSearch`,
`aLongSearchHasWhatIsLeftOfTheCallersTime`, `aCancellationEndsALongSearch`.

Load: the parity test 20 of 20 green beside a second process that ran 207 tests; the three findings 15 of 15 in the same way, finding 1
in 0.61 to 0.75 s; and `theParityModelsHaveTheirPointUnderLoad`, 24 searches at once, half of them deterministic.

## Real models and models without a point (build 5, debug)

- `neos-4477313-unzha` and `neos-5041756-cobark` (MIPLIB 2017, listed as unbounded): `.unbounded`, in 51 and 46 s; a search with
  zero costs finds their points after 16 and 1 nodes, inside the first run's limit. `neos-4954340-beaury`: one node in 90 s, no word on
  either side; `-bednja`, `-besbre`, `-blavet` not run.
- 2x - 2y + s = 1 beside two binary columns that the presolve fixes: today's search still ran after 277,424 nodes (90 s); now open after
  1,080 nodes, 0.27 s. With the binary columns in an equation, so that they stay, the third run is made: 43,469 nodes in 60 s, so its
  100,000 take about two and a half minutes in a debug build (not run to the end). It is the price of not losing the proofs and points
  of models with columns of both kinds; the number is chosen.

## Proof (sixth build: the base's two source files back, `PointSearch.swift` and `PointReadingTests.swift` out)

- Red on the base's sources, `logs/proof-red.log`: the three findings' tests and six of mine
  (`aModelWithoutAPointIsLeftOpenByTheSearchsOwnLimit`, `theLimitProvesNothing`, `theCallersNodesAreForTheWholeSearch`,
  `thePointOfTheWanderingModelIsFoundWhateverTheOrder`, `theSeededModelsWhoseSearchWentOutwardAreUnbounded`,
  `everyProofOfTheFamilyWithCutsIsAPoint`). Green on the kit: `logs/alone5-1.log` to `-3.log`, `logs/mine5.log`.
- Green on the base too, so they prove nothing about the defects; they guard healthy cases and the caller's limits:
  `aTreeThatEndsIsSearchedToItsEnd`, `theCallersTimeEndsALongSearch`, `aLongSearchHasWhatIsLeftOfTheCallersTime`,
  `aCancellationEndsALongSearch`, `theParityModelsHaveTheirPointUnderLoad`, `theLineBetweenARayAndNoneIsWhereItWas`.
- Never seen red: the eight tests of `PointReadingTests.swift`; they name new symbols and do not compile on the base.
- The four waiting tests are green on the base, alone: `logs/proof-waiting-on-base.log`.
- The kit's files are back in PKG, `cmp` clean, six of six (`logs/proof.out`). PKG holds base sources in its build products.

## Met beside the way, not repaired (medium: a run that did not end, behind an option)

`deterministic: true` on min -x0 + x2 + 2x3 + x4, 9x0 + 5x1 - x2 - 8x3 - 5x4 = 20, all whole and >= 0, a sixth column in no row
(seed 153 of kind 3 of family B; its root is bounded, so this repair has no part in it): no point and no end in 3 s, 3,138 to 5,205
nodes, before and after. HiGHS: optimal, 0, one node. The default search: 0 in 23 nodes. Whether it ends later, and why it does not
sooner, was not looked for. The test is written and neither compiled nor seen red, no build was left:
`S/authors/scratch/DeterministicSearchEndsFindingTests.swift`; it is not in the kit.

## Decided alone

Three runs, not one; zero as the centre of the distance; limits for each column, not one number; 100,000, 1,000 and a hundredth are chosen, not
derived; no limit on LP iterations; the proof by one row left out; a row is read by its step, not by 2^-52 of its size alone, which would
lose pinned seed 20084; rows without a step keep the rule's word; an engine's own point of an unbounded LP must be readable too; the warning
"with its costs put aside" reworded; the four waiting tests left red, with twins.

## Not checked

The review's family C (547 models, generator not kept); the whole search target; release builds; the third run's 100,000 nodes to the end;
`NearestPoint.lean` is not compiled; kind 1 of family B has no "before" with eight workers; the kit's tree without the probe file was not built
(every declaration of the probe is private to it). Specification 9.5 and 13.17 item 69 (a) describe the search as it was.
