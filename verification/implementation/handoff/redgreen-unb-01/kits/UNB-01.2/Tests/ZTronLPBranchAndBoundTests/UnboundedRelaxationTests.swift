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

    var inner = Simplex(.primal)
    var checkedBounds = true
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
        inner.rootAnalysis(result, worker: worker)
    }
}

/// What `SolveStatus.infeasibleOrUnbounded` documents for branch and bound: a model with
/// integer columns whose LP relaxation is unbounded is answered `.infeasibleOrUnbounded`,
/// whether the integer model is in fact unbounded or infeasible. The search does not decide.
@Suite struct UnboundedRelaxationTests {
    /// min −x − y  s.t.  x − y ≤ 1, x, y ≥ 0 integer: unbounded along x = y = k.
    static let integerUnbounded = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1], integer: [0, 1])
    /// max y  s.t.  y − 2x ≥ 0, x ∈ {0, …, 3}, y ≥ 0 continuous: unbounded in the continuous column.
    static let continuousUnbounded = denseMIP(
        c: [0, 1], rows: [[-2, 1]], rl: [0], ru: [inf], xu: [3, inf], integer: [0], sense: .maximize)
    /// min −x  s.t.  2x − 2y = 1, x, y ≥ 0 integer: the relaxation is unbounded, but no integer
    /// point satisfies the row (its left side is even), so the model is infeasible.
    static let integerInfeasible = denseMIP(c: [-1, 0], rows: [[2, -2]], rl: [1], ru: [1], integer: [0, 1])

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

    @Test func anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded() async throws {
        for (name, lp) in Self.models {
            // The premise: the relaxation is unbounded, with a ray to show for it.
            let relaxation = try await Simplex(.dual).solve(lp.relaxed())
            #expect(relaxation.status == .unbounded && relaxation.primalRay != nil, "\(name): \(relaxation.status)")

            expectUndecided(try await BranchAndBound().solve(lp), "\(name), primal")
            expectUndecided(try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp), "\(name), dual")
            expectUndecided(try await BranchAndBound(engine: InteriorPoint()).solve(lp), "\(name), interior point")
            expectUndecided(
                try await BranchAndBound(branching: .mostFractional, heuristics: .none).solve(lp), "\(name), plain")
        }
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
                    let answer = try await BranchAndBound(cuts: cuts, presolve: presolve, deterministic: true).solve(lp)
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
}
