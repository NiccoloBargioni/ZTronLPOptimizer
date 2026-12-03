// Presolve (specification v0.1 §5.3, v0.2 §7).
//
// Each rule has a postsolve that restores primal and dual values and the basis. Rules run to
// a fixed point (at most `Options.maxPasses` passes). The rules of v0.1:
//
//   1. Fixed columns (xl == xu): substitute, move to c₀, remove.
//   2. Singleton rows: become a bound on the variable; the row's dual is reconstructed from
//      the reduced cost in postsolve.
//   3. Empty rows: check feasibility of the constant, remove.
//   4. Empty columns: fix at the bound that improves the objective.
//   5. Singleton constraints from the DSL are lowered to bounds by `compile()` itself.
//   6. Bound tightening on integer columns: round fractional bounds inward. A bound within
//      the integrality tolerance of an integer (and within 1e-9 relative) is that integer.
//
// The rules of v0.2 §7.2, each in a file `PresolveRules+<Name>.swift` with its reduction; a
// rule is in the default set `Options.Rules.all` once its group is finished:
//
//   P1. Activity bounds (`PresolveRules+Activity.swift`): not a reduction. The minimum and
//       maximum activity of every row, and the test that ends a run as infeasible when a row
//       cannot hold; it runs when a rule beyond v0.1 is requested.
//   P2. Redundant rows (`PresolveRules+RedundantRows.swift`): a row that cannot bind is
//       removed (dual 0, logical basic); a side that alone cannot bind becomes infinite.
//
//   P3. Forcing rows (`PresolveRules+ForcingRows.swift`): a row whose activity bound meets
//       its bound is removed with its columns, each fixed at the bound that attains it
//       (nonbasic there, never "fixed"). The row's dual is the value nearest to 0 that
//       leaves the reduced cost of each of those columns on the side of its bound; its
//       logical is basic until PRE-08.3.
//
// Dominated columns, slack and free column singletons, duplicate rows and columns, bound
// tightening by activity, integer rows, coefficient tightening and doubleton equations have
// their members in `Options.Rules` and no rule behind them yet.
//
// The rules, their pass loop and the assembly of the reduced problem are methods of
// `PresolveWorkspace`; `Presolve.run` drives them, and the postsolve is in this file.

/// The result of presolving a problem, and the means to map a solution of the reduced problem
/// back to the original one.
public struct Presolve: Sendable {
    /// What the presolve concluded.
    public enum Outcome: Sendable, Hashable {
        /// Solve `reduced`, then postsolve.
        case reduced
        /// Every row and column was removed; `expandPrimal([])` is an optimal solution.
        case solved
        /// The model has no feasible point; the string says why.
        case infeasible(String)
    }

    /// How much the presolve is allowed to do.
    public enum Mode: Sendable, Hashable {
        /// Nothing: the reduced problem is the original one.
        case off
        /// Tighten bounds (singleton rows and integer rounding, rules 2 and 6) but keep every
        /// row and column, so indices are unchanged. Branch and bound uses this: its node
        /// LPs, bases and bound changes all live in the original column space. The activity
        /// test of P1 runs here too when `Options.rules` goes beyond v0.1; a rule that
        /// removes rows or columns (fixed columns, empty rows and columns, redundant rows,
        /// forcing rows) does nothing.
        case boundsOnly
        /// Every rule of `Options.rules`: rows and columns may be removed.
        case full
    }

    /// Options of a presolve run (specification v0.2 §7.1).
    public struct Options: Sendable, Equatable {
        /// The rules that may fire.
        ///
        /// What is not a rule and always runs, whatever the set:
        ///
        /// - the consistency check of each column's bounds that ends a run (a lower bound above
        ///   the upper bound is infeasible), with the substitution of bounds that cross by
        ///   rounding noise into a fixed column (for an integer column only when
        ///   `.integerRounding` is off: with it on, the rounding absorbs the noise);
        /// - where rows may be removed (mode `.full`), the check of each active row that has no
        ///   active column left: if its bounds, shifted by the substituted columns, exclude 0 the
        ///   run is infeasible. It removes nothing and records nothing.
        ///
        /// What is not a rule and runs only when the set holds a member outside `v01`: the
        /// activity test of P1 (v0.2 §7.2), which ends the run as infeasible when a row with at
        /// least two columns left cannot hold over the bounds. With a subset of `v01` an
        /// infeasible problem is handed on as a reduced one, as in v0.1.
        ///
        /// With `.emptyRows` off and every column removed the result can be a reduced problem
        /// with rows and no columns. The set does not choose between keeping and removing rows
        /// and columns: that is `Mode`.
        public struct Rules: OptionSet, Sendable, Hashable {
            /// One bit per member.
            public let rawValue: UInt32
            /// The set with the given bits.
            public init(rawValue: UInt32) { self.rawValue = rawValue }

            /// Rule 1: columns with equal bounds are substituted out.
            public static let fixedColumns = Rules(rawValue: 1 << 0)
            /// Rule 2: a row with one column becomes a bound.
            public static let singletonRows = Rules(rawValue: 1 << 1)
            /// Rule 3: a row without columns is checked and removed.
            public static let emptyRows = Rules(rawValue: 1 << 2)
            /// Rule 4: a column without rows goes to its best bound.
            public static let emptyColumns = Rules(rawValue: 1 << 3)
            /// Rule 6: bounds of integer columns are rounded inward.
            public static let integerRounding = Rules(rawValue: 1 << 4)
            /// Rule P2 (v0.2 §7.2): a row with two or more columns that no point in the bounds
            /// can violate is removed; one side of it that alone cannot bind becomes infinite.
            /// Mode `.full` only.
            public static let redundantRows = Rules(rawValue: 1 << 5)
            /// Rule P3 (v0.2 §7.2): a row with two or more columns whose activity bound meets
            /// its bound is removed, with every column of it fixed at the bound that attains
            /// the activity bound. Mode `.full` only.
            public static let forcingRows = Rules(rawValue: 1 << 6)
            /// Columns dominated by another column (reserved).
            public static let dominatedColumns = Rules(rawValue: 1 << 7)
            /// Implied slack columns (reserved).
            public static let slackColumns = Rules(rawValue: 1 << 8)
            /// Free column singletons (reserved).
            public static let freeColumnSingletons = Rules(rawValue: 1 << 9)
            /// Parallel rows (reserved).
            public static let duplicateRows = Rules(rawValue: 1 << 10)
            /// Parallel columns (reserved).
            public static let duplicateColumns = Rules(rawValue: 1 << 11)
            /// Bounds implied by row activities (reserved).
            public static let boundTightening = Rules(rawValue: 1 << 12)
            /// Integer-row reductions (reserved).
            public static let integerRows = Rules(rawValue: 1 << 13)
            /// Coefficient tightening (reserved).
            public static let coefficientTightening = Rules(rawValue: 1 << 14)
            /// Doubleton equations (reserved).
            public static let doubletonEquations = Rules(rawValue: 1 << 15)

            /// The five rules of v0.1.
            public static let v01: Rules = [.fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .integerRounding]
            /// The rules of the default presolve: those of v0.1, redundant rows (P2) and
            /// forcing rows (P3). A rule joins this set in the last step of its group, once
            /// its postsolve is complete. Since the set holds a member outside `v01`, the
            /// activity test of P1 runs by default.
            public static let all: Rules = v01.union([.redundantRows, .forcingRows])
        }

        /// The rules that may fire; `.all` by default.
        public var rules: Rules
        /// At most this many passes over the problem (liveness, v0.1 §12.2); 20 by default.
        /// 0 runs no pass; a negative value is read as 0. The final checks and the bound
        /// normalization (integer rounding, if its rule is on) run after the last pass in any
        /// case.
        public var maxPasses: Int

        /// Options with every rule and at most 20 passes unless told otherwise.
        public init(rules: Rules = .all, maxPasses: Int = 20) {
            self.rules = rules
            self.maxPasses = maxPasses
        }
    }

    /// What a presolve run did: how often each rule fired and what it removed or tightened.
    public struct Statistics: Sendable, Equatable {
        /// Per rule, indexed by the position of its bit in `Options.Rules`.
        private var counts = [Int](repeating: 0, count: 16)
        /// Rows removed from the problem.
        public internal(set) var rowsRemoved = 0
        /// Columns removed from the problem.
        public internal(set) var columnsRemoved = 0
        /// Column bounds that were tightened: by a singleton row, by integer rounding. Counted
        /// in mode `.boundsOnly` too, where no step is recorded.
        public internal(set) var boundsTightened = 0

        /// No rule has fired.
        public init() {}

        /// How many times `rule` fired. For a set of several rules, the sum over its members.
        public func fired(_ rule: Options.Rules) -> Int {
            var total = 0
            for k in 0..<16 where rule.rawValue & (1 << UInt32(k)) != 0 { total += counts[k] }
            return total
        }

        /// Counts one firing of the single rule `rule`, adds `boundsTightened`, and counts what
        /// `step`, if there is one, removed. `PresolveWorkspace.record` is the only caller.
        mutating func count(_ step: Step?, rule: Options.Rules, boundsTightened tightened: Int) {
            precondition(rule.rawValue.nonzeroBitCount == 1, "a firing belongs to exactly one rule")
            counts[Int(rule.rawValue.trailingZeroBitCount)] += 1
            boundsTightened += tightened
            switch step {
            case .fixedColumn?, .emptyColumn?: columnsRemoved += 1
            case .emptyRow?, .singletonRow?, .redundantRow?: rowsRemoved += 1
            case .forcingRow(_, _, let columns)?:
                // One firing of `.forcingRows`: the row, and every column it fixed.
                rowsRemoved += 1
                columnsRemoved += columns.count
            case .relaxedRowSide?, nil: break               // a firing that removes nothing
            }
        }
    }

    public let outcome: Outcome
    public let original: CompiledLP
    public let reduced: CompiledLP
    /// The original column of each reduced column.
    public let columnOrigin: [Int32]
    /// The original row of each reduced row.
    public let rowOrigin: [Int32]
    /// Set when an empty column can improve the objective without bound. The model is
    /// unbounded if the rest of it is feasible and infeasible otherwise, so the caller still
    /// solves `reduced` to tell the two apart; `direction` is the sign of the ray on that column.
    public let unboundedColumn: Int?
    public let unboundedDirection: Double
    /// What the run did. Empty for an infeasible result and for mode `.off`. A `.boundsOnly`
    /// result is an identity mapping and still counts firings and tightened bounds.
    public let statistics: Statistics
    /// True when a rule outside `Options.Rules.v01` fired (specification v0.2 §7.5): the
    /// reduced problem then needs the checks that v0.1's rules do not. False for an identity or
    /// an infeasible result.
    public let usedRulesBeyondV01: Bool

    private let steps: [Step]
    /// Value of every removed column, indexed by original column; 0 for kept columns.
    private let removedValue: [Double]

    public var removedRows: Int { original.m - reduced.m }
    public var removedColumns: Int { original.n - reduced.n }

    /// True when the reduced problem has the original's rows and columns.
    public var isIdentityMapping: Bool { steps.isEmpty }

    enum Step: Sendable {
        case fixedColumn(column: Int, value: Double)
        case emptyColumn(column: Int, value: Double, status: BasisStatus)
        case emptyRow(row: Int)
        case singletonRow(row: Int, column: Int, coefficient: Double, tightenedLower: Bool, tightenedUpper: Bool)
        /// Rule P2: the row could not bind and was removed. Postsolve: dual 0, logical basic.
        case redundantRow(row: Int)
        /// Rule P2: one side of the row could not bind and became infinite in the reduced
        /// problem (`upper`: the upper side). Postsolve: nothing for values and duals; a
        /// nonbasic logical of an equality row is `.fixed`.
        case relaxedRowSide(row: Int, upper: Bool)
        /// Rule P3: the row was forcing at its upper side (`atUpper`) or at its lower one, and
        /// was removed with every column that was active in it; `columns` lists them in
        /// ascending order, each with the bound it was fixed at. Postsolve: each column takes
        /// that bound and is nonbasic there (`.atLower`, `.atUpper`; never `.fixed`); the row
        /// gets the dual of `forcingDual(row:atUpper:columns:y:objective:)`.
        case forcingRow(row: Int, atUpper: Bool, columns: [ForcedColumn])
    }

    /// One column that a forcing row fixed (rule P3), as the postsolve needs it.
    struct ForcedColumn: Sendable, Equatable {
        /// The original column.
        let column: Int
        /// Its entry `a_ij` in the forcing row, never 0.
        let coefficient: Double
        /// The value it was fixed at: the working bound that attains the row's activity bound.
        let value: Double
        /// Whether that bound is the column's lower one: `(coefficient > 0) == atUpper`.
        let atLower: Bool
    }

    /// Memberwise; `PresolveWorkspace.assemble()` is the one caller outside this file.
    init(
        outcome: Outcome, original: CompiledLP, reduced: CompiledLP, columnOrigin: [Int32],
        rowOrigin: [Int32], steps: [Step], removedValue: [Double], unboundedColumn: Int?,
        unboundedDirection: Double, statistics: Statistics = Statistics(), usedRulesBeyondV01: Bool = false
    ) {
        self.outcome = outcome
        self.original = original
        self.reduced = reduced
        self.columnOrigin = columnOrigin
        self.rowOrigin = rowOrigin
        self.steps = steps
        self.removedValue = removedValue
        self.unboundedColumn = unboundedColumn
        self.unboundedDirection = unboundedDirection
        self.statistics = statistics
        self.usedRulesBeyondV01 = usedRulesBeyondV01
    }

    /// The presolve that changes nothing.
    public static func identity(_ lp: CompiledLP) -> Presolve {
        Presolve(
            outcome: .reduced, original: lp, reduced: lp,
            columnOrigin: (0..<lp.n).map { Int32($0) }, rowOrigin: (0..<lp.m).map { Int32($0) },
            steps: [], removedValue: [Double](repeating: 0, count: lp.n), unboundedColumn: nil,
            unboundedDirection: 0)
    }

    // MARK: - Running the rules

    /// Presolves `lp` with the default `Options`.
    public static func run(_ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full) -> Presolve {
        run(lp, tolerances: tolerances, mode: mode, options: Options())
    }

    /// Presolves `lp` with the rules and the pass limit of `options`.
    public static func run(
        _ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full, options: Options
    ) -> Presolve {
        // A question that is never answered "stop" cannot end the run.
        guard let result = run(lp, tolerances: tolerances, mode: mode, options: options, stop: { false }) else {
            preconditionFailure("presolve stopped without being asked to")
        }
        return result
    }

    /// Presolves `lp`, asking `stop` before each pass over the problem and before the reduced
    /// problem is assembled (rule L1), with the rules and the pass limit of `options`: between two questions lie at most about three sweeps
    /// over the stored nonzeros. `nil` when the answer was yes; nothing is concluded then.
    public static func run(
        _ lp: CompiledLP, tolerances: Tolerances = .default, mode: Mode = .full,
        options: Options = Options(), stop: () -> Bool
    ) -> Presolve? {
        if mode == .off { return identity(lp) }
        var workspace = PresolveWorkspace(lp, tolerances: tolerances, mode: mode, options: options)
        if let halt = workspace.runPasses(stop: stop) {
            switch halt {
            case .stopped: return nil
            case .infeasible(let reason): return infeasible(lp, reason)
            }
        }
        if stop() { return nil }
        return workspace.assemble()
    }

    /// The result of a run that found `lp` infeasible: nothing is reduced.
    private static func infeasible(_ lp: CompiledLP, _ reason: String) -> Presolve {
        let n = lp.n
        let m = lp.m
        return Presolve(
            outcome: .infeasible(reason), original: lp, reduced: lp,
            columnOrigin: (0..<n).map { Int32($0) }, rowOrigin: (0..<m).map { Int32($0) },
            steps: [], removedValue: [Double](repeating: 0, count: n), unboundedColumn: nil,
            unboundedDirection: 0)
    }

    // MARK: - Postsolve

    /// Maps a primal vector of the reduced problem to the original columns.
    ///
    /// A removed column takes the value it was removed with: a fixed column its value, an
    /// empty column the bound its cost prefers, a column that a forcing row fixed (rule P3)
    /// the bound recorded for it, the one that attains the row's activity bound. O(n).
    public func expandPrimal(_ x: [Double]) -> [Double] {
        if isIdentityMapping { return x }
        var full = removedValue
        for (k, origin) in columnOrigin.enumerated() { full[Int(origin)] = x[k] }
        return full
    }

    /// Maps a primal ray of the reduced problem to the original columns; removed columns do
    /// not move.
    public func expandPrimalRay(_ ray: [Double]) -> [Double] {
        if isIdentityMapping { return ray }
        var full = [Double](repeating: 0, count: original.n)
        for (k, origin) in columnOrigin.enumerated() { full[Int(origin)] = ray[k] }
        return full
    }

    /// Restricts a primal vector of the original problem to the reduced columns (§7.6): the
    /// value of a removed column is dropped, that of a column a forcing row fixed (rule P3)
    /// like that of a fixed or an empty one. `expandPrimal` puts the recorded value back, so
    /// a point comes back as it was where its removed columns had the values the presolve
    /// gave them. O(reduced columns).
    public func reducePrimal(_ x: [Double]) -> [Double] {
        if isIdentityMapping { return x }
        return columnOrigin.map { x[Int($0)] }
    }

    /// Maps row duals of the reduced problem (minimization form) to the original rows.
    ///
    /// Removed empty rows get a zero dual, and so do removed redundant rows (rule P2): a row
    /// that cannot bind carries nothing. A row that lost one side to P2 keeps the dual of the
    /// reduced problem, whose sign is that of the side it kept. A removed singleton row gets
    /// the reduced cost of its column when the bound it implied is the one the column rests
    /// on; the steps are undone in reverse, so of several rows that bound the same column the
    /// last and tightest claims the reduced cost and the others see none left. A redundant
    /// row adds 0 to that reduced cost wherever its step sits among the singleton rows.
    /// The row claims only a reduced cost above the rounding of its own sum
    /// (`singletonClaim(column:tightenedLower:tightenedUpper:y:objective:)`): a reduced
    /// cost that is 0 and comes out of the sum as a few units in the last place is nothing
    /// to claim, and over the row's coefficient it would be a dual of any size.
    /// A removed forcing row (rule P3) gets the dual of §7.2: with d⁰_j the reduced cost of
    /// a column it fixed under the duals restored so far, `min(0, min_j d⁰_j / a_ij)` where
    /// the row was forcing at its upper side and `max(0, max_j d⁰_j / a_ij)` at its lower
    /// one. That is the value nearest to 0 that leaves the reduced cost of every such column
    /// on the side of the bound it took, 0 where they all are there already, and never of
    /// the sign the forcing side forbids (`forcingDual(row:atUpper:columns:y:objective:)`;
    /// `PresolveRules+ForcingRows.swift` derives it). "Restored so far" is the rows of the
    /// reduced problem and the rows removed after the forcing row; a singleton row removed
    /// before it is undone after it and finds this dual in the reduced cost of its column.
    /// On the column that attained the forcing row's dual, and on every column that tied
    /// it, that reduced cost is 0 by construction and a few units in the last place as
    /// computed (`a·(d⁰/a)` need not be `d⁰`). It is below the rounding of its sum, so the
    /// singleton row claims nothing there: the one rule of the paragraph above, with no
    /// record of which column attained what.
    ///
    /// Duals that are not finite stay visible on the row that has them: a NaN among the
    /// duals read for a forcing row makes that row's dual NaN, and an infinite ratio on
    /// the binding side makes it infinite (`forcingDual`). A singleton row claims nothing
    /// from a reduced cost that is not a number or that is infinite (the rounding of such
    /// a sum is infinite too): its own entry stays 0.
    ///
    /// With `objective: false` the same reconstruction is applied to a dual ray, whose
    /// "reduced cost" is `−Aᵀy`: the ray's use of a tightened column bound is handed back to
    /// the row that created that bound. A removed redundant row gets 0 in a ray too, and the
    /// ray of a row that lost a side uses the side it kept: both are bounds of the original
    /// problem. A forcing row gets the entry of its formula with the costs left out: the
    /// ray of the reduced problem leans, through the row bounds the fixed values went into,
    /// on the bound each column took, and that entry keeps every such column leaning there;
    /// with 0 the ray could lean on a column's other bound, which need not exist. (§7.5
    /// does not require the rules beyond v0.1 to map rays.)
    ///
    /// O(rows + steps), plus for each singleton-row step the stored entries of its column
    /// and for each forcing-row step those of the columns it fixed. One array of
    /// `original.m` duals; nothing else is allocated.
    public func expandDual(_ y: [Double], objective: Bool = true) -> [Double] {
        if isIdentityMapping { return y }
        var full = [Double](repeating: 0, count: original.m)
        for (k, origin) in rowOrigin.enumerated() { full[Int(origin)] = y[k] }
        for step in steps.reversed() {
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .relaxedRowSide:
                // No dual to restore: a removed column has none, an empty row keeps the 0 it
                // starts with, and a row that lost a side is a row of the reduced problem.
                continue
            case .redundantRow(let row):
                // y_i = 0, for a dual point and for a ray. It is the 0 the vector starts with
                // (the row is not in the reduced problem and no other step writes its entry).
                full[row] = 0
            case .forcingRow(let row, let atUpper, let columns):
                // The dual of §7.2 P3, from the reduced costs of the forced columns under the
                // duals restored so far: those of the kept rows and of the rows removed after
                // this one. It is written here, before the earlier steps are undone, so that
                // a singleton row that made a bound of a forced column finds it in that
                // column's reduced cost. A ray (`objective` false) takes the same path
                // without the costs.
                full[row] = forcingDual(
                    row: row, atUpper: atUpper, columns: columns, y: full, objective: objective
                ).dual
            case .singletonRow(let row, let column, let coefficient, let tightenedLower, let tightenedUpper):
                // The row takes the reduced cost of its column where the bound it made is the
                // one the column rests on, and only a reduced cost that is more than the
                // rounding of its sum: a column that attained or tied a forcing row's dual
                // has 0 there by construction and rounding as computed.
                let claim = singletonClaim(
                    column: column, tightenedLower: tightenedLower, tightenedUpper: tightenedUpper,
                    y: full, objective: objective)
                if claim.lower || claim.upper { full[row] = claim.reducedCost / coefficient }
            }
        }
        return full
    }

    /// The reduced cost of the original column `column` under the duals `y` (one entry per
    /// original row), and whether the singleton row that tightened its lower or its upper
    /// bound claims it for its dual (`expandDual`, and the basis expansion with duals: the
    /// one rule of both, so that the dual and the basis never disagree).
    ///
    /// The reduced cost is `c_j − Σ_k a_kj·y_k`, the terms subtracted in the order of the
    /// stored column (`−Σ_k a_kj·y_k` with `objective: false`, for a ray). The row claims it
    ///
    ///     lower:  the row tightened the lower bound and the reduced cost is > 0
    ///     upper:  the row tightened the upper bound and the reduced cost is < 0
    ///
    /// and in either case only when it is above the rounding of its own sum,
    ///
    ///     |reduced cost|  >  (n + 1) × ulp(1) × (|c_j| + Σ_k |a_kj·y_k|)
    ///
    /// with n the number of stored entries of the column (c_j left out for a ray, as in
    /// the sum). Write M for that magnitude and u for ½ ulp(1); the threshold is
    /// (2n + 2)·u·M. Why that much, to first order in u:
    ///
    /// - the sum has n + 1 terms, n of them products that round by u each, taken off in n
    ///   subtractions that round by u of a partial sum each: the computed value is within
    ///   (n + 1)·u·M of the exact sum of the same terms;
    /// - the case the rule is there for is the column that attains a forcing row's dual,
    ///   or whose ratio equals it (`forcingDual`). Its reduced cost is 0 by construction
    ///   and not in the numbers: the dual y_i is the quotient fl(d⁰_j / a_ij) of a d⁰_j
    ///   that is itself a rounded sum of n terms. With M_r the magnitude of those terms
    ///   and M_i = |a_ij·y_i| (M = M_r + M_i), the exact sum is off 0 by up to n·u·M_r for
    ///   d⁰_j and u·M_i for the quotient, and the computed one by (n + 1)·u·M more:
    ///   (2n + 1)·u·M at most.
    ///
    /// So the factor 2 over the first bound is not spare. The forcing case takes 2n + 1
    /// parts of the 2n + 2, and the one part left, u·M, is what the second-order terms and
    /// the rounding of the magnitude itself (it is summed in doubles) have to fit in:
    /// they are of the order of n²·u²·M, far below u·M while n² is far below 2⁵³.
    ///
    /// A value at or below the threshold can therefore be the rounding of an exact 0, and
    /// the row's dual would be that value over the row's coefficient: `−1 + 49·fl(1/49)` is
    /// −1.1e-16, and over a coefficient of 1e-10 a dual of −1.1e-6 on a row that may have
    /// slack. Besides the forcing case, any column has such a 0 whose cost its other rows
    /// pay exactly.
    ///
    /// What the rule does not take away: a reduced cost that is the cost alone (every dual
    /// in the column's rows is 0) is claimed however small it is; its threshold is
    /// (n + 1) × 2.2e-16 × |c_j|, far below |c_j|. What it does: a reduced cost at or below
    /// the threshold is not claimed, rounding or not, and the rule cannot tell which. With
    /// c_j = 1 and one entry whose a·y is 1 − 2⁻⁵² the reduced cost is 2⁻⁵², exactly, the
    /// threshold is 8.9e-16, and nothing is claimed. The pair returned then has that much,
    /// at most a relative (n + 1) × 2.2e-16 of the column's terms, left on the column: the
    /// size of the rounding the pair has in any case.
    ///
    /// No claim for a reduced cost that is NaN (every comparison is false) or infinite (the
    /// magnitude is infinite then, and nothing is above it): a dual that is not finite stays
    /// on the row that has it and is not handed on.
    ///
    /// No named tolerance: the threshold is the rounding of the arithmetic done here,
    /// `Double.ulpOfOne` and the number of operations, and nothing of the model's units.
    ///
    /// O(stored entries of the column); no allocation.
    ///
    /// - Precondition: `y.count == original.m`, and `column` is a column of the original
    ///   problem.
    func singletonClaim(
        column: Int, tightenedLower: Bool, tightenedUpper: Bool, y: [Double], objective: Bool = true
    ) -> (reducedCost: Double, lower: Bool, upper: Bool) {
        precondition(y.count == original.m, "the duals are those of the original rows")
        precondition(column >= 0 && column < original.n, "not a column of the original problem")
        let a = original.a
        var reducedCost = objective ? original.c[column] : 0
        var magnitude = Swift.abs(reducedCost)
        for p in a.colStart[column]..<a.colStart[column + 1] {
            let term = a.values[p] * y[Int(a.rowIndex[p])]
            reducedCost -= term
            magnitude += Swift.abs(term)
        }
        let entries = a.colStart[column + 1] - a.colStart[column]
        let rounding = Double(entries + 1) * Double.ulpOfOne * magnitude
        let claimable = Swift.abs(reducedCost) > rounding
        return (
            reducedCost,
            claimable && tightenedLower && reducedCost > 0,
            claimable && tightenedUpper && reducedCost < 0
        )
    }

    /// Maps a basis of the reduced problem to a basis of the original one, from the statuses
    /// alone.
    ///
    /// A column that a removed singleton row fixed onto one of the column's own bounds can rest
    /// on that bound or on the row; only the sign of its reduced cost tells. This form assumes
    /// the row, so the result is a basis of the right vertex that need not be dual feasible.
    /// With the duals at hand use `expandBasis(_:duals:)`.
    ///
    /// The logical of a row removed as redundant (rule P2) is basic: one basic column more for
    /// one row more, so the count stays right. The logical of a row that lost a side keeps
    /// its status, and is `.fixed` where it is nonbasic and the original row is an equation.
    ///
    /// A column that a forcing row fixed (rule P3) is nonbasic at the bound it took, `.atLower`
    /// or `.atUpper`, never `.fixed`: the original problem does not fix it. The logical of the
    /// forcing row is basic, which keeps the count (whether the row binds is in its dual,
    /// which this form does not have: see `expandBasis(_:duals:)`). Where the bound the
    /// column took was created by a singleton row removed before, that row's step then makes
    /// the column basic and its own logical nonbasic, as for a column of the reduced basis.
    ///
    /// So a forcing row changes nothing in what this form returns (PRE-08.4): `original.m`
    /// basic columns, a basis whenever the reduced one is (the row brings its own logical),
    /// with every forced column that is nonbasic on the value `expandPrimal` gives it.
    /// Where the row binds, that is a hint and no more: the logical is basic and its
    /// reduced cost, the row's dual, is not 0. The engine that takes the basis as a start
    /// repairs it in its own iterations, as it repairs any hint (§7.6).
    public func expandBasis(_ basis: Basis) -> Basis {
        expandedBasis(basis, duals: nil)
    }

    /// Maps an optimal basis of the reduced problem to an optimal basis of the original one.
    ///
    /// `y` holds the row duals of the reduced problem in minimization form, as for
    /// `expandDual(_:objective:)`. The duals of the removed singleton rows are rebuilt as
    /// `expandDual` rebuilds them, and a fixed column is made basic only when the row that fixed
    /// it claims its reduced cost; otherwise the column stays nonbasic on its own bound and the
    /// row's logical is basic.
    ///
    /// A removed forcing row (rule P3) gets its dual as in `expandDual`, from
    /// `forcingDual(row:atUpper:columns:y:objective:)` on the same vector. Where that dual
    /// is finite and not 0 the row binds: the forced column that attains the dual (of equal
    /// ratios the lowest index) becomes `.basic`, with the reduced cost 0, and the row's
    /// logical is nonbasic at the forced bound, `.atUpper` for a row forcing at its upper
    /// side and `.atLower` at its lower one, `.fixed` where the original row is an
    /// equation. Where the dual is 0 the logical is basic and every forced column is
    /// nonbasic on the bound it took. A singleton row of the attaining column that is
    /// undone later leaves the column basic and keeps its own logical basic.
    ///
    /// A forcing dual that is not finite exchanges nothing, and the logical stays basic:
    /// for a NaN no column attains it; for ±∞ the column that does is not taken, because
    /// the dual is not representable (a ratio that overflowed, or the echo of a dual that
    /// was infinite already), and a basis cannot be said to be optimal for it. `expandDual`
    /// shows the value.
    ///
    /// The basis therefore agrees with `expandDual(y)`, and has `original.m` basic columns.
    /// Duals of the wrong length are ignored (the result is that of `expandBasis(_:)`).
    public func expandBasis(_ basis: Basis, duals y: [Double]) -> Basis {
        expandedBasis(basis, duals: y.count == reduced.m ? y : nil)
    }

    private func expandedBasis(_ basis: Basis, duals y: [Double]?) -> Basis {
        if isIdentityMapping { return basis }
        let n = original.n
        let m = original.m
        let reducedN = reduced.n
        // Row duals of the original problem, rebuilt step by step as `expandDual` does. Used
        // only when `y` is given.
        var full = [Double](repeating: 0, count: m)
        if let y {
            for (k, origin) in rowOrigin.enumerated() { full[Int(origin)] = y[k] }
        }
        var status = [BasisStatus](repeating: .basic, count: n + m)
        var placed = [Bool](repeating: false, count: n + m)
        for (k, origin) in columnOrigin.enumerated() {
            status[Int(origin)] = basis.status[k]
            placed[Int(origin)] = true
        }
        for (k, origin) in rowOrigin.enumerated() {
            status[n + Int(origin)] = basis.status[reducedN + k]
            placed[n + Int(origin)] = true
        }
        for step in steps.reversed() {
            switch step {
            case .fixedColumn(let column, _):
                status[column] = .fixed
            case .emptyColumn(let column, _, let columnStatus):
                status[column] = columnStatus
            case .emptyRow(let row):
                status[n + row] = .basic
            case .redundantRow(let row):
                // The row cannot bind: its logical is basic, and its dual (`full[row]`) is the
                // 0 the vector starts with.
                status[n + row] = .basic
            case .forcingRow(let row, let atUpper, let columns):
                // Each forced column is nonbasic at the bound it took: the original problem
                // does not fix it, so never `.fixed`. The row's logical is basic unless the
                // exchange below takes it out.
                for forced in columns { status[forced.column] = forced.atLower ? .atLower : .atUpper }
                status[n + row] = .basic
                // Only with duals: from a vector of zeros `forcingDual` would make a dual
                // out of the costs alone. Without them the statuses above are the answer
                // (PRE-08.4): the logical basic, a hint where the row binds.
                if y != nil {
                    // The row's dual, from the vector `expandDual` builds: the same bits.
                    let (dual, attaining) = forcingDual(row: row, atUpper: atUpper, columns: columns, y: full)
                    full[row] = dual
                    // The exchange. The logical has the reduced cost y_i and is nonbasic
                    // where that is not 0; the column that attains y_i has the reduced cost
                    // 0 and takes its place. `forcingDual` names a column only for a dual
                    // strictly beyond 0, so a dual of 0 and a NaN have none; what is left
                    // to ask is whether the dual is finite. An infinite one is not
                    // representable: no exchange on it.
                    if let attaining, dual.isFinite {
                        status[attaining] = .basic
                        // At the forced bound; on an equation of the original problem that
                        // is `.fixed`. (A `.relaxedRowSide` step of this row, undone later,
                        // leaves `.fixed` as it is; without `.redundantRows` there is none.)
                        let forcedSide: BasisStatus = atUpper ? .atUpper : .atLower
                        status[n + row] = original.rl[row] == original.ru[row] ? .fixed : forcedSide
                    }
                }
            case .relaxedRowSide(let row, let upper):
                // The reduced row has no bound on the relaxed side: its logical, if nonbasic,
                // comes back at the side that was kept. On an equality row of the original
                // problem that is `.fixed`. (A status at the relaxed side, which no engine
                // returns, is handed through: the original row has that bound.)
                let kept: BasisStatus = upper ? .atLower : .atUpper
                if status[n + row] == kept && original.rl[row] == original.ru[row] { status[n + row] = .fixed }
            case .singletonRow(let row, let column, let coefficient, let tightenedLower, let tightenedUpper):
                // If the column rests on the bound this row created, the original problem has
                // no such bound: the column is basic there and the row's logical is the one
                // that is nonbasic.
                let current = status[column]
                var onLower = tightenedLower && (current == .atLower || current == .fixed)
                var onUpper = !onLower && tightenedUpper && (current == .atUpper || current == .fixed)
                if y != nil {
                    // The column's reduced cost under the duals restored so far, and the row's
                    // claim on it: the rule of `expandDual`, from the same function.
                    let claim = singletonClaim(
                        column: column, tightenedLower: tightenedLower, tightenedUpper: tightenedUpper,
                        y: full)
                    let reducedCost = claim.reducedCost
                    let claimsLower = claim.lower
                    let claimsUpper = claim.upper
                    if claimsLower || claimsUpper { full[row] = reducedCost / coefficient }
                    if current == .fixed {
                        if tightenedLower && tightenedUpper {
                            // Neither bound exists without the row: the column is basic, and the
                            // reduced cost says on which side of the row it leans.
                            onLower = reducedCost >= 0
                            onUpper = !onLower
                        } else {
                            // The row created one of the two bounds the column rests on. The row
                            // carries the column only if it claims the reduced cost; otherwise
                            // the column stays nonbasic on the bound the row did not create.
                            onLower = claimsLower
                            onUpper = claimsUpper
                            if !claimsLower && !claimsUpper {
                                if tightenedLower { status[column] = .atUpper }
                                if tightenedUpper { status[column] = .atLower }
                            }
                        }
                    }
                }
                var logical: BasisStatus? = nil
                if onLower {
                    logical = coefficient > 0 ? .atLower : .atUpper
                } else if onUpper {
                    logical = coefficient > 0 ? .atUpper : .atLower
                }
                if let logical {
                    status[column] = .basic
                    status[n + row] = original.rl[row] == original.ru[row] ? .fixed : logical
                } else {
                    status[n + row] = .basic
                }
            }
        }
        // Kept basic columns first, in the reduced basis's row order, then the ones postsolve added.
        var basic: [Int32] = []
        basic.reserveCapacity(m)
        var listed = [Bool](repeating: false, count: n + m)
        for k in basis.basic {
            let index = Int(k) < reducedN ? Int(columnOrigin[Int(k)]) : n + Int(rowOrigin[Int(k) - reducedN])
            if status[index] == .basic && !listed[index] {
                listed[index] = true
                basic.append(Int32(index))
            }
        }
        for index in 0..<(n + m) where status[index] == .basic && !listed[index] {
            basic.append(Int32(index))
        }
        // Every row that comes back brings one basic column: from statuses with
        // `reduced.m` basic columns the walk makes m of them. Asked of the statuses, which
        // are what the walk reads: the list of a hint may disagree with them and is only an
        // order. (A hint with another number of basic statuses is handed through as it is.
        // One pass over the reduced statuses, in a debug build: O(n + m), as the function.)
        assert(
            basis.status.lazy.filter { $0 == .basic }.count != reduced.m || basic.count == m,
            "expandBasis: \(basic.count) basic columns for \(m) rows")
        return Basis(status: status, basic: basic)
    }

    /// Maps a basis of the original problem to a starting basis of the reduced one.
    ///
    /// The result is a hint: it can have more or fewer than `reduced.m` basic columns when the
    /// two problems differ in which rows were removed, and the simplex engine repairs it. The
    /// same holds for a logical that the original basis has at a side rule P2 relaxed: the
    /// status is kept (§7.6), names a bound the reduced row does not have, and is repaired.
    ///
    /// The statuses of a forcing row's logical and of the columns the row fixed (rule P3) are
    /// dropped with them, whichever of them the original basis has basic.
    public func reduceBasis(_ basis: Basis) -> Basis {
        if isIdentityMapping { return basis }
        let n = original.n
        guard basis.status.count == n + original.m else { return .allLogical(for: reduced) }
        var status = basis.status
        for step in steps {
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .forcingRow:
                // The column or the row is not in the reduced problem: its status is dropped.
                // (A forcing row: the row and every column it fixed.)
                continue
            case .relaxedRowSide(let row, let upper):
                // The inverse of `expandBasis`: in the reduced problem the row has one bound,
                // and the `.fixed` logical of an equality row is at that bound. (For a row
                // removed later the singleton step below then reads the side the row had.)
                if status[n + row] == .fixed { status[n + row] = upper ? .atLower : .atUpper }
            case .singletonRow(let row, let column, let coefficient, _, _):
                // The inverse of `expandBasis`: a column that was basic because the row's logical
                // was nonbasic rests, in the reduced problem, on the bound the row implies.
                let logical = status[n + row]
                guard logical != .basic, status[column] == .basic else { continue }
                switch logical {
                case .atLower: status[column] = coefficient > 0 ? .atLower : .atUpper
                case .atUpper: status[column] = coefficient > 0 ? .atUpper : .atLower
                default: status[column] = .atLower
                }
            }
        }
        var reducedStatus: [BasisStatus] = []
        reducedStatus.reserveCapacity(reduced.n + reduced.m)
        for origin in columnOrigin { reducedStatus.append(status[Int(origin)]) }
        for origin in rowOrigin { reducedStatus.append(status[n + Int(origin)]) }
        var basic: [Int32] = []
        for (k, s) in reducedStatus.enumerated() where s == .basic { basic.append(Int32(k)) }
        return Basis(status: reducedStatus, basic: basic)
    }
}

extension CompiledLP {
    /// Reduced costs `d = c − Aᵀy` of the minimization form for the given row duals: `n`
    /// structural entries followed by the `m` logical ones, which equal `y` (§5.5).
    public func reducedCosts(forDuals y: [Double]) -> [Double] {
        var d = [Double](repeating: 0, count: n + m)
        for j in 0..<n {
            var value = c[j]
            for p in a.colStart[j]..<a.colStart[j + 1] {
                value -= a.values[p] * y[Int(a.rowIndex[p])]
            }
            d[j] = value
        }
        for i in 0..<m { d[n + i] = y[i] }
        return d
    }
}
