# Code review of step UNB-01.1 (the search can stop at its first incumbent)

Tree: `step1/tree` (the package after the whole group, steps 1 to 5). Test file:
`step1/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step1Tests.swift`, 5 tests in 2 suites
(1 red finding, 4 green confirmations); with the group's suite 23 tests, 1 issue (the
finding), 0.75 s of tests, `step1/review.log`.

## Findings

### 1. Medium (by the brief's scale: a false sentence in a doc comment; no effect at run time)

`Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, lines 332 to 337, the doc of
`stopAtFirstIncumbent`: "the tree closes with `CloseReason.firstIncumbent` … and the answer is
that point with the status `.feasible(stoppedBy: .nodeLimit)`", with no condition. Two cases the
code builds on purpose make it false:

- A model with integer columns whose presolve (`presolve: .reduce`) removes them all has no
  tree, and the answer is `.optimal`, not `.feasible(stoppedBy: .nodeLimit)`. Ran it: min −y,
  x + y ≤ 6, x ∈ [2, 2] integer, y ∈ [0, 5], with the option: `.reduce` gives `.optimal`, one
  incumbent, an admitted point; `.boundsOnly` gives `.feasible(stoppedBy: .nodeLimit)`. The
  doc's last sentence covers only "a model without integer columns".
- A tree that a limit closed before the first point came keeps the limit's reason (the code's
  own comment in `SearchTree.offerIncumbent`: "The first reason wins"), so the answer is e.g.
  `.feasible(stoppedBy: .timeLimit)`. Shown on the tree (close `.timeLimit`, then offer: the
  point is taken, the reason stays `.timeLimit`); in a search it takes a race of parallel
  workers (a worker in flight offers after another one's gate closed the tree).

The doc of `SearchTree.stopAtFirstIncumbent` (`SearchTree.swift` lines 155 to 158, "the first
incumbent closes the tree with the reason `.firstIncumbent`") says the same without the
condition. Nobody is misled at run time: the one reader, `feasibilitySearch`, reads the point
"whatever its status", as its own doc says.

Repair: "… and the answer is that point, with the status `.feasible(stoppedBy: .nodeLimit)`
unless a limit closed the tree before the point came (then that limit's status); a search with
no tree (no integer column, or none left by `.reduce`) answers as without the option." The same
condition in the `SearchTree` doc.

Test: `ReviewUNB01Step1FindingTests.theOptionsDocDoesNotPromiseOneStatusUnconditionally` (reads
the source; 1 issue while the sentence stands).

No other finding.

## Checked and found sound

- **Row UNB-01.1 as worded.** Option `stopAtFirstIncumbent`, `package`, default `false`, in no
  initializer; `offerIncumbent` closes with `.firstIncumbent`; mapped to
  `.feasible(stoppedBy: .nodeLimit)` (the `.noSolution` branch of the mapping is unreachable: the
  tree closes with that reason only after it took a point). "Done when": the group's
  `theSearchCanStopAtItsFirstIncumbent` runs the 20-column knapsack with the option and checks
  `incumbents == 1` and `admits`; it meets the row.
- **The status reaches no caller (read).** The only writer of the option is
  `feasibilitySearch`, on a local copy (`var strategy = self`); it returns `(outcome, point)` and
  no status. The facade does not set it; the MIPLIB runner is a package of its own
  (`Scripts/miplib/Package.swift`), so `package` access does not reach it. The inner search
  cannot call `feasibilitySearch` again (zero costs, no ray passes; step 2's test).
- **No change with the option off (read).** Both new lines in `offerIncumbent` are behind
  `stopAtFirstIncumbent`; the tree's initializer parameter defaults to `false`; no other
  `SearchTree` construction changed; `CloseReason` has no `default:` switch that the new case
  could fall into (one exhaustive switch, in `search`). The group's 16 pinned fingerprints stay
  green.
- **Every path to an incumbent goes through `SearchTree.offerIncumbent`** (read): the only
  writer of `incumbent` and `incumbentHistory`; the only caller is `TreeSearch.offer`, called by
  the node LP's integral point ("lp", also the root's in its expansion), rounding and diving. The
  "restarts" are node-selection restarts in deterministic mode, not new trees. The pure-LP path
  (no tree) does not use the option (finding 1's first case).
- **Several workers whose first point comes from a node LP** (not pinned by the group: its run
  with several workers takes its point from the root's rounding, before any worker starts):
  knapsack, no heuristics, 8 threads, 5 runs: one incumbent, one `.newIncumbent` event,
  `.finished` once and last with the answer's status `.feasible(stoppedBy: .nodeLimit)`, an
  admitted point whose objective is the history's. The actor makes the check and the take one
  step. Test `severalWorkersWithoutHeuristicsTakeOnePoint`.
- **The close comes before the gap test** (the author's report says so; no group test pins it):
  a first point that closes the gap ends the tree with `.firstIncumbent`, not `.gapReached`.
  Test `theFirstIncumbentClosesBeforeTheGapTest`.
- **A tree a limit closed first** still takes the first point and keeps the limit's reason; a
  second point is refused. Test `aLimitThatClosedTheTreeFirstKeepsItsReason`.
- **Open choice 6** (one point and no other, a better one included) is safe: in the feasibility
  search every cost is zero, so no later point can be "better" (objective below 0 − 1e-9); the
  clause matters for the count only. The other reading (take a better point) would let a racing
  worker make a second incumbent and break the row's `incumbents == 1`. I did not reproduce the
  author's "without it `incumbents == 1` does not hold" on the knapsack with heuristics: mutant
  M3 below (the clause removed) passes `theSearchCanStopAtItsFirstIncumbent` in my one run (the
  root's dive is stopped by the gate before it offers); the clause is still pinned by the tree
  test.

## Mutants (each run on the group's suite and mine; `SearchTree.swift` put back and compared with `cmp`)

| | One-line change in `SearchTree.offerIncumbent` | Group suite (18) | Mine |
|---|---|---|---|
| M1 | `close(.firstIncumbent)` moved after `checkGapAndMemory()` | **survives** (all green) | killed by `theFirstIncumbentClosesBeforeTheGapTest` |
| M6 | guard `incumbent.x != nil` → `closed` (refuses every point of a closed tree) | **survives** | killed by `aLimitThatClosedTheTreeFirstKeepsItsReason` |
| M3 | the guard line removed | killed (`theTreeClosesAtItsFirstIncumbent`, 3 issues) | killed too |

Logs: `step1/scratch/mutant-M1.log`, `mutant-M6.log`, `mutant-M3.log`. M1 changes the status
only where `.optimal` would also be true; M6 would turn a point found by a node in flight after
a limit into no point (a feasibility search `.undecided` where it had a point).

## Not checked

- Steps 2 to 5 beyond what touches step 1 (other reviewers); open choice 1 (no limit of its
  own) is step 3's.
- The 8 tests of other files whose expectations the group changes: not run, not read.
- The whole branch-and-bound target, the other targets, a release build: not run.
- The race of finding 1's second case inside a real parallel search: shown on the tree only.
