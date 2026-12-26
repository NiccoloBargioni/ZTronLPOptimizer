# Review of step UNB-01.3 (an unbounded root relaxation is decided)

Reviewer: Opus 5.5 · high, this step. Tree: `step3/tree` (the package after steps 1 to 5).
Test file: `step3/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step3Tests.swift`, run
log `step3/review.log` (debug; the file and the group's suite: 24 tests, 3 red on purpose,
about 2 s). Line numbers are of `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` in the tree.

## Findings

### 1. High: the search for a point has no limit of its own (author's open choice 1)

Lines 538–550. Behind a ray that passes, `feasibilitySearch(problem, context: remaining)`
runs with only the caller's limits. On min −x, 2x − 2y = 1, x, y ≥ 0 integer without
upper bounds (the suite's `integerInfeasible`) the relaxation is unbounded, there is no
integer point, and every branch leaves a box without an upper bound: the search never ends.
`BranchAndBound().solve(lp)` without a time limit does not return; before the group it
answered `.infeasibleOrUnbounded` in 0.14 to 0.49 ms (author's probe). `Automatic()` is
affected the same way (author's facade probe: 5.0 s of a 5 s limit). The default memory
budget is a share of physical memory, so it ends nothing in practice. Measured (ran it):
with a 2 s limit of the test's own the answer is the old one after 2.00 s.
Repair, smallest: a budget of the search for a point's own (a node count, for example a
constant of `Constants.swift`, also under `deterministic: false`), after which the answer is
the undecided one with its warning; the rows give none, so this needs the owner's word. A
node budget does not refuse the cases the suite decides (they take 1 to 124 nodes).
Test: `ReviewUNB01Step3FindingTests.theSearchForAPointEndsOnItsOwnOnAModelWithoutAnIntegerPoint`
(red: 2.0 s against 1 s allowed; it ends by the test's own 2 s limit).

### 2. Medium: two sentences the step makes false

`Sources/ZTronLPCore/Solve/Status.swift` lines 12–17, the doc of
`SolveStatus.infeasibleOrUnbounded`: branch and bound answers it "when the LP relaxation of
a model with integer columns is unbounded — … and the search does not decide which". Since
step 3 it decides, unless the ray does not pass or a limit ends the search for a point.
`README.md` lines 584–585 say the same. The author noted both and left them as not the group's;
it is this step that makes them false. Read, not run. Repair: say that branch and bound
answers it where the ray does not pass, under `.reduce`, or where a limit ends the search
for a point (§9.5). Test: `ReviewUNB01Step3FindingTests.noDocumentSaysThatTheSearchDoesNotDecide`
(2 issues: one per file).

### 3. Low: the check passes a ray that holds only within the tolerance (open choice 3, Lean U5a)

Line 941, `problem.rayCheck(ray)` at the default tolerance 1e-7. `rayCheck` tolerates a
column moving 1e-7 past a bound and a row activity of 1e-7 × max(1, size of its terms) on a
ray of largest entry 1. The step's comment (lines 530–531) gives the check on `problem` as
the defence against a ray of another problem (`u5b`); within the tolerance it is not one.
Model (ran it): min −x s.t. 1e-8·x − y ≤ 0, x ≥ 0 integer, y ∈ {0, 1}; the default search
answers `.optimal`, −1e8. A node engine that solves a looser problem (a wrapper of
`Simplex(.primal)` that drops the row and x's bound) claims the root unbounded with the ray
(1, 0); on the model the row's activity along it is 1e-8, within 1e-7, so the check passes,
the search for a point finds (0, 0), and the answer is `.unbounded` on a model with a finite
optimum. At tolerance 0 the check refuses it (excess 1e-8). Graded low: it needs an engine
whose root is not the model's (not one of the package's, which verify on their own problem;
no package-engine model found), and before the group that engine's answer,
`.infeasibleOrUnbounded`, was false as well. Repair: check at tolerance 0 (the author: 18 of
18 rays of the suite pass at 0), and where a ray passes at the default but not at 0, the old
answer with the step's "does not pass" warning; measure on the sweep's unbounded models
before choosing. Test:
`ReviewUNB01Step3FindingTests.aRayOfAnotherProblemThatPassesOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded`.

## Checked and found sound

- The row as worded: `case .unbounded` with integer columns; the ray from the root's
  `SimplexAnalysis.primalRay` (for `InteriorPoint`, `crossover?.primalRay`); `rayCheck`
  `nil` → `feasibilitySearch` → §9.5's table (point: `.unbounded`; infeasible: `.infeasible`;
  otherwise the old answer); no verified ray: the old answer and a warning. The two "done
  when" tests exist and are green. The reading "`problem`, not `lp`" is the safe one (a ray of
  the bounds-only presolved problem need not be one of the problem as given: P2 frees rows).
- The ray is checked on the problem as given: pinned by
  `theRayIsCheckedOnTheProblemAsGivenNotOnThePresolvedOne` (a vector that passes on `lp`,
  where P2 freed the row, and fails on the model: the old answer with the reason).
- The search for a point gets what is left of the caller's time, not a fresh limit: pinned by
  `theSearchForAPointHasWhatIsLeftOfTheCallersTime` (outer root slowed by 1 s, limit 1.5 s:
  1.50 s in all).
- A cancellation while the search for a point runs gives the old answer and its warning
  alone at once (0.32 s for a cancel at 0.3 s): `aCancellationEndsTheSearchForAPointWithTheOldAnswer`.
- Read: a model with no integer column still reaches `finished(.unbounded, root:)` unchanged
  (line 581); a root that is not unbounded never enters the new code; `.reduce` is refused
  before any ray is read, and where `.reduce` falls back to `.boundsOnly` (refused record)
  `reduction` is `nil` and the ray is read in the given columns; the remaining time is 0, not
  negative, once the deadline has passed (`Deadline.remainingSeconds`); the node limit, the
  memory budget, the threads and the cancellation reach the inner search; the context's
  listener does not (`silenced()`); a maximisation is read in its minimisation form by
  `rayCheck` (`c` stored for minimisation). The eight tests of other files listed in the
  brief show changed answers, not wrong ones, as far as the author's log shows (both sides
  `.unbounded` in every new line); I did not run them.

## Mutants (each a one-line change, run, source put back byte for byte: `cmp` equal)

| Mutant | Group's suite (18 tests) | Killed by |
|---|---|---|
| M2: line 533 `on: problem` → `on: lp` | survives | `theRayIsCheckedOnTheProblemAsGivenNotOnThePresolvedOne` (2 issues) |
| M4: line 543 time limit not set (the inner search counts the caller's full limit again) | survives | `theSearchForAPointHasWhatIsLeftOfTheCallersTime` (2.55 s) |

Read, not run: removing the `if reduced` block, `reduced: false`, removing the
interior-point ray, dropping the `.infeasible` warning or the fallback warning are each
killed by the group's own tests (they check the reason's text, the interior point's
`.unbounded`, the warnings exactly).

## Not checked

The whole branch-and-bound target, the eight other files' tests, the facade, release
builds. Step 2's zero-cost presolve (P4 with every cost zero) and steps 1, 4, 5 beyond what
step 3's path reads. A model where one of the package's own engines claims a false
`.unbounded` within the tolerance: none sought beyond the reading above. A thrown error from
the inner search (not a status) propagates out of `solve`; the comment at line 575 ("a
failure") covers only a status; not pursued.
