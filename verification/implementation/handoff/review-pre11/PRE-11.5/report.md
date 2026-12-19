# Review of step PRE-11.5 (Opus 5.5 at high effort, 2026-12-12)

The reviewer's final message, saved by the session as it came. Brief: `../brief.md`.

**Count:** 0 critical, 0 high, 1 medium, 0 low. There is also one test gap.

**Can it stand?** Yes, with one change. The code does what the row says on every case that is not constructed. The medium finding needs a one-line change in one arm, but it only shows on a range row whose bounds are about one unit in the last place apart.

## Finding F1 (medium): a range row can come back with a `.fixed` logical

**Where:** `Presolve.swift`, `expandedBasis`, the `.freeColumnSingleton` arm.

**What is wrong:** the arm always writes `status[n + row] = .fixed`. Its comment justifies this with "a row whose working bounds are equal was an equation there (a substitution moves both sides alike, and no rule makes a range an equation)". That is false in doubles, because `substitute` rounds each side on its own. A range can therefore become an equation in the working bounds, P6 takes it, and the logical of a row that is a range in the problem as given comes back `.fixed`.

**Smallest example:**
- Row: `1 ≤ z + t ≤ 1 + 2⁻⁵²`, with z fixed at −3, t free, costs (0, 1).
- Rules: `[.fixedColumns, .freeColumnSingletons]`.
- In doubles, `fl(1 + 3) = 4 = fl(1 + 2⁻⁵² + 3)`, so the working row is an equation and P6 fires once.
- Measured: `expandPrimal` gives (−3, 4), which puts the row at 1, its lower bound.
- Measured: both `expandBasis(none)` and `expandBasis(none, duals: [])` return `.fixed` for the logical of a row whose original `rl` is below its `ru`.

**What should hold:** the logical should be `.atLower` here. The `.relaxedRowSide` and `.forcingRow` arms already decide `.fixed` by `original.rl[row] == original.ru[row]`, and P6 should do the same.

**Consequence (read, not run):** the engines' hint path (`SimplexEngine+Driver.swift:20`, `nonbasicStatus`) turns `.fixed` into the nearest bound. So the answer is not wrong, but the returned basis carries a status the problem as given does not have.

**Test:** `findings/FreeSingletonRangeRowFindingTests.swift`, `aRangeRowRoundedToAnEquationIsNotFixedInTheExpandedBasis`. It is red on the code as it stands (2 issues, both forms give `.fixed`); the run is in `findings/F1-run.log`.

**On the earlier step:** PRE-11.1 accepting this row is right by its own header, which compares the working bounds. Only PRE-11.5's sentence and the status that follows from it are wrong.

## Gap G1: no test reaches the forcing exchange in the basis with duals

The step now writes the P6 duals before the walk in `expandedBasis`, and the forcing-row exchange reads them. The author's by-hand test only covers the path where a singleton row reads that dual.

- **Mutant M2** (`mutants/M2-forcing-reads-no-P6-dual.diff`): only `forcingDual` in `expandedBasis` sees the P6 rows set to 0. All of `PresolveTests` stays green: 184 tests (`mutants/M2-mutant-run.log`). The count of m basic columns survives the mutant, so `freeSingletonsComeBackBasic` cannot notice it.
- **Killing test:** `mutants/M2-forcing-reads-no-P6-dual.swift`, `theForcingExchangeReadsTheDualOfTheRemovedEquation`.
  - Model: `x + t = 4` and `x + w ≤ 0`, costs (0.5, 0, 1), x in [0, 2], w in [0, 3], t free.
  - Rules: `[.forcingRows, .freeColumnSingletons]`.
  - Expected: duals (1, −0.5) and basis `[.basic, .atLower, .basic, .fixed, .atUpper]`.
  - It passes on the code (`mutants/M2-code-run.log`, 185 tests green). Under the mutant it gets `[.atLower, .atLower, .basic, .fixed, .basic]`: x stays nonbasic with d_x = −0.5, which is not optimal, and the r1 logical is basic although its dual is −0.5.

## Confirmations

- **Mutant M1 (run):** removing the pre-walk call `writeFreeSingletonDuals` from `expandedBasis` is killed by the author's `aFreeSingletonIsBasicAndItsRowFixed` (`mutants/M1-mutant-run.log`, `mutants/M1-no-P6-duals-in-basis.diff`). The author's claim that this is caught was only reasoned; it is now run.
- **Two paths the author reasoned but did not test (run, `confirmations/paths-probe.log`):**
  - A fixed P5 slack in the same row taken before the singleton: `[.fixed, .basic, .fixed]`, which is m basic.
  - A singleton row on the singleton column that tightened nothing: m basic, with and without duals.
- **Tiny entry (run, `confirmations/FreeSingletonTinyEntryProbe.swift`):** with entries 1e-6, 1e-12, 1e-20 and 1e-300, P6 fires and the 1×1 expanded basis factors with `DenseLUBasis`. I checked only the 1×1 case.
- **Read, not run:**
  - The arm does not branch on duals or point, so all four forms give the same two statuses, as the comment says.
  - The removed row's logical is always still at its starting `.basic` when the arm runs, because no step undone before it can name an inactive row.
  - The duals in the basis expansion are written exactly as `expandDual` writes them (with `objective` true), which keeps the basis and the duals consistent for `singletonClaim` and `forcingDual`. That meets item 4 of the list "What a later rule must keep" in `notes.md`.
  - The row comes back with exactly one basic column, which meets item 5.
  - `reduceBasis` drops both statuses and its new doc comment is true.
- **Suite (run):** `PresolveTests` is green at 184 tests on the code as it stands.

## Not checked

- Factorization with a tiny entry inside a larger basis (m > 1), where the LU's relative pivot tolerance could matter.
- The `checked ≥ 100`, `singletons ≥ 1600` and `factored ≥ 40` margins of the row's test: I did not measure the actual numbers.
- How the interior-point engine, as opposed to the simplex, reads a `.fixed` logical on a range row.
- The Lean file: I did not compile it and did not read the cited theorems.
- Other forms of the rounding in F1, such as large magnitudes or several substitutions in a row.
