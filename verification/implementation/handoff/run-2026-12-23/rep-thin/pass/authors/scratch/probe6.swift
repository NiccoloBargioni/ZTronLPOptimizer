// probe6: what the default search answers on models with a thin plain cost, with whichever module is linked
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPBranchAndBound
@testable import ZTronLPTestSupport

@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        func say(_ name: String, _ lp: CompiledLP) async throws {
            let a = try await BranchAndBound().solve(lp)
            print("\(name): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") bound \(a.bound.map { "\($0)" } ?? "-") point \(a.primal ?? []) \(a.warnings.map { String($0.prefix(160)) })")
        }
        for entry in [1.0, 8, 16] { try await say("loop \(entry)", loop(entry, integer: true)) }
        for cost in [-1e-9, -5e-8, -1e-6, -1e-12] {
            try await say("beside, cost \(cost), integer", denseLP(c: [1, 0, cost], rows: [[1, 1, 0]], rl: [1], ru: [inf], integer: [0, 1, 2]))
            try await say("beside, cost \(cost), the thin column continuous", denseLP(c: [1, 0, cost], rows: [[1, 1, 0]], rl: [1], ru: [inf], integer: [0, 1]))
            try await say("covered, cost \(cost)", denseLP(c: [1, 0, cost], rows: [[1, 1, -1], [0, 1, -1]], rl: [1, 0], ru: [inf, inf], integer: [0, 1, 2]))
        }
        for end in [1.0, 1000, 0x1p20, 0x1p40] {
            var lp = loop(1, integer: true)
            lp = lp.withColumnBounds(xl: lp.xl, xu: [inf, inf, inf, inf, end])
            try await say("loop 1 with x5 <= \(end)", lp)
        }
    }
}
