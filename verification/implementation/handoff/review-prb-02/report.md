# PRB-02 (the clique table): review of the whole group

Reviewer: Opus 5.5 · high (row PRB-02.6). Frozen tree `REVIEW/tree`, debug build, 2026-12-22.
Test file: `tree/Tests/ZTronLPCoreTests/ReviewPRB02Tests.swift` (suites
`ReviewPRB02FindingTests`, 1 test, red; `ReviewPRB02ConfirmationTests`, 7 tests, green); output
in `review.log`. Both suites: 22 to 32 s of tests in debug. Every source file edited for a
mutant was restored from `scratch/orig/` and compared byte for byte after each mutant and at
the end (127 files of `tree/Sources`, shasums identical; `cmp` of the three edited files: same).

## Findings

One finding. No unsound clique, no unsound adjacency, no wrong index, no false doc sentence
found.

### F1 — low (time) — the merge walks are quadratic in the cliques of a shared literal that is not their lowest

- **Where:** `Sources/ZTronLPCore/Model/CliqueTable.swift:306-329` (`isContainedInAnother`, the
  containment pass of `mergeEdges()`, line 280) and `:107-118` (`adjacent`, asked per candidate
  and member in the growth at line 269).
- **What happens:** both intersect two ascending id lists by a merge walk that steps one id at a
  time. When a clique's own lowest literal has a short list but another of its literals (a hub)
  is in k cliques, the walk steps through the hub's list up to the clique's id: O(position)
  per clique, O(k²/2) for the containment pass, and the same again for the growth of edges on
  the hub (each candidate is tested against the hub member). This is not the author's finding
  (`CliqueTableFindingTests`, cliques sharing their LOWEST literal, whose list `add` and the
  containment test start from): here every clique has its own lowest literal, and the repair
  the author names (look in the shortest id list, start the containment test there) changes
  nothing, since the walk is already started from the short list.
- **Numbers (debug, `mergeEdges()` only):** k cliques {x_k, h̄} with one hub h in the highest
  column, each x_k also in a row clique {x_k, w_k}; against the same with a hub per k:

  | hub cliques | as rows | as probing edges | apart (rows / edges) |
  |---|---|---|---|
  | 4,000 | 0.32 s | 0.77 s | 0.033 s / 0.066 s |
  | 8,000 | 1.20 s | 2.18 s | 0.068 s / 0.088 s |
  | 12,000 | 5.09 s | 10.5 s | 0.19 s / 0.24 s |
  | 16,000 | 8.8–9.3 s | 11.7–18.8 s | 0.20–0.23 s / 0.21–0.38 s |

  ×3.8 per doubling: quadratic. The shape is a facility location model with the customers'
  columns before the facilities': `x_ij − y_j ≤ 0` gives {x_ij, ȳ_j} (probing gives the same
  pair as an edge from an aggregated capacity row), and each x_ij is in its assignment row's
  clique; per facility O(I²/2) steps. Runs in every run of mode `.reduceMILP` (the search's
  `presolve: .reduce`), after the last `stop` question of `Presolve.run`. Not a wrong answer.
- **How I know:** ran it (`review.log` §1 and §3).
- **Smallest repair:** in both walks, when one list is much shorter than the other (say 8
  times), look each id of the short list up in the long one by binary search from the last
  position found (galloping): O(short · log long). The author's own repair (start from the
  shortest list) is still needed for `add`.
- **Test:** `ReviewPRB02FindingTests/manyCliquesSharingTheirHighestLiteralCostAboutWhatAsManyApartCost`
  (16,000 hub cliques; asks for at most 20 times the cost apart, as the author's test does; 44
  and 56 times today). `REVIEW_PRB02_HUB` sets the count.

## The judge-first points

1. **Soundness of every stored clique and of `adjacent`: sound.** `theTableIsSoundOnMixedModelsUnderEveryRuleSet`
   with `REVIEW_PRB02_SEEDS=1000`: 5,000 models (my mixed generator: general columns in [0, 3],
   [0, 2], [−1, 2], continuous columns beside the binaries, equality rows, coefficients 2, 0.5,
   −2 and 1.0.nextUp, sides 1e-17, 1e-12, 1e-7 and one ulp from the count, rows no binary point
   meets; PRB-01's review models and their noisy variants; the group's two generators on other
   seeds) × 18 rule sets (none, fixed, v01, the point-keeping set, all, milp, milp without P4,
   milp without M1, each with and without `.probing`) and 2 random sets of the 17 bits: 90,000
   runs, 15,842 infeasible (each with the empty table), 74,158 enumerated (exact vertex oracle
   for the continuous columns), 138,751 cliques (108,449 row, 24,668 probing, 5,634 merged),
   462,641 adjacent pairs against 949,182 feasible assignments: 0 failures. Checked per run:
   every literal on a column binary in the REDUCED problem; every clique sums to at most 1 and
   no adjacent pair is both 1 at every feasible assignment; `adjacent` symmetric; cliques
   sorted, on distinct columns, listed by `cliquesOf`; `.probing` of 2, `.merged` of 3 or more,
   `.row` exactly a clique `addRows(of: reduced)` gives; none contained in another; a second
   `mergeEdges()` a no-op. The default run (12 seeds, 1,080 runs) is in the green suite.
2. **Index spaces: sound.** Read: `probeAll` translates the edges back through
   `working.columnOrigin` (`PresolveRules+Probing.swift:401-406`) into the workspace's
   (given) indices; `cliqueTable(of:columnOrigin:)` (`CliqueTable.swift:361-388`) maps through
   the final `columnOrigin` and drops an edge whose column left or is not integer with bounds
   exactly 0 and 1 in `reduced`; a restart of the passes (`Presolve.run`, implied-free
   promise) makes a new workspace, so no edge of the first run survives into the second; the
   search's `.boundsOnly` fallback re-runs presolve (no table). No path reads one index space
   as the other. Measured: the sweep's binary check meets edges on columns fixed at 1 that stay
   (12 runs under mutant MC) and the code drops them; `anEdgeOnAColumnThatIsNotBinaryInTheReducedProblemIsDropped`
   pins each of the four checks.
3. **The open choices:**
   1. `cliquesOf` as a function: sound; the other reading only makes the index rule public.
   2. x with x̄ stored when a caller adds it: sound (`clique_with_both`); presolve's table
      never holds one (the sweep checks distinct columns on every run); an edge {x, x̄} grows
      only by a literal adjacent to both, which is then 0, a true clique
      (`anEdgeOfALiteralAndItsComplementGrowsOnlyByALiteralThatIsZero`). Refusing it costs a
      caller a valid clique; shrinking it would be wrong.
   3. Count as an exact comparison of doubles: sound, and so is the other reading: over 0/1
      values any ru in [1 − |N|, 2 − |N|) makes the same clique, so the sum in doubles never
      passes an invalid one. The exact reading costs cliques of rows whose side is off by
      noise (`x + y ≤ 1 + 1e-7`: none), which HiGHS takes with its feasibility tolerance.
   4. "Tried" counts only literals of other columns, from the lowest member's cliques: sound;
      the other reading tries only the 32 lowest literals of the table. Pinned
      (`aLiteralOfAHeldColumnIsPassedOverWithoutCountingAsATry`, `aLiteralInTwoCliquesOfTheLowestMemberIsTriedOnce`).
   5. No growth by a member's complement: sound; the other reading gives valid cliques that
      say "the others are 0", which probing fixes already.
   6. Contained cliques of every origin removed: sound for CUT-23. A `.row` clique left in the
      table is still exactly a clique of a row of `reduced` (checked on every run of the
      sweep). A row clique inside a merged one loses its origin (`aRowCliqueInsideAMergedCliqueLosesItsOrigin`),
      so the separator no longer skips a clique inside it; such a clique is never violated
      where the row holds, so nothing invalid is added. Cost of the reading as built: a row
      clique of two is never grown, and probing finds every two-entry packing row again as an
      edge, which the row keeps: an edge formulation (x_i + x_j ≤ 1 rows) is never merged into
      larger cliques, with or without `.probing` (adjacency is the same; only a separator that
      grows by adjacency recovers them).
   7. Empty table for an infeasible run: sound (claims nothing); `nil` would cost a reader a
      case.
   8. The table built in `assemble(withCliqueTable: true)`: sound; probing's own `assemble()`
      builds none (read).
   9. The finding's test outside the kits: process, nothing to judge.
4. **The merge.** Independent of the order of the edges (the author's test); of rows against
   edges, the adjacency is independent and the cliques are not, as the doc says
   (`adjacencyDoesNotDependOnWhetherRowsOrEdgesCameFirst`, 80 tables, and the triangle of rows
   with an edge on one of them: three row cliques against one merged clique); `Presolve` always
   adds rows first. Removal never loses an adjacency: `add` keeps no two equal cliques, so a
   removed clique always has a different, larger one (C4); mutant MH (equal cliques kept) is
   killed by 14 group tests, step 6's among them. A second call is a no-op (argued: adjacency and the candidate
   lists are unchanged; checked on every sweep run). A clique never grows by a literal of a
   column it holds (author's test; MA, MB pinned).
5. **Cost.** F1 above besides the author's finding. `addRows` is O(nnz) plus `add`; a
   set-partitioning model with thousands of rows has short id lists unless a column is in
   very many rows (then the author's finding) — not measured. Everything of the table runs
   after the last `stop` question (`Presolve.swift:830-834`): `addRows`, the edge mapping and
   the whole `mergeEdges()`; the author says so in the text of the finding; not reported again.
6. **Unchanged elsewhere: yes.** Read the diff: other modes get `cliqueTable: nil` and
   nothing else; `.reduceMILP` gets the property only. The author's hash test passed on the
   frozen tree (1600 runs). Note: the search's `presolve: .reduce` uses `Rules.milp`, which has
   no `.probing`: its table holds row cliques only, and no edge is ever merged there.

## Checked and found sound (with what ran)

- The sweep above (`theTableIsSoundOnMixedModelsUnderEveryRuleSet`; long run in `review.log` §2).
- Each of the four not-binary checks of `cliqueTable(of:columnOrigin:)` on a workspace with
  edges handed in (`anEdgeOnAColumnThatIsNotBinaryInTheReducedProblemIsDropped`).
- The try count of the merge (`aLiteralOfAHeldColumnIsPassedOverWithoutCountingAsATry`,
  `aLiteralInTwoCliquesOfTheLowestMemberIsTriedOnce`).
- Order of rows against edges (`adjacencyDoesNotDependOnWhetherRowsOrEdgesCameFirst`).
- A row clique's origin after a merge (`aRowCliqueInsideAMergedCliqueLosesItsOrigin`).
- An edge {x, x̄} (`anEdgeOfALiteralAndItsComplementGrowsOnlyByALiteralThatIsZero`).
- Every theorem name the group's doc comments and tests cite exists in `CliqueTable.lean`.
- HiGHS v1.16.1 `HighsCliqueTable.cpp` read for row extraction (it compares with `feastol`;
  the group compares exactly: choice 3) and for `addClique`.

## Mutants

Run with `scratch/mutate.py` and `scratch/run-mutants.sh` (filter
`(CliqueTableTests|ReviewPRB02ConfirmationTests)`, 32 tests); logs `scratch/mutant-*.log`.

| Mutant | Step | Unsound? | Group tests that kill it | Step 6's enumeration | Review tests |
|---|---|---|---|---|---|
| MA: a held column's literal counts as a try | 4 | no | none | passes | `aLiteralOfAHeldColumnIsPassedOverWithoutCountingAsATry` |
| MB: `neighbours` keeps a literal once per shared clique | 4 | no | none | passes | `aLiteralInTwoCliquesOfTheLowestMemberIsTriedOnce` |
| MC: no lower-bound test in `cliqueTable(of:)` (edge on a column fixed at 1 kept) | 5 | no (literal of a non-binary column) | none | passes | `anEdgeOnAColumnThatIsNotBinary…`, the sweep |
| MD: a literal joins when adjacent to the lowest member only | 4 | yes | 6 tests | kills | the sweep and 3 more |
| ME: ≥ side count `|P| − 2` | 3 | yes | 4 tests | kills | the sweep |
| MF: entries read by sign, not ±1 | 3 | yes | `theCountTestIsOnEntriesThatAreExactlyPlusOrMinusOne`, `rowsAreScannedInOrder…` | **passes** (its models have ±1 entries only) | the sweep at 100 seeds (1034 failures), not at the default 12 |
| MG: edge on a removed/non-binary column kept with its stale index | 5 | yes | `anEdgeOnAColumnThatLeftOrIsNoLongerBinaryIsDropped` | kills (index out of range, the process stops) | `anEdgeOnAColumnThatIsNotBinary…` |
| MH: `add` keeps an equal clique (containment then drops both copies) | 1 | yes (adjacency lost) | 13 tests | kills | the sweep and 2 more |
| MI: edges that did not grow before the grown cliques | 4 | no | `mergingKeepsTheAdjacency…` (second call) | passes | the sweep (second call) |

By reading (not run): complementing the wrong sign is killed by `packingRowsBecomeCliques`
(`x + y ≥ 1` gives {x̄, ȳ}); `adjacent(a, a)` true by `adjacencyFollowsTheCliques`; a
duplicate literal kept twice by `aCliqueOfFewerThanTwoLiteralsIsSkippedAndARepeatedLiteralIsHeldOnce`.
Step 6's test, never seen red on a wrong table before, kills MD, ME, MG and MH; it lets MF
pass (the step-3 tests kill it). Its doc and the row's "done when" are met as worded.

## Not checked

- No release build; no other test target than Core's two suites (and no whole-Core run).
- No MIPLIB model: the costs of F1 and of the author's finding on a real model are not
  measured; the set-partitioning case is argued, not measured.
- Tolerance-feasible points: the oracle takes a point within 1e-9; a point that the presolve's
  tolerances admit and the oracle does not is not checked (where the Lean claims stop too).
- The expansion property the edges' validity rests on is cited (MILPReduction.lean) and
  confirmed only by the sweep, not read rule by rule.
- CUT-23's separator itself (being built elsewhere); what it does with the table is taken
  from the brief.
