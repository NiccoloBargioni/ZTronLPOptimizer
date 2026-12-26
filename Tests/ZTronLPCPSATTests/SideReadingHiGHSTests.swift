// How CP-SAT reads a side of a row (repair of 2026-12-24, specification v0.2 §13.17 item 62 (l) and the finding
// `aSideThatWasComputedAtALargerSizeKeepsItsPoints` of ZTronLPBranchAndBoundTests): the whole multiple of the row's
// divisor next beyond the side counts as on it within 1e-6 · min(1, largest coefficient) or two units in the last
// place, less than half a divisor. The same table and family stand in the tests of the other two places.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

private let inf = Double.infinity

/// max cost·x over integer columns in 0…high with one row.
private func model(_ row: [Double], _ lower: Double, _ upper: Double, cost: [Double], high: Double) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: row.count, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
        c: cost.map { -$0 }, sense: .maximize, xl: row.map { _ in 0 }, xu: row.map { _ in high }, rl: [lower], ru: [upper],
        integerColumns: row.indices.map { Int32($0) })
}

@Suite struct SideReadingHiGHSTests {
    /// Coefficient, side, and the best z that HiGHS 1.16.1 answers for max z over 0…9.
    static let table: [(coefficient: Double, side: Double, highs: Double)] = [
        (1, 3.9999995, 4), (1, 3.999998, 3), (1, 3.99999, 3), (1000, 3999.9999995, 4), (1000, 3999.99992, 3),
        (1e6, 3_999_999.5, 3), (37.3, 149.199999, 4), (37.3, 149.19999, 3), (50_000_005, 200_000_019.9999995, 4),
        (50_000_005, 200_000_019.99999, 3), (50_000_005, 200_000_019, 3),
    ]

    @Test func cpsatReadsASideAsHiGHSDoes() async throws {
        for (a, side, highs) in Self.table {
            for strategy in [CPSAT(deterministic: true), CPSAT(lpPropagator: false, deterministic: true)] {
                let upper = try await strategy.solve(model([a], -inf, side, cost: [1], high: 9))
                print("SIDE-READING CP-SAT \(a) z <= \(side): \(upper.status) \(upper.objectiveValue ?? .nan), HiGHS \(highs)")
                #expect(upper.status == .optimal && upper.objectiveValue == highs, "\(a) z <= \(side): \(upper.objectiveValue ?? .nan)")
                let lower = try await strategy.solve(model([-a], -side, inf, cost: [1], high: 9))
                #expect(lower.status == .optimal && lower.objectiveValue == highs, "\(-a) z >= \(-side): \(lower.objectiveValue ?? .nan)")
                let equation = try await strategy.solve(model([a, a], side, side, cost: [1, 2], high: 9))
                #expect(
                    highs == 4 ? equation.objectiveValue == 8 : equation.status == .infeasible,
                    "\(a) (x + y) = \(side): \(equation.status) \(equation.objectiveValue ?? .nan)")
            }
        }
    }

    /// Shares of 10⁴ steps of 10³ to 10¹⁴ as a double multiplies them, up to activities of 2·10¹⁸: the optimum is the
    /// share, on whichever side of it the product falls. Before the repair a side of 2³³ or more that fell below it lost
    /// the point.
    @Test func aComputedSideKeepsItsPointsAtEverySize() async throws {
        var below = 0
        for power in 3...14 {
            let weight = (0..<power).reduce(1.0) { value, _ in value * 10 }
            for share in [0.57, 0.29, 0.07, 0.35, 0.83] {
                let side = share * (weight * 1e4)
                let steps = (share * 1e4).rounded()
                if side < steps * weight { below += 1 }
                for lower in [-inf, side] {
                    let lp = model([weight, weight], lower, side, cost: [1, 1], high: 10_000)
                    let answer = try await CPSAT(deterministic: true).solve(lp)
                    #expect(
                        answer.status == .optimal && answer.objectiveValue == steps,
                        "\(share) of 1e\(power + 4) from \(lower): \(answer.status) \(answer.objectiveValue ?? .nan)")
                }
            }
        }
        #expect(below >= 5, "the premise: \(below) sides below their activity")
    }

    /// The other side of the guard: a side on a multiple of the divisor is that multiple at every size, one that is short
    /// of it by more than two units in the last place or by half a divisor is the multiple below, and so is a side that
    /// lies three quarters of a divisor below.
    @Test func aWholeMultipleStaysAndAFurtherSideFallsBack() {
        for power in 0...17 {
            let divisor = (0..<power).reduce(Int64(1)) { value, _ in value * 10 }
            for steps in [Int64(1), 13, 57] where power < 17 || steps < 57 {
                for sign in [Int64(1), -1] {
                    let whole = sign * steps * divisor
                    let side = Double(whole)
                    #expect(CPModel.wholeSide(side, scale: 1, largest: Double(divisor), divisor: divisor) == sign * steps, "\(whole)")
                    // Eight units in the last place, half a divisor and three quarters of it, where they are apart.
                    for short in [8 * side.ulp, Double(divisor) / 2, Double(divisor) * 0.75]
                    where short <= Double(divisor) * 0.75 && short >= max(4 * side.ulp, 1e-5) {
                        #expect(
                            CPModel.wholeSide(side - short, scale: 1, largest: Double(divisor), divisor: divisor) == sign * steps - 1,
                            "\(whole) - \(short)")
                    }
                }
            }
        }
    }

    /// From 2⁵³ on, in the row's whole units: the reading of `sidesBeyondTheExactRangeAreReadAsBefore`, checked by whole
    /// numbers alone. The next multiple is read where it lies within two units of 2⁻⁵² of its size and less than half a
    /// divisor beyond the side, and nothing else is read otherwise than by `scaledFloor`.
    @Test func beyondTheExactRangeOnlyTheRoundingOfTheSideIsForgiven() throws {
        var forgiven = 0
        for steps in [Int64(9_007_199_254), 5_700_000_001, 123_456_789_012, 3_002_399_751_580_331, 9_007_199_254_740_993] {
            for divisor in [Int64(1), 3, 8, 1 << 23, 10_000_000] {
                guard steps <= (1 << 61) / divisor, steps * divisor >= 1 << 53 else { continue }
                let activity = steps * divisor
                for units in 0...8 {
                    for sign in [1.0, -1] {
                        var side = sign * Double(activity)
                        for _ in 0..<units { side = side.nextDown }
                        let whole = try #require(Int64(exactly: side))
                        let floor = CPModel.scaledFloor(side, scale: 1, divisor: divisor)
                        let miss = (floor + 1) * divisor - whole
                        let allowed = min(2 * Double.ulpOfOne * Double(abs((floor + 1) * divisor)), 0.49 * Double(divisor))
                        let expected = Double(miss) <= allowed ? floor + 1 : floor
                        if expected != floor { forgiven += 1 }
                        #expect(
                            CPModel.wholeSide(side, scale: 1, largest: Double(divisor), divisor: divisor) == expected,
                            "\(whole) / \(divisor): \(miss) short")
                    }
                }
            }
        }
        #expect(forgiven >= 10, "the premise: \(forgiven)")
    }
}
