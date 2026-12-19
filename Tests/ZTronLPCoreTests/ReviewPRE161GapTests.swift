// Review of PRE-16.1, gaps: changes to `PresolveWorkspace.mergedBounds` that
// `mergedBoundsMatchHandComputation` does not notice. Each test passes on the code as built.

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE161GapTests {
    private static let inf = Double.infinity

    private static func range(
        _ lj: Double, _ uj: Double, _ lk: Double, _ uk: Double, _ ratio: Double
    ) -> (lower: Double, upper: Double)? {
        PresolveWorkspace.mergedBounds(keptLower: lj, keptUpper: uj, removedLower: lk, removedUpper: uk, ratio: ratio)
    }

    /// Gap 1 (mutant M1, `ratio.isFinite` dropped): with all four bounds infinite no arithmetic
    /// is done, so a ratio of ±∞ or NaN slips through as (−∞, +∞) unless the guard is there.
    @Test func aRatioThatIsNotFiniteIsNoRangeEvenWhenBothColumnsAreFree() {
        for ratio in [Self.inf, -Self.inf, Double.nan] {
            #expect(Self.range(-Self.inf, Self.inf, -Self.inf, Self.inf, ratio) == nil, "ratio \(ratio)")
        }
    }

    /// Gap 2 (mutant M2, the guard on the kept column's upper bound dropped): an upper bound of
    /// −∞ (no value to take) or NaN for x_j.
    @Test func aKeptColumnWithAnUpperBoundOfMinusInfinityOrNaNIsNoRange() {
        #expect(Self.range(-Self.inf, -Self.inf, 0, 1, 2) == nil)
        #expect(Self.range(0, .nan, 0, 1, 2) == nil)
    }

    /// Gap 3 (mutant M3, the guard on the removed column's upper bound dropped): an upper bound
    /// of −∞ or NaN for x_k, for either sign of λ.
    @Test func aRemovedColumnWithAnUpperBoundOfMinusInfinityOrNaNIsNoRange() {
        #expect(Self.range(0, 1, -Self.inf, -Self.inf, 2) == nil)
        #expect(Self.range(0, 1, -Self.inf, -Self.inf, -2) == nil)
        #expect(Self.range(0, 1, 0, .nan, 2) == nil)
    }

    /// Gap 4 (mutant M4, `keptLower < .infinity` made `<=`): a lower bound of +∞ for x_j.
    @Test func aKeptColumnWithALowerBoundOfPlusInfinityIsNoRange() {
        #expect(Self.range(Self.inf, Self.inf, 0, 1, 2) == nil)
    }
}
