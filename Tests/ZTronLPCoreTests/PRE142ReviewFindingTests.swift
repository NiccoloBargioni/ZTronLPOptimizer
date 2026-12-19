// Findings of the review of step PRE-14.2 (rule P7, duplicate rows: the reduction), kept as
// bare failing tests: red on purpose. Nothing here is repaired.

import Testing
@testable import ZTronLPCore

@Suite struct PRE142ReviewFindingTests {
    /// The largest violation of an original row at the expansion of `x`, a point that
    /// satisfies the rows and bounds of the reduced problem exactly.
    static func originalRowViolation(_ lp: CompiledLP, _ pre: Presolve, reducedPoint x: [Double]) -> Double {
        lp.maxViolation(at: pre.expandPrimal(x)).rows
    }

    /// Finding 1. `duplicateRows()`, step 3: ends that cross by at most
    /// `rowMagnitudeTolerance(row: kept)` are "moved onto the kept end". That tolerance is
    /// the wide one of a verdict: the feasibility tolerance times the largest magnitude of
    /// either bound of the kept row, its far side included. The move is the act of a rule
    /// that removes, and the removed row is then broken by the whole gap at every point of
    /// the reduced problem.
    ///
    /// `-1e6 ≤ x + y ≤ 0` and `x + y ≥ 0.09`, x, y in [-1, 1]: the tolerance is
    /// 1e-7·1e6 = 0.1, the gap 0.09, so the merged row becomes `x + y = 0`, and the removed
    /// row is violated by 0.09 (9e5 times the feasibility tolerance) at every reduced
    /// point. The two rows have no common point within 1e-7 (absolute, as `maxViolation`
    /// measures and `removalTolerance` allows): the problem is infeasible, and a solve of
    /// the reduced problem returns an "optimal" point that is not feasible.
    ///
    /// What should hold: a point that satisfies the reduced problem exactly satisfies every
    /// original row within the feasibility tolerance (scaled as the code's removal
    /// tolerance is, here 1e-7; the test allows 1e-6).
    @Test func aMoveOntoTheKeptEndStaysWithinTheRemovedRowsTolerance() {
        let lp = denseLP(
            rows: [[1, 1], [1, 1]], rl: [-1e6, 0.09], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        guard pre.outcome == .reduced, pre.reduced.m == 1 else { return }  // not merged: fine
        let x = [0.0, 0.0]
        #expect(pre.reduced.maxViolation(at: x).rows == 0, "reduced row [\(pre.reduced.rl), \(pre.reduced.ru)]")
        let violation = Self.originalRowViolation(lp, pre, reducedPoint: x)
        #expect(violation <= 1e-6, "the removed row is broken by \(violation) at a point of the reduced problem")
    }

    /// Finding 1, the same cause with a ratio: the kept row's tolerance is in the kept
    /// row's units, and the removed row is broken by |λ| times what was moved.
    /// `x + y ≤ 0` and `1000x + 1000y ≥ 9e-5`, x, y in [-1, 1]: the removed row's end over
    /// λ is 9e-8, inside the kept row's 1e-7; merged into `x + y = 0`; the removed row is
    /// broken by 9e-5 = 900 feasibility tolerances. Within 1e-7 on each row the two rows
    /// have common points (x + y = 9e-8), so the problem is feasible and its answer is not
    /// the point the reduction forces.
    @Test func aMoveOntoTheKeptEndIsJudgedInTheRemovedRowsUnits() {
        let lp = denseLP(
            rows: [[1, 1], [1000, 1000]], rl: [-inf, 9e-5], ru: [0, inf], c: [1, 1], xl: [-1, -1], xu: [1, 1])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: [.duplicateRows]))
        guard pre.outcome == .reduced, pre.reduced.m == 1 else { return }
        let x = [0.0, 0.0]
        #expect(pre.reduced.maxViolation(at: x).rows == 0, "reduced row [\(pre.reduced.rl), \(pre.reduced.ru)]")
        let violation = Self.originalRowViolation(lp, pre, reducedPoint: x)
        #expect(violation <= 1e-6, "the removed row is broken by \(violation) at a point of the reduced problem")
    }
}
