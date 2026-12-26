import Foundation
import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

// The code review of step TRE-01.1 (`SearchOptions`, the parameter `search:` of
// `BranchAndBound`), on the tree after steps 1 to 6 of the group.
//
// The module is imported without `@testable` on purpose: that this file compiles is the check
// that a client can build every option, read it back and hand it to both initializers.

private let inf = Double.infinity

/// Everything an answer says but the clock, bit for bit, and the events it sent.
private func reviewFingerprint<E: NodeLPStrategy>(
    _ strategy: BranchAndBound<E>, _ lp: CompiledLP
) async throws -> [String] {
    var context = SolveContext()
    context.threads = 1
    let stream = context.makeEventStream()
    let answer = try await strategy.solve(lp, context: context)
    var events: [String] = []
    for await event in stream {
        if case .finished(let status, _) = event { events.append("finished \(status)") } else { events.append("\(event)") }
    }
    func bits(_ value: Double?) -> String { value.map { String($0.bitPattern, radix: 16) } ?? "nil" }
    return [
        "status \(answer.status)", "objective \(bits(answer.objectiveValue))", "bound \(bits(answer.bound))",
        "gap \(bits(answer.gap))", "nodes \(answer.nodesProcessed)", "open \(answer.nodesOpen)",
        "closed by propagation \(answer.nodesClosedByPropagation)", "LP iterations \(answer.lpIterations)",
        "point \((answer.primal ?? []).map { bits($0) })",
        "history \(answer.incumbentHistory.map { bits($0.objective) + " \($0.node) \($0.source)" })",
        "warnings \(answer.warnings)", "events \(events)",
    ]
}

/// A model in minimization form from dense rows.
private func reviewDense(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integer: [Int]
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integer.map { Int32($0) })
}

/// A mixed model with an unbounded relaxation: 4 to 7 columns in [0, 3] (about two thirds
/// integer) under 1 to 3 rows of fractional data drawn around a planted point, and a last
/// column z ≥ 0 in no row with the cost −1. A third of the models have a row whose sides are
/// moved off the plant, so some have no point.
private func reviewUnbounded(seed: UInt64) -> CompiledLP {
    var g = SeededGenerator(seed: seed &* 7919 &+ 3)
    let n = g.integer(in: 4...7)
    let m = g.integer(in: 1...3)
    var integer: [Int] = []
    for j in 0..<n where j == 0 || g.uniform() < 0.65 { integer.append(j) }
    let plant = (0..<n).map { j in integer.contains(j) ? Double(g.integer(in: 0...3)) : g.uniform(in: 0...3) }
    var rows: [[Double]] = []
    var rl: [Double] = []
    var ru: [Double] = []
    for _ in 0..<m {
        let row = (0..<n).map { _ in g.uniform() < 0.8 ? g.uniform(in: -10...10) : 0.0 }
        let activity = zip(row, plant).reduce(0) { $0 + $1.0 * $1.1 } + (g.uniform() < 0.33 ? g.uniform(in: -30...30) : 0)
        let width = g.uniform() < 0.5 ? 0.01 : 1.0
        rows.append(row + [0])
        rl.append(activity - width)
        ru.append(activity + width)
    }
    return reviewDense(
        c: [Double](repeating: 0, count: n) + [-1], rows: rows, rl: rl, ru: ru,
        xl: [Double](repeating: 0, count: n + 1), xu: [Double](repeating: 3, count: n) + [inf], integer: integer)
}

/// The primal simplex as a node engine, every call forwarded; with `dropsContinuous` a node LP
/// and a probe get the bound changes of the integer columns alone.
private struct ReviewFilteringSimplex: NodeLPStrategy {
    typealias State = Basis
    struct Worker: ~Copyable {
        var engine: SimplexEngine
        let isInteger: [Bool]
    }

    let dropsContinuous: Bool
    let inner = Simplex(.primal)

    private func kept(_ changes: [BoundChange], _ w: borrowing Worker) -> [BoundChange] {
        var list: [BoundChange] = []
        for change in changes where !dropsContinuous || w.isInteger[Int(change.column)] { list.append(change) }
        return list
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker {
        Worker(engine: inner.makeWorker(lp: lp, context: context), isInteger: lp.integerMask())
    }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w.engine, gate: &gate)
    }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let list = kept(changes, w)
        return try await inner.solveNode(
            &w.engine, changes: list, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing Worker) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker.engine)
    }
}

private func reviewSource(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        .replacingOccurrences(of: "\n    /// ", with: " ").replacingOccurrences(of: "\n/// ", with: " ")
}

@Suite struct ReviewTRE01Step1FindingTests {
    /// Finding 1 (high; the cause is the author's F1, the place is new). The search for a point
    /// behind an unbounded root LP is a copy of the strategy and takes `search` along. With
    /// `nodePropagation` that inner search can end `.numericalFailure` as F1 describes, and
    /// the answer of a model that the search without the option proves `.unbounded` becomes
    /// `.infeasibleOrUnbounded`, with the one warning "the LP relaxation is unbounded": nothing
    /// says that a search failed. 4 of the 137 models of the family (seeds 0..<200) that are
    /// `.unbounded` without the option: these four seeds. With the bounds of continuous columns
    /// kept from the node LPs none is lost (`withoutTheContinuousBoundsNoUnboundedAnswerIsLost`).
    /// Fails with 4 issues.
    @Test(arguments: [31, 41, 104, 162]) func anUnboundedModelStaysUnboundedWithPropagation(seed: Int) async throws {
        let lp = reviewUnbounded(seed: UInt64(seed))
        let off = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(off.status == .unbounded, "premise, seed \(seed): \(off.status)")
        let on = try await BranchAndBound(search: SearchOptions(nodePropagation: true), deterministic: true).solve(lp)
        #expect(on.status == .unbounded, "seed \(seed): \(on.status), \(on.warnings)")
    }

    /// Finding 2 (medium by the brief's scale: a false sentence in a public doc comment). The
    /// doc of `SearchOptions.nodePropagation` says that the global bounds are tightened "by
    /// reduced-cost fixing at every improving incumbent". They are not in a search with cuts:
    /// after a finished round of the cut loop `runSearch` drops the root's checked bound
    /// (`rootCheckedBound = nil`, `BranchAndBound.swift`, "MARK: Cutting planes") for every
    /// engine whose state is a `Basis`, both simplex engines among them, and
    /// `TreeSearch.rootFixings(below:)` then returns nothing at every incumbent of the search;
    /// the same for a user's engine that hands out no `dualBound`. The skipping itself is
    /// right (`N5_bound_of_other_multipliers_cuts_the_optimum`); the sentence is what is
    /// wrong. Read, not run. Fails while the sentence stands with no condition (1 issue).
    @Test func theDocOfNodePropagationPromisesAFixingAtEveryIncumbent() throws {
        let source = try reviewSource("Sources/ZTronLPBranchAndBound/BranchAndBound.swift")
        let stands = source.contains("by reduced-cost fixing at every improving incumbent, and each node")
        #expect(!stands, "the fixing is skipped after a round of cuts and without a checked root bound")
    }

    /// Finding 3 (medium by the brief's scale: a false sentence in a doc comment; internal, no
    /// effect at run time). `CutLoop.resolveBudget` names the place of the node budget
    /// max(1,000, 10·(m + n)) as `BranchAndBound.search`. That was the private method; since
    /// this step the name is the public property that holds the `SearchOptions`, and the
    /// budget is in `runSearch`. Fails while the reference stands (1 issue).
    @Test func theCutLoopStillNamesTheRenamedMethod() throws {
        let source = try reviewSource("Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift")
        #expect(!source.contains("(`BranchAndBound.search`)"), "`BranchAndBound.search` is now the options, not the method")
    }
}

@Suite struct ReviewTRE01Step1ConfirmationTests {
    /// Each argument of the initializer lands in the field of its name, and each field is a
    /// variable of its own. The step's test compares four values with one flag each as a set,
    /// which a swap of two fields inside the initializer passes; this one does not.
    @Test func eachFlagIsStoredUnderItsOwnName() {
        func fields(_ o: SearchOptions) -> [Bool] { [o.nodePropagation, o.dualProofs, o.restarts, o.symmetry] }
        #expect(fields(.none) == [false, false, false, false])
        #expect(fields(SearchOptions(nodePropagation: true)) == [true, false, false, false])
        #expect(fields(SearchOptions(dualProofs: true)) == [false, true, false, false])
        #expect(fields(SearchOptions(restarts: true)) == [false, false, true, false])
        #expect(fields(SearchOptions(symmetry: true)) == [false, false, false, true])
        var options = SearchOptions.none
        options.restarts = true
        #expect(options == SearchOptions(restarts: true))
        #expect(BranchAndBound(search: options).search.restarts)
        // A caller that names only later parameters means what it meant.
        let later = BranchAndBound(engine: Simplex(.dual), gap: Gap(relative: 0, absolute: 0), nodeLimit: 7, seed: 3)
        #expect(later.search == .none && later.gap == Gap(relative: 0, absolute: 0) && later.nodeLimit == 7 && later.seed == 3)
    }

    /// `.none` handed in is the argument left out, to the last bit and event: 20 seeded models
    /// (pure integer and mixed, whole and fractional data) and the two fixed models of
    /// `DeterminismAcrossThreadsTests`, each with the default search, the dual simplex, the
    /// default cuts or `presolve: .reduce` in turn. No node is closed by propagation.
    @Test func noneIsTheArgumentLeftOut() async throws {
        var models = (0..<20).map { k in
            InstanceGenerator.randomMILP(
                rows: 5, columns: 14, seed: UInt64(100 + k), integerFraction: k % 2 == 0 ? 1 : 0.6, upper: 1 + k % 3,
                integralData: k % 4 < 2)
        }
        models += [DeterminismAcrossThreadsTests.binary, DeterminismAcrossThreadsTests.mixed]
        var different: [String] = []
        for (k, lp) in models.enumerated() {
            let (left, given): ([String], [String])
            switch k % 4 {
            case 0:
                left = try await reviewFingerprint(BranchAndBound(deterministic: true), lp)
                given = try await reviewFingerprint(BranchAndBound(search: .none, deterministic: true), lp)
            case 1:
                left = try await reviewFingerprint(BranchAndBound(engine: Simplex(.dual), deterministic: true), lp)
                given = try await reviewFingerprint(
                    BranchAndBound(engine: Simplex(.dual), search: .none, deterministic: true), lp)
            case 2:
                left = try await reviewFingerprint(BranchAndBound(cuts: .default, deterministic: true), lp)
                given = try await reviewFingerprint(
                    BranchAndBound(cuts: .default, search: .none, deterministic: true), lp)
            default:
                left = try await reviewFingerprint(BranchAndBound(presolve: .reduce, deterministic: true), lp)
                given = try await reviewFingerprint(
                    BranchAndBound(presolve: .reduce, search: .none, deterministic: true), lp)
            }
            if left != given { different.append("model \(k)") }
            #expect(left[6] == "closed by propagation 0", "model \(k)")
        }
        #expect(different.isEmpty, "\(different)")
    }

    /// The flags without code do nothing beside `nodePropagation` either: with them set the
    /// search is the search with `nodePropagation` alone, to the bit. (The step's test sets each
    /// alone.) The control: that search is not the search of `.none`.
    ///
    /// `dualProofs` left this test with group TRE-03: it has had code since TRE-02, and since
    /// rows TRE-03.3 and TRE-03.4 it changes these three searches (rows of the nodes closed by
    /// their bound close other nodes; `DualProofCutoffTests.theSearchesOfTheFlagsTestKeepTheirAnswerWithDualProofs`
    /// says what it changes and what it keeps). `restarts` and `symmetry` are the two left.
    @Test func theFlagsWithoutCodeChangeNothingBesidePropagation() async throws {
        var moved = 0
        for seed in [3, 11, 21] {
            let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(seed), upper: 2)
            let one = try await reviewFingerprint(
                BranchAndBound(search: SearchOptions(nodePropagation: true), deterministic: true), lp)
            let all = try await reviewFingerprint(
                BranchAndBound(
                    search: SearchOptions(nodePropagation: true, restarts: true, symmetry: true),
                    deterministic: true), lp)
            #expect(one == all, "seed \(seed)")
            if try await reviewFingerprint(BranchAndBound(deterministic: true), lp) != one { moved += 1 }
        }
        #expect(moved > 0, "control: the option reached no search")
    }

    /// The search for a point behind an unbounded root has the strategy's options, as the doc
    /// of `BranchAndBound.search` says (no test of the group runs it). min −z, z ≥ 0,
    /// x + y = 1.5 over binaries, no presolve rules, one node: without the option the search
    /// for a point ends at its node limit and the answer is undecided; with it the
    /// propagation at that search's root finds the row and the answer is `.infeasible`.
    @Test func theSearchBehindAnUnboundedRootHasTheOptions() async throws {
        let lp = reviewDense(
            c: [0, 0, -1], rows: [[1, 1, 0]], rl: [1.5], ru: [1.5], xl: [0, 0, 0], xu: [1, 1, inf], integer: [0, 1])
        let off = try await BranchAndBound(nodeLimit: 1, deterministic: true, presolveRules: []).solve(lp)
        #expect(off.status == .infeasibleOrUnbounded, "\(off.status) \(off.warnings)")
        let on = try await BranchAndBound(
            search: SearchOptions(nodePropagation: true), nodeLimit: 1, deterministic: true, presolveRules: []).solve(lp)
        #expect(on.status == .infeasible, "\(on.status) \(on.warnings)")
    }
    /// The cause of finding 1, and what stays sound behind an unbounded root. 200 models, node
    /// limit 300: with the option on and the bounds of continuous columns taken out of the
    /// change lists at the engine, every model that is `.unbounded` or `.infeasible` without
    /// the option has the same answer with it (137 and 62; the one left, seed 16, is
    /// undecided without the option and may be decided with it).
    @Test func withoutTheContinuousBoundsNoUnboundedAnswerIsLost() async throws {
        let engine = ReviewFilteringSimplex(dropsContinuous: true)
        var different: [String] = []
        var decided = 0
        for seed in 0..<200 {
            let lp = reviewUnbounded(seed: UInt64(seed))
            let off = try await BranchAndBound(nodeLimit: 300, deterministic: true).solve(lp)
            guard off.status == .unbounded || off.status == .infeasible else { continue }
            decided += 1
            let on = try await BranchAndBound(
                engine: engine, search: SearchOptions(nodePropagation: true), nodeLimit: 300, deterministic: true).solve(lp)
            if on.status != off.status { different.append("seed \(seed): \(off.status), \(on.status)") }
        }
        #expect(decided >= 190, "\(decided)")
        #expect(different.isEmpty, "\(different)")
    }
}
