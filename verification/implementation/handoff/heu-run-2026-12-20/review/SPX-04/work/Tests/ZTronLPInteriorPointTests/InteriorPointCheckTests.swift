import Testing
import ZTronLPCore
@testable import ZTronLPInteriorPoint

/// min x + y subject to x + 2y ≥ 1 and 2x + y ≥ 1 inside ±box: optimum 2/3 at (1/3, 1/3), duals (1/3, 1/3).
private func twoRows(box: Double) -> CompiledLP {
    let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, 2), (1, 0, 2), (1, 1, 1)]
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, entries), c: [1, 1],
        xl: [-box, -box], xu: [box, box], rl: [1, 1], ru: [.infinity, .infinity])
}

private let third = 1.0 / 3

@Suite struct InteriorPointCheckTests {
    @Test func theOptimumWithItsDualsIsAccepted() {
        let check = InteriorPointCheck(twoRows(box: 10), x: [third, third], y: [third, third], tolerances: .default)
        #expect(check.rejection == nil, "\(check.rejection ?? "")")
        #expect(check.gap <= 1e-12)
    }

    @Test func aFeasiblePointThatIsNotOptimalIsRefusedByItsGap() {
        // Objective 2 at (1, 1); the duals still prove 2/3.
        let check = InteriorPointCheck(twoRows(box: 10), x: [1, 1], y: [third, third], tolerances: .default)
        #expect(abs(check.gap - 4.0 / 3) <= 1e-12)
        #expect(check.rejection?.contains("duality gap") == true)
    }

    /// Duals short of 1/3 by 1e-9 leave reduced costs of 3e-9, which are priced at −box. In a
    /// box of 1 the gap is 2e-9 + 6e-9, inside 1e-8·(1 + 2/3); in a box of 1e4 it is 6e-5.
    @Test func theSameDualsProveLessInsideALargerBox() {
        let y = [third - 1e-9, third - 1e-9]
        let small = InteriorPointCheck(twoRows(box: 1), x: [third, third], y: y, tolerances: .default)
        #expect(small.rejection == nil, "\(small.rejection ?? "")")
        let large = InteriorPointCheck(twoRows(box: 1e4), x: [third, third], y: y, tolerances: .default)
        #expect(abs(large.gap - 6e-5) <= 1e-6)
        #expect(large.rejection?.contains("duality gap") == true)
    }

    @Test func aDualThatPushesOnAMissingBoundIsRefused() {
        // Row 0 has no upper bound, so a negative dual proves nothing.
        let check = InteriorPointCheck(twoRows(box: 10), x: [third, third], y: [-third, third], tolerances: .default)
        #expect(check.rejection?.contains("wrong sign") == true)
        // A dual that is not a number proves nothing either.
        let nan = InteriorPointCheck(twoRows(box: 10), x: [third, third], y: [.nan, third], tolerances: .default)
        #expect(nan.rejection != nil)
    }
}
