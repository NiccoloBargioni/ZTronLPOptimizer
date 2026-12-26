import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A random model of the suite with its matrix as dense rows, for the direct computations.
private struct RandomModel {
    let lp: CompiledLP
    let rows: [[Double]]
}

/// A model with every kind of column and row: boxed, lower-only, upper-only and free columns,
/// each kind both integer and continuous, with bounds that are not integers; ranged, upper-only,
/// lower-only and equality rows; integer and fractional coefficients of both signs.
private func randomModel(seed: UInt64) -> RandomModel {
    var rng = SeededGenerator(seed: seed)
    let m = rng.integer(in: 8...14)
    let n = rng.integer(in: 8...16)
    var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m {
        for j in 0..<n where rng.chance(0.4) || j == i % n {
            var value = rng.chance(0.5) ? Double(rng.integer(in: -9...9)) : rng.uniform(in: -5...5)
            if value == 0 { value = 1 }
            rows[i][j] = value
            entries.append((i, j, value))
        }
    }
    var xl = [Double](repeating: -.infinity, count: n)
    var xu = [Double](repeating: .infinity, count: n)
    var integerColumns: [Int32] = []
    for j in 0..<n {
        let lower = rng.uniform(in: -8...6)
        let width = rng.uniform(in: 1.5...9)
        switch j % 4 {
        case 0: (xl[j], xu[j]) = (lower, lower + width)
        case 1: xl[j] = lower
        case 2: xu[j] = lower
        default: break
        }
        if (j / 4) % 2 == 0 { integerColumns.append(Int32(j)) }
    }
    var rl = [Double](repeating: -.infinity, count: m)
    var ru = [Double](repeating: .infinity, count: m)
    for i in 0..<m {
        let side = rng.uniform(in: -12...12)
        switch i % 4 {
        case 0: (rl[i], ru[i]) = (side, side + rng.uniform(in: 0.5...6))
        case 1: ru[i] = side
        case 2: rl[i] = side
        default: (rl[i], ru[i]) = (side, side)
        }
    }
    let c = (0..<n).map { _ in rng.uniform(in: -4...4) }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: integerColumns)
    return RandomModel(lp: lp, rows: rows)
}

/// The bound nearer zero, 0 for a free column.
private func boundNearerZero(_ lower: Double, _ upper: Double) -> Double {
    if lower.isFinite && upper.isFinite { return abs(upper) < abs(lower) ? upper : lower }
    if lower.isFinite { return lower }
    if upper.isFinite { return upper }
    return 0
}

@Suite struct FeasibilityJumpTests {
    @Test func theStartPointIsInsideTheBounds() {
        for seed in 1...20 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(1_000 + seed))

            let byDefault = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            #expect(byDefault.values.count == lp.n, "model \(seed)")
            for j in 0..<min(lp.n, byDefault.values.count) {
                let value = byDefault.values[j]
                let nearer = boundNearerZero(lp.xl[j], lp.xu[j])
                #expect(lp.xl[j] <= value && value <= lp.xu[j], "model \(seed), column \(j): \(value)")
                if integer[j] {
                    #expect(value == value.rounded(), "model \(seed), integer column \(j): \(value)")
                    #expect(abs(value - nearer) < 1, "model \(seed), integer column \(j): \(value) for \(nearer)")
                } else {
                    #expect(value == nearer, "model \(seed), column \(j): \(value) for \(nearer)")
                }
            }

            // A start far outside and inside the bounds, not integral; two entries are not numbers.
            var start = (0..<lp.n).map { _ in rng.uniform(in: -20...20) }
            start[0] = .nan
            start[3] = .infinity
            let given = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: start)
            #expect(given.values.count == lp.n, "model \(seed), given start")
            for j in 0..<min(lp.n, given.values.count) {
                let value = given.values[j]
                let wanted = start[j].isFinite ? start[j] : boundNearerZero(lp.xl[j], lp.xu[j])
                let clamped = min(max(wanted, lp.xl[j]), lp.xu[j])
                #expect(lp.xl[j] <= value && value <= lp.xu[j], "model \(seed), given, column \(j): \(value)")
                if integer[j] {
                    #expect(value == value.rounded(), "model \(seed), given, integer column \(j): \(value)")
                    #expect(abs(value - clamped) < 1, "model \(seed), given, integer column \(j): \(value) for \(clamped)")
                } else {
                    #expect(value == clamped, "model \(seed), given, column \(j): \(value) for \(clamped)")
                }
            }

            // A start that is already a start point is kept as it is.
            let again = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: given.values)
            #expect(again.values == given.values, "model \(seed): a start inside the bounds moved")
        }
    }
}
