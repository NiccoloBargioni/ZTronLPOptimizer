// The public branch-and-bound strategy (specification §9, §11.2) and its analysis (§11.3).

import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex

/// How the branching variable is chosen (§9.5).
public enum BranchingRule: Sendable, Hashable {
    /// The integer column whose LP value is farthest from an integer.
    case mostFractional
    /// Pseudocost branching with reliability: a candidate is strong-branched until it has
    /// `reliability` pseudocost observations per direction. Probes are capped at 50 simplex
    /// iterations.
    case pseudocost(reliability: Int)
    /// Strong branching on the `candidates` most fractional columns.
    case strong(candidates: Int)
}

/// Which open node a worker takes next (§9.5).
public enum NodeSelection: Sendable, Hashable {
    /// Pure best-bound.
    case bestBound
    /// Best-bound with plunging: after a node the worker dives into one child while
    /// depth < `maxDepth` and the child bound is within 10% of the global best bound.
    case bestBoundWithPlunging(maxDepth: Int)
    /// Depth-first.
    case depthFirst
}

/// What the root presolve of a search does to the problem (specification v0.2 §7.7).
public enum MILPPresolve: Sendable, Hashable {
    /// Bounds are tightened and every row and column is kept (`Presolve.Mode.boundsOnly`):
    /// node LPs, bases and the root analysis live in the columns of the problem as given.
    case boundsOnly
    /// Rows and columns are removed (`Presolve.Mode.reduceMILP` under
    /// `Presolve.Options.Rules.milp`) and the search runs on the reduced problem: node LPs,
    /// bases, bound changes, pseudocosts, cuts and heuristics live in its columns. The
    /// answer's `primal` is the incumbent through `Presolve.expandPrimal`, in the columns of
    /// the problem as given. Before the tree sees a candidate, the candidate is expanded and
    /// must pass the incumbent rule on the problem as given (specification v0.2 §4.1); one
    /// that does not is dropped, and one warning gives their count. A search that ends
    /// without a point after it dropped one ends `.numericalFailure`, not `.infeasible`.
    /// Every objective reported (`objectiveValue`, the `.newIncumbent` events,
    /// `incumbentHistory`) is the objective of the problem as given at the expanded point;
    /// `bound` and the `.boundImproved` events are bounds of the reduced problem, whose
    /// constant holds the cost of the removed columns.
    ///
    /// What the presolve finds by itself is the answer: a model it proves infeasible is
    /// `.infeasible`; a model it solves is `.optimal` at the expanded point, once the
    /// problem as given admits that point; a column it records as improving forever makes
    /// the answer `.infeasibleOrUnbounded`, with a warning, also for a model without integer
    /// columns (`.infeasible` where the root LP shows the rest of the model to have no
    /// point). That record is checked first: where its ray does not pass
    /// `CompiledLP.rayCheck` on the problem as given, the search runs as with `.boundsOnly`
    /// and a warning says so.
    case reduce
}

/// The primal heuristics that run during the search (§9.5).
public struct Heuristics: Sendable, Hashable {
    /// Simple rounding after every node LP.
    public var rounding: Bool
    /// Fractional diving at the root and every `divingInterval` nodes.
    public var diving: Bool
    public var divingInterval: Int
    public var divingMaxDepth: Int
    /// LP iterations one dive may spend.
    public var divingIterationLimit: Int
    /// Randomized rounding candidates generated per node when the `batchedActivity` kernel
    /// is available to screen them (§6.4); at most 1,024.
    public var roundingBatch: Int

    public init(
        rounding: Bool = true, diving: Bool = true, divingInterval: Int = 100, divingMaxDepth: Int = 50,
        divingIterationLimit: Int = 500, roundingBatch: Int = 128
    ) {
        self.rounding = rounding
        self.diving = diving
        self.divingInterval = Swift.max(1, divingInterval)
        self.divingMaxDepth = divingMaxDepth
        self.divingIterationLimit = divingIterationLimit
        self.roundingBatch = Swift.min(Swift.max(0, roundingBatch), KernelThresholds.batchedActivityMaxBatch)
    }

    /// Rounding after every node, diving at the root and every 100 nodes (depth ≤ 50, LP
    /// iterations ≤ 500).
    public static let `default` = Heuristics()
    /// No heuristics.
    public static let none = Heuristics(rounding: false, diving: false)
}

/// The techniques of the tree beyond branching and bounding (specification v0.2 §8.8 to
/// §8.12), each a switch, all off by default: `BranchAndBound(search: .none)` is the search as
/// it was before any of them was built, to the bit.
public struct SearchOptions: Sendable, Hashable {
    /// Propagation at the nodes (§8.8; group TRE-01): the tree keeps global bounds, tightened
    /// by a propagation at the root and by reduced-cost fixing at every improving incumbent,
    /// and each node is propagated before its LP.
    public var nodePropagation: Bool
    /// Dual proofs (§8.9; group TRE-02). No code stands behind this flag yet: a search with it
    /// set does exactly what it does without it.
    public var dualProofs: Bool
    /// Restarts (§8.11; group TRE-04). No code stands behind this flag yet: a search with it
    /// set does exactly what it does without it.
    public var restarts: Bool
    /// Symmetry (§8.12; group SYM). No code stands behind this flag yet: a search with it set
    /// does exactly what it does without it.
    public var symmetry: Bool

    public init(
        nodePropagation: Bool = false, dualProofs: Bool = false, restarts: Bool = false, symmetry: Bool = false
    ) {
        self.nodePropagation = nodePropagation
        self.dualProofs = dualProofs
        self.restarts = restarts
        self.symmetry = symmetry
    }

    /// Every technique off: the default of `BranchAndBound`.
    public static let none = SearchOptions()
}

/// The optimality gap at which the search stops.
public struct Gap: Sendable, Hashable {
    /// (incumbent − bound) / max(1, |incumbent|).
    public var relative: Double
    /// incumbent − bound.
    public var absolute: Double

    public init(relative: Double = 1e-4, absolute: Double = 1e-6) {
        self.relative = relative
        self.absolute = absolute
    }

    /// The difference between incumbent and bound that counts as closed.
    func slack(for incumbent: Double) -> Double {
        Swift.max(absolute, relative * Swift.max(1, Swift.abs(incumbent)))
    }
}

/// One improvement of the incumbent.
public struct IncumbentEvent: Sendable, Hashable {
    /// In the model's own sense.
    public let objective: Double
    /// The node that produced it (0 is the root).
    public let node: Int
    public let seconds: Double
    /// "lp", "rounding" or "diving"; "feasibility" for the point of an answer `.unbounded`
    /// (specification v0.2 §9.5).
    public let source: String
}

/// The MIP result: status, incumbent, proven bound, gap, node and iteration counts and the
/// incumbent history, decorating the engine's own full analysis of the root LP (§9.6).
public struct BranchAndBoundAnalysis<RootAnalysis: SolutionAnalysis>: AnalysisDecorator, BasisProviding {
    /// MIP status, incumbent objective, proven bound.
    public let base: SolveRecord
    /// The engine's full analysis of the root LP: the relaxation of the problem as given,
    /// without cutting planes (specification v0.2 §6.8). What the cuts made of its bound is in
    /// `cuts`.
    ///
    /// With `BranchAndBound(presolve: .reduce)` it is the relaxation of the presolved problem
    /// that the engine solved (specification v0.2 §7.7), and the answer's warnings say so:
    /// "the root analysis describes the presolved relaxation". Its `primal` is that
    /// relaxation's point expanded to the columns of the problem as given; `dual` and
    /// `reducedCosts` are `nil`, and so are the rays of a simplex analysis; status, objective,
    /// bound and counts are the engine's for the presolved problem. The analysis of an engine
    /// that is not the package's simplex or interior point cannot be rebuilt and keeps the
    /// presolved problem's rows and columns.
    public let root: RootAnalysis
    /// The relative gap between incumbent and bound; `nil` without an incumbent.
    public let gap: Double?
    public let nodesProcessed: Int
    public let nodesOpen: Int
    /// The LP iterations of the search: the root, every node LP, the dives and the
    /// strong-branching probes, each as its engine counted it. The probes of a node engine
    /// that does not implement `countedProbe` are not counted. The re-solves of the cut loop
    /// are not in this number: they are `cuts.lpIterations`. An answer given before the tree
    /// without an optimum (a root LP that is infeasible, unbounded or unfinished; a model that
    /// the bounds, the cut loop or the propagation at the root prove infeasible) has 0 here: the root's iterations are then
    /// in `root` alone. Behind an unbounded root LP of a model with integer columns a search
    /// for one feasible point decides the answer (specification v0.2 §9.5): its nodes and
    /// iterations are not counted here or in `nodesProcessed`.
    public let lpIterations: Int
    public let incumbents: Int
    /// Objective, node, seconds, source. An answer `.unbounded` of a model with integer
    /// columns has one entry: its `primal`, the feasible point that proves the answer together
    /// with the root's ray, with the source "feasibility" (specification v0.2 §9.5).
    public let incumbentHistory: [IncumbentEvent]
    /// What the cutting planes did at the root (specification v0.2 §6.8); `.empty` when no
    /// family is switched on, when the search ended
    /// before the loop (a root LP that is not optimal, a model without integer columns) and
    /// when the loop made no round, except that its seconds and what its separators found and
    /// refused are then still counted. `rootBoundBefore` is the checked bound of the root LP,
    /// the one the tree would have started from: `root.objectiveValue` up to rounding, and
    /// infinite where the engine gives no checked bound.
    public let cuts: CutSummary
    /// How many of `nodesProcessed` the propagation over the node's bounds closed before any
    /// LP was solved for them (`SearchOptions.nodePropagation`; specification v0.2 §8.8). 0
    /// without the option.
    public let nodesClosedByPropagation: Int

    public init(
        base: SolveRecord, root: RootAnalysis, gap: Double?, nodesProcessed: Int, nodesOpen: Int,
        lpIterations: Int, incumbents: Int, incumbentHistory: [IncumbentEvent], cuts: CutSummary = .empty,
        nodesClosedByPropagation: Int = 0
    ) {
        self.nodesClosedByPropagation = nodesClosedByPropagation
        self.base = base
        self.root = root
        self.gap = gap
        self.nodesProcessed = nodesProcessed
        self.nodesOpen = nodesOpen
        self.lpIterations = lpIterations
        self.incumbents = incumbents
        self.incumbentHistory = incumbentHistory
        self.cuts = cuts
    }

    /// The root LP's basis, when the engine's analysis has one.
    ///
    /// With `BranchAndBound(presolve: .reduce)` it is the basis of the presolved relaxation
    /// through `Presolve.expandBasis`: a status for every column and row of the problem as
    /// given, with as many basic as it has rows. It is a start for an engine, not an optimal
    /// basis of the relaxation of the problem as given: the presolve of that mode has no dual
    /// postsolve, and it tightens bounds of integer columns that the expansion does not
    /// restore (`Presolve.hasDualPostsolve`).
    public var finalBasis: Basis? { (root as? any BasisProviding)?.finalBasis }
}

/// The root analysis of a search with `presolve: .reduce` (specification v0.2 §7.7). The
/// engine solved the relaxation of the reduced problem, so its analysis has that problem's
/// rows and columns. Here it is put into the shape of the problem as given, as far as the
/// presolve's maps go:
///
/// - the point is expanded (`Presolve.expandPrimal`), and a violation the engine measured is
///   measured again, at the expanded point on the problem as given;
/// - duals and reduced costs are `nil`, because mode `.reduceMILP` has no dual postsolve
///   (`Presolve.hasDualPostsolve`); the rays of a simplex analysis, vectors of the reduced
///   problem, are `nil` for the same reason;
/// - the basis goes through `Presolve.expandBasis(_:duals:primal:)`: a status for every
///   column and row with as many basic as there are rows, a start for an engine and not an
///   optimal basis of the relaxation of the problem as given. A basis that has not the
///   reduced problem's shape (a root stopped before it began) is left as it is.
///
/// Status, objective, bound, iteration counts and the analysis's own warnings stay the
/// engine's: they describe the presolved relaxation, which the search says in one warning
/// (`warning`). Only the analyses of the package's own engines can be rebuilt
/// (`SimplexAnalysis`, `InteriorPointAnalysis`); another engine's is returned as it is.
enum ReducedRoot {
    /// The warning of a search on a reduced problem about its root analysis.
    static let warning = "the root analysis describes the presolved relaxation"

    static func expanded<Analysis: SolutionAnalysis>(_ root: Analysis, through pre: Presolve) -> Analysis {
        if let simplex = root as? SimplexAnalysis {
            return (expandedSimplex(simplex, through: pre) as? Analysis) ?? root
        }
        if let interior = root as? InteriorPointAnalysis {
            return (expandedInterior(interior, through: pre) as? Analysis) ?? root
        }
        return root
    }

    static func expandedRecord(_ record: SolveRecord, through pre: Presolve) -> SolveRecord {
        var expanded = record
        if let x = record.primal, x.count == pre.reduced.n {
            let point = pre.expandPrimal(x)
            expanded.primal = point
            if record.violation != nil { expanded.violation = Violation(of: point, on: pre.original) }
        }
        expanded.dual = nil
        expanded.reducedCosts = nil
        return expanded
    }

    static func expandedSimplex(_ root: SimplexAnalysis, through pre: Presolve) -> SimplexAnalysis {
        let reduced = pre.reduced
        var basis = root.basis
        if basis.status.count == reduced.n + reduced.m {
            // `expandBasis` takes the duals in minimization form; a record holds them in the
            // model's sense. Duals or a point of another length are ignored there.
            let flip: Double = reduced.sense == .maximize ? -1 : 1
            basis = pre.expandBasis(
                basis, duals: (root.base.dual ?? []).map { flip * $0 }, primal: root.base.primal ?? [])
        }
        return SimplexAnalysis(
            base: expandedRecord(root.base, through: pre), method: root.method, basis: basis,
            iterations: root.iterations, phase1Iterations: root.phase1Iterations,
            refactorizations: root.refactorizations, degeneracy: root.degeneracy, primalRay: nil, dualRay: nil)
    }

    static func expandedInterior(_ root: InteriorPointAnalysis, through pre: Presolve) -> InteriorPointAnalysis {
        InteriorPointAnalysis(
            base: expandedRecord(root.base, through: pre), iterations: root.iterations, finalMu: root.finalMu,
            primalResidual: root.primalResidual, dualResidual: root.dualResidual,
            crossover: root.crossover.map { expandedSimplex($0, through: pre) })
    }
}

/// How the feasibility search of a strategy ended (`BranchAndBound.feasibilitySearch`,
/// specification v0.2 §9.5).
package enum FeasibilityOutcome: Sendable, Hashable {
    /// The search returned a point, and the problem as handed in admits it.
    case feasible
    /// The search proved that the problem has no point.
    case infeasible
    /// Neither: a limit, a cancellation, a numerical failure, a point that is not admitted.
    case undecided
}

/// Parallel branch and bound. The node LP engine is a `NodeLPStrategy`: `Simplex(.primal)` by
/// default, `Simplex(.dual)`, `InteriorPoint` or a user-defined engine.
///
/// `.optimal` means that the bound the search proved is within `gap` of the incumbent. A
/// search that runs out of nodes with its bound outside the gap ends
/// `.feasible(stoppedBy: .searchExhausted)`: the incumbent is the best point found, and `bound`
/// and `gap` say what is proven. The bound comes from the checked bounds of the node LPs
/// (`NodeLPResult.dualBound`), so a user-defined engine that gives none proves nothing.
///
/// On the default: the dual simplex is the textbook fit for branch and bound — after a bound
/// change the parent basis stays dual feasible, so the dual method restarts with no phase 1,
/// and its iterates give valid lower bounds that allow a cutoff before optimality. The primal
/// default remains correct (`.incremental` warm starts run the composite phase 1 from the
/// parent basis) but node LPs cannot stop early on cutoff. The specification expects 1.5–3×
/// fewer node iterations with `BranchAndBound(engine: Simplex(.dual))`; on the MIPLIB 3 set
/// the primal engine took 0.60–1.65× the dual's (README, measured performance).
public struct BranchAndBound<Engine: NodeLPStrategy>: SolverStrategy {
    public let engine: Engine
    public let branching: BranchingRule
    public let nodeSelection: NodeSelection
    public let heuristics: Heuristics
    /// The cutting planes (specification v0.2 §6.9); `.none` by default. With a family switched
    /// on, the cut loop (§6.3) runs once, after the root LP of a model with integer columns
    /// and before the tree. An engine whose state is not a `Basis` has the LP solved by the loop
    /// itself and the LP with the cuts solved again by the engine (§6.4). The tree then searches the LP with the cuts that
    /// are binding at the end of the loop as rows, and starts from the loop's bound. Ask
    /// `cuts.anyFamilyOn`, not `== .none`, whether cuts can run.
    public let cuts: Cuts
    /// What the root presolve does to the problem (specification v0.2 §7.7): `.boundsOnly`
    /// by default.
    public let presolve: MILPPresolve
    /// The techniques of the tree beyond branching and bounding (specification v0.2 §8.8 to
    /// §8.12): `.none` by default, and then the search is what it was before they were built.
    /// The search for a point behind an unbounded root LP (`feasibilitySearch`) is a copy of
    /// this strategy and has the same options.
    public let search: SearchOptions
    public let gap: Gap
    /// The most nodes the search processes; the root always counts as one. Reaching the limit
    /// stops the search (`stoppedBy: .nodeLimit`), unless the node that reaches it also ends
    /// the search — nothing is left to process, or the gap closed. Then the result is the
    /// one the search without a limit gives.
    public let nodeLimit: Int?
    /// Single worker, depth-first with best-bound restarts every 1,000 nodes: identical
    /// results and identical event sequences across runs (rule C9), whatever
    /// `SolveContext.threads` is. Spare threads only run strong-branching probes, on private
    /// engines, and what a probe computes does not depend on how many tasks share them.
    public let deterministic: Bool
    public let seed: UInt64
    /// The rules of the root presolve, a run in mode `.boundsOnly` at the engine's tolerances:
    /// `.all` by default, which holds bound tightening by activity (rule M1, specification
    /// v0.2 §7.3) since PRE-21.6. A set without a rule gives the search the model as that
    /// rule would have left it alone: for a comparison, or for a model whose situation a
    /// rule would decide before the tree sees it. The cut loop and the tree read the bounds
    /// this presolve leaves. With `presolve: .reduce` the run is one of mode `.reduceMILP`
    /// under `Rules.milp` less the rules this set leaves out of `.all` (`rootPresolve`).
    public let presolveRules: Presolve.Options.Rules
    /// How the root presolve's rule M1 reads the tolerance
    /// (`Presolve.Options.boundTighteningTolerance`): `.column` by default, the reading of
    /// HiGHS; `.row` takes a bound only where no point the incumbent rule admits lies
    /// outside it. A switch for the measurement that decides between the two
    /// (specification §13.17 item 42).
    public let boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance
    /// The search ends at its first incumbent (specification v0.2 §9.5): the tree closes with
    /// `CloseReason.firstIncumbent` and takes no second point, and the answer is that point
    /// with the status `.feasible(stoppedBy: .nodeLimit)`. A package option, off by default
    /// and in no initializer: only the feasibility search behind an unbounded relaxation
    /// sets it, on a copy of the strategy, and it reads the point; that status reaches no
    /// caller. A model without integer columns has no tree and answers as without it.
    package var stopAtFirstIncumbent: Bool = false
    /// A package test seam (specification v0.2 §9.5, row UNB-01.5): where it is set, a search
    /// behind an unbounded root LP whose ray passed does not run its search for a point and
    /// takes this as its outcome, without a point. `.undecided` stands for a limit and gives
    /// the answer `.infeasibleOrUnbounded` with its warning; `.infeasible` gives `.infeasible`;
    /// `.feasible` has no point to show, and without a point nothing is called unbounded:
    /// the answer is the undecided one. `nil`, and in no initializer: no caller sets it.
    package var feasibilityOutcomeOverride: FeasibilityOutcome? = nil

    public init(
        engine: Engine,
        branching: BranchingRule = .pseudocost(reliability: 4),
        nodeSelection: NodeSelection = .bestBoundWithPlunging(maxDepth: 32),
        heuristics: Heuristics = .default,
        // `.none` by the verdict of specification v0.2 §11 (row CUT-18.3, `ZTronLPBenchmarks mip-cuts`
        // in a release build on 2026-12-18, 8 cores): primal nodes, optimal 10/10, nodes halved on
        // 4 of 10 (5 needed), worst slowdown 3.95x (1.25x allowed), seconds 19.4 -> 28.6; dual
        // nodes, optimal 9/10 (`egout` ended in a numerical failure), nodes halved on 4, worst
        // slowdown 1.81x, seconds 18.2 -> 18.8.
        cuts: Cuts = .none,
        presolve: MILPPresolve = .boundsOnly,
        search: SearchOptions = .none,
        gap: Gap = Gap(relative: 1e-4, absolute: 1e-6),
        nodeLimit: Int? = nil,
        deterministic: Bool = false,
        seed: UInt64 = 0,
        presolveRules: Presolve.Options.Rules = .all,
        boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance = .column
    ) {
        self.engine = engine
        self.branching = branching
        self.nodeSelection = nodeSelection
        self.heuristics = heuristics
        self.cuts = cuts
        self.presolve = presolve
        self.search = search
        self.gap = gap
        self.nodeLimit = nodeLimit
        self.deterministic = deterministic
        self.seed = seed
        self.presolveRules = presolveRules
        self.boundTighteningTolerance = boundTighteningTolerance
    }

    public var engineName: String { "BranchAndBound<\(engine.engineName)>" }

    public func solve(_ problem: CompiledLP, context: SolveContext) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        do {
            let analysis = try await runSearch(problem, context: context, sink: sink, started: started)
            await sink.finish(status: analysis.status, seconds: analysis.seconds)
            return analysis
        } catch {
            await sink.finish(status: .numericalFailure("\(error)"), seconds: secondsSince(started))
            throw error
        }
    }

    // MARK: - The search

    /// The search itself. It was `search(_:context:sink:started:)` until the strategy gained the
    /// property `search` (row TRE-01.1); inside it `search` is the `TreeSearch` of the workers,
    /// and the options are `self.search`.
    private func runSearch(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let deadline = Deadline.after(seconds: context.timeLimit)
        let nested = context.nested()
        var warnings: [String] = []
        // What the cut loop did; `.empty` for every answer given before it runs.
        var cutSummary = CutSummary.empty

        // The root presolve (`rootPresolve`); what `.reduce` makes of it follows below. With
        // `.boundsOnly`, the bound-only presolve: integer bounds rounded inward, singleton rows turned into
        // bounds, bounds tightened by activity (M1), and rules P2, P3 and P4 as bound
        // changes (a row that cannot bind has its sides set to their infinity, a forcing
        // row and a dominated column fix through the bounds), with every row and column
        // kept so that node LPs, bases and bound changes all live in the original column
        // space. The problem the search and the root analysis read is that one: the rows
        // and columns of the problem as given, with the presolve's bounds; it keeps an
        // optimum of the problem as given, not every feasible point (P4). The presolve and
        // the search use the engine's tolerances.
        let tolerances = engine.searchTolerances
        var pre = rootPresolve(problem, tolerances: tolerances)
        var presolveInfeasible: String? = nil
        if case .infeasible(let reason) = pre.outcome { presolveInfeasible = reason }
        // With `.reduce`, a column the presolve recorded as improving forever is the answer of
        // the search (below, after the root LP). The record is checked first, like every claim
        // of "unbounded" (specification v0.2 §4.1 as revised on 2026-12-12): its ray has to pass
        // `CompiledLP.rayCheck` on the problem as given. Where it does not, the record proves
        // nothing, and the reduced problem, which may have lost the column, is not searched:
        // the search keeps every row and column, with the presolve of `.boundsOnly`, and a
        // warning says so.
        var reducing = presolve == .reduce
        if reducing, presolveInfeasible == nil, pre.unboundedColumn != nil,
           !Simplex.presolveRayHolds(pre, on: problem, tolerance: tolerances.dualFeasibility) {
            warnings.append(Self.refusedUnboundedColumnWarning)
            pre = rootPresolve(problem, tolerances: tolerances, as: .boundsOnly)
            if case .infeasible(let reason) = pre.outcome { presolveInfeasible = reason }
            reducing = false
        }
        let lp = presolveInfeasible == nil ? pre.reduced : problem
        // With `.reduce` (specification v0.2 §7.7) `lp` is the reduced problem, and the tree,
        // the workers, the cut loop and the heuristics below are built on it: node LPs, bases,
        // bound changes and pseudocosts live in its columns. `reduction` is the presolve whose
        // `expandPrimal` takes a point of `lp` back to the columns of `problem`; `nil` where
        // `lp` has them already (mode `.boundsOnly`, and a presolve that found the model
        // infeasible, which reduces nothing).
        let reduction: Presolve? = reducing && presolveInfeasible == nil ? pre : nil

        let threads = context.resolvedThreads
        let workerCount = deterministic ? 1 : threads
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: nodeSelection, deterministic: deterministic, gap: gap,
            nodeLimit: nodeLimit, memoryBudget: MemoryBudget.resolve(context),
            objectiveStep: Self.objectiveStep(of: lp), started: started, flip: lp.sense == .maximize ? -1 : 1,
            stopAtFirstIncumbent: stopAtFirstIncumbent,
            // The global bounds (specification v0.2 §8.8) start as the search problem's own;
            // the cut loop adds rows under it and leaves its columns and their bounds.
            lower: lp.xl, upper: lp.xu)

        func finished(
            _ status: SolveStatus, root: Engine.Analysis, objective: Double? = nil, bound: Double? = nil,
            primal: [Double]? = nil, gap: Double? = nil, summary: TreeSummary? = nil
        ) -> BranchAndBoundAnalysis<Engine.Analysis> {
            BranchAndBoundAnalysis(
                base: SolveRecord(
                    status: status, objectiveValue: objective, bound: bound, primal: primal,
                    seconds: secondsSince(started), warnings: warnings + (summary?.warnings ?? []),
                    // The incumbent's absolute violation, on the problem as given (§4.3).
                    violation: primal.map { Violation(of: $0, on: problem) }),
                root: root, gap: gap, nodesProcessed: summary?.nodesProcessed ?? 0,
                nodesOpen: summary?.nodesOpen ?? 0, lpIterations: summary?.lpIterations ?? 0,
                incumbents: summary?.incumbentHistory.count ?? 0,
                incumbentHistory: summary?.incumbentHistory ?? [], cuts: cutSummary,
                nodesClosedByPropagation: summary?.nodesClosedByPropagation ?? 0)
        }

        // MARK: Root LP

        var worker = engine.makeWorker(lp: lp, context: nested)
        var gate = WorkGate(deadline: deadline)
        gate.stopFlag = tree.stopFlag
        let rootResult: NodeLPResult<Engine.State>
        do {
            rootResult = try await engine.solveRoot(&worker, gate: &gate)
        } catch let signal as StopSignal {
            // Stopped before the root LP finished. The engine, run as a plain strategy under
            // the same stop condition, returns at once with the matching status; that is the
            // root analysis.
            var stopped = nested.silenced()
            if signal == .deadline { stopped.timeLimit = 0 }
            var root = try await engine.solve(lp, context: stopped)
            if let reduction {
                root = ReducedRoot.expanded(root, through: reduction)
                warnings.append(ReducedRoot.warning)
            }
            return finished(.noSolution(stoppedBy: signal.stopReason), root: root)
        }
        // In a search on a reduced problem the engine's analysis is of the reduced relaxation:
        // it is put into the shape of the problem as given as far as the presolve's maps go,
        // and one warning says what it describes (`ReducedRoot`, specification v0.2 §7.7).
        var rootAnalysis = engine.rootAnalysis(rootResult, worker: worker)
        if let reduction {
            rootAnalysis = ReducedRoot.expanded(rootAnalysis, through: reduction)
            warnings.append(ReducedRoot.warning)
        }
        let rootIterations = rootResult.iterations

        if let reason = presolveInfeasible {
            warnings.append("bound tightening found the model infeasible: \(reason)")
            return finished(.infeasible, root: rootAnalysis)
        }
        // A column the presolve of `.reduce` recorded as improving forever (§7.7), with a ray
        // that passed the check above: the model is unbounded if it has a point and infeasible
        // otherwise (`Presolve.unboundedColumn`). An empty column is no longer in the reduced
        // problem, so the search on it cannot tell that; the record is the answer, for a column
        // the reduced problem keeps as well. A root LP that shows what is left of the model
        // to have no point decides for "infeasible".
        if reduction != nil, let column = pre.unboundedColumn {
            if case .infeasible = rootResult.outcome { return finished(.infeasible, root: rootAnalysis) }
            warnings.append(Self.unboundedColumnWarning(column))
            return finished(.infeasibleOrUnbounded, root: rootAnalysis)
        }
        var rootObjective: Double
        var rootX: [Double]
        var rootReducedCosts: [Double]
        switch rootResult.outcome {
        case .infeasible:
            return finished(.infeasible, root: rootAnalysis)
        case .unbounded:
            // An unbounded relaxation leaves the integer problem either unbounded or infeasible.
            if lp.hasIntegerColumns {
                // Which of the two, a search for one feasible point decides (specification v0.2
                // §9.5), where the root's ray is a ray of the problem as given: a feasible
                // point and a ray of the relaxation of one and the same problem make the
                // integer problem unbounded, and a problem without a point is infeasible
                // (`verification/lean/UnboundedInteger.lean`, `mi_unbounded_of_point_and_ray`,
                // `u3_answer_table`). The ray is checked and the point is admitted on `problem`,
                // not on `lp`, the problem after the presolve (`u5b_ray_of_the_wrong_problem`).
                // Without a ray that passes, the answer is the one from before that search
                // existed, and a second warning says why.
                if let reason = Self.unverifiedRootRay(rootAnalysis, on: problem, reduced: reduction != nil) {
                    warnings.append(Self.unboundedRelaxationWarning)
                    warnings.append(reason)
                    return finished(.infeasibleOrUnbounded, root: rootAnalysis)
                }
                // The search for a point runs under what is left of the caller's limits: the
                // time to this search's deadline, the caller's memory budget and threads, the
                // strategy's node limit (no node of a tree has been processed here), and the
                // caller's task, whose cancellation it sees.
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let (outcome, point): (FeasibilityOutcome, [Double]?)
                if let override = feasibilityOutcomeOverride {
                    // The test seam: the outcome is given, and the search for a point is not run.
                    (outcome, point) = (override, nil)
                } else {
                    (outcome, point) = try await feasibilitySearch(problem, context: remaining)
                }
                switch (outcome, point) {
                case (.feasible, .some(let point)):
                    // The answer of an unbounded problem as the LP engines give it (§4.1): a
                    // feasible point and the ray (in the root analysis), no objective and no
                    // bound. The point is the one incumbent of this search: one entry of the
                    // history and one event, at the root, with the objective of the problem
                    // as given at the point. The counts stay those of an answer given before
                    // the tree: the nodes and iterations of the search for a point are not
                    // this search's.
                    let objective = problem.objective(at: point)
                    let found = IncumbentEvent(
                        objective: objective, node: 0, seconds: secondsSince(started), source: Self.feasibilitySource)
                    await sink.emit(.newIncumbent(objective: objective, node: 0, source: Self.feasibilitySource))
                    warnings.append(Self.unboundedProofWarning)
                    let only = TreeSummary(
                        closeReason: .complete,
                        incumbent: Incumbent(objective: problem.internalObjective(at: point), x: point),
                        provenBound: -.infinity, relativeGap: nil, nodesProcessed: 0, nodesOpen: 0, lpIterations: 0,
                        incumbentHistory: [found], warnings: [], waiters: 0, boundWithinGap: false)
                    return finished(.unbounded, root: rootAnalysis, primal: point, summary: only)
                case (.infeasible, _):
                    warnings.append(Self.noFeasiblePointWarning)
                    return finished(.infeasible, root: rootAnalysis)
                default:
                    // A limit, a cancellation or a failure ended the search for a point: the
                    // answer of §9.5's table is the one from before, with its warning.
                    warnings.append(Self.unboundedRelaxationWarning)
                    return finished(.infeasibleOrUnbounded, root: rootAnalysis)
                }
            }
            return finished(.unbounded, root: rootAnalysis)
        case .limit, .cutoff:
            return finished(.numericalFailure("the root LP did not finish within its iteration limit"), root: rootAnalysis)
        case .optimal(let objective, let x, let reducedCosts):
            rootObjective = objective
            rootX = x
            rootReducedCosts = reducedCosts
        }

        if !lp.hasIntegerColumns {
            // A pure LP: the root is the answer. In a search on a reduced problem the answer is
            // the root's point expanded, and it is admitted on the problem as given like every
            // incumbent (specification v0.2 §4.1, §7.7); a presolve that solved the model comes
            // this way too, with an empty point. A point that is not admitted is dropped, with
            // the warning of a dropped candidate: the search then has no point and proves nothing.
            var point = rootX
            if let reduction {
                point = reduction.expandPrimal(rootX)
                guard IncumbentRule.admits(point, on: problem, feasibility: tolerances.primalFeasibility) else {
                    warnings.append(Self.droppedCandidatesWarning(1))
                    return finished(
                        .numericalFailure("the optimum of the presolved problem is not a point of the problem as given"),
                        root: rootAnalysis)
                }
            }
            // The objective of the answer is the problem's own at its point (§7.7): with a
            // reduction, its costs times the expanded point, and not the reduced problem's sum.
            let objective = reduction == nil ? lp.reportedObjective(rootObjective) : problem.objective(at: point)
            var only = TreeSummary(
                closeReason: .complete, incumbent: Incumbent(objective: rootObjective, x: rootX),
                provenBound: rootObjective, relativeGap: 0, nodesProcessed: 1, nodesOpen: 0,
                lpIterations: rootIterations, incumbentHistory: [], warnings: [], waiters: 0,
                boundWithinGap: true)
            only = only.with(history: [IncumbentEvent(objective: objective, node: 0, seconds: secondsSince(started), source: "lp")])
            await sink.emit(.newIncumbent(objective: objective, node: 0, source: "lp"))
            return finished(
                .optimal, root: rootAnalysis, objective: objective, bound: objective, primal: point, gap: 0,
                summary: only)
        }

        // The root is node 0. Its bound follows the rule of every node (STB-03.5): the smaller
        // of its objective and the checked bound; with no checked bound, no parent's either.
        var rootBound = rootResult.nodeBound(objective: rootObjective, parent: -.infinity)
        // What reduced-cost fixing into the global bounds starts from (row TRE-01.4;
        // `NodeState.checkedBound`): the checked bound of the LP whose reduced costs the root's
        // state holds, from the same multipliers, at most its objective. `rootBound` after the
        // cut loop is a maximum over several LPs and is not such a number
        // (`NodePropagation.lean`, `N5_bound_of_other_multipliers_cuts_the_optimum`).
        var rootCheckedBound: Double? = rootResult.dualBound.map { Swift.min(rootObjective, $0) }

        // MARK: Cutting planes (specification v0.2 §6.3, §6.8)

        // What the tree searches: `lp`, or `lp` with the cuts that the loop kept as rows under
        // its own. The columns are the same, so incumbents, bound changes and reduced costs
        // mean what they meant.
        var searchLP = lp
        var rootBasis = rootResult.state
        if cuts.anyFamilyOn {
            let flip: Double = lp.sense == .maximize ? -1 : 1
            // The loop works on a basis. An engine whose state is one hands over its root's; for
            // any other state type the loop solves the LP itself, by the dual simplex without
            // presolve, and the engine solves the LP with the cuts once more (§6.4).
            var start: (x: [Double], basis: Basis, bound: Double, iterations: Int)?
            if let basis = rootResult.state as? Basis {
                start = (rootX, basis, rootBound, 0)
            } else {
                var own = Simplex(.dual, presolve: false).makeEngine(for: lp, context: nested)
                let outcome = try await own.run(
                    method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                // Anything but an optimum, a stop included, leaves the search without cuts: the
                // gate says a stop again at the root's expansion.
                if case .optimal = outcome.status {
                    let checked = CutLoop.bound(on: lp, y: outcome.y, near: outcome.x)
                    let own = checked.map { Swift.min(outcome.objective, $0) } ?? -.infinity
                    start = (outcome.x, outcome.basis, Swift.max(rootBound, own), outcome.iterations)
                }
            }
            if let start {
                // The loop starts from the root's checked bound, and a stop inside it ends the loop
                // and not the search (§6.8): the gate says so again at its next check, which is an
                // engine run of the root's expansion (a dive, a probe) or the worker's first node.
                // The clique cuts read the presolve's clique table where it made one (mode
                // `.reduceMILP`, in the columns of the reduced problem, which `lp` then is:
                // specification v0.2 §6.11, row CUT-23.5); without one the loop builds its own
                // from the rows of `lp`. The table is not read where `clique` is off.
                let loop = try await CutLoop.runCutLoop(
                    lp: lp, x: start.x, basis: start.basis, objective: start.bound, options: cuts,
                    tolerances: tolerances, context: nested, gate: &gate,
                    cliques: cuts.clique ? pre.cliqueTable : nil)
                cutSummary = loop.summary
                cutSummary.lpIterations += start.iterations
                // One event for each round that raised the bound, by the rule of the tree's own
                // bound events, which go on from the last of these.
                var reported = rootBound
                for bound in loop.roundBounds where bound > reported {
                    reported = bound
                    if let event = await tree.boundEvent(bound, flip: flip) { await sink.emit(event) }
                }
                if loop.infeasible {
                    // The LP with the cuts has no point, and the cuts hold at every integer point
                    // of the problem (`C4` of `verification/lean/CutLoopRounds.lean`).
                    return finished(.infeasible, root: rootAnalysis)
                }
                if loop.summary.rounds > 0 {
                    // The root of the tree is the root of the LP with the cuts: the last re-solve of
                    // the loop for a basis state, the engine's own solve of it otherwise. The engine
                    // of the root LP was built on `lp`; the tree's engines are built on the LP with
                    // the cuts. The loop's bound is checked and never below the root's (§6.8).
                    if let state = loop.basis as? Engine.State, let objective = loop.objective,
                        let reducedCosts = loop.reducedCosts
                    {
                        searchLP = loop.lp
                        worker = engine.makeWorker(lp: searchLP, context: nested)
                        (rootBasis, rootObjective, rootX, rootReducedCosts) = (state, objective, loop.x, reducedCosts)
                        rootBound = loop.bound
                        // The reduced costs are the last re-solve's; the loop hands out the
                        // largest bound of its rounds and not that solve's own.
                        rootCheckedBound = nil
                    } else if !(rootResult.state is Basis) {
                        var cutWorker = engine.makeWorker(lp: loop.lp, context: nested)
                        do {
                            let again = try await engine.solveRoot(&cutWorker, gate: &gate)
                            cutSummary.lpIterations += again.iterations
                            switch again.outcome {
                            case .optimal(let objective, let x, let reducedCosts):
                                searchLP = loop.lp
                                worker = cutWorker
                                (rootBasis, rootObjective, rootX, rootReducedCosts) = (again.state, objective, x, reducedCosts)
                                rootBound = Swift.max(loop.bound, again.nodeBound(objective: objective, parent: rootBound))
                                rootCheckedBound = again.dualBound.map { Swift.min(objective, $0) }
                            case .infeasible:
                                return finished(.infeasible, root: rootAnalysis)
                            default:
                                // No answer of the engine on the LP with the cuts: the search goes on
                                // without them, on the root it has.
                                cutSummary.kept = 0
                            }
                        } catch is StopSignal {
                            cutSummary.kept = 0
                        }
                    }
                }
            }
        }

        // MARK: Propagation at the root (specification v0.2 §8.8; row TRE-01.3)

        // After the root LP and the cut loop, on the problem the tree searches: the bounds it
        // finds are the tree's global bounds before the first node. `.infeasible` is the
        // answer of the search, given as the cut loop gives it: before the tree, with the root
        // analysis of the root LP, no node and no LP iteration of the search, and a warning
        // that names the row. It is the propagator's claim within its tolerances
        // (`LinearPropagator`: the incumbent rule admits no point), not confirmed by an LP: the
        // confirmation of §13.16 belongs to a later group. `.limit` goes on with what was found.
        if self.search.nodePropagation {
            if case .infeasible(let row) = await Self.propagateRoot(searchLP, tolerances: tolerances, into: tree) {
                warnings.append(Self.rootPropagationWarning(row: row))
                return finished(.infeasible, root: rootAnalysis)
            }
        }

        // MARK: Tree search

        let rootState = NodeState(
            state: rootBasis, objective: rootObjective,
            reducedCosts: Array(rootReducedCosts.prefix(searchLP.n)), values: rootX,
            checkedBound: rootCheckedBound)
        var evaluator: (any BatchedActivityEvaluating)? = nil
        if heuristics.rounding, let provider = context.candidateKernels {
            evaluator = await provider.activityEvaluator(for: searchLP, policy: context.metal)
        }
        let search = TreeSearch(
            engine: engine, lp: searchLP, isInteger: searchLP.integerMask(), branching: branching,
            heuristics: heuristics, gap: gap, objectiveStep: Self.objectiveStep(of: lp),
            integrality: tolerances.integrality, feasibility: tolerances.primalFeasibility,
            nodeIterationLimit: Swift.max(1_000, 10 * (searchLP.m + searchLP.n)),
            tree: tree, sink: sink, deadline: deadline, rootState: rootState,
            budget: ConcurrencyBudget(threads: threads, occupied: workerCount), context: nested,
            evaluator: evaluator, seed: seed, flip: lp.sense == .maximize ? -1 : 1, reduction: reduction,
            options: self.search)

        let rootNode = Node<Engine.State>(
            id: 0, changes: [], bound: rootBound, depth: 0, estimate: rootObjective, parentState: nil,
            branch: nil, attempt: 0)
        var rootIterationsTotal = rootIterations
        var rootChildren: [NodeDraft<Engine.State>] = []
        // The bound of what the root's expansion closed at the cutoff or left unexplored.
        var rootPruned = Double.infinity
        var rootScratch = WorkerScratch()
        do {
            let expansion = try await search.expand(
                node: rootNode, changes: [], objective: rootObjective, bound: rootBound, x: rootX,
                reducedCosts: rootReducedCosts,
                state: rootBasis, worker: &worker, gate: &gate, scratch: &rootScratch)
            rootChildren = expansion.children
            rootPruned = expansion.pruned
            rootIterationsTotal += expansion.iterations
        } catch let signal as StopSignal {
            // The root was not expanded: its subtree leaves the search whole, and the root's
            // bound is all that is proven of it: its checked bound, −∞ without one (STB-03.5).
            // The same holds after a failure.
            // Closed here, before the tree counts the root: a root that was not expanded is
            // not a finished search, whatever the node limit (`SearchTree.absorb`).
            await tree.close(signal == .deadline ? .timeLimit : .cancelled)
            rootPruned = rootNode.bound
        } catch let failure as SearchFailure {
            await tree.close(.numericalFailure(failure.message))
            rootPruned = rootNode.bound
        }
        let first = await tree.begin(
            root: rootNode, children: rootChildren, iterations: rootIterationsTotal, pruned: rootPruned)
        for event in await tree.progressEvents(flip: search.flip) { await sink.emit(event) }

        if workerCount == 1 {
            // One worker: reuse the root engine, whose basis is the root's.
            await search.workerLoop(&worker, first: first)
        } else {
            if let first { await tree.abandon(first) }
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<workerCount {
                    group.addTask {
                        // Private engine, private buffers.
                        var own = search.engine.makeWorker(lp: search.lp, context: search.context)
                        await search.workerLoop(&own, first: nil)
                    }
                }
                await group.waitForAll()
            }
        }

        // MARK: Result

        let summary = await tree.summary()
        // The candidates `TreeSearch.offer` dropped (in a search on a reduced problem only): one
        // warning with their count.
        let dropped = search.refusedCount
        if dropped > 0 { warnings.append(Self.droppedCandidatesWarning(dropped)) }
        let incumbent = summary.incumbent
        let hasIncumbent = incumbent.x != nil
        // The incumbent is a point of `lp`; the answer's point has the columns of `problem`.
        let point = incumbent.x.map { reduction?.expandPrimal($0) ?? $0 }
        // The objective of the answer. In a search on a reduced problem it is the objective of
        // the problem as given at the expanded point, the number the incumbent was announced
        // with (`TreeSearch.offer`); the tree's own number for the point is the reduced
        // problem's, which carries the constant of the removed columns and differs from it by
        // rounding.
        var objective = hasIncumbent ? lp.reportedObjective(incumbent.objective) : nil
        let boundValue = summary.provenBound
        var reportedBound = boundValue
        if reduction != nil, let point {
            objective = problem.objective(at: point)
            // The bound is the reduced problem's too (its constant is in it). Where it meets the
            // incumbent in the tree's numbers it may lie above the objective reported here by
            // that rounding: the bound reported is lowered to it, which claims nothing more. The
            // gap below stays the tree's, between its own two numbers.
            reportedBound = Swift.min(boundValue, problem.internalObjective(at: point))
        }
        let status: SolveStatus
        switch summary.closeReason {
        case .complete:
            // A tree run empty has proven what its parts handed over and no more (§4.4): the
            // incumbent is optimal when that bound is within the gap, by the test that closes
            // a search by its gap. Outside it the incumbent is the best point found, and the
            // answer says that the search ended without a proof.
            if !hasIncumbent {
                // A tree run empty without a point has shown that the problem it searched has
                // none. After a dropped candidate that says nothing of the problem as given: the
                // candidate was a point of the reduced problem, so the two disagree, and the
                // answer is a failure and not "infeasible".
                status = dropped > 0
                    ? .numericalFailure(
                        "the search on the presolved problem ended without a point after it dropped \(dropped) "
                            + "candidate\(dropped == 1 ? "" : "s") that the problem as given does not admit")
                    : .infeasible
            } else {
                status = summary.boundWithinGap ? .optimal : .feasible(stoppedBy: .searchExhausted)
            }
        case .gapReached:
            status = .optimal
        case .nodeLimit:
            status = hasIncumbent ? .feasible(stoppedBy: .nodeLimit) : .noSolution(stoppedBy: .nodeLimit)
        case .timeLimit:
            status = hasIncumbent ? .feasible(stoppedBy: .timeLimit) : .noSolution(stoppedBy: .timeLimit)
        case .cancelled:
            status = hasIncumbent ? .feasible(stoppedBy: .cancelled) : .noSolution(stoppedBy: .cancelled)
        case .memoryBudget:
            status = hasIncumbent ? .feasible(stoppedBy: .memoryBudget) : .noSolution(stoppedBy: .memoryBudget)
        case .numericalFailure(let message):
            status = .numericalFailure(message)
        case .firstIncumbent:
            // The tree closes so only on an incumbent (`SearchTree.offerIncumbent`). The status
            // is the one of a search stopped with a point; only a search with the package
            // option `stopAtFirstIncumbent` comes here.
            status = hasIncumbent ? .feasible(stoppedBy: .nodeLimit) : .noSolution(stoppedBy: .nodeLimit)
        }
        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
        if hasIncumbent {
            relativeGap = boundValue.isFinite
                ? Swift.max(0, incumbent.objective - boundValue) / Swift.max(1, Swift.abs(incumbent.objective))
                : .infinity
        }
        return finished(
            status, root: rootAnalysis, objective: objective, bound: bound, primal: point,
            gap: relativeGap, summary: summary)
    }

    /// Whether `lp` has a point (specification v0.2 §9.5): this strategy, with its own options
    /// (engine, cuts, presolve, search options, heuristics, branching, node limit, seed), run on `lp` with
    /// every cost set to zero and stopped at its first incumbent (`stopAtFirstIncumbent`).
    /// The run is silenced: none of its events, warnings or incumbents reaches
    /// `context.progress`. The zero-cost problem has the feasible points of `lp`
    /// (`verification/lean/UnboundedInteger.lean`, `u3_same_set`).
    ///
    /// - `.feasible` and the point: the run returned a point, whatever its status (a search
    ///   that a limit ended with an incumbent has one), and `IncumbentRule.admits` it on `lp`
    ///   as it is handed in, at the engine's feasibility tolerance. The search with
    ///   `.boundsOnly` admits its incumbents on the problem after its presolve, the search
    ///   with `.reduce` on the problem it is given: here the point is tested once more, on
    ///   `lp` itself.
    /// - `.infeasible`, without a point: the run ended `.infeasible`.
    /// - `.undecided`, without a point: every other end. A limit (time, nodes, memory), a
    ///   cancellation, a numerical failure, a point that `lp` does not admit.
    ///
    /// The limits are the caller's. `context` is used as it is but for its listener: its time
    /// limit counts from this call, so a caller in the middle of a solve hands in what is
    /// left of its own; its threads, memory budget, accelerator and warm start are the
    /// run's. The node limit is the strategy's own. The run is awaited in the caller's task
    /// and sees its cancellation.
    ///
    /// The run does not come back here. A zero cost falls along no direction, so no ray
    /// passes `CompiledLP.rayCheck` on the zero-cost problem (the objective test asks for
    /// cᵀr below zero) and no engine of the package calls its relaxation unbounded.
    func feasibilitySearch(_ lp: CompiledLP, context: SolveContext) async throws -> (FeasibilityOutcome, [Double]?) {
        var strategy = self
        strategy.stopAtFirstIncumbent = true
        let zeroCost = lp.withObjective([Double](repeating: 0, count: lp.n))
        let answer = try await strategy.solve(zeroCost, context: context.silenced())
        if let point = answer.primal {
            let admitted = IncumbentRule.admits(point, on: lp, feasibility: engine.searchTolerances.primalFeasibility)
            return admitted ? (.feasible, point) : (.undecided, nil)
        }
        return (answer.status == .infeasible ? .infeasible : .undecided, nil)
    }

    /// Propagation at the root (specification v0.2 §8.8; row TRE-01.3): one `LinearPropagator`
    /// over `lp`, the problem the tree searches (its own rows and the rows of the cuts the
    /// root's loop left in it), at the search's tolerances, run once within
    /// `BranchAndBoundConstants.nodePropagationWorkFactor` passes over the matrix. Every
    /// column whose bounds it tightened goes to `SearchTree.tightenGlobal(column:lower:upper:)`,
    /// in column order, so the tree's version rises by the number of such columns.
    ///
    /// What it finds holds at every point the incumbent rule admits on `lp`
    /// (`LinearPropagator`; a bound that a row implies on a valid box is valid:
    /// `verification/lean/NodePropagation.lean`, N3), so the tree's bounds stay valid for
    /// every point of the search problem. Returned as the propagator gave it:
    /// - `.consistent`: the bounds are in the tree;
    /// - `.limit`: the work limit ended the run; the bounds found so far are valid (N8) and
    ///   are in the tree;
    /// - `.infeasible(row:)`: the rule admits no point; nothing is written.
    static func propagateRoot(
        _ lp: CompiledLP, tolerances: Tolerances, into tree: SearchTree<Engine.State>
    ) async -> LinearPropagator.Result {
        var propagator = LinearPropagator(lp, tolerances: tolerances)
        let result = propagator.propagate(workLimit: BranchAndBoundConstants.nodePropagationWorkFactor * lp.nnz)
        if case .infeasible = result { return result }
        for j in 0..<lp.n where propagator.lower[j] > lp.xl[j] || propagator.upper[j] < lp.xu[j] {
            await tree.tightenGlobal(column: j, lower: propagator.lower[j], upper: propagator.upper[j])
        }
        return result
    }

    /// The warning of the answer `.infeasible` that the propagation at the root gives
    /// (`SearchOptions.nodePropagation`); `row` is the row of the searched problem that shows
    /// it, as `LinearPropagator.Result.infeasible(row:)` names it.
    static func rootPropagationWarning(row: Int?) -> String {
        "propagation at the root found the model infeasible"
            + (row.map { ": row \($0) of the searched problem cannot be satisfied within the bounds" } ?? "")
    }

    /// The warning of a model with integer columns whose root relaxation is unbounded and
    /// whose answer is `.infeasibleOrUnbounded`: the search did not decide which of the two.
    static var unboundedRelaxationWarning: String { "the LP relaxation is unbounded" }

    /// The source of the one history entry and incumbent event of an answer `.unbounded` of a
    /// model with integer columns: the point of the search for a point (`feasibilitySearch`).
    static var feasibilitySource: String { "feasibility" }

    /// The warning of the answer `.unbounded` of a model with integer columns (specification
    /// v0.2 §9.5): what proves it, and where the two halves of the proof are.
    static var unboundedProofWarning: String {
        "the LP relaxation is unbounded and the model has a feasible point: a feasible point (the answer's primal) "
            + "and an improving ray of the relaxation (in the root analysis; it passes CompiledLP.rayCheck on the "
            + "problem as given) prove the model unbounded"
    }

    /// The warning of the answer `.infeasible` behind an unbounded root relaxation
    /// (specification v0.2 §9.5): the search for a point proved that there is none.
    static var noFeasiblePointWarning: String {
        "the LP relaxation is unbounded, and a search of the model with every cost set to zero found that it has "
            + "no feasible point"
    }

    /// Why the root's ray does not show the relaxation of `problem`, the problem as given, to
    /// be unbounded; `nil` where it does: the root analysis holds a ray that passes
    /// `CompiledLP.rayCheck` on `problem` at the default tolerance, the test an "unbounded"
    /// of the LP engines rests on (specification v0.2 §4.1, §9.5). A reading within a
    /// tolerance, as there: an exact ray is what the proof takes
    /// (`verification/lean/UnboundedInteger.lean`, `u5a_tolerance_proves_nothing`).
    ///
    /// The ray is the root's `SimplexAnalysis.primalRay`; for the interior point as node
    /// engine, that of the dual simplex that solved its root (`crossover`). An engine of
    /// another type has no analysis to read a ray from. In a search on a reduced problem
    /// (`reduced`) the root LP is the reduced problem's and its ray has other columns: no
    /// proved map takes it to a ray of the problem as given, and it is not read.
    static func unverifiedRootRay(_ root: Engine.Analysis, on problem: CompiledLP, reduced: Bool) -> String? {
        let notSearched = "; the model was not searched for a feasible point"
        if reduced {
            return "the root LP is the presolved problem's (presolve: .reduce), and its ray is no ray of the problem "
                + "as given" + notSearched
        }
        let ray = (root as? SimplexAnalysis)?.primalRay ?? (root as? InteriorPointAnalysis)?.crossover?.primalRay
        guard let ray else { return "the root analysis holds no ray of the unbounded relaxation" + notSearched }
        guard let excess = problem.rayCheck(ray) else { return nil }
        return "the root's ray does not pass the check on the problem as given (CompiledLP.rayCheck, excess \(excess))"
            + notSearched
    }

    /// The one warning of a search on a reduced problem for the candidates it dropped
    /// (`TreeSearch.offer`, and the root's point where the reduced problem has no integer
    /// column): points of the reduced problem whose expansion `IncumbentRule` does not admit
    /// on the problem as given (specification v0.2 §4.1).
    static func droppedCandidatesWarning(_ count: Int) -> String {
        "the search on the presolved problem dropped \(count) candidate point\(count == 1 ? "" : "s") "
            + "that the problem as given does not admit"
    }

    /// The warning of a search with `.reduce` that answers from the presolve's record of a
    /// column that improves forever (`Presolve.unboundedColumn`, an index of the problem as
    /// given): the answer is `.infeasibleOrUnbounded`.
    static func unboundedColumnWarning(_ column: Int) -> String {
        "presolve found that column \(column) improves the objective forever and that no row holds it: "
            + "the model is unbounded if it has a feasible point and infeasible otherwise"
    }

    /// The warning of a search with `.reduce` whose presolve recorded a column that improves
    /// forever with a ray that does not pass the check on the problem as given
    /// (`Simplex.presolveRayHolds`): the search was run with the presolve of `.boundsOnly`.
    static var refusedUnboundedColumnWarning: String {
        "presolve recorded a column that improves forever, but its ray does not pass the check on the problem "
            + "as given (CompiledLP.rayCheck): the record proves nothing; the search keeps every row and column, "
            + "as with presolve: .boundsOnly"
    }

    /// The root presolve of the search, at the tolerances `tolerances` (the engine's). With
    /// `.boundsOnly`, the run in mode `.boundsOnly` under `presolveRules` that the search made
    /// before it had a mode. With `.reduce`, the run in mode `.reduceMILP` under
    /// `Presolve.Options.Rules.milp` (specification v0.2 §7.7) less the rules that
    /// `presolveRules` leaves out of `.all`: with the default `presolveRules` that set is
    /// `Rules.milp`. `boundTighteningTolerance` is handed on in both.
    ///
    /// `mode` names the run in place of `presolve`: the search asks for `.boundsOnly` where it
    /// does not take the record of an unbounded column from the reducing run.
    func rootPresolve(_ problem: CompiledLP, tolerances: Tolerances, as mode: MILPPresolve? = nil) -> Presolve {
        switch mode ?? presolve {
        case .boundsOnly:
            return Presolve.run(
                problem, tolerances: tolerances, mode: .boundsOnly,
                options: .init(rules: presolveRules, boundTighteningTolerance: boundTighteningTolerance))
        case .reduce:
            let switchedOff = Presolve.Options.Rules.all.subtracting(presolveRules)
            return Presolve.run(
                problem, tolerances: tolerances, mode: .reduceMILP,
                options: .init(
                    rules: Presolve.Options.Rules.milp.subtracting(switchedOff),
                    boundTighteningTolerance: boundTighteningTolerance))
        }
    }

    /// How far a cost may be from a multiple of the objective step, relative to the cost at the
    /// scale tested: 8 units in the last place. It covers the rounding of a decimal cost's
    /// conversion to binary and of its multiplication by the scale (one unit), and nothing
    /// more: the cutoff by a whole step is valid only when every objective value of an
    /// integer point lies on the lattice up to rounding.
    static var costLatticeTolerance: Double { BranchAndBoundConstants.costLatticeTolerance }

    /// The smallest amount by which the objective can improve when every column with a
    /// nonzero cost is integer and the costs share a common divisor; 0 otherwise.
    static func objectiveStep(of lp: CompiledLP) -> Double {
        let isInteger = lp.integerMask()
        var costs: [Double] = []
        for j in 0..<lp.n where lp.c[j] != 0 {
            guard isInteger[j] else { return 0 }
            costs.append(Swift.abs(lp.c[j]))
        }
        guard !costs.isEmpty else { return 0 }
        var scale = 1.0
        for _ in 0...6 {
            var integral = true
            var divisor: Int64 = 0
            for cost in costs {
                let scaled = cost * scale
                let rounded = scaled.rounded()
                // A nonzero cost is never the multiple 0 (`rounded >= 1`).
                guard Swift.abs(scaled - rounded) <= Self.costLatticeTolerance * scaled, rounded >= 1,
                      rounded < 9e15
                else {
                    integral = false
                    break
                }
                var a = Int64(rounded)
                var b = divisor
                while b != 0 { (a, b) = (b, a % b) }
                divisor = a
            }
            if integral, divisor > 0 { return Double(divisor) / scale }
            scale *= 10
        }
        return 0
    }
}

extension BranchAndBound where Engine == Simplex {
    /// The required default: `Simplex(.primal)` at every node; the other parameters as above.
    public init(
        branching: BranchingRule = .pseudocost(reliability: 4),
        nodeSelection: NodeSelection = .bestBoundWithPlunging(maxDepth: 32),
        heuristics: Heuristics = .default,
        // `.none`: the verdict of row CUT-18.3, with its figures, is at the other initializer.
        cuts: Cuts = .none,
        presolve: MILPPresolve = .boundsOnly,
        search: SearchOptions = .none,
        gap: Gap = Gap(relative: 1e-4, absolute: 1e-6),
        nodeLimit: Int? = nil,
        deterministic: Bool = false,
        seed: UInt64 = 0,
        presolveRules: Presolve.Options.Rules = .all,
        boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance = .column
    ) {
        self.init(
            engine: Simplex(.primal), branching: branching, nodeSelection: nodeSelection, heuristics: heuristics,
            cuts: cuts, presolve: presolve, search: search, gap: gap, nodeLimit: nodeLimit,
            deterministic: deterministic, seed: seed,
            presolveRules: presolveRules, boundTighteningTolerance: boundTighteningTolerance)
    }
}

extension BranchAndBound where Engine == Simplex {
    /// The cuts that a search with `cuts` would hand to its tree: the bounds-only presolve, the
    /// root LP by `engine`, and the cut loop, as `runSearch` runs them (specification v0.2 §6.8;
    /// row CUT-17.3). A test reads them to check them against a known optimum. `[]` where the
    /// model has no integer column, the presolve or the root LP does not end with a point, or
    /// the loop makes no round.
    ///
    /// The cuts are those of the problem after the bounds-only presolve, which keeps every row
    /// and column: they hold at every integer point of `problem` that the presolve keeps. That
    /// is not every feasible one: a dominated column fixed through its bounds (rule P4, since
    /// PRE-22.5) keeps an optimum and drops other feasible points.
    static func rootCuts(
        _ problem: CompiledLP, context: SolveContext, cuts: Cuts = .default, engine: Simplex = Simplex(.primal)
    ) async throws -> [Cut] {
        let tolerances = engine.searchTolerances
        let pre = Presolve.run(problem, tolerances: tolerances, mode: .boundsOnly)
        if case .infeasible = pre.outcome { return [] }
        let lp = pre.reduced
        guard lp.hasIntegerColumns, cuts.anyFamilyOn else { return [] }
        let nested = context.nested()
        var worker = engine.makeWorker(lp: lp, context: nested)
        var gate = WorkGate(deadline: Deadline.after(seconds: context.timeLimit))
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, _) = root.outcome else { return [] }
        let bound = root.nodeBound(objective: objective, parent: -.infinity)
        let loop = try await CutLoop.runCutLoop(
            lp: lp, x: x, basis: root.state, objective: bound, options: cuts, tolerances: tolerances,
            context: nested, gate: &gate)
        return loop.infeasible ? [] : loop.cuts
    }
}

extension TreeSummary {
    func with(history: [IncumbentEvent]) -> TreeSummary {
        TreeSummary(
            closeReason: closeReason, incumbent: incumbent, provenBound: provenBound, relativeGap: relativeGap,
            nodesProcessed: nodesProcessed, nodesOpen: nodesOpen, lpIterations: lpIterations,
            incumbentHistory: history, warnings: warnings, waiters: waiters, boundWithinGap: boundWithinGap,
            nodesClosedByPropagation: nodesClosedByPropagation)
    }
}
