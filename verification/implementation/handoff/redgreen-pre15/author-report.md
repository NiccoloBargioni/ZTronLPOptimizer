# Group PRE-15, steps 1 to 4: the author's report (Fable 5.2, high effort, 2026-12-14)

Saved by the session from the agent's final message (a sub-agent cannot write a report
file). Cost by the harness: 240,744 tokens, 31 tool calls, 14.9 minutes. Brief:
`author-brief.md`. Kits: `kits/` (copied from the scratchpad).

All four steps built, green and snapped inside the budget. `swift test --filter
ZTronLPCoreTests.PresolveTests` ends at 236 tests passed (226 before), no compiler warning;
the lint count of "raw tolerance literal" is 0 before and 0 after. No other suite was run.

Changed against the base copy: `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift`
(new, 472 lines); `Sources/ZTronLPCore/Constants.swift` (one constant added);
`Sources/ZTronLPCore/Model/PresolveWorkspace.swift` (the call in `runPasses()` and one line
of its doc comment); `Tests/ZTronLPCoreTests/PresolveTests.swift` (additions at the end only).

| Step | Start to kit (CET) | Minutes | Builds |
|---|---|---|---|
| PRE-15.1 | 02:15:45 to 02:18:17 | 2.5 | 1 (91 s) |
| PRE-15.2 | 02:18:17 to 02:19:40 | 1.4 | 1 (28 s) |
| PRE-15.3 | 02:19:40 to 02:22:05 | 2.4 | 2 (29 s, 19 s) |
| PRE-15.4 | 02:22:05 to 02:26:26 | 4.4 | 1 (30 s) |

## Per step

**PRE-15.1** — `normalizedColumn(column:)`, `columnKey(column:) -> UInt64?`,
`columnsAreProportional(_:_:)`, plus the file header. They reuse `Self.normalized`,
`Self.key(of:)` and `Self.ratio(from:to:)`. A continuous column without an active entry
gets the key of the empty list. Test `proportionalColumnsShareAKey`: pass. Columns of five
entries in seven rows: the base and its multiples by 2 and −7 share one key; the ratios 2,
−7, −3.5 and 1 come back with distance 0.0 from the factor, both ways round. The integer
column (3 times the base) has no key and is proportional to nothing in either place,
itself included; the same column as continuous has the shared key and ratio 3. Also
asserted: an entry in a removed row is no entry, a stored zero is no entry, a column
without an active entry is proportional to nothing, `columnActive` is not read. No
key-missed pair was met.

**PRE-15.2** — `duplicateColumnPairs()`, built as `duplicateRowPairs()` word for word; the
doc comment gives the cost and the worst case; no cap. Test
`everyPlantedDuplicateColumnIsFound`: pass. 600 of 600 planted duplicates are paired with
their source (323 proportional, 277 dominated; the list was never shorter than the six
asked for). Worst distance of the ratio from the planted factor: 1.48e-16. 247 pairs among
columns that were not planted (counted and printed, not judged). Per instance: `removed`
ascending, `kept < removed`, no column twice, same list on a second call. By hand on the
step 1 columns: the pair lists with a row removed and with column 0 deactivated; of A, B, C
(not transitive) only B is paired with A.

**PRE-15.3** — `enum DuplicateColumnClass`, `static let duplicateCostTolerance`,
`classify(pair:)`, and `CoreConstants.duplicateColumnCostTolerance` (1e-10). No quotient is
formed. `duplicatePairsAreClassified`: pass (eleven hand-built pairs: the four of the row,
the other two answers for λ < 0, negative costs, costs of 0).
`theCostToleranceOfDuplicateColumnsIsHeldFromBothSides`: pass (gaps of 5e-11 proportional,
2e-10 dominated, above and below `λ·c_j`, for λ = 2 and λ = −2).
`theClassOfAPairReadsTheWorkingCostsAndRefusesWhatIsNotFinite`: pass.
`forANegativeRatioTheCheaperColumnDependsOnWhichIsKept`: pass. The second build removed a
compiler warning in the author's own test, before the kit.

**PRE-15.4** — `activeEntries(column:)`, `dominationResiduals(kept:removed:ratio:)`,
`duplicateColumns() -> String?`, the header's section on the domination, and the call after
`emptyColumns()` in `runPasses()`. The order inside the rule: both columns active, class
`.dominated`, `normalizeBounds` on both, the four cases, finite bound, residual test, then
P4's fixing recorded under `.duplicateColumns`.
- `plantedDominatedDuplicatesAreFixed`: pass, under P8 alone and under v0.1 with P8. All
  277 planted dominated copies have one step `.dominatedColumn(column: k, value: 0,
  atUpper: false)` and `removedValue == 0`. 209 exact multiples, 68 rounded multiples
  (worst residual 2.14 rounding units of its entry), 0 through the range test (asserted).
  With P8 alone: no proportional copy and no source is removed, firings equal steps equal
  removed columns, no row goes.
- `eachDominationCaseFixesTheRightColumnAtTheRightBound`: pass. The four table rows: the
  step's column, value and `atUpper`, the objective constants 3, 3, 14 and −63, the reduced
  row bounds, the staying column's bounds, `expandPrimal`. The rule does not fire under
  v0.1, under the default rules, or in `.boundsOnly`.
- `aPairThatImprovesForeverIsLeftAlone`: pass. Two pairs: both columns stay, no step, no
  firing, `unboundedColumn` is `nil`.
- `aNearMultipleColumnIsFixedOnlyInsideItsRange`: pass. Residual 9e-11 within 1e-16,
  removal tolerance 1e-7, not a rounded multiple. With x_k in [0, 1e6] both columns stay;
  with x_k in [0, 100] x_k is fixed at 0. The whole problem of part 3 is not answered
  infeasible under either rule set and keeps both columns.

## Decisions the brief did not take

1. `duplicateColumnInstance` asks for six columns.
2. `classify` also returns `nil` for a ratio that is 0 or not finite.
3. `normalizeBounds` runs only for pairs classified `.dominated`, kept column first. A
   proportional pair's bounds are not judged by this rule. A dominated pair that is then
   left alone has still had its bounds normalized, and `changed` is set if they moved.
4. `duplicateColumnPairs()` also skips columns that fail `canPair`, as the rows' function
   does; this changes no pair.
5. "No bound" is exact infinity; a bound of 1e30 is a bound.
6. `dominationResiduals` returns the rows with a non-zero residual, so the rule asks
   `removalTolerance` only for those and the test can count exact, rounded and range.
7. The planted test of step 2 asserts "paired with its source" strictly.
8. Three tests added in step 3 beyond the row's one.
9. In `aNearMultipleColumnIsFixedOnlyInsideItsRange` the range part uses row 2 as `≥ 1`, so
   the [0, 100] problem is feasible; the `≥ 1 + 5e-5` problem is the second part.

## Found and not repaired (only the first was run; the rest are read)

1. 247 pairs among base columns on the 100 instances; not looked at, not counted how many
   P8 fixes.
2. For λ < 0 the table takes one of the two sound fixings. Columns (1, 3) and −2·(1, 3),
   c = (3, −5), x_j in (−∞, 10], x_k in [0, 5]: k is called the cheaper and has a lower
   bound, so the pair is left; read the other way round x_k could be fixed at 0. A missed
   reduction.
3. A product `λ·c_j` below the normal range can be called proportional while far off
   (exact product 1.4 times the smallest double, c_k the smallest double: 29 % apart).
   The wrong column is never named. Matters only to PRE-16's merge, at costs near 5e-324.
4. The header cites `forever_aplus` and `forever_b` for "improves forever"; the Lean file
   has no `forever_` theorem for λ < 0 (only `exchange` covers that direction).
5. Doc comments outside the allowed edits do not name P8: `record`'s lists the rules up to
   `.duplicateRows`; `Options.Rules.duplicateColumns` still reads "Parallel columns
   (reserved)".
6. §7.4 says P8 runs at most twice per solve; as built it runs once per pass with the rule
   on, with no cap (PRE-17.2's).
7. Cost of the range test: one `removalTolerance(row:)`, O(row length), per row with a
   residual, per near-multiple pair.
8. The "same active rows when read again" guard cannot fire inside one call as built.
9. The first build took 91 s (a new file in `ZTronLPCore` rebuilds its dependents).

## Not checked

Any suite other than `ZTronLPCoreTests.PresolveTests`; the postsolve of the steps recorded
under P8 (PRE-15.5); `.all.union(.duplicateColumns)` and any engine solve through the rule;
the pinned key-missed pair as columns; branches no test judges: the `/|λ|` of the range
test when the fixed column is j, a rounded multiple fixed at a non-zero value over an
infinite range, the reason path of `normalizeBounds` on a pair's column and its `changed`,
the 2⁻⁹⁶⁹ entry guard, a pair skipped because an earlier pair of the same call fixed its
kept column; negative ratios in the planted family (its factors are 2, 0.5 and 3); the
running time of the rule.
