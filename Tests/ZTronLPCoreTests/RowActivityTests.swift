// `RowActivity` (specification v0.2 §8.2, group X-06): the minimum and the maximum activity
// of every row over column bounds, each as a finite part and a count of infinite
// contributions. The oracle of these tests is a row-by-row recomputation that shares no code
// with the struct: it walks the CSR view and decides by the bound, not by the product.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("RowActivity")
struct RowActivityTests {
    /// What a row-by-row recomputation gives.
    private struct Direct {
        var minFinite: [Double]
        var maxFinite: [Double]
        var minInfinite: [Int]
        var maxInfinite: [Int]
    }

    /// A column's bounds: each side infinite with probability a quarter.
    private static func randomBounds(_ rng: inout SeededGenerator) -> (lower: Double, upper: Double) {
        let anchor = rng.uniform(in: -5...5)
        let width = rng.uniform(in: 0...7)
        let lower = rng.chance(0.25) ? -Double.infinity : anchor
        let upper = rng.chance(0.25) ? Double.infinity : anchor + width
        return (lower, upper)
    }

    /// A random problem with m ≤ 12 rows, n ≤ 15 columns and a quarter of the bounds infinite.
    private static func randomLP(seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = rng.integer(in: 1...12)
        let n = rng.integer(in: 1...15)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n {
            for i in 0..<m where rng.chance(0.4) {
                let magnitude = rng.uniform(in: 0.1...9)
                entries.append((i, j, rng.chance(0.5) ? magnitude : -magnitude))
            }
        }
        var xl: [Double] = []
        var xu: [Double] = []
        for _ in 0..<n {
            let bounds = randomBounds(&rng)
            xl.append(bounds.lower)
            xu.append(bounds.upper)
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: xl, xu: xu, rl: [Double](repeating: -.infinity, count: m),
            ru: [Double](repeating: .infinity, count: m))
    }

    /// The activities of every row, one row at a time over the CSR view.
    private static func direct(_ lp: CompiledLP, lower: [Double], upper: [Double]) -> Direct {
        var result = Direct(
            minFinite: [Double](repeating: 0, count: lp.m), maxFinite: [Double](repeating: 0, count: lp.m),
            minInfinite: [Int](repeating: 0, count: lp.m), maxInfinite: [Int](repeating: 0, count: lp.m))
        for i in 0..<lp.m {
            for p in lp.aT.range(ofColumn: i) {
                let j = Int(lp.aT.rowIndex[p])
                let a = lp.aT.values[p]
                let low = a > 0 ? lower[j] : upper[j]       // the bound the minimum meets
                let high = a > 0 ? upper[j] : lower[j]      // the bound the maximum meets
                if low.isInfinite { result.minInfinite[i] += 1 } else { result.minFinite[i] += a * low }
                if high.isInfinite { result.maxInfinite[i] += 1 } else { result.maxFinite[i] += a * high }
            }
        }
        return result
    }

    @Test func initMatchesDirectComputation() {
        var infiniteBounds = 0
        var bounds = 0
        for seed in 0..<30 {
            let lp = Self.randomLP(seed: UInt64(seed))
            let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            let expected = Self.direct(lp, lower: lp.xl, upper: lp.xu)
            #expect(activity.matrix == lp.a)
            #expect(activity.minInfinite == expected.minInfinite, "seed \(seed)")
            #expect(activity.maxInfinite == expected.maxInfinite, "seed \(seed)")
            for i in 0..<lp.m {
                #expect(abs(activity.minFinite[i] - expected.minFinite[i]) <= 1e-12, "seed \(seed) row \(i)")
                #expect(abs(activity.maxFinite[i] - expected.maxFinite[i]) <= 1e-12, "seed \(seed) row \(i)")
            }
            infiniteBounds += lp.xl.count { $0.isInfinite } + lp.xu.count { $0.isInfinite }
            bounds += 2 * lp.n
        }
        // The sample is what the row asks for: about a quarter of the bounds are infinite.
        #expect(infiniteBounds * 10 > bounds * 2 && infiniteBounds * 10 < bounds * 3)
    }

    @Test func anInfiniteBoundMakesOneSideInfinite() {
        // Row 0: 2x − 3y with x in [1, ∞), y in [−1, 4]. Row 1: −x, the same bound on a
        // negative coefficient. Row 2: y alone, both bounds finite.
        let lp = denseLP(
            rows: [[2, -3], [-1, 0], [0, 1]], rl: [-inf, -inf, -inf], ru: [inf, inf, inf], c: [0, 0],
            xl: [1, -1], xu: [inf, 4])
        let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.maxActivity(0) == .infinity)
        #expect(activity.minActivity(0) == 2 * 1 - 3 * 4)
        #expect(activity.maxInfinite[0] == 1 && activity.minInfinite[0] == 0)
        // The finite part of the infinite side holds the finite contributions only: −3·(−1).
        #expect(activity.maxFinite[0] == 3)
        #expect(activity.minActivity(1) == -.infinity)
        #expect(activity.maxActivity(1) == -1)
        #expect(activity.minActivity(2) == -1 && activity.maxActivity(2) == 4)
    }

    /// `|a − b| ≤ 1e-9 · max(1, |a|, |b|)`: relative to the value, absolute below 1, because a
    /// finite part that cancels to zero keeps the rounding of what was taken out of it.
    /// Both values must be finite: with an infinite one the tolerance itself is infinite and
    /// `∞ ≤ ∞` would pass.
    private static func close(_ a: Double, _ b: Double) -> Bool {
        a.isFinite && b.isFinite && abs(a - b) <= 1e-9 * max(1, abs(a), abs(b))
    }

    @Test func updatesMatchRecomputation() {
        var countMoves = 0
        for seed in 0..<20 {
            let lp = Self.randomLP(seed: 1_000 + UInt64(seed))
            var rng = SeededGenerator(seed: 2_000 + UInt64(seed))
            var lower = lp.xl
            var upper = lp.xu
            var activity = RowActivity(lp: lp, lower: lower, upper: upper)
            for change in 0..<200 {
                let j = rng.integer(in: 0...(lp.n - 1))
                var next = Self.randomBounds(&rng)
                // A third of the changes move one side only.
                switch rng.integer(in: 0...5) {
                case 0: next.lower = lower[j]
                case 1: next.upper = upper[j]
                default: break
                }
                let countsBefore = (activity.minInfinite, activity.maxInfinite)
                activity.update(column: j, from: (lower[j], upper[j]), to: next)
                lower[j] = next.lower
                upper[j] = next.upper
                if countsBefore != (activity.minInfinite, activity.maxInfinite) { countMoves += 1 }

                let fresh = RowActivity(lp: lp, lower: lower, upper: upper)
                #expect(activity.minInfinite == fresh.minInfinite, "seed \(seed) change \(change)")
                #expect(activity.maxInfinite == fresh.maxInfinite, "seed \(seed) change \(change)")
                for i in 0..<lp.m {
                    #expect(
                        Self.close(activity.minFinite[i], fresh.minFinite[i]),
                        "seed \(seed) change \(change) row \(i)")
                    #expect(
                        Self.close(activity.maxFinite[i], fresh.maxFinite[i]),
                        "seed \(seed) change \(change) row \(i)")
                    #expect(activity.minActivity(i).isInfinite == fresh.minActivity(i).isInfinite)
                    #expect(activity.maxActivity(i).isInfinite == fresh.maxActivity(i).isInfinite)
                }
            }
        }
        // Bounds did turn finite and infinite along the way.
        #expect(countMoves > 400)
    }

    @Test func boundsBecomingFiniteOrInfinite() {
        // x enters three rows with both signs, y two, z none.
        let lp = denseLP(
            rows: [[2, -3, 0], [1, 4, 0], [-5, 0, 0]], rl: [-inf, -inf, -inf], ru: [inf, inf, inf],
            c: [0, 0, 0], xl: [1.1, -1, 0], xu: [6.3, 4, 1])
        let start = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        var activity = start
        var current = (lower: lp.xl[0], upper: lp.xu[0])
        func allFinite() -> Bool {
            activity.minFinite.allSatisfy(\.isFinite) && activity.maxFinite.allSatisfy(\.isFinite)
        }
        // Column 0: finite, infinite, finite again, one side and both, by way of other values.
        let path: [(lower: Double, upper: Double)] = [
            (1.1, inf), (1.1, 6.3), (-inf, 6.3), (-inf, inf), (0.3, inf), (-inf, 2.7), (1.1, 6.3),
        ]
        for next in path {
            activity.update(column: 0, from: current, to: next)
            current = next
            #expect(allFinite(), "bounds \(next)")
            // Row 0 holds x with a positive coefficient, row 2 with a negative one.
            #expect((activity.minActivity(0) == -.infinity) == next.lower.isInfinite)
            #expect((activity.maxActivity(0) == .infinity) == next.upper.isInfinite)
            #expect((activity.minActivity(2) == -.infinity) == next.upper.isInfinite)
            #expect((activity.maxActivity(2) == .infinity) == next.lower.isInfinite)
            if next == (1.1, 6.3) {
                #expect(activity.minInfinite == start.minInfinite && activity.maxInfinite == start.maxInfinite)
                for i in 0..<lp.m {
                    #expect(abs(activity.minFinite[i] - start.minFinite[i]) <= 1e-12, "row \(i)")
                    #expect(abs(activity.maxFinite[i] - start.maxFinite[i]) <= 1e-12, "row \(i)")
                }
            }
        }

        // An update whose bounds do not change, with finite and with infinite bounds.
        var before = activity
        activity.update(column: 0, from: current, to: current)
        #expect(activity == before)
        activity.update(column: 1, from: (-1, 4), to: (-inf, inf))
        before = activity
        activity.update(column: 1, from: (-inf, inf), to: (-inf, inf))
        #expect(activity == before)

        // A column with no entries: whatever its bounds become, no row moves.
        activity.update(column: 2, from: (0, 1), to: (-inf, 5))
        activity.update(column: 2, from: (-inf, 5), to: (-inf, inf))
        #expect(activity == before)
        #expect(allFinite())
    }

    // MARK: - The group review's findings

    /// Finding 1: a large contribution that leaves must not take the digits of a small one
    /// with it. With plain doubles, fl(1e15 − 0.3) − 1e15 is −0.25.
    @Test func aLargeContributionLeavesTheSmallOnesExact() {
        // 1e5·x + y, x fixed at 1e10 (a contribution of exactly 1e15), y in [−0.3, 0.7].
        let lp = denseLP(
            rows: [[1e5, 1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [1e10, -0.3], xu: [1e10, 0.7])
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [0])
        activity.update(column: 0, from: (1e10, 1e10), to: (0, 0))
        #expect(abs(activity.minFinite[0] - -0.3) <= 1e-15)
        #expect(abs(activity.maxFinite[0] - 0.7) <= 1e-15)
        #expect(activity.minActivity(0) == activity.minFinite[0])

        // A bound that turns infinite, with a contribution just under the largest summed one.
        let under = denseLP(
            rows: [[1e5, 1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [9.9e9, -0.3], xu: [9.9e9, 0.7])
        var second = RowActivity(lp: under, lower: under.xl, upper: under.xu)
        #expect(second.minInfinite == [0] && second.maxInfinite == [0])
        second.update(column: 0, from: (9.9e9, 9.9e9), to: (-inf, inf))
        #expect(second.minInfinite == [1] && second.maxInfinite == [1])
        #expect(abs(second.minFinite[0] - -0.3) <= 1e-15)
        #expect(abs(second.maxFinite[0] - 0.7) <= 1e-15)
        second.update(column: 0, from: (-inf, inf), to: (9.9e9, 9.9e9))
        second.update(column: 0, from: (9.9e9, 9.9e9), to: (0, 0))
        #expect(abs(second.minFinite[0] - -0.3) <= 1e-15)
        #expect(abs(second.maxFinite[0] - 0.7) <= 1e-15)
    }

    /// Findings 1 and 4: a product above the largest summed contribution is counted, so it
    /// never meets the finite part at all. 2e15 and 1e17 are the review's cases.
    @Test func aProductTooLargeToSumIsCounted() {
        for (bound, small) in [(2e10, -0.3), (1e12, -1.0)] {
            let lp = denseLP(
                rows: [[1e5, 1], [-1e5, 1]], rl: [-inf, -inf], ru: [inf, inf], c: [0, 0],
                xl: [bound, small], xu: [bound, small])
            var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            // Counted on both sides of both rows; the bound is weaker, never wrong.
            #expect(activity.minInfinite == [1, 1] && activity.maxInfinite == [1, 1])
            #expect(activity.minFinite == [small, small] && activity.maxFinite == [small, small])
            #expect(activity.minActivity(0) == -.infinity && activity.maxActivity(0) == .infinity)
            #expect(activity.minActivity(1) == -.infinity && activity.maxActivity(1) == .infinity)
            activity.update(column: 0, from: (bound, bound), to: (0, 0))
            #expect(activity.minInfinite == [0, 0] && activity.maxInfinite == [0, 0])
            #expect(activity.minFinite == [small, small] && activity.maxFinite == [small, small])
            // One side only: [0, bound] is summed below and counted above.
            activity.update(column: 0, from: (0, 0), to: (0, bound))
            #expect(activity.minInfinite == [0, 1] && activity.maxInfinite == [1, 0])
            #expect(activity.minActivity(0) == small && activity.maxActivity(1) == small)
        }
    }

    /// Finding 3: every product can be finite while their sum is not.
    @Test func contributionsThatWouldOverflowTheSumAreCounted() {
        let lp = denseLP(
            rows: [[1, 1, 1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [1e308, 1e308, 1],
            xu: [1e308, 1e308, 2])
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [2] && activity.maxInfinite == [2])
        #expect(activity.minFinite == [1] && activity.maxFinite == [2])
        activity.update(column: 0, from: (1e308, 1e308), to: (1, 2))
        #expect(activity.minInfinite == [1] && activity.maxInfinite == [1])
        activity.update(column: 1, from: (1e308, 1e308), to: (1, 2))
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [0])
        #expect(activity.minActivity(0) == 3 && activity.maxActivity(0) == 6)
    }

    /// Finding 2: a `from` that names a counted contribution the row does not hold would
    /// drive a count below zero; the struct stops instead.
    @Test func aFromTheStructNeverHeldStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            let lp = denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [0], xl: [0], xu: [1])
            var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            activity.update(column: 0, from: (-.infinity, 1), to: (0, 1))
        }
    }

    /// Finding 4: a stored coefficient that is exactly zero. Without its own rule, 0·∞ would
    /// be a NaN product and be counted.
    @Test func aStoredZeroContributesNothing() {
        // One row, [0, 2]: the zero is stored. The helpers drop zeros, so the matrix is raw.
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [0, 2])
        let lp = CompiledLP(a: a, c: [0, 0], xl: [-inf, 1], xu: [inf, 3], rl: [-inf], ru: [inf])
        #expect(lp.a.nnz == 2)
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [0])
        #expect(activity.minActivity(0) == 2 && activity.maxActivity(0) == 6)
        let before = activity
        activity.update(column: 0, from: (-inf, inf), to: (5, inf))
        activity.update(column: 0, from: (5, inf), to: (5, .nan))
        activity.update(column: 0, from: (5, .nan), to: (-inf, 7))
        #expect(activity == before)
        // The row without its zero entry is the row.
        #expect(activity.minActivity(0, withoutEntry: 0, lower: -inf, upper: 7) == 2)
        #expect(activity.maxActivity(0, withoutEntry: 0, lower: -inf, upper: 7) == 6)
    }

    /// Finding 4: a NaN bound is counted on the side it meets and leaves when the bound does.
    @Test func aNaNBoundIsCounted() {
        // 2x − y with x in [NaN, 3], y in [0, 1].
        let lp = denseLP(
            rows: [[2, -1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [.nan, 0], xu: [3, 1])
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [1] && activity.maxInfinite == [0])
        #expect(activity.minFinite == [-1] && activity.maxFinite == [6])
        #expect(activity.minActivity(0) == -.infinity && activity.maxActivity(0) == 6)
        // NaN to NaN: taken out and put back.
        activity.update(column: 0, from: (.nan, 3), to: (.nan, 3))
        #expect(activity.minInfinite == [1] && activity.minFinite == [-1])
        activity.update(column: 0, from: (.nan, 3), to: (1, 3))
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [0])
        #expect(activity.minActivity(0) == 1 && activity.maxActivity(0) == 6)
        activity.update(column: 0, from: (1, 3), to: (1, .nan))
        #expect(activity.maxInfinite == [1] && activity.maxFinite == [0])
    }

    /// A value between 1 and 10 times a power of ten with its exponent in `exponents`.
    private static func magnitude(_ rng: inout SeededGenerator, exponents: ClosedRange<Int>) -> Double {
        var value = rng.uniform(in: 1...10)
        let exponent = rng.integer(in: exponents)
        for _ in 0..<abs(exponent) { value = exponent > 0 ? value * 10 : value / 10 }
        return value
    }

    /// Bounds between 1 and 1e6 in size, each side infinite with probability a quarter.
    private static func wideBounds(_ rng: inout SeededGenerator) -> (lower: Double, upper: Double) {
        let size = magnitude(&rng, exponents: 0...5)
        let anchor = rng.chance(0.5) ? size : -size
        let width = magnitude(&rng, exponents: -3...5)
        let lower = rng.chance(0.25) ? -Double.infinity : anchor
        let upper = rng.chance(0.25) ? Double.infinity : anchor + width
        return (lower, upper)
    }

    /// As `randomLP`, with coefficients from 1e-3 to 1e6 and bounds from 1 to 1e6, so that
    /// the contributions of one row spread over 1e-3 … 1e12.
    private static func wideLP(seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = rng.integer(in: 1...12)
        let n = rng.integer(in: 1...15)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n {
            for i in 0..<m where rng.chance(0.4) {
                let size = magnitude(&rng, exponents: -3...5)
                entries.append((i, j, rng.chance(0.5) ? size : -size))
            }
        }
        var xl: [Double] = []
        var xu: [Double] = []
        for _ in 0..<n {
            let bounds = wideBounds(&rng)
            xl.append(bounds.lower)
            xu.append(bounds.upper)
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: xl, xu: xu, rl: [Double](repeating: -.infinity, count: m),
            ru: [Double](repeating: .infinity, count: m))
    }

    /// `|a − b| ≤ 1e-12 · max(1, |a|, |b|)`, and both values finite: with an infinite one the
    /// tolerance itself is infinite and `∞ ≤ ∞` would pass.
    private static func tight(_ a: Double, _ b: Double) -> Bool {
        a.isFinite && b.isFinite && abs(a - b) <= 1e-12 * max(1, abs(a), abs(b))
    }

    /// The comparisons of this file do not let an infinity or a NaN through.
    @Test func theComparisonsRejectWhatIsNotFinite() {
        for bad in [Double.infinity, -Double.infinity, Double.nan] {
            #expect(!Self.tight(bad, 1) && !Self.tight(1, bad) && !Self.tight(bad, bad))
            #expect(!Self.close(bad, 1) && !Self.close(1, bad) && !Self.close(bad, bad))
        }
        #expect(Self.tight(1, 1 + 1e-13) && Self.close(1, 1 + 1e-10))
    }

    /// Finding 1, at random: contributions spread over fifteen orders of magnitude come and
    /// go, and what is left equals a fresh sum of what is there.
    @Test func wideMagnitudeUpdatesMatchRecomputation() {
        var countMoves = 0
        var largest = 0.0
        for seed in 0..<20 {
            let lp = Self.wideLP(seed: 3_000 + UInt64(seed))
            var rng = SeededGenerator(seed: 4_000 + UInt64(seed))
            var lower = lp.xl
            var upper = lp.xu
            var activity = RowActivity(lp: lp, lower: lower, upper: upper)
            for change in 0..<200 {
                let j = rng.integer(in: 0...(lp.n - 1))
                var next = Self.wideBounds(&rng)
                switch rng.integer(in: 0...5) {
                case 0: next.lower = lower[j]
                case 1: next.upper = upper[j]
                default: break
                }
                let countsBefore = (activity.minInfinite, activity.maxInfinite)
                activity.update(column: j, from: (lower[j], upper[j]), to: next)
                lower[j] = next.lower
                upper[j] = next.upper
                if countsBefore != (activity.minInfinite, activity.maxInfinite) { countMoves += 1 }

                let fresh = RowActivity(lp: lp, lower: lower, upper: upper)
                #expect(activity.minInfinite == fresh.minInfinite, "seed \(seed) change \(change)")
                #expect(activity.maxInfinite == fresh.maxInfinite, "seed \(seed) change \(change)")
                for i in 0..<lp.m {
                    #expect(
                        Self.tight(activity.minFinite[i], fresh.minFinite[i]),
                        "seed \(seed) change \(change) row \(i): \(activity.minFinite[i]) vs \(fresh.minFinite[i])")
                    #expect(
                        Self.tight(activity.maxFinite[i], fresh.maxFinite[i]),
                        "seed \(seed) change \(change) row \(i): \(activity.maxFinite[i]) vs \(fresh.maxFinite[i])")
                    #expect(activity.minActivity(i) == -.infinity || activity.minActivity(i) == activity.minFinite[i])
                    largest = max(largest, abs(fresh.minFinite[i]), abs(fresh.maxFinite[i]))
                }
            }
        }
        #expect(countMoves > 400)
        // The sample did reach the large magnitudes.
        #expect(largest > 1e11)
    }

    /// Finding 3: the rule that decides between summed and counted, at its boundary.
    @Test func theLargestSummedContributionIsTheBoundary() {
        let limit = RowActivity.largestSummedContribution
        #expect(limit == 1e15)
        let lp = denseLP(
            rows: [[1, -1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [limit, -limit.nextUp],
            xu: [limit.nextUp, limit])
        // x: lower at the limit is summed, upper just above is counted. −y: −upper is at the
        // limit and summed (into the minimum), −lower just above and counted.
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [2])
        #expect(activity.minFinite == [0] && activity.maxFinite == [0])
        activity.update(column: 1, from: (-limit.nextUp, limit), to: (-limit, limit))
        #expect(activity.maxInfinite == [1] && activity.maxFinite == [limit])
        activity.update(column: 0, from: (limit, limit.nextUp), to: (limit, limit))
        #expect(activity.maxInfinite == [0] && activity.maxActivity(0) == 2 * limit)
    }

    /// The activity of a row without one of its entries, by hand.
    @Test func residualsOfAHandRow() {
        // 2x + 3y − z with x in [0, 10], y in [1, ∞), z in [−2, 5]: minimum −2, and a maximum
        // whose one counted contribution is y's.
        let lp = denseLP(
            rows: [[2, 3, -1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, 1, -2], xu: [10, inf, 5])
        let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minActivity(0) == -2 && activity.maxActivity(0) == .infinity)
        #expect(activity.minActivity(0, withoutEntry: 2, lower: 0, upper: 10) == -2)
        #expect(activity.minActivity(0, withoutEntry: 3, lower: 1, upper: inf) == -5)
        #expect(activity.minActivity(0, withoutEntry: -1, lower: -2, upper: 5) == 3)
        // Without y the maximum is finite: 2·10 − (−2). Without another entry it is not.
        #expect(activity.maxActivity(0, withoutEntry: 3, lower: 1, upper: inf) == 22)
        #expect(activity.maxActivity(0, withoutEntry: 2, lower: 0, upper: 10) == .infinity)
        #expect(activity.maxActivity(0, withoutEntry: -1, lower: -2, upper: 5) == .infinity)

        // Two counted contributions: none of the residuals of the maximum is finite.
        var two = activity
        two.update(column: 0, from: (0, 10), to: (0, inf))
        #expect(two.maxActivity(0, withoutEntry: 3, lower: 1, upper: inf) == .infinity)
        #expect(two.maxActivity(0, withoutEntry: 2, lower: 0, upper: inf) == .infinity)

        // Finding 1 once more: the residual without the large entry keeps the small one.
        let wide = denseLP(
            rows: [[1e5, 1]], rl: [-inf], ru: [inf], c: [0, 0], xl: [1e10, -0.3], xu: [1e10, 0.7])
        let large = RowActivity(lp: wide, lower: wide.xl, upper: wide.xu)
        #expect(abs(large.minActivity(0, withoutEntry: 1e5, lower: 1e10, upper: 1e10) - -0.3) <= 1e-15)
        #expect(abs(large.maxActivity(0, withoutEntry: 1e5, lower: 1e10, upper: 1e10) - 0.7) <= 1e-15)
    }

    /// Finding 2 for the residuals: an entry said to be counted in a row that counts none.
    @Test func aResidualOfABoundTheStructNeverHeldStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            let lp = denseLP(rows: [[1]], rl: [-inf], ru: [inf], c: [0], xl: [0], xu: [1])
            let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
            _ = activity.minActivity(0, withoutEntry: 1, lower: -.infinity, upper: 1)
        }
    }

    @Test func residualsMatchARecomputationWithoutTheColumn() {
        var onlyCounted = 0
        var checked = 0
        for seed in 0..<30 {
            let wide = seed % 2 == 1
            let lp = wide ? Self.wideLP(seed: 5_000 + UInt64(seed)) : Self.randomLP(seed: 5_000 + UInt64(seed))
            var rng = SeededGenerator(seed: 6_000 + UInt64(seed))
            var lower = lp.xl
            var upper = lp.xu
            var activity = RowActivity(lp: lp, lower: lower, upper: upper)
            for round in 0..<4 {
                for j in 0..<lp.n {
                    // The oracle: the same bounds with column j at [0, 0], where it adds nothing.
                    var lowerWithout = lower
                    var upperWithout = upper
                    lowerWithout[j] = 0
                    upperWithout[j] = 0
                    let without = RowActivity(lp: lp, lower: lowerWithout, upper: upperWithout)
                    for p in lp.a.range(ofColumn: j) {
                        let i = Int(lp.a.rowIndex[p])
                        let a = lp.a.values[p]
                        let low = activity.minActivity(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        let high = activity.maxActivity(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        let expectedLow = without.minActivity(i)
                        let expectedHigh = without.maxActivity(i)
                        let label = "seed \(seed) round \(round) row \(i) column \(j)"
                        #expect(
                            expectedLow.isInfinite ? low == expectedLow : Self.tight(low, expectedLow),
                            "\(label): \(low) vs \(expectedLow)")
                        #expect(
                            expectedHigh.isInfinite ? high == expectedHigh : Self.tight(high, expectedHigh),
                            "\(label): \(high) vs \(expectedHigh)")
                        // The case only the struct can answer: the row's one counted
                        // contribution is this entry's.
                        if activity.minInfinite[i] == 1 && low.isFinite { onlyCounted += 1 }
                        if activity.maxInfinite[i] == 1 && high.isFinite { onlyCounted += 1 }
                        checked += 1
                    }
                }
                // Move on, so that the next round measures a struct that has been updated.
                for _ in 0..<25 {
                    let j = rng.integer(in: 0...(lp.n - 1))
                    let next = wide ? Self.wideBounds(&rng) : Self.randomBounds(&rng)
                    activity.update(column: j, from: (lower[j], upper[j]), to: next)
                    lower[j] = next.lower
                    upper[j] = next.upper
                }
            }
        }
        #expect(checked > 2_000)
        #expect(onlyCounted > 200)
    }

    // MARK: - Residuals rounded outward (the review of PRP-01.2)

    /// A residual rounded to nearest can lie inside the true one by half a unit in the last
    /// place, and a bound derived from it then cuts off points that satisfy the row.
    /// `minActivityBelow` and `maxActivityAbove` lie on the safe side of the residual, one
    /// double away from the nearest value at most, and are exact when the residual is a
    /// double.
    @Test func residualsRoundOutward() {
        // 0.05x + y + z with x in [0, 1], y fixed at 1e15, z in [0.0749999, 1]. The doubles
        // near 1e15 are 0.125 apart. Without x the minimum is 1e15 + 0.0749999: not a double;
        // the nearest one, 1e15 + 0.125, is above it and the double below it is 1e15.
        let lp = denseLP(
            rows: [[0.05, 1, 1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, 1e15, 0.0749999],
            xu: [1, 1e15, 1])
        let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minInfinite == [0] && activity.maxInfinite == [0])
        #expect((1e15).nextUp == 1e15 + 0.125)
        #expect(activity.minActivity(0, withoutEntry: 0.05, lower: 0, upper: 1) == 1e15 + 0.125)
        #expect(activity.minActivityBelow(0, withoutEntry: 0.05, lower: 0, upper: 1) == 1e15)
        // A zero coefficient takes nothing out: the row's own minimum, rounded down as well.
        #expect(activity.minActivityBelow(0, withoutEntry: 0, lower: 0, upper: 1) == 1e15)
        // The maximum without x is 1e15 + 1, a double: nothing moves.
        #expect(activity.maxActivity(0, withoutEntry: 0.05, lower: 0, upper: 1) == 1e15 + 1)
        #expect(activity.maxActivityAbove(0, withoutEntry: 0.05, lower: 0, upper: 1) == 1e15 + 1)

        // The mirror image, 0.05x − y − z over the same bounds: without x the maximum is
        // −1e15 − 0.0749999; the nearest double, −(1e15 + 0.125), is below it and the double
        // above it is −1e15. The minimum without x is −1e15 − 1, a double.
        let mirrored = denseLP(
            rows: [[0.05, -1, -1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, 1e15, 0.0749999],
            xu: [1, 1e15, 1])
        let mirror = RowActivity(lp: mirrored, lower: mirrored.xl, upper: mirrored.xu)
        #expect(mirror.maxActivity(0, withoutEntry: 0.05, lower: 0, upper: 1) == -(1e15 + 0.125))
        #expect(mirror.maxActivityAbove(0, withoutEntry: 0.05, lower: 0, upper: 1) == -1e15)
        #expect(mirror.maxActivityAbove(0, withoutEntry: 0, lower: 0, upper: 1) == -1e15)
        #expect(mirror.minActivity(0, withoutEntry: 0.05, lower: 0, upper: 1) == -(1e15 + 1))
        #expect(mirror.minActivityBelow(0, withoutEntry: 0.05, lower: 0, upper: 1) == -(1e15 + 1))

        // The entry's own contribution is the row's only counted one (x has no lower bound):
        // the residual is the finite part as it stands, 1e15 + 0.0749999 again, and it is
        // rounded down too. Without another entry the minimum stays −∞.
        var counted = activity
        counted.update(column: 0, from: (0, 1), to: (-inf, 1))
        #expect(counted.minInfinite == [1])
        #expect(counted.minActivity(0, withoutEntry: 0.05, lower: -inf, upper: 1) == 1e15 + 0.125)
        #expect(counted.minActivityBelow(0, withoutEntry: 0.05, lower: -inf, upper: 1) == 1e15)
        #expect(counted.minActivityBelow(0, withoutEntry: 1, lower: 0.0749999, upper: 1) == -inf)
        #expect(counted.minActivityBelow(0, withoutEntry: 0, lower: 0, upper: 1) == -inf)
        var countedAbove = mirror
        countedAbove.update(column: 0, from: (0, 1), to: (0, inf))
        #expect(countedAbove.maxInfinite == [1])
        #expect(countedAbove.maxActivityAbove(0, withoutEntry: 0.05, lower: 0, upper: inf) == -1e15)
        #expect(countedAbove.maxActivityAbove(0, withoutEntry: -1, lower: 0.0749999, upper: 1) == inf)
        #expect(countedAbove.maxActivityAbove(0, withoutEntry: 0, lower: 0, upper: 1) == inf)

        // Residuals that are doubles come back exactly: the hand row of `residualsOfAHandRow`,
        // 2x + 3y − z with x in [0, 10], y in [1, ∞), z in [−2, 5].
        let small = denseLP(
            rows: [[2, 3, -1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, 1, -2], xu: [10, inf, 5])
        let exact = RowActivity(lp: small, lower: small.xl, upper: small.xu)
        #expect(exact.minActivityBelow(0, withoutEntry: 2, lower: 0, upper: 10) == -2)
        #expect(exact.minActivityBelow(0, withoutEntry: 3, lower: 1, upper: inf) == -5)
        #expect(exact.minActivityBelow(0, withoutEntry: -1, lower: -2, upper: 5) == 3)
        #expect(exact.maxActivityAbove(0, withoutEntry: 3, lower: 1, upper: inf) == 22)
        #expect(exact.maxActivityAbove(0, withoutEntry: 2, lower: 0, upper: 10) == inf)
        #expect(exact.maxActivityAbove(0, withoutEntry: -1, lower: -2, upper: 5) == inf)

        // On random problems of real data: infinite where the nearest residual is, and
        // otherwise on its outside, never inside, and close: the two outward steps are one
        // double each here, and a relative 1e-12 is a thousand times that.
        var moved = 0
        var checked = 0
        for seed in UInt64(1)...40 {
            let random = Self.randomLP(seed: seed)
            let measured = RowActivity(lp: random, lower: random.xl, upper: random.xu)
            for j in 0..<random.n {
                for p in random.a.range(ofColumn: j) {
                    let i = Int(random.a.rowIndex[p])
                    let a = random.a.values[p]
                    let low = measured.minActivity(i, withoutEntry: a, lower: random.xl[j], upper: random.xu[j])
                    let below = measured.minActivityBelow(i, withoutEntry: a, lower: random.xl[j], upper: random.xu[j])
                    let high = measured.maxActivity(i, withoutEntry: a, lower: random.xl[j], upper: random.xu[j])
                    let above = measured.maxActivityAbove(i, withoutEntry: a, lower: random.xl[j], upper: random.xu[j])
                    let label = "seed \(seed) row \(i) column \(j)"
                    if low.isFinite {
                        #expect(below <= low && low - below <= 1e-12 * Swift.max(1, abs(low)), "\(label): \(below) vs \(low)")
                    } else {
                        #expect(below == low, "\(label)")
                    }
                    if high.isFinite {
                        #expect(above >= high && above - high <= 1e-12 * Swift.max(1, abs(high)), "\(label): \(above) vs \(high)")
                    } else {
                        #expect(above == high, "\(label)")
                    }
                    if below != low { moved += 1 }
                    if above != high { moved += 1 }
                    checked += 1
                }
            }
        }
        #expect(checked > 500)
        #expect(moved > 50)

        // On random problems of integer data nothing may move: every sum is exact, the
        // allowances are 0 from the start and through updates, and the outward residuals are
        // the nearest ones. (An implementation that always steps outward fails here.)
        var still = 0
        for seed in UInt64(1)...40 {
            var rng = SeededGenerator(seed: seed &+ 1000)
            let whole = Self.integerLP(&rng)
            var lower = whole.xl
            var upper = whole.xu
            var measured = RowActivity(lp: whole, lower: lower, upper: upper)
            for round in 0..<3 {
                #expect(measured.minFiniteError.allSatisfy { $0 == 0 }, "seed \(seed) round \(round)")
                #expect(measured.maxFiniteError.allSatisfy { $0 == 0 }, "seed \(seed) round \(round)")
                for j in 0..<whole.n {
                    for p in whole.a.range(ofColumn: j) {
                        let i = Int(whole.a.rowIndex[p])
                        let a = whole.a.values[p]
                        let low = measured.minActivity(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        let below = measured.minActivityBelow(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        let high = measured.maxActivity(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        let above = measured.maxActivityAbove(i, withoutEntry: a, lower: lower[j], upper: upper[j])
                        #expect(below == low && above == high, "seed \(seed) round \(round) row \(i) column \(j)")
                        still += 1
                    }
                }
                for _ in 0..<10 {
                    let j = rng.integer(in: 0...(whole.n - 1))
                    let next = Self.integerBounds(&rng)
                    measured.update(column: j, from: (lower[j], upper[j]), to: next)
                    lower[j] = next.lower
                    upper[j] = next.upper
                }
            }
        }
        #expect(still > 1_000)
    }

    /// A column's bounds in whole numbers: each side infinite with probability a quarter.
    private static func integerBounds(_ rng: inout SeededGenerator) -> (lower: Double, upper: Double) {
        let anchor = Double(rng.integer(in: -5...5))
        let width = Double(rng.integer(in: 0...7))
        return (rng.chance(0.25) ? -Double.infinity : anchor, rng.chance(0.25) ? Double.infinity : anchor + width)
    }

    /// A random problem of integer data, m ≤ 12 rows and n ≤ 15 columns: coefficients ±1…±9
    /// and bounds from `integerBounds`.
    private static func integerLP(_ rng: inout SeededGenerator) -> CompiledLP {
        let m = rng.integer(in: 1...12)
        let n = rng.integer(in: 1...15)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n {
            for i in 0..<m where rng.chance(0.4) {
                let magnitude = Double(rng.integer(in: 1...9))
                entries.append((i, j, rng.chance(0.5) ? magnitude : -magnitude))
            }
        }
        var xl: [Double] = []
        var xu: [Double] = []
        for _ in 0..<n {
            let bounds = integerBounds(&rng)
            xl.append(bounds.lower)
            xu.append(bounds.upper)
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: xl, xu: xu, rl: [Double](repeating: -.infinity, count: m),
            ru: [Double](repeating: .infinity, count: m))
    }

    /// The review of PRP-01.3: what the double-double sums have themselves rounded away can
    /// land inside as well, and the low part does not show it. The error allowance does.
    @Test func aSumsOwnErrorMovesTheResidualOutward() {
        // 2⁻³⁸·x + c·y + z with c = 0.6063151133477824, x in [0, 10], y fixed at
        // 1644299513976797 and z fixed at z₀ = −0.05942802945410417. When z joins the sum
        // beside c·y (about 1e15), one ulp of z₀ (2⁻⁵⁷ = 6.9e-18) is rounded away in the low
        // part.
        let c = 0.6063151133477824
        let fixed = 1644299513976797.0
        let z0 = -0.05942802945410417
        let step = 0x1p-38
        #expect(z0.ulp == 0x1p-57)
        let lp = denseLP(
            rows: [[step, c, 1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, fixed, z0], xu: [10, fixed, z0])
        var activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minFiniteError[0] >= z0.ulp && activity.minFiniteError[0] <= 2 * z0.ulp)
        // y leaves. The minimum is now exactly z₀, x contributing 0; the stored sum is one
        // double above z₀ with a low part of 0, and so is the nearest residual without x.
        activity.update(column: 1, from: (fixed, fixed), to: (0, 0))
        #expect(activity.minInfinite == [0])
        #expect(activity.minFinite[0] == z0.nextUp)
        #expect(activity.minFiniteLow[0] == 0)
        #expect(activity.minActivity(0, withoutEntry: step, lower: 0, upper: 10) == z0.nextUp)
        // The allowance has kept what was lost (it never shrinks), and the outward residual
        // is not above z₀: the allowance takes it back to z₀ and rounding down one double on.
        #expect(activity.minFiniteError[0] > 0)
        #expect(activity.minFiniteError[0] >= z0.ulp && activity.minFiniteError[0] <= 2 * z0.ulp)
        let below = activity.minActivityBelow(0, withoutEntry: step, lower: 0, upper: 10)
        #expect(below <= z0)
        #expect(below == z0.nextDown)
        #expect(activity.minActivityBelow(0, withoutEntry: 0, lower: 0, upper: 10) == z0.nextDown)
        // The whole row rounded outward is the same thing with nothing taken out.
        #expect(activity.minActivityBelow(0) == z0.nextDown)
        #expect(activity.maxActivityAbove(0) >= z0 + 10 * step)
        // The maximum of the same row, exactly z₀ + 10·2⁻³⁸ and exactly z₀ without x, is
        // not undercut either.
        #expect(activity.maxActivityAbove(0, withoutEntry: 0, lower: 0, upper: 10) >= z0 + 10 * step)
        #expect(activity.maxActivityAbove(0, withoutEntry: step, lower: 0, upper: 10) >= z0)

        // `==` is about the sums and the counts, not about the history: a value built afresh
        // with z fixed one double higher holds the same sums with an allowance of 0, and the
        // two are equal.
        let afresh = RowActivity(lp: lp, lower: [0, 0, z0.nextUp], upper: [10, 0, z0.nextUp])
        #expect(afresh.minFiniteError == [0] && afresh.maxFiniteError == [0])
        #expect(afresh.minFinite == activity.minFinite && afresh.maxFinite == activity.maxFinite)
        #expect(afresh == activity)
        #expect(afresh.minFiniteError != activity.minFiniteError)

        // The mirror image for the maximum: 2⁻³⁸·x − c·y + z with x in [−10, 0] and z fixed
        // at −z₀. Once y has left the maximum is exactly −z₀; the stored sum is one double
        // below it.
        let mirrored = denseLP(
            rows: [[step, -c, 1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [-10, fixed, -z0],
            xu: [0, fixed, -z0])
        var mirror = RowActivity(lp: mirrored, lower: mirrored.xl, upper: mirrored.xu)
        mirror.update(column: 1, from: (fixed, fixed), to: (0, 0))
        #expect(mirror.maxFinite[0] == (-z0).nextDown)
        #expect(mirror.maxFiniteLow[0] == 0)
        #expect(mirror.maxActivity(0, withoutEntry: step, lower: -10, upper: 0) == (-z0).nextDown)
        #expect(mirror.maxFiniteError[0] > 0)
        let above = mirror.maxActivityAbove(0, withoutEntry: step, lower: -10, upper: 0)
        #expect(above >= -z0)
        #expect(above == (-z0).nextUp)

        // Integer data sums exactly: the allowances stay 0 through updates and nothing moves.
        // 2x + 3y − z with x in [3, 4], y in [1, 7], z in [−1, 1] after the updates:
        // minimum 6 + 3 − 1 = 8 and 5 without y, maximum 8 + 21 + 1 = 30 and 9 without y.
        let small = denseLP(
            rows: [[2, 3, -1]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, 1, -2], xu: [10, 7, 5])
        var exact = RowActivity(lp: small, lower: small.xl, upper: small.xu)
        exact.update(column: 0, from: (0, 10), to: (3, 4))
        exact.update(column: 2, from: (-2, 5), to: (-1, 1))
        #expect(exact.minFiniteError == [0] && exact.maxFiniteError == [0])
        #expect(exact.minActivity(0) == 8 && exact.maxActivity(0) == 30)
        #expect(exact.minActivityBelow(0, withoutEntry: 3, lower: 1, upper: 7) == 5)
        #expect(exact.maxActivityAbove(0, withoutEntry: 3, lower: 1, upper: 7) == 9)
        #expect(exact.minActivityBelow(0) == 8 && exact.maxActivityAbove(0) == 30)
        // A counted contribution makes the whole row's side infinite: with z unbounded
        // above, −z has no minimum.
        exact.update(column: 2, from: (-1, 1), to: (-1, inf))
        #expect(exact.minActivityBelow(0) == -inf && exact.maxActivityAbove(0) == 30)
    }

    /// The review of PRP-01.4: a product so small that its rounding error is below the
    /// smallest double is not held exactly (the FMA remainder underflows), and nothing in
    /// the two-sums shows it. One unit of the smallest double per such product goes into the
    /// allowance.
    @Test func aProductWhoseRemainderUnderflowsIsAllowedFor() {
        // t is the smallest double, 2⁻¹⁰⁷⁴. With a = 0.75·2⁻⁵³⁷ and y fixed at 2⁻⁵³⁶ the
        // product a·y is exactly 1.5t. It rounds to 2t (the tie goes to the even neighbour),
        // and its remainder −0.5t rounds to 0.
        let t = Double.leastNonzeroMagnitude
        let a = 0x1.8p-538
        let fixed = 0x1p-536
        #expect(t == 0x1p-1074 && a == 0.75 * 0x1p-537)
        #expect(a * fixed == 2 * t)
        #expect(a * fixed < RowActivity.smallestExactProduct)

        // x + a·y + a·z with x in [0, 1], y and z fixed. The true minimum is 0 + 1.5t + 1.5t
        // = 3t and the stored one is 2t + 2t = 4t, every addition exact. Each of the two
        // products puts t into the allowance: 0 → (0 + 2t) one double up = 3t → (3t + 2t)
        // one double up = 6t. The contribution 1·0 of x is exactly 0 and puts in nothing.
        let lp = denseLP(
            rows: [[1, a, a]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [0, fixed, fixed], xu: [1, fixed, fixed])
        let activity = RowActivity(lp: lp, lower: lp.xl, upper: lp.xu)
        #expect(activity.minFinite[0] == 4 * t)
        #expect(activity.minFiniteLow[0] == 0)
        #expect(activity.minFiniteError[0] == 6 * t)
        // The nearest residual without x is the stored 4t, above the true 3t: from
        // `… ≤ 5t` it gives x ≤ t and cuts off x = 2t, which satisfies the row (2t + 3t).
        #expect(activity.minActivity(0, withoutEntry: 1, lower: 0, upper: 1) == 4 * t)
        // The outward one: 4t − 6t = −2t, and one double down.
        let below = activity.minActivityBelow(0, withoutEntry: 1, lower: 0, upper: 1)
        #expect(below <= 3 * t)
        #expect(below == -3 * t)
        #expect(5 * t - below >= 2 * t)
        // The maximum is 1 + 3t, stored as 1 with a low part of 4t; without x it is 4t, and
        // the outward residual is 4t + 6t and one double up.
        #expect(activity.maxFinite[0] == 1 && activity.maxFiniteLow[0] == 4 * t)
        #expect(activity.maxFiniteError[0] == 6 * t)
        #expect(activity.maxActivityAbove(0, withoutEntry: 1, lower: 0, upper: 1) == 11 * t)

        // The mirror image: x − a·y − a·z with x in [−1, 0]. The true maximum is −3t and
        // the stored one is −4t, which is below it: from `… ≥ −5t` the nearest residual
        // gives x ≥ −t and cuts off x = −2t. The outward one is −4t + 6t and one double up.
        let mirrored = denseLP(
            rows: [[1, -a, -a]], rl: [-inf], ru: [inf], c: [0, 0, 0], xl: [-1, fixed, fixed],
            xu: [0, fixed, fixed])
        let mirror = RowActivity(lp: mirrored, lower: mirrored.xl, upper: mirrored.xu)
        #expect(mirror.maxFinite[0] == -4 * t)
        #expect(mirror.maxFiniteError[0] == 6 * t)
        #expect(mirror.maxActivity(0, withoutEntry: 1, lower: -1, upper: 0) == -4 * t)
        let above = mirror.maxActivityAbove(0, withoutEntry: 1, lower: -1, upper: 0)
        #expect(above >= -3 * t)
        #expect(above == 3 * t)

        // A contribution that leaves is allowed for again (the allowance never shrinks):
        // y moves to 0, its product a·0 is exactly 0 and puts in nothing, the one taken out
        // puts in t. 6t → (6t + 2t) one double up = 9t.
        var moved = activity
        moved.update(column: 1, from: (fixed, fixed), to: (0, 0))
        #expect(moved.minFinite[0] == 2 * t)
        #expect(moved.minFiniteError[0] == 9 * t)

        // A product of ordinary size is exact, remainder and all, and puts in nothing.
        let ordinary = denseLP(rows: [[0.1, 0.3]], rl: [-inf], ru: [inf], c: [0, 0], xl: [0.7, 0], xu: [0.7, 0])
        let exact = RowActivity(lp: ordinary, lower: ordinary.xl, upper: ordinary.xu)
        #expect(exact.minFiniteError == [0] && exact.maxFiniteError == [0])
    }
}
