import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

// The penalty crash of specification v0.2 §5.15, group CRA-01: the sweeps. One test a row
// (CRA-01.1 to CRA-01.6), named as the row names it. What the tests may build on is what
// `verification/lean/PenaltyCrash.lean` proves; where a comment says "P5 (a)" it is that
// file's example.

/// Small random LPs with every kind of column (free, one bound, a box around zero, a box on
/// one side of zero, fixed, empty) and of row (≤, ≥, a range, an equality, no bound).
enum CrashLPs {
    static func random(seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = rng.integer(in: 3...12)
        let n = rng.integer(in: 4...16)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n where j != 1 {  // column 1 is empty
            for i in 0..<m where rng.chance(0.4) {
                entries.append((row: i, col: j, value: rng.uniform(in: -3...3)))
            }
        }
        var (xl, xu) = ([Double](), [Double]())
        for j in 0..<n {
            let (a, b) = (rng.uniform(in: 0.5...5), rng.uniform(in: 0.5...5))
            switch j % 8 {
            case 0: (xl, xu) = (xl + [-Double.infinity], xu + [Double.infinity])
            case 1: (xl, xu) = (xl + [-a], xu + [Double.infinity])
            case 2: (xl, xu) = (xl + [a], xu + [Double.infinity])
            case 3: (xl, xu) = (xl + [-Double.infinity], xu + [b])
            case 4: (xl, xu) = (xl + [-Double.infinity], xu + [-b])
            case 5: (xl, xu) = (xl + [-a], xu + [b])
            case 6: (xl, xu) = (xl + [a], xu + [a + b])
            default: (xl, xu) = (xl + [-a - b], xu + [-a])
            }
        }
        var (rl, ru) = ([Double](), [Double]())
        for i in 0..<m {
            let (a, b) = (rng.uniform(in: -4...4), rng.uniform(in: 0...3))
            switch i % 5 {
            case 0: (rl, ru) = (rl + [-Double.infinity], ru + [a])
            case 1: (rl, ru) = (rl + [a], ru + [Double.infinity])
            case 2: (rl, ru) = (rl + [a], ru + [a + b])
            case 3: (rl, ru) = (rl + [a], ru + [a])
            default: (rl, ru) = (rl + [-Double.infinity], ru + [Double.infinity])
            }
        }
        let c = (0..<n).map { _ in rng.chance(0.2) ? 0 : rng.uniform(in: -4...4) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// One column, one row holding it with coefficient 1.
    static func single(
        cost: Double, column: ClosedRange<Double>, row: ClosedRange<Double>,
        sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1)]), c: [cost],
            sense: sense, xl: [column.lowerBound], xu: [column.upperBound], rl: [row.lowerBound],
            ru: [row.upperBound])
    }
}

@Suite struct PenaltyCrashTests {
    static let infinity = Double.infinity

    // MARK: - CRA-01.1

    /// The start of §5.15 as the row words it: the bound nearer zero, 0 when free. The finite
    /// bound when the other is not; the lower bound on a tie.
    static func expectedStart(_ lower: Double, _ upper: Double) -> Double {
        switch (lower.isFinite, upper.isFinite) {
        case (false, false): return 0
        case (true, false): return lower
        case (false, true): return upper
        case (true, true): return abs(lower) <= abs(upper) ? lower : upper
        }
    }

    @Test func theStartPointIsInsideTheBox() {
        for seed in 0..<20 {
            let lp = CrashLPs.random(seed: UInt64(seed))
            let crash = PenaltyCrash(lp: lp)
            #expect(crash.x.count == lp.n, "seed \(seed)")
            guard crash.x.count == lp.n else { continue }
            let outside = (0..<lp.n).filter { !(lp.xl[$0] <= crash.x[$0] && crash.x[$0] <= lp.xu[$0]) }
            #expect(outside.isEmpty, "seed \(seed): columns outside their bounds: \(outside)")
            let notTheStart = (0..<lp.n).filter { crash.x[$0] != Self.expectedStart(lp.xl[$0], lp.xu[$0]) }
            #expect(notTheStart.isEmpty, "seed \(seed): not at the bound nearer zero: \(notTheStart)")
            #expect(crash.activity == lp.rowActivity(crash.x), "seed \(seed): activity")
            #expect(crash.lambda == [Double](repeating: 0, count: lp.m), "seed \(seed): lambda")
            #expect(crash.mu >= 1, "seed \(seed): mu \(crash.mu)")
            #expect(crash.mu == Swift.max(1, lp.c.map { abs($0) }.max() ?? 0), "seed \(seed): mu \(crash.mu)")
            #expect(crash.work == 0, "seed \(seed): work")
        }
    }

    /// The start column by column (the examples of P7, and the one-sided columns with 0
    /// outside).
    @Test func theStartIsTheBoundNearerZero() {
        let inf = Self.infinity
        let cases: [(lower: Double, upper: Double, start: Double)] = [
            (-2, 3, -2), (-3, 2, 2), (-2, 2, -2), (-5, inf, -5), (-inf, inf, 0), (-inf, 7, 7),
            (3, inf, 3), (-inf, -4, -4), (1, 6, 1), (-6, -1, -1), (0, 4, 0), (2.5, 2.5, 2.5),
        ]
        for (lower, upper, start) in cases {
            let crash = PenaltyCrash(lp: CrashLPs.single(cost: 1, column: lower...upper, row: -inf...inf))
            #expect(crash.x == [start], "[\(lower), \(upper)] starts at \(crash.x)")
            #expect(crash.activity == [start], "[\(lower), \(upper)]: activity \(crash.activity)")
        }
    }

    /// `CompiledLP.c` is the minimization form already (a maximization is stored negated,
    /// with its sense kept for reporting): the crash reads it as it is, whatever the sense.
    @Test func theCostsAreReadInMinimizationForm() {
        let minimize = PenaltyCrash(lp: CrashLPs.single(cost: -7, column: 0...4, row: 0...9))
        let maximize = PenaltyCrash(
            lp: CrashLPs.single(cost: -7, column: 0...4, row: 0...9, sense: .maximize))
        #expect(minimize.mu == 7)
        #expect(maximize.mu == 7)
        #expect(maximize.lp.c == [-7])
        // No cost at all: mu is 1.
        #expect(PenaltyCrash(lp: CrashLPs.single(cost: 0, column: 0...4, row: 0...9)).mu == 1)
        #expect(PenaltyCrash(lp: CrashLPs.single(cost: 0.25, column: 0...4, row: 0...9)).mu == 1)
    }

    // MARK: - CRA-01.2

    /// A crash whose one row, holding one column with coefficient 1, has the given activity.
    static func crash(activity: Double, row: ClosedRange<Double>) -> PenaltyCrash {
        PenaltyCrash(lp: CrashLPs.single(cost: 0, column: activity...activity, row: row))
    }

    @Test func theResidualIsTheSignedDistance() {
        let inf = Self.infinity
        // The row's example (`resid_example`): range [1, 3] at activities 0, 1, 3, 5.
        for (activity, residual) in [(0.0, -1.0), (1, 0), (3, 0), (5, 2), (2, 0)] {
            let crash = Self.crash(activity: activity, row: 1...3)
            #expect(crash.activity == [activity])
            #expect(crash.residual(0) == residual, "[1, 3] at \(activity): \(crash.residual(0))")
        }
        // An infinite end never gives a residual on its side.
        #expect(Self.crash(activity: -1e300, row: -inf...3).residual(0) == 0)
        #expect(Self.crash(activity: 5, row: -inf...3).residual(0) == 2)
        #expect(Self.crash(activity: 1e300, row: 1...inf).residual(0) == 0)
        #expect(Self.crash(activity: 0, row: 1...inf).residual(0) == -1)
        #expect(Self.crash(activity: -1e300, row: -inf...inf).residual(0) == 0)
        #expect(Self.crash(activity: 1e300, row: -inf...inf).residual(0) == 0)
        // An equality: the signed distance to its one value.
        #expect(Self.crash(activity: 1, row: 2...2).residual(0) == -1)
        #expect(Self.crash(activity: 2, row: 2...2).residual(0) == 0)
        #expect(Self.crash(activity: 4.5, row: 2...2).residual(0) == 2.5)

        // `value()` on a 2 × 2 LP by hand. A = [1 2; 3 −1], c = (2, −3), x = (1, 2) (the lower
        // bounds), so the activities are 5 and 1; rows: a₀ ≤ 3 (r₀ = 2) and a₁ ≥ 4 (r₁ = −3).
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 2,
                [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 2), (row: 1, col: 0, value: 3),
                 (row: 1, col: 1, value: -1)]),
            c: [2, -3], xl: [1, 2], xu: [5, 6], rl: [-inf, 4], ru: [3, inf])
        var crash = PenaltyCrash(lp: lp)
        #expect(crash.x == [1, 2])
        #expect(crash.activity == [5, 1])
        #expect(crash.residual(0) == 2)
        #expect(crash.residual(1) == -3)
        // At the start λ = 0 and μ = 3: h = (2 − 6) + (4 + 9) / 6.
        #expect(abs(crash.value() - (-4 + 13.0 / 6)) <= 1e-12, "value \(crash.value())")
        // With λ = (1/2, −3/2) and μ = 4: h = −4 + (1 + 4.5) + 13 / 8 = 3.125.
        crash.lambda = [0.5, -1.5]
        crash.mu = 4
        #expect(abs(crash.value() - 3.125) <= 1e-12, "value \(crash.value())")
        // A row inside its range adds nothing, whatever its multiplier.
        var inside = PenaltyCrash(lp: CrashLPs.single(cost: 1, column: 2...2, row: 1...3))
        inside.lambda = [5]
        #expect(inside.value() == 2, "value \(inside.value())")
    }

    /// "With compensated sums": cᵀx = 1e16 + 1 − 1e16 is 1, where a plain sum from the left
    /// gives 0; and the squares of the residuals 1e8, 1, −1e8 … sum to what they are.
    @Test func theValueIsSummedWithCompensation() {
        let lp = CompiledLP(
            a: SparseCSC(rows: 0, cols: 3), c: [1e16, 1, -1e16], xl: [1, 1, 1], xu: [1, 1, 1], rl: [],
            ru: [])
        let crash = PenaltyCrash(lp: lp)
        #expect(crash.x == [1, 1, 1])
        #expect(crash.value() == 1, "value \(crash.value())")
        // Three rows x₀ ≤ 0 with x₀ = 2²⁷, 1, 2²⁷ in their columns and μ = 1/2 (set): the sum
        // of the squares is 2⁵⁴ + 1 + 2⁵⁴ = 2⁵⁵ + 1, which a plain sum rounds to 2⁵⁵; minus the
        // cost term −2⁵⁵ the value is 1.
        let big = 134_217_728.0
        let rows = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 4,
                [(row: 0, col: 0, value: 1), (row: 1, col: 1, value: 1), (row: 2, col: 2, value: 1)]),
            c: [0, 0, 0, -1], xl: [big, 1, big, 2 * big * big], xu: [big, 1, big, 2 * big * big],
            rl: [-Self.infinity, -Self.infinity, -Self.infinity], ru: [0, 0, 0])
        var second = PenaltyCrash(lp: rows)
        second.mu = 0.5
        #expect(second.value() == 1, "value \(second.value())")
    }

    // MARK: - CRA-01.3

    /// g and H of the row's formula, computed apart from the type: from A·x as `rowActivity`
    /// gives it and the row bounds.
    static func gradientAndCurvature(_ crash: PenaltyCrash, column j: Int) -> (g: Double, h: Double) {
        let lp = crash.lp
        let activity = lp.rowActivity(crash.x)
        var (g, squares) = (lp.c[j], 0.0)
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
            let i = Int(lp.a.rowIndex[p])
            let r = activity[i] > lp.ru[i] ? activity[i] - lp.ru[i] : (activity[i] < lp.rl[i] ? activity[i] - lp.rl[i] : 0)
            if r == 0 { continue }
            g += lp.a.values[p] * (crash.lambda[i] + r / crash.mu)
            squares += lp.a.values[p] * lp.a.values[p]
        }
        return (g, squares / crash.mu)
    }

    @Test func theStepIsTheClippedNewtonStep() {
        let inf = Self.infinity
        // One violated row. A = [2 1; 3 −1], x = (1, 2): activities 4 and 1; row 0 is a₀ ≤ 3
        // (r₀ = 1), row 1 is 0 ≤ a₁ ≤ 5 (inside: its multiplier 7 must not count). With
        // λ₀ = 1/4 and μ = 2: column 0 has g = 3/2 + 2·(1/4 + 1/2) = 3, H = 4/2 = 2, step −3/2.
        func twoByTwo(lowerOfFirst: Double) -> PenaltyCrash {
            var crash = PenaltyCrash(
                lp: CompiledLP(
                    a: SparseCSC.fromTriplets(
                        rows: 2, cols: 2,
                        [(row: 0, col: 0, value: 2), (row: 0, col: 1, value: 1),
                         (row: 1, col: 0, value: 3), (row: 1, col: 1, value: -1)]),
                    c: [1.5, -0.5], xl: [lowerOfFirst, 2], xu: [1, inf], rl: [-inf, 0], ru: [3, 5]))
            // The column starts at 1/4 when that is its lower bound: put it at 1 for all.
            crash.x = [1, 2]
            crash.activity = crash.lp.rowActivity(crash.x)
            crash.lambda = [0.25, 7]
            crash.mu = 2
            return crash
        }
        let free = twoByTwo(lowerOfFirst: -inf)
        #expect(free.x == [1, 2])
        #expect(free.residual(0) == 1)
        #expect(free.residual(1) == 0)
        #expect(abs(free.proposedStep(0) - (-1.5)) <= 1e-12, "step \(free.proposedStep(0))")
        // A step past a bound stops at it: the same column with the lower bound 1/4.
        #expect(twoByTwo(lowerOfFirst: 0.25).proposedStep(0) == -0.75)
        // Column 1: g = −1/2 + (1/4 + 1/2) = 1/4, H = 1/2, step −1/2, and the column is on its
        // lower bound already: 0.
        #expect(free.proposedStep(1) == 0)
        // Upwards: one column in the row a ≥ 5, at 0: g = −5, H = 1 (c = 0, μ = 1), step 5.
        #expect(PenaltyCrash(lp: CrashLPs.single(cost: 0, column: 0...10, row: 5...inf)).proposedStep(0) == 5)
        #expect(PenaltyCrash(lp: CrashLPs.single(cost: 0, column: 0...2, row: 5...inf)).proposedStep(0) == 2)
        #expect(PenaltyCrash(lp: CrashLPs.single(cost: 0, column: 0...inf, row: 5...inf)).proposedStep(0) == 5)

        // H = 0 (no violated row in the column): to the finite bound the sign of the cost
        // prefers, else 0.
        func flat(cost: Double, _ column: ClosedRange<Double>) -> Double {
            PenaltyCrash(lp: CrashLPs.single(cost: cost, column: column, row: -inf...inf)).proposedStep(0)
        }
        #expect(flat(cost: 1, -3...2) == -5)  // from 2 down to the lower bound
        #expect(flat(cost: -1, -2...3) == 5)  // from −2 up to the upper bound
        #expect(flat(cost: 1, -2...3) == 0)  // there already
        #expect(flat(cost: -1, -3...2) == 0)
        #expect(flat(cost: 0, -3...2) == 0)  // no cost: stays
        #expect(flat(cost: 1, -inf...2) == 0)  // the preferred bound is not finite: stays
        #expect(flat(cost: -1, -2...inf) == 0)
        #expect(flat(cost: 1, -inf...inf) == 0)  // a free column with H = 0 stays
        #expect(flat(cost: -1, -inf...inf) == 0)
        #expect(flat(cost: 0, -inf...inf) == 0)
        // An empty column goes by its cost too.
        let empty = PenaltyCrash(
            lp: CompiledLP(a: SparseCSC(rows: 1, cols: 1), c: [1], xl: [-3], xu: [2], rl: [0], ru: [0]))
        #expect(empty.proposedStep(0) == -5)

        // On random LPs, with multipliers that are not zero: the step is the Newton step of g
        // and H computed apart, moved to the box when it leaves it.
        for seed in 0..<20 {
            let lp = CrashLPs.random(seed: UInt64(seed))
            var rng = SeededGenerator(seed: UInt64(1_000 + seed))
            var crash = PenaltyCrash(lp: lp)
            crash.lambda = (0..<lp.m).map { _ in rng.uniform(in: -2...2) }
            crash.mu = rng.uniform(in: 0.1...3)
            for j in 0..<lp.n {
                let (g, h) = Self.gradientAndCurvature(crash, column: j)
                let (room, down) = (lp.xu[j] - crash.x[j], lp.xl[j] - crash.x[j])
                var expected = 0.0
                if h > 0 {
                    expected = Swift.min(Swift.max(-g / h, down), room)
                } else if lp.c[j] > 0, down.isFinite {
                    expected = down
                } else if lp.c[j] < 0, room.isFinite {
                    expected = room
                }
                let step = crash.proposedStep(j)
                #expect(abs(step - expected) <= 1e-12 * (1 + abs(expected)), "seed \(seed) column \(j): \(step), expected \(expected)")
                #expect(down <= step && step <= room, "seed \(seed) column \(j): \(step) leaves the box")
            }
        }
    }

    // MARK: - CRA-01.4

    /// What one `moveColumn` did, read from `work`: the passes over the column that changed
    /// `activity` (1 kept, 3 undone and the half kept, 4 undone twice), or `nil` for a count
    /// that is none of them. An empty column reads as 1.
    static func passes(_ crash: PenaltyCrash, column j: Int, workBefore: Int) -> Int? {
        let entries = crash.lp.a.count(inColumn: j)
        let grown = crash.work - workBefore
        if entries == 0 { return grown == 0 ? 1 : nil }
        return [1, 3, 4].first { $0 * entries == grown }
    }

    @Test func aMoveNeverRaisesH() {
        var (moves, kept, halved, dropped) = (0, 0, 0, 0)
        for seed in 0..<20 {
            let lp = CrashLPs.random(seed: UInt64(seed))
            var rng = SeededGenerator(seed: UInt64(2_000 + seed))
            var crash = PenaltyCrash(lp: lp)
            var (rises, apart, unknown, outside, changedByADrop, activityOff) = (0, 0, 0, 0, 0, 0)
            for move in 0..<100 {
                if move == 34 || move == 67 {
                    // New multipliers and a smaller μ, as a round's end has them: the moves
                    // after it run with multipliers that are not zero (where h is not convex
                    // along a column, `phi_not_convex`).
                    for i in 0..<lp.m { crash.lambda[i] += crash.residual(i) / crash.mu }
                    crash.mu /= 10
                    crash.resetRunningValue()
                }
                let j = rng.integer(in: 0...(lp.n - 1))
                let (before, workBefore, xBefore, activityBefore) = (crash.value(), crash.work, crash.x, crash.activity)
                crash.moveColumn(j)
                let after = crash.value()
                moves += 1
                // The row's bound. One kept move may raise h by 1e-12·(1 + |h|) (the allowance);
                // the two values are each summed with compensation; 1e-9 leaves room for both.
                if !(after - before <= 1e-9 * (1 + abs(before))) { rises += 1 }
                // The running value, which gives the allowance, against `value()`.
                if !(abs(crash.runningValue - after) <= 1e-9 * (1 + abs(after))) { apart += 1 }
                if !(lp.xl[j] <= crash.x[j] && crash.x[j] <= lp.xu[j]) { outside += 1 }
                switch Self.passes(crash, column: j, workBefore: workBefore) {
                case 1: kept += 1
                case 3: halved += 1
                case 4:
                    dropped += 1
                    if crash.x != xBefore || crash.activity != activityBefore { changedByADrop += 1 }
                default: unknown += 1
                }
                let exact = lp.rowActivity(crash.x)
                if !(0..<lp.m).allSatisfy({ abs(crash.activity[$0] - exact[$0]) <= 1e-9 * (1 + abs(exact[$0])) }) {
                    activityOff += 1
                }
            }
            #expect(rises == 0, "seed \(seed): \(rises) moves raised value() by more than 1e-9 relative")
            #expect(apart == 0, "seed \(seed): the running value left value() after \(apart) moves")
            #expect(unknown == 0, "seed \(seed): \(unknown) moves with a work count that is not 1, 3 or 4 passes")
            #expect(outside == 0, "seed \(seed): \(outside) moves left the box")
            #expect(changedByADrop == 0, "seed \(seed): \(changedByADrop) dropped moves changed x or activity")
            #expect(activityOff == 0, "seed \(seed): activity is not rowActivity(x) after \(activityOff) moves")
        }
        print("aMoveNeverRaisesH: \(moves) moves: \(kept) kept (or of step 0), \(halved) kept at half, \(dropped) dropped")
        #expect(moves == 2_000)
        #expect(kept > 0)
    }

    /// One column in one row with coefficient 1, the cost −1 and the row x ≤ 1, λ = 0, μ = 1:
    /// h(x) = −x + max(0, x − 1)² / 2. No row is violated at 0, so H = 0 and the step is to the
    /// upper bound.
    @Test func aMoveThatRaisesHIsUndoneAndTriedAtHalf() {
        let inf = Self.infinity
        // P5 (a) and (b), `example_a_raises`, `example_b_half_raises`: to 10, h goes from 0 to
        // 30.5: undone; at half, to 5, h = 3: undone. The column stays at 0, where it was,
        // although x = 1 would give −1 (`example_b_rule_stays`: the rule's own limit).
        var dropped = PenaltyCrash(lp: CrashLPs.single(cost: -1, column: 0...10, row: -inf...1))
        #expect(dropped.proposedStep(0) == 10)
        dropped.moveColumn(0)
        #expect(dropped.x == [0])
        #expect(dropped.activity == [0])
        #expect(dropped.value() == 0)
        #expect(dropped.runningValue == 0)
        #expect(dropped.work == 4)
        // Upper bound 4: to 4, h = −4 + 9/2 = 1/2: undone; at half, to 2, h = −2 + 1/2: kept.
        var halved = PenaltyCrash(lp: CrashLPs.single(cost: -1, column: 0...4, row: -inf...1))
        halved.moveColumn(0)
        #expect(halved.x == [2])
        #expect(halved.activity == [2])
        #expect(halved.value() == -1.5)
        #expect(halved.runningValue == -1.5)
        #expect(halved.work == 3)
        // Upper bound 3: to 3, h = −3 + 2 = −1: kept at once.
        var kept = PenaltyCrash(lp: CrashLPs.single(cost: -1, column: 0...3, row: -inf...1))
        kept.moveColumn(0)
        #expect(kept.x == [3])
        #expect(kept.activity == [3])
        #expect(kept.value() == -1)
        #expect(kept.runningValue == -1)
        #expect(kept.work == 1)
        // A column that does not move counts one pass over its entries.
        var still = PenaltyCrash(lp: CrashLPs.single(cost: 1, column: 0...3, row: -inf...1))
        still.moveColumn(0)
        #expect(still.x == [0])
        #expect(still.work == 1)
    }

    /// P5 (c): a Newton step with H > 0 that raises h. The model of the step sees only the
    /// rows violated at the start, each on the side it is on; the move is measured over every
    /// row of the column, whichever side it ends on.
    @Test func aNewtonStepThatRaisesHIsUndone() {
        let inf = Self.infinity
        // `example_c_crossing_raises`: row 0 ≤ x ≤ 1 at x = 2 with λ = 10, μ = 1, c = −8:
        // g = 3, H = 1, step −3 to x = −1, below the range: h goes from −11/2 to −3/2. At half,
        // x = 1/2, inside: h = −4. Both rise: the column stays.
        var crossing = PenaltyCrash(lp: CrashLPs.single(cost: -8, column: -inf...2, row: 0...1))
        crossing.lambda = [10]
        crossing.mu = 1
        crossing.resetRunningValue()
        #expect(crossing.x == [2])
        #expect(crossing.proposedStep(0) == -3)
        #expect(crossing.value() == -5.5)
        crossing.moveColumn(0)
        #expect(crossing.x == [2])
        #expect(crossing.activity == [2])
        #expect(crossing.value() == -5.5)
        #expect(crossing.work == 4)
        // `example_c_leaving_raises`: rows x ≥ 0 and 2x ≤ −2 at x = −1 (the second holds),
        // c = 0, λ = 0, μ = 1: g = −1, H = 1, step 1 to x = 0, where the second row is violated
        // by 2: h goes from 1/2 to 2. At half, x = −1/2: h = 1/8 + 1/2. Both rise.
        var leaving = PenaltyCrash(
            lp: CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(row: 0, col: 0, value: 1), (row: 1, col: 0, value: 2)]),
                c: [0], xl: [-1], xu: [inf], rl: [0, -inf], ru: [inf, -2]))
        #expect(leaving.x == [-1])
        #expect(leaving.proposedStep(0) == 1)
        #expect(leaving.value() == 0.5)
        leaving.moveColumn(0)
        #expect(leaving.x == [-1])
        #expect(leaving.activity == [-1, -2])
        #expect(leaving.value() == 0.5)
        #expect(leaving.work == 8)
        // The same column where the step is good: the second row out of the way (2x ≤ 9).
        var good = PenaltyCrash(
            lp: CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(row: 0, col: 0, value: 1), (row: 1, col: 0, value: 2)]),
                c: [0], xl: [-1], xu: [inf], rl: [0, -inf], ru: [inf, 9]))
        good.moveColumn(0)
        #expect(good.x == [0])
        #expect(good.activity == [0, 0])
        #expect(good.value() == 0)
        #expect(good.work == 2)
    }

    // MARK: - CRA-01.5

    @Test func aSweepVisitsEveryColumnOnce() async {
        for seed in 0..<20 {
            let lp = CrashLPs.random(seed: UInt64(seed))
            var crash = PenaltyCrash(lp: lp)
            var gate = WorkGate(deadline: .none)
            for sweep in 0..<6 {
                if sweep == 3 {
                    for i in 0..<lp.m { crash.lambda[i] += crash.residual(i) / crash.mu }
                    crash.mu /= 10
                    crash.resetRunningValue()
                }
                // Every column once, in index order: the same moves made one by one.
                var byHand = crash
                for j in 0..<lp.n { byHand.moveColumn(j) }
                let (before, workBefore, checksBefore) = (crash.value(), crash.work, gate.checks)
                var thrown: StopSignal?
                do { try await crash.sweep(gate: &gate) } catch { thrown = error }
                #expect(thrown == nil, "seed \(seed) sweep \(sweep)")
                // "Not higher": each of the at most n kept moves may raise h by the allowance,
                // 1e-12·(1 + |h|); with n ≤ 16 that is far below the 1e-9 asked here.
                let after = crash.value()
                #expect(after - before <= 1e-9 * (1 + abs(before)), "seed \(seed) sweep \(sweep): \(before) → \(after)")
                let grown = crash.work - workBefore
                #expect(grown >= lp.nnz && grown <= 4 * lp.nnz, "seed \(seed) sweep \(sweep): work grew by \(grown), nnz \(lp.nnz)")
                #expect(gate.checks == checksBefore + 1, "seed \(seed) sweep \(sweep): \(gate.checks - checksBefore) checks")
                #expect(crash.x == byHand.x, "seed \(seed) sweep \(sweep): x")
                #expect(crash.activity == byHand.activity, "seed \(seed) sweep \(sweep): activity")
                #expect(crash.work == byHand.work, "seed \(seed) sweep \(sweep): work")
            }
        }
    }

    /// A gate whose stop flag is set, or whose deadline has passed, throws before any move.
    @Test func aStoppedSweepMovesNothing() async {
        let lp = CrashLPs.random(seed: 3)
        let start = PenaltyCrash(lp: lp)
        // The start is not where a sweep leaves it: the check below can fail.
        var moved = start
        var open = WorkGate(deadline: .none)
        var early: StopSignal?
        do { try await moved.sweep(gate: &open) } catch { early = error }
        #expect(early == nil)
        #expect(moved.x != start.x)
        #expect(moved.work > 0)

        var flagged = start
        var gate = WorkGate(deadline: .none)
        let flag = StopFlag()
        flag.set()
        gate.stopFlag = flag
        var thrown: StopSignal?
        do { try await flagged.sweep(gate: &gate) } catch { thrown = error }
        #expect(thrown == .cancelled)
        #expect(flagged.x == start.x)
        #expect(flagged.activity == start.activity)
        #expect(flagged.work == 0)
        #expect(gate.checks == 1)

        var late = start
        var passed = WorkGate(deadline: Deadline(uptimeNanoseconds: 1))
        thrown = nil
        do { try await late.sweep(gate: &passed) } catch { thrown = error }
        #expect(thrown == .deadline)
        #expect(late.x == start.x)
        #expect(late.activity == start.activity)
        #expect(late.work == 0)
    }

    // MARK: - CRA-01.6

    @Test func theScheduleIsSixRoundsOfFiveSweeps() async {
        #expect(PenaltyCrash.rounds == 6)
        #expect(PenaltyCrash.sweepsPerRound == 5)
        for seed in 0..<20 {
            let lp = CrashLPs.random(seed: UInt64(seed))
            let start = PenaltyCrash(lp: lp)
            var crash = start
            var gate = WorkGate(deadline: .none)
            var point: [Double] = []
            var thrown: StopSignal?
            do { point = try await crash.run(gate: &gate) } catch { thrown = error }
            #expect(thrown == nil, "seed \(seed)")
            #expect(point == crash.x, "seed \(seed): the point returned is x")
            #expect(point.count == lp.n, "seed \(seed)")
            guard point.count == lp.n else { continue }
            // Six divisions by 10 in doubles are not exactly a product with 1e-6 (1/10 is not a
            // double): the final μ is compared within 1e-12 relative.
            let expectedMu = start.mu * 1e-6
            #expect(abs(crash.mu - expectedMu) <= 1e-12 * expectedMu, "seed \(seed): mu \(crash.mu), first \(start.mu)")
            #expect(crash.work <= 120 * lp.nnz, "seed \(seed): work \(crash.work), nnz \(lp.nnz)")
            #expect(crash.work >= 30 * lp.nnz, "seed \(seed): work \(crash.work), nnz \(lp.nnz)")
            #expect(gate.checks == 30, "seed \(seed): \(gate.checks) checks")
            let outside = (0..<lp.n).filter { !(lp.xl[$0] <= point[$0] && point[$0] <= lp.xu[$0]) }
            #expect(outside.isEmpty, "seed \(seed): columns outside their bounds: \(outside)")
            let exact = lp.rowActivity(point)
            let off = (0..<lp.m).filter { !(abs(crash.activity[$0] - exact[$0]) <= 1e-9 * (1 + abs(exact[$0]))) }
            #expect(off.isEmpty, "seed \(seed): activity is not rowActivity(x) in rows \(off)")

            // The schedule made by hand from the sweeps: 6 rounds of 5 sweeps, after each round
            // λ_i += r_i/μ with the residuals at the round's end and the round's μ, then μ /= 10.
            // Within a round value() does not rise from sweep to sweep: a sweep's at most n ≤ 16
            // kept moves may each raise h by the allowance 1e-12·(1 + |h|), far below the 1e-9
            // relative asked here. `run` must end on the same bits.
            var byHand = start
            var open = WorkGate(deadline: .none)
            var rises = 0
            for _ in 0..<6 {
                for _ in 0..<5 {
                    let before = byHand.value()
                    do { try await byHand.sweep(gate: &open) } catch { thrown = error }
                    if !(byHand.value() - before <= 1e-9 * (1 + abs(before))) { rises += 1 }
                }
                for i in 0..<lp.m { byHand.lambda[i] += byHand.residual(i) / byHand.mu }
                byHand.mu /= 10
                byHand.resetRunningValue()
            }
            #expect(thrown == nil, "seed \(seed)")
            #expect(rises == 0, "seed \(seed): value() rose over \(rises) sweeps within a round")
            #expect(point == byHand.x, "seed \(seed): x is not the schedule's")
            #expect(crash.lambda == byHand.lambda, "seed \(seed): lambda is not the schedule's")
            #expect(crash.mu == byHand.mu, "seed \(seed): mu is not the schedule's")
            #expect(crash.work == byHand.work, "seed \(seed): work is not the schedule's")
            #expect(crash.activity == byHand.activity, "seed \(seed): activity is not the schedule's")
            #expect(crash.runningValue == byHand.runningValue, "seed \(seed): the running value")
        }
    }

    /// The multiplier update by hand: one column in [0, 2] in the row x ≥ 5 (no point of the
    /// box satisfies it), c = 0, so μ = 1. The first sweep moves the column to 2, where it
    /// stays: r = −3 at every round's end, and λ goes 0, −3, −33, −333, … as μ goes 1, 1/10, ….
    @Test func theMultipliersGrowByTheResidualOverMu() async {
        var crash = PenaltyCrash(lp: CrashLPs.single(cost: 0, column: 0...2, row: 5...Self.infinity))
        var gate = WorkGate(deadline: .none)
        var point: [Double] = []
        do { point = try await crash.run(gate: &gate) } catch {}
        #expect(point == [2])
        #expect(crash.activity == [2])
        #expect(abs(crash.lambda[0] - (-333_333)) <= 1e-9 * 333_333, "lambda \(crash.lambda)")
        #expect(abs(crash.mu - 1e-6) <= 1e-18, "mu \(crash.mu)")
        // One entry, 30 sweeps, no move undone: 30·nnz.
        #expect(crash.work == 30)
        #expect(abs(crash.runningValue - crash.value()) <= 1e-9 * (1 + abs(crash.value())))
    }

    /// A stopped gate ends the run before any move; a problem without columns or rows runs.
    @Test func aStoppedRunMovesNothing() async {
        let start = PenaltyCrash(lp: CrashLPs.random(seed: 5))
        var crash = start
        var gate = WorkGate(deadline: .none)
        let flag = StopFlag()
        flag.set()
        gate.stopFlag = flag
        var thrown: StopSignal?
        do { _ = try await crash.run(gate: &gate) } catch { thrown = error }
        #expect(thrown == .cancelled)
        #expect(crash.x == start.x)
        #expect(crash.mu == start.mu)
        #expect(crash.work == 0)

        var empty = PenaltyCrash(
            lp: CompiledLP(a: SparseCSC(rows: 0, cols: 0), c: [], xl: [], xu: [], rl: [], ru: []))
        var open = WorkGate(deadline: .none)
        var point: [Double]? = nil
        do { point = try await empty.run(gate: &open) } catch {}
        #expect(point == [])
        #expect(open.checks == 30)
        #expect(empty.work == 0)
    }
}

// MARK: - CRA-01.7: determinism and quality

extension PenaltyCrashTests {
    /// The row's suite: 50 instances in release, 10 in debug.
    static var suiteCount: Int {
        #if DEBUG
            return 10
        #else
            return 50
        #endif
    }

    /// How many of the suite the row asks to be within the bound: 45 of 50, 9 of 10.
    static var requiredWithinBound: Int {
        #if DEBUG
            return 9
        #else
            return 45
        #endif
    }

    static var suite: [ConstructedInstance] {
        InstanceGenerator.constructedSuite(count: suiteCount, seed: 7)
    }

    /// The kind of an instance of the suite, as the generator's `k % 10` makes it.
    static func kind(_ k: Int) -> String {
        switch k % 10 {
        case 3: return "degenerate"
        case 5: return "free columns"
        case 7: return "range rows"
        case 9: return "maximize"
        default: return "plain"
        }
    }

    /// Runs the whole crash on a fresh value; returns the point and what the run leaves.
    static func runToEnd(_ lp: CompiledLP) async -> (x: [Double], work: Int, mu: Double)? {
        var crash = PenaltyCrash(lp: lp)
        var gate = WorkGate(deadline: .none)
        do {
            let x = try await crash.run(gate: &gate)
            return (x, crash.work, crash.mu)
        } catch { return nil }
    }

    /// The test's own measure: the largest distance of a row's activity from the row's range,
    /// and the largest finite row bound magnitude.
    static func violation(_ lp: CompiledLP, _ x: [Double]) -> (violation: Double, allowed: Double) {
        let activity = lp.rowActivity(x)
        var worst = 0.0
        var largest = 0.0
        for i in 0..<lp.m {
            if lp.rl[i].isFinite { largest = max(largest, abs(lp.rl[i])) }
            if lp.ru[i].isFinite { largest = max(largest, abs(lp.ru[i])) }
            if lp.rl[i].isFinite { worst = max(worst, lp.rl[i] - activity[i]) }
            if lp.ru[i].isFinite { worst = max(worst, activity[i] - lp.ru[i]) }
        }
        return (worst, 1e-2 * (1 + largest))
    }

    /// Two fresh runs end on the same bits (x, work, final mu); and a run beside seven others
    /// of the same instance, at once, gives the same bits as a run alone.
    @Test func theCrashIsDeterministic() async {
        let suite = Self.suite
        var alone = 0
        for (k, instance) in suite.enumerated() {
            let first = await Self.runToEnd(instance.lp)
            let second = await Self.runToEnd(instance.lp)
            guard let first, let second else {
                Issue.record("instance \(k): a run threw")
                continue
            }
            #expect(first.x.count == instance.lp.n, "instance \(k)")
            #expect(
                first.x.map(\.bitPattern) == second.x.map(\.bitPattern),
                "instance \(k) (seed \(instance.seed)): x differs bit for bit between two runs")
            #expect(first.work == second.work, "instance \(k): work \(first.work) vs \(second.work)")
            #expect(
                first.mu.bitPattern == second.mu.bitPattern, "instance \(k): final mu \(first.mu) vs \(second.mu)")
            if first.x.map(\.bitPattern) == second.x.map(\.bitPattern) { alone += 1 }
        }
        print("CRA-01.7 determinism: \(alone) of \(suite.count) instances give the same bits in two runs")
    }

    /// The second claim, said apart: the type does not depend on what runs beside it. Eight
    /// tasks run the same instance at once and each gives the bits of the run alone.
    @Test func theCrashDoesNotDependOnWhatRunsBesideIt() async {
        let suite = Self.suite
        var same = 0
        for (k, instance) in suite.enumerated() {
            let lp = instance.lp
            guard let single = await Self.runToEnd(lp) else {
                Issue.record("instance \(k): a run threw")
                continue
            }
            let many = await withTaskGroup(of: (x: [Double], work: Int, mu: Double)?.self) { group in
                for _ in 0..<8 { group.addTask { await Self.runToEnd(lp) } }
                var all: [(x: [Double], work: Int, mu: Double)?] = []
                for await one in group { all.append(one) }
                return all
            }
            #expect(many.count == 8, "instance \(k)")
            var ok = true
            for one in many {
                guard let one else {
                    Issue.record("instance \(k): a concurrent run threw")
                    ok = false
                    continue
                }
                let equal =
                    one.x.map(\.bitPattern) == single.x.map(\.bitPattern) && one.work == single.work
                    && one.mu.bitPattern == single.mu.bitPattern
                #expect(equal, "instance \(k) (seed \(instance.seed)): a run beside seven others differs from the run alone")
                if !equal { ok = false }
            }
            if ok { same += 1 }
        }
        print("CRA-01.7 concurrency: \(same) of \(suite.count) instances give the same bits under 1 and under 8 tasks")
    }

    /// On the suite, the largest row violation of the point is within 1e-2·(1 + the largest
    /// finite row bound magnitude) on the row's count (45 of 50, debug 9 of 10); every point is
    /// inside the column bounds exactly. One summary line is printed.
    @Test func theCrashApproachesFeasibility() async {
        let suite = Self.suite
        var within = 0
        var ratios: [(ratio: Double, k: Int)] = []
        var totalWork = 0
        var totalNonzeros = 0
        var failures: [String] = []
        for (k, instance) in suite.enumerated() {
            let lp = instance.lp
            guard let run = await Self.runToEnd(lp) else {
                Issue.record("instance \(k): the run threw")
                continue
            }
            #expect(run.x.count == lp.n, "instance \(k)")
            var inside = true
            for j in 0..<lp.n where !(run.x[j] >= lp.xl[j] && run.x[j] <= lp.xu[j]) { inside = false }
            #expect(inside, "instance \(k): the point is outside the column bounds")
            let (violation, allowed) = Self.violation(lp, run.x)
            let ratio = violation / allowed
            ratios.append((ratio, k))
            totalWork += run.work
            totalNonzeros += lp.a.nnz
            if violation <= allowed {
                within += 1
            } else {
                let (own, _) = Self.violation(lp, instance.primal)
                failures.append(
                    "  instance \(k) (seed \(instance.seed), \(Self.kind(k)), \(lp.m) rows x \(lp.n) columns, "
                        + "\(lp.a.nnz) nonzeros): violation \(violation), allowed \(allowed), ratio \(ratio); "
                        + "the constructed optimum's own violation \(own)")
            }
        }
        let sorted = ratios.map(\.ratio).sorted()
        let median = sorted.isEmpty ? Double.nan : sorted[sorted.count / 2]
        let worst = ratios.max { $0.ratio < $1.ratio }
        let schedule = totalNonzeros == 0 ? Double.nan : Double(totalWork) / Double(totalNonzeros)
        print(
            "CRA-01.7 feasibility: instances \(suite.count), within the bound \(within), "
                + "worst ratio \(worst?.ratio ?? .nan) at index \(worst?.k ?? -1) "
                + "(seed \(worst.map { String(suite[$0.k].seed) } ?? "-")), median ratio \(median), "
                + "work/nnz \(schedule) (total work \(totalWork), nonzeros \(totalNonzeros))")
        for line in failures { print(line) }
        #expect(
            within >= Self.requiredWithinBound,
            "only \(within) of \(suite.count) within the bound; the row asks \(Self.requiredWithinBound)")
        #expect(schedule >= 30 && schedule <= 120, "work/nnz \(schedule) is outside the row's 30 to 120")
    }
}
