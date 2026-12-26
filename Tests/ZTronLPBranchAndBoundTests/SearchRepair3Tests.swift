import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The third repair pass of the search (2026-12-23): green, for each repair one test that healthy
// input is treated as before and one that the defect is gone, and the corrected twins of older
// tests whose expectation a repair made wrong. What is open is in
// `SearchRepair3FindingTests.swift`.

/// A node engine whose root, nodes and whole solves the test gives; it counts the whole solves and
/// the roots.
private struct ScriptedEngine: NodeLPStrategy {
    actor Tally {
        private(set) var solves = 0
        private(set) var roots = 0
        func note() { solves += 1 }
        func noteRoot() { roots += 1 }
    }
    typealias State = Int
    struct Worker {}
    let root: NodeLPResult<Int>
    let node: @Sendable ([BoundChange]) -> NodeLPResult<Int>
    let whole: @Sendable (CompiledLP) -> SolveRecord
    /// The root of a second search, where the search under test runs one.
    var second: NodeLPResult<Int>? = nil
    let tally = Tally()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await tally.note()
        return whole(problem)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        await tally.noteRoot()
        guard let second, await tally.roots > 1 else { return root }
        return second
    }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { node(changes) }
    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }

    static func optimal(_ objective: Double, _ x: [Double], _ d: [Double], checked: Double?) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: d), state: 0, iterations: 1, dualBound: checked)
    }
}

/// `Simplex` with its own solves counted: the root and the nodes are not among them.
private struct SolveCountingSimplex: NodeLPStrategy {
    let inner: Simplex
    let tally = ScriptedEngine.Tally()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        await tally.note()
        return try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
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

/// `UnresolvedLeaf` of `SearchRepairFindingTests.swift` with the miss as a parameter: min x0 + k·x1
/// with x0 + x1 ≥ `demand`, x0 binary, x1 in [0, 5]. At x0 = 0 the optimum is k·demand, at x0 = 1 it
/// is 1. The engine answers the LP of the leaf x0 = 0 with a point that misses the row by `miss`, in
/// the node and in the whole solve; its bounds are honest. The rule for incumbents allows this row
/// 1e-7 and the checker of §13.4 1e-6, so a miss of 3e-7 is refused by the first alone and one of
/// 3e-6 by both. The leaf is the first child for a demand up to 0.5 and the second above it.
private struct PlantedLeaf {
    var miss: Double
    var k = 1.5
    var demand = 0.5
    /// An upper side of the row; below 1 it leaves x0 = 1 without a point.
    var most = Double.infinity
    var sense = ObjectiveSense.minimize
    /// The checked bound of the leaf's node LP; the LP's value when there is none here.
    var nodeBound: Double?? = .none
    /// The answer of the leaf's whole solve; the point of the node LP when there is none here.
    var answer: SolveStatus? = nil

    var point: [Double] { [0, demand - miss] }
    var value: Double { k * (demand - miss) }

    var lp: CompiledLP {
        let s: Double = sense == .maximize ? -1 : 1
        return denseMIP(c: [s, s * k], rows: [[1, 1]], rl: [demand], ru: [most], xu: [1, 5], integer: [0], sense: sense)
    }

    var engine: ScriptedEngine {
        let (value, k, point, answer, checked) = (value, k, point, answer, nodeBound ?? .some(value))
        let s: Double = sense == .maximize ? -1 : 1
        let leaf = ScriptedEngine.optimal(value, point, [1 - k, 0, k], checked: checked)
        let other = most < 1
            ? NodeLPResult<Int>(outcome: .infeasible, state: 0, iterations: 1)
            : ScriptedEngine.optimal(1, [1, 0], [1, k, 0], checked: 1)
        return ScriptedEngine(
            root: ScriptedEngine.optimal(demand, [demand, 0], [0, k - 1, 1], checked: demand),
            node: { changes in changes.contains { $0.column == 0 && $0.upper == 0 } ? leaf : other },
            whole: { problem in
                #expect(problem.xu[0] == 0 && problem.integerColumns.isEmpty, "only the leaf is solved whole")
                if let answer { return SolveRecord(status: answer) }
                return SolveRecord(
                    status: .optimal, objectiveValue: s * value, primal: point,
                    reducedCosts: [1 - k, 0, k].map { s * $0 })
            })
    }

    /// One deterministic search, or with `threads` one of so many workers.
    func solve(
        gap: Gap = Gap(), threads: Int? = nil
    ) async throws -> (answer: BranchAndBoundAnalysis<SolveRecord>, wholeSolves: Int) {
        let engine = engine
        var context = SolveContext()
        context.threads = threads
        let answer = try await BranchAndBound(
            engine: engine, branching: .mostFractional, heuristics: .none, gap: gap, deterministic: threads == nil,
            presolveRules: []
        ).solve(lp, context: context)
        return (answer, await engine.tally.solves)
    }
}

/// The two models of the review of DEF-04 whose returned points the checker of §13.4 rejects, bit for
/// bit (`ReviewDEF04Models`, private to its file): pairs of coefficients of 1e5 to 1e10 whose terms
/// cancel beside a side of ordinary size.
private enum CancellingModels {
    /// An LP of 9 columns and 4 rows.
    static func cancel12() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(0, 0, 0x1.1ed8ec2p+35), (1, 0, 0x1.489dp+19),
            (2, 0, 0x1.ad60807p+35), (3, 0, 0x1.c3c2000000001p+18), (0, 1, -0x1.633cfbc15650ep+35),
            (1, 1, -0x1.96f64a4714f2fp+19), (2, 1, -0x1.09e002e83e679p+36), (3, 1, -0x1.17bbc9049e698p+19),
            (0, 2, 0x1.fcb09bfffffffp+27), (3, 2, 0x1.51a58p+22), (0, 3, -0x1.ec51ca5d03c44p+34),
            (3, 3, -0x1.46c7d05627e57p+29), (0, 4, 0x1.216208p+26), (1, 4, 0x1.5e3ca5p+31),
            (3, 4, 0x1.2020fc8p+32), (0, 5, -0x1.1bac9cf50a9f8p+35), (1, 5, -0x1.5753e8215355p+40),
            (3, 5, -0x1.1a71e6c974eafp+41), (0, 6, 0x1.1p+3), (3, 6, -0x1.8147ae147ae14p+2),
            (0, 7, -0x1.1666666666666p+2), (1, 7, 0x1.8a3d70a3d70a4p+2), (3, 7, -0x1.7d70a3d70a3d7p+2),
            (0, 8, 0x1.670a3d70a3d71p+2), (1, 8, 0x1.6e147ae147ae1p+2), (2, 8, -0x1.0ae147ae147aep+2)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 4, cols: 9, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [-0x1.7126e978d4fdfp-1, -0x1.e872b020c49bap-2, -0x1.c10624dd2f1aap+0, -0x1.13f7ced916873p+0,
                -0x1.476c8b439581p+1, -0x1.c126e978d4fdfp+1, 0x1.2872b020c49bap+1, -0x1.3be76c8b43958p-1,
                0x1.66e978d4fdf3bp-1],
            xl: [0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0],
            xu: [0x1.642cbfb15b574p+7, 0x1.5d269ad42c3cap+6, 0x1.2fd3f7ced9168p+4, 0x1.39ee45c358afcp-3,
                0x1.41d288ce703bp+6, 0x1.26148f033da23p-3, 0x1.7914e3bcd35a8p+2, 0x1.6a1ee675147f1p+0,
                0x1.6047f562174c5p+0],
            rl: [-.infinity, 0x1.2d793414d2fe8p+4, -0x1.af40c6da19918p+2, -0x1.26f524eb53397p+5],
            ru: [0x1.5e21c96547623p+5, .infinity, -0x1.af40c6da19918p+2, -0x1.26f524eb53397p+5],
            integerColumns: [])
    }

    /// A mixed model of 8 columns, 2 of them integer, and 6 rows.
    static func cancelmip187() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(0, 0, 0x1.3dc46b5p+35), (1, 0, 0x1.89a10bp+31),
            (2, 0, 0x1.38d78p+19), (3, 0, 0x1.3c77ap+22), (4, 0, 0x1.9123a68p+34), (0, 1, -0x1.76841411f5a25p+45),
            (1, 1, -0x1.cfecf256b6118p+41), (2, 1, -0x1.70b5fbf7e7eaap+29), (3, 1, -0x1.74fbda49c52f8p+32),
            (4, 1, -0x1.d8c6e774d8a23p+44), (0, 2, 0x1.19557cp+26), (1, 2, 0x1.d953ep+22), (2, 2, 0x1.22080cp+26),
            (4, 2, 0x1.9b7edd7p+35), (5, 2, 0x1.b86ep+18), (0, 3, -0x1.5d6ccc634f017p+32),
            (1, 3, -0x1.25f1835971efp+29), (2, 3, -0x1.683a4120aa185p+32), (4, 3, -0x1.ff16ee7a29cfap+41),
            (5, 3, -0x1.1183661f5d1d1p+25), (0, 4, 0x1.18d981b8p+36), (3, 4, 0x1.d3009ccp+33),
            (5, 4, 0x1.0f4d2p+23), (0, 5, -0x1.0b84c40952b34p+37), (3, 5, -0x1.bcd5d6a108e32p+34),
            (5, 5, -0x1.026c692673bfap+24), (1, 6, 0x1.1eb851eb851ecp-3), (4, 6, 0x1.1dc28f5c28f5cp+3),
            (1, 7, 0x1.c3d70a3d70a3dp+1), (2, 7, 0x1.bd70a3d70a3d7p+1), (3, 7, -0x1.35c28f5c28f5cp+2)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 6, cols: 8, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [0x1.8d4fdf3b645a2p-1, -0x1.d1eb851eb851fp-1, -0x1.5ae147ae147aep+0, 0x1.c353f7ced9168p+1,
                0x1.e5604189374bcp-1, 0x1.c189374bc6a7fp-1, -0x1.ddb22d0e56042p+0, 0x1.422d0e5604189p+1],
            xl: [0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0],
            xu: [0x1.92fb15b573eabp+5, 0x1.a5e9d4449052dp-4, 0x1.42aecbfb15b57p+6, 0x1.99d4738a3b57cp-1,
                0x1.c0ea7ef9db22dp+6, 0x1.d568a71de69adp+6, 0x1p+1, 0x1.4p+2],
            rl: [-0x1.6589374bc6a8p-4, 0x1.251eae2e147aep+2, -.infinity, -0x1.3cce8f5c28f5cp+2,
                0x1.41b3a5e353f7cp+2, 0x1.3b851e8p+2],
            ru: [.infinity, .infinity, 0x1.051eb7ae147aep+0, -0x1.3cce8f5c28f5cp+2, .infinity, 0x1.3b851e8p+2],
            integerColumns: [6, 7])
    }

    /// The row that `x` misses by the most, in units of what the checker of §13.4 allows it.
    static func worstRow(_ lp: CompiledLP, _ x: [Double]) -> (row: Int, miss: Double, limit: Double) {
        let activity = lp.compensatedRowActivity(at: x)
        var worst = (row: 0, miss: 0.0, limit: 1.0)
        for i in 0..<lp.m {
            for (side, miss) in [(lp.rl[i], lp.rl[i] - activity[i]), (lp.ru[i], activity[i] - lp.ru[i])] where side.isFinite {
                let limit = 1e-6 * max(1, abs(side))
                if miss / limit > worst.miss / worst.limit { worst = (i, miss, limit) }
            }
        }
        return worst
    }
}

@Suite struct SearchRepair3Tests {
    private typealias R = ReviewTRE01Step3

    /// The events of a point that only one of the two rules for points passes, by their details.
    private static func taken<A: SolutionAnalysis>(_ answer: A) -> [String] {
        answer.defenses.filter { $0.kind == .pointRulesDisagreed }.map(\.detail)
    }
    private static func unresolved<A: SolutionAnalysis>(_ answer: A) -> [String] {
        answer.warnings.filter { $0.contains("unresolved") }
    }

    // MARK: A leaf whose point the final check accepts

    /// The defect, scripted: the point of a leaf that the rule for incumbents refuses twice and the
    /// final check accepts is the incumbent, and the search ends with a proof: the optimum is
    /// 0.75, the point is worth 4.5e-7 less and misses the row by 3e-7, where the checker allows
    /// 1e-6. One whole solve comes first, as before. One event, with a warning, says what the
    /// point misses, by how much, and what the two rules allow. The same for a maximization, and
    /// with the leaf after the other one.
    @Test func theSearchTakesALeafTheFinalCheckAccepts() async throws {
        for (demand, sense) in [(0.5, ObjectiveSense.minimize), (0.5, .maximize), (0.6, .minimize)] {
            let leaf = PlantedLeaf(miss: 3e-7, demand: demand, sense: sense)
            #expect(!IncumbentRule.admits(leaf.point, on: leaf.lp, feasibility: 1e-7), "premise")
            #expect(FinalCheck.isAcceptedByTheChecker(leaf.point, on: leaf.lp), "premise")
            let flip: Double = sense == .maximize ? -1 : 1
            let (answer, solves) = try await leaf.solve()
            #expect(answer.status == .optimal, "\(demand), \(sense): \(answer.status)")
            #expect(answer.primal == leaf.point && answer.objectiveValue == flip * leaf.value)
            let bound = flip * (answer.bound ?? .nan)
            #expect(bound <= leaf.value && bound >= leaf.value - 1e-4, "\(demand), \(sense): \(bound)")
            #expect(solves == 1 && Self.unresolved(answer).isEmpty && answer.finalChecks == 1)
            let events = Self.taken(answer)
            #expect(events.count == 1 && answer.defenses.count == 1, "\(answer.defenses)")
            let text = events.first ?? ""
            #expect(text.contains("row") && text.contains("is missed by \(demand - leaf.point[1])"), "\(text)")
            #expect(text.contains("the checker of §13.4 1e-06"), "\(text)")
            #expect(answer.warnings.count == 1 && answer.warnings.first?.contains(text) == true, "\(answer.warnings)")
        }
    }

    /// The other side of the same line: a point that both rules refuse is not taken, whatever it is
    /// worth, and nothing says it was.
    @Test func aLeafTheFinalCheckRefusesIsNotTaken() async throws {
        for miss in [1.1e-6, 3e-6, 1e-3] {
            let leaf = PlantedLeaf(miss: miss)
            #expect(!FinalCheck.isAcceptedByTheChecker(leaf.point, on: leaf.lp), "premise")
            let (answer, _) = try await leaf.solve()
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(miss): \(answer.status)")
            #expect(answer.primal == [1, 0] && Self.taken(answer).isEmpty && Self.unresolved(answer).count == 1)
        }
    }

    /// What the tree gets for a leaf that is taken: the smaller of the leaf's bound and the point's
    /// objective. Here the bound the node came with, 0.5, is the leaf's exact optimum and more than
    /// the point's 0.4999997: handed over as it is, with a gap this small, it would stand above the
    /// incumbent, and the tree would call the two a contradiction.
    @Test func theBoundOfATakenLeafIsAtMostItsPointsObjective() async throws {
        let leaf = PlantedLeaf(miss: 3e-7, k: 1)
        let engine = leaf.engine
        for (step, handedOver) in [(0.0, 0.4999997), (1, .infinity)] {
            let search = await ScriptedTree.search(engine, objectiveStep: step)
            let node = Node<Int>(
                id: 1, changes: [BoundChange(column: 0, lower: 0, upper: 0)], bound: 0.5, depth: 1, estimate: 0.5,
                parentState: nil, branch: nil, attempt: 0)
            var worker = engine.makeWorker(lp: search.lp, context: search.context)
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.children.isEmpty)
            #expect(expansion.pruned == handedOver, "step \(step): \(expansion.pruned)")
            #expect(await search.tree.incumbent.objective == 0.4999997)
            #expect(await search.tree.incumbent.x == leaf.point)
        }
        // In whole searches the proof stands, down to a gap of 1e-9.
        for gap in [Gap(), Gap(relative: 0, absolute: 1e-9)] {
            let (answer, _) = try await PlantedLeaf(miss: 3e-7).solve(gap: gap)
            #expect(answer.status == .optimal, "\(answer.status), \(answer.warnings)")
            #expect(!answer.warnings.contains { $0.contains("the bound was not used") }, "\(answer.warnings)")
        }
    }

    /// Healthy input: no search of 160 on small models takes a point by the final check's rule or
    /// solves a leaf whole, with both simplex methods. (That those searches are what they were to
    /// the last bit is `SearchRepairTests.theSearchesOfHealthyModelsAreUnchanged`.)
    @Test func noHealthySearchTakesAPointByTheFinalChecksRuleAlone() async throws {
        for method in [Simplex.Method.primal, .dual] {
            for seed in UInt64(1)...40 {
                for lp in [
                    InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 2),
                    InstanceGenerator.randomMILP(
                        rows: 6, columns: 18, seed: seed, integerFraction: 0.6, upper: 3, integralData: false),
                ] {
                    let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true)
                        .solve(lp, context: SolveContext())
                    #expect(answer.status == .optimal && answer.defenses.isEmpty, "\(method), seed \(seed)")
                }
            }
        }
    }

    // MARK: An optimum that the engine's own multipliers do not prove

    /// max x with x ≤ 4 and x in [0, 10], or min −x: the engine calls a point optimal at the root,
    /// with a checked bound, and gives another record for its own solve.
    private static func pureLP(
        root x: Double, checked: Double?, whole: SolveRecord, sense: ObjectiveSense = .minimize
    ) async throws -> (answer: BranchAndBoundAnalysis<SolveRecord>, wholeSolves: Int) {
        let lp = denseMIP(
            c: [sense == .maximize ? 1 : -1], rows: [[1]], rl: [-.infinity], ru: [4], xu: [10], integer: [], sense: sense)
        let engine = ScriptedEngine(
            root: ScriptedEngine.optimal(-x, [x], [-1, 0], checked: checked), node: { _ in fatalError("a pure LP has no node") },
            whole: { problem in
                #expect(problem.xu == [10], "the problem as given is solved, not the presolve's copy")
                return whole
            })
        let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp, context: SolveContext())
        return (answer, await engine.tally.solves)
    }
    private static let unprovenRoot = BranchAndBound<ScriptedEngine>.unprovenRootWarning

    /// The defect, scripted: a pure LP whose root stops at x = 1 with a checked bound of −4. The
    /// engine's own solve of the problem finds the optimum, and that is the answer, with one
    /// warning; the root analysis is that solve's. In both senses.
    @Test func aBetterOptimumOfAnUnprovenRootIsTheAnswer() async throws {
        for (sense, flip) in [(ObjectiveSense.minimize, 1.0), (.maximize, -1)] {
            let whole = SolveRecord(status: .optimal, objectiveValue: flip * -4, primal: [4])
            let (answer, solves) = try await Self.pureLP(root: 1, checked: -4, whole: whole, sense: sense)
            #expect(answer.status == .optimal && answer.primal == [4], "\(sense): \(answer.status)")
            #expect(answer.objectiveValue == flip * -4 && answer.bound == flip * -4 && answer.gap == 0)
            #expect(answer.incumbentHistory.map(\.objective) == [flip * -4] && answer.root.primal == [4])
            #expect(answer.warnings == [Self.unprovenRoot] && answer.defenses.isEmpty, "\(answer.warnings)")
            #expect(solves == 1 && answer.finalChecks == 1)
        }
    }

    /// Where the engine's own solve has no optimum that passes, or one that the root's point beats,
    /// nothing is proven beyond the checked bound, and the answer says so: the root's point,
    /// `.feasible`, that bound and its gap. The reason is that of the solve where a limit ended it.
    @Test func anUnprovenRootWithoutABetterAnswerIsFeasibleAndNotOptimal() async throws {
        let limit = SolveStatus.noSolution(stoppedBy: .timeLimit)
        for whole in [
            SolveRecord(status: limit), SolveRecord(status: .numericalFailure("planted")), SolveRecord(status: .unbounded),
            SolveRecord(status: .infeasible), SolveRecord(status: .optimal, objectiveValue: -5, primal: [5]),
            SolveRecord(status: .optimal, objectiveValue: -0.5, primal: [0.5]),
            SolveRecord(status: .optimal, objectiveValue: -4, primal: []), SolveRecord(status: .optimal),
        ] {
            for (sense, flip) in [(ObjectiveSense.minimize, 1.0), (.maximize, -1)] {
                let (answer, solves) = try await Self.pureLP(root: 1, checked: -4, whole: whole, sense: sense)
                let reason = whole.status == limit ? StopReason.timeLimit : .searchExhausted
                #expect(answer.status == .feasible(stoppedBy: reason), "\(whole.status): \(answer.status)")
                #expect(answer.primal == [1] && answer.objectiveValue == flip * -1, "\(whole.status)")
                #expect(answer.bound == flip * -4 && answer.gap == 3, "\(whole.status): \(answer.bound ?? .nan)")
                #expect(answer.warnings == [Self.unprovenRoot] && solves == 1, "\(whole.status): \(answer.warnings)")
            }
        }
    }

    /// Healthy input: the engine's own solve that finds nothing better leaves the root's answer as
    /// it was, `.optimal` and without a warning; and a root whose checked bound is within
    /// 1e-6 of its objective, or that has none, is not solved again.
    @Test func aRootThatIsConfirmedOrProvenKeepsItsAnswer() async throws {
        for (x, checked, optimum, wholeSolves) in [
            (4.0, Double?.some(-7), 4.0, 1), (3.999999, -7, 4, 1), (4, -7, 3.999999, 1), (4, -4 - 3.9e-6, 4, 0),
            (4, -4, 4, 0), (1, nil, 4, 0),
        ] {
            let whole = SolveRecord(status: .optimal, objectiveValue: -optimum, primal: [optimum])
            let (answer, solves) = try await Self.pureLP(root: x, checked: checked, whole: whole)
            #expect(answer.status == .optimal && answer.primal == [x], "\(x), \(checked as Any): \(answer.status)")
            #expect(answer.objectiveValue == -x && answer.bound == -x && answer.gap == 0)
            #expect(answer.warnings.isEmpty && answer.root.primal == nil, "\(answer.warnings)")
            #expect(solves == wholeSolves, "\(x), \(checked as Any): \(solves)")
        }
    }

    /// Healthy input, with the real engines: none of 212 LPs with a known optimum is solved twice,
    /// among them degenerate ones, ones with columns that have no bound, and LPs on the
    /// Hilbert matrix with a condition number up to 1e10. With a reduced problem neither.
    @Test func noHealthyPureLPIsSolvedTwice() async throws {
        var lps = InstanceGenerator.constructedSuite(count: 200, seed: 20_261_223, maxSize: (rows: 24, columns: 48))
        for order in 3...8 {
            for form in [HilbertForm.equality, .covering] {
                lps.append(InstanceGenerator.hilbert(order: order, form: form))
            }
        }
        for method in [Simplex.Method.primal, .dual] {
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                let engine = SolveCountingSimplex(inner: Simplex(method))
                for instance in lps {
                    let answer = try await BranchAndBound(engine: engine, presolve: presolve, deterministic: true)
                        .solve(instance.lp, context: SolveContext())
                    #expect(answer.status == .optimal, "\(method), \(presolve), seed \(instance.seed): \(answer.status)")
                    #expect(answer.defenses.isEmpty, "\(method), \(presolve), seed \(instance.seed): \(answer.warnings)")
                    let miss = abs((answer.objectiveValue ?? .nan) - instance.objective)
                    #expect(miss <= 1e-6 * Swift.max(1, abs(instance.objective)), "\(method), \(presolve), seed \(instance.seed)")
                }
                #expect(await engine.tally.solves == 0, "\(method), \(presolve)")
            }
        }
    }

    /// The defect with a reduced problem: the problem as given is solved whole here too, and the root
    /// analysis is that solve's, not one of the presolved relaxation.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func anUnprovenRootOfAReducedProblemIsSolvedOnceMoreToo(_ method: Simplex.Method) async throws {
        let lp = DoubletonRepairFindingSearchTests.model().relaxed()
        let answer = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(method): \(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) + 2.471428571) < 1e-6, "\(answer.objectiveValue ?? .nan)")
        #expect(answer.primal?.count == lp.n && answer.root.primal == answer.primal)
        #expect(answer.warnings == [BranchAndBound<Simplex>.unprovenRootWarning], "\(answer.warnings)")
    }

    /// The same where the presolve decided an integer column, z = 2 in min z − x with x + z ≤ 6: the
    /// engine does not look for whole numbers, so it gets the reduced problem, and its optimum
    /// goes through the expansion.
    @Test func anUnprovenRootBehindADecidedIntegerColumnIsSolvedReduced() async throws {
        let lp = denseMIP(c: [-1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [6], xl: [0, 2], xu: [10, 2], integer: [1])
        let engine = ScriptedEngine(
            root: ScriptedEngine.optimal(1, [1], [-1, 0], checked: -2), node: { _ in fatalError("a pure LP has no node") },
            whole: { problem in
                #expect(problem.n == 1 && problem.integerColumns.isEmpty, "\(problem.n) columns")
                return SolveRecord(status: .optimal, objectiveValue: -2, primal: [4])
            })
        let answer = try await BranchAndBound(
            engine: engine, presolve: .reduce, deterministic: true, presolveRules: .fixedColumns
        ).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal && answer.primal == [4, 2] && answer.objectiveValue == -2, "\(answer.status)")
        #expect(answer.warnings == [ReducedRoot.warning, Self.unprovenRoot], "\(answer.warnings)")
        #expect(await engine.tally.solves == 1)
    }

    // MARK: A point that only one of the two rules for points passes

    /// min x2 with 1e10·x0 − 1e10·x1 + x2 ≥ 1 and x0 = x1 = 50. The terms of the row are 5e11 beside a
    /// side of 1: the rule for incumbents allows the row 2.2 and the checker of §13.4 1e-6. The
    /// engine stops at x2 = `root` with a checked bound of 1, the optimum.
    private static func cancelling(
        root: Double, whole: SolveRecord
    ) async throws -> (answer: BranchAndBoundAnalysis<SolveRecord>, wholeSolves: Int) {
        let lp = denseMIP(
            c: [0, 0, 1], rows: [[1e10, -1e10, 1]], rl: [1], ru: [.infinity], xl: [50, 50, 0], xu: [50, 50, 10], integer: [])
        let engine = ScriptedEngine(
            root: ScriptedEngine.optimal(root, [50, 50, root], [0, 0, 0, 1], checked: 1),
            node: { _ in fatalError("a pure LP has no node") }, whole: { _ in whole })
        let answer = try await BranchAndBound(engine: engine, deterministic: true, presolveRules: [])
            .solve(lp, context: SolveContext())
        return (answer, await engine.tally.solves)
    }

    /// The defect, scripted: the root's point misses the row by a half, which the rule for
    /// incumbents lets through. The engine solves the problem once more, and the closer of the two
    /// points is the answer, with its own objective. One that the checker still rejects carries
    /// the event, with the row, the miss and the limit; one it accepts carries nothing. The
    /// root's point stays where the other is further away, or worse than the root's bound (a
    /// closer point that is not the optimum), or there is none.
    @Test func theCloserOfTwoPointsIsTheAnswerAndSaysWhatItMisses() async throws {
        func optimum(_ x: Double) -> SolveRecord { SolveRecord(status: .optimal, objectiveValue: x, primal: [50, 50, x]) }
        for (whole, kept) in [
            (optimum(1), 1), (optimum(0.75), 0.75), (optimum(0.25), 0.5), (optimum(1.5), 0.5),
            (SolveRecord(status: .infeasible), 0.5), (SolveRecord(status: .numericalFailure("planted")), 0.5),
            (SolveRecord(status: .noSolution(stoppedBy: .timeLimit)), 0.5),
        ] {
            let (answer, solves) = try await Self.cancelling(root: 0.5, whole: whole)
            let label = "\(whole.status) \(whole.primal ?? []): \(answer.status) \(answer.primal ?? [])"
            #expect(answer.status == .optimal && answer.primal == [50, 50, kept] && answer.objectiveValue == kept, "\(label)")
            #expect(answer.bound == kept && answer.gap == 0 && solves == 1 && answer.finalChecks == 1, "\(label)")
            #expect(answer.root.primal == (kept == 0.5 ? nil : [50, 50, kept]), "\(label)")
            if kept == 1 {
                #expect(answer.defenses.isEmpty && answer.warnings.isEmpty, "\(answer.warnings)")
            } else {
                #expect(answer.defenses.map(\.kind) == [.pointRulesDisagreed] && answer.warnings.count == 1, "\(answer.warnings)")
                let detail = try #require(answer.defenses.first).detail
                #expect(detail.contains("row c1 is missed by \(1 - kept); ") && detail.hasSuffix("the checker of §13.4 1e-06"), "\(detail)")
                #expect(answer.warnings.allSatisfy { $0.contains(detail) }, "\(answer.warnings)")
            }
        }
    }

    /// The defect with the real engines, on the two models of the review of DEF-04: an answer the
    /// checker rejects says by how much it misses which row. On the LP the point is now as close
    /// as that of the engine alone.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func anAnswerTheCheckerRejectsCarriesTheMiss(_ method: Simplex.Method) async throws {
        for (lp, value) in [(CancellingModels.cancel12(), -338.77907145580), (CancellingModels.cancelmip187(), 57.8287)] {
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                let answer = try await BranchAndBound(engine: Simplex(method), presolve: presolve, deterministic: true).solve(lp)
                let x = try #require(answer.primal), worst = CancellingModels.worstRow(lp, x)
                #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - value) < 1e-4, "\(answer.status)")
                try #require(worst.miss > worst.limit, "the premise: \(method), \(presolve) misses a row by \(worst.miss)")
                let events = answer.defenses.filter { $0.kind == .pointRulesDisagreed }
                #expect(events.count == 1, "\(method), \(presolve): \(answer.warnings)")
                let place = "row \(lp.names.row(worst.row)) is missed by \(worst.miss); "
                #expect(events.allSatisfy { $0.detail.contains(place) }, "\(place)\(events)")
                #expect(answer.warnings.contains { $0.contains(place) }, "\(answer.warnings)")
                if lp.integerColumns.isEmpty { #expect(worst.miss < 1e-4, "\(method), \(presolve): \(worst.miss)") }
            }
        }
    }

    /// Healthy input: a pure LP whose root point the checker accepts is not solved again and says
    /// nothing, where terms cancel too, up to the checker's limit; `noHealthyPureLPIsSolvedTwice` has
    /// 212 more. Nor does an answer say anything that the checker accepts and the rule for
    /// incumbents refuses: the LP of the review of DEF-04.9, whose point misses a side of 46,230
    /// by 7.7e-5.
    @Test func aPointTheCheckerAcceptsIsNotSolvedAgainAndSaysNothing() async throws {
        for root in [1, 1 - 5e-7, 1 - 9e-7] {
            let (answer, solves) = try await Self.cancelling(root: root, whole: SolveRecord(status: .numericalFailure("not asked")))
            #expect(answer.status == .optimal && answer.primal == [50, 50, root] && solves == 0, "\(root): \(answer.status), \(solves)")
            #expect(answer.warnings.isEmpty && answer.defenses.isEmpty, "\(root): \(answer.warnings)")
        }
        let wide = NodePropagationTests.problem(
            c: [0.592, 1.133, 3.364], xl: [0, 0, 0], xu: [0.7534564, 0.8102742, 1891.6919], integers: [],
            rows: [
                ([(0, 77629.0), (1, -0.445), (2, -44.766)], -46229.88853020591, .infinity),
                ([(0, -0.18286), (1, 2.783), (2, -68909.0)], -.infinity, -83752882.26110461),
            ])
        for engine in [Simplex(.primal), Simplex(.dual)] {
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                let answer = try await BranchAndBound(engine: engine, presolve: presolve, deterministic: true).solve(wide)
                #expect(answer.status == .optimal && answer.defenses.isEmpty, "\(engine.method), \(presolve): \(answer.warnings)")
            }
        }
    }

    /// The optimum of a reduced problem without integer columns: x + z ≤ 6 with z = 2, integer or
    /// not, taken out by the presolve, and a root at x = 4 + `miss`. The rule for incumbents allows
    /// the row 1e-7 and the checker 6e-6. A point that both take is the answer (healthy input: one
    /// root run). One that the rule for incumbents refuses is dropped, and the search runs once
    /// more as with `.boundsOnly`. Its answer is the answer, with the iterations of both; where it
    /// has no point, the dropped one is, if the checker takes it.
    @Test(arguments: [[], [1]])
    func theOptimumOfAReducedProblemIsJudgedAndSearchedOnceMore(_ integer: [Int]) async throws {
        let lp = denseMIP(c: [-1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [6], xl: [0, 2], xu: [10, 2], integer: integer)
        let dropped = BranchAndBound<ScriptedEngine>.droppedCandidatesWarning(1)
        let seconds = [
            ScriptedEngine.optimal(-2, [4, 2], [0, 2, -1], checked: -2),
            NodeLPResult(outcome: .infeasible, state: 0, iterations: 1), NodeLPResult(outcome: .limit, state: 0, iterations: 1),
        ]
        for (miss, admitted, accepted) in [
            (0, true, true), (5e-8, true, true), (3e-6, false, true), (5.9e-6, false, true), (7e-6, false, false),
            (1e-3, false, false),
        ] {
            for (k, second) in seconds.enumerated() {
                let engine = ScriptedEngine(
                    root: ScriptedEngine.optimal(-2 - miss, [4 + miss], [-1, 0], checked: -2 - miss),
                    node: { _ in fatalError("no node") }, whole: { _ in fatalError("no whole solve") }, second: second)
                let answer = try await BranchAndBound(
                    engine: engine, heuristics: .none, presolve: .reduce, deterministic: true, presolveRules: .fixedColumns
                ).solve(lp, context: SolveContext())
                let roots = await engine.tally.roots
                let label = "\(miss), \(k): \(answer.status) \(answer.primal ?? []) \(answer.warnings)"
                #expect(roots == (admitted ? 1 : 2) && answer.defenses.isEmpty, "\(label)")
                if !admitted && k == 0 {
                    #expect(answer.status == .optimal && answer.primal == [4, 2] && answer.objectiveValue == -2, "\(label)")
                    #expect(answer.warnings == [dropped] && answer.lpIterations == 2 && answer.bound == -2, "\(label)")
                } else if accepted {
                    #expect(answer.status == .optimal && answer.primal == [4 + miss, 2], "\(label)")
                    #expect(answer.warnings == [ReducedRoot.warning], "\(label)")
                } else if k == 1 {
                    #expect(answer.status == .infeasible && answer.warnings == [dropped], "\(label)")
                } else {
                    guard case .numericalFailure = answer.status else { Issue.record("\(label)"); continue }
                    #expect(answer.primal == nil && answer.warnings == [dropped], "\(label)")
                }
            }
        }
    }

    /// The corrected twin of `ReducedSearchTests.aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned`
    /// and, for the LP, of `ReviewMPR02Step3Tests.theAdmissionIsAtTheSearchsFeasibilityTolerance`: the
    /// presolve solves this LP, and its point misses the first row by `big`·5e-8. Those tests ask for a
    /// failure where the rule for incumbents refuses the point, from 1.5e-7 on. It is dropped, with
    /// the warning, as they say, and the answer is that of the search with `.boundsOnly`, bit for bit.
    /// At 1e6 the checker takes the dropped point, 0.05 beside a side of 1e6, and it is worth 0.5
    /// where the optimum is 0.55; the engine's own solve presolves and ends there too.
    @Test(arguments: [(2.0, true), (3, false), (1e4, false), (1e6, false)])
    func aPresolvedOptimumTheOriginalDoesNotAdmitIsSearchedAsGiven(_ big: Double, _ admitted: Bool) async throws {
        let base = ReviewPRE22Models.freedThenLoosened(big: big)
        let lp = CompiledLP(a: base.a, c: base.c, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        let answer = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(answer.status == .optimal && plain.status == .optimal, "\(answer.status), \(plain.status)")
        #expect(IncumbentRule.admits(try #require(answer.primal), on: lp, feasibility: feasibility))
        #expect(answer.warnings.filter { $0.contains("does not admit") }.count == (admitted ? 0 : 1), "\(answer.warnings)")
        if admitted {
            #expect(abs((answer.objectiveValue ?? .nan) - (plain.objectiveValue ?? .nan)) <= 1.01e-7)
        } else {
            #expect(answer.primal == plain.primal && answer.objectiveValue == plain.objectiveValue)
            #expect(abs((answer.objectiveValue ?? .nan) - (0.5 + big * 5e-8)) <= 1e-9, "\(answer.objectiveValue ?? .nan)")
        }
    }

    /// The corrected twin of `ReviewPRE23SearchTests.theHiGHSModelsThroughTheSearch`: on none of its
    /// models does the rule for integer rows turn an optimum into `.infeasible`, but one. The
    /// equation 100x + 200y = 300.000005 has no whole solution, and HiGHS 1.16.1 calls it infeasible
    /// at tolerances of 1e-6 and 1e-9, as the default search does. Without the rule the search ends at
    /// a leaf that misses the row by 5e-6, which the checker of §13.4 takes (it allows 3e-4), and
    /// returns that point, where it called the leaf unresolved before.
    @Test func theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf() async throws {
        let inf = Double.infinity
        let models: [(c: [Double], row: [Double], lower: Double, upper: Double, from: [Double])] = [
            ([1], [0.015625], -inf, 0.046875 - 5e-8, [3]), ([1, 1], [0.015625, 0.015625], -inf, 0.078125 - 5e-8, [0, 0]),
            ([1, 1], [100, 200], -inf, 300 - 5e-6, [0, 0]), ([1, 1], [100, 200], 300 + 5e-6, 300 + 5e-6, [0, 0]),
            ([1, 1], [100, 200], 300 + 5e-8, 300 + 5e-8, [0, 0]), ([1, 0], [1, 1], 3 + 5e-7, 3 + 5e-7, [0, 0]),
            ([1, 0], [1, 1], 3 + 5e-8, 3 + 5e-8, [0, 0]),
        ]
        var turned: [Double] = []
        for m in models {
            let lp = denseMIP(
                c: m.c, rows: [m.row], rl: [m.lower], ru: [m.upper], xl: m.from, xu: m.c.map { _ in 10 },
                integer: Array(m.c.indices), sense: .maximize)
            let with = try await ReviewPRE23Search.solve(lp)
            let without = try await ReviewPRE23Search.solve(lp, rules: Presolve.Options.Rules.all.subtracting(.integerRows))
            guard with.status == .infeasible && without.status == .optimal else { continue }
            turned.append(m.upper)
            #expect(FinalCheck.isAcceptedByTheChecker(try #require(without.primal), on: lp))
            #expect(Self.taken(without).count == 1 && without.objectiveValue == 3, "\(without.warnings)")
        }
        #expect(turned == [300 + 5e-6], "\(turned)")
    }

    /// The corrected twin of `UnverifiedNodeClaimTests.findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`:
    /// the same search, whose nodes all claim to be unbounded and are dropped. That test asks for
    /// an answer without a bound, because a dropped node handed over none. It hands over the one it
    /// came with now, here the root's: the LP of `branching` is worth −0.5 at its optimum (½, 0), so
    /// no point of the problem is worth less, whatever its nodes claim. The status, the point and
    /// the warning are as they were.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aNodeDroppedAsUnboundedHandsItsBoundOver(_ method: Simplex.Method) async throws {
        let answer = try await BranchAndBound(
            engine: ClaimingNodes(inner: Simplex(method), rejected: 0), deterministic: true,
            presolveRules: UnverifiedNodeClaimTests.withoutM1
        ).solve(UnverifiedNodeClaimTests.branching)
        #expect(answer.warnings.contains { $0.contains("a node LP was unbounded although the root LP was not") })
        #expect(answer.status == .feasible(stoppedBy: .searchExhausted) && answer.objectiveValue == 0, "\(answer.status)")
        #expect(abs((answer.bound ?? .nan) + 0.5) < 1e-9, "\(answer.bound ?? .nan)")
        #expect(abs((answer.gap ?? .nan) - 0.5) < 1e-9, "\(answer.gap ?? .nan)")
    }

    /// min x0 + 1.5·x1 with x0 + x1 ≥ 0.5, x0 binary: the optimum is 0.75 at (0, 0.5). The engine calls
    /// `claimed` the optimum of a leaf (x0 = 0) or of the root, with a checked bound far below it,
    /// and answers a whole solve with `whole`.
    private static func mixed(
        claimedAtTheLeaf: Bool, claimed: [Double], checked: Double, whole: SolveRecord
    ) async throws -> (answer: BranchAndBoundAnalysis<SolveRecord>, wholeSolves: Int) {
        let lp = denseMIP(c: [1, 1.5], rows: [[1, 1]], rl: [0.5], ru: [.infinity], xu: [1, 5], integer: [0])
        let claim = ScriptedEngine.optimal(lp.internalObjective(at: claimed), claimed, [0, 0, 0], checked: checked)
        let honest = ScriptedEngine.optimal(0.5, [0.5, 0], [0, 0.5, 1], checked: 0.5)
        let engine = ScriptedEngine(
            root: claimedAtTheLeaf ? honest : claim,
            node: { changes in
                if changes.contains(where: { $0.column == 0 && $0.lower == 1 }) {
                    return ScriptedEngine.optimal(1, [1, 0], [1, 1.5, 0], checked: 1)
                }
                return claimedAtTheLeaf ? claim : ScriptedEngine.optimal(0.75, [0, 0.5], [-0.5, 0, 1.5], checked: 0.75)
            },
            whole: { problem in
                #expect(problem.integerColumns.isEmpty && (problem.xu[0] == 0) == claimedAtTheLeaf)
                return whole
            })
        let answer = try await BranchAndBound(
            engine: engine, branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []
        ).solve(lp, context: SolveContext())
        return (answer, await engine.tally.solves)
    }

    /// The defect in the tree, scripted: a leaf whose admitted point (0, 0.6), worth 0.9, is called
    /// optimal with a checked bound of 0.1. Its whole solve gives the better point, and the
    /// search ends with a proof. At the root, where the whole solve gives a fractional optimum,
    /// the search branches on it and finds the same one.
    @Test func anUnprovenLeafIsSolvedOnceMoreWhole() async throws {
        let better = SolveRecord(status: .optimal, objectiveValue: 0.75, primal: [0, 0.5], reducedCosts: [-0.5, 0, 1.5])
        let leaf = try await Self.mixed(claimedAtTheLeaf: true, claimed: [0, 0.6], checked: 0.1, whole: better)
        let fractional = SolveRecord(status: .optimal, objectiveValue: 0.5, primal: [0.5, 0], reducedCosts: [0, 0.5, 1])
        let root = try await Self.mixed(claimedAtTheLeaf: false, claimed: [1, 0], checked: 0.1, whole: fractional)
        for (answer, solves) in [leaf, root] {
            #expect(answer.status == .optimal && answer.primal == [0, 0.5], "\(answer.status) \(answer.primal ?? [])")
            #expect(answer.objectiveValue == 0.75 && (answer.bound ?? .nan) <= 0.75 && (answer.gap ?? 1) <= 1e-4)
            #expect(solves == 1 && answer.warnings.isEmpty, "\(solves): \(answer.warnings)")
        }
    }

    /// Where the whole solve of an unproven leaf gives no optimum, the leaf is closed as before with
    /// what is proven, and nothing calls it unresolved: its point is in the tree. "Infeasible"
    /// is no answer either, as the point shows; it does not make the leaf empty.
    @Test func anUnprovenLeafWithoutABetterAnswerKeepsItsBound() async throws {
        for status in [
            SolveStatus.infeasible, .unbounded, .numericalFailure("planted"), .noSolution(stoppedBy: .iterationLimit),
        ] {
            let (answer, solves) = try await Self.mixed(
                claimedAtTheLeaf: true, claimed: [0, 0.6], checked: 0.55, whole: SolveRecord(status: status))
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(status): \(answer.status)")
            #expect(answer.primal == [0, 0.6] && answer.bound == 0.55, "\(status): \(answer.bound ?? .nan)")
            #expect(solves == 1 && answer.warnings.isEmpty, "\(status): \(answer.warnings)")
        }
    }

    /// The third place of the same defect, with the real engine: at the node x2 ≥ 1 the dual simplex
    /// stops at the cutoff, −2.1859, with multipliers that prove −2.55 and no more; the optimum,
    /// −2.4714285718 (HiGHS 1.16.1 at two tolerances), lies there. It is what mode `.reduceMILP`
    /// leaves of the chain of `DoubletonRepairFindingSearchTests` with seed 40. The search ended
    /// `.feasible(searchExhausted)` with −2.1857.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aNodeIsNotCutOffAgainstTheEnginesOwnMultipliers(_ method: Simplex.Method) async throws {
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 0.2), (0, 1, -125), (1, 1, 2.0480000000000012e-08), (1, 2, 2), (1, 3, 0.7),
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 4, entries), c: [1, 0, -1, -0.3], xl: [0, 7.92, 0, 0],
            xu: [57, 10.2, 10, 10], rl: [-1119.6, -.infinity], ru: [-1119.6, 5.100000184319999], integerColumns: [2])
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(method): \(answer.status), bound \(answer.bound ?? .nan)")
        #expect(abs((answer.objectiveValue ?? .nan) + 2.4714285718) < 1e-6, "\(answer.objectiveValue ?? .nan)")
    }

    /// The same, scripted: min x0 + 1.5·x1 with x0 + x1 ≥ 0.6, x0 binary. The leaf x0 = 1 comes first
    /// and is worth 1; at x0 = 0, worth 0.9, the engine says "cut off" with a checked bound of 0.6.
    /// The whole solve decides: its optimum is the answer, an LP without a point closes the node,
    /// and without an answer the node keeps its bound. Healthy input: a node whose checked
    /// bound is within 1e-6 of the cutoff, and one without a checked bound, are closed as before.
    @Test func aNodeCutOffWithoutAProofIsSolvedWhole() async throws {
        let lp = denseMIP(c: [1, 1.5], rows: [[1, 1]], rl: [0.6], ru: [.infinity], xu: [1, 5], integer: [0])
        let least = 1.5 * 0.6
        let best = SolveRecord(status: .optimal, objectiveValue: least, primal: [0, 0.6], reducedCosts: [-0.5, 0, 1.5])
        let (cut, open) = (1 - 1e-4, SolveStatus.feasible(stoppedBy: .searchExhausted))
        for (checked, whole, status, value, bound, solves) in [
            (Double?.some(0.6), best, SolveStatus.optimal, least, least, 1),
            (0.6, SolveRecord(status: .infeasible), .optimal, 1, 1, 1),
            (0.6, SolveRecord(status: .numericalFailure("planted")), open, 1, 0.6, 1),
            (0.6, SolveRecord(status: .noSolution(stoppedBy: .iterationLimit)), open, 1, 0.6, 1),
            (cut, best, .optimal, 1, cut, 0), (cut - 9e-7, best, open, 1, cut - 9e-7, 0), (nil, best, open, 1, 0.6, 0),
        ] {
            let engine = ScriptedEngine(
                root: ScriptedEngine.optimal(0.6, [0.6, 0], [0, 0.5, 1], checked: 0.6),
                node: { changes in
                    changes.contains { $0.column == 0 && $0.upper == 0 }
                        ? NodeLPResult(outcome: .cutoff, state: 0, iterations: 1, dualBound: checked)
                        : ScriptedEngine.optimal(1, [1, 0], [1, 1.5, 0], checked: 1)
                },
                whole: { problem in
                    #expect(problem.xu[0] == 0, "only the node x0 = 0 is solved whole")
                    return whole
                })
            let answer = try await BranchAndBound(
                engine: engine, branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []
            ).solve(lp, context: SolveContext())
            let label = "checked \(checked as Any), whole \(whole.status): \(answer.status), bound \(answer.bound ?? .nan)"
            #expect(answer.status == status && answer.objectiveValue == value, "\(label)")
            #expect(abs((answer.bound ?? .nan) - bound) <= 1e-12 && (answer.bound ?? .nan) <= bound, "\(label)")
            #expect(await engine.tally.solves == solves, "\(label)")
        }
    }

    // MARK: Twins of the tests of an unresolved leaf, with a point that both rules refuse

    /// The corrected twin of `SearchRepairTests.aLeafRefusedAfterItsWholeSolveIsClosedWithItsBoundKept`,
    /// whose point misses the row by 3e-7: the checker of §13.4 accepts that one, and the search
    /// takes it now. At 3e-6 the leaf is closed, and what it hands over is its bound, the larger of
    /// its two solves', not what the cutoff closes.
    @Test func aLeafBothRulesRefuseIsClosedWithItsBoundKept() async throws {
        let refused = [0, 0.499997]
        for step in [0.0, 1] {
            let engine = ScriptedEngine(
                root: ScriptedSearch.optimal(0.499997, x: refused, checked: 0.3),
                node: { _ in ScriptedSearch.optimal(0.499997, x: refused, checked: 0.3) },
                whole: { _ in
                    SolveRecord(status: .optimal, objectiveValue: 0.499997, primal: refused, reducedCosts: [0, 0, 1])
                })
            let search = await ScriptedTree.search(engine, objectiveStep: step)
            let node = Node<Int>(
                id: 1, changes: [BoundChange(column: 0, lower: 0, upper: 0)], bound: 0.1, depth: 1, estimate: 0.1,
                parentState: nil, branch: nil, attempt: 0)
            var worker = engine.makeWorker(lp: search.lp, context: search.context)
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.children.isEmpty)
            #expect(expansion.pruned > 0.3 && expansion.pruned <= 0.499997, "step \(step): \(expansion.pruned)")
            #expect(await search.tree.incumbent.objective == 2.5)
            #expect(await engine.tally.solves == 1)
            let warnings = await search.tree.summary().warnings.filter { $0.contains("unresolved") }
            #expect(warnings.count == 1, "\(warnings)")
        }
    }

    /// The corrected twin of
    /// `SearchRepairTests.anUnresolvedLeafBelowTheIncumbentLeavesTheAnswerUnproven`, with a miss
    /// of 3e-6 for its 3e-7: the search goes on to the other leaf and returns its point; it does not
    /// say `.optimal`, since the leaf holds the optimum, 0.75, and its bound is honest.
    @Test func aLeafBothRulesRefuseLeavesTheAnswerUnproven() async throws {
        for (demand, sense) in [(0.5, ObjectiveSense.minimize), (0.5, .maximize), (0.6, .minimize)] {
            let leaf = PlantedLeaf(miss: 3e-6, demand: demand, sense: sense)
            let flip: Double = sense == .maximize ? -1 : 1
            let (answer, solves) = try await leaf.solve()
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(demand), \(sense): \(answer.status)")
            #expect(answer.objectiveValue == flip && answer.primal == [1, 0])
            let bound = flip * (answer.bound ?? .nan)
            #expect(bound <= 1.5 * demand && bound >= leaf.value - 1e-15, "\(demand), \(sense): \(bound)")
            #expect(abs((answer.gap ?? .nan) - (1 - bound)) <= 1e-15)
            #expect(solves == 1)
            let warnings = Self.unresolved(answer)
            #expect(warnings.count == 1 && answer.warnings.count == 1, "\(answer.warnings)")
            #expect(warnings.first?.hasPrefix("1 leaf ") == true, "\(warnings)")
            #expect(warnings.first?.contains("its bound is \(flip * bound)") == true, "\(warnings)")
        }
    }

    /// The corrected twin of `SearchRepairTests.anUnresolvedLeafTheIncumbentCoversLeavesTheProof`, with
    /// a miss of 3e-6: both leaves are worth 1, the incumbent covers the refused one within the gap,
    /// and the answer is `.optimal` without a word of it. (At 3e-7 the leaf's point is the answer,
    /// 0.9999994, within the same gap.)
    @Test func aLeafBothRulesRefuseThatTheIncumbentCoversLeavesTheProof() async throws {
        let (answer, solves) = try await PlantedLeaf(miss: 3e-6, k: 2).solve()
        #expect(solves == 1, "premise: the leaf was refused before there was an incumbent")
        #expect(answer.status == .optimal && answer.objectiveValue == 1, "\(answer.status)")
        #expect((answer.bound ?? .nan) <= 1 && (answer.bound ?? .nan) >= 1 - 1e-5, "\(answer.bound ?? .nan)")
        #expect(answer.warnings.isEmpty, "\(answer.warnings)")
    }

    /// The corrected twin of `SearchRepairTests.aSearchWithAnUnresolvedLeafAndNoPointIsAFailure`, with
    /// a miss of 3e-6: without an incumbent the answer is the failure, not `.infeasible`. With
    /// that test's own miss, 3e-7, the search has the leaf's point and says `.optimal`.
    @Test func aSearchWithALeafBothRulesRefuseAndNoPointIsAFailure() async throws {
        let leaf = PlantedLeaf(miss: 3e-6, most: 0.9)
        let (answer, solves) = try await leaf.solve()
        guard case .numericalFailure(let message) = answer.status else {
            Issue.record("\(answer.status)")
            return
        }
        #expect(message.contains("no integer column is left to branch on"))
        #expect(solves == 1 && answer.primal == nil && answer.objectiveValue == nil)
        #expect((answer.bound ?? .nan) <= 0.75 && (answer.bound ?? .nan) >= leaf.value - 1e-15)
        #expect(Self.unresolved(answer).count == 1)
        let taken = try await PlantedLeaf(miss: 3e-7, most: 0.9).solve()
        #expect(taken.answer.status == .optimal && taken.answer.primal == [0, 0.5 - 3e-7], "\(taken.answer.status)")
        // Control: without the leaf there is no point, and that is proven.
        let empty = try await PlantedLeaf(miss: 3e-6, most: 0.9, answer: .infeasible).solve()
        #expect(empty.answer.status == .infeasible && empty.answer.warnings.isEmpty)
    }

    /// The corrected twin of `SearchRepairTests.aWholeSolveWithoutAnAnswerKeepsTheBoundOfTheNode`,
    /// with a miss of 3e-6. And at 3e-7: a whole solve without an answer leaves the node LP's own
    /// point to be judged, which the final check accepts.
    @Test func aWholeSolveWithoutAnAnswerLeavesTheNodesPointToTheFinalCheck() async throws {
        for status in [SolveStatus.numericalFailure("planted"), .unbounded, .noSolution(stoppedBy: .iterationLimit)] {
            for (nodeBound, expected) in [(Double??.none, PlantedLeaf(miss: 3e-6).value), (.some(.none), 0.5)] {
                let (answer, solves) = try await PlantedLeaf(miss: 3e-6, nodeBound: nodeBound, answer: status).solve()
                #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(status): \(answer.status)")
                #expect(answer.objectiveValue == 1 && answer.bound == expected, "\(status): \(answer.bound ?? .nan)")
                #expect(solves == 1 && Self.unresolved(answer).count == 1)
            }
            let leaf = PlantedLeaf(miss: 3e-7, answer: status)
            let (answer, solves) = try await leaf.solve()
            #expect(answer.status == .optimal && answer.primal == leaf.point, "\(status): \(answer.status)")
            #expect(solves == 1 && Self.unresolved(answer).isEmpty && Self.taken(answer).count == 1)
        }
    }

    /// The corrected twin of `SearchRepairTests.searchesWithAnUnresolvedLeafAgree`. That test asks a
    /// search with two threads for the objective of one thread to the last bit, also where both
    /// leaves are worth 1 and one misses its row by 3e-7. The search takes that point now, worth
    /// 0.9999994, where it comes first, and leaves it where the other leaf's 1 has covered it: two
    /// answers, both within the gap. At 3e-6 the leaf is closed in any order, and every run agrees.
    @Test func searchesWithALeafBothRulesRefuseAgree() async throws {
        for leaf in [PlantedLeaf(miss: 3e-6), PlantedLeaf(miss: 3e-6, k: 2), PlantedLeaf(miss: 3e-6, most: 0.9)] {
            let one = try await leaf.solve().answer
            for threads in Array(repeating: Int?.none, count: 20) + Array(repeating: 2, count: 20) {
                let other = try await leaf.solve(threads: threads).answer
                #expect(other.status == one.status && other.objectiveValue == one.objectiveValue, "\(other.status)")
                #expect(other.bound == one.bound && other.primal == one.primal, "\(other.bound ?? .nan)")
                #expect(Self.unresolved(other) == Self.unresolved(one), "\(other.warnings)")
            }
        }
        for _ in 0..<20 {
            let answer = try await PlantedLeaf(miss: 3e-7, k: 2).solve(threads: 2).answer
            #expect(answer.status == .optimal && [1, 2 * (0.5 - 3e-7)].contains(answer.objectiveValue), "\(answer.status)")
        }
    }

    /// The corrected twin of `SearchRepairTests.theSearchGoesOnPastARefusedLeaf`. That test asks for
    /// the optimum of exact arithmetic (`exact`) without a proof, because the leaf holds something
    /// worth less by 0.3 and more. What it holds is a point the checker of §13.4 accepts, at 2 to 7
    /// percent of its limit, and the search returns it now, `.optimal`: no point that meets the rows
    /// exactly is worth less. It is not the best of the points the checker accepts, which no search
    /// here looks for: HiGHS 1.16.1 gives 12, −9.324186 and 0.070885 at its default tolerances and
    /// the exact optima at 1e-9, and its 12 misses two rows by 8e-7 and 4e-7.
    @Test(arguments: [
        (UInt64(52), 16.421269864795953, 22.815842225401262, [Simplex.Method.primal, .dual], true),
        (183, -9.32418458764691, -5.803822008420002, [.primal, .dual], true),
        (155, -0.2988060887731496, 0.07088547611693556, [.dual], false),
    ]) func theSearchReturnsTheLeafThatTheCheckerAccepts(
        seed: UInt64, leaf: Double, exact: Double, methods: [Simplex.Method], rules: Bool
    ) async throws {
        let (lp, _) = R.planted(seed: seed, mixed: true)
        for method in methods {
            let answer = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: rules ? .all : []
            ).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "seed \(seed), \(method): \(answer.status)")
            let (value, bound) = (try #require(answer.objectiveValue), try #require(answer.bound))
            #expect(abs(value - leaf) <= 1e-7 * Swift.max(1, abs(leaf)), "seed \(seed), \(method): \(value)")
            #expect(bound <= exact, "seed \(seed), \(method): the bound \(bound) cuts the exact optimum off")
            #expect(FinalCheck.isAcceptedByTheChecker(try #require(answer.primal), on: lp))
            #expect(Self.taken(answer).count == 1 && Self.unresolved(answer).isEmpty, "\(answer.warnings)")
        }
    }
}
