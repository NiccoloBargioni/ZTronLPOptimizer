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
}
