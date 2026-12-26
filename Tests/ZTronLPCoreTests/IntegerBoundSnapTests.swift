import Testing
@testable import ZTronLPCore

// Rule 6 of the presolve rounds the bounds of an integer column inward, but for a whole value that
// the search admits: its snap is the feasibility tolerance of the run (`PresolveWorkspace.integerSnap`,
// 2026-12-23; until then 1e-9 of the bound's size). The rounding with a snap is
// `verification/lean/BoundTightening.lean`, section S8.

@Suite struct IntegerBoundSnapTests {
    /// The bounds rule 6 alone leaves an integer column in [`lower`, `upper`]; `nil` where the run ends
    /// infeasible. The column is in one row with a continuous one, and the row asks nothing.
    private static func rounded(_ lower: Double, _ upper: Double, _ tolerances: Tolerances = .default) -> [Double]? {
        let lp = denseLP(
            rows: [[1, 1]], rl: [-inf], ru: [inf], c: [1, 1], xl: [lower, 0], xu: [upper, 1], integer: [0])
        let pre = Presolve.run(lp, tolerances: tolerances, mode: .boundsOnly, options: .init(rules: [.integerRounding]))
        if case .infeasible = pre.outcome { return nil }
        return [pre.reduced.xl[0], pre.reduced.xu[0]]
    }

    /// The defect: a whole value that misses its bound by no more than the feasibility tolerance is
    /// one the search admits, and it was rounded away.
    @Test func aWholeValueWithinTheToleranceIsKept() {
        for off in [2e-9, 1e-8, 9e-8] {
            #expect(Self.rounded(off, 2 - off) == [0, 2], "\(off)")
            #expect(Self.rounded(-3 + off, -1 - off) == [-3, -1], "\(off)")
            #expect(Self.rounded(2 + off, 2 + off) == [2, 2], "\(off): one value")
        }
        // The tolerance is the run's.
        var tolerances = Tolerances.default
        tolerances.primalFeasibility = 1e-6
        #expect(Self.rounded(9e-7, 2 - 9e-7, tolerances) == [0, 2])
    }

    /// The healthy side: a bound further off is rounded inward as it was, a whole one stays to the bit
    /// at any size, and 1e-9 of a large bound counts as before.
    @Test func aBoundFurtherOffIsRoundedInwardAndAWholeOneStays() {
        for off in [1.1e-7, 5e-7, 1e-3, 0.5] {
            #expect(Self.rounded(off, 3 - off) == [1, 2], "\(off)")
        }
        #expect(Self.rounded(2 + 5e-7, 2 + 5e-7) == nil)
        #expect(Self.rounded(0.25, 0.75) == nil)
        for whole in [0.0, 1, 1000, 1e9, 0x1p52, 0x1p53, 1e15] {
            #expect(Self.rounded(-whole, whole) == [-whole, whole], "\(whole)")
        }
        #expect(Self.rounded(0, 500 - 4e-7) == [0, 500] && Self.rounded(0, 500 - 6e-7) == [0, 499])
        #expect(Self.rounded(0, 1e6 - 9e-7) == [0, 1e6] && Self.rounded(0, 1e6 - 1.1e-6) == [0, 999_999])
    }

    /// Rule 6 and rule M1 read a bound of an integer column alike: a column bound, a row of one column
    /// and a row of two give the same end.
    @Test func aBoundIsReadAlikeWhereverItComesFrom() {
        for (end, whole) in [(2 - 9e-8, 2.0), (2 - 1.2e-7, 1)] {
            let column = Self.rounded(0, end)?[1]
            let single = Presolve.run(
                denseLP(rows: [[1]], rl: [-inf], ru: [end], c: [-1], xl: [0], xu: [5], integer: [0]), mode: .boundsOnly)
            let double = Presolve.run(
                denseLP(rows: [[1, 1]], rl: [-inf], ru: [end], c: [-1, 1], xl: [0, 0], xu: [5, 1], integer: [0]),
                mode: .boundsOnly)
            #expect(column == whole && single.reduced.xu[0] == whole && double.reduced.xu[0] == whole, "\(end)")
        }
    }
}
