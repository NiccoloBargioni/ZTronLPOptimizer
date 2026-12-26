import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of step TRE-01.4 (reduced-cost fixing into the global bounds after an improving
// incumbent): `ReviewTRE01Step4FindingTests`, red until the finding is repaired, and
// `ReviewTRE01Step4ConfirmationTests`, green.

/// What both suites build their searches from.
enum ReviewTRE01Step4 {
    static let inf = Double.infinity
    static let on = SearchOptions(nodePropagation: true)

    static func problem(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32],
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    /// The `TreeSearch` of `lp` with `state` as the root's.
    static func search(_ lp: CompiledLP, state: NodeState<Basis>, objectiveStep: Double = 0) -> TreeSearch<Simplex> {
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now, lower: lp.xl, upper: lp.xu)
        return TreeSearch(
            engine: Simplex(.dual), lp: lp, isInteger: lp.integerMask(), branching: .mostFractional,
            heuristics: .none, gap: Gap(), objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1,
            options: on)
    }

    /// The same with the root LP solved by `Simplex(.dual)` and its state filled as `runSearch`
    /// fills it.
    static func solved(_ lp: CompiledLP) async throws -> TreeSearch<Simplex>? {
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else { return nil }
        return search(
            lp,
            state: NodeState(
                state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)), values: x,
                checkedBound: root.dualBound.map { Swift.min(objective, $0) }))
    }

    /// min 1.69e-7·x + 0.183·p − 1.65e-7·w − 0.5·t + 0.103·q + 0.233·r + 1e5·s:
    ///
    ///     x + 2e6·p + s ≥ 1e6           (x in [0, 2e6] integer, or the binary p)
    ///     2q + 2r + s ≥ 1               (q, r binary)
    ///     w + t ≤ 7.5                   (w in [0, 7], t in [0, 1])
    ///     4x + 3w + q + s ≥ 1           (s in [0, 1])
    ///
    /// The optimum is x = 1e6, p = 0, q = t = 1, w = 6.5: 0.169 + 0.103 − 0.5 − 1.07e-6 =
    /// −0.2280. With p = 1 in place of x it is −0.2140, 0.014 more: 140 times the default gap.
    ///
    /// The unscaled engine ends the root with w basic in the last row, whose multiplier is
    /// −5.5e-8: of the wrong sign for a row with a lower side only, inside the dual tolerance.
    /// The reduced cost of x it reports is 2.97e-7. The checked bound takes that multiplier as 0
    /// (`CompiledLP.dualBound(y:near:missing:)`, step 1), and x's reduced cost is then 7.75e-8.
    static let wrongSign = problem(
        c: [1.69e-7, 0.183, -1.65e-7, -0.5, 0.103, 0.233, 1e5], xl: [0, 0, 0, 0, 0, 0, 0],
        xu: [2e6, 1, 7, 1, 1, 1, 1], integers: [0, 1, 4, 5],
        rows: [
            ([(0, 1), (1, 2e6), (6, 1)], 1e6, inf), ([(4, 2), (5, 2), (6, 1)], 1, inf),
            ([(2, 1), (3, 1)], -inf, 7.5), ([(0, 4), (2, 3), (4, 1), (6, 1)], 1, inf),
        ])
    static let wrongSignOptimum = [1e6, 0, 6.5, 1, 1, 0, 0]

    /// The text of a source file of the package.
    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            .replacingOccurrences(of: "\n    /// ", with: " ")
    }
}

/// `Simplex(.primal)` with the root's checked bound replaced and with no reduced costs at the
/// nodes: the rule of the nodes then fixes nothing below the root's children, and the claim
/// `prunedBound = cutoff` can come from the fixing into the global bounds alone.
private struct RootBoundEngine: NodeLPStrategy {
    enum Handed: Sendable { case asChecked, none, lowered(Double) }
    typealias State = Basis
    typealias Worker = SimplexEngine
    let inner = Simplex(.primal)
    let handed: Handed

    var engineName: String { "RootBoundEngine" }
    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        inner.makeWorker(lp: lp, context: context)
    }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let root = try await inner.solveRoot(&w, gate: &gate)
        let bound: Double?
        switch handed {
        case .asChecked: bound = root.dualBound
        case .none: bound = nil
        case .lowered(let by): bound = root.dualBound.map { $0 - by }
        }
        return NodeLPResult(outcome: root.outcome, state: root.state, iterations: root.iterations, dualBound: bound)
    }
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let node = try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
        guard case .optimal(let objective, let x, let d) = node.outcome else { return node }
        return NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: d.map { _ in 0 }), state: node.state,
            iterations: node.iterations, dualBound: node.dualBound)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// One bare failing test per finding of the review.
@Suite struct ReviewTRE01Step4FindingTests {
    /// Finding 1, critical (option on). The reduced costs the global fixing reads and the
    /// checked bound it starts from are not of the same multipliers where the engine ends with a
    /// row multiplier of the wrong sign on a one-sided row: `dualBound(y:near:missing:)` sets it
    /// to 0 first, the reported reduced costs still have it. That is the second half of N5
    /// (`N5_bound_of_other_multipliers_cuts_the_optimum`). On `wrongSign` the search without
    /// the option returns −0.2280; with it −0.2140, `.optimal`, with the bound −0.2141: the
    /// incumbent −0.2140 fixes x ≤ 480,000 globally and the optimum has x = 1,000,000. With the
    /// reduced costs rebuilt from the multipliers the bound was computed from, or with
    /// `rootFixings` returning nothing, the answer is right.
    @Test func theGlobalFixingReadsTheReducedCostsOfTheCheckedBound() async throws {
        let lp = ReviewTRE01Step4.wrongSign
        let optimum = lp.internalObjective(at: ReviewTRE01Step4.wrongSignOptimum)
        #expect(IncumbentRule.admits(ReviewTRE01Step4.wrongSignOptimum, on: lp, feasibility: 1e-9))
        let engine = Simplex(.primal, scaling: .none)
        let off = try await BranchAndBound(engine: engine, heuristics: .none, deterministic: true)
            .solve(lp, context: SolveContext())
        #expect(off.status == .optimal)
        #expect(abs((off.objectiveValue ?? 0) - optimum) <= 2e-4)

        let with = try await BranchAndBound(
            engine: engine, heuristics: .none, search: ReviewTRE01Step4.on, deterministic: true
        ).solve(lp, context: SolveContext())
        #expect((with.objectiveValue ?? 0) <= optimum + 2e-4, "\(with.status): \(String(describing: with.objectiveValue))")
        #expect((with.bound ?? 0) <= optimum + 1e-9, "the bound \(String(describing: with.bound)) is above the optimum")
    }

    /// Finding 2, for the owner: OLDER code, the rule of the nodes, with the option OFF. The
    /// same model, the same engine and every default of the search, heuristics included: the
    /// root's rounding gives p = 1, the child p = 0 is fixed from the root's reduced costs and
    /// the REPORTED objective, and the search answers −0.2140, `.optimal`; the optimum is
    /// −0.2280. The N5 gap of `applyReducedCostFixing` in a whole search, which the author
    /// looked for and did not find.
    @Test func theFixingAtTheNodesKeepsTheOptimumWithTheOptionOff() async throws {
        let lp = ReviewTRE01Step4.wrongSign
        let optimum = lp.internalObjective(at: ReviewTRE01Step4.wrongSignOptimum)
        let answer = try await BranchAndBound(engine: Simplex(.primal, scaling: .none), deterministic: true)
            .solve(lp, context: SolveContext())
        #expect((answer.objectiveValue ?? 0) <= optimum + 2e-4, "\(answer.status): \(String(describing: answer.objectiveValue))")
    }

    /// Finding 3, medium. `SearchOptions.nodePropagation` says that the global bounds are
    /// tightened "by reduced-cost fixing at every improving incumbent". After a finished round
    /// of the cut loop they never are, for every engine whose state is a `Basis` (all of the
    /// package's): `rootCheckedBound` is nil (`theFixingIsSkippedAfterAFinishedCutRound`). The
    /// sentence has to say so, or the skip has to go.
    @Test func theOptionSaysThatCutsSwitchTheGlobalFixingOff() throws {
        let text = try ReviewTRE01Step4.source("Sources/ZTronLPBranchAndBound/BranchAndBound.swift")
        let sentence = "by a propagation at the root and by reduced-cost fixing at every improving incumbent, and each node is propagated before its LP."
        let stands = text.contains(sentence)
        #expect(!stands)
    }

    /// Finding 4, low. `rootFixings` hands `applyReducedCostFixing` an empty list, and each
    /// fixing is merged into it by a search from its front: k fixings cost k²/2 comparisons, at
    /// every improving incumbent. Four times the columns take about 16 times the time; 8 is
    /// asked here. Measured in CPU time of the thread, the best of three.
    @Test func theCostOfTheGlobalFixingGrowsWithItsColumns() {
        func seconds(columns n: Int) -> Double {
            let lp = ReviewTRE01Step4.problem(
                c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n),
                xu: [Double](repeating: 1, count: n), integers: (0..<n).map { Int32($0) },
                rows: [((0..<n).map { ($0, 1.0) }, -.infinity, Double(n))])
            let state = NodeState(
                state: Basis(status: [BasisStatus](repeating: .atLower, count: n) + [.basic], basic: [Int32(n)]),
                objective: 0, reducedCosts: [Double](repeating: 1, count: n),
                values: [Double](repeating: 0, count: n), checkedBound: 0)
            let search = ReviewTRE01Step4.search(lp, state: state)
            var best = Double.infinity
            for _ in 0..<3 {
                let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                let fixed = search.rootFixings(below: 0.5).count
                best = Swift.min(best, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e9)
                #expect(fixed == n)
            }
            return best
        }
        let (small, large) = (seconds(columns: 800), seconds(columns: 3_200))
        #expect(large <= 8 * small, "\(small) s for 800 columns, \(large) s for 3,200")
    }
}

/// What the review found sound and the group's tests do not pin.
@Suite struct ReviewTRE01Step4ConfirmationTests {
    /// The global bounds keep the smallest cutoff they were written under, whatever the order
    /// the writes arrive in (two workers), and a call that changes no bound records nothing.
    @Test func theSmallestCutoffOfTheWritesStays() async {
        let tree = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: [0, 0], upper: [9, 9])
        #expect(await tree.tightenGlobal([BoundChange(column: 0, lower: 0, upper: 5)], below: 5) == 1)
        #expect(await tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 7)], below: 7) == 1)
        #expect(await tree.globalCutoff == 5)
        #expect(await tree.provenBound == 5)
        #expect(await tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 8)], below: 3) == 0)
        #expect(await tree.globalCutoff == 5)
        #expect(await tree.provenBound == 5)
        #expect(await tree.globalBounds(ifNewerThan: 1)?.cutoff == 5)
    }

    /// The mirrored half of the rule: a column nonbasic at its upper bound gets its lower bound
    /// raised to upper − ⌊room⌋, and an upper bound that is not whole is not fixed from.
    @Test func theRuleAtAnUpperBound() async throws {
        func fixings(upper: Double, below: Double) async throws -> [BoundChange] {
            let lp = ReviewTRE01Step4.problem(
                c: [-1], xl: [0], xu: [upper], integers: [0], rows: [([(0, 1)], -.infinity, 100)])
            return try #require(try await ReviewTRE01Step4.solved(lp)).rootFixings(below: below)
        }
        // The root is −8 at x = 8. Below −5.5 the room is 2.5: x ≥ 6, and x = 6 is worth −6.
        #expect(try await fixings(upper: 8, below: -5.5) == [BoundChange(column: 0, lower: 6, upper: 8)])
        // At the edge: x = 6 is worth the cutoff itself, and is kept.
        #expect(try await fixings(upper: 8, below: -6) == [BoundChange(column: 0, lower: 6, upper: 8)])
        // From 8.5 the rule would say x ≥ 8.5 − 2 below −5.9, and lose x = 6 with −6.
        #expect(try await fixings(upper: 8.5, below: -5.9).isEmpty)
    }

    /// Every better point stays inside: 60 small integer models with whole data, under the
    /// cutoff of each of up to 12 of their points as the incumbent, every enumerated point with
    /// an objective below the cutoff meets every global fixing. Data of this size leaves no
    /// multiplier of the wrong sign (finding 1 needs one).
    @Test func theFixingsKeepEveryBetterPointOfHealthyModels() async throws {
        var generator = SeededGenerator(seed: 401)
        var fired = 0
        for _ in 0..<60 {
            let n = Int.random(in: 3...5, using: &generator)
            let rows = (0..<Int.random(in: 1...3, using: &generator)).map { _ in
                (entries: (0..<n).map { ($0, Double(Int.random(in: 1...9, using: &generator))) },
                 lower: Double(Int.random(in: 3...20, using: &generator)), upper: Double.infinity)
            }
            let lp = ReviewTRE01Step4.problem(
                c: (0..<n).map { _ in Double(Int.random(in: -3...12, using: &generator)) },
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 4, count: n),
                integers: (0..<n).map { Int32($0) }, rows: rows)
            guard let search = try await ReviewTRE01Step4.solved(lp),
                let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty
            else { continue }
            let values = points.map { lp.internalObjective(at: $0) }
            for k in stride(from: 0, to: points.count, by: Swift.max(1, points.count / 12)) {
                let cutoff = search.cutoff(for: values[k])
                let fixings = search.rootFixings(below: cutoff)
                fired += fixings.count
                for (point, value) in zip(points, values) where value < cutoff {
                    for fixing in fixings {
                        let v = point[Int(fixing.column)]
                        if v < fixing.lower || v > fixing.upper { Issue.record("\(point) with \(value) is outside \(fixing)") }
                    }
                }
            }
        }
        #expect(fired > 300, "the rule fixed \(fired) times")
    }

    /// p (binary) and v (continuous) in two rows that leave p ≤ 0.75, beside a knapsack: the
    /// probe closes p = 1, so the root has the one child p = 0, solved before any incumbent. The
    /// cost of v leaves no objective step.
    private static func oneChildModel(capacity: Double) -> CompiledLP {
        let profit = [10.3, 9.1, 8.2, 7.7, 6.1, 5.3] + [Double](repeating: 0.31, count: 8)
        let weight = [7.0, 6, 6, 5, 5, 4] + [Double](repeating: 3, count: 8)
        let n = profit.count + 2
        return ReviewTRE01Step4.problem(
            c: [-0.04, 0.001] + profit.map { -$0 }, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), integers: [0] + (2..<n).map { Int32($0) },
            rows: [
                ([(0, 1), (1, 1)], -.infinity, 1.2), ([(0, 1), (1, -1)], -.infinity, 0.3),
                (weight.enumerated().map { ($0.offset + 2, $0.element) }, -.infinity, capacity),
            ])
    }

    /// How far the final bound of a search with the option on lies above the cutoff of its
    /// incumbent: 0 when a fixing under the last incumbent changed a global bound.
    private static func margin(
        _ handed: RootBoundEngine.Handed, cuts: Cuts = .none, capacity: Double = 16
    ) async throws
        -> (margin: Double, rounds: Int)
    {
        let answer = try await BranchAndBound(
            engine: RootBoundEngine(handed: handed), branching: .strong(candidates: 20), heuristics: .none, cuts: cuts,
            search: ReviewTRE01Step4.on, deterministic: true, presolveRules: []
        ).solve(oneChildModel(capacity: capacity), context: SolveContext())
        #expect(answer.status == .optimal)
        let objective = try #require(answer.objectiveValue)
        return (try #require(answer.bound) - (objective - Gap().slack(for: objective)), answer.cuts.rounds)
    }

    /// `runSearch` hands the fixing the root LP's checked bound and not its objective: with the
    /// engine's bound the fixing fires, with none, or with one 100 lower, it does not. (A
    /// `rootCheckedBound` of `rootObjective` passes every test of the group.)
    @Test func theSearchHandsTheFixingTheEnginesCheckedBound() async throws {
        #expect(try await Self.margin(.asChecked).margin == 0)
        #expect(try await Self.margin(.none).margin > 0)
        #expect(try await Self.margin(.lowered(100)).margin > 0)
    }

    /// Reading 4b: after a finished round of the cut loop nothing is fixed globally, though the
    /// engine has a checked bound. (Without the line `rootCheckedBound = nil` the bound of the
    /// root before the cuts would stand beside the reduced costs of the last re-solve,
    /// and the margin is 0 on this model: run as a mutant.)
    @Test func theFixingIsSkippedAfterAFinishedCutRound() async throws {
        let covers = Cuts(gomory: false, knapsackCover: true, maxRounds: 1)
        let answer = try await Self.margin(.asChecked, cuts: covers, capacity: 13)
        #expect(answer.rounds > 0)
        #expect(answer.margin > 0)
    }

    /// Four workers that tighten the global bounds while the others read them give the answer
    /// of the search without the option.
    @Test func severalWorkersTighteningGiveTheSameOptimum() async throws {
        for seed in UInt64(1)...12 {
            let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 2)
            var context = SolveContext()
            context.threads = 4
            let off = try await BranchAndBound(gap: Gap(relative: 0, absolute: 1e-9)).solve(lp, context: context)
            let with = try await BranchAndBound(search: ReviewTRE01Step4.on, gap: Gap(relative: 0, absolute: 1e-9))
                .solve(lp, context: context)
            #expect(with.status == off.status, "seed \(seed)")
            if let a = off.objectiveValue, let b = with.objectiveValue { #expect(abs(a - b) <= 1e-7, "seed \(seed)") }
        }
    }
}
