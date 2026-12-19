# PRE-10.3 — `expandPrimal`: the value of a removed slack

## Built (`Presolve.swift` only; `Presolve.since-10.2.diff` has every line)
- `expandPrimal` calls the new private `expandSlackColumns(_:)`: the steps are walked in reverse; for each
  `.slackColumn` step r is summed over the entries of the row in the columns that were in the problem when the rule
  took the slack (the kept columns and those whose removal was recorded later: a flag per column, set as the walk
  undoes a column's step), and the value comes from `slackValue`. Without a slack step the function does what it
  did (one scan of the steps more).
- `static func slackValue(activity:coefficient:lower:upper:rowLower:rowUpper:) -> Double` (internal): the proof's
  four stages (`slack_value_good`, `wLo_hit`, `wHi_hit`, `step3_good`, `step4_iff` cited in its doc comment).
- `static func widenedBound(_:coefficient:columnBound:)`: the widened bound by the same two operations as
  `PresolveWorkspace.widen`, so the postsolve compares r with the reduced problem's own doubles.
- Doc comments of `expandPrimal` and `reducePrimal`.

## How `expandPrimal` decides (it has the point only: no statuses, no duals)
1. `r ≤ wl` (finite): the bound of x_j that supplied wl; `r ≥ wu` (finite): the bound that supplied wu. Inequalities,
   not equality: a point at or beyond a widened bound takes the supplying bound, never a quotient beyond the box.
2. else a finite bound of x_j with `rl ≤ fl(r + fl(a·bound)) ≤ ru`, the lower one first.
3. else `(rl − r)/a` if rl is finite, else `(ru − r)/a`, clamped into `[xl_j, xu_j]`.
4. else 0 (a finite bound first if a NaN brought it here).
No tolerance: comparisons of doubles only. The value is inside the step's `[lower, upper]` exactly, whatever r is
(a NaN r apart: the NaN is returned and stays visible; a quotient that overflows where the column has no bound is ±∞).

## Measured on the 100 instances (`measure.txt`; a temporary probe test, removed before the snapshot)
| rules | slack steps | at lower | at upper | quotient | worst row miss (rows of the slacks) |
|---|---|---|---|---|---|
| P5 alone | 476 | 180 | 151 | 145 | 7.1e-15 |
| v0.1 + P5 | 476 | 180 | 151 | 145 | 7.1e-15 |
| all + P5 | 451 | 160 | 143 | 148 | 7.1e-15 |
399 slacks are planted (377 with an infinite bound); the other steps are slacks of the bases themselves, 5 of them in
a row that was free before the widening. "Quotient" counts a value that equals neither bound of the step (a clamped
quotient counts as a bound).

## Decisions
- r is over the columns the row had when the rule ran, with the row's *working* bounds of the step (the proof's T8);
  the other reading (the original row bounds and every column) is not built.
- `expandPrimalRay` is unchanged: a removed slack does not move in a ray (§7.5 does not require rays of P2–P8).
- `reducePrimal` drops the slack; `expandPrimal(reducePrimal(x))` gives the slack the rule's value, which is x's
  only where the row leaves no choice.

## Tests
- `slacksExpandToAFeasiblePoint` (the row's): 100 instances × 3 rule sets: `maxViolation` ≤ 1e-9 (bounds and rows),
  objective to 1e-9, every slack inside its original and its working bounds exactly.
- `aSlackTakesAValueByTheFourStages`: each stage by hand for a = 2 and a = −2, the half-open and the free row, a
  point beyond a widened bound; the same through `expandPrimal`.
- `aSlackReadsItsRowAsItWasWhenItWasTaken`: a column fixed before the slack is not in r; two slacks of one row.
- `aSlackStaysInItsBoundsWhenThePointMissesByRounding`: `x + 0.1·s = 1`, r within ±4 ulps of both widened bounds:
  the value stays in [1, 3] (the plain quotient is above 3 one ulp below wl), the row miss is the point's own plus 4 ulps.

## Red and green
- `red.log`: with `slackValue` returning 0 and the walk not called: the 4 new tests fail (1,541 issues), 128 tests.
  Two of the tests had a wrong derivation of mine at that run and were corrected before green
  (`aSlackTakesAValueByTheFourStages`: the point (r − 1, 1) left x's bounds for r = 16, now (r/2, r/2);
  `aSlackReadsItsRowAsItWasWhenItWasTaken`: with rule 4 on, x is sent to its lower bound, so the rule set leaves it out).
- `green.log`: 128 tests passed.

## Found
Nothing outside the step.
