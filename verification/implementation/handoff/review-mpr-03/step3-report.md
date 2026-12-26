# Review of MPR-03.3 (`doubleton(row:)`)

Reviewer: claude-opus-5-6. Tree: `step3/tree` (kit MPR-03.3). Tests:
`tree/Tests/ZTronLPCoreTests/ReviewMPR03Step3Tests.swift`, output `review.log`:
12 tests, 5 red (the 4 findings), 7 green, 0.3 s in debug.

No wrong reduction of an integer or mixed pair was found, and no inequality taken as an
equation. `F` below is `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift`.

## Findings

### 1. High: decimal pairs are refused over a wide box (F:124-131)

`0.1·x0 − 0.3·x1 = b` is a whole pair whose numbers were each rounded once to a double. Where
the box of x_k is unbounded the test asks `q == q̂ && p == p̂` in doubles; where it is wide it
multiplies the rounding residue by M and compares with an absolute 1e-7. Ran, after M1 had
tightened what it could, on pairs `a·x0 − w·x1 = b`:

| data | boxes | healthy pairs refused |
|---|---|---|
| tenths, a up to 0.9 | [0, inf) both | 377 of 1,000 |
| tenths, a up to 9,999.9 | [0, 1e6] both | 373 of 1,000 |

"Healthy" is: `|q̂·a_j − a_k|` and `|p̂·a_j − b|` within half a unit in the last place of each
of the two numbers. The row is then missed by at most about one rounding of its own terms.
The author's "none with a finite box" holds because the entries there are at most 0.9 for a_j.

Over an unbounded box the outcome depends on how the division rounds: 1.1/0.1 gives 11.0 and
is taken, 0.7/0.1 gives 6.999999999999999 and is refused; both have a residual of 2.8e-17 or so.

**The author's open choice 2 is wrong on the alternative.** The report says that asking for a
fused residual of exactly 0 "would take them". It takes none: of the 377 and the 373, 0 have a
residual of exactly 0 (3·0.1 − 0.3 is 2.8e-17 for the doubles). Do not build that.

- Cost: a reduction missed, no wrong answer.
- Repair (not built): accept also where both residuals are within the half-unit bound above
  (`isARoundedWholePair` in the test file). The control, ratios off by a relative 1e-13, is
  accepted 0 times in 2,000. It does not cover a b that earlier substitutions have rounded.
- Test: `aWholePairInDecimalsIsTakenOverAWideBox`.

### 2. High: of two continuous columns a tiny entry can be the one divided by (F:167-192)

The count and the index alone decide, as the row says. `1e-7·x0 + x1 = 1`, one other row each,
removes x0 with q = 1e7; removing x1 (q = 1e-7) was equal by the counts. x0 is rebuilt as
`(1 − x1)/1e-7`, so an error of x1 comes back 1e7 times. Ran on `doubleton(row:)`, with the end
and the value computed in the test by the formulas of steps 4 and 6:

- x1 1e-9 beyond the end it took over: x0 is 0.01 outside its bound. At the engine's
  feasibility tolerance of 1e-7 that is 1.0, the whole box (arithmetic, not a run);
- rounding alone: up to 8.3e-8 relative outside the bound (bounds 0.001 to 1).

Read in kit 7: the postsolve clamps nothing, and the 1e8 limit compares new coefficients with
their row only, so with an entry of 1 in the other row q = 1e7 passes. **I did not run the
whole presolve or a search on it**; if such a point reaches the user it is critical by the
brief's scale. I have not checked whether the search on the reduced problem catches it.

- Repair (not built): for two continuous columns, a role with `|a_j| < 1e-3·|a_k|` is tried
  last. 1e-3 is my judgement. It departs from the row's wording: an open choice for the owner.
  A mixed pair has no other role; there only a limit on |q| would help (for step 5).
- Test: `ofTwoContinuousColumnsTheTinyEntryDoesNotLeave`.

### 3. Medium: M is taken from the box of x_k alone (F:124)

The box of x_j bounds x_k through the equation: `|x_k| ≤ (|p̂| + max|x_j|)/|q̂|`; MPR-03.4 writes
that very bound. With it D8's miss is within the tolerance for **all** pairs the author counts
as refused: 92 of 92 in tenths and 785 of 785 near-whole (same seed and counts, x0 in [0, 10]).
So the report's "785 pairs that can miss their row by more than the feasibility tolerance" is
false for those models. Examples refused: `0.1·x0 + 0.7·x1 = 2.5` and
`x0 + 2.0000000004·x1 = 4`, x0 in [0, 10], x1 ≥ 0.

Medium, though the brief's scale says high for a healthy case refused: under `Rules.milp` M1
runs first and writes the bound, and then 0 of the 877 stay refused (ran, by calling
`boundTightening()`). A rule set without `.boundTightening` pays in full.

- Repair (not built): `reach = min(reach, (|p̂| + max|x_j|)/|q̂|)`; one more parameter.
- Tests: `theRemovedColumnsBoxBoundsTheMiss`, `noPairWithinTheToleranceOverBothBoxesIsRefused`.

### 4. Low: the comment of `missIsTolerated` is false over an unbounded box (F:91-93)

It says the miss over the box of x_k is within the tolerance. For `0.1·x0 + 1.1·x1` over
unbounded boxes the flag is true with a residual of 2.8e-17 per unit of x1: the miss has no
bound. Repair: one clause naming the unbounded case, which the file's header does have.
Test: `theCommentOnTheToleratedMissNamesTheUnboundedBox` (reads the source).

## Checked and found sound

"Ran" means a green test of mine; the rest was read.

- **The integer column of a mixed pair never leaves**: ran, four kinds, counts 0 to 6 for each
  column, bounded and unbounded boxes, both signs, against an oracle written from the row; and
  with ratios whole only for the wrong role.
- **Equality is exact**: ran. [1, 1.0.nextUp], [1, 1 + 1e-9], [1, 1 + 1e-7] and [1, inf) give
  `nil` for all four kinds, so do rows with both bounds at the same infinity. The 1e-9 row is a
  reduction missed, which is the safe side.
- **Integer pairs**: ran, 4,000 small rows by enumeration: no integer point of the row is lost,
  and no pair answered misses the row by more than 1e-7. The ratio 1 + 1e-10 is taken over
  [0, 100] and refused over [0, 1e4]. Which of two eligible integer columns leaves does not
  matter for D6: each role is tested by itself.
- q whole and p not: `nil`, no verdict; the author's test shows M3 finds the row. Neither role
  whole: `nil`, never "infeasible".
- **The limit of 4** is counted in the working matrix, fill and dropped entries included: ran.
- Entries 1e300 and 1e-300, whose quotient overflows or underflows: `nil`: ran.
- **Nothing is written**: both functions are non-mutating on a struct; nothing calls them yet.
- Fixed column, removed row, stored zero, a column stored twice: `nil`; the author's tests pin them.
- **The "done when"** is met as worded: six rows, six answers. The tests stand in
  `PresolveMILPTests+Doubleton.swift`, not in the row's `PresolveMILPTests.swift`.
- The one edit outside the row's files is `Constants.swift`, two constants with their comments.
- The second integrality test is needed: the 1e-9 test alone is refuted by D8, and
  `x0 + (1 + 1e-10)·x1 = 4` over [0, 1e4] shows it (miss 1e-6).

## Mutants (ran)

Five one-line mutants, applied together in one build: the group's 139 tests stayed green, so
no test there kills any of them. My confirmations went red at an assertion for each.

| mutant | killed by |
|---|---|
| `miss < 0.5` dropped | `theMissCountsBothEndsTheConstantAndTheUnit` |
| the constant's miss dropped | the same |
| M from the upper bound only | the same |
| other entries counted in the compiled column | `theColumnLimitCountsTheOverlay` |
| the guard on q and p weakened to "not NaN" | `aQuotientThatIsNotANumberToDivideByIsRefused` |

Dropping the call of `allows` would survive too (read): it says yes to every column today.
`F` was put back; `cmp` against `scratch/` and against the kit: identical. Log: `scratch/mutants.log`.

## Not checked

- The state after step 7: my test file was not compiled or run there. The names it uses are
  still in kit 7 (`F` only gained lines after this step's code).
- Finding 2 through the whole presolve and the search.
- How often either high finding occurs in the corpus (MIPLIB); the pairs are generated.
- The absolute 1e-9 on `b/a_j` for large p with decimal data.
- The comment "no allocation for a row nobody edited": the role loop builds small array
  literals, which the optimizer may or may not put on the stack.
- No release build; no whole target run.
