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
    /// must pass the incumbent rule on the problem as given (specification v0.2 §4.1), or the
    /// final check's where the search would have to give up on a leaf without it; one
    /// that does not is dropped, and one warning gives their count. A search that ends
    /// without a point after it dropped one says nothing of the problem as given: the search
    /// runs once more, as with `.boundsOnly`, in what is left of the time.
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
    /// and a warning says so. It does so too, once more, where the presolve solved the model or
    /// left no integer column in it and the problem as given does not admit that optimum, and
    /// where the root LP of the reduced problem is infeasible by a ray that proves nothing on the
    /// problem as given beyond the last places its rows are known to.
    ///
    /// The presolve works with ends of columns that it computes from rows, and beside large numbers such an
    /// end can be known too coarsely to say where the model's own lies (`Presolve.restsOnCoarseEnds`). A search
    /// that ends behind one without a proved answer and without a limit of the caller (`.infeasible`,
    /// `.infeasibleOrUnbounded`, `.feasible(stoppedBy: .searchExhausted)`) runs once more, as with `.boundsOnly`, in
    /// what is left of the time and the nodes: the answer is that of the second run where it has one, a better
    /// point of the first run is kept, and a warning says which it is (`SecondReducedRun.swift`).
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
    /// Dual proofs (§8.9; groups TRE-02 and TRE-03): a node whose LP ends infeasible or at the
    /// cutoff can leave a row made of its multipliers in the pool of the search, and the rows of
    /// the pool are read at every later node before its LP. A row without a point in the node's
    /// bounds closes the node; with `nodePropagation` the node also keeps the bounds a row
    /// tightens, and where the point of a leaf is refused inside such bounds, or a node is empty in
    /// them by less than the final check of a point allows, the node that first kept one is
    /// searched again without the rows.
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
    public internal(set) var base: SolveRecord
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
    /// With `BranchAndBound(presolve: .reduce)` a search can run twice, and a warning then says so: the
    /// nodes here, and the iterations in `lpIterations`, are those of both runs.
    public let nodesProcessed: Int
    public let nodesOpen: Int
    /// The LP iterations of the search: the root, every node LP, the dives and the
    /// strong-branching probes, each as its engine counted it, and the simplex iterations of
    /// the nodes solved once more as problems of their own. The probes of a node engine
    /// that does not implement `countedProbe` are not counted. The re-solves of the cut loop
    /// are not in this number: they are `cuts.lpIterations`. An answer given before the tree
    /// without an optimum (a root LP that is infeasible, unbounded or unfinished; a model that
    /// the bounds, the cut loop or the propagation at the root prove infeasible) has 0 here: the root's iterations are then
    /// in `root` alone. Two more searches are not counted here or in `nodesProcessed`: the one
    /// for a feasible point behind an unbounded root LP (specification v0.2 §9.5; of a model
    /// without integer columns only where the engine's own point does not pass), and the one that
    /// decides whether an answer whose point passes by the final check's rule alone is called
    /// optimal.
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
    /// How often the final check of specification v0.2 §13.4 ran on this answer: 1 for an
    /// answer with a point, which is checked once before it is returned (`FinalCheck`), 0 for
    /// an answer without one. The point passes when it is admitted on the problem as given like
    /// an incumbent, or when it is within what the independent checker of §13.4 accepts
    /// (1e-6 · max(1, |side|) for a bound and a row, 1e-6 for an integer column); the reported
    /// objective passes when it is the point's to one part in a billion, or to the rounding of
    /// a plain sum. Row DEF-04.9 asks for the first of each alone, and that refused correct
    /// answers; the rule here is wider for that reason. A point the check refused is not
    /// returned: the status is then
    /// `numericalFailure("the returned point failed its final check")`, with one
    /// `.finalCheckFailed` event in `defenses`, and the count is still 1.
    public internal(set) var finalChecks: Int = 0
    /// Whether the search ran on a reduced problem whose presolve worked with an end of a column that is known less well
    /// than the limit (`Presolve.restsOnCoarseEnds`), and no limit of the caller ended a search inside it: what is
    /// asked before a second run (`BranchAndBound.isAskedOnceMore(_:)`).
    var restsOnCoarseEnds = false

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
/// The rule for incumbents takes a point up to 1e-7 of a row's unit beyond a side
/// (`IncumbentRule.admits`), so a choice of whole numbers can have such points where it has none as
/// written. `.optimal` is the optimum among those points of the rule that lie at most 1e-6, in each
/// column's own units, beyond the ends that the rows as written leave the columns at the root
/// (`RootEnds`): a small entry can make 1e-7 of its row worth much more of a column, and a point that needs
/// it is none that the answer is compared with. A search that called a part of the model empty by less
/// than the rule allows looks in it once more, over the sides as the rule reads them and up to that line
/// (`RuleReading`, which says where nothing is asked), before it calls its point optimal. Where it finds a
/// better point there, that point is the answer: `root`, `bound` and `gap` are of the second search, and
/// the nodes, the iterations and the history are those of both. Where that search ends without a proof the
/// answer is `.feasible(stoppedBy: .searchExhausted)`. The bounds that close the rest of the model are of
/// the sides as written, and so is the bound of the answer where it is the first search's. The points of
/// the first search's own leaves are judged by the rule alone, and one of them can lie beyond the line.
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
    public internal(set) var presolve: MILPPresolve
    /// The techniques of the tree beyond branching and bounding (specification v0.2 §8.8 to
    /// §8.12): `.none` by default, and then the search is what it was before they were built.
    /// The search for a point behind an unbounded root LP (`feasibilitySearch`) is a copy of
    /// this strategy and has the same options; its second run (`searchForAPoint`) has none of these.
    public let search: SearchOptions
    public let gap: Gap
    /// The most nodes the search processes; the root always counts as one. Reaching the limit
    /// stops the search (`stoppedBy: .nodeLimit`), unless the node that reaches it also ends
    /// the search — nothing is left to process, or the gap closed. Then the result is the
    /// one the search without a limit gives. The search for a point behind an unbounded root LP
    /// has this limit too, for all of its runs together, and limits of its own (`searchForAPoint`).
    public internal(set) var nodeLimit: Int?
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
    /// An objective the search has to beat, in the minimization form: a node or a point that
    /// does not beat it by the gap, and under an objective step by a step too, is closed or not
    /// taken, as beside an incumbent worth that much. `.infeasible` then says that nothing beats
    /// it, not that the model has no point. A package option, `nil` by default and in no
    /// initializer: only `nothingBetterPassesTheFinalCheck` and `bestAdmitted` set it, on a copy of the strategy.
    package var objectiveToBeat: Double? = nil
    /// A package test seam (specification v0.2 §9.5, row UNB-01.5): where it is set, a search
    /// behind an unbounded root LP whose ray passed does not run its search for a point and
    /// takes this as its outcome, without a point. `.undecided` stands for a limit and gives
    /// the answer `.infeasibleOrUnbounded` with its warning; `.infeasible` gives `.infeasible`;
    /// `.feasible` has no point to show, and without a point nothing is called unbounded:
    /// the answer is the undecided one. `nil`, and in no initializer: no caller sets it. The second
    /// run of the search for a point has `.undecided`: it starts no search of that kind itself.
    package var feasibilityOutcomeOverride: FeasibilityOutcome? = nil
    /// How many splits of a column without a bound a search makes because a row with integer columns
    /// refuses the points of its leaves (`TreeSearch.goesOn(with:)`). A package test seam, in no
    /// initializer: no caller sets it.
    package var splitsWithoutEnd: Int = BranchAndBoundConstants.integerRowSplitsWithoutEnd
    /// A package test seam (specification v0.2 §13.0, row DEF-00.6): the search records these
    /// events before its root LP. Empty, and in no initializer: no caller sets it.
    package var plantedDefenses: [DefenseEvent] = []
    /// Where it is set, this is the second search of an answer, on a problem with its sides moved
    /// out, and its points are judged here. `nil` by default and in no initializer: only
    /// `bestAdmitted` sets it, on a copy of the strategy.
    var admittedOn: AdmittedPoints? = nil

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
        try await solve(problem, standingFor: nil, context: context)
    }

    /// The search of `problem` where `problem` stands for `given`, the model that the caller of
    /// the caller has: `Automatic` hands a model whose columns are all integer on with the sides
    /// that both members of its portfolio read alike (`CPSAT.withWholeSides`), and without a
    /// thread for each member this search runs alone on it. Everything is the search of
    /// `problem`, as the public `solve` runs it. One thing is asked of `given`: what an optimum
    /// is called where a status of its own was asked for (`BeyondTheCheck`), because the model
    /// that the checker is given is the caller's. `Portfolio.solve(_:standingFor:context:)` does
    /// the same, so the facade names one way with one thread and with several. With `nil`,
    /// `problem` is the model as given.
    package func solve(
        _ problem: CompiledLP, standingFor given: CompiledLP?, context: SolveContext
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let started = Deadline.now
        let sink = EventSink(context.progress)
        await sink.emit(.started(engine: engineName, rows: problem.m, columns: problem.n, nonzeros: problem.nnz))
        // What an optimum beyond the check is called (`BeyondTheCheck`) is asked of this solve:
        // everything inside it runs by the default (the root and node LPs, the searches a search
        // runs), and the name goes to its answer at the end.
        let (name, context) = context.takingTheName()
        let deadline = Deadline.after(seconds: context.timeLimit)
        do {
            let first = try await runSearch(problem, context: context, sink: sink, started: started)
            // (Behind `presolve: .reduce`, where the first run ended without a proved answer: `SecondReducedRun.swift`.)
            let analysis = await answer(
                after: first, on: problem, context: context, sink: sink, started: started, deadline: deadline
            ).named(name, on: given ?? problem)
            await sink.finish(status: analysis.status, seconds: analysis.seconds)
            return analysis
        } catch {
            await sink.finish(status: .numericalFailure("\(error)"), seconds: secondsSince(started))
            throw error
        }
    }

    // MARK: - The search

    /// The search itself, one run of it. It was `search(_:context:sink:started:)` until the strategy gained the
    /// property `search` (row TRE-01.1); inside it `search` is the `TreeSearch` of the workers,
    /// and the options are `self.search`. A search behind `presolve: .reduce` can have a second one
    /// (`answer(after:on:context:sink:started:deadline:)`).
    ///
    /// `dropped` is given by the search itself, for the one it runs as with `.boundsOnly` in place
    /// of a reduced one that ended without a point the problem as given admits: how many the
    /// reduced one dropped, and its LP iterations, which count in this one's. None (0) says that the
    /// reduced one ended at its root, with an "infeasible" that proves nothing there.
    func runSearch(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64,
        dropped: (candidates: Int, iterations: Int)? = nil
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        let deadline = Deadline.after(seconds: context.timeLimit)
        let nested = context.nested()
        var warnings: [String] = dropped.map {
            [$0.candidates > 0 ? Self.droppedCandidatesWarning($0.candidates) : Self.unprovenReducedRootWarning]
        } ?? []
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
        // All of it works on the problem with the sides of its rows of integer columns as they are read,
        // where that is further out than the presolve and the node LPs hold a row
        // (`CompiledLP.withSidesAsRead`). The answer is judged on `problem`. In a second search the
        // sides have been moved already, as far as they go, and points are judged on the problem as
        // given (`admittedOn`).
        let read = admittedOn == nil ? problem.withSidesAsRead(feasibility: tolerances.primalFeasibility) : problem
        var pre = rootPresolve(read, tolerances: tolerances, as: dropped == nil && admittedOn == nil ? nil : .boundsOnly)
        var presolveInfeasible: String? = nil
        if case .infeasible(let reason) = pre.outcome { presolveInfeasible = reason }
        // With `.reduce`, a column the presolve recorded as improving forever is the answer of
        // the search (below, after the root LP). The record is checked first, like every claim
        // of "unbounded" (specification v0.2 §4.1 as revised on 2026-12-12): its ray has to pass
        // `CompiledLP.rayCheck` on the problem as given. Where it does not, the record proves
        // nothing, and the reduced problem, which may have lost the column, is not searched:
        // the search keeps every row and column, with the presolve of `.boundsOnly`, and a
        // warning says so.
        var reducing = presolve == .reduce && dropped == nil && admittedOn == nil
        if reducing, presolveInfeasible == nil, pre.unboundedColumn != nil,
           !Simplex.presolveRayHolds(pre, on: problem, tolerance: tolerances.dualFeasibility) {
            warnings.append(Self.refusedUnboundedColumnWarning)
            pre = rootPresolve(read, tolerances: tolerances, as: .boundsOnly)
            if case .infeasible(let reason) = pre.outcome { presolveInfeasible = reason }
            reducing = false
        }
        let lp = presolveInfeasible == nil ? pre.reduced : read
        // With `.reduce` (specification v0.2 §7.7) `lp` is the reduced problem, and the tree,
        // the workers, the cut loop and the heuristics below are built on it: node LPs, bases,
        // bound changes and pseudocosts live in its columns. `reduction` is the presolve whose
        // `expandPrimal` takes a point of `lp` back to the columns of `problem`; `nil` where
        // `lp` has them already (mode `.boundsOnly`, and a presolve that found the model
        // infeasible, which reduces nothing).
        let reduction: Presolve? = reducing && presolveInfeasible == nil ? pre : nil
        // Whether a limit of the caller, its cancellation or a failure ended the search for a point behind an
        // unbounded root, so that the answer is left open: such a run is not made again (`isAskedOnceMore(_:)`).
        var isLeftOpen = false

        let threads = context.resolvedThreads
        let workerCount = deterministic ? 1 : threads
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: nodeSelection, deterministic: deterministic, gap: gap,
            nodeLimit: nodeLimit, memoryBudget: MemoryBudget.resolve(context),
            objectiveStep: Self.objectiveStep(of: lp), started: started, flip: lp.sense == .maximize ? -1 : 1,
            stopAtFirstIncumbent: stopAtFirstIncumbent,
            // Under an objective step the tree's cutoff is a step below what it is given.
            objectiveToBeat: objectiveToBeat.map { objective in
                let step = Self.objectiveStep(of: lp)
                return step > 0 ? objective - Swift.max(0, gap.slack(for: objective) - step) : objective
            },
            // The global bounds (specification v0.2 §8.8) start as the search problem's own;
            // the cut loop adds rows under it and leaves its columns and their bounds.
            lower: lp.xl, upper: lp.xu)

        func finished(
            _ status: SolveStatus, root: Engine.Analysis, objective: Double? = nil, bound: Double? = nil,
            primal: [Double]? = nil, gap: Double? = nil, summary: TreeSummary? = nil
        ) async -> BranchAndBoundAnalysis<Engine.Analysis> {
            // The final check (specification v0.2 §13.4, row DEF-04.9): a point is returned
            // only after `FinalCheck` has passed it on the problem as given, at the tolerance
            // that admits an incumbent, with the objective reported here. A point it refuses
            // is not returned: the answer is the numerical failure, without point, objective
            // or gap, and the tree records `.finalCheckFailed`. The bound stays: it is the
            // search's claim about the problem, not about this point. A point that passes by the
            // rule for incumbents alone is one the checker of §13.4 rejects, at a row whose terms
            // cancel: it is returned, and `.pointRulesDisagreed` says by how much it misses the row.
            var status = status, objective = objective, primal = primal, gap = gap
            var finalChecks = 0
            if let returned = primal {
                finalChecks = 1
                if let reason = FinalCheck.refusal(
                    of: FinalCheck.faulted(returned, on: problem), objective: objective, on: problem,
                    feasibility: tolerances.primalFeasibility) {
                    await tree.recordDefense(.finalCheckFailed, reason)
                    (status, objective, primal, gap) = (.numericalFailure(FinalCheck.failure), nil, nil, nil)
                } else if !FinalCheck.isAcceptedByTheChecker(returned, on: problem),
                    let furthest = FinalCheck.furthestMiss(
                        of: returned, on: problem, feasibility: tolerances.primalFeasibility, by: { $0.checker }) {
                    await tree.recordDefense(
                        .pointRulesDisagreed, "the returned point passes by the rule for incumbents alone: \(furthest.text)")
                }
            }
            let defenses = await tree.defenseLog
            var analysis = BranchAndBoundAnalysis(
                base: SolveRecord(
                    status: status, objectiveValue: objective, bound: bound, primal: primal,
                    seconds: secondsSince(started),
                    warnings: warnings + (summary?.warnings ?? []) + defenses.warnings,
                    // The incumbent's absolute violation, on the problem as given (§4.3).
                    violation: primal.map { Violation(of: $0, on: problem) }, defenses: defenses.events),
                root: root, gap: gap, nodesProcessed: summary?.nodesProcessed ?? 0,
                nodesOpen: summary?.nodesOpen ?? 0, lpIterations: summary?.lpIterations ?? 0,
                incumbents: summary?.incumbentHistory.count ?? 0,
                incumbentHistory: summary?.incumbentHistory ?? [], cuts: cutSummary,
                nodesClosedByPropagation: summary?.nodesClosedByPropagation ?? 0)
            analysis.finalChecks = finalChecks
            analysis.restsOnCoarseEnds = !isLeftOpen && reduction?.restsOnCoarseEnds == true
            return analysis
        }

        for event in plantedDefenses { await tree.recordDefense(event.kind, event.detail) }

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
            return await finished(.noSolution(stoppedBy: signal.stopReason), root: root)
        }
        // In a search on a reduced problem the engine's analysis is of the reduced relaxation:
        // it is put into the shape of the problem as given as far as the presolve's maps go,
        // and one warning says what it describes (`ReducedRoot`, specification v0.2 §7.7).
        var rootAnalysis = engine.rootAnalysis(rootResult, worker: worker)
        // The "infeasible" of a reduced root is a claim about the reduced problem. A row that lost a
        // column to the presolve can have a side of 5 left of numbers of 1e8, and what of it is
        // rounding only the problem as given knows (`verification/lean/SideRounding.lean`,
        // `the_reduced_row_does_not_know_its_floor`). So the claim is asked there, by the question
        // that the engine's own solve asks of its presolved problem, while its ray is at hand.
        // Where the ray proves nothing beyond the last places, there may be a point: the search
        // runs once more, as with `.boundsOnly`, in what is left of the time, and its answer is
        // the answer. An engine without a ray is believed.
        if let reduction, case .infeasible = rootResult.outcome, let ray = engine.infeasibilityRay(worker),
           Simplex.reducedClaimIsWithinRounding(
               ray: ray, at: rootAnalysis.primal ?? [Double](repeating: 0, count: lp.n), presolve: reduction,
               original: read, tolerance: tolerances.primalFeasibility) {
            var remaining = context
            remaining.timeLimit = deadline.remainingSeconds
            return try await runSearch(
                problem, context: remaining, sink: sink, started: started, dropped: (0, rootResult.iterations))
        }
        // Whether a ray in it is one of the reduced problem and not of the problem as given.
        var rayIsOfTheReduced = reduction != nil
        if let reduction {
            rootAnalysis = ReducedRoot.expanded(rootAnalysis, through: reduction)
            warnings.append(ReducedRoot.warning)
        }
        var rootIterations = rootResult.iterations + (dropped?.iterations ?? 0)

        if let reason = presolveInfeasible {
            warnings.append("bound tightening found the model infeasible: \(reason)")
            return await finished(.infeasible, root: rootAnalysis)
        }
        // A column the presolve of `.reduce` recorded as improving forever (§7.7), with a ray
        // that passed the check above: the model is unbounded if it has a point and infeasible
        // otherwise (`Presolve.unboundedColumn`). An empty column is no longer in the reduced
        // problem, so the search on it cannot tell that; the record is the answer, for a column
        // the reduced problem keeps as well. A root LP that shows what is left of the model
        // to have no point decides for "infeasible".
        if reduction != nil, let column = pre.unboundedColumn {
            if case .infeasible = rootResult.outcome { return await finished(.infeasible, root: rootAnalysis) }
            warnings.append(Self.unboundedColumnWarning(column))
            return await finished(.infeasibleOrUnbounded, root: rootAnalysis)
        }
        /// The answer for an LP whose engine ends "unbounded" with the analysis `root`. The ray is
        /// half of it; the other half is the point it leaves from, which no engine measures on
        /// the problem as given (finding F4 of STB-01). A point that passes the final check goes
        /// with the answer. Where the engine's does not, the LP is solved once with every cost
        /// set to zero (§9.5): its point goes with the answer, an LP without one is
        /// `.infeasible`, and with neither the two are left open, as a portfolio leaves them
        /// (`FinalCheck.status(withoutThePointOf:)`).
        func unboundedLP(_ root: Engine.Analysis) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
            if let point = root.primal, passesTheFinalCheck(point),
               IncumbentRule.canBeRead(point, on: problem, feasibility: tolerances.primalFeasibility) {
                return await finished(.unbounded, root: root, primal: point)
            }
            var remaining = context
            remaining.timeLimit = deadline.remainingSeconds
            let pointSearch = try await searchForAPoint(problem, context: remaining, byFinalCheck: true)
            if let found = pointSearch.point, pointSearch.outcome == .feasible {
                return await finished(.unbounded, root: root, primal: found)
            }
            let hasNone = pointSearch.outcome == .infeasible
            isLeftOpen = pointSearch.isLeftOpen
            warnings.append(hasNone ? Self.noFeasiblePointWarning : Self.noPointOfTheRayWarning)
            if let reason = pointSearch.reason { warnings.append(reason) }
            return await finished(hasNone ? .infeasible : .infeasibleOrUnbounded, root: root)
        }
        /// A row of integer columns alone takes a point by the rule for incumbents or not at all, and one with
        /// continuous columns too only where these can complete it, here
        /// as in the tree (`IncumbentRule.takes`, `FinalCheck.isTakenByTheSearch`).
        func passesTheFinalCheck(_ x: [Double]) -> Bool {
            IncumbentRule.takes(x, on: problem, feasibility: tolerances.primalFeasibility)
                || FinalCheck.isTakenByTheSearch(x, on: problem, feasibility: tolerances.primalFeasibility)
        }

        // The root run is one run on the engine's scaled copy, which takes an LP for solved within
        // the engine's tolerance on reduced costs. Where its checked bound rests on how far out a
        // column without a bound is read (`boundRestsOnTheReach`), that is no proof of an optimum:
        // the objective may fall for ever, by less than the tolerance for each unit, and the
        // number is then no bound of the problem (`supportcase35`'s relaxation in small;
        // `verification/lean/ThinRays.lean`, `the_loop_is_unbounded`). So the engine solves the
        // relaxation of the problem as given once, whole, and an "unbounded" of it whose ray
        // holds there is the root's answer. Without such a ray nothing is called unbounded, and
        // the search goes on as it is. (A pure LP is solved whole below, for this and more.)
        //
        // A solve lets a fall within the dual tolerance for each unit stand as none
        // (`Simplex.unlessItFallsForEver`). A search cannot: what it returns beside its answer is a
        // bound, and the points of the model go below every number however little each unit is worth.
        // So where that solve is optimal the ray is looked for once more without a floor.
        var rootOutcome = rootResult.outcome
        if problem.hasIntegerColumns, rootResult.isUnproven, case .optimal(let objective, let x, let reducedCosts) = rootOutcome,
           lp.boundRestsOnTheReach(reducedCosts, objective: objective, near: x) {
            var own = nested.silenced()
            own.warmStart = .none
            own.timeLimit = deadline.remainingSeconds
            var whole = try await engine.solve(problem.relaxed(), context: own)
            if let optimal = whole as? SimplexAnalysis,
               let past = try await ((engine as? Simplex) ?? Simplex()).unlessItFallsForEver(
                optimal, on: problem.relaxed(), byMoreThan: 0, context: own, started: started, deadline: deadline)
                as? Engine.Analysis {
                whole = past
            }
            rootIterations += whole.simplexIterations
            if whole.status == .unbounded, Self.unverifiedRootRay(whole, on: problem, reduced: false) == nil {
                warnings.removeAll { $0 == ReducedRoot.warning }
                rootOutcome = .unbounded
                rootAnalysis = whole
                rayIsOfTheReduced = false
            }
        }
        var rootObjective: Double
        var rootX: [Double]
        var rootReducedCosts: [Double]
        switch rootOutcome {
        case .infeasible:
            return await finished(.infeasible, root: rootAnalysis)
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
                if let reason = Self.unverifiedRootRay(rootAnalysis, on: problem, reduced: rayIsOfTheReduced) {
                    warnings.append(Self.unboundedRelaxationWarning)
                    warnings.append(reason)
                    return await finished(.infeasibleOrUnbounded, root: rootAnalysis)
                }
                // The search for a point runs under what is left of the caller's limits: the
                // time to this search's deadline, the caller's memory budget and threads, the
                // strategy's node limit (no node of a tree has been processed here), and the
                // caller's task, whose cancellation it sees. It has a limit of its own too, on its
                // nodes: without a point and without bounds on the columns it need not end.
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let pointSearch: PointSearchEnd
                if let override = feasibilityOutcomeOverride {
                    // The outcome is given, and no search for a point is run.
                    pointSearch = PointSearchEnd(outcome: override)
                } else {
                    pointSearch = try await searchForAPoint(problem, context: remaining)
                }
                switch (pointSearch.outcome, pointSearch.point) {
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
                    return await finished(.unbounded, root: rootAnalysis, primal: point, summary: only)
                case (.infeasible, _):
                    warnings.append(Self.noFeasiblePointWarning)
                    return await finished(.infeasible, root: rootAnalysis)
                default:
                    // A limit, a cancellation or a failure ended the search for a point: the
                    // answer of §9.5's table is the one from before, with its warning. Where the
                    // search gave up by itself, a second one says so.
                    isLeftOpen = pointSearch.isLeftOpen
                    warnings.append(Self.unboundedRelaxationWarning)
                    if let reason = pointSearch.reason { warnings.append(reason) }
                    return await finished(.infeasibleOrUnbounded, root: rootAnalysis)
                }
            }
            return try await unboundedLP(rootAnalysis)
        case .limit, .cutoff:
            return await finished(.numericalFailure("the root LP did not finish within its iteration limit"), root: rootAnalysis)
        case .optimal(let objective, let x, let reducedCosts):
            rootObjective = objective
            rootX = x
            rootReducedCosts = reducedCosts
        }

        if !lp.hasIntegerColumns {
            // A pure LP: the root is the answer. In a search on a reduced problem the answer is
            // the root's point expanded (specification v0.2 §4.1, §7.7); a presolve that solved
            // the model comes this way too, with an empty point. The rule for incumbents judges
            // that point on the problem as given. One it refuses holds the presolve's own error,
            // and the final check does not see that beside a large side: next to 1e6 it lets a
            // miss of 0.05 pass that is worth a tenth of the objective (the model of §13.17,
            // item 57 (b), as an LP). It is dropped, with the warning of a dropped candidate, and
            // the search runs once more, as with `.boundsOnly`, in what is left of the time. Where
            // that one ends without a point, the dropped one is the answer if the final check
            // takes it. A point whose continuous values leave a row with integer columns open by more
            // than an engine's error (`IncumbentRule.openRows`) is dropped too, and is no answer: the
            // presolve decided the integer columns by rows of its own, and no solve has asked whether
            // these values have a completion.
            //
            // The root run is one run on the engine's scaled copy, and its point is not measured
            // on the problem as given; that of the engine's own solve is (specification v0.2
            // §4.2). So the engine solves the problem as given once, whole, in what is left of
            // the time (the reduced one where the presolve has decided integer columns), where
            // the root's answer does not hold:
            //
            // - The final check is going to refuse the point. "Infeasible" is then an answer too.
            // - The root's multipliers do not prove its optimum (`NodeLPResult.isUnproven`). The
            //   better of the two optima is the answer, and one that is not better than the
            //   root's leaves that one proven. Without an optimum, and with one that the root's
            //   point beats, the root's point is returned with its checked bound, as a feasible one.
            // - The point passes by the rule for incumbents alone: the checker of §13.4 rejects it
            //   at a row whose terms cancel. The presolve's bounds are a cause of that. A bound
            //   taken from a row is a second face beside the row, and a root that rests on it
            //   leaves the row to the engine's tolerance on its scaled copy: with coefficients of
            //   7e10 it missed the row by 5.7, where the engine alone misses it by 3e-5 (§13.17,
            //   item 80 (i)). The problem as given has no such bound. The answer is the closer of
            //   the two points, in units of what the checker allows, unless its objective is worse
            //   than all that the root has: its own objective and its checked bound.
            func outside(_ x: [Double]) -> Double {
                let furthest = FinalCheck.furthestMiss(
                    of: x, on: problem, feasibility: tolerances.primalFeasibility, by: { $0.checker })
                return furthest.map { $0.miss / $0.checker } ?? 0
            }
            var iterations = rootIterations
            var point = reduction?.expandPrimal(rootX) ?? rootX
            let isOpen = reduction != nil && !IncumbentRule.openRows(
                of: problem, at: point, asRead: true, errors: BranchAndBoundConstants.presolvedPointErrors,
                feasibility: tolerances.primalFeasibility
            ).isEmpty
            let passed = !isOpen && passesTheFinalCheck(point)
            if reduction != nil,
               isOpen || !IncumbentRule.takes(point, on: problem, feasibility: tolerances.primalFeasibility) {
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let again = try await runSearch(
                    problem, context: remaining, sink: sink, started: started, dropped: (1, rootIterations))
                if !passed || again.primal != nil { return again }
            }
            let beyond = passed && !FinalCheck.isAcceptedByTheChecker(point, on: problem)
            // The checked bound while it is all that is proven, and what kept it so.
            var proven = rootResult.isUnproven ? rootResult.dualBound : nil
            var unfinished = StopReason.searchExhausted
            if !passed || beyond || proven != nil {
                let through = problem.hasIntegerColumns ? reduction : nil
                let solved = through == nil ? problem : lp
                var own = nested.silenced()
                own.warmStart = .none
                own.timeLimit = deadline.remainingSeconds
                let whole = try await engine.solve(solved, context: own)
                iterations += whole.simplexIterations
                var optimum: (point: [Double], objective: Double)?
                if whole.status == .optimal, let x = whole.primal, x.count == solved.n {
                    let found = through?.expandPrimal(x) ?? x
                    if passesTheFinalCheck(found) { optimum = (found, solved.internalObjective(at: x)) }
                }
                if !passed { warnings.append(Self.solvedWholeWarning) }
                if through == nil, whole.status == .unbounded,
                   Self.unverifiedRootRay(whole, on: problem, reduced: false) == nil {
                    warnings.removeAll { $0 == ReducedRoot.warning }
                    return try await unboundedLP(whole)
                }
                if !passed {
                    if whole.status == .infeasible { return await finished(.infeasible, root: whole) }
                    // A limit that ends this solve ends the search, as it does in the tree: the
                    // answer says so, with the point the solve has, where the final check takes it.
                    if let stopped = whole.status.stopReason {
                        if through == nil { warnings.removeAll { $0 == ReducedRoot.warning } }
                        rootAnalysis = through.map { ReducedRoot.expanded(whole, through: $0) } ?? whole
                        var held: [Double]?
                        if case .feasible = whole.status, let x = whole.primal, x.count == solved.n {
                            held = through?.expandPrimal(x) ?? x
                        }
                        guard let held, passesTheFinalCheck(held) else {
                            return await finished(
                                .noSolution(stoppedBy: stopped), root: rootAnalysis,
                                bound: rootResult.dualBound.map(lp.reportedObjective))
                        }
                        (point, rootObjective, unfinished) = (held, problem.internalObjective(at: held), stopped)
                        proven = rootResult.dualBound ?? -.infinity
                    }
                }
                let most = Swift.max(rootObjective, rootResult.dualBound ?? rootObjective)
                if let optimum, !passed || !FinalCheck.isBelow(most, optimum.objective) {
                    let better = proven != nil && FinalCheck.isBelow(optimum.objective, rootObjective)
                    if !passed || better || (beyond && outside(optimum.point) < outside(point)) {
                        if better { warnings.append(Self.unprovenRootWarning) }
                        if through == nil { warnings.removeAll { $0 == ReducedRoot.warning } }
                        rootAnalysis = through.map { ReducedRoot.expanded(whole, through: $0) } ?? whole
                        (point, rootObjective) = optimum
                    }
                    proven = nil
                } else if proven != nil && passed {
                    warnings.append(Self.unprovenRootWarning)
                    switch whole.status {
                    case .feasible(stoppedBy: let reason), .noSolution(stoppedBy: let reason): unfinished = reason
                    default: break
                    }
                }
            }
            // The objective of the answer is the problem's own at its point (§7.7): with a
            // reduction, its costs times the expanded point, and not the reduced problem's sum.
            let objective = reduction == nil ? lp.reportedObjective(rootObjective) : problem.objective(at: point)
            let open = proven.map { Swift.max(0, rootObjective - $0) / Swift.max(1, Swift.abs(rootObjective)) } ?? 0
            var only = TreeSummary(
                closeReason: .complete, incumbent: Incumbent(objective: rootObjective, x: point),
                provenBound: proven ?? rootObjective, relativeGap: open, nodesProcessed: 1, nodesOpen: 0,
                lpIterations: iterations, incumbentHistory: [], warnings: [], waiters: 0,
                boundWithinGap: proven == nil)
            only = only.with(history: [IncumbentEvent(objective: objective, node: 0, seconds: secondsSince(started), source: "lp")])
            await sink.emit(.newIncumbent(objective: objective, node: 0, source: "lp"))
            // Without a checked bound a stopped solve proves nothing.
            let bound: Double? = proven == nil ? objective : proven.flatMap { $0.isFinite ? lp.reportedObjective($0) : nil }
            return await finished(
                proven == nil ? .optimal : .feasible(stoppedBy: unfinished), root: rootAnalysis, objective: objective,
                bound: bound, primal: point, gap: open, summary: only)
        }

        // The root is node 0. Its bound follows the rule of every node (STB-03.5): the smaller
        // of its objective and the checked bound; with no checked bound, no parent's either.
        var rootBound = rootResult.nodeBound(objective: rootObjective, parent: -.infinity)
        // The engine's checked bound of the LP whose reduced costs the root's state holds, at most
        // its objective. `nil` switches the reduced-cost fixing into the global bounds off (row
        // TRE-01.4). What that fixing starts from is no larger than this and of the multipliers
        // behind its reduced costs, which this number need not be (`rootPair` below). `rootBound`
        // after the cut loop is a maximum over several LPs and is no such number at all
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
                    return await finished(.infeasible, root: rootAnalysis)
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
                                return await finished(.infeasible, root: rootAnalysis)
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
                return await finished(.infeasible, root: rootAnalysis)
            }
        }

        // MARK: Tree search

        // The root's state for the fixing into the global bounds: its bound and its reduced costs
        // are of one vector of multipliers (`CompiledLP.checkedReducedCosts`), and the bound is no
        // larger than the one the engine handed out. The root's children get a state of their
        // own from `expand`, as every node's do.
        let rootPair = searchLP.checkedReducedCosts(
            rootReducedCosts, objective: rootObjective, near: rootX, missing: searchLP.missingBoundsInSearch)
        let rootState = NodeState(
            state: rootBasis, objective: rootObjective, reducedCosts: rootPair?.reducedCosts ?? [], values: rootX,
            checkedBound: rootPair.flatMap { pair in rootCheckedBound.map { Swift.min($0, pair.bound) } })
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
            options: self.search, given: admittedOn?.problem ?? read,
            unfreed: reduction == nil && admittedOn == nil ? searchLP.givingBackFreedSides(of: read) : nil,
            splitsWithoutEnd: splitsWithoutEnd,
            // The rows of the problem as given, in the search and in its reading: not with a reduced
            // problem, and not with cuts, which are rows of their own.
            reading: reduction == nil && searchLP.m == read.m ? ruleReading(of: problem, searched: lp) : nil,
            admittedOn: admittedOn)

        let rootNode = Node<Engine.State>(
            id: 0, changes: [], bound: rootBound, depth: 0, estimate: rootObjective, parentState: nil,
            branch: nil, attempt: 0)
        var rootIterationsTotal = rootIterations
        var rootChildren: [NodeDraft<Engine.State>] = []
        // The bound of what the root's expansion closed at the cutoff or left unexplored.
        var rootPruned = Double.infinity
        var rootScratch = WorkerScratch()
        do {
            let expansion: Expansion<Engine.State>
            if let parts = search.openParts(bound: rootBound, objective: rootObjective) {
                // A second search begins with the parts that it is asked about (`bestAdmitted`).
                expansion = parts
            } else {
                expansion = try await search.expand(
                    node: rootNode, changes: [], objective: rootObjective, bound: rootBound, x: rootX,
                    reducedCosts: rootReducedCosts,
                    state: rootBasis, worker: &worker, gate: &gate, scratch: &rootScratch,
                    // As for a node (`NodeLPResult.isUnproven`), with what the cut loop made of the two.
                    unproven: rootBound.isFinite && FinalCheck.isBelow(rootBound, rootObjective))
            }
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
        var status: SolveStatus
        switch summary.closeReason {
        case .complete:
            // A tree run empty has proven what its parts handed over and no more (§4.4): the
            // incumbent is optimal when that bound is within the gap, by the test that closes
            // a search by its gap. Outside it the incumbent is the best point found, and the
            // answer says that the search ended without a proof.
            if !hasIncumbent {
                // A tree run empty without a point has shown that the problem it searched has
                // none. After a dropped candidate that says nothing of the problem as given: the
                // candidate was a point of the reduced problem, so the two disagree. What the leaf
                // of that candidate stands for in the problem as given was not searched, and the
                // search runs once more, as with `.boundsOnly`, in what is left of the time.
                if reduction != nil, dropped > 0 {
                    var remaining = context
                    remaining.timeLimit = deadline.remainingSeconds
                    return try await runSearch(
                        problem, context: remaining, sink: sink, started: started, dropped: (dropped, summary.lpIterations))
                }
                status = .infeasible
            } else {
                status = summary.boundWithinGap ? .optimal : .feasible(stoppedBy: .searchExhausted)
            }
        case .gapReached:
            // Without an incumbent the gap is that to `objectiveToBeat`: nothing beats it.
            status = hasIncumbent ? .optimal : .infeasible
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
        // What the answer says without the two second searches below.
        let (wasOptimal, said) = (status == .optimal, warnings)
        // What the tree proves is of the points that meet the sides as the search reads them: a node
        // LP without a point is closed, a node is cut off by the bound of its own sides. An
        // incumbent that the final check's rule took where the rule for incumbents refused it
        // (`TreeSearch.takenAsTheFinalCheckDoes`) is of a wider kind, and a node that was closed
        // may hold a better point of that kind: 12.48 was "optimal" for a model with the optimum
        // 21.46 as written and the least value 3.31 among the points the checker accepts. The
        // point stays, and so does its bound; the word is `.optimal` only where a second
        // search, of the model with its sides moved out by what the tree lets a point miss them, finds
        // nothing better. (That search has an objective to beat, and is not asked in its turn.)
        if status == .optimal, objectiveToBeat == nil, incumbent.byFinalCheck, let point,
           !IncumbentRule.admits(point, on: problem, feasibility: tolerances.primalFeasibility) {
            var remaining = context
            remaining.timeLimit = deadline.remainingSeconds
            let second = try await nothingBetterPassesTheFinalCheck(
                than: problem.internalObjective(at: point), on: problem, after: summary.nodesProcessed, context: remaining)
            switch second {
            case .shown: break
            case .refuted(let better):
                status = .feasible(stoppedBy: .searchExhausted)
                warnings.append(Self.betterPointWarning(problem.reportedObjective(better)))
            case .open(let reason):
                status = .feasible(stoppedBy: reason)
                warnings.append(Self.undecidedPointWarning)
            }
        }
        // The rule for incumbents takes points a little beyond the sides as written, and a part of the
        // model that is empty as written can hold some. Where the search closed one that is empty by
        // less than the rule allows (`RuleReading`), a second search looks there for the best point that
        // the rule takes, that lies within the line of `RootEnds` and that is better than the one in hand.
        // If there is one, it is the answer. If that search shows that there is none, the answer is what it
        // was. If it shows neither, the point is not called optimal.
        //
        // A point of the wider kind above that is still `.optimal` has been compared with all of its
        // kind, and those of the rule are among them.
        let isShown = incumbent.byFinalCheck && status == .optimal
            && !(point.map { IncumbentRule.admits($0, on: problem, feasibility: tolerances.primalFeasibility) } ?? true)
        if wasOptimal, !isShown, let held = point {
            let parts = await search.reading?.openParts ?? []
            if !parts.isEmpty {
                var remaining = context
                remaining.timeLimit = deadline.remainingSeconds
                let elapsed = secondsSince(started)
                let second = try await bestAdmitted(
                    better: held, in: parts, on: problem, after: summary.nodesProcessed, context: remaining)
                // A node limit is that search's own as well as the caller's, and a failure has no reason.
                let reason = second.status.stopReason ?? .searchExhausted
                let unproven = SolveStatus.feasible(stoppedBy: reason == .nodeLimit ? .searchExhausted : reason)
                if let better = second.primal {
                    let both = summary.followed(by: second, seconds: elapsed)
                    for found in both.incumbentHistory.dropFirst(summary.incumbentHistory.count) {
                        await sink.emit(
                            .newIncumbent(objective: found.objective, node: found.node, source: found.source))
                    }
                    // What was said of the first point is not said of this one.
                    warnings = said + [Self.admittedPointWarning(problem.objective(at: held))]
                    if second.status != .optimal { warnings.append(Self.openPartWarning) }
                    return await finished(
                        second.status == .optimal ? .optimal : unproven, root: second.root,
                        objective: problem.objective(at: better), bound: second.bound, primal: better,
                        gap: second.gap, summary: both)
                }
                // "Infeasible" from the tree is the proof: every part was closed, by an LP without a point
                // or by its bound. The point in hand lies in none of them, so that bound may be above its
                // objective, and the tree then keeps none (`SearchTree.acceptedBound`): it is not asked for.
                // From before the tree, where no node was processed, the word is that there is no point of the
                // rule within the line at all, and proves nothing where the point in hand is one.
                let nothingIsThere = second.status == .infeasible
                    && (second.nodesProcessed > 0 || !RootEnds(of: problem).hold(held))
                if status == .optimal, !nothingIsThere {
                    status = unproven
                    warnings.append(Self.openPartWarning)
                }
            }
        }
        let bound: Double? = reportedBound.isFinite ? lp.reportedObjective(reportedBound) : nil
        var relativeGap: Double? = nil
        if hasIncumbent {
            relativeGap = boundValue.isFinite
                ? Swift.max(0, incumbent.objective - boundValue) / Swift.max(1, Swift.abs(incumbent.objective))
                : .infinity
        }
        return await finished(
            status, root: rootAnalysis, objective: objective, bound: bound, primal: point,
            gap: relativeGap, summary: summary)
    }

    /// What a search for a better point of the final check's rule ended with.
    enum BetterPoint: Equatable {
        /// There is none.
        case shown
        /// There is one, worth this in the minimization form.
        case refuted(Double)
        /// It ended before it had shown the one or the other, for this reason.
        case open(StopReason)
    }

    /// Whether a point with whole integers that the search takes on `problem`
    /// (`FinalCheck.isTakenByTheSearch`: the checker of §13.4 accepts it, and no row of integer
    /// columns alone refuses it) beats
    /// `objective`, in the minimization form, by more than the gap (under an objective step, and
    /// by a step): this strategy, with its own options, run on the problem with its sides moved
    /// out by what that lets a point miss them (`FinalCheck.widened`), with that objective to beat
    /// (`objectiveToBeat`), and stopped at its first incumbent. Where that search runs empty none
    /// does (`verification/lean/WiderRule.lean`, `nothing_better_than_the_answer`); that no point
    /// of the problem as written does says nothing of it
    /// (`an_incumbent_of_the_wide_rule_is_not_optimal` there).
    ///
    /// Asked only for an incumbent that the final check's rule took and the rule for incumbents
    /// refused, after a search that has its answer: every other search costs nothing for it. It
    /// takes at most `BranchAndBoundConstants.widerSearchFactor` times the nodes of the first
    /// (`nodes`), and what is left of the strategy's node limit and of the time in `context`. It
    /// is silent, and its nodes and iterations are not this search's, as those of
    /// `feasibilitySearch` are not.
    ///
    /// The point in hand is one of the widened problem, so a run that has no part it could lie in
    /// contradicts it and proves nothing: an `.infeasible` from before the tree (the presolve, the
    /// root LP) carries no bound, and a tree refuses one above the objective to beat
    /// (`SearchTree.acceptedBound`).
    func nothingBetterPassesTheFinalCheck(
        than objective: Double, on problem: CompiledLP, after nodes: Int, context: SolveContext
    ) async throws -> BetterPoint {
        var strategy = self
        strategy.stopAtFirstIncumbent = true
        strategy.objectiveToBeat = objective
        strategy.nodeLimit = nodesOfASecondSearch(after: nodes)
        let feasibility = engine.searchTolerances.primalFeasibility
        let answer = try await strategy.solve(
            FinalCheck.widened(problem, feasibility: feasibility), context: context.silenced())
        if let point = answer.primal {
            let found = problem.internalObjective(at: point)
            if found < objective - gap.slack(for: objective) {
                // The search takes a point that misses the moved sides by its own tolerance too.
                return FinalCheck.isTakenByTheSearch(point, on: problem, feasibility: feasibility)
                    ? .refuted(found) : .open(.searchExhausted)
            }
            if answer.status == .optimal { return .shown }
        }
        if answer.status == .infeasible, answer.bound != nil { return .shown }
        // A node limit is this function's own as well as the caller's, and a failure has no reason.
        let reason = answer.status.stopReason ?? .searchExhausted
        return .open(reason == .nodeLimit ? .searchExhausted : reason)
    }

    /// Whether `lp` has a point (specification v0.2 §9.5): this strategy, with its own options
    /// (engine, cuts, presolve, search options, heuristics, branching, node limit, seed), run on `lp` with
    /// every cost set to zero and stopped at its first incumbent (`stopAtFirstIncumbent`), and where that
    /// decides nothing within a limit of its own, other runs, the next of which looks for a point near
    /// zero (`searchForAPoint`, which says why and how).
    /// The runs are silenced: none of their events, warnings or incumbents reaches
    /// `context.progress`. The zero-cost problem has the feasible points of `lp`
    /// (`verification/lean/UnboundedInteger.lean`, `u3_same_set`).
    ///
    /// - `.feasible` and the point: a run returned a point, whatever its status (a search
    ///   that a limit ended with an incumbent has one), `IncumbentRule.takes` it on `lp`
    ///   as it is handed in, at the engine's feasibility tolerance, and its rows can be read at its
    ///   size (`IncumbentRule.canBeRead`). The search with
    ///   `.boundsOnly` admits its incumbents on the problem after its presolve, the search
    ///   with `.reduce` on the problem it is given: here the point is tested once more, on
    ///   `lp` itself.
    /// - `.infeasible`, without a point: a run ended `.infeasible`.
    /// - `.undecided`, without a point: every other end. A limit (time, nodes, memory; the
    ///   caller's or the search's own), a cancellation, a numerical failure, a point that `lp`
    ///   does not admit or that proves nothing.
    ///
    /// The limits are the caller's, and one of its own on nodes. `context` is used as it is but for its
    /// listener: its time limit counts from this call, so a caller in the middle of a solve hands in what is
    /// left of its own; its threads, memory budget, accelerator and warm start are the
    /// first run's. The node limit is the strategy's own. The runs are awaited in the caller's task
    /// and see its cancellation.
    ///
    /// The first run does not come back here. A zero cost falls along no direction, so no ray
    /// passes `CompiledLP.rayCheck` on the zero-cost problem (the objective test asks for
    /// cᵀr below zero) and no engine of the package calls its relaxation unbounded. The second
    /// has a cost, bounded below by zero, and is told not to (`feasibilityOutcomeOverride`).
    ///
    /// With `byFinalCheck` the point is one that an answer may hold, as that of an optimum of an
    /// LP: it is judged as the final check judges the answer's, by either of the two rules, but
    /// for the rows with integer columns (`FinalCheck.isTakenByTheSearch`).
    func feasibilitySearch(
        _ lp: CompiledLP, context: SolveContext, byFinalCheck: Bool = false
    ) async throws -> (FeasibilityOutcome, [Double]?) {
        let end = try await searchForAPoint(lp, context: context, byFinalCheck: byFinalCheck)
        return (end.outcome, end.point)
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
            + "and an improving ray of the relaxation (in the root analysis; it holds on the problem as given) "
            + "prove the model unbounded"
    }

    /// The warning of the answer `.infeasible` behind an unbounded root relaxation
    /// (specification v0.2 §9.5): the search for a point proved that there is none.
    static var noFeasiblePointWarning: String {
        "the LP relaxation is unbounded, and a search of the model with its costs put aside found that it has "
            + "no feasible point"
    }

    /// The warning of the answer `.infeasibleOrUnbounded` of an LP: the ray stands, and neither the
    /// engine's point nor a solve with every cost set to zero gave a point it leaves from.
    static var noPointOfTheRayWarning: String {
        "the LP improves forever along the ray of the root analysis, and no point of it passed the final check: "
            + "it is unbounded if it has a point and infeasible otherwise"
    }

    /// The warnings of an answer whose point passes by the final check's rule alone and is not
    /// `.optimal` for that (`nothingBetterPassesTheFinalCheck`): a better point of that rule is
    /// known, worth `objective` in the model's sense, or was not ruled out.
    static func betterPointWarning(_ objective: Double) -> String {
        "the point misses a side by more than the rule for incumbents allows and by less than the final check "
            + "does; the bound is one for the model as written, and among the points of that wider rule there "
            + "is a better one, worth about \(objective): the point is not called optimal"
    }

    static var undecidedPointWarning: String {
        "the point misses a side by more than the rule for incumbents allows and by less than the final check "
            + "does; the bound is one for the model as written, and a second search, for a better point of that "
            + "wider rule, ended before it had shown that there is none: the point is not called optimal"
    }

    /// Why the root's ray does not show the relaxation of `problem`, the problem as given, to
    /// be unbounded; `nil` where it does: the root analysis holds a ray that
    /// `CompiledLP.provingRay` takes on `problem` at the default tolerance, the test an
    /// "unbounded" of the LP engines rests on (specification v0.2 §4.1, §9.5). It passes
    /// `CompiledLP.rayCheck`, a reading within a tolerance where the proof takes an exact ray
    /// (`verification/lean/UnboundedInteger.lean`, `u5a_tolerance_proves_nothing`); or its fall
    /// is too small for that check, and the whole numbers beside it are an exact ray.
    ///
    /// The ray is the root's `SimplexAnalysis.primalRay`; for the interior point as node
    /// engine, that of the dual simplex that solved its root (`crossover`), or that of its
    /// presolve's record (`presolveRay`). An engine of another type has no analysis to read a
    /// ray from. Where the root LP is that of a reduced problem (`reduced`) its ray has other
    /// columns: no proved map takes it to a ray of the problem as given, and it is not read.
    static func unverifiedRootRay(_ root: Engine.Analysis, on problem: CompiledLP, reduced: Bool) -> String? {
        let notSearched = "; the model was not searched for a feasible point"
        if reduced {
            return "the root LP is the presolved problem's (presolve: .reduce), and its ray is no ray of the problem "
                + "as given" + notSearched
        }
        let interior = root as? InteriorPointAnalysis
        let ray = (root as? SimplexAnalysis)?.primalRay ?? interior?.crossover?.primalRay ?? interior?.presolveRay
        guard let ray else { return "the root analysis holds no ray of the unbounded relaxation" + notSearched }
        guard problem.provingRay(from: ray, tolerance: Tolerances().dualFeasibility) == nil else { return nil }
        let excess = problem.rayCheck(ray) ?? 0
        return "the root's ray does not pass the check on the problem as given (CompiledLP.rayCheck, excess \(excess); "
            + "nor do whole numbers beside it hold with no tolerance)" + notSearched
    }

    /// The one warning of a search on a reduced problem for the candidates it dropped
    /// (`TreeSearch.offer`, and the root's point where the reduced problem has no integer
    /// column): points of the reduced problem whose expansion `IncumbentRule` does not admit
    /// on the problem as given (specification v0.2 §4.1).
    static func droppedCandidatesWarning(_ count: Int) -> String {
        "the search on the presolved problem dropped \(count) candidate point\(count == 1 ? "" : "s") "
            + "that the problem as given does not admit"
    }

    /// The warning of a search with `.reduce` whose reduced root LP was called infeasible by a ray
    /// that proves nothing on the problem as given beyond the last places its sides are known to
    /// (`Simplex.reducedClaimIsWithinRounding`): the search ran once more, as with `.boundsOnly`.
    static var unprovenReducedRootWarning: String {
        "the root LP of the presolved problem was concluded infeasible, but its dual ray proves nothing on the problem "
            + "as given beyond the last places its rows are known to; the search ran once more on that problem"
    }

    /// The warning of a pure LP whose root point the final check would have refused: the engine
    /// solved the problem as given once more, whole (`runSearch`). Whether that solve gave the
    /// answer, the status says.
    static var solvedWholeWarning: String {
        "the point of the root LP does not satisfy the problem as given; "
            + "the engine solved the problem once more, as a solve of its own"
    }

    /// The warning of a pure LP whose root called a point optimal that its own multipliers do not
    /// prove to be (`NodeLPResult.isUnproven`), where a solve of its own found a better one, which
    /// is then the answer, or none that is as good, and the answer is not `.optimal`.
    static var unprovenRootWarning: String {
        "the multipliers of the root LP do not prove its optimum; "
            + "the engine solved the problem once more, as a solve of its own"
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
    /// does not take the record of an unbounded column, or an optimum, from the reducing run.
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
        let read = problem.withSidesAsRead(feasibility: tolerances.primalFeasibility)
        let pre = Presolve.run(read, tolerances: tolerances, mode: .boundsOnly)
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
