// What the ends a presolve computes are known to, and when it may answer "infeasible"
// (specification v0.2 §13.17 item 76; the findings its first repair left, 2026-12-23).
//
// "Infeasible" from a presolve is the answer: no engine looks at the problem again. It is
// said where two numbers contradict each other by more than the feasibility tolerance, and in
// most runs these are the model's own. Some rules put numbers of their own in their place: a
// row that is left with one column gives that column an end (rule 2), rule M1 takes one from
// what the other columns of a row leave, and a doubleton equation turns the ends of the
// column that leaves into ends of the one that stays. Such an end is a difference over an
// entry: it is known to what the difference is known to, over the magnitude of the entry
// (`E6_row`, `E6_end` in `verification/lean/DoubletonErrors.lean`). The next rule reads it and
// divides again, and two ends that cross by more than the tolerance can be one number
// (`E6_crossing`): in `aBoundHandedOnBehindASmallRatioDoesNotMakeAModelInfeasible` 4.6e-13 of
// one column were 1.9e-5 of the next, behind a ratio of 2.4e-8.
//
// Two things are done about it.
//
// **A row left with one column says no more than it knows.** Besides the rounding of the
// substitutions, which is accounted (`rlRounding`, `ruRounding`), there is what the model's
// numbers leave open. 159518.00002 is not a double; the one next to it less 159518 is
// 2.0000006770715e-5, right to seven digits, and over an entry of 1e-5 the rest is 6.8e-7 of
// the column. What is left of a cancellation is known to a few units in the last place of the
// largest term, as the empty-row check reads it (`cancellationRounding(of:terms:)`;
// `perturbed_products` in `verification/lean/EmptyRowCheck.lean`), unless the data are exact.
// Where that is more than `coarseEnd`, the row gives the end moved outward by it. (So does a
// doubleton equation for what was rounded in the end it hands on: `doubletonBounds(_:)`.)
//
// **A verdict that rests on rounded numbers is checked** (`Presolve.verdict`). The amounts
// multiply along a chain, and not every step carries them: a column that is fixed at such an
// end goes into every other row times its entry there. 0.3, left of 1000000.3 − 1000000, is
// known to 5e-10 and is handed on as it is; in a row with the entry 1e5 that is 5e-5. So no
// measure of one step is enough. Where a rule has computed an end in the run or a side of a
// row was rounded (`readsRoundedNumbers`), "infeasible" is the answer in three cases:
//
// 1. nothing was rounded after all: a problem in whole numbers over integer columns
//    (`isInWholeNumbers`);
// 2. the rows as given prove it: by propagation over the model's own numbers no point holds
//    every row to `CoreConstants.roundoff` of the magnitudes of its terms, 2.2e-12, and every
//    bound to as much of its own (`rowsAdmitNoPoint(stop:)`);
// 3. the passes come to a contradiction again without the rules that compute an end of a
//    column or fix a column at one, in a second run: rule 2, M1, P3, P4 and P8 off, and
//    doubleton equations between two integer columns alone, where a miss is 0 or at least 1
//    (`E5_integral`).
//
// Otherwise the run says nothing: the problem is handed on as it was given, the bounds of its
// integer columns rounded inward and nothing else, and the engine or the search answers it.
// (The problem the second run leaves is not handed on: rule 1 alone can leave a side that an
// engine judges as wrongly, of 159538.00004 with x_1 = 2 it leaves 20.00004000001354 for
// 1e-5·x_0.) A contradiction between the model's own numbers stands at once, as before, and
// one that is not theirs alone but more than their rounding stands as well: a model that no
// point holds exactly is still called infeasible where the rules find it out, though a point
// may miss it by less than the tolerance.
//
// What it costs: a propagation, a second run and the reductions, for a problem that was called
// infeasible and whose rows do not show it; none of the 188 MIPLIB instances and none of the
// netlib problems is one.
//
// HiGHS 1.16.1 does neither. It judges a singleton row's end as it is, by the 1e-7 of the
// column (`computeSingletonRowBounds`), and takes its presolve's word: for an LP
// (`Highs.cpp`, "Problem status detected on presolve") and for a MIP, unless a start
// solution it was given is feasible (`HighsMipSolver.cpp`). With presolve it calls
// 3 of the 6 planted models of item 76 infeasible, and the one with 159518.00002.

extension PresolveWorkspace {
    // MARK: - What an end is known to

    /// How much of a column the numbers behind an end may leave open before the end is moved
    /// outward by it: `CoreConstants.coarseEndFraction` of the feasibility tolerance, 1e-9 by
    /// default. A row left with one column hands an end known to less on as it was computed,
    /// bit for bit; a doubleton equation moves an end out for less as well, where that is more
    /// than a few of its last places (`doubletonBounds(_:)`); rule M1 reads the limit in the
    /// rows, over the largest entry of the column, and in mode `.boundsOnly` hands no continuous
    /// end on that is known to more (`tighten(row:column:coefficient:doubts:)`). In mode
    /// `.reduceMILP` the engine gets no end as it was computed that is known to more, read in the
    /// rows in the same way (`handedOnEnd(column:atUpper:)`).
    var coarseEnd: Double { CoreConstants.coarseEndFraction * feasibility }

    /// What the side `side` of row `row` is known to, for the end it gives a column whose
    /// entry is `coefficient`: the rounding that substitutions have left in it (`rlRounding`,
    /// `ruRounding`) and, where that is more than `coarseEnd` of the column, what the numbers
    /// of the model leave open in it (`cancellationRounding(row:side:)`). O(1).
    ///
    /// - Precondition: `coefficient` is not 0.
    func sideRounding(row: Int, side: RowSide, coefficient: Double) -> Double {
        let accounted = side == .lower ? rlRounding[row] : ruRounding[row]
        let open = cancellationRounding(row: row, side: side)
        return open > coarseEnd * Swift.abs(coefficient) ? accounted + open : accounted
    }

    /// What the numbers of the model leave open in the side `side` of row `row`, through what
    /// was moved into it (`shift(row:side:)`): 0 where nothing was, and for a side at its
    /// infinity. O(1).
    func cancellationRounding(row: Int, side: RowSide) -> Double {
        Self.cancellationRounding(of: side == .lower ? rl[row] : ru[row], terms: shift(row: row, side: side))
    }

    /// What `difference` is known to that is left of terms of the magnitude `terms`, each a
    /// number that was rounded to a double: `CompiledLP.roundingFloorUnits` units in the last
    /// place of `terms`, the rounding floor of §4.3. 0 where it is a whole multiple of
    /// `CoreConstants.exactDifferenceUnits` such units, as whole numbers and short binary
    /// fractions leave it. O(1).
    static func cancellationRounding(of difference: Double, terms: Double) -> Double {
        guard terms > 0, terms.isFinite, difference.isFinite else { return 0 }
        let unit = terms.ulp
        let units = difference / (CoreConstants.exactDifferenceUnits * unit)
        return units == units.rounded() ? 0 : CompiledLP.roundingFloorUnits * unit
    }

    /// The side `side` of row `row` as the reduced problem gets it. In mode `.reduceMILP` it is the
    /// working side moved outward by the rounding that substitutions have left in it
    /// (`rlRounding`, `ruRounding`), where that is more than `coarseEnd`; the working side itself
    /// everywhere else, bit for bit. O(1).
    ///
    /// A row of the model is held to its tolerance beside terms of its own size. Once the large
    /// terms have moved into the side, what is left is held to the same tolerance and knows
    /// nothing of them: two sides that a column of 2.5e9 had moved into were left at
    /// 14.780000686645508 and −12.219999313354492 for the 14.78 and −12.22 of the model, each off
    /// by seven tolerances and towards the inside, and an engine that holds them to 1e-7 called
    /// a model infeasible that has a point (seed 895 of the family in `ReviewMPR03GroupTests`;
    /// specification §13.17 item 89). The rounding is accounted, and the exact side is within it: moved
    /// outward by as much, the row keeps every point it has in exact numbers, and lets in no point
    /// that misses it by more than twice the rounding.
    /// Refusing the substitution where the rounding is more than the row is held to
    /// afterwards was measured beside it, on 40,800 models of that family: the same answers, and
    /// 138 of 29,077 substitutions lost, 7 in 100 of those behind large sides.
    ///
    /// The passes work with the side as it stands: they know its rounding and read it where they
    /// divide or judge.
    func handedOnSide(row: Int, side: RowSide) -> Double {
        let bound = side == .lower ? rl[row] : ru[row]
        guard tightensWhereItRemoves, bound.isFinite else { return bound }
        let rounding = side == .lower ? rlRounding[row] : ruRounding[row]
        guard rounding > coarseEnd, rounding.isFinite else { return bound }
        return side == .lower ? (bound - rounding).nextDown : (bound + rounding).nextUp
    }

    /// Whether rounding explains that row `row` of one active column, whose entry is
    /// `coefficient`, asks for a value above the column's upper end `end` (`above`) or below its
    /// lower one: with the column at that end the row misses its side by no more than what
    /// substitutions have rounded in the side and what the numbers of the model leave open in it
    /// (`cancellationRounding(row:side:)`). O(1).
    func roundingReaches(_ end: Double, row: Int, coefficient a: Double, above: Bool) -> Bool {
        let side: RowSide = (a > 0) == above ? .lower : .upper
        let bound = side == .lower ? rl[row] : ru[row]
        guard end.isFinite, bound.isFinite else { return false }
        let known = (side == .lower ? rlRounding[row] : ruRounding[row]) + cancellationRounding(row: row, side: side)
        return bound.addingProduct(-a, end).magnitude <= known
    }

    // MARK: - What proves that there is no point

    /// Whether what this run says of the problem can rest on numbers that are not the
    /// model's: a rule has computed an end of a column (`handsOnComputedEnds`), or what was
    /// moved into a side of a row was rounded there or left it open. O(rows).
    var readsRoundedNumbers: Bool {
        handsOnComputedEnds
            || (0..<lp.m).contains { row in
                rlRounding[row] > 0 || ruRounding[row] > 0 || cancellationRounding(row: row, side: .lower) > 0
                    || cancellationRounding(row: row, side: .upper) > 0
            }
    }

    /// Whether no end of this run was rounded: every column is an integer one, every number of
    /// the problem is whole (and a double holds it and its neighbours), and no substitution
    /// has rounded a side. The ends the rules compute are whole numbers then, and none is
    /// further in than the rows say: what a snap adds to a quotient before it is rounded
    /// moves the end outward or not at all. O(stored entries).
    var isInWholeNumbers: Bool {
        func whole(_ values: [Double]) -> Bool {
            values.allSatisfy { !$0.isFinite || $0 == $0.rounded() && Swift.abs($0) <= 0x1p53 }
        }
        return isInteger.allSatisfy { $0 } && whole(lp.a.values)
            && whole(lp.xl) && whole(lp.xu) && whole(lp.rl) && whole(lp.ru)
            && rlRounding.allSatisfy { $0 == 0 } && ruRounding.allSatisfy { $0 == 0 }
    }

    /// Whether the rows and bounds of the problem as given contradict each other by more than
    /// rounding: propagation finds no point that holds every row to `CoreConstants.roundoff`
    /// of the magnitudes of its terms and every bound to as much of its own, which is what
    /// `LinearPropagator` promises at a feasibility tolerance of 0. Nothing of this run is
    /// read. `false` also where the work limit of M1's reading `.row` ends it. `nil` when
    /// `stop` said yes: it is asked before each slice of about two sweeps over the stored
    /// entries.
    func rowsAdmitNoPoint(stop: () -> Bool) -> Bool? {
        var exact = tolerances
        exact.primalFeasibility = 0
        var propagator = LinearPropagator(lp, tolerances: exact)
        let slice = 2 * lp.a.values.count + Self.rowsReadingWorkFloor
        let limit = Self.rowsReadingWorkPerEntry * lp.a.values.count + Self.rowsReadingWorkFloor
        while propagator.work < limit {
            if stop() { return nil }
            switch propagator.propagate(workLimit: slice) {
            case .infeasible: return true
            case .consistent: return false
            case .limit: continue
            }
        }
        return false
    }
}

extension Presolve {
    /// The answer of `run` where the passes over `workspace` ended infeasible for `reason`:
    /// that, where no rounded number stands behind it or in one of the three cases the header
    /// of this file gives; otherwise a run without rules, which leaves the problem as it was
    /// given but for the bounds of integer columns that are not whole. `nil` when `stop` said
    /// yes. `mode` and `options` are those of the run.
    static func verdict(
        _ reason: String, of workspace: PresolveWorkspace, mode: Mode, options: Options, stop: () -> Bool
    ) -> Presolve? {
        let lp = workspace.lp
        guard workspace.readsRoundedNumbers, !workspace.isInWholeNumbers else { return infeasible(lp, reason, mode: mode) }
        guard let proved = workspace.rowsAdmitNoPoint(stop: stop) else { return nil }
        if proved { return infeasible(lp, reason, mode: mode) }
        var without = options
        without.rules.subtract([.singletonRows, .boundTightening, .forcingRows, .dominatedColumns, .duplicateColumns])
        var second = PresolveWorkspace(lp, tolerances: workspace.tolerances, mode: mode, options: without)
        second.wholePairsOnly = true
        // Free columns only, as in the second run of `run`: there is no promise to keep.
        second.takesImpliedFree = false
        switch second.runPasses(stop: stop) {
        case .stopped?: return nil
        case .infeasible?: return infeasible(lp, reason, mode: mode)
        case nil: break
        }
        if stop() { return nil }
        without.rules = options.rules.intersection(.integerRounding)
        return run(lp, tolerances: workspace.tolerances, mode: mode, options: without, stop: stop)
    }
}
