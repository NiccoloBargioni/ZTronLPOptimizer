# Step review of PRE-10.3 (rule P5: the value a removed slack gets back)

Reviewer: one fresh Opus 5.5 agent at high effort, as the row names, 2026-12-12 (24 tool calls,
10.5 minutes, 126,359 tokens). It worked on a copy of the package made from the step's kit before
the step was applied to the checkout (the journal could not start the step while the review of
PRE-10.2 was owed); the two files it reviewed are byte for byte the checkout's after the
application (`cmp`, by the session). It wrote nothing into the repository. Its report came back as
its final message; this file is the session's record of it, with what the session checked itself.
The reviewer's files are beside this one (`brief.md`, `findings/`, `mutants/`); the session's runs
are in `logs/`.

**Result: 0 critical, 0 high, 0 medium, 1 low (wording), and two places no test of the step
noticed.** Nothing was repaired. Recorded in the journal as 2 findings, 1 settled (the test gap),
1 open.

## The finding (low, wording, open)

The doc comment of `Presolve.expandPrimal` says the value of a slack "is always inside the
column's working bounds". With a NaN in the reduced point it is NaN; the doc of `slackValue` says
"a NaN apart", this one does not. Row `3 ≤ x + y + 2s ≤ 8`, s in [1, 4], rules P5 alone:
`expandPrimal([.nan, 0])` gives s = NaN.

Test, failing: `theDocOfExpandPrimalNamesThePointWhoseSlackIsNotInsideItsBounds` in
`Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift` (either repair passes it: the sentence
names the exception, or the value is inside the bounds). The reviewer's form:
`findings/PRE103ProbeTests.swift`, run in `findings/confirm-and-wording.log`.

## The test gap (settled)

| Mutant | Change | Step's 128 tests | Caught by |
|---|---|---|---|
| `mutants/E-no-clamp.diff` | stage 3 returns the plain quotient, not clamped into the bounds | pass | `theQuotientOfAnEquationIsClampedIntoTheBounds` |
| `mutants/B-forced-not-present.diff` | the columns a forcing row fixed after the slack are left out of the activity | pass | `aColumnForcedAfterTheSlackIsInItsActivity` |

Why the author's rounding test misses the clamp: it puts r at or one ulp below a widened bound,
which stage 1 takes before stage 3 is reached. The clamp case is from the reviewer's fuzz (one in
400,000): an equation with both bounds 3.573712050046587, a = −8.152081718959081e-05,
r = −1.242809084633166, bounds [−59083.32743375348, −58970.98455987724]; the plain quotient is one
unit in the last place below the lower bound.

Both tests are filed, passing, in `Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`. The
session ran both mutants in the reviewer's copy against the tests as filed
(`logs/session-mutants.txt`): no mutant, 137 pass; B, `aColumnForcedAfterTheSlackIsInItsActivity`
fails (2 issues); E, `theQuotientOfAnEquationIsClampedIntoTheBounds` fails (1 issue); the source
restored and compared. (A first run of the session patched the wrong file and showed nothing; it
was repeated.)

## Other mutants

- Caught by the step's tests: `mutants/A-removed-after-not-present.diff` (columns removed after the
  slack by the fixed-column, empty-column and dominated-column steps are left out):
  `slacksExpandToAFeasiblePoint` fails with 24 issues.
- Survive the suite and the fuzz and look equivalent, by the reviewer's reading:
  `mutants/D-no-clamp-upper-branch.diff` (no clamp where `rowLower` is −∞; no case constructed) and
  `mutants/F-stage1-equality.diff` (stage 1 asks equality: a point beyond a widened bound fails
  stage 2 and the clamp gives the same bound).

## What the reviewer confirmed

- Run: 400,000 cases (`findings/fuzz.log`), a and the bounds over many magnitudes, infinite sides
  and bounds, equations, fixed columns, r at 0 to 4 ulps from either widened bound, at ±1e-9
  relative, or inside: no value outside `[lower, upper]`, no NaN; the row is missed after the value
  is put back by at most 2.63 ulps of the row's scale more than the reduced point missed the
  widened row.
- Run: a singleton row that bounded the slack is kept (`aSingletonRowThatBoundedTheSlackIsKept`,
  six points, both rows met exactly).
- Read, not run: the four stages against the proof's `slackValue`; `widenedBound` does what `widen`
  does; the walk covers every step case with no `default`; NaN and overflow as the comments say.
- The author's report matches what was measured, except its claim about what protects the clamp.

## Not checked by the reviewer

The author's `measure.txt` was not rerun; no case reaches the `rowUpper` clamp branch (mutant D); a
dominated column of the slack's own row removed after the slack has no example of its own; no real
engine's points (±1e-9 relative stood in for them).

One point for PRE-10.4 and PRE-10.5, read, not run, and not a finding of this step: an equation
whose r is just inside a widened bound, by up to an engine's tolerance, gets a quotient off the
supplying bound by up to that tolerance over |a|; that can matter to the basis case "x_j at the
supplying bound" and to complementarity with d_j = −a·y_i. It was handed to the reviewer of
PRE-10.4 as a point to measure.
