# Review of group CUT-23 (clique cuts), the whole group — 2026-12-22

Reviewer: Opus 5.5 · high (row CUT-23.6). Tree: `REVIEW/tree` (frozen copy after step 6), debug
build. Tests: `tree/Tests/ZTronLPBranchAndBoundTests/ReviewCUT23Tests.swift`, suites
`ReviewCUT23FindingTests` (2 tests, both red as intended) and `ReviewCUT23ConfirmationTests`
(8 tests, all green); run log `REVIEW/review.log` (10 tests, 2 issues, both the finding tests;
2.6 s of tests, about 12 s with the incremental build). The group's `CliqueCutTests`: 21 of 21
green on the restored tree.

**No wrong cut was found.** 5,000 seeded models through the search's own root path (both
presolves, clique alone and the four families, tables of the presolve, of the rows and made by
enumeration with probing and merged cliques and cliques holding x and x̄): 0 invalid clique cuts,
0 wrong answers. Both findings are sentences.

## Findings (most serious first)

### F1 — medium — a false sentence: a stop does not end the clique family
- Where: `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift:258` to 260, the comment of
  `separate(…gate:cliques:)`: "a stop that the gate reports ends the separation of the family
  that is running, with the cuts found so far".
- What happens: since CUT-23.5 the fourth family, `CliqueCuts.cliqueCuts`, takes no gate. A stop
  that comes while it runs ends nothing; the call runs to its end. Measured (debug, author's set
  packing model, point 0.4, a deadline 20 ms away): clique 0.43 to 0.95 s past the deadline at 600
  binaries (72 cuts); MIR returns before it, the covers 0.00005 s after it. The author named this
  sentence inside his finding 1 (the separator's cost) and gave it no test; the cost itself is his
  known finding and is not reported again.
- How I know: read it; measured by `aStopWaitsForTheCliqueSeparatorAndNotForTheOthers`.
- Smallest repair: add "the clique family takes no gate and runs to its end (`CliqueCuts.cliqueCuts`)"
  to the comment; or hand the gate to `cliqueCuts` (a `pendingStop` check per seed), which also
  repairs the time limit (judge-first 6).
- Test: `ReviewCUT23FindingTests.theCommentOfSeparateSaysAStopEndsTheFamilyThatIsRunning` (reads
  the file; fails while the sentence stands without a word on the clique family).

### F2 — medium — a false sentence: "with it off no clique table is built"
- Where: `Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift:29`, the comment of `Cuts.clique`:
  "With it off no clique table is built or read".
- What happens: under `presolve: .reduce` the search's presolve (`rootPresolve`, mode
  `.reduceMILP`) builds the clique table of the reduced problem in every run
  (`PresolveWorkspace.assemble`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift:1397`, row
  PRB-02.5), whatever `cuts.clique` is. On K5 the presolve of a search with every family off hands
  back a table of ten cliques (asserted in the test). Only the loop's own table and the reading are
  behind the switch (the loop part of the sentence is true: `noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline`).
  The cost is PRB-02's (`addRows`: the author measured 914 ms on a star of 4,000 binaries in debug;
  I measured 0.26 to 0.77 s for 3,000 under parallel load), paid by every `.reduce` search; the
  sentence is this group's.
- How I know: read `assemble` and `rootPresolve`; the test runs the presolve.
- Smallest repair: "With it off the cut loop builds no clique table and reads none (the presolve
  of `.reduce` builds its own all the same, §7.9)"; or (owner's call, not this group's code) build
  the presolve's table only when asked.
- Test: `ReviewCUT23FindingTests.theCommentOfCutsCliqueSaysNoTableIsBuiltWithTheFamilyOff`.

No other finding. No row's "done when" is unmet as worded (CUT-23.6's twenty runs cover the first
10 models in debug and all 200 in release, as its comment says; its "every cut" is the loop's on the
unpresolved root, which the brief's gap names: covered below).

## Judge-first points

1. **A cut that cuts off a feasible point: none found; no default path reaches the family.**
   `everyCliqueCutHoldsOnTheSearchsOwnPathAndTheSearchIsRight`, run with 5,000 models
   (`REVIEW_CUT23_MODELS=5000`, 81 s debug, `scratch/fuzz-5000.log`; 160 by default): models of 4 to
   9 binaries with an odd cycle (chords) or K4/K5 by pairwise rows over literals complemented with
   chance 0.3 (so `x − y ≤ 0` rows), plus set packing, partitioning, complemented `≤`/`≥` rows,
   covers, knapsack rows, general integers in 0…2 (`x + g ≤ 1`, which bound tightening makes a
   clique, `x + y + g ≤ 2`, `g − 2x ≤ 0`), continuous columns in mixed models (1,760 of 5,000);
   `.boundsOnly` and `.reduce` alternately, clique alone and the four families alternately. Counts:
   4,515 roots, 1,915 with a reduced problem smaller than the model, 2,244 presolve tables checked,
   5,872 clique cuts of the search's own path, 22,034 from enumerated tables (rows + every valid edge
   as probing + `mergeEdges` + {x, x̄, y} for y always 0), 115,610 point checks against the reduced
   problem's mixed-integer points (LP per integer assignment for mixed models), 5,000 searches
   against the enumeration's optimum (629 infeasible models: answered `.infeasible`): 0 failures,
   and 0 failures of other families either. `Cuts.default.clique` is false; nothing in `Sources`
   sets it (`Automatic`, the runner's `on` are `.default`), so a default path cannot reach it.
2. **Indices: no path mixes the two spaces.** `lp = pre.reduced` exactly when the table is
   `pre.cliqueTable` (`.reduceMILP`, built by `cliqueTable(of: reduced, …)` on that same problem);
   `.boundsOnly` and the refused-unbounded fallback give `nil`, and the loop builds from the rows of
   `lp` (original columns). The loop runs at the root only (`runCutLoop` has two callers: the
   search and the tests' `rootCuts`); there is no node loop and no restart; a presolve that solved
   or emptied the problem, or found it infeasible, returns before the loop; an empty table gives no
   cut and is not replaced. The loop's own table is built from the `lp` handed in, before any cut
   row (pinned by `theLoopReadsNoCliqueOffItsOwnCutRows`: a two-literal cover row would make a
   triangle that the loop does not read; a direct `separate` without a table does, as documented).
   Checked on 2,244 tables: every literal on a column `< reduced.n`, binary there, and the
   presolve's adjacency equals that of the reduced problem's rows (probing is unreachable from the
   search: `.probing` is in neither `Rules.all` nor `Rules.milp`), so handing in `pre.cliqueTable`
   or `nil` gives the same cuts today (mutant M6 below).
3. **Columns no longer binary: the guard is enough, and is not what carries validity in the
   tree.** The pool's cuts are made once, at the root, on `lp`, whose bounds the loop never changes;
   they hold at every mixed-integer point of `lp`, and a node only narrows bounds, so they hold at
   every node. In the search the table and `lp` have the same bounds, so the guard never removes a
   literal there; it matters for a table handed in (K5 of the proofs), where it is sound (a column
   fixed inside 0…1 has only 0/1 values left).
4. **Open choices** (`report-23.md` numbering): 1 sound — cleaning never changes a clique cut,
   only drops it (>max(100, n/2) terms, or efficacy < 1e-5, i.e. violation < 1e-5·√k), pinned by
   `theCleaningKeepsOrDropsACliqueCutAndNeverChangesIt` (2,000 cliques: 1,728 kept bit for bit, 236
   too long, 36 weak; never a coefficient or side changed); the other reading would let dense
   cliques past the length rule. 2 sound — exact numbers, lower bits unchanged; relaxing would only
   weaken. 3 sound (point 3). 4 sound, an equivalent choice (a one-literal cut is a bound, never
   violated by more than 1e-6 inside the bounds). 5 sound; fewer than `maxCutsPerRound` can reach
   the pool, costs nothing in validity. 6 sound and pinned (point 2); the other reading costs a
   rebuild a round (PRB-02's shapes) and reads cliques off cut rows (valid, stronger). 7 sound
   (`withCliqueOffNoTableIsRead`). 8 sound: unreachable, and an LP point meets the row within 1e-9,
   so the row's own cut is never kept. 9 sound. 10 (three tests edited) each edit is only what the
   rows change: `allCases.prefix(3)` (the full list is pinned by `cliqueIsAFamilyThatIsOffByDefault`),
   `family != .mir && family != .clique`, the runner's unknown name `zerohalf`; none hides a
   regression. 11 (the runner's manifest) is the author's known finding; the put-back manifest is
   what it was.
5. **Unchanged without the family:** by reading, with `clique` off the diff runs only
   `cuts.clique ? … : nil` (nil), two `isOn(.clique)` tests (false), the pool's rank (no clique
   cut), the summary's count (by family), `clean`'s `case .knapsackCover, .clique` (the cover's
   branch as before), the runner's new `case`. The group's fingerprint test passes (20
   fingerprints); mine, `withCliqueOffNoTableIsRead`: on 30 models × 2 presolves with the other
   three families on, a false table (every pair adjacent) handed to the loop gives the loop without
   one, bit for bit (cuts, point, bound, summary); the control catches the same table with clique on.
6. **Cost and limits:** the round's cost can miss a time limit by more than the other families do:
   0.43 to 0.95 s past a 20 ms deadline at 600 binaries (debug), the covers and MIR under 0.0001 s;
   the author's 4.8 s at 2,000. The search's miss is bounded by one `cliqueCuts` call (or one table
   build), since every round starts with `gate.check()` and `separate` asks `pendingStop` before the
   family. The loop's table is not built with `clique` off nor under a passed deadline
   (`noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline`, star of 3,000: build 0.51 s; loop with
   clique off 0.07 s, on 0.63 s, after the deadline 0.0007 s). The presolve's table is built
   regardless (F2). HiGHS (`HighsCliqueTable::separateCliques`) bounds its Bron–Kerbosch by a budget
   of neighbourhood queries (1e6 + 100·nnz + 1000·LP iterations); this separator has no budget.
7. **Determinism:** the separator iterates arrays only (`table.cliques`, the sorted literal list
   with a total order, the seeds); the `Set<[Literal]>` is asked by `insert` only and never
   iterated; the table is arrays. `twentyRunsAreIdenticalUnderBothPresolvesWithEveryFamily`: 8
   models with an optimum × {`.boundsOnly`, `.reduce`} × 20 runs with the four families, identical
   (clique cuts applied in at least 2 of the searches).

## Checked and found sound (with what I ran)

- The search's root path rebuilt step for step (presolve with the search's rules, root LP, loop with
  the table the search hands in) and the search itself: point 1 (160 models by default, 5,000 once).
- `Cut.clean` on clique cuts (choice 1, 2): `theCleaningKeepsOrDropsACliqueCutAndNeverChangesIt`.
- The built-once table without cut rows: `theLoopReadsNoCliqueOffItsOwnCutRows`.
- With clique off nothing is read: `withCliqueOffNoTableIsRead`; nothing built in the loop, nor
  under a passed deadline: `noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline`.
- Determinism under `.reduce` with the four families: `twentyRunsAreIdentical…`.
- The violation threshold cannot be met exactly: `aCliqueCutsViolationIsNeverExactlyItsThreshold`.
- Every Lean name the group's comments cite exists in `CliqueCuts.lean` / `CliqueTable.lean`
  (script over the backquoted names); `REVIEW/lean/CliqueCuts.lean` equals the tree's.
- No source switches over `CutFamily` beyond the three the author lists; no fixed family list
  elsewhere (`Sources`, runner, benchmarks).

## Mutants

| Mutant | Group's tests | Mine | How |
|---|---|---|---|
| M1 search hands a table in the model's indices (`rowCliques(of: problem)`) under `.reduce` | pass (survives) | killed: 5 wrong answers in 160 models (42 in 1,000) | run |
| M4 table rebuilt each round from the round's LP (`rowCliques(of: result.lp)`) | pass (survives) | killed by `theLoopReadsNoCliqueOffItsOwnCutRows` | run |
| M6 search hands no table (`cliques: nil`) | pass | pass: equivalent while probing is unreachable (point 2, part (c) of my enumeration test pins why) | run |
| M2 violation test `>=` | pass | pass: equivalent; a violation of a clique cut with every literal above 0.05 is a multiple of 2⁻⁵⁷ and 1e-6 is not (`aCliqueCutsViolationIsNeverExactlyItsThreshold`: 20,000 cliques, half within a few ulps of the threshold) | run |
| table built every round from the same `lp` | — | equivalent (cost only; no hook to count builds) | by reading |
| one-member cliques kept (choice 4) | — | equivalent (point 4) | by reading |
| order ascending; floor 0.5; growClique taking a literal adjacent to all but one; complement test removed; rhs without the count; "seen" on unsorted lists; row-clique skip inverted; `limit` ignored; guard of choice 3 removed; `clean` relaxing `.clique`; handed table ignored in the loop | killed, by reading: `literalsAreOrderedByValue`, `complementedLiteralsAreValuedAtOneLessTheColumn`, `theGreedyCliqueIsAClique` (K4 less an edge), `theCliqueKeepsTheOrderOfferedAndHoldsAColumnOnce`, `complementedLiteralsMoveToTheRightHandSide`, `eachCliqueIsCutOnceAndTheLimitHolds`, `aCliqueInsideARowCliqueIsSkipped`, `aColumnThatIsNotBinaryInTheProblemGivesNoLiteral`, `cliqueIsAFamilyThatIsOffByDefault`, `theLoopReadsTheTableItIsGivenOrBuildsOneFromTheRows` | — | not run |

Every source file edited for a mutant (`BranchAndBound.swift`, `Cuts/CutLoop.swift`,
`Cuts/CliqueCuts.swift`) was put back from `REVIEW/scratch/orig/` and compared with `cmp`: all five
saved files are byte for byte the originals (mtimes touched so the build picked them up); the
group's suite is green on the restored tree.

## What I did not check

- No release run (my file defaults to 3,000 models in release; not run). The 5,000-model run was in
  debug, once.
- Models larger than 12 columns in the enumeration; no MIPLIB model; no panel or runner run (the
  runner's tests need a release runner build, not made).
- Engines other than `Simplex(.dual)` in my searches; `afterDropping: .solvedAgain` with clique cuts.
- A table with probing or merged cliques through the search (unreachable; only through the loop
  directly, with enumerated tables).
- The whole target was not run; only the group's suite and mine. The Lean files were not compiled.
- Timing numbers are debug, with other tests running beside them; the two timing tests use wide
  margins (a factor of 3 to 5).
