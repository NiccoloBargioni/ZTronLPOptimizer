// Review of step MPR-02.3 (admission on the original, specification v0.2 §4.1 and §7.7): in a
// search with `presolve: .reduce`, `TreeSearch.offer` expands a candidate and admits it with
// `IncumbentRule.admits` on the problem as given before the tree sees it; the root's point of
// a reduced problem without integer columns is admitted the same way; a dropped point is
// counted in one warning.
// Target: ZTronLPBranchAndBoundTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Findings of the review: both are doc comments that step 3 leaves false. Each test reads the
/// source files of the package and fails while a stale sentence is there (one short fragment
/// per place, quoted exactly); a rewording turns it green without changing the test.
@Suite("Review MPR-02.3: findings")
struct ReviewMPR02Step3FindingTests {
    /// The source file at `path` under the package root.
    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The fragments of `stale` that stand in their files.
    static func present(_ stale: [(file: String, fragment: String)]) throws -> [String] {
        try stale.filter { try source($0.file).contains($0.fragment) }.map { "\($0.file): \"\($0.fragment)\"" }
    }

    /// F1 (medium). With `.reduce` a point the rule admits on the search's problem becomes the
    /// incumbent only if its expansion also passes the rule on the problem as given
    /// (`TreeSearch.offer`), and the search's problem is the reduced one, with rows and
    /// columns removed. Three comments still say otherwise: `TreeSearch.expand` (line 254: the
    /// point "becomes the incumbent if `IncumbentRule` admits" it), `TreeSearch.isFeasible`
    /// (line 464: "every row and column is there") and the doc of `IncumbentRule` (line 5: "It
    /// is measured on the search's working" problem). Fails with 3 sentences present.
    @Test func noDocCommentSaysTheSearchsProblemAloneAdmitsAnIncumbent() throws {
        let stale = try Self.present([
            ("Sources/ZTronLPBranchAndBound/TreeSearch.swift", "becomes the incumbent if `IncumbentRule` admits the rounded point"),
            ("Sources/ZTronLPBranchAndBound/TreeSearch.swift", "problem as given: every row and column is there"),
            ("Sources/ZTronLPBranchAndBound/IncumbentRule.swift", "It is measured on the search's working"),
        ])
        #expect(stale.isEmpty, "stale sentences: \(stale)")
    }

    /// F2 (low). The doc of `MILPPresolve.reduce` (BranchAndBound.swift line 43) says that a
    /// search left without a point after a drop "ends `.numericalFailure`"; that holds only
    /// for a tree run empty (or the root path): a node, time or memory limit after a drop
    /// ends `.noSolution(stoppedBy:)`. Fails with 1 sentence present.
    @Test func theDocOfReduceSaysWhichSearchEndsInAFailure() throws {
        let stale = try Self.present([
            ("Sources/ZTronLPBranchAndBound/BranchAndBound.swift", "without a point after it dropped one ends `.numericalFailure`"),
        ])
        #expect(stale.isEmpty, "stale sentences: \(stale)")
    }
}

@Suite("Review MPR-02.3: confirmations")
struct ReviewMPR02Step3ConfirmationTests {
    static let gap = Gap(relative: 1e-9, absolute: 1e-9)
    static let engine = Simplex(.primal)
    static var feasibility: Double { engine.searchTolerances.primalFeasibility }

    /// One incumbent entry of a search: what `incumbentHistory` holds, without the clock.
    struct Entry: Equatable, CustomStringConvertible {
        let objective: Double
        let node: Int
        let source: String
        var description: String { "(\(objective), node \(node), \(source))" }
    }

    /// The tree part of `BranchAndBound.search` with `.reduce`, deterministic and without
    /// cuts, run by hand with the parameters `search` hands `TreeSearch` and `SearchTree`
    /// (the objective step of the reduced problem, the node iteration limit, the default
    /// branching and heuristics, one worker): the points the tree held after the root and
    /// after each node, the tree's incumbent history, and how many candidates `offer`
    /// dropped. It is the search whose history `BranchAndBound` reports where that history
    /// matches entry for entry (`theHeldPointsAreThoseOfTheReportedHistory`).
    static func searchByHand(_ pre: Presolve) async throws -> (held: [[Double]], history: [Entry], refused: Int) {
        let lp = pre.reduced
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let step = BranchAndBound<Simplex>.objectiveStep(of: lp)
        let tolerances = engine.searchTolerances
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBoundWithPlunging(maxDepth: 32), deterministic: true, gap: gap,
            nodeLimit: nil, memoryBudget: .max, objectiveStep: step, started: Deadline.now, flip: flip)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let reducedCosts) = root.outcome else { return ([], [], 0) }
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .pseudocost(reliability: 4),
            heuristics: .default, gap: gap, objectiveStep: step, integrality: tolerances.integrality,
            feasibility: tolerances.primalFeasibility, nodeIterationLimit: Swift.max(1_000, 10 * (lp.m + lp.n)),
            tree: tree, sink: EventSink(nil), deadline: .none,
            rootState: NodeState(
                state: root.state, objective: objective, reducedCosts: Array(reducedCosts.prefix(lp.n)), values: x),
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: flip,
            reduction: pre)
        let rootNode = Node<Basis>(
            id: 0, changes: [], bound: root.nodeBound(objective: objective, parent: -.infinity), depth: 0,
            estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var scratch = WorkerScratch()
        let expansion = try await search.expand(
            node: rootNode, changes: [], objective: objective, bound: rootNode.bound, x: x,
            reducedCosts: reducedCosts, state: root.state, worker: &worker, gate: &gate, scratch: &scratch)
        var next = await tree.begin(
            root: rootNode, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        var held: [[Double]] = []
        while true {
            if let point = await tree.incumbent.x, held.last != point { held.append(point) }
            let node: Node<Basis>
            if let diving = next {
                node = diving
                next = nil
            } else if let taken = await tree.next() {
                node = taken
            } else {
                break
            }
            let done = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            next = await tree.finish(node, children: done.children, iterations: done.iterations, pruned: done.pruned)
        }
        let history = await tree.incumbentHistory.map { Entry(objective: $0.objective, node: $0.node, source: $0.source) }
        return (held, history, search.refusedCount)
    }

    /// The reading of the row's test (open choice 4 of the author): `incumbentHistory` holds
    /// no point, so the points are read from a search run by hand. Run with the parameters of
    /// `BranchAndBound.search` (the author's helper uses no objective step and another node
    /// iteration limit), that search's history is the reported one entry for entry
    /// (objective bit for bit, node, source) on every model of the family the tree searches,
    /// so the points read are the points of the reported history, and each, expanded,
    /// passes the rule on the model.
    @Test func theHeldPointsAreThoseOfTheReportedHistory() async throws {
        var treeModels = 0, entries = 0, read = 0
        for seed in UInt64(0)..<50 {
            let lp = ReducedSearchModels.small(seed)
            let strategy = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
            let pre = strategy.rootPresolve(lp, tolerances: Self.engine.searchTolerances)
            guard pre.reduced.hasIntegerColumns else { continue }  // the root path: no tree
            treeModels += 1
            let analysis = try await strategy.solve(lp)
            let reported = analysis.incumbentHistory.map { Entry(objective: $0.objective, node: $0.node, source: $0.source) }
            let byHand = try await Self.searchByHand(pre)
            #expect(byHand.history == reported, "seed \(seed): by hand \(byHand.history), reported \(reported)")
            #expect(byHand.refused == 0, "seed \(seed): \(byHand.refused) candidates dropped")
            for point in byHand.held {
                let expanded = pre.expandPrimal(point)
                #expect(
                    IncumbentRule.admits(expanded, on: lp, feasibility: Self.feasibility),
                    "seed \(seed): \(expanded) is not admitted: \(lp.maxViolation(at: expanded))")
            }
            entries += reported.count
            read += byHand.held.count
        }
        print("ReviewMPR02Step3 held points: \(treeModels) models searched by the tree, \(entries) history entries, \(read) points read")
        #expect(treeModels >= 30, "only \(treeModels) models reach the tree")
    }

    /// The tolerance of the admission is the search's feasibility tolerance (1e-7), in `offer`
    /// and at the root of a problem without integer columns, both ways. On
    /// `ReviewPRE22Models.freedThenLoosened(big:)` every point of the reduced problem expands
    /// to one that misses the first row by big·5e-8: with big = 2 by 1e-7 (admitted, the
    /// search answers as `.boundsOnly` within the tolerance: the healthy case is not refused),
    /// with big = 3 by 1.5e-7 (dropped). Kills a mutant that doubles the tolerance in `offer`
    /// or at the root; the step's own tests miss by 0.05 and do not see it.
    @Test func theAdmissionIsAtTheSearchsFeasibilityTolerance() async throws {
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)
        for (big, admitted) in [(2.0, true), (3.0, false)] {
            let model = ReviewPRE22Models.freedThenLoosened(big: big)
            let pureLP = CompiledLP(a: model.a, c: model.c, xl: model.xl, xu: model.xu, rl: model.rl, ru: model.ru)
            for (lp, kind) in [(model, "MILP"), (pureLP, "LP")] {
                let analysis = try await strategy.solve(lp)
                let warned = analysis.warnings.contains { $0.contains("does not admit") }
                if admitted {
                    #expect(analysis.status == .optimal && !warned, "big \(big), \(kind): \(analysis.status), \(analysis.warnings)")
                    if let x = analysis.primal {
                        #expect(IncumbentRule.admits(x, on: lp, feasibility: Self.feasibility), "big \(big), \(kind): \(x)")
                        #expect(abs(lp.maxViolation(at: x).rows - big * 5e-8) <= 1e-12, "big \(big), \(kind): \(lp.maxViolation(at: x))")
                    } else {
                        Issue.record("big \(big), \(kind): no point")
                    }
                } else {
                    var failure = false
                    if case .numericalFailure = analysis.status { failure = true }
                    #expect(failure && warned && analysis.primal == nil, "big \(big), \(kind): \(analysis.status), \(analysis.warnings)")
                }
            }
        }
    }

    /// The one warning names the number of candidates dropped, and the status of a search left
    /// without a point names it too: on `freedThenLoosened()` the search by hand with the
    /// search's parameters drops n candidates (n > 1), and the answer's warning is the text for
    /// n. Kills a mutant that writes the warning for 1 (or any constant) whatever the count; the
    /// step's tests only ask that one warning containing "does not admit" is there.
    @Test func theWarningCountsTheDroppedCandidates() async throws {
        let lp = ReviewPRE22Models.freedThenLoosened()
        let strategy = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: Self.engine.searchTolerances)
        let byHand = try await Self.searchByHand(pre)
        let analysis = try await strategy.solve(lp)
        #expect(byHand.refused > 1 && byHand.history.isEmpty, "by hand: \(byHand.refused) dropped, history \(byHand.history)")
        let dropped = analysis.warnings.filter { $0.contains("does not admit") }
        #expect(dropped == [BranchAndBound<Simplex>.droppedCandidatesWarning(byHand.refused)], "warnings \(analysis.warnings), by hand \(byHand.refused)")
        if case .numericalFailure(let message) = analysis.status {
            #expect(message.contains("dropped \(byHand.refused) candidates"), "\(message)")
        } else {
            Issue.record("the search ends \(analysis.status)")
        }
    }

    /// Index spaces beyond the step's tests: with the cut loop on (its rows are added to the
    /// reduced problem, whose columns the candidates keep) and with four workers (each its own
    /// copy of `TreeSearch`, one shared count), the search with `.reduce` drops no candidate
    /// on the family, and its point has the model's columns, passes the rule on the model and
    /// has the optimum of `.boundsOnly` within the gap (1e-6 absolute here: the cut loop moves
    /// the optimum by up to 3e-8 on two models, in both modes).
    @Test func cutsAndWorkersKeepTheColumnsOfTheProblemAsGiven() async throws {
        var context = SolveContext()
        context.threads = 4
        for seed in UInt64(0)..<50 {
            let lp = ReducedSearchModels.small(seed)
            let reference = try await BranchAndBound(gap: Self.gap, deterministic: true).solve(lp)
            let runs = [
                ("cuts", try await BranchAndBound(cuts: .default, presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)),
                ("4 workers", try await BranchAndBound(presolve: .reduce, gap: Self.gap).solve(lp, context: context)),
            ]
            for (kind, analysis) in runs {
                #expect(!analysis.warnings.contains { $0.contains("does not admit") }, "seed \(seed), \(kind): \(analysis.warnings)")
                guard let x = analysis.primal, x.count == lp.n, let z = analysis.objectiveValue, let zRef = reference.objectiveValue else {
                    Issue.record("seed \(seed), \(kind): \(analysis.status), \(String(describing: analysis.primal))")
                    continue
                }
                #expect(IncumbentRule.admits(x, on: lp, feasibility: Self.feasibility), "seed \(seed), \(kind): \(x)")
                #expect(abs(z - zRef) <= 1e-6, "seed \(seed), \(kind): \(z) against \(zRef)")
            }
        }
    }

    /// The root's point of a reduced problem without integer columns is admitted on the
    /// problem as given; that rule (absolute in the row's units) is stricter than the
    /// simplex's own check (relative to the row's terms), so a healthy linear program could in
    /// principle be refused there, where `.boundsOnly` checks nothing. On ten netlib programs
    /// it refuses none: `.reduce` answers `.optimal` at the reference optimum, with no warning
    /// of a dropped point.
    @Test func noNetlibProgramIsRefusedAtTheRoot() async throws {
        for name in ["afiro", "sc50b", "sc50a", "kb2", "sc105", "adlittle", "stocfor1", "blend", "scagr7", "share2b"] {
            let lp = try NetlibFixtures.load(name)
            let analysis = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
            #expect(analysis.status == .optimal, "\(name): \(analysis.status)")
            #expect(!analysis.warnings.contains { $0.contains("does not admit") }, "\(name): \(analysis.warnings)")
            if let reference = ReferenceValues.netlib(named: name)?.optimalObjective, let z = analysis.objectiveValue {
                #expect(abs(z - reference) <= 1e-6 * Swift.max(1, abs(reference)), "\(name): \(z) against \(reference)")
            } else {
                Issue.record("\(name): no objective or no reference")
            }
        }
    }
}
