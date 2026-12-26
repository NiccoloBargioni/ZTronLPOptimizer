import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding B4-03's model: 10000·x₀ + p·xₐ + 2·x_b + 2·x_c with 3·xₐ + 2·x_b + 2·x_c ≤ 4 over
/// binaries, maximized, or minimized with the objective negated. With p = 3.31234567 the
/// objective step is 0 and the cutoff is the gap's slack. The optimum is 10004 at (1, 0, 1, 1).
func slackKnapsack(p: Double = 3.31234567, sense: ObjectiveSense = .maximize) -> CompiledLP {
    let sign: Double = sense == .maximize ? 1 : -1
    return denseMIP(
        c: [10000, p, 2, 2].map { sign * $0 }, rows: [[0, 3, 2, 2]], rl: [-inf], ru: [4], xu: [1, 1, 1, 1],
        integer: [0, 1, 2, 3], sense: sense)
}

/// One answer next to the optimum of its model. `slack` is the largest distance the gap
/// allows between bound and objective; `nil`: not checked.
struct BoundRun {
    let label: String
    let sense: ObjectiveSense
    let optimum: Double
    let objective: Double?
    let bound: Double?
    var slack: Double? = nil
}

/// A valid bound and an incumbent bracket the optimum — objective ≤ optimum ≤ bound for a
/// maximization, reversed for a minimization — and are no farther apart than the slack.
func expectBracket(_ run: BoundRun) {
    guard let bound = run.bound else {
        Issue.record("\(run.label): no bound")
        return
    }
    let sign: Double = run.sense == .maximize ? 1 : -1
    let tolerance = 1e-9 * max(1, abs(run.optimum))
    #expect(sign * (bound - run.optimum) >= -tolerance, "\(run.label): bound \(bound), optimum \(run.optimum)")
    guard let objective = run.objective else { return }
    #expect(sign * (run.optimum - objective) >= -tolerance, "\(run.label): objective \(objective)")
    if let slack = run.slack {
        #expect(sign * (bound - objective) <= slack + tolerance, "\(run.label): \(bound) vs \(objective)")
    }
}

/// Findings A4-04 and B4-03: what a search pruned inside the gap stays in its bound.
@Suite struct SlackPrunedBoundTests {
    @Test func aCompletedSearchReportsTheBoundOfWhatItPruned() async throws {
        var runs: [BoundRun] = []
        for sense in [ObjectiveSense.maximize, .minimize] {
            let lp = slackKnapsack(sense: sense)
            let optimum = try #require(bruteForce(lp))
            let searches: [(String, BranchAndBound<Simplex>)] = [
                ("default", BranchAndBound()), ("dual", BranchAndBound(engine: Simplex(.dual))),
                ("deterministic", BranchAndBound(deterministic: true)),
            ]
            for (name, search) in searches {
                let analysis = try await search.solve(lp)
                #expect(analysis.status == .optimal, "\(sense), \(name): \(analysis.status)")
                let size = max(1, abs(analysis.objectiveValue ?? 0))
                runs.append(BoundRun(
                    label: "\(sense), \(name)", sense: sense, optimum: optimum, objective: analysis.objectiveValue,
                    bound: analysis.bound, slack: max(search.gap.absolute, search.gap.relative * size)))
            }
        }
        for run in runs { expectBracket(run) }
    }

    /// Controls. A zero gap prunes nothing below the incumbent: the bound is on the optimum.
    /// A cost on the 0.1 lattice (p = 3.3) is cut off by the objective step: bound = objective.
    @Test func aZeroGapAndAStepCutoffKeepTheirBounds() async throws {
        let zero = Gap(relative: 0, absolute: 0)
        let exact = try await BranchAndBound(gap: zero).solve(slackKnapsack())
        let stepped = try await BranchAndBound(gap: zero).solve(slackKnapsack(p: 3.3))
        #expect(exact.status == .optimal && stepped.status == .optimal)
        #expect(stepped.bound == stepped.objectiveValue)
        for (label, analysis) in [("zero gap", exact), ("step", stepped)] {
            expectBracket(BoundRun(
                label: label, sense: .maximize, optimum: 10004, objective: analysis.objectiveValue,
                bound: analysis.bound, slack: 0))
        }
    }
}

/// min x + 2y, x + y ≥ 1.5, x and y integer in [0, 5]. Root LP by hand: (1.5, 0), objective
/// 1.5, x basic, reduced cost of y = 2 − 1 = 1. The incumbent 2.5 and an absolute gap of 0.6
/// put the slack cutoff at 1.9.
@Suite struct ClosedAtTheCutoffTests {
    static func makeSearch(_ engine: Simplex, objectiveStep: Double = 0) async throws -> TreeSearch<Simplex> {
        let lp = denseMIP(c: [1, 2], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0, 1])
        let gap = Gap(relative: 0, absolute: 0.6)
        let tree = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now)
        _ = await tree.offerIncumbent(objective: 2.5, x: [2.5, 0], node: 0, source: "test", reportedObjective: 2.5)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let rootState = NodeState(
            state: root.state, objective: 1.5, reducedCosts: [0, 1], values: [1.5, 0], checkedBound: 1.5)
        return TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: gap, objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 100,
            tree: tree, sink: EventSink(nil), deadline: .none, rootState: rootState,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
    }

    static func process(
        _ search: TreeSearch<Simplex>, bound: Double, changes: [BoundChange] = [], parent: NodeState<Basis>? = nil
    ) async throws -> Expansion<Basis> {
        let node = Node<Basis>(
            id: 1, changes: changes, bound: bound, depth: 1, estimate: bound, parentState: parent, branch: nil,
            attempt: 0)
        var worker = search.engine.makeWorker(lp: search.lp, context: search.context)
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        return try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
    }

    @Test func whatIsClosedAtTheSlackCutoffIsHandedOver() async throws {
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let search = try await Self.makeSearch(engine)
            let cut = search.currentCutoff()
            #expect(abs(cut - 1.9) <= 1e-12)
            // A node whose own bound is at the cutoff: no LP is solved.
            let early = try await Self.process(search, bound: 2.3)
            #expect(early.children.isEmpty && early.pruned == 2.3)
            // x ≥ 2: the node LP's optimum is 2 at (2, 0); the dual engine may stop at the cutoff.
            let solved = try await Self.process(search, bound: 1.5, changes: [BoundChange(column: 0, lower: 2, upper: 5)])
            #expect(solved.children.isEmpty && solved.pruned >= cut && solved.pruned <= 2 + 1e-9)
            if engine.method == .primal { #expect(abs(solved.pruned - 2) <= 1e-9) }
            // A child of the root: y's reduced cost 1 against the room 1.9 − 1.5 fixes y at 0.
            // The removed part, y ≥ 1, costs at least 2.5 at (0.5, 1). The node is branched on x.
            let fixed = try await Self.process(search, bound: 1.5, parent: search.rootState)
            #expect(fixed.children.count == 2 && fixed.pruned == cut)
        }
        // Control: with an objective step the closed node holds nothing better than the incumbent.
        let stepped = try await Self.makeSearch(Simplex(.primal), objectiveStep: 1)
        let early = try await Self.process(stepped, bound: 2.3)
        #expect(early.children.isEmpty && early.pruned == .infinity)
    }
}
