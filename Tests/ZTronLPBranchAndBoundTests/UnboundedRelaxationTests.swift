import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Counts the LPs a search hands its node engine: the root, the nodes, the dives, and the
/// probes of an engine that has no probe of its own.
actor NodeLPCount {
    private(set) var solves = 0
    func add() { solves += 1 }
}

/// `Simplex(.primal)` as a node engine for the tests of group UNB-01: every call is
/// forwarded and counted. With `checkedBounds` off its results carry no checked bound, so a
/// search on it proves nothing and, left to itself, goes on after its first incumbent.
struct CountedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    /// What the root analysis says of the root's ray: the engine's, none, or another vector.
    enum RootRay: Sendable {
        case asIs
        case none
        case replaced([Double])
    }

    var inner = Simplex(.primal)
    var checkedBounds = true
    var rootRay = RootRay.asIs
    let count = NodeLPCount()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func counted(_ result: NodeLPResult<Basis>) async -> NodeLPResult<Basis> {
        await count.add()
        if checkedBounds { return result }
        return NodeLPResult(outcome: result.outcome, state: result.state, iterations: result.iterations)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        await counted(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        await counted(
            try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        let root = inner.rootAnalysis(result, worker: worker)
        let ray: [Double]?
        switch rootRay {
        case .asIs: return root
        case .none: ray = nil
        case .replaced(let other): ray = other
        }
        return SimplexAnalysis(
            base: root.base, method: root.method, basis: root.basis, iterations: root.iterations,
            phase1Iterations: root.phase1Iterations, refactorizations: root.refactorizations,
            degeneracy: root.degeneracy, primalRay: ray, dualRay: root.dualRay)
    }
}

/// A model with integer columns whose LP relaxation is unbounded is unbounded or infeasible.
/// Until group UNB-01 the search answered `.infeasibleOrUnbounded` and did not decide. Since
/// then (specification v0.2 §9.5), behind a root ray that passes `rayCheck` on the problem as
/// given, it searches the model for one feasible point with every cost set to zero: a point
/// makes the answer `.unbounded`, with the point and the ray; a proof that there is none makes
/// it `.infeasible`; a limit leaves `.infeasibleOrUnbounded`, as does a root without such a ray.
@Suite struct UnboundedRelaxationTests {
    /// min −x − y  s.t.  x − y ≤ 1, x, y ≥ 0 integer: unbounded along x = y = k.
    static let integerUnbounded = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], integer: [0, 1])
    /// max y  s.t.  y − 2x ≥ 0, x ∈ {0, …, 3}, y ≥ 0 continuous: unbounded in the continuous column.
    static let continuousUnbounded = denseMIP(
        c: [0, 1], rows: [[-2, 1]], rl: [0], ru: [inf], xu: [3, inf], integer: [0], sense: .maximize)
    /// min −x  s.t.  2x − 2y = 1, x, y ≥ 0 integer: the relaxation is unbounded, but no integer
    /// point satisfies the row (its left side is even), so the model is infeasible.
    static let integerInfeasible = denseMIP(c: [-1, 0], rows: [[2, -2]], rl: [1], ru: [1], integer: [0, 1])

    /// `integerInfeasible` with a continuous column s in [0, ½] in its row, 2x − 2y + s = 1:
    /// 2(x − y) would have to lie in [½, 1], so there is still no point with x and y whole,
    /// and no search for one ends (the integer columns have no upper bounds). Since PRE-23.5
    /// (2026-12-22) the default root presolve decides `integerInfeasible` itself (rule M3,
    /// integer rows); a row with a continuous column is not M3's, so this is the model for
    /// the tests that need a search for a point that does not end.
    static let infeasibleBehindAContinuousColumn = denseMIP(
        c: [-1, 0, 0], rows: [[2, -2, 1]], rl: [1], ru: [1], xu: [inf, inf, 0.5], integer: [0, 1])
    /// `parityWithAFreeColumn` with a continuous column s in [0, ½] in its row,
    /// 2x + 4y + 6w + s = 7: no point with x, y, w whole (an even number in [6½, 7]), which
    /// the root presolve does not decide (M3 leaves a row with a continuous column alone).
    static let parityBehindAContinuousColumn = denseMIP(
        c: [1, 2, 3, 0, -1], rows: [[2, 4, 6, 1, 0]], rl: [7], ru: [7], xu: [5, 5, 5, 0.5, inf], integer: [0, 1, 2, 4])

    static let models: [(name: String, lp: CompiledLP)] = [
        ("integer model, unbounded", integerUnbounded), ("unbounded continuous column", continuousUnbounded),
        ("integer model, infeasible", integerInfeasible),
    ]

    func expectUndecided<A: SolutionAnalysis>(_ analysis: A, _ label: String) {
        #expect(analysis.status == .infeasibleOrUnbounded, "\(label): \(analysis.status)")
        #expect(!analysis.status.hasSolution && analysis.objectiveValue == nil && analysis.primal == nil, "\(label)")
        #expect(analysis.bound == nil, "\(label)")
        #expect(analysis.warnings.contains { $0.contains("relaxation is unbounded") }, "\(label): \(analysis.warnings)")
    }

    func expectUnbounded<A: SolutionAnalysis>(_ analysis: A, of lp: CompiledLP, _ label: String) {
        #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
        #expect(!analysis.status.hasSolution && analysis.objectiveValue == nil && analysis.bound == nil, "\(label)")
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        #expect(analysis.primal.map { IncumbentRule.admits($0, on: lp, feasibility: feasibility) } == true, "\(label)")
        #expect(analysis.warnings.contains { $0.contains("prove the model unbounded") }, "\(label): \(analysis.warnings)")
    }

    /// The suite's oldest test, with its expectations as they are since group UNB-01 (until
    /// then every answer here was `.infeasibleOrUnbounded`, and the test was named
    /// `anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded`). The two models that have a
    /// point are `.unbounded`, with that point. The third has none, and no search for a point
    /// ends on it: its integer columns have no upper bounds, so every branch leaves a box
    /// without one. Under a node limit the answer is the old one; without a limit of the
    /// caller the search does not return.
    @Test func anUnboundedRelaxationIsDecidedWhereTheSearchForAPointEnds() async throws {
        for (name, lp) in Self.models {
            // The premise: the relaxation is unbounded, with a ray to show for it.
            let relaxation = try await Simplex(.dual).solve(lp.relaxed())
            #expect(relaxation.status == .unbounded && relaxation.primalRay != nil, "\(name): \(relaxation.status)")
        }
        for (name, lp) in Self.models.prefix(2) {
            expectUnbounded(try await BranchAndBound().solve(lp), of: lp, "\(name), primal")
            expectUnbounded(
                try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp), of: lp, "\(name), dual")
            expectUnbounded(try await BranchAndBound(engine: InteriorPoint()).solve(lp), of: lp, "\(name), interior point")
            expectUnbounded(
                try await BranchAndBound(branching: .mostFractional, heuristics: .none).solve(lp), of: lp, "\(name), plain")
        }
        // Since PRE-23.5 the default root presolve decides the third model (M3: 2x − 2y is
        // even, 1 is odd): the search that does not end is that of the same model behind a
        // continuous column.
        #expect(try await BranchAndBound(nodeLimit: 50).solve(Self.models[2].lp).status == .infeasible)
        let (name, lp) = ("mixed model, infeasible", Self.infeasibleBehindAContinuousColumn)
        let relaxation = try await Simplex(.dual).solve(lp.relaxed())
        #expect(relaxation.status == .unbounded && relaxation.primalRay != nil, "\(name): \(relaxation.status)")
        expectUndecided(try await BranchAndBound(nodeLimit: 50).solve(lp), "\(name), primal")
        expectUndecided(
            try await BranchAndBound(engine: Simplex(.dual), nodeLimit: 50, deterministic: true).solve(lp), "\(name), dual")
        expectUndecided(try await BranchAndBound(engine: InteriorPoint(), nodeLimit: 50).solve(lp), "\(name), interior point")
        expectUndecided(
            try await BranchAndBound(branching: .mostFractional, heuristics: .none, nodeLimit: 50).solve(lp), "\(name), plain")
    }

    /// Controls: without integer columns the same relaxation is an LP, and it is `.unbounded`;
    /// with a bound on the ray the integer model has an optimum.
    @Test func withoutIntegerColumnsOrWithABoundTheAnswerIsDecided() async throws {
        let lp = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], integer: [])
        let relaxed = try await BranchAndBound().solve(lp)
        #expect(relaxed.status == .unbounded && relaxed.root.primalRay != nil)

        // min −x − y  s.t.  x − y ≤ 1, x ≤ 4, y ≤ 5: optimum −9 at (4, 5).
        let boxed = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], xu: [4, 5], integer: [0, 1])
        #expect(bruteForce(boxed) == -9)
        let solved = try await BranchAndBound().solve(boxed)
        #expect(solved.status == .optimal && solved.objectiveValue == -9)
    }

    // MARK: - UNB-01.1: the search can stop at its first incumbent

    /// A knapsack of `n` binary columns: maximize Σ vⱼ·xⱼ with Σ wⱼ·xⱼ at most half the
    /// weights. With 20 columns the search as it is finds two incumbents at the root (rounding
    /// 242, diving 263) and proves the second in 44 nodes; without heuristics it finds one
    /// and takes 53 nodes (measured before step 1).
    static func knapsack(columns n: Int) -> CompiledLP {
        let weights = (0..<n).map { Double(11 + ($0 * 37) % 23) }
        let values = (0..<n).map { weights[$0] + Double(($0 * 17) % 7) }
        return denseMIP(
            c: values, rows: [weights], rl: [-inf], ru: [(weights.reduce(0, +) / 2).rounded(.down)],
            xu: [Double](repeating: 1, count: n), integer: Array(0..<n), sense: .maximize)
    }

    /// Row UNB-01.1: with the package option `stopAtFirstIncumbent` a search ends at its first
    /// incumbent: one incumbent, a point the incumbent rule admits, and the status
    /// `.feasible(stoppedBy: .nodeLimit)`, with one worker and with several. Without the
    /// option the same model has two incumbents and ends `.optimal`.
    @Test func theSearchCanStopAtItsFirstIncumbent() async throws {
        let lp = Self.knapsack(columns: 20)
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        let whole = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(whole.status == .optimal && whole.incumbents == 2, "the control: \(whole.status), \(whole.incumbents)")
        #expect(!BranchAndBound().stopAtFirstIncumbent, "the option is off unless it is set")

        for deterministic in [true, false] {
            var strategy = BranchAndBound(deterministic: deterministic)
            strategy.stopAtFirstIncumbent = true
            let first = try await strategy.solve(lp)
            let label = deterministic ? "one worker" : "several workers"
            #expect(first.incumbents == 1 && first.incumbentHistory.count == 1, "\(label): \(first.incumbents)")
            #expect(first.status == .feasible(stoppedBy: .nodeLimit), "\(label): \(first.status)")
            if let point = first.primal {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: feasibility), "\(label): \(point)")
                #expect(first.objectiveValue == lp.objective(at: point), "\(label)")
            } else {
                Issue.record("\(label): no point")
            }
            #expect(first.objectiveValue == first.incumbentHistory.first?.objective, "\(label)")
        }

        // Without heuristics the first incumbent comes from a node LP of the tree: the search
        // ends there, and not after the nodes that prove an optimum.
        let plain = try await BranchAndBound(heuristics: .none, deterministic: true).solve(lp)
        var stopping = BranchAndBound(heuristics: .none, deterministic: true)
        stopping.stopAtFirstIncumbent = true
        let stopped = try await stopping.solve(lp)
        #expect(plain.status == .optimal && plain.incumbents == 1)
        #expect(stopped.status == .feasible(stoppedBy: .nodeLimit) && stopped.incumbents == 1, "\(stopped.status)")
        #expect(stopped.nodesProcessed < plain.nodesProcessed, "\(stopped.nodesProcessed) of \(plain.nodesProcessed) nodes")
        #expect(stopped.primal.map { IncumbentRule.admits($0, on: lp, feasibility: feasibility) } == true)
    }

    /// The tree's half of row UNB-01.1: with the option the offer of the first incumbent
    /// closes the tree with the reason `.firstIncumbent` and raises the stop flag, and a
    /// later offer, a better one included, is not taken; without it the tree stays open and
    /// takes the better point.
    @Test func theTreeClosesAtItsFirstIncumbent() async {
        func tree(stopping: Bool) -> SearchTree<Int> {
            SearchTree<Int>(
                columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
                memoryBudget: .max, objectiveStep: 0, started: Deadline.now, stopAtFirstIncumbent: stopping)
        }
        let stopping = tree(stopping: true)
        let first = await stopping.offerIncumbent(objective: 5, x: [1], node: 0, source: "test", reportedObjective: 5)
        #expect(first?.count == 1)
        #expect(await stopping.closeReason == .firstIncumbent)
        #expect(stopping.stopFlag.isSet)
        let second = await stopping.offerIncumbent(objective: 1, x: [0], node: 0, source: "test", reportedObjective: 1)
        #expect(second == nil, "a second point is not taken")
        let summary = await stopping.summary()
        #expect(summary.closeReason == .firstIncumbent && summary.incumbent.objective == 5 && summary.incumbent.x == [1])
        #expect(summary.incumbentHistory.count == 1)
        #expect(await stopping.next() == nil, "a closed tree hands out nothing")

        let going = tree(stopping: false)
        _ = await going.offerIncumbent(objective: 5, x: [1], node: 0, source: "test", reportedObjective: 5)
        #expect(await going.closeReason == nil && !going.stopFlag.isSet)
        let better = await going.offerIncumbent(objective: 1, x: [0], node: 0, source: "test", reportedObjective: 1)
        #expect(better != nil)
        #expect(await going.summary().incumbentHistory.count == 2)
    }

    // MARK: - A model whose root relaxation is not unbounded does not change

    static let mixed = denseMIP(
        c: [-3, -2, -4, 1, 0.5], rows: [[2, 3, 1, -1, 0], [1, 1, 2, 0, 1], [3, -1, 1, -1, 1]],
        rl: [-inf, 3.5, -inf], ru: [12.5, 14.5, 9.25], xu: [6, 6, 6, 10, 10], integer: [0, 1, 2])
    static let equality = denseMIP(
        c: [1, 1, 1], rows: [[3, 5, 7], [1, -1, 0]], rl: [31, -inf], ru: [31, 2], xu: [10, 10, 10], integer: [0, 1, 2])
    static let parity = denseMIP(
        c: [1, 2, 3], rows: [[2, 4, 6]], rl: [7], ru: [7], xu: [5, 5, 5], integer: [0, 1, 2])

    static func fingerprint<A: SolutionAnalysis>(_ a: BranchAndBoundAnalysis<A>) -> String {
        "\(a.status)|\(a.primal.map { "\($0)" } ?? "nil")|\(a.nodesProcessed)|\(a.lpIterations)"
    }

    /// The group changes nothing for a model whose root relaxation is not unbounded: status,
    /// point, nodes and LP iterations of four models, with cuts off and on, under
    /// `.boundsOnly` and `.reduce`, in deterministic runs, are the ones measured before step
    /// UNB-01.1 (the two presolve modes gave the same numbers on these models). A
    /// confirmation in every step of the group: green before the step's code and after it.
    @Test func aModelWhoseRelaxationIsNotUnboundedDoesNotChange() async throws {
        let before: [(name: String, lp: CompiledLP, cutsOff: String, cutsOn: String)] = [
            (
                "knapsack of 20", Self.knapsack(columns: 20),
                "optimal|[0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 0.0]|44|148",
                "optimal|[0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.0]|218|622"
            ),
            ("mixed", Self.mixed, "optimal|[1.0, 1.0, 6.0, 0.0, 0.0]|3|22", "optimal|[1.0, 1.0, 6.0, 0.0, 0.0]|2|17"),
            ("equality", Self.equality, "optimal|[0.0, 2.0, 3.0]|3|9", "optimal|[1.0, 0.0, 4.0]|1|3"),
            ("parity", Self.parity, "infeasible|nil|5|12", "infeasible|nil|2|5"),
        ]
        for (name, lp, cutsOff, cutsOn) in before {
            for (cuts, expected) in [(Cuts.none, cutsOff), (Cuts.default, cutsOn)] {
                for presolve in [MILPPresolve.boundsOnly, .reduce] {
                    // (PRE-23.5: integer rows, rule M3, joined the default rules after the numbers
                    // were measured and decides `parity` at the root; the search keeps the rules
                    // the numbers were measured with.)
                    let answer = try await BranchAndBound(
                        cuts: cuts, presolve: presolve, deterministic: true,
                        presolveRules: Presolve.Options.Rules.all.subtracting(.integerRows)
                    ).solve(lp)
                    #expect(
                        Self.fingerprint(answer) == expected,
                        "\(name), cuts \(cuts == .none ? "off" : "on"), \(presolve): \(Self.fingerprint(answer))")
                }
            }
        }
    }

    // MARK: - UNB-01.2: the feasibility search

    /// The group's first model: x, y binary, z ≥ 0 integer and in no row, minimize −z, with
    /// the row x + y = 1. The relaxation is unbounded along z and (1, 0, 0) is a point.
    static let unbounded = denseMIP(
        c: [0, 0, -1], rows: [[1, 1, 0]], rl: [1], ru: [1], xu: [1, 1, inf], integer: [0, 1, 2])
    /// The group's second model: the row is 2x + 2y = 1, which no integer point satisfies.
    /// The root presolve of the default search finds that by itself (bound tightening,
    /// measured before step 1); with `presolveRules: []` the tree has to.
    static let noIntegerPoint = denseMIP(
        c: [0, 0, -1], rows: [[2, 2, 0]], rl: [1], ru: [1], xu: [1, 1, inf], integer: [0, 1, 2])

    /// `knapsack(columns:)` with one more column: an integer column without bounds and in no
    /// row, along which the objective improves forever. With `equality` the row is a subset
    /// sum (Σ wⱼ·xⱼ = half the weights), which has a solution for 30 columns and whose root LP
    /// is not integral.
    static func knapsackWithAFreeColumn(columns n: Int, equality: Bool = false) -> CompiledLP {
        let weights = (0..<n).map { Double(11 + ($0 * 37) % 23) }
        let values = (0..<n).map { weights[$0] + Double(($0 * 17) % 7) }
        let capacity = (weights.reduce(0, +) / 2).rounded(.down)
        return denseMIP(
            c: values + [1], rows: [weights + [0]], rl: [equality ? capacity : -inf], ru: [capacity],
            xl: [Double](repeating: 0, count: n) + [-inf], xu: [Double](repeating: 1, count: n) + [inf],
            integer: Array(0...n), sense: .maximize)
    }

    static func zeroCost(_ lp: CompiledLP) -> CompiledLP { lp.withObjective([Double](repeating: 0, count: lp.n)) }

    /// Row UNB-01.2: `.feasible` with a point the incumbent rule admits on the first model,
    /// `.infeasible` on the second: with each node engine, under `.reduce`, with cuts, and
    /// with no presolve rule, where the tree and not the presolve decides the second model.
    /// The larger models have a point too.
    @Test func theFeasibilitySearchDecidesSmallModels() async throws {
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        func aPoint(_ result: (FeasibilityOutcome, [Double]?), of lp: CompiledLP, _ label: String) {
            #expect(result.0 == .feasible, "\(label): \(result.0)")
            if let point = result.1 {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: feasibility), "\(label): \(point)")
            } else {
                Issue.record("\(label): no point")
            }
        }
        func noPoint(_ result: (FeasibilityOutcome, [Double]?), _ label: String) {
            #expect(result.0 == .infeasible && result.1 == nil, "\(label): \(result.0), \(String(describing: result.1))")
        }
        let context = SolveContext()
        let first = Self.unbounded
        aPoint(try await BranchAndBound().feasibilitySearch(first, context: context), of: first, "primal")
        aPoint(
            try await BranchAndBound(engine: Simplex(.dual), deterministic: true).feasibilitySearch(first, context: context),
            of: first, "dual")
        aPoint(try await BranchAndBound(engine: InteriorPoint()).feasibilitySearch(first, context: context), of: first, "interior point")
        aPoint(try await BranchAndBound(presolve: .reduce).feasibilitySearch(first, context: context), of: first, "reduce")
        aPoint(try await BranchAndBound(cuts: .default).feasibilitySearch(first, context: context), of: first, "cuts")
        aPoint(try await BranchAndBound(presolveRules: []).feasibilitySearch(first, context: context), of: first, "no presolve rule")

        let second = Self.noIntegerPoint
        noPoint(try await BranchAndBound().feasibilitySearch(second, context: context), "primal")
        noPoint(
            try await BranchAndBound(engine: Simplex(.dual), deterministic: true).feasibilitySearch(second, context: context), "dual")
        noPoint(try await BranchAndBound(engine: InteriorPoint()).feasibilitySearch(second, context: context), "interior point")
        noPoint(try await BranchAndBound(presolve: .reduce).feasibilitySearch(second, context: context), "reduce")
        noPoint(try await BranchAndBound(cuts: .default).feasibilitySearch(second, context: context), "cuts")
        noPoint(try await BranchAndBound(presolveRules: []).feasibilitySearch(second, context: context), "no presolve rule")

        var guarded = SolveContext()
        guarded.timeLimit = 60
        for (name, lp) in [
            ("knapsack", Self.knapsackWithAFreeColumn(columns: 30)),
            ("subset sum", Self.knapsackWithAFreeColumn(columns: 30, equality: true)),
        ] {
            aPoint(try await BranchAndBound(deterministic: true).feasibilitySearch(lp, context: guarded), of: lp, name)
        }
    }

    /// The search is this strategy with the package option of step 1 set. On an engine whose
    /// results carry no checked bound a search proves nothing and, left to itself, goes on
    /// after its first incumbent to its node limit; the feasibility search hands its engine
    /// as many LPs as the search with the option set by hand, and fewer than the search
    /// without it. (With checked bounds a zero cost closes the gap at the first incumbent,
    /// and the option cannot be seen.)
    @Test func theFeasibilitySearchStopsAtItsFirstIncumbent() async throws {
        let lp = Self.knapsackWithAFreeColumn(columns: 30, equality: true)
        let zero = Self.zeroCost(lp)
        func strategy(_ engine: CountedSimplex) -> BranchAndBound<CountedSimplex> {
            // No probes: the probe an engine inherits hands a child the objective its LP claims
            // as a bound, and a zero cost would close the gap with it.
            BranchAndBound(engine: engine, branching: .mostFractional, nodeLimit: 200, deterministic: true)
        }
        let (byHand, leftToItself, searched) = (
            CountedSimplex(checkedBounds: false), CountedSimplex(checkedBounds: false), CountedSimplex(checkedBounds: false))
        var stopping = strategy(byHand)
        stopping.stopAtFirstIncumbent = true
        let first = try await stopping.solve(zero)
        let whole = try await strategy(leftToItself).solve(zero)
        #expect(first.incumbents == 1 && first.status == .feasible(stoppedBy: .nodeLimit), "\(first.status)")
        #expect(whole.nodesProcessed == 200 && first.nodesProcessed < 200, "\(whole.nodesProcessed), \(first.nodesProcessed)")

        let (outcome, point) = try await strategy(searched).feasibilitySearch(lp, context: SolveContext())
        #expect(outcome == .feasible && point != nil && point == first.primal, "\(outcome)")
        let counts = (await byHand.count.solves, await leftToItself.count.solves, await searched.count.solves)
        #expect(counts.2 == counts.0 && counts.2 < counts.1 && counts.2 > 0, "\(counts)")
    }

    /// The search is silenced: a listener of the caller's context sees none of its events,
    /// where the same search run as a solve of its own reports to it.
    @Test func theFeasibilitySearchIsSilent() async throws {
        let lp = Self.knapsackWithAFreeColumn(columns: 30, equality: true)
        let (tap, control) = (EventTap(), EventTap())
        var context = SolveContext()
        context.progress = tap.callback
        let (outcome, _) = try await BranchAndBound(deterministic: true).feasibilitySearch(lp, context: context)
        let events = await tap.finish()
        #expect(outcome == .feasible, "\(outcome)")
        #expect(events.isEmpty, "\(events.count) events")

        context.progress = control.callback
        _ = try await BranchAndBound(deterministic: true).solve(Self.zeroCost(lp), context: context)
        #expect(await control.finish().count >= 2, "the control: a solve reports its start and its end")
    }

    /// `.undecided` is every end that is neither a point nor a proof: the strategy's node
    /// limit, the context's time limit (it counts from the call: a caller hands in what is
    /// left of its own), the cancellation of the caller's task. The control: the same search
    /// without the limit finds a point.
    @Test func aLimitLeavesTheFeasibilitySearchUndecided() async throws {
        let lp = Self.knapsackWithAFreeColumn(columns: 30, equality: true)
        let free = try await BranchAndBound(heuristics: .none, deterministic: true).feasibilitySearch(lp, context: SolveContext())
        #expect(free.0 == .feasible && free.1 != nil, "the control: \(free.0)")

        let atOneNode = try await BranchAndBound(heuristics: .none, nodeLimit: 1, deterministic: true)
            .feasibilitySearch(lp, context: SolveContext())
        #expect(atOneNode.0 == .undecided && atOneNode.1 == nil, "a node limit of 1: \(atOneNode.0)")

        var noTime = SolveContext()
        noTime.timeLimit = 0
        let late = try await BranchAndBound(heuristics: .none, deterministic: true).feasibilitySearch(lp, context: noTime)
        #expect(late.0 == .undecided && late.1 == nil, "a time limit of 0: \(late.0)")

        let cancelled = try await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await BranchAndBound(heuristics: .none, deterministic: true).feasibilitySearch(lp, context: SolveContext())
        }.value
        #expect(cancelled.0 == .undecided && cancelled.1 == nil, "a cancelled task: \(cancelled.0)")
    }

    /// The feasibility search does not come back to itself. Its problem has every cost zero,
    /// and a zero cost falls along no direction: the relaxation of that problem is not
    /// unbounded, and the ray of the problem as given, which passes `rayCheck` there, passes
    /// it on the zero-cost problem at no tolerance (the objective test asks for cᵀr below
    /// zero). The search on the zero-cost problem ends its root LP with a point or without
    /// one. A confirmation: nothing of the group makes this so.
    @Test func theFeasibilitySearchsOwnRelaxationIsNeverUnbounded() async throws {
        let models: [(String, CompiledLP)] = [
            ("first", Self.unbounded), ("second", Self.noIntegerPoint), ("knapsack", Self.knapsackWithAFreeColumn(columns: 30)),
            ("integer, unbounded", Self.integerUnbounded), ("continuous column", Self.continuousUnbounded),
            ("integer, infeasible", Self.integerInfeasible),
        ]
        for (name, lp) in models {
            let zero = Self.zeroCost(lp)
            #expect(zero.c.allSatisfy { $0 == 0 } && zero.c0 == 0, "\(name)")
            let given = try await Simplex(.dual).solve(lp.relaxed())
            #expect(given.status == .unbounded, "\(name): \(given.status)")
            if let ray = given.primalRay {
                #expect(lp.rayCheck(ray) == nil && lp.rayCheck(ray, tolerance: 0) == nil, "\(name): the ray of the problem as given")
                #expect(zero.rayCheck(ray) != nil && zero.rayCheck(ray, tolerance: 0) != nil, "\(name): the ray on the zero-cost problem")
                #expect(zero.rayCheck(ray, tolerance: 1) != nil, "\(name): at a tolerance of 1")
            } else {
                Issue.record("\(name): no ray")
            }
            let relaxation = try await Simplex(.dual).solve(zero.relaxed())
            #expect(relaxation.status == .optimal && relaxation.primalRay == nil, "\(name): \(relaxation.status)")
            let search = try await BranchAndBound(nodeLimit: 3, deterministic: true).solve(zero)
            #expect(search.status != .unbounded && search.status != .infeasibleOrUnbounded, "\(name): \(search.status)")
            #expect(search.root.status != .unbounded && search.root.primalRay == nil, "\(name): root \(search.root.status)")
        }
    }

    // MARK: - UNB-01.3: behind a ray that passes, the search for a point decides

    /// min −x − y with −1 ≤ x − y ≤ 1 and x, y ≥ 0 integer: unbounded along (1, 1), and no
    /// single column improves forever, so the presolve of `.reduce` records none.
    static let band = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-1], ru: [1], integer: [0, 1])
    /// `parity` (2x + 4y + 6w = 7 on [0, 5]³, which the root presolve does not decide) with
    /// one more integer column, in no row, that improves forever.
    static let parityWithAFreeColumn = denseMIP(
        c: [1, 2, 3, -1], rows: [[2, 4, 6, 0]], rl: [7], ru: [7], xu: [5, 5, 5, inf], integer: [0, 1, 2, 3])

    static let todaysWarning = "the LP relaxation is unbounded"
    static func saysNotSearched(_ warnings: [String], _ reason: String) -> Bool {
        warnings.contains { $0.contains(reason) && $0.contains("was not searched for a feasible point") }
    }

    /// Row UNB-01.3 on the first model: with each node engine, with cuts and without a
    /// presolve rule the answer is `.unbounded`; so it is on the larger models and on the two
    /// unbounded models of the older test.
    @Test func anUnboundedIntegerModelIsAnsweredUnbounded() async throws {
        let lp = Self.unbounded
        let answers: [(String, SolveStatus)] = [
            ("primal", try await BranchAndBound().solve(lp).status),
            ("dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp).status),
            ("interior point", try await BranchAndBound(engine: InteriorPoint()).solve(lp).status),
            ("plain", try await BranchAndBound(branching: .mostFractional, heuristics: .none).solve(lp).status),
            ("cuts", try await BranchAndBound(cuts: .default).solve(lp).status),
            ("no presolve rule", try await BranchAndBound(presolveRules: []).solve(lp).status),
        ]
        for (name, status) in answers { #expect(status == .unbounded, "\(name): \(status)") }

        var guarded = SolveContext()
        guarded.timeLimit = 60
        for (name, model) in [
            ("knapsack", Self.knapsackWithAFreeColumn(columns: 30)),
            ("subset sum", Self.knapsackWithAFreeColumn(columns: 30, equality: true)),
            ("integer, unbounded", Self.integerUnbounded), ("continuous column", Self.continuousUnbounded),
            ("band", Self.band),
        ] {
            let status = try await BranchAndBound(deterministic: true).solve(model, context: guarded).status
            #expect(status == .unbounded, "\(name): \(status)")
        }
    }

    /// Row UNB-01.3 on the second model. The default search answers `.infeasible` by its root
    /// presolve, as before the group (a confirmation). Where the presolve does not decide
    /// (the second model without presolve rules, and `parityWithAFreeColumn` with them) the
    /// root LP is unbounded and the feasibility search decides: `.infeasible`, no point, and
    /// one warning that says where the answer comes from.
    @Test func anUnboundedRelaxationWithoutIntegerPointsIsInfeasible() async throws {
        let byPresolve = try await BranchAndBound().solve(Self.noIntegerPoint)
        #expect(byPresolve.status == .infeasible, "\(byPresolve.status)")
        #expect(byPresolve.warnings.contains { $0.hasPrefix("bound tightening found the model infeasible") }, "\(byPresolve.warnings)")

        let lp = Self.noIntegerPoint
        // Since PRE-23.5 the root presolve decides `parityWithAFreeColumn` too (M3: the left
        // side is even, 7 is odd); the model the presolve leaves to the search is the same
        // behind a continuous column.
        #expect(try await BranchAndBound().solve(Self.parityWithAFreeColumn).status == .infeasible)
        let later = Self.parityBehindAContinuousColumn
        let answers: [(String, SolveRecord, SolveStatus?)] = [
            ("primal", try await BranchAndBound(presolveRules: []).solve(lp).base, nil),
            ("dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true, presolveRules: []).solve(lp).base, nil),
            ("interior point", try await BranchAndBound(engine: InteriorPoint(), presolveRules: []).solve(lp).base, nil),
            ("parity, primal", try await BranchAndBound().solve(later).base, try await BranchAndBound().solve(later).root.status),
            ("parity, dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(later).base, nil),
        ]
        for (name, answer, root) in answers {
            #expect(answer.status == .infeasible, "\(name): \(answer.status)")
            #expect(answer.primal == nil && answer.objectiveValue == nil && answer.bound == nil, "\(name)")
            #expect(
                answer.warnings.count == 1 && answer.warnings[0].contains("no feasible point"), "\(name): \(answer.warnings)")
            if let root { #expect(root == .unbounded, "\(name): the root is \(root)") }
        }
    }

    /// Without a ray that passes `rayCheck` on the problem as given the answer is the one
    /// from before the group, `.infeasibleOrUnbounded` with its warning, and a second warning
    /// says why; the model is not searched (the engine is handed the root LP and no other).
    /// Three ways to have no such ray: the root LP is the reduced problem's (`.reduce`), the
    /// root analysis holds no ray, the root analysis holds a vector that is no ray. The
    /// control: the same engine with its ray as it is answers `.unbounded` after more LPs.
    @Test func withoutARayThatPassesTheAnswerIsTheOldOne() async throws {
        func old(_ answer: SolveRecord, _ reason: String, _ label: String) {
            #expect(answer.status == .infeasibleOrUnbounded, "\(label): \(answer.status)")
            #expect(answer.primal == nil && answer.objectiveValue == nil && answer.bound == nil, "\(label)")
            #expect(answer.warnings.contains(Self.todaysWarning), "\(label): \(answer.warnings)")
            #expect(Self.saysNotSearched(answer.warnings, reason), "\(label): \(answer.warnings)")
        }
        // The reduced problem keeps both columns and no record of a column: its root LP is unbounded.
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(Self.band, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.unboundedColumn == nil && pre.reduced.hasIntegerColumns, "the premise: \(String(describing: pre.unboundedColumn))")
        old(try await BranchAndBound(presolve: .reduce).solve(Self.band).base, "presolve: .reduce", "reduce, primal")
        old(
            try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(Self.band).base,
            "presolve: .reduce", "reduce, dual")

        let (silent, wrong, whole) = (
            CountedSimplex(rootRay: .none), CountedSimplex(rootRay: .replaced([0, 1, 0])), CountedSimplex())
        old(try await BranchAndBound(engine: silent, deterministic: true).solve(Self.unbounded).base, "no ray", "no ray")
        old(
            try await BranchAndBound(engine: wrong, deterministic: true).solve(Self.unbounded).base,
            "does not pass the check on the problem as given", "a vector that is no ray")
        let control = try await BranchAndBound(engine: whole, deterministic: true).solve(Self.unbounded)
        #expect(control.status == .unbounded, "the control: \(control.status)")
        let counts = (await silent.count.solves, await wrong.count.solves, await whole.count.solves)
        #expect(counts.0 == 1 && counts.1 == 1 && counts.2 > 1, "LPs: \(counts)")
    }

    /// A limit of the caller that ends the search for a point leaves the old answer and its
    /// warning, and nothing else (§9.5's table, third line). The model is the older test's
    /// third, on which no search ends. The node limit is the strategy's and the search for a
    /// point runs under it (the engine is handed more LPs than the root); the time limit is
    /// the context's and the search for a point uses what is left of it.
    @Test func aLimitOfTheCallerLeavesTheOldAnswer() async throws {
        // (Since PRE-23.5 the root presolve decides `integerInfeasible`, rule M3; the same
        // model behind a continuous column is the one on which no search ends.)
        let lp = Self.infeasibleBehindAContinuousColumn
        let engine = CountedSimplex()
        let atNodes = try await BranchAndBound(engine: engine, nodeLimit: 30, deterministic: true).solve(lp)
        #expect(atNodes.status == .infeasibleOrUnbounded && atNodes.primal == nil, "node limit: \(atNodes.status)")
        #expect(atNodes.warnings == [Self.todaysWarning], "node limit: \(atNodes.warnings)")
        #expect(await engine.count.solves > 1, "node limit: the model was searched")

        // (Read again with the repair of the search for a point, §13.17 item 105: until then the time limit was
        // asked on `lp` too, `BranchAndBound().solve(lp, context: context)`, on which no search ended. That search
        // now ends by its own limit of 1,040 nodes, after 0.2 to 0.3 s and with a second warning, sooner than the
        // 0.5 s here. The limit is asked on a tree that ends after far more nodes than that.)
        var context = SolveContext()
        context.timeLimit = 0.5
        let started = Deadline.now
        let atTime = try await BranchAndBound().solve(PointSearchTests.long, context: context)
        let seconds = secondsSince(started)
        #expect(atTime.status == .infeasibleOrUnbounded && atTime.primal == nil, "time limit: \(atTime.status)")
        #expect(atTime.warnings == [Self.todaysWarning], "time limit: \(atTime.warnings)")
        #expect(seconds >= 0.4 && seconds < 10, "time limit of 0.5 s: \(seconds) s")
    }

    // MARK: - UNB-01.4: what the answer `.unbounded` carries

    /// Row UNB-01.4: the answer `.unbounded` of a model with integer columns carries the
    /// point of the search for a point, which the incumbent rule admits on the problem as
    /// given, no objective, no bound and no gap; one history entry with the source
    /// "feasibility", at the root, with the model's objective at the point; the ray in the
    /// root analysis, which passes `rayCheck` on the problem as given; and one warning that
    /// says what proves the answer. The counts are those of an answer given before the tree.
    @Test func theUnboundedAnswerCarriesAPointAndARay() async throws {
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        func carries<A: SolutionAnalysis>(
            _ answer: BranchAndBoundAnalysis<A>, ray: [Double]?, of lp: CompiledLP, _ label: String
        ) {
            #expect(answer.status == .unbounded, "\(label): \(answer.status)")
            if let point = answer.primal {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: feasibility), "\(label): \(point)")
                #expect(answer.incumbentHistory.first?.objective == lp.objective(at: point), "\(label)")
            } else {
                Issue.record("\(label): no point")
            }
            #expect(answer.violation != nil, "\(label): the point's violation is measured")
            #expect(answer.objectiveValue == nil && answer.bound == nil && answer.gap == nil, "\(label)")
            #expect(answer.incumbents == 1 && answer.incumbentHistory.count == 1, "\(label): \(answer.incumbents)")
            #expect(
                answer.incumbentHistory.first?.source == "feasibility" && answer.incumbentHistory.first?.node == 0,
                "\(label): \(answer.incumbentHistory)")
            if let ray {
                #expect(lp.rayCheck(ray) == nil, "\(label): excess \(String(describing: lp.rayCheck(ray)))")
            } else {
                Issue.record("\(label): no ray in the root analysis")
            }
            #expect(
                answer.warnings.count == 1 && answer.warnings.contains {
                    $0.contains("a feasible point") && $0.contains("an improving ray") && $0.contains("prove")
                }, "\(label): \(answer.warnings)")
            #expect(answer.nodesProcessed == 0 && answer.nodesOpen == 0 && answer.lpIterations == 0, "\(label)")
        }
        let lp = Self.unbounded
        let primal = try await BranchAndBound().solve(lp)
        carries(primal, ray: primal.root.primalRay, of: lp, "primal")
        #expect(primal.root.status == .unbounded)
        let dual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
        carries(dual, ray: dual.root.primalRay, of: lp, "dual")
        let interior = try await BranchAndBound(engine: InteriorPoint()).solve(lp)
        carries(interior, ray: interior.root.crossover?.primalRay, of: lp, "interior point")

        var guarded = SolveContext()
        guarded.timeLimit = 60
        for (name, model) in [
            ("knapsack, maximized", Self.knapsackWithAFreeColumn(columns: 30)),
            ("subset sum, maximized", Self.knapsackWithAFreeColumn(columns: 30, equality: true)),
            ("integer, unbounded", Self.integerUnbounded), ("continuous column", Self.continuousUnbounded),
            ("band", Self.band),
        ] {
            let answer = try await BranchAndBound(deterministic: true).solve(model, context: guarded)
            carries(answer, ray: answer.root.primalRay, of: model, name)
        }
    }

    /// The events of the answer `.unbounded` are the outer search's: `.started` once and
    /// first, one `.newIncumbent` for the point (source "feasibility", node 0, the model's
    /// objective at the point), `.finished` once and last with the status; of the search for
    /// a point, which has nodes and incumbents of its own on this model, nothing.
    @Test func theUnboundedAnswersEventsAreTheOuterSearchs() async throws {
        let lp = Self.knapsackWithAFreeColumn(columns: 30, equality: true)
        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: context)
        let events = await tap.finish()
        #expect(answer.status == .unbounded, "\(answer.status)")
        var (started, finished, incumbents, others) = (0, 0, [(Double, Int, String)](), 0)
        for event in events {
            switch event {
            case .started: started += 1
            case .finished(let status, _):
                finished += 1
                #expect(status == .unbounded, "\(status)")
            case .newIncumbent(let objective, let node, let source): incumbents.append((objective, node, source))
            default: others += 1
            }
        }
        #expect(started == 1 && finished == 1 && others == 0, "\(started), \(finished), \(others) of \(events.count)")
        #expect(events.first.map { if case .started = $0 { true } else { false } } == true)
        #expect(events.last?.isFinished == true)
        #expect(incumbents.count == 1 && incumbents.first?.1 == 0 && incumbents.first?.2 == "feasibility", "\(incumbents)")
        #expect(incumbents.first?.0 == answer.primal.map { lp.objective(at: $0) }, "\(incumbents)")
    }

    /// A measurement, kept as a test: the row checks the ray with `rayCheck` at its default
    /// tolerance, and the proof takes an exact ray (`u5a_tolerance_proves_nothing`). On the
    /// models of this suite the two readings agree: every root ray, of the primal and of the
    /// dual simplex, passes at the default tolerance and at tolerance 0. A confirmation:
    /// nothing of the group makes this so.
    @Test func theExactRayTestAgreesOnTheSuitesModels() async throws {
        let models: [(String, CompiledLP)] = [
            ("first", Self.unbounded), ("second", Self.noIntegerPoint),
            ("knapsack", Self.knapsackWithAFreeColumn(columns: 30)),
            ("subset sum", Self.knapsackWithAFreeColumn(columns: 30, equality: true)),
            ("integer, unbounded", Self.integerUnbounded), ("continuous column", Self.continuousUnbounded),
            ("integer, infeasible", Self.integerInfeasible), ("band", Self.band),
            ("parity", Self.parityWithAFreeColumn),
        ]
        var (rays, differ) = (0, 0)
        for (name, lp) in models {
            let roots = [
                try await BranchAndBound(nodeLimit: 1, deterministic: true).solve(lp).root,
                try await BranchAndBound(engine: Simplex(.dual), nodeLimit: 1, deterministic: true).solve(lp).root,
            ]
            for root in roots {
                guard let ray = root.primalRay else {
                    Issue.record("\(name): no ray")
                    continue
                }
                rays += 1
                let (within, exact) = (lp.rayCheck(ray) == nil, lp.rayCheck(ray, tolerance: 0) == nil)
                if within != exact { differ += 1 }
                #expect(within && exact, "\(name): \(ray)")
            }
        }
        #expect(rays == 18 && differ == 0, "\(differ) of \(rays) rays")
    }

    // MARK: - UNB-01.5: the limit case, by the package test seam

    /// Row UNB-01.5: with `feasibilityOutcomeOverride` at `.undecided` the first model, which
    /// the search otherwise answers `.unbounded`, gets the answer from before the group:
    /// `.infeasibleOrUnbounded`, the old warning and no other, no point, the root's ray in
    /// the root analysis; a recording listener sees `.finished` once, last, with that status,
    /// and no incumbent. The override stands in for the search for a point: the engine is
    /// handed the root LP and no other. The other two values: `.infeasible` is answered
    /// `.infeasible`; `.feasible` comes without a point, and without a point nothing is
    /// called unbounded.
    @Test func aLimitLeavesTheOldAnswer() async throws {
        let lp = Self.unbounded
        #expect(BranchAndBound().feasibilityOutcomeOverride == nil, "the seam is off unless it is set")
        #expect(try await BranchAndBound(deterministic: true).solve(lp).status == .unbounded, "the control")

        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        var strategy = BranchAndBound(deterministic: true)
        strategy.feasibilityOutcomeOverride = .undecided
        let answer = try await strategy.solve(lp, context: context)
        let events = await tap.finish()
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(answer.warnings == [Self.todaysWarning], "\(answer.warnings)")
        #expect(answer.primal == nil && answer.objectiveValue == nil && answer.bound == nil && answer.gap == nil)
        #expect(answer.incumbents == 0 && answer.incumbentHistory.isEmpty && answer.nodesProcessed == 0)
        #expect(answer.root.status == .unbounded && answer.root.primalRay.map { lp.rayCheck($0) == nil } == true)
        #expect(events.filter(\.isFinished).count == 1 && events.last?.isFinished == true, "\(events.count) events")
        if case .finished(let status, _)? = events.last {
            #expect(status == .infeasibleOrUnbounded, "\(status)")
        } else {
            Issue.record("the last event is not .finished")
        }
        #expect(!events.contains { if case .newIncumbent = $0 { true } else { false } })

        let engine = CountedSimplex()
        var counted = BranchAndBound(engine: engine, deterministic: true)
        counted.feasibilityOutcomeOverride = .undecided
        #expect(try await counted.solve(lp).status == .infeasibleOrUnbounded)
        #expect(await engine.count.solves == 1, "the search for a point is not run")

        var without = BranchAndBound(deterministic: true)
        without.feasibilityOutcomeOverride = .infeasible
        let none = try await without.solve(lp)
        #expect(none.status == .infeasible && none.primal == nil, "\(none.status)")
        #expect(none.warnings.count == 1 && none.warnings[0].contains("no feasible point"), "\(none.warnings)")

        var pointless = BranchAndBound(deterministic: true)
        pointless.feasibilityOutcomeOverride = .feasible
        let claimed = try await pointless.solve(lp)
        #expect(claimed.status == .infeasibleOrUnbounded && claimed.primal == nil, "\(claimed.status)")
        #expect(claimed.warnings == [Self.todaysWarning], "\(claimed.warnings)")
    }
}
