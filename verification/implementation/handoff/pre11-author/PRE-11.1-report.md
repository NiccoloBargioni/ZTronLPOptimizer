# PRE-11.1: what a free column singleton is

## Built
`PresolveRules+FreeColumnSingletons.swift` (new): the header with the definition, and in an
`extension PresolveWorkspace` the two internal functions `freeSingletonEntry(column:)` (the
row and the coefficient, or `nil`) and `isFreeSingleton(column:)`. No other source file changed.

## Decisions (the row leaves them open)
- The entry counted is one that is not 0 in an *active* row. An entry in a removed row does not count.
- A stored zero is no entry, in whatever row it is. A column with only stored zeros is not a free singleton.
- The entry itself: a NaN or an infinite entry counts as an entry and makes the column not a free singleton.
- The row: `rl == ru` as doubles and finite, on the *working* bounds. The same infinity twice is no equation.
  A row that carries rounding, or that a fixed slack widened, and whose bounds are still equal is an equation.
- The column: active, continuous, both *working* bounds infinite. One finite bound: not the rule's.
- No call of `normalizeBounds`: a free column has no bounds to cross. PRE-12 will need the call. The header says so.
- The one healthy input the test declines: a row whose two bounds differ by a unit in the last
  place (an equation in intent). Measured on the planted family: 0 of 400 planted singletons declined.
- As P5 (its open low finding F2): a column with two stored entries that are not 0 in one row is refused.

## Tests (`PresolveTests.swift`, section "Free column singletons (PRE-11)")
`freeSingletonsAreRecognised`:
- a hand-built 4×8 problem: true for a free column in an equation (two cases, one beside a stored zero);
  false for two rows, an inequality row, a bounded column, an integer column, one finite bound, a stored zero alone;
- an entry in a removed row does not count; working bounds are read; an inactive column is none;
- an entry of ±∞ or NaN; rows `[∞, ∞]`, `[−∞, −∞]`, `[5, nextUp(5)]`, `[−∞, ∞]`: false;
- a row with rounding after `fixedColumns()` (`0.1·z + t = 0.3`, z = 3: bounds −2⁻⁵⁴, rounding above 0): true;
- a row a fixed slack widened (`s + t = 5`, s in [2, 2]: bounds 3): true;
- the 400 planted `.freeSingleton` columns of the 100 instances: each true, in its planted row.

## Red and green
`red.log`: the test fails against a stub that returns `nil` (1 test red, 169 run). `green.log`: 169 tests pass.
