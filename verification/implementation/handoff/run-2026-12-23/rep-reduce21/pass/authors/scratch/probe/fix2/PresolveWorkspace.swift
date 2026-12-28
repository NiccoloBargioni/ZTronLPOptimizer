// The working state of the presolve (specification v0.2 §7.1).
//
// `Presolve.run` is a driver over this workspace: the rules read and change the working
// bounds, row bounds and costs, the active flags and the counts, and record a step for
// everything a postsolve has to undo. The compiled matrix itself is never changed. A rule
// that changes a coefficient (doubleton equations, §7.8) writes the column into an overlay
// (`columnOverlay`, MPR-03.1), which every reader of a column consults before the compiled
// column (`entries(ofColumn:)`). While the overlay is empty, which is every run without such
// a rule, the reduced problem is assembled by filtering the entries of the original matrix.

/// The state the presolve rules work on. A struct of arrays: `Sendable` by construction.
struct PresolveWorkspace: Sendable {
    /// The problem as given; its matrix and its transpose are read, never written.
    let lp: CompiledLP
    /// The tolerances of the run, whole: what M1 gives the propagator in the reading
    /// `.row` (`Presolve.Options.boundTighteningTolerance`).
    let tolerances: Tolerances
    /// How M1 reads the tolerance (`Presolve.Options.boundTighteningTolerance`).
    let boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance
    /// `Tolerances.primalFeasibility` of the run.
    let feasibility: Double
    /// `Tolerances.dualFeasibility` of the run. Read by one rule, P8, for the costs of a
    /// pair it merges (`mergeCostsTest(kept:removed:ratio:)`), and handed to the postsolve
    /// for the duals of doubleton equations (`Presolve.settleDoubletonDual`).
    let dualFeasibility: Double
    /// `Tolerances.integrality` of the run.
    let integrality: Double
    /// True in the modes that remove, `.full` and `.reduceMILP`: rows and columns may be
    /// removed, and steps are recorded. Otherwise (mode `.boundsOnly`) only bounds change.
    /// Where a comment of the presolve says "mode `.full`" of the form of a rule that
    /// removes, it says this flag: mode `.reduceMILP` runs the same form (MPR-01.1).
    let removing: Bool
    /// True in mode `.reduceMILP` alone: rule M1 is in the pass (§7.7, MPR-01.3). Mode
    /// `.full` removes as well and keeps M1 out: it owes rows, duals and bases a postsolve,
    /// and a tightened bound has no step there.
    let tightensWhereItRemoves: Bool
    /// Per original column: whether it is an integer column.
    let isInteger: [Bool]
    /// The rules that may fire (`Presolve.Options.rules`).
    let rules: Presolve.Options.Rules
    /// The pass limit (`Presolve.Options.maxPasses`).
    let maxPasses: Int
    /// When rule P6 writes a cost it computed as 0 (`Presolve.Options.zeroCost`).
    let zeroCost: Presolve.Options.ZeroCost
    /// What rule P8 does with a near multiple (`Presolve.Options.nearDuplicateColumns`).
    let nearDuplicateColumns: Presolve.Options.NearDuplicateColumns
    /// Whether rule P6 takes a column with bounds that its row implies (PRE-12.3). `false` in
    /// the second run of `Presolve.run`, after a first run whose implied free removals did
    /// not keep their promise (`impliedFreePromisesHold()`): the rule is then the one of
    /// PRE-11, free columns only. The same where a row that left because the bounds of its
    /// columns implied it no longer holds where such a column comes back.
    var takesImpliedFree = true
    /// One side of a row that rule P2 set to its infinity in this run, with the bound the side
    /// had.
    struct FreedSide: Sendable, Equatable {
        let row: Int
        let side: RowSide
        let bound: Double
        /// The row as it was then, where a doubleton equation had rewritten it; `nil` for the
        /// compiled row.
        var entries: Presolve.StepRow? = nil
    }
    /// Every side rule P2 set to its infinity in this run, in the order it did. In mode
    /// `.boundsOnly` (`redundantRowsAsBounds()`) `Presolve.run` judges them again over the
    /// final working bounds (`rowsWithAFreedSideThatNoLongerHolds()`). Where rows are removed
    /// (`redundantRows()`) there is one for each step `.relaxedRowSide`, in the order of the
    /// steps, and `impliedFreePromisesHold()` reads it where a column of the row can come back
    /// outside its bounds.
    var freedSides: [FreedSide] = []
    /// For a row that rule P7 merged others into: the largest factor, above 1, by which one of
    /// them is larger than this row, with the rows that had been merged into those. What this
    /// row is missed by, that row is missed by as many times more, and nothing reads it again
    /// (`copy_holds` in `verification/lean/RemovedRows.lean`). Rule P7 writes it,
    /// `removalTolerance(row:)` and the check at the end of a run read it.
    var largestMultiple: [Int: Double] = [:]
    /// Rows that `redundantRowsAsBounds()` leaves alone, whatever their activity says: in
    /// the second run of `Presolve.run`, the rows of which the first run freed a side that
    /// its final bounds no longer imply. Empty in a first run.
    var rowsKeptFromFreeing: Set<Int> = []
    /// Whether a rule has computed an end of a column in this run from more than one number:
    /// set by rule M1, by probing, by a doubleton equation with a continuous column, and by
    /// rule P8 where the merged end was rounded. What the run says of the problem is then not
    /// what the model's numbers say (`Presolve.verdict`), and in mode `.reduceMILP` with M1 a
    /// row left with one column may be handing such an end back (`singletonRows()`).
    /// Set also by rule P3 in mode `.full` where it takes a row with slack: the columns are then
    /// fixed at ends that the model's numbers put a little further out (`forcingRows()`).
    var handsOnComputedEnds = false
    /// Whether a doubleton equation is taken only between two integer columns, where the ends
    /// it hands on are whole numbers: `true` in the run `Presolve.verdict` makes.
    var wholePairsOnly = false
    /// Whether `redundantRowsAsBounds()` frees anything. `false` in the third run of
    /// `Presolve.run` alone, after a second run that again freed a side its final bounds do
    /// not imply: that run frees no row and has nothing to judge.
    var freesRedundantRows = true

    /// Working column bounds, indexed by original column. Read by everyone; written by
    /// `setBounds(column:lower:upper:)` alone, which keeps `activity` current with them.
    private(set) var xl: [Double]
    private(set) var xu: [Double]
    /// Per column, for `xl` and for `xu`: how far the working bound may lie from the one that
    /// the numbers of the model give, where rule M1 computed it
    /// (`tighten(row:column:coefficient:doubts:)`). Nothing is noted against the model's own
    /// bounds and the bounds of an integer column. Both arrays are empty while there is
    /// nothing to note at all. M1 writes them (`noteDoubt(column:lower:upper:)`) and reads
    /// them, for the next end it takes from a row with such a bound in it
    /// (`termDoubt(column:coefficient:atMinimum:)`); `setBounds(column:lower:upper:)` keeps
    /// them with the bounds.
    private(set) var xlDoubt: [EndDoubt] = []
    private(set) var xuDoubt: [EndDoubt] = []
    /// The bounds a column of mode `.boundsOnly` leaves the passes with, by column, where they
    /// are not the working ones (`HeldEnds` says why). Written by rule M1 (`hold`), kept with
    /// the bounds by `setBounds(column:lower:upper:)` and used up by `releaseHeldEnds()`.
    private(set) var heldEnds: [Int: HeldEnds] = [:]
    /// Per row, whether a column of it has, or has had, an entry in `heldEnds`; empty while no
    /// row has (`leans(row:)`).
    private(set) var leaningRows: [Bool] = []
    /// The computed ends of modes `.reduceMILP` and `.boundsOnly` that stand moved outward in `xl`
    /// and in `xu`, by column (`PlainEnd` has the meaning). Written by the rules that move an end
    /// (`notePlainEnd(_:column:isLower:)`), read where a rule puts a column on a bound
    /// (`placed(column:atUpper:)`), where rule M1 computes the next end for the engine
    /// (`plainShift(row:)`), and handed to the engine once the passes have ended
    /// (`handOnPlainEnds()`).
    private(set) var plainLowerEnds: [Int: PlainEnd] = [:]
    private(set) var plainUpperEnds: [Int: PlainEnd] = [:]
    /// The rows that have a column with a noted end (`notePlainEnd`), by row index; empty until the
    /// first note. A row stays marked when the note goes out of date: the mark spares rule M1 a
    /// walk of the rows that have none (`hasPlainEnd(row:)`), and `plainOffset(column:atUpper:)`
    /// says what holds.
    private(set) var plainEndRows: [Bool] = []

    /// Whether a column of row `row` has had an end noted (`notePlainEnd`) in this run. O(1).
    func hasPlainEnd(row: Int) -> Bool { !plainEndRows.isEmpty && plainEndRows[row] }
    /// Minimum and maximum activity of every row (rule P1, §7.2) over the working bounds
    /// `xl`, `xu`. Current after every bound change because `setBounds` is the one place where
    /// a working column bound changes. The rows of the original matrix: a reader skips a row
    /// that is not active. Shares the matrix's storage with `lp` (a value type), built once.
    private(set) var activity: RowActivity
    /// Working row bounds, indexed by original row. Read by everyone; written in four places
    /// of this file and nowhere else, which `private(set)` enforces: arithmetic changes them
    /// in `substitute(row:coefficient:value:)` and in `widen(row:coefficient:lower:upper:)`
    /// (rule P5), `relax(row:side:)` sets a side to ∓∞, and `tighten(row:side:to:rounding:)`
    /// writes a tighter end that a rule computed (rule P7), with its rounding.
    private(set) var rl: [Double]
    private(set) var ru: [Double]
    /// Per row, for `rl` and for `ru`: a bound on what the rounding of substitutions has
    /// left in that working bound, that is on its distance from the model's bound less the
    /// exact products of the substituted entries. 0 for a row nothing was substituted into
    /// and for a row whose substitutions were all exact; `+∞` where a product or a
    /// difference was not finite; never NaN. Written by `substitute(row:coefficient:value:)`,
    /// which says how it is accumulated, by `widen(row:coefficient:lower:upper:)` in the
    /// same way, by `tighten(row:side:to:rounding:)` with the amount its caller hands it,
    /// and set back to 0 by `relax(row:side:)` for a side that becomes ∓∞. Read by rule P3
    /// (`forcingBoundRounding(row:atMinimum:)`), by the singleton-row rule
    /// (`singletonBounds(row:coefficient:)`) and by the doubleton equations, for the ends and
    /// the constant they compute from a row's bound (`doubletonPlan(_:work:)`).
    ///
    /// One number per side, not one per row: the two differences round apart, each at the
    /// size of its own bound, and one number for both would let the far side decide about
    /// the near one. In `1 ≤ … ≤ 1e9` a substituted 0.3 leaves 4.8e-8 of rounding in the
    /// upper bound and 5.6e-17 in the lower one.
    private(set) var rlRounding: [Double]
    private(set) var ruRounding: [Double]
    /// Working costs, indexed by original column, and the working objective constant.
    var c: [Double]
    var c0: Double
    /// Whether a column or a row is still in the problem. A column that is not has left
    /// `activity` (`deactivate(column:)`); a row that is not keeps stale numbers there and is
    /// skipped by every reader of the activity.
    var columnActive: [Bool]
    var rowActive: [Bool]
    /// Entries of each row in columns that were not substituted out, and entries of each
    /// column in rows that no singleton-row removal has taken away.
    var rowCount: [Int]
    var columnCount: [Int]
    /// Magnitude moved into both bounds of each row by substituted columns. With the row's
    /// two numbers below it is the size the empty-row feasibility check and P1's verdict
    /// read, one side at a time (`shift(row:side:)`): P1 scales its tolerance by it, and the
    /// empty-row check takes from it the relative limit of its tolerance and the rounding
    /// floor of the side (`emptyRowTolerance(row:side:)`).
    var rowShift: [Double]
    /// Magnitude moved into the lower bound alone (`rlWidening`) and into the upper bound
    /// alone (`ruWidening`) of each row by widenings (rule P5,
    /// `widen(row:coefficient:lower:upper:)`). A widening takes a different product off each
    /// side, `a·(the bound of the column that supplies the side)`, and a side is judged at
    /// the size of what was moved into it, not at the size of what left the other side.
    private(set) var rlWidening: [Double]
    private(set) var ruWidening: [Double]
    /// What the rules did, in the order they did it; postsolve walks it in reverse.
    var steps: [Presolve.Step]
    /// The row of a step whose postsolve reads its row "as it was" (a slack column of rule
    /// P5, a free column singleton of rule P6), kept where the row was no longer the
    /// compiled one when the step was recorded (MPR-03.6): by the step's index in `steps`,
    /// the entries the working matrix had in the row then. `record` writes it. Empty
    /// unless a doubleton equation rewrote a row before P5 or P6 took a column from it; a
    /// row that is rewritten only after its step was recorded was the compiled row then,
    /// and has no entry here.
    private(set) var rowsAsRecorded: [Int: Presolve.StepRow] = [:]
    /// The counts of `record`; handed to the `Presolve` by `assemble()`.
    var statistics: Presolve.Statistics
    /// Set by `record` when a rule outside `.v01` fired.
    var usedRulesBeyondV01: Bool
    /// Value of every removed column, indexed by original column; 0 for kept columns.
    var removedValue: [Double]
    /// The first empty column whose cost improves forever, and the sign of the ray on it.
    var unboundedColumn: Int?
    var unboundedDirection: Double
    /// Set by a rule that changed something; the pass loop clears it before each pass and
    /// stops when a pass leaves it clear.
    var changed: Bool
    /// The passes of this run in which the hashing rules ran (P7, duplicate rows, and P8,
    /// duplicate columns: each hashes every active row or column). One count for the two
    /// rules: `runPasses(stop:)` adds one in a pass where at least one of them is on, and
    /// from `hashingPassLimit` on skips both (§7.4, PRE-17.2). The tests read it.
    var hashingPasses = 0
    /// The implications probing found (§7.9, PRB-01.5), as edges: pairs of literals that
    /// are not both 1 at any mixed-integer point, in the order probing found them. The
    /// columns are the workspace's, which are the given problem's; a column of an edge can
    /// have left the problem since (the clique table of group PRB-02 translates the indices
    /// and drops such an edge). Empty unless probing ran.
    var probingEdges: [(Literal, Literal)] = []
    /// The work factor of probing (§7.9, PRB-01.6): `probeAll()` stops once the work of its
    /// propagator has reached this many times the stored entries of the problem it stands
    /// on. `CoreConstants.probingWorkFactor`, 50; a stored property so that a test can set
    /// it, since no option reaches it. With 0 (or less) no probe runs.
    var probingWorkFactor = CoreConstants.probingWorkFactor
    /// What each column carries that stays in the problem and stands for others which left
    /// through a doubleton equation (§7.8; `DoubletonLoad` has the meaning), by column.
    /// Written by `substitute(doubleton:work:)`; read by the doubleton equations, and by the
    /// two rules that may take a column outside its bounds within the tolerance,
    /// `singletonRows()` and `normalizeBounds(_:)`. Empty in every run in which no doubleton
    /// equation was substituted, and then nothing that reads it does anything else than
    /// without it.
    var doubletonLoads: [Int: DoubletonLoad] = [:]
    /// What each column carries whose bounds rule P6 read when it took another one
    /// (`ImpliedFreeLoad` has the meaning), by column. Written and read by
    /// `freeColumnSingletons()`. Empty until that rule takes a column with a bound.
    var impliedFreeLoads: [Int: ImpliedFreeLoad] = [:]
    /// What the updates of a working cost have rounded away (`CostLoss` has the meaning), by
    /// column. Written and read by rule P6 and the doubleton equations.
    var costLosses: [Int: CostLoss] = [:]
    /// The growth up to which the row's order alone decides which of two continuous columns
    /// a doubleton equation removes. `CoreConstants.doubletonOrderGrowth`; a stored property
    /// so that a test can set it, since no option reaches it.
    var doubletonOrderGrowth = CoreConstants.doubletonOrderGrowth
    /// The growth up to which a column that stays in a row may stand for others whatever its
    /// box. `CoreConstants.doubletonGrowthLimit`; a stored property so that a test can set it.
    var doubletonGrowthLimit = CoreConstants.doubletonGrowthLimit
    /// In how many passes of a run the hashing rules P7 and P8 may run (§7.4): two. A pass
    /// costs them a hash of every row and of every column, whatever the pass before changed.
    static let hashingPassLimit = 2
    /// The working states a run under the `.presolve` audit keeps, one per recorded step (§13.1,
    /// DEF-01.7; `keepSnapshot(after:rule:)`); `nil` in every other run.
    var trail: Presolve.SnapshotTrail?

    /// The workspace of a run that has done nothing yet: copies of the problem's bounds, row
    /// bounds and costs, every row and column active, the counts those of the matrix.
    init(
        _ lp: CompiledLP, tolerances: Tolerances, mode: Presolve.Mode,
        options: Presolve.Options = Presolve.Options()
    ) {
        let n = lp.n
        let m = lp.m
        let a = lp.a
        self.lp = lp
        self.tolerances = tolerances
        boundTighteningTolerance = options.boundTighteningTolerance
        feasibility = tolerances.primalFeasibility
        dualFeasibility = tolerances.dualFeasibility
        integrality = tolerances.integrality
        removing = mode == .full || mode == .reduceMILP
        tightensWhereItRemoves = mode == .reduceMILP
        isInteger = lp.integerMask()
        rules = options.rules
        maxPasses = options.maxPasses
        zeroCost = options.zeroCost
        nearDuplicateColumns = options.nearDuplicateColumns
        xl = lp.xl
        xu = lp.xu
        activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        rl = lp.rl
        ru = lp.ru
        rlRounding = [Double](repeating: 0, count: m)
        ruRounding = [Double](repeating: 0, count: m)
        c = lp.c
        c0 = lp.c0
        columnActive = [Bool](repeating: true, count: n)
        rowActive = [Bool](repeating: true, count: m)
        var rowCount = [Int](repeating: 0, count: m)
        var columnCount = [Int](repeating: 0, count: n)
        for j in 0..<n {
            columnCount[j] = a.colStart[j + 1] - a.colStart[j]
            for p in a.colStart[j]..<a.colStart[j + 1] { rowCount[Int(a.rowIndex[p])] += 1 }
        }
        self.rowCount = rowCount
        self.columnCount = columnCount
        rowShift = [Double](repeating: 0, count: m)
        rlWidening = [Double](repeating: 0, count: m)
        ruWidening = [Double](repeating: 0, count: m)
        steps = []
        statistics = Presolve.Statistics()
        usedRulesBeyondV01 = false
        removedValue = [Double](repeating: 0, count: n)
        unboundedColumn = nil
        unboundedDirection = 0.0
        changed = false
        trail = options.keepsSnapshots && mode == .full ? Presolve.SnapshotTrail() : nil
    }

    /// The one place that touches `steps` and `statistics`. Counts one firing of `rule`, which
    /// must be a single member, adds `boundsTightened`, and appends `step` when there is one and
    /// rows and columns may be removed (so mode `.boundsOnly` records no step and stays an
    /// identity mapping). What one firing is: `.fixedColumns`, one column substituted;
    /// `.singletonRows`, one row removed (mode `.full`) or one row that tightened a bound
    /// (`.boundsOnly`); `.emptyRows`, one row removed; `.emptyColumns`, one column removed;
    /// `.integerRounding`, one column of which at least one bound was rounded (no step);
    /// `.redundantRows`, one row removed or one side of a row relaxed to ∓∞ (mode `.full`;
    /// the relaxed side is a step and removes nothing) or one row of which at least one side
    /// was freed (mode `.boundsOnly`; no step); `.forcingRows`, one row removed together
    /// with the columns it fixed (mode `.full`) or one row that fixed at least one of its
    /// columns through the bounds (mode `.boundsOnly`; no step); `.dominatedColumns`, one
    /// column fixed at a bound and removed (mode `.full`) or fixed through its bounds
    /// (mode `.boundsOnly`; no step); `.slackColumns`, one column
    /// removed (mode `.full` only); `.freeColumnSingletons`, one column removed together
    /// with its row (mode `.full` only); `.duplicateRows`, one row merged into the row it
    /// is a multiple of and removed (mode `.full` only); `.duplicateColumns`, one column
    /// removed: fixed at a bound (the domination) or merged into the column it is a
    /// multiple of (mode `.full` only); `.boundTightening`, one entry (a row and one of its
    /// columns) at which at least one bound of the column was replaced (modes `.boundsOnly`
    /// and `.reduceMILP`; no step).
    ///
    /// What is counted where: rows and columns removed, from the step; column bounds
    /// tightened (`Statistics.boundsTightened`), from `boundsTightened`, which the singleton
    /// rows, the integer rounding and the bound tightening by activity (M1) pass; the ends a
    /// kept row took from its duplicate (`Statistics.rowBoundsTightened`), from the flags of
    /// the step `.duplicateRow`, so rule P7 passes nothing. The merge of rule P8 counts no
    /// bound: the kept column takes the range of the merged variable, which is not a tighter
    /// range of its own.
    mutating func record(_ step: Presolve.Step?, rule: Presolve.Options.Rules, boundsTightened: Int = 0) {
        precondition(rule.rawValue.nonzeroBitCount == 1, "a firing belongs to exactly one rule")
        if let step, removing {
            if !editedRows.isEmpty {
                // The steps whose postsolve sums a row over the columns it had: on a row
                // that the overlay has changed, the sum must read what the rule read.
                switch step {
                case .slackColumn(_, let row, _, _, _, _, _), .freeColumnSingleton(_, let row, _, _, _):
                    if let rewritten = rewrittenRow(row) { rowsAsRecorded[steps.count] = rewritten }
                default:
                    break
                }
            }
            steps.append(step)
            if trail != nil { keepSnapshot(after: step, rule: rule) }
        }
        if case .mergedColumn(let kept, let removed, let ratio, _, _, _, _)? = step, !doubletonLoads.isEmpty {
            mergeLoads(kept: kept, removed: removed, ratio: ratio)
        }
        statistics.count(step, rule: rule, boundsTightened: boundsTightened)
        if !Presolve.Options.Rules.v01.isSuperset(of: rule) { usedRulesBeyondV01 = true }
    }

    /// A copy of row `row` as the working matrix has it now, for whoever reads it after it may
    /// have changed again; `nil` for a row that no doubleton equation has rewritten, which
    /// reads as compiled. O(row length) for a rewritten row, O(1) otherwise.
    func rewrittenRow(_ row: Int) -> Presolve.StepRow? {
        guard !editedRows.isEmpty, editedRows.contains(row) else { return nil }
        var columns: [Int32] = []
        var values: [Double] = []
        for entry in entries(ofRow: row) {
            columns.append(entry.column)
            values.append(entry.value)
        }
        return Presolve.StepRow(columns: columns, values: values)
    }

    // MARK: - The rule table of §7.7 (MPR-01.2)

    /// The members of `Presolve.Options.Rules` whose rule takes a continuous column only:
    /// P5 (slack columns), P6 (free column singletons) and P8 (duplicate columns).
    static let rulesOfContinuousColumns: Presolve.Options.Rules = [
        .slackColumns, .freeColumnSingletons, .duplicateColumns,
    ]

    /// Whether `rule` may take column `column`: the rule table of specification v0.2 §7.7,
    /// and the one place that says it.
    ///
    ///     v0.1 rules, P2, P3, P4, P7, M1 to M4, doubleton equations    any column
    ///     P5, P6, P8                                                    a continuous column
    ///
    /// The answer is the same in every mode: a rule of the second line never took an
    /// integer column, in mode `.full` as little as in mode `.reduceMILP`, and in mode
    /// `.boundsOnly` those rules do not run. P5, P6 and P8 ask here before they look at a
    /// column; for P8 both columns of a pair are asked.
    ///
    /// Why the second line (Lean 4, over the rationals). A rule of it gives the column it
    /// removes a value from a row or from a split, and that value need not be whole:
    ///
    /// - P5: the slack's value closes its row (`integer_slack_counterexample` in
    ///   `verification/lean/SlackColumns.lean`; beside integer columns a continuous slack
    ///   is safe: `continuous_slack_mfeasible`, `continuous_slack_optimal_extends`);
    /// - P6: `2·x0 + x1 = 1` with x0 a free integer column gives x0 = 1/2 at the reduced
    ///   optimum (`p6_integer_counterexample` in `verification/lean/MILPReduction.lean`;
    ///   a continuous column beside integer ones is safe: `p6_expands_free`,
    ///   `p6_expands_implied_box`);
    /// - P8: a merged value has no whole split where both columns are integer
    ///   (`p8_both_integer_counterexample`) and none with the integer column whole where
    ///   one is (`p8_mixed_counterexample`); two continuous columns beside integer ones
    ///   are safe (`p8_expands`, `p8_expands_pos`).
    ///
    /// A set of several members is allowed on an integer column only when it holds none of
    /// the three. O(1).
    ///
    /// - Precondition: `column` is a column of the problem.
    func allows(_ rule: Presolve.Options.Rules, column: Int) -> Bool {
        !isInteger[column] || rule.isDisjoint(with: Self.rulesOfContinuousColumns)
    }

    // MARK: - The column overlay (§7.8, MPR-03.1)

    /// The columns whose entries a rule has changed, each with the entries it has now as
    /// (row, value) pairs: the overlay of specification v0.2 §7.8, consulted before the
    /// compiled column. A column that is not a key has the entries of `lp.a`.
    ///
    /// The order of a column's entries is the compiled column's (ascending rows, as
    /// `SparseCSC` stores them); a new entry stands before the first entry of a higher row,
    /// so a column that was ascending stays so. Never walked: every read is a lookup by
    /// column (`entries(ofColumn:)`), so a dictionary's order reaches no result. Written by
    /// `setEntry(row:column:to:)` and `overlay(column:)` alone, which `private(set)`
    /// enforces. Empty unless a rule that changes coefficients fired: every run of a linear
    /// program in mode `.full` under the default rules.
    private(set) var columnOverlay: [Int: [(row: Int32, value: Double)]] = [:]

    /// The stored entries of one column of the working matrix, in order: a sequence of
    /// (row, value). It holds what it reads (the compiled arrays, which are shared and not
    /// copied, or the overlay's list), so a loop over it may change the workspace: it goes
    /// on reading the column as it was when `entries(ofColumn:)` was called.
    struct ColumnEntries: Sequence {
        fileprivate let rowIndex: [Int32]
        fileprivate let values: [Double]
        fileprivate let range: Range<Int>
        fileprivate let overlaid: [(row: Int32, value: Double)]?

        /// The number of stored entries, zeros included. O(1).
        var count: Int { overlaid?.count ?? range.count }

        struct Iterator: IteratorProtocol {
            fileprivate let entries: ColumnEntries
            fileprivate var position: Int

            mutating func next() -> (row: Int32, value: Double)? {
                if let overlaid = entries.overlaid {
                    guard position < overlaid.count else { return nil }
                    defer { position += 1 }
                    return overlaid[position]
                }
                guard position < entries.range.upperBound else { return nil }
                defer { position += 1 }
                return (entries.rowIndex[position], entries.values[position])
            }
        }

        func makeIterator() -> Iterator {
            Iterator(entries: self, position: overlaid == nil ? range.lowerBound : 0)
        }
    }

    /// The entries of column `column` as the workspace has them now: the overlay's where
    /// the column is in the overlay, the compiled column's otherwise. Rows that have left
    /// are among them (a reader skips them, as it did on `lp.a`), and stored zeros.
    ///
    /// **Every reader of a column reads it here** (the rules, `assemble()`, and the
    /// activity through `setBounds` and `deactivate`), so that a rule which changes a
    /// coefficient is seen by all of them. What the indirection costs while the overlay is
    /// empty: one test of the dictionary's count per column read and one branch per entry;
    /// no allocation, no hashing.
    func entries(ofColumn column: Int) -> ColumnEntries {
        let a = lp.a
        return ColumnEntries(
            rowIndex: a.rowIndex, values: a.values, range: a.range(ofColumn: column),
            overlaid: columnOverlay.isEmpty ? nil : columnOverlay[column])
    }

    /// Puts column `column` into the overlay with the entries it has now. Nothing changes
    /// for any reader: the same entries in the same order, read from the overlay. Nothing
    /// happens for a column that is in it. O(column length).
    mutating func overlay(column: Int) {
        if columnOverlay[column] == nil { columnOverlay[column] = Array(entries(ofColumn: column)) }
    }

    /// **The one place where an entry of the working matrix changes**: the entry of column
    /// `column` in row `row` becomes `value`, or leaves the matrix (`nil`). An entry the
    /// column does not have is new; a value of 0 is a stored zero, an entry like any other.
    /// The column is in the overlay afterwards, unless nothing changed: an entry set to the
    /// bits it has, or an entry dropped that was not there.
    ///
    /// What is told, so that no cache is stale:
    ///
    /// - the row view: the row is from now on read through the overlay (`editedRows`), and
    ///   an entry that the compiled row does not have is listed as the row's fill, or
    ///   taken off that list (`rowFill`);
    /// - `activity`: where the column is active, the contribution of the old coefficient
    ///   over the column's working bounds leaves the row and that of the new one enters
    ///   (`RowActivity.replaceCoefficient`); from then on `setBounds` and `deactivate` move
    ///   the column through its overlaid entries;
    /// - `rowCount`, `columnCount`: a new entry adds one to the row's count where the
    ///   column is active and to the column's where the row is active, a dropped entry
    ///   takes them off; a changed value changes no count.
    ///
    /// Nothing else in the workspace is computed from coefficients and kept: the hashing
    /// rules hash again in each of their passes, P1 to P4, M1 and M3 read the activity and
    /// walk the matrix when they run. Row bounds, costs and steps are the caller's, and so
    /// are `changed` and the counting of a firing.
    ///
    /// Where the column stores a row twice, the first of the two entries is the one
    /// meant. O(column length), and one copy of the column.
    mutating func setEntry(row: Int, column: Int, to value: Double?) {
        var entries = columnOverlay[column] ?? Array(self.entries(ofColumn: column))
        let target = Int32(row)
        let position = entries.firstIndex { $0.row == target }
        let old = position.map { entries[$0].value }
        if let position {
            if let value {
                if value.bitPattern == entries[position].value.bitPattern { return }
                entries[position].value = value
            } else {
                entries.remove(at: position)
            }
        } else {
            guard let value else { return }
            entries.insert((target, value), at: entries.firstIndex { $0.row > target } ?? entries.endIndex)
        }
        columnOverlay[column] = entries
        editedRows.insert(row)
        if (old == nil) != (value == nil) {
            // An entry came or went. Where the compiled column has none in this row, the
            // row view cannot find it by walking the compiled row: it is fill.
            let a = lp.a
            if !a.range(ofColumn: column).contains(where: { a.rowIndex[$0] == target }) {
                let key = Int32(column)
                var fill = rowFill[row] ?? []
                if value == nil {
                    fill.removeAll { $0 == key }
                } else {
                    fill.insert(key, at: fill.firstIndex { $0 > key } ?? fill.endIndex)
                }
                rowFill[row] = fill.isEmpty ? nil : fill
            }
            let change = value == nil ? -1 : 1
            if columnActive[column] { rowCount[row] += change }
            if rowActive[row] { columnCount[column] += change }
        }
        if columnActive[column] {
            activity.replaceCoefficient(
                row: row, from: old ?? 0, to: value ?? 0, lower: xl[column], upper: xu[column])
        }
    }

    /// Tells `activity` that column `column` moves from the bounds the workspace holds to
    /// `bounds`: through the compiled column, or, for a column of the overlay, through the
    /// entries it has now. The two do the same operations on the same entries in the same
    /// order (`RowActivity.update(entries:from:to:)`).
    private mutating func moveInActivity(column: Int, to bounds: (lower: Double, upper: Double)) {
        if !columnOverlay.isEmpty, let overlaid = columnOverlay[column] {
            activity.update(entries: overlaid, from: (xl[column], xu[column]), to: bounds)
        } else {
            activity.update(column: column, from: (xl[column], xu[column]), to: bounds)
        }
    }

    // MARK: - The row view over the overlay (§7.8, MPR-03.2)

    /// Per row, the columns that have an entry in the row now and none in the compiled
    /// row: the fill, in ascending order. A row without fill is not a key. `entries(ofRow:)`
    /// finds every other entry of the working row by walking the compiled row; these it
    /// cannot find there, so they are listed.
    ///
    /// Kept by `setEntry(row:column:to:)` alone, in the same call that writes the overlay
    /// (`private(set)` enforces it), so the two views cannot disagree: an entry that is new
    /// in a column whose compiled form has none in the row is listed; when it is dropped
    /// again it leaves the list; an entry of the compiled row that was dropped and comes
    /// back is not fill, it returns at the place it had. Never walked as a dictionary: a
    /// read is a lookup by row.
    private(set) var rowFill: [Int: [Int32]] = [:]

    /// The rows in which `setEntry(row:column:to:)` has changed, dropped or added an entry.
    /// A row that is not here reads as compiled, at the cost of reading `lp.aT` and one
    /// test of this set; only a row that is here is looked up in the overlay. Only asked
    /// whether it holds a row, never walked. (`overlay(column:)` changes no entry and puts
    /// no row here.)
    private(set) var editedRows: Set<Int> = []

    /// The stored entries of one row of the working matrix, in order: a sequence of
    /// (column, value). Like `ColumnEntries`, it holds what it reads (the compiled arrays of
    /// the transpose, shared and not copied, or the list `entries(ofRow:)` made for an
    /// edited row), so a loop over it may change the workspace.
    struct RowEntries: Sequence {
        fileprivate let columnIndex: [Int32]
        fileprivate let values: [Double]
        fileprivate let range: Range<Int>
        fileprivate let edited: [(column: Int32, value: Double)]?

        /// The number of stored entries, zeros included. O(1).
        var count: Int { edited?.count ?? range.count }

        struct Iterator: IteratorProtocol {
            fileprivate let entries: RowEntries
            fileprivate var position: Int

            mutating func next() -> (column: Int32, value: Double)? {
                if let edited = entries.edited {
                    guard position < edited.count else { return nil }
                    defer { position += 1 }
                    return edited[position]
                }
                guard position < entries.range.upperBound else { return nil }
                defer { position += 1 }
                return (entries.columnIndex[position], entries.values[position])
            }
        }

        func makeIterator() -> Iterator {
            Iterator(entries: self, position: edited == nil ? range.lowerBound : 0)
        }
    }

    /// The entries of row `row` as the workspace has them now, the second view of the
    /// working matrix: the compiled row (`lp.aT`), with the value the overlay has for an
    /// entry of an overlaid column, without the entries the overlay dropped, and then the
    /// row's fill (`rowFill`). Columns that have left are among them (a reader skips them,
    /// as it did on `lp.aT`), and stored zeros.
    ///
    /// **Every reader of a working row reads it here**, as every reader of a column reads
    /// `entries(ofColumn:)`. Both views read the one overlay, so they describe the same
    /// matrix, entry for entry (`rowAndColumnViewsAgree`).
    ///
    /// The order is fixed by the problem and the edits, not by any dictionary: the compiled
    /// row's order (ascending columns from `compile`), then the fill by ascending column.
    /// **A row with fill is therefore not ascending as a whole**; the readers that need
    /// order sort (`normalized(_:)`, `activeEntries(row:)`), the others do not ask.
    ///
    /// A row the compiled matrix stores twice in one column: the n-th of its entries there
    /// is the n-th the overlaid column has for the row.
    ///
    /// O(row length) and no allocation for a row nobody edited. For an edited row: one
    /// list of the row's length, a lookup of the overlay per entry, and for each entry of
    /// an overlaid column a walk of that column.
    func entries(ofRow row: Int) -> RowEntries {
        let aT = lp.aT
        let range = aT.range(ofColumn: row)
        guard !editedRows.isEmpty, editedRows.contains(row) else {
            return RowEntries(columnIndex: aT.rowIndex, values: aT.values, range: range, edited: nil)
        }
        let fill = rowFill[row] ?? []
        let target = Int32(row)
        var entries: [(column: Int32, value: Double)] = []
        entries.reserveCapacity(range.count + fill.count)
        // How many entries of the compiled row have been met in an overlaid column.
        var met: [Int32: Int] = [:]
        for p in range {
            let column = aT.rowIndex[p]
            guard let overlaid = columnOverlay[Int(column)] else {
                entries.append((column, aT.values[p]))
                continue
            }
            let earlier = met[column, default: 0]
            met[column] = earlier + 1
            var seen = 0
            for entry in overlaid where entry.row == target {
                if seen == earlier {
                    entries.append((column, entry.value))
                    break
                }
                seen += 1
            }
        }
        for column in fill {
            guard let overlaid = columnOverlay[Int(column)] else {
                preconditionFailure("rowFill names a column that is not in the overlay")
            }
            for entry in overlaid where entry.row == target {
                entries.append((column, entry.value))
                break
            }
        }
        return RowEntries(columnIndex: aT.rowIndex, values: aT.values, range: range, edited: entries)
    }

    // MARK: - Column bounds and row activities (rule P1)

    /// The one place where a working column bound changes: tells `activity` that column
    /// `column` moves from the bounds the workspace holds to `lower`, `upper`, then stores
    /// them. Counts nothing and does not set `changed`: the rule that calls it does both.
    /// O(column length); nothing happens when neither bound moves.
    ///
    /// - Precondition: the column is active. A removed column has left the activity and has
    ///   no bounds to change.
    mutating func setBounds(column: Int, lower: Double, upper: Double) {
        precondition(columnActive[column], "setBounds: a removed column has no bounds to change")
        moveInActivity(column: column, to: (lower, upper))
        if !xlDoubt.isEmpty || !heldEnds.isEmpty { whatIsKnownFollows(column: column, lower: lower, upper: upper) }
        xl[column] = lower
        xu[column] = upper
    }

    // MARK: - What is known of the ends rule M1 computed

    /// How far a computed end of a column may lie from the end that the numbers of the model
    /// give.
    struct EndDoubt: Sendable, Equatable {
        /// By how much it may be too far in: a value that the model has would be cut off.
        var inside = 0.0
        /// By how much it may be too far out: a second face beside the row that gives the end.
        var outside = 0.0

        /// The same number as the other bound of the column, where a rule has fixed the column
        /// there: what is too far in for the one bound is too far out for the other.
        var turned: EndDoubt { EndDoubt(inside: outside, outside: inside) }

        /// What is known of the end once it is moved out by what it may lie inside by: it lies
        /// inside nothing then, and outside by that much more.
        var movedOut: EndDoubt { EndDoubt(outside: (inside + outside).nextUp) }
    }

    /// The bounds that a continuous column hands on to the engine in mode `.boundsOnly` in
    /// place of its working ones, each `nil` where the working one is handed on.
    ///
    /// Rule M1 works with an end that is known too coarsely for an engine, moved out by what
    /// it is not known to. Beside the row it came from it is a second face of nearly the same
    /// place: an engine may stop on it, within its tolerance on the row, and the cost of that
    /// is the distance times the row's multiplier. The row says the same and says it exactly.
    /// So the column keeps for the engine the bound it had, and the row stays
    /// (`leans(row:)`). HiGHS 1.16.1 hands on no bound of a continuous column that a row
    /// implies (`HPresolve::updateColImpliedBounds` keeps them apart). Where the row does not
    /// say it to an engine, the end is handed on (`isHeld(_:row:coefficient:)`).
    struct HeldEnds: Sendable, Equatable {
        var lower: Double?
        var upper: Double?
    }

    /// Whether row `row` has a column whose working bounds are not the ones it hands on
    /// (`heldEnds`). What such a row says is then known to the run and not to the engine, so
    /// no rule may take the row out of the problem for it: P2 does not free the row and P3
    /// fixes nothing by it. O(1).
    func leans(row: Int) -> Bool {
        !leaningRows.isEmpty && leaningRows[row]
    }

    /// Sets how far the working bounds of column `column`, just written, may lie from the ones
    /// of the model (`xlDoubt`, `xuDoubt`); `nil` leaves a side as it is. O(1), and O(columns)
    /// at the first doubt.
    mutating func noteDoubt(column: Int, lower: EndDoubt?, upper: EndDoubt?) {
        let none = EndDoubt()
        if xlDoubt.isEmpty {
            guard (lower ?? none) != none || (upper ?? none) != none else { return }
            xlDoubt = [EndDoubt](repeating: none, count: lp.n)
            xuDoubt = xlDoubt
        }
        if let lower { xlDoubt[column] = lower }
        if let upper { xuDoubt[column] = upper }
    }

    /// Keeps `lower`, `upper` as the bounds column `column` hands on in place of its working
    /// ones (`nil`: that side is not touched), and marks its rows (`leans(row:)`).
    /// O(column length), and O(rows) at the first call.
    ///
    /// - Precondition: the run keeps its rows and columns.
    mutating func hold(column: Int, lower: Double?, upper: Double?) {
        precondition(!removing, "hold: a mode that removes hands its working bounds on")
        var held = heldEnds[column] ?? HeldEnds()
        if let lower { held.lower = lower }
        if let upper { held.upper = upper }
        heldEnds[column] = held
        if leaningRows.isEmpty { leaningRows = [Bool](repeating: false, count: lp.m) }
        for entry in entries(ofColumn: column) { leaningRows[Int(entry.row)] = true }
    }

    // MARK: - Where a rule puts a column that it fixes

    /// An end of a continuous column as the numbers of the run give it, beside the bound that
    /// a rule wrote for it in mode `.reduceMILP` or `.boundsOnly`: that end, moved outward by what
    /// it is not known to.
    ///
    /// The bound that is moved out is there for what follows from it: a crossing, a row that
    /// cannot hold, the end of the next column. It lies outside the end that the model gives,
    /// always. A rule that puts the column on its bound pays that distance times the column's
    /// cost: 1.2e-8 of a column that costs 30,000 was 3.7e-4 of an objective of −0.975, and
    /// 1.2e-12 of one that costs 7e11 was 0.83 of 1009.49 (specification §13.17 item 89). An
    /// engine that is given the bound pays the same: 3.55e-13 of a column that costs 3e14 was
    /// 106.6 of 29504.64 in the default search (item 100; `handOnPlainEnds()`).
    struct PlainEnd: Sendable, Equatable {
        /// The working bound that was written. Once the column has another one, this end says
        /// nothing of it.
        var written: Double
        /// The end as it was computed.
        var plain: Double
        /// By how much `plain` may lie inside the end that the numbers of the model give, in the
        /// units of the column: what the numbers of its row leave open, and what the ends it was
        /// computed from are known to. What the operations of `nearEnd` round themselves is not in
        /// it, nor in what mode `.boundsOnly` reads against the same limit: a bound on it would keep
        /// back ends that are exact (seed 69954 of the family in `ReviewMPR03GroupTests` has the
        /// end (−4000 + 4000) / 0.001). Kept in mode `.reduceMILP`, where every end is noted
        /// (`handedOnEnd(column:atUpper:)` reads it). 0 in mode `.boundsOnly`, where rule M1 notes
        /// only an end that is known well enough to be handed on as it is.
        var known = 0.0
        /// The same for numbers that are each the double nearest to the one that was typed: half a
        /// unit in the last place for each of them and what the operations of `nearEnd` rounded
        /// (rule M1, `nearDoubt`), and `known` where the rule that noted the end does not tell the two
        /// apart. What the engine is given room for where `known` is more than the limit.
        var open = 0.0
        /// How far the bound was moved out for what the run rounded, and for nothing else: what a rule that
        /// puts the column on `plain` tells the rows that read it (`placedRounding(_:column:atUpper:)`).
        var rounded = 0.0
        /// Whether the run did not take this end: `written` is the bound that the column had, and the
        /// end as computed is not better than it by more than it is known to (a doubleton equation,
        /// `doubletonBounds(_:)`). The engine gets no such end (`handedOnEnd(column:atUpper:)`).
        var isKept = false
    }

    /// Keeps `plain` as the end that the working lower (`isLower`) or upper bound of `column`,
    /// just written, was moved out from, and marks the rows of the column (`hasPlainEnd(row:)`).
    /// It is where a rule puts the column that fixes it on that bound (`placed(column:atUpper:)`;
    /// in mode `.boundsOnly` that is rule P4, which fixes a dominated column through its bounds
    /// there). In mode `.boundsOnly` it is also the bound that the engine gets
    /// (`handOnPlainEnds()`), and rule M1 notes only an end that is known well enough for that
    /// (a coarse end is held back from the engine, `hold`). In mode `.reduceMILP` every end is
    /// noted, with what it is known to (`known`), and `handOnPlainEnds()` judges it; an end that was
    /// written as it was computed is noted there too where it is known to something, for the ends
    /// that are computed from it.
    /// Nothing in mode `.full`, which owes a basis with every column on a bound of the problem
    /// it came from. O(column length), and O(rows) at the first call.
    ///
    /// - Parameter open: what `plain` is known to where every number is the double nearest to the one
    ///   that was typed (`PlainEnd.open`); `nil`: `known`.
    /// - Parameter rounded: how far the bound was moved out for what the run rounded
    ///   (`PlainEnd.rounded`); `nil`: all of its distance from `plain`.
    /// - Parameter earlier: the end that was noted behind the bound that the one just written took the
    ///   place of (`standingEnd(column:atUpper:)`), where it counts behind the new one as well: the
    ///   column is no further out than it, whatever tighter bound is written
    ///   (`an_inner_end_stays_behind_a_tighter_bound` in `verification/lean/OpenEnds.lean`).
    mutating func notePlainEnd(
        _ plain: Double, column: Int, isLower: Bool, known: Double = 0, open: Double? = nil, rounded: Double? = nil,
        isKept: Bool = false, earlier: PlainEnd? = nil
    ) {
        guard tightensWhereItRemoves || !removing else { return }
        let written = isLower ? xl[column] : xu[column]
        guard plain.isFinite, written.isFinite, plain != written || known > 0 else { return }
        var end = PlainEnd(
            written: written, plain: plain, known: known, open: open ?? known,
            rounded: rounded ?? (plain - written).magnitude, isKept: isKept)
        let standing = isLower ? plainLowerEnds[column] : plainUpperEnds[column]
        // Two ends behind one bound: the inner one is where the column has to stop.
        if let other = standing?.written == written ? standing : earlier {
            end.plain = isLower ? Swift.max(plain, other.plain) : Swift.min(plain, other.plain)
            if end.plain != plain {
                (end.known, end.open, end.rounded) = (other.known, other.open, other.rounded)
            } else if other.plain == plain {
                (end.known, end.open) = (Swift.min(known, other.known), Swift.min(end.open, other.open))
                end.rounded = Swift.min(end.rounded, other.rounded)
            }
            end.isKept = isKept && other.isKept
        }
        if isLower { plainLowerEnds[column] = end } else { plainUpperEnds[column] = end }
        if plainEndRows.isEmpty { plainEndRows = [Bool](repeating: false, count: lp.m) }
        for entry in entries(ofColumn: column) { plainEndRows[Int(entry.row)] = true }
    }

    /// The end that is noted behind the working lower or upper bound of `column` as it stands, where the
    /// run took that end (not `PlainEnd.isKept`); `nil` where there is none. For
    /// `notePlainEnd(_:column:isLower:known:open:rounded:isKept:earlier:)`, before a tighter bound is written. O(1).
    func standingEnd(column: Int, atUpper: Bool) -> PlainEnd? {
        guard let end = atUpper ? plainUpperEnds[column] : plainLowerEnds[column],
            end.written == (atUpper ? xu[column] : xl[column]), !end.isKept
        else { return nil }
        return end
    }

    /// What a distance on column `column` is worth, at most, in a row that reads it, the rows that have
    /// left included, as a value of the column, or in the columns that stand on it through a doubleton
    /// equation (`DoubletonLoad.growth`). O(column length).
    func load(ofColumn column: Int) -> Double {
        Swift.max(reach(ofColumn: column), doubletonLoads[column]?.growth ?? 1)
    }

    /// Where a rule puts column `column` that fixes it at its working lower or upper bound: at
    /// that bound, or at the end it was moved out from, which is nearer to the model's. Never
    /// outside the working bounds. O(1).
    func placed(column: Int, atUpper: Bool) -> Double {
        let bound = atUpper ? xu[column] : xl[column]
        guard let end = atUpper ? plainUpperEnds[column] : plainLowerEnds[column], end.written == bound else { return bound }
        return Swift.min(Swift.max(end.plain, xl[column]), xu[column])
    }

    /// What the rows that read column `column` get for `value`, which a rule puts it on for its working lower
    /// or upper bound (`substitute(row:coefficient:value:valueRounding:)`): the distance of the two, as the
    /// column could stand at its working bound; and where that bound stands out by all that the numbers of
    /// its row leave open (`coarsePlainEnd(column:atUpper:)`) only what the run rounded in the end
    /// (`PlainEnd.rounded`; `a_column_put_on_its_end` in `verification/lean/OpenEnds.lean`). A row that is
    /// given what the numbers leave open lets in points that miss it by as much, and a search takes no point
    /// that misses a row by more than the feasibility tolerance: seed 5347 of the family in
    /// `ReviewMPR03GroupTests`, with x4 put on 0.7499998807907104 for 0.75 and 4.5e-7 for the row that reads
    /// it, ended "feasible", 0.5 above its optimum. (So a row that is tight at the numbers as typed can miss
    /// them by its entry times what the end is open by, as before the bound was moved.) O(column length).
    func placedRounding(_ value: Double, column: Int, atUpper: Bool) -> Double {
        let distance = (value - (atUpper ? xu[column] : xl[column])).magnitude
        guard let end = coarsePlainEnd(column: column, atUpper: atUpper) else { return distance }
        return Swift.min(distance, end.rounded)
    }

    /// The end noted behind the working lower or upper bound of `column` where it is known to more than the
    /// limit of `handedOnEnd(column:atUpper:)`, so that rule M1 has moved the bound out by all that the numbers
    /// of its row leave open (mode `.reduceMILP`); `nil` for every other bound. O(column length).
    func coarsePlainEnd(column: Int, atUpper: Bool) -> PlainEnd? {
        guard tightensWhereItRemoves, let end = standingEnd(column: column, atUpper: atUpper),
            end.known > coarseEnd / load(ofColumn: column)
        else { return nil }
        return end
    }

    /// A millionth of the least size that the objective can have over the working bounds, and of 1.
    func objectiveAllowance() -> Double {
        var low = c0
        var high = c0
        for j in c.indices where columnActive[j] && c[j] != 0 {
            low += Swift.min(c[j] * xl[j], c[j] * xu[j])
            high += Swift.max(c[j] * xl[j], c[j] * xu[j])
        }
        let least = low > 0 ? low : high < 0 ? -high : 0
        return 1e-6 * Swift.max(1, least.isFinite ? least : 0)
    }

    /// The bound that the engine gets for the lower or upper end of the continuous column
    /// `column`: the working bound, or the end that it was moved out from where that one is known
    /// well enough.
    ///
    /// - **As it was computed** (`placed(column:atUpper:)`), where what it is known to (`PlainEnd.known`),
    ///   times the largest entry of the column, is at most `coarseEnd`, in every row that reads the
    ///   column, the rows that have left included, and in the columns that stand on it through a
    ///   doubleton equation (`load(ofColumn:)`). It is the limit at which rule M1 keeps an end from the
    ///   engine in mode `.boundsOnly`. No row misses more by such an end than a hundredth of the
    ///   feasibility tolerance.
    /// - **Moved out by what its numbers leave open** (`PlainEnd.open`), where it is known less well, and
    ///   never outside the working bound. An end as computed can be too far in by that much. Seed 94423
    ///   of the family in `ReviewMPR03GroupTests`, `0.3·x3 + 3·x4 ≤ 23310000000.1125` and
    ///   `15·x3 + 2·x4 = 15540000005.625`, has x3 = 0.375 alone; the upper end of x3 as computed is
    ///   0.3749974568684896, and half a unit in the last place of the side is 6.4e-6 of it. Until
    ///   2026-12-28 the run had moved such an end out by its own rounding alone, the engine got it so,
    ///   and an engine or the run itself called that model and its like infeasible. Now rule M1 moves it
    ///   out by four units of the terms for the run (`tighten(row:column:coefficient:)`), and the engine
    ///   gets the nearer of the two: what is out by δ is paid at the cost of the column, and on
    ///   seed 68983 the four units were 9e-6 of an optimum of 1.14 where the half units are 4e-7. It holds
    ///   every value that the column has in the numbers as typed, or misses it by no more than
    ///   `coarseEnd` in a row (`the_engines_end_holds` in `verification/lean/OpenEnds.lean`). An end
    ///   that another rule noted is known to `known` alone, and the working bound is most often nearer
    ///   than that: the singleton rows and the doubleton equations move an end out by what the run
    ///   rounded, the latter by a part of what its numbers leave open as well.
    /// - **The bound that the column had**, where the run kept it (`PlainEnd.isKept`). An end that is
    ///   better by less than it is known to is none to the run, and none to the engine. Handed on,
    ///   0.010101020000009148 for the own bound 0.01010102 of a column was multiplied by 1e8 in a
    ///   presolve of the reduced problem, whose whole column then had to be 2 and not 1: 3.3567 for
    ///   0.4192 (seed 64504).
    ///
    /// The limit was measured on that family (2026-12-25, specification §13.17 item 100 (g)). On all
    /// of its 122,400 models, at a hundredth of the tolerance 16 answers behind `presolve: .reduce`
    /// move, each of them nearer to the exact optimum (the furthest from −7.81 to −3.27), and no
    /// status does; at the whole tolerance 10 more move, by at most 5.1e-8 of the optimum, and none
    /// is lost. Further out, measured on the models that move where every end is handed on as
    /// computed, seed 5911 loses its proof between 3 and 10 tolerances, and seed 94423 its point
    /// between 100 and 1000.
    ///
    /// What the end is still off by in the objective is its cost times what it is known to
    /// (`the_end_as_computed_is_worth_what_it_is_known_to` in `verification/lean/KnownEnds.lean`, with
    /// `a_point_misses_by_no_more_than_the_limit` and `never_outside_the_working_end` for the rest).
    /// O(column length) where an end is noted with something it is known to, O(1) elsewhere.
    func handedOnEnd(column j: Int, atUpper: Bool, allowance: Double) -> Double {
        let bound = atUpper ? xu[j] : xl[j]
        guard let end = atUpper ? plainUpperEnds[j] : plainLowerEnds[j], end.written == bound, !end.isKept else {
            return bound
        }
        let plain = placed(column: j, atUpper: atUpper)
        guard end.known > 0 else { return plain }
        if end.known <= coarseEnd / load(ofColumn: j) { return plain }
        // An optimum that stands on this end moves by the cost times the distance: as computed, where that counts.
        if (atUpper ? c[j] < 0 : c[j] > 0) && abs(c[j]) * end.open > allowance { return plain }
        return atUpper ? Swift.min((plain + end.open).nextUp, bound) : Swift.max((plain - end.open).nextDown, bound)
    }

    /// Gives every continuous column whose working bound stands moved outward (`notePlainEnd`)
    /// the end it was moved out from, as the bound that the engine gets
    /// (`handedOnEnd(column:atUpper:)`). In modes `.boundsOnly` and `.reduceMILP`.
    /// `runPasses(stop:)` calls it once the passes have ended, after `releaseHeldEnds()`: no
    /// rule reads a bound after it.
    ///
    /// The run works with every end moved outward, so that nothing it reads from one cuts off a
    /// point (`steps_lose_no_point` in `verification/lean/PlainEnds.lean`), and rule P2 frees the
    /// side of a row that those bounds imply. An engine that is given the outward ends beside
    /// the freed sides has points that the model does not have: an end that is out by δ is worth
    /// δ times the column's cost (`an_end_moved_out_costs_its_distance_times_the_cost`). A column
    /// that costs 3e14, pinned by `−0.005·x3 + 3·x0 = 12` once x0 was known to be 4, stood out
    /// by 3.55e-13, one unit in the last place of 12 over 0.005, and the default search answered
    /// "optimal" 29398.06 where the optimum is 29504.64 (seed 34218 of the family in
    /// `ReviewMPR03GroupTests`; about 50 of its 122,400 models; specification §13.17 item 100).
    /// The end as the numbers give it is the model's own there (`a_pinned_column_has_one_value`),
    /// and elsewhere it is within the rounding of one end of it: what the engine's tolerance then
    /// has to cover is that rounding, which it does, and no longer a distance times a cost
    /// (`a_box_as_computed_holds_every_point_within_its_rounding`, `the_objective_moves_by_at_most`).
    /// HiGHS's search works with the end of a continuous column as computed too (the pick of
    /// 2026-12-14: where it is a question of the domain, HiGHS's choice).
    ///
    /// The box only shrinks by this, so a side that P2 freed stays implied
    /// (`redundant_survives_tightening`, `handing_on_changes_no_optimum`).
    ///
    /// In mode `.reduceMILP` the reduced problem had such ends as well, and the search behind
    /// `presolve: .reduce` answered −15.52 for −9.3 (seed 47958) and −7.81 for −3.27 (69954) until
    /// 2026-12-25, when they were handed on there too (item 100 (g)).
    ///
    /// Two ends that pass each other are one value, their midpoint: the rounding of the run is
    /// all that lies between them, since an end that is known less well than a hundredth of the
    /// tolerance is not noted (mode `.boundsOnly`) or is moved out by what it is known to first
    /// (mode `.reduceMILP`), and the midpoint is as near to every point as either end
    /// (`the_midpoint_is_near_every_point`). The crossing is not compared with what the two ends
    /// are known to. O(noted ends), plus one walk of each column that is noted.
    mutating func handOnPlainEnds() {
        // (candidate of rep-reduce21, `objectiveAllowance()` below)
        guard !plainLowerEnds.isEmpty || !plainUpperEnds.isEmpty else { return }
        let columns = Set(plainLowerEnds.keys).union(plainUpperEnds.keys).sorted()
        let allowance = objectiveAllowance()
        for j in columns where columnActive[j] && !isInteger[j] {
            var lower = handedOnEnd(column: j, atUpper: false, allowance: allowance)
            var upper = handedOnEnd(column: j, atUpper: true, allowance: allowance)
            guard lower != xl[j] || upper != xu[j] else { continue }
            if lower > upper {
                let one = 0.5 * (lower + upper)
                (lower, upper) = (one, one)
            }
            setBounds(column: j, lower: lower, upper: upper)
        }
        plainLowerEnds = [:]
        plainUpperEnds = [:]
    }

    /// Gives every column of `heldEnds` the bounds it hands on. `runPasses(stop:)` calls it
    /// once the passes have ended: no rule reads a bound after it. What a row that P2 freed
    /// was judged by is not loosened by this (a leaning row is not freed), and
    /// `rowsWithAFreedSideThatNoLongerHolds()` judges the bounds this leaves.
    mutating func releaseHeldEnds() {
        let held = heldEnds.sorted { $0.key < $1.key }
        heldEnds = [:]
        for (column, ends) in held {
            setBounds(column: column, lower: ends.lower ?? xl[column], upper: ends.upper ?? xu[column])
        }
    }

    /// `xlDoubt`, `xuDoubt` and `heldEnds` for column `j` as its bounds move to `lower`,
    /// `upper`. A side that does not move keeps what is known of it. A side that takes the
    /// place of the other one (a rule fixes the column at one of its bounds) takes over what
    /// is known of that one, turned (`EndDoubt.turned`), and where that bound is not handed
    /// on, neither is this one. Any other value is the caller's own number: nothing is known
    /// against it, and it is handed on.
    private mutating func whatIsKnownFollows(column j: Int, lower: Double, upper: Double) {
        let lowerMoves = lower != xl[j]
        let upperMoves = upper != xu[j]
        if !xlDoubt.isEmpty {
            let doubt = (lower: xlDoubt[j], upper: xuDoubt[j])
            if lowerMoves { xlDoubt[j] = lower == xu[j] ? doubt.upper.turned : EndDoubt() }
            if upperMoves { xuDoubt[j] = upper == xl[j] ? doubt.lower.turned : EndDoubt() }
        }
        if let held = heldEnds[j] {
            var now = held
            if lowerMoves { now.lower = lower == xu[j] && held.upper != nil ? held.lower ?? xl[j] : nil }
            if upperMoves { now.upper = upper == xl[j] && held.lower != nil ? held.upper ?? xu[j] : nil }
            heldEnds[j] = now == HeldEnds() ? nil : now
        }
    }

    /// Removes column `column` from the problem and from the activity: its contribution to
    /// every row becomes that of the bounds `[0, 0]`, which is nothing. The caller has moved
    /// the column's value into the bounds of its rows first (`rowShift` records how much; for
    /// a column that left with its range, `rlWidening` and `ruWidening` do, side by side), so
    /// that for an active row the activity over the active columns compares with `rl`, `ru`
    /// as they stand. `xl`, `xu` keep the bounds the column left with. The one place where
    /// `columnActive` turns false. O(column length).
    mutating func deactivate(column: Int) {
        precondition(columnActive[column], "deactivate: the column was removed before")
        moveInActivity(column: column, to: (0, 0))
        columnActive[column] = false
    }

    // MARK: - Substitution: the one place where arithmetic changes a row bound

    /// Below this magnitude of a product `fl(a·v)` the remainder that FMA returns for it may
    /// itself be rounded: 2⁻⁹⁶⁸.
    ///
    /// The remainder `a·v − fl(a·v)` is a multiple of the product of the two last places,
    /// 2^(e_a + e_v − 104), and a double holds it exactly when that is at least the least
    /// positive double, 2⁻¹⁰⁷⁴: e_a + e_v ≥ −970. A product of magnitude 2⁻⁹⁶⁸ or more has
    /// e_a + e_v ≥ −970 (|a·v| < 2^(e_a + e_v + 2), and the rounding of the product moves it
    /// by less than a factor 2). Below it `substitute` adds the least positive double to the
    /// remainder: FMA rounds the remainder by at most half of that.
    static let exactRemainderFloor = CoreConstants.exactRemainderFloor

    /// Takes one entry of a column that leaves the problem with a value out of a row: the
    /// row `row` has the entry `coefficient`, the column is fixed at `value`, and the product
    /// leaves both bounds of the row.
    ///
    ///     rl ← fl(rl − p),   ru ← fl(ru − p)   with p = fl(coefficient·value)
    ///     rowShift += |p|,   rowCount −= 1
    ///
    /// and the rounding of it goes into `rlRounding[row]`, `ruRounding[row]`, in magnitude:
    ///
    /// - what p rounds away of the product, `coefficient·value − p`, which FMA gives exactly
    ///   (below `exactRemainderFloor`, where it may round the remainder itself, the least
    ///   positive double is added; a coefficient or a value of 0 has the exact product 0);
    /// - what each difference rounds away, `(bound − p) − fl(bound − p)`, by an error-free
    ///   sum (Knuth's two-sum), each side for itself.
    ///
    /// The stored bound is then within the accumulated number of the model's bound less the
    /// exact products. A substitution of exact data (integers, dyadic fractions, a value of
    /// 0, a stored zero) adds nothing, so its row keeps 0. The accumulated number is a sum
    /// of magnitudes in doubles: a term that enters 0 enters exactly, and every later sum
    /// is rounded up (`nextUp`), so the number is never below the true sum, however many
    /// terms it has. It can be above it by a relative 2⁻⁵² or so per term, which nothing
    /// notices.
    ///
    /// Sides and values that are not finite:
    ///
    /// - with a finite product, a side at ∓∞ stays there (`∞ − p` is that infinity) and
    ///   has nothing to round: its number is not touched;
    /// - a product that is not finite (an overflow, an infinite value, `0·∞`) gives the
    ///   bounds what the arithmetic gives: a finite side goes to ∓∞ or becomes NaN, and so
    ///   does an infinite side that meets the same infinity (`∞ − ∞` is NaN, as it was
    ///   in the inline code). Both numbers of the row are then set to `+∞`, whatever the
    ///   sides were;
    /// - a difference that overflows with a finite product makes the number of its side
    ///   `+∞`.
    ///
    /// `+∞` reads "not known": P3 takes no such row, and the empty-row check judges such a
    /// side by its relative tolerance alone. No NaN ever enters the two arrays.
    ///
    /// **This is the one place where arithmetic changes a row bound.** `fixedColumns()` and
    /// `forcingRows()` call it for every entry of a column they substitute; P2 sets a side
    /// to ∓∞ through `relax(row:side:)`, which rounds nothing; and nothing else can write
    /// `rl` or `ru`, which are `private(set)`. A later rule that substitutes a
    /// column calls this method for each entry of the column in an active row. A later rule
    /// that changes a row bound by other arithmetic (P5 widens a row by a column's range)
    /// either goes through a method here that accumulates its own remainders in the same
    /// way, or it must keep its rows from P3: a row bound whose rounding is not in these
    /// arrays makes P3's test blind at the size it judges. The empty-row check reads the two
    /// arrays as well (`emptyRowTolerance(row:side:)`): what a row with no column left may
    /// miss by is the accounted rounding of its bound and a floor, so a rounding that is not
    /// accounted here would be read as a violation.
    ///
    /// The bounds, `rowShift` and `rowCount` are bit for bit what the two rules computed
    /// inline before this method existed. Counts nothing and does not set `changed`: the
    /// rule that calls it does both, and moves the column's cost and removes the column.
    /// O(1), no allocation.
    ///
    /// `valueRounding` (MPR-03.5): how far `value` may be from the number it stands for,
    /// where it is itself a rounded result (the doubleton equations hand in the quotient
    /// `b / a_j`). `|coefficient|` times it goes into both numbers of the row with the
    /// product's own rounding. 0, the default, is every caller before that rule: for them
    /// nothing changes, bit for bit.
    ///
    /// - Precondition: the row is active.
    mutating func substitute(row: Int, coefficient: Double, value: Double, valueRounding: Double = 0) {
        precondition(rowActive[row], "substitute: nothing moves into the bounds of a removed row")
        let product = coefficient * value
        rowShift[row] += Swift.abs(product)
        rowCount[row] -= 1
        guard product.isFinite else {
            rl[row] -= product
            ru[row] -= product
            rlRounding[row] = .infinity
            ruRounding[row] = .infinity
            return
        }
        let productRounding = Self.productRounding(
            product, coefficient: coefficient, value: value, valueRounding: valueRounding)
        Self.subtract(product, rounding: productRounding, from: &rl[row], accumulated: &rlRounding[row])
        Self.subtract(product, rounding: productRounding, from: &ru[row], accumulated: &ruRounding[row])
    }

    /// What the double `product` rounds away of coefficient·value, in magnitude, and with it
    /// what `value` may itself be off by (`valueRounding`) times the coefficient.
    private static func productRounding(
        _ product: Double, coefficient: Double, value: Double, valueRounding: Double
    ) -> Double {
        var rounding = Swift.abs((-product).addingProduct(coefficient, value))
        if Swift.abs(product) < Self.exactRemainderFloor && coefficient != 0 && value != 0 {
            rounding += Double.leastNonzeroMagnitude
        }
        if valueRounding != 0 {
            // Not below the true sum: the product and the sum each rounded up.
            rounding = (rounding + (Swift.abs(coefficient) * valueRounding).nextUp).nextUp
        }
        return rounding
    }

    /// What `substitute(row:coefficient:value:valueRounding:)` would add to the rounding
    /// number of a side that is at `bound`: the two magnitudes it accumulates there, summed.
    /// `+∞` where the product or the difference is not finite. Changes nothing; the
    /// doubleton equations ask it before they write (§7.8, `.precision`).
    ///
    /// - Precondition: `bound` is finite.
    static func shiftRounding(bound: Double, coefficient: Double, value: Double, valueRounding: Double) -> Double {
        let product = coefficient * value
        guard product.isFinite else { return .infinity }
        var side = bound
        var accumulated = 0.0
        subtract(
            product, rounding: productRounding(product, coefficient: coefficient, value: value, valueRounding: valueRounding),
            from: &side, accumulated: &accumulated)
        return accumulated
    }

    /// One side of `substitute`: `bound ← fl(bound − product)`, and for a finite side the
    /// magnitudes of the product's rounding and of the difference's go into `accumulated`.
    private static func subtract(
        _ product: Double, rounding productRounding: Double, from bound: inout Double, accumulated: inout Double
    ) {
        let before = bound
        let after = before - product
        bound = after
        // A side at ∓∞ stays there and has nothing to round.
        guard before.isFinite else { return }
        guard after.isFinite else {
            accumulated = .infinity
            return
        }
        // Knuth's two-sum of `before` and `−product`: `after + lost` is their exact sum.
        let partner = after - before
        let lost = (before - (after - partner)) + (-product - partner)
        accumulate(productRounding, into: &accumulated)
        accumulate(Swift.abs(lost), into: &accumulated)
    }

    /// Adds a magnitude to an accumulated rounding without ever leaving it below the true
    /// sum: 0 adds nothing, a first term enters exactly, any later sum is rounded up, and
    /// what is not finite (a NaN too) makes it `+∞`.
    private static func accumulate(_ magnitude: Double, into sum: inout Double) {
        guard magnitude.isFinite else {
            sum = .infinity
            return
        }
        if magnitude == 0 { return }
        if sum == 0 {
            sum = magnitude
            return
        }
        let total = sum + magnitude
        sum = total.isFinite ? total.nextUp : .infinity
    }

    /// Takes a column that leaves the problem with its whole range out of a row (rule P5,
    /// slack column singletons): the row `row` has the entry `coefficient` in a column whose
    /// working bounds are `lower ≤ upper`, and the row is widened by that range,
    ///
    ///     a > 0:   rl ← fl(rl − fl(a·upper)),   ru ← fl(ru − fl(a·lower))
    ///     a < 0:   rl ← fl(rl − fl(a·lower)),   ru ← fl(ru − fl(a·upper))
    ///     rlWidening += |fl(a·bound)| of the lower side,   ruWidening += that of the upper side
    ///     (each where the side and the product are finite),   rowCount −= 1
    ///
    /// Each side is one product and one difference, and their rounding goes into
    /// `rlRounding[row]`, `ruRounding[row]` exactly as `substitute(row:coefficient:value:)`
    /// accounts its own (the same code, `subtract`): the remainder of the product by FMA
    /// (plus the least positive double below `exactRemainderFloor`), the remainder of the
    /// difference by an error-free sum, in magnitude, the sum rounded up. So rule P3's
    /// measure E stays true of a widened row. A widening of exact data adds nothing.
    ///
    /// Sides and bounds that are not finite, and no NaN from them:
    ///
    /// - a side of the row that is not finite stays as it is: no arithmetic is done on it
    ///   (so no `∞ − ∞`), and its number is not touched;
    /// - an infinite bound of the column sends a finite side to the infinity that
    ///   `bound − a·(±∞)` is, the side's own (`rl` to −∞, `ru` to +∞) for `lower < +∞` and
    ///   `upper > −∞`; the side is then infinite exactly, as after `relax(row:side:)`, and
    ///   its number becomes 0. `a·(±∞)` is never `0·∞`: the coefficient is not 0;
    /// - a product of two finite factors that overflows gives the side what the arithmetic
    ///   gives (∓∞) and makes its number `+∞`, as in `substitute`.
    ///
    /// Each side keeps the magnitude of its own product, in `rlWidening[row]` and
    /// `ruWidening[row]`: what the widening moved into that side, the size the empty-row
    /// check and P1's verdict read for that side (`shift(row:side:)`: P1 scales its
    /// tolerance by it; the empty-row check takes its relative limit and the side's rounding
    /// floor from it, and adds the rounding accounted above). `rowShift`
    /// is not touched: it is the number of both sides, and a widening by s in [0, 1e10]
    /// moves 1e10 into one side and nothing into the other, which must go on being judged
    /// at the size it had (fix cycle of PRE-10, defect A: one number for both sides let
    /// `0 ≤ −200` pass at a tolerance of 1000). A column with equal bounds moves the same
    /// product into both sides, and each side then reads what `substitute` would have
    /// written to `rowShift`. A side that is or becomes infinite keeps nothing: no bound is
    /// left on it to judge. The row's activity loses the column when the caller removes it
    /// (`deactivate(column:)`).
    /// Counts nothing and does not set `changed`: the rule does. O(1), no allocation.
    ///
    /// - Precondition: the row is active; `coefficient` is finite and not 0.
    mutating func widen(row: Int, coefficient: Double, lower: Double, upper: Double) {
        precondition(rowActive[row], "widen: nothing moves into the bounds of a removed row")
        precondition(coefficient.isFinite && coefficient != 0, "widen: the entry of a slack is finite and not 0")
        // The lower side loses the largest a·x of the column's range, the upper side the smallest.
        let forLower = coefficient > 0 ? upper : lower
        let forUpper = coefficient > 0 ? lower : upper
        let movedLower = Self.widen(&rl[row], coefficient: coefficient, columnBound: forLower, accumulated: &rlRounding[row])
        let movedUpper = Self.widen(&ru[row], coefficient: coefficient, columnBound: forUpper, accumulated: &ruRounding[row])
        rlWidening[row] += movedLower
        ruWidening[row] += movedUpper
        rowCount[row] -= 1
    }

    /// One side of `widen(row:coefficient:lower:upper:)`: `bound ← fl(bound − fl(a·columnBound))`
    /// with the rounding of both operations accumulated as `subtract` does. Returns the
    /// magnitude of the product where it is finite and was taken off a finite side, else 0.
    private static func widen(
        _ bound: inout Double, coefficient: Double, columnBound: Double, accumulated: inout Double
    ) -> Double {
        // A side that is not finite stays as it is: no arithmetic, so no ∞ − ∞.
        guard bound.isFinite else { return 0 }
        guard columnBound.isFinite else {
            // The column has no bound there: the side is infinite from here on, exactly.
            bound -= coefficient * columnBound
            accumulated = 0
            return 0
        }
        let product = coefficient * columnBound
        guard product.isFinite else {
            bound -= product
            accumulated = .infinity
            return 0
        }
        var productRounding = Swift.abs((-product).addingProduct(coefficient, columnBound))
        if Swift.abs(product) < Self.exactRemainderFloor && columnBound != 0 {
            productRounding += Double.leastNonzeroMagnitude
        }
        Self.subtract(product, rounding: productRounding, from: &bound, accumulated: &accumulated)
        return Swift.abs(product)
    }

    /// A side of a row.
    enum RowSide: Sendable, Equatable {
        /// The side of `rl`.
        case lower
        /// The side of `ru`.
        case upper
    }

    /// The magnitude that was moved into one bound of row `row`: what substituted columns
    /// moved into both bounds (`rowShift`) and what widenings moved into that bound alone
    /// (`rlWidening` for the lower side, `ruWidening` for the upper side). The size a
    /// verdict on that side of the row reads: P1's verdict scales its tolerance by it
    /// (`activityVerdictTolerance(row:atMinimum:)`), and the empty-row check takes from it
    /// the relative limit of its tolerance and the side's rounding floor
    /// (`emptyRowTolerance(row:side:)`). For a row that no widening touched it is
    /// `rowShift[row]`, bit for bit, on both sides. O(1).
    func shift(row: Int, side: RowSide) -> Double {
        rowShift[row] + (side == .lower ? rlWidening[row] : ruWidening[row])
    }

    /// Relaxes one side of row `row` to its infinity: `rl ← −∞` or `ru ← +∞`. For a rule
    /// that has found that the side cannot bind (P2). The only way to write a row bound
    /// besides `substitute(row:coefficient:value:)`.
    ///
    /// The side's rounding number becomes 0: the bound is ∓∞ exactly from here on, and
    /// nothing of the model's bound, rounded or not known, is left in it. The other side
    /// and its number, `rowShift` and the counts are not touched. Records nothing and does
    /// not set `changed`: the rule that calls it does. O(1).
    mutating func relax(row: Int, side: RowSide) {
        switch side {
        case .lower:
            rl[row] = -.infinity
            rlRounding[row] = 0
        case .upper:
            ru[row] = .infinity
            ruRounding[row] = 0
        }
    }

    /// Tightens one side of row `row` to `bound`: `rl ← bound` or `ru ← bound`, and adds
    /// `rounding` to that side's rounding number. For a rule that replaces an end of a row
    /// by a tighter one it computed itself (P7: an end of a duplicate row over the ratio of
    /// the two rows). `rounding` is a bound on the distance of `bound` from the exact end
    /// it stands for, so that the side's number goes on being what its readers take it
    /// for (rule P3, the singleton-row rule, the empty-row check).
    ///
    /// It is added as `substitute` adds its remainders: 0 adds nothing, a first term
    /// enters exactly, a later sum is rounded up, and an amount that is not finite makes
    /// the number `+∞`. The number the side had before stays in the sum, although the end
    /// it was the rounding of is gone: the result is an upper bound of what the new end
    /// carries, not the least one.
    ///
    /// The other side and its number, `rowShift`, the widening magnitudes and the counts
    /// are not touched. Records nothing and does not set `changed`: the rule that calls it
    /// does. O(1).
    ///
    /// - Precondition: the row is active, and `bound` is not looser than the end it
    ///   replaces (`bound ≥ rl` for the lower side, `bound ≤ ru` for the upper one).
    mutating func tighten(row: Int, side: RowSide, to bound: Double, rounding: Double) {
        precondition(rowActive[row], "tighten: a removed row has no end to tighten")
        switch side {
        case .lower:
            precondition(bound >= rl[row], "tighten: the new lower end is below the old one")
            rl[row] = bound
            Self.accumulate(rounding, into: &rlRounding[row])
        case .upper:
            precondition(bound <= ru[row], "tighten: the new upper end is above the old one")
            ru[row] = bound
            Self.accumulate(rounding, into: &ruRounding[row])
        }
    }

    // MARK: - Rules 6 and 1: integer bound rounding, fixed columns

    /// How close to an integer a bound of an integer column must lie to be read as that
    /// integer instead of being rounded inward. The larger of two terms:
    ///
    /// - the feasibility tolerance of the run: a whole value that misses the bound by no more
    ///   is one the search admits (`IncumbentRule`), so it is kept
    ///   (`ceil_round_keeps_admitted_point` in `verification/lean/BoundTightening.lean`). It is
    ///   the pick of HiGHS (`ceil(lower − feastol)`) and that of rule M1
    ///   (`boundTighteningSnap`). With the second term alone, the snap until 2026-12-23, a lower
    ///   bound of 9e-8 became 1 while a row could still be missed by 9e-8: the answer, 6, was
    ///   the optimum of neither reading of the model, 4 within the tolerance and none without;
    /// - 1e-9 relative, which absorbs the rounding error of a bound computed from a singleton
    ///   row, but never more than the integrality tolerance. The relative term alone is a whole
    ///   unit at |bound| = 1e9; an integral bound of that size then moved outward by a unit or
    ///   more on every pass.
    func integerSnap(_ bound: Double) -> Double {
        Swift.max(feasibility, Swift.min(1e-9 * Swift.max(1, Swift.abs(bound)), integrality))
    }

    /// The value column `column` may leave the problem with, where a rule of a mode that
    /// removes is about to take it at `value` (MPR-01.4: an integer column leaves only at
    /// a whole value). A continuous column: `value`, unchanged; a problem without integer
    /// columns is never asked anything. An integer column: the nearest whole number where
    /// `value` lies within `integerSnap(value)` of it, the judgement of integer rounding
    /// (rule 6), so that a model is judged alike with that rule among the rules and
    /// without; `nil` otherwise, and what follows is the caller's, by path:
    ///
    /// - `fixedColumns()`: the run is infeasible (equal bounds that are not whole leave no
    ///   mixed-integer point: `fixed_fractional_no_mfeasible` in
    ///   `verification/lean/MILPReduction.lean`);
    /// - `forcingRows()`: the row is left alone (exactly forcing, it leaves no point:
    ///   `forcing_up_fractional_no_mfeasible`, and the engine finds that; within a slack
    ///   "no point" is not proved);
    /// - `dominatedColumns()` and `emptyColumns()`: the column is not taken and stays in
    ///   the problem (`leave_alone_keeps_opt` in `BoundRulesAsBounds.lean`; "infeasible"
    ///   would be false there, and fixing at the fraction loses the optimum:
    ///   `fix_at_fractional_l_loses_optimum`).
    ///
    /// A whole value comes back as it is, bit for bit. A value within the snap leaves at
    /// the whole number, up to the snap away from the bound the rule read: what that costs
    /// a row is `MILPReduction.lean`, G4 (b) and (c). The snap is `integerSnap`'s, not
    /// `Tolerances.integrality`: a value between the two (2 + 5e-7, at the default
    /// tolerances) is not whole here, as it is not for rule 6. O(1).
    func leavingValue(column: Int, _ value: Double) -> Double? {
        guard isInteger[column] else { return value }
        let whole = value.rounded()
        return Swift.abs(value - whole) <= integerSnap(value) ? whole : nil
    }

    /// Rule 6 (where `.integerRounding` is in `rules`), plus the consistency check every column
    /// needs, which no rule set switches off. Returns a reason on failure.
    ///
    /// Bounds that cross within the tolerance make one value, their midpoint. For a column
    /// that stands for others which left through a doubleton equation the value is moved to
    /// where none of them leaves its bounds by more than the tolerance (`withinLoad`): half a
    /// gap of 1e-7 is 0.05 of such a column behind a growth of 1e6. (What asked for the
    /// other end is a row of the problem, which is then missed by at most the gap times its
    /// entry.)
    mutating func normalizeBounds(_ j: Int) -> String? {
        if isInteger[j] && rules.contains(.integerRounding) {
            var rounds = 0
            var lower = xl[j]
            var upper = xu[j]
            if lower > -.infinity {
                let rounded = (lower - integerSnap(lower)).rounded(.up)
                if rounded != lower { lower = rounded; rounds += 1 }
            }
            if upper < .infinity {
                let rounded = (upper + integerSnap(upper)).rounded(.down)
                if rounded != upper { upper = rounded; rounds += 1 }
            }
            if rounds > 0 {
                setBounds(column: j, lower: lower, upper: upper)
                record(nil, rule: .integerRounding, boundsTightened: rounds)
            }
        }
        if xl[j] > xu[j] {
            let oneValue = !CompiledLP.boundsCross(lower: xl[j], upper: xu[j], tolerance: feasibility)
            if (!isInteger[j] || !rules.contains(.integerRounding)) && oneValue {
                // Bounds that cross by no more than the feasibility tolerance, as an absolute
                // number, describe a fixed column: the package's one definition of crossed
                // (`CompiledLP.boundsCross`; the rule of HiGHS, since 2026-12-14: until then
                // the tolerance was relative to the bound). These are bounds the model gives
                // crossed, or that a rule other than the singleton rows left so: a singleton
                // row that asks for a value outside the bounds is judged in its own rule and
                // leaves no crossing (`singletonRows()`). One of the two places where a
                // working bound loosens (the other is that rule, where the column takes the
                // row's value): the midpoint is half the gap, at most half the tolerance,
                // outside the box the rules judged before (what that means for a row P2
                // removed is in `PresolveRules+RedundantRows.swift`). The midpoint is v0.1's
                // value.
                let middle = withinLoad(column: j, 0.5 * (xl[j] + xu[j]))
                setBounds(column: j, lower: middle, upper: middle)
            } else {
                return "column \(lp.names.column(j)) has lower bound \(xl[j]) above upper bound \(xu[j])"
            }
        }
        return nil
    }

    /// Rules 6 and 1 over the active columns: integer rounding, then — where columns may be
    /// removed — a fixed column is substituted into the bounds of its rows
    /// (`substitute(row:coefficient:value:)`: the bounds, `rowShift`, the count and the
    /// rounding), its cost moves to `c0` and it is removed. Returns a reason on failure.
    ///
    /// An integer column leaves at a whole value only (MPR-01.4, `leavingValue`): fixed
    /// within the snap of a whole number, it is fixed at that number first and leaves
    /// there; fixed at any other value, the run is infeasible, with a reason that names the
    /// column and the value. With `.integerRounding` among the rules the rounding above
    /// has said both already; this is the same judgement without that rule.
    mutating func fixedColumns() -> String? {
        let n = lp.n
        for j in 0..<n where columnActive[j] {
            let before = (xl[j], xu[j])
            if let reason = normalizeBounds(j) { return reason }
            if before != (xl[j], xu[j]) { changed = true }
            guard removing, rules.contains(.fixedColumns), xl[j] == xu[j] else { continue }
            guard let value = leavingValue(column: j, xl[j]) else {
                return "integer column \(lp.names.column(j)) is fixed at \(xl[j]), which is not a whole number"
            }
            if value != xl[j] { setBounds(column: j, lower: value, upper: value) }
            for entry in entries(ofColumn: j) where rowActive[Int(entry.row)] {
                substitute(row: Int(entry.row), coefficient: entry.value, value: value)
            }
            c0 += c[j] * value
            deactivate(column: j)
            removedValue[j] = value
            record(.fixedColumn(column: j, value: value), rule: .fixedColumns)
            changed = true
        }
        return nil
    }

    // MARK: - Rule 2: singleton rows

    /// The bounds that a row with one active column gives that column, whose entry in the
    /// row is `coefficient`: the row's bounds over the coefficient (§7.2 P3 has the rule),
    ///
    ///     a > 0:   rl / a ≤ x ≤ ru / a          a < 0:   ru / a ≤ x ≤ rl / a
    ///
    /// each widened outward where substitution has rounded the row bound by enough to be a
    /// range of the column.
    ///
    /// A row bound that substitution has rounded is known only to within its rounding
    /// number E (`rlRounding`, `ruRounding`), and the quotient makes that a range E/|a| of
    /// the column, which a small coefficient makes large. In `0.7·z + 1e-12·x ≥ fl(0.7·3)`
    /// with z fixed at 3 the bound left is 0 with E = 2.2e-16; the row really says
    /// x ≥ −2.2e-4, and x ≥ 0 would cut off feasible points (which P3 then carries to other
    /// columns: with x ≥ 0 and y ≥ 0 the row `x + y ≤ 0` is forcing). Where the model's own
    /// numbers leave more than `coarseEnd` of the column open after a cancellation, that is
    /// in E too (`sideRounding(row:side:coefficient:)`).
    ///
    /// The gate. A side is widened only when its E is a range of the column by P3's own
    /// measure, the ρ of a row with this one column:
    ///
    ///     E  >  `forcingRangeRatio` × (|a| × max(1, |plain quotient|))
    ///
    /// in that order: the product in the brackets is about the larger of |a| and
    /// |row bound|, a number of the row's own size. (With `1e-10·|a|` first, a coefficient
    /// below 2.2e-298 gives a subnormal that rounds by up to a factor of 2: for a = 2.96e-314
    /// and a quotient of 1e300 the gate came out as 4.94e-24 where it is 2.96e-24.)
    ///
    /// Then the side is moved out by E and the difference and the quotient are rounded
    /// outward (`nextDown`, `nextUp`), so that the column bound is never inside the true
    /// one; it can be outside it by twice E/|a| and the two roundings, which keeps every
    /// rule that reads the bound sound (an activity bound over a wider box is a weaker
    /// one). An E of `+∞` ("not known") gives no bound on that side.
    ///
    /// A quotient that is not finite. Over a side at ∓∞ it is that infinity, or the other
    /// one over a negative coefficient, and there is nothing to widen. Where a finite side
    /// over the coefficient overflows (`1e-5` over `1e-320`) the measure is taken as what
    /// it stands for, |a|·|quotient| = |row bound|: E at or below 1e-10·|row bound| leaves
    /// the plain quotient, the infinity that says no double satisfies the row. (The
    /// product as written is ∞ there, a gate that no E is above.)
    /// Above that the side is widened like any other. A widened quotient that still
    /// overflows on the inner side is rounded outward to the largest finite double of its
    /// sign, which is a true bound and all a double can say; one that overflows on the
    /// outer side is no bound.
    ///
    /// At or below the gate, and with E = 0, the bound is the plain quotient, bit for bit
    /// what v0.1 computes. Why the gate is there: widened whenever E is above 0, an
    /// equation's two bounds are no longer equal, and its column is a range of four ulps
    /// where it was a fixed column that the next pass substitutes. Any substituted product
    /// that is not exact does that: row REGEN202 of stocfor1 (`STATE202 = 0.22591822`,
    /// E = 2.9e-18, a tenth of an ulp of the bound) and row 51027 of beaconfd
    /// (`−100·x = −113.5`, E = 3.6e-15) lose their fixed columns, and the rule stops removing
    /// what it is there to remove. What the gate gives up: below it the plain quotient can
    /// be inside the true bound by E/|a|, at most 1e-10·max(1, |bound|) of the column. That
    /// is what P3 gives up of a column by design (`forcingRangeRatio` says why that much is
    /// the rounding of the column's own bound and not a tolerance on the model), so the two
    /// rules treat a distance of that size alike.
    ///
    /// No new tolerance: the constant is P3's `forcingRangeRatio`, with its reason.
    ///
    /// O(1).
    ///
    /// - Precondition: `coefficient` is not 0.
    func singletonBounds(row: Int, coefficient: Double) -> (lower: Double, upper: Double) {
        let fromLower = Self.singletonBound(
            rl[row], rounding: sideRounding(row: row, side: .lower, coefficient: coefficient), side: .lower,
            coefficient: coefficient)
        let fromUpper = Self.singletonBound(
            ru[row], rounding: sideRounding(row: row, side: .upper, coefficient: coefficient), side: .upper,
            coefficient: coefficient)
        // Dividing by a negative coefficient turns the row round: its upper side bounds the
        // column from below.
        return coefficient > 0 ? (fromLower, fromUpper) : (fromUpper, fromLower)
    }

    /// One side of a row over `coefficient`, for `singletonBounds(row:coefficient:)`, which
    /// has the rule: `bound` is the side (`rl` for `.lower`, `ru` for `.upper`) and
    /// `rounding` its rounding number E. The result is the plain quotient unless E is above
    /// the gate; then the side is moved out by E, and the difference and the quotient are
    /// rounded outward. Outward for the quotient is down where it bounds the column from
    /// below (the lower side over a positive coefficient, the upper side over a negative
    /// one) and up where it bounds it from above.
    ///
    /// A function of its four arguments, so that the edges of the gate can be tested at
    /// values `substitute` does not produce (an E of `+∞` beside a finite side).
    ///
    /// O(1).
    ///
    /// - Precondition: `coefficient` is not 0, and `rounding` is not NaN (the two arrays
    ///   never hold one).
    static func singletonBound(_ bound: Double, rounding: Double, side: RowSide, coefficient: Double) -> Double {
        let plain = bound / coefficient
        if rounding == 0 { return plain }
        // The gate: the ratio times |a|·max(1, |quotient|), that product first (it is of
        // the size of the row; 1e-10·|a| first can be subnormal and round by a factor of
        // 2). Where the quotient is not finite the product is taken as the |bound| it
        // stands for: as written it is ∞. (An infinite side gives the gate ∞ and the
        // plain quotient.)
        let size = Swift.max(1.0, Swift.abs(plain))
        let gate =
            size.isFinite
            ? Self.forcingRangeRatio * (Swift.abs(coefficient) * size)
            : Self.forcingRangeRatio * Swift.abs(bound)
        if rounding <= gate { return plain }
        // The side as far out as its rounding allows: down for `rl`, up for `ru`.
        let moved = side == .lower ? (bound - rounding).nextDown : (bound + rounding).nextUp
        let quotient = moved / coefficient
        let boundsFromBelow = (side == .lower) == (coefficient > 0)
        return boundsFromBelow ? quotient.nextDown : quotient.nextUp
    }

    /// A row with one active column is a bound on that column
    /// (`singletonBounds(row:coefficient:)`: the row's bounds over the coefficient, widened
    /// where substitution has rounded them by a range of the column). Where rows may be
    /// removed the row goes and a step remembers which of the column's bounds it tightened,
    /// so that the postsolve can hand the column's reduced cost back to the row; otherwise
    /// the row stays and only the bounds change.
    ///
    /// **A row that asks for a value outside the column's bounds** (the pick of HiGHS: the
    /// owner's decisions of 2026-12-14 on §13.17 items 27 (b) and 37, and, later that day,
    /// on findings F1 and F2 of the closing review of group PRE-16).
    ///
    /// *The column is not fixed* (`xl < xu`). The gap is read in the column's units: the
    /// row's value less the bound it is beyond.
    ///
    /// - Within the feasibility tolerance, as an absolute number, the column takes the
    ///   row's value: the row holds, and the bound (the model's own, or one a rule made) is
    ///   missed by the gap, which is what the engines and HiGHS let a bound be missed by.
    ///   A point within the tolerance of the bounds that holds the row exists exactly then,
    ///   and the row's value is the one that misses the bound least
    ///   (`point_within_tolerance_iff`, `rows_value_misses_the_bound_least` in
    ///   `verification/lean/SingletonRowAgainstABound.lean`). This moves a working bound
    ///   outward, by the gap (what that means for a row removed before is in
    ///   `PresolveRules+RedundantRows.swift`). A column that stands for others which left
    ///   through a doubleton equation misses the bound only by as much as they may miss
    ///   theirs (`withinLoad`), and the rest of the gap is the row's: where the row does not
    ///   hold there, no point holds both within the tolerance (`E4_iff` in
    ///   `verification/lean/DoubletonErrors.lean`), and the run is infeasible.
    /// - Beyond the tolerance, but within `CompiledLP.roundingFloorUnits` units in the
    ///   last place of the bound, and the row holds with the column at the end of its
    ///   bounds as the row with no column left that it is there: the rounding of the data
    ///   (the rounding floor of §4.3). That is more than the tolerance from 2²⁷ on only:
    ///   `0.7·z ≥ 7e11` with z ≤ 1e12 asks for one unit more than 1e12. The column is fixed
    ///   at the end of its bounds, inside them. HiGHS has no such floor and calls that
    ///   model infeasible.
    /// - Beyond both: the run is infeasible, with the wording of a column whose bounds
    ///   cross.
    ///
    /// *The column is fixed* (`xl == xu`, by the model or by a row before). The row has no
    /// column left and is judged as that, in its own units, with the column at its value
    /// (`singletonRowHolds(row:coefficient:at:)`, `emptyRowViolation`: the feasibility
    /// tolerance as an absolute number, or the rounding floor of what the row's terms are
    /// where that is larger, plus the accounted rounding;
    /// `verification/lean/SingletonRowAtTheBoxEnd.lean`). Where it holds, the column stays
    /// at its value; where it does not, the run is infeasible. HiGHS does the same: it
    /// substitutes the fixed column and judges the row that is left.
    ///
    /// What the rule was. Until 2026-12-14 crossed bounds were left to `normalizeBounds`,
    /// which read them as one value, the midpoint, when they crossed by at most
    /// `feasibility·(1 + |lower|)`: `z = 1e8` and `z = 1e8 + 1` made a fixed column, and
    /// `1e6·z = 1e6`, `1e6·z = 1e6 + 0.05` one that missed both rows by 0.025. On
    /// 2026-12-14, for some hours, every such row was judged in its own units with the
    /// column at the end of its bounds, fixed or not: `1000·z ≥ 1000.000001` with z ≤ 1 was
    /// infeasible (missed by 1e-6 of the row, the bound by 1e-9), where the simplex without
    /// presolve and HiGHS answer "optimal", and the interior point and the branch and
    /// bound, which take the presolve's word, answered "infeasible".
    ///
    /// A row whose own bounds cross (`rl > ru`): beyond the package's definition
    /// (`CompiledLP.boundsCross`, the engines' test) the run is infeasible, with P5's
    /// wording; within it the row is the equation the engines read, at the midpoint of the
    /// two bounds it gives.
    ///
    /// An integer column under `.integerRounding` keeps the path it had: its bounds are set
    /// as the row gives them and `normalizeBounds` rounds and judges them.
    ///
    /// In mode `.reduceMILP` with rule M1, once an end of a column has been computed from a row
    /// (`handsOnComputedEnds`), a row left with one column may be handing that end back to the
    /// column it came from: a continuous column then takes an end only as far in as the row's
    /// numbers give it exactly, and keeps its own where that is not better
    /// (`outwardSingletonBounds(row:coefficient:)`; `own_end_kept` in
    /// `verification/lean/SingletonReach.lean`). A row that gives one value still fixes the
    /// column at it, and so does an end that meets the column's other end. But a row that asks
    /// for a value beyond an end of the column by no more than rounding explains
    /// (`roundingReaches(_:row:coefficient:above:)`) asks for that end: the column is fixed
    /// there, and not at the row's value, which is the end with the rounding of the row in it.
    /// Behind an entry of −0.00014 and a side left of a cancellation 0.2999999999979976 was
    /// asked of x6 ≥ 0.3; at a cost of 7e11 that was 1.4 of an objective of 6.45625 (seed 109158
    /// of the family in `ReviewMPR03GroupTests`).
    ///
    /// Returns a reason on failure.
    @discardableResult
    mutating func singletonRows() -> String? {
        guard rules.contains(.singletonRows) else { return nil }
        let m = lp.m
        for i in 0..<m where rowActive[i] && rowCount[i] == 1 {
            // Find the one active column of this row.
            var column = -1
            var coefficient = 0.0
            for entry in entries(ofRow: i) where columnActive[Int(entry.column)] {
                column = Int(entry.column)
                coefficient = entry.value
                break
            }
            guard column >= 0, coefficient != 0 else { continue }
            var (impliedLower, impliedUpper) = singletonBounds(row: i, coefficient: coefficient)
            let outward =
                tightensWhereItRemoves && handsOnComputedEnds && rules.contains(.boundTightening) && !isInteger[column]
                ? outwardSingletonBounds(row: i, coefficient: coefficient) : nil
            // The one value the column takes where the row asks for a value outside its bounds.
            var takes: Double? = nil
            // The ends the row gives as computed, where the ones it gives are moved out, and what
            // each of them is known to.
            var plain: (lower: Double, upper: Double)? = nil
            var known = (lower: 0.0, upper: 0.0)
            if !isInteger[column] || !rules.contains(.integerRounding) {
                // The row's own bounds.
                if impliedLower > impliedUpper {
                    if CompiledLP.boundsCross(lower: rl[i], upper: ru[i], tolerance: feasibility) {
                        return "row \(lp.names.row(i)) has lower bound \(rl[i]) above upper bound \(ru[i])"
                    }
                    let middle = 0.5 * (impliedLower + impliedUpper)
                    impliedLower = middle
                    impliedUpper = middle
                }
                // The row against the bounds of its column. (An end that is not finite is
                // left to `normalizeBounds`, as before.)
                let above = impliedLower > xu[column]
                if above || impliedUpper < xl[column] {
                    let end = above ? xu[column] : xl[column]
                    // (A column that is already at one value is judged below, as a fixed one.)
                    if outward != nil, xl[column] < xu[column],
                        roundingReaches(end, row: i, coefficient: coefficient, above: above)
                    {
                        takes = placed(column: column, atUpper: above)
                    } else if end.isFinite {
                        let asked =
                            above ? Swift.max(end, outward?.lower ?? impliedLower) : Swift.min(end, outward?.upper ?? impliedUpper)
                        let gap = above ? asked - end : end - asked
                        if xl[column] < xu[column] && gap <= feasibility {
                            // A bound that is not a fixed value, missed by no more than the
                            // tolerance in the column's units: the column takes the row's value.
                            // (Another value only for a column that stands for others.)
                            let value = withinLoad(column: column, asked)
                            guard value == asked || singletonRowHolds(row: i, coefficient: coefficient, at: value) else {
                                let (lower, upper) = above ? (asked, end) : (end, asked)
                                return "column \(lp.names.column(column)) has lower bound \(lower) above upper bound \(upper)"
                            }
                            takes = value
                        } else {
                            // A fixed column: the row has no column left, and is judged so.
                            // A bound that is not a fixed value, beyond the tolerance: only
                            // the rounding of the data keeps the row, at most the floor's
                            // units in the last place of the bound, and then the row must
                            // hold at the end of the bounds as the row with no column left
                            // that it is there (so that where the rows stay, mode
                            // `.boundsOnly`, the next pass over this row agrees).
                            let rounding = xl[column] == xu[column] || gap <= CompiledLP.roundingFloorUnits * end.ulp
                            guard rounding, singletonRowHolds(row: i, coefficient: coefficient, at: end) else {
                                let (lower, upper) = above ? (asked, end) : (end, asked)
                                return "column \(lp.names.column(column)) has lower bound \(lower) above upper bound \(upper)"
                            }
                            takes = end
                        }
                    }
                }
            }
            if let takes {
                impliedLower = takes
                impliedUpper = takes
            } else if let outward, impliedLower < impliedUpper, impliedLower < xu[column], impliedUpper > xl[column] {
                plain = (impliedLower, impliedUpper)
                (impliedLower, impliedUpper) = outward
            }
            // Which of the column's bounds the row made: read before the bounds are written,
            // so a row that asked for more than the upper bound made the lower one, and the
            // upper one stays the model's own (missed by the gap where the column took the
            // row's value).
            let tightenedLower = impliedLower > xl[column]
            let tightenedUpper = impliedUpper < xu[column]
            if let plain {
                var doubts: RowDoubts?
                if tightenedLower, plain.lower.isFinite {
                    known.lower = endDoubt(
                        plain.lower, isLower: true, row: i, column: column, coefficient: coefficient, doubts: &doubts).inside
                }
                if tightenedUpper, plain.upper.isFinite {
                    known.upper = endDoubt(
                        plain.upper, isLower: false, row: i, column: column, coefficient: coefficient, doubts: &doubts).inside
                }
            }
            if let takes {
                if xl[column] != takes || xu[column] != takes { setBounds(column: column, lower: takes, upper: takes) }
            } else if tightenedLower || tightenedUpper {
                // (An end of rule M1 stands moved out by all that its numbers leave open, and the end of
                // this row can fall between the two: the inner one still counts.)
                let earlier = (
                    lower: standingEnd(column: column, atUpper: false), upper: standingEnd(column: column, atUpper: true)
                )
                setBounds(
                    column: column, lower: tightenedLower ? impliedLower : xl[column],
                    upper: tightenedUpper ? impliedUpper : xu[column])
                if let plain {
                    if tightenedLower {
                        notePlainEnd(plain.lower, column: column, isLower: true, known: known.lower, earlier: earlier.lower)
                    }
                    if tightenedUpper {
                        notePlainEnd(plain.upper, column: column, isLower: false, known: known.upper, earlier: earlier.upper)
                    }
                }
            }
            if removing {
                let tightened = (tightenedLower ? 1 : 0) + (tightenedUpper ? 1 : 0)
                rowActive[i] = false
                columnCount[column] -= 1
                record(
                    .singletonRow(
                        row: i, column: column, coefficient: coefficient,
                        tightenedLower: tightenedLower, tightenedUpper: tightenedUpper),
                    rule: .singletonRows, boundsTightened: tightened)
                changed = true
            } else if tightenedLower || tightenedUpper {
                record(nil, rule: .singletonRows, boundsTightened: (tightenedLower ? 1 : 0) + (tightenedUpper ? 1 : 0))
                changed = true
            }
        }
        return nil
    }

    /// Whether row `row`, whose one active column has the entry `coefficient`, holds with
    /// that column at `value`: the row as the empty row it is once the value is substituted
    /// (`substitute(row:coefficient:value:)`, `emptyRowViolation(_:)`), so with the
    /// tolerance, the rounding floor and the accounted rounding of that check, the product
    /// and the difference of this substitution included. `singletonRows()` asks it for a row
    /// whose column is fixed at another value than the row wants, at that value.
    ///
    /// Nothing of the workspace is changed on return: the six numbers of the row that
    /// `substitute` writes are put back. O(1), no allocation where the row holds.
    ///
    /// - Precondition: the row is active.
    mutating func singletonRowHolds(row: Int, coefficient: Double, at value: Double) -> Bool {
        let saved = (rl[row], ru[row], rlRounding[row], ruRounding[row], rowShift[row], rowCount[row])
        substitute(row: row, coefficient: coefficient, value: value)
        let holds = emptyRowViolation(row) == nil
        (rl[row], ru[row], rlRounding[row], ruRounding[row], rowShift[row], rowCount[row]) = saved
        return holds
    }

    // MARK: - Rule 3: empty rows

    /// The relative tolerance of one side of row `row`: the feasibility tolerance times one
    /// more than what was moved into that side (`shift(row:side:)`). Until the revision of
    /// specification v0.2 §4.3 of 2026-12-12 it was the whole tolerance of the empty-row
    /// check; since then it is the limit that tolerance never exceeds, and the tolerance
    /// itself where the rounding of the side is not known.
    func relativeEmptyRowTolerance(row: Int, side: RowSide) -> Double {
        feasibility * (1 + shift(row: row, side: side))
    }

    /// What rounding can explain of a miss on one side of row `row` once the row has no
    /// column left, or `nil` where that is not known:
    ///
    ///     max(feasibility, CompiledLP.roundingFloorUnits·ulp(shift)) + E
    ///
    /// with `shift = shift(row:side:)`, what was moved into that bound, and E the accounted
    /// rounding of that bound, `rlRounding[row]` for the lower side and `ruRounding[row]`
    /// for the upper one: an upper bound of what the presolve's own products and differences
    /// rounded away of it (`substitute`, `widen`). The floor, four units in the last place of
    /// what was moved, is the rounding floor of §4.3 for the terms that left the row; it
    /// covers the representation of the data, which E does not hold: coefficients and values
    /// that are each off by a relative u move the sum of their products by at most
    /// (2u + u²) times the sum of the magnitudes (`perturbed_products` in
    /// `EmptyRowCheck.lean`). `0.1·x + 0.2·y − 0.3·z = 0` with x = y = z = 2³⁴ leaves the
    /// stored bound −9.5e-7 with E = 4.8e-7, and holds in intent.
    ///
    /// `nil` where the number is not finite or not a number: a rounding that is not known
    /// (`+∞`, after a product that overflowed) or a shift that is not finite.
    func roundingEmptyRowTolerance(row: Int, side: RowSide) -> Double? {
        let floor = CompiledLP.roundingFloorUnits * shift(row: row, side: side).ulp
        let explained = Swift.max(feasibility, floor) + (side == .lower ? rlRounding[row] : ruRounding[row])
        return floor.isFinite && explained.isFinite ? explained : nil
    }

    /// The tolerance of the empty-row check on one side of row `row`: what `rl ≤ 0` (the
    /// lower side) or `0 ≤ ru` (the upper side) may miss by. The smaller of
    /// `relativeEmptyRowTolerance(row:side:)` and `roundingEmptyRowTolerance(row:side:)`;
    /// the first alone where the second is not known (specification v0.2 §4.3 as revised
    /// 2026-12-12, §13.17 item 27).
    ///
    /// Until that revision the relative number was the whole tolerance, and a row missed by
    /// 200 beside a term of 1e10 was let through at 1010: an infeasible problem came back
    /// solved (closing review of group PRE-10, finding G1). What the check lets through now
    /// is what rounding can explain: the presolve's own arithmetic, by the accounted
    /// rounding, and the representation of the data, by the floor.
    ///
    /// What the proof gives (`EmptyRowCheck.lean`; exact arithmetic, the stored bound within
    /// E of the exact one, f = max(feasibility, floor)): the tolerance is never above the
    /// relative one (`stricter_or_equal`, `never_laxer`); a side that holds in exact
    /// arithmetic and passed before passes (`exact_side_passes_if_it_passed_before`); a side
    /// that the second number refuses is missed in exact arithmetic by more than f
    /// (`refused_by_the_new_term_is_missed`); a side that passes is missed in exact
    /// arithmetic by at most f + 2E (`passed_side_is_missed_by_at_most`).
    ///
    /// This is one verdict of several, and the others keep the relative rule: P1's verdict
    /// (`activityVerdictTolerance(row:atMinimum:)`) and the collapse of a column's crossed
    /// bounds (`normalizeBounds`), through which a singleton row is let through at
    /// feasibility·(1 + the bound's magnitude). The same miss can so be refused where the
    /// row ends empty and let through where it ends as a singleton row (§13.17 item 27 (b)).
    func emptyRowTolerance(row: Int, side: RowSide) -> Double {
        let relative = relativeEmptyRowTolerance(row: row, side: side)
        guard let explained = roundingEmptyRowTolerance(row: row, side: side) else { return relative }
        return Swift.min(relative, explained)
    }

    /// The reason row `i`, which has no active column left, cannot hold: `rl ≤ 0 ≤ ru` fails,
    /// each side within `emptyRowTolerance(row:side:)`: the feasibility tolerance or the
    /// rounding floor of what was moved into that side's bound, plus the accounted rounding
    /// of that bound, and never more than the feasibility tolerance scaled by what was moved
    /// (substituted columns count for both sides, a widening for each side by its own
    /// product). `emptyRows()` reads it, and the last check of `runPasses` for a row that the
    /// rule did not take.
    func emptyRowViolation(_ i: Int) -> String? {
        if rl[i] > emptyRowTolerance(row: i, side: .lower) || ru[i] < -emptyRowTolerance(row: i, side: .upper) {
            return "row \(lp.names.row(i)) has no variables left and requires \(rl[i]) <= 0 <= \(ru[i])"
        }
        return nil
    }

    /// A row with no active column left says `rl ≤ 0 ≤ ru`: checked, each side within what
    /// rounding can explain of a miss and never beyond the feasibility tolerance scaled by
    /// what was moved into that side's bound (`emptyRowTolerance(row:side:)`), and removed.
    /// Nothing to do where rows are kept. Returns a reason on failure.
    mutating func emptyRows() -> String? {
        guard removing, rules.contains(.emptyRows) else { return nil }
        let m = lp.m
        for i in 0..<m where rowActive[i] && rowCount[i] == 0 {
            if let reason = emptyRowViolation(i) { return reason }
            rowActive[i] = false
            record(.emptyRow(row: i), rule: .emptyRows)
            changed = true
        }
        return nil
    }

    // MARK: - Rule 4: empty columns

    /// A column with no active row left goes to the bound that improves the objective, or to the
    /// end that this bound was moved out from (`placed(column:atUpper:)`), and is
    /// removed. One whose cost improves forever is recorded, not decided: whether the model
    /// is unbounded or infeasible depends on the rest of it. Nothing to do where columns are
    /// kept. Returns a reason on failure.
    ///
    /// An integer column leaves at a whole value only (MPR-01.4, `leavingValue`): where
    /// the value it would take, the bound its cost prefers or the one it is parked at, is
    /// not whole within the snap, the column is not taken and stays in the problem, with
    /// nothing recorded (not `unboundedColumn` either); within the snap it leaves at the
    /// whole number.
    mutating func emptyColumns() -> String? {
        guard removing, rules.contains(.emptyColumns) else { return nil }
        let n = lp.n
        for j in 0..<n where columnActive[j] && columnCount[j] == 0 {
            if let reason = normalizeBounds(j) { return reason }
            // A cost that would improve forever and is no more than what rule P6 and the rounding
            // of its numbers have left is none.
            if c[j] > 0 ? xl[j] == -.infinity : xu[j] == .infinity { dropRoundedCost(column: j) }
            let cost = c[j]
            var value: Double
            var status: BasisStatus
            if cost > 0 {
                value = placed(column: j, atUpper: false)
                status = .atLower
            } else if cost < 0 {
                value = placed(column: j, atUpper: true)
                status = .atUpper
            } else if xl[j] > -.infinity {
                value = xl[j]
                status = .atLower
            } else if xu[j] < .infinity {
                value = xu[j]
                status = .atUpper
            } else {
                value = 0
                status = .free
            }
            // The direction in which the cost improves forever; 0 when it does not.
            var forever = 0.0
            if value.isInfinite {
                // A cost that improves forever. Whether the model is unbounded or
                // infeasible depends on the rest of it, so record the column (below, once
                // it is known to leave) and park it at a finite value.
                forever = cost > 0 ? -1 : 1
                if cost > 0 {
                    value = xu[j] < .infinity ? xu[j] : 0
                    status = xu[j] < .infinity ? .atUpper : .free
                } else {
                    value = xl[j] > -.infinity ? xl[j] : 0
                    status = xl[j] > -.infinity ? .atLower : .free
                }
            }
            // MPR-01.4: an integer column is not taken at a value that is not whole.
            guard let leaving = leavingValue(column: j, value) else { continue }
            value = leaving
            if forever != 0, unboundedColumn == nil {
                unboundedColumn = j
                unboundedDirection = forever
            }
            if xl[j] == xu[j] { status = .fixed }
            c0 += cost * value
            deactivate(column: j)
            removedValue[j] = value
            record(.emptyColumn(column: j, value: value, status: status), rule: .emptyColumns)
            changed = true
        }
        return nil
    }

    // MARK: - The passes

    /// Why `runPasses(stop:)` ended without a problem to assemble.
    enum Halt: Sendable {
        /// `stop` answered yes; nothing is concluded.
        case stopped
        /// The problem has no feasible point; the string says why.
        case infeasible(String)
    }

    /// Runs the rules to a fixed point, at most `maxPasses` passes, asking `stop` before each pass
    /// (rule L1), and then checks the bounds of every column that is left. One pass: integer
    /// rounding and fixed columns, P1's infeasibility test (`activityInfeasibility()`, only
    /// when `rules` holds a member outside `.v01`), bound tightening by activity (M1 of §7.3,
    /// `boundTightening()`: only when `rules` names it, in modes `.boundsOnly` and
    /// `.reduceMILP` and not in mode `.full`; bounds it makes cross end the run as
    /// infeasible), redundant rows (P2), forcing rows (P3),
    /// singleton rows, dominated columns (P4; these three remove in mode `.full` and change
    /// bounds in mode `.boundsOnly`, M2 of §7.3), slack columns (P5), free column singletons
    /// (P6), empty rows, empty columns, duplicate rows (P7, only when `rules` names it),
    /// duplicate columns (P8: the domination and the merge). That is the order of §7.4,
    /// with M1 after P1 (rows MPR-01.3 and PRE-22.5 of the specification). So a pass of mode
    /// `.boundsOnly` is: rounding, P1, M1, P2 (a row freed), P3 (columns fixed through their
    /// bounds), singleton rows (as bounds), P4 (a column fixed through its bounds); the
    /// rules after P4 remove and do nothing there.
    /// P7 and P8, the hashing rules, run in the first `hashingPassLimit` passes only;
    /// `hashingPasses` counts them.
    /// In mode `.reduceMILP`, when `rules` holds `.probing`, probing runs once after that
    /// loop (`probeAll()`, §7.9), and one more pass follows when it replaced a bound.
    /// `nil` when the workspace is ready for `assemble()`.
    mutating func runPasses(stop: () -> Bool) -> Halt? {
        let n = lp.n
        changed = true
        var pass = 0
        let passLimit = Swift.max(0, maxPasses)       // a negative limit runs no pass
        // Probing (§7.9, PRB-01.6) runs once, after the pass loop, in mode `.reduceMILP`
        // when `rules` names it. When it replaced a bound, one more pass follows, whatever
        // `maxPasses` says, and that pass is the last. `stop` is asked before the probing
        // and before that pass; the probing itself is not interrupted.
        var probes = tightensWhereItRemoves && rules.contains(.probing)
        var lastPass = false
        while true {
            if !(changed && pass < passLimit) {
                // The pass loop has ended: without probing, here and as it did before.
                guard probes else { break }
                probes = false
                if stop() { return .stopped }
                let tightened = statistics.boundsTightened
                if let reason = probeAll() { return .infeasible(reason) }
                guard statistics.boundsTightened != tightened else { break }
                lastPass = true
            }
            if stop() { return .stopped }
            changed = false
            pass += 1

            // Rules 6 and 1: integer rounding, then fixed columns.
            if let reason = fixedColumns() { return .infeasible(reason) }

            // M3 (§7.3; §7.4 and MPR-01.3: after integer rounding and the fixed columns):
            // integer rows (PRE-23.3). Only when `rules` names it, in modes `.boundsOnly` and
            // `.reduceMILP`, not in mode `.full`. Counts that cross end the run.
            if let reason = integerRows() { return .infeasible(reason) }

            // P1's test (§7.4: after integer rounding and fixed columns): a row that cannot hold
            // over the working bounds. Not a rule; runs only when `rules` goes beyond `.v01`.
            if let reason = activityInfeasibility() { return .infeasible(reason) }

            // M1 (§7.3; after P1: rows MPR-01.3 and PRE-22.5): bound tightening by activity.
            // Only when `rules` names it, and only where every row and column stays (mode
            // `.boundsOnly`) or in mode `.reduceMILP` (MPR-01.3), not in mode `.full`. Bounds
            // it makes cross beyond the tolerance end the run.
            if let reason = boundTightening() { return .infeasible(reason) }

            // P2 (§7.4: after P1, before the singleton rows): rows that cannot bind. Removed
            // in mode `.full`; in mode `.boundsOnly` freed and kept (`redundantRowsAsBounds()`,
            // PRE-22.5), after M1, so over the bounds M1 left.
            redundantRows()

            // P3 (§7.4: with P2): rows that hold only with every column at a bound. Removed
            // with their columns in mode `.full`; in mode `.boundsOnly` the columns are fixed
            // through their bounds and the row stays (`forcingRowsAsBounds()`, PRE-22.5): the
            // next pass's P2 finds it redundant and frees it.
            forcingRows()

            // Rules 2 and 3: singleton rows, then empty rows. Between them P4 (§7.4: after
            // the singleton rows, before the empty rows and columns): dominated columns,
            // removed in mode `.full`, fixed through their bounds and kept in mode
            // `.boundsOnly` (`dominatedColumnsAsBounds()`, PRE-22.5), where the locks are
            // read on the row bounds as P2 has left them in this pass.
            if let reason = singletonRows() { return .infeasible(reason) }
            if let reason = dominatedColumns() { return .infeasible(reason) }
            // P5 (§7.4: after P4, before the empty rows and columns): slack column singletons.
            if rules.contains(.slackColumns), let reason = slackColumns() { return .infeasible(reason) }
            // P6 (§7.4: with P5, before the empty rows and columns): free column singletons.
            if rules.contains(.freeColumnSingletons) { freeColumnSingletons() }
            // The doubleton equations (§7.8; their place in the pass: §7.7, MPR-01.3, after
            // P5 and P6, before the empty rows and columns). Only in mode `.reduceMILP` and
            // when `rules` names the rule (`doubletonEquations()` has the gate); bounds that
            // cross when a column takes over its partner's end the run.
            if let reason = doubletonEquations() { return .infeasible(reason) }
            if let reason = emptyRows() { return .infeasible(reason) }

            // Rule 4: empty columns.
            if let reason = emptyColumns() { return .infeasible(reason) }

            // P7: duplicate rows (§7.4: after the empty rows and columns, before P8). The
            // rules above have taken what they can of the pass: two rows of one column went
            // to the singleton-row rule, and a column that left changed which rows are
            // multiples of one another. P2 and P3 judge a merged row by the intersection in
            // the next pass, which the merge asks for by setting `changed`.
            //
            // P8: duplicate columns, the domination (PRE-15) and the merge (PRE-16), among the
            // default rules since PRE-16.6. §7.4 puts P8 last in a pass.
            //
            // Both hash every row or column, so §7.4 gives them two passes of a run
            // (`hashingPassLimit`): `hashingPasses` counts the passes in which they ran, one
            // count for the two, and from the third pass on both are skipped. A duplicate that
            // a later pass makes stays in the reduced problem, which is still the problem.
            // (Counted only where the run removes rows and columns: in a mode that keeps
            // them neither rule hashes anything.)
            let hashing = removing && (rules.contains(.duplicateRows) || rules.contains(.duplicateColumns))
            if hashing && hashingPasses < Self.hashingPassLimit {
                hashingPasses += 1
                if rules.contains(.duplicateRows), let reason = duplicateRows() { return .infeasible(reason) }
                if rules.contains(.duplicateColumns), let reason = duplicateColumns() { return .infeasible(reason) }
            }

            // [M4's place in the pass of mode `.reduceMILP` (§7.7, MPR-01.3): coefficient
            // tightening, last in a pass. No rule yet.]

            // The one pass after probing.
            if lastPass { break }
        }

        // The ends M1 worked with and does not hand on go back to the columns' own (mode
        // `.boundsOnly`; nothing where there is none).
        if !heldEnds.isEmpty { releaseHeldEnds() }
        // The ends it does hand on: as the numbers give them, where the run worked with them
        // moved outward and they are known well enough (modes `.boundsOnly` and `.reduceMILP`;
        // nothing where there is none).
        if !removing || tightensWhereItRemoves { handOnPlainEnds() }
        for j in 0..<n where columnActive[j] {
            if let reason = normalizeBounds(j) { return .infeasible(reason) }
        }
        // Not a rule: a row emptied by substitution that the empty-rows rule did not take (it is
        // off, or the passes ran out) is still checked. Nothing is removed or recorded.
        if removing {
            for i in 0..<lp.m where rowActive[i] && rowCount[i] == 0 {
                if let reason = emptyRowViolation(i) { return .infeasible(reason) }
            }
        }
        return nil
    }

    // MARK: - Assembling the reduced problem

    /// The working matrix over the columns `columns`, in that order, and the rows that
    /// `newRow` numbers (−1: the row is not written): for each column its entries as
    /// `entries(ofColumn:)` gives them, the compiled column's or the overlay's, in their
    /// order. With an empty overlay these are the entries of the original matrix, filtered.
    private func workingMatrix(columns: [Int32], newRow: [Int32], rows: Int) -> SparseCSC {
        var colStart = [Int](repeating: 0, count: columns.count + 1)
        var rowIndex: [Int32] = []
        var values: [Double] = []
        rowIndex.reserveCapacity(lp.a.nnz)
        values.reserveCapacity(lp.a.nnz)
        for (k, origin) in columns.enumerated() {
            for entry in entries(ofColumn: Int(origin)) {
                let i = newRow[Int(entry.row)]
                guard i >= 0 else { continue }
                rowIndex.append(i)
                values.append(entry.value)
            }
            colStart[k + 1] = values.count
        }
        return SparseCSC(
            rows: Int32(rows), cols: Int32(columns.count), colStart: colStart, rowIndex: rowIndex, values: values)
    }

    /// The presolve this workspace has arrived at: the reduced problem, built by filtering the
    /// working entries (those of the original matrix; for a column of the overlay, the
    /// overlay's: `workingMatrix`), with `columnOrigin` and `rowOrigin`, the steps and the
    /// values of the removed columns. Where rows and columns are kept, the original problem
    /// with the working bounds. A side that substitutions have rounded is handed on moved outward
    /// by that in mode `.reduceMILP` (`handedOnSide(row:side:)`); so probing, which stands on this
    /// problem too, concludes nothing from the rounding of a side.
    ///
    /// With `withCliqueTable`, in mode `.reduceMILP`, the result carries the clique table of
    /// the reduced problem (`cliqueTable(of:columnOrigin:)`, §7.9, PRB-02.5): `Presolve.run`
    /// asks for it for the result of a run. Without it (probing assembles the problem it
    /// stands on this way), and in every other mode, `Presolve.cliqueTable` is `nil` and
    /// nothing else differs.
    func assemble(withCliqueTable: Bool = false) -> Presolve {
        let n = lp.n
        let m = lp.m
        let a = lp.a
        let aT = lp.aT
        if !removing {
            // Every row and column stays: the matrix is the problem's own, with its
            // transpose, unless a column is in the overlay; then it is written from the
            // working entries, every row and every column of it.
            let overlaid = !columnOverlay.isEmpty
            let matrix = overlaid
                ? workingMatrix(columns: (0..<n).map { Int32($0) }, newRow: (0..<m).map { Int32($0) }, rows: m) : a
            let reduced = CompiledLP(
                a: matrix, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: lp.integerColumns, names: lp.names, scaling: lp.scaling,
                transpose: overlaid ? nil : aT)
            return Presolve(
                outcome: .reduced, original: lp, reduced: reduced,
                columnOrigin: (0..<n).map { Int32($0) }, rowOrigin: (0..<m).map { Int32($0) },
                steps: [], removedValue: removedValue, unboundedColumn: unboundedColumn, unboundedDirection: unboundedDirection,
                statistics: statistics, usedRulesBeyondV01: usedRulesBeyondV01)
        }

        var columnOrigin: [Int32] = []
        var rowOrigin: [Int32] = []
        var newRow = [Int32](repeating: -1, count: m)
        for i in 0..<m where rowActive[i] {
            newRow[i] = Int32(rowOrigin.count)
            rowOrigin.append(Int32(i))
        }
        for j in 0..<n where columnActive[j] { columnOrigin.append(Int32(j)) }
        let reducedN = columnOrigin.count
        let reducedM = rowOrigin.count

        let reducedA = workingMatrix(columns: columnOrigin, newRow: newRow, rows: reducedM)
        var integerColumns: [Int32] = []
        for (k, origin) in columnOrigin.enumerated() where isInteger[Int(origin)] {
            integerColumns.append(Int32(k))
        }
        let originalNames = lp.names
        let keptColumns = columnOrigin
        let keptRows = rowOrigin
        let names = LPNames(
            lazyColumns: {
                let all = originalNames.columns
                return keptColumns.map { all[Int($0)] }
            },
            lazyRows: {
                let all = originalNames.rows
                return keptRows.map { all[Int($0)] }
            })
        let reduced = CompiledLP(
            a: reducedA, c: columnOrigin.map { c[Int($0)] }, c0: c0, sense: lp.sense,
            xl: columnOrigin.map { xl[Int($0)] }, xu: columnOrigin.map { xu[Int($0)] },
            rl: rowOrigin.map { handedOnSide(row: Int($0), side: .lower) },
            ru: rowOrigin.map { handedOnSide(row: Int($0), side: .upper) },
            integerColumns: integerColumns, names: names, scaling: nil)
        return Presolve(
            outcome: reducedN == 0 && reducedM == 0 ? .solved : .reduced, original: lp, reduced: reduced,
            columnOrigin: columnOrigin, rowOrigin: rowOrigin, steps: steps, removedValue: removedValue,
            unboundedColumn: unboundedColumn, unboundedDirection: unboundedDirection,
            statistics: statistics, usedRulesBeyondV01: usedRulesBeyondV01,
            // Mode `.reduceMILP` owes no dual postsolve (MPR-01.6).
            hasDualPostsolve: !tightensWhereItRemoves, rowsAsRecorded: rowsAsRecorded,
            cliqueTable: withCliqueTable && tightensWhereItRemoves
                ? cliqueTable(of: reduced, columnOrigin: columnOrigin) : nil,
            dualFeasibility: dualFeasibility)
    }
}
