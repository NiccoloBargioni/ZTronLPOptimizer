import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

/// The crossover basis of an optimal answer goes through the same postsolve as the simplex
/// basis (findings A3-07, B3-05).
@Suite struct PostsolvedCrossoverBasisTests {
    @Test func theCrossoverBasisOfAPresolvedOptimumIsOptimal() async throws {
        // min −x₀ + x₁ + 2x₂  s.t.  −x₀ ≤ 1,  x₀ + x₁ + x₂ ≥ 1,  x₁ − x₂ ≤ 0.5,  x₀ ≤ −1,
        // x₁, x₂ ≥ 0. Optimum (−1, 1.25, 0.75), duals (0, 1.5, −0.5), d₀ = −2.5: x₀ rests on its
        // own upper bound. The optimal basis is unique.
        let infinity = Double.infinity
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, -1), (1, 0, 1), (1, 1, 1), (1, 2, 1), (2, 1, 1), (2, 2, -1),
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 3, entries), c: [-1, 1, 2],
            xl: [-infinity, 0, 0], xu: [-1, infinity, infinity],
            rl: [-infinity, 1, -infinity], ru: [1, infinity, 0.5])
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .optimal)
        let basis = try #require(analysis.finalBasis)
        withKnownIssue("A3-07, B3-05: the crossover basis has x₀ basic with reduced cost −2.5") {
            #expect(basis.status == [.atUpper, .basic, .basic, .basic, .atLower, .atUpper])
        }
    }
}
