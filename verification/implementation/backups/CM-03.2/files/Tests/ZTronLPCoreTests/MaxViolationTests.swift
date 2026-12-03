// `CompiledLP.maxViolation(at:)` is the independent check of a point (README §3, risk 1).
// A NaN coordinate, row activity or bound satisfies no comparison, so it is a violation
// (findings A1-03, B1-10).

import Testing
import ZTronLPCore

@Suite("maxViolation")
struct MaxViolationTests {
    /// Bounds [0, 1]², one row 1 ≤ x₀ + x₁ ≤ 2.
    private func box() -> CompiledLP {
        denseLP(rows: [[1, 1]], rl: [1], ru: [2], c: [0, 0], xl: [0, 0], xu: [1, 1])
    }

    @Test func finitePointsAreMeasuredAsBefore() {
        let lp = box()
        let inside = lp.maxViolation(at: [0.5, 0.5])
        #expect(inside.bounds == 0 && inside.rows == 0)
        let above = lp.maxViolation(at: [1.5, 1])          // x₀ − 1 = 0.5; activity 2.5 − 2 = 0.5
        #expect(above.bounds == 0.5 && above.rows == 0.5)
        let below = lp.maxViolation(at: [0.25, 0.25])      // 1 − activity 0.5 = 0.5
        #expect(below.bounds == 0 && below.rows == 0.5)
        // A free column at a finite value violates nothing.
        let free = denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [0], xl: [-inf], xu: [inf])
        let anywhere = free.maxViolation(at: [-7])
        #expect(anywhere.bounds == 0 && anywhere.rows == 0)
    }

    @Test func aNaNIsNeverReportedAsFeasible() {
        let lp = box()
        let nan = Double.nan
        // A column that appears in no row: its NaN reaches the bound check only.
        let wide = denseLP(rows: [[1, 1, 0]], rl: [1], ru: [2], c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1])
        let nanRowBound = denseLP(rows: [[1, 1]], rl: [nan], ru: [2], c: [0, 0], xl: [0, 0], xu: [1, 1])
        let nanColumnBound = denseLP(rows: [[1, 1]], rl: [1], ru: [2], c: [0, 0], xl: [0, 0], xu: [1, nan])
        let free = denseLP(rows: [[1, 1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [-inf, -inf], xu: [inf, inf])
        withKnownIssue("A1-03, B1-10: maxViolation(at:) ignores NaN") {
            let one = lp.maxViolation(at: [nan, 0.5])                      // A1-03
            #expect(one.bounds == .infinity && one.rows == .infinity)
            let all = lp.maxViolation(at: [nan, nan])                      // B1-10
            #expect(all.bounds == .infinity && all.rows == .infinity)
            let unseen = wide.maxViolation(at: [0.5, 0.5, nan])
            #expect(unseen.bounds == .infinity && unseen.rows == 0)
            let row = nanRowBound.maxViolation(at: [0.5, 0.5])
            #expect(row.bounds == 0 && row.rows == .infinity)
            let column = nanColumnBound.maxViolation(at: [0.5, 0.5])
            #expect(column.bounds == .infinity && column.rows == 0)
            // ∞ − ∞ in the row activity is NaN although no coordinate is.
            let cancelling = free.maxViolation(at: [inf, -inf])
            #expect(cancelling.rows == .infinity)
        }
    }
}
