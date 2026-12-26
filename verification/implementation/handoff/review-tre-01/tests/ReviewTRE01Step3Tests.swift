import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of step TRE-01.3 (propagation at the root, behind `SearchOptions.nodePropagation`):
// `ReviewTRE01Step3FindingTests`, red until the finding is repaired, and
// `ReviewTRE01Step3ConfirmationTests`, green.

enum ReviewTRE01Step3 {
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

    static func tree(_ lp: CompiledLP) -> SearchTree<Basis> {
        SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: lp.xl, upper: lp.xu)
    }

    /// A small model around a planted point that the incumbent rule admits, with sides at the
    /// very edge of the rule: rows met with equality, sides passed by 0.9 of the rule's
    /// allowance, continuous coordinates 0.9e-7 outside their bounds, coefficients from 1e-3
    /// to 1e6.
    static func planted(seed: UInt64, mixed: Bool, edge: Double = 0.9) -> (lp: CompiledLP, point: [Double]) {
        var rng = SeededGenerator(seed: seed)
        let n = 5 + rng.integer(in: 0...3), m = 3 + rng.integer(in: 0...3)
        let tau = 1e-7
        var integers: [Int32] = [], xl: [Double] = [], xu: [Double] = [], z: [Double] = []
        for j in 0..<n {
            let l = Double(rng.integer(in: -2...1)), u = l + Double(rng.integer(in: 1...3))
            if !mixed || rng.chance(0.5) {
                integers.append(Int32(j))
                z.append(Double(rng.integer(in: Int(l)...Int(u))))
            } else {
                switch rng.integer(in: 0...3) {
                case 0: z.append(l - edge * tau)
                case 1: z.append(u + edge * tau)
                default: z.append(rng.uniform(in: l...u))
                }
            }
            xl.append(l)
            xu.append(u)
        }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for _ in 0..<m {
            let scale = [1.0, 1, 1, 1e-3, 1e3, 1e6][rng.integer(in: 0...5)]
            var entries: [(Int, Double)] = []
            for j in 0..<n where rng.chance(0.6) {
                let whole = Double(rng.integer(in: 1...9)) * (rng.chance(0.5) ? 1 : -1)
                entries.append((j, (mixed ? whole * rng.uniform(in: 0.7...1.3) : whole) * scale))
            }
            if entries.isEmpty { entries = [(0, scale)] }
            var activity = 0.0
            for (j, a) in entries { activity += a * z[j] }
            let unit = Swift.min(1, entries.map { Swift.abs($0.1) }.max() ?? 1)
            switch rng.integer(in: 0...4) {
            case 0: rows.append((entries, activity, activity))
            case 1:
                let side = activity + (rng.chance(0.5) ? 1 : -1) * edge * tau * unit
                rows.append((entries, side, side))
            case 2: rows.append((entries, -inf, activity - edge * tau * unit))
            case 3: rows.append((entries, activity + edge * tau * unit, inf))
            default: rows.append((entries, activity - rng.uniform() * 3 * scale, activity + rng.uniform() * 3 * scale))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) }
        return (problem(c: c, xl: xl, xu: xu, integers: integers, rows: rows), z)
    }

    /// A pure integer model with a row a·x = b + margin, a and b whole, 1e-6 ≤ margin ≤ 0.5,
    /// b an activity the box reaches: its relaxation usually has a point, and no integer point
    /// meets the row, by the margin.
    static func infeasible(seed: UInt64) -> CompiledLP {
        let (lp, z) = planted(seed: seed, mixed: false, edge: 0)
        var rng = SeededGenerator(seed: seed &+ 77_777)
        let margin = [1e-6, 1e-5, 1e-3, 0.1, 0.5][rng.integer(in: 0...4)]
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<lp.m {
            let entries = lp.aT.range(ofColumn: i).map { (Int(lp.aT.rowIndex[$0]), lp.aT.values[$0]) }
            rows.append((entries, lp.rl[i], lp.ru[i]))
        }
        var entries: [(Int, Double)] = []
        var activity = 0.0
        for j in 0..<lp.n where rng.chance(0.6) || j == 0 {
            let a = Double(rng.integer(in: 1...5)) * (rng.chance(0.5) ? 1 : -1)
            entries.append((j, a))
            activity += a * z[j]
        }
        if rng.chance(0.5) {
            rows.append((entries, activity + margin, activity + margin))
        } else {
            rows.append((entries, activity + margin, inf))
            rows.append((entries, -inf, activity + 0.5 + margin / 4))
        }
        return problem(c: lp.c, xl: lp.xl, xu: lp.xu, integers: lp.integerColumns, rows: rows)
    }

    static func search(_ options: SearchOptions, cuts: Cuts = .none, presolve: MILPPresolve = .boundsOnly, rules: Bool = true)
        -> BranchAndBound<Simplex>
    {
        BranchAndBound(
            engine: Simplex(.dual), cuts: cuts, presolve: presolve, search: options, deterministic: true,
            presolveRules: rules ? .all : [])
    }
}

/// Red until repaired.
@Suite(.serialized) struct ReviewTRE01Step3FindingTests {
    typealias R = ReviewTRE01Step3

    /// The dual simplex, whose root LP is handed back only when the search's time limit has
    /// passed; `returned` is the moment.
    struct LateRoot: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine

        actor Clock {
            private(set) var returned: UInt64 = 0
            func note() { returned = Deadline.now }
        }

        let inner = Simplex(.dual)
        let clock = Clock()
        let wait: Double

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            inner.makeWorker(lp: lp, context: context)
        }
        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            var own = WorkGate(deadline: .none)
            let result = try await inner.solveRoot(&w, gate: &own)
            try await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            await clock.note()
            return result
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

    /// Finding 1. The propagation at the root looks at neither the deadline nor the cancellation
    /// of the search: `propagateRoot` has no `WorkGate`, and one call runs to its end, up to
    /// 10·nnz of work (rule L1: 50 ms at p99, 200 ms at most, in an optimized build; the
    /// propagator alone took 0.15 s of CPU at 80,000 nonzeros and 1.56 s at 800,000).
    /// The model is 1,000 pairs x ≤ 0.99·y, y ≤ x in [0, 1000], whose bounds creep to 0. The time
    /// limit has passed when the root LP is handed back. Without the option the search then
    /// returns at once; with it the whole propagation runs first. Both are measured against
    /// one propagation as this machine runs it now.
    @Test func thePropagationAtTheRootEndsAtTheDeadline() async throws {
        let k = 1_000
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<k {
            rows.append(([(2 * i, 1), (2 * i + 1, -0.99)], -R.inf, 0))
            rows.append(([(2 * i, -1), (2 * i + 1, 1)], -R.inf, 0))
        }
        let lp = R.problem(
            c: [Double](repeating: 1, count: 2 * k), xl: [Double](repeating: 0, count: 2 * k),
            xu: [Double](repeating: 1000, count: 2 * k), integers: [0], rows: rows)
        let start = Deadline.now
        let alone = await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: R.tree(lp))
        let propagation = secondsSince(start)
        #expect(alone == .limit)

        func secondsAfterTheRoot(_ options: SearchOptions) async throws -> Double {
            let engine = LateRoot(wait: 0.1)
            var context = SolveContext()
            context.timeLimit = 0.05
            _ = try await BranchAndBound(
                engine: engine, search: options, deterministic: true, presolveRules: []
            ).solve(lp, context: context)
            let end = Deadline.now
            return Double(end - (await engine.clock.returned)) / 1e9
        }
        let off = try await secondsAfterTheRoot(.none)
        let with = try await secondsAfterTheRoot(R.on)
        print("after the deadline: \(off) s without the option, \(with) s with it, one propagation \(propagation) s")
        #expect(off < 0.3 * propagation)
        #expect(with < 0.3 * propagation)
    }

    /// Finding 2. The warning of the root propagation says of the row it names that it "cannot be
    /// satisfied within the bounds". Where the column's own bounds hold no integer, the row named
    /// is the first the column stands in, and it can be innocent: x + y ≤ 10 holds at every
    /// point of the box x in [0.2, 0.8], y in [0, 1]; the model has no point because x is an
    /// integer column. (Reached with `presolveRules` that leave out the integer rounding.)
    @Test func theWarningBlamesNoRowThatHoldsEverywhere() async throws {
        let lp = R.problem(
            c: [1, 1], xl: [0.2, 0], xu: [0.8, 1], integers: [0], rows: [([(0, 1), (1, 1)], -R.inf, 10)])
        let answer = try await R.search(R.on, rules: false).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible)
        #expect(!answer.base.warnings.contains { $0.contains("row 0 of the searched problem cannot be satisfied") },
            "\(answer.base.warnings)")
    }
}

/// Green: what was checked and found sound, and the mutants the step's own tests let pass.
@Suite(.serialized) struct ReviewTRE01Step3ConfirmationTests {
    typealias R = ReviewTRE01Step3

    /// The central promise. On 500 small models, half of them mixed, with sides at 0.9 of the
    /// incumbent rule's allowance, equalities, continuous coordinates 0.9e-7 outside their
    /// bounds and rows scaled from 1e-3 to 1e6, the planted point, which `IncumbentRule` admits,
    /// is inside every bound the root propagation wrote, no model is called infeasible, every
    /// written bound of an integer column is whole, and the tree's version is the number of
    /// tightened columns. (2,000 seeds were run once: the same.)
    @Test func theRootPropagationKeepsEveryAdmittedPoint() async {
        var (tightened, limits) = (0, 0)
        for seed in 0..<500 {
            let (lp, z) = R.planted(seed: UInt64(seed), mixed: seed % 2 == 0)
            #expect(IncumbentRule.admits(z, on: lp, feasibility: 1e-7))
            let tree = R.tree(lp), integer = lp.integerMask()
            let result = await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree)
            if case .infeasible = result { Issue.record("seed \(seed): a feasible model is infeasible") }
            if result == .limit { limits += 1 }
            let (lower, upper) = (await tree.globalLower, await tree.globalUpper)
            var columns = 0
            for j in 0..<lp.n {
                let (up, down) = (lower[j] > lp.xl[j], upper[j] < lp.xu[j])
                if up || down { columns += 1 }
                if up { #expect(z[j] >= lower[j] && (!integer[j] || lower[j] == lower[j].rounded()), "seed \(seed)") }
                if down { #expect(z[j] <= upper[j] && (!integer[j] || upper[j] == upper[j].rounded()), "seed \(seed)") }
            }
            #expect(await tree.globalVersion == columns)
            tightened += columns
        }
        #expect(tightened > 1_000 && limits > 0, "\(tightened) \(limits)")
    }

    /// The whole search, with and without the option, without a presolve so that the
    /// propagation meets the model: 60 pure integer models with a planted point (sides within
    /// 1e-9 of it) and 60 whose last row no integer point meets by 1e-6 to 0.5. The same
    /// status and, to the default gap, the same objective; and some of the infeasible ones are
    /// answered by the root propagation with 0 nodes.
    @Test func theAnswerIsTheSameWithTheOptionOnAndOff() async throws {
        var byTheRoot = 0
        for seed in 0..<60 {
            for lp in [R.planted(seed: UInt64(seed), mixed: false, edge: 0.01).lp, R.infeasible(seed: UInt64(seed))] {
                let off = try await R.search(.none, rules: false).solve(lp, context: SolveContext())
                let with = try await R.search(R.on, rules: false).solve(lp, context: SolveContext())
                #expect(off.status == with.status, "seed \(seed)")
                if let a = off.objectiveValue, let b = with.objectiveValue {
                    #expect(abs(a - b) <= 1e-4 * max(1, abs(a)), "seed \(seed): \(a) \(b)")
                }
                if with.base.warnings.contains(where: { $0.contains("propagation at the root") }) {
                    byTheRoot += 1
                    #expect(with.nodesProcessed == 0 && with.bound == nil && with.primal == nil)
                }
            }
        }
        #expect(byTheRoot > 10, "\(byTheRoot)")
    }

    /// Kills the mutants "9·nnz" and "11·nnz" of the work limit, which the step's tests let
    /// pass: on the creeping row the tree gets the bounds of a propagator stopped at 10·nnz, and
    /// not those of one stopped at 9 or 11.
    @Test func theWorkLimitIsTenPasses() async {
        let entries = (0..<20).map { ($0, 2.0) }
        let lp = R.problem(
            c: [Double](repeating: 0, count: 20), xl: [-R.inf] + [Double](repeating: -2, count: 19),
            xu: [4] + [Double](repeating: R.inf, count: 19), integers: (0..<20).map { Int32($0) },
            rows: [(Array(entries[0...1]), -9, -9), (Array(entries[2...]), -1000, R.inf)])
        let tree = R.tree(lp)
        #expect(await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree) == .limit)
        let written = await tree.globalUpper[0]
        func stopped(after passes: Int) -> Double {
            var propagator = LinearPropagator(lp)
            _ = propagator.propagate(workLimit: passes * lp.nnz)
            return propagator.upper[0]
        }
        #expect(written == stopped(after: 10))
        #expect(written != stopped(after: 9) && written != stopped(after: 11))
    }

    /// Kills the mutant that propagates with `.default` instead of the engine's tolerances: under
    /// a feasibility tolerance of 1e-3 the search admits (0, 1) on x + y = 1.0005 over two
    /// binaries, and at 1e-7 the propagation would call the model infeasible.
    @Test func theRootPropagationUsesTheEnginesTolerances() async throws {
        var loose = Tolerances.default
        loose.primalFeasibility = 1e-3
        let lp = R.problem(
            c: [-1, -2], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1.0005, 1.0005)])
        let answer = try await BranchAndBound(
            engine: Simplex(.dual, tolerances: loose), search: R.on, deterministic: true, presolveRules: []
        ).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal)
        #expect(answer.primal == [0, 1])
        #expect(await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: R.tree(lp)) == .infeasible(row: 0))
    }

    /// Kills the mutant that propagates over `lp` instead of the problem with the cut rows: with
    /// cuts on, a model without an integer point is answered by the root propagation through a
    /// row of a cut (its index is past the model's own rows). It rests on what the separators
    /// find on this one model (the only one of 600 seeds).
    @Test func theRootPropagationSeesTheCutRows() async throws {
        let lp = R.infeasible(seed: 106)
        let answer = try await R.search(R.on, cuts: .default, rules: false).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible)
        #expect(answer.nodesProcessed == 0)
        let warning = answer.base.warnings.first { $0.contains("propagation at the root") } ?? ""
        let row = warning.split(separator: " ").compactMap { Int($0) }.first ?? -1
        #expect(row >= lp.m, "\(warning), \(lp.m) rows")
    }

    /// The search for a point behind an unbounded root inherits the option: with an integer
    /// part that has no point the answer is `.infeasible`, with one that has a point it is
    /// `.unbounded` with the point, as without the option; the inner warning stays inside.
    @Test func behindAnUnboundedRootTheAnswerIsTheSame() async throws {
        for side in [1.5, 1.0] {
            let lp = R.problem(
                c: [-1, 0, 0], xl: [0, 0, 0], xu: [R.inf, 1, 1], integers: [1, 2],
                rows: [([(1, 1), (2, 1)], side, side)])
            let off = try await R.search(.none, rules: false).solve(lp, context: SolveContext())
            let with = try await R.search(R.on, rules: false).solve(lp, context: SolveContext())
            #expect(with.status == (side == 1 ? .unbounded : .infeasible))
            #expect(with.status == off.status && with.primal == off.primal && with.base.warnings == off.base.warnings)
        }
    }

    /// How far outward a continuous bound is written: by the row's allowance over the entry's
    /// own coefficient. 1e6·x + y ≤ 1e6 with x, y in [0, 1e7], both continuous: y ≤ 1e6 + 0.1,
    /// because x may lie 1e-7 below its bound.
    @Test func aContinuousBoundIsWrittenOutward() async {
        let lp = R.problem(
            c: [0, 0], xl: [0, 0], xu: [1e7, 1e7], integers: [], rows: [([(0, 1e6), (1, 1)], -R.inf, 1e6)])
        let tree = R.tree(lp)
        #expect(await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree) == .consistent)
        let upper = await tree.globalUpper
        #expect(upper[0] > 1 && upper[0] < 1 + 1e-6, "\(upper)")
        #expect(upper[1] > 1e6 + 0.09 && upper[1] < 1e6 + 0.11, "\(upper)")
    }
}
