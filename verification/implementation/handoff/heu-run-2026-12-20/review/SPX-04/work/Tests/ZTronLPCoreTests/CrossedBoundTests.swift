import Testing
import ZTronLPCore

// The one definition of "crossed bounds" (finding A2-01): `CompiledLP.boundsCross` and
// `firstCrossedBound`.

@Suite struct CrossedBoundTests {
    /// (lower, upper, crossed at tolerance 1e-7), finite pairs.
    static let pairs: [(Double, Double, Bool)] = [
        (0, 0, false), (1, 2, false), (2, 1, true), (3.001, 3, true),
        (1 + 1e-9, 1, false),        // 1e-9 ≤ 1e-7
        (1 + 1e-6, 1, true),         // 1e-6 > 1e-7
        // The tolerance is an absolute number since 2026-12-14 (`CrossedBoundsRuleTests`).
        // Until then: not crossed, 0.05 ≤ 1e-7 · (1 + 1e6).
        (1e6 + 0.05, 1e6, true),
        (1e6 + 0.5, 1e6, true),
        (-1, -2, true), (-2, -1, false),
    ]

    @Test func theRuleOnFinitePairsIsThePresolveRule() {
        for (lower, upper, crossed) in Self.pairs {
            #expect(CompiledLP.boundsCross(lower: lower, upper: upper, tolerance: 1e-7) == crossed, "\(lower), \(upper)")
            // The oracle that exists today: presolve reports a crossed continuous column.
            let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [inf], c: [1, 1], xl: [lower, 0], xu: [upper, 1])
            var presolveSaysInfeasible = false
            if case .infeasible = Presolve.run(lp).outcome { presolveSaysInfeasible = true }
            #expect(presolveSaysInfeasible == crossed, "presolve on \(lower), \(upper)")
        }
    }

    @Test func infiniteBounds() {
        let t = 1e-7
        #expect(!CompiledLP.boundsCross(lower: -.infinity, upper: .infinity, tolerance: t))
        #expect(!CompiledLP.boundsCross(lower: 0, upper: .infinity, tolerance: t))
        #expect(!CompiledLP.boundsCross(lower: -.infinity, upper: 0, tolerance: t))
        // No finite value is ≥ +∞ or ≤ −∞.
        #expect(CompiledLP.boundsCross(lower: .infinity, upper: .infinity, tolerance: t))
        #expect(CompiledLP.boundsCross(lower: .infinity, upper: 5, tolerance: t))
        #expect(CompiledLP.boundsCross(lower: -.infinity, upper: -.infinity, tolerance: t))
        #expect(CompiledLP.boundsCross(lower: 5, upper: -.infinity, tolerance: t))
        #expect(!CompiledLP.boundsCross(lower: .nan, upper: 0, tolerance: t))
        #expect(!CompiledLP.boundsCross(lower: 0, upper: .nan, tolerance: t))
    }

    @Test func firstCrossedBoundNamesTheColumnThenTheRow() {
        let fine = denseLP(rows: [[1, 1]], rl: [1], ru: [4], c: [1, 1], xl: [0, 0], xu: [3, 3])
        #expect(fine.firstCrossedBound() == nil)
        #expect(fine.withColumnBounds(xl: [2, 0], xu: [2, 3]).firstCrossedBound() == nil)   // fixed, not crossed

        let column = fine.withColumnBounds(xl: [0, 2.5], xu: [3, 1.5]).firstCrossedBound()
        #expect(column?.isRow == false && column?.index == 1 && column?.lower == 2.5 && column?.upper == 1.5)
        #expect(column?.description == "column x2 has lower bound 2.5 above upper bound 1.5")

        let row = fine.withRowBounds(rl: [5], ru: [3]).firstCrossedBound()
        #expect(row?.isRow == true && row?.index == 0)
        #expect(row?.description == "row c1 has lower bound 5.0 above upper bound 3.0")

        // Columns are reported before rows; the tolerance is the caller's.
        let both = fine.withColumnBounds(xl: [0, 2.5], xu: [3, 1.5]).withRowBounds(rl: [5], ru: [3])
        #expect(both.firstCrossedBound()?.isRow == false)
        #expect(fine.withRowBounds(rl: [3.001], ru: [3]).firstCrossedBound() != nil)
        #expect(fine.withRowBounds(rl: [3.001], ru: [3]).firstCrossedBound(tolerance: 1e-2) == nil)
    }
}
