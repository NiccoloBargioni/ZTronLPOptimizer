import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The fourth repair pass of the search (2026-12-23): green, for each repair one test that healthy
// input is treated as before and one that the defect is gone, and the corrected twins of older
// tests whose expectation a repair made wrong. What is open is in
// `SearchRepair4FindingTests.swift`.

private let inf = Double.infinity

/// What the engine of a search was asked for: a search runs one root, so a second root is a second
/// search, and a solve of its own is one the search asked for beside its nodes.
private actor Asked {
    private(set) var roots = 0
    private(set) var solves = 0
    func root() -> Int {
        roots += 1
        return roots
    }
    func solve() { solves += 1 }
}

/// `Simplex`, with its roots and its own solves counted.
private struct CountingSimplex: NodeLPStrategy {
    let inner: Simplex
    let asked = Asked()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        await asked.solve()
        return try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        _ = await asked.root()
        return try await inner.solveRoot(&w, gate: &gate)
    }
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// An engine whose root, nodes and whole solves the test gives.
private struct GivenEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}
    /// The k-th root of the run, from 1.
    let root: @Sendable (Int, inout WorkGate) async throws -> NodeLPResult<Int>
    var node: @Sendable ([BoundChange]) -> NodeLPResult<Int> = { _ in .init(outcome: .infeasible, state: 0, iterations: 1) }
    var whole: @Sendable (CompiledLP) -> SolveRecord = { _ in SolveRecord(status: .infeasible) }
    let asked = Asked()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await asked.solve()
        return whole(problem)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        try await root(await asked.root(), &gate)
    }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { node(changes) }
    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord { SolveRecord(status: .optimal) }

    static func optimal(_ objective: Double, _ x: [Double], _ d: [Double], checked: Double?) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: d), state: 0, iterations: 1, dualBound: checked)
    }
}

/// Models 50 and 782 of `FinalCheckRepairFindingTests`, whose own copies are private to it.
private enum WideRootModels {
    static var model50: CompiledLP {
        NodePropagationTests.problem(
            c: [-4.579, 0.457, 4.648, 0.313, -0.323, -0.762, -0.848], xl: [0, 0, 0, 0, 0, 0, 0],
            xu: [2, 3, 0.010370176, 0.0670178, 2, 0.11714526000000001, 1949.4972], integers: [0, 1, 4],
            rows: [
                ([(0, 7995.4), (3, -0.027792), (6, -582.24)], -inf, -352958.52965563664),
                ([(0, 0.062981), (1, -645.87), (2, -0.0067474), (3, -550.9699999999999), (4, -300.17), (5, 27386.0)],
                 -inf, -572.2167138013649),
                ([(0, 55525.0), (1, 5.9935), (3, 70047.0), (4, 0.04458), (6, -363.14000000000004)], -inf, -142157.9636456768),
                ([(1, 0.18018), (2, -0.03772), (3, -60842.0), (4, -4.9333), (5, -8.1411), (6, 9165.0)],
                 5681216.164209872, 5681216.164209872),
                ([(0, -2291.2), (1, -31264.0), (2, 0.000374), (3, 20591.0), (5, -5268.000000000001), (6, 0.001145)],
                 -inf, -33447.915216001915),
                ([(1, 45.503), (2, 83836.0), (3, 3.2687), (4, 50151.0), (5, 34715.0)], -inf, 50699.00605260051),
                ([(0, 0.0070434), (1, -0.39812000000000003), (4, 0.40815)], 0.01707339999999996, 0.01707339999999996),
                ([(3, -187.57), (5, 0.12897)], -1.6323859665265004, -1.6323859665265004),
            ])
    }

    static var model782: CompiledLP {
        NodePropagationTests.problem(
            c: [-2.758, 3.495, 0.548, -2.709, 1.055, -3.177, -2.278], xl: [0, 0, 0, 0, 0, 0, 0],
            xu: [4, 0.014321023, 0.016005113, 1, 1.1957477, 1150.9687, 101.17989999999999], integers: [0, 3],
            rows: [
                ([(0, 8821.9), (1, 0.05372), (3, 806.41), (5, 7.2034), (6, -0.88752)], -inf, 9007.49909492841),
                ([(1, -0.023645), (4, 0.065394)], -inf, 0.12952312914279543),
                ([(4, -7.2637)], -inf, -3.1013536708288294),
                ([(0, -0.059303999999999996), (2, -0.68626), (6, -0.0012485)], -0.12991476486309325, -0.12991476486309325),
                ([(2, -0.0017876), (3, 14.000000000000002), (5, 0.085527)], 112.43889064918801, 112.43889064918801),
                ([(1, -798.0), (3, 0.076206), (6, 0.018157000000000003)], -inf, -3.2293499150000002),
                ([(1, 0.0042328), (2, 891.25), (4, 2510.0), (5, 4.0326), (6, 76109.0)], 7708348.396744024, 7708348.396744024),
                ([(4, -0.0085688), (5, -8.6155)], -inf, -9055.795673324592),
            ])
    }
}

@Suite struct SearchRepair4Tests {
    // MARK: A root relaxation that falls for ever

    /// The loop of `ThinFallSearchFindingTests.aModelThatFallsForEverIsNotGivenABound`: min
    /// -19.5·x1 + q·(x2 + x3 + x4) with x1 = x2 = x3 = x4 = 1 + `entry`·x5. With q = 6.5 - 2^-26 it
    /// falls by 3·2^-26 for each unit of x1, for ever; with q = 6.5 + 2^-26 it rises.
    private static func loop(_ entry: Double, falls: Bool = true, integer: Bool = true) -> CompiledLP {
        let q = falls ? 6.5 - 0x1p-26 : 6.5 + 0x1p-26
        return denseMIP(
            c: [-19.5, q, q, q, 0],
            rows: [[1, 0, 0, -1, 0], [0, 1, 0, 0, -entry], [0, -1, 1, 0, 0], [0, 0, -1, 1, 0]], rl: [0, 1, 0, 0],
            ru: [0, 1, 0, 0], integer: integer ? [0, 1, 2, 3, 4] : [])
    }

    /// The model of `aModelWhoseFallNoEngineSeesIsNotGivenABound`, with a fall of 7.2e-7.
    private static func pair(integer: Bool = true) -> CompiledLP {
        denseMIP(
            c: [-19.5, 19.5 - 3 * 0x1p-22, 1], rows: [[1, -1, 0], [0, 1e8, 1]], rl: [0, 0], ru: [0, inf],
            integer: integer ? [0, 1, 2] : [])
    }

    /// Whether `ray` proves the relaxation of one of these models unbounded beside a point, in
    /// numbers that do not round: whole, not negative, along the rows, and falling.
    private static func isExactRay(_ ray: [Double]?, of lp: CompiledLP) -> Bool {
        guard let ray, ray.count == lp.n, ray.allSatisfy({ $0 >= 0 && $0 == $0.rounded() && $0 < 0x1p20 }) else { return false }
        let along = lp.a.multiply(ray)
        return (0..<lp.m).allSatisfy { along[$0] == 0 || (lp.ru[$0] == inf && along[$0] > 0) } && lp.objective(at: ray) < 0
    }

    /// The defect: the root run calls these relaxations solved, with reduced costs inside its
    /// tolerance, and the search answered `.optimal` or `.feasible` with a finite bound. The bound
    /// rests on how far out a column without a bound is read, so the engine solves the relaxation
    /// once by its own means, and its "unbounded" comes with an exact ray: the model has a point, so
    /// it is `.unbounded` (§9.5), with the point, the ray in the root analysis and no bound. HiGHS
    /// 1.16.1 answers so at tolerances of 1e-9.
    @Test(arguments: [3.0, 4, 8, 16, 0]) func aModelWhoseRelaxationFallsForEverIsUnbounded(_ entry: Double) async throws {
        for integer in [true, false] {
            let lp = entry == 0 ? Self.pair(integer: integer) : Self.loop(entry, integer: integer)
            func check<A: SolutionAnalysis>(_ name: String, _ answer: BranchAndBoundAnalysis<A>, ray: [Double]?) {
                let label = "entry \(entry), integer \(integer), \(name)"
                #expect(answer.status == .unbounded, "\(label): \(answer.status)")
                #expect(answer.bound == nil && answer.gap == nil, "\(label): bound \(answer.bound ?? .nan)")
                #expect(answer.primal.map { IncumbentRule.admits($0, on: lp, feasibility: 1e-7) } == true, "\(label)")
                #expect(Self.isExactRay(ray, of: lp), "\(label): \(ray ?? [])")
                #expect(answer.warnings.contains { $0.contains("prove the model unbounded") } == integer, "\(label): \(answer.warnings)")
            }
            let primal = try await BranchAndBound().solve(lp)
            check("primal", primal, ray: primal.root.primalRay)
            let dual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
            check("dual", dual, ray: dual.root.primalRay)
            let reduce = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
            check("reduce", reduce, ray: reduce.root.primalRay)
            let interior = try await BranchAndBound(engine: InteriorPoint(), deterministic: true).solve(lp)
            check("interior point", interior, ray: interior.root.crossover?.primalRay ?? interior.root.presolveRay)
        }
    }

    /// What is no proof stays none, and what is healthy keeps its optimum. The loop that rises has
    /// its optimum at x5 = 0. The loop held by one more row, x1 ≤ 10^12 in the entry 10^-12, has a
    /// floor, and no exact ray: nothing is called unbounded. The loop at entry 1 falls by less than the
    /// dual tolerance for each unit of its columns: the engine takes that cost for none, as HiGHS
    /// 1.16.1 does at its default tolerances (`Optimal`, -4.47e-8; `Unbounded` at 1e-9), and the search
    /// answers with it. `aModelThatFallsForEverIsNotGivenABound` asks for more at entry 1 and is red.
    @Test func withoutAProvedRayNothingIsCalledUnbounded() async throws {
        for method in [Simplex.Method.primal, .dual] {
            for entry in [1.0, 3, 8, 16] {
                let rising = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(Self.loop(entry, falls: false))
                #expect(rising.status == .optimal, "\(method), \(entry): \(rising.status)")
                #expect(rising.primal == [1, 1, 1, 1, 0] && abs(rising.objectiveValue ?? inf) < 1e-6, "\(method), \(entry)")
                let loop = Self.loop(entry)
                let held = CompiledLP(
                    a: SparseCSC.fromTriplets(
                        rows: loop.m + 1, cols: loop.n,
                        (0..<loop.n).flatMap { j in
                            (loop.a.colStart[j]..<loop.a.colStart[j + 1]).map { (row: Int(loop.a.rowIndex[$0]), col: j, value: loop.a.values[$0]) }
                        } + [(row: loop.m, col: 0, value: 1e-12)]),
                    c: loop.c, xl: loop.xl, xu: loop.xu, rl: loop.rl + [-inf], ru: loop.ru + [1], integerColumns: loop.integerColumns)
                let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(held)
                #expect(answer.status != .unbounded && answer.status != .infeasibleOrUnbounded, "\(method), \(entry): \(answer.status)")
                #expect(answer.primal != nil, "\(method), \(entry): \(answer.status)")
            }
            let thin = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(Self.loop(1))
            #expect(thin.status == .optimal, "\(method): \(thin.status)")
        }
    }

    /// Healthy input pays nothing: 160 searches of models with an optimum ask the engine for one
    /// root and for no solve of its own, so neither the look at a root that falls nor the second
    /// search for a better point runs in them. (That they are what they were to the last bit is
    /// `SearchRepairTests.theSearchesOfHealthyModelsAreUnchanged`.)
    @Test func aHealthySearchSolvesItsRootOnce() async throws {
        for method in [Simplex.Method.primal, .dual] {
            for seed in UInt64(1)...40 {
                for lp in [
                    InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 2),
                    InstanceGenerator.randomMILP(
                        rows: 6, columns: 18, seed: seed, integerFraction: 0.6, upper: 3, integralData: false),
                ] {
                    let engine = CountingSimplex(inner: Simplex(method))
                    let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
                    #expect(answer.status == .optimal, "\(method), seed \(seed): \(answer.status)")
                    #expect(await engine.asked.roots == 1, "\(method), seed \(seed)")
                    #expect(await engine.asked.solves == 0, "\(method), seed \(seed)")
                }
            }
        }
    }

    /// The corrected twin of `UnboundedClaimRootTwinTests.branchAndBoundKeepsATrueClaimOfItsRoot`,
    /// which asks for `.infeasibleOrUnbounded` with an integer column because the search asked
    /// `rayCheck` once more for a ray the engine had proved in whole numbers. It takes that proof
    /// now, and x = 0 is a point: these models are unbounded, with and without an integer column.
    @Test func aRayProvedInWholeNumbersIsAProofForTheSearch() async throws {
        let models: [(c: Double, k: Double, equality: Bool)] = [
            (1e-5, 1e3, true), (1e-5, 1e3, false), (1e-3, 1e5, true), (0.05, 1e6, true),
        ]
        for (c, k, equality) in models {
            for integer in [[], [1]] as [[Int]] {
                let lp = denseMIP(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : inf], integer: integer)
                let label = "cost \(c), ratio \(k), integer \(integer)"
                let primal = try await BranchAndBound().solve(lp)
                let dual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
                let interior = try await BranchAndBound(engine: InteriorPoint()).solve(lp)
                for (name, status, point) in [
                    ("primal", primal.status, primal.primal), ("dual", dual.status, dual.primal),
                    ("interior point", interior.status, interior.primal),
                ] {
                    #expect(status == .unbounded, "\(label), \(name): \(status)")
                    #expect(point.map { IncumbentRule.admits($0, on: lp, feasibility: 1e-7) } == true, "\(label), \(name)")
                }
                for answer in [primal, dual] {
                    #expect(answer.root.primalRay == [1, k], "\(label): \(answer.root.primalRay ?? [])")
                    #expect(!answer.warnings.contains { $0.contains("does not pass the check") }, "\(label): \(answer.warnings)")
                }
            }
        }
    }

    // MARK: A point that only the final check's rule takes

    /// The defect (`SearchRepair4FindingTests.anOptimalAnswerIsTheOptimumOfOneOfTheTwoRules`): the
    /// point stays the answer, with its event and the bound of the tree, and is not called optimal,
    /// because a second search finds a better one of its kind. The answer says so in one warning.
    @Test(arguments: [(34, Simplex.Method.primal), (34, .dual), (128, .primal)])
    func aBetterPointOfTheWiderRuleTakesTheWordAwayAndLeavesThePoint(_ number: Int, _ method: Simplex.Method) async throws {
        let (lp, optimum, witness) = CancelLeafModels.model(number)
        let engine = CountingSimplex(inner: Simplex(method))
        let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
        #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(method): \(answer.status)")
        let point = try #require(answer.primal)
        #expect(!IncumbentRule.admits(point, on: lp, feasibility: 1e-7) && FinalCheck.isAcceptedByTheChecker(point, on: lp))
        let (value, bound) = (try #require(answer.objectiveValue), try #require(answer.bound))
        #expect(bound <= value && value < optimum && lp.objective(at: witness) < value, "\(method): \(bound), \(value)")
        #expect(answer.defenses.map(\.kind) == [.pointRulesDisagreed], "\(answer.defenses)")
        #expect(answer.warnings.filter { $0.contains("the point is not called optimal") }.count == 1, "\(answer.warnings)")
        #expect(await engine.asked.roots == 2, "\(method)")
    }

    /// The healthy side: where the second search finds nothing better, the word stays. The first two
    /// are the models of `aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch`, whose root is whole and
    /// optimal and misses one row by a few of the rule's units.
    @Test(arguments: [(50, -530.161128075), (782, -3888.53746684)])
    func aPointOfTheWiderRuleThatNothingBeatsIsOptimal(_ model: Int, _ optimum: Double) async throws {
        let lp = model == 50 ? WideRootModels.model50 : WideRootModels.model782
        for method in [Simplex.Method.primal, .dual] {
            let engine = CountingSimplex(inner: Simplex(method))
            let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
            #expect(answer.status == .optimal, "\(model), \(method): \(answer.status), \(answer.warnings)")
            #expect(abs((answer.objectiveValue ?? inf) - optimum) <= 1e-4 * abs(optimum), "\(model), \(method)")
            // Re-read on 2026-12-24 (specification v0.2 §13.17, item 92). Before: both models were
            // answered by a root point that only the final check's rule takes, with the defense
            // and a second search (2 roots). Since rule M1 gives the engine an end moved out by
            // what it is not known to, the root point of model 782 passes the rule for incumbents
            // itself: the same optimum, no defense, one root. Model 50 is as it was.
            let wider = model == 50
            #expect(answer.defenses.map(\.kind) == (wider ? [.pointRulesDisagreed] : []), "\(model), \(method): \(answer.defenses)")
            #expect(await engine.asked.roots == (wider ? 2 : 1), "\(model), \(method)")
            if !wider, let point = answer.primal {
                #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "\(model), \(method)")
            }
        }
    }

    /// The corrected twin of `SearchRepair3Tests.theSearchReturnsTheLeafThatTheCheckerAccepts`, which
    /// asks for `.optimal` in all three. The points are the same. HiGHS 1.16.1 on the models with
    /// every side widened by 0.95 of what the checker allows (tolerances 1e-9): 11.99996 for seed 52,
    /// -9.3241999 for 183 and -0.2988236 for 155. So the point of seed 52, worth 16.42, is not the
    /// best of its kind, and those of the other two are, within the gap.
    @Test(arguments: [
        (UInt64(52), 16.421269864795953, [Simplex.Method.primal, .dual], true, false),
        (183, -9.32418458764691, [.primal, .dual], true, true), (155, -0.2988060887731496, [.dual], false, true),
    ]) func theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs(
        seed: UInt64, leaf: Double, methods: [Simplex.Method], rules: Bool, optimal: Bool
    ) async throws {
        let (lp, _) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
        for method in methods {
            let answer = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: rules ? .all : []
            ).solve(lp)
            #expect(answer.status == (optimal ? .optimal : .feasible(stoppedBy: .searchExhausted)), "seed \(seed), \(method): \(answer.status)")
            let value = try #require(answer.objectiveValue)
            #expect(abs(value - leaf) <= 1e-7 * Swift.max(1, abs(leaf)), "seed \(seed), \(method): \(value)")
            #expect(FinalCheck.isAcceptedByTheChecker(try #require(answer.primal), on: lp))
            #expect(answer.defenses.map(\.kind) == [.pointRulesDisagreed], "seed \(seed), \(method): \(answer.defenses)")
        }
    }

    /// min x0 + 1.5·x1, x0 + x1 ≥ 0.5, x0 binary, x1 in [0, 5]: the leaf x0 = 0 has the optimum 0.75,
    /// and the engine gives it a point that misses the row by 3e-7, which the final check takes and
    /// the rule for incumbents does not. `second` is the root of the second search.
    private static func leafEngine(
        second: @escaping @Sendable (inout WorkGate) async throws -> NodeLPResult<Int>
    ) -> GivenEngine {
        let short = 0.5 - 3e-7
        return GivenEngine(
            root: { count, gate in
                if count > 1 { return try await second(&gate) }
                return GivenEngine.optimal(0.5, [0.5, 0], [0, 0.5, 1], checked: 0.5)
            },
            node: { changes in
                changes.contains { $0.column == 0 && $0.upper == 0 }
                    ? GivenEngine.optimal(1.5 * short, [0, short], [-0.5, 0, 1.5], checked: 1.5 * short)
                    : GivenEngine.optimal(1, [1, 0], [1, 1.5, 0], checked: 1)
            },
            whole: { _ in
                SolveRecord(status: .optimal, objectiveValue: 1.5 * short, primal: [0, short], reducedCosts: [-0.5, 0, 1.5])
            })
    }
    private static var leafModel: CompiledLP {
        denseMIP(c: [1, 1.5], rows: [[1, 1]], rl: [0.5], ru: [inf], xu: [1, 5], integer: [0])
    }

    /// Every end of the second search. Run empty it keeps the word, by its own root alone too where
    /// the bound of that is above what has to be beaten. An "infeasible" from its root contradicts
    /// the point in hand, which is one of the widened problem, and shows nothing; a root that did not
    /// finish shows nothing; a limit and a cancellation are the reason of the answer. In each of
    /// these the point and the bound of the first search stay.
    @Test func whatTheSecondSearchEndsWithDecidesTheWordOnly() async throws {
        let value = 1.5 * (0.5 - 3e-7)
        func answer(
            timeLimit: Double? = nil, _ second: @escaping @Sendable (inout WorkGate) async throws -> NodeLPResult<Int>
        ) async throws -> BranchAndBoundAnalysis<SolveRecord> {
            var context = SolveContext()
            context.timeLimit = timeLimit
            return try await BranchAndBound(
                engine: Self.leafEngine(second: second), branching: .mostFractional, heuristics: .none, deterministic: true,
                presolveRules: []
            ).solve(Self.leafModel, context: context)
        }
        @Sendable func root(_ bound: Double, _ x: [Double]) -> NodeLPResult<Int> { GivenEngine.optimal(bound, x, [0, 0.5, 1], checked: bound) }
        let ends: [(String, SolveStatus, BranchAndBoundAnalysis<SolveRecord>)] = [
            ("empty", .optimal, try await answer { _ in root(0.5, [0.5, 0]) }),
            ("closed at its root", .optimal, try await answer { _ in root(0.7499, [0.5, 0.2]) }),
            ("infeasible at its root", .feasible(stoppedBy: .searchExhausted),
             try await answer { _ in NodeLPResult(outcome: .infeasible, state: 0, iterations: 1) }),
            ("no end of its root", .feasible(stoppedBy: .searchExhausted),
             try await answer { _ in NodeLPResult(outcome: .limit, state: 0, iterations: 1) }),
            ("time", .feasible(stoppedBy: .timeLimit), try await answer(timeLimit: 1) { gate in
                while true {
                    try await gate.check()
                    try await Task.sleep(for: .milliseconds(5))
                }
            }),
            ("cancellation", .feasible(stoppedBy: .cancelled), try await Task {
                try await answer { gate in
                    withUnsafeCurrentTask { $0?.cancel() }
                    try await gate.check()
                    return root(0.5, [0.5, 0])
                }
            }.value),
        ]
        for (name, status, answer) in ends {
            #expect(answer.status == status, "\(name): \(answer.status), \(answer.warnings)")
            #expect(answer.primal == [0, 0.5 - 3e-7] && answer.objectiveValue == value, "\(name): \(answer.primal ?? [])")
            let bound = try #require(answer.bound, "\(name)")
            #expect(bound <= value && bound > value - 1.01e-4, "\(name): \(bound)")
            #expect(answer.warnings.contains { $0.contains("not called optimal") } == (status != .optimal), "\(name): \(answer.warnings)")
        }
    }

    /// `FinalCheck.widened` moves every finite side outward by what the checker allows a value to miss
    /// it by, and nothing else: a point is accepted on the problem exactly where the widened one
    /// holds it (`verification/lean/WiderRule.lean`, `accepted_iff_in_the_widened`), up to rounding.
    @Test func theWidenedProblemHoldsThePointsTheCheckerAccepts() async throws {
        let lp = denseMIP(
            c: [1, -2, 3], rows: [[1, 1, 0], [0, 1000, 1], [1, 0, -1]], rl: [-inf, -5e6, 0.25], ru: [4e3, inf, 0.25],
            xl: [0, -inf, -2e4], xu: [inf, 7, 5e3], integer: [1], sense: .maximize)
        let wide = FinalCheck.widened(lp)
        #expect(wide.sense == .maximize && wide.c == lp.c && wide.c0 == lp.c0 && wide.integerColumns == lp.integerColumns)
        #expect(wide.a.values == lp.a.values && wide.a.rowIndex == lp.a.rowIndex && wide.a.colStart == lp.a.colStart)
        for (from, to, sign) in [(lp.xl, wide.xl, -1.0), (lp.xu, wide.xu, 1), (lp.rl, wide.rl, -1), (lp.ru, wide.ru, 1)] {
            for (a, b) in zip(from, to) {
                let moved = a.isFinite ? sign * (b - a) / Swift.max(1, abs(a)) : (a == b ? 1e-6 : .nan)
                #expect(moved > 0.999e-6 && moved <= 1.0000001e-6, "\(a) became \(b)")
            }
        }
        for part in [0.9, 0.99, 1.01, 1.1] {
            let step = part * 1e-6
            // A row's equation, a bound at 0, a row's side of 4,000, a bound of 5,000, a side of -5,000,000.
            for point in [
                [0.25 + step, 0, 0], [-step, 0, -0.25], [3993 + 4000 * step, 7, 3992.75 + 4000 * step],
                [5000.25 + 5000 * step, -1001, 5000 + 5000 * step], [1000.25 - 5 * part, -5001, 1000 - 5 * part],
            ] {
                let missed = wide.maxViolation(at: point)
                #expect((missed.bounds <= 0 && missed.rows <= 0) == (part < 1), "\(part): \(point) misses \(missed)")
                #expect(FinalCheck.isAcceptedByTheChecker(point, on: lp) == (part < 1), "\(part): \(point)")
            }
        }
    }

    /// A search with an objective to beat (`BranchAndBound.objectiveToBeat`): it is what the search
    /// is without one where its optimum beats the objective by the gap, and by a step where the
    /// objective is integral; otherwise it is `.infeasible`, with the objective as its bound, and
    /// takes no point. In both senses.
    @Test func aSearchWithAnObjectiveToBeatFindsWhatBeatsIt() async throws {
        for (seed, integral) in [(UInt64(1), true), (2, true), (3, true), (1, false), (2, false), (3, false)] {
            let lp = integral
                ? InstanceGenerator.randomMILP(rows: 6, columns: 12, seed: seed, upper: 2)
                : InstanceGenerator.randomMILP(rows: 6, columns: 14, seed: seed, integerFraction: 0.6, upper: 3, integralData: false)
            let plain = try await BranchAndBound(gap: Gap(relative: 0, absolute: 1e-7), deterministic: true).solve(lp)
            let optimum = lp.internalObjective(at: try #require(plain.primal))
            for (add, beaten) in [(2.5, true), (1e-3, !integral), (0, false), (-1, false)] {
                var search = BranchAndBound(gap: Gap(relative: 0, absolute: 1e-7), deterministic: true)
                search.objectiveToBeat = optimum + add
                let answer = try await search.solve(lp)
                let label = "seed \(seed), integral \(integral), \(add)"
                if beaten {
                    #expect(answer.status == .optimal, "\(label): \(answer.status)")
                    #expect(abs(lp.internalObjective(at: answer.primal ?? []) - optimum) <= 1e-6 * Swift.max(1, abs(optimum)), "\(label)")
                } else {
                    #expect(answer.status == .infeasible && answer.primal == nil, "\(label): \(answer.status)")
                }
            }
        }
    }

    /// The search for a point behind an unbounded relaxation sets every cost to zero, and with them
    /// the objective to beat: worth 0, no point of max x - y, x >= y, 0 <= y <= 1, would beat one of
    /// -5 (in the minimization form), and the model, which has the point (0, 0) and the ray (1, 0),
    /// would be called infeasible.
    @Test func theSearchForAPointHasNoObjectiveToBeat() async throws {
        let lp = denseMIP(
            c: [1, -1], rows: [[1, -1]], rl: [0], ru: [inf], xu: [inf, 1], integer: [0, 1], sense: .maximize)
        var search = BranchAndBound(deterministic: true)
        search.objectiveToBeat = -5
        let answer = try await search.solve(lp)
        #expect(answer.status == .unbounded && answer.primal != nil, "\(answer.status)")
    }

    // MARK: C. One reading of a bound of an integer column

    /// The presolve keeps the whole values that the rule for incumbents admits
    /// (`PresolveWorkspace.integerSnap`): with every bound moved inward by 9e-8 a model has the
    /// same whole points under that rule, and the same optimum. Read at 1e-9 as before, every end
    /// value was rounded away. Moved by 0.4, past every tolerance, the end values are gone, and the
    /// optimum is that of the model without them.
    @Test(arguments: [Simplex.Method.primal, .dual]) func aBoundAHairOffAWholeNumberKeepsTheOptimum(_ method: Simplex.Method) async throws {
        func moved(_ lp: CompiledLP, by off: Double) -> CompiledLP {
            lp.withColumnBounds(xl: lp.xl.map { $0 + off }, xu: lp.xu.map { $0 - off })
        }
        var without = 0
        for seed in UInt64(1)...40 {
            let lp = InstanceGenerator.randomMILP(rows: 3, columns: 6, seed: seed, upper: 3)
            let optimum = try #require(bruteForce(lp))
            let hair = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(moved(lp, by: 9e-8))
            #expect(hair.status == .optimal, "seed \(seed): \(hair.status)")
            #expect(abs((hair.objectiveValue ?? inf) - optimum) <= 1e-6 * Swift.max(1, abs(optimum)), "seed \(seed)")
            let inner = bruteForce(moved(lp, by: 1))
            if inner.map({ abs($0 - optimum) > 1e-6 }) ?? true { without += 1 }
            let far = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(moved(lp, by: 0.4))
            #expect((far.status == .optimal) == (inner != nil), "seed \(seed): \(far.status)")
            if let inner { #expect(abs((far.objectiveValue ?? inf) - inner) <= 1e-6 * Swift.max(1, abs(inner)), "seed \(seed)") }
        }
        #expect(without >= 30, "the ends decide the optimum of \(without) of 40 models")
    }

    /// What that rounding cost: the default search called this model, 598 of the planted mixed family of
    /// the review of TRE-01, infeasible. Its second row asks x0 <= -1 - 9.0e-8 of an integer column of
    /// [-2, -1], the presolve made that x0 = -2, and no other point has that. The optimum -9.8410062902
    /// at x0 = -1, that of HiGHS 1.16.1 at its default tolerances and at 1e-9, misses the row by 6e-10.
    /// (Without the presolve's rules the search still calls it infeasible:
    /// `SearchRepair4FindingTests.aModelWithAPointIsNotInfeasibleWithoutThePresolvesRules`.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aRowAHairPastAWholeNumberMakesNoModelInfeasible(_ method: Simplex.Method) async throws {
        let lp = ReviewTRE01Step3.planted(seed: 598, mixed: true).lp
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let value = answer.objectiveValue ?? .nan
        #expect(answer.status == .optimal && abs(value + 9.8410062901908) <= 1e-6, "\(answer.status) \(value)")
    }

    // MARK: A limit in the second solve of a pure LP

    /// min 2·x, x in [0, 10], 3·x ≥ 3: the optimum is 2 at x = 1; the root's 0.9 misses the row by 0.3.
    private static func pureLP(_ whole: SolveRecord) async throws -> BranchAndBoundAnalysis<SolveRecord> {
        let engine = GivenEngine(
            root: { _, _ in GivenEngine.optimal(1.8, [0.9], [], checked: nil) }, whole: { _ in whole })
        return try await BranchAndBound(engine: engine).solve(
            denseMIP(c: [2], rows: [[3]], rl: [3], ru: [inf], xu: [10], integer: []))
    }

    /// The corrected twin of `FinalCheckRootTests.aWholeSolveThatIsNoBetterLeavesTheFailure`. Its nine
    /// records that answer nothing leave the failure as it was. Its two records of a solve that the
    /// clock stopped are no failure: the answer is the stop, with the point where the final check
    /// takes it, and without it where it does not. No bound comes with it: the root's engine gave
    /// none.
    @Test func aWholeSolveThatIsStoppedIsAStopAndTheOthersAreFailures() async throws {
        for whole in [
            SolveRecord(status: .optimal, objectiveValue: 1.8, primal: [0.9]), SolveRecord(status: .optimal, objectiveValue: 1.998, primal: [0.999]),
            SolveRecord(status: .optimal, objectiveValue: 2, primal: [.nan]), SolveRecord(status: .optimal, objectiveValue: 2, primal: [1, 1]),
            SolveRecord(status: .optimal, objectiveValue: 0, primal: []), SolveRecord(status: .optimal), SolveRecord(status: .unbounded),
            SolveRecord(status: .infeasibleOrUnbounded), SolveRecord(status: .numericalFailure("no")),
        ] {
            let answer = try await Self.pureLP(whole)
            #expect(answer.status == .numericalFailure(FinalCheck.failure) && answer.primal == nil, "\(whole.status): \(answer.status)")
            #expect(answer.finalChecks == 1 && answer.defenses.map(\.kind) == [.finalCheckFailed], "\(whole.status)")
        }
        for reason in [StopReason.timeLimit, .cancelled, .iterationLimit] {
            let kept = try await Self.pureLP(SolveRecord(status: .feasible(stoppedBy: reason), objectiveValue: 2, primal: [1]))
            #expect(kept.status == .feasible(stoppedBy: reason) && kept.primal == [1] && kept.objectiveValue == 2, "\(kept.status)")
            #expect(kept.bound == nil && kept.defenses.isEmpty, "\(kept.bound ?? .nan)")
            for whole in [
                SolveRecord(status: .noSolution(stoppedBy: reason)),
                SolveRecord(status: .feasible(stoppedBy: reason), objectiveValue: 1.8, primal: [0.9]),
            ] {
                let without = try await Self.pureLP(whole)
                #expect(without.status == .noSolution(stoppedBy: reason) && without.primal == nil, "\(whole.status): \(without.status)")
            }
        }
    }

    // MARK: Nodes that were dropped

    /// A search that dropped nodes and has no point ends as a failure that says how many it dropped
    /// (`SearchRepair3FindingTests.aSearchThatDroppedItsNodesIsNotInfeasible`); one that dropped none
    /// is `.infeasible` as before, and one that has a point keeps it, without a proof.
    @Test func aSearchWithoutAPointSaysWhatItDropped() async throws {
        let lp = Self.leafModel
        func search(_ node: @escaping @Sendable ([BoundChange]) -> NodeLPResult<Int>) async throws -> BranchAndBoundAnalysis<SolveRecord> {
            let engine = GivenEngine(
                root: { _, _ in GivenEngine.optimal(0.5, [0.5, 0], [0, 0.5, 1], checked: 0.5) }, node: node)
            return try await BranchAndBound(
                engine: engine, branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []
            ).solve(lp)
        }
        let unbounded = NodeLPResult<Int>(outcome: .unbounded, state: 0, iterations: 1)
        let infeasible = NodeLPResult<Int>(outcome: .infeasible, state: 0, iterations: 1)
        let dropped = try await search { _ in unbounded }
        guard case .numericalFailure(let message) = dropped.status else {
            Issue.record("\(dropped.status)")
            return
        }
        #expect(message.contains("2 nodes"), "\(message)")
        #expect((dropped.bound ?? -inf) <= 0.5 && dropped.primal == nil, "\(dropped.bound ?? .nan)")
        #expect(try await search { _ in infeasible }.status == .infeasible)
        let half = try await search { changes in
            changes.contains { $0.column == 0 && $0.upper == 0 } ? unbounded : GivenEngine.optimal(1, [1, 0], [1, 1.5, 0], checked: 1)
        }
        #expect(half.status == .feasible(stoppedBy: .searchExhausted) && half.primal == [1, 0], "\(half.status)")
    }

    // MARK: An unbounded LP has a point

    /// The point that goes with the `.unbounded` of an LP is one the final check takes, also where the
    /// engine's own is not: then the LP is solved once with every cost at zero, and an LP that has no
    /// point is `.infeasible`. Without an answer to that question the two are left open. Before, the
    /// answer was `.unbounded` without a point in all of these.
    @Test func theUnboundedAnswerOfAnLPIsAnsweredWithItsPoint() async throws {
        // min -x with x free above: 3·x ≥ 3. The second row of the other says x ≤ 0.
        let lp = denseMIP(c: [-1], rows: [[3]], rl: [3], ru: [inf], integer: [])
        let healthy = try await BranchAndBound().solve(lp)
        #expect(healthy.status == .unbounded && healthy.bound == nil && healthy.root.primalRay != nil, "\(healthy.status)")
        #expect(healthy.primal.map { FinalCheck.isAcceptedByTheChecker($0, on: lp) } == true, "\(healthy.primal ?? [])")
        #expect(healthy.warnings.isEmpty, "\(healthy.warnings)")

        let claim = NodeLPResult<Int>(outcome: .unbounded, state: 0, iterations: 1)
        for (name, second, status, point) in [
            ("a point", GivenEngine.optimal(0, [2], [0, 0], checked: 0), SolveStatus.unbounded, [2.0]),
            ("no point", NodeLPResult<Int>(outcome: .infeasible, state: 0, iterations: 1), .infeasible, nil),
            ("no answer", NodeLPResult<Int>(outcome: .limit, state: 0, iterations: 1), .infeasibleOrUnbounded, nil),
        ] as [(String, NodeLPResult<Int>, SolveStatus, [Double]?)] {
            let engine = GivenEngine(root: { count, _ in count == 1 ? claim : second })
            let answer = try await BranchAndBound(engine: engine).solve(lp)
            #expect(answer.status == status && answer.primal == point, "\(name): \(answer.status), \(answer.primal ?? [])")
            #expect(answer.bound == nil, "\(name)")
        }
    }

    /// Twin of `ReviewDEF04Step9ConfirmationTests.onlyAnAnswerWithAPointIsChecked`, of
    /// `ReviewUNB01Step4ConfirmationTests.aLinearProgramKeepsItsUnboundedAnswer` and of
    /// `ReviewMPR02GroupConfirmationTests.aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`,
    /// which hold that the `.unbounded` of an LP has no point: it has one, a point of the model, and
    /// the final check looks at it once. It is no incumbent: no entry, no event, and not the warning of
    /// a search that proved a mixed model unbounded. The LP is given as one, or is what the presolve
    /// of `.reduce` leaves of a model whose integer column it takes away.
    @Test func anUnboundedLPHasItsPointChecked() async throws {
        func check(_ name: String, _ lp: CompiledLP, _ answer: BranchAndBoundAnalysis<SimplexAnalysis>, along ray: [Double]) {
            #expect(answer.status == .unbounded && answer.root.status == .unbounded, "\(name): \(answer.status)")
            #expect(answer.objectiveValue == nil && answer.bound == nil && answer.incumbentHistory.isEmpty, "\(name)")
            #expect(answer.finalChecks == 1 && answer.defenses.isEmpty, "\(name): \(answer.finalChecks) checks, \(answer.defenses)")
            #expect(!answer.warnings.contains(BranchAndBound<Simplex>.unboundedProofWarning), "\(name): \(answer.warnings)")
            guard let x = answer.primal, x.count == lp.n else {
                Issue.record("\(name): no point")
                return
            }
            let further = zip(x, ray).map { $0 + 10 * $1 }
            #expect(IncumbentRule.admits(x, on: lp, feasibility: 1e-7) && IncumbentRule.admits(further, on: lp, feasibility: 1e-7), "\(name): \(x)")
            #expect(lp.internalObjective(at: further) < lp.internalObjective(at: x), "\(name)")
        }
        let given = denseMIP(c: [-1, 0], rows: [[1, -1]], rl: [-inf], ru: [2], integer: [])
        let strip = denseMIP(c: [-1, -1], rows: [[1, -1]], rl: [-1], ru: [1], integer: [])
        let left = ReviewMPR02GroupModels.unboundedBehindAFixedInteger
        for method in [Simplex.Method.primal, .dual] {
            check("\(method), an LP", given, try await BranchAndBound(engine: Simplex(method)).solve(given), along: [1, 1])
            let tap = EventTap()
            var context = SolveContext()
            context.progress = tap.callback
            check("\(method), a strip", strip, try await BranchAndBound(engine: Simplex(method)).solve(strip, context: context), along: [1, 1])
            let events = await tap.finish()
            #expect(!events.isEmpty && !events.contains { if case .newIncumbent = $0 { true } else { false } }, "\(method): \(events)")
            let reduced = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true).solve(left)
            check("\(method), what is left", left, reduced, along: [0, 1, 1])
        }
    }

    // MARK: A reduced search that dropped its only point

    /// Where a search on the reduced problem drops a candidate and ends without a point, the problem
    /// as given is searched once more, as with `.boundsOnly`, and that is the answer: the model of
    /// `ReviewMPR02GroupFindingTests.aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched`,
    /// whose optimum is -3.95. The answer counts the iterations of both and says what was dropped; a
    /// reduced search that drops nothing runs once.
    @Test func aReducedSearchThatEndsWithoutAPointIsRunAgainOnTheProblemAsGiven() async throws {
        let lp = ReviewMPR02GroupModels.droppedAtTheRoot
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        let engine = CountingSimplex(inner: Simplex(.primal))
        let answer = try await BranchAndBound(engine: engine, presolve: .reduce, deterministic: true).solve(lp)
        #expect(answer.status == .optimal && answer.primal == plain.primal && answer.bound == plain.bound, "\(answer.status)")
        #expect(answer.warnings.contains { $0.contains("dropped 1 candidate point ") }, "\(answer.warnings)")
        #expect(answer.lpIterations >= plain.lpIterations)
        #expect(await engine.asked.roots == 2)
        for seed in UInt64(1)...10 {
            let healthy = CountingSimplex(inner: Simplex(.primal))
            let other = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 2)
            #expect(try await BranchAndBound(engine: healthy, presolve: .reduce, deterministic: true).solve(other).status == .optimal)
            #expect(await healthy.asked.roots == 1, "seed \(seed)")
        }
    }

    /// Twin of `ReducedSearchTests.thePointOfTheKnownFindingIsNotReturned`, of
    /// `ReviewMPR02Step3ConfirmationTests.theWarningCountsTheDroppedCandidates` and of the mixed half of
    /// `theAdmissionIsAtTheSearchsFeasibilityTolerance` there, which ask for a numerical failure: every
    /// candidate of the reduced problem misses the model's first row, by 0.05 and by 1.5e-7, and is
    /// dropped. The model has an optimum, 0.5 + big * 5e-8, and that is the answer now. None of the
    /// dropped points is in it or in its history, and the warning counts them as before.
    @Test(arguments: [1e6, 3.0]) func aReducedSearchThatLostEveryCandidateReturnsTheOptimum(_ big: Double) async throws {
        let lp = ReviewPRE22Models.freedThenLoosened(big: big)
        let strategy = BranchAndBound(
            presolve: .reduce, gap: ReviewMPR02Step3ConfirmationTests.gap, deterministic: true)
        let byHand = try await ReviewMPR02Step3ConfirmationTests.searchByHand(
            strategy.rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances))
        #expect(byHand.refused > 1 && byHand.history.isEmpty, "\(byHand.refused) dropped")
        let answer = try await strategy.solve(lp)
        #expect(answer.status == .optimal && abs((answer.objectiveValue ?? inf) - (0.5 + big * 5e-8)) <= 1e-7, "\(answer.status)")
        #expect(answer.primal.map { IncumbentRule.admits($0, on: lp, feasibility: 1e-7) } == true, "\(answer.primal ?? [])")
        #expect(answer.incumbentHistory.allSatisfy { $0.objective >= 0.5 + big * 5e-8 - 1.1e-7 }, "\(answer.incumbentHistory)")
        let counted = BranchAndBound<Simplex>.droppedCandidatesWarning(byHand.refused)
        #expect(answer.warnings.filter { $0.contains("does not admit") } == [counted], "\(answer.warnings)")
    }

    // MARK: A node the engine ended at the cutoff

    /// The defect (`SearchRepair4FindingTests.aSearchAtAWideGapThatClosedEveryNodeIsOptimal`) and what
    /// it leaves alone, on given answers. The slack cutoff is 1.9: a checked bound a few units in the
    /// last place below it, or not quite one part in 1e9, reaches it, and the node hands over the
    /// cutoff; one further off hands over itself, as before. A step cutoff stands 2.5e-9 above the next
    /// better value, so nothing below it reaches it.
    @Test func aCheckedBoundARoundingBelowASlackCutoffReachesIt() async throws {
        func handedOver(_ below: Double, step: Double = 0) async throws -> (cut: Double, pruned: Double) {
            func search(_ bound: Double) async -> TreeSearch<ScriptedNodeEngine> {
                await ScriptedSearch.makeSearch(
                    ScriptedSearch.answering(.init(outcome: .cutoff, state: 0, iterations: 1, dualBound: bound)),
                    objectiveStep: step)
            }
            let cut = await search(0).currentCutoff()
            let expansion = try await ScriptedSearch.process(await search(cut - below), bound: 0.5)
            #expect(expansion.children.isEmpty)
            return (cut, expansion.pruned)
        }
        for below in [-1, 0, 4.4e-16, 1.8e-9] {
            let (cut, pruned) = try await handedOver(below)
            #expect(pruned == cut && abs(cut - 1.9) < 1e-15, "\(below) below: \(pruned)")
        }
        for below in [2e-9, 1e-7] {
            let (cut, pruned) = try await handedOver(below)
            #expect(pruned == cut - below, "\(below) below: \(pruned)")
        }
        for below in [4.4e-16, 1.4e-9] {
            let (cut, pruned) = try await handedOver(below, step: 1)
            #expect(pruned == cut - below && cut > 1.5, "\(below) below, step: \(pruned)")
        }
        #expect(try await handedOver(0, step: 1).pruned == .infinity)
    }

    // MARK: A re-solve that does not end

    /// The twin of `CutTests.aResolveEndsAtTheBudgetOfTheLPWithTheRows`: its LP, seed 317, ends after 37
    /// iterations since the primal simplex looks at the entries its ratio test left out
    /// (`LeftOutEntryTests`), and the test asks for another LP on that day. The records of group CUT-11
    /// have four such LPs, 317, 569, 1590 and 2660; 1590 is the one that is left (measured: the re-solve
    /// ends at its 4,000 iterations, a cold solve at the engine's cap of 50,000). As it is, the floor of
    /// the budget decides; with empty rows the size of the LP with the rows does.
    @Test func aResolveEndsAtTheBudgetOfAnLPThatDoesNotEnd() async throws {
        let (solved, cuts) = try #require(try await CutTests().loopWideCase(seed: 1590))
        let none = Cut(columns: [], coefficients: [], atLeast: -inf, family: .gomory)
        var budgets: [Int] = []
        for empty in [0, 70, 100] {
            let padded = CutLoop.augmented(solved.lp, with: [Cut](repeating: none, count: empty), firstName: 1)
            let augmented = CutLoop.augmented(padded, with: cuts, firstName: empty + 1)
            var gate = WorkGate(deadline: .none)
            let outcome = try await CutLoop.resolve(
                lp: augmented, from: solved.basis.extended(byRows: empty), context: SolveContext(), gate: &gate)
            guard outcome.status == .iterationLimit else { continue }
            let budget = CutLoop.resolveBudget(m: augmented.m, n: augmented.n)
            #expect(outcome.iterations == budget, "\(empty) empty rows: \(outcome.iterations) of \(budget)")
            budgets.append(budget)
        }
        #expect(Set(budgets).count > 1, "another LP is needed for this test when the run ends: \(budgets)")
    }
}
