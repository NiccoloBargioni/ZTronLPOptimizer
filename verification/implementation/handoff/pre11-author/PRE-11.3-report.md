# PRE-11.3: the value, and the directions

## Built
- `Presolve.swift`:
  - `freeSingletonValue(activity:coefficient:rhs:)` = (b − r)/a and `freeSingletonRay(activity:coefficient:)` = −rho/a (internal, static).
  - The shared reverse walk is renamed: `undoSlackColumns` is now `undoRowDefinedColumns`, with one closure
    per rule (`slack:`, `freeSingleton:`). Its two callers are renamed too: `expandSlackColumns` to
    `expandRowDefinedValues`, `expandSlackRays` to `expandRowDefinedRays`. It still returns at once,
    without allocating, when no slack step and no free singleton step was recorded.
  - The step's arm in the walk: r is summed over the columns present (the kept ones and those whose removal
    was undone already), the value is written, the column is marked present.
  - Doc comments of `expandPrimal`, `expandPrimalRay`, `unboundedColumnRay()`.
- `PresolveWorkspace.swift`: one doc comment line of `runPasses` changed (the list of a pass names P6).
- The header of the rule file: the postsolve of the value and of the directions, with what was measured.
- `Simplex.swift` is not touched.

## Decisions
- One walk for P5 and P6, not a second pass (the brief's reason; the test with the slack shows the difference).
- The sum r is a plain sum in stored order, as the slack's.
- The ray is built in the walk, beyond §7.5, as the brief asks.
- No clamp and no check on the value: the column is free.

## Tests
- `freeSingletonsExpandToSatisfyTheirRow` (the row's): 100 instances, three rule sets; `maxViolation` ≤ 1e-9,
  objective to 1e-9·(1 + |objective|); each removed row closed to 16·ulp(1) of the magnitudes (bound derived
  in the comment: (2n + 6)·2⁻⁵³, n ≤ 13).
- `aFreeSingletonTakesTheValueThatClosesItsRow`: by hand, a column of the row removed after the firing as a
  slack of another row (P5) and as a dominated column (P4), and a column fixed before the firing (b shifted).
- `freeSingletonsInAChainTakeTheirValuesInReverseOrder`: the chain; and a reduced point that is 1e-9
  outside a bound still closes the removed row exactly.
- `aRayMovesTheFreeSingletonsOfItsRows`: `expandPrimalRay` on the chain; a column that improves forever
  recorded after the rule removed its row (two entries, three rule sets): `unboundedColumnRay()` is the
  ray by hand and passes `rayCheck` on the problem as given; the column alone does not.

## Measured (a probe outside the suite, `kits/probe/Pre11Probe.swift.txt`)
100 instances, three rule sets, 1,227 firings: worst miss of a removed row 1.0e-16 of the sum of the
magnitudes of its terms and its bound; largest |x_j| 11.3; longest removed row 12 entries.

## Red and green
`red.log`: the four new tests red against the placeholder (the column kept 0). `green.log`: 179 tests pass.
