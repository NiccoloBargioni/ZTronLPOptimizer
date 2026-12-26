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
}
