import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// One branch-and-bound answer on a model whose optimum is known by hand.
struct KnownOptimumRun {
    let label: String
    let lp: CompiledLP
    let optimum: Double
    let status: SolveStatus
    let objective: Double?
    let primal: [Double]?
}

/// Solves `lp` with each search and records the answers next to the optimum.
func knownOptimumRuns(
    _ name: String, _ lp: CompiledLP, optimum: Double, with searches: [(String, BranchAndBound<Simplex>)]
) async throws -> [KnownOptimumRun] {
    var runs: [KnownOptimumRun] = []
    for (label, search) in searches {
        let analysis = try await search.solve(lp)
        runs.append(KnownOptimumRun(
            label: "\(name), \(label)", lp: lp, optimum: optimum, status: analysis.status,
            objective: analysis.objectiveValue, primal: analysis.primal))
    }
    return runs
}

/// Every run is `.optimal` at a point that passes `isIntegralAndFeasible`, with the optimum.
func expectOptimum(_ runs: [KnownOptimumRun]) {
    for run in runs {
        #expect(run.status == .optimal, "\(run.label): \(run.status)")
        guard let x = run.primal, let objective = run.objective else {
            Issue.record("\(run.label): no point")
            continue
        }
        #expect(isIntegralAndFeasible(run.lp, x), "\(run.label): \(x) violates \(run.lp.maxViolation(at: x))")
        #expect(
            abs(objective - run.optimum) <= 1e-9 * max(1, abs(run.optimum)),
            "\(run.label): objective \(objective), optimum \(run.optimum)")
    }
}

/// Findings A4-01 and B4-01: a node LP point whose integer columns are within the integrality
/// tolerance of integers becomes an incumbent only if the rounded point is feasible.
@Suite struct RoundedLPPointTests {
    static var searches: [(String, BranchAndBound<Simplex>)] {
        [
            ("default", BranchAndBound()),
            (
                "dual, deterministic, no heuristics, zero gap",
                BranchAndBound(
                    engine: Simplex(.dual), heuristics: .none, gap: Gap(relative: 0, absolute: 0),
                    deterministic: true)
            ),
        ]
    }

    /// min 100·open + flow, flow ≥ 0.5, flow ≤ M·open, open binary, flow in [0, 10]. By hand:
    /// open = 0 forces flow ≤ 0 < 0.5, so the optimum is 100.5 at (1, 0.5). The LP relaxation
    /// has open = 0.5 / M.
    static func fixedCharge(bigM: Double) -> CompiledLP {
        denseMIP(c: [100, 1], rows: [[0, 1], [-bigM, 1]], rl: [0.5, -inf], ru: [inf, 0], xu: [1, 10], integer: [0])
    }

    @Test func roundingAnLPPointMustNotBreakARow() async throws {
        // max x1 + x2, 1e6·x1 − 1e6·x2 ≤ −0.5, binaries. By hand: the row needs x1 < x2, so
        // the optimum is 1 at (0, 1). The LP relaxation has x1 = 1 − 5e-7.
        let pair = denseMIP(
            c: [1, 1], rows: [[1e6, -1e6]], rl: [-inf], ru: [-0.5], xu: [1, 1], integer: [0, 1], sense: .maximize)
        var runs = try await knownOptimumRuns(
            "fixed charge", Self.fixedCharge(bigM: 1e6), optimum: 100.5, with: Self.searches)
        runs += try await knownOptimumRuns("pair", pair, optimum: 1, with: Self.searches)
        expectOptimum(runs)
    }

    /// Control: with M = 1e3 the LP value of `open` is 5e-4, fractional, and the search branches.
    @Test func aFractionalLPPointIsBranchedOnAsBefore() async throws {
        expectOptimum(
            try await knownOptimumRuns(
                "fixed charge, M = 1e3", Self.fixedCharge(bigM: 1e3), optimum: 100.5, with: Self.searches))
    }
}

/// The acceptance rule on literal points.
@Suite struct IncumbentRuleTests {
    static func admits(_ point: [Double], _ lp: CompiledLP) -> Bool {
        IncumbentRule.admits(point, on: lp, feasibility: 1e-7)
    }

    @Test func aUnitOfIntegerDataIsAViolationAtAnyMagnitude() {
        let lp = denseMIP(c: [1, 1], rows: [[3, 3]], rl: [-inf], ru: [29_999_999], xu: [1e7, 1e7], integer: [0, 1])
        #expect(!Self.admits([1e7, 0], lp))          // activity 30,000,000
        #expect(Self.admits([9_999_999, 0], lp))     // activity 29,999,997
    }

    @Test func aRowIsMeasuredInItsOwnUnitsWhenTheyAreSmall() {
        let lp = denseMIP(c: [1, 1], rows: [[1e-7, 1e-7]], rl: [-inf], ru: [1.5e-7], xu: [1, 1], integer: [0, 1])
        #expect(!Self.admits([1, 1], lp))            // 2e-7 against 1.5e-7
        #expect(Self.admits([1, 0], lp))
    }

    @Test func aBigMRowIsMeasuredInTheModelsUnits() {
        let lp = denseMIP(c: [100, 1], rows: [[-1e6, 1]], rl: [-inf], ru: [0], xu: [1, 10], integer: [0])
        #expect(!Self.admits([0, 0.5], lp))
        #expect(Self.admits([0, 5e-8], lp))          // inside the tolerance
        #expect(Self.admits([1, 0.5], lp))
    }

    @Test func roundingAtLargeMagnitudesIsNotAViolation() {
        let lp = denseMIP(c: [1], rows: [[1]], rl: [-inf], ru: [1e9], integer: [])
        #expect(Self.admits([1e9 + 1e-6], lp))       // allowance 1e-7 + 2.2e-12 · 1e9
        #expect(!Self.admits([1e9 + 1], lp))
    }

    @Test func malformedPointsAreRejected() {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [0], ru: [5], xu: [5, 5], integer: [0])
        #expect(Self.admits([1, 0.5], lp))
        #expect(!Self.admits([0.5, 1], lp))          // integer column not integral
        #expect(!Self.admits([1, .nan], lp))
        #expect(!Self.admits([1, -1e-6], lp))        // below a column bound
        #expect(!Self.admits([1], lp))
    }
}

/// A node engine that answers every LP with one fixed point and calls it optimal.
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

@Suite struct UnresolvedPointTests {
    /// min x + y, x + y ≥ 1.5, x integer in [0, 5], y in [0, 5]. The engine answers (0, 0.5):
    /// integral, and one unit short of the row. Nothing was rounded, nothing can be branched on.
    @Test func anEnginesInfeasibleIntegralPointIsNeverAnIncumbent() async throws {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0])
        let analysis = try await BranchAndBound(
            engine: FixedAnswerEngine(x: [0, 0.5], objective: 0.5), heuristics: .none
        ).solve(lp)
        guard case .numericalFailure(let message) = analysis.status else {
            Issue.record("expected a numerical failure, got \(analysis.status)")
            return
        }
        #expect(message.contains("no integer column is left to branch on"))
        #expect(analysis.primal == nil && analysis.objectiveValue == nil)
    }
}
