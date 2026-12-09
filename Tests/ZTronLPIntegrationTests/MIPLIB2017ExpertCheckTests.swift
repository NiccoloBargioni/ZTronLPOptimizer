#if !DEBUG
import Foundation
import Testing
import ZTronLPOptimizer

/// Confirmations of the check of 2026-12-09, run on an outside expert's advice: run the root LP
/// of `neos-3083784-nive` alone and compare it with HiGHS, look at scaling, tolerances and
/// refactorization, and see what the primal heuristics do. Each test here is green on the code
/// as it stands; the findings of the same check are red in `MIPLIB2017ExpertCheckFindingTests`.
///
/// Reference values are HiGHS 1.16.1 (Homebrew), measured the same day on the same files:
/// root LP 0 (63 iterations with presolve, 417 without, 504 without presolve and scaling);
/// the node with `C1792` fixed to 1, the path of the sweep's numerical failure, 4538 (64
/// iterations). The probe, its logs and HiGHS's logs are in
/// `.corpora/miplib2017/expert-check-2026-12-09/`.
///
/// Release builds only, as the other MIPLIB suites; every test is skipped when
/// `.corpora/miplib2017/collection.zip` is absent.
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017ExpertCheckTests {
    /// The LP engines of the package, by name.
    enum Engine: String, CaseIterable, CustomStringConvertible {
        case primalSimplex, dualSimplex, interiorPoint
        var description: String { rawValue }

        func solve(_ lp: CompiledLP, context: SolveContext) async throws -> any SolutionAnalysis {
            switch self {
            case .primalSimplex: return try await Simplex(.primal).solve(lp, context: context)
            case .dualSimplex: return try await Simplex(.dual).solve(lp, context: context)
            case .interiorPoint: return try await InteriorPoint().solve(lp, context: context)
            }
        }
    }

    static let nive = "neos-3083784-nive"
    /// The node budget of `BranchAndBound` for this model: max(1000, 10·(m + n)), m = 2836,
    /// n = 4779 (`BranchAndBound.swift`, `nodeIterationLimit`).
    static let nodeBudget = 76_150

    static func context(seconds: Double) -> SolveContext {
        var context = SolveContext()
        context.timeLimit = seconds
        context.threads = 2
        context.memoryBudgetBytes = 4096 * 1_048_576
        return context
    }

    /// `neos-3083784-nive` with column `C1792` fixed to 1: the node of the sweep's
    /// `numericalFailure` ("a node LP hit its iteration limit three times, the last from the
    /// root basis; path: C1792 in [1.0, 1.0]").
    static func niveNode(_ lp: CompiledLP) throws -> (lp: CompiledLP, column: Int) {
        let column = try #require(lp.names.columns.firstIndex(of: "C1792"))
        var xl = lp.xl, xu = lp.xu
        xl[column] = 1
        xu[column] = 1
        return (lp.withColumnBounds(xl: xl, xu: xu), column)
    }

    /// The root LP alone, each engine with its defaults: optimal 0, HiGHS's value.
    @Test(arguments: Engine.allCases)
    func theRootLPOfNiveHasTheOptimumHiGHSFinds(engine: Engine) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let result = try await engine.solve(lp, context: Self.context(seconds: 60))
        print("expert check, root LP, \(engine): status \(result.status), objective \(String(describing: result.objectiveValue)), \(result.seconds) s")
        #expect(result.status == .optimal)
        let objective = try #require(result.objectiveValue)
        #expect(abs(objective - 0) <= 1e-6, "\(engine): \(objective), HiGHS 0")
    }

    /// The node LP of the sweep's failure, solved cold by each engine: optimal 4538, HiGHS's
    /// value. Cold, the node takes 425 to 1105 simplex iterations (measured), far under the node
    /// budget of 76,150 the search exceeded three times.
    @Test(arguments: Engine.allCases)
    func theNodeLPOfTheSweepsFailureHasTheOptimumHiGHSFinds(engine: Engine) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let node = try Self.niveNode(lp).lp
        let result = try await engine.solve(node, context: Self.context(seconds: 60))
        print("expert check, node C1792 = 1, \(engine): status \(result.status), objective \(String(describing: result.objectiveValue)), \(result.seconds) s")
        #expect(result.status == .optimal)
        let objective = try #require(result.objectiveValue)
        #expect(abs(objective - 4538) <= 1e-6 * 4538, "\(engine): \(objective), HiGHS 4538")
    }

    /// The node started as the search starts it: the dual simplex from the root's basis with the
    /// one bound change (`WarmStart.incremental`), under the node budget. On the tree of the
    /// sweep (2026-11-26) the search exceeded that budget three times on this node; on the code
    /// as it stands the warm start solves it within the budget. Presolve off on both runs, so that
    /// the root's basis is a basis of the node's problem; the search does not presolve its nodes.
    @Test func aStartFromTheRootBasisSolvesTheNodeWithinTheNodeBudget() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let (node, column) = try Self.niveNode(lp)
        let root = try await Simplex(.dual, presolve: false).solve(lp, context: Self.context(seconds: 60))
        #expect(root.status == .optimal)
        var context = Self.context(seconds: 60)
        context.warmStart = .incremental(
            parent: root.basis, changes: [BoundChange(column: Int32(column), lower: 1, upper: 1)])
        let warm = try await Simplex(.dual, maxIterations: Self.nodeBudget, presolve: false).solve(lp, context: context)
        let cold = try await Simplex(.dual, presolve: false).solve(node, context: Self.context(seconds: 60))
        print("expert check, warm node: status \(warm.status), objective \(String(describing: warm.objectiveValue)), \(warm.iterations) iterations (cold \(cold.iterations)), \(warm.refactorizations) refactorizations, \(warm.seconds) s")
        #expect(warm.status == .optimal)
        #expect(warm.iterations <= Self.nodeBudget)
        let objective = try #require(warm.objectiveValue)
        #expect(abs(objective - 4538) <= 1e-6 * 4538, "warm: \(objective), HiGHS 4538")
    }

    /// Branch and bound on `neos-3083784-nive` with each node engine of the sweep, for 20 s: not a
    /// numerical failure. The sweep's runs of 2026-11-26 failed so after 1.5 s with the default
    /// engine; on the code as it stands both run to their limit (250 nodes in 60 s, measured).
    /// The search runs on two threads, so its order of nodes is not fixed: this is one run.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func branchAndBoundOnNiveIsNotANumericalFailure(method: Simplex.Method) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let result = try await BranchAndBound(engine: Simplex(method)).solve(lp, context: Self.context(seconds: 20))
        let nodes = result.nodesProcessed
        print("expert check, B&B \(method): status \(result.status), \(nodes) nodes, \(result.seconds) s")
        if case .numericalFailure(let text) = result.status {
            Issue.record("B&B \(method) on \(Self.nive): numerical failure: \(text)")
        }
    }

    /// Why the reference optimum 0 is out of the search's reach: the root LP's point is integral
    /// within the integrality tolerance (1e-6), but 270 rows of the model have coefficients of
    /// 1e10, so an integer column at 5e-10 moves such a row by 5. The point with its integer
    /// columns rounded misses a row by more than 1, so the search may not accept it
    /// (`IncumbentRule`). HiGHS, which rounds as well, had the incumbent 27,851 and the bound
    /// 6,669 after 120 s. Demonstration: green while the model and the tolerance are as they are.
    @Test func demonstration_theRootPointOfNiveIsIntegralWithinTheToleranceAndItsRoundingMissesARow() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let result = try await Simplex(.primal).solve(lp, context: Self.context(seconds: 60))
        let x = try #require(result.primal)
        var fraction = 0.0
        var rounded = x
        for j in lp.integerColumns {
            fraction = max(fraction, abs(x[Int(j)] - x[Int(j)].rounded()))
            rounded[Int(j)] = x[Int(j)].rounded()
        }
        let miss = lp.maxViolation(at: rounded)
        print("expert check, root point: largest fraction \(fraction), rounded point misses rows by \(miss.rows), bounds by \(miss.bounds)")
        #expect(fraction <= Tolerances.default.integrality)
        #expect(miss.rows > 1)
    }

    /// §4.3: the dual simplex's point on the node misses row R1805 by 0.074 in absolute terms
    /// (measured), within the relative rule (the row has terms of 1e10) and above the row's
    /// rounding floor (7.6e-6); the record carries the warning naming the row, as §4.3 asks.
    /// Whether the point should reach the floor is the finding
    /// `MIPLIB2017ExpertCheckFindingTests.theDualSimplexPointOnTheNodeIsAtTheFloor`.
    @Test func theDualSimplexPointOnTheNodeAboveTheFloorIsNamedByAWarning() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let node = try Self.niveNode(lp).lp
        let result = try await Simplex(.dual).solve(node, context: Self.context(seconds: 60))
        let worst = result.primal.flatMap { MIPLIB2017StabilityTests.worstRow(of: node, at: $0) }
        print("expert check, node point: worst row \(worst.map { node.names.row($0.row) } ?? "-"), excess \(worst?.excess ?? .nan), floor \(worst?.floor ?? .nan), warnings \(result.warnings)")
        let byWarning = MIPLIB2017StabilityTests.checkRecord(result, of: node, name: "\(Self.nive) C1792 = 1")
        #expect(byWarning, "the point is at the floor now: the finding test should be green, and this one moved")
    }

    /// The expert asked whether the engine refactorizes when the basis drifts. It does: on the
    /// root LP without scaling, where the dual simplex drifts, it refactorized 13,786 times in
    /// 81,503 iterations in 120 s (measured). Here 10 s: at least one refactorization per 20
    /// iterations. With scaling the same LP needs 10 in 431 iterations.
    @Test func theDualSimplexRefactorizesOftenWhereItDriftsWithoutScaling() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(Self.nive))
        let result = try await Simplex(.dual, scaling: .none).solve(lp, context: Self.context(seconds: 10))
        print("expert check, unscaled dual: status \(result.status), \(result.iterations) iterations, \(result.refactorizations) refactorizations")
        #expect(result.iterations > 0)
        #expect(result.refactorizations * 20 >= result.iterations)
    }

    /// Why the diving heuristic does nothing on `10teams`: one dive may spend 500 LP iterations
    /// (`Heuristics.default.divingIterationLimit`), and a node of the search spends more than
    /// that (1,627 a node in §2 of the specification; 1,600 measured on 2026-12-09), so a dive
    /// ends after its first solve. Measured with the heuristics off, 10 s.
    @Test func demonstration_aNodeOf10teamsSpendsMoreThanTheWholeDivingBudget() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("10teams"))
        let result = try await BranchAndBound(engine: Simplex(.dual), heuristics: .none)
            .solve(lp, context: Self.context(seconds: 10))
        let analysis = result
        let perNode = Double(analysis.lpIterations) / Double(max(1, analysis.nodesProcessed))
        print("expert check, 10teams: \(analysis.nodesProcessed) nodes, \(analysis.lpIterations) LP iterations, \(perNode) a node")
        #expect(analysis.nodesProcessed > 0)
        #expect(perNode > Double(Heuristics.default.divingIterationLimit))
    }
}
#endif
