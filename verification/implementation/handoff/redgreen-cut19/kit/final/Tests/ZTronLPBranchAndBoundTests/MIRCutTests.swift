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

    // MARK: CUT-19.2: the worst violation of a cut on a small mixed model

    /// Row CUT-19.2, in both senses of the model's own objective, which the function replaces.
    @Test func aValidCutHasNoViolation() async throws {
        for sense in [ObjectiveSense.minimize, .maximize] {
            let lp = Self.twoColumnModel(sense: sense)
            // −x ≥ −2. The feasible assignments are x = 0, 1, 2 (x = 3 leaves t ≤ −0.5), and
            // −2 − (−x) is −2, −1, 0: at most 0, the cut is valid.
            let valid = try await IntegerEnumeration.worstCutViolation(
                columns: [0], coefficients: [-1], atLeast: -2, on: lp, lp: Self.solveLP)
            #expect(valid != nil && valid! <= 0 && valid! >= -1e-9, "\(sense): \(String(describing: valid))")
            // −x − t ≥ −2.4. The minimum of −x − t is −1 at x = 0 (t = 1), −2 at x = 1, and
            // −2.5 at x = 2 (t = 0.5): the violations are −1.4, −0.4 and 0.1.
            let violated = try await IntegerEnumeration.worstCutViolation(
                columns: [0, 1], coefficients: [-1, -1], atLeast: -2.4, on: lp, lp: Self.solveLP)
            #expect(violated != nil && abs(violated! - 0.1) <= 1e-9, "\(sense): \(String(describing: violated))")
            // A cut with slack everywhere has a negative worst violation: −x ≥ −5 is −3 at x = 2.
            let slack = try await IntegerEnumeration.worstCutViolation(
                columns: [0], coefficients: [-1], atLeast: -5, on: lp, lp: Self.solveLP)
            #expect(slack != nil && abs(slack! + 3) <= 1e-9)
        }
    }

    /// The cut is read as `Cut` stores one: a column listed twice counts with the sum.
    @Test func aRepeatedColumnOfTheCutIsSummed() async throws {
        // −0.5x − t − 0.5x ≥ −2.4 is −x − t ≥ −2.4: 0.1, as above.
        let worst = try await IntegerEnumeration.worstCutViolation(
            columns: [0, 1, 0], coefficients: [-0.5, -1, -0.5], atLeast: -2.4, on: Self.twoColumnModel(),
            lp: Self.solveLP)
        #expect(worst != nil && abs(worst! - 0.1) <= 1e-9)
    }

    /// The LP of an assignment minimizes the cut's activity over the continuous columns: one
    /// LP per assignment, without integer columns, the integer column fixed.
    @Test func eachAssignmentMinimizesTheActivityOfTheCut() async throws {
        var asked: [[Double]] = []
        let record: (CompiledLP) async throws -> SimplexAnalysis = { assignment in
            #expect(!assignment.hasIntegerColumns)
            let answer = try await Self.simplex.solve(assignment)
            asked.append([assignment.xl[0], assignment.xu[0], answer.primal?[1] ?? .nan])
            return answer
        }
        // 3x − 2t ≥ 1 on the maximization model: the minimum over t is at t = 1 for x = 0, 1
        // and at t = 0.5 for x = 2: activities −2, 1, 5; violations 3, 0, −4.
        let worst = try await IntegerEnumeration.worstCutViolation(
            columns: [0, 1], coefficients: [3, -2], atLeast: 1, on: Self.twoColumnModel(), lp: record)
        #expect(worst != nil && abs(worst! - 3) <= 1e-9)
        #expect(asked.count == 4)
        if asked.count == 4 {
            #expect(asked[0][0] == 0 && asked[0][1] == 0 && abs(asked[0][2] - 1) <= 1e-9)
            #expect(asked[1][0] == 1 && asked[1][1] == 1 && abs(asked[1][2] - 1) <= 1e-9)
            #expect(asked[2][0] == 2 && asked[2][1] == 2 && abs(asked[2][2] - 0.5) <= 1e-9)
            #expect(asked[3][0] == 3 && asked[3][1] == 3)
        }
    }

    /// An activity without a minimum is a cut violated without bound; what cannot be listed,
    /// or has no point, or is no number, is `nil`.
    @Test func theWorstViolationWithoutANumber() async throws {
        // x + t ≤ 9 with x in [0, 1] and t in (−∞, 5]: t ≥ −10 has no minimum of t on any
        // assignment.
        let open = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [9], xl: [0, -inf], xu: [1, 5], integer: [0])
        let unbounded = try await IntegerEnumeration.worstCutViolation(
            columns: [1], coefficients: [1], atLeast: -10, on: open, lp: Self.solveLP)
        #expect(unbounded == .infinity)
        // On the same model −t ≥ −5 is the bound of t, which both assignments reach (the row
        // leaves t ≤ 9 − x): the worst violation is 0.
        let bound = try await IntegerEnumeration.worstCutViolation(
            columns: [1], coefficients: [-1], atLeast: -5, on: open, lp: Self.solveLP)
        #expect(bound != nil && abs(bound!) <= 1e-9)

        let lp = Self.twoColumnModel()
        // No feasible assignment: nothing to be violated on.
        let empty = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [inf], xu: [3, 1], integer: [0])
        #expect(
            try await IntegerEnumeration.worstCutViolation(
                columns: [0], coefficients: [-1], atLeast: -2, on: empty, lp: Self.solveLP) == nil)
        // Above the limit, and an integer column without a bound.
        #expect(
            try await IntegerEnumeration.worstCutViolation(
                columns: [0], coefficients: [-1], atLeast: -2, on: lp, limit: 3, lp: Self.solveLP) == nil)
        let unlisted = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [inf, 1], integer: [0])
        #expect(
            try await IntegerEnumeration.worstCutViolation(
                columns: [0], coefficients: [-1], atLeast: -2, on: unlisted, lp: Self.solveLP) == nil)
        // A cut that is not made of numbers.
        for (coefficient, lower) in [(Double.nan, -2.0), (.infinity, -2), (-1, .nan), (-1, -.infinity)] {
            #expect(
                try await IntegerEnumeration.worstCutViolation(
                    columns: [0], coefficients: [coefficient], atLeast: lower, on: lp, lp: Self.solveLP) == nil)
        }
    }

    /// On a pure-integer model the worst violation is the largest over the list of points
    /// (`IntegerEnumeration.feasiblePoints`), which asks no solver.
    @Test func onPureIntegerModelsTheWorstViolationIsTheListedOne() async throws {
        for k in 0..<6 {
            let lp = InstanceGenerator.randomMILP(rows: 3, columns: 5, seed: UInt64(0x19_02_50 + k), upper: 2)
            var rng = SeededGenerator(seed: UInt64(0x19_02_90 + k))
            let coefficients = (0..<5).map { _ in Double(rng.integer(in: -6...6)) }
            let lower = Double(rng.integer(in: -10...10))
            let points = IntegerEnumeration.feasiblePoints(of: lp) ?? []
            #expect(!points.isEmpty, "model \(k)")
            let listed = points.map { point in lower - zip(coefficients, point).reduce(0) { $0 + $1.0 * $1.1 } }.max()
            let worst = try await IntegerEnumeration.worstCutViolation(
                columns: [0, 1, 2, 3, 4], coefficients: coefficients, atLeast: lower, on: lp, lp: Self.solveLP)
            #expect(listed != nil && worst != nil && abs(listed! - worst!) <= 1e-9, "model \(k)")
        }
    }

    // MARK: CUT-19.3: the base inequalities of a row

    /// Row CUT-19.3: a ranged row gives two bases, a free row none, an equality two.
    @Test func aRangedRowGivesTwoBases() {
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 2], [3, -1], [2, 5], [0, 4], [6, 0]],
            rl: [1, -inf, 7, -inf, -2], ru: [4, inf, 7, 9, inf], integer: [])
        // 1 ≤ x + 2y ≤ 4: x + 2y ≤ 4 and −x − 2y ≤ −1, the upper side first.
        #expect(
            MIRCuts.mirBases(row: 0, lp: lp) == [
                MIRBase(columns: [0, 1], coefficients: [1, 2], rhs: 4),
                MIRBase(columns: [0, 1], coefficients: [-1, -2], rhs: -1),
            ])
        // A free row says nothing.
        #expect(MIRCuts.mirBases(row: 1, lp: lp).isEmpty)
        // 2x + 5y = 7: 2x + 5y ≤ 7 and −2x − 5y ≤ −7.
        #expect(
            MIRCuts.mirBases(row: 2, lp: lp) == [
                MIRBase(columns: [0, 1], coefficients: [2, 5], rhs: 7),
                MIRBase(columns: [0, 1], coefficients: [-2, -5], rhs: -7),
            ])
        // One side each: 4y ≤ 9, and −2 ≤ 6x as −6x ≤ 2.
        #expect(MIRCuts.mirBases(row: 3, lp: lp) == [MIRBase(columns: [1], coefficients: [4], rhs: 9)])
        #expect(MIRCuts.mirBases(row: 4, lp: lp) == [MIRBase(columns: [0], coefficients: [-6], rhs: 2)])
        for i in 0..<lp.m {
            let wellFormed = MIRCuts.mirBases(row: i, lp: lp).allSatisfy { $0.isWellFormed }
            #expect(wellFormed, "row \(i)")
        }
    }

    /// A stored entry that is exactly 0 is no term; a row with an entry that is not a finite
    /// number gives no base; a side that is a NaN is no side.
    @Test func whatARowDoesNotGiveABaseFor() {
        // Row 0: 0·x + 3y ≤ 5 with the zero stored. Row 1: ∞·x + y ≤ 5. Row 2: NaN·x + y ≤ 5.
        // Row 3: x + y with rl a NaN and ru = 2. Row 4: no entry, 0 ≤ 3. The matrix is given by
        // its arrays, column by column: `fromTriplets` would not store the zero.
        let a = SparseCSC(
            rows: 5, cols: 2, colStart: [0, 4, 8], rowIndex: [0, 1, 2, 3, 0, 1, 2, 3],
            values: [0, .infinity, .nan, 1, 3, 1, 1, 1])
        let lp = CompiledLP(
            a: a, c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [-inf, -inf, -inf, .nan, -inf], ru: [5, 5, 5, 2, 3],
            integerColumns: [])
        #expect(lp.aT.values.count == 8, "the zero of row 0 is stored")
        #expect(MIRCuts.mirBases(row: 0, lp: lp) == [MIRBase(columns: [1], coefficients: [3], rhs: 5)])
        #expect(MIRCuts.mirBases(row: 1, lp: lp).isEmpty)
        #expect(MIRCuts.mirBases(row: 2, lp: lp).isEmpty)
        #expect(MIRCuts.mirBases(row: 3, lp: lp) == [MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 2)])
        // A row without a term keeps its side: 0 ≤ 3, which holds and gives no cut.
        #expect(MIRCuts.mirBases(row: 4, lp: lp) == [MIRBase(columns: [], coefficients: [], rhs: 3)])
    }

    /// The bases of a row hold exactly where the row does (`B1_bases_hold`, `B2_bases_give_row`
    /// of `verification/lean/MIRSubstitution.lean`), on integer data, where every sum is exact.
    @Test func theBasesHoldExactlyWhereTheRowDoes() {
        var rng = SeededGenerator(seed: 0x19_03_01)
        var (held, failed) = (0, 0)
        for _ in 0..<200 {
            let row = (0..<4).map { _ in Double(rng.integer(in: -5...5)) }
            let low = Double(rng.integer(in: -12...6))
            let high = low + Double(rng.integer(in: 0...8))
            let sided = rng.integer(in: 0...2)
            let lp = denseMIP(
                c: [0, 0, 0, 0], rows: [row], rl: [sided == 1 ? -inf : low], ru: [sided == 2 ? inf : high],
                integer: [])
            let point = (0..<4).map { _ in Double(rng.integer(in: -3...3)) }
            let activity = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            let rowHolds = lp.rl[0] <= activity && activity <= lp.ru[0]
            let bases = MIRCuts.mirBases(row: 0, lp: lp)
            #expect(bases.count == (sided == 0 ? 2 : 1))
            let basesHold = bases.allSatisfy { base in
                var sum = 0.0
                for (t, column) in base.columns.enumerated() { sum += base.coefficients[t] * point[Int(column)] }
                return sum <= base.rhs
            }
            #expect(rowHolds == basesHold)
            if rowHolds { held += 1 } else { failed += 1 }
        }
        #expect(held > 20 && failed > 20, "both outcomes are in the sample: \(held) held, \(failed) failed")
    }

    // MARK: CUT-19.4: variable upper bounds

    /// Row CUT-19.4. Columns 0 to 3 are continuous, 4 and 5 binary.
    @Test func variableUpperBoundsAreFound() {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0, 0],
            rows: [
                [1, 0, 0, 0, -5, 0],    // x₀ − 5y₄ ≤ 0: x₀ ≤ 5y₄
                [0, -2, 0, 0, 0, 8],    // −2x₁ + 8y₅ ≥ 0: x₁ ≤ 4y₅
                [0, 0, 1, 0, -5, 0],    // x₂ − 5y₄ ≤ 1: the side is not 0
                [0, 0, 1, -3, 0, 0],    // x₂ − 3x₃ ≤ 0: two continuous columns
            ],
            rl: [-inf, 0, -inf, -inf], ru: [0, inf, 1, 0], xu: [inf, inf, inf, inf, 1, 1], integer: [4, 5])
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs.count == 2)
        #expect(vubs[0]?.binary == 4 && vubs[0]?.bound == 5)
        #expect(vubs[1]?.binary == 5 && vubs[1]?.bound == 4)
        #expect(vubs[2] == nil && vubs[3] == nil)
    }

    /// One row each of what reads like a variable upper bound and is none. Column 0 is
    /// continuous, 1 binary, 2 an integer in [0, 2], 3 an integer in [0, 1] fixed at 1, 4
    /// continuous, 5 binary.
    @Test func whatIsNoVariableUpperBound() {
        func bounds(_ row: [Double], rl: Double, ru: Double) -> [Int32: (binary: Int32, bound: Double)] {
            MIRCuts.variableUpperBounds(
                of: denseMIP(
                    c: [0, 0, 0, 0, 0, 0], rows: [row], rl: [rl], ru: [ru], xl: [0, 0, 0, 1, 0, 0],
                    xu: [inf, 1, 2, 1, inf, 1], integer: [1, 2, 3, 5]))
        }
        // The control: x − 5y ≤ 0.
        #expect(bounds([1, -5, 0, 0, 0, 0], rl: -inf, ru: 0)[0]?.bound == 5)
        // x + 5y ≤ 0 is x ≤ −5y: the bound would not be above 0.
        #expect(bounds([1, 5, 0, 0, 0, 0], rl: -inf, ru: 0).isEmpty)
        // −x + 5y ≤ 0 is x ≥ 5y, a variable lower bound; so is x − 5y ≥ 0.
        #expect(bounds([-1, 5, 0, 0, 0, 0], rl: -inf, ru: 0).isEmpty)
        #expect(bounds([1, -5, 0, 0, 0, 0], rl: 0, ru: inf).isEmpty)
        // The side is not 0, on either side.
        #expect(bounds([1, -5, 0, 0, 0, 0], rl: -inf, ru: 1).isEmpty)
        #expect(bounds([-1, 5, 0, 0, 0, 0], rl: -1, ru: inf).isEmpty)
        // The other column is an integer that is not binary, or a binary that is fixed.
        #expect(bounds([1, 0, -5, 0, 0, 0], rl: -inf, ru: 0).isEmpty)
        #expect(bounds([1, 0, 0, -5, 0, 0], rl: -inf, ru: 0).isEmpty)
        // The bounded column is itself a binary, or an integer.
        #expect(bounds([0, 1, 0, 0, 0, -5], rl: -inf, ru: 0).isEmpty)
        #expect(bounds([0, -5, 1, 0, 0, 0], rl: -inf, ru: 0).isEmpty)
        // Three entries.
        #expect(bounds([1, -5, 0, 0, 1, 0], rl: -inf, ru: 0).isEmpty)
        // One entry.
        #expect(bounds([1, 0, 0, 0, 0, 0], rl: -inf, ru: 0).isEmpty)
    }

    /// An equality at 0 is read on the side whose signs fit; the binary may come first in the
    /// row; a bound that is not exact is rounded upward.
    @Test func variableUpperBoundsOnEitherSideAndRoundedUpward() {
        // Columns: 0 binary, 1 and 2 continuous.
        func bounds(_ row: [Double], rl: Double, ru: Double) -> [Int32: (binary: Int32, bound: Double)] {
            MIRCuts.variableUpperBounds(
                of: denseMIP(c: [0, 0, 0], rows: [row], rl: [rl], ru: [ru], xu: [1, inf, inf], integer: [0]))
        }
        // −5y + x = 0 (the binary first): the upper side, x ≤ 5y.
        let equal = bounds([-5, 1, 0], rl: 0, ru: 0)
        #expect(equal.count == 1 && equal[1]?.binary == 0 && equal[1]?.bound == 5)
        // 5y − x = 0: the lower side, 0 ≤ 5y − x.
        let negated = bounds([5, -1, 0], rl: 0, ru: 0)
        #expect(negated.count == 1 && negated[1]?.binary == 0 && negated[1]?.bound == 5)
        // 3x − y ≤ 0: u = 1/3, which is no double. To nearest it is below 1/3 (3·fl(1/3) < 1,
        // which the fused multiply-add computes without rounding the product), and x = 1/3,
        // y = 1 is a point of the row above it. The bound is the next double, at or above 1/3.
        let third = 1.0 / 3
        #expect((-1.0).addingProduct(3, third) < 0, "to nearest, 1/3 is rounded down")
        let rounded = bounds([-1, 3, 0], rl: -inf, ru: 0)[1]?.bound
        #expect(rounded == third.nextUp)
        if let rounded { #expect((-1.0).addingProduct(3, rounded) >= 0, "3u ≥ 1: u is not below 1/3") }
        // 0.1x − 0.7y ≤ 0: the quotient of the two doubles is between the double below 7 and 7
        // (7·fl(0.1) > fl(0.7) > (7 − 2⁻⁵⁰)·fl(0.1)), and to nearest it is the one below. The
        // bound is 7.
        let below = Double(7).nextDown
        #expect(Double(0.7).addingProduct(-7, 0.1) < 0 && Double(0.7).addingProduct(-below, 0.1) > 0)
        #expect(0.7 / 0.1 == below, "to nearest, the quotient is rounded down")
        #expect(bounds([-0.7, 0.1, 0], rl: -inf, ru: 0)[1]?.bound == 7)
    }

    /// One bound per column: the row of lowest index.
    @Test func theLowestRowOfAColumnWins() {
        // Columns: 0 continuous, 1 and 2 binary. Rows: x ≤ 7y₁, x ≤ 5y₁, x ≤ 2y₂.
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, -7, 0], [1, -5, 0], [1, 0, -2]], rl: [-inf, -inf, -inf], ru: [0, 0, 0],
            xu: [inf, 1, 1], integer: [1, 2])
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs.count == 1 && vubs[0]?.binary == 1 && vubs[0]?.bound == 7)
        // With the rows in the other order it is the bound through y₂.
        let reversed = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, -2], [1, -5, 0], [1, -7, 0]], rl: [-inf, -inf, -inf], ru: [0, 0, 0],
            xu: [inf, 1, 1], integer: [1, 2])
        let other = MIRCuts.variableUpperBounds(of: reversed)
        #expect(other.count == 1 && other[0]?.binary == 2 && other[0]?.bound == 2)
    }

    // MARK: CUT-19.5: the continuous columns

    /// The model of the tests of the continuous substitution. Columns: 0 x in [1, 9], 1 w in
    /// [−4, 6], 2 v in [0, 20] with the row `v − 8y ≤ 0`, 3 f free, 4 z an integer in [0, 5],
    /// 5 y binary; all but z and y continuous.
    static func continuousModel() -> CompiledLP {
        denseMIP(
            c: [0, 0, 0, 0, 0, 0], rows: [[0, 0, 1, 0, 0, -8]], rl: [-inf], ru: [0],
            xl: [1, -4, 0, -inf, 0, 0], xu: [9, 6, 20, inf, 5, 1], integer: [4, 5])
    }

    /// True when the two rows have the same terms, each coefficient and `rhs` to 1e-12.
    static func agree(_ row: ContinuousSubstitution?, _ expected: ContinuousSubstitution) -> Bool {
        guard let row else { return false }
        return row.integerColumns == expected.integerColumns
            && row.continuousTerms.map(\.column) == expected.continuousTerms.map(\.column)
            && row.continuousTerms.map(\.kind) == expected.continuousTerms.map(\.kind)
            && zip(row.integerCoefficients, expected.integerCoefficients).allSatisfy { abs($0 - $1) <= 1e-12 }
            && zip(row.continuousTerms, expected.continuousTerms).allSatisfy {
                abs($0.coefficient - $1.coefficient) <= 1e-12
            }
            && abs(row.rhs - expected.rhs) <= 1e-12
    }

    /// Row CUT-19.5: one hand-built row per kind, and a free column.
    @Test func continuousColumnsAreSubstituted() {
        let lp = Self.continuousModel()
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs.count == 1 && vubs[2]?.binary == 5 && vubs[2]?.bound == 8)
        let point: [Double] = [2, 5, 4, 0, 1.5, 0.5]
        // The lower bound. 2x + 3z ≤ 10 at x* = 2, which is 1 from its lower bound 1 and 7
        // from 9: x = 1 + t, 2t + 3z ≤ 10 − 2·1 = 8.
        let lower = MIRCuts.substituteContinuous(
            MIRBase(columns: [0, 4], coefficients: [2, 3], rhs: 10), x: point, lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                lower,
                ContinuousSubstitution(
                    integerColumns: [4], integerCoefficients: [3],
                    continuousTerms: [.init(column: 0, coefficient: 2, kind: .lowerBound)], rhs: 8)))
        // The upper bound. 2w + 3z ≤ 10 at w* = 5, which is 1 from its upper bound 6 and 9
        // from −4: w = 6 − t, −2t + 3z ≤ 10 − 2·6 = −2.
        let upper = MIRCuts.substituteContinuous(
            MIRBase(columns: [1, 4], coefficients: [2, 3], rhs: 10), x: point, lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                upper,
                ContinuousSubstitution(
                    integerColumns: [4], integerCoefficients: [3],
                    continuousTerms: [.init(column: 1, coefficient: -2, kind: .upperBound)], rhs: -2)))
        // The variable upper bound. 0.5v + 3z − y ≤ 10 at v* = 4, y* = 0.5: 8·0.5 = 4, tight.
        // v = 8y − t: y gains 0.5·8 = 4 and has −1 + 4 = 3; t gets −0.5; 10 stays.
        let variable = MIRCuts.substituteContinuous(
            MIRBase(columns: [2, 4, 5], coefficients: [0.5, 3, -1], rhs: 10), x: point, lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                variable,
                ContinuousSubstitution(
                    integerColumns: [4, 5], integerCoefficients: [3, 3],
                    continuousTerms: [
                        .init(column: 2, coefficient: -0.5, kind: .variableUpperBound(binary: 5, bound: 8))
                    ], rhs: 10)))
        // A free continuous column: f + z ≤ 1 has no substituted form.
        #expect(
            MIRCuts.substituteContinuous(
                MIRBase(columns: [3, 4], coefficients: [1, 1], rhs: 1), x: point, lp: lp, vubs: vubs) == nil)
        // The same row without the free column keeps its integer term and its side.
        #expect(
            MIRCuts.substituteContinuous(
                MIRBase(columns: [4], coefficients: [1], rhs: 1), x: point, lp: lp, vubs: vubs)
                == ContinuousSubstitution(integerColumns: [4], integerCoefficients: [1], continuousTerms: [], rhs: 1))
    }

    /// The variable upper bound is taken only where the point is within `vubTightness` of it;
    /// otherwise the nearer simple bound is.
    @Test func aVariableBoundThatIsNotTightIsNotUsed() {
        let lp = Self.continuousModel()
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let base = MIRBase(columns: [2, 4, 5], coefficients: [0.5, 3, -1], rhs: 10)
        #expect(MIRCuts.vubTightness == 1e-6)
        func kind(v: Double, y: Double) -> ContinuousSubstitution.Kind? {
            MIRCuts.substituteContinuous(base, x: [2, 5, v, 0, 1.5, y], lp: lp, vubs: vubs)?.continuousTerms.first?.kind
        }
        // 8·0.5 = 4. At v* = 3 the bound is 1 away: v is 3 from its lower bound 0 and 17 from
        // 20, so v = 0 + t: 0.5t + 3z − y ≤ 10 − 0.5·0 = 10.
        let loose = MIRCuts.substituteContinuous(base, x: [2, 5, 3, 0, 1.5, 0.5], lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                loose,
                ContinuousSubstitution(
                    integerColumns: [4, 5], integerCoefficients: [3, -1],
                    continuousTerms: [.init(column: 2, coefficient: 0.5, kind: .lowerBound)], rhs: 10)))
        // Half the tolerance away, on either side, is tight; twice the tolerance is not.
        #expect(kind(v: 4 - 5e-7, y: 0.5) == .variableUpperBound(binary: 5, bound: 8))
        #expect(kind(v: 4 + 5e-7, y: 0.5) == .variableUpperBound(binary: 5, bound: 8))
        #expect(kind(v: 4 - 2e-6, y: 0.5) == .lowerBound)
        #expect(kind(v: 4 + 2e-6, y: 0.5) == .lowerBound)
        // Tight at 0, with the binary at 0: the variable bound comes before the lower bound.
        #expect(kind(v: 0, y: 0) == .variableUpperBound(binary: 5, bound: 8))
        // Without the table of bounds it is the simple bound, tight or not.
        let plain = MIRCuts.substituteContinuous(base, x: [2, 5, 4, 0, 1.5, 0.5], lp: lp, vubs: [:])
        #expect(plain?.continuousTerms.first?.kind == .lowerBound)
        // Nearer to 20 than to 0, and the variable bound far: v = 20 − t, 10 − 0.5·20 = 0.
        let high = MIRCuts.substituteContinuous(base, x: [2, 5, 15, 0, 1.5, 0.5], lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                high,
                ContinuousSubstitution(
                    integerColumns: [4, 5], integerCoefficients: [3, -1],
                    continuousTerms: [.init(column: 2, coefficient: -0.5, kind: .upperBound)], rhs: 0)))
    }

    /// The nearer simple bound: a tie goes to the lower one, and a column with one bound is
    /// measured from that one wherever the point is.
    @Test func theNearerSimpleBoundIsTaken() {
        // Columns: 0 in [1, 9], 1 in [1, +∞), 2 in (−∞, 6], 3 fixed at 4.
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 1, 1]], rl: [-inf], ru: [100], xl: [1, 1, -inf, 4], xu: [9, inf, 6, 4],
            integer: [])
        func term(_ column: Int32, at value: Double) -> (kind: ContinuousSubstitution.Kind?, rhs: Double?) {
            var point: [Double] = [5, 5, 5, 4]
            point[Int(column)] = value
            let row = MIRCuts.substituteContinuous(
                MIRBase(columns: [column], coefficients: [2], rhs: 10), x: point, lp: lp, vubs: [:])
            return (row?.continuousTerms.first?.kind, row?.rhs)
        }
        // [1, 9]: 5 is 4 from both, the lower bound takes it (10 − 2·1 = 8); 5.5 is nearer to
        // 9 (10 − 2·9 = −8); a point outside the bounds is still nearer to one of them.
        #expect(term(0, at: 5).kind == .lowerBound && term(0, at: 5).rhs == 8)
        #expect(term(0, at: 5.5).kind == .upperBound && term(0, at: 5.5).rhs == -8)
        #expect(term(0, at: 0.5).kind == .lowerBound && term(0, at: 9.5).kind == .upperBound)
        // [1, +∞): the lower bound, however far the point is.
        #expect(term(1, at: 1e6).kind == .lowerBound && term(1, at: 1e6).rhs == 8)
        // (−∞, 6]: the upper bound, 10 − 2·6 = −2.
        #expect(term(2, at: -1e6).kind == .upperBound && term(2, at: -1e6).rhs == -2)
        // A fixed column is at distance 0 from both: the lower bound, 10 − 2·4 = 2.
        #expect(term(3, at: 4).kind == .lowerBound && term(3, at: 4).rhs == 2)
    }

    /// The binary of a variable upper bound is an integer term of the row whether the base
    /// holds it or not; gains through one binary are summed; a coefficient that comes to 0 is
    /// not stored.
    @Test func theBinaryGainsItsCoefficient() {
        // Columns: 0 v₁ with v₁ ≤ 3y, 1 y binary, 2 v₂ with v₂ ≤ 5y, 3 z an integer in [0, 9].
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, -3, 0, 0], [0, -5, 1, 0]], rl: [-inf, -inf], ru: [0, 0],
            xu: [inf, 1, inf, 9], integer: [1, 3])
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        #expect(vubs.count == 2)
        let point: [Double] = [3, 1, 5, 2]     // both bounds tight at y* = 1
        // v₁ + 2v₂ + 4z ≤ 7, y not in it: y gains 1·3 + 2·5 = 13, between v₁'s column and z's.
        let gained = MIRCuts.substituteContinuous(
            MIRBase(columns: [0, 2, 3], coefficients: [1, 2, 4], rhs: 7), x: point, lp: lp, vubs: vubs)
        #expect(
            Self.agree(
                gained,
                ContinuousSubstitution(
                    integerColumns: [1, 3], integerCoefficients: [13, 4],
                    continuousTerms: [
                        .init(column: 0, coefficient: -1, kind: .variableUpperBound(binary: 1, bound: 3)),
                        .init(column: 2, coefficient: -2, kind: .variableUpperBound(binary: 1, bound: 5)),
                    ], rhs: 7)))
        // The row of the bound itself, v₁ − 3y ≤ 0: y has −3 + 1·3 = 0 and is not stored.
        // What is left is −t ≤ 0.
        let own = MIRCuts.substituteContinuous(MIRCuts.mirBases(row: 0, lp: lp)[0], x: point, lp: lp, vubs: vubs)
        #expect(
            own
                == ContinuousSubstitution(
                    integerColumns: [], integerCoefficients: [],
                    continuousTerms: [
                        .init(column: 0, coefficient: -1, kind: .variableUpperBound(binary: 1, bound: 3))
                    ], rhs: 0))
        // The flags handed in are the ones read: with every column called continuous, y and z
        // are measured from their bounds like the others (y* = 1 is at its upper bound 1,
        // z* = 2 is nearer to 0): −3y − 4z ≤ −7 gives 3t_y − 4t_z ≤ −7 + 3·1 + 4·0 = −4.
        let flagged = MIRCuts.substituteContinuous(
            MIRBase(columns: [1, 3], coefficients: [-3, -4], rhs: -7), x: point, lp: lp, vubs: [:],
            integer: [false, false, false, false])
        #expect(
            flagged
                == ContinuousSubstitution(
                    integerColumns: [], integerCoefficients: [],
                    continuousTerms: [
                        .init(column: 1, coefficient: 3, kind: .upperBound),
                        .init(column: 3, coefficient: -4, kind: .lowerBound),
                    ], rhs: -4))
    }

    // MARK: CUT-19.6: the integer columns

    /// A base of `lp` with both substitutions made at `point`.
    static func substituted(
        _ base: MIRBase, at point: [Double], lp: CompiledLP,
        vubs: [Int32: (binary: Int32, bound: Double)] = [:]
    ) -> SubstitutedRow? {
        MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: vubs).flatMap {
            MIRCuts.substituteIntegers($0, x: point, lp: lp)
        }
    }

    /// Row CUT-19.6: 3x + 2y ≤ 12.5 with x in [1, 4] at 3.6 and y in [0, 5] at 0.2.
    @Test func integerColumnsAreShiftedOrComplemented() {
        let lp = denseMIP(
            c: [0, 0], rows: [[3, 2]], rl: [-inf], ru: [12.5], xl: [1, 0], xu: [4, 5], integer: [0, 1])
        // x: 3.6 is 0.4 from 4 and 2.6 from 1: complemented, x = 4 − x̄, −3x̄, 12.5 − 3·4 = 0.5;
        // x̄ is at most 4 − 1 = 3. y: 0.2 from 0: shifted, y = 0 + ȳ, 2ȳ, 0.5 − 2·0 = 0.5; ȳ is
        // at most 5. So −3x̄ + 2ȳ ≤ 0.5 (`I8_example` of verification/lean/MIRSubstitution.lean).
        let row = Self.substituted(MIRCuts.mirBases(row: 0, lp: lp)[0], at: [3.6, 0.2], lp: lp)
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [
                        .init(column: 0, coefficient: -3, complemented: true, upper: 3),
                        .init(column: 1, coefficient: 2, complemented: false, upper: 5),
                    ], continuousTerms: [], rhs: 0.5))
        // A tie goes to the shift: x at 2.5 is 1.5 from both bounds: 3x̄, 12.5 − 3·1 = 9.5.
        let tie = Self.substituted(MIRCuts.mirBases(row: 0, lp: lp)[0], at: [2.5, 0.2], lp: lp)
        #expect(tie?.integerTerms.first == .init(column: 0, coefficient: 3, complemented: false, upper: 3))
        #expect(tie?.rhs == 9.5)
    }

    /// A column with one bound is measured from that one, wherever the point is, and its x̄
    /// has no upper bound; a column with none disqualifies the row.
    @Test func anIntegerColumnWithOneBoundIsMeasuredFromIt() {
        // Columns: 0 an integer in [2, +∞), 1 an integer in (−∞, 10], 2 a free integer.
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 1, 1]], rl: [-inf], ru: [50], xl: [2, -inf, -inf], xu: [inf, 10, inf],
            integer: [0, 1, 2])
        let point: [Double] = [1e6, -1e6, 0]
        // 3x ≤ 50 with x ≥ 2: x = 2 + x̄, 3x̄ ≤ 50 − 6 = 44.
        let lower = Self.substituted(MIRBase(columns: [0], coefficients: [3], rhs: 50), at: point, lp: lp)
        #expect(
            lower
                == SubstitutedRow(
                    integerTerms: [.init(column: 0, coefficient: 3, complemented: false, upper: inf)],
                    continuousTerms: [], rhs: 44))
        // 3x ≤ 50 with x ≤ 10: x = 10 − x̄, −3x̄ ≤ 50 − 30 = 20.
        let upper = Self.substituted(MIRBase(columns: [1], coefficients: [3], rhs: 50), at: point, lp: lp)
        #expect(
            upper
                == SubstitutedRow(
                    integerTerms: [.init(column: 1, coefficient: -3, complemented: true, upper: inf)],
                    continuousTerms: [], rhs: 20))
        #expect(Self.substituted(MIRBase(columns: [2], coefficients: [3], rhs: 50), at: point, lp: lp) == nil)
        #expect(Self.substituted(MIRBase(columns: [0, 1, 2], coefficients: [1, 1, 1], rhs: 50), at: point, lp: lp) == nil)
    }

    /// A bound of an integer column that is not an integer is rounded outward, so that x̄ is
    /// an integer and at least 0 at every integer point of the column.
    @Test func aFractionalBoundOfAnIntegerColumnIsRoundedOutward() {
        // x an integer in [0.5, 3.5]: its integer points are 1, 2, 3.
        let lp = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [7], xl: [0.5], xu: [3.5], integer: [0])
        let base = MIRCuts.mirBases(row: 0, lp: lp)[0]
        // At 0.6, nearer to the lower side: x = 0 + x̄ (⌊0.5⌋ = 0), 2x̄ ≤ 7; x̄ ≤ ⌈3.5⌉ − 0 = 4.
        let shifted = Self.substituted(base, at: [0.6], lp: lp)
        #expect(
            shifted
                == SubstitutedRow(
                    integerTerms: [.init(column: 0, coefficient: 2, complemented: false, upper: 4)],
                    continuousTerms: [], rhs: 7))
        // At 3.4: x = 4 − x̄ (⌈3.5⌉ = 4), −2x̄ ≤ 7 − 8 = −1.
        let complemented = Self.substituted(base, at: [3.4], lp: lp)
        #expect(
            complemented
                == SubstitutedRow(
                    integerTerms: [.init(column: 0, coefficient: -2, complemented: true, upper: 4)],
                    continuousTerms: [], rhs: -1))
        // At each integer point, 1, 2 and 3, either row has the slack of the base, 7 − 2x, and
        // x̄, measured from the rounded bound as the term says, is an integer in [0, upper].
        for value in [1.0, 2, 3] {
            for row in [shifted, complemented].compactMap({ $0 }) {
                #expect(Self.slack(of: row, at: [value], lp: lp) == 7 - 2 * value)
                let term = row.integerTerms[0]
                let xbar = term.complemented ? lp.xu[0].rounded(.up) - value : value - lp.xl[0].rounded(.down)
                #expect(xbar == xbar.rounded() && xbar >= 0 && xbar <= term.upper)
            }
        }
        // A lower bound of 3.0000000001 admits the integer 3 within a tolerance of 1e-9: the
        // shift is by 3, not by 4 (`I6_inward_rounding_loses`).
        let dirty = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [20], xl: [3.0000000001], xu: [8], integer: [0])
        let row = Self.substituted(MIRCuts.mirBases(row: 0, lp: dirty)[0], at: [3], lp: dirty)
        #expect(row?.integerTerms.first == .init(column: 0, coefficient: 2, complemented: false, upper: 5))
        #expect(row?.rhs == 14)
    }

    /// The slack of a substituted row at a point: `rhs − Σ a′·x̄ − Σ c′·t`, with x̄ and t read
    /// from the point as the terms say they are measured.
    static func slack(of row: SubstitutedRow, at x: [Double], lp: CompiledLP) -> Double {
        var activity = 0.0
        for term in row.integerTerms {
            let j = Int(term.column)
            let xbar = term.complemented ? lp.xu[j].rounded(.up) - x[j] : x[j] - lp.xl[j].rounded(.down)
            activity += term.coefficient * xbar
        }
        for term in row.continuousTerms {
            let j = Int(term.column)
            let t: Double
            switch term.kind {
            case .lowerBound: t = x[j] - lp.xl[j]
            case .upperBound: t = lp.xu[j] - x[j]
            case .variableUpperBound(let binary, let bound): t = bound * x[Int(binary)] - x[j]
            }
            activity += term.coefficient * t
        }
        return row.rhs - activity
    }

    /// Random model k of the slack test: row 0 is a ranged row over 5 to 8 columns of every
    /// kind (continuous with two bounds, with one, with a variable upper bound; integer with
    /// two bounds, some of them not integers, with one; binary), the rows after it are the
    /// variable upper bounds, and `point` is within the bounds and on or below each variable
    /// bound.
    static func substitutionCase(_ k: Int) -> (lp: CompiledLP, point: [Double]) {
        var rng = SeededGenerator(seed: UInt64(0x19_06_00 + k))
        let kinds = (0..<rng.integer(in: 5...8)).map { _ in rng.integer(in: 0...6) }
        let bounded = kinds.filter { $0 == 3 }.count        // columns with a variable upper bound
        let n = kinds.count + bounded                       // each has a binary of its own, after the others
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        var point = [Double](repeating: 0, count: n)
        var integer: [Int] = []
        var rows: [[Double]] = [[Double](repeating: 0, count: n)]
        var (rl, ru): ([Double], [Double]) = ([0], [0])
        var nextBinary = kinds.count
        for (j, kind) in kinds.enumerated() {
            rows[0][j] = rng.uniform(in: 0.5...9.5) * (rng.chance(0.5) ? 1 : -1)
            switch kind {
            case 0:     // continuous, two bounds
                xl[j] = rng.uniform(in: -5...5)
                xu[j] = xl[j] + rng.uniform(in: 0.5...6)
                point[j] = xl[j] + (xu[j] - xl[j]) * rng.uniform()
            case 1:     // continuous, a lower bound only
                xl[j] = rng.uniform(in: -5...5)
                xu[j] = inf
                point[j] = xl[j] + rng.uniform(in: 0...8)
            case 2:     // continuous, an upper bound only
                xl[j] = -inf
                xu[j] = rng.uniform(in: -5...5)
                point[j] = xu[j] - rng.uniform(in: 0...8)
            case 3:     // continuous in [0, +∞) with x ≤ u·y, y a binary of its own
                let (binary, u) = (nextBinary, rng.uniform(in: 0.5...9))
                nextBinary += 1
                xu[j] = inf
                integer.append(binary)
                point[binary] = rng.uniform()
                point[j] = rng.chance(0.6) ? u * point[binary] : 0.3 * (u * point[binary])
                var row = [Double](repeating: 0, count: n)
                row[j] = 1
                row[binary] = -u
                rows.append(row)
                rl.append(-inf)
                ru.append(0)
                if rng.chance(0.5) { rows[0][binary] = rng.uniform(in: -9.5...9.5) }
            case 4:     // integer, two bounds, one of them sometimes not an integer
                let low = rng.integer(in: -3...3)
                xl[j] = Double(low) + (rng.chance(0.2) ? 0.25 : 0)
                xu[j] = Double(low + rng.integer(in: 1...6)) - (rng.chance(0.2) ? 0.25 : 0)
                integer.append(j)
                point[j] = xl[j] + (xu[j] - xl[j]) * rng.uniform()
            case 5:     // integer, one bound
                integer.append(j)
                if rng.chance(0.5) {
                    xl[j] = Double(rng.integer(in: -3...3))
                    xu[j] = inf
                    point[j] = xl[j] + rng.uniform(in: 0...8)
                } else {
                    xl[j] = -inf
                    xu[j] = Double(rng.integer(in: -3...3))
                    point[j] = xu[j] - rng.uniform(in: 0...8)
                }
            default:    // binary
                integer.append(j)
                point[j] = rng.uniform()
            }
        }
        var activity = 0.0
        for j in 0..<n { activity += rows[0][j] * point[j] }
        rl[0] = activity - rng.uniform(in: 0...5)
        ru[0] = activity + rng.uniform(in: 0...5)
        let lp = denseMIP(
            c: [Double](repeating: 0, count: n), rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer.sorted())
        return (lp, point)
    }

    /// Row CUT-19.6: on 100 random rows, each on both sides, the substituted row has the slack
    /// of the base to 1e-9 (`S3_slack_kept`), at the point the substitution was made for and at
    /// a second point away from it; and at the first, which is within the bounds, every x̄ is
    /// within [0, upper] and every t is at least 0.
    @Test func substitutionPreservesTheSlack() {
        var seen: [String: Int] = [:]
        var rows = 0
        for k in 0..<100 {
            let (lp, point) = Self.substitutionCase(k)
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            let bases = MIRCuts.mirBases(row: 0, lp: lp)
            #expect(bases.count == 2, "case \(k)")
            for (side, base) in bases.enumerated() {
                var baseSlack = base.rhs
                for (t, column) in base.columns.enumerated() { baseSlack -= base.coefficients[t] * point[Int(column)] }
                guard let row = Self.substituted(base, at: point, lp: lp, vubs: vubs) else {
                    Issue.record("case \(k), side \(side): every column has a bound, and the row has no substituted form")
                    continue
                }
                rows += 1
                let slack = Self.slack(of: row, at: point, lp: lp)
                #expect(abs(slack - baseSlack) <= 1e-9, "case \(k), side \(side): \(slack) and \(baseSlack)")
                // And at a second point, which need not be one of the problem: the two slacks
                // are equal at every point. There a column on its variable bound at the first
                // point is off it, so the coefficient of its distance is read.
                var away = SeededGenerator(seed: UInt64(0x19_06_77_00 + 2 * k + side))
                let second = point.map { $0 + away.uniform(in: -3...3) }
                var secondBase = base.rhs
                for (t, column) in base.columns.enumerated() { secondBase -= base.coefficients[t] * second[Int(column)] }
                let secondSlack = Self.slack(of: row, at: second, lp: lp)
                #expect(
                    abs(secondSlack - secondBase) <= 1e-9,
                    "case \(k), side \(side), the second point: \(secondSlack) and \(secondBase)")
                // The point satisfies the base, with the margin the side was built with: at most 5.
                #expect(baseSlack >= -1e-9 && baseSlack <= 5 + 1e-9, "case \(k), side \(side): \(baseSlack)")
                for term in row.integerTerms {
                    let j = Int(term.column)
                    let xbar = term.complemented ? lp.xu[j].rounded(.up) - point[j] : point[j] - lp.xl[j].rounded(.down)
                    #expect(xbar >= 0 && xbar <= term.upper, "case \(k): x̄ of column \(j) is \(xbar) of \(term.upper)")
                    seen[term.complemented ? "complemented" : "shifted", default: 0] += 1
                    if term.upper == inf { seen["one bound", default: 0] += 1 }
                }
                for term in row.continuousTerms {
                    let j = Int(term.column)
                    switch term.kind {
                    case .lowerBound:
                        #expect(point[j] - lp.xl[j] >= 0)
                        seen["lower", default: 0] += 1
                    case .upperBound:
                        #expect(lp.xu[j] - point[j] >= 0)
                        seen["upper", default: 0] += 1
                    case .variableUpperBound(let binary, let bound):
                        #expect(bound * point[Int(binary)] - point[j] >= 0)
                        #expect(vubs[term.column]?.binary == binary && vubs[term.column]?.bound == bound)
                        seen["variable", default: 0] += 1
                    }
                }
            }
        }
        #expect(rows == 200)
        // Every kind of term is in the sample, many times.
        for kind in ["shifted", "complemented", "one bound", "lower", "upper", "variable"] {
            #expect(seen[kind, default: 0] >= 20, "\(kind): \(seen[kind, default: 0])")
        }
    }
}
