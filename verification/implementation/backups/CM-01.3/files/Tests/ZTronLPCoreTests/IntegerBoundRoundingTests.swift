// Specification §5.3, rule 6, at every magnitude: the bounds of an integer column are rounded
// inward, a bound within the integrality tolerance of an integer is that integer, and an
// integral bound is left alone. The expected values are floors and ceilings worked out by
// hand, so the oracle does not depend on the rule's own arithmetic. No engine is involved.

import Testing
import ZTronLPCore

@Suite("Integer bound rounding")
struct IntegerBoundRoundingTests {
    /// The bounds presolve leaves on an integer column that starts as `[lower, upper]`. A free
    /// row over it and a continuous column keeps the column in the reduced problem in both modes.
    private static func rounded(_ lower: Double, _ upper: Double, mode: Presolve.Mode) -> [Double] {
        let lp = denseLP(
            rows: [[1, 1]], rl: [-inf], ru: [inf], c: [1, 0], xl: [lower, 0], xu: [upper, 1], integer: [0])
        let pre = Presolve.run(lp, mode: mode)
        guard pre.outcome == .reduced, pre.reduced.n == 2 else { return [] }
        return [pre.reduced.xl[0], pre.reduced.xu[0]]
    }

    /// Every case as `[lower, upper]` given and `[lower, upper]` expected, in both modes;
    /// returns a line per case that came out differently.
    private static func mismatches(_ cases: [(given: [Double], expected: [Double])]) -> [String] {
        var lines: [String] = []
        for (given, expected) in cases {
            for mode in [Presolve.Mode.boundsOnly, .full] {
                let got = rounded(given[0], given[1], mode: mode)
                if got != expected { lines.append("\(mode) \(given): \(got), expected \(expected)") }
            }
        }
        return lines
    }

    /// From timestamps (1.7e9) to the largest magnitude at which 100 more is still exact.
    private static let large: [Double] = [999_999_999, 1e9, 1.7e9, 2e9, 2_147_483_648, 1e10, 1e12, 1e15, 4_503_599_627_370_496]

    @Test func anIntegralBoundIsLeftAlone() {
        var cases: [(given: [Double], expected: [Double])] = []
        for magnitude in Self.large {
            for sign in [1.0, -1.0] {
                let bounds = [sign * magnitude, sign * magnitude + 100]
                cases.append((bounds, bounds))
            }
        }
        let wrong = Self.mismatches(cases)
        withKnownIssue("B1-01: presolve moves an integral bound of 1e9 or more outward on every pass") {
            #expect(wrong.isEmpty, "\(wrong)")
        }
    }

    @Test func aFractionalBoundIsRoundedInwardAtEveryMagnitude() {
        // ceil(M + f) = M + 1 and floor(M + 100 + f) = M + 100 for 0 < f < 1. At 5e8 the old
        // tolerance, 1e-9 relative, is half a unit; from 1e9 it is a unit or more.
        var cases: [(given: [Double], expected: [Double])] = []
        for magnitude in [5e8, 1e9, 1.7e9, 1e10, 1e12] {
            for sign in [1.0, -1.0] {
                for fraction in [0.25, 0.5, 0.75] {
                    let base = sign * magnitude
                    cases.append(([base + fraction, base + 100 + fraction], [base + 1, base + 100]))
                }
            }
        }
        // 1e-4 from an integer is not rounding noise at 1e6, where doubles are 1.2e-10 apart.
        cases.append(([1_000_000.0001, 1_000_099.9999], [1_000_001, 1_000_099]))
        let wrong = Self.mismatches(cases)
        withKnownIssue("B1-01: presolve rounds a fractional bound outward when 1e-9 of it is not small") {
            #expect(wrong.isEmpty, "\(wrong)")
        }
    }

    /// Control: what the rule did, and still does, below the magnitudes the cap is about.
    @Test func smallBoundsAreRoundedAsBefore() {
        let wrong = Self.mismatches([
            ([0.2, 3.7], [1, 3]),
            ([-2.5, -0.5], [-2, -1]),
            ([1.0000000001, 4.9999999999], [1, 5]),              // 1e-10 from an integer: that integer
            ([2.9999999999, 7.0000000001], [3, 7]),
            ([1.000001, 4.999999], [2, 4]),                      // 1e-6 away at magnitude 1: rounded inward
            ([-7, 12], [-7, 12]),
            ([1_000, 1_100], [1_000, 1_100]),
            ([999.9999999, 1_050.0000001], [1_000, 1_050]),      // 1e-7 away at 1,000: within 1e-9 relative
            ([1_000_000.0000005, 1_000_099.9999995], [1_000_000, 1_000_100]),   // within the integrality tolerance
            ([100_000_000.5, 100_000_100.5], [100_000_001, 100_000_100]),
        ])
        #expect(wrong.isEmpty, "\(wrong)")
    }
}
