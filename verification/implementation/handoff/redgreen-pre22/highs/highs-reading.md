# HiGHS v1.16.1 (the installed binary's tag), highs/presolve/HPresolve.cpp: what it does for the three rules of PRE-22

Read by the session on 2026-12-20, before the authors' briefs. Lines are of that file.

## Integer bounds are rounded once, at the start of presolve (lines 3955-3968)
```
  // for trivial bound violations. Only called in HPresolve::presolve,
  // and before the call to HPresolveInitialSweep::run and
  // HPresolve::initialRowAndColPresolve
  const bool is_mip = mipsolver != nullptr;
  assert(!is_mip || model->integrality_.size());
  for (HighsInt iCol = 0; iCol < model->num_col_; iCol++) {
    if (is_mip && model->integrality_[iCol] != HighsVarType::kContinuous) {
      // Perform integer rounding of bounds on integer variables
      model->col_lower_[iCol] =
          std::ceil(model->col_lower_[iCol] - primal_feastol);
      model->col_upper_[iCol] =
          std::floor(model->col_upper_[iCol] + primal_feastol);
    }
    // Check for trivial primal infeasibility
```

## Forcing rows (checkForcingRow, lines 3494-3549): |row side - implied bound| <= max(feastol/dynamism, epsilon); every column fixed at its bound, integer or not; the row removed
```

  auto checkForcingRow = [&](HighsInt row, HighsInt direction, double rowSide,
                             double impliedRowBound,
                             const HighsCDouble& dynamism,
                             HighsPostsolveStack::RowType rowType) {
    // 1. direction =  1 (>=): forcing row if upper bound on constraint activity
    //                         is equal to row's lower bound
    // 2. direction = -1 (<=): forcing row if lower bound on constraint activity
    //                         is equal to row's upper bound
    // scale tolerance using dynamism (ratio between absolute largest and
    // smallest coefficients)
    if (direction * rowSide == -kHighsInf ||
        direction * impliedRowBound == kHighsInf ||
        abs(static_cast<HighsCDouble>(rowSide) -
            static_cast<HighsCDouble>(impliedRowBound)) >
            std::max(static_cast<double>(primal_feastol / dynamism),
                     std::numeric_limits<double>::epsilon()))
      return Result::kOk;

    // get stored row
    auto rowVector = getStoredRow();

    HighsInt nfixings = 0;
    for (const HighsSliceNonzero& nonzero : rowVector) {
      if (direction * nonzero.value() > 0) {
        if (model->col_upper_[nonzero.index()] <= implColUpper[nonzero.index()])
          ++nfixings;
      } else {
        if (model->col_lower_[nonzero.index()] >= implColLower[nonzero.index()])
          ++nfixings;
      }
    }

    if (nfixings != rowsize[row]) return Result::kOk;

    if (logging_on) analysis_.startPresolveRuleLog(kPresolveRuleForcingRow);
    postsolve_stack.forcingRow(row, rowVector, rowSide, rowType);
    // already mark the row as deleted, since otherwise it would be
    // registered as changed/singleton in the process of fixing and
    // removing the contained columns
    markRowDeleted(row);
    for (const HighsSliceNonzero& nonzero : rowVector) {
      if (direction * nonzero.value() > 0) {
        // the upper bound of the column is as tight as the implied upper
        // bound or comes from this row, which means it is not used in the
        // rows implied bounds. Therefore we can fix the variable at its
        // upper bound.
        HPRESOLVE_CHECKED_CALL(fixColToUpper(postsolve_stack, nonzero.index()));
      } else {
        HPRESOLVE_CHECKED_CALL(fixColToLower(postsolve_stack, nonzero.index()));
      }
    }
    // now the row might be empty, but not necessarily because the implied
    // column bounds might be implied by other rows in which case we
    // cannot fix the column
    postsolve_stack.redundantRow(row);
```

## Dominated columns (lines 3755-3812): by the bounds of the column's dual; an infinite bound is dual infeasible
```
  assert(allow_rule_[kPresolveRuleDominatedCol]);
  assert(!colDeleted[col]);
  // handleSingletonRows is true by default, but set false when
  // calling detectDominatedCol in HPresolve::singletonCol
  //
  // get bounds on column dual
  double colDualUpper =
      -impliedDualRowBounds.getSumLower(col, -model->col_cost_[col]);
  double colDualLower =
      -impliedDualRowBounds.getSumUpper(col, -model->col_cost_[col]);

  // compute dynamism
  HighsCDouble dynamism = computeDynamism(getColumnVector(col));

  const bool logging_on = analysis_.logging_on_;

  auto dominatedCol = [&](HighsInt col, double dualBound, double bound,
                          HighsInt direction) {
    // column is (strongly) dominated if the bounds on the column dual satisfy:
    // 1. lower bound >  dual feasibility tolerance (direction =  1) or
    // 2. upper bound < -dual feasibility tolerance (direction = -1).
    if (direction * dualBound <= options->dual_feasibility_tolerance)
      return Result::kOk;
    // cannot fix to +-infinity -> infeasible
    if (direction * bound == -kHighsInf) return Result::kDualInfeasible;
    if (logging_on) analysis_.startPresolveRuleLog(kPresolveRuleDominatedCol);
    // fix variable
    if (direction > 0)
      HPRESOLVE_CHECKED_CALL(fixColToLower(postsolve_stack, col));
    else
      HPRESOLVE_CHECKED_CALL(fixColToUpper(postsolve_stack, col));
    analysis_.logging_on_ = logging_on;
    if (logging_on) analysis_.stopPresolveRuleLog(kPresolveRuleDominatedCol);
    // handle row singletons (if requested)
    if (handleSingletonRows)
      HPRESOLVE_CHECKED_CALL(removeRowSingletons(postsolve_stack));
    return checkLimits(postsolve_stack);
  };

  auto weaklyDominatedCol = [&](HighsInt col, double dualBound, double bound,
                                double otherBound, const HighsCDouble& dynamism,
                                HighsInt direction) {
    // column is weakly dominated if the bounds on the column dual satisfy:
    // 1. lower bound >= -dual feasibility tolerance (direction =  1) or
    // 2. upper bound <=  dual feasibility tolerance (direction = -1).
    if (direction * dualBound < -options->dual_feasibility_tolerance)
      return Result::kOk;
    if (direction * bound != -kHighsInf) {
      if (logging_on)
        analysis_.startPresolveRuleLog(kPresolveRuleWeaklyDominatedCol);
      // fix variable
      if (direction > 0)
        HPRESOLVE_CHECKED_CALL(fixColToLower(postsolve_stack, col));
      else
        HPRESOLVE_CHECKED_CALL(fixColToUpper(postsolve_stack, col));
      analysis_.logging_on_ = logging_on;
      if (logging_on)
        analysis_.stopPresolveRuleLog(kPresolveRuleWeaklyDominatedCol);
```

## Runs (highs --presolve on|off), models beside this file
```
dominated-fractional presolve=on: Presolve reductions: rows 0(-1); columns 0(-2); nonzeros 0(-2) - Reduced to empty;  Primal bound      1;
dominated-fractional presolve=off:   Primal bound      1;
forcing-fractional presolve=on:   Primal bound      inf;
forcing-fractional presolve=off:   Primal bound      inf;
forcing-whole presolve=on: Presolve reductions: rows 0(-2); columns 0(-3); nonzeros 0(-5) - Reduced to empty;  Primal bound      0;
forcing-whole presolve=off:   Primal bound      0;
```

dominated-fractional: an integer x in [0.5, 3] with cost 1 and no row that holds it down: 1 (the bound is rounded up first, then taken). forcing-fractional: an integer x in [0, 2.5], y in [0, 1], x + y >= 3.5: no integer point. forcing-whole: x + y + z <= 0 over [0,3]x[0,1]x[0,4]: every column at 0.
