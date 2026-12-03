import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// One branch-and-bound result with the node engine's type erased, so that one check can run
/// over several engines.
struct SearchOutcome {
    let name: String
    let status: SolveStatus
    let objective: Double?
    let bound: Double?
    let gap: Double?
    let primal: [Double]?
    let nodes: Int
    let warnings: [String]
}

extension BranchAndBound {
    func outcome(_ name: String, on lp: CompiledLP, context: SolveContext = SolveContext()) async throws -> SearchOutcome {
        let analysis = try await solve(lp, context: context)
        return SearchOutcome(
            name: name, status: analysis.status, objective: analysis.objectiveValue, bound: analysis.bound,
            gap: analysis.gap, primal: analysis.primal, nodes: analysis.nodesProcessed, warnings: analysis.warnings)
    }
}

/// The configurations the incumbent tests run: the default parallel search, a deterministic one
/// on the dual simplex, the interior point at the root, and a search with no heuristics and a
/// zero gap.
func searchOutcomes(_ lp: CompiledLP) async throws -> [SearchOutcome] {
    [
        try await BranchAndBound().outcome("primal", on: lp),
        try await BranchAndBound(engine: Simplex(.dual), deterministic: true).outcome("dual, deterministic", on: lp),
        try await BranchAndBound(engine: InteriorPoint()).outcome("interior point", on: lp),
        try await BranchAndBound(heuristics: .none, gap: Gap(relative: 0, absolute: 0))
            .outcome("no heuristics, zero gap", on: lp),
    ]
}

/// A node engine that answers every LP with one fixed point, called optimal: what a real
/// engine does when a violated row is below its own tolerance.
struct FixedAnswerEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let x: [Double]
    let objective: Double

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: objective, primal: x)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        NodeLPResult(outcome: .optimal(objective: objective, x: x, reducedCosts: []), state: 0, iterations: 1)
    }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> {
        NodeLPResult(outcome: .optimal(objective: objective, x: x, reducedCosts: []), state: 0, iterations: 1)
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: objective, primal: x)
    }
}

/// Findings A4-01 and B4-01. A node LP whose integer columns lie within the integrality
/// tolerance of integers yields an incumbent only as the rounded point itself, and only if that
/// point satisfies the rows.
@Suite struct RoundedLPPointTests {
    /// Fixed charge: min 100·open + flow with flow ≥ 0.5 and flow ≤ M·open, open binary, flow
    /// in [0, 10]. By hand: open = 0 forces flow ≤ 0 < 0.5, so open = 1, and the optimum is
    /// 100.5 at (1, 0.5). The LP relaxation puts open at 0.5 / M, which is within the
    /// integrality tolerance of 0 from M = 5e5 on.
    static func fixedCharge(bigM: Double) -> CompiledLP {
        denseMIP(c: [100, 1], rows: [[0, 1], [-bigM, 1]], rl: [0.5, -inf], ru: [inf, 0], xu: [1, 10], integer: [0])
    }

    @Test func roundingAnLPPointMustNotBreakABigMRow() async throws {
        let lp = Self.fixedCharge(bigM: 1e6)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            let x = try #require(outcome.primal, "\(outcome.name): no point")
            #expect(isIntegralAndFeasible(lp, x), "\(outcome.name): \(x) violates \(lp.maxViolation(at: x))")
            #expect(abs(try #require(outcome.objective) - 100.5) <= 1e-9, "\(outcome.name): \(outcome.objective ?? .nan)")
        }
    }

    /// The same defect in three other shapes, each with its optimum by hand.
    @Test func theSameInOtherShapes() async throws {
        // max y − 1000·z with y ≤ 1e6·z, y in [0, 0.4], z binary: z = 1 costs 1000 for a gain
        // of at most 0.4, so the optimum is 0 at (0, 0). The LP puts z at 4e-7.
        let trickle = denseMIP(
            c: [-1000, 1], rows: [[-1e6, 1]], rl: [-inf], ru: [0], xu: [1, 0.4], integer: [0], sense: .maximize)
        // max x1 + x2 with 1e6·x1 − 1e6·x2 ≤ −0.5, binaries: (1, 1) gives 0 > −0.5, so the
        // optimum is 1 at (0, 1). The LP puts x1 at 1 − 5e-7.
        let pair = denseMIP(
            c: [1, 1], rows: [[1e6, -1e6]], rl: [-inf], ru: [-0.5], xu: [1, 1], integer: [0, 1], sense: .maximize)
        // min a + b with 1e7·a + 1e7·b ≥ 5, integers in [0, 10]: (0, 0) gives 0 < 5, so the
        // optimum is 1. The LP puts a at 5e-7.
        let cover = denseMIP(c: [1, 1], rows: [[1e7, 1e7]], rl: [5], ru: [inf], xu: [10, 10], integer: [0, 1])
        for (name, lp, optimum) in [("trickle", trickle, 0.0), ("pair", pair, 1.0), ("cover", cover, 1.0)] {
            for outcome in try await searchOutcomes(lp) {
                let label = "\(name), \(outcome.name)"
                #expect(outcome.status == .optimal, "\(label): \(outcome.status)")
                let x = try #require(outcome.primal, "\(label): no point")
                #expect(isIntegralAndFeasible(lp, x), "\(label): \(x) violates \(lp.maxViolation(at: x))")
                #expect(abs(try #require(outcome.objective) - optimum) <= 1e-9, "\(label): \(outcome.objective ?? .nan)")
            }
        }
    }

    /// With a larger M the LP engine itself may be unable to tell open = 0 from open = 0.5 / M.
    /// Whatever the search then answers, it never reports a point that violates a row, and it
    /// says optimal only for the optimum.
    @Test(arguments: [1e7, 1e8, 1e9, 1e10, 1e12])
    func aLargerBigMNeverYieldsAnInfeasibleIncumbent(_ bigM: Double) async throws {
        let lp = Self.fixedCharge(bigM: bigM)
        for outcome in try await searchOutcomes(lp) {
            let label = "M = \(bigM), \(outcome.name): \(outcome.status)"
            if let x = outcome.primal {
                #expect(isIntegralAndFeasible(lp, x), "\(label): \(x) violates \(lp.maxViolation(at: x))")
            }
            if outcome.status == .optimal {
                #expect(abs(try #require(outcome.objective) - 100.5) <= 1e-9, "\(label): \(outcome.objective ?? .nan)")
            } else {
                #expect(!outcome.warnings.isEmpty, "\(label): a weaker status has to say why")
            }
        }
    }

    /// Control: below M = 5e5 the LP value of open is fractional, the search branches, and the
    /// answer was right all along.
    @Test(arguments: [10.0, 1e3, 1e5])
    func aSmallBigMIsUnchanged(_ bigM: Double) async throws {
        let lp = Self.fixedCharge(bigM: bigM)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            #expect(outcome.primal == [1, 0.5], "\(outcome.name): \(outcome.primal ?? [])")
            #expect(outcome.objective == 100.5, "\(outcome.name): \(outcome.objective ?? .nan)")
            #expect(outcome.warnings.isEmpty)
        }
    }

    /// An engine whose "optimal" root point is integral and violates a row. There is nothing
    /// to branch on, so the search gives the node up: no incumbent, no claim of optimality or
    /// of infeasibility, and the root's bound is what is known.
    @Test func anEnginesInfeasibleIntegralPointIsNotAnIncumbent() async throws {
        // min x + y with x + y ≥ 1.5, x integer in [0, 5], y in [0, 5]; the engine answers (0, 0.5).
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0])
        let analysis = try await BranchAndBound(engine: FixedAnswerEngine(x: [0, 0.5], objective: 0.5), heuristics: .none)
            .solve(lp)
        guard case .numericalFailure = analysis.status else {
            Issue.record("expected a numerical failure, got \(analysis.status)")
            return
        }
        #expect(analysis.primal == nil && analysis.objectiveValue == nil)
        #expect(analysis.bound == 0.5)
        #expect(analysis.warnings.contains { $0.contains("gave up") })
    }
}
