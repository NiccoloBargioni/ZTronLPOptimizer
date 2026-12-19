# Step review of PRE-10.5 (rule P5: the basis of a removed slack)

Reviewer: one fresh Opus 5.5 agent at high effort, as the row names, 2026-12-12 (19 tool calls,
7.1 minutes, 118,710 tokens). It worked on a copy of the package made from the step's kit, before
the step was applied to the checkout; the files it reviewed are the checkout's after the
application. It wrote nothing into the repository. Its report came back as its final message; this
file is the session's record of it, with what the session checked itself. The reviewer's files are
beside this one (`brief.md`, `findings/`, `mutants/`, `logs/`); the session's runs are
`logs/tests-in-the-checkout.log` and `logs/session-mutants.txt`.

**Result: 0 critical, 1 high, 1 medium, 2 low, and one branch that no test judged.** Nothing was
repaired. Recorded in the journal as 5 findings, 1 settled (the test gap), 4 open. The reviewer's
word on F1: it has to be settled before P5 joins the default rules (PRE-10.6).

## F1 (high, open): the forms the engines call name a bound the slack is not on

`expandBasis(_:)` and `expandBasis(_:duals:)` are given no point. For a slack in a row that is not
an equation they choose a bound by the bounds alone (the author's report calls it a hint; the
step's row test "statuses consistent with the values" is met by the two new forms with the point,
which no engine calls).

Measured on the reviewer's generated family (seeds 0 to 399, P5 alone, 393 instances; both signs of
the entry; ranges, one-sided rows and equations; finite, one-sided, fixed and free slacks; one or
two slacks in a row), and again by the session in the checkout:

| | per form | both forms |
|---|---|---|
| slack statuses | 1,142 | 2,284 |
| of them in rows that are not equations | 886 | 1,772 |
| statuses that name a bound the value is not on | 105 | 210 |
| of those, vertices that break their row | 105 | 210 |

First case: seed 14, column 2: status `.atUpper` (bound 2), value −1.86, row ≥ 0, activity with the
named bound −7.72. By hand, the author's own example: `3 ≤ x + s ≤ 8`, s in [1, 4], x = 0:
`expandPrimal` gives s = 4, both forms say `.atLower`, which puts the row at 1 < 3.

What a caller gets: the reduced costs stay consistent (the logical is basic, so y = 0 and d_s = 0),
so the basis is dual feasible and primal infeasible, returned beside a point it does not describe.
The author's `aSlackComesBackByTheThreeCases` pins the hint in its lines without the point.

Not run: the simplex with P5 on. `Simplex.swift` calls `Presolve.run` without options, so the rule
cannot be switched on there before PRE-10.6; whether an engine notices the disagreement is read,
not run.

Tests, failing: `theBasisFormsWithoutThePointNameTheValuesOfTheSlacks`,
`aSlackWhoseRowIsARangeIsNamedAtTheBoundItsValueIsOn`.

## F2 (medium, open): with the point, the first case never reads the value

`x + 1e-6·s = 5`, s in [0, 1], an engine point 1e-9 inside the widened bound with the logical
`.atLower`: the slack is called `.atUpper` while `expandPrimal` gives 0.9990000000570376, off by
1e-3 (the tolerance over |a|). With |a| = 1 the gap stays within 1e-9. The doc comment's "so that
statuses and values agree" is false of this case.
Test, failing: `withThePointASlackOfASmallEntryIsNamedByItsValue`.

## F3 (low, open): with the point, a slack handed through is not named by its value

`x + s ≥ 3`, s free, a reduced logical that is nonbasic and `.free`: the slack is called `.free`
(at 0) while its value is 3. Test, failing: `withThePointAFreeSlackOfAFreeRowIsNamedByItsValue`.

## F4 (low, open): `reduceBasis` names a bound a free row does not have

A factorable basis of the problem as given with a free slack `.free` and its row's logical
`.atLower` (`x + s ≥ 3`, x basic): the widened row is free and the reduced logical keeps
`.atLower`. Test, failing: `reducingABasisNamesNoBoundAFreeRowDoesNotHave`.

All five failing tests are in `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`; the
generator is `Tests/ZTronLPCoreTests/Support/SlackBasisFamily.swift`.

## The test gap (settled)

The author's family test judges only the runs whose known point is a vertex of the reduced problem;
the runs it leaves out are the ones beside other rules. That left the branch where the row's
logical is `.fixed` on a widened range (written by a singleton, a forcing or a relaxed row for an
equation of the problem as given) judged by no test:

| Mutant | Change | Step's 133 tests | Caught by |
|---|---|---|---|
| `mutants/M1.diff` | with the point, the nearer supplier is inverted | pass | `aFixedLogicalOnAWidenedRangeReadsTheSide` |
| `mutants/M2.diff` | without the point, always the lower side | pass | `aFixedLogicalOnAWidenedRangeReadsTheSide` |

Filed, passing, in `Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`. The session's run of
both mutants against the tests as filed is in `logs/session-mutants.txt`. The reviewer did not
instrument the left-out runs to show that they reach the branch (read, not run).

## What the reviewer confirmed, kept as passing tests

- `theBasisFormsWithThePointNameTheValuesOnAGeneratedFamily`: on the 393 instances, for both forms
  with the point: exactly m basic columns and a basis `DenseLUBasis` factors; every slack's status
  names its `expandPrimal` value, every logical the row's activity; the reduced costs from
  `expandDual` have the sign of each status; `reduceBasis(expandBasis(B)) == B` and
  `expandBasis(reduceBasis(E), primal:) == E`.
- `anEquationJustInsideItsWidenedBoundMakesTheSlackBasic`: the point of the PRE-10.3 review with the
  logical basic: the slack comes back basic, the logical `.fixed`, the count holds, the basis
  factors.
- `aSlackOfARowThatP2RemovedComesBackWithThePoint`.

## Not checked by the reviewer

Forcing and empty-row interactions with a slack; a reduced logical that is a hint other than
`.free`; the Lean file; NaN and −0.0 in the basis postsolve; `reduceBasis` on other bases of the
problem as given that do not pair as the first case; the wording of the new comments beyond the
sentence F2 and F3 contradict.
