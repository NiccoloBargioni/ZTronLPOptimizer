import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The repair of 2026-12-24 for the finding "`.optimal` at a point whole units beyond a side of a row that has a
// continuous column" (`WholeRowsRepairFindingTests/onSeededMixedRowsTheSearchFindsTheOptimum`, specification v0.2
// §13.17, item 91; `verification/lean/MixedRows.lean`): the search takes no point whose whole values the continuous
// columns of a row cannot make up for inside their bounds, and none with continuous values that leave a row open.

/// Three integer columns over 0…4 and one or two continuous ones over 0…`most` in one row of large whole
/// coefficients, with a side above, below or both. The objective is maximized. The optimum follows from the
/// enumeration of the integer columns: beside each of their points the rest is a problem in at most two columns with one
/// row, whose optimum has all but one of them at an end.
struct MixedRowsModel: Sendable, CustomStringConvertible {
    var row: [Int]
    var weights: [Double]
    /// The upper bounds of the continuous columns; ∞ for none.
    var most: [Double]
    var lower: Double
    var upper: Double
    var cost: [Int]
    /// What a unit of each continuous column adds to the objective; not above 0 where it has no upper bound.
    var gains: [Double]

    var lp: CompiledLP {
        let coefficients = row.map(Double.init) + weights
        return CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 1, cols: coefficients.count, coefficients.indices.map { (row: 0, col: $0, value: coefficients[$0]) }),
            c: cost.map { -Double($0) } + gains.map { -$0 }, sense: .maximize, xl: [Double](repeating: 0, count: coefficients.count),
            xu: row.map { _ in 4 } + most, rl: [lower], ru: [upper], integerColumns: row.indices.map(Int32.init))
    }

    /// The best objective beside the whole values `x`, `nil` where no continuous values hold the row there.
    func best(at x: [Int]) -> Double? {
        // What the integer columns leave of the sides: whole numbers that a double holds.
        let activity = Double(zip(row, x).reduce(0) { $0 + $1.0 * $1.1 })
        let sides = [lower - activity, upper - activity]
        func ends(without skipped: Int?) -> [[Double]] {
            most.indices.reduce([[]]) { held, c in
                let values = c == skipped ? [0] : most[c].isFinite ? [0, most[c]] : [0]
                return held.flatMap { start in values.map { start + [$0] } }
            }
        }
        func sum(_ s: [Double]) -> Double { zip(weights, s).reduce(0) { $0 + $1.0 * $1.1 } }
        var candidates = ends(without: nil)
        for c in weights.indices {
            for others in ends(without: c) {
                for side in sides where side.isFinite {
                    var s = others
                    s[c] = (side - sum(others)) / weights[c]
                    if s[c] >= -1e-12, s[c] <= most[c] * (1 + 1e-12) { candidates.append(s) }
                }
            }
        }
        let own = Double(zip(cost, x).reduce(0) { $0 + $1.0 * $1.1 })
        // A value was solved for from the side: what it misses by is the rounding of the sum, large where it is 10¹⁵.
        func isHeld(_ s: [Double]) -> Bool {
            let allowed = 1e-9 + 8 * Double.ulpOfOne * zip(weights, s).reduce(0) { $0 + abs($1.0 * $1.1) }
            return sum(s) >= sides[0] - allowed && sum(s) <= sides[1] + allowed
        }
        return candidates.filter(isHeld)
            .map { own + zip(gains, $0).reduce(0) { $0 + $1.0 * $1.1 } }.max()
    }

    /// The largest objective, and the whole values it is at.
    func enumerated() -> (value: Double, at: [Int])? {
        var found: (value: Double, at: [Int])?
        for x in 0...4 { for y in 0...4 { for z in 0...4 {
            if let value = best(at: [x, y, z]), value > (found?.value ?? -.infinity) { found = (value, [x, y, z]) }
        } } }
        return found
    }

    /// By how much `point` misses the row, without rounding.
    func miss(of point: [Double]) -> Double {
        func beyond(_ side: Double, _ sign: Double) -> Double {
            guard side.isFinite else { return 0 }
            var sum = WholeRowsSum()
            for (a, x) in zip(row.map(Double.init) + weights, point) { sum.add(sign * a, times: x) }
            sum.add(-sign * side)
            return sum.value
        }
        return max(0, beyond(upper, 1), beyond(lower, -1))
    }

    /// Whether an answer is the optimum but for its proof: the search ended with a bound that is not within the gap.
    func isUnproven(status: SolveStatus, objective: Double?) -> Bool {
        guard status == .feasible(stoppedBy: .searchExhausted), let objective, let optimum = enumerated() else { return false }
        return abs(objective - optimum.value) <= 1e-6 * max(1, abs(optimum.value))
    }

    /// What is wrong with an answer; `nil` when nothing is.
    func fault(status: SolveStatus, objective: Double?, point: [Double]?) -> String? {
        guard let optimum = enumerated() else {
            return status == .infeasible ? nil : "\(status) \(objective ?? .nan) at \(point ?? []), and there is no point"
        }
        guard status == .optimal, let objective, let point else { return "\(status), the optimum is \(optimum)" }
        if abs(objective - optimum.value) > 1e-6 * max(1, abs(optimum.value)) {
            return "optimal \(objective) at \(point), \(miss(of: point)) beyond a side; the optimum is \(optimum)"
        }
        if best(at: point.prefix(3).map { Int($0.rounded()) }) == nil { return "no values complete \(point)" }
        // A continuous value of 10¹² is not known to more than its own last places, and an engine leaves a few more.
        let size = zip(weights, point.dropFirst(3)).reduce(0) { $0 + abs($1.0 * $1.1) }
        if miss(of: point) > 1e-5 + 1e-11 * size { return "optimal at \(point), \(miss(of: point)) beyond a side" }
        return nil
    }

    var description: String {
        "maximize \(cost) + \(gains), \(lower) <= \(row) + \(weights) <= \(upper), s <= \(most)"
    }

    /// Model `index`: coefficients of 1e7 to 1e13, a side one to five units short of a point that the costs prefer, and
    /// continuous columns with ranges of 0.1 to 1e4, whose room in the row is half a unit more or less than what is
    /// short, or half a unit, or a hundred. A third of them have no upper bound. Three of five rows have a side above,
    /// one in five one below, one in five is an equation.
    static func seeded(_ index: Int) -> MixedRowsModel {
        var rng = SeededGenerator(seed: 0x3D19_7000 + UInt64(index))
        var size = 10_000_000
        for _ in 0..<rng.integer(in: 0...5) { size *= 10 }
        let row = (0..<3).map { _ in rng.integer(in: 1...9) * size + rng.integer(in: 1...9) }
        let cost = (0..<3).map { _ in rng.integer(in: 1...9) }
        let short = rng.integer(in: 1...5)
        let side = Double((0..<3).reduce(0) { $0 + row[$1] * rng.integer(in: 1...4) } - short)
        var (weights, most, gains): ([Double], [Double], [Double]) = ([], [], [])
        for _ in 0..<rng.integer(in: 1...2) {
            let capacity = [0.5, Double(short) - 0.5, Double(short) + 0.5, Double(short) + 1, 100.5][rng.integer(in: 0...4)]
            let range = [0.1, 1, 30, 1000, 10_000][rng.integer(in: 0...4)]
            let givesRoom = rng.chance(0.67)
            let hasEnd = !rng.chance(1.0 / 3)
            let worth = [0, 0.02, 0.5, 3][rng.integer(in: 0...3)] / range
            weights.append((givesRoom ? -1 : 1) * capacity / range)
            most.append(hasEnd ? range : .infinity)
            gains.append(givesRoom || !hasEnd ? -worth : worth)
        }
        switch rng.integer(in: 0...4) {
        case 0:
            return MixedRowsModel(
                row: row.map { -$0 }, weights: weights.map { -$0 }, most: most, lower: -side, upper: .infinity, cost: cost, gains: gains)
        case 1:
            return MixedRowsModel(row: row, weights: weights, most: most, lower: side, upper: side, cost: cost, gains: gains)
        default:
            return MixedRowsModel(row: row, weights: weights, most: most, lower: -.infinity, upper: side, cost: cost, gains: gains)
        }
    }
}

/// Two or three rows of whole coefficients from 1 to 10¹³ over three integer columns in 0…4, with two continuous columns that the
/// rows share: whole values can have a completion in each row and none in all of them
/// (`each_row_has_a_completion_and_the_point_has_none`). The objective is maximized. The optimum follows from the enumeration:
/// beside each whole point the rest is a problem in two columns, whose optimum is at a vertex.
struct SharedRowsModel: Sendable, CustomStringConvertible {
    var rows: [[Int]] = []
    var weights: [[Double]] = []
    var lower: [Double] = []
    var upper: [Double] = []
    /// The upper bounds of the continuous columns; ∞ for none.
    var most: [Double] = []
    var cost: [Int] = []
    var gains: [Double] = []

    var lp: CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for i in rows.indices {
            for j in 0..<3 where rows[i][j] != 0 { triplets.append((i, j, Double(rows[i][j]))) }
            for c in 0..<2 where weights[i][c] != 0 { triplets.append((i, 3 + c, weights[i][c])) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: 5, triplets), c: cost.map { -Double($0) } + gains.map { -$0 },
            sense: .maximize, xl: [0, 0, 0, 0, 0], xu: [4, 4, 4] + most, rl: lower, ru: upper, integerColumns: [0, 1, 2])
    }

    /// The best objective beside the whole values `x`, `nil` where no continuous values hold the rows there.
    func best(at x: [Int]) -> Double? {
        // Each a·s + b·t ≤ r: the bounds, and the sides less what the integer columns give, whole numbers that a double holds.
        var lines: [(a: Double, b: Double, r: Double)] = [(-1, 0, 0), (0, -1, 0)]
        if most[0].isFinite { lines.append((1, 0, most[0])) }
        if most[1].isFinite { lines.append((0, 1, most[1])) }
        for i in rows.indices {
            let activity = Double(zip(rows[i], x).reduce(0) { $0 + $1.0 * $1.1 })
            if upper[i].isFinite { lines.append((weights[i][0], weights[i][1], upper[i] - activity)) }
            if lower[i].isFinite { lines.append((-weights[i][0], -weights[i][1], activity - lower[i])) }
        }
        if lines.contains(where: { $0.a == 0 && $0.b == 0 && $0.r < 0 }) { return nil }
        var best: Double?
        for p in lines.indices {
            for q in lines.indices where q > p {
                let (l, k) = (lines[p], lines[q])
                let d = l.a * k.b - l.b * k.a
                guard abs(d) > 1e-14 * (abs(l.a) + abs(l.b)) * (abs(k.a) + abs(k.b)) else { continue }
                let (s, t) = ((l.r * k.b - l.b * k.r) / d, (l.a * k.r - l.r * k.a) / d)
                guard lines.allSatisfy({ $0.a * s + $0.b * t <= $0.r + 1e-9 + 1e-12 * (abs($0.a * s) + abs($0.b * t)) }) else { continue }
                best = max(best ?? -.infinity, gains[0] * s + gains[1] * t)
            }
        }
        return best.map { $0 + Double(zip(cost, x).reduce(0) { $0 + $1.0 * $1.1 }) }
    }

    func enumerated() -> Double? {
        var found: Double?
        for x in 0...4 { for y in 0...4 { for z in 0...4 {
            if let value = best(at: [x, y, z]) { found = max(found ?? -.infinity, value) }
        } } }
        return found
    }

    var description: String {
        "maximize \(cost) + \(gains), s <= \(most), " + rows.indices.map { "\(lower[$0]) <= \(rows[$0]) + \(weights[$0]) <= \(upper[$0])" }.joined(separator: ", ")
    }

    /// Model `index`: sides at a whole point or up to five units short of it, of rows that differ in size by up to 10¹².
    static func seeded(_ index: Int) -> SharedRowsModel {
        var rng = SeededGenerator(seed: 0x51AB_0000 + UInt64(index))
        var m = SharedRowsModel()
        m.cost = (0..<3).map { _ in rng.integer(in: 1...9) }
        let anchor = (0..<3).map { _ in rng.integer(in: 1...4) }
        let ranges = (0..<2).map { _ in [0.1, 1, 30, 1000][rng.integer(in: 0...3)] }
        m.most = ranges.map { rng.chance(0.3) ? .infinity : $0 }
        m.gains = (0..<2).map { c in
            let worth = [0, 0.02, 0.5, 3][rng.integer(in: 0...3)] / ranges[c]
            return m.most[c].isFinite && rng.chance(0.5) ? worth : -worth
        }
        for _ in 0..<rng.integer(in: 2...3) {
            var size = 1
            for _ in 0..<rng.integer(in: 0...12) { size *= 10 }
            var row = (0..<3).map { _ in rng.chance(0.2) ? 0 : (rng.integer(in: 1...9) * size + rng.integer(in: 0...9)) * (rng.chance(0.2) ? -1 : 1) }
            let short = Double(rng.integer(in: 0...5))
            let side = Double(zip(row, anchor).reduce(0) { $0 + $1.0 * $1.1 }) - short
            var weights = (0..<2).map { c in
                rng.chance(0.25) ? 0 : (rng.chance(0.6) ? -1 : 1) * [0.5, short + 0.5, short + 1, 50.5][rng.integer(in: 0...3)] / ranges[c]
            }
            var sides = (-Double.infinity, side)
            switch rng.integer(in: 0...5) {
            case 0: (row, weights, sides) = (row.map { -$0 }, weights.map { -$0 }, (-side, .infinity))
            case 1: sides = (side, side)
            case 2: sides = (side - 3, side)
            default: break
            }
            m.rows.append(row)
            m.weights.append(weights)
            m.lower.append(sides.0)
            m.upper.append(sides.1)
        }
        return m
    }
}

@Suite struct MixedRowsRepairTests {
    static func note(_ text: @autoclosure () -> String) { WholeRowsRepairTests.note("MIXED " + text()) }

    static func solve(
        _ lp: CompiledLP, _ way: SearchWay, limit: Int? = nil, gap: Double = 1e-6
    ) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = way.threads
        context.timeLimit = 60
        return try await BranchAndBound(
            engine: Simplex(way.method), presolve: way.reduces ? .reduce : .boundsOnly, gap: Gap(relative: gap, absolute: gap),
            nodeLimit: limit, deterministic: way.threads == 1
        ).solve(lp, context: context)
    }

    /// 600 seeded models against their enumeration, with every node engine, one thread and three, and the presolve
    /// that removes columns. The guard against a regression of the whole repair: with the sources before it this test
    /// counts 50 to 54 wrong, and 61 and 64 with `.reduce`.
    ///
    /// The gap is the 1e-6 within which the objective is compared: a proven bound is off by 1.5e-5 here, where it is a row
    /// multiplier times a side of 3·10¹³. An answer that has the optimum and not its proof is counted apart. Such a search
    /// ends as `aNodeWithTheValueOfTheNextStepIsNoLeafWithoutAProof` says, which is no matter of this repair.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func onSeededRowsWithContinuousColumnsTheSearchFindsTheEnumeratedOptimum(_ way: SearchWay) async throws {
        var (wrong, unproven): ([String], [Int]) = ([], [])
        var (nodes, none, open, two) = (0, 0, 0, 0)
        for index in 0..<600 {
            let model = MixedRowsModel.seeded(index)
            if model.enumerated() == nil { none += 1 }
            if model.most.contains(.infinity) { open += 1 }
            if model.most.count == 2 { two += 1 }
            let answer = try await Self.solve(model.lp, way)
            nodes += answer.nodesProcessed
            if model.isUnproven(status: answer.status, objective: answer.objectiveValue) {
                unproven.append(index)
            } else if let fault = model.fault(status: answer.status, objective: answer.objectiveValue, point: answer.primal) {
                wrong.append("\(index): \(fault)")
                Self.note("fault, \(way.testDescription), \(index): \(fault) MODEL \(model)")
            }
        }
        Self.note("600 models, \(way.testDescription): \(nodes) nodes, \(wrong.count) wrong, unproven \(unproven); \(none) without a point, \(open) with an open column, \(two) with two")
        #expect(none >= 15 && open >= 150 && two >= 200, "the premise: \(none), \(open), \(two)")
        #expect(wrong.isEmpty, "\(wrong.count) of 600: \(wrong.prefix(4))")
        #expect(unproven.count <= 3, "\(unproven)")
    }

    /// 600 seeded models with two or three rows that share their continuous columns, against their enumeration. Of 9,000
    /// searches on the first 3,000 models (primal, dual, dual with `.reduce`, one thread) 848 ended `.optimal` at a wrong value
    /// or where there is no point before the repair, 142 of them on these 600, and 2 after it, at the right whole values: 908
    /// and 2354 with `.reduce`, off by 2e-6 and 7e-6 of the value, what the terms of 10¹¹ to 10¹⁴ in their rows round by. An answer with the optimum and
    /// without its proof is counted apart, and `MixedRowsRepairFindingTests` has those that miss it.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func onSeededRowsThatShareTheirContinuousColumnsTheSearchFindsTheEnumeratedOptimum(_ way: SearchWay) async throws {
        var (wrong, unproven, none, nodes): ([String], [Int], Int, Int) = ([], [], 0, 0)
        for index in 0..<600 {
            let model = SharedRowsModel.seeded(index)
            let optimum = model.enumerated()
            if optimum == nil { none += 1 }
            let answer = try await Self.solve(model.lp, way)
            nodes += answer.nodesProcessed
            let isNear = optimum.map { best in
                answer.objectiveValue.map { abs($0 - best) <= 1e-6 * max(1, abs(best)) } ?? false
            } ?? (answer.status == .infeasible)
            if isNear, optimum == nil || answer.status == .optimal { continue }
            if isNear, answer.status == .feasible(stoppedBy: .searchExhausted) { unproven.append(index); continue }
            wrong.append("\(index): \(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? []), the optimum is \(optimum.map { "\($0)" } ?? "none"); \(model)")
        }
        Self.note("shared, 600 models, \(way.testDescription): \(nodes) nodes, \(wrong.count) wrong, unproven \(unproven); \(none) without a point")
        #expect(none >= 10, "the premise: \(none)")
        #expect(wrong.isEmpty, "\(wrong.count) of 600: \(wrong.prefix(3))")
        #expect(unproven.count <= 4, "\(unproven)")
    }

    /// The defect where the presolve of `.reduce` decides every integer column: what is left is an LP, its optimum is the
    /// answer, and no tree asks for its rows. In 1788 and 2406 each row has a completion at the whole values and no
    /// continuous values hold all of them: there is no point, and the answer was 21 and 21.75, `.optimal`, 4 and 1 units
    /// beyond a side. In 2791 it was 53.625 where the optimum is 45.625, in 1176 the right whole values with 0.5992 for 0.6.
    @Test(arguments: SearchWay.reducing, [1176, 1788, 2406, 2791])
    func aPointOfThePresolveThatLeavesARowOpenIsNoAnswer(_ way: SearchWay, _ index: Int) async throws {
        let model = SharedRowsModel.seeded(index)
        let answer = try await Self.solve(model.lp, way)
        if let optimum = model.enumerated() {
            #expect(
                answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6 * optimum,
                "\(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? []), the optimum is \(optimum)")
        } else {
            #expect(answer.status == .infeasible, "\(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? [])")
        }
    }

    // MARK: - No completion, no point (`IntegerRow.side`, `IncumbentRule.takes`)

    static func lp(
        _ row: [Double], _ lower: Double = -.infinity, _ upper: Double = .infinity, low: [Double], high: [Double], integers: Int
    ) -> CompiledLP {
        denseMIP(
            c: row.map { _ in 0 }, rows: [row], rl: [lower], ru: [upper], xl: low, xu: high, integer: Array(0..<integers))
    }

    /// The defect, on the numbers of the finding (its models 43, 77, 28 and 145): the whole values are beyond the side by
    /// 31, 12, 1 and 1, and the continuous column takes 5, 0, ½ and 0 of that at most. The checker of §13.4 takes all four
    /// points and the rule for incumbents the second. The search takes none of them.
    @Test func wholeValuesThatNothingCompletesAreRefused() {
        let cases: [(row: [Double], side: Double, most: Double, point: [Double])] = [
            ([50_000_000_007, 10_000_000_004, 90_000_000_003, -1e7], 420_000_000_019, 5e-7, [4, 4, 2, 0]),
            ([6_000_000_000_002, 8_000_000_000_006, 8_000_000_000_002, 1], 56_000_000_000_020, 0.5, [4, 4, 0, 0.5]),
            ([200_000_004, 600_000_006, 300_000_005, -1e7], 3_000_000_043, 5e-8, [3, 2, 4, 5e-8]),
            ([600_000_004, 900_000_006, 600_000_005, 1e7], 4_200_000_027, 0.5, [1, 4, 0, 0]),
        ]
        for (row, side, most, point) in cases {
            for sign in [1.0, -1] {
                let lp = sign > 0
                    ? Self.lp(row, -.infinity, side, low: [0, 0, 0, 0], high: [4, 4, 4, most], integers: 3)
                    : Self.lp(row.map { -$0 }, -side, .infinity, low: [0, 0, 0, 0], high: [4, 4, 4, most], integers: 3)
                #expect(FinalCheck.isAcceptedByTheChecker(point, on: lp), "the premise: \(point)")
                #expect(!FinalCheck.isTakenByTheSearch(point, on: lp, feasibility: 1e-7), "\(point) of \(row)")
                #expect(!IncumbentRule.takes(point, on: lp, feasibility: 1e-7), "\(point) of \(row)")
                let refusing = IncumbentRule.refusingIntegerRows(of: lp, at: point, feasibility: 1e-7, onlyMixed: true)
                #expect(refusing.count == 1 && refusing.first?.side == sign, "\(point) of \(row)")
            }
        }
    }

    /// Healthy: where some values of the continuous columns hold the row, the row refuses no whole values, however
    /// far the values at hand miss it. 20,000 rows of whole numbers or decimals up to 1e12 with one to three continuous
    /// columns, bounds on both sides, on one or on none, and a side that is the sum of the row's terms at such a point,
    /// as doubles add it.
    @Test func wholeValuesWithACompletionAreNeverRefused() {
        var rng = SeededGenerator(seed: 0x3D19_0001)
        var (refused, open): ([String], Int) = ([], 0)
        for index in 0..<20_000 {
            var scale = 1.0
            for _ in 0..<rng.integer(in: 0...12) { scale *= 10 }
            let digits = [1.0, 1, 10, 1000][rng.integer(in: 0...3)]
            let whole = (0..<rng.integer(in: 1...4)).map { _ in
                Double(rng.integer(in: 1...9999)) / digits * scale / 1000 * (rng.chance(0.4) ? -1 : 1)
            }
            var (row, low, high, point) = (whole, whole.map { _ in 0.0 }, whole.map { _ in 9.0 }, [Double]())
            point = whole.map { _ in Double(rng.integer(in: 0...9)) }
            for _ in 0..<rng.integer(in: 1...3) {
                let range = [0, 1e-9, 5e-8, 0.1, 1, 1e4, 1e9][rng.integer(in: 0...6)]
                let start = [0, -3.7, 0.1, 1e6][rng.integer(in: 0...3)]
                row.append(Double(rng.integer(in: 1...999)) / 10 * [1, 1e-3, 1e5][rng.integer(in: 0...2)] * (rng.chance(0.5) ? -1 : 1))
                let kind = rng.integer(in: 0...4)
                low.append(kind == 0 || kind == 2 ? -.infinity : start)
                high.append(kind == 1 || kind == 2 ? .infinity : start + range)
                point.append(start + range * [0, 1, 0.5][rng.integer(in: 0...2)])
            }
            let side = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            let sides = [(-.infinity, side), (side, .infinity), (side, side)][rng.integer(in: 0...2)]
            let lp = Self.lp(row, sides.0, sides.1, low: low, high: high, integers: whole.count)
            // The whole values with others beside them: the claim is about the whole ones alone.
            var other = point
            for j in whole.count..<row.count { other[j] = rng.chance(0.5) ? 0 : 1e3 }
            if low.dropFirst(whole.count).contains(-.infinity) || high.dropFirst(whole.count).contains(.infinity) { open += 1 }
            if !IncumbentRule.refusingIntegerRows(of: lp, at: other, feasibility: 1e-7, onlyMixed: true).isEmpty {
                refused.append("\(index): \(row) at \(point), sides \(sides), bounds \(low) \(high)")
            }
        }
        #expect(open >= 5_000, "the premise: \(open)")
        #expect(refused.isEmpty, "\(refused.count) of 20000: \(refused.prefix(3))")
    }

    /// Healthy, at the leaf of a search: the point of a node is the optimum although it misses its row, by what a
    /// column without a bound on that side can make up. The search answers as before the repair.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func aContinuousColumnWithoutABoundLeavesEveryPointItsCompletion(_ way: SearchWay) async throws {
        let lp = denseMIP(
            c: [5, 6, 8, -0.01], rows: [[50_000_000_007, 10_000_000_004, 90_000_000_003, -10]], rl: [-.infinity],
            ru: [420_000_000_019], xu: [4, 4, 4, .infinity], integer: [0, 1, 2], sense: .maximize)
        let answer = try await Self.solve(lp, way)
        // All of the box is beyond the side by 180000000037 at most: (4, 4, 4) needs s = 18000000003.7. At (4, 4, 2) it
        // is 3.1, and 60 less 0.031 is the best.
        #expect(
            answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - 59.969) <= 1e-6,
            "\(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? [])")
    }

    // MARK: - How a bound is read (`ContinuousPart.given`)

    /// The defect, models 28 and 145 of the finding: beside the coefficient 10⁷ the tolerance on a bound is a whole unit of
    /// the row. With 1e-7 more on its bound the column of the first gives one and a half in place of a half, and that of the
    /// second takes one back at s = −1e-7. The rule for incumbents admits both points, and their rows are held.
    @Test func theToleranceOnABoundGivesTheRowLessThanHalfAStep() {
        let cases: [(row: [Double], side: Double, most: Double, wrong: [Double], right: [Double])] = [
            ([200_000_004, 600_000_006, 300_000_005, -1e7], 3_000_000_043, 5e-8, [3, 2, 4, 1e-7], [4, 1, 4, 0]),
            ([600_000_004, 900_000_006, 600_000_005, 1e7], 4_200_000_027, 0.5, [1, 4, 0, -1e-7], [2, 3, 0, 0.5]),
        ]
        for (row, side, most, wrong, right) in cases {
            let lp = Self.lp(row, -.infinity, side, low: [0, 0, 0, 0], high: [4, 4, 4, most], integers: 3)
            #expect(IncumbentRule.admits(wrong, on: lp, feasibility: 1e-7), "the premise: \(wrong)")
            #expect(!IncumbentRule.takes(wrong, on: lp, feasibility: 1e-7), "\(wrong)")
            #expect(IncumbentRule.takes(right, on: lp, feasibility: 1e-7), "\(right)")
        }
        #expect(ContinuousPart.given(by: 1, forgiven: 1e-6) { 0.49 } == 0.49)
        #expect(ContinuousPart.given(by: 1, forgiven: 1e-6) { 1e-9 } == 1e-6)
    }

    /// Healthy: a bound is read as the rule for incumbents reads it where that is no step of the row: beside small
    /// coefficients, in a row whose steps are larger, and in one that has none. And a value that an engine left beyond its
    /// bound is no matter where the whole values have a completion.
    @Test func aBoundIsReadAsTheRuleReadsItWhereThatIsNoStep() {
        #expect(ContinuousPart.given(by: 1e-6, forgiven: 1e-6) { 1e-9 } == 1e-6)
        #expect(ContinuousPart.given(by: 1, forgiven: 1e-6) { 0.49e6 } == 1)
        #expect(ContinuousPart.given(by: 1, forgiven: 1e-6) { nil } == 1)
        // 3·10⁶x + 10⁷s ≤ 3·10⁶ − 0.9 at x = 1: s = −0.9e-7 holds it, and whole values move the row by 3·10⁶.
        let wide = Self.lp([3e6, 1e7], -.infinity, 3e6 - 0.9, low: [0, 0], high: [4, 1], integers: 1)
        #expect(IncumbentRule.takes([1, -0.9e-7], on: wide, feasibility: 1e-7))
        // The same without a common step: 3000000.123456789 is no whole number at any power of ten up to 10⁶.
        let uneven = Self.lp([3_000_000.123456789, 1e7], -.infinity, 3_000_000.123456789 - 0.9, low: [0, 0], high: [4, 1], integers: 1)
        #expect(IncumbentRule.takes([1, -0.9e-7], on: uneven, feasibility: 1e-7))
        // 3x + 10⁷s ≤ 3 at x = 1 with s = −1e-7, which is one unit inside the row: s = 0 is the completion.
        let held = Self.lp([3, 1e7], -.infinity, 3, low: [0, 0], high: [4, 1], integers: 1)
        #expect(IncumbentRule.takes([1, -1e-7], on: held, feasibility: 1e-7))
        #expect(!IncumbentRule.takes([1, 1e-3], on: held, feasibility: 1e-7))
    }

    /// Healthy, on the family of the review of row TRE-01.3 (`ReviewTRE01Step3.planted`): points whose continuous values
    /// stand 0.9e-7 beyond their bounds and whose rows are held within as much, with coefficients of 1e-3 to 10⁷. The rule for
    /// incumbents admits them, and no row refuses their whole values. With a bound read so that it gives a row no more than its
    /// side forgives, 1e-6, 158 of 6,000 searches on the first 3,000 models had another answer than before the repair, most
    /// of them `.infeasible`; as it is read now none has.
    @Test func aPointWithinTheToleranceIsNoPointWithoutACompletion() {
        var (refused, beyond): ([UInt64], Int) = ([], 0)
        for seed in 0..<UInt64(5_000) {
            let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            guard lp.hasIntegerColumns, IncumbentRule.admits(point, on: lp, feasibility: 1e-7) else { continue }
            if (0..<lp.n).contains(where: { point[$0] < lp.xl[$0] || point[$0] > lp.xu[$0] }) { beyond += 1 }
            if !IncumbentRule.takes(point, on: lp, feasibility: 1e-7) { refused.append(seed) }
        }
        #expect(beyond >= 1_500, "the premise: \(beyond)")
        #expect(refused.isEmpty, "\(refused.count): \(refused.prefix(8))")
    }

    // MARK: - No multiple between the sides (`IntegerRow.refusesEveryActivity`)

    /// 10¹⁰x − 10¹⁰y + s = 1 with s up to ½ asks for a multiple of 10¹⁰ between ½ and 1, and has none. An engine holds the
    /// row at every x = y, a thousand points or endlessly many, and one division says it at the first of them. With s up
    /// to 1 every x = y is a point.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func aRowWithoutAMultipleBetweenItsMovedSidesIsAnsweredAtOnce(_ way: SearchWay) async throws {
        for (from, to) in [(0.0, 1000.0), (0, .infinity), (1e5, 1.01e5), (1e5, .infinity)] {
            for (most, isEmpty) in [(0.5, true), (1.0, false)] {
                let lp = denseMIP(
                    c: [1, 0, 0], rows: [[1e10, -1e10, 1]], rl: [1], ru: [1], xl: [from, from, 0], xu: [to, to, most], integer: [0, 1])
                let answer = try await Self.solve(lp, way, limit: 20)
                if isEmpty {
                    #expect(answer.status == .infeasible, "\(from)…\(to): \(answer.status) at \(answer.primal ?? [])")
                } else {
                    #expect(answer.status == .optimal && answer.objectiveValue == from, "\(from)…\(to): \(answer.status) \(answer.objectiveValue ?? .nan)")
                }
            }
        }
    }

    /// `IntegerRow.refusesEveryActivity` with continuous columns against every whole point of small boxes: where it
    /// speaks, no whole values have a completion. 6,000 rows of whole numbers and decimals with a side beside a sum by up
    /// to twice what the continuous columns can add.
    @Test func whereARowSpeaksOfItsMultiplesNoWholeValuesHaveACompletion() {
        var rng = SeededGenerator(seed: 0x3D19_0003)
        var (spoke, wrong, missed) = (0, 0, 0)
        for _ in 0..<6_000 {
            let digits = [1.0, 1, 10, 100][rng.integer(in: 0...3)]
            let step = Double(rng.integer(in: 1...40))
            let whole = (0..<2).map { _ in Double(rng.integer(in: 1...9)) * step / digits * (rng.chance(0.4) ? -1 : 1) }
            let range = [0.05, 0.3, 1.0][rng.integer(in: 0...2)] * step / digits
            let weight = rng.chance(0.5) ? 1.0 : -2
            let side = zip(whole, [2.0, 3]).reduce(0) { $0 + $1.0 * $1.1 } + 2 * range * (2 * rng.uniform() - 1)
            let lp = Self.lp(whole + [weight], side, side, low: [0, 0, 0], high: [5, 5, range], integers: 2)
            guard let row = IntegerRow(mixed: 0, of: lp, isInteger: lp.integerMask(), feasibility: 1e-7) else { continue }
            let says = row.refusesEveryActivity(upTo: whole.reduce(0) { $0 + 5 * abs($1) }, on: lp, feasibility: 1e-7)
            var isTaken = false
            for x in 0...5 { for y in 0...5 {
                let point = [Double(x), Double(y), 0]
                if IncumbentRule.refusingIntegerRows(of: lp, at: point, feasibility: 1e-7, onlyMixed: true).isEmpty { isTaken = true }
            } }
            if says { spoke += 1 }
            if says, isTaken { wrong += 1 }
            if !says, !isTaken { missed += 1 }
        }
        Self.note("multiples: spoke \(spoke), wrong \(wrong), silent on an empty box \(missed)")
        #expect(spoke >= 500, "the premise: \(spoke)")
        #expect(wrong == 0, "\(wrong) wrong")
    }

    // MARK: - Continuous values that leave a row open (`TreeSearch.uncompletedRows`, `completion`)

    /// The defect, model 68 of the finding: at (2, 2, 4) the row asks for s = 2, which costs 0.02. The node LP has s = 0
    /// there, 2 units beyond a side of 2.6·10¹³, and the rule for incumbents allows 57. No incumbent of the search is
    /// worth more than the optimum, 25.98.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func noIncumbentIsWorthMoreThanItsWholeValuesAllow(_ way: SearchWay) async throws {
        let model = MixedRowsModel(
            row: [4_000_000_000_004, 5_000_000_000_005, 2_000_000_000_002], weights: [-1], most: [3], lower: -.infinity,
            upper: 26_000_000_000_024, cost: [3, 4, 3], gains: [-0.01])
        #expect(IncumbentRule.admits([2, 2, 4, 0], on: model.lp, feasibility: 1e-7), "the premise")
        let answer = try await Self.solve(model.lp, way)
        #expect(model.fault(status: answer.status, objective: answer.objectiveValue, point: answer.primal) == nil)
        let best = answer.incumbentHistory.map(\.objective).max() ?? .nan
        #expect(abs(best - 25.98) <= 1e-6, "\(answer.incumbentHistory)")
    }

    /// Healthy: the values of continuous columns are an engine's, and it may miss the row by what a value 1e-6 off is worth
    /// there, or by what the rule for incumbents allows for the size of their terms; a point that holds its rows is none of
    /// these; and a row that only continuous columns have, or only integer ones, is not asked. Points that miss a row by up
    /// to 2.6e-7 of the largest coefficient of a continuous column are optima of `SearchRepair4Tests`, `SearchRepair6Tests`
    /// and `ReviewTRE02GroupFindingTests`, which the search takes as the final check does and HiGHS returns.
    @Test func continuousValuesWithinAnEnginesErrorAreLeftAlone() {
        func side(_ row: [Double], _ upper: Double, _ point: [Double], integers: Int) -> Double? {
            let lp = Self.lp(row, -.infinity, upper, low: row.map { _ in 0 }, high: row.map { _ in 1e12 }, integers: integers)
            return IntegerRow(mixed: 0, of: lp, isInteger: lp.integerMask(), feasibility: 1e-7)?
                .side(on: lp, leftOpenBy: point, asRead: false, feasibility: 1e-7)
        }
        #expect(side([3, 1], 1e10, [1, 1e10 - 3 + 0.01], integers: 1) == nil)
        #expect(side([3, 1], 1e10, [1, 1e10 - 3 + 0.1], integers: 1) == 1)
        #expect(side([3, 1], 10, [1, 7], integers: 1) == nil)
        #expect(side([3, 1], 10, [1, 7 + 5e-7], integers: 1) == nil)
        #expect(side([3, 1], 10, [1, 7 + 5e-6], integers: 1) == 1)
        #expect(side([3, 1000], 1e4, [1, 9.997 + 2.6e-7], integers: 1) == nil)
        #expect(side([3, 1000], 1e4, [1, 9.997 + 2e-6], integers: 1) == 1)
        // The row of model 68: beside whole terms of 10¹³ two units are two units.
        #expect(side([4_000_000_000_004, 5_000_000_000_005, 2_000_000_000_002, -1], 26_000_000_000_024, [2, 2, 4, 0], integers: 3) == 1)
        #expect(side([4_000_000_000_004, 5_000_000_000_005, 2_000_000_000_002, -1], 26_000_000_000_024, [2, 2, 4, 2], integers: 3) == nil)
        #expect(side([3, 1], 10, [1, 9], integers: 2) == nil)
        #expect(side([3, 1], 10, [1, 9], integers: 0) == nil)
    }

    /// Two rows that each have a completion at the same whole values, and no common one: x + s ≤ 1 needs s = 0 at x = 1
    /// and 2x − s ≤ 1 needs s = 1, beside large terms that hide it. Only the LP in the continuous columns says so.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func aPointWhoseRowsHaveNoCommonCompletionIsNoPoint(_ way: SearchWay) async throws {
        // At y = 1 the first row is x + s ≤ 1 and the second 2x − s ≤ 1. y = 0 is worth less than x = 0 there.
        let lp = denseMIP(
            c: [3, 10, 0], rows: [[1, 1e12, 1], [2, 1e12, -1]], rl: [-.infinity, -.infinity], ru: [1e12 + 1, 1e12 + 1],
            xu: [1, 1, 1], integer: [0, 1], sense: .maximize)
        let answer = try await Self.solve(lp, way)
        #expect(
            answer.status == .optimal && answer.objectiveValue == 10,
            "\(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? [])")
    }

    /// Healthy, the corrected twin of `ReviewSPX01GroupSearchConfirmationTests`
    /// `.theSearchesOfTheSmallModelsAreThoseBeforeTheGroup`, whose digest and counts hold the searches of "mixed 58" with the
    /// default cuts as they were: two nodes with either engine. The root's point misses a row by more than an engine's error
    /// in its continuous columns. It is completed now instead of refused, and the search ends there, at 89.90398834837 where
    /// it was 89.90398837934, inside the gap. The other 2,638 searches are what they were.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRootPointThatIsCompletedEndsTheSearchOnTheListedOptimum(_ method: Simplex.Method) async throws {
        typealias M = ReviewSPX01GroupSearchModel
        let lp = M.model("mixed", 58)
        let listed = try #require(try await M.listed(lp))
        let answer = try await M.search(lp, method, cuts: true)
        #expect(
            answer.status == "optimal" && abs((answer.objective ?? .nan) - listed) <= 1e-6 * max(1, abs(listed)),
            "\(answer.line), listed \(listed)")
        #expect(answer.nodes == 1, "\(answer.nodes) nodes")
    }

    // MARK: - The terms of decided columns in the sides (`CompiledLP.withWholeTermsInTheSides`)

    /// A problem and the same with the terms of its fixed integer columns in the sides have the same points: 2,000 pairs,
    /// at points that keep the fixed values. Rows without continuous columns stay, and so does every column.
    @Test func termsInTheSidesChangeNoPoint() {
        var rng = SeededGenerator(seed: 0x3D19_0002)
        var (moved, held, wrong) = (0, 0, 0)
        for _ in 0..<2_000 {
            let n = rng.integer(in: 3...6)
            let integers = rng.integer(in: 1...(n - 1))
            let rows = (0..<rng.integer(in: 1...4)).map { _ in
                (0..<n).map { _ in rng.chance(0.3) ? 0 : Double(rng.integer(in: -9...9)) * [1, 1e6, 1e11][rng.integer(in: 0...2)] }
            }
            let value = (0..<n).map { _ in Double(rng.integer(in: 0...4)) }
            let isFixed = (0..<n).map { $0 < integers && rng.chance(0.7) }
            let activity = rows.map { zip($0, value).reduce(0) { $0 + $1.0 * $1.1 } }
            let lp = denseMIP(
                c: value.map { _ in 1 }, rows: rows, rl: activity.map { $0 - Double(rng.integer(in: 0...2)) },
                ru: activity.map { $0 + Double(rng.integer(in: 0...2)) }, xl: zip(value, isFixed).map { $1 ? $0 : 0 },
                xu: zip(value, isFixed).map { $1 ? $0 : 5 }, integer: Array(0..<integers))
            let own = lp.withWholeTermsInTheSides()
            if own.nnz < lp.nnz { moved += 1 }
            var point = value
            for j in 0..<n where !isFixed[j] && rng.chance(0.5) { point[j] = Double(rng.integer(in: 0...5)) }
            func holds(_ problem: CompiledLP) -> [Bool] {
                zip(problem.a.multiply(point), zip(problem.rl, problem.ru)).map { $0 >= $1.0 && $0 <= $1.1 }
            }
            if holds(lp).allSatisfy({ $0 }) { held += 1 }
            if holds(lp) != holds(own) || own.n != lp.n || own.m != lp.m || own.c != lp.c || own.xl != lp.xl { wrong += 1 }
            for i in 0..<lp.m where (integers..<n).allSatisfy({ rows[i][$0] == 0 }) {
                if own.rl[i] != lp.rl[i] || own.ru[i] != lp.ru[i] { wrong += 1 }
            }
        }
        #expect(moved >= 800 && held >= 150, "the premise: \(moved), \(held)")
        #expect(wrong == 0, "\(wrong) of 2000")
    }
}

/// Findings met in the repair of 2026-12-24, in older code, as bare failing tests.
@Suite struct MixedRowsRepairFindingTests {
    /// **Low: the right point without its proof.** All costs are whole numbers, so with the incumbent 64 the search looks for
    /// 65, and its cutoff is 65 less one part in a billion. A node whose LP is worth 65.0000000002 is not below that cutoff, but the
    /// dual simplex method, which stops where its own objective reaches the cutoff within its tolerance, calls it cut off.
    /// `TreeSearch.solveAndExpand` then has a checked bound that does not reach the cutoff (`reaches`), and is not below it
    /// by more than an objective may be off (`FinalCheck.isBelow`): the node is closed with the bound 65 and never solved
    /// whole, and the search ends `.feasible(stoppedBy: .searchExhausted)`, 64 with the bound 65.
    ///
    /// Model 552 of `MixedRowsRepairTests`. Before the repair the answer to it was `.optimal` 65, at a point 1.5 beyond the
    /// side. What should hold: a node that is closed without its cutoff is solved whole first.
    @Test func aNodeWithTheValueOfTheNextStepIsNoLeafWithoutAProof() async throws {
        let model = MixedRowsModel.seeded(552)
        let answer = try await MixedRowsRepairTests.solve(model.lp, SearchWay(method: .dual, threads: 1))
        #expect(answer.objectiveValue == 64, "the premise: \(answer.objectiveValue ?? .nan)")
        #expect(answer.status == .optimal, "\(answer.status), bound \(answer.bound ?? .nan)")
    }

    /// **Medium: four models of `SharedRowsModel` on which the search ends without the optimum, and says so.** With `.reduce`
    /// 674 answers 43 where the optimum is 36, at a point 2 units beyond a side: the reduced problem has no completion of the
    /// leaf's whole values to offer (`Completion.open`), and the point is taken by the final check's rule. 1569 and 2206 with
    /// `.reduce` answer 2 and 25 where the optima are 4.6 and 31, and 1928, whose best point asks for a continuous value of
    /// 1.9·10¹³, 48 for 54 on every way. All end `.feasible(stoppedBy: .searchExhausted)`, before the repair as after it but for
    /// 2206 and 1928, which ended `.optimal` at 34 and 45. What should hold: the optimum.
    @Test(arguments: [674, 1569, 1928, 2206])
    func aReducedSearchEndsOnTheOptimumOfRowsThatShareTheirColumns(_ index: Int) async throws {
        let model = SharedRowsModel.seeded(index)
        let answer = try await MixedRowsRepairTests.solve(model.lp, SearchWay(method: .dual, threads: 1, reduces: true))
        let optimum = try #require(model.enumerated())
        #expect(
            abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6 * optimum,
            "\(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? []), the optimum is \(optimum)")
    }

    /// **Low: the optimum without its proof at a gap of a millionth.** Two models of `SharedRowsModel` with sides of 10¹² that ended
    /// `.optimal` before the repair and end `.feasible(stoppedBy: .searchExhausted)` after it, with the right value: 736 with the primal
    /// simplex method and `.reduce`, 11 with the bound 11.00031, and 1407 with the dual one, 19.6666667 with the bound
    /// 19.6667060. The default gap is wider than that. What should hold: the proof that the search had.
    @Test(arguments: [(736, Simplex.Method.primal, true), (1407, .dual, false), (1407, .dual, true)])
    func rowsThatShareTheirColumnsKeepTheProofOfTheirOptimum(_ index: Int, _ method: Simplex.Method, _ reduces: Bool) async throws {
        let model = SharedRowsModel.seeded(index)
        let answer = try await MixedRowsRepairTests.solve(model.lp, SearchWay(method: method, threads: 1, reduces: reduces))
        let optimum = try #require(model.enumerated())
        #expect(
            abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6 * optimum,
            "the premise: \(answer.objectiveValue ?? .nan), the optimum is \(optimum)")
        #expect(answer.status == .optimal, "\(answer.status), bound \(answer.bound ?? .nan)")
    }
}
