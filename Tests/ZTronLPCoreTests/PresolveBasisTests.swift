// `Presolve.expandBasis(_:duals:)`: a column that a removed singleton row fixed onto one of its
// own bounds is basic only if the row claims its reduced cost (findings A1-02, A3-07, B3-05).
// Statuses are listed columns first, then row logicals; every expected basis is the unique
// optimal basis of its problem, derived by hand in the comments.

import Testing
import ZTronLPCore

@Suite("Presolve: basis expansion with duals")
struct PresolveBasisTests {
    private let nothing = Basis(status: [], basic: [])

    @Test func aColumnFixedOnItsOwnLowerBoundStaysNonbasic() {
        // A1-02: min x  s.t.  −4x ≥ 4,  −1 ≤ x ≤ 1. The row gives x ≤ −1 = the lower bound.
        // d_x = 1 > 0: x is at its own lower bound, the row's dual is 0 and its logical basic.
        let lp = denseLP(rows: [[-4]], rl: [4], ru: [inf], c: [1], xl: [-1], xu: [1])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .solved && pre.expandPrimal([]) == [-1] && pre.expandDual([]) == [0])
        let basis = pre.expandBasis(nothing, duals: [])
        #expect(basis.status == [.atLower, .basic] && basis.basic == [1])
        // Duals of the wrong length are ignored.
        #expect(pre.expandBasis(nothing, duals: [7]) == pre.expandBasis(nothing))
    }

    @Test func aColumnFixedOnItsOwnUpperBoundStaysNonbasic() {
        // B3-05: min −x₀ + x₁ + 2x₂  s.t.  −x₀ ≤ 1,  x₀ + x₁ + x₂ ≥ 1,  x₁ − x₂ ≤ 0.5,
        // x₀ ≤ −1,  x₁, x₂ ≥ 0. Row 0 gives x₀ ≥ −1 = the upper bound; x₀ is substituted.
        let lp = denseLP(
            rows: [[-1, 0, 0], [1, 1, 1], [0, 1, -1]], rl: [-inf, 1, -inf], ru: [1, inf, 0.5],
            c: [-1, 1, 2], xl: [-inf, 0, 0], xu: [-1, inf, inf])
        let pre = Presolve.run(lp)
        #expect(pre.outcome == .reduced && pre.columnOrigin == [1, 2] && pre.rowOrigin == [1, 2])
        #expect(pre.reduced.rl == [2, -inf] && pre.reduced.ru == [inf, 0.5])
        // Reduced optimum: x₁ = 1.25, x₂ = 0.75, both rows active, duals (1.5, −0.5).
        let reduced = Basis(status: [.basic, .basic, .atLower, .atUpper], basic: [0, 1])
        let y = pre.expandDual([1.5, -0.5])
        #expect(y == [0, 1.5, -0.5])
        #expect(lp.reducedCosts(forDuals: y) == [-2.5, 0, 0, 0, 1.5, -0.5])
        // d₀ = −2.5 < 0: x₀ is at its own upper bound; row 0 has dual 0 and a basic logical.
        let basis = pre.expandBasis(reduced, duals: [1.5, -0.5])
        #expect(basis.status == [.atUpper, .basic, .basic, .basic, .atLower, .atUpper])
        #expect(basis.basic == [1, 2, 3])
    }

    @Test func aRowThatPinsAColumnAtZeroDoesNotCarryIt() {
        // min 3x + y  s.t.  2.5x ≤ 0 (or 2.5x = 0),  x + y ≥ 2,  x, y ≥ 0. Optimum (0, 2),
        // duals (0, 1), d_x = 3 − 1 = 2 > 0: x at its own lower bound, y basic, the first
        // row's logical basic, the second row active.
        for lower in [-inf, 0] {
            let lp = denseLP(rows: [[2.5, 0], [1, 1]], rl: [lower, 2], ru: [0, inf], c: [3, 1], xl: [0, 0], xu: [inf, inf])
            let pre = Presolve.run(lp)
            #expect(pre.outcome == .solved && pre.expandPrimal([]) == [0, 2])
            #expect(pre.expandDual([]) == [0, 1])
            let basis = pre.expandBasis(nothing, duals: [])
            #expect(basis.status == [.atLower, .basic, .basic, .atLower], "row lower bound \(lower)")
            #expect(basis.basic == [1, 2])
        }
    }

    @Test func whereTheRowCarriesTheColumnBothFormsAgree() {
        // min −x  s.t.  2x ≤ 0,  x ≥ 0: d = −1 < 0 points at the bound the row created; the row
        // takes it (dual −0.5), x is basic and the logical is at the row's upper bound.
        let claimed = denseLP(rows: [[2]], rl: [-inf], ru: [0], c: [-1], xl: [0], xu: [inf])
        let first = Presolve.run(claimed)
        #expect(first.expandDual([]) == [-0.5])
        #expect(first.expandBasis(nothing, duals: []).status == [.basic, .atUpper])
        #expect(first.expandBasis(nothing, duals: []) == first.expandBasis(nothing))

        // The fixed-column fixture of PresolveTests: x rests on the upper bound a row created
        // and is not fixed. Reduced basis [atUpper, basic | atLower], dual 2.
        let kept = denseLP(
            rows: [[1, 1, 1], [1, 0, -1]], rl: [4, -inf], ru: [inf, 1], c: [1, 2, 3], xl: [0, 0, 1], xu: [inf, inf, 1])
        let second = Presolve.run(kept)
        let reduced = Basis(status: [.atUpper, .basic, .atLower], basic: [1])
        #expect(second.expandBasis(reduced, duals: [2]).status == [.basic, .basic, .fixed, .atLower, .atUpper])
        #expect(second.expandBasis(reduced, duals: [2]) == second.expandBasis(reduced))

        // An equality singleton that alone fixes its column: min x + y, 2x = 3, x + y ≥ 4.
        let equality = denseLP(rows: [[2, 0], [1, 1]], rl: [3, 4], ru: [3, inf], c: [1, 1], xl: [0, 0], xu: [inf, inf])
        // (The rules before P8, PRE-16.6: with P8 the answer is the same and the basis another
        // one, `duplicateColumnsAreInTheDefaultRules` of `PresolveTests`.)
        let third = Presolve.run(equality, options: .init(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns)))
        #expect(third.expandBasis(nothing, duals: []).status == [.basic, .basic, .fixed, .atLower])
        #expect(third.expandBasis(nothing, duals: []) == third.expandBasis(nothing))
    }
}
