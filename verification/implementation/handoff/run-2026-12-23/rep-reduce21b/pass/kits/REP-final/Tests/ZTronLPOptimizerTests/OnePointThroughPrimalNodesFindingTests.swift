// Met on 2026-12-28 by the first repair pass on the ends of the reducing presolve
// (`ReducedEndsFindingTests`), and not repaired: it is not about the presolve. A bare failing test.

import Testing
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum OnePointThroughPrimalNodes {
    typealias Support = ReviewMPR03Group

    struct Case: Sendable {
        var model: Support.Model
        /// Of the numbers as typed, at their one point.
        var optimum: Double
        var text: String
    }

    /// `x + v ≥ X + V` with v ≤ V takes x and v with it. `0.3·x + 3·y ≤ 0.3·X + 3·Y` with y ≥ Y gives x its
    /// upper end, behind a side of 3e8 to 4e9, and `x + w − 4·u ≤ X − 4·U` with u ≤ U reads x. One point is
    /// left: x = X, v = V, y = Y, u = U, w = 0.
    static func behindAForcingRow(_ seed: UInt64) -> Case {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0xF0)
        let quarters = g.integer(in: 40_000_000...360_000_000), large = g.integer(in: 100_000_000...1_400_000_000)
        let (x, y) = (Double(quarters) / 4, Double(large))
        let (u, v) = (Double(g.integer(in: 2...9)), Double(g.integer(in: 10_000_000...90_000_000)))
        var model = Support.Model()
        (model.n, model.m, model.integer) = (5, 3, [0])
        model.entries = [(0, 1, 0.3), (0, 2, 3), (1, 1, 1), (1, 3, 1), (2, 1, 1), (2, 4, 1), (2, 0, -4)]
        (model.c, model.xl, model.xu) = ([3, 0.5, -1, 1, -2], [0, 0, y, 0, 0], [u, 3 * x, 2 * y, v, 5])
        (model.rl, model.ru) = ([-.infinity, x + v, -.infinity], [Double(3 * quarters + 120 * large) / 40, .infinity, x - 4 * u])
        return Case(
            model: model, optimum: 3 * u + 0.5 * x - y + v, text: "(forcing, x \(x), y \(y), u \(u), v \(v))")
    }
}

/// HIGH: a wrong "infeasible" of the default search where primal nodes are asked for. Red on purpose.
@Suite("Finding: through primal nodes the default search loses a model with one point")
struct OnePointThroughPrimalNodesFindingTests {
    /// Through dual nodes all 200 are right; through primal nodes seeds 56 and 134 are "infeasible". The side
    /// of the first row is stored 9.5e-8 below the typed one (its last place is 4.8e-7), so the typed point
    /// misses the row as stored by 9.46e-8 and 9.48e-8, less than the tolerance of 1e-7.
    @Test func theDefaultSearchFindsTheOnePointThroughPrimalNodes() async {
        for seed in 0..<UInt64(200) {
            let made = OnePointThroughPrimalNodes.behindAForcingRow(seed)
            let answer = await ReviewMPR03Group.search(made.model, presolve: .boundsOnly, primal: true)
            #expect(answer.status == "optimal", "seed \(seed): \(answer.text) for \(made.optimum) \(made.text)")
        }
    }
}
