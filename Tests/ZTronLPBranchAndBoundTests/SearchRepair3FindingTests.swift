import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// Met in the third repair pass of the search (2026-12-23): each test was red when it was written.
// `SearchRepair3Tests` holds the repairs.

@Suite struct SearchRepair3FindingTests {
    /// Critical, in the default: a pure LP is answered `.optimal` with a value that is not its
    /// optimum, and nothing says so. The LP is the relaxation of the model of three rows
    /// (`DoubletonRepairFindingSearchTests.model`), where the search with its integer column
    /// ended without a proof for the same reason: the root is one run on the engine's scaled
    /// copy, whose tolerance takes the reduced costs −1 and −0.3 for zero, and it stops at
    /// x3 = x4 = 0 with the value 0. The checked bound of its own multipliers, −4.19, shows that
    /// nothing is proven, and the answer of a pure LP does not look at it. The engine's own solve
    /// repairs the same run and gives −2.4714285714, and so does HiGHS 1.16.1.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func thePureLPOfThreeRowsIsAnsweredWithItsOptimum(_ method: Simplex.Method) async throws {
        let lp = DoubletonRepairFindingSearchTests.model().relaxed()
        let alone = try await Simplex(method).solve(lp)
        try #require(alone.status == .optimal && abs((alone.objectiveValue ?? .nan) + 2.471428571) < 1e-6)
        let answer = try await BranchAndBound(engine: Simplex(method)).solve(lp)
        #expect(
            answer.status == .optimal && abs((answer.objectiveValue ?? .nan) + 2.471428571) < 1e-6,
            "\(method): \(answer.status) \(answer.objectiveValue ?? .nan), bound \(answer.bound ?? .nan)")
    }

    /// Medium, older, beside a node that is dropped because its LP claims to be unbounded
    /// (`SearchRepairFindingTests.aNodeDroppedAsUnboundedLeavesTheAnswerUnproven`): where every such
    /// node is dropped and the search has no point, the answer is `.infeasible`, for a model that
    /// has one, x0 = 1. The dropped node's points were not searched. A leaf left unresolved gives a
    /// failure there. Seen with a scripted engine only: a real one has to verify a false ray first.
    @Test func aSearchThatDroppedItsNodesIsNotInfeasible() async throws {
        let lp = denseMIP(c: [1, 1.5], rows: [[1, 1]], rl: [0.5], ru: [.infinity], xu: [1, 5], integer: [0])
        let engine = ClaimingEngine()
        let answer = try await BranchAndBound(
            engine: engine, branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []
        ).solve(lp, context: SolveContext())
        try #require(answer.warnings.contains { $0.contains("the node was dropped") }, "the premise: \(answer.warnings)")
        #expect(answer.status != .infeasible, "\(answer.status), bound \(answer.bound ?? .nan)")
    }

    /// The root of that model is worth ½ at (½, 0); every node claims to be unbounded.
    private struct ClaimingEngine: NodeLPStrategy {
        typealias State = Int
        struct Worker {}
        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { SolveRecord(status: .unbounded) }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }
        func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
            NodeLPResult(
                outcome: .optimal(objective: 0.5, x: [0.5, 0], reducedCosts: [0, 0.5, 1]), state: 0, iterations: 1, dualBound: 0.5)
        }
        func solveNode(
            _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> NodeLPResult<Int> { NodeLPResult(outcome: .unbounded, state: 0, iterations: 1) }
        func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord { SolveRecord(status: .optimal) }
    }

    /// Medium, in the default of both simplex methods, not repaired here: `Simplex()` answers this
    /// LP of two rows `.optimal` at 0.0605 without a warning, and its optimum is 0, at
    /// (0, 188563.0000573059, 207.9687325859576) (in fractions, and HiGHS 1.16.1 without its presolve;
    /// with it HiGHS stops at 0.0605 as well and answers "unknown"). The cause is rule P5 of the
    /// presolve alone, `.slackColumns`: x2 is the slack of the first row, which takes over the
    /// bounds of x2 times 100, rounded near 20,797 to 4e-12; divided by 1e-6 that is the least value of
    /// x1, off by 6e-7, and x0 is 1e5 times as far off. With `presolve: false` the answer is right.
    /// The optimum hangs on the last places of the data: one unit in the last place of the lower bound
    /// of x2 moves it by 0.28, one of the first row's side by 0.36. The answer is thus the optimum of
    /// data that near, and wrong for the data as given.
    /// The rows are those of a chain of the review of MPR-03.6 (seed 82) at one node of its search.
    /// A search takes no bound from such an answer: that of a whole solve is the checked one.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theDefaultSolveKeepsTheOptimumBehindTwoSlackColumns(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 1, 1.0000000000000004e-06), (0, 2, -100), (1, 0, 1), (1, 1, -100_000),
        ]
        let sides = [-20796.684695595704, -18_856_300_005.73059]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, entries), c: [1, 0, 0],
            xl: [0, 188563.0000573059, 207.9687325859576], xu: [174_140_427.2569092, 190304.404329875, 207.9687674140427],
            rl: sides, ru: sides)
        let plain = try await Simplex(method, presolve: false).solve(lp)
        try #require(plain.status == .optimal && abs(plain.objectiveValue ?? .nan) < 1e-6)
        let answer = try await Simplex(method).solve(lp)
        #expect(
            answer.status == .optimal && abs(answer.objectiveValue ?? .nan) < 1e-6,
            "\(method): \(answer.status) \(answer.objectiveValue ?? .nan)")
    }
}
