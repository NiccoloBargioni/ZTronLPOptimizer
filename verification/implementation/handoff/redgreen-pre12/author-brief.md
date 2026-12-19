# Group PRE-12, steps 1 to 3: implied free columns (presolve rule P6), one author

You build the three small steps PRE-12.1, PRE-12.2 and PRE-12.3 of a Swift package (a
linear and mixed-integer solver; Swift 6, Swift Testing). They let presolve rule P6 (free
column singletons in equality rows, group PRE-11, built and among the default rules) also
take a column whose bounds the row implies. Step PRE-12.4 (a test) is another agent's;
the whole group is reviewed after it.

The owner's word for this group: "Yes, repair the overflow case, then PRE-12". The
overflow repair is another agent's and touches the engines only; you touch no engine.

Work only in the scratch copy `/private/tmp/claude-501/s/917492272677/scratchpad/pre12/pkg`
(it is built; `swift test --filter ZTronLPCoreTests.PresolveTests` is green there with 205
tests). Do not write anything in `/Users/admin/Documents/ZTronLPOptimizer`. Nothing
committed, nothing downloaded, no other agents. Never run the whole `swift test` (it takes
minutes and is red on purpose: suites of open findings); run filters.

**Budget: 8 minutes of work per step. Hand back at 30 minutes whatever the state**, saying
what is done and what is not. Build what the rows ask and nothing beyond.

## What to read first (all in `../brief/`)

- `spec.md`: section 7 of the specification (P6 is in 7.2, with its revisions; 7.5 has the
  new paragraph on a point that cannot be written), the four rows of this group ("Do",
  "Done when" with the test names), item 29 of the open questions.
- `notes.md`: `RowActivity`, `PresolveWorkspace`, "Planted columns", and the whole section
  on free column singletons (what PRE-11 built, its repairs, what a later rule must keep).
- `ImpliedFreeColumns.lean`: the proof this group rests on (core Lean 4, compiled clean,
  standard axioms only), and `FreeColumnSingletons.lean` (PRE-11's). Cite a theorem by
  name in the doc comment of the code that rests on it. `exact-implied.py` is the exact
  arithmetic that was run first; its part 2 is the measurement quoted below.
- In the copy: `Sources/ZTronLPCore/Model/PresolveRules+Activity.swift` (`impliedBounds`,
  the two tolerances), `Sources/ZTronLPCore/Model/RowActivity.swift`
  (`minActivityBelow(_:withoutEntry:lower:upper:)`, `maxActivityAbove(…)`: read their doc
  comments), `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`
  (`freeSingletonEntry(column:)`, `isFreeSingleton`, the rule), `Presolve.swift` (the step
  of P6 and its postsolve), `Sources/ZTronLPTestSupport/Generators.swift`
  (`PlantedColumnKind`, `plantFreeSingleton`, `planted(_:columns:seed:kinds:)`),
  `Tests/ZTronLPCoreTests/PresolveActivityTests.swift`,
  `Tests/ZTronLPTestSupportTests/FixtureTests.swift`
  (`plantedFreeSingletonsKeepTheKnownPoint`), the PRE-11 section of
  `Tests/ZTronLPCoreTests/PresolveTests.swift`.

## Where the code and the tests go

The rows' files: `PresolveRules+FreeColumnSingletons.swift`, `Generators.swift`,
`PresolveTests.swift`; step 1 also changes `PresolveRules+Activity.swift` and puts its
tests into `PresolveActivityTests.swift` (the row's filter), step 2's test goes into
`FixtureTests.swift`. Touch no other source file. If a step cannot be done without one,
stop that step and report what is needed and why.

## How to work, per step

1. Write the step's tests first (the row's named tests and the further ones below). See
   them fail (stubs of the right shape where they do not compile, never one that traps);
   keep the tail of that run as `kits/PRE-12.<n>/red.log`.
2. Build the step. Run the row's filter and `swift test --filter ZTronLPCoreTests.PresolveTests
   --filter PresolveActivityTests --filter FixtureTests`. All green; keep the tail as
   `kits/PRE-12.<n>/green.log`.
3. Run `/private/tmp/claude-501/s/917492272677/scratchpad/pre12/snap.sh PRE-12.<n>` (copies
   every file changed so far into `kits/PRE-12.<n>/files/`; a step id is used once).
4. Go on. Your report for all three steps is your final message (a `report.md` may not
   survive): per step what was built (file:line), the tests and what each checks, the
   decisions you took where the row leaves a choice, anything you found, minutes spent.

Every expected number in a test is derived in a comment (by hand, or by
`fractions.Fraction` in a `python3 -I` one-liner), never taken from the code's own output.

## The owner's rules that bind you

- **A test for everything found.** Something wrong outside your step is reported with the
  smallest example and a test that shows it, written in your report and kept out of the
  green suite. You do not repair it.
- **A defense must not refuse a healthy case.** If a guard makes the rule decline a
  column, say what healthy input it declines and measure how often on the planted family.
- **An open choice is reported, not built twice.** Build the row's reading, name the other
  in the report; no switch.
- **No tolerance that the specification does not give**, no floating literal with a
  negative exponent in `Sources/` outside `Constants.swift` (the lint refuses it).

## What the rows leave to you, and what to watch

**Step 1.**
- The row changes only the residuals: `activity.minActivityBelow` / `maxActivityAbove` in
  place of the nearest ones. The difference and the quotient stay as they are ("the plain
  quotients"; "where the sums are exact and the residual is a double the result is the
  same double"). **Measured in exact arithmetic before this build** (`exact-implied.py`,
  part 2): with the residual rounded outward and the difference and the quotient rounded
  to nearest, the computed bound lies inside the exact implied bound by up to one unit in
  the last place, and cuts off a double, in 628 of 200,000 random cases. Build the row's
  reading. Pin the measurement with one test that shows such a case on the function as
  you built it (it states "the bound never claims more than the data" and fails), keep it
  **out of the green suite** (write it into your report as code), and do not repair it:
  rounding the difference and the quotient outward as `LinearPropagator.impliedBounds`
  does (`Rounded.difference`, `Rounded.quotient`) is the other reading, the owner's to
  choose.
- `impliedBoundsMatchHandComputation` in `PresolveActivityTests` passes unchanged.
- `isImpliedFree(column:row:)`: "each finite bound of x_j lies at or beyond the bound
  `impliedBounds(column:row:)` gives, within τ; an end the row does not bound makes it
  false when x_j has a finite bound there." Say which τ (the specification's τ of the
  rules that remove, in `PresolveRules+Activity.swift`, is a tolerance on a row's
  activity; here two values of x_j are compared): which quantity, in which units, and by
  how much the value the postsolve gives the column can then lie outside its bound
  (`ImpliedFreeColumns.lean`, `expanded_within_bounds_of_box_pos` / `_neg`). The row's
  test wants "false when a bound cuts into the implied range by 1e-3", and PRE-12.4 wants
  the expanded value within its bounds to 1e-9 on the planted family.
- A column with both bounds infinite is implied free whatever the row says. A NaN
  anywhere answers false.
- Outward residuals make the test refuse a column whose bound equals the implied bound
  exactly when the sums are not exact. Measure on your planted family (step 2) how often a
  margin of 0 is refused and say so.

**Step 2.**
- `PlantedColumnKind` is `CaseIterable` and the generator draws kinds by the seed. **The
  instances of every existing family must stay what they are, bit for bit** (tests of
  earlier groups pin seeds: seeds 2, 37 and 66 of the planted family of PRE-11 among
  them). Show it by a test or by the existing ones staying green, and say how you kept it.
- The implied range is finite on a side only where the other columns of the row bound the
  residual there. Say what the kind does on a side the row does not bound (no bound of the
  column there), how the margin is drawn, and that the known point satisfies the new
  bounds (and, for `.boundedSingleton`, that the bound which cuts the range does not cut
  off the known point, which stays optimal: a constraint an optimal point satisfies).
- The cut of a `.boundedSingleton` must be large enough that step 3's rule keeps the
  column whatever τ you chose in step 1, and you say by how much.

**Step 3.**
- `isFreeSingleton` (and `freeSingletonEntry(column:)`, which the rule calls) accept a
  column that `isImpliedFree`. The reduction, the cost update with repair A, the point,
  the ray, the duals and the four basis expansions are PRE-11's, unchanged. Say, with the
  theorem, why each still holds for a column with bounds: the point
  (`expanded_within_bounds_of_box_*`), the optimum (`relaxed_optimum_is_optimal`,
  `relaxed_optimum_is_a_bound` where τ > 0), the duals (`zero_reduced_cost_is_complementary`),
  the basis (the column basic, possibly at a bound), the ray (a side with a finite bound
  is a side the row bounds, so no direction of the other columns moves the column there).
- **Circularity.** The implied range of x_j is computed from the working bounds of the
  other columns of the row. If one of those bounds was itself tightened by an earlier rule
  through this row using the bounds of x_j, the implication is circular. Say whether any
  rule of the default set can do that before P6 runs (read `runPasses`), and if one can,
  show it with a test and stop the step there.
- The rule is among the defaults since PRE-11.6, so this step changes the default presolve
  of every problem. Run, besides the row's filter: `--filter FreeColumnSingletons
  --filter PresolveRayCheck --filter PresolvePointFinite --filter ReviewPRE11Group
  --filter PresolveReviewFindingTests --filter SlackColumnsReview` and compare with the
  state before your step (`PresolveReviewFindingTests` has 39 issues, on purpose;
  `ReviewPRE11Group…FindingTests` and `PresolvePointFinite…` are red on purpose; say every
  name whose result your step changes).
- The row's test: "on 100 planted instances every `.impliedFreeSingleton` is removed and
  every `.boundedSingleton` is kept". Say with which rules the test runs and why, and
  whether another default rule takes a `.boundedSingleton`.
