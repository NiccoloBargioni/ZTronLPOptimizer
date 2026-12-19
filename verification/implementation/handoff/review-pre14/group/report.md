# Closing review of group PRE-14 (rule P7, duplicate rows)

Reviewer: Fable 5.2 at xhigh effort, 2026-12-14, 19:42 to 20:08 (26 minutes on its own clock;
313,997 tokens). The reviewer could not write this file; the session wrote it from the
reviewer's final message, with the session's own reruns marked as such. Nothing was
repaired.

The state reviewed: the checkout with the three repairs of rule P7 of 2026-12-14, step
PRE-14.6 (the rule among the default rules) and step PRE-17.1 (the order of §7.4).

**Findings: 2 critical, 0 high, 2 medium, 1 low. Beside them 2 wrong answers of the engines
that are not the rule's. 3 gaps closed.** The reviewer's word: the group cannot be called
closed as it stands, because finding 2 is a wrong answer of the default solve and step 6
brought it in.

How they were found: 3,000 generated families of two to four rows that are multiples of one
base row, with ends that nearly meet (factors 1, 2, −1, −7, 1000, 0.001, 3, 0.3, −0.5; one
entry in ten off by 2⁻⁵², 5e-11 or 9e-11), each solved with the default rules, with the
default rules less P7, and without presolve. HiGHS 1.16.1 on five of the models.

## Findings

### 1. Critical: a chain after a rounded multiple is called infeasible, and has a point

Where: `duplicateRows()`, the verdict (`carried`). The merge test's comment says the E of a
rounded multiple "is counted in this rule's verdict on the pair and nowhere else"; a later
verdict on the same kept row is a place where it is missing.

    row 0:   x +            y  ≤ 1.5
    row 1:   x + (1 + 2⁻⁵²)·y  ≤ 1            rounded multiple of row 0
    row 2:  2x +           2y  ≥ 2 + 2⁻¹⁹     exact multiple of row 0
    row 3:   x −            y  ≤ 1.9e10       keeps the columns apart (P8 stays out)
    x, y free, or both in [−1e10, 1e10]; cost 0

- The point x = 2³² + 1 + 2⁻²⁰, y = −2³² satisfies every row and bound exactly.
- Row 1 gives row 0 the end 1, not moved out, rounding number 0; row 2 then stands
  2⁻²⁰ = 9.54e-7 beyond it against an allowance of 1.5e-7, and `carried` is 0.
- Measured: `Presolve.run` with the default rules answers "infeasible" (a gap of
  9.5367431640625e-07), free and in the box; the rule alone the same.
- Limits: the point is 4.3e9 out, so open question 33 decides this with it. The reviewer
  did not run the engines on it.
- **The session's addition, HiGHS 1.16.1 (`highs/run.txt`):** with its presolve HiGHS
  answers "Infeasible", detected in the presolve, on both forms; without its presolve
  "Infeasible" with free columns and "Optimal" in the box (x = 9500000000.5, y =
  −9499999999.5). So the rule answers as HiGHS's presolve does here.

Test: `findings/ReviewPRE14GroupRoundedChainFindingTests.swift` (Core tests), 2 tests, 4
cases, red.

### 2. Critical: with the rule on, the default solves answer "infeasible" where the solve without presolve finds a point within the tolerance

Where: the merge (step 4 of `duplicateRows()`). The kept row is the first of the pair,
whatever its scale. With |λ| < 1 the removed row's end is written into a larger row, and a
miss the model allowed in the removed row's units is 1/|λ| times that in the kept row's.
The proofs cover the other direction only (`removed_lower_pos`).

Measured: on 3 of 3,000 families (seeds 699, 738, 2645) the dual simplex with its default
presolve answers "infeasible"; without presolve "optimal" at a point within 1e-7 of every
row and bound; the default rules less P7 "optimal" too. Two are written out:

- Seed 699: `x + 1e-4y + 0.003z ≥ 0.0010000003` (λ = 1e-6) is merged into
  `1e6x + 100y + 3000z ≥ 500`, which becomes `≥ 1000.0003`. A third row, a near multiple
  that is left, caps it near 1000. Without presolve: optimal, objective −1.50065, every
  row within 3.0e-10. Default: dual, primal and interior point all "infeasible".
- Seed 738: an equation from a row of 300 and a row of 1e6 are merged into a row of 1000,
  which becomes `1000x + 1000y = 0.99999985`. The row `x + (1 + 5e-11)y = 0.000999999` is
  left. Without presolve: optimal, every row within 8.5e-10. Default: all three
  "infeasible".

HiGHS makes the same merge:

| Model | HiGHS with its presolve | HiGHS without |
|---|---|---|
| seed 699 | optimal (the reduced LP ends "non-optimal" and HiGHS solves the model again after the postsolve) | optimal |
| seed 738 | infeasible, from the presolve | optimal |

This package has no second solve after the postsolve.

**The session's addition: both models are infeasible in exact arithmetic**
(`exact-finding2.py`, rational arithmetic on the test's doubles, a certificate of Farkas
for each; `exact-finding2.out.txt`). Seed 738 by 8.5e-10 in the units of row r1 (2.55e-7
in the units of the row of 300); seed 699 by 3.0e-10 in the units of row r1 (9.0e-8 in the
units of the row of 300). The solve without presolve accepts a point that misses one row
by that much; the merge writes the small row's end into a row 1,000 or 1,000,000 times
larger, where the same miss is beyond the tolerance. So the question is one of tolerance:
in which row's units a miss is read. HiGHS reads it as the rule does on seed 738.

Test: `findings/ReviewPRE14GroupMergedScaleFindingTests.swift` (branch-and-bound tests),
suite `ReviewPRE14GroupMergedScaleFindingTests`, 3 tests, 6 cases, 8 issues, red.

### 3. Medium: the other direction, the presolve's own point 6.3e-7 outside a removed row

The same choice of the kept row with |λ| > 1, with the singleton-row rule's reading of a
row against a bound. Seed 669: three multiples (−7, −1, 2) merge into
`3x + 1000y + 0.7z = 1000.00000009`; the presolve answers "solved" at (0, 1, 0), 9e-8 from
the merged row and 6.3e-7 from the removed row that is −7 times it. The point
(0, 1 + 9e-11, 0) is within 6e-8 of every row. Without P7 the dual simplex ends 4.2e-7 from
the same row.

Test: suite `ReviewPRE14GroupMergedScaleLooseFindingTests` in the same file, 1 test, red
(6.2999970e-07 against 1e-7).

### 4. Medium: the verdict depends on which row comes first

Rows `x + y = 1` (A), `x + y ≥ 1 + 9e-8` (B), `x + y ≤ 1 − 9e-8` (C), x, y ≥ 0, cost x + y.
The point (1, 0) is within 9e-8 of every row.

| Solve | Order A, B, C | Order B, A, C |
|---|---|---|
| Default presolve | solved at (1, 0), after two moves | infeasible: A's end is moved onto B's, C is then 1.8e-7 away |
| Default rules less P7 | solved at (1, 0) | solved at (1, 0) |
| HiGHS with its presolve | optimal | optimal |
| HiGHS without | infeasible | infeasible |
| Dual simplex, no presolve | infeasible | infeasible |
| Primal simplex, no presolve | optimal | optimal |
| Interior point, no presolve | optimal | infeasible |

Test: `findings/ReviewPRE14GroupRowOrderFindingTests.swift` (Core tests), 1 test, red.

### 5. Low: the failing test of an open finding is green since step 6, without a repair

`SlackColumnsReviewFindingTests.theWarningOfAWithdrawnClaim…WithTheSecondBlockKept` (G5)
writes an equation as two inequalities; P7 now merges them and the wording is not reached.
Step 6 says so in a comment. The wording is still held red by a source-text test
(`theWarningOfAWithdrawnRayDoesNotSayTheColumnIsInNoRow`); the behaviour by none. The
reviewer's attempt at a model that reaches it under the default rules passes, so it is no
test of the finding (`work/attempts/`). No test.

## Found on the way: the engines', not the rule's

Red tests in `findings/ReviewPRE14GroupEngineFindingTests.swift` (2 tests).

- Dual simplex without presolve answers "infeasible" and returns a point within 1.5e-10
  of every row (seed 2355, two rows). With the default presolve P7 moves the end and the
  answer is "optimal". 7 of 3,000 families are of this kind; 3 read.
- Interior point answers "infeasible", with and without presolve, on a three-row model
  where (1, 0) is within 5e-10 of every row and both simplex methods answer "optimal".
  HiGHS on it: optimal without its presolve, infeasible with it.

## The rule on every solve: the counts

(The first group is the green test `confirmations/ReviewPRE14GroupMeasurementTests.swift`.)

- Of the first 1,500 families, 339 end with P7's verdict under the default rules; on 279
  of them the rules less P7 give no verdict.
- Simplex: on each of the 279 it warns and solves a second time without presolve; its
  answer is that solve's.
- Interior point: it takes the verdict as its answer; on 15 of the 279 it answers
  otherwise without presolve (of 14 read: 12 optimal at points 1.05e-6 to 9.1e-4 outside
  a row, 1 unbounded, 1 numerical failure).
- Probe only: 4 pairs get the rule's verdict although a point within 1e-7 of both rows
  exists (gaps 1.5e-7 at λ = −1, 1.25e-7 at λ = −4 in the two read).
- Probe only: where both solves are optimal and P7 fired (713 of 3,000), 7 objectives
  differ from the solve without presolve by more than 1e-6 relative; in the 2 read the
  point without presolve is 5e-5 and 2e-3 outside a row, the default one 8e-11 and 4.2e-7.

## Gaps, closed

`gaps/ReviewPRE14GroupGapTests.swift` (Core tests), 3 tests, green: the rule does nothing
in mode `.boundsOnly`; a move onto an end an earlier merge supplied; a move refused in the
removed row's units inside a chain.

## Confirmed, and how

- `PresolveTests`, `DuplicateRowsMovedEndTests`, `DuplicateRowsCrossedEndsTests` pass on
  this state (270 tests).
- Branch and bound presolves its root in `.boundsOnly`: the rule fired on 0 of 1,500
  families there.
- Integer columns in a `.full` presolve (probe): 600 families checked against every point
  of the box; 205 verdicts, none where a whole point is within 1e-7 of every row.
- Netlib: of the thirteen fixtures only degen2 has a pair; the rule removes it and the dual
  simplex gives the pinned value.
- The dual through the repair (4 cases, λ = 2 and −2): the removed row has the whole dual,
  reduced costs 0 to 1e-9.
- Duals on the 713 families: none rests on a row away from its end; 6 reduced costs have
  the wrong sign by 1.9e-6 to 7e-3 beside duals of 1e6 to 4e13, 3 of them without presolve
  too.
- Step 6's pins, by reading: each moves a count or a premise to "the rules less P7"; none
  is pinned away from a wrong answer.

## Not looked at

The basis of a removed row through the repair; the interior point's duals; `rowShift`;
ends beyond 1e3 and ratios beyond 1e±3 outside the hand models; whether a reader of an end
needs the gap in a moved end's rounding number, and what step PRE-17.1's order does to the
group's claims (read only); the cost of a pair left in every pass; the four Lean files; the
step reviews' open findings. Of 10 families where the default solve is optimal and the
solve without presolve infeasible, 7 not read; of the 7 objective differences, 5 not read.
A first probe ran `BranchAndBound()` on 400 families with whole columns and had not ended
after five minutes; it was stopped, and which family it hung on is not known.

## The session's rerun (20:10)

`swift test --filter "ReviewPRE14Group"` in the reviewer's copy: 9 tests red (2 of the
chain, 1 of the row order, 3 of the merged scale, 1 of the loose point, 2 of the engines),
the gap, measurement and confirmation suites green (`logs/session-rerun.log`).
