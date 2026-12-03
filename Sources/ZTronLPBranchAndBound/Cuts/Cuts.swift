// Cutting-plane options and the per-solve summary (specification §6.9).

/// A family of cutting planes. Later revisions add cases. Code that switches over it does so
/// exhaustively, without `default`, so that a new family must be handled everywhere.
public enum CutFamily: Sendable, Hashable, CaseIterable {
    /// Gomory mixed-integer cuts read from the optimal tableau.
    case gomory
    /// Lifted knapsack cover cuts.
    case knapsackCover
}

/// The cutting-plane options of `BranchAndBound` (§6.9).
public struct Cuts: Sendable, Hashable {
    /// Separate Gomory mixed-integer cuts.
    public var gomory: Bool = true
    /// Separate knapsack cover cuts.
    public var knapsackCover: Bool = true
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

    /// Creates options; every parameter defaults to the value of `.default`.
    public init(
        gomory: Bool = true, knapsackCover: Bool = true, maxRounds: Int = 10, maxCutsPerRound: Int = 100,
        minEfficacy: Double = 1e-5, maxParallelism: Double = 0.9
    ) {
        self.gomory = gomory
        self.knapsackCover = knapsackCover
        self.maxRounds = maxRounds
        self.maxCutsPerRound = maxCutsPerRound
        self.minEfficacy = minEfficacy
        self.maxParallelism = maxParallelism
    }

    /// Both families on, at most 10 rounds of 100 cuts, efficacy at least 1e-5, parallelism at most 0.9.
    public static let `default` = Cuts()
    /// Every family off. Numeric limits keep their defaults, so `Cuts(gomory: false,
    /// knapsackCover: false, maxRounds: 5) != .none`: ask `anyFamilyOn` whether cuts can run. A
    /// new `CutFamily` must be switched off in this declaration.
    public static let none = Cuts(gomory: false, knapsackCover: false)

    /// Whether `family` is switched on. The switch is exhaustive: a new family does not compile
    /// until it is handled here.
    public func isOn(_ family: CutFamily) -> Bool {
        switch family {
        case .gomory: return gomory
        case .knapsackCover: return knapsackCover
        }
    }

    /// Whether at least one family is on; `false` means no cut is ever separated.
    public var anyFamilyOn: Bool { CutFamily.allCases.contains(where: isOn) }

    /// The values as the cut loop reads them: `maxRounds` and `maxCutsPerRound` at least 0,
    /// `minEfficacy` at least 0 (NaN gives 0), `maxParallelism` 0 when NaN or at most 0, and 1
    /// when at or above 1 (the filter is off). The stored values are never changed.
    public var normalized: Cuts {
        var result = self
        result.maxRounds = Swift.max(0, maxRounds)
        result.maxCutsPerRound = Swift.max(0, maxCutsPerRound)
        result.minEfficacy = minEfficacy.isNaN || minEfficacy < 0 ? 0 : minEfficacy
        result.maxParallelism = maxParallelism.isNaN || maxParallelism <= 0 ? 0 : Swift.min(1, maxParallelism)
        return result
    }
}

/// What the cutting planes did in one solve (§6.9). Counts are per `CutFamily`, held in
/// dictionaries so that a new family adds a key and no member. A zero count is never stored
/// (the initializer strips it), so equal summaries have equal dictionaries; read a count with
/// `separated[family, default: 0]`.
///
/// `==` compares `seconds` too, and two runs never take equal time: determinism and
/// "unchanged" comparisons use `withoutTime`.
public struct CutSummary: Sendable, Hashable {
    /// Separation rounds run at the root.
    public var rounds: Int
    /// Cuts found, before selection, per family.
    public private(set) var separated: [CutFamily: Int]
    /// Cuts added to the LP, per family.
    public private(set) var applied: [CutFamily: Int]
    /// Cuts still in the LP at the end of the root.
    public var kept: Int
    /// The root LP bound before the first round; `nil` when no round ran.
    public var rootBoundBefore: Double?
    /// The root LP bound after the last round; `nil` when no round ran.
    public var rootBoundAfter: Double?
    /// LP iterations spent re-solving after cuts.
    public var lpIterations: Int
    /// Wall-clock seconds spent separating and re-solving.
    public var seconds: Double

    /// Creates a summary; the defaults give `.empty`.
    public init(
        rounds: Int = 0, separated: [CutFamily: Int] = [:], applied: [CutFamily: Int] = [:],
        kept: Int = 0, rootBoundBefore: Double? = nil, rootBoundAfter: Double? = nil, lpIterations: Int = 0,
        seconds: Double = 0
    ) {
        self.rounds = rounds
        precondition(
            separated.values.allSatisfy { $0 >= 0 } && applied.values.allSatisfy { $0 >= 0 }, "cut counts are not negative")
        self.separated = separated.filter { $0.value != 0 }
        self.applied = applied.filter { $0.value != 0 }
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

    /// A copy with `seconds` set to 0: what determinism and "unchanged" comparisons use.
    public var withoutTime: CutSummary {
        var copy = self
        copy.seconds = 0
        return copy
    }

    /// No round ran: all counts zero, no bounds.
    public static let empty = CutSummary()
}
