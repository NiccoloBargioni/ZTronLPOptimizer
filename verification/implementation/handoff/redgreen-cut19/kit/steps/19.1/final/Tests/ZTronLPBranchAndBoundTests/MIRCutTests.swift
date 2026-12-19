// Mixed-integer rounding cuts (specification v0.2 §6.10), group CUT-19: the mixed enumeration
// oracle of the test support (`IntegerEnumeration.mixedOptimum`, `worstCutViolation`), the base
// inequalities of a row (`MIRCuts.mirBases`), its variable upper bounds and its bound
// substitution. Every expected number is worked in the comment of its test, in exact
// arithmetic; none is taken from the functions.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

@Suite struct MIRCutTests {
    // MARK: Helpers

    /// The LP solver the oracle is handed (the note of group CUT-19).
    static let simplex = Simplex(.dual, presolve: false)

    /// `simplex` as the closure the oracle takes.
    static func solveLP(_ lp: CompiledLP) async throws -> SimplexAnalysis { try await simplex.solve(lp) }

    /// `x + t ≤ 2.5` with x an integer in [0, 3] and t in [0, 1] (row CUT-19.2), under the
    /// objective `c` in the sense given.
    static func twoColumnModel(c: [Double] = [1, 1], sense: ObjectiveSense = .maximize) -> CompiledLP {
        denseMIP(c: c, rows: [[1, 1]], rl: [-inf], ru: [2.5], xu: [3, 1], integer: [0], sense: sense)
    }

    // MARK: CUT-19.1: the optimum of a small mixed model by enumeration

    /// Small mixed model k of row CUT-19.1: 2 to 4 integer columns of 2 to 4 values each among
    /// 4 to 7 columns, every column bounded, and 2 to 4 rows with fractional data built around
    /// a point of the box, so that the model is feasible; minimized for even k, maximized for
    /// odd k. Every sixth model (k = 5, 11, …) has one row more that no point of the box meets.
    static func mixedModel(_ k: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(0x19_01_00 + k))
        let integers = 2 + k % 3
        let n = integers + 2 + (k / 3) % 2
        let m = 2 + (k / 2) % 3
        var isInteger = [Bool](repeating: false, count: n)
        var left = integers
        while left > 0 {
            let j = rng.integer(in: 0...(n - 1))
            if !isInteger[j] {
                isInteger[j] = true
                left -= 1
            }
        }
        var (xl, xu, inside): ([Double], [Double], [Double]) = ([], [], [])
        for j in 0..<n {
            if isInteger[j] {
                let low = rng.integer(in: -2...2)
                let span = rng.integer(in: 1...3)
                xl.append(Double(low))
                xu.append(Double(low + span))
                inside.append(Double(low + rng.integer(in: 0...span)))
            } else {
                let low = rng.uniform(in: -3...3)
                let span = rng.uniform(in: 0.5...4)
                xl.append(low)
                xu.append(low + span)
                inside.append(low + span * rng.uniform())
            }
        }
        var (rows, rl, ru): ([[Double]], [Double], [Double]) = ([], [], [])
        for _ in 0..<m {
            var row = (0..<n).map { _ in rng.chance(0.7) ? rng.uniform(in: -9.5...9.5) : 0 }
            if row.allSatisfy({ $0 == 0 }) { row[rng.integer(in: 0...(n - 1))] = 1.5 }
            var activity = 0.0
            for j in 0..<n { activity += row[j] * inside[j] }
            switch rng.integer(in: 0...3) {
            case 0:
                rl.append(-inf)
                ru.append(activity + rng.uniform(in: 0...3))
            case 1:
                rl.append(activity - rng.uniform(in: 0...3))
                ru.append(inf)
            case 2:
                rl.append(activity - rng.uniform(in: 0...2))
                ru.append(activity + rng.uniform(in: 0...2))
            default:
                rl.append(activity)
                ru.append(activity)
            }
            rows.append(row)
        }
        if k % 6 == 5 {
            // Σ x_j ≥ Σ xu_j + 1: one more than the box allows.
            rows.append([Double](repeating: 1, count: n))
            rl.append(xu.reduce(0, +) + 1)
            ru.append(inf)
        }
        let c = (0..<n).map { _ in rng.uniform(in: -10...10) }
        return denseMIP(
            c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: (0..<n).filter { isInteger[$0] },
            sense: k % 2 == 0 ? .minimize : .maximize)
    }

    /// Row CUT-19.1. 10 models in a debug build, 30 in a release build: the oracle's objective
    /// is that of `BranchAndBound().solve` to 1e-7, or both find nothing. (The search stops
    /// within its default gap, 1e-4 relative: that the two agree to 1e-7 is what these models
    /// were measured to do, not what the gap promises.) The oracle and the search solve their
    /// LPs with the same simplex, so an error the two share is not seen here: the hand-built
    /// model below and the pure-integer models, which ask no solver, stand against that.
    @Test func mixedOptimumAgreesWithBranchAndBound() async throws {
        #if DEBUG
            let models = 10
        #else
            let models = 30
        #endif
        var (withOptimum, withNothing) = (0, 0)
        for k in 0..<models {
            let lp = Self.mixedModel(k)
            let oracle = try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP)
            let search = try await BranchAndBound().solve(lp)
            guard let oracle else {
                withNothing += 1
                #expect(search.status == .infeasible && search.primal == nil, "model \(k): \(search.status)")
                continue
            }
            withOptimum += 1
            #expect(search.status == .optimal, "model \(k): \(search.status)")
            #expect(search.objectiveValue != nil, "model \(k): an answer without an objective")
            if let objective = search.objectiveValue {
                #expect(
                    abs(objective - oracle.objective) <= 1e-7,
                    "model \(k): the search \(objective), the oracle \(oracle.objective)")
            }
            // The oracle's point is a point of the model: integers where they are asked for,
            // within the bounds and the rows.
            let isInteger = lp.integerMask()
            #expect((0..<lp.n).allSatisfy { !isInteger[$0] || oracle.point[$0] == oracle.point[$0].rounded() })
            let violation = lp.maxViolation(at: oracle.point)
            #expect(violation.bounds <= 1e-6 && violation.rows <= 1e-6, "model \(k): \(violation)")
            #expect(oracle.objective == lp.objective(at: oracle.point))
        }
        // Both kinds are in the family, in a debug build too (model 5 has the unmeetable row).
        #expect(withOptimum >= models - models / 6 && withNothing == models / 6)
    }

    /// A model small enough to solve by hand, with the LPs the solver was asked.
    @Test func theMixedOptimumOfAHandBuiltModel() async throws {
        // maximize x + t: x = 0 leaves t ≤ 1, value 1; x = 1 gives 2; x = 2 leaves t ≤ 0.5,
        // value 2.5; x = 3 leaves t ≤ −0.5, no point. The optimum is 2.5 at (2, 0.5).
        var asked: [[Double]] = []
        let record: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            asked.append([assignment.xl[0], assignment.xu[0], assignment.xl[1], assignment.xu[1]])
            #expect(!assignment.hasIntegerColumns, "the LP of an assignment has no integer column")
            return try await Self.simplex.solve(assignment)
        }
        let best = try await IntegerEnumeration.mixedOptimum(of: Self.twoColumnModel(), lp: record)
        #expect(best != nil)
        if let best {
            #expect(abs(best.objective - 2.5) <= 1e-9)
            #expect(best.point[0] == 2 && abs(best.point[1] - 0.5) <= 1e-9)
        }
        // One LP per value of x, in ascending order, x fixed and t left its bounds.
        #expect(asked == [[0, 0, 0, 1], [1, 1, 0, 1], [2, 2, 0, 1], [3, 3, 0, 1]])

        // minimize x + t: 0 at (0, 0).
        let least = try await IntegerEnumeration.mixedOptimum(
            of: Self.twoColumnModel(sense: .minimize), lp: Self.solveLP)
        #expect(least?.objective == 0 && least?.point == [0, 0])

        // The objective is the model's own, with its constant: maximize x + t + 10 is 12.5.
        let shifted = Self.twoColumnModel().withObjective([1, 1], constant: 10)
        let withConstant = try await IntegerEnumeration.mixedOptimum(of: shifted, lp: Self.solveLP)
        #expect(withConstant != nil && abs(withConstant!.objective - 12.5) <= 1e-9)
    }

    /// Among assignments of equal objective the first one listed is returned.
    @Test func aTieGoesToTheFirstAssignment() async throws {
        // minimize t: every x in 0…2 allows t = 0. The first listed is x = 0.
        let lp = Self.twoColumnModel(c: [0, 1], sense: .minimize)
        let best = try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP)
        #expect(best?.objective == 0 && best?.point == [0, 0])
        // maximize t: x = 0 and x = 1 allow t = 1, x = 2 only 0.5. Again x = 0.
        let most = try await IntegerEnumeration.mixedOptimum(
            of: Self.twoColumnModel(c: [0, 1], sense: .maximize), lp: Self.solveLP)
        #expect(most?.objective == 1 && most?.point == [0, 1])
    }

    /// `nil` is "no optimum from here": what cannot be listed, what the solver does not
    /// settle, and a model without a point.
    @Test func theMixedOptimumRefusesWhatItCannotList() async throws {
        var calls = 0
        let counted: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            calls += 1
            return try await Self.simplex.solve(assignment)
        }
        // An integer column without an upper bound: nothing is listed, no LP is solved.
        let open = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [inf, 1], integer: [0])
        #expect(try await IntegerEnumeration.mixedOptimum(of: open, lp: counted) == nil)
        #expect(calls == 0)
        // Four values of x: refused under a limit of 3, listed under a limit of 4.
        let lp = Self.twoColumnModel()
        #expect(try await IntegerEnumeration.mixedOptimum(of: lp, limit: 3, lp: counted) == nil)
        #expect(calls == 0)
        #expect(try await IntegerEnumeration.mixedOptimum(of: lp, limit: 4, lp: counted) != nil)
        #expect(calls == 4)
        // An integer column whose bounds cross has no value: no assignment, no LP.
        calls = 0
        let crossed = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [2.5], xl: [2, 0], xu: [1, 1], integer: [0])
        #expect(try await IntegerEnumeration.mixedOptimum(of: crossed, lp: counted) == nil)
        #expect(calls == 0)
        // No point at all: x + t ≥ 5 with x ≤ 3 and t ≤ 1. Every assignment is tried.
        let empty = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xu: [3, 1], integer: [0])
        #expect(try await IntegerEnumeration.mixedOptimum(of: empty, lp: counted) == nil)
        #expect(calls == 4)
        // An LP that is unbounded settles nothing, and the list stops there: minimize −t
        // with t unbounded above.
        calls = 0
        let unbounded = denseMIP(c: [0, -1], rows: [[1, -1]], rl: [-inf], ru: [2], xu: [3, inf], integer: [0])
        #expect(try await IntegerEnumeration.mixedOptimum(of: unbounded, lp: counted) == nil)
        #expect(calls == 1)
        // An unbounded continuous column alone is no refusal: minimize t on the same rows.
        let bounded = denseMIP(c: [0, 1], rows: [[1, -1]], rl: [-inf], ru: [2], xu: [3, inf], integer: [0])
        let best = try await IntegerEnumeration.mixedOptimum(of: bounded, lp: Self.solveLP)
        #expect(best?.objective == 0)
        // A model without integer columns has one assignment, the LP itself: maximize x + t
        // over x + t ≤ 2.5 is 2.5.
        calls = 0
        let continuous = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [2.5], xu: [3, 1], integer: [], sense: .maximize)
        let relaxed = try await IntegerEnumeration.mixedOptimum(of: continuous, lp: counted)
        #expect(calls == 1 && relaxed != nil && abs(relaxed!.objective - 2.5) <= 1e-9)
    }

    /// What the solver throws comes out, at the assignment that threw.
    @Test func theMixedOptimumRethrows() async {
        struct Stop: Error {}
        var calls = 0
        let failing: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            calls += 1
            if calls == 2 { throw Stop() }
            return try await Self.simplex.solve(assignment)
        }
        await #expect(throws: Stop.self) {
            _ = try await IntegerEnumeration.mixedOptimum(of: Self.twoColumnModel(), lp: failing)
        }
        #expect(calls == 2)
    }

    /// On a pure-integer model every LP is a fixed point, and the answer is that of the list
    /// of points (`IntegerEnumeration.optimum`), which asks no solver.
    @Test func onPureIntegerModelsTheMixedOptimumIsTheListedOne() async throws {
        for k in 0..<6 {
            let lp = InstanceGenerator.randomMILP(rows: 3, columns: 5, seed: UInt64(0x19_01_50 + k), upper: 2)
            let listed = IntegerEnumeration.optimum(of: lp)
            let mixed = try await IntegerEnumeration.mixedOptimum(of: lp, lp: Self.solveLP)
            #expect(listed != nil && mixed != nil, "model \(k)")
            if let listed, let mixed {
                #expect(abs(listed.objective - mixed.objective) <= 1e-9, "model \(k)")
            }
        }
    }
}
