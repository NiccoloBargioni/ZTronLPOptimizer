import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Finding 4 of the closing review of group STB-03. Its repair changes what the search reports
// at its end, an owner's decision; these tests state what the status's doc promises ("an
// optimal solution was found and proven (within the gap, for MILP)") and were red until it
// held. Record: `verification/implementation/handoff/redgreen-stb03/group-review-4-red.txt`.
//
// Repaired on the owner's decision of 2026-12-08 (specification v0.2 §13.17 item 14 (a)): a
// tree run empty with its bound outside the gap ends `.feasible(stoppedBy: .searchExhausted)`
// (`SearchExhaustedTests`). The tests are unchanged but for one assertion of the measurement,
// named there. Record: `.../redgreen-stb03/finding-4-red.txt`, `finding-4-green.txt`.

private let inf = Double.infinity

/// Whether an answer's bound proves its objective within the gap: the bound exists and lies
/// within the gap's slack of the objective, on the right side for the model's sense.
func provenWithinTheGap<A>(_ analysis: BranchAndBoundAnalysis<A>, sense: ObjectiveSense, gap: Gap = Gap()) -> Bool {
    guard let objective = analysis.objectiveValue, let bound = analysis.bound else { return false }
    let flip: Double = sense == .maximize ? -1 : 1
    return flip * objective - flip * bound <= gap.slack(for: flip * objective)
}

/// `Simplex` as a node engine that gives no checked bound: a user-defined engine as the
/// protocol allows (`NodeLPResult.dualBound` is `nil`), its probes the protocol's default.
struct WithoutCheckedBound: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        unchecked(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        unchecked(try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }

    private func unchecked(_ result: NodeLPResult<Basis>) -> NodeLPResult<Basis> {
        NodeLPResult(outcome: result.outcome, state: result.state, iterations: result.iterations, dualBound: nil)
    }
}

/// Finding 4. A tree run empty is `.optimal` whatever its gap.
@Suite struct OptimalAnswerFindingTests {
    /// min x0 + x1, x0 + x1 ≥ 1.5, x0 integer in [0, 5], x1 in [0, 5]: a continuous column has a
    /// cost, so there is no objective step and the cutoff is the gap's slack.
    static let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0])

    static func optimal(_ objective: Double, x: [Double], checked: Double?) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: [0, 0, 0]), state: 0, iterations: 1,
            dualBound: checked)
    }

    /// The root is 1.5 at (1.5, 0); x0 ≤ 1 is optimal at (1, 0.5), objective 1.5, the optimum;
    /// x0 ≥ 2 at (2, 0), objective 2. Every LP gives the checked bound `checked`.
    static func solve(checked: Double?) async throws -> BranchAndBoundAnalysis<SolveRecord> {
        let engine = ScriptedNodeEngine(
            root: optimal(1.5, x: [1.5, 0], checked: checked),
            node: { changes, _ in
                changes.contains { $0.column == 0 && $0.upper <= 1 }
                    ? optimal(1.5, x: [1, 0.5], checked: checked) : optimal(2, x: [2, 0], checked: checked)
            })
        return try await solveRecording(
            BranchAndBound(engine: engine, branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none),
            lp
        ).analysis
    }

    /// Every LP of the search gives the valid, weak checked bound 0.3: the leaves hand over
    /// 0.3, the tree runs empty, and the answer is `.optimal` with the bound 0.3 beside the
    /// objective 1.5.
    @Test func aSearchReportedOptimalHasItsGapWithinTheSetting_afterAWeakHandOver() async throws {
        let analysis = try await Self.solve(checked: 0.3)
        #expect(analysis.objectiveValue == 1.5)
        #expect(
            analysis.status != .optimal || provenWithinTheGap(analysis, sense: .minimize),
            "\(analysis.status), objective \(analysis.objectiveValue ?? .nan), bound \(analysis.bound ?? -inf), gap \(analysis.gap ?? .nan)")
    }

    /// An engine that gives no checked bound: the root's bound is −∞, so is every leaf's, and
    /// the answer is `.optimal` with no bound and a gap of infinity.
    @Test func aSearchReportedOptimalHasItsGapWithinTheSetting_withAnEngineGivingNoCheckedBound() async throws {
        let analysis = try await Self.solve(checked: nil)
        #expect(analysis.objectiveValue == 1.5)
        #expect(
            analysis.status != .optimal || provenWithinTheGap(analysis, sense: .minimize),
            "\(analysis.status), objective \(analysis.objectiveValue ?? .nan), bound \(analysis.bound ?? -inf), gap \(analysis.gap ?? .nan)")
    }

    /// The refusing search run to its end (`RefusedBoundSearch`, the dive answered infeasible):
    /// the bound was refused, the tree runs empty, and the answer is `.optimal` with no bound.
    @Test func aSearchReportedOptimalHasItsGapWithinTheSetting_afterARefusedBound() async throws {
        let analysis = try await RefusedBoundSearch.solve(.minimize, cancellingTheDive: false).analysis
        #expect(analysis.objectiveValue == 1.75)
        #expect(RefusedBoundSearch.refusal(in: analysis.warnings) != nil, "\(analysis.warnings)")
        #expect(
            analysis.status != .optimal || provenWithinTheGap(analysis, sense: .minimize),
            "\(analysis.status), bound \(analysis.bound ?? -inf), gap \(analysis.gap ?? .nan)")
    }

    /// The measurement: on the 50 `randomMILP` instances of `boundEventsNeverPassTheOptimum`
    /// (they maximize with integral costs on integer columns: an objective step of 1), how many
    /// answers are `.optimal` without a bound within the gap, with the dual simplex, the primal
    /// simplex, and the dual simplex without checked bounds. Each run prints its counts
    /// (`MEASURE group-review-4`). The doc promises none.
    ///
    /// Changed with the repair: `optimal == 50` held for every engine while a tree run empty
    /// was `.optimal` whatever it had proven. It now holds for the package's engines (no
    /// answer of theirs is lost), and with an engine that gives no checked bound every answer
    /// is `.optimal` or `.feasible(stoppedBy: .searchExhausted)` (47 of 50 the latter when
    /// measured). The finding's own assertion, `open.isEmpty`, is as it was.
    @Test(arguments: ["dual", "primal", "unchecked"])
    func everyAnswerReportedOptimalOnTheRandomInstancesHasItsGapWithinTheSetting(_ engine: String) async throws {
        var optimal = 0
        var exhausted = 0
        var open: [String] = []
        var widest = 0.0
        for seed in 0..<50 {
            let problem = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(5_300 + seed), upper: 3)
            var context = SolveContext()
            context.threads = 1
            let status: SolveStatus
            let proven: Bool
            let gap: Double
            switch engine {
            case "dual":
                let a = try await BranchAndBound(engine: Simplex(.dual), nodeSelection: .bestBound).solve(problem, context: context)
                (status, proven, gap) = (a.status, provenWithinTheGap(a, sense: problem.sense), a.gap ?? .nan)
            case "primal":
                let a = try await BranchAndBound(engine: Simplex(.primal), nodeSelection: .bestBound).solve(problem, context: context)
                (status, proven, gap) = (a.status, provenWithinTheGap(a, sense: problem.sense), a.gap ?? .nan)
            default:
                let a = try await BranchAndBound(engine: WithoutCheckedBound(inner: Simplex(.dual)), nodeSelection: .bestBound)
                    .solve(problem, context: context)
                (status, proven, gap) = (a.status, provenWithinTheGap(a, sense: problem.sense), a.gap ?? .nan)
            }
            if status == .feasible(stoppedBy: .searchExhausted) { exhausted += 1 }
            guard status == .optimal else { continue }
            optimal += 1
            if !proven {
                open.append("seed \(5_300 + seed): gap \(gap)")
                widest = Swift.max(widest, gap)
            }
        }
        print(
            "MEASURE group-review-4 \(engine): \(optimal) optimal of 50, \(exhausted) feasible with the search exhausted, "
                + "\(open.count) without a bound within the gap, widest gap \(widest)")
        #expect(optimal + exhausted == 50)
        if engine != "unchecked" { #expect(optimal == 50) }
        #expect(open.isEmpty, "\(open.count) of \(optimal) optimal answers have no bound within the gap: \(open.prefix(5))")
    }
}
