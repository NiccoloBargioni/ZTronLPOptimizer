import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The code review of step TRE-02.7 (specification v0.2 §8.8 step 2, §8.9: the rows of the
/// dual-proof pool are propagated at every node before the rows of the matrix), 2026-12-22.
/// The models, the oracles and the stepped search the two suites share.
enum ReviewTRE02Step7 {
    static let inf = Double.infinity
    typealias Row = (entries: [(Int, Double)], lower: Double, upper: Double)

    static let alone = SearchOptions(dualProofs: true)
    static let both = SearchOptions(nodePropagation: true, dualProofs: true)

    // MARK: Models

    /// Ten binaries, 16 rows x_i + x_j ≤ 1 and three rows Σ x ≥ 2 over five columns each, no
    /// planted point: some models are infeasible, and then mostly by an LP that has a point.
    /// Whole costs of both signs. 1,024 points in the box.
    static func covers(_ seed: Int) -> CompiledLP {
        let n = 10
        var rng = SeededGenerator(seed: UInt64(61_000 + seed))
        var rows: [Row] = []
        var pairs = Set<[Int]>()
        while pairs.count < 16 {
            let (i, j) = (rng.integer(in: 0...(n - 1)), rng.integer(in: 0...(n - 1)))
            guard i < j, pairs.insert([i, j]).inserted else { continue }
            rows.append(([(i, 1), (j, 1)], -inf, 1))
        }
        for _ in 0..<3 {
            var members = Set<Int>()
            while members.count < 5 { members.insert(rng.integer(in: 0...(n - 1))) }
            rows.append((members.sorted().map { ($0, 1) }, 2, inf))
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -5...5)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    /// Five binaries b over a cycle of three whole z in [0, 7], z_i − z_(i+1) − a_i·b ≥ −c_i:
    /// the three rows add up to a knapsack that no row says alone. A row Σ b ≥ 1 to 3 makes
    /// some models infeasible. 32·512 = 16,384 points in the box.
    static func cycles(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(62_000 + seed))
        let k = 5
        var rows: [Row] = []
        for i in 0..<3 {
            var entries: [(Int, Double)] = [(k + i, 1), (k + (i + 1) % 3, -1)]
            for j in 0..<k where rng.chance(0.6) { entries.append((j, -Double(rng.integer(in: 1...3)))) }
            rows.append((entries, -Double(rng.integer(in: 1...3)), inf))
        }
        rows.append(((0..<k).map { ($0, 1) }, Double(rng.integer(in: 1...3)), inf))
        let c = (0..<k).map { _ in -Double(rng.integer(in: 1...9)) } + (0..<3).map { _ in Double(rng.integer(in: 0...1)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: k + 3), xu: [Double](repeating: 1, count: k) + [7, 7, 7],
            integers: (0..<(k + 3)).map { Int32($0) }, rows: rows)
    }

    /// Seven binaries over a cycle of three whole z in [0, 3], whose rows add up to a knapsack
    /// Σ a·b ≤ c that no row says alone, and a row Σ v·b ≥ V. V is the best value a set within
    /// the knapsack has, for an odd `seed`, and one more for an even one: the model is then
    /// infeasible, mostly with a root LP that has a point. 8,192 points in the box.
    static func knapsacks(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(64_000 + seed))
        let k = 7
        var rows: [Row] = []
        var weight = [Int](repeating: 0, count: k)
        var capacity = 0
        for i in 0..<3 {
            var entries: [(Int, Double)] = [(k + i, 1), (k + (i + 1) % 3, -1)]
            for j in 0..<k where rng.chance(0.6) {
                let a = rng.integer(in: 1...4)
                weight[j] += a
                entries.append((j, -Double(a)))
            }
            let c = rng.integer(in: 3...6)
            capacity += c
            rows.append((entries, -Double(c), inf))
        }
        let value = (0..<k).map { _ in rng.integer(in: 3...9) }
        var best = 0
        for mask in 0..<(1 << k) {
            let held = (0..<k).filter { mask >> $0 & 1 == 1 }
            if held.reduce(0, { $0 + weight[$1] }) <= capacity { best = max(best, held.reduce(0) { $0 + value[$1] }) }
        }
        rows.append(((0..<k).map { ($0, Double(value[$0])) }, Double(best + (seed % 2 == 0 ? 1 : 0)), inf))
        let c = (0..<k).map { _ in Double(rng.integer(in: -5...5)) } + [0, 0, 1]
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: k + 3), xu: [Double](repeating: 1, count: k) + [3, 3, 3],
            integers: (0..<(k + 3)).map { Int32($0) }, rows: rows)
    }

    /// Mixed: 4 whole columns in [0, 3] and 4 continuous ones in [0, 10], six rows with
    /// two-decimal coefficients around a planted point, two of them equations.
    static func planted(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(41_000 + seed))
        let (ni, nc, n) = (4, 4, 8)
        let x = (0..<ni).map { _ in Double(rng.integer(in: 0...3)) } + (0..<nc).map { _ in Double(rng.integer(in: 0...100)) / 10 }
        var rows: [Row] = []
        for i in 0..<6 {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(0.55) {
                let drawn = rng.integer(in: -400...500)
                let a = Double(drawn == 0 ? 7 : drawn) / 100
                entries.append((j, a))
                activity += a * x[j]
            }
            if entries.count < 2 {
                entries = [(0, 1), (i % 4 + 4, 1)]
                activity = x[0] + x[i % 4 + 4]
            }
            let slack = Double(rng.integer(in: 0...100)) / 100
            switch i {
            case 0, 1: rows.append((entries, activity, activity))
            case 2, 3: rows.append((entries, activity - slack, inf))
            default: rows.append((entries, -inf, activity + slack))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -50...50)) / 10 }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [3, 3, 3, 3, 10, 10, 10, 10], integers: [0, 1, 2, 3], rows: rows)
    }

    /// Mixed: 6 binaries over a cycle of three continuous z in [0, 100], the coefficients of
    /// the binaries of size 1, 0.1, 0.01 or 0.001, and the row Σ b ≥ 1.
    static func mixedCycles(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(51_000 + seed))
        let k = 6
        let s = [1, 0.1, 0.01, 0.001][seed % 4]
        var rows: [Row] = []
        for i in 0..<3 {
            var entries: [(Int, Double)] = [(k + i, 1), (k + (i + 1) % 3, -1)]
            for j in 0..<k where rng.chance(0.5) { entries.append((j, -s * Double(rng.integer(in: 10...40)) / 10)) }
            rows.append((entries, -s * Double(rng.integer(in: 10...40)) / 10, inf))
        }
        rows.append(((0..<k).map { ($0, 1) }, 1, inf))
        let c = (0..<k).map { _ in -Double(rng.integer(in: 1...50)) / 10 } + (0..<3).map { _ in Double(rng.integer(in: 0...10)) / 10 }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: k + 3), xu: [Double](repeating: 1, count: k) + [100, 100, 100],
            integers: (0..<k).map { Int32($0) }, rows: rows)
    }

    // MARK: Oracles

    /// The optimum of a mixed model: every assignment of its integer columns, a whole LP
    /// solve for each. `+∞` when none has a point. No search, no option of it.
    static func reference(_ lp: CompiledLP) async throws -> Double {
        let ints = lp.integerColumns.map { Int($0) }
        var best = inf
        var value = ints.map { lp.xl[$0] }
        while true {
            let fixed = lp.applying(zip(ints, value).map { BoundChange(column: Int32($0), lower: $1, upper: $1) })
            let answer = try await Simplex(.dual).solve(fixed, context: SolveContext())
            if answer.status == .optimal, let x = answer.primal { best = min(best, lp.internalObjective(at: x)) }
            var k = 0
            while k < ints.count {
                value[k] += 1
                if value[k] <= lp.xu[ints[k]] { break }
                value[k] = lp.xl[ints[k]]
                k += 1
            }
            if k == ints.count { return best }
        }
    }

    /// The search the tests of the group run (most-fractional branching, no heuristics), as
    /// `BranchAndBound` answers it: strong branching drops an infeasible child before it is a
    /// node, and then there is no ray and no pooled row.
    static func solve(
        _ lp: CompiledLP, _ options: SearchOptions, engine: Simplex = Simplex(.dual), deterministic: Bool = true,
        threads: Int? = nil, gap: Gap = Gap()
    ) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = threads
        return try await BranchAndBound(
            engine: engine, branching: .mostFractional, heuristics: .none, search: options, gap: gap,
            deterministic: deterministic
        ).solve(lp, context: context)
    }

    // MARK: A search with a second opinion

    struct Tally {
        var nodes = 0
        var closed = 0
        var tightenedByPool = 0
        var differences: [String] = []
        var rows = 0
    }

    static func bits(_ changes: [BoundChange]) -> [[UInt64]] {
        changes.map { [UInt64($0.column), $0.lower.bitPattern, $0.upper.bitPattern] }
    }

    /// Searches `lp` with one worker and, at every node, compares what the node was given and
    /// what it left behind with a recomputation that never undoes anything: a propagator
    /// (`base`) is taken through the base level alone (the tree's global bounds, and with
    /// `nodePropagation` the rows from them), and each node works on a **copy** of it: the
    /// node's own bounds (the branchings and tightenings recorded for its path when its
    /// parent made it, and the reduced-cost fixings under the cutoff), the pool's rows, the
    /// rows of the matrix. Compared, to the bit: whether the node is closed, the bounds its LP
    /// was asked for, the bounds its children carry, and the worker's propagator afterwards
    /// (bounds, activities, queue, trail) with `base`.
    static func compared(_ lp: CompiledLP, _ options: SearchOptions, prefilled: [DualProofRow] = []) async throws -> Tally {
        typealias Engine = DualProofTests.RayEngine
        var tally = Tally()
        let engine = Engine(reported: { $0 })
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
        guard case .optimal(let objective, let x, let d) = rig.root.outcome else { return tally }
        for row in prefilled { await rig.tree.addProof(row, node: 0) }
        let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
        let root = NodePropagationTests.node([], id: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let first = try await rig.search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
        var recorded: [Int: [BoundChange]] = [:]
        var nextID = 1
        func record(_ children: [NodeDraft<Basis>]) {
            for child in children {
                recorded[nextID] = child.changes
                nextID += 1
            }
        }
        record(first.children)
        var next = await rig.tree.begin(root: root, children: first.children, iterations: 0, pruned: first.pruned)

        var base = LinearPropagator(lp, tolerances: engine.searchTolerances)
        var baseVersion = -1
        let limit = BranchAndBoundConstants.nodePropagationWorkFactor * lp.nnz
        while true {
            let node: Node<Basis>
            if let diving = next { node = diving } else if let taken = await rig.tree.next() { node = taken } else { break }
            func differ(_ what: String) { tally.differences.append("node \(node.id): \(what)") }
            tally.nodes += 1
            if bits(node.changes) != bits(recorded[node.id] ?? []) { differ("its bounds are not those its parent gave it") }

            // The second opinion, before the node is processed.
            let cut = rig.search.currentCutoff()
            var expected = node.changes
            var expectedLP: [BoundChange]? = nil
            let looked = node.bound < cut
            if looked {
                if cut < .infinity, let parent = node.parentState {
                    rig.search.applyReducedCostFixing(parent, into: &expected, cutoff: cut, skipping: node.branch?.column)
                }
                let pool = await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool()
                var closed = false
                var tightened: (integer: [BoundChange], continuous: [BoundChange]) = ([], [])
                if options.nodePropagation || !pool.rows.isEmpty {
                    if let global = await rig.tree.globalBounds(ifNewerThan: baseVersion) {
                        for j in 0..<lp.n { base.setBounds(column: j, lower: global.lower[j], upper: global.upper[j]) }
                        baseVersion = global.version
                    }
                    if options.nodePropagation, case .infeasible = base.propagate(workLimit: limit) { closed = true }
                    var own = base
                    let height = own.trail.count
                    for change in expected { own.setBounds(column: Int(change.column), lower: change.lower, upper: change.upper) }
                    if case .infeasible = own.propagate(workLimit: -1) { closed = true }
                    let work = own.work
                    let before = own.trail.count
                    if !closed {
                        for row in pool.rows where !row.usesCutoff && own.work - work <= limit {
                            if !own.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant) {
                                closed = true
                                break
                            }
                        }
                    }
                    if !closed && own.trail.count > before { tally.tightenedByPool += 1 }
                    if !closed && options.nodePropagation {
                        if case .infeasible = own.propagate(workLimit: limit) { closed = true }
                        var seen = Set<Int32>()
                        for entry in own.trail[height...] where seen.insert(entry.column).inserted {
                            let j = Int(entry.column)
                            let held = rig.search.bounds(of: j, in: expected)
                            guard own.lower[j] <= own.upper[j], own.lower[j] > held.lower || own.upper[j] < held.upper
                            else { continue }
                            let change = BoundChange(column: entry.column, lower: own.lower[j], upper: own.upper[j])
                            if rig.search.isInteger[j] { tightened.integer.append(change) } else { tightened.continuous.append(change) }
                        }
                    }
                }
                if !closed {
                    for change in tightened.integer { rig.search.merge(change, into: &expected) }
                    var given = expected
                    for change in tightened.continuous { rig.search.merge(change, into: &given) }
                    expectedLP = given
                }
            }

            let asked = await engine.log.calls.count
            let expansion: Expansion<Basis>
            do {
                expansion = try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            } catch {
                // The open finding of group TRE-01 on mixed models: the search ends here.
                await rig.tree.abandon(node, closing: .numericalFailure("\(error)"))
                break
            }
            let calls = await engine.log.calls
            if expansion.closedByPropagation { tally.closed += 1 }
            if looked {
                if expansion.closedByPropagation != (expectedLP == nil) { differ("closed: \(expansion.closedByPropagation)") }
                if calls.count != asked + (expectedLP == nil ? 0 : 1) { differ("\(calls.count - asked) LPs") }
                if let expectedLP, let last = calls.last, bits(last) != bits(expectedLP) { differ("its LP: \(last), not \(expectedLP)") }
            }
            for child in expansion.children {
                guard let column = child.branch?.column else { continue }
                let without = child.changes.filter { $0.column != column }
                if bits(without) != bits(expected.filter { $0.column != column }) { differ("a child's bounds: \(child.changes)") }
                let own = rig.search.bounds(of: Int(column), in: expected)
                let given = rig.search.bounds(of: Int(column), in: child.changes)
                let up = child.branch?.up == true
                if up ? given.upper != own.upper : given.lower != own.lower { differ("the branched column: \(given) from \(own)") }
            }
            if let held = scratch.propagator {
                if held.lower.map(\.bitPattern) != base.lower.map(\.bitPattern) { differ("a lower bound stayed") }
                if held.upper.map(\.bitPattern) != base.upper.map(\.bitPattern) { differ("an upper bound stayed") }
                if held.activity != base.activity { differ("the activities") }
                if held.queue.rows != base.queue.rows { differ("the queue") }
                if held.trail.count != base.trail.count { differ("the trail") }
            }
            record(expansion.children)
            next = await rig.tree.finish(
                node, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned,
                closedByPropagation: expansion.closedByPropagation)
        }
        tally.rows = await rig.tree.summary().proofsAdded
        return tally
    }

    static func row(_ entries: [(Int, Double)], atLeast constant: Double, usesCutoff: Bool = false) -> DualProofRow {
        DualProofRow(
            columns: entries.map { Int32($0.0) }, coefficients: entries.map(\.1), constant: constant,
            usesCutoff: usesCutoff, lastActive: 0)
    }

    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}

extension ReviewTRE02Step7 {
    /// A model at the edge of the tolerance: 5 binaries over a cycle of three continuous z,
    /// the coefficients `s` times whole numbers, and one constant `short` too small, so that
    /// a set of binaries that fills the three rows exactly misses one of them by `short`
    /// (1e-10 to 1e-6). `admitted` is the value of the best set when the shortage is read as
    /// zero (the best the incumbent rule can admit while `short` is at most 1e-7), `exact` the
    /// best without any violation; both by enumeration of the 32 sets, in whole numbers.
    static func almost(_ seed: Int) -> (lp: CompiledLP, short: Double, admitted: Double, exact: Double) {
        var rng = SeededGenerator(seed: UInt64(71_000 + seed))
        let k = 5
        let s = pow(10, rng.uniform(in: -3.5...(-1)))
        let short = s * pow(10, rng.uniform(in: -6.3...(-4.5)))
        var rows: [Row] = []
        var total = [Int](repeating: 0, count: k)
        var constant = 0
        for i in 0..<3 {
            var entries: [(Int, Double)] = [(k + i, 1), (k + (i + 1) % 3, -1)]
            for j in 0..<k where rng.chance(0.5) {
                let a = rng.integer(in: 1...4)
                total[j] += a
                entries.append((j, -s * Double(a)))
            }
            let c = rng.integer(in: 1...4)
            constant += c
            rows.append((entries, -s * Double(c) + (i == 2 ? short : 0), inf))
        }
        let cost = (0..<k).map { _ in Double(rng.integer(in: 10...99)) / 10 }
        var admitted = 0.0
        var exact = 0.0
        for mask in 0..<(1 << k) {
            var (weight, value) = (0, 0.0)
            for j in 0..<k where mask >> j & 1 == 1 {
                weight += total[j]
                value += cost[j]
            }
            if weight <= constant { admitted = max(admitted, value) }
            if weight < constant { exact = max(exact, value) }
        }
        let lp = NodePropagationTests.problem(
            c: cost.map { -$0 } + [0, 0, 0], xl: [Double](repeating: 0, count: k + 3),
            xu: [Double](repeating: 1, count: k) + [100, 100, 100], integers: (0..<k).map { Int32($0) }, rows: rows)
        return (lp, short, -admitted, -exact)
    }

    /// 3a + 3b + 2c ≤ 5 in thousandths over a cycle of three continuous z, one constant 3e-9
    /// too small: three binaries, three rows.
    static func threeBinaries() -> CompiledLP {
        let s = 1e-3
        return NodePropagationTests.problem(
            c: [-5, -4.9, -2, 0, 0, 0], xl: [0, 0, 0, 0, 0, 0], xu: [1, 1, 1, 1000, 1000, 1000], integers: [0, 1, 2],
            rows: [
                ([(3, 1), (4, -1), (0, -3 * s)], -2 * s, inf), ([(4, 1), (5, -1), (1, -3 * s)], -2 * s, inf),
                ([(5, 1), (3, -1), (2, -2 * s)], -(s - 3e-9), inf),
            ])
    }
}

/// What the review found. Every test fails on the tree as the step left it.
@Suite struct ReviewTRE02Step7FindingTests {
    typealias R = ReviewTRE02Step7

    /// **The author's finding 1 in a whole search.** With everything at its default but
    /// `dualProofs`, the search returns `.optimal` with −23.6 where the same search without the
    /// option returns `.optimal` with −24.7, at a point `IncumbentRule` admits (it misses one
    /// row by 1.6e-8). A node LP gives a ray, the sum of three rows; the point misses the sum
    /// by 1.6e-8 too, but the sum's coefficients are of size 0.05, so `tightenExtra` allows it
    /// 1e-7 of that, 5e-9, and the node that holds the point is closed before its LP.
    /// −23.6 is the exact optimum: what is lost is a point feasible within the tolerance only.
    /// What should hold: the option does not make the answer worse.
    @Test func aSearchWithDualProofsKeepsTheOptimumItFindsWithout() async throws {
        for seed in [549, 1000] {
            let model = R.almost(seed)
            let off = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(model.lp, context: SolveContext())
            let on = try await BranchAndBound(engine: Simplex(.dual), search: R.alone, deterministic: true)
                .solve(model.lp, context: SolveContext())
            let found = off.objectiveValue ?? .nan
            #expect(off.status == .optimal && abs(found - model.admitted) <= 1e-6, "the premise: \(off.status) \(found)")
            #expect(IncumbentRule.admits(off.primal ?? [], on: model.lp, feasibility: 1e-7), "the premise: admitted")
            #expect(
                on.status == .optimal && (on.objectiveValue ?? R.inf) <= found + 1e-6,
                "model \(seed), short by \(model.short): \(on.status) \(on.objectiveValue ?? .nan) against \(found); exact \(model.exact)")
        }
    }

    /// **The open finding F1 of group TRE-01, met by one more model.** `mixedCycles(24)` ends
    /// `.optimal` with `nodePropagation` and in a numerical failure with `dualProofs` beside
    /// it (primal node engine): bounds of continuous columns a pooled row implies go to the
    /// node's LP and stand 1e-7 outside the rows, as those of the matrix rows do.
    /// What should hold: a model the search answers is answered with the pool too.
    @Test func aModelNodePropagationSolvesIsSolvedWithDualProofsBesideIt() async throws {
        let lp = R.mixedCycles(24)
        let gap = Gap(relative: 1e-9, absolute: 1e-9)
        let without = try await R.solve(lp, SearchOptions(nodePropagation: true), engine: Simplex(.primal), gap: gap)
        #expect(without.status == .optimal, "the premise")
        let with = try await R.solve(lp, R.both, engine: Simplex(.primal), gap: gap)
        #expect(with.status == .optimal, "\(with.status)")
    }

    /// The comment of `propagateNode` rests the pool pass on `R2b_valid_row_closes`,
    /// `R5_tighten`, `R2c` and `R6c` of `verification/lean/DualProofs.lean`. That file has no
    /// `R2b…`, no `R2c…` and no `R5_tighten`, and its two `R6c…` are about cutoff rows. The
    /// statements are there under other names: `R5a_closes` with `R3_valid`, `R5b_lower`,
    /// `R5b_upper`, `R5b_integer`, and `R4e_close` for what a closed node hands over.
    @Test func theTheoremsNamedForThePoolPassExist() throws {
        let text = try R.source("Sources/ZTronLPBranchAndBound/TreeSearch.swift")
        for name in ["R2b_valid_row_closes", "`R5_tighten`", "`R2c`"] {
            #expect(!text.contains(name), "\(name) is no theorem of DualProofs.lean")
        }
    }

    /// Two comments of the group's files say that without `nodePropagation` no node is closed
    /// before its LP and no propagator is made. Since this step `dualProofs` alone does both
    /// (`DualProofTests.aPooledRowClosesTheSiblingSubtree`). The public
    /// `BranchAndBoundAnalysis.nodesClosedByPropagation` says the same.
    @Test func theCommentsSayThatDualProofsCloseNodesToo() throws {
        let tree = try R.source("Sources/ZTronLPBranchAndBound/SearchTree.swift")
        #expect(!tree.contains("before any LP (row TRE-01.5); they are counted in `nodesProcessed` too. 0 in a search\n    /// without `SearchOptions.nodePropagation`."))
        let search = try R.source("Sources/ZTronLPBranchAndBound/TreeSearch.swift")
        #expect(!search.contains("node the worker takes with `SearchOptions.nodePropagation`; `nil` before, and in a\n    /// search without the option."))
        let strategy = try R.source("Sources/ZTronLPBranchAndBound/BranchAndBound.swift")
        #expect(!strategy.contains("(`SearchOptions.nodePropagation`; specification v0.2 §8.8). 0\n    /// without the option."))
    }

    /// **`lastActive` is the node's id, and ids are given when a node is made, not when it is
    /// processed** (as the row words it). In a depth-first search the root's second child is
    /// node 2 and may be processed last: a row that closes it then is marked 2, or keeps a
    /// smaller mark than rows that have been idle since, and is the first to leave a full pool
    /// (and, with row TRE-03.5, idle for its 500 nodes at once). Costs LPs, no validity.
    /// What should hold: the row of use at the node processed last is not the one that leaves.
    @Test func theRowOfUseAtTheLastNodeIsNotTheFirstToLeave() {
        var pool = DualProofPool(capacity: 2)
        pool.add(R.row([(0, 1), (1, 2)], atLeast: 1), node: 700)
        pool.add(R.row([(0, 1), (1, 3)], atLeast: 1), node: 1)
        // Processed in this order: node 700, node 900 (both rows idle), then node 2.
        pool.markActive(ids: [2], node: 2)
        pool.add(R.row([(0, 1), (1, 4)], atLeast: 1), node: 901)
        #expect(pool.rows.contains { $0.coefficients == [1, 3] }, "\(pool.rows.map(\.coefficients))")
    }

    /// **Not of this step, and with every option off:** a search on three binaries and three
    /// rows does not end (stopped here at 2,000 nodes; the same without a limit ran for eleven
    /// minutes). With `dualProofs` it ends, because a pooled row closes the node that repeats.
    /// What should hold: a search on three binaries ends within 2³ leaves and their parents.
    @Test func aSearchOnThreeBinariesEnds() async throws {
        let answer = try await BranchAndBound(
            engine: Simplex(.dual), branching: .mostFractional, heuristics: .none, nodeLimit: 2_000, deterministic: true
        ).solve(R.threeBinaries(), context: SolveContext())
        #expect(answer.nodesProcessed <= 15, "\(answer.status), \(answer.nodesProcessed) nodes")
    }
}

/// What the review checked and found right. Every test passes on the tree.
@Suite struct ReviewTRE02Step7ConfirmationTests {
    typealias R = ReviewTRE02Step7

    /// Whether to run the numbers of the report (300 mixed models) or a part of them.
    static let full = ProcessInfo.processInfo.environment["TRE02S7_FULL"] != nil

    /// **No bound of one node is there at another.** 100 models (25 of each family, pure and
    /// mixed), both settings: at every node the box the node is given, the bounds its LP is
    /// asked for, the bounds its children carry, whether it is closed, and what the worker's
    /// propagator holds afterwards equal, to the bit, a recomputation on copies that never
    /// undoes anything (`compared`).
    @Test func everyNodesBoxIsItsPathAndTheGlobalBounds() async throws {
        for options in [R.alone, R.both] {
            var sum = R.Tally()
            for seed in 1...25 {
                for lp in [R.covers(seed), R.cycles(seed), R.planted(seed), R.mixedCycles(seed)] {
                    guard let tally = try? await R.compared(lp, options) else { continue }
                    #expect(tally.differences.isEmpty, "seed \(seed), n \(lp.n): \(tally.differences.prefix(3))")
                    sum.nodes += tally.nodes
                    sum.closed += tally.closed
                    sum.tightenedByPool += tally.tightenedByPool
                    sum.rows += tally.rows
                }
            }
            print("TRE02S7|box, nodePropagation \(options.nodePropagation): \(sum.nodes) nodes, \(sum.closed) closed, \(sum.tightenedByPool) with a bound set by the pool, \(sum.rows) rows")
            #expect(sum.nodes > 300 && sum.closed > 20 && sum.tightenedByPool > 10 && sum.rows > 10)
        }
    }

    /// **The status and the value, against enumeration.** 200 small integer models, some
    /// infeasible, both settings: `.infeasible` exactly when the enumeration has no point,
    /// else `.optimal` at its optimum. With `dualProofs` alone pooled rows close nodes on
    /// both kinds, and fewer node LPs are solved than without.
    @Test func theAnswerIsTheEnumerationsOnSmallIntegerModels() async throws {
        var infeasible = 0
        var closed = (feasible: 0, infeasible: 0, both: 0)
        var lps = (off: 0, on: 0)
        for seed in 1...100 {
            for lp in [R.knapsacks(seed), R.cycles(seed)] {
                let points = try #require(IntegerEnumeration.feasiblePoints(of: lp))
                let optimum = points.map { lp.objective(at: $0) }.min()
                if optimum == nil { infeasible += 1 }
                let off = try await R.solve(lp, .none)
                lps.off += off.nodesProcessed
                for options in [R.alone, R.both] {
                    let answer = try await R.solve(lp, options)
                    if let optimum {
                        #expect(answer.status == .optimal, "seed \(seed), n \(lp.n): \(answer.status)")
                        #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6, "seed \(seed), n \(lp.n): \(answer.objectiveValue ?? .nan), not \(optimum)")
                        #expect((answer.bound ?? -R.inf) <= optimum + 1e-6, "seed \(seed): the bound \(answer.bound ?? .nan)")
                    } else {
                        #expect(answer.status == .infeasible, "seed \(seed), n \(lp.n): \(answer.status)")
                    }
                    if options.nodePropagation {
                        closed.both += answer.nodesClosedByPropagation
                    } else {
                        lps.on += answer.nodesProcessed - answer.nodesClosedByPropagation
                        if optimum == nil { closed.infeasible += answer.nodesClosedByPropagation } else { closed.feasible += answer.nodesClosedByPropagation }
                    }
                }
            }
        }
        print("TRE02S7|status: 200 models, \(infeasible) infeasible; closed by the pool \(closed.feasible) on feasible, \(closed.infeasible) on infeasible models; both options \(closed.both); node LPs \(lps.off) off, \(lps.on) with dualProofs")
        #expect(infeasible >= 20 && closed.feasible > 20 && closed.infeasible > 20 && lps.on < lps.off)
    }

    /// **What a node a pooled row closes hands over.** After an incumbent has fixed columns of
    /// the global bounds below its cutoff, the node hands over that cutoff and not `+∞`: the
    /// box is valid only below it. With `dualProofs` alone nothing is fixed, and `+∞` is right.
    /// That the pooled row closed the node, and not the row of the matrix, is its mark.
    @Test func aNodeClosedByAPooledRowHandsOverTheCutoffOfItsBox() async throws {
        for options in [R.both, R.alone] {
            let lp = NodePropagationTests.knapsack()
            let rig = try await NodePropagationTests.rig(lp, options: options, objectiveStep: 1)
            await rig.search.offer(objective: -31, x: NodePropagationTests.knapsackOptimum, node: 0, source: "lp")
            // Of the knapsack's own row, the five large items: valid as the others are ≥ 0.
            #expect(await rig.tree.addProof(R.row((0..<5).map { ($0, -3) }, atLeast: -10), node: 1))
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let changes = (0..<4).map { BoundChange(column: Int32($0), lower: 1, upper: 1) }
            let expansion = try await rig.search.process(
                NodePropagationTests.node(changes, id: 8), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.closedByPropagation && worker.hotStarts + worker.coldStarts == 0)
            #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.first?.lastActive == 8, "the pooled row closed it")
            let cutoff = await rig.tree.globalCutoff
            #expect(expansion.pruned == cutoff && cutoff.isFinite == options.nodePropagation, "\(expansion.pruned), \(cutoff)")
        }
    }

    /// **A row that reads the cutoff is skipped** (rows TRE-03.1 to 03.4 will read it): one
    /// that no point satisfies, put in by hand, closes nothing, tightens nothing and is not
    /// marked; the same row without the mark `usesCutoff` closes the node.
    @Test func aRowThatReadsTheCutoffIsSkipped() async throws {
        for options in [R.alone, R.both] {
            for usesCutoff in [true, false] {
                let lp = DualProofTests.cycle()
                let rig = try await NodePropagationTests.rig(lp, options: options)
                #expect(await rig.tree.addProof(R.row([(0, 1)], atLeast: 5, usesCutoff: usesCutoff), node: 1))
                var scratch = WorkerScratch()
                let result = await rig.search.propagateNode([DualProofTests.fix(0, 0)], node: 6, scratch: &scratch)
                #expect((result == nil) == !usesCutoff)
                #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.first?.lastActive == (usesCutoff ? 1 : 6))
            }
        }
    }

    /// **The work limit of the pass is reached**: 10 times the 9 nonzeros of `cycle`. Rows of
    /// five terms that say nothing stand before x ≤ 0.5, which closes the node x = 1: behind 18
    /// of them it is looked at (90 is not above the limit), behind 19 it is not. The node then
    /// goes on as if the row were not there, at this node and at every later one: the pass
    /// starts at slot 0 each time.
    @Test func theWorkLimitEndsThePassOverThePool() async throws {
        for options in [R.alone, R.both] {
            for (before, reached) in [(0, true), (18, true), (19, false), (60, false)] {
                let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: options)
                for k in 0..<before {
                    #expect(await rig.tree.addProof(R.row([(0, 1), (1, Double(k + 1)), (2, 1), (3, 1), (4, 1)], atLeast: 0), node: 1))
                }
                #expect(await rig.tree.addProof(R.row([(0, -1)], atLeast: -0.5), node: 1))
                var scratch = WorkerScratch()
                for id in 5...7 {
                    let result = await rig.search.propagateNode([DualProofTests.fix(0, 1)], node: id, scratch: &scratch)
                    #expect((result == nil) == reached, "\(before) rows before it, node \(id)")
                }
                #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.last?.lastActive == (reached ? 7 : 1))
            }
        }
    }

    /// **The eviction at capacity inside a search**: the pool starts with 1,000 rows that say
    /// nothing, last of use at node 0; every row the search finds takes the place of one of
    /// them, the pool stays at 1,000, the box comparison of `compared` finds nothing, the
    /// rows in the first slots close nodes, and the answer is the enumeration's.
    @Test func aFullPoolInASearchLetsIdleRowsLeave() async throws {
        let filling = (0..<1_000).map { R.row([(0, 1), (1, 1 + Double($0) / 100)], atLeast: 0) }
        var searches = 0
        for seed in 1...40 where searches < 2 {
            let lp = R.knapsacks(seed)
            // A model on which the pool of an ordinary search closes some nodes.
            guard let plain = try? await DualProofTests.searched(lp, engine: Simplex(.dual), options: R.alone),
                plain.summary.nodesClosedByPropagation >= 3
            else { continue }
            searches += 1
            let rig = try await NodePropagationTests.rig(lp, options: R.alone)
            for row in filling { await rig.tree.addProof(row, node: 0) }
            #expect(await rig.tree.proofPool.rows.count == 1_000)
            guard case .optimal(let objective, let x, let d) = rig.root.outcome else { continue }
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let root = NodePropagationTests.node([], id: 0)
            let expansion = try await rig.search.expand(
                node: root, changes: [], objective: objective, bound: -R.inf, x: Array(x.prefix(lp.n)),
                reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
            let first = await rig.tree.begin(root: root, children: expansion.children, iterations: 0)
            await rig.search.workerLoop(&worker, first: first)
            let summary = await rig.tree.summary()
            let pool = await rig.tree.proofPool
            let own = summary.proofsAdded - 1_000
            #expect(pool.rows.count == 1_000 && pool.version == 1_000 + own && own > 0, "\(own) rows of the search")
            #expect(pool.rows.filter { $0.columns != [0, 1] }.count == own)
            #expect(Set(pool.ids).count == 1_000)
            #expect(summary.nodesClosedByPropagation > 0, "n \(lp.n)")
            let optimum = IntegerEnumeration.optimum(of: lp)?.objective ?? R.inf
            #expect(abs(summary.incumbent.objective - optimum) <= 1e-9 || summary.incumbent.objective == optimum)
            print("TRE02S7|full pool, model \(seed): \(own) rows of the search, \(summary.nodesClosedByPropagation) of \(summary.nodesProcessed) nodes closed")
        }
        #expect(searches == 2)
    }

    /// **A mark on a row that has left is ignored**, and does not reach the row in its slot;
    /// a copy a worker holds is not touched, and is taken anew before the worker's next node.
    @Test func aMarkOnARowThatLeftIsIgnoredAndACopyIsAtMostOneNodeOld() async throws {
        var pool = DualProofPool(capacity: 1)
        pool.add(R.row([(0, 1)], atLeast: 1), node: 3)
        let copy = pool
        pool.add(R.row([(1, 1)], atLeast: 1), node: 4)
        pool.markActive(ids: copy.ids, node: 50)
        #expect(pool.rows.map(\.lastActive) == [4] && pool.ids == [2] && copy.rows.map(\.lastActive) == [3])

        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: R.alone)
        #expect(await rig.tree.addProof(R.row([(0, 1), (1, 1)], atLeast: 0), node: 1))
        var scratch = WorkerScratch()
        _ = await rig.search.propagateNode([DualProofTests.fix(0, 1)], node: 2, scratch: &scratch)
        #expect(scratch.proofs.version == 1)
        // Another worker's row, x ≤ 0.5.
        #expect(await rig.tree.addProof(R.row([(0, -1)], atLeast: -0.5), node: 3))
        #expect(await rig.search.propagateNode([DualProofTests.fix(0, 1)], node: 4, scratch: &scratch) == nil)
        #expect(scratch.proofs.version == 2)
    }

    /// A node whose own bounds cross is closed, and no row is marked for it.
    @Test func aNodeWhoseBoundsCrossMarksNoRow() async throws {
        for options in [R.alone, R.both] {
            let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: options)
            #expect(await rig.tree.addProof(R.row([(0, -1)], atLeast: -0.5), node: 1))
            var scratch = WorkerScratch()
            let crossed = [BoundChange(column: 0, lower: 1, upper: 1), BoundChange(column: 1, lower: 1, upper: 0)]
            #expect(await rig.search.propagateNode(crossed, node: 9, scratch: &scratch) == nil)
            #expect(await rig.tree.proofPool.rows.first?.lastActive == 1)
        }
    }

    /// **Three workers**: 50 models, `dualProofs` alone and beside `nodePropagation`: the
    /// value and the status are the enumeration's, whatever the order the rows arrive in.
    @Test func threeWorkersReachTheEnumerationsOptimum() async throws {
        var closed = 0
        for seed in 201...225 {
            for lp in [R.knapsacks(seed), R.covers(seed)] {
                let optimum = IntegerEnumeration.optimum(of: lp)?.objective
                for options in [R.alone, R.both] {
                    let answer = try await R.solve(lp, options, deterministic: false, threads: 3)
                    #expect(answer.status == (optimum == nil ? .infeasible : .optimal), "seed \(seed): \(answer.status)")
                    if let optimum { #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6, "seed \(seed)") }
                    closed += answer.nodesClosedByPropagation
                }
            }
        }
        #expect(closed > 0)
    }

    /// **Mixed models** (the author ran none): `dualProofs` alone against a reference that is
    /// no search. Never a worse value as optimal, never a failure; pooled rows close nodes.
    /// 60 models here, 300 with the environment variable `TRE02S7_FULL` (the numbers of the
    /// report, which add the pair with `nodePropagation` and both node engines).
    @Test func onMixedModelsDualProofsKeepTheOptimum() async throws {
        let count = Self.full ? 100 : 20
        var models: [(name: String, lp: CompiledLP)] = []
        for seed in 1...count {
            models.append(("planted \(seed)", R.planted(seed)))
            models.append(("mixedCycles \(seed)", R.mixedCycles(seed)))
        }
        var (seed, taken) = (0, 0)
        while taken < count {
            seed += 1
            let lp = InstanceGenerator.randomMILP(
                rows: 5, columns: 12, seed: UInt64(seed), integerFraction: 0.45, upper: 2, integralData: false)
            if lp.integerColumns.count <= (Self.full ? 7 : 5) {
                models.append(("randomMILP \(seed)", lp))
                taken += 1
            }
        }
        let gap = Gap(relative: 1e-9, absolute: 1e-9)
        let settings: [(String, SearchOptions)] =
            Self.full
            ? [("off", .none), ("dualProofs", R.alone), ("nodePropagation", SearchOptions(nodePropagation: true)), ("both", R.both)]
            : [("dualProofs", R.alone)]
        var closed: [String: Int] = [:]
        var worse: [String: Int] = [:]
        var failed: [String: Int] = [:]
        for (name, lp) in models {
            let optimum = try await R.reference(lp)
            for engine in Self.full ? [Simplex(.dual), Simplex(.primal)] : [Simplex(.dual)] {
                for (setting, options) in settings {
                    let answer = try await R.solve(lp, options, engine: engine, gap: gap)
                    let value = answer.primal.map { lp.internalObjective(at: $0) } ?? R.inf
                    closed[setting, default: 0] += answer.nodesClosedByPropagation
                    let right = answer.status == .optimal && abs(value - optimum) <= 1e-6 * max(1, abs(optimum))
                    if answer.status == .optimal && !right { worse[setting, default: 0] += 1 }
                    if answer.status != .optimal { failed[setting, default: 0] += 1 }
                    if setting == "dualProofs" { #expect(right, "\(name): \(answer.status) \(value), not \(optimum)") }
                }
            }
        }
        print("TRE02S7|mixed: \(models.count) models; closed \(closed); wrong value as optimal \(worse); not optimal \(failed)")
        #expect(closed["dualProofs", default: 0] > 20)
    }
}
