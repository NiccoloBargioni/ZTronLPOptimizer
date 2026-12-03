import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

// `InteriorPoint.unexplainedViolation(at:of:)` decides whether an interior point may be called
// a solution of the problem as given. Every expected value below is computed by hand.

private let inf = Double.infinity

/// x + y in [rl0, ru0] and x − y in [rl1, ru1], with 0 <= x <= 4 and y >= 0.
private func twoRows(rl: [Double], ru: [Double]) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, -1)]), c: [1, 1],
        xl: [0, 0], xu: [4, inf], rl: rl, ru: ru)
}

@Suite struct UnexplainedViolationTests {
    let strategy = InteriorPoint()

    @Test func aFeasiblePointHasNone() {
        let lp = twoRows(rl: [3, -inf], ru: [3, 1])
        #expect(strategy.unexplainedViolation(at: [2, 1], of: lp) == 0)
        // Within the tolerance of 1e-7: both rows are missed by 5e-8.
        #expect(strategy.unexplainedViolation(at: [2 + 5e-8, 1], of: lp) == 0)
        // Bounds missed by 2e-8, rows free.
        let free = twoRows(rl: [-inf, -inf], ru: [inf, inf])
        #expect(strategy.unexplainedViolation(at: [4 + 2e-8, -2e-8], of: free) == 0)
    }

    @Test func aViolatedBoundOrRowIsReportedWithItsSize() {
        let free = twoRows(rl: [-inf, -inf], ru: [inf, inf])
        #expect(strategy.unexplainedViolation(at: [4.5, -1.5], of: free) == 1.5)   // x above 4 by 0.5, y below 0 by 1.5
        let lp = twoRows(rl: [3, -inf], ru: [3, 1])
        #expect(strategy.unexplainedViolation(at: [1, 1], of: lp) == 1)            // x + y = 2, 1 short of 3
        #expect(strategy.unexplainedViolation(at: [3, 0], of: lp) == 2)            // x − y = 3, 2 above 1
    }

    /// The point finding A3-01 was returned with: both rows of an infeasible pair missed by 0.5.
    @Test func halfAUnitIsNotExplainedByRightHandSidesOfAHundredMillion() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [inf, inf], rl: [1e8, 1e8 + 1], ru: [1e8, 1e8 + 1])
        #expect(strategy.unexplainedViolation(at: [50_000_000.25, 50_000_000.25], of: lp) == 0.5)
        // What rounding can do to a sum of two terms of 5e7 is allowed: 2·ε·1e8 = 4.4e-8 on top
        // of the tolerance. A miss of 1.19e-7 passes there and one of 1.2e-7 fails in a small row.
        let one = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [inf, inf], rl: [1e8], ru: [1e8])
        let above = 50_000_000 + 6e-8
        #expect(above + above - 1e8 > 1e-7)
        #expect(strategy.unexplainedViolation(at: [above, above], of: one) == 0)
        let small = twoRows(rl: [3, -inf], ru: [3, inf])
        #expect(strategy.unexplainedViolation(at: [2 + 1.2e-7, 1], of: small) > 1e-7)
    }

    /// The allowance is each row's own: a row with terms of 1e9 hides nothing in a unit row.
    @Test func aLargeRowDoesNotHideAViolationInASmallOne() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, [(0, 0, 1), (1, 1, 1), (1, 2, 1)]), c: [1, 1, 1],
            xl: [0, 0, 0], xu: [inf, inf, inf], rl: [1e9, 1], ru: [inf, inf])
        #expect(strategy.unexplainedViolation(at: [1e9, 0.5, 0.25], of: lp) == 0.25)
    }

    @Test func whatIsNotANumberOrDoesNotFitIsAViolation() {
        let lp = twoRows(rl: [3, -inf], ru: [3, 1])
        #expect(strategy.unexplainedViolation(at: [.nan, 1], of: lp) == inf)
        #expect(strategy.unexplainedViolation(at: [2, inf], of: lp) == inf)
        #expect(strategy.unexplainedViolation(at: [-inf, 1], of: lp) == inf)
        #expect(strategy.unexplainedViolation(at: [2], of: lp) == inf)
    }

    @Test func theToleranceIsTheStrategysOwn() {
        var loose = Tolerances()
        loose.primalFeasibility = 1e-3
        let lp = twoRows(rl: [3, -inf], ru: [3, 1])
        #expect(InteriorPoint(tolerances: loose).unexplainedViolation(at: [2 + 5e-4, 1], of: lp) == 0)
        #expect(strategy.unexplainedViolation(at: [2 + 5e-4, 1], of: lp) > 4e-4)
    }
}
