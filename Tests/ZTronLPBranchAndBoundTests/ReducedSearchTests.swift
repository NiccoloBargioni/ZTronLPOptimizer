// Group MPR-02 (specification v0.2 §7.7, "The search on the reduced problem"): branch and
// bound with `presolve: .reduce` runs on the problem the presolve mode `.reduceMILP` leaves
// and answers in the terms of the problem as given.
// Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The models of the group's tests.
enum ReducedSearchModels {
    static let inf = Double.infinity

    /// The `seed`-th small mixed-integer model: a `randomMILP` of 2 to 4 rows and 5 to 8
    /// columns with upper bounds 1 to 3 and whole data (every third seed with continuous
    /// columns among the integer ones), and on it what the rules of `.reduceMILP` take:
    ///
    /// - about a third of the costs with the other sign: columns that no row keeps from
    ///   their lower bound (P4);
    /// - on every third seed a row whose upper side is 0, which holds only at the lower
    ///   bounds (P3, or M1 before it);
    /// - an integer column fixed at 2 with the stored cost 5, in row 0, which gets the room
    ///   for it;
    /// - a continuous column of one row and no cost in [0, 4] (P5);
    /// - a row of one column, `2·x ≤ 2·upper − 1` (a bound, rounded inward for an integer
    ///   column);
    /// - a row that cannot bind: the sum of the base columns, at most one above the sum of
    ///   their upper bounds (P2).
    ///
    /// The point with every base column and the slack at 0 and the fixed column at 2 holds
    /// every row, so the model is feasible; every column has two finite bounds, so it is
    /// bounded. Even seeds maximize, odd ones minimize.
    static func small(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &+ 0x4D50_5202)
        let rows = rng.integer(in: 2...4)
        let columns = rng.integer(in: 5...8)
        let upper = rng.integer(in: 1...3)
        let base = InstanceGenerator.randomMILP(
            rows: rows, columns: columns, seed: seed, integerFraction: seed % 3 == 0 ? 0.6 : 1, upper: upper)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<base.n {
            for p in base.a.colStart[j]..<base.a.colStart[j + 1] {
                entries.append((Int(base.a.rowIndex[p]), j, base.a.values[p]))
            }
        }
        var c = base.c, xl = base.xl, xu = base.xu, rl = base.rl, ru = base.ru
        var integer = base.integerColumns
        for j in 0..<base.n where rng.uniform() < 0.35 { c[j] = -c[j] }
        if seed % 3 == 1 { ru[rng.integer(in: 0...(rows - 1))] = 0 }
        var n = base.n
        var m = base.m
        entries.append((0, n, 1))
        c.append(5)
        xl.append(2)
        xu.append(2)
        integer.append(Int32(n))
        ru[0] += 2
        n += 1
        entries.append((rng.integer(in: 0...(rows - 1)), n, 1))
        c.append(0)
        xl.append(0)
        xu.append(4)
        n += 1
        entries.append((m, rng.integer(in: 0...(base.n - 1)), 2))
        rl.append(-inf)
        ru.append(2 * Double(upper) - 1)
        m += 1
        for j in 0..<base.n { entries.append((m, j, 1)) }
        rl.append(-inf)
        ru.append(Double(upper * base.n) + 1)
        m += 1
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, sense: seed % 2 == 0 ? .maximize : .minimize,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer)
    }

    /// The values of a point as bit patterns, so that two points are compared to the last bit.
    static func bits(_ x: [Double]?) -> String {
        (x ?? []).map { String($0.bitPattern, radix: 16) }.joined(separator: ",")
    }
}

@Suite("MPR-02: branch and bound on the reduced problem")
struct ReducedSearchTests {
    // MARK: - MPR-02.1: the parameter

    /// The row: `presolve` is `.boundsOnly` unless the caller says otherwise, in both
    /// initializers, and it stands after `cuts:`.
    @Test func thePresolveModeDefaultsToBoundsOnly() {
        #expect(BranchAndBound().presolve == .boundsOnly)
        #expect(BranchAndBound(engine: Simplex(.dual)).presolve == .boundsOnly)
        #expect(BranchAndBound(deterministic: true, seed: 3).presolve == .boundsOnly)
        #expect(BranchAndBound(presolve: .reduce).presolve == .reduce)
        #expect(BranchAndBound(presolve: .boundsOnly).presolve == .boundsOnly)
        #expect(BranchAndBound(cuts: .none, presolve: .reduce, gap: Gap()).presolve == .reduce)
        #expect(BranchAndBound(engine: Simplex(.dual), cuts: .none, presolve: .reduce, gap: Gap()).presolve == .reduce)
        let modes: Set<MILPPresolve> = [.boundsOnly, .reduce, .boundsOnly]
        #expect(modes.count == 2)
        let sendable: any Sendable = MILPPresolve.reduce
        #expect(sendable is MILPPresolve)
    }

    /// One run of the search before the group, measured on the code as it was on 2026-12-22
    /// (the scratch probe of the group, debug build): the model, the nodes, the LP iterations
    /// and the point, bit for bit.
    struct Before: Sendable {
        let name: String
        let lp: CompiledLP
        let nodes: Int
        let iterations: Int
        let primal: String
    }

    static let before: [Before] = [
        Before(
            name: "small(7)", lp: ReducedSearchModels.small(7), nodes: 1, iterations: 6,
            primal: "3ff0000000000000,0,0,3ff0000000000000,0,3ff0000000000000,0,4000000000000000,0"),
        Before(
            name: "small(12)", lp: ReducedSearchModels.small(12), nodes: 3, iterations: 21,
            primal: "0,0,3fed89d89d89d89e,0,3ff0000000000000,3ff0000000000000,0,0,4000000000000000,0"),
        Before(
            name: "randomMILP(6, 20, 5)",
            lp: InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 5, integerFraction: 0.7, upper: 3),
            nodes: 15, iterations: 107,
            primal: "3fbb26c9b26c9b92,4008000000000000,0,3ff0000000000000,4008000000000000,0,3ff0000000000000,"
                + "4008000000000000,0,3f7f07c1f07c1e1e,0,4000000000000000,0,4008000000000000,4008000000000000,"
                + "400745d1745d174a,4008000000000000,4000000000000000,4008000000000000,4008000000000000"),
        Before(
            name: "randomMILP(6, 20, 9)",
            lp: InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 9, integerFraction: 0.7, upper: 3),
            nodes: 5, iterations: 51,
            primal: "3fb4f8ac9a93c125,0,0,0,4008000000000000,3fffe6df04b62f1e,0,0,4008000000000000,4008000000000000,"
                + "0,0,4008000000000000,4006339091bad5bb,4000000000000000,3fe59eaf8593e183,4008000000000000,"
                + "4008000000000000,4008000000000000,3ff178eeb9533d45"),
    ]

    /// The default does not change by one bit: a deterministic search that names no mode, and
    /// one that names `.boundsOnly`, give the point, the node count and the LP iterations
    /// the search gave before the group. (The node engine is the default's, `Simplex(.primal)`,
    /// concluding after a factorization built afresh, `.afterRefactoring`, as it did when the
    /// searches were recorded: with a conclusion on kept factors, the default since, the last
    /// bits of two of the points differ.)
    @Test func theDefaultSearchIsWhatItWasBeforeTheGroup() async throws {
        let engine = Simplex(.primal, conclusion: .afterRefactoring)
        for run in Self.before {
            for (label, strategy) in [
                ("no mode named", BranchAndBound(engine: engine, deterministic: true)),
                ("presolve: .boundsOnly", BranchAndBound(engine: engine, presolve: .boundsOnly, deterministic: true)),
            ] {
                let analysis = try await strategy.solve(run.lp)
                #expect(analysis.status == .optimal, "\(run.name), \(label): \(analysis.status)")
                #expect(analysis.nodesProcessed == run.nodes, "\(run.name), \(label): \(analysis.nodesProcessed) nodes, \(run.nodes) before")
                #expect(analysis.lpIterations == run.iterations, "\(run.name), \(label): \(analysis.lpIterations) LP iterations, \(run.iterations) before")
                #expect(ReducedSearchModels.bits(analysis.primal) == run.primal, "\(run.name), \(label): the point is \(analysis.primal ?? [])")
            }
        }
    }
}

// MARK: - MPR-02.2: the search on the reduced problem

extension ReducedSearchTests {
    /// The gap of the comparisons: two searches that end within it agree to 1e-9 on models
    /// of this size.
    static let gap = Gap(relative: 1e-9, absolute: 1e-9)
    /// The row's count.
    static let familyCount: UInt64 = 50

    /// The row: on the 50 small models both modes give the same status and the same
    /// objective to 1e-9, and the point of the search with `.reduce` has the model's column
    /// count, whole values on the integer columns and `maxViolation` at most 1e-9 on the
    /// model. What makes the mode: the root presolve of the search (`rootPresolve`) is, with
    /// `.reduce`, the run of mode `.reduceMILP` under `Rules.milp` at the engine's
    /// tolerances, and with `.boundsOnly` a run that keeps every row and column.
    @Test func reduceAndBoundsOnlyAgree() async throws {
        var removedOn = 0, solved = 0, rowsRemoved = 0, columnsRemoved = 0
        let tolerances = Simplex(.primal).searchTolerances
        for seed in 0..<Self.familyCount {
            let lp = ReducedSearchModels.small(seed)
            let reducing = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
            let keeping = BranchAndBound(gap: Self.gap, deterministic: true)

            let pre = reducing.rootPresolve(lp, tolerances: tolerances)
            let expected = Presolve.run(lp, tolerances: tolerances, mode: .reduceMILP, options: .init(rules: .milp))
            #expect(!pre.hasDualPostsolve, "seed \(seed): the root presolve of .reduce is not a run of mode .reduceMILP")
            #expect(
                pre.outcome == expected.outcome && pre.columnOrigin == expected.columnOrigin
                    && pre.rowOrigin == expected.rowOrigin && pre.reduced.xl == expected.reduced.xl
                    && pre.reduced.xu == expected.reduced.xu && pre.reduced.c0 == expected.reduced.c0,
                "seed \(seed): the root presolve of .reduce is \(pre.outcome), \(pre.reduced.m)x\(pre.reduced.n); the run of .reduceMILP under Rules.milp is \(expected.outcome), \(expected.reduced.m)x\(expected.reduced.n)")
            let kept = keeping.rootPresolve(lp, tolerances: tolerances)
            #expect(kept.hasDualPostsolve && kept.reduced.n == lp.n && kept.reduced.m == lp.m, "seed \(seed): the root presolve of .boundsOnly removed something")
            if pre.removedRows + pre.removedColumns > 0 { removedOn += 1 }
            if pre.outcome == .solved { solved += 1 }
            rowsRemoved += pre.removedRows
            columnsRemoved += pre.removedColumns

            let a = try await reducing.solve(lp)
            let b = try await keeping.solve(lp)
            #expect(b.status == .optimal, "seed \(seed): .boundsOnly ends \(b.status)")
            #expect(a.status == b.status, "seed \(seed): .reduce ends \(a.status), .boundsOnly \(b.status)")
            guard let za = a.objectiveValue, let zb = b.objectiveValue, let x = a.primal else {
                Issue.record("seed \(seed): no point to compare: .reduce \(a.status), .boundsOnly \(b.status)")
                continue
            }
            #expect(abs(za - zb) <= 1e-9, "seed \(seed): the objective is \(za) with .reduce and \(zb) with .boundsOnly")
            #expect(x.count == lp.n, "seed \(seed): the point has \(x.count) values, the model has \(lp.n) columns")
            guard x.count == lp.n else { continue }
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): maxViolation \(violation) at \(x)")
            #expect(abs(lp.objective(at: x) - za) <= 1e-9, "seed \(seed): the model's objective at the point is \(lp.objective(at: x)), reported \(za)")
            for column in lp.integerColumns {
                #expect(x[Int(column)] == x[Int(column)].rounded(), "seed \(seed): integer column \(column) is \(x[Int(column)])")
            }
            #expect(a.violation == Violation(bounds: violation.bounds, rows: violation.rows), "seed \(seed): the record's violation is \(String(describing: a.violation)), the point's \(violation)")
        }
        print("MPR-02.2 reduceAndBoundsOnlyAgree: \(Self.familyCount) models, something removed on \(removedOn), solved by the presolve \(solved), \(rowsRemoved) rows and \(columnsRemoved) columns removed in all")
        #expect(removedOn == Int(Self.familyCount), "the presolve of .reduce removed something on \(removedOn) models of \(Self.familyCount)")
    }

    /// The rules a caller takes out of `presolveRules` stay out with `.reduce`; with the
    /// default rules the set is `Rules.milp` (the test above).
    @Test func aRuleTheCallerSwitchedOffStaysOffInReduce() {
        typealias Rules = Presolve.Options.Rules
        let tolerances = Simplex(.primal).searchTolerances
        var differs = 0
        for seed in 0..<Self.familyCount {
            let lp = ReducedSearchModels.small(seed)
            let without = BranchAndBound(presolve: .reduce, presolveRules: Rules.all.subtracting(.dominatedColumns))
                .rootPresolve(lp, tolerances: tolerances)
            let expected = Presolve.run(
                lp, tolerances: tolerances, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.dominatedColumns)))
            #expect(without.statistics.fired(.dominatedColumns) == 0, "seed \(seed): P4 fired \(without.statistics.fired(.dominatedColumns)) times")
            #expect(without.outcome == expected.outcome && without.columnOrigin == expected.columnOrigin && without.rowOrigin == expected.rowOrigin)
            let full = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
            if full.columnOrigin != without.columnOrigin { differs += 1 }
        }
        #expect(differs > 0, "leaving P4 out changed the reduced problem on no model")
    }
}

// MARK: - MPR-02.3: admission on the original (specification v0.2 §4.1)

extension ReducedSearchTests {
    /// An incumbent of a search run by hand: the point the tree held, in the reduced columns,
    /// the tree's objective for it (minimization form) and the objective of its event (the
    /// model's sense).
    struct Held: Sendable {
        let x: [Double]
        let objective: Double
        let reported: Double
    }

    /// The search of `TreeSearch` on the reduced problem of `pre`, run by hand with one
    /// worker in the order `BranchAndBound.search` runs it (the root LP, the root's
    /// expansion, then every node the tree hands out; the default branching and heuristics,
    /// no cuts, no objective step): the incumbent the tree holds after the root and after
    /// each node, wherever it changed; how many offers the tree accepted; how many `offer`
    /// dropped. `incumbentHistory` holds no point, so this is how a test reads the points.
    /// An incumbent replaced within the node that found it is not seen: `accepted` counts it.
    static func heldIncumbents(
        _ pre: Presolve, engine: Simplex = Simplex(.primal)
    ) async throws -> (held: [Held], accepted: Int, refused: Int) {
        let lp = pre.reduced
        let tolerances = engine.searchTolerances
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, flip: flip)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let reducedCosts) = root.outcome else { return ([], 0, 0) }
        let rootState = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(reducedCosts.prefix(lp.n)), values: x)
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .pseudocost(reliability: 4),
            heuristics: .default, gap: gap, objectiveStep: 0, integrality: tolerances.integrality,
            feasibility: tolerances.primalFeasibility, nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil),
            deadline: .none, rootState: rootState, budget: ConcurrencyBudget(threads: 1), context: SolveContext(),
            evaluator: nil, seed: 0, flip: flip, reduction: pre)
        let rootNode = Node<Basis>(
            id: 0, changes: [], bound: root.nodeBound(objective: objective, parent: -.infinity), depth: 0,
            estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var scratch = WorkerScratch()
        var held: [Held] = []
        let expansion = try await search.expand(
            node: rootNode, changes: [], objective: objective, bound: rootNode.bound, x: x,
            reducedCosts: reducedCosts, state: root.state, worker: &worker, gate: &gate, scratch: &scratch)
        var next = await tree.begin(
            root: rootNode, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        while true {
            let incumbent = await tree.incumbent
            if let point = incumbent.x, held.last?.x != point || held.last?.objective != incumbent.objective {
                let reported = await tree.incumbentHistory.last?.objective ?? .nan
                held.append(Held(x: point, objective: incumbent.objective, reported: reported))
            }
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
        let accepted = await tree.incumbentHistory.count
        return (held, accepted, search.refusedCount)
    }

    /// The row: on the 50 models every incumbent of the search on the reduced problem,
    /// expanded again, passes `IncumbentRule.admits` on the model (the points are read from
    /// a search run by hand, `heldIncumbents`), no candidate is dropped, and the answer of
    /// `BranchAndBound` carries no warning of a dropped candidate and a point the model
    /// admits.
    @Test func everyIncumbentIsAdmittedOnTheOriginal() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        var points = 0, accepted = 0, refused = 0
        for seed in 0..<Self.familyCount {
            let lp = ReducedSearchModels.small(seed)
            let reducing = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
            let pre = reducing.rootPresolve(lp, tolerances: tolerances)
            let run = try await Self.heldIncumbents(pre)
            #expect(!run.held.isEmpty, "seed \(seed): the search by hand held no incumbent")
            for held in run.held {
                let expanded = pre.expandPrimal(held.x)
                #expect(
                    IncumbentRule.admits(expanded, on: lp, feasibility: tolerances.primalFeasibility),
                    "seed \(seed): an incumbent expands to \(expanded), which the model does not admit: \(lp.maxViolation(at: expanded))")
            }
            #expect(run.refused == 0, "seed \(seed): \(run.refused) candidates were dropped")
            points += run.held.count
            accepted += run.accepted
            refused += run.refused

            let analysis = try await reducing.solve(lp)
            #expect(
                !analysis.warnings.contains { $0.contains("does not admit") },
                "seed \(seed): warnings \(analysis.warnings)")
            if let x = analysis.primal, x.count == lp.n {
                #expect(
                    IncumbentRule.admits(x, on: lp, feasibility: tolerances.primalFeasibility),
                    "seed \(seed): the answer's point \(x) is not admitted on the model: \(lp.maxViolation(at: x))")
            } else {
                Issue.record("seed \(seed): no point of the model's shape: \(analysis.status)")
            }
        }
        print("MPR-02.3 everyIncumbentIsAdmittedOnTheOriginal: \(Self.familyCount) models, \(points) incumbents read after a node of \(accepted) the trees accepted, \(refused) candidates dropped")
    }

    /// What the step builds, on the model of the known finding (`ReduceMILPFindingTests` in
    /// the Core tests; `ReviewPRE22Models.freedThenLoosened`): the presolve of `.reduce`
    /// keeps columns 2 and 3 and row 2, and the optimum of what it keeps, (1, 0.5), expands
    /// to (1.00000005, 1, 1, 0.5), which misses the first row of the model by 0.05. `offer`
    /// drops the point and counts it: the tree never sees it.
    @Test func aCandidateTheOriginalDoesNotAdmitIsDropped() async throws {
        let lp = ReviewPRE22Models.freedThenLoosened()
        let engine = Simplex(.primal)
        let tolerances = engine.searchTolerances
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
        #expect(pre.columnOrigin == [2, 3] && pre.rowOrigin == [2], "the presolve keeps columns \(pre.columnOrigin) and rows \(pre.rowOrigin)")
        guard pre.columnOrigin == [2, 3] else { return }
        let reduced = pre.reduced
        let tree = SearchTree<Basis>(
            columns: reduced.n, selection: .bestBound, deterministic: true, gap: Self.gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let rootState = NodeState(
            state: Basis.allLogical(for: reduced), objective: 0, reducedCosts: [0, 0], values: [0, 0])
        let search = TreeSearch(
            engine: engine, lp: reduced, isInteger: reduced.integerMask(), branching: .mostFractional,
            heuristics: .none, gap: Self.gap, objectiveStep: 0, integrality: tolerances.integrality,
            feasibility: tolerances.primalFeasibility, nodeIterationLimit: 100, tree: tree, sink: EventSink(nil),
            deadline: .none, rootState: rootState, budget: ConcurrencyBudget(threads: 1), context: SolveContext(),
            evaluator: nil, seed: 0, flip: 1, reduction: pre)
        let candidate = [1.0, 0.5]
        #expect(IncumbentRule.admits(candidate, on: reduced, feasibility: tolerances.primalFeasibility), "the candidate is not a point of the reduced problem")
        let expanded = pre.expandPrimal(candidate)
        #expect(!IncumbentRule.admits(expanded, on: lp, feasibility: tolerances.primalFeasibility), "the model admits \(expanded)")
        await search.offer(objective: reduced.internalObjective(at: candidate), x: candidate, node: 0, source: "test")
        let heldPoint = await tree.incumbent.x
        let history = await tree.incumbentHistory
        #expect(heldPoint == nil, "the tree holds \(String(describing: heldPoint)), which expands to \(expanded)")
        #expect(history.isEmpty, "the tree recorded \(history.count) incumbents")
        #expect(search.refusedCount == 1, "\(search.refusedCount) candidates counted as dropped")
    }

    /// The same model through `BranchAndBound(presolve: .reduce)`: the search does not
    /// return the point that misses the row. Every candidate of the reduced problem expands
    /// to a point with x1 = 1, so all are dropped: one warning counts them, and the search,
    /// left without a point, ends in a numerical failure and not in "infeasible" (the model
    /// has points: `.boundsOnly` ends optimal at 0.55). That `.reduce` has no answer here is
    /// the presolve's finding seen through the search (`ReducedSearchFindingTests`).
    @Test func thePointOfTheKnownFindingIsNotReturned() async throws {
        let lp = ReviewPRE22Models.freedThenLoosened()
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        let analysis = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        if let x = analysis.primal {
            #expect(
                x.count == lp.n && IncumbentRule.admits(x, on: lp, feasibility: feasibility),
                "the search returns \(x), objective \(String(describing: analysis.objectiveValue)), which the model does not admit")
        }
        #expect(analysis.primal == nil && analysis.objectiveValue == nil && analysis.incumbentHistory.isEmpty, "the search has a point: \(analysis.status), \(analysis.incumbentHistory.count) incumbents")
        var failure = false
        if case .numericalFailure = analysis.status { failure = true }
        #expect(failure, "the search ends \(analysis.status)")
        let dropped = analysis.warnings.filter { $0.contains("does not admit") }
        #expect(dropped.count == 1, "warnings: \(analysis.warnings)")
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .optimal && abs((plain.objectiveValue ?? .nan) - 0.55) <= 1e-9, ".boundsOnly: \(plain.status), \(String(describing: plain.objectiveValue))")
    }

    /// The same data without the integer mark: a linear program, which the presolve of
    /// `.reduce` solves (`.solved`). Its point, expanded, misses the first row by 0.05 too.
    /// The root's point is admitted on the model like an incumbent: it is dropped, with the
    /// warning, and the answer is a numerical failure, not "optimal" at that point.
    @Test func aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned() async throws {
        let base = ReviewPRE22Models.freedThenLoosened()
        let lp = CompiledLP(a: base.a, c: base.c, xl: base.xl, xu: base.xu, rl: base.rl, ru: base.ru)
        let tolerances = Simplex(.primal).searchTolerances
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: tolerances)
        #expect(pre.outcome == .solved, "the presolve ends \(pre.outcome)")
        let analysis = try await strategy.solve(lp)
        if let x = analysis.primal {
            #expect(
                x.count == lp.n && IncumbentRule.admits(x, on: lp, feasibility: tolerances.primalFeasibility),
                "the search returns \(x), objective \(String(describing: analysis.objectiveValue)), which the model does not admit")
        }
        var failure = false
        if case .numericalFailure = analysis.status { failure = true }
        #expect(failure, "the search ends \(analysis.status)")
        #expect(analysis.warnings.filter { $0.contains("does not admit") }.count == 1, "warnings: \(analysis.warnings)")
    }
}

// MARK: - MPR-02.4: objectives are the original's

extension ReducedSearchModels {
    /// "A model with a fixed column of cost 5 at value 2" (row MPR-02.4): a `randomMILP` of 3
    /// rows and 8 integer columns in [0, 3] with whole data, its profits replaced by the
    /// costs −0.1·k (k from 1 to 9, by the seed), minimized, and a ninth integer column
    /// fixed at 2 with the cost 5, in row 0, which gets the room for it. The presolve of
    /// `.reduce` removes the fixed column and puts 10 into the constant of the reduced
    /// problem. The costs are decimals below 1 and the constant is 10, so the reduced
    /// problem's sum `10 + Σ c_j·x_j` and the model's `Σ c_j·x_j + 5·2` round differently:
    /// on seed 7 they are 4.4 and 4.3999999999999995 at the optimum.
    static func fixedColumnOfCostFive(_ seed: UInt64 = 7) -> CompiledLP {
        let base = InstanceGenerator.randomMILP(rows: 3, columns: 8, seed: seed, upper: 3)
        var rng = SeededGenerator(seed: seed &+ 0x4D50_5204)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<base.n {
            for p in base.a.colStart[j]..<base.a.colStart[j + 1] {
                entries.append((Int(base.a.rowIndex[p]), j, base.a.values[p]))
            }
        }
        entries.append((0, base.n, 1))
        var ru = base.ru
        ru[0] += 2
        let c = (0..<base.n).map { _ in -0.1 * Double(rng.integer(in: 1...9)) } + [5]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: base.m, cols: base.n + 1, entries), c: c, sense: .minimize,
            xl: base.xl + [2], xu: base.xu + [2], rl: base.rl, ru: ru,
            integerColumns: base.integerColumns + [Int32(base.n)])
    }

    /// A model the presolve of `.reduce` solves, with decimal costs: six integer columns in
    /// [1, 4] with the costs 0.1, 0.2, 0.7, 0.3, 0.9, 0.6, a seventh fixed at 2 with the
    /// cost 5, minimized, and one row that cannot bind (the sum of the six is at least 3).
    /// Every column leaves at its lower bound: the objective is 12.8.
    static func solvedWithDecimalCosts() -> CompiledLP {
        denseMIP(
            c: [0.1, 0.2, 0.7, 0.3, 0.9, 0.6, 5], rows: [[1, 1, 1, 1, 1, 1, 0]], rl: [3], ru: [inf],
            xl: [1, 1, 1, 1, 1, 1, 2], xu: [4, 4, 4, 4, 4, 4, 2], integer: [0, 1, 2, 3, 4, 5, 6])
    }
}

extension ReducedSearchTests {
    /// The row: on a model with a fixed column of cost 5 at value 2, every reported objective
    /// is the model's objective at the expanded point to 1e-9: the answer's
    /// `objectiveValue`; every `.newIncumbent` event, which is `incumbentHistory`, entry for
    /// entry; and, with the points read from a search by hand (`heldIncumbents`), the number
    /// each incumbent was announced with. The bound includes the constant of the removed
    /// column: it lies between the optimum of the model's LP relaxation and the objective,
    /// within the gap of the objective, as every `.boundImproved` event does; and both are
    /// the numbers of the search that keeps the columns.
    @Test func eventsCarryTheOriginalObjective() async throws {
        let lp = ReducedSearchModels.fixedColumnOfCostFive()
        let strategy = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        #expect(lp.c[8] == 5 && lp.xl[8] == 2 && lp.xu[8] == 2, "the model has no fixed column of cost 5 at value 2")
        #expect(!pre.columnOrigin.contains(8) && pre.reduced.c0 == 10, "the presolve keeps columns \(pre.columnOrigin), constant \(pre.reduced.c0)")

        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let analysis = try await strategy.solve(lp, context: context)
        var announced: [Double] = []
        var bounds: [Double] = []
        for event in await tap.finish() {
            if case .newIncumbent(let objective, _, _) = event { announced.append(objective) }
            if case .boundImproved(let bound, _) = event { bounds.append(bound) }
        }
        #expect(analysis.status == .optimal, "the search ends \(analysis.status)")
        #expect(announced == analysis.incumbentHistory.map(\.objective), "events \(announced), history \(analysis.incumbentHistory.map(\.objective))")
        guard let x = analysis.primal, x.count == lp.n, let objective = analysis.objectiveValue, let bound = analysis.bound else {
            Issue.record("no point, objective or bound: \(analysis.status)")
            return
        }
        #expect(abs(objective - lp.objective(at: x)) <= 1e-9, "reported \(objective), the model's objective at the point is \(lp.objective(at: x))")
        #expect(abs((announced.last ?? .nan) - objective) <= 1e-9, "the last event carries \(String(describing: announced.last)), the answer \(objective)")

        let run = try await Self.heldIncumbents(pre)
        #expect(run.held.count >= 2, "the search by hand held \(run.held.count) incumbents")
        for held in run.held {
            let expanded = pre.expandPrimal(held.x)
            #expect(abs(held.reported - lp.objective(at: expanded)) <= 1e-9, "an incumbent was announced with \(held.reported); the model's objective at \(expanded) is \(lp.objective(at: expanded))")
        }

        let relaxation = try await Simplex(.primal).solve(lp)
        guard let floor = relaxation.objectiveValue else {
            Issue.record("the LP relaxation of the model: \(relaxation.status)")
            return
        }
        #expect(floor > 0, "the relaxation's optimum \(floor) does not show the constant 10")
        #expect(bound >= floor - 1e-9 && bound <= objective + 1e-9, "bound \(bound), relaxation \(floor), objective \(objective)")
        #expect(objective - bound <= Self.gap.slack(for: objective) + 1e-9, "bound \(bound) is outside the gap of \(objective)")
        for value in bounds {
            #expect(value >= floor - 1e-9 && value <= objective + 1e-9, "a bound event carries \(value); relaxation \(floor), objective \(objective)")
        }
        let plain = try await BranchAndBound(gap: Self.gap, deterministic: true).solve(lp)
        #expect(abs((plain.objectiveValue ?? .nan) - objective) <= 1e-9 && abs((plain.bound ?? .nan) - bound) <= 1e-9, ".boundsOnly: objective \(String(describing: plain.objectiveValue)), bound \(String(describing: plain.bound))")
    }

    /// What the step builds: a reported objective is computed on the model at the expanded
    /// point, so it equals `problem.objective(at:)` there to the last bit, as the answer of
    /// `.boundsOnly` equals it at its stored point; and the reported bound is never above
    /// it. On this model the reduced problem's own sum differs from the model's in the last
    /// bits. The same for a model the presolve solves, where the root's point is the answer.
    @Test func aReportedObjectiveIsTheModelsAtTheExpandedPoint() async throws {
        let lp = ReducedSearchModels.fixedColumnOfCostFive()
        let strategy = BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true)
        let pre = strategy.rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        let analysis = try await strategy.solve(lp)
        if let x = analysis.primal, x.count == lp.n, let objective = analysis.objectiveValue, let bound = analysis.bound {
            #expect(objective == lp.objective(at: x), "reported \(objective), the model's objective at the point is \(lp.objective(at: x))")
            #expect(analysis.incumbentHistory.last?.objective == lp.objective(at: x), "the last incumbent was announced with \(String(describing: analysis.incumbentHistory.last?.objective))")
            #expect(bound <= objective, "the bound \(bound) of a minimization is above the objective \(objective)")
        } else {
            Issue.record("no point, objective or bound: \(analysis.status)")
        }
        let run = try await Self.heldIncumbents(pre)
        var differing = 0
        for held in run.held {
            let expanded = pre.expandPrimal(held.x)
            #expect(held.reported == lp.objective(at: expanded), "an incumbent was announced with \(held.reported); the model's objective at its point is \(lp.objective(at: expanded))")
            if pre.reduced.objective(at: held.x) != lp.objective(at: expanded) { differing += 1 }
        }
        #expect(differing > 0, "the reduced problem's sum is the model's on every incumbent: the model shows nothing")

        let solved = ReducedSearchModels.solvedWithDecimalCosts()
        let solvedPre = strategy.rootPresolve(solved, tolerances: Simplex(.primal).searchTolerances)
        #expect(solvedPre.outcome == .solved, "the presolve ends \(solvedPre.outcome)")
        let answer = try await strategy.solve(solved)
        print("MPR-02.4 solvedWithDecimalCosts: the reduced problem's constant \(solvedPre.reduced.c0), the model's objective at the expanded point \(solved.objective(at: solvedPre.expandPrimal([]))), reported \(String(describing: answer.objectiveValue))")
        if let x = answer.primal, x.count == solved.n, let objective = answer.objectiveValue {
            #expect(objective == solved.objective(at: x), "reported \(objective), the model's objective at the point is \(solved.objective(at: x))")
            #expect(answer.incumbentHistory.last?.objective == objective && answer.bound == objective, "history \(answer.incumbentHistory.map(\.objective)), bound \(String(describing: answer.bound))")
        } else {
            Issue.record("the solved model: \(answer.status)")
        }
    }

    /// The tree compares the incumbent with the bounds of the node LPs in the numbers of the
    /// problem it searches, so a gap of zero closes with `.reduce` where it closes with
    /// `.boundsOnly`, also where the reported objective differs from the reduced problem's
    /// sum in the last bits.
    @Test func aZeroGapClosesWithReduceWhereItClosesWithBoundsOnly() async throws {
        let zero = Gap(relative: 0, absolute: 0)
        for seed in [UInt64(3), 7, 14, 29] {
            let lp = ReducedSearchModels.fixedColumnOfCostFive(seed)
            let a = try await BranchAndBound(presolve: .reduce, gap: zero, deterministic: true).solve(lp)
            let b = try await BranchAndBound(gap: zero, deterministic: true).solve(lp)
            #expect(a.status == b.status, "seed \(seed): .reduce ends \(a.status), .boundsOnly \(b.status); warnings \(a.warnings)")
            #expect(abs((a.objectiveValue ?? .nan) - (b.objectiveValue ?? .nan)) <= 1e-9, "seed \(seed): \(String(describing: a.objectiveValue)) and \(String(describing: b.objectiveValue))")
            #expect(!a.warnings.contains { $0.contains("the bound was not used") }, "seed \(seed): \(a.warnings)")
        }
    }
}

// MARK: - MPR-02.5: the root analysis

extension ReducedSearchTests {
    /// The warning of row MPR-02.5, word for word.
    static let presolvedRootWarning = "the root analysis describes the presolved relaxation"

    /// What row MPR-02.5 asks of the answer of one search with `presolve: .reduce` on `lp`,
    /// whose presolve is `pre`. Returns whether the engine's root analysis has a basis.
    static func checkTheRoot<Root: SolutionAnalysis>(
        _ analysis: BranchAndBoundAnalysis<Root>, of lp: CompiledLP, presolve pre: Presolve, _ label: String
    ) -> Bool {
        let root = analysis.root
        #expect(root.primal?.count == lp.n, "\(label): root.primal has \(String(describing: root.primal?.count)) values, the model \(lp.n) columns")
        #expect(root.dual == nil, "\(label): root.dual has \(String(describing: root.dual?.count)) values")
        #expect(root.reducedCosts == nil, "\(label): root.reducedCosts has \(String(describing: root.reducedCosts?.count)) values")
        let said = analysis.warnings.filter { $0 == presolvedRootWarning }.count
        #expect(said == 1, "\(label): the warning is there \(said) times: \(analysis.warnings)")
        // The point is the relaxation's, expanded: a point of the model's rows and bounds with
        // the root's objective.
        if let point = root.primal, point.count == lp.n {
            let violation = lp.maxViolation(at: point)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(label): the root's point misses the model by \(violation)")
            #expect(abs(lp.objective(at: point) - (root.objectiveValue ?? .nan)) <= 1e-9, "\(label): the model's objective at the root's point is \(lp.objective(at: point)), the root says \(String(describing: root.objectiveValue))")
            if let measured = root.violation {
                #expect(measured == Violation(of: point, on: lp), "\(label): root.violation \(measured) is not the point's on the model")
            }
        }
        guard let basis = analysis.finalBasis else { return false }
        let basic = basis.status.filter { $0 == .basic }.count
        #expect(basis.status.count == lp.n + lp.m, "\(label): finalBasis has \(basis.status.count) statuses, the model \(lp.n) columns and \(lp.m) rows")
        #expect(basic == lp.m && basis.basic.count == lp.m, "\(label): finalBasis has \(basic) basic statuses and \(basis.basic.count) listed, the model \(lp.m) rows")
        return true
    }

    /// The row: with `presolve: .reduce`, `root.primal` has `problem.n` values, `root.dual`
    /// (and `root.reducedCosts`) is nil, the warning is present, once, and `finalBasis` has
    /// `problem.m` basic columns. On the 50 models with both simplex methods as the node
    /// engine and on the first 12 with the interior point; an interior point whose root has
    /// no crossover (a presolve that left nothing) has no basis, and that is counted.
    /// `.boundsOnly` keeps its duals and gets no such warning.
    @Test func theRootAnalysisDescribesThePresolvedRelaxation() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        var roots = 0, bases = 0, interiorWithoutBasis = 0
        for seed in 0..<Self.familyCount {
            let lp = ReducedSearchModels.small(seed)
            let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
            let primal = try await BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
            let hasPrimalBasis = Self.checkTheRoot(primal, of: lp, presolve: pre, "seed \(seed), primal simplex")
            let dual = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
            let hasDualBasis = Self.checkTheRoot(dual, of: lp, presolve: pre, "seed \(seed), dual simplex")
            #expect(hasPrimalBasis && hasDualBasis, "seed \(seed): a simplex root without a basis")
            roots += 2
            bases += (hasPrimalBasis ? 1 : 0) + (hasDualBasis ? 1 : 0)
            if seed < 12 {
                let interior = try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
                let hasBasis = Self.checkTheRoot(interior, of: lp, presolve: pre, "seed \(seed), interior point")
                roots += 1
                if hasBasis { bases += 1 } else { interiorWithoutBasis += 1 }
                #expect(hasBasis || pre.outcome == .solved, "seed \(seed): an interior-point root without a basis on a presolve that ends \(pre.outcome)")
            }
            let plain = try await BranchAndBound(gap: Self.gap, deterministic: true).solve(lp)
            #expect(plain.root.dual?.count == lp.m && plain.root.reducedCosts != nil, "seed \(seed): .boundsOnly lost the root's duals: \(String(describing: plain.root.dual?.count)) duals, \(String(describing: plain.root.reducedCosts?.count)) reduced costs")
            #expect(!plain.warnings.contains(Self.presolvedRootWarning), "seed \(seed): .boundsOnly says \(plain.warnings)")
        }
        print("MPR-02.5 theRootAnalysisDescribesThePresolvedRelaxation: \(roots) roots, \(bases) expanded bases with m basic columns, \(interiorWithoutBasis) interior-point roots without a basis")
    }

    /// `finalBasis` with `.reduce` is a start for an engine: the simplex takes it as the
    /// warm start of the model's relaxation (it fits and is not ignored) and ends at the
    /// relaxation's optimum. It is not said to be an optimal basis of that relaxation.
    @Test func theExpandedRootBasisIsAStartForAnEngine() async throws {
        var taken = 0, iterationsFromIt = 0, iterationsCold = 0
        for seed in 0..<Self.familyCount {
            let lp = ReducedSearchModels.small(seed)
            let analysis = try await BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true).solve(lp)
            guard let basis = analysis.finalBasis else {
                Issue.record("seed \(seed): no finalBasis")
                continue
            }
            var context = SolveContext()
            context.warmStart = .basis(basis)
            let warm = try await Simplex(.primal).solve(lp, context: context)
            let cold = try await Simplex(.primal).solve(lp)
            #expect(!warm.warnings.contains { $0.contains("was ignored") }, "seed \(seed): \(warm.warnings)")
            #expect(warm.status == .optimal && cold.status == .optimal, "seed \(seed): from the basis \(warm.status), cold \(cold.status)")
            #expect(abs((warm.objectiveValue ?? .nan) - (cold.objectiveValue ?? .nan)) <= 1e-7, "seed \(seed): from the basis \(String(describing: warm.objectiveValue)), cold \(String(describing: cold.objectiveValue))")
            if !warm.warnings.contains(where: { $0.contains("was ignored") }) { taken += 1 }
            iterationsFromIt += warm.iterations
            iterationsCold += cold.iterations
        }
        print("MPR-02.5 theExpandedRootBasisIsAStartForAnEngine: taken on \(taken) of \(Self.familyCount); simplex iterations on the model's relaxation from it \(iterationsFromIt), cold \(iterationsCold)")
    }

    /// A search stopped before its root LP has no root point and no basis of the model's
    /// shape under either mode; with `.reduce` the warning is there all the same, because
    /// the analysis is the engine's of the reduced problem.
    @Test func aRootStoppedBeforeItEndedIsLeftAsItIs() async throws {
        let lp = ReducedSearchModels.small(1 + 3)
        var stopped = SolveContext()
        stopped.timeLimit = 0
        let analysis = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp, context: stopped)
        #expect(analysis.status == .noSolution(stoppedBy: .timeLimit), "the search ends \(analysis.status)")
        #expect(analysis.root.primal == nil && analysis.root.dual == nil, "the root has a point or duals")
        #expect(analysis.warnings.filter { $0 == Self.presolvedRootWarning }.count == 1, "warnings: \(analysis.warnings)")
    }
}

// MARK: - MPR-02.6: the outcomes of the presolve

extension ReducedSearchModels {
    /// Two integer columns in [0, 2] whose sum has to be 5: the presolve ends `.infeasible`.
    static func presolveInfeasible() -> CompiledLP {
        denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xu: [2, 2], integer: [0, 1])
    }

    /// Column 0 is in no row, has the cost −1 of a minimization and no upper bound: the
    /// presolve removes it and records it as improving forever (`unboundedColumn == 0`).
    /// What it leaves, y + z ≥ 1, has the optimum 1. `integer` are the integer columns.
    static func unboundedEmptyColumn(cost: Double = -1, integer: [Int] = [0, 1]) -> CompiledLP {
        denseMIP(c: [cost, 1, 1], rows: [[0, 1, 1]], rl: [1], ru: [inf], xu: [inf, 3, 3], integer: integer)
    }

    /// Column 0 has the cost −1, no upper bound, and stands in a row that raising it cannot
    /// violate: the presolve records it and keeps it in the reduced problem.
    static func unboundedKeptColumn() -> CompiledLP {
        denseMIP(c: [-1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [inf, 3], integer: [0, 1])
    }

    /// The empty column that improves forever beside three free columns whose rows
    /// a − b ≥ 1, b − c ≥ 1, c − a ≥ 1 have no point: the presolve records the column and
    /// does not see the infeasibility; the root LP of the reduced problem does.
    static func unboundedColumnWithoutAPoint() -> CompiledLP {
        denseMIP(
            c: [-1, 0, 0, 0], rows: [[0, 1, -1, 0], [0, 0, 1, -1], [0, -1, 0, 1]], rl: [1, 1, 1], ru: [inf, inf, inf],
            xl: [0, -inf, -inf, -inf], xu: [inf, inf, inf, inf], integer: [0])
    }

    /// Column 0 is fixed at 2 with the cost 5, column 1 has to be at least 3 and costs 1,
    /// column 2 costs 1 and is in no row: the presolve solves the model (`.solved`), at
    /// (2, 3, 0) with the objective 13.
    static func presolveSolves() -> CompiledLP {
        denseMIP(
            c: [5, 1, 1], rows: [[0, 1, 0]], rl: [3], ru: [inf], xl: [2, 0, 0], xu: [2, 9, 4], integer: [0, 2])
    }
}

extension ReducedSearchTests {
    /// The warning of an unbounded column, by a part of its words.
    static func saysUnboundedColumn(_ warnings: [String]) -> Int {
        warnings.filter { $0.contains("improves the objective forever") }.count
    }

    /// The row, on three hand-built models: a presolve that ends `.infeasible` answers
    /// `.infeasible`; an unbounded column answers `.infeasibleOrUnbounded` with a warning;
    /// a presolve that ends `.solved` answers `.optimal` with the expanded point, which the
    /// model admits.
    @Test func presolveOutcomesBecomeStatuses() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)

        let infeasible = ReducedSearchModels.presolveInfeasible()
        var caught = false
        if case .infeasible = strategy.rootPresolve(infeasible, tolerances: tolerances).outcome { caught = true }
        #expect(caught, "the presolve does not end infeasible on the first model")
        let first = try await strategy.solve(infeasible)
        #expect(first.status == .infeasible, "the infeasible model: \(first.status)")
        #expect(first.primal == nil && first.objectiveValue == nil, "the infeasible model has a point")

        let unbounded = ReducedSearchModels.unboundedEmptyColumn()
        let record = strategy.rootPresolve(unbounded, tolerances: tolerances)
        #expect(record.unboundedColumn == 0 && !record.columnOrigin.contains(0), "the presolve records \(String(describing: record.unboundedColumn)) and keeps columns \(record.columnOrigin)")
        let second = try await strategy.solve(unbounded)
        #expect(second.status == .infeasibleOrUnbounded, "the model with an unbounded column: \(second.status), \(String(describing: second.objectiveValue)) at \(String(describing: second.primal))")
        #expect(second.primal == nil && second.objectiveValue == nil && second.incumbentHistory.isEmpty, "the model with an unbounded column has a point")
        #expect(Self.saysUnboundedColumn(second.warnings) == 1, "warnings: \(second.warnings)")

        let solved = ReducedSearchModels.presolveSolves()
        #expect(strategy.rootPresolve(solved, tolerances: tolerances).outcome == .solved, "the presolve does not solve the third model")
        let third = try await strategy.solve(solved)
        #expect(third.status == .optimal, "the solved model: \(third.status)")
        #expect(third.primal == [2, 3, 0] && third.objectiveValue == 13 && third.bound == 13, "the solved model: \(String(describing: third.objectiveValue)) at \(String(describing: third.primal)), bound \(String(describing: third.bound))")
        if let x = third.primal {
            #expect(IncumbentRule.admits(x, on: solved, feasibility: tolerances.primalFeasibility), "the model does not admit \(x)")
        }
        #expect(Self.saysUnboundedColumn(first.warnings) == 0 && Self.saysUnboundedColumn(third.warnings) == 0, "a warning of an unbounded column where there is none")
    }

    /// The unbounded column in its other shapes. A column the reduced problem keeps (a
    /// dominated one, rule P4) answers the same, with the same one warning. Where the rest
    /// of the model has no point and the root LP of the reduced problem shows it, the answer
    /// is `.infeasible`. A model without integer columns answers `.infeasibleOrUnbounded`
    /// too, as the row words it, where `.boundsOnly` answers `.unbounded`.
    @Test func anUnboundedColumnInItsOtherShapes() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)

        let kept = ReducedSearchModels.unboundedKeptColumn()
        let keptRecord = strategy.rootPresolve(kept, tolerances: tolerances)
        #expect(keptRecord.unboundedColumn == 0 && keptRecord.columnOrigin.contains(0), "the presolve records \(String(describing: keptRecord.unboundedColumn)) and keeps columns \(keptRecord.columnOrigin)")
        let first = try await strategy.solve(kept)
        #expect(first.status == .infeasibleOrUnbounded && first.primal == nil, "the kept column: \(first.status)")
        #expect(Self.saysUnboundedColumn(first.warnings) == 1, "warnings: \(first.warnings)")
        #expect(!first.warnings.contains("the LP relaxation is unbounded"), "the same thing is said twice: \(first.warnings)")

        let empty = ReducedSearchModels.unboundedColumnWithoutAPoint()
        #expect(strategy.rootPresolve(empty, tolerances: tolerances).unboundedColumn == 0, "the presolve records no column on the model without a point")
        let second = try await strategy.solve(empty)
        #expect(second.status == .infeasible, "the model without a point: \(second.status)")
        let plain = try await BranchAndBound(deterministic: true).solve(empty)
        #expect(plain.status == .infeasible, "the model without a point, .boundsOnly: \(plain.status)")

        let linear = ReducedSearchModels.unboundedEmptyColumn(integer: [])
        let third = try await strategy.solve(linear)
        #expect(third.status == .infeasibleOrUnbounded && third.primal == nil, "the linear program: \(third.status) at \(String(describing: third.primal))")
        #expect(Self.saysUnboundedColumn(third.warnings) == 1, "warnings: \(third.warnings)")
        let plainLinear = try await BranchAndBound(deterministic: true).solve(linear)
        #expect(plainLinear.status == .unbounded, "the linear program, .boundsOnly: \(plainLinear.status)")
    }

    /// The presolve's record of an unbounded column is checked before it is the answer
    /// (specification v0.2 §4.1, as revised on 2026-12-12): its ray has to pass
    /// `CompiledLP.rayCheck` on the model. A column whose cost is 1e-12 is recorded, and its
    /// ray does not pass (the fall is below the tolerance). The record then proves nothing:
    /// the search keeps the model's rows and columns, as `.boundsOnly` does, says so in a
    /// warning, and answers what `.boundsOnly` answers.
    @Test func aRecordWhoseRayDoesNotPassIsNotTheAnswer() async throws {
        let tolerances = Simplex(.primal).searchTolerances
        let lp = ReducedSearchModels.unboundedEmptyColumn(cost: -1e-12)
        let strategy = BranchAndBound(presolve: .reduce, deterministic: true)
        let record = strategy.rootPresolve(lp, tolerances: tolerances)
        #expect(record.unboundedColumn == 0, "the presolve records \(String(describing: record.unboundedColumn))")
        #expect(!Simplex.presolveRayHolds(record, on: lp, tolerance: tolerances.dualFeasibility), "the ray of the record passes the check")
        let analysis = try await strategy.solve(lp)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(analysis.status == plain.status && analysis.objectiveValue == plain.objectiveValue && analysis.primal == plain.primal, ".reduce: \(analysis.status), \(String(describing: analysis.objectiveValue)); .boundsOnly: \(plain.status), \(String(describing: plain.objectiveValue))")
        #expect(analysis.nodesProcessed == plain.nodesProcessed && analysis.lpIterations == plain.lpIterations, ".reduce: \(analysis.nodesProcessed) nodes; .boundsOnly: \(plain.nodesProcessed)")
        #expect(analysis.warnings.filter { $0.contains("does not pass the check") }.count == 1, "warnings: \(analysis.warnings)")
        #expect(!analysis.warnings.contains(Self.presolvedRootWarning) && analysis.root.dual != nil, "the root is said to be the presolved relaxation's: \(analysis.warnings)")
        #expect(Self.saysUnboundedColumn(analysis.warnings) == 0, "warnings: \(analysis.warnings)")
    }
}

// MARK: - MPR-02.7: determinism

extension ReducedSearchTests {
    /// The row: 20 runs with `deterministic: true` and `presolve: .reduce` give an identical
    /// `primal` (bit for bit), `nodesProcessed` and `lpIterations`. On six models (the four
    /// of `before` and two of the decimal-cost family), each run a search of its own; the
    /// status, the objective, the bound, the incumbent history (objective, node, source) and
    /// the warnings are compared as well.
    @Test func reducedSearchIsDeterministic() async throws {
        var models = Self.before.map { (name: $0.name, lp: $0.lp) }
        models.append((name: "fixedColumnOfCostFive(7)", lp: ReducedSearchModels.fixedColumnOfCostFive(7)))
        models.append((name: "fixedColumnOfCostFive(9)", lp: ReducedSearchModels.fixedColumnOfCostFive(9)))
        func history(_ events: [IncumbentEvent]) -> [String] {
            events.map { "\($0.objective.bitPattern)@\($0.node):\($0.source)" }
        }
        var shape: [String] = []
        for model in models {
            let first = try await BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true).solve(model.lp)
            #expect(first.status == .optimal && first.primal?.count == model.lp.n, "\(model.name): \(first.status)")
            shape.append("\(model.name): \(first.nodesProcessed) nodes, \(first.lpIterations) iterations")
            for run in 2...20 {
                let again = try await BranchAndBound(presolve: .reduce, gap: Self.gap, deterministic: true).solve(model.lp)
                #expect(
                    ReducedSearchModels.bits(again.primal) == ReducedSearchModels.bits(first.primal),
                    "\(model.name), run \(run): the point differs: \(String(describing: again.primal)) and \(String(describing: first.primal))")
                #expect(
                    again.nodesProcessed == first.nodesProcessed && again.lpIterations == first.lpIterations,
                    "\(model.name), run \(run): \(again.nodesProcessed) nodes and \(again.lpIterations) iterations; the first run \(first.nodesProcessed) and \(first.lpIterations)")
                #expect(
                    again.status == first.status && again.objectiveValue == first.objectiveValue && again.bound == first.bound,
                    "\(model.name), run \(run): \(again.status), \(String(describing: again.objectiveValue)), bound \(String(describing: again.bound))")
                #expect(history(again.incumbentHistory) == history(first.incumbentHistory), "\(model.name), run \(run): the incumbent history differs")
                #expect(again.warnings == first.warnings, "\(model.name), run \(run): warnings \(again.warnings) and \(first.warnings)")
            }
        }
        print("MPR-02.7 reducedSearchIsDeterministic: 20 runs each; \(shape.joined(separator: "; "))")
    }
}
