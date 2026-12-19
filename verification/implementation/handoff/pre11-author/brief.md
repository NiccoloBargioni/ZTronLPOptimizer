# Group PRE-11, steps 1 to 6: free column singletons (presolve rule P6), one author

You build the six small steps PRE-11.1 to PRE-11.6 of a Swift package (a linear and
mixed-integer solver; Swift 6, Swift Testing). They add one presolve rule, P6 "free column
singletons in equality rows", with its postsolve. The group is marked critical: each step
is reviewed by another agent, so every kit must stand by itself.

Work only in the scratch copy `/private/tmp/claude-501/s/917492272677/scratchpad/pre11/pkg`
(it builds; `swift test --filter ZTronLPCoreTests.PresolveTests` is green there with
168 tests, a few seconds once built). Do not read or write anything in
`/Users/admin/Documents/ZTronLPOptimizer`. Nothing committed, nothing downloaded, no other
agents. Never run the whole `swift test` (it takes minutes and fails on purpose: other
groups keep suites of open findings that are red by design); run filters.

**Budget: 8 minutes of work per step. Hand back at 55 minutes whatever the state**, saying
what is done and what is not. Build what the rows ask and nothing beyond (no implied-free
columns: that is PRE-12; no `.boundsOnly` or `.reduceMILP` variant; no repair of anything
you find in an earlier rule).

## What to read first

- `../brief/spec.md`: section 7 of the specification (P6 is one paragraph of 7.2; 7.4 gives
  the order of a pass; 7.5 the second solve), then the six rows of this group ("Do", "Done
  when" with the test names), the rows of PRE-12 for orientation, and the revision of §4.3
  of today (the empty-row check).
- `../brief/notes.md`: what the groups before hand on. Read in full "`PresolveWorkspace`",
  "Planted columns" (what the planted `.freeSingleton` columns are), the list "What a
  later rule must keep" at the end of "Forcing rows", "Dominated columns" and "Slack column
  singletons" (the rule that runs just before yours in a pass; its section says what a
  later rule owes the postsolve walk). The last block is the constant registry: no floating
  literal with a negative exponent in `Sources/` outside `Constants.swift`, and a new
  constant goes there with its reason.
- `../brief/FreeColumnSingletons.lean`: the proof the code rests on (core Lean 4, compiled
  clean, standard axioms only). Cite a theorem by name in the doc comment of the code that
  rests on it. Its results are summarised at the end of this brief.
- In the copy:
  - `Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift`: the newest rule file, the
    model for the header and for the bookkeeping of a rule that removes a column.
  - `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: `runPasses` (where the call goes),
    `deactivate(column:)`, how a row is removed by the rules that remove one (P2, the
    singleton rows), `substitute`, `record`, the working costs `c` and the constant `c0`.
  - `Sources/ZTronLPCore/Model/Presolve.swift`: `Options.Rules` (`.freeColumnSingletons`
    exists, `.all` does not hold it yet), `Statistics.count`, `Step`, `expandPrimal`,
    `expandPrimalRay`, `unboundedColumnRay()`, `undoSlackColumns` (the reverse walk the
    point and the ray share, with its `present` flags), `reducePrimal`, `expandDual`,
    `singletonClaim`, the four forms of `expandBasis`, `reduceBasis`.
  - `Tests/ZTronLPCoreTests/PresolveTests.swift`: the section of PRE-10 at the end and the
    helper of `postsolvedDualsAreOptimalOnConstructedProblems`.

## Where the code and the tests go

- The rule: a new file `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`,
  an `extension PresolveWorkspace`, internal access, with a header comment that states the
  rule, its proof and its limits as the other rule files do.
- `Presolve.swift`: the step case and its postsolve.
- `PresolveWorkspace.swift`: the call in `runPasses` at the place 7.4 gives (after
  `slackColumns()`, before the empty rows and columns), gated by
  `rules.contains(.freeColumnSingletons)`. Report every line you change there.
- Tests: in `Tests/ZTronLPCoreTests/PresolveTests.swift`, in one marked section at the end
  of the suite. Test names are the rows'.
- Touch no other source file. If a step cannot be done without one, stop that step and
  report what is needed and why. (`Sources/ZTronLPSimplex/Simplex.swift` calls
  `expandBasis`, `expandPrimalRay` and `unboundedColumnRay()`; it should need no change.)

## How to work, per step

1. Write the step's tests first (the row's named test and the further ones listed below).
   See them fail: where they do not compile yet, add the declarations with empty bodies (a
   stub that returns values of the right shape, never one that traps), run the filter, and
   keep the tail of that run as `kits/PRE-11.<n>/red.log`.
2. Build the step. Run `swift test --filter ZTronLPCoreTests.PresolveTests`. All green; keep
   the tail as `kits/PRE-11.<n>/green.log`.
3. Run `/private/tmp/claude-501/s/917492272677/scratchpad/pre11/snap.sh PRE-11.<n>` (it
   copies every file you changed so far into `kits/PRE-11.<n>/files/`; a step id is used
   once), and write `kits/PRE-11.<n>/report.md`: what was built, the tests and what each
   checks, the decisions you took where the row leaves a choice, anything you found. If the
   harness refuses the file, put that step's report into your final message instead.
4. Go on to the next step.

Every expected number in a test is derived in a comment (by hand, or by `fractions.Fraction`
in a `python3 -I` one-liner), never taken from the code's own output. Tests assert what the
specification promises, not incidental bits.

## The owner's rules that bind you

- **A test for everything found.** Something wrong outside your step is reported with the
  smallest example and, where it takes a few lines, a test that shows it, written in your
  report and kept out of the green suite. You do not repair it.
- **A defense must not refuse a healthy case.** If you add a guard that makes the rule
  decline a column, say what healthy input it declines and measure how often on the planted
  family.
- **An open choice is reported, not built twice.** Where two readings of a row are both
  defensible, build the row's, name the other in the report; no switch.
- **No tolerance that the specification does not give.** If something cannot be made right
  in doubles without a threshold, say which quantity it compares, derive the threshold from
  the rounding of that quantity, and put any constant in the registry.

## What the rows leave to you, and what to watch

- **What a free singleton is (step 1).** Continuous, one active entry, both bounds
  infinite, in an active row with `rl = ru` (finite). Decide and say: the entry counted is
  in an *active* row; a stored entry equal to 0 in another active row; the entry itself 0,
  NaN or infinite; a row whose two bounds are equal and not finite; a row that a slack
  widened or that carries rounding (`rlRounding`, `ruRounding`) and whose bounds are still
  equal; a column that is not active; an integer column (the row says no; other columns of
  the row may be integer, and the proof does not care).
- **The entry divides (step 2).** `c_k − c_j·a_ik/a_ij` and `c_j·b/a_ij` divide by the
  entry. A tiny entry makes huge costs; that is the model's own scaling, and the row gives
  no threshold. Say what the code does with a quotient that is not finite (it must not
  write a NaN or an infinite cost into the workspace: decline and say how often on the
  planted family, which should be never).
- **The costs change, and three rules read a cost's sign or its being 0 (step 2).** P4
  (dominated columns) fixes a column by the sign of its cost and records a column that
  improves forever; P5 takes only a column whose working cost is 0; the empty-column rule
  moves a column by the sign of its cost and calls the problem unbounded. A cost that is 0
  in exact arithmetic and comes out as 1e-17 in doubles (`c_k − c_j·a_ik/a_ij` with the
  two parts equal up to rounding) is then read as a cost. Show by a test what your update
  leaves of such a cost (build one whose exact value is 0 and whose doubles do not cancel)
  and what the three rules then do with the column. Compute the update so that its
  rounding is as small as it can be made and is known (the product by `fma`, as
  `substitute` does for a row bound). Whether a cost within its accounted rounding of 0 is
  written as 0 is a choice the row does not make: build the row's reading (the cost as
  computed), measure, and report the other reading with what it would change. No threshold
  that the measured rounding does not give.
- **The row leaves with the column (step 2).** The other columns of the row lose an active
  entry (they may become singletons or empty columns: the next pass sees them); the row's
  counts and sums go the way they go for any removed row. `c0` grows by `c_j·b/a_ij` with b
  the row's working bound (what earlier substitutions left of it). The step is
  `.freeColumnSingleton(column:row:coefficient:cost:rhs:)`: the cost is the working cost of
  the column when the rule ran (an earlier firing may have changed it), and so is the bound.
- **The value (step 3).** `x_j = (b − Σ a_ik·x_k)/a_ij` with the sum over the columns that
  were in the row when the rule fired, b the step's `rhs`. The walk `undoSlackColumns`
  already knows which columns were present at each step (its `present` flags) and already
  runs in reverse order; a slack taken after your rule fired, in another row, and that is a
  column of your row, has its value only after its own step is undone, and the other way
  round. So your step belongs in that one walk, not in a second pass before or after it
  (rename the walk if its name no longer says what it does; it must still do nothing when
  there is nothing to undo). Tests by hand: a column of the row fixed before the rule
  fired; a column of the row removed after it (a slack of another row, a dominated column);
  two free singletons in a chain (the second firing's row holds a column whose cost the
  first changed). Measure on the 100 instances how far the row is missed at worst,
  relative to the sum of the magnitudes of its terms.
- **The ray.** The walk is shared with the directions (`expandPrimalRay`,
  `unboundedColumnRay()`): a direction of the reduced problem moves `x_j` by
  `−(Σ a_ik·d_k)/a_ij` (the proof's `ray_keeps_row`, `ray_is_forced`, `ray_objective`).
  This is beyond §7.5, as it was for P5, and for the same reason: a column that improves
  forever and stands in a removed equation is no ray of the problem as given unless the
  singleton moves with it. Build it in the walk (step 3), with a test: an improving column
  recorded after your rule removed its row; the ray returned passes `rayCheck` on the
  problem as given.
- **The dual (step 4).** `y_i = c_j/a_ij` with the cost of the step; no other dual moves
  (`own_reduced_cost_zero`, `reduced_costs_agree`, `dual_objective_agrees`). The reduced
  costs of the other columns of the row are then the reduced problem's: the rules undone
  later in the walk (`singletonClaim`, a forcing row, a dominated column) read reduced
  costs, so say where in the walk the row's dual is written and test a singleton row whose
  claim depends on it. A chain of two firings by hand.
- **The basis (step 5).** `x_j` basic, the logical of row i nonbasic and `.fixed`
  (`expanded_basis_injective`, `expanded_basis_surjective`: the expanded basis is
  nonsingular exactly as the reduced one is, because the entry is not 0). All four forms of
  `expandBasis`. `reduceBasis` for a warm start: the row and the column are dropped; say
  what reducing an expanded basis gives.
- **Step 6** puts `.freeColumnSingletons` into `.all`, which changes every default presolve
  in the package, and makes `reducePrimal` and `reduceBasis` drop the column and the row.
  Run, before and after the change, `swift test --filter ZTronLPCoreTests`,
  `--filter ZTronLPSimplexTests`, `--filter ZTronLPInteriorPointTests` and
  `--filter ZTronLPOptimizerTests`, each once, and compare the sets of tests that end red
  with `python3 -I /private/tmp/claude-501/s/917492272677/scratchpad/tools/red.py <log>`
  (many suites are red on purpose; `red.py` joins the two kinds of failure line, one kind
  alone misses tests when parallel output garbles a line). Put both lists in the kit. For
  every test that changes colour: one line saying what it is. A test of `PresolveTests`
  that turns red because it pinned the reduction of the rules before is brought up to date
  only if what it pinned is not a promise (say which); a test of another file is reported,
  not edited. Say how many times the rule fires in the two invariant suites
  (`postsolveInvariantsHoldOnRandomProblems`,
  `postsolvedDualsAreOptimalOnConstructedProblems`): if it fires 0 times there, say which
  test covers the rule end to end.
- A new `Step` case goes into every exhaustive switch over `Step` (in `Sources` and in the
  tests).
- **The equation is not checked by anyone afterwards.** The row is removed and `x_j` takes
  whatever value closes it: a huge value where the entry is tiny. That is right in exact
  arithmetic; say in the header what the returned point looks like then, and measure the
  largest `|x_j|` on the planted family.

## Tests each step needs beyond the row's

- 11.1: an entry in a removed row does not count; a stored zero; a column with one finite
  bound; the rule off and mode `.boundsOnly` leave the column (in step 2).
- 11.2: both signs of the entry and of the cost, by hand (the costs and the constant after
  the reduction); a row with only the singleton; a cost of 0 (the row and the column leave,
  no cost moves); the cost that cancels (above); two firings in a chain.
- 11.3: the tests named above; a point of the reduced problem that misses another row by
  rounding still closes the removed row.
- 11.4: both signs of a and of c by hand; the chain; the singleton row whose claim reads
  the reduced cost.
- 11.5: with and without duals, with and without the point; reduce after expand.
- 11.6: `aSingletonInAnInequalityRowIsLeftAlone`; the default rules fire on a planted
  instance.

## What the proof says

`../brief/FreeColumnSingletons.lean` compiles clean (19 theorems, the standard axioms
only). Over the rationals, with no tolerance, for a column with one entry `a ≠ 0` in an
equation `Σ aRow k·x k + a·x_j = b` and no bounds:

- **The value**: `expand_satisfies_row` (the value closes the row), `row_defines_column`
  (it is the only value that does).
- **The reduced problem is the same problem**: `objective_preserved` (with the costs
  `c k − cj·aRow k/a` and the constant `c0 + cj·b/a` the two objectives agree at every
  point), `optimum_transfers` and `optimum_transfers_back` (an optimum of one is an optimum
  of the other, for any other rows and bounds).
- **The dual**: `own_reduced_cost_zero` (`cj − a·y = 0` with `y = cj/a`),
  `reduced_costs_agree` (the reduced cost of every other column, with the row's dual in,
  is the reduced problem's), `dual_objective_agrees`.
- **The basis**: `expanded_basis_injective`, `expanded_basis_surjective` (the reduced basis
  with the column added is nonsingular when the reduced basis is),
  `expanded_basis_needs_a_nonzero_entry` (with entry 0 it is singular).
- **Rays**: `ray_keeps_row` (the direction `−(Σ aRow k·d k)/a` keeps the equation),
  `ray_is_forced` (no other does), `ray_objective`, `ray_improves_iff` (the direction
  improves the problem as given exactly when it improves the reduced one).
- **Two firings**: `second_cost_unchanged`, `two_in_a_row_costs`, `two_in_a_row_const`,
  `two_in_a_row` (two singletons in two equations: either order gives the same costs and
  the same constant).
- No theorem: integer columns beside the singleton (the statements hold for any set of
  other points, so also for one with integrality); a column whose bounds a row implies
  (PRE-12); anything in doubles.

## What to hand back

Your final message is the report: per step what was built, the tests, the decisions, red
and green; then what you found outside the rows, each with its smallest example and
numbers; then what is not done and what was not checked. Lead with anything that is not as
this brief asks.
