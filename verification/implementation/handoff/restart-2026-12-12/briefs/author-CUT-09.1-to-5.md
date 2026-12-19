# Group CUT-09, steps 1 to 5: cover cuts from a knapsack row (five small steps, one author)

You build five small steps, CUT-09.1 to CUT-09.5, of a Swift package (a linear and
mixed-integer solver; Swift 6, Swift Testing). They take cover cuts from the knapsack row
that the group before built (`KnapsackCoverCuts.knapsackRow`). Step CUT-09.6 (a test over
generated instances) is not yours.

Work only in the scratch copy `/private/tmp/claude-501/s/496794050816/scratchpad/pkg` (it
builds; `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` is green there with 235
tests). Do not read or write anything in `/Users/admin/Documents/ZTronLPOptimizer`. Nothing
committed, nothing downloaded, no other agents.

Budget: 8 minutes of work per step. Hand back at 45 minutes whatever the state, saying what
is done and what is not. Do not add anything the rows do not ask for (no selection among
cuts, no lifting beyond the extension, no call from the search: those are later groups).

## What to read first

- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09/spec.md`: §6.6 and §6.7 of
  the specification, the rows of this group ("what" and "done when", with the amendments
  made from the proof), the rows of the group before as built.
- `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09/KnapsackCover.lean`: the
  proof the code rests on (core Lean 4.36, compiled clean; also in the copy at
  `verification/lean/KnapsackCover.lean`). Cite the theorem by name in the doc comment of
  the code that rests on it, as the lane's other files do.
  - `V1_cover`, `V2_extension`: the cut of a cover, and of a cover with its extension, holds
    at every point of the knapsack row whose items are 0 or 1. Minimality is not needed.
    The weights outside the cover must be ≥ 0 (they are: every weight is above 0).
  - `V4_certified_cover`: a set is a cover when a **lower bound** of its weights' sum
    exceeds the stored capacity (which is not below the exact one). The two theorems beside
    it are counterexamples: a sum rounded to nearest, or upward, can exceed the capacity
    where the exact sum equals it. So every "the weights exceed the capacity" in these
    steps is decided on a sum with every addition rounded **downward**. A wrong "no" loses
    a cut; a wrong "yes" is an invalid cut.
  - `V5_one_pass_minimal`: the drop of step 2 is one pass that goes on past an item it
    cannot drop; `V5_stopping_is_not_minimal` is why (weights 5, 1, 1, capacity 5).
  - `V6_grow_is_cover`, `V6_no_cover`: growing in any order gives a cover where one exists.
  - `V7_map_back`: the cut in the problem's variables; `V8_chain`: from the problem row to
    the cut; `V3_fractional_point`: it does not hold at fractional points;
    `V9a_example`, `V9b_example`, `V9c_example`: the rows' three examples.
- In the copy: `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` (the file you
  add to: `KnapsackRow`, `knapsackRow`, `productUpward`), `Cuts/Cut.swift` (the two
  initializers, which sum the coefficients of equal columns and store no zero;
  `violation(at:)`; `clean(against:minEfficacy:at:lower:upper:)` and what it does with a
  `.knapsackCover` cut), `Cuts/Tableau.swift` (`sumUpward` near line 195),
  `Cuts/GomorySeparation.swift` (`gomoryCuts`: how a round takes its bounds and reports),
  `Sources/ZTronLPBranchAndBound/Constants.swift` (the constant registry), and
  `Tests/ZTronLPBranchAndBoundTests/CutTests+Knapsack.swift` (test style; how a small
  problem is built with `denseMIP`).

## Where the code and the tests go

- Code: `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`, below what is there,
  inside `enum KnapsackCoverCuts`. Do not change `knapsackRow`, `KnapsackRow` or
  `productUpward` (they are under review; if you find something wrong in them, report it).
  Internal access, like the rest of the lane.
- Tests: a new file `Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`, inside an
  `extension CutTests`. Do not edit other test files. The test names are the rows':
  `theGreedyCoverExceedsTheCapacity`, `theCoverIsMinimal`, `theExtensionAddsHeavyItems`,
  `theCoverCutMapsBackThroughComplementation`, `aFractionalKnapsackOptimumIsCutOff`; add
  the further tests each step needs (below).
- If a step needs a constant (the `1e-6` of row CUT-09.5 is one: `Scripts/lint.sh` forbids
  bare numeric literals in sources outside the registry), add it to `Constants.swift` in
  the registry's own way, read how the neighbouring constants are documented and tested,
  and put `Constants.swift` (and any registry test you had to touch) in that step's kit.

## What the rows leave to you, and how to decide

Decide each by the row's words first, then §6.6, then the Lean file; say in the doc comment
what you chose and in your report why. Where two readings are both defensible, take the
row's and name the other in your report: do not build a switch.

- Signatures. Row CUT-09.1 gives `greedyCover(_ k: KnapsackRow, x:) -> [Int]?` (positions
  in `k.items`; say in which order). The others are yours: `minimalCover`, `extended(cover:)`
  and `coverCut(_:cover:extension:)` need the knapsack row, and the first of them the point.
  `x` is the point over the structural columns (`x[column]`); x̂_j is `x_j`, or `1 − x_j`
  for a complemented item.
- The order of step 1 is a key computed in doubles, `(1 − x̂_j) / weight`, ties by the lower
  column (then by position, so that the order is total and the result the same on every
  run). The order of step 2 is the largest `(1 − x̂_j)` first, ties by the lower column.
  The order decides which cover is found, never whether the result is one: a point a little
  outside [0, 1], as an LP solver returns it, is fine; a NaN in the point is not (say what
  you return).
- Downward sums. There is `Tableau.sumUpward` and no downward sum: write the downward one
  in this file from it (the negation of the upward sum of the negations) and use it for
  every cover test. Weights are exact stored doubles: comparing two weights is exact.
- Step 2 in one pass and in O(size of the cover) additions after the sort: at each item
  the test is on a lower bound of the weights of what is kept and what is still to be
  visited, without the item. What comes out is certified a cover by the last test that
  dropped an item, or by step 1's test if none was dropped. It is minimal for the exact
  weights wherever the sums are exact (whole weights), and for the downward sums otherwise:
  say so in the doc.
- Step 3: "at least the largest weight in the cover", items of the cover not repeated; say
  what the function returns (the added items only, or the extended set) and its order.
- Step 4: the cut is `Σ_{E(C)} x̂ ≤ size(C) − 1`; in the problem's variables a coefficient
  +1 for an item not complemented, −1 for a complemented one, and the right-hand side
  `size(C) − 1 − (the number of complemented items of E(C))`, all whole numbers, exact in
  doubles. Build it with `Cut(columns:coefficients:atMost:family: .knapsackCover)`.
  **A built defense for each way this function could return an invalid cut**: a `cover`
  that it cannot certify as one (a lower bound of its weights does not exceed the
  capacity), an extension item lighter than the cover's heaviest, a position out of range
  or given twice. Decide what it answers then (`nil` is the lane's way; a trap is not) and
  test each.
- Step 5, `coverCuts(lp:x:minEfficacy:) -> [Cut]`: every row, both sides, steps 1 to 4; a
  cut is kept when `violation(at: x)` exceeds the constant and `Cut.clean` does not reject
  it. The cuts come in the order of the rows, upper side before lower (say so; the same
  call gives the same array). Like `gomoryCuts`, allow the bounds of a node to be handed in
  (defaulting to the problem's); what `clean` needs of the bounds is in its signature. The
  cost of one call: say it in the doc (a row is read once a side; a sort a row).
- What a caller must not assume of a `KnapsackRow` (from the review of the group before):
  - `knapsackRow` does not certify that a cover exists (its own test rounds the other way,
    on purpose), so `greedyCover` can answer `nil` for a row it returned;
  - a column can be there twice, even once plain and once complemented, when the matrix
    holds an entry twice in the row: treat items by position, never by column (`Cut.init`
    sums the coefficients of equal columns and stores no zero; `V1_cover` is over items);
  - a weight can be subnormal, so the key `(1 − x̂) / weight` can be infinite: the order
    stays total by the column and the position;
  - the capacity can be 0, and one item can be a cover (its cut is x̂ ≤ 0);
  - `knapsackRow` makes the integer flags itself (`lp.integerMask()`, an array of n) on
    every call that is not handed them: `coverCuts` makes them once and hands them in, or
    one round costs rows × columns.
- The downward sum has its lemmas in
  `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09/UpwardRounding.lean` (also
  `verification/lean/UpwardRounding.lean` in the copy): `U4b_downward_sum` (the negation of
  an upward sum of negations is not above the exact sum) and `U6_down_chain` (a chain of
  them is not above the exact sum of the weights, the hypothesis `s ≤ wsum C` of
  `V4_certified_cover`). Cite them where the downward sum is written.

## Tests each step needs beyond the row's

For each step, besides the row's named test: the cases its rule turns on, with every
expected number derived in a comment (by hand, or by `Fraction` in a Python one-liner; not
from the code's own output). A `KnapsackRow` can be built directly in a test (its
memberwise initializer is internal). At least:
- 09.1: the row's example (`V9a_example`); a tie in the key taken by the lower column; an
  item that is complemented (x̂ = 1 − x) changing the order; `nil` when the items run out;
  the two doubles examples of `V4`: weights `1 + 2⁻⁵²`, `2⁻⁵³`, `3·2⁻⁵³` with capacity
  `1 + 3·2⁻⁵²` (to nearest the sum passes the capacity; exactly it equals it) and weights
  `1`, `2⁻⁵³`, `2⁻⁵³` with capacity `1 + 2⁻⁵²` (upward it passes): both `nil`; and a row
  one unit in the last place easier, which is a cover.
- 09.2: the row's example (the result is {y, z}); the `V5` example placed so that the item
  that cannot be dropped is visited first (the result has two items, not three); on 100
  generated knapsacks with whole weights (seeded): the result is inside the cover given,
  its weights exceed the capacity, and removing any one item brings them to at most it.
- 09.3: the row's example (`V9b_example`); an item exactly as heavy as the cover's heaviest
  is added; a complemented item is added like any other; nothing is added twice.
- 09.4: the row's example (`V9c_example`); a cover with two complemented items and an
  extension (columns, coefficients and `lower` of the `Cut` checked as stored: `atMost`
  stores the negation); each defense above; and on generated knapsacks of up to 8 items
  (seeded, whole weights, some items complemented), for the cover the three steps give:
  the cut holds at every one of the 2^k points that satisfies the knapsack row.
- 09.5: the row's test (derive the LP optimum of your knapsack by hand in the comment, and
  solve it in the test as the lane does: `Simplex(.dual, presolve: false).solve(lp)`); a
  row whose cover cut the point does not violate gives no cut; a lower side gives its cut;
  a row with a continuous column gives the cut of what is left after the substitution; two
  calls give the same array.

## Red first, per step

Each step's new tests are shown red before the step's code exists: run them against a stub
(the function returning `nil` or an empty array, or the code of the step before) and keep
the filtered log as `red.log` and the stub as `stub.diff`. Then the code, then green. A
test that states what must stay as it is cannot be red: say which those are.

## Done, and what to deliver

After the last step, in the copy:
- `swift build --build-tests -Xswiftc -warnings-as-errors` complete;
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` green (235 tests before yours);
- `swift test --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel`
  unchanged: 69 tests, all failing on purpose, 97 issues;
- `bash Scripts/lint.sh` shows only its two known lines about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift`.
- Grep a test log only for
  `^✔ Test run|^✘ Test run|^✔ Suite|^✘ Suite|: error: |^✘ Test .*failed`.

Deliver five kits, one per step, each holding the files as they stand after that step:
`/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09.1/` … `CUT-09.5/` (create
them), each with `files/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`,
`files/Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift` (and any other file the step
changed, under the same relative path), `red.log`, `stub.diff`, `green.log`; the last one
also `findings.log`, `build.log`, `lint.log`.

Your final message is all that comes back: per step, what was built and tested (names and
counts), the red run, the minutes it took; every choice you made where the rows were silent
and the reading you did not take; anything in the rows, §6.6, the Lean file or the code of
the group before that you found wrong or that the code cannot meet (report it, do not work
around it); and what is not done or not tested.
