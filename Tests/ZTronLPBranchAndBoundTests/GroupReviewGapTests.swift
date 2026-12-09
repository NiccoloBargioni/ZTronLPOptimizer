import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The test gaps of the closing review of group STB-03 (findings 5 and 6), each shown by a
// change of the source that the tests before let through and the test here does not
// (`verification/implementation/handoff/redgreen-stb03/group-review-mutants.py`, `.tsv`; every
// source restored, sha256 checked).

private let inf = Double.infinity

// MARK: - Finding 5: what the tests of STB-03.6 let through

/// Finding 5, one test per bullet of the review (bullets 2 and 3 are the tests of finding 2,
/// `AcceptedBoundRefusalFindingTests`: the repair of finding 2 removed the code they named,
/// and their mutants put it back).
@Suite struct AcceptedBoundGapTests {
    /// Bullet 1: the bound is checked before the gap is tested. Parts 9 and 10.5, incumbent
    /// 10; the node at 9 finishes without children: the part left, 10.5, contradicts the
    /// incumbent and does not close the gap.
    @Test func theGapIsTestedAfterTheBoundIsChecked() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(9), TreeDriver.draft(10.5)], iterations: 0)
        await TreeDriver.offer(10, to: tree)
        let node = try #require(await tree.next())
        _ = await tree.finish(node, children: [], iterations: 0)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.closeReason != .gapReached)
    }

    /// Bullet 4: the warning names the bound as the bound and the incumbent's objective as the
    /// incumbent's.
    @Test func theWarningNamesEachNumberByItsRole() async {
        let tree = TreeDriver.tree()
        #expect(await tree.acceptedBound(10.5, incumbent: 10) == nil)
        let warning = await tree.warnings.first ?? ""
        #expect(warning.contains("bound of 10.5"), "\(warning)")
        #expect(warning.contains("objective of 10.0"), "\(warning)")
    }

    /// Bullet 5: a negative incumbent. The slack at −10 is 0.001, above the incumbent:
    /// −9.999 is accepted, the next double refused.
    @Test func aNegativeIncumbentsSlackLiesAboveIt() async {
        let tree = TreeDriver.tree()
        let edge = -10 + Gap().slack(for: -10)
        #expect(abs(edge - -9.999) <= 1e-12)
        #expect(await tree.acceptedBound(edge, incumbent: -10) == edge)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.acceptedBound(edge.nextUp, incumbent: -10) == nil)
        #expect(await tree.warnings.count == 1)
    }

    /// Bullet 6: a part in flight counts in the check. Parts 9 (taken) and 10.5; the
    /// incumbent 10 arrives while 9 is in flight: no contradiction.
    @Test func aPartInFlightCountsInTheCheck() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(9), TreeDriver.draft(10.5)], iterations: 0)
        _ = try #require(await tree.next())
        await TreeDriver.offer(10, to: tree)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.provenBound == 9)
    }

    /// Bullet 7: a search through `BranchAndBound.solve` that refuses its bound
    /// (`RefusedBoundSearch`, cancelled after the refusal). The warning reaches the answer's
    /// warnings; the answer keeps its incumbent, is stopped by the cancellation, and carries
    /// no bound and a gap of infinity.
    @Test func aRefusedBoundReachesTheAnswer() async throws {
        let run = try await RefusedBoundSearch.solve(.minimize, cancellingTheDive: true)
        let analysis = run.analysis
        let warning = try #require(RefusedBoundSearch.refusal(in: analysis.warnings), "\(analysis.warnings)")
        #expect(warning.contains("bound of 2.0") && warning.contains("objective of 1.75"), "\(warning)")
        #expect(analysis.status == .feasible(stoppedBy: .cancelled), "\(analysis.status)")
        #expect(analysis.objectiveValue == 1.75)
        #expect(analysis.bound == nil)
        #expect(analysis.gap == .infinity)
    }
}

// MARK: - Finding 6: a bound through the layers

/// `Simplex` as a node engine whose optimal LPs report an objective above their minimum by
/// `error`, beside the engine's own checked bound: the case §4.4 opens with, a reduced cost
/// wrong by 1e-7 on a column with a range of 1e6 moves the objective by 0.1. Probes are the
/// protocol's default (they read `solveNode`); the tests use `.mostFractional`, which probes
/// nothing.
struct ObjectiveAboveTheMinimum: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex
    let error: Double

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        raised(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        raised(try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }

    private func raised(_ result: NodeLPResult<Basis>) -> NodeLPResult<Basis> {
        guard case .optimal(let objective, let x, let d) = result.outcome else { return result }
        return NodeLPResult(
            outcome: .optimal(objective: objective + error, x: x, reducedCosts: d), state: result.state,
            iterations: result.iterations, dualBound: result.dualBound)
    }
}

/// Finding 6. Each test carries a bound from the node engine to the answer and its events.
/// Those that need a finite hand-over before `.complete` are tests of findings 1 and 4
/// (`ObjectiveStepBoundFindingTests.aSearchRunEmptyUnderAStepReportsNoMoreThanItsCheckedBounds`,
/// `OptimalAnswerFindingTests.aSearchReportedOptimalHasItsGapWithinTheSetting_afterAWeakHandOver`).
@Suite struct BoundThroughTheLayersTests {
    /// min c0 + x0 + 2·x1 (or max c0 − x0 − 2·x1), x0 + x1 ≥ 1.95, x0 integer in [0, 5], x1 in
    /// [0, 1e6] (a column with a wide range). The root LP is at (1.95, 0); the optimum at (2, 0):
    /// c0 + 2 (or c0 − 2). `c` and `c0` are stored in the minimization form, as `CompiledLP`
    /// keeps them.
    static func model(c0: Double, sense: ObjectiveSense) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 2],
            c0: sense == .maximize ? -c0 : c0, sense: sense, xl: [0, 0], xu: [5, 1e6], rl: [1.95], ru: [inf],
            integerColumns: [0])
    }

    /// The case §4.4 opens with: every optimal node LP reports an objective 0.1 above its
    /// minimum (the root 2.05 where the optimum of the integer problem is 2). The bound events
    /// and the final bound stay at most the optimum, and the search proves it within the gap.
    @Test func anObjectiveAboveTheMinimumReachesNoBound() async throws {
        let lp = Self.model(c0: 0, sense: .minimize)
        #expect(BranchAndBound<Simplex>.objectiveStep(of: lp) == 0)
        let run = try await solveRecording(
            BranchAndBound(
                engine: ObjectiveAboveTheMinimum(inner: Simplex(.dual), error: 0.1), branching: .mostFractional,
                nodeSelection: .bestBound, heuristics: .none),
            lp)
        #expect(run.analysis.status == .optimal)
        #expect(abs((run.analysis.objectiveValue ?? .nan) - 2) <= 1e-9)
        let events = boundEvents(run.events)
        #expect(!events.isEmpty)
        #expect(events.allSatisfy { $0 <= 2 + 1e-9 }, "bound events \(events)")
        let bound = try #require(run.analysis.bound)
        #expect(bound <= 2 + 1e-9 && bound >= 2 - Gap().slack(for: 2), "bound \(bound)")
    }

    /// A maximizing model with a constant: max 1000 − x0 − 2·x1 on the same rows, optimum 998.
    /// The answer, its bound and its bound events are in the model's sense: the bound is an
    /// upper bound, at least 998 and within the gap of it.
    @Test func aMaximizingModelWithAConstantReportsItsBoundInItsOwnSense() async throws {
        let lp = Self.model(c0: 1000, sense: .maximize)
        let run = try await solveRecording(
            BranchAndBound(engine: Simplex(.dual), branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none),
            lp)
        #expect(run.analysis.status == .optimal)
        #expect(abs((run.analysis.objectiveValue ?? .nan) - 998) <= 1e-9)
        let events = boundEvents(run.events)
        #expect(!events.isEmpty)
        #expect(events.allSatisfy { $0 >= 998 - 1e-9 }, "bound events \(events)")
        let bound = try #require(run.analysis.bound)
        #expect(bound >= 998 - 1e-9 && bound <= 998 + Gap().slack(for: 998), "bound \(bound)")
    }

    /// A minimizing model with the constant 1000: the incumbent's objective and the checked
    /// bounds both carry it (optimum 1002).
    @Test func aConstantReachesTheIncumbentAndTheBoundAlike() async throws {
        let lp = Self.model(c0: 1000, sense: .minimize)
        let run = try await solveRecording(
            BranchAndBound(engine: Simplex(.dual), branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none),
            lp)
        #expect(run.analysis.status == .optimal)
        #expect(abs((run.analysis.objectiveValue ?? .nan) - 1002) <= 1e-9)
        #expect(run.analysis.warnings.allSatisfy { !$0.contains("proven bound") }, "\(run.analysis.warnings)")
        let events = boundEvents(run.events)
        #expect(!events.isEmpty)
        #expect(events.allSatisfy { $0 <= 1002 + 1e-9 }, "bound events \(events)")
        let bound = try #require(run.analysis.bound)
        #expect(bound <= 1002 + 1e-9 && bound >= 1002 - Gap().slack(for: 1002), "bound \(bound)")
    }
}
