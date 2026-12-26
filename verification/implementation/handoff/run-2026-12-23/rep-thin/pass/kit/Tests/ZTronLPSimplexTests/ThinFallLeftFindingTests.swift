// What the repair of `withoutPresolveAFallNoEngineSeesIsNoOptimum` leaves (specification v0.2 §4.1, §4.2). Bare failing tests: no
// repair. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct ThinFallLeftFindingTests {
    /// Grade: medium. Models of `ThinFallModels` whose objective falls for ever, by 1.0e-7 to 6.7e-6 for each unit, along a ray that holds with
    /// no tolerance, and which are still answered `.optimal`: 15 of the 141 such answers on 200 models, by the configurations of
    /// `ThinFallModels.configurations` in their order. `Simplex.unlessItFallsForEver` looks for the ray of each and does not find
    /// it: its run is at its 25 pivots (seed 11), or takes what is left of the costs for their rounding, or its ray
    /// has no whole numbers.
    @Test(arguments: [(0, [2, 11, 52, 61]), (1, [11, 29, 57, 105]), (2, [11, 52, 101, 177]), (3, [11, 69, 86])])
    func aFallPastTheToleranceIsNoOptimum(_ which: Int, _ seeds: [Int]) async throws {
        let (name, strategy) = ThinFallModels.configurations[which]
        for s in seeds {
            let (lp, ray, fall) = ThinFallModels.model(s, .none)
            #expect(fall > ThinFallModels.floor && lp.wholeRay(near: ray) != nil, "model \(s)")
            let answer = try await strategy.solve(lp)
            #expect(answer.status != .optimal, "\(name), model \(s): \(answer.status), a fall of \(fall) for each unit")
        }
    }
}
