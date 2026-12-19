# PRE-14.2 — the author's report of the step (its own word; 5 min 18 s by its clock)

Built:
- Constants `duplicateRowResidualUnits = 4.0` and `duplicateRowSmallestEntry = 0x1p-969`,
  each with a `/// Protects:` line.
- `tighten(row:side:to:rounding:)` in `PresolveWorkspace.swift`; the call in `runPasses`
  after P1's test and before P2/P3, gated on `.duplicateRows`.
- `activeEntries(row:)`, `mergeResiduals(kept:removed:ratio:)`,
  `mergedEndRounding(bound:ratio:record:moved:)`, `duplicateRows() -> String?` in
  `PresolveRules+DuplicateRows.swift`.
- Step case `.duplicateRow(kept:removed:ratio:lowerFromRemoved:upperFromRemoved:)`; cases
  in `Statistics.count`, `undoRowDefinedColumns`, `expandDual`, `expandedBasis`,
  `reduceBasis`, `impliedFreePromisesHold()` (in `PresolveRules+FreeColumnSingletons.swift`,
  an exhaustive switch). In this step the postsolve cases had the "otherwise" branch only
  (dual 0, logical basic).
- `.all` unchanged; mode `.full` only.

Tests, all passed:
- `duplicateRowsWithDisjointRangesAreInfeasible`: `x+y ≤ 4` with `2x+2y ≥ 10` is
  infeasible under all three rule sets, the reason names c1 and c2; default rules not
  infeasible, 0 firings; `.boundsOnly` identity. The two equalities merge to [0.1, 0.1]
  with the rounding number between 2⁻⁵⁶ and 2⁻⁵⁵. λ = 3 gives [fl(1/3), 10] with a
  rounding number above 0 and at most half a unit; λ = 2 gives [2, 10] with rounding 0.
- `plantedDuplicateRowsAreMerged`: for P7 alone, v0.1+P7 and all+P7 alike: 600 planted,
  600 removed by a merge, 0 by another rule; 601 merges in all, 16 with an end from the
  removed row. Default rules: 0 merges.
- `aNearMultipleIsMergedOnlyInsideItsBox`: rows (1, 1) and (1, 1+9e-11): on [0, 2000]²
  both stay (E about 1.8e-7), on [0, 1000]² merged (E about 9e-8).
- `aNearMultipleWithAGapIsNotCalledInfeasible`: gap 1.0005e-4 against tolerance 1e-4: the
  near pair is left alone (not merged, not infeasible), the exact pair is infeasible.

Rule broken: an existing test helper was edited. `attainingColumn(ofStep:in:lp:duals:)`
in `PresolveTests.swift` switches exhaustively over `Presolve.Step`; the new case stopped
the test target compiling; `case .duplicateRow: break` was added with a comment. No test
function and no existing assertion changed.

Decisions the brief did not take: a pair of which either row has its own ends crossed is
left alone; a pair in which an end the kept row would take is not finite (quotient
overflow) is left alone; the verdict is given only for pairs that pass the merge test and
only when E is finite (a rounded multiple with a residual on a column without a finite
bound never gets an infeasible verdict, however large the gap); `tighten` adds to the
side's existing rounding number; the rounding amount of a merged end is the fused
remainder of the quotient over |λ|, plus the removed row's record over |λ|, plus what was
moved, each rounded up; the reason text avoids P1's "cannot hold" wording and names both
rows.

Found and not repaired: the verdict tolerance `rowMagnitudeTolerance(kept)` does not read
the removed row's own magnitude, `rowShift` or rounding records; what the removed row's
substituted columns moved into its end does not follow the end into the kept row; P1's
reason text ("what was moved") is no longer true for a merged row whose end is the
removed row's; with the rule on the detection runs once per pass, cost not measured; the
doc of `Mode.boundsOnly` does not name duplicate rows; `mergedEndRounding` is exact only
where the fused remainder is, and E is plain double arithmetic.

Not checked: any suite beyond `PresolveTests` and the red-on-purpose ones; an engine on a
problem reduced with the rule; interaction with other rules on a merged row beyond the
100 instances; overflow, underflow, NaN inputs; which seed holds the 601st merge.
