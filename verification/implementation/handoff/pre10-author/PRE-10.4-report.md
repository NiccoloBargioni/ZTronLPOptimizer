# PRE-10.4 — dual postsolve: the row's dual is unchanged, no other dual moves

## Built (`Presolve.since-10.3.diff`)
- `expandDual`: the case `.slackColumn` is `continue`, with the reason in its comment (`slack_postsolve_kkt`,
  `free_widened_dual_zero`); a paragraph in the doc comment of `expandDual` (what follows for d_j = −a·y_i, and what
  doubles do to complementarity). That `continue` was there since PRE-10.2 as the placeholder that made the switch
  compile: **the code of this step is the empty case and its comments**.
- `PresolveRules+SlackColumns.swift`: the header's paragraph on the postsolve of the value and the duals, with the
  measurement below.

## Not as the brief asks
- The tests of this step were green on the code as PRE-10.3 left it (an empty case is the row's whole postsolve).
  The red in `red.log` is from a **mutant** I put in for one run (`full[row] = 0` for the slack's row) and took out
  again: both new tests fail on it (1,125 issues). So the tests bite; they were not red on a missing implementation.

## What the engines get when they call `expandPrimal` and `expandDual` separately
`expandPrimal` decides from the point alone (PRE-10.3) and `expandDual` leaves y_i as it is; neither sees the other.
In exact arithmetic that is a complementary pair (`wLo_hit`, `wHi_hit`: y_i ≠ 0 puts r on the widened bound and
stage 1 gives the supplying bound). In doubles, when r is a rounding *inside* the widened bound of an equation, x_j
is the supplying bound less that rounding over a, and the pair misses complementarity by |d_j| × that distance.
Measured on the 100 instances with their known pairs (`measure.txt`):

| rules | slacks with \|d_j\| > 1e-9 | largest distance of x_j from the bound d_j asks | largest \|d_j\| × distance |
|---|---|---|---|
| P5 alone | 253 of 476 | 0 | 0 |
| v0.1 + P5 | 246 of 476 | 0 | 0 |
| all + P5 | 239 of 451 | 1.8e-15 | 3.1e-15 |

No threshold is used to close it (the brief's rule: no tolerance the specification does not give). These are the
known points; a point from an engine carries the engine's own tolerance in r, and the same formula applies:
|d_j| × (what r misses the widened bound by, inside) / |a|. Not measured with an engine (none in this target).

## Tests
- `slackColumnsKeepTheRowDual` (the row's): 100 instances × 3 rule sets, the known pair down and back: every kept
  row's dual comes back bit for bit (with P5 alone the whole vector equals the known duals); `optimalityViolation`
  ≤ 1e-7; for every slack step d_j == −(a·y_i) exactly, and |d_j| × (distance of x_j from the bound of the sign of
  d_j) ≤ 1e-9.
- `aSlackKeepsTheDualOfItsRow`: by hand, a = ±1 and y = ±1 (four models): x, y, d_s, zero optimality violation,
  dual objective = primal objective; the ray form hands the entry through.
- Helper `reducedKnownDuals`.

## Red and green
- `red.log` (the mutant, see above): 2 tests fail, 130 tests. `green.log`: 130 tests passed.

## Found
Nothing outside the step.
