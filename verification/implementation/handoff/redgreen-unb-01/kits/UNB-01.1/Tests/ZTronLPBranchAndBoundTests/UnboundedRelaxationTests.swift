import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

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
}
