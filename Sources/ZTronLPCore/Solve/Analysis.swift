// Analyses: the Decorator (specification §11.3).
//
// `SolutionAnalysis` is the interface every result conforms to. `SolveRecord` is the plain
// record every engine fills first; `AnalysisDecorator` forwards the record's properties and
// lets a concrete analysis add its own. A caller who only needs the status and the primal
// values reads any analysis the same way; a caller who needs the basis, the node count or the
// interior-point residuals reads the concrete type.
//
// Conventions for every analysis:
//   * all values are unscaled and refer to the problem as it was given to `solve`;
//   * `objectiveValue` and `bound` are in the model's own sense (maximization models report
//     the maximum, not its negation);
//   * `dual[i]` is the sensitivity of the reported objective to the right-hand side of row i,
//     and `reducedCosts` has n + m entries — structural columns, then logical columns — with
//     the logical entry of row i equal to `dual[i]` (§5.5).

/// The interface every result conforms to.
public protocol SolutionAnalysis: Sendable {
    var status: SolveStatus { get }
    /// `nil` without a primal solution.
    var objectiveValue: Double? { get }
    /// The proven bound on the optimal objective, in the model's own sense: a lower bound when
    /// minimizing, an upper bound when maximizing; `nil` when no bound was proven. On
    /// `.optimal` it lies within the gap tolerances of `objectiveValue` and equals it only
    /// when that gap is zero: always for an LP solve, and for a mixed-integer solve when the
    /// search closed the gap completely instead of stopping within it (`Gap`, README risk 10).
    var bound: Double? { get }
    /// `n` structural values, unscaled.
    var primal: [Double]? { get }
    /// `m` row duals (LP engines); `nil` for MIP results.
    var dual: [Double]? { get }
    /// `n + m` reduced costs, structural then logical.
    var reducedCosts: [Double]? { get }
    var seconds: Double { get }
    var warnings: [String] { get }
    /// The largest absolute excess of `primal` over a column bound and over a row bound of the
    /// problem as it was given. Integrality is not measured. `nil` where `primal` is `nil`. A
    /// point that is not a solution carries its violation too (an unbounded answer, the
    /// iterate of a stopped run). Some records with a point carry none: an analysis that does
    /// not measure it, and an answer of "infeasible" unless it is asked for
    /// (`Simplex.InfeasiblePointViolation`).
    var violation: Violation? { get }
    /// The risk defenses that fired in the solve (specification v0.2 §13.0), in the order of
    /// their first firing; empty when none did.
    var defenses: [DefenseEvent] { get }
}

extension SolutionAnalysis {
    /// An analysis that declares no violation reports none.
    public var violation: Violation? { nil }
    /// An analysis that declares no defenses reports none.
    public var defenses: [DefenseEvent] { [] }
}

/// The base record. Engines build it; decorators wrap it.
public struct SolveRecord: SolutionAnalysis {
    public var status: SolveStatus
    public var objectiveValue: Double?
    public var bound: Double?
    public var primal: [Double]?
    public var dual: [Double]?
    public var reducedCosts: [Double]?
    public var seconds: Double
    public var warnings: [String]
    public var violation: Violation?
    public var defenses: [DefenseEvent]

    public init(
        status: SolveStatus, objectiveValue: Double? = nil, bound: Double? = nil,
        primal: [Double]? = nil, dual: [Double]? = nil, reducedCosts: [Double]? = nil,
        seconds: Double = 0, warnings: [String] = [], violation: Violation? = nil,
        defenses: [DefenseEvent] = []
    ) {
        self.status = status
        self.objectiveValue = objectiveValue
        self.bound = bound
        self.primal = primal
        self.dual = dual
        self.reducedCosts = reducedCosts
        self.seconds = seconds
        self.warnings = warnings
        self.violation = violation
        self.defenses = defenses
    }
}

/// GoF Decorator: forwards the wrapped analysis, adds fields. A decorator may override a
/// forwarded property.
public protocol AnalysisDecorator: SolutionAnalysis {
    associatedtype Base: SolutionAnalysis
    var base: Base { get }
}

extension AnalysisDecorator {
    public var status: SolveStatus { base.status }
    public var objectiveValue: Double? { base.objectiveValue }
    public var bound: Double? { base.bound }
    public var primal: [Double]? { base.primal }
    public var dual: [Double]? { base.dual }
    public var reducedCosts: [Double]? { base.reducedCosts }
    public var seconds: Double { base.seconds }
    public var warnings: [String] { base.warnings }
    public var violation: Violation? { base.violation }
    public var defenses: [DefenseEvent] { base.defenses }
}

/// An analysis that can supply a simplex basis of the solved problem, when it has one.
///
/// `SimplexAnalysis` conforms directly; an interior-point analysis supplies the basis of its
/// crossover; a branch-and-bound analysis supplies its root's. The conditioning analyzer uses
/// this to find a basis without knowing the concrete analysis type.
public protocol BasisProviding {
    var finalBasis: Basis? { get }
}

/// Type erasure for `Automatic` and `Portfolio`; `unwrap` recovers the concrete analysis.
public struct AnySolutionAnalysis: SolutionAnalysis, BasisProviding {
    /// The name of the engine that produced the wrapped analysis.
    public let engine: String
    private let wrapped: any SolutionAnalysis

    public init(_ wrapped: some SolutionAnalysis, engine: String) {
        if let already = wrapped as? AnySolutionAnalysis {
            // Never nest erasures: `unwrap` should reach the concrete analysis in one step.
            self.wrapped = already.wrapped
        } else {
            self.wrapped = wrapped
        }
        self.engine = engine
    }

    /// The concrete analysis, when it has type `A`.
    public func unwrap<A: SolutionAnalysis>(as: A.Type = A.self) -> A? {
        wrapped as? A
    }

    /// The concrete analysis, for code of the package that asks what it can do and not of
    /// which type it is. Never an `AnySolutionAnalysis`.
    package var concrete: any SolutionAnalysis { wrapped }

    public var status: SolveStatus { wrapped.status }
    public var objectiveValue: Double? { wrapped.objectiveValue }
    public var bound: Double? { wrapped.bound }
    public var primal: [Double]? { wrapped.primal }
    public var dual: [Double]? { wrapped.dual }
    public var reducedCosts: [Double]? { wrapped.reducedCosts }
    public var seconds: Double { wrapped.seconds }
    public var warnings: [String] { wrapped.warnings }
    public var violation: Violation? { wrapped.violation }
    public var defenses: [DefenseEvent] { wrapped.defenses }

    public var finalBasis: Basis? { (wrapped as? any BasisProviding)?.finalBasis }
}

/// Variable-keyed view returned by the typed `solve`.
public struct Solution<V: LPVariable, A: SolutionAnalysis>: Sendable {
    public let analysis: A
    public let compiled: CompiledModel<V>

    /// Per column, the named lowered constraint that owns its lower (upper) bound: of those that
    /// imply exactly that bound, the first by name. Only the owner reports the bound's
    /// multiplier, so that tied constraints do not count it several times.
    private let lowerBoundOwner: [Int: String]
    private let upperBoundOwner: [Int: String]

    public init(analysis: A, compiled: CompiledModel<V>) {
        self.analysis = analysis
        self.compiled = compiled
        var lowerOwner: [Int: String] = [:]
        var upperOwner: [Int: String] = [:]
        let lp = compiled.lp
        for (name, constraint) in compiled.lowered {
            let j = constraint.column
            let a = constraint.coefficient
            guard j >= 0, j < lp.n, a != 0 else { continue }
            let impliedLower = a > 0 ? constraint.lower / a : constraint.upper / a
            let impliedUpper = a > 0 ? constraint.upper / a : constraint.lower / a
            if impliedLower == lp.xl[j] {
                if let current = lowerOwner[j], current <= name {} else { lowerOwner[j] = name }
            }
            if impliedUpper == lp.xu[j] {
                if let current = upperOwner[j], current <= name {} else { upperOwner[j] = name }
            }
        }
        self.lowerBoundOwner = lowerOwner
        self.upperBoundOwner = upperOwner
    }

    /// `analysis.status`.
    public var status: SolveStatus { analysis.status }

    public var objectiveValue: Double? { analysis.objectiveValue }

    /// The value of a variable; 0 for a variable absent from the model or when the solve
    /// produced no primal solution.
    public func value(of v: V) -> Double {
        guard let j = compiled.column[v], let primal = analysis.primal, j < primal.count else {
            return 0
        }
        return primal[j]
    }

    /// The values of every variable of the model the predicate accepts.
    public func values(where predicate: (V) -> Bool) -> [V: Double] {
        guard let primal = analysis.primal else { return [:] }
        var result: [V: Double] = [:]
        for (j, v) in compiled.variableAt.enumerated() where j < primal.count && predicate(v) {
            result[v] = primal[j]
        }
        return result
    }

    /// The dual of a named constraint; `nil` when the name is unknown or the analysis has no
    /// duals (MIP results).
    ///
    /// A one-variable constraint is lowered to a bound at compile time (§5.3) and has no row.
    /// Its dual is reconstructed from the reduced cost of its variable: the constraint
    /// receives the reduced cost when the bound it implies is the active one. When several
    /// named one-variable constraints imply that same bound, the multiplier is the bound's and
    /// is reported once: the first of them by name receives it and the others report 0, so the
    /// reported duals satisfy `Σ coefficient·dual = reduced cost` for that variable.
    public func dual(ofConstraintNamed name: String) -> Double? {
        if let row = compiled.rowNamed[name] {
            guard let dual = analysis.dual, row < dual.count else { return nil }
            return dual[row]
        }
        guard let lowered = compiled.lowered[name] else { return nil }
        guard analysis.dual != nil, let reduced = analysis.reducedCosts, let primal = analysis.primal
        else { return nil }
        let j = lowered.column
        guard j >= 0, j < primal.count, j < reduced.count, lowered.coefficient != 0 else { return 0 }
        let a = lowered.coefficient
        let impliedLower = a > 0 ? lowered.lower / a : lowered.upper / a
        let impliedUpper = a > 0 ? lowered.upper / a : lowered.lower / a
        let x = primal[j]
        let tolerance = 1e-7 * (1 + Swift.abs(x))
        // Work in the minimization form, where a column at its lower bound has d ≥ 0.
        let flip: Double = compiled.lp.sense == .maximize ? -1 : 1
        let d = flip * reduced[j]
        let lp = compiled.lp
        if d > 0, impliedLower == lp.xl[j], Swift.abs(x - impliedLower) <= tolerance {
            return lowerBoundOwner[j] == name ? flip * d / a : 0
        }
        if d < 0, impliedUpper == lp.xu[j], Swift.abs(x - impliedUpper) <= tolerance {
            return upperBoundOwner[j] == name ? flip * d / a : 0
        }
        return 0
    }

    /// The reduced cost of a variable; 0 for a variable absent from the model or when the
    /// analysis has no reduced costs.
    public func reducedCost(of v: V) -> Double {
        guard let j = compiled.column[v], let reduced = analysis.reducedCosts, j < reduced.count else {
            return 0
        }
        return reduced[j]
    }
}
