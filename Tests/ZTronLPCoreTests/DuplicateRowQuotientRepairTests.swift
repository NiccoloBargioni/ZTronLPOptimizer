// The repair of 2026-12-13 of `PresolveWorkspace.ratio(from:to:)` (the critical finding of
// the closing review of group PRE-13): a normalized value below the normal range is charged
// 2·h, h the smallest double, before it is compared. The repair's own tests, by its author:
// what the two paths of the comparison do where they meet. The tests the repair was built
// against are `DuplicateRowQuotientErrorTests` and `ReviewPRE13GroupFindingTests`.

import Testing
@testable import ZTronLPCore

@Suite struct DuplicateRowQuotientRepairTests {
    /// The normalized row (1, value) in the columns 0 and 1, with the divisor 1.
    static func row(_ value: Double) -> PresolveWorkspace.NormalizedRow {
        (columns: [0, 1], values: [1, value], divisor: 1)
    }

    static let h = Double.leastNonzeroMagnitude
    static let smallestNormal = Double.leastNormalMagnitude

    /// Where both values are normal the comparison is the one of before the repair:
    /// `|p − q| ≤ fl(ε·min(|p|, |q|))`, restated here, over 2,000 values that cross the
    /// tolerance (1.5 against 1.5·(1 + k·1e-13), which leaves it near k = 1000).
    @Test func normalValuesAreComparedAsBefore() {
        let tolerance = PresolveWorkspace.duplicateRatioTolerance
        var answered = 0
        var refused = 0
        for k in 0..<2000 {
            let p = 1.5
            let q = 1.5 * (1 + Double(k) * 1e-13)
            let before = abs(p - q) <= tolerance * min(abs(p), abs(q))
            let forward = PresolveWorkspace.ratio(from: Self.row(p), to: Self.row(q))
            let backward = PresolveWorkspace.ratio(from: Self.row(q), to: Self.row(p))
            #expect((forward != nil) == before && (backward != nil) == before, "k = \(k): \(String(describing: forward))")
            if before { answered += 1 } else { refused += 1 }
        }
        #expect(answered > 900 && refused > 900, "\(answered) answered, \(refused) refused")
    }

    /// The two paths give one answer at the smallest normal double M: M, the double below
    /// it (not normal) and the double above it are a last place apart, 1/4.5e5 of the
    /// tolerance there, and every pair of them is a pair, both ways.
    @Test func theTwoPathsGiveOneAnswerAtTheSmallestNormalDouble() {
        let m = Self.smallestNormal
        #expect(!m.nextDown.isNormal && m.isNormal && m.nextUp - m == Self.h)
        let values = [m.nextDown, m, m.nextUp]
        for p in values {
            for q in values {
                let answer = PresolveWorkspace.ratio(from: Self.row(p), to: Self.row(q))
                #expect(answer == 1, "\(p), \(q): \(String(describing: answer))")
            }
        }
    }

    /// The test stays symmetric where one value is below the normal range and the other is
    /// not: over values M − i·h and M + k·h, `(a, b)` answers exactly when `(b, a)` does.
    /// Both answers occur: one last place either side of M is a pair, a million last
    /// places either side (4.5 times the tolerance there) is none.
    @Test func theTestIsSymmetricAcrossTheSmallestNormalDouble() {
        let m = Self.smallestNormal
        let offsets: [Double] = [1, 1000, 100_000, 200_000, 222_000, 223_000, 400_000, 445_000, 500_000, 1_000_000]
        var answered = 0
        var refused = 0
        for i in offsets {
            for k in offsets {
                let below = Self.row(m - i * Self.h)
                let above = Self.row(m + k * Self.h)
                let forward = PresolveWorkspace.ratio(from: below, to: above)
                let backward = PresolveWorkspace.ratio(from: above, to: below)
                #expect((forward == nil) == (backward == nil), "M − \(i)h, M + \(k)h")
                if forward == nil { refused += 1 } else { answered += 1 }
            }
        }
        #expect(PresolveWorkspace.ratio(from: Self.row(m - Self.h), to: Self.row(m + Self.h)) == 1)
        #expect(PresolveWorkspace.ratio(from: Self.row(m - 1_000_000 * Self.h), to: Self.row(m + 1_000_000 * Self.h)) == nil)
        #expect(answered > 0 && refused > 0, "\(answered) answered, \(refused) refused")
    }

    /// A value in the first binade that lies wholly above the repair's bound (2.5·10¹⁰ h):
    /// v = 2³⁵·h = 3.4·10¹⁰ h. The right side there is fl(1e-10·2³⁵ h) = fl(3.44 h) = 3h.
    /// The values of an exact multiple are the same double or a last place apart, and both
    /// are a pair (2h ≤ 3h, 3h ≤ 3h); two last places apart is none (4h > 3h).
    @Test func aValueInTheFirstBinadeAboveTheBoundIsPaired() {
        let v = 0x1p-1039
        #expect(v == 0x1p35 * Self.h && !v.isNormal)
        #expect(PresolveWorkspace.ratio(from: Self.row(v), to: Self.row(v)) == 1)
        #expect(PresolveWorkspace.ratio(from: Self.row(v), to: Self.row(v + Self.h)) == 1)
        #expect(PresolveWorkspace.ratio(from: Self.row(v + Self.h), to: Self.row(v)) == 1)
        #expect(PresolveWorkspace.ratio(from: Self.row(v), to: Self.row(v + 2 * Self.h)) == nil)
        #expect(PresolveWorkspace.ratio(from: Self.row(v + 2 * Self.h), to: Self.row(v)) == nil)
    }
}
