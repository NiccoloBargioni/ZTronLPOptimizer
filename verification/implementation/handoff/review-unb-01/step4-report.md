# Review of UNB-01.4: the fields of the answer `.unbounded` (2026-12-22)

Reviewer of this step alone (row UNB-01.4, "Opus 5.5 · high, this step"). Tree: `step4/tree`
(the group after step 5). Test file:
`step4/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step4Tests.swift`, run in
`step4/review.log` (7 tests: 3 findings red with 4 issues, 4 confirmations green; 0.08 s of
tests in debug). Mutant logs in `step4/scratch/`. `BranchAndBound.swift` was restored byte for
byte after each mutant (`cmp` with `scratch/BranchAndBound.swift.orig`: equal).

## Findings

### 1. Medium: two new doc sentences claim every answer `.unbounded` of a model with integer columns

`Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, lines 156–158 (`incumbentHistory`: "An
answer `.unbounded` of a model with integer columns has one entry: its `primal`, the
feasible point …") and lines 151–153 (`lpIterations`: "Behind an unbounded root LP of a model
with integer columns a search for one feasible point decides the answer").

What happens: `ReviewMPR02GroupModels.unboundedBehindAFixedInteger` has an integer column
(fixed at 2). Under `presolve: .reduce` the presolve removes it, the reduced problem is a
linear program, and the answer is `.unbounded` from line 581 (`finished(.unbounded, root:)`):
no `primal`, **0 entries** in the history, `incumbents == 0`, `root.primalRay == nil`, not the
proof's warning, and no search for a point. Under `.boundsOnly` the same model gives 1 entry.
The `lpIterations` sentence is false more widely: under `.reduce` with integer columns kept
(`band`) and behind a ray that does not pass, no search for a point runs at all (line 533).
So a caller who takes the doc at its word reads `incumbentHistory[0]` or `primal!` on an
answer `.unbounded` of an integer model and finds nothing there. Ran it (premises green).

Smallest repair: say which answers they are. `incumbentHistory`: "An answer `.unbounded` that
the search for a point decided (specification v0.2 §9.5) has one entry …; one from the root LP
of a linear program (a model without integer columns, or one whose integer columns the
presolve of `.reduce` removed) has none." `lpIterations`: "Where a search for one feasible
point decides the answer behind an unbounded root LP (§9.5), its nodes and iterations …".
Test: `ReviewUNB01Step4FindingTests.twoDocSentencesClaimEveryUnboundedAnswerOfAnIntegerModel`
(2 issues: both sentences stand).

### 2. Low: the work of the search for a point is reported nowhere (open choice 8, the counts)

`BranchAndBound.swift` lines 565–569 (`nodesProcessed: 0, nodesOpen: 0, lpIterations: 0`)
and `feasibilitySearch` (line 886), which returns the outcome and the point only. On the
group's subset sum with a free column (deterministic) the search for a point processes **45
nodes and 151 LP iterations**; the answer reports **0 and 0**, and only its `seconds` show
that anything ran. The runner's `nodes`, `lpIterations` and `nodesPerSecond` then read 0 for
a run that searched (up to the whole time limit on a model where it does not end). The
reading is documented (the `lpIterations` doc) and gives no wrong answer: safe. The other
reading costs little: `feasibilitySearch` returns the inner analysis's two counts and the
summary adds them (then the doc and the group's `nodesProcessed == 0 && lpIterations == 0`
change). Ran it. Test: `ReviewUNB01Step4FindingTests.theWorkOfTheSearchForAPointIsReportedNowhere`.

### 3. Low: the MIPLIB panel does not check the point of an answer `unbounded`

`Scripts/miplib/run-panel.py` line 548: `bad_point = has_point and
status.startswith(("optimal", "feasible")) and (…)`. Since this step the point is half of the
proof, and the runner (`Scripts/miplib/Sources/Runner/main.swift` lines 227–233) writes
`violationBounds`, `violationRows` and `integrality` for it, as for every record with a
`primal`. The panel ignores them under `unbounded`, so a point outside 1e-5 under a claim
`unbounded` is scored ✓ on a model the solu file lists as unbounded. Read, not run. Repair:
`status.startswith(("optimal", "feasible", "unbounded"))` (a prefix "unbounded" does not
match "infeasibleOrUnbounded"). Test:
`ReviewUNB01Step4FindingTests.thePanelDoesNotCheckThePointOfAnUnboundedAnswer`.

## Checked and found sound

- **The row as worded** (read, and the group's test on 8 models, 3 engines): `primal` is the
  point of `feasibilitySearch`, admitted there on `problem`, the problem as given (line 892);
  `objectiveValue`, `bound` and `gap` are `nil`; one entry, source "feasibility", node 0;
  `violation` measured on the problem as given; the warning is present; the root's ray is the
  one `unverifiedRootRay` passed on `problem` (for the interior point, `root.crossover`). The
  "done when" is met as worded.
- **Nothing else changes.** The step's code is inside `case (.feasible, .some(let point))`
  only; the rest of the diff is doc comments and two static strings (read; the group's
  `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`). A linear program keeps its answer: no
  point, no entry, no event, not the warning (confirmation `aLinearProgramKeepsItsUnboundedAnswer`).
- **The proof the warning names holds on the suite's models:** the point plus k integer steps
  along the root's ray is admitted on the problem as given and strictly better, k = 1, 10,
  1000, on 6 models × primal and dual simplex (`thePointAndTheRayGiveEverBetterPoints`).
- **The entry's objective** is the model's own, with sense and constant: 7.25 + z on a
  maximized model with constant 7.25, in the history and in the event
  (`theEntryIsInTheModelsSenseWithItsConstant`; every model of the group has constant 0).
- **The event (open choice 8, first half):** one `.newIncumbent` before `.finished`, as the
  path of a linear program sends one with "lp" (line 615); the outer events only (group test).
  A `Portfolio` relays it as any other. Sound.
- **Callers that read `primal == nil` on `.unbounded`:** `Portfolio` (the status is conclusive;
  the point is passed through), `Automatic` (through `Portfolio`), `ConditioningAnalyzer` via
  `Conditioned` (gets the point with the root's basis, as it already does for every answer of
  branch and bound with an incumbent: not new), `Enumeration` (LP solves only), the runner
  (prints the point's violations: new fields in those records; finding 3 for the panel).
  `hasSolution` stays false, as for the LP engines' `.unbounded`, which also carry a point
  (README risk 9 already says to read the status first).
- **Dead values:** `closeReason`, `incumbent`, `provenBound`, `relativeGap` of the summary at
  lines 565–569 are not read by `finished` (equivalent mutants; harmless).
- **The 8 tests of other files** listed in the brief: by the author's account (read, not
  re-run) each shows a changed answer, not a wrong one: both sides `.unbounded` with admitted
  points. Not verified by me: seed 20084, whose point has a row violation of 6.1e-5 that the
  incumbent rule admits (large numbers).

## Mutants (one-line, run with the group's suite and my confirmations)

- M1, line 562, the entry's `seconds: secondsSince(started)` → `seconds: 0`: **survives the
  group's 18 tests**; killed by `theEntryIsTimedWithinTheAnswer`.
- M2, line 560, `problem.objective(at:)` → `problem.internalObjective(at:)`: killed by the
  group's tests (2 issues) and by `theEntryIsInTheModelsSenseWithItsConstant` (2 issues).
- Read, not run: dropping the event, the warning, the point or the entry, `node: 1`, another
  source, `lpIterations: rootIterations`: each fails an assertion of the group's two tests.

## Not checked

- The tolerance on which "prove" rests (`rayCheck` at its default, `admits` within
  `primalFeasibility`; Lean `u5a_tolerance_proves_nothing`): step 3's, not repeated here.
- The doc of `SolveStatus.infeasibleOrUnbounded` and README line 584 (made untrue by step 3,
  noted by the author). The `gap` doc ("`nil` without an incumbent") is not false as worded.
- The interior point and threads > 1 in my own tests (only through the group's); the facade's
  and other targets' tests; `Automatic()` on these models; the whole branch-and-bound target;
  a release build; seed 20084.
