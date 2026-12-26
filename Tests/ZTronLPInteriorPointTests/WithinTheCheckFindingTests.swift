// A finding met during the repair of `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit`
// (`Simplex.withinTheCheck`): a bare failing test, red on purpose.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

@Suite struct WithinTheCheckInteriorPointFindingTests {
    static let inf = Double.infinity

    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]
    ) -> CompiledLP {
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: [])
    }

    /// Model 294 of `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit`, at five decades.
    static let moved294 = model(
        [
            [0, 1, 0, 0, 0, -78.32],
            [0, 0, 0, 0, 593.31, 1],
            [0, 2.5, 0, 4.3, -3.2, -0.7],
            [0, 0, 1.7, -3, 2.3, -4.8],
            [0, 0, 0, 0, -4, 0],
            [0, -2.3, 4.9, 0, 0, 1.8],
            [4.1, 0, 0, 1, 0, 4.2],
        ],
        rl: [292.719, 2940.913, -inf, -inf, -inf, -inf, -inf],
        ru: [292.719, 2940.913, 0.09989700008973923, 18.967143268089476, -19.852, -39.27285792008203, -3.8624223021363826],
        c: [-1.1, 0.2, 4.3, -0.1, 2.9, -1.5],
        xl: [0.5840984163371772, 4.146610400036025, -4.715, -2.0214503107115274, 4.963, -6.25458536460798],
        xu: [2.8709914317267073, 5.6502523511061575, -3.751975468743746, 4.698860826003639, 8.611976094128625, 0.2467749317046044])

    /// High (a wrong answer behind an option): the interior point, whose crossover ends at the vertex
    /// the simplex ended at before its repair, answers `.optimal` at a point that misses row 2 by
    /// 1.049e-6, where the checker of specification v0.2 §13.4 allows 1e-6. A point that misses the
    /// model by 1.9e-8 exists; `Simplex()` returns one that misses it by 3.7e-8.
    @Test func anOptimumOfTheInteriorPointIsWithinTheCheckersLimit() async throws {
        let lp = Self.moved294
        let answer = try await InteriorPoint().solve(lp, context: SolveContext())
        guard answer.status == .optimal, let point = answer.primal else { return }
        let activity = lp.compensatedRowActivity(at: point)
        for i in 0..<lp.m {
            let below = lp.rl[i].isFinite ? (lp.rl[i] - activity[i]) / max(1, abs(lp.rl[i])) : 0
            let above = lp.ru[i].isFinite ? (activity[i] - lp.ru[i]) / max(1, abs(lp.ru[i])) : 0
            #expect(max(below, above) <= 1e-6, "row \(i): \(max(below, above))")
        }
    }
}
