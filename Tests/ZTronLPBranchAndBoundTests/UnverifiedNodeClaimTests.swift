import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// What a node LP that withdraws an "unbounded" claim is to branch and bound (specification v0.2
// §4.1: "Branch and bound treats the failure as it treats any failed node LP"; step STB-01.5).
// The engine ends such a run as `numericalFailure("an unbounded ray could not be verified")`,
// and `nodeResult` hands the tree `.limit`: the node is tried again (rule L5, whose own tests
// are `L5LimitRetryTests`), it is neither dropped as an unbounded node is nor pruned as an
// infeasible one. Nothing in `Sources/ZTronLPBranchAndBound` was changed by the step.
//
// A claim is made to fail here by `SimplexFaultInjection.rejectedRays`, which makes the next
// checks of a ray answer false: on a healthy model no ray fails by itself.

private let inf = Double.infinity

/// `Simplex` as a node engine whose node LPs are those of another problem, one that is
/// unbounded (`UnverifiedNodeClaimTests.twoRows`), solved by a real engine. It stands in for a
/// node LP that claims "unbounded" beside an optimal root: a node's feasible set lies inside
/// the root's, so only numerical trouble makes that claim, and no small model makes it by
/// itself. With `rejected` at 2 the engine withdraws the claim of every node LP instead. The
/// root LP is the problem's own.
struct ClaimingNodes: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex
    /// How many checks of a ray are refused in each node LP.
    let rejected: Int

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        var other = inner.makeWorker(lp: UnverifiedNodeClaimTests.twoRows, context: SolveContext())
        other.faults.rejectedRays = rejected
        return try await inner.solveRoot(&other, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

@Suite struct UnverifiedNodeClaimTests {
    static let unverified = "an unbounded ray could not be verified"

    /// min −x − y with x − y ≤ 1, −x + y ≤ 2 and x, y ≥ 0: unbounded along (1, 1) from (0, 0).
    static let twoRows = denseMIP(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-inf, -inf], ru: [1, 2], integer: [])

    /// A node of `twoRows` that is unbounded as well: y ≥ 1 stops nothing along (1, 1).
    static let unboundedNode = [BoundChange(column: 1, lower: 1, upper: inf)]

    /// A node of `twoRows` that has an optimum: with x ≤ 5 it is −12, at (5, 7).
    static let boundedNode = [BoundChange(column: 0, lower: 0, upper: 5)]

    /// The case of a node result, by name (`NodeLPResult.Outcome` is not `Equatable`).
    static func kind<State>(_ result: NodeLPResult<State>) -> String {
        switch result.outcome {
        case .optimal: "optimal"
        case .infeasible: "infeasible"
        case .cutoff: "cutoff"
        case .unbounded: "unbounded"
        case .limit: "limit"
        }
    }

    static func objective<State>(_ result: NodeLPResult<State>) -> Double? {
        if case .optimal(let objective, _, _) = result.outcome { return objective }
        return nil
    }

    /// The step's check. A node LP whose ray fails the check once is repeated inside the engine
    /// and is still `.unbounded`; one whose ray fails twice ends as the failure of §4.1 and is
    /// `.limit` to the tree, with the outcome's basis as its state and the outcome's iterations
    /// as its own. So is a root LP. The node LP the tree runs next on the same worker is
    /// solved. (That the engine holds its own tolerances again after such a run is
    /// `afterARetryTheEngineIsAsItWas` in the simplex tests; that the iterations of an outcome
    /// are those of both passes is `aRunWithACutoffAndALimitChecksItsClaimToo` there.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aNodeLPThatWithdrawsItsClaimIsALimit(_ method: Simplex.Method) async throws {
        let engine = Simplex(method)
        for rejected in 0...2 {
            let expected = rejected == 2 ? "limit" : "unbounded"
            var worker = engine.makeWorker(lp: Self.twoRows, context: SolveContext())
            var gate = WorkGate(deadline: .none)

            // The root.
            worker.faults.rejectedRays = rejected
            let root = try await engine.solveRoot(&worker, gate: &gate)
            #expect(Self.kind(root) == expected, "\(rejected) rejected, root: \(Self.kind(root))")
            let left = worker.faults.rejectedRays
            #expect(left == 0, "\(rejected) rejected, root")

            // A node, as the tree solves it: from the parent's basis, with a cutoff and a limit.
            worker.faults.rejectedRays = rejected
            let node = try await engine.solveNode(
                &worker, changes: Self.unboundedNode, parent: root.state, cutoff: 1e30, iterationLimit: 1_000,
                gate: &gate)
            #expect(Self.kind(node) == expected, "\(rejected) rejected, node: \(Self.kind(node))")
            let last = worker.lastOutcome
            let outcome = try #require(last)
            #expect(node.state == outcome.basis, "\(rejected) rejected")
            #expect(node.iterations == outcome.iterations, "\(rejected) rejected")
            if rejected == 2 {
                #expect(outcome.status == .numericalFailure(Self.unverified), "\(outcome.status)")
                #expect(outcome.primalRay == nil)
            } else {
                #expect(outcome.status == .unbounded, "\(outcome.status)")
                let ray = try #require(outcome.primalRay)
                #expect(Self.twoRows.applying(Self.unboundedNode).rayCheck(ray) == nil, "ray \(ray)")
            }

            // The next node on the same worker.
            let next = try await engine.solveNode(
                &worker, changes: Self.boundedNode, parent: node.state, cutoff: nil, iterationLimit: 1_000,
                gate: &gate)
            #expect(Self.kind(next) == "optimal", "\(rejected) rejected, next: \(Self.kind(next))")
            #expect(abs((Self.objective(next) ?? .nan) + 12) < 1e-9, "\(String(describing: Self.objective(next)))")
        }
    }

    /// `nodeResult` itself. The failure is `.limit`, with the outcome's basis and iterations; it
    /// is not read as the claim it withdrew, which would drop the node ("a node LP was
    /// unbounded although the root LP was not"), nor as "infeasible", which would prune it.
    @Test func nodeResultReadsAWithdrawnClaimAsALimit() async throws {
        var worker = Simplex(.primal).makeWorker(lp: Self.twoRows, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let claim = try await worker.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(claim.status == .unbounded)
        #expect(Self.kind(try nodeResult(claim)) == "unbounded")

        worker.faults.rejectedRays = 2
        let failed = try await worker.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(failed.status == .numericalFailure(Self.unverified), "\(failed.status)")
        let result = try nodeResult(failed)
        #expect(Self.kind(result) == "limit", "\(Self.kind(result))")
        #expect(result.state == failed.basis)
        #expect(result.iterations == failed.iterations)

        // The reason is the engine's constant, and the mapping does not depend on it: any
        // numerical failure of a node LP is `.limit`.
        #expect(Simplex.unverifiedRay == Self.unverified)
        var other = failed
        other.status = .numericalFailure("the basis could not be factored")
        #expect(Self.kind(try nodeResult(other)) == "limit")
    }

    /// The interior point's node engine is a dual simplex engine behind the same `nodeResult`:
    /// its root (after the interior-point solve) and its nodes hand a withdrawn claim to the
    /// tree as `.limit`.
    @Test func theInteriorPointsNodeEngineHandsOverALimitToo() async throws {
        let engine = InteriorPoint()
        for rejected in 0...2 {
            let expected = rejected == 2 ? "limit" : "unbounded"
            var worker = engine.makeWorker(lp: Self.twoRows, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            worker.engine.faults.rejectedRays = rejected
            let root = try await engine.solveRoot(&worker, gate: &gate)
            #expect(Self.kind(root) == expected, "\(rejected) rejected, root: \(Self.kind(root))")
            let left = worker.engine.faults.rejectedRays
            #expect(left == 0, "\(rejected) rejected, root")

            worker.engine.faults.rejectedRays = rejected
            let node = try await engine.solveNode(
                &worker, changes: Self.unboundedNode, parent: root.state, cutoff: 1e30, iterationLimit: 1_000,
                gate: &gate)
            #expect(Self.kind(node) == expected, "\(rejected) rejected, node: \(Self.kind(node))")
            let status = worker.engine.lastOutcome?.status
            #expect(
                status == (rejected == 2 ? .numericalFailure(Self.unverified) : .unbounded),
                "\(rejected) rejected: \(String(describing: status))")

            // Its probes go through the same engine: no bound from a withdrawn claim, nor
            // from a claim.
            worker.engine.faults.rejectedRays = rejected
            let counted = try await engine.countedProbe(
                &worker, changes: Self.unboundedNode, parent: root.state, iterationLimit: 1_000, gate: &gate)
            #expect(counted.bound == nil, "\(rejected) rejected: \(String(describing: counted.bound))")
            worker.engine.faults.rejectedRays = rejected
            let bound = try await engine.probe(
                &worker, changes: Self.unboundedNode, parent: root.state, iterationLimit: 1_000, gate: &gate)
            #expect(bound == nil, "\(rejected) rejected: \(String(describing: bound))")
            let unused = worker.engine.faults.rejectedRays
            #expect(unused == 0, "\(rejected) rejected")

            let next = try await engine.solveNode(
                &worker, changes: Self.boundedNode, parent: node.state, cutoff: nil, iterationLimit: 1_000,
                gate: &gate)
            #expect(Self.kind(next) == "optimal", "\(rejected) rejected, next: \(Self.kind(next))")
            #expect(abs((Self.objective(next) ?? .nan) + 12) < 1e-9, "\(String(describing: Self.objective(next)))")
        }
    }

    /// A strong-branching probe of a child whose LP withdraws its claim gives no bound: not
    /// `+∞`, which would call the child infeasible, and not a number.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aProbeOfAWithdrawnClaimGivesNoBound(_ method: Simplex.Method) async throws {
        let engine = Simplex(method)
        var worker = engine.makeWorker(lp: Self.twoRows, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        for rejected in 0...2 {
            worker.faults.rejectedRays = rejected
            let counted = try await engine.countedProbe(
                &worker, changes: Self.unboundedNode, parent: root.state, iterationLimit: 1_000, gate: &gate)
            #expect(counted.bound == nil, "\(rejected) rejected: \(String(describing: counted.bound))")
            let status = worker.lastOutcome?.status
            #expect(
                status == (rejected == 2 ? .numericalFailure(Self.unverified) : .unbounded),
                "\(rejected) rejected: \(String(describing: status))")
            worker.faults.rejectedRays = rejected
            let bound = try await engine.probe(
                &worker, changes: Self.unboundedNode, parent: root.state, iterationLimit: 1_000, gate: &gate)
            #expect(bound == nil, "\(rejected) rejected: \(String(describing: bound))")
        }
        let left = worker.faults.rejectedRays
        #expect(left == 0)
    }

    // MARK: - Through the tree (closing review of the group, finding 4)

    /// min −x − 0.1·y with 2x + y ≤ 1, x binary and y in [0, 1]. The root LP is optimal with
    /// x = ½, so the search branches; the optimum is −0.1, at (0, 1).
    static let branching = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20). M1 reads x ≤ ½ from the row and rounds it to x ≤ 0:
    /// the root LP is then integral and the search never branches, which is what these tests
    /// need it to do. The model and the assertions are unchanged.
    static let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)

    static func isAFailure(_ status: SolveStatus) -> Bool {
        if case .numericalFailure = status { return true }
        return false
    }

    static func theSearchClaimsNoProof(_ status: SolveStatus, _ label: String) {
        #expect(status != .optimal && status != .infeasible, "\(label): \(status)")
    }

    static func theReasonNamesTheRay(_ status: SolveStatus, _ label: String) {
        guard case .numericalFailure(let reason) = status else {
            Issue.record("\(label): \(status)")
            return
        }
        #expect(reason.contains(unverified), "\(label): \(reason)")
    }

    /// What the model is, with the engine as it is: the search branches and finds −0.1.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theBranchingModelHasItsOptimum(_ method: Simplex.Method) async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(method), deterministic: true, presolveRules: Self.withoutM1
        ).solve(Self.branching)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(abs((analysis.objectiveValue ?? .nan) + 0.1) < 1e-9, "\(String(describing: analysis.objectiveValue))")
        #expect(analysis.nodesProcessed > 1, "\(analysis.nodesProcessed)")
    }

    /// §4.1: "Branch and bound treats the failure as it treats any failed node LP." A node LP
    /// that withdraws its claim on each of the tree's three attempts (rule L5) ends the search
    /// as a numerical failure: no node is dropped and nothing is called proven.
    ///
    /// A finding beside it, older than the group and the node's side of
    /// `UnverifiedRootClaimTests.findingTheReasonOfTheRootsFailureIsLost`: the reason the
    /// search gives is "a node LP hit its iteration limit three times", whatever the node LP's
    /// own reason was.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aNodeLPThatKeepsWithdrawingItsClaimEndsTheSearchAsAFailure(_ method: Simplex.Method) async throws {
        let engine = ClaimingNodes(inner: Simplex(method), rejected: 2)
        let analysis = try await BranchAndBound(engine: engine, deterministic: true, presolveRules: Self.withoutM1).solve(Self.branching)
        #expect(Self.isAFailure(analysis.status), "\(analysis.status)")
        Self.theSearchClaimsNoProof(analysis.status, "\(method)")
        withKnownIssue("a node LP's numerical failure is reported as an iteration limit, whatever its reason") {
            Self.theReasonNamesTheRay(analysis.status, "\(method)")
        }
    }

    /// A finding on `TreeSearch`, older than the group: a node LP that ends `.unbounded` beside
    /// an optimal root is dropped with a warning, its subtree counts as closed, and the search
    /// goes on to an answer it calls proven. Since STB-01.4 such a claim has a ray that passed
    /// the check under the node's bounds, which contradicts the root's optimum, and it is
    /// treated worse than a claim that was withdrawn (the test above). Here every node LP makes
    /// the claim, both children of the root are dropped, and the search answered `.optimal`
    /// with the objective 0, of a point a heuristic found, where the optimum is −0.1.
    ///
    /// No longer called proven since the repair of finding 4 of the closing review of group
    /// STB-03 (2026-12-08): a dropped node hands over no bound, the tree runs empty with
    /// nothing proven, and the answer is `.feasible(stoppedBy: .searchExhausted)` without a
    /// bound. The assertion stood under `withKnownIssue` until then and is unchanged; the
    /// wrapper failed by itself (`redgreen-stb03/finding-4-target-run.txt`). The node is still
    /// dropped where a withdrawn claim fails the search.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn(_ method: Simplex.Method) async throws {
        let engine = ClaimingNodes(inner: Simplex(method), rejected: 0)
        let analysis = try await BranchAndBound(engine: engine, deterministic: true, presolveRules: Self.withoutM1).solve(Self.branching)
        #expect(
            analysis.warnings.contains { $0.contains("a node LP was unbounded although the root LP was not") },
            "\(analysis.warnings)")
        Self.theSearchClaimsNoProof(analysis.status, "\(method)")
        #expect(analysis.status == .feasible(stoppedBy: .searchExhausted), "\(method): \(analysis.status)")
        #expect(analysis.objectiveValue == 0)
        #expect(analysis.bound == nil && analysis.gap == .infinity, "\(method): \(String(describing: analysis.bound))")
    }
}
