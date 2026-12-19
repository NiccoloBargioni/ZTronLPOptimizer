// The defect tests of ZTronLPSimplexTests/PresolvePointFiniteEngineTests.swift for the
// interior point: written by the session on 2026-12-13 before the repair of finding F1 of
// the step review of PRE-11.3, red on the code before it
// (verification/implementation/handoff/redgreen-pre11/overflow/red.log), unchanged by it.
// The three models are repeated here: the two test targets share no code.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics

@Suite struct PresolvePointFiniteInteriorPointTests {
    static let inf = Double.infinity

    static func oneRow(c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1e-300)])
        return CompiledLP(a: a, c: c, xl: xl, xu: xu, rl: [1e9], ru: [1e9])
    }

    /// `x + 1e-300·t = 1e9` three times (see the simplex's file for each model).
    static let all: [(name: String, lp: CompiledLP)] = [
        ("a free singleton with a cost", oneRow(c: [1, 1e-300], xl: [0, -inf], xu: [inf, inf])),
        ("a free column without cost", oneRow(c: [1, 0], xl: [0, -inf], xu: [1, inf])),
        ("a slack", oneRow(c: [1, 0], xl: [0, 0], xu: [inf, inf])),
    ]

    /// What should hold: whatever the status, a point the interior point returns has only
    /// finite coordinates, and so has an objective it returns.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func noAnswerCarriesAPointThatIsNotFinite(_ crossover: InteriorPoint.Crossover) async throws {
        for (name, lp) in Self.all {
            let answer = try await InteriorPoint(crossover: crossover).solve(lp)
            if let point = answer.primal {
                #expect(point.allSatisfy { $0.isFinite }, "\(name): \(answer.status) with the point \(point)")
            }
            if let objective = answer.objectiveValue {
                #expect(objective.isFinite, "\(name): \(answer.status) with the objective \(objective)")
            }
        }
    }
}
