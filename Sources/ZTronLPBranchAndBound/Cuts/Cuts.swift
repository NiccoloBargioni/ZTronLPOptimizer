// Cutting-plane options and the per-solve summary (specification §6.9).

/// A family of cutting planes. Later revisions add cases. Code that switches over it does so
/// exhaustively, without `default`, so that a new family must be handled everywhere.
public enum CutFamily: Sendable, Hashable, CaseIterable {
    /// Gomory mixed-integer cuts read from the optimal tableau.
    case gomory
    /// Lifted knapsack cover cuts.
    case knapsackCover
    /// Mixed-integer rounding cuts read from the rows of the problem (§6.10).
    case mir
    /// Clique cuts read from the clique table of the problem (§6.11).
    case clique
}

/// The cutting-plane options of `BranchAndBound` (§6.9).
public struct Cuts: Sendable, Hashable {
    /// Separate Gomory mixed-integer cuts.
    public var gomory: Bool = true
    /// Separate knapsack cover cuts.
    public var knapsackCover: Bool = true
    /// Separate mixed-integer rounding cuts (§6.10). Off by default: the default is decided by
    /// a measurement (gate G11). The cut loop separates them after the Gomory cuts and the
    /// covers of a round, from at most `maxCutsPerRound` start rows (`MIRCuts.mirCuts`; row
    /// CUT-22.2). With it alone the search enters the cut loop (`anyFamilyOn`), for an engine
    /// whose state is no basis after a solve of the root's LP of its own.
    public var mir: Bool = false
    /// Separate clique cuts (§6.11). Off by default: the default is decided by a measurement
    /// (gate G11). With it off no clique table is built or read, and the search is what it is
    /// without the family.
    public var clique: Bool = false
    /// The most separation rounds at the root. A value below 0 is read as 0 (see `normalized`).
    public var maxRounds: Int = 10
    /// The most cuts added in one round. A value below 0 is read as 0 (see `normalized`).
    public var maxCutsPerRound: Int = 100
    /// A cut whose efficacy (violation over the norm of its coefficients) is below this is dropped.
    /// NaN or a value below 0 is read as 0 (see `normalized`).
    public var minEfficacy: Double = 1e-5
    /// A cut whose cosine with an already selected cut of the round exceeds this is dropped.
    /// A value at or above 1 switches the parallelism filter off; NaN or a value at or below 0
    /// is read as 0, which keeps at most one cut per direction (see `normalized`).
    public var maxParallelism: Double = 0.9

    /// What the cut loop does once its slack cuts have gone (§6.4). The specification leaves the
    /// choice open (v0.2 §13.17, item 47); both ways are built, and a measurement decides later.
    public enum AfterDropping: Sendable, Hashable, CaseIterable {
        /// Nothing more: the tree starts from the point, the objective and the reduced costs of
        /// the loop's last re-solve, which had every cut, and from what is left of its basis.
        /// This is the specification's row (CUT-13.2). The engine's last basis is optimal within
        /// its tolerances only, so that point can miss a cut that went by a little, and the
        /// engine can then find the basis handed on not optimal: measured on 599 loop results,
        /// it took a pivot from it on 4, and on one of another 30 it took two and ended at
        /// another vertex, 1.75 away.
        case lastResolveStands
        /// The LP without the slack cuts is solved once more, from the basis that is left, and
        /// the tree starts from that solve: its point, its objective, its reduced costs and its
        /// basis. HiGHS solves again in this place (`HighsLpRelaxation::removeObsoleteRows`).
        /// Which cuts stay is not decided again, so a cut that is slack after that solve stays a
        /// row, and the bound of the rounds stands. It costs
        /// one start of the engine for each loop that lost a cut, and that solve's pivots.
        case solvedAgain
    }
    /// What the loop does after it has dropped its slack cuts; `.lastResolveStands` by default.
    public var afterDropping: AfterDropping = .lastResolveStands

    /// Creates options; every parameter defaults to the value of `.default`.
    public init(
        gomory: Bool = true, knapsackCover: Bool = true, mir: Bool = false, clique: Bool = false, maxRounds: Int = 10,
        maxCutsPerRound: Int = 100,
        minEfficacy: Double = 1e-5, maxParallelism: Double = 0.9, afterDropping: AfterDropping = .lastResolveStands
    ) {
        self.gomory = gomory
        self.knapsackCover = knapsackCover
        self.mir = mir
        self.clique = clique
        self.maxRounds = maxRounds
        self.maxCutsPerRound = maxCutsPerRound
        self.minEfficacy = minEfficacy
        self.maxParallelism = maxParallelism
        self.afterDropping = afterDropping
    }

    /// Gomory and cover cuts on, MIR and clique cuts off, at most 10 rounds of 100 cuts, efficacy at least
    /// 1e-5, parallelism at most 0.9, and no solve after the slack cuts have gone.
    public static let `default` = Cuts()
    /// Every family off. Numeric limits and `afterDropping` keep their defaults, so `Cuts(gomory: false,
    /// knapsackCover: false, maxRounds: 5) != .none`: ask `anyFamilyOn` whether cuts can run. A
    /// new `CutFamily` must be switched off in this declaration.
    public static let none = Cuts(gomory: false, knapsackCover: false, mir: false, clique: false)

    /// Whether `family` is switched on. The switch is exhaustive: a new family does not compile
    /// until it is handled here.
    public func isOn(_ family: CutFamily) -> Bool {
        switch family {
        case .gomory: return gomory
        case .knapsackCover: return knapsackCover
        case .mir: return mir
        case .clique: return clique
        }
    }

    /// Whether at least one family is on; `false` means no cut is ever separated.
    public var anyFamilyOn: Bool { CutFamily.allCases.contains(where: isOn) }

    /// The values as the cut loop reads them: `maxRounds` and `maxCutsPerRound` at least 0,
    /// `minEfficacy` at least 0 (NaN gives 0), `maxParallelism` 0 when NaN or at most 0, and 1
    /// when at or above 1 (the filter is off). `afterDropping` is read as it is. The stored values
    /// are never changed.
    public var normalized: Cuts {
        var result = self
        result.maxRounds = Swift.max(0, maxRounds)
        result.maxCutsPerRound = Swift.max(0, maxCutsPerRound)
        result.minEfficacy = minEfficacy.isNaN || minEfficacy < 0 ? 0 : minEfficacy
        result.maxParallelism = maxParallelism.isNaN || maxParallelism <= 0 ? 0 : Swift.min(1, maxParallelism)
        return result
    }
}

/// Why a row of the simplex tableau gave no Gomory cut (§6.5). Counted in
/// `CutSummary.gomoryRowsRefused`.
public enum GomoryRefusal: Sendable, Hashable, CaseIterable {
    /// The right-hand side of the row is an integer, or too near one.
    case fraction
    /// The row, or the cut made of it, holds a column without a finite bound that no other row
    /// could take out.
    case unbounded
    /// A column of the row has a lower bound above its upper bound.
    case crossedBounds
    /// A number of the row is not finite.
    case notFinite
    /// The rounding of the row leaves a cut that says nothing.
    case trivial
    /// Every coefficient of the row is an integer on an integer column: no cut, and no integer
    /// point satisfies the row.
    case noTerm
    /// The basic column of the row is continuous.
    case continuousBasicColumn
    /// The finished cut was rejected: too dense, or violated by too little.
    case cleaned
}

/// What the cutting planes did in one solve (§6.9). Counts are per `CutFamily`, held in
/// dictionaries so that a new family adds a key and no member. A zero count is never stored
/// (the initializer strips it), so equal summaries have equal dictionaries; read a count with
/// `separated[family, default: 0]`.
///
/// `==` compares `seconds` too, and two runs never take equal time: determinism and
/// "unchanged" comparisons use `withoutTime`.
public struct CutSummary: Sendable, Hashable {
    /// Separation rounds at the root that finished: cuts were added and the LP was solved again.
    public var rounds: Int
    /// Cuts found, before selection, per family.
    public private(set) var separated: [CutFamily: Int]
    /// Cuts added to the LP, per family.
    public private(set) var applied: [CutFamily: Int]
    /// Rows of the simplex tableau that were tried for a Gomory cut and gave none, per reason.
    public private(set) var gomoryRowsRefused: [GomoryRefusal: Int]
    /// Cuts still in the LP at the end of the root.
    public var kept: Int
    /// The root LP bound before the first round, in the sense of the model, as `objectiveValue`
    /// is; `nil` when no round ran.
    public var rootBoundBefore: Double?
    /// The root LP bound after the last round, in the sense of the model: on a maximization it is
    /// at most `rootBoundBefore`. `nil` when no round ran.
    public var rootBoundAfter: Double?
    /// LP iterations spent re-solving after cuts.
    public var lpIterations: Int
    /// Wall-clock seconds spent separating and re-solving.
    public var seconds: Double

    /// Creates a summary; the defaults give `.empty`.
    public init(
        rounds: Int = 0, separated: [CutFamily: Int] = [:], applied: [CutFamily: Int] = [:],
        gomoryRowsRefused: [GomoryRefusal: Int] = [:], kept: Int = 0, rootBoundBefore: Double? = nil, rootBoundAfter: Double? = nil, lpIterations: Int = 0,
        seconds: Double = 0
    ) {
        self.rounds = rounds
        precondition(
            separated.values.allSatisfy { $0 >= 0 } && applied.values.allSatisfy { $0 >= 0 }
                && gomoryRowsRefused.values.allSatisfy { $0 >= 0 }, "cut counts are not negative")
        self.separated = separated.filter { $0.value != 0 }
        self.applied = applied.filter { $0.value != 0 }
        self.gomoryRowsRefused = gomoryRowsRefused.filter { $0.value != 0 }
        self.kept = kept
        self.rootBoundBefore = rootBoundBefore
        self.rootBoundAfter = rootBoundAfter
        self.lpIterations = lpIterations
        self.seconds = seconds
    }

    /// Adds `separated` and `applied` cuts to the counts of `family`; a zero total leaves no entry.
    public mutating func count(_ family: CutFamily, separated: Int = 0, applied: Int = 0) {
        precondition(separated >= 0 && applied >= 0, "cut counts are not negative")
        if separated != 0 { self.separated[family, default: 0] += separated }
        if applied != 0 { self.applied[family, default: 0] += applied }
    }

    /// Adds one row refused for `reason` to the counts.
    public mutating func count(refused reason: GomoryRefusal) {
        gomoryRowsRefused[reason, default: 0] += 1
    }

    /// A copy with `seconds` set to 0: what determinism and "unchanged" comparisons use.
    public var withoutTime: CutSummary {
        var copy = self
        copy.seconds = 0
        return copy
    }

    /// No round ran: all counts zero, no bounds.
    public static let empty = CutSummary()
}
