# Group PRE-18: certificates, the solve without presolve (2026-12-14, from 20:37)

The owner's word: **"Pre-18"**, to "Should I go on to PRE-18 now?". It covers group PRE-18
(five steps and the review its row names). It is not a word on any open finding.

No arithmetic in this group (control flow only): no exact arithmetic, no Lean.

## Before the build: the row's unbounded plant is decided by the presolve (measured by me)

Row PRE-18.1 says of its two planted models "neither is decided by presolve". A probe in a
scratch copy (20:40) on a small model with the default rules: the infeasible plant is left
alone; **the unbounded plant (`u − v ≤ 5`, cost −1 on u) is not**: rule P5 takes v as a
slack, the row goes, and the presolve records u as a column that improves forever. The
engine then answers from presolve's record (§4.1) and no reduced problem "ends unbounded":
step 3 would have tested nothing.

**My decision, not the owner's:** `plantedUnbounded(_:seed:)` plants three columns
u, v, w ≥ 0, cost −1 on u, rows `u − v ≤ 5`, `v − w ≤ 5`, `w − u ≤ 5` (ray (1, 1, 1); no
column in one row alone, none dominated, no two rows multiples); the row's own plant is
kept as `plantedUnboundedBySlack(_:seed:)` with a green test of what was measured
(`theUnboundedPlantOfTheRowIsDecidedByThePresolveItself`: 50 of 50 bases). Test support
only; no behaviour of the solver hangs on it. Written into the row.

## The steps

One author for 18.1 to 18.4, as the rows name (Fable 5.2 at high effort; 176,556 tokens;
steps green in 3 min 55 s, 2 min 9 s, 53 s, 1 min 49 s on its own clock), one for 18.5
(Sonnet 5.5 at high effort; 88,401 tokens; about 2 minutes). Built in
`/private/tmp/claude-501/s/665872153694/scratchpad/pre18` (brief `brief.md` there), kits in
`kits/` here (each kit holds every file changed since the start), the files as they were in
`before/`. Applied through the journal, tests first, each with its filter run on the
checkout (`filter-checkout-18.k.log`): 54 s, 41 s, 11 s, 29 s, 14 s.

- **18.1** `Sources/ZTronLPTestSupport/Generators.swift`: `CertificatePlant`,
  `certificateBase(_:)`, `plantedInfeasible`, `plantedUnbounded`, `plantedUnboundedBySlack`.
  Bases 22, 27, 29 are left out everywhere: the presolve records a column of the base
  itself as improving forever (an open finding of an earlier group).
- **18.2, 18.3** `Simplex.certificateSolve(after:reducedStatus:)` (package access): where a
  rule beyond v0.1 fired and the reduced run ended infeasible, unbounded or "infeasible or
  unbounded", the warning of the second solve, else nothing. Asked in `solveReduced`; the
  second solve runs on the identity presolve with the same deadline.
- **18.4** `InteriorPoint.solve` asks the same function at three places and solves again
  through its existing second solve.
- **18.5** `v01RaysAreStillMappedBack`, no source change.

No existing test was edited by any step.

## What the group changed in answers (measured on the checkout, 20:59)

- **Green since, not edited:** the three tests of `ReviewPRE14GroupMergedScaleFindingTests`
  on the default solves (dual simplex, primal simplex, interior point; the two models of
  finding 2 of the closing review of PRE-14). The presolve still hands over a reduced
  problem that is infeasible; the engines now solve the model as given again and answer
  "optimal" with a warning. That is the design's answer (§7.5), and what HiGHS does on one
  of the two models; the merge itself is not changed.
- **Green since, not edited:** `aRoundingOfTheRowsDirectionDoesNotMoveASlackAgainstItsBound`
  (G6 of the slack columns): the answer's ray is the second solve's now; the map of the
  ray through P5 is not repaired, it is no longer on the engines' path.
- **Still red:** `thePresolvesOwnPointIsWithinTheToleranceOfARemovedRow` (finding 3 of that
  review: a point the presolve itself returns, no reduced problem).

## The authors' doubts (given to the reviewer)

- The new tests of steps 2, 3 and 4 fail without the rule only on the warning and the
  decision: on the plants the solves already gave the right status and a ray that passes.
- **The interior point's second solve starts a fresh time limit**, as its older second
  solves do (the open finding `theSecondSolveKeepsTheTimeLimitOfTheFirst`). "Under the
  same deadline" holds for the simplex and not for the interior point.
- On presolve's own "infeasible" the interior point still answers without a second solve
  and without a certificate (not in these rows; put to the owner on 2026-12-14 with the
  closing review of PRE-16 and passed over).
- "Neither can be told" is the status `.infeasibleOrUnbounded` only; no numerical failure.
- Not tested: warm starts through the second solve, the progress listener, the seconds,
  `InteriorPoint(crossover: .none)`, how many solves now run twice.

## The whole suite with the five steps (21:06)

`whole-suite-checkout-pre18.log` (379 s, the reviewer's first full build beside it):
**186 failing names** by both kinds of result line; the 190 of the run before the group
less the four finding tests named above; none new; 125 known issues as before.

## The group's review (Opus 5.5 at high effort, 21:00 to 21:11, 173,643 tokens)

**No wrong answer; 0 critical, 1 high, 1 medium, 3 low; 4 gaps closed; nothing repaired.**
Report (written by the session from the reviewer's final message):
`handoff/review-pre18/group/report.md`. Its five test files are filed in the checkout and
rerun there: 10 tests, the 4 findings red, 6 green. Journal: 5 findings, 0 fixed.
Specification §13.17 item 39.

- **High by the reviewer's scale, and the row's own design:** the rule solves again
  whenever a newer rule fired and the reduced problem ended infeasible or unbounded,
  without looking at the ray. On the plants the ray of the reduced problem, mapped back,
  passes on the problem as given in 200 of 200 solves, and in 162 of 162 solves of a
  random sweep that solved twice. Cost: about twice the time for each such solve, and
  under a time limit the second solve can end without the answer the first run held.
  Offered by the reviewer, not built: map and check the ray first, solve again only where
  it fails.
- Medium: the interior point's certificate solve starts a fresh time limit.
- Low: a start that does not fit is warned twice and not sent to the listener; the
  interior point's record keeps the first run's warnings; three sentences of the
  specification against the code.
- Closed by green tests: no healthy solve of 213 (the netlib fixtures, the planted
  problems, the bases) solves twice; the simplex's second solve keeps the deadline; the
  infeasible plant survives the presolve only while `.boundTightening` is not among the
  rules (group PRE-21 will have to change it); without crossover the interior point's
  plants end as without presolve.

## The final state (21:20)

- Whole suite on the checkout with the review's tests, nothing building beside it
  (`whole-suite-checkout-final.log`, 333 s): **189 failing names** = the 186 + three of the
  review's four finding tests; 125 known issues as before. The fourth
  (`theCertificateSolveKeepsTheTimeLimitOfTheFirst`) passed in that run because of the
  load, not because the defect is gone; the session gave it a small model, with which it
  is red alone and in a run of its whole target. **The count to expect from the next whole
  suite is 190; not measured.** Details in the review's report.
- The two long tests of the corpus target: 59.4 s and 52.5 s before the group, 78.2 s and
  61.9 s in the run with the reviewer's build beside it, **55.5 s and 43.9 s alone**. The
  slower numbers were the other build. No measurement here shows the second solve costing
  time in the corpus tests (the branch and bound's node solves run without presolve).
- `bash Scripts/lint.sh`: its two older lines (after the session replaced the lock in the
  reviewer's confirmation test). Specification lint and `--check-order`: pass.
  `step.py status`: 250 of 952. Nothing committed.
- Costs: 20:37 to 21:21 without a stop to ask. Sub-agents: 438,600 tokens (176,556 the
  author of 18.1 to 18.4; 88,401 the author of 18.5; 173,643 the review). Two whole-suite
  runs (379 s, 333 s). No step over its 8 minutes.

