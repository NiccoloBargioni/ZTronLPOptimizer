import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// The fifth repair pass of the search (2026-12-24): green, for each repair one test that healthy
// input is treated as before and one that the defect is gone, and the twin of an older test that
// asks for the first repair in a way the search does not take.

private let inf = Double.infinity

/// What the engine of a search was asked for: its roots (a second one is a second search) and the
/// solves of its own beside the nodes.
private actor Asked {
    private(set) var roots = 0
    private(set) var solves = 0
    func root() { roots += 1 }
    func solve() { solves += 1 }
}

/// `Simplex`, with its roots and its own solves counted, and with the ray of its nodes.
private struct CountingSimplex: NodeLPStrategy {
    let inner: Simplex
    let asked = Asked()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        await asked.solve()
        return try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        await asked.root()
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
    func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? { inner.infeasibilityRay(w) }
}

/// An engine whose node runs end on `node`, and whose whole solves end on `without` where row 1
/// lacks its side and on `with` where it has it.
private struct TwoWholesEngine: NodeLPStrategy {
    struct Worker { let lp: CompiledLP }
    let node: [Double], without: [Double], with: [Double]
    let asked = Asked()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await asked.solve()
        let x = problem.rl[1] == -inf ? without : with
        return SolveRecord(status: .optimal, objectiveValue: problem.objective(at: x), primal: x)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker(lp: lp) }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        NodeLPResult(outcome: .optimal(objective: w.lp.objective(at: node), x: node, reducedCosts: []), state: 0, iterations: 1)
    }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { try await solveRoot(&w, gate: &gate) }
    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal, objectiveValue: worker.lp.objective(at: node), primal: node)
    }
}

@Suite struct SearchRepair5Tests {
    static let feasibility = Tolerances.default.primalFeasibility

    // MARK: A side that the root presolve freed

    /// The model of `theSearchDoesNotEndOnAPointThatAFreedRowRefuses`, with x_0 from `lower` on and
    /// `partner` the coefficient of x_2 in the row that rule P2 frees:
    ///
    ///     min −x_1 + 0.5·x_2 + 0.01·x_3
    ///     x_0 + 100·x_1 = lower + 300 − delta         (x_1 = 3 leaves x_0 = lower − delta)
    ///     1000·x_0 + partner·x_2 ≥ 1000·lower         (implied by x_0 ≥ lower, x_2 ≥ 0)
    ///     x_0 + x_3 ≥ lower + 1                       (x_1 integer in [0, 3], x_2 in [0, most])
    static func freedRow(delta: Double, lower: Double = 0, partner: Double = 1000, most: Double = 5) -> CompiledLP {
        denseMIP(
            c: [0, -1, 0.5, 0.01], rows: [[1, 100, 0, 0], [1000, 0, partner, 0], [1, 0, 0, 1]],
            rl: [lower + 300 - delta, 1000 * lower, lower + 1], ru: [lower + 300 - delta, inf, inf],
            xl: [lower, 0, 0, 0], xu: [lower + 1000, 3, most, 1000], integer: [1])
    }

    /// The defect: at x_1 = 3 the node LP's point misses the freed side by 9e-5, and the search
    /// ended on it, in a numerical failure (`partner` 1000 with the primal simplex). It ends on a
    /// point that every row of the model as given admits, where x_2 makes up for what x_0 is below
    /// its bound; also where that takes more of x_2 than a tolerance (`partner` 20 and 10).
    @Test(arguments: [Simplex.Method.primal, .dual], [1000.0, 100, 20, 10])
    func aLeafThatAFreedSideRefusesIsSolvedWithThatSide(_ method: Simplex.Method, _ partner: Double) async throws {
        let lp = Self.freedRow(delta: 9e-8, partner: partner)
        let pre = Presolve.run(lp, tolerances: Simplex(method).searchTolerances, mode: .boundsOnly)
        try #require(pre.reduced.rl[1] == -inf && pre.reduced.xu[2] == 0, "rules P2 and P4 did not fire")
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let point = try #require(answer.primal)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: Self.feasibility), "\(point)")
        // At x_1 = 3 the point with every row held is worth −2.99 + 0.5·x_2; x_0 = 0, within the
        // tolerance of the equation, is worth −2.99 (an engine whose x_1 is off its 3 rounds to it).
        let held = -2.99 + 0.5 * 9e-5 / partner
        let value = try #require(answer.objectiveValue)
        #expect(value >= -2.99 - 1e-9 && value <= held + 1e-8, "\(value), \(held)")
    }

    /// The healthy input: a point that misses the freed side by more than the rule for incumbents
    /// allows and by less than the final check does is an answer, as before, and nothing is solved
    /// for it again: 9e-5 beside a side of 1e6 (`lower` 1000), and 9e-7 beside a side of 0, where
    /// x_2 is fixed as given and nothing makes up for it (HiGHS 1.16.1 answers −2.98999999999 there
    /// with presolve, −2.99 without). Judged by the rule for incumbents alone at the freed side, the
    /// search went on and called −2 the optimum of the second model.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func anOptimumThatTheFinalCheckPassesIsNotLostToAFreedSide(_ method: Simplex.Method) async throws {
        for lp in [Self.freedRow(delta: 9e-8, lower: 1000), Self.freedRow(delta: 9e-10, most: 0)] {
            let engine = CountingSimplex(inner: Simplex(method))
            let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
            #expect(answer.status == .optimal, "\(answer.status)")
            #expect(abs((answer.objectiveValue ?? .nan) + 2.99) <= 1e-8, "\(String(describing: answer.objectiveValue))")
            #expect(await engine.asked.solves == 0)
            #expect(await engine.asked.roots == 1)
        }
    }

    /// The healthy input: a leaf whose point holds the freed side, exactly or within the rule's
    /// tolerance (1e-11·1000), is an incumbent as it is, and nothing is solved beside the nodes.
    @Test(arguments: [Simplex.Method.primal, .dual], [0.0, 1e-11])
    func aLeafThatHoldsTheFreedSideIsNotSolvedAgain(_ method: Simplex.Method, _ delta: Double) async throws {
        let lp = Self.freedRow(delta: delta)
        let engine = CountingSimplex(inner: Simplex(method))
        let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
        #expect(answer.status == .optimal)
        #expect(abs((answer.objectiveValue ?? .nan) + 2.99) <= 1e-10, "\(String(describing: answer.objectiveValue))")
        #expect(await engine.asked.solves == 0)
        #expect(await engine.asked.roots == 1)
    }

    /// The healthy input: at x_1 = 1 the equation is missed by 2.3e-7, which the rule for incumbents
    /// refuses and the final check passes. The leaf is solved whole as before, on the problem without
    /// the freed side, and −2 is the answer, as of HiGHS 1.16.1 with presolve and without. With the
    /// side the primal simplex finds no point there, and 0, at x_1 = 0, was called the optimum.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aLeafThatAnotherRowRefusesIsSolvedWithoutTheFreedSide(_ method: Simplex.Method) async throws {
        let lp = denseMIP(
            c: [0, -2, 0, 0], rows: [[1, 100, 0, 0], [100, 0, 100, 0], [1, 0, 0, 1]],
            rl: [99.99999976690903, 0, 1], ru: [99.99999976690903, inf, inf], xu: [1000, 2, 5, 1000], integer: [1])
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.objectiveValue == -2 && answer.primal?[1] == 1, "\(String(describing: answer.objectiveValue))")
    }

    /// A leaf that another refusal had solved whole, and whose new point the freed side refuses, is
    /// solved once more, with that side.
    @Test func aWholeSolveThatAFreedSideRefusesIsRepeatedWithThatSide() async throws {
        let engine = TwoWholesEngine(
            node: [-2.9e-7, 3, 0, 1], without: [-9e-8, 3, 0, 1.00000009], with: [-9e-8, 3, 9e-8, 1.00000009])
        let answer = try await BranchAndBound(engine: engine, heuristics: .none, deterministic: true)
            .solve(Self.freedRow(delta: 9e-8))
        #expect(answer.primal == engine.with, "\(answer.status) \(String(describing: answer.primal))")
        #expect(await engine.asked.solves == 2)
    }

    /// Where nothing can make up for the miss (x_2 is fixed as given) the search neither fails nor
    /// returns a point that the model refuses.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aLeafWithoutAPointForTheFreedSideDoesNotFailTheSearch(_ method: Simplex.Method) async throws {
        let lp = Self.freedRow(delta: 9e-8, most: 0)
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let point = try #require(answer.primal, "\(answer.status)")
        #expect(IncumbentRule.admits(point, on: lp, feasibility: Self.feasibility), "\(point)")
        #expect((answer.objectiveValue ?? .nan) <= -2 + 1e-9)
    }

    /// The search on `lp` after its root presolve, as `BranchAndBound` sets it up, with a kernel that
    /// flags every point of a batch; `values` are the root LP's.
    private static func search(on lp: CompiledLP, values: [Double]) -> TreeSearch<Simplex> {
        let reduced = Presolve.run(lp, tolerances: Simplex(.primal).searchTolerances, mode: .boundsOnly).reduced
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil, memoryBudget: .max,
            objectiveStep: 0, started: Deadline.now, lower: reduced.xl, upper: reduced.xu)
        var context = SolveContext()
        context.metal = .forced
        let state = NodeState(state: Basis(status: [], basic: []), objective: -2.99, reducedCosts: [], values: values)
        return TreeSearch(
            engine: Simplex(.primal), lp: reduced, isInteger: reduced.integerMask(), branching: .mostFractional,
            heuristics: .default, gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: Self.feasibility,
            nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: context, evaluator: FlagEverything(log: EvaluationLog()),
            seed: 0, flip: 1, given: lp, unfreed: reduced.givingBackFreedSides(of: lp))
    }

    /// The twin of `ReviewPRE22SearchFindingTests.theIncumbentRuleStillGuardsARowThatP2Freed`, which
    /// asks `IncumbentRule` of the presolved problem alone: the search asks more, and takes a point
    /// at a freed side exactly where the final check passes it on the model as given. That finding's
    /// own point misses its row by 0.09, beside a side of 1e6, where the checker of §13.4 allows 1.
    @Test func atAFreedSideTheSearchTakesWhatTheFinalCheckPasses() throws {
        let theirs = ReviewPRE22Models.plainRedundantRow()
        let ours = Self.freedRow(delta: 9e-8), light = Self.freedRow(delta: 9e-8, partner: 10)
        for (lp, point, onSearched, taken) in [
            (theirs, [1 + 0.9 * Self.feasibility, 1, 1, 0.5], true, true),
            (ours, [-9e-8, 3, 0, 1.00000009], true, false),
            (ours, [-9e-8, 3, 9e-8, 1.00000009], true, true),
            (light, [-9e-8, 3, 0, 1.00000009], true, false),
            // What only the whole solve finds: the searched problem has x_2 fixed at 0.
            (light, [-9e-8, 3, 9e-6, 1.00000009], false, true),
        ] {
            let search = Self.search(on: lp, values: point)
            #expect(IncumbentRule.admits(point, on: search.lp, feasibility: Self.feasibility) == onSearched, "\(point)")
            #expect(search.isFeasible(point) == taken, "\(point)")
            #expect((FinalCheck.refusal(of: point, objective: nil, on: lp, feasibility: Self.feasibility) == nil) == taken, "\(point)")
        }
    }

    /// What is given back and what is not: the freed sides, and the bounds of the continuous columns
    /// of those rows that the presolve fixed. A side it only tightened, a row below the model's (a
    /// cut), an integer column, a bound it tightened without fixing, and a fixed column that no freed
    /// row has stay; and a value it fixed outside the given bounds stays inside. Without a freed side
    /// there is nothing to give back.
    @Test func onlyWhatP2FreedIsGivenBack() throws {
        func problem(rl: [Double], ru: [Double], xl: [Double], xu: [Double], cut: Bool) -> CompiledLP {
            denseMIP(
                c: [1, 1, 1, 1, 1], rows: [[1, 2, 1, 1, 0], [0, 3, 0, 0, 0], [1, 0, 0, 0, 1], [0, 1, 0, 0, 1]] + (cut ? [[1, 1, 0, 0, 1]] : []),
                rl: rl, ru: ru, xl: xl, xu: xu, integer: [1])
        }
        let given = problem(
            rl: [0, -inf, 0, -5], ru: [50, 7, inf, inf], xl: [0, 0, 0, 0, 0], xu: [9, 9, 9, 9, 9], cut: false)
        let searched = problem(
            rl: [-inf, -inf, 0, -5, 1], ru: [50, 6, inf, inf, inf], xl: [0, 0, 1, 9.00000001, 4],
            xu: [0, 0, 8, 9.00000001, 4], cut: true)
        let judged = try #require(searched.givingBackFreedSides(of: given))
        #expect(judged.rl == [0, -inf, 0, -5, 1])
        #expect(judged.ru == [50, 6, inf, inf, inf])
        #expect(judged.xl == [0, 0, 1, 0, 4])
        #expect(judged.xu == [9, 0, 8, 9.00000001, 4])
        #expect(judged.a == searched.a && judged.c == searched.c && judged.integerColumns == [1])
        let nothingFreed = problem(
            rl: [1, -inf, 0, -5], ru: [50, 6, inf, inf], xl: [0, 0, 1, 9, 4], xu: [0, 0, 8, 9, 4], cut: false)
        #expect(nothingFreed.givingBackFreedSides(of: given) == nil)
    }

    /// A rounding that the kernel flags is right for the problem it was given, whose freed side
    /// limits nothing: the search refuses the point, and does not count it against the kernel.
    @Test func aPointThatOnlyTheFreedSideRefusesIsNotTheKernelsError() async throws {
        let point = [-9e-8, 3, 0, 1.00000009]
        let search = Self.search(on: Self.freedRow(delta: 9e-8), values: point)
        try #require(IncumbentRule.admits(point, on: search.lp, feasibility: Self.feasibility))
        var scratch = WorkerScratch()
        let node = Node<Basis>(
            id: 0, changes: [], bound: -2.99, depth: 0, estimate: -2.99, parentState: nil, branch: nil, attempt: 0)
        await search.roundingHeuristic(x: point, node: node, scratch: &scratch)
        #expect(await search.tree.summary().incumbent.x == nil)
        #expect(!scratch.kernelGuard.isDisabled)
        #expect(scratch.kernelGuard.disagreementRate == 0)
    }

    // MARK: An "infeasible" of the reduced problem's root

    /// The rows of family lpwide, model 66; `factor` times its sides and upper bounds, and `more`
    /// added to the side of row 0. With the factor 100 it is the model of
    /// `PresolveGrowthRepairFindingSearchTests.aRowThatACancelledSideIsLeftOfIsNotProofThatThereIsNoPoint`,
    /// but for last places.
    static func cancelledSide(factor: Double, more: Double = 0) -> CompiledLP {
        var sides = [
            -777445.3863972008, 37521.20550028789, -9991.19745524688, 81796.08868271469, 772326.9477929999,
            3.1010555814998995, -6513.912381125324,
        ].map { factor * $0 }
        sides[0] += more
        var upper = sides
        upper[1] = inf
        upper[5] = inf
        return denseMIP(
            c: [-3.018, 3.62, 1.758, 4.192, -4.522],
            rows: [
                [0.0087851, 0.197, -39906, 0, 0], [83.902, 0, 0, 0, 0],
                [0.065751, 83.47899999999998, -521.02, 0.066696, -0.024889],
                [1.6166, -880.29, 4216.599999999999, 0, -0.11022000000000001], [0, 0, 39643, 0, 0],
                [0, 0, 0.0071549, -187.83, 2.6548], [0.011867, -3689.2, 0.0003795, -0.6725300000000001, -764.3],
            ],
            rl: sides, ru: upper, xu: [940.0128, 1.5375707, 19.482051, 0.005479988, 1.5033033].map { factor * $0 },
            integer: [])
    }

    private static func reduced(_ engine: CountingSimplex) -> BranchAndBound<CountingSimplex> {
        BranchAndBound(engine: engine, presolve: .reduce, deterministic: true)
    }

    /// The defect: the presolve takes the fixed x_2 out of row 0, whose terms are 7.8e7, and the last
    /// places of that number are all of the reduced root's "infeasible". The search says so and runs
    /// as with `.boundsOnly`: one model, one answer. Before the repair: `.infeasible` (as HiGHS
    /// 1.16.1, with presolve and without).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aReducedRootWithinTheLastPlacesIsAskedOfTheModelAsGiven(_ method: Simplex.Method) async throws {
        let lp = Self.cancelledSide(factor: 100)
        let byDefault = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        try #require(byDefault.status == .optimal, "\(byDefault.status)")
        let engine = CountingSimplex(inner: Simplex(method))
        let answer = try await Self.reduced(engine).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        // Re-read on 2026-12-24 with the repair of §13.17 item 96 (a side that substitutions have
        // rounded is handed on moved outward by that rounding, 7.0e-9 on row 0 here): the reduced
        // problem has a point, its root is the answer and nothing is asked again. Before, the
        // reduced root said "infeasible", and this test asked for
        //   answer.objectiveValue == byDefault.objectiveValue && answer.primal == byDefault.primal
        //   answer.warnings == [unprovenReducedRootWarning] + byDefault.warnings
        //   answer.lpIterations > byDefault.lpIterations
        //   engine.asked.roots == 2
        // The second run is pinned on a model that still needs it (`ReducedRootAskedAgainTests`),
        // and the value of this one too.
        #expect(!answer.warnings.contains(BranchAndBound<Simplex>.unprovenReducedRootWarning), "\(answer.warnings)")
        #expect(await engine.asked.roots == 1)
    }

    /// The healthy input: with 3 more on the side of row 0 every point misses a row or a bound by at
    /// least 1.46 (`RowSideRoundingTests`), and the reduced root's "infeasible" is the answer at once.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aReducedRootBeyondTheLastPlacesIsTheAnswerAtOnce(_ method: Simplex.Method) async throws {
        let lp = Self.cancelledSide(factor: 1, more: 3)
        let engine = CountingSimplex(inner: Simplex(method))
        let answer = try await Self.reduced(engine).solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(!answer.warnings.contains(BranchAndBound<Simplex>.unprovenReducedRootWarning), "\(answer.warnings)")
        #expect(await engine.asked.roots == 1)
    }

    /// The healthy input again, where the ray leans on a bound that the presolve of `.reduce`
    /// tightened and recorded no step for. x integer, `2·x + y_0 ≤ 5`: x ≤ 2 (rule M1), and with
    /// no two of the y in [0, 1] above 1 together the last row, `x + y_0 + y_1 + y_2 ≥ 3.7`, is
    /// missed by 0.2; at x = 2.25, over the bounds as given, it holds. (w is fixed as given: the step
    /// that makes the presolve no identity.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aReducedRootThatLeansOnATightenedBoundIsTheAnswerAtOnce(_ method: Simplex.Method) async throws {
        let lp = denseMIP(
            c: [1, 1, 2, 3, 1],
            rows: [[2, 1, 0, 0, 0], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 1, 0, 1, 0], [1, 1, 1, 1, 1]],
            rl: [-inf, -inf, -inf, -inf, 4.7], ru: [5, 1, 1, 1, inf], xl: [0, 0, 0, 0, 1], xu: [10, 1, 1, 1, 1], integer: [0])
        let engine = CountingSimplex(inner: Simplex(method))
        let answer = try await Self.reduced(engine).solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(answer.warnings == [ReducedRoot.warning], "\(answer.warnings)")
        #expect(await engine.asked.roots == 1)
    }

    /// A ray or a point of another length, which an engine outside the package could hand out, is
    /// no claim that can be asked: `false`, and no trap.
    @Test func aRayOfAnotherLengthIsNotAsked() {
        let lp = Self.cancelledSide(factor: 1)
        let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        let (m, n) = (pre.reduced.m, pre.reduced.n)
        for (rows, columns) in [(m + 1, n), (m, n + 1), (0, 0)] {
            #expect(!Simplex.reducedClaimIsWithinRounding(
                ray: [Double](repeating: 1, count: rows), at: [Double](repeating: 0, count: columns), presolve: pre,
                original: lp, tolerance: Self.feasibility))
        }
    }
}
