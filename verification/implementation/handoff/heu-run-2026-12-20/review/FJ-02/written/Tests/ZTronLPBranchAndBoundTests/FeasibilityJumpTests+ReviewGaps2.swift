import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// What the review of group FJ-02 added to `FeasibilityJumpTests`: a check that an error in the
// jump values would pass every test of the group without, and a harder check of the two
// minimizations than the rows' tests try.

extension FeasibilityJumpTests {
    // Gap 1: when the bounds a jump value stays between are crossed (an integer column with no
    // integer between its bounds, or a continuous column with xl > xu), the jump value is the
    // upper one, as the start point is (the comment of `bounds(ofColumn:)`; the last line of
    // `jumpValue(continuous:)`). The models of the group always have an integer inside the
    // bounds, so a walk that returns the lower one passes them; the column would then jump
    // away from the value the start gave it, to a value above its upper bound.
    @Test func aColumnWithCrossedBoundsJumpsToItsUpperOne() {
        let integerColumn = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [0.5], xl: [1.2], xu: [1.8], integer: [0])
        var integerEngine = FeasibilityJump(lp: integerColumn, tolerances: .default, seed: 0, run: 0)
        #expect(integerEngine.values == [1])
        #expect(integerEngine.jumpValue(integer: 0) == 1, "an integer column on [1.2, 1.8]")
        integerEngine.recompute(column: 0)
        #expect(integerEngine.jumpValue == [1] && integerEngine.score == [0])
        let continuousColumn = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [0.5], xl: [2], xu: [1], integer: [])
        var continuousEngine = FeasibilityJump(lp: continuousColumn, tolerances: .default, seed: 0, run: 0)
        #expect(continuousEngine.values == [1])
        #expect(continuousEngine.jumpValue(continuous: 0) == 1, "a continuous column on [2, 1]")
    }

    // Confirmation: the integer rule of row FJ-02.4 (⌊p⌋ and ⌈p⌉ of the continuous jump value,
    // `E_jump`) and the walk of FJ-02.3 on harder columns than the rows' tests: about 1,000
    // values, 5 to 30 rows, entries from 0.01 to 100 in magnitude, weights spread over 1e-3 to
    // 1e9 (or 1e3), an objective term on half of them, equalities, ranged rows and ties. The
    // integer result equals a scan over every value to 1e-9 relative; the continuous one is at
    // least as good as a grid of step 0.05. Weights spread beyond 2⁵³ are the finding
    // `theJumpValueIsLeastWhenTheWeightsAreFarApart`.
    @Test func jumpValuesAreLeastOnWideColumnsWithManyRows() {
        var checkedContinuous = 0
        for seed in 1...400 {
            var rng = SeededGenerator(seed: UInt64(31_000 + seed))
            let m = rng.integer(in: 5...30)
            var rows = [[Double]](repeating: [0, 0, 0], count: m)
            for i in 0..<m {
                rows[i][0] = (rng.uniform() < 0.5 ? -1 : 1) * pow(10, rng.uniform(in: -2...2))
                rows[i][1] = rng.uniform(in: -3...3)
                rows[i][2] = 1
            }
            var rl = [Double](repeating: -.infinity, count: m)
            var ru = [Double](repeating: .infinity, count: m)
            for i in 0..<m {
                let side = rng.uniform(in: -300...300)
                switch i % 4 {
                case 0: (rl[i], ru[i]) = (side, side + rng.uniform(in: 0...50))
                case 1: ru[i] = side
                case 2: rl[i] = side
                default: (rl[i], ru[i]) = (side, side)
                }
            }
            let spread = seed % 3 == 0 ? 3.0 : 9.0
            let xl = [rng.uniform(in: -600 ... -400), -10, -10]
            let xu = [rng.uniform(in: 400...600), 10, 10]
            let c = [rng.uniform(in: -5...5), 0, 0]
            let start = [rng.uniform(in: -400...400), rng.uniform(in: -10...10), rng.uniform(in: -10...10)]
            let weights = (0..<m).map { _ in pow(10, rng.uniform(in: -3...spread)) }
            let objectiveWeight = seed % 2 == 0 ? pow(10, rng.uniform(in: -2...2)) : 0
            for integer in [true, false] where integer || seed % 4 == 0 {
                let lp = denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer ? [0] : [])
                var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: start)
                engine.weights = weights
                engine.refreshTotals()
                engine.objectiveWeight = objectiveWeight
                let x = engine.values[0]
                let activity = engine.activity
                func f(_ v: Double) -> Double {
                    var total = objectiveWeight * c[0] * v
                    for i in 0..<m {
                        let r = activity[i] - rows[i][0] * x + rows[i][0] * v
                        total += weights[i] * max(rl[i] - r, r - ru[i], 0)
                    }
                    return total
                }
                let label = "seed \(seed), \(integer ? "integer" : "continuous")"
                var least = Double.infinity
                if integer {
                    let value = engine.jumpValue(integer: 0)
                    #expect(value == value.rounded() && xl[0] <= value && value <= xu[0], "\(label): \(value)")
                    var z = xl[0].rounded(.up)
                    while z <= xu[0].rounded(.down) {
                        least = min(least, f(z))
                        z += 1
                    }
                    #expect(abs(f(value) - least) <= 1e-9 * max(1, abs(least)), "\(label): \(f(value)) at \(value), the scan's least \(least)")
                } else {
                    let value = engine.jumpValue(continuous: 0)
                    #expect(xl[0] <= value && value <= xu[0], "\(label): \(value)")
                    var k = 0.0
                    while xl[0] + 0.05 * k <= xu[0] {
                        least = min(least, f(xl[0] + 0.05 * k))
                        k += 1
                    }
                    #expect(f(value) <= least + 1e-9 * max(1, abs(least)), "\(label): \(f(value)) at \(value), the grid's least \(least)")
                    checkedContinuous += 1
                }
            }
        }
        #expect(checkedContinuous == 100)
    }
}
