# Step PRE-12.4: the invariants on the implied-free family (a test only)

You write one test for a Swift package (a linear and mixed-integer solver; Swift 6, Swift
Testing). Steps PRE-12.1 to PRE-12.3 let presolve rule P6 (free column singletons in
equality rows) also take a column whose bounds its row implies; another author built
them. Your step is the row:

> PRE-12.4 | Test only: the invariants on the implied-free family. |
> `impliedFreeSingletonsPostsolveInsideTheirBounds`: expanded x_j within its bounds to
> 1e-9, duals feasible and complementary, m basic columns, on the 100 instances.

"The 100 instances" are those of `impliedFreeSingletonsAreRemoved` (PRE-12.3): the planted
problems with the kinds `.impliedFreeSingleton` and `.boundedSingleton` of PRE-12.2.

## Where you work

- The scratch copy `/private/tmp/claude-501/s/917492272677/scratchpad/pre12/pkg` (built;
  steps 1 to 3 are in it). Never write into `/Users/admin/Documents/ZTronLPOptimizer`.
  Nothing committed, nothing downloaded, no other agents. Never run the whole `swift test`
  (minutes, and red on purpose elsewhere); run `swift test --filter ZTronLPCoreTests.PresolveTests`.
- **You change one file only: `Tests/ZTronLPCoreTests/PresolveTests.swift`**, adding to the
  marked section of PRE-12 at the end of the suite. No source file. If the test cannot be
  written without a source change, stop and report what is missing.
- When the filter is green: `/private/tmp/claude-501/s/917492272677/scratchpad/pre12/snap.sh PRE-12.4`,
  and keep the tail of the run as `kits/PRE-12.4/green.log`.
- Budget: 8 minutes of work. Your report is your final message.

## What to read

- `../brief/BRIEF.md` (the group's brief), `../brief/spec.md` (the rows; P6 in §7.2),
  `../brief/ImpliedFreeColumns.lean` (the proof; `expanded_within_bounds_of_box_pos/_neg`
  is the claim your first assertion tests, `zero_reduced_cost_is_complementary` the third).
- In the copy, `Tests/ZTronLPCoreTests/PresolveTests.swift`: the section "Free column
  singletons (PRE-11)" — `freeSingletonsExpandToSatisfyTheirRow` (the point),
  `theFreeSingletonDualZeroesItsReducedCost` (the duals), `freeSingletonsComeBackBasic`
  (the basis, `basicCount`) are the same invariants on the free family: use their helpers
  and their way of solving the reduced problem — and the section of PRE-12 the author
  added (`impliedFreeSingletonsAreRemoved` and its instance helper).

## What the test must check, on each of the 100 instances

1. **The point.** The reduced problem's optimal point (as the PRE-11 tests obtain it),
   expanded: every removed `.impliedFreeSingleton` column lies within its bounds to 1e-9
   (absolute), and the whole point satisfies the problem as given to the tolerance the
   PRE-11 tests use. Say in a comment where 1e-9 comes from (the row) and what the
   tolerance τ of `isImpliedFree` allows (the group's brief and the author's code say).
2. **The duals.** Expanded duals are feasible for the problem as given (the signs of the
   reduced costs fit the bounds each column is at, as the PRE-11 test checks) and
   complementary; the removed column's own reduced cost is 0 to the rounding the PRE-11
   test allows.
3. **The basis.** The expanded basis has exactly m basic columns (m the rows of the
   problem as given), every removed implied-free column among them.
4. The test must not pass on nothing: assert that the 100 instances hold at least one
   removed `.impliedFreeSingleton` each (or say how many do, and assert that count),
   and count the columns checked in the failure messages.

5. **What the author of steps 1 to 3 measured and did not trace** (its report is
   `../brief/author-report.md`; read "PRE-12.3"): under the default rules P6 also takes a
   few `.boundedSingleton` columns (seeds 41, 44 and 95; under v0.1 + P6, seed 44), whose
   planted bound cuts into the implied range, and P6 alone fires 11 times beyond the
   planted columns. So the point invariant (1) is asserted for **every column rule P6
   removed** on an instance, whatever it was planted as or whether it was planted at all:
   its expanded value within its bounds as given to 1e-9. Run the invariants under the
   default rules (and say which rule sets you ran). Report per rule set how many removed
   columns were planted `.impliedFreeSingleton`, `.boundedSingleton`, or neither.

Every expected number is derived in a comment, never taken from the code's own output. If
an invariant fails on an instance, **do not weaken the assertion and do not touch the
source**: keep the test as the row states it, and report the seed, the numbers, and the
smallest instance you can show. A failing test that states the row is a valid result of
this step.

## Report (final message)

The test (where, what each assertion checks and with which tolerance and why), the run's
result, how many instances and columns it covers, anything that fails with its numbers,
what you did not check, minutes spent.
