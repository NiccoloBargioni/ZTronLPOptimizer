import Testing
import ZTronLPCore
import ZTronLPSimplex

/// The basis that comes with an optimal answer is an optimal basis of the problem as given,
/// also when presolve removed a singleton row that fixed a column onto one of its own bounds
/// (findings A1-02, A3-07, B3-05). Every model here has a unique optimal basis, written out by
/// hand: columns first, then the row logicals.
@Suite struct PostsolvedBasisTests {
    /// min x  s.t.  −4x ≥ 4,  −1 ≤ x ≤ 1 (A1-02). The row says x ≤ −1 and meets the column's
    /// own lower bound; d = 1 > 0, so x rests on its own bound and the row's dual is 0.
    static let ownLowerBound = denseLP(c: [1], rows: [[-4]], rl: [4], ru: [.infinity], xl: [-1], xu: [1])
    static let ownLowerBoundBasis: [BasisStatus] = [.atLower, .basic]

    /// min −x₀ + x₁ + 2x₂  s.t.  −x₀ ≤ 1,  x₀ + x₁ + x₂ ≥ 1,  x₁ − x₂ ≤ 0.5,  x₀ ≤ −1,
    /// x₁, x₂ ≥ 0 (B3-05). Optimum (−1, 1.25, 0.75), duals (0, 1.5, −0.5): x₀ has reduced cost
    /// −2.5 and rests on its own upper bound, not on the bound of the first row.
    static let ownUpperBound = denseLP(
        c: [-1, 1, 2], rows: [[-1, 0, 0], [1, 1, 1], [0, 1, -1]], rl: [-.infinity, 1, -.infinity],
        ru: [1, .infinity, 0.5], xl: [-.infinity, 0, 0], xu: [-1, .infinity, .infinity])
    static let ownUpperBoundBasis: [BasisStatus] = [.atUpper, .basic, .basic, .basic, .atLower, .atUpper]

    /// min 3x + y  s.t.  2.5x ≤ 0,  x + y ≥ 2,  x, y ≥ 0 (the shape of A3-07). Optimum (0, 2),
    /// duals (0, 1), d_x = 2 > 0: x rests on its own lower bound.
    static let pinnedAtZero = denseLP(c: [3, 1], rows: [[2.5, 0], [1, 1]], rl: [-.infinity, 2], ru: [0, .infinity])
    static let pinnedAtZeroBasis: [BasisStatus] = [.atLower, .basic, .basic, .atLower]

    @Test(arguments: bothMethods)
    func theBasisOfAPresolvedOptimumIsOptimal(_ method: Simplex.Method) async throws {
        let first = try await Simplex(method).solve(Self.ownLowerBound)
        let second = try await Simplex(method).solve(Self.ownUpperBound)
        let third = try await Simplex(method).solve(Self.pinnedAtZero)
        #expect(first.status == .optimal && second.status == .optimal && third.status == .optimal)
        #expect(first.primal == [-1])
        #expect(Swift.abs((second.objectiveValue ?? .nan) - 3.75) <= 1e-7)
        #expect(Swift.abs((third.objectiveValue ?? .nan) - 2) <= 1e-7)
        withKnownIssue("A1-02, A3-07, B3-05: expandBasis makes a column fixed on its own bound basic") {
            #expect(first.basis.status == Self.ownLowerBoundBasis)
            #expect(second.basis.status == Self.ownUpperBoundBasis)
            #expect(third.basis.status == Self.pinnedAtZeroBasis)
        }
    }

    @Test(arguments: bothMethods)
    func withoutPresolveTheSameBasesComeBack(_ method: Simplex.Method) async throws {
        let first = try await Simplex(method, presolve: false).solve(Self.ownLowerBound)
        let second = try await Simplex(method, presolve: false).solve(Self.ownUpperBound)
        let third = try await Simplex(method, presolve: false).solve(Self.pinnedAtZero)
        #expect(first.status == .optimal && first.basis.status == Self.ownLowerBoundBasis)
        #expect(second.status == .optimal && second.basis.status == Self.ownUpperBoundBasis)
        #expect(third.status == .optimal && third.basis.status == Self.pinnedAtZeroBasis)
    }
}
