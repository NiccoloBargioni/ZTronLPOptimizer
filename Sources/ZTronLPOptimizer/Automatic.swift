// The `Automatic` strategy (specification §11.2, §8, §8.3; specification v0.2 §9.4).

import ZTronLPBranchAndBound
import ZTronLPCPSAT
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPMetal
import ZTronLPNumerics
import ZTronLPSimplex

/// Picks from the problem's shape: Simplex(.dual) when m ≤ 4,000, InteriorPoint(crossover:
/// .lite) above, and for a model with integer columns one of two choices (`choice(for:)`):
/// `.integerPortfolio` when every column is integer and CP-SAT accepts the model
/// (`CPSAT.accepts`: finite bounds and data that scales to integers, by CP-SAT's own test),
/// `.branchAndBound`, which is BranchAndBound(engine: Simplex(.primal)), for every other
/// model with integer columns (specification v0.2 §9.4). Returns a type-erased analysis.
///
/// For `.integerPortfolio`, a run with at least two threads is
/// `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])`: the two search the model
/// at the same time, each with half the threads and half the memory budget, and the first to
/// conclude gives the answer. The analysis is then a `PortfolioAnalysis` and `engine` is the
/// portfolio's name; the winner's own analysis is its `base`. What only branch and bound
/// reports (the root analysis and its basis, the node counts, the gap) is there when branch
/// and bound is the winner, and `finalBasis` is `nil` when CP-SAT is. Which of the two
/// concludes first can differ from run to run, and with it the optimal point reported where
/// a model has several, and, on a model on which a member ends within the relative gap of
/// `Tolerances.mipRelativeGap` without closing it, the objective by as much.
///
/// The two are given one model. A bound of a column or a side of a row that is not a whole
/// number but nearly one, which their tolerances could read in two ways, is given to both as
/// the whole number that the rule for an incumbent admits (`CPSAT.withWholeSides`): x + y =
/// 5 − 5e-7 is x + y = 5, x + y = 5 − 2e-6 has no solution. The final check of the answer and
/// the violation it states are on the problem as given.
///
/// With fewer than two threads a portfolio would run its members one after the other and the
/// first would use the whole limit. `.integerPortfolio` then runs branch and bound alone, as
/// `.branchAndBound` does, on the model as the portfolio would read it, and says so in the
/// warning "one thread: the integer portfolio was not used": the first of the analysis's
/// `warnings`, and a `.warning` event directly after `.started`.
///
/// A model with dense columns and more than 10,000 rows goes to the sparse-QR simplex instead
/// of the interior point: a column with more than 30% nonzeros makes the normal equations
/// dense (§8.3).
///
/// Like every facade strategy, `Automatic` attaches the GPU tier to the run when
/// `context.metal` allows it and nothing is attached yet; the engines themselves never import
/// the Metal target (§3, §6.4).
public struct Automatic: SolverStrategy {
    /// What `Automatic` runs for a problem.
    public enum Choice: Sendable, Hashable {
        /// `BranchAndBound(engine: Simplex(.primal))`: the model has integer columns, and
        /// either a continuous column too or data that CP-SAT does not accept.
        case branchAndBound
        /// `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])`: every column is
        /// integer and CP-SAT accepts the model (`CPSAT.accepts`). The choice does not depend
        /// on the number of threads; what a run with fewer than two does is said at `Automatic`.
        case integerPortfolio
        /// `Simplex(.dual)`: an LP with at most 4,000 rows.
        case dualSimplex
        /// `InteriorPoint(crossover: .lite)`: an LP with more than 4,000 rows.
        case interiorPoint
        /// `Simplex(.dual, factorization: .sparseQR)`: more than 10,000 rows and dense columns.
        case sparseSimplex
    }

    /// The row count above which an LP goes to the interior point.
    public static let interiorPointRows = OptimizerConstants.interiorPointRows
    /// The row count above which dense columns route an LP to the sparse-QR simplex.
    public static let denseColumnRows = OptimizerConstants.denseColumnRows
    /// A column is dense when more than this fraction of the rows have an entry in it.
    public static let denseColumnFraction = OptimizerConstants.denseColumnFraction

    /// The cutting planes of the branch and bound it runs for a model with integer columns,
    /// alone or in the integer portfolio (`.none` by default); the LP engines it may choose
    /// and CP-SAT take none.
    public let cuts: Cuts

    public init(cuts: Cuts = .none) {
        self.cuts = cuts
    }

    public var engineName: String { "Automatic" }

    /// The warning of a run that chose `.integerPortfolio` and has fewer than two threads.
    static let oneThreadWarning = "one thread: the integer portfolio was not used"

    /// `context` with `warning` reported to its listener directly after the solve's
    /// `.started`, in the same call of the listener's task: the solve's own events are
    /// otherwise untouched, and `.finished` stays the last one (rule L10).
    private static func announcing(_ warning: String, in context: SolveContext) -> SolveContext {
        guard let progress = context.progress else { return context }
        var copy = context
        copy.progress = { event in
            progress(event)
            if case .started = event { progress(.warning(warning)) }
        }
        return copy
    }

    /// `analysis` with `warning` before its own warnings, the order in which the listener
    /// got them; everything else is the search's, but for the violation of the point where the
    /// search was given another problem that stands for `given`: that is measured on `given`.
    private static func adding<Root: SolutionAnalysis>(
        _ warning: String, to analysis: BranchAndBoundAnalysis<Root>, standingFor given: CompiledLP?
    ) -> BranchAndBoundAnalysis<Root> {
        var record = analysis.base
        record.warnings.insert(warning, at: 0)
        if let given, record.violation != nil, let point = record.primal {
            record.violation = Violation(of: point, on: given)
        }
        return BranchAndBoundAnalysis(
            base: record, root: analysis.root, gap: analysis.gap, nodesProcessed: analysis.nodesProcessed,
            nodesOpen: analysis.nodesOpen, lpIterations: analysis.lpIterations, incumbents: analysis.incumbents,
            incumbentHistory: analysis.incumbentHistory, cuts: analysis.cuts)
    }

    /// The branch and bound of a model with integer columns: what the choice `.branchAndBound`
    /// runs, and the first member of the integer portfolio. The node engine stays
    /// `Simplex(.primal)` until gate G7 decides (specification v0.2, group AUT-01).
    package var branchAndBound: BranchAndBound<Simplex> {
        BranchAndBound(engine: Simplex(.primal), cuts: cuts)
    }

    /// What the choice `.integerPortfolio` runs when the run has a thread for each member:
    /// `branchAndBound` and `CPSAT()` (specification v0.2 §9.4).
    package var integerPortfolio: Portfolio {
        Portfolio([branchAndBound, CPSAT()])
    }

    /// The engine `Automatic` selects for `problem`. For a model whose columns are all
    /// integer this loads the model as CP-SAT does, once (`CPSAT.accepts`).
    public static func choice(for problem: CompiledLP) -> Choice {
        if problem.hasIntegerColumns {
            let everyColumnIsInteger = problem.integerMask().allSatisfy { $0 }
            return everyColumnIsInteger && CPSAT.accepts(problem) ? .integerPortfolio : .branchAndBound
        }
        if problem.m <= interiorPointRows { return .dualSimplex }
        if problem.m > denseColumnRows && hasDenseColumn(problem) { return .sparseSimplex }
        return .interiorPoint
    }

    /// Whether any column has more than 30% nonzeros.
    public static func hasDenseColumn(_ problem: CompiledLP) -> Bool {
        let limit = denseColumnFraction * Double(problem.m)
        for j in 0..<problem.n where Double(problem.a.colStart[j + 1] - problem.a.colStart[j]) > limit {
            return true
        }
        return false
    }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> AnySolutionAnalysis {
        let context = context.attachingMetal()
        switch Self.choice(for: problem) {
        case .branchAndBound:
            let strategy = branchAndBound
            return AnySolutionAnalysis(try await strategy.solve(problem, context: context), engine: strategy.engineName)
        case .integerPortfolio:
            // A portfolio with fewer threads than members runs them in turn, and the first
            // would use the whole limit (§9.4): without a thread for each, branch and bound
            // runs alone, as for `.branchAndBound`, and the answer says so. Either way the
            // model is the one both members read alike.
            let portfolio = integerPortfolio
            let whole = CPSAT.withWholeSides(problem)
            let given = whole == nil ? nil : problem
            guard context.resolvedThreads >= portfolio.strategies.count else {
                let strategy = branchAndBound
                // The search runs on the model with whole sides and names its optimum on the
                // model as given (`BeyondTheCheck`), as the portfolio below does.
                let analysis = try await strategy.solve(
                    whole ?? problem, standingFor: given,
                    context: Self.announcing(Self.oneThreadWarning, in: context))
                return AnySolutionAnalysis(
                    Self.adding(Self.oneThreadWarning, to: analysis, standingFor: given), engine: strategy.engineName)
            }
            return AnySolutionAnalysis(
                try await portfolio.solve(whole ?? problem, standingFor: given, context: context),
                engine: portfolio.engineName)
        case .dualSimplex:
            let strategy = Simplex(.dual)
            return AnySolutionAnalysis(try await strategy.solve(problem, context: context), engine: strategy.engineName)
        case .interiorPoint:
            let strategy = InteriorPoint(crossover: .lite)
            return AnySolutionAnalysis(try await strategy.solve(problem, context: context), engine: strategy.engineName)
        case .sparseSimplex:
            let strategy = Simplex(.dual, factorization: .sparseQR)
            return AnySolutionAnalysis(try await strategy.solve(problem, context: context), engine: strategy.engineName)
        }
    }
}
