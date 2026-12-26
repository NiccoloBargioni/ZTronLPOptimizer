import Testing
import ZTronLPCore
import ZTronLPNumerics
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

/// Σ_j a_ij·x_j for every row, from the dense rows.
private func directActivities(_ model: RandomModel, at x: [Double]) -> [Double] {
    model.rows.map { row in
        var sum = 0.0
        for j in row.indices where row[j] != 0 { sum += row[j] * x[j] }
        return sum
    }
}

/// max(rl − activity, activity − ru, 0), as it is. The row is violated when this is above the
/// feasibility tolerance.
private func directViolation(_ lp: CompiledLP, row i: Int, activity: Double) -> Double {
    max(lp.rl[i] - activity, activity - lp.ru[i], 0)
}

/// A start point for the model: values around its bounds, inside and outside.
private func randomStart(_ lp: CompiledLP, using rng: inout SeededGenerator) -> [Double] {
    (0..<lp.n).map { _ in rng.uniform(in: -12...12) }
}

/// The violated rows as the engine lists them agree with `expected`, and the position array
/// says where each one is.
private func expectViolatedRows(_ engine: FeasibilityJump, are expected: Set<Int>, _ label: String) {
    #expect(Set(engine.violatedRows) == expected, "\(label): the violated rows")
    #expect(engine.violatedRows.count == expected.count, "\(label): a row is listed twice")
    #expect(engine.violatedPosition.count == engine.lp.m, "\(label): one position for each row")
    for (k, row) in engine.violatedRows.enumerated() where row < engine.violatedPosition.count {
        #expect(engine.violatedPosition[row] == k, "\(label): row \(row) is at \(k)")
    }
    for row in 0..<min(engine.lp.m, engine.violatedPosition.count) where !expected.contains(row) {
        #expect(engine.violatedPosition[row] == -1, "\(label): row \(row) has a position and is not violated")
    }
}

/// A value column `j` may take: inside its bounds, no further than 15 from zero where a bound
/// is missing, and an integer for an integer column.
private func randomValue(_ lp: CompiledLP, column j: Int, integer: Bool, using rng: inout SeededGenerator) -> Double {
    let lower = max(lp.xl[j], min(-15, lp.xu[j] - 10))
    let upper = min(lp.xu[j], max(15, lp.xl[j] + 10))
    let value = rng.uniform(in: lower...upper)
    return integer ? min(max(value.rounded(), lower.rounded(.up)), upper.rounded(.down)) : value
}

/// The function a jump value of column `j` minimizes, of the column's value alone:
/// objectiveWeight·c_j·v + Σ w_i·violation_i over the rows of the column, the other columns
/// where the engine has them, computed from the dense rows.
private func columnFunction(_ model: RandomModel, _ engine: FeasibilityJump, column j: Int) -> (Double) -> Double {
    var others = engine.values
    others[j] = 0
    let rest = directActivities(model, at: others)
    let rows = (0..<model.lp.m).filter { model.rows[$0][j] != 0 }
    let lp = model.lp
    let weights = engine.weights
    let cost = engine.objectiveWeight * lp.c[j]
    return { v in
        var total = cost * v
        for i in rows { total += weights[i] * directViolation(lp, row: i, activity: rest[i] + model.rows[i][j] * v) }
        return total
    }
}

/// The finite ends of the intervals on which the rows of column `j` hold, from the dense rows.
private func directEnds(_ model: RandomModel, _ engine: FeasibilityJump, column j: Int) -> [Double] {
    let activities = directActivities(model, at: engine.values)
    var ends: [Double] = []
    for i in 0..<model.lp.m where model.rows[i][j] != 0 {
        let entry = model.rows[i][j]
        let rest = activities[i] - entry * engine.values[j]
        for side in [model.lp.rl[i], model.lp.ru[i]] where side.isFinite { ends.append((side - rest) / entry) }
    }
    return ends
}

/// A model whose five columns are all integer, each with at least 1 and at most 50 values
/// between bounds that are not integers; rows of every kind, integer and fractional entries.
private func randomIntegerModel(seed: UInt64) -> RandomModel {
    var rng = SeededGenerator(seed: seed)
    let m = rng.integer(in: 4...9)
    let n = 5
    var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m {
        for j in 0..<n where rng.chance(0.6) || j == i % n {
            var value = rng.chance(0.5) ? Double(rng.integer(in: -9...9)) : rng.uniform(in: -5...5)
            if value == 0 { value = 1 }
            rows[i][j] = value
            entries.append((i, j, value))
        }
    }
    let xl = (0..<n).map { _ in rng.uniform(in: -20...5) }
    let xu = xl.map { $0 + rng.uniform(in: 1...48.99) }
    var rl = [Double](repeating: -.infinity, count: m)
    var ru = [Double](repeating: .infinity, count: m)
    for i in 0..<m {
        let side = rng.uniform(in: -60...60)
        switch i % 4 {
        case 0: (rl[i], ru[i]) = (side, side + rng.uniform(in: 0.5...30))
        case 1: ru[i] = side
        case 2: rl[i] = side
        default: (rl[i], ru[i]) = (side, side)
        }
    }
    let c = (0..<n).map { _ in rng.uniform(in: -4...4) }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
        integerColumns: (0..<n).map { Int32($0) })
    return RandomModel(lp: lp, rows: rows)
}

/// The list of good columns holds exactly the columns whose stored score is positive, each
/// once, and the position array says where each one is.
private func expectGood(_ engine: FeasibilityJump, _ label: String) {
    let positive = Set((0..<engine.score.count).filter { engine.score[$0] > 0 })
    #expect(Set(engine.good) == positive, "\(label): the good columns are \(engine.good.sorted()), the positive scores \(positive.sorted())")
    #expect(engine.good.count == positive.count, "\(label): a column is listed twice")
    #expect(engine.goodPosition.count == engine.lp.n, "\(label): one position for each column")
    for (k, column) in engine.good.enumerated() where column < engine.goodPosition.count {
        #expect(engine.goodPosition[column] == k, "\(label): column \(column) is at \(k)")
    }
    for column in 0..<min(engine.lp.n, engine.goodPosition.count) where !positive.contains(column) {
        #expect(engine.goodPosition[column] == -1, "\(label): column \(column) has a position and no positive score")
    }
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

    @Test func activitiesAndViolatedRowsMatchDirectComputation() {
        let tolerance = Tolerances.default.primalFeasibility
        var violatedSeen = 0
        var satisfiedSeen = 0
        for seed in 1...20 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            var rng = SeededGenerator(seed: UInt64(2_000 + seed))
            let starts: [[Double]?] = [nil, randomStart(lp, using: &rng)]
            for (index, start) in starts.enumerated() {
                let label = "model \(seed), start \(index)"
                let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: start)
                let direct = directActivities(model, at: engine.values)
                #expect(engine.activity.count == lp.m, "\(label)")
                #expect(engine.weights == [Double](repeating: 1, count: lp.m), "\(label): the weights")
                var expected = Set<Int>()
                for i in 0..<min(lp.m, engine.activity.count) {
                    #expect(abs(engine.activity[i] - direct[i]) <= 1e-12, "\(label), row \(i): \(engine.activity[i]) for \(direct[i])")
                    let violation = directViolation(lp, row: i, activity: direct[i])
                    #expect(abs(engine.violation(row: i) - violation) <= 1e-12, "\(label), row \(i): violation \(engine.violation(row: i)) for \(violation)")
                    if violation > tolerance { expected.insert(i) }
                }
                expectViolatedRows(engine, are: expected, label)
                violatedSeen += expected.count
                satisfiedSeen += lp.m - expected.count
            }
        }
        #expect(violatedSeen >= 40 && satisfiedSeen >= 40, "the models have \(violatedSeen) violated and \(satisfiedSeen) satisfied rows")

        // x ≤ 1 and x ≥ 1 on a continuous x: a row within the feasibility tolerance keeps its
        // violation as it is and is not among the violated rows.
        let lp = denseMIP(c: [0], rows: [[1], [1]], rl: [-.infinity, 1], ru: [1, .infinity], xl: [0], xu: [2], integer: [])
        let inside = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [1 + tolerance / 2])
        #expect(inside.violation(row: 0) == (1 + tolerance / 2) - 1 && inside.violation(row: 1) == 0)
        #expect(inside.violation(row: 0) > 0 && inside.violation(row: 0) <= tolerance)
        #expect(inside.violatedRows.isEmpty && inside.violatedPosition == [-1, -1])
        let above = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [1 + 2 * tolerance])
        #expect(above.violation(row: 0) == (1 + 2 * tolerance) - 1 && above.violation(row: 1) == 0)
        #expect(above.violatedRows == [0])
        let below = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [0.25])
        #expect(below.violation(row: 0) == 0 && below.violation(row: 1) == 0.75)
        #expect(below.violatedRows == [1])
    }

    @Test func movesKeepActivitiesCurrent() {
        let tolerance = Tolerances.default.primalFeasibility
        for seed in 1...20 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(3_000 + seed))
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            #expect(engine.work == lp.nnz, "model \(seed): the work of the start")
            var work = lp.nnz
            var entered = 0
            var left = 0
            for move in 1...1_000 {
                let j = rng.integer(in: 0...(lp.n - 1))
                let value = randomValue(lp, column: j, integer: integer[j], using: &rng)
                let before = Set(engine.violatedRows)
                engine.move(column: j, to: value)
                work += lp.a.count(inColumn: j)
                let after = Set(engine.violatedRows)
                entered += after.subtracting(before).count
                left += before.subtracting(after).count
                if engine.values[j] != value {
                    Issue.record("model \(seed), move \(move): column \(j) is \(engine.values[j]) after a move to \(value)")
                }
                guard move % 50 == 0 else { continue }
                let label = "model \(seed) after \(move) moves"
                let direct = directActivities(model, at: engine.values)
                var expected = Set<Int>()
                for i in 0..<lp.m {
                    #expect(abs(engine.activity[i] - direct[i]) <= 1e-9, "\(label), row \(i): \(engine.activity[i]) for \(direct[i])")
                    if directViolation(lp, row: i, activity: direct[i]) > tolerance { expected.insert(i) }
                }
                expectViolatedRows(engine, are: expected, label)
                #expect(engine.work == work, "\(label): work \(engine.work) for \(work)")
            }
            #expect(entered >= 50 && left >= 50, "model \(seed): \(entered) rows became violated and \(left) stopped being so")
        }
    }

    @Test func totalsStayCurrent() {
        /// Σ w_i·violation_i over every row and c·x, both from the values alone.
        func directTotals(_ model: RandomModel, _ engine: FeasibilityJump) -> (violation: Double, objective: Double) {
            let direct = directActivities(model, at: engine.values)
            var violation = 0.0
            for i in 0..<model.lp.m {
                violation += engine.weights[i] * directViolation(model.lp, row: i, activity: direct[i])
            }
            var objective = 0.0
            for j in 0..<model.lp.n { objective += model.lp.c[j] * engine.values[j] }
            return (violation, objective)
        }
        func expectTotals(_ model: RandomModel, _ engine: FeasibilityJump, _ label: String) {
            let direct = directTotals(model, engine)
            #expect(
                abs(engine.weightedViolation - direct.violation) <= 1e-7 * max(1, abs(direct.violation)),
                "\(label): weighted violation \(engine.weightedViolation) for \(direct.violation)")
            #expect(
                abs(engine.objective - direct.objective) <= 1e-7 * max(1, abs(direct.objective)),
                "\(label): objective \(engine.objective) for \(direct.objective)")
        }
        for seed in 1...20 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(4_000 + seed))
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            #expect(engine.objectiveWeight == 0 && engine.increment == 1, "model \(seed)")
            expectTotals(model, engine, "model \(seed) at the start")
            #expect(engine.weightedViolation > 0, "model \(seed): no row is violated at the start")

            // Weights that differ from row to row, so that a total without them is seen.
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            expectTotals(model, engine, "model \(seed) with its weights")
            for move in 1...1_000 {
                let j = rng.integer(in: 0...(lp.n - 1))
                engine.move(column: j, to: randomValue(lp, column: j, integer: integer[j], using: &rng))
                if move % 50 == 0 { expectTotals(model, engine, "model \(seed) after \(move) moves") }
            }
        }

        // The total counts every row's violation as it is: on x ≤ 1 (weight 3) and x ≥ 1 a point
        // inside the feasibility tolerance has no violated row and a total above 0, at the
        // start, after a move there, and computed anew.
        let tolerance = Tolerances.default.primalFeasibility
        let lp = denseMIP(c: [0], rows: [[1], [1]], rl: [-.infinity, 1], ru: [1, .infinity], xl: [0], xu: [2], integer: [])
        let inside = 1 + tolerance / 2
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [inside])
        #expect(engine.violatedRows.isEmpty && engine.weightedViolation == inside - 1)
        engine.weights[0] = 3
        engine.refreshTotals()
        #expect(engine.violatedRows.isEmpty && engine.weightedViolation == 3 * (inside - 1))
        engine.move(column: 0, to: 1.5)
        #expect(engine.violatedRows == [0] && engine.weightedViolation == 1.5)
        engine.move(column: 0, to: inside)
        #expect(engine.violatedRows.isEmpty)
        #expect(abs(engine.weightedViolation - 3 * (inside - 1)) <= 1e-7 * tolerance, "the total inside the tolerance is \(engine.weightedViolation)")
    }

    @Test func theGeneratorIsSeeded() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [0], ru: [1], xu: [1], integer: [0])
        func draws(seed: UInt64, run: Int) -> [Double] {
            var generator = FeasibilityJump(lp: lp, tolerances: .default, seed: seed, run: run).generator
            return (0..<100).map { _ in generator.nextUniform() }
        }
        /// The mixer as `roundingHeuristic` writes it, from the state the row gives a run.
        func reference(seed: UInt64, run: UInt64) -> [Double] {
            var state = seed ^ (run &* 0x9E37_79B9_7F4A_7C15)
            return (0..<100).map { _ in
                state &+= 0x9E37_79B9_7F4A_7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                z ^= z >> 31
                return Double(z >> 11) * (1.0 / 9_007_199_254_740_992.0)
            }
        }
        for (seed, run) in [(UInt64(0), 0), (42, 3), (0xDEAD_BEEF_0BAD_F00D, 17)] {
            let first = draws(seed: seed, run: run)
            #expect(first == draws(seed: seed, run: run), "seed \(seed), run \(run): two generators differ")
            #expect(first == reference(seed: seed, run: UInt64(run)), "seed \(seed), run \(run): not the mixer's draws")
            #expect(first.allSatisfy { $0 >= 0 && $0 < 1 }, "seed \(seed), run \(run): a draw outside [0, 1)")
            #expect(Set(first).count == 100, "seed \(seed), run \(run): a draw repeats")
            let other = draws(seed: seed, run: run + 1)
            #expect(first != other, "seed \(seed): runs \(run) and \(run + 1) draw the same")
            #expect(first != draws(seed: seed &+ 1, run: run), "run \(run): seeds \(seed) and \(seed &+ 1) draw the same")
        }

        var generator = FeasibilityJump(lp: lp, tolerances: .default, seed: 42, run: 3).generator
        var seen = [Int](repeating: 0, count: 7)
        var outside = 0
        for _ in 0..<10_000 {
            let index = generator.nextIndex(below: 7)
            if index >= 0 && index < 7 { seen[index] += 1 } else { outside += 1 }
        }
        #expect(outside == 0, "\(outside) of 10,000 indices are outside 0..<7")
        #expect(seen.allSatisfy { $0 >= 1_000 }, "the indices below 7 came up \(seen) times")
        #expect((0..<100).allSatisfy { _ in generator.nextIndex(below: 1) == 0 })
    }

    @Test func rowIntervalsMatchHandComputation() {
        // 2x + y ≤ 6, −x + y ≥ 1, 1 ≤ 2x + y ≤ 6 and 1 ≤ −x + y ≤ 6. In every row x is the first
        // entry and y the second, as the transpose stores them.
        let infinity = Double.infinity
        let lp = denseMIP(
            c: [0, 0], rows: [[2, 1], [-1, 1], [2, 1], [-1, 1]], rl: [-infinity, 1, 1, 1], ru: [6, infinity, 6, 6],
            xl: [-10, -10], xu: [10, 10], integer: [])
        func interval(row: Int, column: Int, at start: [Double]) -> (lo: Double, hi: Double) {
            let engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: start)
            return engine.rowInterval(row: row, entry: lp.aT.colStart[row] + column)
        }
        // The row's two cases, with x away from 0 so that the rest of the activity is seen.
        #expect(interval(row: 0, column: 0, at: [1.5, 2]) == (-infinity, 2), "2x + y ≤ 6 with y = 2")
        #expect(interval(row: 1, column: 0, at: [1.5, 3]) == (-infinity, 2), "−x + y ≥ 1 with y = 3")
        // Both sides finite: the ends are in the order of the sides for a positive entry and
        // swapped for a negative one.
        #expect(interval(row: 2, column: 0, at: [1.5, 2]) == (-0.5, 2), "1 ≤ 2x + y ≤ 6 with y = 2")
        #expect(interval(row: 3, column: 0, at: [1.5, 3]) == (-3, 2), "1 ≤ −x + y ≤ 6 with y = 3")
        // The other column of a row.
        #expect(interval(row: 0, column: 1, at: [1.5, 2]) == (-infinity, 3), "2x + y ≤ 6 with x = 1.5")
        #expect(interval(row: 1, column: 1, at: [1.5, 3]) == (2.5, infinity), "−x + y ≥ 1 with x = 1.5")
    }

    @Test func breakpointsAreCollected() {
        /// The buffer in ascending order of the values.
        func sorted(_ engine: FeasibilityJump) -> [Breakpoint] {
            engine.breakpointBuffer.sorted { $0.value < $1.value }
        }
        // 2x + y ≤ 6 at weight 2, 1 ≤ −x + y ≤ 4 at weight 3 and 3x ≥ −3 at weight 5, at x = 1 and
        // y = 2. For x the three rows hold on (−∞, 2], [−2, 1] and [−1, ∞): 4 finite ends, with
        // the changes 2·2, 3·1 (twice) and 5·3. Two rows have a finite lower end.
        let infinity = Double.infinity
        let lp = denseMIP(
            c: [4, 0], rows: [[2, 1], [-1, 1], [3, 0]], rl: [-infinity, 1, -3], ru: [6, 4, infinity],
            xl: [-10, -10], xu: [10, 10], integer: [])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [1, 2])
        engine.weights = [2, 3, 5]
        engine.refreshTotals()
        engine.objectiveWeight = 0.5
        let capacity = engine.breakpointBuffer.capacity
        #expect(capacity >= 6, "the buffer has room for \(capacity) ends and the longest column has 6")
        engine.breakpoints(column: 0)
        #expect(engine.breakpointBuffer.count == 4, "x has \(engine.breakpointBuffer.count) breakpoints")
        #expect(
            sorted(engine) == [
                Breakpoint(value: -2, slope: 3), Breakpoint(value: -1, slope: 15), Breakpoint(value: 1, slope: 3),
                Breakpoint(value: 2, slope: 4),
            ], "the breakpoints of x are \(sorted(engine))")
        #expect(engine.baseSlope == 0.5 * 4 - 3 - 15, "the base slope of x is \(engine.baseSlope)")
        // For y the first two rows hold on (−∞, 4] and [2, 5]; the third has no entry. What the
        // buffer held for x is gone, and the buffer is the one it was.
        engine.breakpoints(column: 1)
        #expect(
            sorted(engine) == [Breakpoint(value: 2, slope: 3), Breakpoint(value: 4, slope: 2), Breakpoint(value: 5, slope: 3)],
            "the breakpoints of y are \(sorted(engine))")
        #expect(engine.baseSlope == -3, "the base slope of y is \(engine.baseSlope)")
        #expect(engine.breakpointBuffer.capacity == capacity, "the buffer was allocated anew")

        // A row whose sides are crossed, 6 ≤ x ≤ 2, gives its two ends as any row does, the
        // lower one above the upper one; an equality gives its value twice.
        let crossed = denseMIP(c: [0], rows: [[1], [1]], rl: [6, 4], ru: [2, 4], xl: [0], xu: [10], integer: [])
        var other = FeasibilityJump(lp: crossed, tolerances: .default, seed: 0, run: 0)
        other.breakpoints(column: 0)
        #expect(
            sorted(other) == [
                Breakpoint(value: 2, slope: 1), Breakpoint(value: 4, slope: 1), Breakpoint(value: 4, slope: 1),
                Breakpoint(value: 6, slope: 1),
            ], "the breakpoints of the crossed row and the equality are \(sorted(other))")
        #expect(other.baseSlope == -2, "their base slope is \(other.baseSlope)")
    }

    @Test func continuousJumpValuesMinimizeTheWeightedViolation() {
        var checked = 0
        var withObjective = 0
        var unbounded = 0
        var seed: UInt64 = 0
        while checked < 200 && seed < 200 {
            seed += 1
            let model = randomModel(seed: seed)
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: 5_000 + seed)
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: seed, run: 0, start: randomStart(lp, using: &rng))
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for j in 0..<lp.n where !integer[j] && checked < 200 {
                let label = "model \(seed), column \(j)"
                let value = engine.jumpValue(continuous: j)
                #expect(value.isFinite && lp.xl[j] <= value && value <= lp.xu[j], "\(label): \(value) is outside the bounds")
                let buffer = engine.breakpointBuffer
                #expect(zip(buffer, buffer.dropFirst()).allSatisfy { $0.value <= $1.value }, "\(label): the breakpoints are not in order")
                // The grid spans the bounds; where a bound is missing it ends 1 beyond every
                // breakpoint and the current value, and the function is linear from there on.
                let function = columnFunction(model, engine, column: j)
                let ends = directEnds(model, engine, column: j) + [engine.values[j]]
                let low = lp.xl[j].isFinite ? lp.xl[j] : (ends.min() ?? 0) - 1
                let high = lp.xu[j].isFinite ? lp.xu[j] : (ends.max() ?? 0) + 1
                // A function that still falls beyond the grid toward a missing bound has no
                // minimum: the cases after the loop say what the value is then.
                let fallsLeft = !lp.xl[j].isFinite && function(low - 1) < function(low) - 1e-9
                let fallsRight = !lp.xu[j].isFinite && function(high + 1) < function(high) - 1e-9
                if fallsLeft || fallsRight {
                    unbounded += 1
                    continue
                }
                var minimum = Double.infinity
                for k in 0...10_000 { minimum = min(minimum, function(low + (high - low) * Double(k) / 10_000)) }
                #expect(function(value) <= minimum + 1e-6, "\(label): \(function(value)) at \(value), the grid's minimum is \(minimum)")
                checked += 1
                if engine.objectiveWeight > 0 { withObjective += 1 }
            }
        }
        #expect(checked == 200, "\(checked) columns were checked")
        #expect(withObjective >= 50, "\(withObjective) of them with an objective weight; \(unbounded) more have no minimum")

        // A long column: the breakpoints come out in order, the ones that were collected.
        var rng = SeededGenerator(seed: 77)
        let sides = (0..<300).map { _ in rng.uniform(in: -50...50) }
        let entries = (0..<300).map { _ in [rng.chance(0.5) ? rng.uniform(in: 0.5...3) : rng.uniform(in: -3 ... -0.5)] }
        let long = denseMIP(
            c: [0], rows: entries, rl: sides, ru: sides.map { $0 + 4 }, xl: [-100], xu: [100], integer: [])
        var engine = FeasibilityJump(lp: long, tolerances: .default, seed: 0, run: 0)
        engine.breakpoints(column: 0)
        let collected = engine.breakpointBuffer.map(\.value).sorted()
        _ = engine.jumpValue(continuous: 0)
        #expect(collected.count == 600 && engine.breakpointBuffer.map(\.value) == collected, "600 breakpoints in order")

        // The value when the function has no minimum, or the slope never turns, with the cost
        // at weight 2: a breakpoint, a finite bound or the current value.
        let infinity = Double.infinity
        func jump(cost: Double, rl: Double, ru: Double, xl: Double, xu: Double, from start: Double) -> Double {
            let lp = denseMIP(c: [cost], rows: [[1]], rl: [rl], ru: [ru], xl: [xl], xu: [xu], integer: [])
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [start])
            engine.objectiveWeight = 2
            return engine.jumpValue(continuous: 0)
        }
        // −2x and x ≤ 3 on [0, ∞): the function falls at 2 up to 3 and at 1 from there on.
        #expect(jump(cost: -1, rl: -infinity, ru: 3, xl: 0, xu: infinity, from: 1) == 3, "the last breakpoint")
        #expect(jump(cost: -1, rl: -5, ru: infinity, xl: 0, xu: infinity, from: 1) == 0, "no breakpoint above the lower bound: the bound")
        #expect(jump(cost: -1, rl: -infinity, ru: infinity, xl: -infinity, xu: infinity, from: 1.5) == 1.5, "no breakpoint, no bound: the current value")
        // 2x and x ≥ 3 on (−∞, 10]: the function rises at 1 up to 3 and at 2 from there on.
        #expect(jump(cost: 1, rl: 3, ru: infinity, xl: -infinity, xu: 10, from: 5) == 3, "the first breakpoint")
        #expect(jump(cost: 1, rl: -infinity, ru: 20, xl: -infinity, xu: 10, from: 5) == 10, "no breakpoint below the upper bound: the bound")
        #expect(jump(cost: 1, rl: -infinity, ru: infinity, xl: -infinity, xu: infinity, from: 1.5) == 1.5, "no breakpoint, no bound: the current value")
        // Between finite bounds: the upper bound when the slope never turns, the lower one when
        // it is nonnegative from the start.
        #expect(jump(cost: -1, rl: -infinity, ru: 3, xl: 0, xu: 8, from: 1) == 8)
        #expect(jump(cost: 1, rl: 3, ru: infinity, xl: 0, xu: 8, from: 5) == 0)
    }

    @Test func integerJumpValuesMatchBruteForce() {
        var checked = 0
        var rounded = 0
        var mostValues = 0
        for seed in 1...100 {
            let model = randomIntegerModel(seed: UInt64(seed))
            let lp = model.lp
            var rng = SeededGenerator(seed: UInt64(6_000 + seed))
            let start = (0..<lp.n).map { j in rng.uniform(in: lp.xl[j]...lp.xu[j]) }
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: start)
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for j in 0..<lp.n {
                let label = "model \(seed), column \(j)"
                let value = engine.jumpValue(integer: j)
                let first = lp.xl[j].rounded(.up)
                let last = lp.xu[j].rounded(.down)
                #expect(value == value.rounded() && first <= value && value <= last, "\(label): \(value) is not an integer of \(first)...\(last)")
                // The scan over every value the column can take.
                let function = columnFunction(model, engine, column: j)
                var minimum = Double.infinity
                var z = first
                while z <= last {
                    minimum = min(minimum, function(z))
                    z += 1
                }
                #expect(
                    abs(function(value) - minimum) <= 1e-9 * max(1, abs(minimum)),
                    "\(label): \(function(value)) at \(value), the least of the scan is \(minimum)")
                checked += 1
                mostValues = max(mostValues, Int(last - first) + 1)
                if engine.jumpValue(continuous: j) != value { rounded += 1 }
            }
        }
        #expect(checked == 500 && mostValues <= 50, "\(checked) columns, the widest with \(mostValues) values")
        #expect(rounded >= 100, "the continuous jump value is an integer on all but \(rounded) columns")

        // x ≥ 10 at weight 1 and x ≤ 2.5 at weight 1.1 on the integers of [0, 20]: the least
        // value, 7.55, is at 3, which is no end of a row rounded to its feasible side.
        let infinity = Double.infinity
        let lp = denseMIP(c: [0], rows: [[1], [1]], rl: [10, -infinity], ru: [infinity, 2.5], xl: [0], xu: [20], integer: [0])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        engine.weights = [1, 1.1]
        engine.refreshTotals()
        #expect(engine.jumpValue(integer: 0) == 3, "the value is \(engine.jumpValue(integer: 0))")
    }

    @Test func jumpValueTiesAreDeterministic() {
        let infinity = Double.infinity
        /// The jump value of the one column x, at weight 1 in every row `rl[i] ≤ x ≤ ru[i]`,
        /// from the current value `current` (given to an integer column by a move, so that
        /// it need not be an integer).
        func jump(
            rl: [Double], ru: [Double], xl: Double = 0, xu: Double = 10, integer: Bool, from current: Double
        ) -> Double {
            let lp = denseMIP(
                c: [0], rows: rl.map { _ in [1] }, rl: rl, ru: ru, xl: [xl], xu: [xu], integer: integer ? [0] : [])
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [current])
            engine.move(column: 0, to: current)
            return integer ? engine.jumpValue(integer: 0) : engine.jumpValue(continuous: 0)
        }
        // x ≥ 2 and x ≤ 5 on [0, 10]: the function is 0 on [2, 5] and rises at 1 on either side.
        for integer in [false, true] {
            let label = integer ? "integer" : "continuous"
            #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: integer, from: 4) == 4, "\(label), from 4")
            #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: integer, from: 9) == 5, "\(label), from 9")
            #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: integer, from: 0) == 2, "\(label), from 0")
            #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: integer, from: 2) == 2, "\(label), from 2")
            #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: integer, from: 5) == 5, "\(label), from 5")
            // A level stretch that ends at a bound, and one that is all there is.
            #expect(jump(rl: [2], ru: [infinity], integer: integer, from: 9) == 9, "\(label), x ≥ 2 from 9")
            #expect(jump(rl: [2], ru: [infinity], integer: integer, from: 1) == 2, "\(label), x ≥ 2 from 1")
            #expect(jump(rl: [-infinity], ru: [infinity], integer: integer, from: 6) == 6, "\(label), a free row from 6")
            // A level stretch without end on one side.
            #expect(jump(rl: [2], ru: [infinity], xl: -infinity, xu: infinity, integer: integer, from: 7) == 7, "\(label), free, x ≥ 2 from 7")
            #expect(jump(rl: [2], ru: [infinity], xl: -infinity, xu: infinity, integer: integer, from: -3) == 2, "\(label), free, x ≥ 2 from −3")
            #expect(jump(rl: [-infinity], ru: [5], xl: -infinity, xu: infinity, integer: integer, from: 7) == 5, "\(label), free, x ≤ 5 from 7")
            #expect(jump(rl: [-infinity], ru: [5], xl: -infinity, xu: infinity, integer: integer, from: -3) == -3, "\(label), free, x ≤ 5 from −3")
        }
        #expect(jump(rl: [2, -infinity], ru: [infinity, 5], integer: false, from: 3.25) == 3.25)
        // An integer column whose function is 0 on [1.5, 4.5]: the integers of the stretch.
        #expect(jump(rl: [1.5, -infinity], ru: [infinity, 4.5], integer: true, from: 9) == 4)
        #expect(jump(rl: [1.5, -infinity], ru: [infinity, 4.5], integer: true, from: 0) == 2)
        #expect(jump(rl: [1.5, -infinity], ru: [infinity, 4.5], integer: true, from: 3) == 3)
        // x = 2.5 on an integer column: 2 and 3 are equally good, 0.5 each. The nearer to the
        // current value is taken, and the smaller when they are as near.
        #expect(jump(rl: [2.5], ru: [2.5], integer: true, from: 4) == 3)
        #expect(jump(rl: [2.5], ru: [2.5], integer: true, from: 0) == 2)
        #expect(jump(rl: [2.5], ru: [2.5], integer: true, from: 2.5) == 2)
    }

    @Test func scoresPredictTheMove() {
        /// The total a score is the fall of.
        func total(_ engine: FeasibilityJump) -> Double {
            engine.weightedViolation + engine.objectiveWeight * engine.objective
        }
        var checked = 0
        var positive = 0
        var onIntegers = 0
        for seed in 1...25 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(7_000 + seed))
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: randomStart(lp, using: &rng))
            #expect(engine.jumpValue.count == lp.n && engine.score.count == lp.n, "model \(seed): one jump value and one score for each column")
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for pick in 1...20 {
                let j = rng.integer(in: 0...(lp.n - 1))
                let label = "model \(seed), pick \(pick), column \(j)"
                var copy = engine
                let expected = integer[j] ? copy.jumpValue(integer: j) : copy.jumpValue(continuous: j)
                let work = engine.work
                engine.recompute(column: j)
                #expect(engine.work == work + lp.a.count(inColumn: j), "\(label): work \(engine.work) after \(work)")
                let value = engine.jumpValue[j]
                let score = engine.score[j]
                #expect(value == expected, "\(label): the stored jump value is \(value), the column's is \(expected)")
                let before = total(engine)
                engine.move(column: j, to: value)
                let fall = before - total(engine)
                #expect(abs(score - fall) <= 1e-9 * max(1, abs(fall)), "\(label): the score is \(score), the totals fell by \(fall)")
                checked += 1
                if score > 1e-6 { positive += 1 }
                if integer[j] { onIntegers += 1 }
                // Another column moves somewhere, so that the next column has something to gain.
                let other = rng.integer(in: 0...(lp.n - 1))
                engine.move(column: other, to: randomValue(lp, column: other, integer: integer[other], using: &rng))
            }
        }
        #expect(checked == 500, "\(checked) columns")
        #expect(positive >= 100 && onIntegers >= 100, "\(positive) positive scores, \(onIntegers) integer columns")

        // A row whose sides are crossed, 6 ≤ x ≤ 2 on [0, 10] from 0: the jump value is the
        // nearer of the row's two ends, and the score is still what the move gains: the
        // violation falls from 6 to 4.
        let crossed = denseMIP(c: [0], rows: [[1]], rl: [6], ru: [2], xl: [0], xu: [10], integer: [])
        var engine = FeasibilityJump(lp: crossed, tolerances: .default, seed: 0, run: 0)
        engine.recompute(column: 0)
        #expect(engine.jumpValue == [2] && engine.score == [2], "jump value \(engine.jumpValue), score \(engine.score)")
        engine.move(column: 0, to: 2)
        #expect(engine.weightedViolation == 4)
    }

    @Test func theGoodSetHoldsPositiveScores() {
        var entered = 0
        var left = 0
        for seed in 1...10 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(8_000 + seed))
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: randomStart(lp, using: &rng))
            #expect(engine.good.isEmpty, "model \(seed): a column is good before any score is computed")
            expectGood(engine, "model \(seed) at the start")
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for move in 1...300 {
                let j = rng.integer(in: 0...(lp.n - 1))
                engine.move(column: j, to: randomValue(lp, column: j, integer: integer[j], using: &rng))
                // The moved column and about half of the others are recomputed; the rest keep
                // the score they had, and their place in the list or outside it.
                let before = Set(engine.good)
                engine.recompute(column: j)
                for k in 0..<lp.n where rng.chance(0.5) { engine.recompute(column: k) }
                let after = Set(engine.good)
                entered += after.subtracting(before).count
                left += before.subtracting(after).count
                expectGood(engine, "model \(seed) after \(move) moves")
            }
        }
        #expect(entered >= 100 && left >= 100, "\(entered) columns became good and \(left) stopped being so")
    }

    @Test func theSampledMoveIsTheBestOfItsSample() {
        /// What the row asks of a sample: the best score, the lower column among equal ones.
        func best(of sample: [Int], _ engine: FeasibilityJump) -> Int? {
            sample.min { engine.score[$0] > engine.score[$1] || (engine.score[$0] == engine.score[$1] && $0 < $1) }
        }
        /// The column `sampleMove` must return from the generator `recorded`, which is left
        /// where the call must leave the engine's: one uniform number first; below 0.001 one
        /// index, the column returned; otherwise min(25, good) indices, with repeats.
        func expected(_ engine: FeasibilityJump, _ recorded: inout SplitMix64) -> (column: Int?, draws: Int) {
            let count = engine.good.count
            if recorded.nextUniform() < 0.001 { return (engine.good[recorded.nextIndex(below: count)], 1) }
            let sample = (0..<min(25, count)).map { _ in engine.good[recorded.nextIndex(below: count)] }
            return (best(of: sample, engine), sample.count)
        }

        // Random models: the scores differ from column to column.
        var sampled = 0
        var notTheBestOfAll = 0
        for seed in 1...10 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(9_000 + seed))
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: randomStart(lp, using: &rng))
            let state = engine.generator.state
            let untouched = engine.work
            #expect(engine.sampleMove() == nil, "model \(seed): a column is returned and none is good")
            #expect(engine.generator.state == state && engine.work == untouched, "model \(seed): an empty list costs a draw or work")
            for pick in 1...60 {
                let label = "model \(seed), pick \(pick)"
                let j = rng.integer(in: 0...(lp.n - 1))
                engine.move(column: j, to: randomValue(lp, column: j, integer: integer[j], using: &rng))
                for k in 0..<lp.n { engine.recompute(column: k) }
                guard !engine.good.isEmpty else { continue }
                var recorded = engine.generator
                let wanted = expected(engine, &recorded)
                let work = engine.work
                let column = engine.sampleMove()
                #expect(column == wanted.column, "\(label): column \(String(describing: column)), the best of the sample is \(String(describing: wanted.column))")
                #expect(engine.generator.state == recorded.state, "\(label): the generator is not where the sample leaves it")
                #expect(engine.work == work + wanted.draws, "\(label): work \(engine.work) after \(work) and \(wanted.draws) draws")
                sampled += 1
                if column != best(of: engine.good, engine) { notTheBestOfAll += 1 }
            }
        }
        #expect(sampled >= 300, "\(sampled) samples were drawn")

        // 40 columns in [0, 100] at 0, column j alone in the row x_j ≥ 1 + j mod 5: its score is
        // 1 + j mod 5, so eight columns share each score, and 25 draws do not cover them all.
        let rows = (0..<40).map { j in (0..<40).map { $0 == j ? 1.0 : 0.0 } }
        let lp = denseMIP(
            c: [Double](repeating: 0, count: 40), rows: rows, rl: (0..<40).map { Double(1 + $0 % 5) },
            ru: [Double](repeating: .infinity, count: 40), xu: [Double](repeating: 100, count: 40), integer: [])
        func ready(seed: UInt64) -> FeasibilityJump {
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: seed, run: 0)
            for j in 0..<40 { engine.recompute(column: j) }
            return engine
        }
        var engine = ready(seed: 7)
        #expect(engine.good.count == 40 && engine.score == (0..<40).map { Double(1 + $0 % 5) })
        var tiesToTheLower = 0
        for pick in 1...200 {
            var recorded = engine.generator
            let wanted = expected(engine, &recorded)
            let column = engine.sampleMove()
            #expect(column == wanted.column, "pick \(pick): column \(String(describing: column)), the best of the sample is \(String(describing: wanted.column))")
            #expect(engine.generator.state == recorded.state, "pick \(pick): the generator is not where 25 draws leave it")
            if let column, column != best(of: engine.good, engine) { notTheBestOfAll += 1 }
            if let column, column >= 5, engine.score[column] == 5 { tiesToTheLower += 1 }
        }
        #expect(notTheBestOfAll >= 20, "the best of the sample was the best of all the good columns but \(notTheBestOfAll) times")
        #expect(tiesToTheLower >= 20, "\(tiesToTheLower) samples held the best score and not column 4")

        // With probability 0.001 the first column drawn: the generator states whose first
        // uniform number is below 0.001.
        var random = 0
        var state: UInt64 = 0
        while random < 5 && state < 1_000_000 {
            state += 1
            var probe = SplitMix64(state: state)
            guard probe.nextUniform() < 0.001 else { continue }
            random += 1
            let first = engine.good[probe.nextIndex(below: 40)]
            engine.generator = SplitMix64(state: state)
            let work = engine.work
            #expect(engine.sampleMove() == first, "state \(state): not the first column drawn, \(first)")
            #expect(engine.generator.state == probe.state, "state \(state): more than one column was drawn")
            #expect(engine.work == work + 1, "state \(state): work \(engine.work) after \(work)")
        }
        #expect(random == 5, "\(random) generator states with a first number below 0.001")

        // Equal seeds return equal columns, call after call; another seed does not.
        var first = ready(seed: 42)
        var second = ready(seed: 42)
        var other = ready(seed: 43)
        let columns = (0..<50).map { _ in first.sampleMove() }
        #expect(columns == (0..<50).map { _ in second.sampleMove() }, "two runs of one seed sample different columns")
        #expect(columns != (0..<50).map { _ in other.sampleMove() }, "seeds 42 and 43 sample the same columns")
    }

    @Test func scoresStayCurrentAfterMoves() {
        var toJumpValues = 0
        var changedOthers = 0
        for seed in 1...10 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(10_000 + seed))
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: randomStart(lp, using: &rng))
            engine.weights = (0..<lp.m).map { _ in rng.uniform(in: 0.5...8) }
            engine.refreshTotals()
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for j in 0..<lp.n { engine.recompute(column: j) }
            for move in 1...300 {
                let label = "model \(seed), move \(move)"
                let j = rng.integer(in: 0...(lp.n - 1))
                // Half of the moves go where the column's score sends it, the others anywhere.
                let toJumpValue = rng.chance(0.5)
                let value = toJumpValue ? engine.jumpValue[j] : randomValue(lp, column: j, integer: integer[j], using: &rng)
                let stays = value == engine.values[j]
                let before = engine
                var moved = engine
                moved.move(column: j, to: value)
                engine.jump(column: j, to: value)

                // The point, the activities, the violated rows and the totals are those of the move.
                #expect(engine.values == moved.values && engine.activity == moved.activity, "\(label): not the point of the move")
                #expect(engine.violatedRows == moved.violatedRows && engine.violatedPosition == moved.violatedPosition, "\(label): not the violated rows of the move")
                #expect(engine.weightedViolation == moved.weightedViolation && engine.objective == moved.objective, "\(label): not the totals of the move")

                // Every stored jump value and score is the one a recomputation of all gives.
                var fresh = engine
                for k in 0..<lp.n { fresh.recompute(column: k) }
                for k in 0..<lp.n {
                    #expect(abs(engine.jumpValue[k] - fresh.jumpValue[k]) <= 1e-9, "\(label), column \(k): jump value \(engine.jumpValue[k]), anew \(fresh.jumpValue[k])")
                    #expect(abs(engine.score[k] - fresh.score[k]) <= 1e-9, "\(label), column \(k): score \(engine.score[k]), anew \(fresh.score[k])")
                }
                expectGood(engine, label)
                #expect(Set(engine.good) == Set(fresh.good), "\(label): the good columns are not those of a recomputation")

                // The work: the move's column; then, unless the value stayed, each row of the
                // column and each column of those rows once, the moved one among them.
                let rowsOfColumn = (0..<lp.m).filter { model.rows[$0][j] != 0 }
                var columns: Set<Int> = [j]
                var expected = lp.a.count(inColumn: j)
                for i in rowsOfColumn where !stays {
                    let inRow = (0..<lp.n).filter { model.rows[i][$0] != 0 }
                    columns.formUnion(inRow)
                    expected += inRow.count
                }
                if !stays { for k in columns { expected += lp.a.count(inColumn: k) } }
                #expect(engine.work == before.work + expected, "\(label): work \(engine.work - before.work) for \(expected)")

                if toJumpValue { toJumpValues += 1 }
                if (0..<lp.n).contains(where: { $0 != j && engine.score[$0] != before.score[$0] }) { changedOthers += 1 }
            }
        }
        #expect(toJumpValues >= 1_000, "\(toJumpValues) moves to a jump value")
        #expect(changedOthers >= 1_000, "\(changedOthers) moves changed the score of another column")
    }

    @Test func weightsGrowAtLocalMinima() {
        // x + y ≥ 3 over binaries, which no point satisfies, and x ≤ 5, which every point does.
        let infinity = Double.infinity
        let small = denseMIP(
            c: [0, 0], rows: [[1, 1], [1, 0]], rl: [3, -infinity], ru: [infinity, 5], xu: [1, 1], integer: [0, 1])
        var engine = FeasibilityJump(lp: small, tolerances: .default, seed: 0, run: 0)
        for j in 0..<2 { engine.recompute(column: j) }
        #expect(engine.violatedRows == [0] && engine.score == [1, 1])
        engine.bumpWeights()
        #expect(engine.weights == [2, 1], "after one bump the weights are \(engine.weights)")
        #expect(engine.increment == 1.01, "after one bump the increment is \(engine.increment)")
        #expect(engine.score == [2, 2], "after one bump the scores are \(engine.score)")
        #expect(engine.weightedViolation == 6, "after one bump the weighted violation is \(engine.weightedViolation)")
        engine.bumpWeights()
        #expect(engine.weights == [2 + 1.01, 1], "after two bumps the weights are \(engine.weights)")
        #expect(engine.increment == 1.01 * 1.01, "after two bumps the increment is \(engine.increment)")
        #expect(engine.score == [2 + 1.01, 2 + 1.01], "after two bumps the scores are \(engine.score)")
        #expect(engine.values == [0, 0] && engine.objectiveWeight == 0, "a bump moved a column or the objective weight")

        /// Σ w_i·violation_i over every row, from the values alone.
        func directTotal(_ model: RandomModel, _ engine: FeasibilityJump) -> Double {
            let direct = directActivities(model, at: engine.values)
            var total = 0.0
            for i in 0..<model.lp.m { total += engine.weights[i] * directViolation(model.lp, row: i, activity: direct[i]) }
            return total
        }
        /// What a bump adds to the work: 1, the entries of each violated row, and the entries
        /// of each column of those rows once.
        func bumpWork(_ model: RandomModel, _ engine: FeasibilityJump) -> Int {
            var columns = Set<Int>()
            var work = 1
            for i in engine.violatedRows {
                let inRow = (0..<model.lp.n).filter { model.rows[i][$0] != 0 }
                columns.formUnion(inRow)
                work += inRow.count
            }
            for k in columns { work += model.lp.a.count(inColumn: k) }
            return work
        }
        var bumps = 0
        var rescales = 0
        for seed in 1...20 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            let integer = lp.integerMask()
            var rng = SeededGenerator(seed: UInt64(11_000 + seed))
            var engine = FeasibilityJump(
                lp: lp, tolerances: .default, seed: UInt64(seed), run: 0, start: randomStart(lp, using: &rng))
            if seed % 2 == 0 { engine.objectiveWeight = rng.uniform(in: 0.2...2) }
            for j in 0..<lp.n { engine.recompute(column: j) }
            for bump in 1...10 {
                let label = "model \(seed), bump \(bump)"
                let j = rng.integer(in: 0...(lp.n - 1))
                engine.jump(column: j, to: randomValue(lp, column: j, integer: integer[j], using: &rng))
                guard !engine.violatedRows.isEmpty else { continue }
                let before = engine
                let violated = Set(engine.violatedRows)
                let expectedWork = bumpWork(model, engine)
                engine.bumpWeights()
                for i in 0..<lp.m {
                    let wanted = violated.contains(i) ? before.weights[i] + before.increment : before.weights[i]
                    #expect(engine.weights[i] == wanted, "\(label), row \(i): weight \(engine.weights[i]) for \(wanted)")
                }
                #expect(engine.increment == before.increment * 1.01, "\(label): the increment is \(engine.increment)")
                #expect(engine.objectiveWeight == before.objectiveWeight && engine.values == before.values, "\(label)")
                #expect(engine.violatedRows == before.violatedRows, "\(label): the violated rows changed")
                let total = directTotal(model, engine)
                #expect(abs(engine.weightedViolation - total) <= 1e-9 * max(1, total), "\(label): weighted violation \(engine.weightedViolation) for \(total)")
                var fresh = engine
                for k in 0..<lp.n { fresh.recompute(column: k) }
                #expect(engine.jumpValue == fresh.jumpValue && engine.score == fresh.score, "\(label): a jump value or a score is not the one computed anew")
                expectGood(engine, label)
                #expect(engine.work == before.work + expectedWork, "\(label): work \(engine.work - before.work) for \(expectedWork)")
                bumps += 1
            }

            // A weight forced to 2e20: the bump takes it above 1e20, and every weight, the
            // increment and the objective weight are multiplied by 1e-20.
            guard let forced = engine.violatedRows.first else { continue }
            engine.weights[forced] = 2e20
            engine.objectiveWeight = 0.5
            engine.refreshTotals()
            for j in 0..<lp.n { engine.recompute(column: j) }
            let before = engine
            let violated = Set(engine.violatedRows)
            let expectedWork = bumpWork(model, engine) + lp.m + lp.nnz
            engine.bumpWeights()
            let label = "model \(seed), rescaled"
            #expect(engine.weights.allSatisfy { $0 < 1e20 }, "\(label): the weights are \(engine.weights)")
            for i in 0..<lp.m {
                let wanted = (violated.contains(i) ? before.weights[i] + before.increment : before.weights[i]) * 1e-20
                #expect(engine.weights[i] == wanted, "\(label), row \(i): weight \(engine.weights[i]) for \(wanted)")
            }
            #expect(engine.increment == before.increment * 1.01 * 1e-20, "\(label): the increment is \(engine.increment)")
            #expect(engine.objectiveWeight == 0.5 * 1e-20, "\(label): the objective weight is \(engine.objectiveWeight)")
            let total = directTotal(model, engine)
            #expect(abs(engine.weightedViolation - total) <= 1e-9 * total, "\(label): weighted violation \(engine.weightedViolation) for \(total)")
            var fresh = engine
            for k in 0..<lp.n { fresh.recompute(column: k) }
            #expect(engine.jumpValue == fresh.jumpValue && engine.score == fresh.score, "\(label): a jump value or a score is not the one computed anew")
            expectGood(engine, label)
            #expect(engine.work == before.work + expectedWork, "\(label): work \(engine.work - before.work) for \(expectedWork)")
            rescales += 1
        }
        #expect(bumps >= 100 && rescales >= 15, "\(bumps) bumps and \(rescales) rescales were checked")
    }

    @Test func aBumpOfAnEmptyViolatedRowCostsWork() {
        // 0 ≥ 1, a row without an entry that no point satisfies, beside x ≤ 1.
        let lp = denseMIP(c: [0], rows: [[0], [1]], rl: [1, -.infinity], ru: [.infinity, 1], xu: [1], integer: [0])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        engine.recompute(column: 0)
        #expect(engine.violatedRows == [0] && lp.aT.colStart[1] == lp.aT.colStart[0])
        for bump in 1...5 {
            let work = engine.work
            engine.bumpWeights()
            #expect(engine.work >= work + 1, "bump \(bump): the work stayed at \(work)")
        }
        #expect(engine.weights[0] > 5 && engine.weights[1] == 1, "the weights are \(engine.weights)")
    }

    @Test func aFeasiblePointBecomesACandidate() {
        // x + y ≥ 1 over binaries with the costs 1 and 2, and a third binary z of cost 3 that
        // is in no row, from (1, 1, 1): no row is violated, and no column can gain while the
        // objective has no weight.
        let lp = denseMIP(c: [1, 2, 3], rows: [[1, 1, 0]], rl: [1], ru: [.infinity], xu: [1, 1, 1], integer: [0, 1, 2])
        var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [1, 1, 1])
        for j in 0..<3 { engine.recompute(column: j) }
        #expect(engine.violatedRows.isEmpty && engine.good.isEmpty && engine.candidate == nil)
        let work = engine.work
        engine.bumpWeights()
        #expect(engine.candidate?.values == [1, 1, 1], "one call stored \(String(describing: engine.candidate?.values))")
        #expect(engine.candidate?.objective == 6, "one call stored the objective \(String(describing: engine.candidate?.objective))")
        #expect(engine.objectiveWeight > 0 && engine.objectiveWeight == 1, "the objective weight is \(engine.objectiveWeight)")
        #expect(engine.values == [1, 1, 1] && engine.weights == [1], "the call moved a column or changed a row's weight")
        // Every column is recomputed, the one in no row too: each can now gain its cost.
        #expect(engine.jumpValue == [0, 0, 0] && engine.score == [1, 2, 3], "jump values \(engine.jumpValue), scores \(engine.score)")
        expectGood(engine, "after the candidate")
        #expect(engine.work == work + 1 + lp.n + lp.nnz, "the call cost \(engine.work - work)")

        // The stored point stays when the columns move on; the next minimum without a
        // violated row replaces it and raises the objective weight again.
        engine.jump(column: 2, to: 0)
        engine.jump(column: 1, to: 0)
        #expect(engine.candidate?.values == [1, 1, 1], "a move changed the stored point")
        #expect(engine.violatedRows.isEmpty && engine.good.isEmpty, "(1, 0, 0) is not a minimum: the scores are \(engine.score)")
        let weight = engine.objectiveWeight
        let increment = engine.increment
        engine.bumpWeights()
        #expect(engine.candidate == FeasibilityJump.Candidate(values: [1, 0, 0], objective: 1), "the second candidate is \(String(describing: engine.candidate))")
        #expect(engine.objectiveWeight == weight + increment, "the objective weight is \(engine.objectiveWeight) after \(weight)")

        // With a violated row the point is no candidate, and the objective keeps its weight.
        var violated = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        for j in 0..<3 { violated.recompute(column: j) }
        #expect(violated.values == [0, 0, 0] && violated.violatedRows == [0])
        violated.bumpWeights()
        #expect(violated.candidate == nil && violated.objectiveWeight == 0, "a point with a violated row became a candidate")

        // An objective weight that the call takes above 1e20 is rescaled with the rest.
        // The costs are −1, −2 and −3 here, so (1, 1, 1) is a minimum whatever the weight.
        let falling = denseMIP(c: [-1, -2, -3], rows: [[1, 1, 0]], rl: [1], ru: [.infinity], xu: [1, 1, 1], integer: [0, 1, 2])
        var heavy = FeasibilityJump(lp: falling, tolerances: .default, seed: 0, run: 0, start: [1, 1, 1])
        heavy.objectiveWeight = 2e20
        for j in 0..<3 { heavy.recompute(column: j) }
        #expect(heavy.violatedRows.isEmpty && heavy.good.isEmpty, "(1, 1, 1) is not a minimum: the scores are \(heavy.score)")
        heavy.bumpWeights()
        #expect(heavy.candidate == FeasibilityJump.Candidate(values: [1, 1, 1], objective: -6))
        #expect(heavy.objectiveWeight == (2e20 + 1) * 1e-20 && heavy.weights == [1e-20], "objective weight \(heavy.objectiveWeight), weights \(heavy.weights)")
        var fresh = heavy
        for j in 0..<3 { fresh.recompute(column: j) }
        #expect(heavy.jumpValue == fresh.jumpValue && heavy.score == fresh.score, "a jump value or a score is not the one computed anew")
    }

    @Test func threeStepsSolveACoveringRow() {
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [1], ru: [.infinity], xu: [1, 1], integer: [0, 1])
        for seed in 0..<20 {
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            #expect(engine.values == [0, 0] && engine.violatedRows == [0], "seed \(seed): the start")
            var steps: [FeasibilityJump.Step] = []
            while steps.count < 3 && engine.candidate == nil { steps.append(engine.step()) }
            #expect(engine.candidate != nil, "seed \(seed): no candidate after the steps \(steps)")
            #expect(steps.last == .candidate, "seed \(seed): the steps were \(steps)")
            if let candidate = engine.candidate {
                #expect(candidate.values == [1, 0] || candidate.values == [0, 1], "seed \(seed): the candidate is \(candidate.values)")
                #expect(candidate.values == engine.values && candidate.objective == 0, "seed \(seed): the candidate is not the point")
            }
            // The scores are current from the first step on: it moves a column, and the
            // second finds the minimum.
            #expect(steps == [.moved, .candidate], "seed \(seed): the steps were \(steps)")
        }

        // What each kind of step does, on the random models.
        var moved = 0
        var bumped = 0
        for seed in 1...10 {
            let model = randomModel(seed: UInt64(seed))
            let lp = model.lp
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            var twin = engine
            for j in 0..<lp.n { engine.recompute(column: j) }
            for step in 1...200 {
                let label = "model \(seed), step \(step)"
                let before = engine
                let kind = engine.step()
                let changed = (0..<lp.n).filter { engine.values[$0] != before.values[$0] }
                switch kind {
                case .moved:
                    #expect(changed.count == 1, "\(label): a move changed the columns \(changed)")
                    for j in changed {
                        #expect(before.score[j] > 0, "\(label): column \(j) moved with the score \(before.score[j])")
                        #expect(engine.values[j] == before.jumpValue[j], "\(label): column \(j) is at \(engine.values[j]), its jump value was \(before.jumpValue[j])")
                    }
                    #expect(engine.weights == before.weights && engine.objectiveWeight == before.objectiveWeight, "\(label): a move changed a weight")
                    moved += 1
                case .bumped:
                    #expect(before.good.isEmpty && !before.violatedRows.isEmpty && changed.isEmpty, "\(label): a bump away from a minimum with a violated row")
                    for i in before.violatedRows {
                        #expect(engine.weights[i] == before.weights[i] + before.increment, "\(label): the weight of row \(i) is \(engine.weights[i])")
                    }
                    #expect(engine.candidate == before.candidate && engine.objectiveWeight == before.objectiveWeight, "\(label): a bump stored a candidate")
                    bumped += 1
                case .candidate:
                    #expect(before.good.isEmpty && before.violatedRows.isEmpty && changed.isEmpty, "\(label): a candidate away from a minimum without a violated row")
                    #expect(engine.candidate?.values == engine.values, "\(label): the candidate is not the point")
                    #expect(engine.objectiveWeight == before.objectiveWeight + before.increment, "\(label): the objective weight is \(engine.objectiveWeight)")
                }
                var fresh = engine
                for k in 0..<lp.n { fresh.recompute(column: k) }
                #expect(engine.jumpValue == fresh.jumpValue && engine.score == fresh.score, "\(label): a jump value or a score is not the one computed anew")
                expectGood(engine, label)
                #expect(engine.work >= before.work + 1, "\(label): the step cost no work")
            }
            // The run without the recomputation by hand takes the same steps: the first step
            // makes every score current itself.
            for _ in 1...200 { _ = twin.step() }
            #expect(twin.values == engine.values && twin.weights == engine.weights, "model \(seed): two runs of one seed differ")
        }
        #expect(moved >= 200 && bumped >= 200, "\(moved) moves and \(bumped) bumps")
    }

    @Test func everyStepCostsWork() {
        let infinity = Double.infinity
        /// Runs 50 steps and expects each to add to the work; returns the kinds of step taken.
        func kinds(_ lp: CompiledLP, start: [Double]?, objectiveWeight: Double = 0, _ label: String) -> Set<FeasibilityJump.Step> {
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 3, run: 0, start: start)
            engine.objectiveWeight = objectiveWeight
            var seen = Set<FeasibilityJump.Step>()
            for step in 1...50 {
                let work = engine.work
                seen.insert(engine.step())
                #expect(engine.work >= work + 1, "\(label), step \(step): the work stayed at \(work)")
            }
            return seen
        }
        // 0 ≥ 1, a row without an entry that no point satisfies, beside x ≤ 1.
        let empty = denseMIP(c: [0], rows: [[0], [1]], rl: [1, -infinity], ru: [infinity, 1], xu: [1], integer: [0])
        #expect(kinds(empty, start: nil, "an empty violated row") == [.bumped])
        // x + y ≥ 3 over binaries at (1, 1): the row is violated and its columns are where they help.
        let short = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [3], ru: [infinity], xu: [1, 1], integer: [0, 1])
        #expect(kinds(short, start: [1, 1], "columns at the bound that helps") == [.bumped])
        // A column of cost 1 in no row, from 1, the objective at weight 1: its move visits no entry.
        let free = denseMIP(c: [1, 0], rows: [[0, 1]], rl: [0], ru: [1], xu: [1, 1], integer: [])
        #expect(kinds(free, start: [1, 0], objectiveWeight: 1, "a column in no row") == [.moved, .candidate])
        // No column at all: with the row 0 ≥ 1, and with no row.
        let noColumn = denseMIP(c: [], rows: [[]], rl: [1], ru: [infinity], integer: [])
        #expect(kinds(noColumn, start: nil, "no column, a violated row") == [.bumped])
        let nothing = denseMIP(c: [], rows: [], rl: [], ru: [], integer: [])
        #expect(kinds(nothing, start: nil, "no column, no row") == [.candidate])
    }

    @Test func aRunRespectsItsBudget() async {
        let infinity = Double.infinity
        // No step adds more than the limit a run's budget is allowed to be passed by.
        for seed in 1...10 {
            let lp = randomModel(seed: UInt64(seed)).lp
            var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
            let limit = engine.stepWorkLimit
            #expect(limit >= lp.nnz, "model \(seed): the limit \(limit) is below the start's work")
            for step in 1...300 {
                let before = engine.work
                _ = engine.step()
                #expect(engine.work - before <= limit, "model \(seed), step \(step): \(engine.work - before) work, the limit is \(limit)")
            }
        }

        // Whatever the budget, the work at return is at most the budget plus one step's work,
        // and the run did not end before its budget without a reason.
        for seed in 1...10 {
            let lp = randomModel(seed: UInt64(seed)).lp
            for budget in [lp.nnz + 1, 2 * lp.nnz + 40, 1_000, 20_000] {
                let label = "model \(seed), budget \(budget)"
                var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: UInt64(seed), run: 0)
                var gate = WorkGate(deadline: .none)
                let end = await engine.run(budget: budget, gate: &gate)
                #expect(engine.work <= budget + engine.stepWorkLimit, "\(label): the work at return is \(engine.work)")
                #expect(engine.work > lp.nnz, "\(label): the run took no step")
                switch end {
                case .budget: #expect(engine.work >= budget, "\(label): ended on the budget at \(engine.work)")
                case .stalled: #expect(engine.work - engine.workAtBest > budget / 4, "\(label): ended as stalled \(engine.work - engine.workAtBest) after its best")
                case .stopped: Issue.record("\(label): stopped without a signal")
                }
                // The measure the run ends on is the violation at unit weights, not the
                // weighted one.
                var direct = 0.0
                for i in 0..<lp.m { direct += engine.violation(row: i) }
                #expect(abs(engine.unitViolation - direct) <= 1e-9 * max(1, direct), "\(label): the violation at unit weights is \(engine.unitViolation), directly \(direct)")
                #expect(engine.bestUnitViolation <= engine.unitViolation, "\(label): the best, \(engine.bestUnitViolation), is above the current \(engine.unitViolation)")
            }
        }

        // A run without progress: x + y ≥ 3 over binaries at (1, 1) only grows the weight of
        // its row. It ends near a quarter of the budget.
        let short = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [3], ru: [infinity], xu: [1, 1], integer: [0, 1])
        for budget in [400, 10_000, 1_000_000] {
            var engine = FeasibilityJump(lp: short, tolerances: .default, seed: 5, run: 0, start: [1, 1])
            let start = engine.work
            var gate = WorkGate(deadline: .none)
            let end = await engine.run(budget: budget, gate: &gate)
            #expect(end == .stalled, "budget \(budget): the run ended as \(end)")
            #expect(engine.values == [1, 1] && engine.bestUnitViolation == 1 && engine.workAtBest == start, "budget \(budget): the run found progress")
            let spent = engine.work - start
            #expect(spent > budget / 4 && spent <= budget / 4 + engine.stepWorkLimit, "budget \(budget): the run ended after \(spent) work")
            #expect(engine.weights[0] > 1, "budget \(budget): the run took no step")
        }

        // A run that makes progress goes on past a quarter of its budget: 200 rows x_j ≥ 1
        // over binaries from 0, each move satisfies one more row.
        let count = 200
        var rows = [[Double]](repeating: [Double](repeating: 0, count: count), count: count)
        for j in 0..<count { rows[j][j] = 1 }
        let covering = denseMIP(
            c: [Double](repeating: 0, count: count), rows: rows, rl: [Double](repeating: 1, count: count),
            ru: [Double](repeating: infinity, count: count), xu: [Double](repeating: 1, count: count),
            integer: Array(0..<count))
        do {
            // Too little for all the rows: the run ends on its budget, still improving.
            var engine = FeasibilityJump(lp: covering, tolerances: .default, seed: 9, run: 0)
            var gate = WorkGate(deadline: .none)
            let end = await engine.run(budget: 2_000, gate: &gate)
            #expect(end == .budget, "the run ended as \(end)")
            #expect(engine.work >= 2_000 && engine.work <= 2_000 + engine.stepWorkLimit, "the work at return is \(engine.work)")
            #expect(!engine.violatedRows.isEmpty && engine.bestUnitViolation < Double(count), "\(engine.violatedRows.count) rows are violated")
            #expect(engine.bestUnitViolation == Double(engine.violatedRows.count), "the best violation is \(engine.bestUnitViolation) with \(engine.violatedRows.count) rows violated")
        }
        do {
            // Enough for all the rows: the quarter is counted from the last improvement.
            let budget = 12_000
            var engine = FeasibilityJump(lp: covering, tolerances: .default, seed: 9, run: 0)
            var gate = WorkGate(deadline: .none)
            let end = await engine.run(budget: budget, gate: &gate)
            #expect(end == .stalled, "the run ended as \(end)")
            #expect(engine.violatedRows.isEmpty && engine.bestUnitViolation == 0, "\(engine.violatedRows.count) rows are violated")
            #expect(engine.workAtBest > covering.nnz + budget / 4, "the last improvement came at \(engine.workAtBest)")
            let since = engine.work - engine.workAtBest
            #expect(since > budget / 4 && since <= budget / 4 + engine.stepWorkLimit, "the run ended \(since) work after its best")
        }

        // A signal ends the run before its next step, and is not thrown on: a raised flag,
        // and a deadline that has passed.
        let flag = StopFlag()
        flag.set()
        var flagged = WorkGate(deadline: .none)
        flagged.stopFlag = flag
        var late = WorkGate(deadline: Deadline(uptimeNanoseconds: 0))
        for which in 0..<2 {
            var engine = FeasibilityJump(lp: covering, tolerances: .default, seed: 9, run: 0)
            let before = engine
            let end = which == 0 ? await engine.run(budget: 12_000, gate: &flagged) : await engine.run(budget: 12_000, gate: &late)
            #expect(end == .stopped, "gate \(which): the run ended as \(end)")
            #expect(engine.work == before.work && engine.values == before.values, "gate \(which): the run took a step")
        }

        // A budget the start has used up already, 0, or below: no step, whatever the gate.
        for budget in [covering.nnz, 0, -5, Int.min] {
            var engine = FeasibilityJump(lp: covering, tolerances: .default, seed: 9, run: 0)
            let end = await engine.run(budget: budget, gate: &flagged)
            #expect(end == .budget && engine.work == covering.nnz, "budget \(budget): the run ended as \(end) at \(engine.work)")
        }
    }

    @Test func restartsShareOneBudget() async {
        let infinity = Double.infinity
        // The budget of a search: effort × (1,000,000 + 200·nnz), and nothing for an effort
        // that is 0, below 0 or not a number.
        let sized = randomModel(seed: 1).lp
        #expect(FeasibilityJump.budget(lp: sized, effort: 1) == 1_000_000 + 200 * sized.nnz)
        #expect(FeasibilityJump.budget(lp: sized, effort: 0.5) == 500_000 + 100 * sized.nnz)
        #expect(FeasibilityJump.budget(lp: sized, effort: infinity) == Int.max)
        for effort in [0, -1, -infinity, Double.nan] {
            #expect(FeasibilityJump.budget(lp: sized, effort: effort) == 0, "effort \(effort)")
            var gate = WorkGate(deadline: .none)
            let record = await FeasibilityJump.searchRecord(lp: sized, seed: 1, effort: effort, gate: &gate)
            #expect(record.runs.isEmpty && record.candidates.isEmpty, "effort \(effort): \(record.runs.count) runs")
        }

        // x + y ≥ 3 over binaries, which no run gets nearer; a row 0 ≥ 1 without a column;
        // no row and no column; a feasible start with costs; and the random models.
        var models: [(name: String, lp: CompiledLP)] = [
            ("no progress", denseMIP(c: [0, 0], rows: [[1, 1]], rl: [3], ru: [infinity], xu: [1, 1], integer: [0, 1])),
            ("no column", denseMIP(c: [], rows: [[]], rl: [1], ru: [infinity], integer: [])),
            ("nothing", denseMIP(c: [], rows: [], rl: [], ru: [], integer: [])),
            ("knapsack", InstanceGenerator.randomMILP(rows: 6, columns: 15, seed: 4, upper: 3)),
        ]
        for seed in 1...6 { models.append(("model \(seed)", randomModel(seed: UInt64(seed)).lp)) }
        var restarted = 0
        var withCandidates = 0
        var shapes: [String] = []
        for (name, lp) in models {
            for effort in [0.0005, 0.004] {
                let label = "\(name), effort \(effort)"
                let budget = FeasibilityJump.budget(lp: lp, effort: effort)
                let limit = FeasibilityJump(lp: lp, tolerances: .default, seed: 7, run: 0).stepWorkLimit
                var gate = WorkGate(deadline: .none)
                let record = await FeasibilityJump.searchRecord(lp: lp, seed: 7, effort: effort, gate: &gate)
                var total = 0
                for run in record.runs { total += run.work }
                #expect(total <= budget + limit, "\(label): the runs did \(total) work, the budget is \(budget)")
                #expect(total >= budget, "\(label): the runs did \(total) work and left some of the budget \(budget)")
                #expect(record.runs.map(\.index) == Array(0..<record.runs.count), "\(label): the run indices are \(record.runs.map(\.index))")
                #expect(!record.runs.contains { $0.end == .stopped }, "\(label): a run was stopped without a signal")
                if record.runs.count > 1 { restarted += 1 }
                shapes.append("\(label): \(record.runs.map { "\($0.work) \($0.end)" })")
                if !record.candidates.isEmpty { withCandidates += 1 }

                // The same runs by hand: run 0 from the default start, run r from the best
                // point of run r − 1 with the weights of a new run, each on what is left.
                var left = budget
                var start: [Double]? = nil
                var best = infinity
                var expected: [FeasibilityJump.Candidate] = []
                for run in record.runs {
                    var engine = FeasibilityJump(lp: lp, tolerances: .default, seed: 7, run: run.index, start: start)
                    #expect(engine.weights.allSatisfy { $0 == 1 } && engine.objectiveWeight == 0, "\(label), run \(run.index): the weights at the start")
                    var own = WorkGate(deadline: .none)
                    let end = await engine.run(budget: left, gate: &own)
                    #expect(run.work == engine.work && run.end == end, "\(label), run \(run.index): \(run.work) work and \(run.end), by hand \(engine.work) and \(end)")
                    #expect(left > 0, "\(label), run \(run.index): started with \(left) left")
                    left -= engine.work
                    for found in engine.candidates
                    where FeasibilityJump.improves(found.objective, on: best)
                        && IncumbentRule.admits(found.values, on: lp, feasibility: Tolerances.default.primalFeasibility)
                    {
                        expected.append(found)
                        best = found.objective
                    }
                    // The best point of a run: its best candidate, or where the violation
                    // at unit weights was lowest.
                    let point = engine.bestPoint()
                    let there = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: point)
                    #expect(there.values == point, "\(label), run \(run.index): the best point is outside the bounds or fractional")
                    #expect(abs(there.unitViolation - engine.bestUnitViolation) <= 1e-9 * max(1, there.unitViolation), "\(label), run \(run.index): the violation at the best point is \(there.unitViolation), the best was \(engine.bestUnitViolation)")
                    for (k, found) in engine.candidates.enumerated() {
                        let at = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: found.values)
                        #expect(at.values == found.values && at.violatedRows.isEmpty, "\(label), run \(run.index): candidate \(k) has a violated row")
                        if k > 0 { #expect(found.objective < engine.candidates[k - 1].objective, "\(label), run \(run.index): candidate \(k) is no better than the one before") }
                    }
                    start = engine.candidates.last?.values ?? point
                }
                #expect(record.candidates == Array(expected.reversed()), "\(label): \(record.candidates.count) candidates, by hand \(expected.count)")

                var again = WorkGate(deadline: .none)
                let list = await FeasibilityJump.search(lp: lp, seed: 7, effort: effort, gate: &again)
                #expect(list == record.candidates, "\(label): the list of the search is not the one of its record")
            }
        }
        // Measured: 11 of the 20 searches restart; the others are random models whose one run
        // keeps lowering its violation until the budget ends.
        #expect(restarted >= 10, "\(restarted) searches of \(2 * models.count) took a second run: \(shapes)")
        #expect(withCandidates >= 4, "\(withCandidates) searches found a candidate")

        // The model without a row and a column has one point, and it is found once.
        var gate = WorkGate(deadline: .none)
        let trivial = await FeasibilityJump.search(lp: models[2].lp, seed: 7, effort: 0.004, gate: &gate)
        #expect(trivial == [FeasibilityJump.Candidate(values: [], objective: 0)], "the candidates are \(trivial)")

        // A stop ends the search with the run it arrives in.
        let flag = StopFlag()
        flag.set()
        var flagged = WorkGate(deadline: .none)
        flagged.stopFlag = flag
        let stopped = await FeasibilityJump.searchRecord(lp: models[3].lp, seed: 7, effort: 1, gate: &flagged)
        #expect(stopped.runs.map(\.end) == [.stopped] && stopped.candidates.isEmpty, "the runs ended as \(stopped.runs.map(\.end))")
    }

    /// 200 instances; 40 in a debug build.
    private var admittedInstanceCount: Int {
        #if DEBUG
        return 40
        #else
        return 200
        #endif
    }

    @Test func returnedPointsAreAdmitted() async {
        let feasibility = Tolerances.default.primalFeasibility
        let count = admittedInstanceCount
        // 150 of 200, 30 of 40.
        let needed = count * 3 / 4
        var returned = 0
        var improved = 0
        var several = 0
        for k in 0..<count {
            // Feasible at 0, the default start: pure and mixed, binary and general integer
            // columns, integral and fractional data.
            let lp = InstanceGenerator.randomMILP(
                rows: 4 + k % 9, columns: 8 + k % 23, seed: UInt64(k) + 1, integerFraction: k % 3 == 0 ? 0.6 : 1,
                upper: 1 + k % 4, integralData: k % 5 != 0)
            var gate = WorkGate(deadline: .none)
            let list = await FeasibilityJump.search(lp: lp, seed: UInt64(k), effort: 0.2, gate: &gate)
            for (place, found) in list.enumerated() {
                let label = "instance \(k), candidate \(place)"
                #expect(IncumbentRule.admits(found.values, on: lp, feasibility: feasibility), "\(label) is not admitted")
                let direct = lp.internalObjective(at: found.values) - lp.c0
                #expect(abs(found.objective - direct) <= 1e-9 * max(1, abs(direct)), "\(label): the objective is \(found.objective), at the point \(direct)")
                if place > 0 {
                    #expect(list[place - 1].objective < found.objective, "\(label): \(found.objective) comes after \(list[place - 1].objective)")
                }
            }
            if !list.isEmpty { returned += 1 }
            // Every cost is below 0, so a point other than the start is better than it.
            if let best = list.first, best.objective < 0 { improved += 1 }
            if list.count > 1 { several += 1 }
        }
        print("returnedPointsAreAdmitted: of \(count) instances, a point on \(returned), one better than the start on \(improved), more than one point on \(several)")
        #expect(returned >= needed, "a point was returned on \(returned) of \(count) instances")
        #expect(improved >= needed, "the best point is better than the start on \(improved) of \(count) instances")
        #expect(several >= needed, "more than one point was returned on \(several) of \(count) instances")

        // A point the run holds and the rule refuses is not returned. 0.001·x ≤ 0.001 − 5e-8
        // with x in {0, …, 5} and the cost −1: at x = 1 the row is 5e-8 over its side, which
        // is within the feasibility tolerance, so the run keeps the point; the rule measures
        // the row in its own units, where that is 5e-5 over, and refuses it.
        let strict = denseMIP(
            c: [-1], rows: [[0.001]], rl: [-.infinity], ru: [0.001 - 5e-8], xl: [0], xu: [5], integer: [0])
        var byHand = FeasibilityJump(lp: strict, tolerances: .default, seed: 3, run: 0)
        var own = WorkGate(deadline: .none)
        await byHand.run(budget: FeasibilityJump.budget(lp: strict, effort: 0.01), gate: &own)
        #expect(byHand.candidates.map(\.values) == [[0], [1]], "the run kept \(byHand.candidates.map(\.values))")
        #expect(IncumbentRule.admits([0], on: strict, feasibility: feasibility) && !IncumbentRule.admits([1], on: strict, feasibility: feasibility))
        var gate = WorkGate(deadline: .none)
        let kept = await FeasibilityJump.search(lp: strict, seed: 3, effort: 0.01, gate: &gate)
        #expect(kept == [FeasibilityJump.Candidate(values: [0], objective: 0)], "the search returned \(kept)")
    }

    /// What a candidate list is, bit for bit: the bit pattern of every value and of the objective
    /// of every candidate, in order. `==` on Doubles would call −0.0 and 0.0 equal and NaN unequal.
    private func bits(_ list: [FeasibilityJump.Candidate]) -> [[UInt64]] {
        list.map { found in found.values.map(\.bitPattern) + [found.objective.bitPattern] }
    }

    @Test func equalSeedsGiveEqualPoints() async {
        let effort = 0.05
        var returned = 0
        var several = 0
        var restarted = 0
        var differ = 0
        var runsDiffer = 0
        for k in 0..<50 {
            // The recipe of `returnedPointsAreAdmitted`: pure and mixed, binary and general
            // integer columns, integral and fractional data, feasible at the default start.
            let lp = InstanceGenerator.randomMILP(
                rows: 4 + k % 9, columns: 8 + k % 23, seed: UInt64(k) + 1, integerFraction: k % 3 == 0 ? 0.6 : 1,
                upper: 1 + k % 4, integralData: k % 5 != 0)
            var gateA = WorkGate(deadline: .none)
            var gateB = WorkGate(deadline: .none)
            var gateC = WorkGate(deadline: .none)
            let first = await FeasibilityJump.searchRecord(lp: lp, seed: UInt64(k), effort: effort, gate: &gateA)
            let second = await FeasibilityJump.searchRecord(lp: lp, seed: UInt64(k), effort: effort, gate: &gateB)
            let other = await FeasibilityJump.searchRecord(lp: lp, seed: UInt64(k) + 1000, effort: effort, gate: &gateC)
            #expect(bits(first.candidates) == bits(second.candidates), "instance \(k): the two candidate lists differ")
            #expect(first.candidates.count == second.candidates.count, "instance \(k): \(first.candidates.count) and \(second.candidates.count) candidates")
            #expect(first.runs == second.runs, "instance \(k): the runs differ: \(first.runs) and \(second.runs)")
            if !first.candidates.isEmpty { returned += 1 }
            if first.candidates.count > 1 { several += 1 }
            if first.runs.count > 1 { restarted += 1 }
            if bits(first.candidates) != bits(other.candidates) { differ += 1 }
            if first.runs != other.runs { runsDiffer += 1 }
        }
        print("equalSeedsGiveEqualPoints: of 50 instances, a point on \(returned), more than one point on \(several), a restart on \(restarted); another seed gave another list on \(differ), other runs on \(runsDiffer)")
        // Measured in a debug build at effort 0.05: a point on 50, several points on 50, a restart
        // on 50, another list for another seed on 38 (the runs differ on 50). The bounds below
        // keep the test strong: most lists hold several points and a restart happens, and the
        // seed is used, as a generator that is never drawn from would give 0 here.
        #expect(returned >= 45, "a point was returned on \(returned) of 50 instances")
        #expect(several >= 45, "more than one point was returned on \(several) of 50 instances")
        #expect(restarted >= 45, "a restart happened on \(restarted) of 50 instances")
        #expect(differ >= 30, "another seed gave another list on \(differ) of 50 instances")
    }

    /// What the search does when the gate's deadline arrives while it works on a model of over
    /// 200,000 nonzeros: it returns without throwing, with what it has found, every point of it
    /// admitted. How late it is has no bound of `LatencyBounds` here (see
    /// `FeasibilityJumpFindingTests.aDeadlineEndsTheRun`): a step of the run is not cut short, and
    /// on this model one step is a pass over the matrix and more. So the test asserts what holds:
    /// the search returns within twice the time of the longest stretch the gate cannot cut, which
    /// it measures by hand on the same model (a run's start and first step), and a little more.
    @Test func aDeadlineReturnsTheCandidatesFoundSoFar() async {
        // About 450,000 entries at density one half.
        let lp = InstanceGenerator.randomMILP(rows: 500, columns: 900, seed: 20, integerFraction: 1, upper: 1)
        #expect(lp.nnz >= 200_000, "the model has \(lp.nnz) nonzeros")
        let feasibility = Tolerances.default.primalFeasibility
        // Far more work than 50 ms allows, so that the deadline is what ends the search.
        let effort = 100.0

        // The longest stretch the gate is not asked in, at the start of a run: the engine's start
        // and its first step, which recomputes every column.
        let begun = Deadline.now
        var byHand = FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0)
        _ = byHand.step()
        let stretch = Double(Deadline.now - begun) / 1e9
        let allowed = 2 * stretch + 0.050

        var latencies: [Double] = []
        for attempt in 0..<5 {
            let deadline = Deadline.after(seconds: 0.050)
            var gate = WorkGate(deadline: deadline)
            let record = await FeasibilityJump.searchRecord(lp: lp, seed: UInt64(attempt), effort: effort, gate: &gate)
            let late = Double(Int64(bitPattern: Deadline.now &- (deadline.uptimeNanoseconds ?? 0))) / 1e9
            latencies.append(late)
            #expect(record.runs.last?.end == .stopped, "attempt \(attempt): the last run ended as \(String(describing: record.runs.last?.end))")
            #expect(late >= 0, "attempt \(attempt): the search returned \(-late) s before its deadline")
            #expect(late <= allowed, "attempt \(attempt): the search returned \(late * 1000) ms after its deadline, twice the start and first step (\(stretch * 1000) ms) and 50 ms is \(allowed * 1000) ms")
            for (place, found) in record.candidates.enumerated() {
                #expect(IncumbentRule.admits(found.values, on: lp, feasibility: feasibility), "attempt \(attempt), candidate \(place) is not admitted")
                if place > 0 {
                    #expect(record.candidates[place - 1].objective < found.objective, "attempt \(attempt): the list is not in order at \(place)")
                }
            }
        }
        print("aDeadlineReturnsTheCandidatesFoundSoFar: nnz \(lp.nnz), start and first step by hand \(stretch * 1000) ms, ms after the deadline: \(latencies.map { String(format: "%.1f", $0 * 1000) }), allowed \(allowed * 1000) ms")

        // A deadline that has passed before the call: the gate is asked before the first step, so
        // the run ends there, after the start alone, with nothing found. Only the start (a pass
        // over the matrix) is paid.
        var passed = WorkGate(deadline: Deadline(uptimeNanoseconds: 0))
        let before = Deadline.now
        let record = await FeasibilityJump.searchRecord(lp: lp, seed: 1, effort: effort, gate: &passed)
        let took = Double(Deadline.now - before) / 1e9
        #expect(record.candidates.isEmpty, "a search stopped before its first step found \(record.candidates.count) candidates")
        #expect(record.runs.map(\.end) == [.stopped] && record.runs.map(\.index) == [0], "the runs were \(record.runs)")
        print("aDeadlineReturnsTheCandidatesFoundSoFar: a deadline already passed: \(took * 1000) ms, work \(record.runs.map(\.work))")
        #expect(took <= allowed, "a search with a passed deadline took \(took * 1000) ms, allowed \(allowed * 1000) ms")
    }
}

// MARK: - Settled findings

extension FeasibilityJumpTests {
    // A finding of the author of FJ-01, settled on 2026-12-20 by amending row FJ-01.2 (§13.17
    // item 54 (c)). The row first asked for a violation that is "zero within the feasibility
    // tolerance": 0 up to the tolerance and the whole distance above it, which jumps by the
    // tolerance and is not convex in a column's value, against §8.3 and against what the jump
    // values of FJ-02 walk (`verification/lean/FeasibilityJump.lean`, `E_convex`). The test was
    // red on that reading: on x ≤ 1 over [0, 2] the violations at 1 + 0.5e-7, 1 + 2e-7 and half
    // way between were 0, 2e-7 and 1.25e-7, and 1.25e-7 is above the mean of the ends, 1e-7. The
    // row now keeps the value (the tolerance decides the list of violated rows alone, as in
    // HiGHS), and the test passes unchanged.
    @Test func aRowsViolationIsConvexInAColumnsValue() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-.infinity], ru: [1], xl: [0], xu: [2], integer: [])
        let tolerance = Tolerances.default.primalFeasibility
        func violation(at x: Double) -> Double {
            FeasibilityJump(lp: lp, tolerances: .default, seed: 0, run: 0, start: [x]).violation(row: 0)
        }
        let left = 1 + tolerance / 2
        let right = 1 + 2 * tolerance
        let between = violation(at: (left + right) / 2)
        let mean = (violation(at: left) + violation(at: right)) / 2
        #expect(between <= mean, "the violation half way is \(between), above the mean of the ends, \(mean)")
    }
}
