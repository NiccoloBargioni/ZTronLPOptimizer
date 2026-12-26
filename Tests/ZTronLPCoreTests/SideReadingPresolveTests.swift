// How rule M3 of the presolve reads a side of a row of integer columns (repair of 2026-12-24 of the finding
// `ReviewPRE23FindingTests/atLargeValuesTheSnapReadsABoundAsTheOtherRulesDo` and its twin in the search,
// specification v0.2 §13.17 item 62 (l)): the multiple of the row's step next beyond the side counts as on it within
// 1e-6 · min(1, largest coefficient) or two units in the last place, less than half a step. M3 then leaves the side as it
// is and says nothing of the model; a side further off is rounded inward, and an equation there has no point. M3 also
// leaves a side alone that is short of a multiple by 1e-7 of the model's unit or a billionth of a step, as it always has.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct SideReadingPresolveTests {
    /// One row over integer columns in 0…high, presolved by M3 alone.
    static func presolved(_ row: [Double], _ lower: Double, _ upper: Double, high: Double) -> Presolve {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: row.count, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
            c: row.map { _ in 0 }, xl: row.map { _ in 0 }, xu: row.map { _ in high }, rl: [lower], ru: [upper],
            integerColumns: row.indices.map { Int32($0) })
        return Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
    }

    static func isInfeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// The sides of the table of HiGHS that M3 reads (its coefficients are whole; 37.3 is no multiple of a tenth as a
    /// double, and M3 leaves such a row alone): where HiGHS answers 4 the side stays and the equation is not infeasible,
    /// where it answers 3 the side is rounded to three steps and the equation has no point. One side of the latter is left
    /// to the search: 200000019.99999 is short of four steps by less than a billionth of one.
    @Test func integerRowsReadASideAsHiGHSDoes() {
        let table: [(coefficient: Double, side: Double, highs: Double)] = [
            (1, 3.9999995, 4), (1, 3.999998, 3), (1, 3.99999, 3), (1000, 3999.9999995, 4), (1000, 3999.99992, 3),
            (1e6, 3_999_999.5, 3), (50_000_005, 200_000_019.9999995, 4), (50_000_005, 200_000_019.99999, 3),
            (50_000_005, 200_000_019, 3),
        ]
        for (a, side, highs) in table {
            let isLeft = highs == 4 || 4 * a - side <= 1e-9 * a
            let upper = Self.presolved([a], -inf, side, high: 9).reduced.ru[0]
            print("SIDE-READING M3 \(a) z <= \(side): \(upper), HiGHS \(highs)")
            #expect(upper == (isLeft ? side : 3 * a), "\(a) z <= \(side): \(upper)")
            let lower = Self.presolved([-a], -side, inf, high: 9).reduced.rl[0]
            #expect(lower == (isLeft ? -side : -3 * a), "\(-a) z >= \(-side): \(lower)")
            #expect(Self.isInfeasible(Self.presolved([a, a], side, side, high: 9)) != isLeft, "\(a) (x + y) = \(side)")
        }
        #expect(Self.presolved([37.3], -inf, 149.19999, high: 9).reduced.ru[0] == 149.19999)
    }

    /// A side that a double multiplied falls beside its activity by a unit in the last place: it stays, at every size,
    /// where before the repair a unit of more than 1e-7 made the equation infeasible.
    @Test func aComputedSideIsNoContradiction() {
        var below = 0
        for power in 6...14 {
            let all = (0..<power).reduce(1.0) { value, _ in value * 10 }
            for weight in [1.0, 10, 1000, 1e6] where weight * 100 <= all {
                for share in [0.57, 0.29, 0.07, 0.35, 0.83] {
                    let side = share * all
                    let activity = (share * 100).rounded() * (all / 100)
                    if side < activity { below += 1 }
                    let equation = Self.presolved([weight, weight], side, side, high: 1e14)
                    #expect(!Self.isInfeasible(equation), "\(share) of 1e\(power) in steps of \(weight)")
                    #expect(Self.presolved([weight, weight], -inf, side, high: 1e14).reduced.ru[0] == side, "\(side), steps of \(weight)")
                }
            }
        }
        #expect(below >= 5, "the premise: \(below) sides below their activity")
    }

    /// The other side of the guard: a side on a multiple stays, and an equation that is short of one by more than the
    /// reading has no point, at every size.
    @Test func aSideFurtherOffIsStillRounded() {
        for power in 0...13 {
            let weight = (0..<power).reduce(1.0) { value, _ in value * 10 }
            #expect(!Self.isInfeasible(Self.presolved([weight, weight], 57 * weight, 57 * weight, high: 1e4)), "1e\(power)")
            #expect(Self.presolved([weight, weight], -inf, 57 * weight, high: 1e4).reduced.ru[0] == 57 * weight)
            // Off by the most of two billionths of a step (M3 forgives one), 2e-6 and 8 units in the last place.
            let short = max(2e-9 * weight, 2e-6, 8 * (57 * weight).ulp)
            guard short < weight / 2 else { continue }
            #expect(Self.isInfeasible(Self.presolved([weight, weight], 57 * weight - short, 57 * weight - short, high: 1e4)), "1e\(power) - \(short)")
            #expect(Self.presolved([weight, weight], -inf, 57 * weight - short, high: 1e4).reduced.ru[0] == 56 * weight, "1e\(power) - \(short)")
        }
    }
}
