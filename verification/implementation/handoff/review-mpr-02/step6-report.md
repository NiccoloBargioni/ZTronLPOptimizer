# Review of step MPR-02.6 (the outcomes of the presolve), 2026-12-22

Reviewer of row MPR-02.6 (Opus 5.5 · high, this step). Tree: `step6/tree` (the package after
step 7). Test file: `step6/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step6Tests.swift`
(1 finding test, red; 7 confirmations, green; under 0.01 s of test time in debug). Output:
`step6/review.log`. Sources: `BranchAndBound.swift` was edited for two mutants and put back
byte for byte (`cmp` against `step6/scratch/BranchAndBound.swift.orig`: equal).

## Findings

### 1. Medium: a `.solved` presolve can hold a record, and three sentences say it cannot

- **Where:** the doc comment of `MILPPresolve.reduce`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift:49-52`
  ("a model it solves is `.optimal` at the expanded point, once the problem as given admits
  that point"); the row's own words ("`.solved` answers `.optimal`"); and, older than this
  group, `Presolve.Outcome.solved` at `Sources/ZTronLPCore/Model/Presolve.swift:76`
  ("`expandPrimal([])` is an optimal solution").
- **What happens:** `PresolveWorkspace.assemble()` (line 1350) answers `.solved` whenever no
  row and no column is left, whatever `unboundedColumn` holds. On `solvedWithARecord`
  (minimize 5·x0 − x1 + x2, x0 + x1 + x2 ≥ 1, x0 fixed at 2, x1 with no upper bound) the
  presolve of `.reduce` ends `.solved` with `unboundedColumn == 1`; `expandPrimal([])` is
  (2, 0, 0) with the objective 10, and (2, 1e6, 0) holds every row with the objective
  −999 990. The model is unbounded.
- **The code is right:** the search reads the record before the `.solved` path and answers
  `.infeasibleOrUnbounded` with the record's warning, with the primal simplex, the dual
  simplex and the interior point (confirmation `aSolvedPresolveWithARecordAnswersTheRecord`).
  Built as the sentences read, it would answer `.optimal` at 10 for an unbounded model. The
  ordering is not pinned by the group's tests (their `.solved` model has no record), so a
  later edit made "as documented" would pass them.
- **How I know:** ran it (`review.log`).
- **Smallest repair:** either the presolve ends `.reduced` where it holds a record (a change
  in `assemble()`, outside this group; the simplex and the interior point read the record
  before `.solved` too, not checked here), or the three sentences say that a record comes
  first ("a model it solves, with no column recorded as improving forever, is `.optimal`
  …"). With the second repair the finding test goes and the confirmation stays.
- **Test:** `ReviewMPR02Step6FindingTests.aSolvedOutcomeCarriesNoRecordOfAColumnThatImprovesForever`
  (red: `.solved` with the record `Optional(1)`).

No other finding. Nothing found that changes `.boundsOnly`: every line the step adds that
acts is behind `reducing` (false for `.boundsOnly`) or `reduction != nil`; `rootPresolve`'s
new parameter defaults to the old switch; on the seven models below `.boundsOnly` answers
with the warnings it gave before the group ("the LP relaxation is unbounded" alone).

## The open choices (item 1 of the brief)

- **The record is checked before it is the answer (open choice 2).** Safe, and what §4.1 as
  revised on 2026-12-12 asks of every engine that answers from the record. The fallback
  runs the search with the presolve of `.boundsOnly`, not "without presolve" as §4.1 words
  it for a solve; that is the search's own default and its answer is the `.boundsOnly`
  answer to the last bit (status, objective, bound, point, nodes, iterations, with one more
  warning: confirmed under maximization, after a removed column, with the primal simplex and
  the interior point). Its cost: on a true ray whose fall is below the tolerance (cost
  −1e-12 on an empty column) the answer is `.optimal` at 1 for a model that is unbounded,
  where the row's letter (no check) would answer `.infeasibleOrUnbounded`, which is true.
  That is finding F1 of STB-01 (§13.17 item 28), known, not new; the price of the check is
  paid only where the check refuses.
- **`.infeasibleOrUnbounded` for a model without integer columns.** As the row words it;
  true but weaker than the `.unbounded` that `.boundsOnly` answers, and the reduced root LP
  ending optimal proves the rest feasible (to the tolerance), so `.unbounded` was within
  reach. Low; a choice, not a defect.
- **`.infeasible` from the reduced root LP beside a record.** Sound: the rules of
  `.reduceMILP` keep feasibility (P4 fixes a dominated column without losing a feasible
  point, M1 keeps integer points), and an LP-infeasible reduced problem is an infeasible
  model, as the author's three-cycle model shows.

## What I checked and found sound

- **Index spaces.** `pre.unboundedColumn` is an index of the problem as given (the workspace
  runs on original indices) and the warning prints it as such: on a maximization whose
  reduced problem keeps columns 2 and 3 alone, the warning names column 1
  (`theRecordIsReadInTheOriginalColumnsUnderMaximization`). The ray checked is
  `unboundedColumnRay()`, of the problem as given: on a column whose slack rule P5 removed,
  the ray is (1, 1, 0, 0), the column alone (1, 0, 0, 0) does not pass `rayCheck`, and the
  record's answer stands (`theRecordsRayIsThatOfTheProblemAsGiven`). In the fallback `pre` is
  replaced before `lp`, the tree, the workers and `reduction` are made, so nothing reads the
  reducing run's indices after it.
- **Directions and sense.** A column that falls forever (direction −1) and one that rises
  under maximization answer the same.
- **Objectives and bounds.** The record path reports no objective, bound or history. A
  maximization the presolve solves reports −4 as objective, bound and the one history entry,
  at (2, 4, 2), admitted, as `.boundsOnly` does, with three engines
  (`aSolvedMaximizationIsTheModelsOptimum`).
- **An infeasible presolve under `.reduce`** reduces nothing: same warnings as `.boundsOnly`,
  same root basis and dual ray, no "presolved relaxation" warning
  (`anInfeasiblePresolveLeavesTheRootAsGiven`).
- **A record beside a model with no integer point** (2·x1 − 2·x2 + 2·x3 = 1 over integers,
  which neither the presolve nor the relaxation sees): `.infeasibleOrUnbounded`, no point;
  true, the model is infeasible (`aRecordBesideAModelWithoutAnIntegerPointClaimsNoPoint`).
- **The row's test** (`presolveOutcomesBecomeStatuses`) meets "done when" as worded: three
  hand-built models, one per outcome, each status and the point of the solved one checked.

## Mutants

- **Survived the group's tests, killed by mine:** `BranchAndBound.swift:413`
  `let reduction: Presolve? = reducing ? pre : nil` (the step's line without
  `&& presolveInfeasible == nil`). Run: the 17 tests of `ReducedSearchTests` pass; an
  infeasible presolve then gets the warning "the root analysis describes the presolved
  relaxation" and an expanded root (no duals, no rays) for a search that ran on the problem
  as given. Killed by `anInfeasiblePresolveLeavesTheRootAsGiven`.
- **Killed by the group's tests:** `BranchAndBound.swift:479` `presolve == .reduce` for
  `reduction != nil` (run: `aRecordWhoseRayDoesNotPassIsNotTheAnswer` fails, 3 issues; mine
  too). By reading, also killed: removing line 480 (the `.infeasible` decision), removing
  `reducing = false` (line 404), the fallback re-run in mode `.reduce`, tolerance 0 in the
  ray check.
- **Equivalent or near:** `tolerances.primalFeasibility` for `dualFeasibility` at line 400
  (both 1e-7 by default); dropping `presolveInfeasible == nil` at line 399 (an infeasible
  result carries no record); dropping line 403 (the fallback's infeasibility): on the one
  model I built for it (x1 + x2 = 1.5 over integers in [0, 1] beside a refused record) the
  presolve of `.reduce` finds the infeasibility first, so the fallback is not reached; I
  found no model that reaches it, and without it the search would run on the problem as
  given and lose only the warning. Not run.

## Not checked

- A refused record whose `.boundsOnly` presolve then finds the model infeasible (line 403):
  no model found.
- A record with cuts on, with several workers, under a time limit that stops the root LP
  (read only: the stop returns before the record is read, `.noSolution`), and with an engine
  of a third party.
- A ray that passes `rayCheck` within the tolerance but is no exact ray (the answer
  `.infeasibleOrUnbounded` could then be given for a bounded model): the same limit as every
  checked "unbounded" in §4.1, not this step's; no model built.
- Whether the simplex and the interior point, which also read `.solved` and the record, order
  them as the search does (finding 1's first repair would touch them).
- Release build; the whole branch-and-bound target; the corpus.
