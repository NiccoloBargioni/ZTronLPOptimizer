import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// A pure LP whose root point the final check is going to refuse (specification v0.2 §13.4, row
// DEF-04.9): the root run is one run on the presolve's copy of the problem, scaled by the engine,
// and nothing measures its point on the problem as given; the engine, asked to solve the problem
// as a strategy of its own, does. The search asks it once before it gives the failure.

private let inf = Double.infinity

/// Two pure LPs over many decades (models 1482 and 1628 of the family `lpwide` of the review's
/// probe; nothing planted): the root run ends 53 and 1.56 times outside what the checker of
/// §13.4 accepts of a row.
private enum RefusedRoots {
    static var simplexOnly: CompiledLP {
        NodePropagationTests.problem(
            c: [-0.872, 0.871, 1.067], xl: [0, 0, 0], xu: [0.01755616, 867.0274000000001, 0.05223595], integers: [],
            rows: [
                ([(0, -212.86), (2, 0.0001002)], -0.38219282081060946, inf),
                ([(1, -645.69)], -127641.45019456801, -127641.45019456801),
                ([(0, -0.046818), (2, 81.75800000000001)], 1.5886396399261866, 1.5886396399261866),
                ([(1, 0.021757), (2, -0.24584000000000003)], -inf, 7.6043443565178945),
                ([(0, -0.002147), (1, 4859.3)], 960597.3438160577, inf),
                ([(0, 717.1800000000001)], -inf, 1.4129145254354143),
                ([(0, -0.028115), (1, 0.0059295)], 0.9314387922502694, inf),
            ])
    }

    static var both: CompiledLP {
        NodePropagationTests.problem(
            c: [-2.327, 2.179, -2.472, 4.559, -2.168], xl: [0, 0, 0, 0, 0],
            xu: [1910.6838, 0.17341851, 0.8348533, 6.534801999999999, 1377.0533], integers: [],
            rows: [
                ([(1, -582.41), (2, 7.418)], -inf, -33.5765838542891),
                ([(0, -5.1826), (1, -439.78000000000003), (2, -335.24)], -9958.110788850367, inf),
                ([(0, -7940.0), (1, -0.38198), (2, -70460.0), (4, 8359.0)], -inf, -8167053.3195203),
                ([(2, 0.060849)], 9.981964753989856e-05, inf),
                ([(1, 0.0044964), (2, -45.641), (4, 76666.0)], 64294055.416545816, 64294055.416545816),
            ])
    }

    /// Model 277 with its first row raised to 1e-5 (relative to the side) above what the others
    /// allow: it has no point (checked in exact arithmetic; with every side 1e-6 wider it has),
    /// and the root run of both methods ends on one 12 times outside.
    static var empty: CompiledLP {
        NodePropagationTests.problem(
            c: [4.012, -1.563, 1.5, 3.743], xl: [0, 0, 0, 0],
            xu: [0.609907, 5.0556149999999995, 0.19977440000000002, 10.551191], integers: [],
            rows: [
                ([(2, -41.501999999999995)], -2.221971916222531, inf),
                ([(0, -5442.599999999999), (1, 0.0042634), (2, -0.27989)], -1248.124014711007, inf),
                ([(0, 3.6353), (2, -0.007511599999999999)], 0.13341124644656277, inf),
                ([(0, -23369.0), (1, -3.9867), (2, -0.08185), (3, -47.606)], -inf, -490.78853827382227),
                ([(0, -5.8234), (1, -48715.0)], -175848.3147450413, -175848.3147450413),
                ([(1, 0.016312), (2, 0.083578)], 0.06335630260957759, 0.06335630260957759),
                ([(0, -138.06), (2, 0.52772), (3, -0.05405)], -31.658023166603122, -31.658023166603122),
            ])
    }
}

/// What the whole solves of a `TwoAnswerEngine` were asked with.
private actor WholeSolves {
    private(set) var contexts: [SolveContext] = []
    func add(_ context: SolveContext) { contexts.append(context) }
}

/// An engine whose node runs answer with one point and whose whole solve with another record.
private struct TwoAnswerEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let root: [Double]
    let rootObjective: Double
    let whole: SolveRecord
    let solves = WholeSolves()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await solves.add(context)
        return whole
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }

    private var answer: NodeLPResult<Int> {
        NodeLPResult(outcome: .optimal(objective: rootObjective, x: root, reducedCosts: []), state: 0, iterations: 7)
    }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { answer }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { answer }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: rootObjective, primal: root)
    }
}

@Suite struct FinalCheckRootTests {
    /// min 2·x, x in [0, 10], 3·x ≥ 3: the optimum is 2 at x = 1; 0.9 misses the row by 0.3.
    private static var small: CompiledLP { denseMIP(c: [2], rows: [[3]], rl: [3], ru: [inf], xu: [10], integer: []) }

    private static func record(_ x: [Double], _ objective: Double) -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: objective, primal: x)
    }

    /// The healthy side: the engine alone solves both models, so the search has an answer for
    /// them, the engine's own, checked once and without an event.
    @Test func aRefusedRootPointIsSolvedOnceMoreWhole() async throws {
        for (name, lp, engine) in [
            ("1482, dual", RefusedRoots.simplexOnly, Simplex(.dual)), ("1628, primal", RefusedRoots.both, Simplex(.primal)),
            ("1628, dual", RefusedRoots.both, Simplex(.dual)),
        ] {
            let alone = try await engine.solve(lp)
            let value = try #require(alone.objectiveValue)
            #expect(alone.status == .optimal && alone.primal.map { FinalCheck.isAcceptedByTheChecker($0, on: lp) } == true, "the premise")
            // The premise: the point of the root run, on the bounds-only presolve's copy, is
            // beyond what the checker accepts.
            let copy = Presolve.run(lp, tolerances: engine.searchTolerances, mode: .boundsOnly).reduced
            var worker = engine.makeWorker(lp: copy, context: SolveContext()), gate = WorkGate(deadline: .after(seconds: nil))
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(_, let x, _) = root.outcome else { Issue.record("\(name): \(root.outcome)"); continue }
            #expect(FinalCheck.refusal(of: x, objective: nil, on: lp, feasibility: 1e-7) != nil, "\(name): the premise")

            let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
            #expect(answer.status == .optimal && answer.finalChecks == 1 && answer.defenses.isEmpty, "\(name): \(answer.status)")
            #expect(answer.primal.map { FinalCheck.isAcceptedByTheChecker($0, on: lp) } == true, "\(name)")
            let objective = answer.objectiveValue ?? .nan
            #expect(abs(objective - value) <= 1e-9 * abs(value), "\(name): \(objective)")
            #expect(answer.bound == objective && answer.gap == 0, "\(name)")
            #expect(answer.incumbentHistory.map(\.objective) == [objective], "\(name)")
            #expect(answer.root.primal == answer.primal, "\(name): the root analysis is the solve the answer is from")
            #expect(answer.lpIterations == root.iterations + alone.iterations, "\(name): \(answer.lpIterations)")
            #expect(answer.warnings == [BranchAndBound<Simplex>.solvedWholeWarning], "\(name): \(answer.warnings)")
        }
    }

    /// The whole solve is made once, unheard, without a warm start and in what is left of the
    /// time, and only after a refused point: not after a point that passes, and not for an
    /// objective that is not the point's.
    @Test func theWholeSolveIsOneAndOnlyAfterARefusedPoint() async throws {
        let right = Self.record([1], 2)
        let refused = TwoAnswerEngine(root: [0.9], rootObjective: 1.8, whole: right)
        var context = SolveContext()
        context.timeLimit = 100
        context.progress = { _ in }
        context.warmStart = .primalPoint([1])
        let answer = try await BranchAndBound(engine: refused).solve(Self.small, context: context)
        #expect(answer.status == .optimal && answer.primal == [1] && answer.objectiveValue == 2, "\(answer.status)")
        #expect(answer.finalChecks == 1 && answer.defenses.isEmpty)
        let asked = await refused.solves.contexts
        #expect(asked.count == 1)
        #expect(asked.allSatisfy { $0.progress == nil && ($0.timeLimit ?? inf) <= 100 && ($0.timeLimit ?? 0) > 0 })
        #expect(asked.allSatisfy { if case .none = $0.warmStart { true } else { false } })

        for (root, objective) in [([1.0], 2.0), ([1.0], 5.0), ([1 - 1e-7], 2 - 2e-7)] {
            let engine = TwoAnswerEngine(root: root, rootObjective: objective, whole: right)
            let answer = try await BranchAndBound(engine: engine).solve(Self.small)
            #expect((answer.status == .optimal) == (objective != 5), "\(root), \(objective): \(answer.status)")
            #expect(await engine.solves.contexts.isEmpty, "\(root), \(objective)")
            #expect(!answer.warnings.contains(BranchAndBound<TwoAnswerEngine>.solvedWholeWarning))
        }
    }

    /// Healthy too: a model without a point. The engine alone proves it, with a certificate that
    /// holds on the problem as given, and that is the answer of the search. (In the tree a
    /// whole solve closes its node in the same way.) Without this, 14 of 2,400 solves of random
    /// LPs built to miss a side by 5e-7 to 1e-4 of it end as numerical failures.
    @Test func aWholeSolveThatFindsNoPointIsTheAnswer() async throws {
        let lp = RefusedRoots.empty
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let alone = try await engine.solve(lp)
            let ray = try #require(alone.dualRay, "the premise: \(alone.status)")
            let check = CompiledLP.farkasCheck(ray, matrix: lp.a, lower: lp.xl + lp.rl, upper: lp.xu + lp.ru)
            #expect(alone.status == .infeasible && check.certifies, "the premise: \(alone.status), \(check)")

            let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
            #expect(answer.status == .infeasible && answer.primal == nil, "\(engine.method): \(answer.status)")
            #expect(answer.finalChecks == 0 && answer.defenses.isEmpty, "\(engine.method): \(answer.defenses)")
            #expect(answer.warnings == [BranchAndBound<Simplex>.solvedWholeWarning], "\(engine.method): \(answer.warnings)")
        }
        let engine = TwoAnswerEngine(root: [0.9], rootObjective: 1.8, whole: SolveRecord(status: .infeasible))
        let answer = try await BranchAndBound(engine: engine).solve(Self.small)
        #expect(answer.status == .infeasible && answer.root.status == .infeasible && answer.defenses.isEmpty, "\(answer.status)")
        #expect(await engine.solves.contexts.count == 1)
    }

    /// The defect is still caught: a whole solve that is no better (another wrong point, no
    /// point, a status that decides nothing) leaves the failure as it was, with its one event.
    @Test func aWholeSolveThatIsNoBetterLeavesTheFailure() async throws {
        for whole in [
            Self.record([0.9], 1.8), Self.record([0.999], 1.998), Self.record([.nan], 2), Self.record([1, 1], 2), Self.record([], 0),
            SolveRecord(status: .optimal), SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: 2, primal: [1]),
            SolveRecord(status: .noSolution(stoppedBy: .timeLimit)), SolveRecord(status: .unbounded),
            SolveRecord(status: .infeasibleOrUnbounded), SolveRecord(status: .numericalFailure("no")),
        ] {
            let engine = TwoAnswerEngine(root: [0.9], rootObjective: 1.8, whole: whole)
            let answer = try await BranchAndBound(engine: engine).solve(Self.small)
            #expect(answer.status == FinalCheckTests.failure && answer.primal == nil, "\(whole.status): \(answer.status)")
            #expect(answer.finalChecks == 1 && answer.defenses.map(\.kind) == [.finalCheckFailed], "\(whole.status)")
            #expect(await engine.solves.contexts.count == 1, "\(whole.status)")
        }
    }
}
