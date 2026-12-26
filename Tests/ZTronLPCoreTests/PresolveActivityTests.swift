// Rule P1 of specification v0.2 §7.2 (group PRE-05): the presolve workspace keeps one
// `RowActivity` current with its working column bounds. The oracle of these tests is a
// row-by-row recomputation from the workspace's bounds and active flags over the CSR view; it
// shares no code with `RowActivity` and decides by the bound, not by the product.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore          // `PresolveWorkspace` is internal

@Suite("Presolve: row activities (P1)")
struct PresolveActivityTests {
    /// A column's bounds: each side infinite with probability a quarter.
    private static func randomBounds(_ rng: inout SeededGenerator) -> (lower: Double, upper: Double) {
        let anchor = rng.uniform(in: -5...5)
        let width = rng.uniform(in: 0...7)
        let lower = rng.chance(0.25) ? -Double.infinity : anchor
        let upper = rng.chance(0.25) ? Double.infinity : anchor + width
        return (lower, upper)
    }

    /// A random problem with 2 ≤ m ≤ 12 rows, 2 ≤ n ≤ 15 columns unless told otherwise, and a
    /// quarter of the column bounds infinite. Its rows are free, or with `boundedRows` each
    /// has finite bounds around zero.
    private static func randomLP(
        seed: UInt64, columns: ClosedRange<Int> = 2...15, boundedRows: Bool = false
    ) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = rng.integer(in: 2...12)
        let n = rng.integer(in: columns)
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
        var rl = [Double](repeating: -.infinity, count: m)
        var ru = [Double](repeating: .infinity, count: m)
        if boundedRows {
            for i in 0..<m {
                rl[i] = rng.uniform(in: -40...0)
                ru[i] = rng.uniform(in: 0...40)
            }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// Minimum and maximum activity of row `i` over the workspace's working bounds, summed
    /// over the active columns only: an infinite bound makes its side infinite.
    private static func direct(_ workspace: PresolveWorkspace, row i: Int) -> (min: Double, max: Double) {
        let aT = workspace.lp.aT
        var minimum = 0.0
        var maximum = 0.0
        for p in aT.range(ofColumn: i) {
            let j = Int(aT.rowIndex[p])
            guard workspace.columnActive[j] else { continue }
            let a = aT.values[p]
            minimum += a * (a > 0 ? workspace.xl[j] : workspace.xu[j])
            maximum += a * (a > 0 ? workspace.xu[j] : workspace.xl[j])
        }
        return (minimum, maximum)
    }

    /// `|a − b| ≤ 1e-9 · max(1, |a|, |b|)`; two infinities are close when they are equal.
    private static func close(_ a: Double, _ b: Double) -> Bool {
        if a.isInfinite || b.isInfinite { return a == b }
        return abs(a - b) <= 1e-9 * Swift.max(1, abs(a), abs(b))
    }

    /// Whether the activity of every active row is what `direct` recomputes.
    private static func activityIsCurrent(_ workspace: PresolveWorkspace) -> Bool {
        for i in 0..<workspace.lp.m where workspace.rowActive[i] {
            let expected = direct(workspace, row: i)
            if !close(workspace.activity.minActivity(i), expected.min) { return false }
            if !close(workspace.activity.maxActivity(i), expected.max) { return false }
        }
        return true
    }

    // MARK: PRE-05.1

    @Test func theWorkspaceActivityMatchesARecomputation() {
        var toInfinity = 0
        var fromInfinity = 0
        for (seed, mode) in [(UInt64(1), Presolve.Mode.full), (2, .boundsOnly), (3, .full)] {
            let lp = Self.randomLP(seed: seed)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: mode)
            #expect(Self.activityIsCurrent(workspace), "seed \(seed), before any change")
            #expect(workspace.activity.matrix == lp.a)
            var rng = SeededGenerator(seed: seed &* 977 &+ 13)
            for change in 0..<200 {
                let j = rng.integer(in: 0...(lp.n - 1))
                let old = (lower: workspace.xl[j], upper: workspace.xu[j])
                let new = Self.randomBounds(&rng)
                for (before, after) in [(old.lower, new.lower), (old.upper, new.upper)] {
                    if before.isFinite && after.isInfinite { toInfinity += 1 }
                    if before.isInfinite && after.isFinite { fromInfinity += 1 }
                }
                workspace.setBounds(column: j, lower: new.lower, upper: new.upper)
                #expect(workspace.xl[j] == new.lower && workspace.xu[j] == new.upper)
                #expect(Self.activityIsCurrent(workspace), "seed \(seed), change \(change)")
            }
            // `setBounds` counts nothing and records nothing.
            #expect(workspace.statistics == Presolve.Statistics() && workspace.steps.isEmpty && !workspace.changed)
            // The value is the one a fresh build over the final bounds gives, counts exactly.
            let fresh = RowActivity(lp: lp, lower: workspace.xl, upper: workspace.xu)
            #expect(workspace.activity.minInfinite == fresh.minInfinite)
            #expect(workspace.activity.maxInfinite == fresh.maxInfinite)
        }
        // The sample is what the row asks for: changes to infinity and back, many of each.
        #expect(toInfinity >= 50 && fromInfinity >= 50)
    }

    // MARK: PRE-05.2

    @Test func removedColumnsLeaveTheActivity() {
        for seed in 0..<12 {
            let lp = Self.randomLP(seed: UInt64(100 + seed), columns: 12...18, boundedRows: true)
            for mode in [Presolve.Mode.full, .boundsOnly] {
                var workspace = PresolveWorkspace(lp, tolerances: .default, mode: mode)
                var rng = SeededGenerator(seed: UInt64(seed) &* 31 &+ 7)
                // Ten different columns, each fixed at a value of its own.
                var fixed: [Int] = []
                while fixed.count < 10 {
                    let j = rng.integer(in: 0...(lp.n - 1))
                    if !fixed.contains(j) { fixed.append(j) }
                }
                for j in fixed {
                    let value = rng.uniform(in: -3...3)
                    workspace.setBounds(column: j, lower: value, upper: value)
                }
                #expect(workspace.fixedColumns() == nil, "seed \(seed)")
                let removed = mode == .full
                for j in 0..<lp.n {
                    #expect(workspace.columnActive[j] == !(removed && fixed.contains(j)), "seed \(seed) column \(j)")
                }
                #expect(Self.activityIsCurrent(workspace), "seed \(seed) \(mode)")
                // What left the activity went into the row's bounds: the stored `rl`, `ru` are
                // the original ones less the removed columns' values, so L_i and U_i over the
                // active columns compare with them as they stand.
                for i in 0..<lp.m {
                    var moved = 0.0
                    for p in lp.aT.range(ofColumn: i) where !workspace.columnActive[Int(lp.aT.rowIndex[p])] {
                        moved += lp.aT.values[p] * workspace.xl[Int(lp.aT.rowIndex[p])]
                    }
                    #expect(Self.close(workspace.rl[i] + moved, lp.rl[i]), "seed \(seed) row \(i)")
                    #expect(Self.close(workspace.ru[i] + moved, lp.ru[i]), "seed \(seed) row \(i)")
                    #expect(workspace.minActivity(row: i) == workspace.activity.minActivity(i))
                    #expect(workspace.maxActivity(row: i) == workspace.activity.maxActivity(i))
                }
                // Rows and columns that the other rules remove: the active rows stay right,
                // and a column without rows leaves the activity like a fixed one.
                workspace.singletonRows()
                _ = workspace.emptyRows()
                _ = workspace.emptyColumns()
                #expect(Self.activityIsCurrent(workspace), "seed \(seed) \(mode), after the other rules")
                let rebuilt = RowActivity(
                    lp: lp, lower: (0..<lp.n).map { workspace.columnActive[$0] ? workspace.xl[$0] : 0 },
                    upper: (0..<lp.n).map { workspace.columnActive[$0] ? workspace.xu[$0] : 0 })
                #expect(workspace.activity.minInfinite == rebuilt.minInfinite, "seed \(seed) \(mode)")
                #expect(workspace.activity.maxInfinite == rebuilt.maxInfinite, "seed \(seed) \(mode)")
            }
        }
    }

    // MARK: PRE-05.3

    /// Whether an implied bound is the expected one: both absent, or both there and close.
    private static func same(_ bound: Double?, _ expected: Double?) -> Bool {
        guard let bound, let expected else { return bound == nil && expected == nil }
        return close(bound, expected)
    }

    /// Columns x in [0, 10], y in [1, 2], z in [0, 4], w in [0, ∞).
    ///
    ///     row 0:    1 ≤ 2x + 3y − z ≤ 10       a positive coefficient on x
    ///     row 1:   −6 ≤ −4x + y     ≤ 3        a negative one
    ///     row 2:    0 ≤ x + y + w   ≤ 5        w's contribution to the maximum is infinite
    ///     row 3:   −1 ≤ x − y                  no upper bound
    @Test func impliedBoundsMatchHandComputation() {
        let lp = denseLP(
            rows: [[2, 3, -1, 0], [-4, 1, 0, 0], [1, 1, 0, 1], [1, -1, 0, 0]], rl: [1, -6, 0, -1],
            ru: [10, 3, 5, inf], c: [0, 0, 0, 0], xl: [0, 1, 0, 0], xu: [10, 2, 4, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)

        // Row 0, x: without x the row lies in [3·1 − 4, 3·2 − 0] = [−1, 6].
        // 2x ≤ 10 − (−1) gives x ≤ 5.5; 2x ≥ 1 − 6 gives x ≥ −2.5.
        var bounds = workspace.impliedBounds(column: 0, row: 0)
        #expect(Self.same(bounds.lower, -2.5) && Self.same(bounds.upper, 5.5))
        // Row 0, z (coefficient −1): without z the row lies in [0 + 3, 20 + 6] = [3, 26].
        // −z ≤ 10 − 3 gives z ≥ −7; −z ≥ 1 − 26 gives z ≤ 25.
        bounds = workspace.impliedBounds(column: 2, row: 0)
        #expect(Self.same(bounds.lower, -7) && Self.same(bounds.upper, 25))

        // Row 1, x (coefficient −4): without x the row is y, in [1, 2].
        // −4x ≤ 3 − 1 gives x ≥ −0.5; −4x ≥ −6 − 2 gives x ≤ 2.
        bounds = workspace.impliedBounds(column: 0, row: 1)
        #expect(Self.same(bounds.lower, -0.5) && Self.same(bounds.upper, 2))

        // Row 2, x: without x the row is y + w, in [1, ∞). x ≤ 5 − 1 = 4; no lower bound.
        bounds = workspace.impliedBounds(column: 0, row: 2)
        #expect(bounds.lower == nil && Self.same(bounds.upper, 4))
        // Row 2, w: the infinite contribution is its own, so the rest is finite: x + y in
        // [1, 12]. w ≤ 5 − 1 = 4; w ≥ 0 − 12 = −12.
        bounds = workspace.impliedBounds(column: 3, row: 2)
        #expect(Self.same(bounds.lower, -12) && Self.same(bounds.upper, 4))

        // Row 3, x: no upper bound on the row, so none on x; x ≥ −1 − (−1) = 0 from −y ≤ −1.
        bounds = workspace.impliedBounds(column: 0, row: 3)
        #expect(Self.same(bounds.lower, 0) && bounds.upper == nil)
        // Row 3, y (coefficient −1): −y ≥ −1 − 10 gives y ≤ 11; no lower bound.
        bounds = workspace.impliedBounds(column: 1, row: 3)
        #expect(bounds.lower == nil && Self.same(bounds.upper, 11))

        // No entry, and the form with the coefficient at hand.
        bounds = workspace.impliedBounds(column: 3, row: 0)
        #expect(bounds.lower == nil && bounds.upper == nil)
        bounds = workspace.impliedBounds(column: 0, row: 1, coefficient: -4)
        #expect(Self.same(bounds.lower, -0.5) && Self.same(bounds.upper, 2))

        // The bounds follow a bound change: with y ≤ 1.5 row 0 without x lies in [−1, 4.5],
        // so x ≥ (1 − 4.5) / 2 = −1.75 and x ≤ 5.5 as before.
        workspace.setBounds(column: 1, lower: 1, upper: 1.5)
        bounds = workspace.impliedBounds(column: 0, row: 0)
        #expect(Self.same(bounds.lower, -1.75) && Self.same(bounds.upper, 5.5))

        // And a removed column: z fixed at 4 moves into the row's bounds, 5 ≤ 2x + 3y ≤ 14,
        // and leaves the activity: without x the row lies in [3, 4.5]. x ≤ (14 − 3) / 2 = 5.5,
        // x ≥ (5 − 4.5) / 2 = 0.25.
        workspace.setBounds(column: 2, lower: 4, upper: 4)
        #expect(workspace.fixedColumns() == nil && !workspace.columnActive[2])
        #expect(workspace.rl[0] == 5 && workspace.ru[0] == 14)
        bounds = workspace.impliedBounds(column: 0, row: 0)
        #expect(Self.same(bounds.lower, 0.25) && Self.same(bounds.upper, 5.5))
    }

    // MARK: PRE-12.1

    /// PRE-12.1: a bound `impliedBounds` gives never claims more than the data. The residual
    /// of the row's other columns is read rounded outward (`RowActivity.minActivityBelow`,
    /// `maxActivityAbove`).
    ///
    ///     0.05x + y + z ≤ 1e15 + 0.125,   y fixed at 1e15, z in [0.0749999, 1], x in [0, 1].
    ///
    /// The doubles at 1e15 are 0.125 apart, so 1e15 + 0.125 is a double. Without x the row is
    /// at least 1e15 + 0.0749999, which lies between the doubles 1e15 and 1e15 + 0.125: the
    /// nearest is 1e15 + 0.125 (0.0749999 > 0.0625) and gives x ≤ 0 / 0.05 = 0, which cuts off
    /// x = 1 (at z = 0.0749999 the row reads 0.05 + 0.0749999 = 0.1249999 ≤ 0.125 above 1e15).
    /// Rounded down the residual is 1e15, and the bound is fl(0.125 / 0.05): 0.05 as a double
    /// is 0.05 + 2.8e-18, the quotient 2.5 − 1.4e-16, and the doubles at 2.5 are 4.4e-16
    /// apart, so the nearest is 2.5.
    /// The mirror image (x in [−1, 0], y fixed at −1e15, z in [−1, −0.0749999],
    /// `0.05x + y + z ≥ −1e15 − 0.125`): without x the row is at most −1e15 − 0.0749999,
    /// rounded up −1e15, and x ≥ −0.125 / 0.05 = −2.5.
    @Test func impliedBoundsNeverClaimMoreThanTheData() {
        let high = 1e15
        let above = denseLP(
            rows: [[0.05, 1, 1]], rl: [-inf], ru: [high + 0.125], c: [0, 0, 0],
            xl: [0, high, 0.0749999], xu: [1, high, 1])
        #expect(above.ru[0] - high == 0.125)
        let upper = PresolveWorkspace(above, tolerances: .default, mode: .full).impliedBounds(column: 0, row: 0)
        #expect(upper.upper == 2.5 && upper.lower == nil, "x ≤ \(String(describing: upper.upper))")

        let below = denseLP(
            rows: [[0.05, 1, 1]], rl: [-high - 0.125], ru: [inf], c: [0, 0, 0],
            xl: [-1, -high, -1], xu: [0, -high, -0.0749999])
        let lower = PresolveWorkspace(below, tolerances: .default, mode: .full).impliedBounds(column: 0, row: 0)
        #expect(lower.lower == -2.5 && lower.upper == nil, "x ≥ \(String(describing: lower.lower))")

        // Every sign turned on the coefficients instead: −0.05x − y − z ≥ −1e15 − 0.125 over
        // the first problem's bounds is the first row, and gives x ≤ 2.5 through a negative
        // coefficient (−0.05x ≥ −0.125, the maximum of −y − z rounded up to −1e15).
        let turned = denseLP(
            rows: [[-0.05, -1, -1]], rl: [-high - 0.125], ru: [inf], c: [0, 0, 0],
            xl: [0, high, 0.0749999], xu: [1, high, 1])
        let negative = PresolveWorkspace(turned, tolerances: .default, mode: .full).impliedBounds(column: 0, row: 0)
        #expect(negative.upper == 2.5 && negative.lower == nil, "x ≤ \(String(describing: negative.upper))")
    }

    /// The workspace of `2x + y + z + 0·w = 10` (row 0), `−4x + y = 3` (row 1) and
    /// `2x + y + w = 10` (row 2) with y in [1, 2], z in [0, 4], w in [0, ∞) and x in `x`.
    ///
    /// - Row 0: without x the row lies in [1 + 0, 2 + 4] = [1, 6], so 2x is in [4, 9] and
    ///   x in [2, 4.5].
    /// - Row 1: −4x = 3 − y is in [1, 2], so x is in [−0.5, −0.25].
    /// - Row 2: without x the row lies in [1, ∞): x ≤ (10 − 1) / 2 = 4.5, and no lower bound.
    private static func impliedFreeWorkspace(x: (Double, Double)) -> PresolveWorkspace {
        let lp = denseLP(
            rows: [[2, 1, 1, 0], [-4, 1, 0, 0], [2, 1, 0, 1]], rl: [10, 3, 10], ru: [10, 3, 10],
            c: [0, 0, 0, 0], xl: [0, 1, 0, 0], xu: [0, 2, 4, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        workspace.setBounds(column: 0, lower: x.0, upper: x.1)
        return workspace
    }

    /// PRE-12.1: `isImpliedFree(column:row:)` is true when the row's activity keeps the column
    /// inside its bounds and false when a bound cuts into the implied range by 1e-3. The
    /// implied ranges are derived at `impliedFreeWorkspace`.
    @Test func impliedFreeIsDecidedByTheRow() {
        func free(_ lower: Double, _ upper: Double, row: Int) -> Bool {
            Self.impliedFreeWorkspace(x: (lower, upper)).isImpliedFree(column: 0, row: row)
        }
        // Row 0 implies [2, 4.5]: bounds equal to it, wider, and with one end infinite.
        #expect(free(2, 4.5, row: 0) && free(1, 5, row: 0) && free(-inf, 4.5, row: 0) && free(2, inf, row: 0))
        // A bound that cuts into the implied range by 1e-3, at either end.
        #expect(!free(2.001, 5, row: 0) && !free(1, 4.499, row: 0))
        #expect(!free(3, 4, row: 0) && !free(2.001, inf, row: 0) && !free(-inf, 4.499, row: 0))
        // A negative coefficient: row 1 implies [−0.5, −0.25].
        #expect(free(-0.5, -0.25, row: 1) && free(-1, 0, row: 1))
        #expect(!free(-0.499, 0, row: 1) && !free(-1, -0.251, row: 1))
        // An end the row does not bound: row 2 says x ≤ 4.5 and nothing from below.
        #expect(free(-inf, 4.5, row: 2) && free(-inf, 5, row: 2))
        #expect(!free(0, 5, row: 2) && !free(-1e300, 5, row: 2) && !free(-inf, 4.499, row: 2))
    }

    /// PRE-12.1: what `isImpliedFree` says at its edges.
    @Test func impliedFreeAtItsEdges() {
        func workspace(_ lower: Double, _ upper: Double) -> PresolveWorkspace {
            Self.impliedFreeWorkspace(x: (lower, upper))
        }
        // A column with both bounds infinite is implied free whatever the row says: a row
        // that bounds it, one that bounds one end, and a row it has no entry in.
        #expect(workspace(-inf, inf).isImpliedFree(column: 0, row: 0))
        #expect(workspace(-inf, inf).isImpliedFree(column: 0, row: 2))
        #expect(workspace(-inf, inf).isImpliedFree(column: 2, row: 1) == false)   // z in [0, 4], no entry
        var noEntry = workspace(-inf, inf)
        noEntry.setBounds(column: 2, lower: -inf, upper: inf)
        #expect(noEntry.isImpliedFree(column: 2, row: 1))
        // A stored coefficient of 0 says nothing: w in [0, ∞) has no entry in row 0 that counts.
        #expect(!workspace(-inf, inf).isImpliedFree(column: 3, row: 0, coefficient: 0))

        // τ is in the column's units: the feasibility tolerance (1e-7 by default) over the
        // larger of 1 and |a|. Row 0 has a = 2: τ = 5e-8. A lower bound 2⁻²⁵ = 2.98e-8 inside
        // the implied range is within it, one 2⁻²³ = 1.19e-7 inside is not; the same at the
        // upper end, 4.5.
        let small = 0x1p-25
        let large = 0x1p-23
        #expect(2 + small > 2 && 4.5 - small < 4.5)
        #expect(workspace(2 + small, 5).isImpliedFree(column: 0, row: 0))
        #expect(workspace(1, 4.5 - small).isImpliedFree(column: 0, row: 0))
        #expect(!workspace(2 + large, 5).isImpliedFree(column: 0, row: 0))
        #expect(!workspace(1, 4.5 - large).isImpliedFree(column: 0, row: 0))
        // Row 1 has a = −4: τ = 2.5e-8. 2⁻²⁶ = 1.49e-8 is within it, 2⁻²⁵ is not.
        #expect(workspace(-0.5 + 0x1p-26, 0).isImpliedFree(column: 0, row: 1))
        #expect(!workspace(-0.5 + small, 0).isImpliedFree(column: 0, row: 1))
        // An entry below 1 does not widen τ: in `0.5x + y = 10` with y in [1, 2] the row
        // implies x in [16, 18], τ = 1e-7: 2⁻²⁴ = 5.96e-8 is within it, 2⁻²² = 2.38e-7 is not.
        func half(_ lower: Double) -> Bool {
            let lp = denseLP(rows: [[0.5, 1]], rl: [10], ru: [10], c: [0, 0], xl: [lower, 1], xu: [20, 2])
            return PresolveWorkspace(lp, tolerances: .default, mode: .full).isImpliedFree(column: 0, row: 0)
        }
        #expect(half(16) && half(16 + 0x1p-24) && !half(16 + 0x1p-22))

        // A NaN anywhere answers false: a bound of the column, the entry, a bound of the row.
        #expect(!workspace(.nan, 5).isImpliedFree(column: 0, row: 0))
        #expect(!workspace(1, .nan).isImpliedFree(column: 0, row: 0))
        #expect(!workspace(.nan, inf).isImpliedFree(column: 0, row: 0))
        #expect(!workspace(1, 5).isImpliedFree(column: 0, row: 0, coefficient: .nan))
        #expect(!workspace(-inf, inf).isImpliedFree(column: 0, row: 0, coefficient: .nan))
        // A NaN bound of another column of the row is counted by the activity: that side is
        // unknown, and x has a finite bound there.
        var other = workspace(1, 5)
        other.setBounds(column: 1, lower: .nan, upper: 2)
        #expect(!other.isImpliedFree(column: 0, row: 0))

        // Bounds that cross are not implied by anything, however close: with y fixed at 1 and
        // z at 0 row 0 implies x = 4.5, and [4.5 + 2⁻²⁶, 4.5 − 2⁻²⁶] is within τ of it at both
        // ends. The column stays for the bound check.
        var crossed = workspace(4.5 + 0x1p-26, 4.5 - 0x1p-26)
        crossed.setBounds(column: 1, lower: 1, upper: 1)
        crossed.setBounds(column: 2, lower: 0, upper: 0)
        #expect(!crossed.isImpliedFree(column: 0, row: 0))
        var met = workspace(4.5, 4.5)
        met.setBounds(column: 1, lower: 1, upper: 1)
        met.setBounds(column: 2, lower: 0, upper: 0)
        #expect(met.isImpliedFree(column: 0, row: 0))
    }

    // MARK: PRE-05.4

    /// The rules of v0.1 and one member outside them, which opens the gate of P1's test and
    /// does nothing else: by §7.4 doubleton equations run only in mode `.reduceMILP`, so in
    /// the modes `.full` and `.boundsOnly` of these tests the member has no rule. (Not
    /// `.redundantRows`: that rule removes rows.)
    private static let beyondV01 = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.doubletonEquations))
    private static let onlyV01 = Presolve.Options(rules: .v01)

    /// The row of an infeasible outcome's reason, or `nil` for any other outcome.
    private static func infeasibleReason(_ pre: Presolve) -> String? {
        if case .infeasible(let reason) = pre.outcome { return reason }
        return nil
    }

    /// Whether a run ended by P1's verdict on the row named `row`: the reason says "cannot
    /// hold", which no other path to an infeasible outcome does, and names the row.
    private static func endedByActivity(_ pre: Presolve, row: String) -> Bool {
        guard let reason = infeasibleReason(pre) else { return false }
        return reason.contains("cannot hold") && reason.contains("row \(row) ")
    }

    @Test func aRowThatCannotHoldIsInfeasibleByActivity() {
        // x + y ≥ 3 with x, y in [0, 1]: the row reaches 2 at most.
        let broken = denseLP(rows: [[1, 1]], rl: [3], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        // x + y ≥ 2 + 1e-12: short by less than τ = 1e-7 · (2 + 1e-12).
        let tight = denseLP(rows: [[1, 1]], rl: [2 + 1e-12], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        for mode in [Presolve.Mode.full, .boundsOnly] {
            #expect(Self.endedByActivity(Presolve.run(broken, mode: mode, options: Self.beyondV01), row: "c1"), "\(mode)")
            #expect(Presolve.run(tight, mode: mode, options: Self.beyondV01).outcome == .reduced, "\(mode)")
            // Under the rules of v0.1 the test does not run: the problem is handed on.
            #expect(Presolve.run(broken, mode: mode, options: Self.onlyV01).outcome == .reduced, "\(mode)")
        }
        // The workspace ends its passes with the reason.
        var workspace = PresolveWorkspace(broken, tolerances: .default, mode: .full, options: Self.beyondV01)
        guard case .infeasible(let reason)? = workspace.runPasses(stop: { false }) else {
            Issue.record("the passes did not end as infeasible")
            return
        }
        #expect(reason.contains("row c1 cannot hold"))
        #expect(workspace.statistics == Presolve.Statistics() && !workspace.usedRulesBeyondV01)

        // The other side: x + y ≤ −1 is below the least the row can be, 0; x + y ≤ −1e-12 is
        // below it by less than τ.
        let above = denseLP(rows: [[1, 1]], rl: [-inf], ru: [-1], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let barely = denseLP(rows: [[1, 1]], rl: [-inf], ru: [-1e-12], c: [1, 1], xl: [0, 0], xu: [1, 1])
        #expect(Self.endedByActivity(Presolve.run(above, options: Self.beyondV01), row: "c1"))
        #expect(Presolve.run(barely, options: Self.beyondV01).outcome == .reduced)

        // A side that is unknown proves nothing: with y unbounded above the row can hold.
        let open = denseLP(rows: [[1, 1]], rl: [3], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, inf])
        #expect(Presolve.run(open, options: Self.beyondV01).outcome == .reduced)

        // A run in which the test found nothing is the run of v0.1: nothing counted, no flag.
        let quiet = Presolve.run(tight, options: Self.beyondV01)
        #expect(quiet.statistics == Presolve.run(tight, options: Self.onlyV01).statistics)
        #expect(!quiet.usedRulesBeyondV01 && quiet.reduced == Presolve.run(tight, options: Self.onlyV01).reduced)
    }

    /// P1's two tolerances and what substitution moved into a row; the tolerance of the
    /// rules that remove (`removalTolerance`) is 1e-7 in every one of these rows.
    ///
    /// One column: z is fixed at 1e8, so `x + y + z ≥ 1e8 + b` becomes `x + y ≥ b`. The
    /// model's own bound carries the size: the row-magnitude tolerance and the verdict's are
    /// 1e-7 · (1e8 + b), about 10.
    ///
    /// A pair that cancels: z₁ = z₂ = 1 in `x + y + 1e8·z₁ − 1e8·z₂ ≥ b` leaves the bound at b
    /// and a shift of 2e8. The row-magnitude tolerance stays 1e-7 · b. The verdict's is
    /// 1e-7 · 2e8 = 20.
    ///
    /// The row reaches 2 at most: b = 7 is short by 5, b = 52 by 50.
    @Test func theActivityToleranceCountsWhatWasMovedIntoTheRow() {
        func single(_ b: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1, 1]], rl: [1e8 + b], ru: [inf], c: [1, 1, 1], xl: [0, 0, 1e8], xu: [1, 1, 1e8])
        }
        func pair(_ b: Double) -> CompiledLP {
            denseLP(
                rows: [[1, 1, 1e8, -1e8]], rl: [b], ru: [inf], c: [1, 1, 1, 1], xl: [0, 0, 1, 1], xu: [1, 1, 1, 1])
        }
        // No verdict where the shift is large against the shortfall, a verdict where it is
        // not: with the shift, short by 50; without any shift, short by 5.
        #expect(Presolve.run(single(7), options: Self.beyondV01).outcome == .reduced)
        #expect(Self.endedByActivity(Presolve.run(single(52), options: Self.beyondV01), row: "c1"))
        #expect(Presolve.run(pair(7), options: Self.beyondV01).outcome == .reduced)
        #expect(Self.endedByActivity(Presolve.run(pair(52), options: Self.beyondV01), row: "c1"))
        let unshifted = denseLP(rows: [[1, 1]], rl: [7], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        #expect(Self.endedByActivity(Presolve.run(unshifted, options: Self.beyondV01), row: "c1"))

        // One column: the model's bound is in both tolerances.
        var workspace = PresolveWorkspace(single(7), tolerances: .default, mode: .full, options: Self.beyondV01)
        #expect(workspace.fixedColumns() == nil)
        #expect(workspace.rl[0] == 7 && workspace.rowShift[0] == 1e8)
        #expect(Self.close(workspace.rowMagnitudeTolerance(row: 0), 1e-7 * (1e8 + 7)))
        #expect(Self.close(workspace.activityVerdictTolerance(row: 0, atMinimum: false), 1e-7 * (1e8 + 7)))
        #expect(workspace.removalTolerance(row: 0) == 1e-7)       // absolute: no bound, no shift

        // The pair: the shift is in the verdict's tolerance only. The row-magnitude tolerance
        // does not grow with it, so the cheap test trips and the verdict decides.
        workspace = PresolveWorkspace(pair(7), tolerances: .default, mode: .full, options: Self.beyondV01)
        #expect(workspace.fixedColumns() == nil)
        #expect(workspace.rl[0] == 7 && workspace.rowShift[0] == 2e8 && workspace.rowCount[0] == 2)
        #expect(Self.close(workspace.rowMagnitudeTolerance(row: 0) / 1e-7, 7))
        #expect(workspace.maxActivity(row: 0) < workspace.rl[0] - workspace.rowMagnitudeTolerance(row: 0))
        #expect(workspace.removalTolerance(row: 0) == 1e-7)       // the two active coefficients are 1
        #expect(Self.close(workspace.activityVerdictTolerance(row: 0, atMinimum: false), 1e-7 * 2e8))
        #expect(Self.close(workspace.activityVerdictTolerance(row: 0, atMinimum: true), 1e-7 * 2e8))
    }

    /// What P1's test leaves alone: every run under `.v01`, and with the gate open the rows
    /// with one active column or none, which have rules and tolerances of their own.
    @Test func theActivityTestLeavesV01AndShortRowsAlone() {
        // The model of the v0.1 ray test: x ≥ 5 (a singleton row), x + y ≤ 3, x, y ≥ 0.
        let ray = denseLP(rows: [[1, 0], [1, 1]], rl: [5, -inf], ru: [inf, 3], c: [0, 0], xl: [0, 0], xu: [inf, inf])
        let v01 = Presolve.run(ray, options: Self.onlyV01)
        #expect(v01.outcome == .reduced && v01.reduced.m == 1 && v01.reduced.xl == [5, 0])
        // With the gate open: the singleton row makes x ≥ 5 in the first pass, and in the
        // second the row x + y ≤ 3, which has two active columns, cannot be below 5.
        #expect(Self.endedByActivity(Presolve.run(ray, options: Self.beyondV01), row: "c2"))

        // One active column: x ≥ 5 as a row with x ≤ 3 is the singleton-row rule's, and the
        // bound check names the column, as under `.v01`.
        let singleton = denseLP(rows: [[1, 0], [1, 1]], rl: [5, -inf], ru: [inf, 10], c: [1, 1], xl: [0, 0], xu: [3, inf])
        let singletonReason = Self.infeasibleReason(Presolve.run(singleton, options: Self.beyondV01))
        #expect(singletonReason?.contains("x1") == true && singletonReason?.contains("lower bound") == true)
        #expect(singletonReason?.contains("cannot hold") == false)
        #expect(singletonReason == Self.infeasibleReason(Presolve.run(singleton, options: Self.onlyV01)))

        // No active column: x = y = 1 in x + y = 5 is the empty-row check's.
        let emptied = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, 1], xl: [1, 1], xu: [1, 1])
        let emptiedReason = Self.infeasibleReason(Presolve.run(emptied, options: Self.beyondV01))
        #expect(emptiedReason?.contains("no variables left") == true)
        #expect(emptiedReason?.contains("cannot hold") == false)
        #expect(emptiedReason == Self.infeasibleReason(Presolve.run(emptied, options: Self.onlyV01)))
    }

    // MARK: The verdict's tolerance and its reason (group review)

    /// The working bounds carry rounding, and a large coefficient brings it into a row with
    /// small bounds. That is not infeasibility.
    @Test func roundingCarriedByALargeCoefficientIsNotAVerdict() {
        // x ≥ 0, y in [0, 1]; 10x ≥ 1; 1e11·x − 1e10·y ≤ 0. Feasible at x = 0.1, y = 1. The
        // singleton row makes x ≥ fl(1/10), and the second row's minimum is then
        // 1e11·fl(0.1) − 1e10 = 5.6e-7 instead of 0.
        let carried = denseLP(
            rows: [[10, 0], [1e11, -1e10]], rl: [1, -inf], ru: [inf, 0], c: [0, 0], xl: [0, 0], xu: [inf, 1])
        // x in [1, 1 − 5e-8], crossed by noise; z = 1; y, w in [−1, 0];
        // 1e3·x − 1e3·z + y + w ≥ 0. Feasible within the tolerance at x = 1, y = w = 0. Where
        // columns are removed the collapse of x moves 2000 into the row; where they stay it
        // leaves a maximum of −2.5e-5.
        let crossed = denseLP(
            rows: [[1e3, -1e3, 1, 1]], rl: [0], ru: [inf], c: [0, 0, 0, 0], xl: [1, 1, -1, -1],
            xu: [1 - 5e-8, 1, 0, 0])
        for mode in [Presolve.Mode.full, .boundsOnly] {
            #expect(Presolve.run(carried, mode: mode, options: Self.beyondV01).outcome == .reduced, "\(mode)")
            #expect(Presolve.run(crossed, mode: mode, options: Self.beyondV01).outcome == .reduced, "\(mode)")
        }
        #expect(
            Presolve.run(crossed, mode: .full, options: Self.beyondV01).outcome
                == Presolve.run(crossed, mode: .boundsOnly, options: Self.beyondV01).outcome)

        // P1's two tolerances on the second row of `carried` once x ≥ fl(1/10): the
        // row-magnitude one stays 1e-7 · 1; the verdict's counts what was summed, on the
        // minimum side 1e11·0.1 + 1e10·1 = 2e10 and on the maximum side 1e10·0 alone, x's
        // infinite upper bound being counted, not summed.
        var workspace = PresolveWorkspace(carried, tolerances: .default, mode: .boundsOnly, options: Self.beyondV01)
        #expect(workspace.runPasses(stop: { false }) == nil)
        #expect(workspace.xl[0] == 1.0 / 10 && workspace.minActivity(row: 1) > 1e-7)
        #expect(workspace.rowMagnitudeTolerance(row: 1) == 1e-7)
        #expect(Self.close(workspace.activityVerdictTolerance(row: 1, atMinimum: true), 1e-7 * 2e10))
        #expect(workspace.activityVerdictTolerance(row: 1, atMinimum: false) == 1e-7)

        // Large coefficients do not hide a row that cannot hold: 1e6·x + 1e6·y reaches 2e6
        // over [0, 1]², short of 3e6 by far more than 1e-7 · 3e6; and it is at least 0, above
        // −1e6.
        let short = denseLP(rows: [[1e6, 1e6]], rl: [3e6], ru: [inf], c: [1, 1], xl: [0, 0], xu: [1, 1])
        let over = denseLP(rows: [[1e6, 1e6]], rl: [-inf], ru: [-1e6], c: [1, 1], xl: [0, 0], xu: [1, 1])
        for mode in [Presolve.Mode.full, .boundsOnly] {
            #expect(Self.endedByActivity(Presolve.run(short, mode: mode, options: Self.beyondV01), row: "c1"), "\(mode)")
            #expect(Self.endedByActivity(Presolve.run(over, mode: mode, options: Self.beyondV01), row: "c1"), "\(mode)")
        }
    }

    /// The reason speaks of the model, not of the workspace: x + y + z ≤ 10 with z fixed at 8
    /// and x, y ≥ 1.5 is at least 11. Where z is substituted the workspace holds
    /// x + y ≤ 2 with a minimum of 3; the reason is the same in both modes.
    @Test func theReasonIsInTheModelsTerms() {
        let lp = denseLP(
            rows: [[1, 1, 1]], rl: [-inf], ru: [10], c: [1, 1, 1], xl: [1.5, 1.5, 8], xu: [5, 5, 8])
        for mode in [Presolve.Mode.full, .boundsOnly] {
            let pre = Presolve.run(lp, mode: mode, options: Self.beyondV01)
            let reason = Self.infeasibleReason(pre) ?? "not infeasible"
            #expect(Self.endedByActivity(pre, row: "c1"), "\(mode)")
            #expect(reason.contains("at least 11.0") && reason.contains("upper bound 10.0"), "\(mode): \(reason)")
        }
        // The other side: x + y + z ≥ 20 with x, y ≤ 5 is at most 18.
        let below = denseLP(
            rows: [[1, 1, 1]], rl: [20], ru: [inf], c: [1, 1, 1], xl: [1.5, 1.5, 8], xu: [5, 5, 8])
        for mode in [Presolve.Mode.full, .boundsOnly] {
            let reason = Self.infeasibleReason(Presolve.run(below, mode: mode, options: Self.beyondV01)) ?? "not infeasible"
            #expect(reason.contains("cannot hold") && reason.contains("at most 18.0"), "\(mode): \(reason)")
            #expect(reason.contains("lower bound 20.0"), "\(mode): \(reason)")
        }
    }

    // MARK: PRE-05.5

    /// The whole group on 50 random problems of every shape, in both modes, under the rules
    /// of v0.1 and with the gate of P1's test open: however the passes end, the activity of
    /// every active row is the one of the working bounds of its active columns. And the
    /// activity test changes nothing but the end of a run: where it did not end one, the
    /// workspace is the one the rules of v0.1 leave.
    @Test func activitiesStayCurrentThroughThePasses() {
        var tightened = 0
        var removedColumns = 0
        var endedByActivity = 0
        for seed in 0..<50 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            for mode in [Presolve.Mode.full, .boundsOnly] {
                var plain = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: Self.onlyV01)
                var gated = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: Self.beyondV01)
                let plainHalt = plain.runPasses(stop: { false })
                let gatedHalt = gated.runPasses(stop: { false })
                for (name, workspace) in [("v01", plain), ("beyond v01", gated)] {
                    #expect(Self.activityIsCurrent(workspace), "seed \(seed) \(mode) \(name)")
                    // The counts are exactly those of a build over the active columns.
                    let rebuilt = RowActivity(
                        lp: lp, lower: (0..<lp.n).map { workspace.columnActive[$0] ? workspace.xl[$0] : 0 },
                        upper: (0..<lp.n).map { workspace.columnActive[$0] ? workspace.xu[$0] : 0 })
                    #expect(workspace.activity.minInfinite == rebuilt.minInfinite, "seed \(seed) \(mode) \(name)")
                    #expect(workspace.activity.maxInfinite == rebuilt.maxInfinite, "seed \(seed) \(mode) \(name)")
                }
                if plain.statistics.boundsTightened > 0 { tightened += 1 }
                if plain.statistics.columnsRemoved > 0 { removedColumns += 1 }

                // What the activity test may change: the end of a run, and only to infeasible.
                var gatedReason: String?
                if case .infeasible(let reason)? = gatedHalt { gatedReason = reason }
                var plainReason: String?
                if case .infeasible(let reason)? = plainHalt { plainReason = reason }
                if let gatedReason, gatedReason.contains("cannot hold") {
                    endedByActivity += 1
                    // The claim holds by recomputation: some active row with two active
                    // columns or more cannot reach its bounds over the working bounds.
                    let violated = (0..<lp.m).contains { i in
                        guard gated.rowActive[i], gated.rowCount[i] >= 2 else { return false }
                        let expected = Self.direct(gated, row: i)
                        return expected.min > gated.ru[i] || expected.max < gated.rl[i]
                    }
                    #expect(violated, "seed \(seed) \(mode): \(gatedReason)")
                } else {
                    #expect(gatedReason == plainReason, "seed \(seed) \(mode)")
                    #expect(gated.xl == plain.xl && gated.xu == plain.xu, "seed \(seed) \(mode)")
                    #expect(gated.rl == plain.rl && gated.ru == plain.ru, "seed \(seed) \(mode)")
                    #expect(gated.columnActive == plain.columnActive && gated.rowActive == plain.rowActive, "seed \(seed) \(mode)")
                    #expect(gated.statistics == plain.statistics && !gated.usedRulesBeyondV01, "seed \(seed) \(mode)")
                    // `Presolve.Step` is not `Equatable`: the steps are compared as text, which
                    // spells every payload (a double by its shortest exact form).
                    #expect(
                        gated.steps.map { String(describing: $0) } == plain.steps.map { String(describing: $0) },
                        "seed \(seed) \(mode)")
                    #expect(gated.c == plain.c && gated.c0 == plain.c0, "seed \(seed) \(mode)")
                    #expect(gated.removedValue == plain.removedValue && gated.rowShift == plain.rowShift, "seed \(seed) \(mode)")
                    #expect(gated.rowCount == plain.rowCount && gated.columnCount == plain.columnCount, "seed \(seed) \(mode)")
                    #expect(
                        gated.unboundedColumn == plain.unboundedColumn
                            && gated.unboundedDirection == plain.unboundedDirection, "seed \(seed) \(mode)")
                }
            }
        }
        // The sample moves bounds and removes columns, so the activity had something to
        // follow, and the path of P1's test ends runs as well as letting them through.
        #expect(tightened >= 10 && removedColumns >= 10)
        #expect(endedByActivity >= 10 && endedByActivity <= 90)
    }

    // The two claims of `activitiesStayCurrentThroughThePasses()` again, each with what it
    // needs since `.doubletonEquations` has a rule behind it in mode `.full` (MPR-04.4). That
    // test is left as it is and is red: it opens the gate of P1's test with that member, so
    // the two runs it compares are of different rules; and its reference (`RowActivity` built
    // from `lp`, `direct(_:row:)`) reads the columns as the model gives them, which a
    // substitution has rewritten.

    /// However the passes end, in every mode and also where substitutions rewrote rows, the
    /// activity of every active row is the one of the working bounds over the *working*
    /// matrix, read by the rows and by the columns, and so are the counts.
    @Test func activitiesStayCurrentInTheWorkingMatrix() {
        var substituted = 0
        for seed in 0..<50 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            for mode in [Presolve.Mode.full, .boundsOnly, .reduceMILP] {
                for rules in [Presolve.Options.Rules.v01.union(.doubletonEquations), .milp] {
                    var workspace = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules))
                    _ = workspace.runPasses(stop: { false })
                    let misses = ReviewMPR04Step4ConfirmationTests.misses(workspace)
                    #expect(misses.isEmpty, "seed \(seed) \(mode): \(misses)")
                    if !workspace.columnOverlay.isEmpty { substituted += 1 }
                }
            }
        }
        #expect(substituted >= 5, "\(substituted) runs in which a substitution rewrote the matrix")
    }

    /// The activity test of P1 changes nothing but the end of a run: where it did not end
    /// one, the workspace is the one the rules of v0.1 leave. The gate is opened with a
    /// member that has no rule behind it (`.coefficientTightening`, a reserved bit;
    /// `.probing` does not open the gate, `activityTestRuns`).
    @Test func theActivityTestChangesNothingButTheEndOfARun() {
        let gate = Presolve.Options(rules: Presolve.Options.Rules.v01.union(.coefficientTightening))
        var endedByActivity = 0
        for seed in 0..<50 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            for mode in [Presolve.Mode.full, .boundsOnly] {
                var plain = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: Self.onlyV01)
                var gated = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: gate)
                let plainHalt = plain.runPasses(stop: { false })
                let gatedHalt = gated.runPasses(stop: { false })
                var gatedReason: String?
                if case .infeasible(let reason)? = gatedHalt { gatedReason = reason }
                var plainReason: String?
                if case .infeasible(let reason)? = plainHalt { plainReason = reason }
                if let gatedReason, gatedReason.contains("cannot hold") {
                    endedByActivity += 1
                    let violated = (0..<lp.m).contains { i in
                        guard gated.rowActive[i], gated.rowCount[i] >= 2 else { return false }
                        let expected = Self.direct(gated, row: i)
                        return expected.min > gated.ru[i] || expected.max < gated.rl[i]
                    }
                    #expect(violated, "seed \(seed) \(mode): \(gatedReason)")
                    continue
                }
                #expect(gatedReason == plainReason, "seed \(seed) \(mode)")
                #expect(gated.xl == plain.xl && gated.xu == plain.xu, "seed \(seed) \(mode)")
                #expect(gated.rl == plain.rl && gated.ru == plain.ru, "seed \(seed) \(mode)")
                #expect(
                    gated.columnActive == plain.columnActive && gated.rowActive == plain.rowActive, "seed \(seed) \(mode)")
                #expect(gated.statistics == plain.statistics && !gated.usedRulesBeyondV01, "seed \(seed) \(mode)")
                #expect(
                    gated.steps.map { String(describing: $0) } == plain.steps.map { String(describing: $0) },
                    "seed \(seed) \(mode)")
                #expect(gated.c == plain.c && gated.c0 == plain.c0, "seed \(seed) \(mode)")
                #expect(
                    gated.removedValue == plain.removedValue && gated.rowShift == plain.rowShift, "seed \(seed) \(mode)")
                #expect(
                    gated.rowCount == plain.rowCount && gated.columnCount == plain.columnCount, "seed \(seed) \(mode)")
                #expect(
                    gated.unboundedColumn == plain.unboundedColumn
                        && gated.unboundedDirection == plain.unboundedDirection, "seed \(seed) \(mode)")
            }
        }
        #expect(endedByActivity >= 10 && endedByActivity <= 90)
    }
}
