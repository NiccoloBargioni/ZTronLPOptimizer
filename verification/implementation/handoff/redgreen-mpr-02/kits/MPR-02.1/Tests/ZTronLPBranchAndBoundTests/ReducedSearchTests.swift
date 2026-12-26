// Group MPR-02 (specification v0.2 §7.7, "The search on the reduced problem"): branch and
// bound with `presolve: .reduce` runs on the problem the presolve mode `.reduceMILP` leaves
// and answers in the terms of the problem as given.
// Target: ZTronLPBranchAndBoundTests.

import Testing
import ZTronLPCore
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
    /// the search gave before the group.
    @Test func theDefaultSearchIsWhatItWasBeforeTheGroup() async throws {
        for run in Self.before {
            for (label, strategy) in [
                ("no mode named", BranchAndBound(deterministic: true)),
                ("presolve: .boundsOnly", BranchAndBound(presolve: .boundsOnly, deterministic: true)),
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
