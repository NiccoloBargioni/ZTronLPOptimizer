#if !DEBUG
import Foundation
import Testing
import ZTronLPOptimizer

/// Findings of the check of 2026-12-09 (see `MIPLIB2017ExpertCheckTests`): each test states what
/// should hold and fails on the code as it stands, with no `withKnownIssue`. They are red on
/// purpose, in a suite of their own, so that `--filter MIPLIB2017ExpertCheckTests` stays green.
/// What should hold is taken from HiGHS 1.16.1 on the same files, not from the specification,
/// which promises none of it; each test says so. When the code is repaired a test moves into
/// `MIPLIB2017ExpertCheckTests`.
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017ExpertCheckFindingTests {
    typealias Check = MIPLIB2017ExpertCheckTests

    /// The root LP of `neos-3083784-nive` without scaling. HiGHS solves it with presolve and
    /// scaling off in 504 iterations, 0.01 s, to 0. Measured on 2026-12-09 in 120 s: the primal
    /// simplex never left phase 1 (149,091 iterations); the dual simplex stopped at the limit
    /// after 81,503 iterations and 13,786 refactorizations. 30 s each here.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theRootLPOfNiveIsSolvedWithoutScaling(method: Simplex.Method) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Check.nive))
        let result = try await Simplex(method, scaling: .none).solve(lp, context: Check.context(seconds: 30))
        let counts = "\(result.iterations) iterations, \(result.phase1Iterations) in phase 1, \(result.refactorizations) refactorizations"
        print("expert check finding, unscaled \(method): status \(result.status), objective \(String(describing: result.objectiveValue)), \(counts)")
        #expect(result.status == .optimal, "\(method) without scaling: \(result.status), HiGHS optimal in 504 iterations")
        if let objective = result.objectiveValue, result.status == .optimal {
            #expect(abs(objective) <= 1e-6)
        }
    }

    /// The default dual simplex's point on the node of the sweep's failure misses row R1805 by
    /// 0.074, about 1e4 times the row's rounding floor (7.6e-6). §4.3 refines toward the floor,
    /// and §11 accepts "absolute row violation ≤ max(1e-6, the floor)" for four named instances;
    /// reading that acceptance for this one too is mine, not the specification's. The primal
    /// simplex and the dual simplex with equilibration reach 1e-16 on the same node, and HiGHS
    /// returns a feasible point.
    @Test func theDualSimplexPointOnTheNodeIsAtTheFloor() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Check.nive))
        let node = try Check.niveNode(lp).lp
        let result = try await Simplex(.dual).solve(node, context: Check.context(seconds: 60))
        let x = try #require(result.primal)
        let worst = try #require(MIPLIB2017StabilityTests.worstRow(of: node, at: x))
        print("expert check finding, node point: row \(node.names.row(worst.row)), excess \(worst.excess), floor \(worst.floor)")
        #expect(worst.excess <= max(Violation.reportThreshold, worst.floor),
            "row \(node.names.row(worst.row)) missed by \(worst.excess), floor \(worst.floor)")
    }

    /// The instances where the search found no point in 30 s with the heuristics on or off,
    /// with when HiGHS found its first point, at the root each time (source letter of its log):
    /// `10teams` 0.7 s (sub-MIP, and optimal at the root), `aflow30a` 0.9 s (sub-MIP), `dsbmip`
    /// 0.2 s (randomized rounding), `acc-tight2` 0.1 s (feasibility jump), `neos-3083784-nive`
    /// 0.1 s (randomized rounding). `30n20b8` is left out: HiGHS needed 23.9 s there.
    static let noIncumbentCases = ["10teams", "aflow30a", "dsbmip", "acc-tight2", "neos-3083784-nive"]

    /// Branch and bound, the root only (`nodeLimit: 1`), default heuristics, 30 s: a point is
    /// found. The expert's suggestion was "a simple rounding or diving heuristic at the root";
    /// the package has both, and on 2026-12-09 they changed nothing on these five (nodes and LP
    /// iterations within 1% with `.none`, no incumbent either way).
    @Test(arguments: noIncumbentCases)
    func aRootHeuristicFindsAPoint(name: String) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(name))
        let result = try await BranchAndBound(engine: Simplex(.dual), nodeLimit: 1)
            .solve(lp, context: Check.context(seconds: 30))
        let analysis = result
        print("expert check finding, root heuristics, \(name): status \(result.status), objective \(String(describing: result.objectiveValue)), \(analysis.nodesProcessed) nodes, \(analysis.lpIterations) LP iterations, incumbents \(analysis.incumbentHistory.map { "\($0.source) \($0.objective)" })")
        #expect(result.primal != nil, "\(name): no point at the root, status \(result.status)")
    }

    /// The same on `10teams` with a dive of 200,000 LP iterations and depth 100,000 instead of
    /// 500 and 50: still no point on 2026-12-09 (30 s, six instances, none found one). The dive
    /// fixes one column a solve, never backtracks, and ends at its first infeasible LP.
    @Test func aLongDiveFindsAPointAtTheRootOf10teams() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("10teams"))
        let heuristics = Heuristics(divingMaxDepth: 100_000, divingIterationLimit: 200_000)
        let result = try await BranchAndBound(engine: Simplex(.dual), heuristics: heuristics, nodeLimit: 1)
            .solve(lp, context: Check.context(seconds: 30))
        let analysis = result
        print("expert check finding, long dive, 10teams: status \(result.status), \(analysis.lpIterations) LP iterations, incumbents \(analysis.incumbentHistory.map { "\($0.source) \($0.objective)" })")
        #expect(result.primal != nil, "10teams: no point at the root with a long dive, status \(result.status)")
    }
}
#endif
