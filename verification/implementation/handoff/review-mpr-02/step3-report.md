# Review of step MPR-02.3 (admission on the original), Opus 5.5 · high

Tree: `step3/tree` (the package after step 7). Test file:
`step3/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step3Tests.swift` (2 finding
tests red, 5 confirmations green, `step3/review.log` run 2, 0.4 s in debug). Mutant run:
`step3/scratch/mutants.log`. Sources restored byte for byte (`cmp` against
`step3/scratch/*.orig`).

## Findings

### F1 — medium: doc comments that step 3 makes false (TreeSearch.swift, IncumbentRule.swift)

The step adds a second gate in `offer` but leaves these sentences as they were:

- `TreeSearch.swift` 253–255 (`expand`): an integral LP point "is rounded and becomes the
  incumbent if `IncumbentRule` admits the rounded point". With `.reduce` it becomes the
  incumbent only if its expansion also passes the rule on the problem as given.
- `TreeSearch.swift` 277–278: "The node is then closed by the ordinary cutoff test." After a
  dropped offer the cutoff has not moved and the node is not closed by it; it goes to the
  branch below (lines 287–299), whose comments, "the rounding moved the point out of the
  feasible set, or the engine's point was never in it" and "the LP point is the admitted
  point", are not what happened either.
- `TreeSearch.swift` 462–472 (`isFeasible`): "Whether a point may become an incumbent … on
  the problem the search holds, which is the problem after the bounds-only presolve …: every
  row and column is there". With `.reduce` the search holds the reduced problem (rows and
  columns removed; false since step 2), and passing it is not enough to become an incumbent
  (step 3).
- `IncumbentRule.swift` 5–6: "It is measured on the search's working problem" — with
  `.reduce` it is measured on the problem as given as well.

What can happen to a user: nothing in the answers; a reader of these comments is misled about
when a point becomes an incumbent and what problem the search holds. How I know: read. Test (added on the coordinator's word, reads the sources): `ReviewMPR02Step3FindingTests.noDocCommentSaysTheSearchsProblemAloneAdmitsAnIncumbent`, red with 3 stale fragments (review.log, run 2). Smallest repair: one clause in each ("and, in a search on a reduced problem, its
expansion passes the rule on the problem as given in `offer`"; "after a dropped offer the
node goes on below"; "with `.reduce`, the reduced problem, with rows and columns removed").

### F2 — low: the doc of `MILPPresolve.reduce` (BranchAndBound.swift 42–43)

"A search that ends without a point after it dropped one ends `.numericalFailure`, not
`.infeasible`." Only for a tree that runs empty (`closeReason == .complete`) or the root path;
a search stopped by a node, time or memory limit after a drop ends `.noSolution(stoppedBy:)`
as before. Read, not run. Test: `ReviewMPR02Step3FindingTests.theDocOfReduceSaysWhichSearchEndsInAFailure`, red with 1 stale fragment (review.log, run 2). Repair: "A search whose tree runs empty without a point …".

No finding in the code of the step: I found no wrong answer, lost answer, index-space mix or
change of the default.

## Checked and found sound

- **The row as worded.** `offer` expands every candidate and admits it on
  `reduction.original` at the search's feasibility tolerance before
  `SearchTree.offerIncumbent`; every place that hands a point to the tree goes through `offer`
  (lp leaf line 280, rounding 553, diving 584; `offerIncumbent` has no other caller; no root
  heuristic seeds the tree). A dropped point is counted (atomic, shared by the copies of
  `TreeSearch` in the worker tasks, read after `waitForAll`) and one warning gives the count.
- **The default search.** Every change is behind `if let reduction` / `dropped > 0`, and the
  counter is only incremented inside `if let reduction`; `.boundsOnly` passes `reduction: nil`
  (and so does a `.reduce` search whose presolve found the model infeasible or whose
  unbounded-column ray was refused). The pure-LP return builds the same `primal` as before.
  The group's `theDefaultSearchIsWhatItWasBeforeTheGroup` pins four runs bit for bit.
- **What a dropped point does to the claims.** In `expand` a dropped leaf hands over
  `min(bound, pointObjective)` as `pruned`, which `SearchTree.prunedBound` keeps in
  `partsMinimum`: no `.optimal` and no `bound` is claimed past a dropped point, and a tree run
  empty with a drop answers `.numericalFailure`, not `.infeasible` (read; the dropped leaf's
  region is lost, so the answer can be `.feasible(.searchExhausted)` instead of the optimum —
  the author's open choice 1, safe; its other reading, a rerun with `.boundsOnly` after a
  drop, would answer `freedThenLoosened` at 0.55 at the cost of a second search).
- **The author's reading of the row's test (open choice 4).** `incumbentHistory` holds no
  point. Run with the search's real parameters (objective step of the reduced problem, node
  iteration limit; the author's helper uses neither), the search by hand has the reported
  `incumbentHistory` entry for entry on all 33 models of the family that reach the tree (43
  entries, 38 points read, each admitted on the model): the points read are those of the
  history — `theHeldPointsAreThoseOfTheReportedHistory`.
- **The tolerance, both ways.** `freedThenLoosened(big:)` misses its first row by big·5e-8:
  at big = 2 (1e-7) the MILP and the LP are admitted and answered `.optimal`, no warning; at
  big = 3 (1.5e-7) both are dropped — `theAdmissionIsAtTheSearchsFeasibilityTolerance`.
- **The count in the warning and the status** equals the number of drops of the same search by
  hand (4 on `freedThenLoosened()`) — `theWarningCountsTheDroppedCandidates`.
- **Index spaces with cuts and with workers.** With `cuts: .default` (the loop's LP adds rows
  only, so candidates keep the reduced columns) and with 4 workers, `.reduce` drops nothing
  on the 50 models, its point has `problem.n` values, passes the rule on the model and has the
  `.boundsOnly` optimum within 1e-6 — `cutsAndWorkersKeepTheColumnsOfTheProblemAsGiven`. (Seen
  on the way, not this step's: with cuts, seed 12 ends `.feasible(.searchExhausted)` under
  `.boundsOnly` and `.optimal` under `.reduce`, at objectives 3e-8 above the no-cut optimum of
  this maximization in both modes: a tolerance matter of the cut loop.)
- **The root admission of a pure LP is not a refusal of healthy programs.** `IncumbentRule`
  is stricter than the simplex's own relative check, so a pure LP that `.boundsOnly` returns
  unchecked could in principle be refused under `.reduce`. On 13 netlib programs it refuses
  none (probe; 10 of them in `noNetlibProgramIsRefusedAtTheRoot`: `.optimal` at the reference
  optimum, no warning); their points violate by 1e-11 at most.

## Mutants

All three survive the group's tests (`ReducedSearchTests`, 18 of 18 green with all three
applied; `scratch/mutants.log`) and are killed by the review's file:

- `BranchAndBound.swift` 699: `droppedCandidatesWarning(dropped)` → `droppedCandidatesWarning(1)`
  (the step's tests only look for one warning containing "does not admit"): killed by
  `theWarningCountsTheDroppedCandidates`.
- `TreeSearch.swift` 449: `feasibility: feasibility` → `2 * feasibility` (the step's models
  miss by 0.05): killed by `theAdmissionIsAtTheSearchsFeasibilityTolerance` (MILP case).
- `BranchAndBound.swift` 514: `tolerances.primalFeasibility` → `2 * …` at the root: killed by
  the same test (LP case).

## Not checked

- A model on which `.reduce` drops one candidate and admits another (the soundness of the
  hand-over after a drop is read, not run).
- Release build; `InteriorPoint` or a third-party engine as node engine with `.reduce`;
  netlib beyond 13 programs; MIPLIB.
- The objectives and bounds reported (step 4), the root analysis (step 5), the presolve's
  outcomes (step 6): read only where step 3's code touches them.
