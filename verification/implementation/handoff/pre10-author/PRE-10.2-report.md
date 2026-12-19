# PRE-10.2 — the reduction: remove the slack, widen its row

## Built
- `PresolveRules+SlackColumns.swift`: `slackColumns() -> String?` (the rule) and the header's section on the
  reduction (rule, proof, limits). One firing is one column removed; mode `.full` only.
- `PresolveWorkspace.swift` (every changed line is in `PresolveWorkspace.diff` in this kit):
  - new `widen(row:coefficient:lower:upper:)` and its private one-side helper `widen(_:coefficient:columnBound:accumulated:)`,
    placed between `accumulate` and `enum RowSide`: the widening as arithmetic on the two row bounds, each side one
    product and one difference whose rounding goes through `subtract` (the code `substitute` uses) into
    `rlRounding`, `ruRounding`; `rowShift` += the larger finite |product|; `rowCount` −= 1;
  - `runPasses`: one call, `if rules.contains(.slackColumns), let reason = slackColumns() { return .infeasible(reason) }`,
    after `dominatedColumns()` and before `emptyRows()`, with its comment; the doc comment of `runPasses` names P4 and P5;
  - three doc comments brought up to date (`rl`/`ru`: written in three places; `rlRounding`: written by `widen` too;
    `record`: what one firing of `.slackColumns` is).
- `Presolve.swift` (`Presolve.diff`): `Step.slackColumn(column:row:coefficient:lower:upper:rowLower:rowUpper:)`;
  `Statistics.count` (one column removed); the doc of `Rules.slackColumns`, of mode `.boundsOnly` and the file header.
  The three postsolve switches get the case so that the file compiles, each marked as a later step's:
  `expandDual` (`continue`), `reduceBasis` (`continue`), `expandedBasis` (a placeholder: the column nonbasic, which
  keeps the count). `expandPrimal` is untouched: a removed slack comes back as 0 until PRE-10.3.
- `PresolveTests.swift`: `.slackColumn` added to the one exhaustive switch over `Step` that has no `default`
  (in `attaining(ofStep:…)`); the other two switches have a `default`.

## Decisions
- **The column's bounds are judged before it is taken**: `normalizeBounds(j)`, its reason ends the run (as P4).
- **The row's bounds are judged before the row is widened.** What judges `rl > ru` on a row today: nothing in the
  presolve while the row has two or more columns (P1 reads the activity: `5 ≤ x + y + s ≤ 3` passes it); the
  singleton-row rule through the column's bounds, the empty-row check, and otherwise the engine
  (`CompiledLP.firstCrossedBound`) on the reduced problem. The widening would get there first. The rule uses the
  engines' own definition, `CompiledLP.boundsCross(lower:upper:tolerance:)` with the run's feasibility tolerance
  (no new tolerance): crossed → the run ends infeasible with the engines' wording.
- **The one healthy input the rule declines**: a row with `rl > ru` by less than that definition (the engines read
  an equation). It is neither judged nor widened; the slack stays. Measured on the planted family: 0 of the planted
  slacks declined (with P5 alone no slack singleton is left in any of the 100 instances: asserted). It can only be
  in the model as given (`substitute` and `widen` are monotone: they never make a row cross).
- A column with `xl = +∞`, `xu = −∞` or a NaN bound is left alone (not a healthy case).
- A stored zero of the slack in another active row leaves that row's count through `substitute(row:coefficient: 0, value: 0)`.
- `rowShift` takes the larger of the two finite |a·bound| (the other reading: their sum, or nothing).
- A side made infinite by an infinite column bound gets the rounding number 0 (exactly infinite, as after `relax`);
  an overflow of two finite factors gives `+∞`, as in `substitute`.
- `removedValue[j]` stays 0; no cost moves to `c0` (the cost is 0).

## Tests (all in the PRE-10 section)
- `plantedSlacksAreRemoved` (the row's): 100 instances × {P5, v0.1+P5, all+P5}: every `.slack` column removed, some with
  an infinite bound; with P5 alone each planted slack has its own step (row, −1, the problem's bounds), firings =
  columns removed, no row removed, no slack singleton left, no NaN bound.
- `aSlackIsRemovedAndItsRowWidened`: a = 2 and a = −2 by hand (bounds, step, counts, `rowShift`, activity, statistics);
  rule off and mode `.boundsOnly` leave the column; a fixed slack; a column with a cost.
- `aSlackWithAnInfiniteBoundOpensItsRow`: nine patterns (one bound, the other, both; both signs; a row side infinite before).
- `aSlackWithCrossedBoundsIsInfeasible`: the rule on a workspace with crossed bounds returns a reason; the end-to-end
  model (two singleton rows cross the bounds in the same pass); noise-crossed bounds collapse and the slack is taken.
- `aSlackInARowWithCrossedBoundsIsInfeasible`: `5 ≤ x + y + s ≤ 3`, its mirror; the noise-crossed row is declined.
- `anIntegerSlackIsLeftAlone`; `theRoundingOfAWideningIsAccounted` (numbers by `fractions.Fraction`; bit for bit what
  `substitute` leaves per side); `aStoredZeroOfASlackLeavesItsRowWithTheColumn`.

## Red and green
- `red.log`: with `slackColumns()` returning `nil`: 8 tests fail (2,104 issues), 124 tests.
  The end-to-end half of `aSlackWithCrossedBoundsIsInfeasible` passes with a rule that removes nothing (the next
  pass finds the crossing); its red comes from the direct call on the workspace. I did not run a build of the rule
  without its two judgments (a mutant run would show the end-to-end half red; not done).
- `green.log`: 124 tests passed.

## Found
Nothing outside the step so far.
