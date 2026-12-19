# Step review of PRE-10.2 (rule P5, the reduction: a slack removed, its row widened)

Reviewer: one fresh Opus 5.5 agent at high effort, as the row names, 2026-12-12, on a copy of the
package as it is after the step (27 tool calls, 10.1 minutes, 153,979 tokens). It wrote nothing into
the repository. Its report came back as its final message; this file is the session's record of it,
with what the session checked itself. The reviewer's files are beside this one (`brief.md`,
`findings/`, `mutants/`); the session's runs are in `logs/`.

**Result: 1 critical, 0 high, 0 medium, 1 low, and three lines of `widen` that no test of the step
noticed.** Nothing was repaired. Recorded in the journal as 3 findings, 1 settled (the test gap),
2 open.

## F1 (critical, open): an infeasible problem comes out of the presolve as solved

`widen(row:coefficient:lower:upper:)` adds the larger of its two products to `rowShift[row]`. The
empty-row check (`emptyRowViolation`) scales its tolerance by that one number for both sides of the
row: tolerance = feasibility · (1 + rowShift). So the product taken off one side sets the tolerance
of the other side, which may have moved by nothing.

    r0: −5 ≤ x + y + s ≤ 0      r1: x = 100     r2: y = 100
    x, y in [−1000, 1000], s in [0, 1e10] with no cost; min x + y

The problem has no feasible point (200 + s ≤ 0 with s ≥ 0). Pass 1: the singleton rows fix x and y;
P5 widens r0 to [−5 − 1e10, 0] and `rowShift` becomes 1e10. Pass 2: x and y are substituted, r0 is
empty with ru = −200 and `rowShift` = 10000000200, so the tolerance is about 1000 and `0 ≤ −200`
passes.

Measured by the session in the checkout (`logs/findings-in-the-checkout.log`):

| rules | outcome |
|---|---|
| v0.1 | infeasible |
| v0.1 + P5 | **solved**, 0 rows, 0 columns, c0 = 200 |
| all + P5 | **solved**, 0 rows, 0 columns, c0 = 200 |

P5 is not among the default rules until PRE-10.6, so no default run is affected today.

The reviewer also read (not run) that P1's verdict tolerance takes `rowShift`, so P1 misses the same
row while it still has columns, and expected an engine to find it then. The session ran that
(second model: r1 and r2 as `x ≥ 100`, `y ≥ 100`): with all + P5 the run ends **solved** there too,
c0 = 200. P1 lets the row through, P2 relaxes its lower side, P4 fixes x and y at 100, and the empty
row passes the same check (firings: singleton rows 2, P5 1, P2 1, P4 2, empty rows 1). With
v0.1 + P5 the row stays in the reduced problem.

The author's report names the choice ("the larger of the two"; the other readings "their sum, or
nothing"). The reviewer's note on a repair, not built and not tested: the sum is worse; "nothing"
would pass these tests, since the rounding of a widening is already in `rlRounding`, `ruRounding`.

Tests, failing on the code as it stands, in `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`:
`anEmptyRowAfterAWideningIsJudgedAtTheSizeOfItsOwnSide` (the whole presolve, both rule sets),
`theUpperSideOfAWidenedRowCarriesNoShiftFromTheLowerSide` (the mechanism on the workspace),
`aWidenedRowThatStillHasColumnsIsJudgedAtTheSizeOfItsOwnSide` (the session's, the second model).

## F2 (low, wording, open): "never make a row cross" is false when a product overflows

The header of `PresolveRules+SlackColumns.swift` says `substitute` and the widening are monotone "so
they never make a row cross". `3 ≤ x + y + 1e10·s ≤ 8` with s in [−2e300, −1e300] is not crossed;
both products overflow and the widening leaves the row [+∞, +∞], which `CompiledLP.boundsCross`
calls crossed. The verdict that follows is right for doubles; the sentence is false.

Test, failing: `theHeaderOfTheSlackRuleDoesNotSayAWideningNeverMakesARowCross` (it also shows the
row [+∞, +∞]; the reviewer's own form of it is `findings/PRE102ReviewFindingTests.swift`).

## The test gap (settled): three changes to `widen` that the step's tests did not notice

| Mutant | Change | Step's 124 tests | Caught by |
|---|---|---|---|
| `mutants/M1-infinite-bound-keeps-number.diff` | the number of a side that an infinite bound opens is not set back to 0 | pass | `anInfiniteBoundClearsTheNumberOfTheSideItOpens` |
| `mutants/M2-overflow-leaves-bound.diff` | a product that overflows leaves the side as it was (a wrong row) | pass | `aProductThatOverflowsOpensTheSide` |
| `mutants/M3-overflow-number-zero.diff` | the overflow sets the side's number to 0, not +∞ | pass | `aProductThatOverflowsOpensTheSide` |

The reviewer's runs: `mutants/mutant-runs.log`. The two tests are filed, passing, in
`Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`. The session ran the three mutants again in
the reviewer's copy against the tests as filed (`logs/session-mutants.txt`): no mutant, 131 pass;
M1, 1 issue; M2, 2 issues; M3, 1 issue; the source restored and compared.

## What the reviewer confirmed

Run: the step's suite green; the widening for both signs and each pattern of infinite bounds; the
rounding of a widening bit for bit what `substitute` leaves on each side; the overflow branch as its
doc comment says. Read, not run: `deactivate` on a column with an infinite bound; the two judgments
before a row is widened; stored zeros; `.slackColumn` in every exhaustive switch; the order in a
pass (§7.4) and termination (each firing removes a column).

The one healthy input the rule declines (a row whose bounds cross by less than the engines'
tolerance keeps its slack): confirmed by the author's test; the cost is a reduction not made. The
reviewer judged the choice sound: widened as an equation, no slack value could meet the original
row exactly.

## Not checked by the reviewer

Row bounds that are NaN from earlier substitutions; a column with xl = xu = +∞; a slack with two
stored entries in one row (finding F2 of the review of PRE-10.1); a NaN bound that sets `changed` on
every pass (the same pattern is in the older fixed-columns rule); the Lean file (the session
compiled it before the group was built); timing.
