import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

// B1-02: `.optimal` is a claim about the problem as given. The engine applies its tolerances
// to the scaled problem; when one row mixes coefficients many decades apart, a column's scale
// factor shrinks its cost below the dual tolerance, and the vertex the engine stops at is not
// optimal in the model's units.

/// min -x0 - c1*x1 subject to 10^(-k)*x0 + x1 <= 1, 0 <= x <= 10.
///
/// The optimum is x = (10, 1 - 10*10^(-k)): a unit of x0 gains 1 and uses row capacity worth
/// c1*10^(-k) < 1, so x0 sits at its upper bound and x1 takes what is left of the row.
func mixedRowLP(k: Int, c1: Double = 1) -> (lp: CompiledLP, optimum: Double) {
    let a = Double("1e-\(k)")!
    let lp = denseLP(c: [-1, -c1], rows: [[a, 1]], rl: [-.infinity], ru: [1], xu: [10, 10])
    return (lp, -10 - c1 * (1 - 10 * a))
}

@Suite struct ScalingOptimalityTests {
    @Test(arguments: [Simplex.Method.dual, .primal])
    func optimalHoldsOnTheProblemAsGiven(_ method: Simplex.Method) async throws {
        await withKnownIssue("B1-02: optimal on the scaled problem only; x1 stays at 0 with reduced cost -1") {
            for k in [16, 20, 30, 60] {
                let (lp, optimum) = mixedRowLP(k: k)
                let analysis = try await Simplex(method).solve(lp)
                #expect(analysis.status == .optimal, "k = \(k): \(analysis.status)")
                let objective = try #require(analysis.objectiveValue)
                #expect(abs(objective - optimum) <= 1e-9, "k = \(k): objective \(objective), optimum \(optimum)")
            }
        }
    }
}
