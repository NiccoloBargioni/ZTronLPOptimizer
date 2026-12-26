// How a side that is nearly a whole number is read (repair of the finding
// `automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`, specification v0.2
// §13.17 item 62 (a)): as the whole activity that the rule for an incumbent of branch and bound
// admits, no longer with a snap of 1e-9. HiGHS 1.16 (gap 0, presolve on and off) answers beside
// the models: its tolerance on such a row is 1e-6. Since 2026-12-24 that is the tolerance here too,
// for a row's side (`SideReading.reach`, item 62 (l)); it was 1e-7. A column's bound has 1e-7 as before.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

private let inf = Double.infinity

/// A pure integer problem from dense rows; the cost is in the model's own sense.
private func problem(
    _ rows: [(coefficients: [Double], lower: Double, upper: Double)], xl: [Double], xu: [Double],
    cost: [Double], maximize: Bool = true
) -> CompiledLP {
    let n = xl.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, value) in row.coefficients.enumerated() where value != 0 { entries.append((i, j, value)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: maximize ? cost.map { -$0 } : cost,
        sense: maximize ? .maximize : .minimize, xl: xl, xu: xu, rl: rows.map { $0.lower }, ru: rows.map { $0.upper },
        integerColumns: (0..<n).map { Int32($0) })
}

/// The rule for incumbents (`IncumbentRule.admits`, which this target does not see) at a whole
/// point, written again: a bound within 1e-7 plus 1e4 units in the last place of it, a row
/// within 1e-6 · min(1, its largest coefficient), a hundred-thousandth less at activities up to 2, plus
/// a few units in the last place of the sizes of its terms. (Until 2026-12-24 a row had 1e-7 and 1e4 units.)
private func ruleAdmits(_ point: [Double], on lp: CompiledLP) -> Bool {
    let feasibility = Tolerances().primalFeasibility
    let roundoff = 1e4 * Double.ulpOfOne
    for j in 0..<lp.n {
        if point[j] < lp.xl[j] - (feasibility + roundoff * abs(lp.xl[j])) { return false }
        if point[j] > lp.xu[j] + (feasibility + roundoff * abs(lp.xu[j])) { return false }
    }
    for i in 0..<lp.m {
        var activity = 0.0, size = 0.0, largest = 0.0
        for p in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
            let term = lp.aT.values[p] * point[Int(lp.aT.rowIndex[p])]
            activity += term
            size += abs(term)
            largest = max(largest, abs(lp.aT.values[p]))
        }
        let slack = min(1e-6, 0.99999e-6 * max(1, abs(activity) - 1)) * min(1, largest) + 4 * Double.ulpOfOne * size
        if activity < lp.rl[i] - slack || activity > lp.ru[i] + slack { return false }
    }
    return true
}

@Suite struct SideReadingTests {
    /// Two integer columns in 0...5 and the row `scale·(x + y)` against its side, max x + 2y.
    private func pair(_ coefficient: Double, _ lower: Double, _ upper: Double, maximize: Bool = true) -> CompiledLP {
        problem([([coefficient, coefficient], lower, upper)], xl: [0, 0], xu: [5, 5], cost: [1, 2], maximize: maximize)
    }

    private let strategies = [CPSAT(deterministic: true), CPSAT(lpPropagator: false, deterministic: true)]

    // MARK: The defect

    /// The healthy side of the guard: a model with a point that the rule for incumbents admits
    /// is not infeasible, and its optimum is that point. HiGHS: 10, 10, 5 at each of them, but for the
    /// last as ≥ (7 with its presolve, 5 without). The second line was infeasible, 8 and 7 until 2026-12-24,
    /// when a row's side was read within 1e-7.
    @Test(arguments: [
        (1.0, 4e-9), (1.0, 5e-8), (1.0, 9e-8), (0.1, 5e-9), (0.1, 9e-9), (0.25, 2e-8), (3.0, 9e-8), (37.3, 9e-8),
        (1.0, 1.1e-7), (1.0, 2e-7), (0.1, 1.2e-8), (0.25, 3e-8), (3.0, 2e-7), (37.3, 1.2e-7), (37.3, 1e-6),
    ])
    func aSideWithinTheRuleForIncumbentsKeepsItsPoint(_ coefficient: Double, _ miss: Double) async throws {
        let side = 5 * coefficient
        for strategy in strategies {
            let equation = try await strategy.solve(pair(coefficient, side - miss, side - miss))
            #expect(equation.status == .optimal && equation.objectiveValue == 10, "=: \(equation.status)")
            let below = try await strategy.solve(pair(coefficient, -inf, side - miss))
            #expect(below.status == .optimal && below.objectiveValue == 10, "<=: \(String(describing: below.objectiveValue))")
            let above = try await strategy.solve(pair(coefficient, side + miss, inf, maximize: false))
            #expect(above.status == .optimal && above.objectiveValue == 5, ">=: \(String(describing: above.objectiveValue))")
        }
    }

    /// The other side: no point of the model is within the rule's allowance, and it stays
    /// infeasible; as an inequality it stays at the next activity. Exact arithmetic says
    /// infeasible, 8 and 7 for all of them, and so does HiGHS 1.16.1 with its presolve, but for the
    /// equations with 0.1 and 0.25 (10; without its presolve it has a point for these two rows as
    /// inequalities and for 37.3). Until 2026-12-24 seven misses of a tenth of these stood here: 1.1e-7 and
    /// 2e-7 for 1, 1.2e-8 for 0.1, 3e-8 for 0.25, 2e-7 for 3, 1.2e-7 and 1e-6 for 37.3. HiGHS has a point
    /// there, and they stand above now.
    @Test(arguments: [(1.0, 1.1e-6), (1.0, 2e-6), (1.0, 1e-5), (0.1, 1.2e-7), (0.25, 3e-7), (3.0, 2e-6), (37.3, 1.2e-6), (37.3, 1e-5)])
    func aSideBeyondTheRuleForIncumbentsStaysInfeasible(_ coefficient: Double, _ miss: Double) async throws {
        let side = 5 * coefficient
        for strategy in strategies {
            #expect(try await strategy.solve(pair(coefficient, side - miss, side - miss)).status == .infeasible)
            #expect(try await strategy.solve(pair(coefficient, -inf, side - miss)).objectiveValue == 8)
            #expect(try await strategy.solve(pair(coefficient, side + miss, inf, maximize: false)).objectiveValue == 7)
        }
    }

    /// On 400 random models of one to three columns, with sides 1e-10 to 1e-4 off a whole
    /// activity, whole coefficients and decimals: the points CP-SAT searches are the whole points
    /// that the rule admits, no more and no less. (Before, on 600 such models CP-SAT's answer was
    /// not the best of them on 85.)
    @Test func theSearchedPointsAreTheOnesTheRuleAdmits() throws {
        var rng = SeededGenerator(seed: 0x51DE_0001)
        var wrong: [String] = []
        for _ in 0..<400 {
            let n = rng.integer(in: 1...3)
            let unit = [1.0, 1, 1, 10, 100, 4][rng.integer(in: 0...5)]
            let xl = (0..<n).map { _ in Double(rng.integer(in: -3...1)) }
            var xu = xl.map { $0 + Double(rng.integer(in: 1...4)) }
            func near(_ whole: Double) -> Double {
                let distance = pow(10, -10 + 6 * rng.uniform())
                return rng.chance(0.85) ? whole + (rng.chance(0.5) ? distance : -distance) : whole
            }
            var rows: [(coefficients: [Double], lower: Double, upper: Double)] = []
            for _ in 0..<rng.integer(in: 1...2) {
                var whole = (0..<n).map { _ in rng.integer(in: -9...9) }
                if whole.allSatisfy({ $0 == 0 }) { whole[0] = 1 }
                let at = (0..<n).map { rng.integer(in: Int(xl[$0])...Int(xu[$0])) }
                let side = near(Double(zip(whole, at).reduce(0) { $0 + $1.0 * $1.1 }) / unit)
                let kind = rng.integer(in: 0...2)
                rows.append((whole.map { Double($0) / unit }, kind == 0 ? -inf : side, kind == 1 ? inf : side))
            }
            if rng.chance(0.3) { xu[n - 1] = near(xu[n - 1]) }
            let lp = problem(rows, xl: xl, xu: xu, cost: [Double](repeating: 0, count: n))
            let model = try CPModel(lp)
            // Every whole point of the box and one beyond it on each side.
            let low = xl.map { Int($0) - 1 }
            let count = (0..<n).map { Int(xu[$0].rounded(.up)) + 1 - low[$0] + 1 }
            for code in 0..<count.reduce(1, *) {
                var rest = code
                var point: [Double] = []
                for j in 0..<n {
                    point.append(Double(low[j] + rest % count[j]))
                    rest /= count[j]
                }
                let searched = model.infeasibleReason == nil && model.isSatisfied(by: point.map { Int64($0) })
                if searched != ruleAdmits(point, on: lp) { wrong.append("\(rows) xl \(xl) xu \(xu) at \(point): searched \(searched)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(3))")
    }

    // MARK: Control

    /// The twin of `BoundConversionTests.smallBoundsAndSidesRoundAsBefore`, whose line for the
    /// side 2.99999999 (1e-8 short of 3, read as 2) is what the finding is about: the rule for
    /// incumbents admits the activity 3 there. Everything else reads as before.
    @Test func smallBoundsAndSidesAreReadByTheRule() throws {
        func side(_ coefficients: [Double], _ lower: Double, _ upper: Double, xu: Double) throws -> [Int64] {
            let n = coefficients.count
            let lp = problem(
                [(coefficients, lower, upper)], xl: [Double](repeating: 0, count: n),
                xu: [Double](repeating: xu, count: n), cost: [Double](repeating: 0, count: n))
            return try CPModel(lp).linRHS
        }
        #expect(try side([1, 1, 1], -inf, 2.9999999999, xu: 3) == [3])
        #expect(try side([1, 1, 1], -inf, 2.99999999, xu: 3) == [3])      // was [2]
        #expect(try side([1, 1, 1], -inf, 2.99999991, xu: 3) == [3])      // was [2]
        #expect(try side([1, 1, 1], -inf, 2.9999998, xu: 3) == [3])       // 2e-7 short of 3; was [2] with 1e-7 (HiGHS 3)
        #expect(try side([1, 1, 1], -inf, 2.999998, xu: 3) == [2])        // 2e-6 short of 3
        #expect(try side([2, 2], 3, inf, xu: 3) == [-2])
        #expect(try side([0.1, 0.1], -inf, 0.7, xu: 10) == [7])
        #expect(try side([0.1, 0.1], 0.7, inf, xu: 10) == [-7])
        #expect(try side([0.1, 0.1], -inf, 0.699999991, xu: 10) == [7])   // 9e-9, where a tenth of 1e-7 is allowed
        #expect(try side([0.1, 0.1], -inf, 0.69999998, xu: 10) == [7])    // 2e-8 short of 0.7; was [6] with 1e-8
        #expect(try side([0.1, 0.1], -inf, 0.6999998, xu: 10) == [6])     // 2e-7, where a tenth of 1e-6 is allowed
        let columns = try CPModel(problem([], xl: [0.5, -2.5, 2.00000005], xu: [3.7, 2.2, 4.99999995], cost: [0, 0, 0]))
        #expect(columns.lower == [1, -2, 2])
        #expect(columns.upper == [3, 2, 5])
    }

    /// 1e-6 is what a side forgives here: 10⁸ − 5e-7 is 10⁸ (HiGHS: 100000000), 10⁸ − 1e-5 is not (HiGHS:
    /// infeasible), and a whole side never moves. A column's bound has 1e-7 and an allowance for rounding that
    /// grows with it and stops at 1e-6.
    @Test func largeSidesAreReadWithinAMillionthAndWholeOnesStay() throws {
        func read(_ side: Double) throws -> Int64 {
            // Bounds that every side here cuts: a row that no point reaches is dropped.
            try #require(CPModel(problem([([1, 1], -inf, side)], xl: [0, 0], xu: [4e15, 4e15], cost: [0, 0])).linRHS.first)
        }
        #expect(try read(1e8 - 5e-7) == 100_000_000)
        #expect(try read(1e8 - 1e-5) == 99_999_999)
        #expect(try read(1e12 + 0.5) == 1_000_000_000_000)
        for whole in [1e8, 1e12, 1e15, 4_503_599_627_370_497] { #expect(try read(whole) == Int64(whole)) }
        #expect(try CPModel(problem([], xl: [0], xu: [1e6 + 5 - 9e-7], cost: [0])).upper == [1_000_005])
        #expect(try CPModel(problem([], xl: [0], xu: [1e6 + 5 - 1.5e-6], cost: [0])).upper == [1_000_004])
    }

    /// From 2⁵³ on nothing is read otherwise than before in a row without a common divisor, and a side
    /// beyond Int64 saturates before the row's divisor is taken out, not after: divided, the limit would be a side
    /// of its own, 2⁴⁰ for 2²³·x + 2²⁴·y ≥ 2⁶⁴ − 2²⁴ where the side is 2⁴¹ − 2 (README, N-2). Since 2026-12-24 a side
    /// within two units in the last place of the next multiple of the divisor, and less than half a divisor from it,
    /// is that multiple (it was the one below): 2⁵³ for a divisor of 3 is 2⁵³ + 1.
    @Test func sidesBeyondTheExactRangeAreReadAsBefore() {
        func read(_ side: Double, _ scale: Double, _ divisor: Int64) -> Int64 {
            let (whole, below) = (CPModel.scaledFloor(side, scale: scale), CPModel.scaledFloor(side, scale: scale, divisor: divisor))
            guard whole != .max, whole != .min else { return below }
            let (next, overflow) = (below + 1).multipliedReportingOverflow(by: divisor)
            guard !overflow else { return below }
            let rounding = (scale > 1 ? 4 : 2) * Double.ulpOfOne * abs(Double(next))
            return Double(next - whole) <= min(rounding, 0.49 * Double(divisor)) ? below + 1 : below
        }
        var moved = 0
        let sides = [9_007_199_254_740_992, 9_007_199_254_740_994.0, 1e16, 4e18, 9.3e18, 1.8446744073692774e19, 1e25, 1e300, inf, .nan]
        for bound in sides {
            for side in [bound, -bound] {
                for scale in [1.0, 10, 1e6] {
                    for divisor in [Int64(1), 2, 3, 8, 1 << 23] {
                        let expected = divisor == 1 ? CPModel.scaledFloor(side, scale: scale) : read(side, scale, divisor)
                        if expected != CPModel.scaledFloor(side, scale: scale, divisor: divisor) { moved += 1 }
                        #expect(
                            CPModel.wholeSide(side, scale: scale, largest: 1, divisor: divisor) == expected,
                            "\(side) · \(scale) / \(divisor)")
                    }
                }
            }
        }
        #expect(moved > 0 && moved < 60, "the premise: \(moved) sides of 300 are read otherwise than their floor")
        #expect(CPModel.wholeSide(9_007_199_254_740_992, scale: 1, largest: 3, divisor: 3) == 3_002_399_751_580_331)
        #expect(CPModel.wholeSide(-1.8446744073692774e19, scale: 1, largest: 1, divisor: 1 << 23) == .min)
        #expect(CPModel.wholeSide(1.8446744073692774e19, scale: 1, largest: 1, divisor: 1 << 23) == .max)
    }

    /// Two sides without a whole activity between them are found when the model is loaded; two
    /// with one are not. The first is `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`.
    @Test func aRowWithoutAWholeActivityBetweenItsSidesIsInfeasibleAtLoad() throws {
        let ones = [Double](repeating: 1, count: 40)
        let twos = [Double](repeating: 2, count: 40)
        func reason(_ row: [Double], _ lower: Double, _ upper: Double) throws -> String? {
            try CPModel(problem([(row, lower, upper)], xl: ones.map { _ in 0 }, xu: ones, cost: ones)).infeasibleReason
        }
        #expect(try reason(twos, 41, 41) != nil)
        #expect(try reason(ones, 20.2, 20.8) != nil)
        #expect(try reason(ones, 20 - 2e-6, 20 - 2e-6) != nil)
        #expect(try reason(ones, 20 - 2e-7, 20 - 2e-7) == nil)      // was != nil with 1e-7 (HiGHS 20)
        #expect(try reason(twos, 40, 40) == nil)
        #expect(try reason(twos, 39, 41) == nil)
        #expect(try reason(ones, 20 - 9e-8, 20 - 9e-8) == nil)
    }

    /// A row without variables has the activity 0 and is held to the same rule.
    @Test func aRowWithoutVariablesIsHeldToTheSameRule() throws {
        func reason(_ lower: Double, _ upper: Double) throws -> String? {
            try CPModel(problem([([0], lower, upper)], xl: [0], xu: [1], cost: [1])).infeasibleReason
        }
        #expect(try reason(5e-8, inf) == nil)
        #expect(try reason(-inf, -5e-8) == nil)
        #expect(try reason(2e-7, inf) != nil)
        #expect(try reason(-inf, -2e-7) != nil)
    }
}

/// `CPSAT.withWholeSides`: one model for the two members of the integer portfolio.
@Suite struct WholeSidesTests {
    /// What nobody reads in two ways is not touched: no copy is made.
    @Test func aModelWhoseSidesAreWholeOrFarFromItIsLeftAlone() {
        let row = ([1.0, 1, 1], -inf, 10.0)
        #expect(CPSAT.withWholeSides(problem([row], xl: [0, 0, 0], xu: [5, 5, 5], cost: [1, 1, 1])) == nil)
        #expect(CPSAT.withWholeSides(problem([([1, 1], 1.5, 4.5)], xl: [0, 0], xu: [5, 5], cost: [1, 1])) == nil)
        #expect(CPSAT.withWholeSides(problem([([0.1, 0.1], 0.3, 0.7)], xl: [0, 0], xu: [5, 5], cost: [1, 1])) == nil)
        #expect(CPSAT.withWholeSides(problem([([0.25, 0.75], -inf, 2.25)], xl: [0, 0], xu: [5, 5], cost: [1, 1])) == nil)
        #expect(CPSAT.withWholeSides(problem([], xl: [0.2, -2.5], xu: [0.8, 3.4], cost: [1, 1])) == nil)
        #expect(CPSAT.withWholeSides(problem([([1, 1], 1e12 + 1, inf)], xl: [0, 0], xu: [1e13, 1e13], cost: [1, 1])) == nil)
    }

    /// A side in doubt becomes the whole activity that CP-SAT reads, up or down.
    @Test func aSideInDoubtBecomesTheActivityItIsReadAs() throws {
        func sides(_ row: [Double], _ lower: Double, _ upper: Double) throws -> [Double] {
            let moved = try #require(CPSAT.withWholeSides(problem([(row, lower, upper)], xl: [0, 0], xu: [2e8, 2e8], cost: [1, 1])))
            #expect(CPSAT.withWholeSides(moved) == nil, "the result is one that is left alone")
            return [moved.rl[0], moved.ru[0]]
        }
        #expect(try sides([1, 1], 5 - 4e-9, 5 - 4e-9) == [5, 5])
        #expect(try sides([1, 1], 5 - 2e-7, 5 - 2e-7) == [5, 5])     // was [5, 4] with 1e-7 (HiGHS 10)
        #expect(try sides([1, 1], 5 - 2e-6, 5 - 2e-6) == [5, 4])     // they cross: infeasible for both
        #expect(try sides([1, 1], -inf, 5 + 2e-7) == [-inf, 5])
        #expect(try sides([1, 1], 1e8 - 5e-7, 1e8 - 5e-7) == [1e8, 1e8])
        #expect(try sides([0.1, 0.1], 0.5 - 9e-9, 0.5 - 9e-9) == [0.5, 0.5])
        #expect(try sides([0.1, 0.1], -inf, 0.5 - 2e-8) == [-inf, 0.5])     // was [-inf, 0.4] with 1e-8 (HiGHS 10)
        #expect(try sides([0.1, 0.1], -inf, 0.5 - 2e-7) == [-inf, 0.4])
        #expect(try sides([37.3, 37.3], 186.5 - 1e-6, inf) == [186.5, inf])
        let columns = try #require(CPSAT.withWholeSides(problem([], xl: [2 + 4e-9, 2 + 2e-7], xu: [5 - 4e-9, 5 - 2e-7], cost: [1, 1])))
        #expect(columns.xl == [2, 3])
        #expect(columns.xu == [5, 4])
    }

    /// The two models have the same points for CP-SAT, on random sides in doubt.
    @Test func theModelWithWholeSidesHasTheSamePoints() throws {
        var rng = SeededGenerator(seed: 0x51DE_0002)
        for _ in 0..<200 {
            let unit = [1.0, 10, 100][rng.integer(in: 0...2)]
            let row = (0..<2).map { _ in Double(rng.integer(in: 1...9)) / unit }
            let whole = Double(rng.integer(in: 1...40)) / unit
            let side = whole + (rng.chance(0.5) ? 1 : -1) * pow(10, -10 + 4 * rng.uniform())
            let equation = rng.chance(0.5)
            let lp = problem([(row, equation ? side : -inf, side)], xl: [0, 0], xu: [5, 5], cost: [1, 1])
            guard let moved = CPSAT.withWholeSides(lp) else { continue }
            let before = try CPModel(lp)
            let after = try CPModel(moved)
            #expect(before.linRHS == after.linRHS && before.lower == after.lower && before.upper == after.upper)
            #expect((before.infeasibleReason == nil) == (after.infeasibleReason == nil))
        }
    }
}
