# What HiGHS does where CUT-21 had to choose

2026-12-18. Read by one web-fetch agent (two turns, 42,735 tokens and 0.9 minutes for the first;
the second corrected the first on point B after I asked for the signature of `getBestVub`) from
the `master` branch of the public repository, `highs/mip/`: `HighsPathSeparator.cpp`,
`HighsTransformedLp.cpp`, `HighsTransformedLp.h`, `HighsLpAggregator.cpp`, `HighsImplications.h`,
`HighsImplications.cpp`. The lines in code font are the agent's quotations; I did not read the
files myself, and the defaults of `feastol` (1e-6), `epsilon` and `small_matrix_value` (1e-9) are
not in these files.

| Point | HiGHS (`HighsPathSeparator::separateLpSolution` unless said) | Built in CUT-21 |
|---|---|---|
| A. Start rows | Every usable row, in index order. An equality is always usable; another row when one slack is within `feastol`, absolute: `if (lowerslack > mip.mipdata_->feastol && upperslack > mip.mipdata_->feastol) rowtype[i] = RowType::kUnusuable;`. No test and no order by fractionality. | Tight within `1e-6·max(1, abs(rhs))` (the row's letter), and an integer column more than 1e-6 from an integer; most fractional first. |
| B. The column | The continuous column with the largest `boundDistance(col)`, strict comparison (ties to the earlier one). A distance within `feastol` is set to 0 and the column skipped. **The distance is measured from the variable bound where one was chosen**: `bestVub[col] = implications.getBestVub(col, lpSolution, bestub, globaldom_);` takes `double& bestUb` and assigns `bestUb = vubval;` (the variable bound at the LP solution), then `ubDist[col] = bestub - lpSolution.col_value[col];`; `simpleUbDist` is kept apart and not used for `boundDist`. When the chosen column has no usable row, the best column of the other direction is tried once, then the path ends: `if (bestInArcCol == -1) break; else if (!findRow(bestInArcCol, ...)) break;`. | Simple bounds only (a column on its variable upper bound is named: review 21.2, finding 1, open). The next-farthest column is not tried. |
| C. The row | A usable row of the column whose sign cancels; an equality is in both lists, whatever its slack. The choice is random: `HighsInt arcRow = randgen.integer(colArcs[bestArcCol].first, colArcs[bestArcCol].second);`, then a scan forward. A row is used once a path (`isRowInCurrentPath(r)`). | The side that cancels must be tight, an equality's too (review 21.3, finding 1, open); fewest entries first, ties to the lower row (the row's letter); once a path. |
| D. The multiplier | `double w = -val / arcRows[arcRow].second;`, and a row is skipped unless `feastol ≤ abs(w) ≤ 1/feastol`: `const double maxWeight = 1. / mip.mipdata_->feastol; const double minWeight = mip.mipdata_->feastol;` | No limit on the multiplier (review 21.3, finding 3, open). Rounded to the side a bound of the column pays for. |
| E. Length | `constexpr HighsInt maxPathLen = 6;` with the start row counted: five rows added. No limit on the aggregate's length. | `maxAggregation` = 4 rows added (§6.10). |
| F. Tiny coefficients | `HighsLpAggregator::getCurrentAggregation` drops a column's value below `small_matrix_value` (`termIsZero`), with no compensation there; `HighsTransformedLp::untransform` moves a continuous value within `feastol` into the right-hand side by the column's bound and gives up where that bound is infinite. | A coefficient that is a rounding residue stays as an exact double and can be named as the next column (review 21.5, finding 1, open). |
