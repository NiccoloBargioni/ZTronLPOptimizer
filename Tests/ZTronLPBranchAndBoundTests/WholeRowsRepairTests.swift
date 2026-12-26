import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The repair of 2026-12-24 for the finding "`.optimal` at a point whole units beyond a side of a row"
// (`WholeNumbersRowFindingTests`, specification v0.2 §13.17 item 91): on a row all of whose
// columns are integer columns no path of the search takes a point beyond what the rule for
// incumbents allows there, and that rule allows for rounding only what the sum can round by.

/// A sum of doubles without rounding (Shewchuk's expansions: the parts do not overlap and grow in
/// size, so the last one has the sign of the sum).
struct WholeRowsSum {
    private var parts: [Double] = []

    mutating func add(_ value: Double) {
        var carried = value
        var next: [Double] = []
        for part in parts {
            let sum = carried + part
            let shadow = sum - carried
            let error = (carried - (sum - shadow)) + (part - shadow)
            if error != 0 { next.append(error) }
            carried = sum
        }
        if carried != 0 { next.append(carried) }
        parts = next
    }

    mutating func add(_ a: Double, times x: Double) {
        let product = a * x
        add((-product).addingProduct(a, x))
        add(product)
    }

    /// The sum, off by its own last places alone.
    var value: Double { parts.reduce(0, +) }
}

/// A small model with integer columns, and what an answer to it is held against.
struct WholeRowsModel: Sendable, CustomStringConvertible {
    var rows: [[Double]]
    /// The sides of the rows; −∞ and ∞ where a row has none.
    var lower: [Double]
    var upper: [Double]
    var low: [Int]
    var high: [Int]
    var cost: [Int]
    var maximize: Bool

    var lp: CompiledLP {
        let n = cost.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for j in 0..<n where row[j] != 0 { entries.append((i, j, row[j])) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: cost.map { maximize ? -Double($0) : Double($0) },
            sense: maximize ? .maximize : .minimize, xl: low.map(Double.init), xu: high.map(Double.init), rl: lower,
            ru: upper, integerColumns: (0..<n).map { Int32($0) })
    }

    /// By how much `point` misses row `i`, without rounding but for the last places of the result.
    func miss(of point: [Int], row i: Int) -> Double {
        func beyond(_ side: Double, _ sign: Double) -> Double {
            guard side.isFinite else { return 0 }
            var sum = WholeRowsSum()
            for (a, x) in zip(rows[i], point) { sum.add(sign * a, times: Double(x)) }
            sum.add(-sign * side)
            return sum.value
        }
        return max(0, beyond(upper[i], 1), beyond(lower[i], -1))
    }

    /// What the rule for incumbents may let a whole point miss row `i` by, at most: its absolute part, 1e-6 in the
    /// row's own units (until 2026-12-24 1e-7, and with ten thousand units in the last place of the activity up to 1e-6);
    /// two units in the last place of the activity, for a side that was computed; and twice what the sum of its terms
    /// can round by, which is nothing where they are whole and add up to less than 2⁵³.
    func allowance(at point: [Int], row i: Int) -> Double {
        let terms = zip(rows[i], point).map { $0 * Double($1) }
        let size = terms.reduce(0) { $0 + abs($1) }
        let isWhole = rows[i].allSatisfy { $0 == $0.rounded() }
        let tolerance = 1e-6 * min(1, rows[i].map(abs).max() ?? 0)
        let computed = min(2 * Double.ulpOfOne * abs(terms.reduce(0, +)), 0.5)
        let isExact = isWhole && size < 9_007_199_254_740_992
        return max(tolerance, computed) + (isExact ? 0 : 2 * Double(rows[i].count + 4) * (Double.ulpOfOne / 2) * size)
    }

    /// The best objective over the points of the box that miss no row (`strict`), and over those that miss
    /// none by more than `allowance` (`within`); `nil` where there is no such point.
    func enumerated() -> (strict: Int?, within: Int?) {
        var (strict, within): (Int?, Int?) = (nil, nil)
        var point = low
        func better(_ value: Int, than held: Int?) -> Bool { held.map { maximize ? value > $0 : value < $0 } ?? true }
        while true {
            let value = zip(cost, point).reduce(0) { $0 + $1.0 * $1.1 }
            if better(value, than: strict) || better(value, than: within) {
                let misses = rows.indices.map { miss(of: point, row: $0) }
                if misses.allSatisfy({ $0 == 0 }), better(value, than: strict) { strict = value }
                if zip(rows.indices, misses).allSatisfy({ $1 <= allowance(at: point, row: $0) }), better(value, than: within) {
                    within = value
                }
            }
            guard let j = point.indices.last(where: { point[$0] < high[$0] }) else { return (strict, within) }
            point[j] += 1
            for k in point.indices where k > j { point[k] = low[k] }
        }
    }

    /// What is wrong with an answer to this model; `nil` when nothing is.
    func fault(status: SolveStatus, objective: Double?, point: [Double]?, optimum: (strict: Int?, within: Int?)) -> String? {
        if status == .infeasible { return optimum.strict.map { "infeasible, the optimum is \($0)" } }
        guard status == .optimal, let objective, let point else { return "\(status), the optimum is \(optimum)" }
        let whole = point.map { Int($0.rounded()) }
        for i in rows.indices where miss(of: whole, row: i) > allowance(at: whole, row: i) {
            return "optimal \(objective) at \(whole), \(miss(of: whole, row: i)) beyond a side of row \(i); the optimum is \(optimum)"
        }
        guard let within = optimum.within else { return "optimal \(objective) at \(whole), and there is no point" }
        // A point that misses a row by less than the allowance may be taken or not.
        let worst = Double(optimum.strict ?? within)
        let isRight = maximize ? objective >= worst && objective <= Double(within) : objective <= worst && objective >= Double(within)
        return isRight ? nil : "optimal \(objective) at \(whole), the optimum is \(optimum)"
    }

    var description: String {
        func sum(_ values: [Double]) -> String {
            values.enumerated().filter { $0.element != 0 }.map { "\($0.element < 0 ? "-" : "+") \(abs($0.element)) x\($0.offset)" }
                .joined(separator: " ")
        }
        var text = (maximize ? "Maximize" : "Minimize") + "| obj: \(sum(cost.map(Double.init)))|Subject To"
        for i in rows.indices {
            if lower[i] == upper[i] {
                text += "| r\(i): \(sum(rows[i])) = \(lower[i])"
            } else {
                if lower[i].isFinite { text += "| r\(i): \(sum(rows[i])) >= \(lower[i])" }
                if upper[i].isFinite { text += "| r\(i): \(sum(rows[i])) <= \(upper[i])" }
            }
        }
        text += "|Bounds" + cost.indices.map { "| \(low[$0]) <= x\($0) <= \(high[$0])" }.joined()
        return text + "|General| " + cost.indices.map { "x\($0)" }.joined(separator: " ") + "|End"
    }

    /// Model `index` of a family: three to five integer columns, one or two rows, coefficients of one
    /// size between 1 and 1e12, whole or with fractions; each side is the activity of a point of
    /// the box, or short of it by whole units, or by a fraction from 1e-8 up; `≤`, `≥` and `=`.
    static func seeded(_ index: Int) -> WholeRowsModel {
        var rng = SeededGenerator(seed: 0x57E9_1000 + UInt64(index))
        let n = rng.integer(in: 3...5)
        let low = (0..<n).map { _ in rng.chance(0.7) ? 0 : rng.integer(in: -2...1) }
        let high = low.map { $0 + rng.integer(in: 2...4) }
        let power = rng.integer(in: 0...12)
        let size = (0..<power).reduce(1.0) { value, _ in value * 10 }
        let hasFractions = rng.chance(0.4)
        let hasNegatives = rng.chance(0.3)
        var (rows, lower, upper): ([[Double]], [Double], [Double]) = ([], [], [])
        for _ in 0..<rng.integer(in: 1...2) {
            let row = (0..<n).map { _ -> Double in
                var a = Double(rng.integer(in: 1...9)) * size + (power > 0 ? Double(rng.integer(in: 0...9)) : 0)
                if hasFractions { a += Double(rng.integer(in: 1...999)) / 1000 }
                return hasNegatives && rng.chance(0.4) ? -a : a
            }
            let point = (0..<n).map { rng.integer(in: low[$0]...high[$0]) }
            var activity = WholeRowsSum()
            for (a, x) in zip(row, point) { activity.add(a, times: Double(x)) }
            let short: Double
            switch rng.integer(in: 0...3) {
            case 0: short = 0
            case 1: short = Double(rng.integer(in: 1...5))
            case 2: short = Double(rng.integer(in: 1...9)) * [1e-1, 1e-2, 1e-3, 1e-4][rng.integer(in: 0...3)]
            default: short = Double(rng.integer(in: 1...9)) * [1e-5, 1e-6, 1e-7, 1e-8][rng.integer(in: 0...3)]
            }
            rows.append(row)
            switch rng.integer(in: 0...9) {
            case 0...3: activity.add(-short); lower.append(-.infinity); upper.append(activity.value)
            case 4...7: activity.add(short); lower.append(activity.value); upper.append(.infinity)
            default:
                if rng.chance(0.3) { activity.add(short) }
                lower.append(activity.value)
                upper.append(activity.value)
            }
        }
        let cost = (0..<n).map { _ in rng.integer(in: 1...9) * (rng.chance(0.15) ? -1 : 1) }
        return WholeRowsModel(rows: rows, lower: lower, upper: upper, low: low, high: high, cost: cost, maximize: rng.chance(0.5))
    }
}

/// Three integer columns and a continuous one, s, in one row of large whole coefficients. The
/// optimum follows from the enumeration of the integer columns: at each of their points the best s
/// is known.
struct MixedRowModel: Sendable, CustomStringConvertible {
    var row: [Int]
    /// The coefficient of s in the row; negative where s gives the row room.
    var weight: Double
    var side: Int
    var most: Double
    var cost: [Int]
    /// What a unit of s adds to the objective, which is maximized.
    var gain: Double

    var lp: CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 1, cols: 4, row.indices.map { (row: 0, col: $0, value: Double(row[$0])) } + [(row: 0, col: 3, value: weight)]),
            c: cost.map { -Double($0) } + [-gain], sense: .maximize, xl: [0, 0, 0, 0], xu: [4, 4, 4, most],
            rl: [-.infinity], ru: [Double(side)], integerColumns: [0, 1, 2])
    }

    /// The largest objective over the points that hold the row, and the point.
    func enumerated() -> (value: Double, point: [Double])? {
        var best: (value: Double, point: [Double])?
        for x in 0...4 { for y in 0...4 { for z in 0...4 {
            // What the integer columns leave of the side, a whole number that a double holds.
            let room = Double(side - row[0] * x - row[1] * y - row[2] * z)
            let s: Double
            if weight < 0 {
                let least = max(0, -room / -weight)
                guard least <= most else { continue }
                s = gain > 0 ? most : least
            } else {
                guard room >= 0 else { continue }
                s = gain > 0 ? min(most, room / weight) : 0
            }
            let value = Double(cost[0] * x + cost[1] * y + cost[2] * z) + gain * s
            if value > (best?.value ?? -.infinity) { best = (value, [Double(x), Double(y), Double(z), s]) }
        } } }
        return best
    }

    /// By how much `point` misses the row.
    func miss(of point: [Double]) -> Double {
        var sum = WholeRowsSum()
        for (a, x) in zip(row, point) { sum.add(Double(a), times: x) }
        sum.add(weight, times: point[3])
        sum.add(-Double(side))
        return max(0, sum.value)
    }

    var description: String {
        func sum(_ values: [Double], _ last: Double) -> String {
            (values + [last]).enumerated().filter { $0.element != 0 }
                .map { "\($0.element < 0 ? "-" : "+") \(abs($0.element)) \($0.offset < 3 ? "x\($0.offset)" : "s")" }.joined(separator: " ")
        }
        return "Maximize| obj: \(sum(cost.map(Double.init), gain))|Subject To| r0: \(sum(row.map(Double.init), weight)) <= \(side)"
            + "|Bounds| 0 <= x0 <= 4| 0 <= x1 <= 4| 0 <= x2 <= 4| 0 <= s <= \(most)|General| x0 x1 x2|End"
    }

    /// Model `index`: coefficients of 1e7 to 1e12, a side one to five units short of a point that the
    /// costs prefer, and s with the coefficient ±1 or ±1e7. With the minus s gives the row room, in half
    /// of those models enough for the missing units and in the others less than one.
    static func seeded(_ index: Int) -> MixedRowModel {
        var rng = SeededGenerator(seed: 0x57E9_3000 + UInt64(index))
        let size = [10_000_000, 100_000_000, 1_000_000_000, 10_000_000_000, 1_000_000_000_000][rng.integer(in: 0...4)]
        let row = (0..<3).map { _ in rng.integer(in: 1...9) * size + rng.integer(in: 1...9) }
        let cost = (0..<3).map { _ in rng.integer(in: 1...9) }
        let short = rng.integer(in: 1...5)
        let side = (0..<3).reduce(0) { $0 + row[$1] * rng.integer(in: 1...4) } - short
        let weight = rng.chance(0.5) ? 1.0 : 1e7
        let givesRoom = rng.chance(0.67)
        let isEnough = rng.chance(0.5)
        let most = givesRoom ? (isEnough ? Double(short + 1) : 0.5) / weight : 0.5
        let gain = givesRoom ? -[0, 0.01, 0.5][rng.integer(in: 0...2)] : [0, 0.01, 0.5][rng.integer(in: 0...2)]
        return MixedRowModel(row: row, weight: givesRoom ? -weight : weight, side: side, most: most, cost: cost, gain: gain)
    }
}

/// A way to run the search.
struct SearchWay: Sendable, CustomTestStringConvertible {
    var method: Simplex.Method
    var threads: Int
    var reduces = false
    var testDescription: String { "\(method), \(threads) thread\(threads == 1 ? "" : "s")\(reduces ? ", presolve: .reduce" : "")" }

    static let alone = [
        SearchWay(method: .primal, threads: 1), SearchWay(method: .dual, threads: 1), SearchWay(method: .primal, threads: 3),
        SearchWay(method: .dual, threads: 3),
    ]
    static let reducing = [SearchWay(method: .primal, threads: 1, reduces: true), SearchWay(method: .dual, threads: 3, reduces: true)]

    func solve(_ lp: CompiledLP, search: SearchOptions = .none) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = threads
        context.timeLimit = 120
        return try await BranchAndBound(
            engine: Simplex(method), presolve: reduces ? .reduce : .boundsOnly, search: search, deterministic: threads == 1
        ).solve(lp, context: context)
    }
}

@Suite struct WholeRowsRepairTests {
    /// Prints a measurement where the environment has `WHOLE_ROWS_PRINT`.
    static func note(_ text: @autoclosure () -> String) {
        if ProcessInfo.processInfo.environment["WHOLE_ROWS_PRINT"] != nil { print("WHOLE_ROWS " + text()) }
    }

    /// 600 seeded models with one or two rows of integer columns against their enumeration. 62 to 66 of
    /// them had a wrong answer before the repair, whichever way of these, most of them `.optimal` at a
    /// point 1 to 54 units beyond a side.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func onSeededWholeRowsTheSearchFindsTheEnumeratedOptimum(_ way: SearchWay) async throws {
        try await Self.expectTheEnumeratedOptima(way, models: 600)
    }

    /// The same with the search options that prove nodes empty: what they take is taken from the points
    /// that the search lets pass, and a leaf that a row refuses is searched again without the pool first.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func withPropagationAndDualProofsTheSearchFindsTheEnumeratedOptimum(_ method: Simplex.Method) async throws {
        try await Self.expectTheEnumeratedOptima(
            SearchWay(method: method, threads: 1), search: SearchOptions(nodePropagation: true, dualProofs: true), models: 300)
    }

    static func expectTheEnumeratedOptima(_ way: SearchWay, search: SearchOptions = .none, models: Int) async throws {
        var wrong: [String] = []
        var nodes = 0
        for index in 0..<models {
            let model = WholeRowsModel.seeded(index)
            let answer = try await way.solve(model.lp, search: search)
            nodes += answer.nodesProcessed
            if let fault = model.fault(
                status: answer.status, objective: answer.objectiveValue, point: answer.primal, optimum: model.enumerated()) {
                wrong.append("\(index): \(fault)")
                note("fault, \(way.testDescription), \(index): \(fault) MODEL \(model)")
            }
        }
        note("\(models) models, \(way.testDescription)\(search == .none ? "" : ", with options"): \(nodes) nodes, \(wrong.count) wrong")
        #expect(wrong.isEmpty, "\(wrong.count) of \(models): \(wrong.prefix(4))")
    }

    // MARK: A leaf that a row refuses

    /// Every point with x + y + z = 4 is 4 to 12 units beyond the side, which a node LP does not see (it
    /// holds the row to 10 units), and there are fifteen of them: a leaf is split until the row is
    /// decided. The optimum is 3, for the `≥` row 5, in columns without an upper bound too, and no
    /// point holds the equation. No leaf is left unresolved, which each of the statuses says.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func aLeafThatARowRefusesIsSplitUntilTheRowIsDecided(_ way: SearchWay) async throws {
        let row = [100_000_001.0, 100_000_002, 100_000_003]
        func lp(_ lower: Double, _ upper: Double, maximize: Bool, high: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 3, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
                c: [Double](repeating: maximize ? -1 : 1, count: 3), sense: maximize ? .maximize : .minimize, xl: [0, 0, 0],
                xu: [high, high, high], rl: [lower], ru: [upper], integerColumns: [0, 1, 2])
        }
        for high in [4, Double.infinity] {
            let most = try await way.solve(lp(-.infinity, 4e8, maximize: true, high: high))
            let least = try await way.solve(lp(4e8 + 13, .infinity, maximize: false, high: high))
            Self.note("split, \(way.testDescription), up to \(high): \(most.nodesProcessed) and \(least.nodesProcessed) nodes")
            #expect(most.status == .optimal && most.objectiveValue == 3, "\(most.status) \(most.objectiveValue ?? .nan) at \(most.primal ?? [])")
            #expect(least.status == .optimal && least.objectiveValue == 5, "\(least.status) \(least.objectiveValue ?? .nan) at \(least.primal ?? [])")
            #expect(most.nodesProcessed <= 125 && least.nodesProcessed <= 125, "\(most.nodesProcessed), \(least.nodesProcessed) nodes")
        }
        let none = try await way.solve(lp(4e8, 4e8, maximize: true, high: 4))
        Self.note("split, \(way.testDescription), equation: \(none.nodesProcessed) nodes")
        #expect(none.status == .infeasible && none.nodesProcessed <= 125, "\(none.status), \(none.nodesProcessed) nodes")
    }

    /// What a row costs that many points miss by less than an engine sees. In 1000 (x + y + z) + w over 0…`high`
    /// and w ≤ 5, under 10⁸ (x + y + z) + 3w ≤ 10⁸ · `high` − 1, each of the (high + 1)(high + 2)/2 points with
    /// x + y + z = `high` is beyond the side by a unit or more, and the LP of a leaf holds the row to ten. Each such
    /// point needs a split of its own. On the way that keeps a point a column is split at most twice, above its
    /// value and below it: with four columns that is sixteen nodes for each point at the very most. Measured are three
    /// (181, 666 and 3921 nodes for 66, 231 and 1326 points). HiGHS 1.16.1 has the
    /// optimum in its presolve; without that, at its default tolerances, it takes 9.99999984 for a whole number and
    /// says 10004.99984 where this says 9005.
    @Test(arguments: [10, 20, 50])
    func theNodesGrowWithThePointsThatARowRefuses(_ high: Int) async throws {
        let row = [1e8, 1e8, 1e8, 3]
        let bounds = [high, high, high, 5].map(Double.init)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 4, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
            c: [-1000, -1000, -1000, -1], sense: .maximize, xl: [0, 0, 0, 0], xu: bounds, rl: [-.infinity],
            ru: [1e8 * Double(high) - 1], integerColumns: [0, 1, 2, 3])
        let answer = try await SearchWay(method: .primal, threads: 1).solve(lp)
        let points = (high + 1) * (high + 2) / 2
        Self.note("wide row, up to \(high): \(answer.status) \(answer.objectiveValue ?? .nan), \(answer.nodesProcessed) nodes, \(points) points, \(answer.seconds) s")
        #expect(answer.status == .optimal && answer.objectiveValue == Double(1000 * (high - 1) + 5), "\(answer.status) \(answer.objectiveValue ?? .nan)")
        #expect(answer.nodesProcessed <= 16 * points, "\(answer.nodesProcessed) nodes, \(points) points")
    }

    /// Healthy: the splits of columns with two bounds end by themselves and are not limited, however many they
    /// are. (`aLeafThatARowRefusesIsSplitUntilTheRowIsDecided` has columns without a bound that need a few.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theLimitOnEndlessSplitsLeavesColumnsWithTwoBoundsAlone(_ method: Simplex.Method) async throws {
        var search = BranchAndBound(engine: Simplex(method), deterministic: true)
        search.splitsWithoutEnd = 0
        let finding = WholeNumbersRowFindingTests.model(row: [70_000_005, 80_000_002, 50_000_005], side: 330_000_024, cost: [8, 2, 3])
        let first = try await search.solve(finding)
        #expect(first.status == .optimal && first.objectiveValue == 32, "\(first.status) \(first.objectiveValue ?? .nan)")
        let equation = denseMIP(
            c: [1, 1, 1], rows: [[100_000_001, 100_000_002, 100_000_003]], rl: [4e8], ru: [4e8], xu: [4, 4, 4],
            integer: [0, 1, 2], sense: .maximize)
        let second = try await search.solve(equation)
        #expect(second.status == .infeasible && second.nodesProcessed > 10, "\(second.status), \(second.nodesProcessed) nodes")
    }

    /// The defect, one that the narrower allowance would have brought. 100x + 100y is a multiple of 100, and none is within
    /// the 1e-6 of the rule of 10⁸ − 5e-6: the model has no point. But 10⁶ whole points miss the side by 5e-6, which an
    /// engine does not see, and the search had one after another without an end (met at x + y = 10⁸ − 5e-7, when the rule
    /// allowed 1e-7 there). The same for 37.3x + 37.3y = 373000 − 1e-5. One division says it
    /// (`IntegerRow.refusesEveryActivity`), at the first point that the row refuses. HiGHS 1.16.1 says infeasible for both;
    /// without its presolve it takes a point of the second. (The second row was 0.1x + 0.1y = 10⁴ − 5e-8 until 2026-12-24,
    /// when the rule allowed 3.2e-8 there. HiGHS has 100000 for it, and so has the search since then:
    /// `aSideThatAWholeActivityIsNearKeepsItsPoints`. The rule allows 1e-7 in such a row now, and that is as far as a value
    /// within 1e-6 of a whole number moves it.)
    @Test(arguments: [Simplex.Method.primal, .dual], [MILPPresolve.boundsOnly, .reduce])
    func aSideThatNoWholeActivityIsNearIsAnsweredAtOnce(_ method: Simplex.Method, _ presolve: MILPPresolve) async throws {
        for (weight, side, most) in [(100.0, 100_000_000 - 5e-6, 2e6), (37.3, 373_000 - 1e-5, 2e4)] {
            for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(.integerRows)] {
                let lp = denseMIP(
                    c: [1, 0], rows: [[weight, weight]], rl: [side], ru: [side], xu: [most, most], integer: [0, 1],
                    sense: .maximize)
                var context = SolveContext()
                context.threads = 1
                context.timeLimit = 60
                let answer = try await BranchAndBound(
                    engine: Simplex(method), presolve: presolve, deterministic: true, presolveRules: rules
                ).solve(lp, context: context)
                #expect(
                    answer.status == .infeasible && answer.nodesProcessed <= 10,
                    "\(weight), \(method), \(presolve): \(answer.status), \(answer.nodesProcessed) nodes")
            }
        }
    }

    /// Healthy: a side that lies within the rule's tolerance of a whole activity keeps the points there.
    @Test(arguments: [Simplex.Method.primal, .dual], [MILPPresolve.boundsOnly, .reduce])
    func aSideThatAWholeActivityIsNearKeepsItsPoints(_ method: Simplex.Method, _ presolve: MILPPresolve) async throws {
        // The last two were infeasible until 2026-12-24.
        for (weight, side, most) in [
            (1.0, 100_000_000 - 5e-8, 2e8), (0.1, 10_000 - 5e-9, 2e5), (0.1, 10_000, 2e5), (100.0, 100_000_000 - 5e-7, 2e6),
            (0.1, 10_000 - 5e-8, 2e5),
        ] {
            for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(.integerRows)] {
                let lp = denseMIP(
                    c: [1, 0], rows: [[weight, weight]], rl: [side], ru: [side], xu: [most, most], integer: [0, 1],
                    sense: .maximize)
                var context = SolveContext()
                context.threads = 1
                context.timeLimit = 60
                let answer = try await BranchAndBound(
                    engine: Simplex(method), presolve: presolve, deterministic: true, presolveRules: rules
                ).solve(lp, context: context)
                #expect(
                    answer.status == .optimal && answer.objectiveValue == most / 2,
                    "\(weight), \(method), \(presolve): \(answer.status) \(answer.objectiveValue ?? .nan)")
            }
        }
    }

    /// The defect, one that this repair had brought and repaired in the same pass. 57 parts in a hundred of 10¹⁰ is
    /// 5699999999.999999 as a double multiplies, one unit in the last place below 5.7·10⁹. The row 10⁶x + 10⁶y ≤ 0.57·10¹⁰ has
    /// whole coefficients, so its sum is exact, and a rule that allows for the rounding of the sum alone refused the points
    /// with x + y = 5700, which miss the side by 9.5e-7: the search answered 5699, and the equation had no point. A side that
    /// is no whole number was computed, or typed with decimals, and has a rounding of its own (`IntegerRow.reading`).
    /// HiGHS 1.16.1 says 5700 at its 1e-6, and 5699 at 1e-9 without presolve.
    @Test(arguments: [Simplex.Method.primal, .dual], [MILPPresolve.boundsOnly, .reduce])
    func aSideThatWasComputedKeepsItsPoints(_ method: Simplex.Method, _ presolve: MILPPresolve) async throws {
        let side = 0.57 * 1e10
        #expect(side < 5_700_000_000, "the premise")
        try await Self.expectTheComputedSide(side, weight: 1e6, method, presolve)
    }

    /// Both rows of `aSideThatWasComputedKeepsItsPoints`, `≤` and `=`, with rule M3 of the presolve and without it: x + y =
    /// 5700 is the optimum of each.
    static func expectTheComputedSide(
        _ side: Double, weight: Double, _ method: Simplex.Method, _ presolve: MILPPresolve
    ) async throws {
        for lower in [-Double.infinity, side] {
            for rules in [Presolve.Options.Rules.all, Presolve.Options.Rules.all.subtracting(.integerRows)] {
                let lp = denseMIP(
                    c: [1, 1], rows: [[weight, weight]], rl: [lower], ru: [side], xu: [10_000, 10_000], integer: [0, 1],
                    sense: .maximize)
                var context = SolveContext()
                context.threads = 1
                context.timeLimit = 10
                let answer = try await BranchAndBound(
                    engine: Simplex(method), presolve: presolve, deterministic: true, presolveRules: rules
                ).solve(lp, context: context)
                #expect(
                    answer.status == .optimal && answer.objectiveValue == 5_700,
                    "from \(lower), \(method), \(presolve): \(answer.status) \(answer.objectiveValue ?? .nan), \(answer.nodesProcessed) nodes")
            }
        }
    }

    /// With the default cuts. A cut keeps the wider allowance of a computed row; the rows of the model do not
    /// get it back: no point that is returned misses one of them by more than the rule allows.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func withCutsTheSearchReturnsNoPointBeyondASide(_ method: Simplex.Method) async throws {
        var (beyond, others): ([String], [String]) = ([], [])
        for index in 0..<300 {
            let model = WholeRowsModel.seeded(index)
            var context = SolveContext()
            context.threads = 1
            context.timeLimit = 20
            let answer = try await BranchAndBound(engine: Simplex(method), cuts: .default, deterministic: true)
                .solve(model.lp, context: context)
            if let point = answer.primal?.map({ Int($0.rounded()) }) {
                for i in model.rows.indices where model.miss(of: point, row: i) > model.allowance(at: point, row: i) {
                    beyond.append("\(index): \(answer.status) at \(point), \(model.miss(of: point, row: i)) beyond a side of row \(i)")
                }
            }
            if let fault = model.fault(
                status: answer.status, objective: answer.objectiveValue, point: answer.primal, optimum: model.enumerated()) {
                others.append("\(index): \(fault)")
            }
        }
        Self.note("with cuts, \(method): \(beyond.count) of 300 beyond a side, \(others.count) wrong: \(others)")
        #expect(beyond.isEmpty, "\(beyond.count) of 300: \(beyond.prefix(4))")
    }

    /// A ray and no point: 70000005x + 80000002y + 50000005z = 330000024 has no whole solution over 0…4, and t, which no
    /// row holds, has no upper bound. The search for a point that stands behind the word "unbounded"
    /// ended at (4, 0, 1), a unit beyond the side, and the answer was `.infeasibleOrUnbounded`. Healthy: with
    /// the side 330000025, which that point holds exactly, the model is unbounded and the point is the answer's.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aRayWithoutAWholePointIsNoUnboundedModel(_ method: Simplex.Method) async throws {
        for (side, status) in [(330_000_024.0, SolveStatus.infeasible), (330_000_025, .unbounded)] {
            let lp = denseMIP(
                c: [0, 0, 0, 1], rows: [[70_000_005, 80_000_002, 50_000_005, 0]], rl: [side], ru: [side],
                xu: [4, 4, 4, .infinity], integer: [0, 1, 2], sense: .maximize)
            let answer = try await SearchWay(method: method, threads: 1).solve(lp)
            #expect(answer.status == status, "\(method), \(side): \(answer.status)")
            #expect(answer.primal.map { Array($0.prefix(3)) } == (status == .unbounded ? [4, 0, 1] : nil), "\(answer.primal ?? [])")
        }
    }

    // MARK: Green twins

    /// The green twin of `SearchRepair4Tests/aBetterPointOfTheWiderRuleTakesTheWordAwayAndLeavesThePoint` for model
    /// 34. That test asks for the point the checker of §13.4 accepted at a leaf, worth 12.48, as a feasible answer: it
    /// is 4 units beyond the second row, 439760582.2 x₂ − 4 x₄ − 439760582.6 x₅ − 8 x₆ + 8 x₇ = 439760574.2, all of whose
    /// columns are integer columns. No such point is taken now, no second search is asked for, and the answer
    /// is the optimum of the model as written: 21.46124540 for HiGHS 1.16.1 too, with its presolve and at 1e-9
    /// without it.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aModelWhoseIntegerRowRefusesTheWiderPointsHasItsOptimum(_ method: Simplex.Method) async throws {
        let (lp, optimum, _) = CancelLeafModels.model(34)
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        #expect(answer.status == .optimal, "\(method): \(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6, "\(method): \(answer.objectiveValue ?? .nan)")
        #expect(answer.defenses.isEmpty && answer.warnings.isEmpty, "\(method): \(answer.defenses), \(answer.warnings)")
        #expect(IncumbentRule.admits(try #require(answer.primal), on: lp, feasibility: 1e-7))
    }

    /// The green twin of `SearchRepair3Tests/theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf`. That test
    /// asks for a point of 100x + 200y = 300.000005 where the presolve's rule for integer rows is off: the
    /// checker accepts x + 2y = 3, which misses the side by 5e-6. The equation has no whole solution, HiGHS 1.16.1
    /// says so at 1e-6 and at 1e-9, and the search says so with that rule and without it.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func anEquationThatEveryWholePointMissesIsInfeasibleWithoutThePresolvesRuleToo(_ method: Simplex.Method) async throws {
        let lp = denseMIP(
            c: [1, 1], rows: [[100, 200]], rl: [300 + 5e-6], ru: [300 + 5e-6], xu: [10, 10], integer: [0, 1], sense: .maximize)
        #expect(FinalCheck.isAcceptedByTheChecker([3, 0], on: lp))
        for rules in [Presolve.Options.Rules.all, .all.subtracting(.integerRows)] {
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true, presolveRules: rules).solve(lp)
            #expect(answer.status == .infeasible && answer.primal == nil, "\(method): \(answer.status) \(answer.objectiveValue ?? .nan)")
        }
    }
}

/// The rule for incumbents and what is made of it, by pairs: what is sound and stays, what was wrong.
@Suite struct WholeRowsRuleTests {
    typealias F = WholeNumbersRowFindingTests

    /// max Σx under one row over integer columns in −9…9, the last `continuous` of them continuous.
    static func lp(_ row: [Double], _ lower: Double, _ upper: Double, continuous: Int = 0) -> CompiledLP {
        let n = row.count
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
            c: [Double](repeating: -1, count: n), sense: .maximize, xl: [Double](repeating: -9, count: n),
            xu: [Double](repeating: 9, count: n), rl: [lower], ru: [upper], integerColumns: (0..<(n - continuous)).map { Int32($0) })
    }

    static func isTaken(_ point: [Double], _ lp: CompiledLP) -> Bool {
        IncumbentRule.admits(point, on: lp, feasibility: 1e-7) || FinalCheck.isTakenByTheSearch(point, on: lp, feasibility: 1e-7)
    }

    /// Healthy: a point on a side of whole numbers is taken, whatever their size.
    @Test func aPointOnASideOfWholeNumbersIsTaken() {
        for power in 0...14 {
            let size = (0..<power).reduce(1.0) { value, _ in value * 10 }
            let (row, activity) = ([7 * size + 5, 8 * size + 2, 5 * size + 5], 33 * size + 25)
            for (lower, upper) in [(-Double.infinity, activity), (activity, .infinity), (activity, activity)] {
                #expect(IncumbentRule.admits([4, 0, 1], on: Self.lp(row, lower, upper), feasibility: 1e-7), "1e\(power)")
            }
        }
    }

    /// The defect: one unit beyond the side it is not, by either rule. The checker's allowance passes it
    /// from sides of 1e6 on, and ten thousand units in the last place did from 4.5e11.
    @Test func aPointOneUnitBeyondASideOfWholeNumbersIsNotTaken() {
        for power in 0...14 {
            let size = (0..<power).reduce(1.0) { value, _ in value * 10 }
            let (row, activity) = ([7 * size + 5, 8 * size + 2, 5 * size + 5], 33 * size + 25)
            for (lower, upper) in [(-Double.infinity, activity - 1), (activity + 1, .infinity), (activity + 1, activity + 1)] {
                let lp = Self.lp(row, lower, upper)
                #expect(!Self.isTaken([4, 0, 1], lp), "1e\(power)")
                #expect(FinalCheck.isAcceptedByTheChecker([4, 0, 1], on: lp) == (power >= 5), "1e\(power)")
            }
        }
    }

    /// Healthy: rows of 1 to 60 terms with one to six decimals and sizes up to 1e12, at a point that the
    /// row as typed holds with equality; the side is typed, or is the plain sum of the terms in the
    /// opposite order. With no tolerance at all the point is admitted: what rounds is allowed for.
    @Test func aPointOnASideOfARowWithDecimalsIsTaken() {
        var rng = SeededGenerator(seed: 0x57E9_5000)
        var refused: [String] = []
        for index in 0..<4000 {
            let terms = rng.integer(in: 1...60)
            let unit = (0..<rng.integer(in: 1...6)).reduce(1) { value, _ in value * 10 }
            let scale = (0..<rng.integer(in: 0...6)).reduce(1) { value, _ in value * 10 }
            let numerators = (0..<terms).map { _ in (rng.chance(0.3) ? -1 : 1) * (rng.integer(in: 1...9_999_999) * scale + rng.integer(in: 0...9)) }
            let point = (0..<terms).map { _ in rng.integer(in: -9...9) }
            // Both quotients are of whole numbers below 2⁵³: the decimals as a reader rounds them.
            let row = numerators.map { Double($0) / Double(unit) }
            let typed = Double(zip(numerators, point).reduce(0) { $0 + $1.0 * $1.1 }) / Double(unit)
            let summed = row.indices.reversed().reduce(0.0) { $0 + row[$1] * Double(point[$1]) }
            for (side, name) in [(typed, "typed"), (summed, "summed")]
            where !IncumbentRule.admits(point.map(Double.init), on: Self.lp(row, side, side), feasibility: 0) {
                refused.append("\(index), \(terms) terms, \(name)")
            }
        }
        #expect(refused.isEmpty, "\(refused.count): \(refused.prefix(5))")
    }

    /// The defect: a thousandth beyond a side of 5e9 is none of the sum's rounding (4e-6), and no
    /// point of the model.
    @Test func aPointBeyondASideByMoreThanTheSumRoundsIsNotTaken() {
        let (row, point) = ([1_000_000_000.1, 2_000_000_000.2], [3.0, 1])
        let side = 5_000_000_000.5
        #expect(IncumbentRule.admits(point, on: Self.lp(row, -.infinity, side), feasibility: 1e-7))
        let short = Self.lp(row, -.infinity, side - 1e-3)
        #expect(!Self.isTaken(point, short))
        #expect(IncumbentRule.admits(point, on: short, feasibility: 1e-7, modelRows: 0), "the allowance of the other rows")
    }

    /// The defect: a value that an expansion or a solve left a billionth beside 4 hid the row's miss: the
    /// checker takes it for 4 and a row that asks for a whole number was not asked. Healthy: beside 4 it is
    /// taken wherever 4 is.
    @Test func aValueBesideAWholeNumberIsJudgedAsThatNumber() {
        let row = [70_000_005.0, 80_000_002, 50_000_005]
        for off in [0, 1e-9, -1e-9, 2e-8, -2e-8] {
            let beyond = Self.lp(row, -.infinity, 330_000_024)
            #expect(FinalCheck.isAcceptedByTheChecker([4 + off, 0, 1], on: beyond), "\(off)")
            #expect(!Self.isTaken([4 + off, 0, 1], beyond), "\(off)")
            #expect(Self.isTaken([4 + off, 0, 0], beyond), "\(off)")
            #expect(Self.isTaken([4 + off, 0, 1], Self.lp(row, -.infinity, 330_000_025)), "\(off)")
        }
    }

    /// Healthy: a row with a continuous column keeps both allowances. Its value came out of an LP solve.
    @Test func aRowWithAContinuousColumnKeepsItsAllowances() {
        let short = Self.lp([1_000_000_000.1, 2_000_000_000.2, 1], -.infinity, 5_000_000_001 - 1e-3, continuous: 1)
        #expect(IncumbentRule.admits([3, 1, 0.5], on: short, feasibility: 1e-7))
        let unit = Self.lp([70_000_005, 80_000_002, 50_000_005, 1], -.infinity, 330_000_024, continuous: 1)
        #expect(!IncumbentRule.admits([4, 0, 1, 0], on: unit, feasibility: 1e-7))
        #expect(FinalCheck.isTakenByTheSearch([4, 0, 1, 0], on: unit, feasibility: 1e-7))
    }

    /// Healthy: the final check of an answer passes what it passed before, by both of its rules.
    @Test func theFinalCheckOfAnAnswerIsAsWideAsItWas() {
        let lp = F.model(row: [70_000_005, 80_000_002, 50_000_005], side: 330_000_024, cost: [8, 2, 3])
        #expect(FinalCheck.isAcceptedByTheChecker([4, 0, 1], on: lp))
        #expect(FinalCheck.refusal(of: [4, 0, 1], objective: 35, on: lp, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [4, 0, 0], objective: 32, on: lp, feasibility: 1e-7) == nil)
        // Beyond the checker's allowance at a side of 0.001, within the rule's for terms of 5e9.
        let cancelling = Self.lp([1_000_000_000.5, -1_000_000_000.5], -.infinity, -1e-3)
        #expect(!FinalCheck.isAcceptedByTheChecker([5, 5], on: cancelling))
        #expect(FinalCheck.refusal(of: [5, 5], objective: 10, on: cancelling, feasibility: 1e-7) == nil)
        #expect(!Self.isTaken([5, 5], cancelling))
    }

    /// What a record says the rule allows at a row is what it allows there.
    @Test func theRecordOfAMissSaysWhatTheRuleAllows() throws {
        let lp = F.model(row: [70_000_005, 80_000_002, 50_000_005], side: 330_000_024, cost: [8, 2, 3])
        let miss = try #require(FinalCheck.furthestMiss(of: [4, 0, 1], on: lp, feasibility: 1e-7) { $0.incumbents })
        #expect(miss.miss == 1 && miss.incumbents == 1e-6 && miss.checker > 330, "\(miss)")
    }

    /// The defect: the problem of the second search had the row 330 units further out, and the point (4, 0, 1)
    /// in it. Healthy: the columns, a row with a continuous column and a row that is not the model's own move
    /// out as they did, and so far that every point the search takes is in it.
    @Test func aRowOfIntegerColumnsMovesOutByWhatTheRuleAllows() {
        let lp = F.model(row: [70_000_005, 80_000_002, 50_000_005], side: 330_000_024, cost: [8, 2, 3])
        let moved = FinalCheck.widened(lp)
        #expect(moved.ru[0] > 330_000_024 && moved.ru[0] < 330_000_024.000_002 && moved.rl[0] == -.infinity)
        #expect(moved.xu[0] == 4 + BranchAndBoundConstants.finalCheckAcceptance * 4)
        let checker = 330_000_024 + BranchAndBoundConstants.finalCheckAcceptance * 330_000_024
        #expect(FinalCheck.widened(lp, modelRows: 0).ru[0] == checker)
        #expect(FinalCheck.widened(Self.lp([70_000_005, 80_000_002, 50_000_005, 1], -.infinity, 330_000_024, continuous: 1)).ru[0] == checker)
    }

    @Test func everyPointTheSearchTakesIsInTheWidenedProblem() {
        var (taken, atTheEdge) = (0, 0)
        for index in 0..<120 {
            let model = WholeRowsModel.seeded(index)
            let lp = model.lp
            let wide = FinalCheck.widened(lp)
            var moved = model
            (moved.lower, moved.upper) = (wide.rl, wide.ru)
            var point = model.low
            while true {
                let values = point.map(Double.init)
                if Self.isTaken(values, lp) {
                    taken += 1
                    if model.rows.indices.contains(where: { model.miss(of: point, row: $0) > 0 }) { atTheEdge += 1 }
                    for i in model.rows.indices {
                        // The moved side is rounded to a double, and the rule reads the activity as computed.
                        let size = zip(model.rows[i], point).reduce(0) { $0 + abs($1.0 * Double($1.1)) }
                        let rounding = Double(point.count + 1) * Double.ulpOfOne * size
                        #expect(moved.miss(of: point, row: i) <= rounding, "model \(index), point \(point), row \(i)")
                    }
                }
                guard let j = point.indices.last(where: { point[$0] < model.high[$0] }) else { break }
                point[j] += 1
                for k in point.indices where k > j { point[k] = model.low[k] }
            }
        }
        #expect(taken > 1000 && atTheEdge > 0, "\(taken) points taken, \(atTheEdge) of them beyond a side")
    }

    /// The defect: the node x = 4, y = 0, z ≥ 1 of the finding's row under a side 500 units short of its
    /// activity has no point that any rule takes, and the row alone did not show it: its side moved out by 330
    /// units beside the 410 that the columns bring. Healthy: with a continuous column in the row it moves out
    /// as it did, and a node with a point is not proven empty. The columns move out as before, so a row that is
    /// empty by less than they bring goes unproven: that costs a second search, and no point.
    @Test func aRayOfARowOfIntegerColumnsProvesANodeEmpty() {
        func proven(_ lp: CompiledLP, _ z: (Double, Double), modelRows: Int = .max) -> Bool {
            let node = lp.applying([
                BoundChange(column: 0, lower: 4, upper: 4), BoundChange(column: 1, lower: 0, upper: 0),
                BoundChange(column: 2, lower: z.0, upper: z.1),
            ])
            return [[1.0], [-1]].contains { FinalCheck.provesNoAcceptedPoint($0, on: node, modelRows: modelRows) }
        }
        let row = [70_000_005, 80_000_002, 50_000_005]
        let short = F.model(row: row, side: 329_999_525, cost: [8, 2, 3])
        #expect(proven(short, (1, 4)) && !proven(short, (1, 4), modelRows: 0))
        #expect(!proven(short, (0, 0)))
        #expect(!proven(F.model(row: row, side: 330_000_024, cost: [8, 2, 3]), (1, 4)))
        let mixed = Self.lp(row.map(Double.init) + [1], -.infinity, 329_999_525, continuous: 1)
        #expect(!proven(mixed, (1, 4)))
    }
    /// `IntegerRow.step`: the largest number that the coefficients as typed are whole multiples of.
    @Test func theStepOfARowIsThatOfItsTypedCoefficients() throws {
        let cases: [(row: [Double], whole: Double, scale: Double)] = [
            ([100, 200], 100, 1), ([6, -4, 10], 2, 1), ([70_000_005, 80_000_002, 50_000_005], 1, 1), ([0.1, 0.3], 1, 10),
            ([0.07, -0.21], 7, 100), ([37.3, 37.3], 373, 10), ([2.5, 7.5, 5], 25, 10), ([0.000001, 0.000003], 1, 1e6),
        ]
        for (row, whole, scale) in cases {
            let lp = denseMIP(
                c: row.map { _ in 0 }, rows: [row], rl: [0], ru: [1], integer: Array(row.indices))
            let step = try #require(IntegerRow(0, of: lp, isInteger: lp.integerMask())?.step(on: lp), "\(row)")
            #expect(step.whole == whole && step.scale == scale, "\(row): \(step)")
        }
        let without: [[Double]] = [[1.0 / 3, 1], [0.1234567891, 1], [1e-7, 1]]
        for row in without {
            let lp = denseMIP(c: [0, 0], rows: [row], rl: [0], ru: [1], integer: [0, 1])
            #expect(IntegerRow(0, of: lp, isInteger: lp.integerMask())?.step(on: lp) == nil, "\(row)")
        }
    }

    /// `IntegerRow.refusesEveryActivity` against every whole point of small boxes: 4,000 equations with coefficients of
    /// up to three decimals and a side beside an activity by up to four times what the rule allows. Where it
    /// speaks the rule takes no point; and where the rule takes none and the side is off by more than one and a half
    /// of its allowance, it speaks.
    @Test func aRowWhoseActivitiesAllMissItsSideHasNoPoint() {
        var rng = SeededGenerator(seed: 24_12)
        var (spoke, silent, wrong, missed) = (0, 0, 0, 0)
        for _ in 0..<4_000 {
            let n = rng.integer(in: 2...3)
            var decimals = 1.0
            for _ in 0..<rng.integer(in: 0...3) { decimals *= 10 }
            let row = (0..<n).map { _ in Double(rng.integer(in: 1...60)) * (rng.chance(0.3) ? -1 : 1) / decimals }
            let most = [Double](repeating: 5, count: n)
            let largest = row.map { abs($0) }.max() ?? 0
            // 1e-7 · min(1, largest) until 2026-12-24.
            let (own, factor) = (1e-6 * min(1, largest), Double(rng.integer(in: -8...8)) / 2)
            let side = row.reduce(0) { $0 + $1 * Double(rng.integer(in: 0...5)) } + factor * own
            let lp = denseMIP(
                c: row.map { _ in 0 }, rows: [row], rl: [side], ru: [side], xu: most, integer: Array(row.indices))
            guard let integerRow = IntegerRow(0, of: lp, isInteger: lp.integerMask()) else { continue }
            let size = row.reduce(0) { $0 + abs($1) * 5 }
            let says = integerRow.refusesEveryActivity(upTo: size, on: lp, feasibility: 1e-7)
            var point = [Double](repeating: 0, count: n)
            var isTaken = false
            var j = 0
            while j < n {
                if IncumbentRule.admits(point, on: lp, feasibility: 1e-7) { isTaken = true }
                j = 0
                while j < n, point[j] == 5 { point[j] = 0; j += 1 }
                if j < n { point[j] += 1 }
            }
            if says { spoke += 1 } else { silent += 1 }
            if says, isTaken { wrong += 1 }
            if !says, !isTaken, abs(factor) >= 1.5 { missed += 1 }
        }
        #expect(wrong == 0 && missed == 0, "\(wrong) wrong, \(missed) missed")
        #expect(spoke >= 1_000 && silent >= 1_000, "the premise: \(spoke) rows without a point, \(silent) others")
    }

    /// Healthy and the defect, for a side beside a whole activity. As far beyond it as `CPModel.sideAllowance` says, 1e-6 in
    /// the row's own units or two units in the last place of the activity where that is more, a point is taken, and a
    /// tenth further it is not. Each side is short of the activity of its point by a share of that. (Until 2026-12-24 the
    /// formula was max(f, min(f + 1e4 units of the activity, 1e-6)), f = 1e-7, in the units of the row with whole
    /// coefficients.)
    @Test func aSideIsReadByTheFormulaOfTheIntegerPortfolio() {
        let cases: [(row: [Double], point: [Double], scale: Double)] = [
            ([1, 3], [2, 1], 1), ([10_000, 10_000], [3, 2], 1), ([40_000, 10_000], [3, -2], 1), ([1_000_000, 1_000_000], [2, 2], 1),
            ([70_000_005, 80_000_002], [4, 1], 1), ([0.5, 0.5], [2, 1], 10), ([0.1, 0.3], [4, 2], 10), ([37.3, 37.3], [3, 2], 10),
            ([0.07, 0.21], [1, 2], 100), ([1e12, 1e12], [3, 2], 1), ([3e13, 1e13], [1, 2], 1),
        ]
        for (row, point, scale) in cases {
            let activity = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            let own = min(1e-6, 0.99999e-6 * max(1, activity - 1)) * min(1, row.max()!)
            let units = 2 * Double.ulpOfOne * activity
            let read = max(own, units) + (scale > 1 ? units : 0)
            for share in [0.5, 0.9, 1.1, 2, 10] {
                let side = activity - share * read
                // What the side as stored is short by: a difference of near doubles is exact.
                let short = activity - side
                guard abs(short / read - 1) > 0.02 else { continue }
                #expect(Self.isTaken(point, Self.lp(row, -.infinity, side)) == (short < read), "\(row), \(share), \(short) of \(read)")
                #expect(
                    Self.isTaken(point.map { -$0 }, Self.lp(row, -side, .infinity)) == (short < read),
                    "\(row), lower side, \(share), \(short) of \(read)")
            }
        }
    }

    // MARK: - Green twins of tests that ask for the wider allowance on integer rows

    /// Of `DualProofRepairTests/theRowKeepsEveryPointTheRuleAdmits`, which counts at least 5,000 of its 6,000 points as
    /// admitted: they miss their rows by all but a little of ten thousand units, and on a row of integer columns alone
    /// the rule refuses them now. What the test is about holds of the points of the wider rule as before, and
    /// with them of all that the rule admits.
    @Test func thePooledRowKeepsEveryPointOfTheWiderRule() {
        typealias Suite = DualProofRepairTests
        var rng = SeededGenerator(seed: 79_011)
        var (seen, narrow, lost) = (0, 0, 0)
        for index in 0..<6_000 {
            let cancels = index % 2 == 0
            let edge = Suite.edge(&rng, size: pow(10, Double(rng.integer(in: 0...(cancels ? 6 : 10)))), cancels: cancels)
            guard IncumbentRule.admits(edge.x, on: edge.lp, feasibility: Suite.tau, modelRows: 0) else { continue }
            guard let raw = DualProofRow.fromRay(edge.y, lp: edge.lp),
                let row = raw.cleaned(globalLower: edge.lp.xl, globalUpper: edge.lp.xu, n: edge.lp.n)
            else { continue }
            seen += 1
            if IncumbentRule.admits(edge.x, on: edge.lp, feasibility: Suite.tau) { narrow += 1 }
            if !Suite.keeps(row, row.constant, edge.x, on: edge.lp) { lost += 1 }
        }
        #expect(seen >= 5_000 && narrow >= 3_000, "the premise: \(seen) of 6,000 points, \(narrow) by the rule itself")
        #expect(lost == 0, "\(lost) of \(seen) points lost")
    }

    /// Of `CutoffRowRoundingTests/pointsAreKeptWhereOnlyTheCutoffBoundsTheColumns`, for the same reason: the test as it
    /// is written there, with the points of the wider rule.
    @Test func pointsOfTheWiderRuleAreKeptWhereOnlyTheCutoffBoundsTheColumns() {
        typealias Suite = CutoffRowRoundingTests
        var rng = SeededGenerator(seed: 3_102)
        var (seen, shares, lost, lostWithout) = (0, 0, 0, 0)
        for _ in 0..<3_000 {
            var size = 1.0
            for _ in 0..<rng.integer(in: 0...10) { size *= 10 }
            let (n, m) = (rng.integer(in: 3...7), rng.integer(in: 2...6))
            let unit = [1, 1, 0.5, 100, 1.0 / 1_024][rng.integer(in: 0...4)]
            var (y, v, a) = ([Double](), [Double](), [[Double]]())
            for _ in 0..<(n - 1) { v.append(Double(rng.integer(in: 1...3))) }
            for _ in 0..<m {
                y.append([0.1, 0.5, 1, 3][rng.integer(in: 0...3)] * Double(rng.integer(in: 1...6)))
                a.append((0..<(n - 1)).map { _ in rng.chance(0.6) ? unit * Double(rng.integer(in: -9...9)) : 0 })
            }
            // Σ a_ij·y_i > 0 in every column but the last, which takes each activity to 0.
            for j in 0..<(n - 1) {
                var p = 0.0
                for i in 0..<m { p += a[i][j] * y[i] }
                if p < 0 { for i in 0..<m { a[i][j] = -a[i][j] } }
            }
            for i in 0..<m {
                var activity = 0.0
                for j in 0..<(n - 1) { activity += a[i][j] * v[j] }
                a[i].append(-activity)
            }
            v.append(1)
            let x = v.map { size * $0 }
            var costs: [Double] = []
            for j in 0..<n {
                var (p, whole) = (0.0, 0.0)
                for i in 0..<m {
                    p += a[i][j] * y[i]
                    whole += abs(a[i][j] * y[i])
                }
                costs.append(p > 1e-2 * whole ? p : max(whole, unit) / 20)
            }
            var rows: [Suite.Cutoff.Row] = []
            for i in 0..<m {
                var (magnitude, largest) = (0.0, 0.0)
                for j in 0..<n {
                    magnitude += abs(a[i][j] * x[j])
                    largest = max(largest, abs(a[i][j]))
                }
                let miss = (Suite.tau * (largest > 0 ? min(1, largest) : 1) + IncumbentRule.roundoff * magnitude) * (1 - 1e-6)
                rows.append(((0..<n).filter { a[i][$0] != 0 }.map { ($0, a[i][$0]) }, miss, Suite.inf))
            }
            let lp = Suite.Cutoff.problem(
                c: costs, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: Suite.inf, count: n),
                integers: (0..<Int32(n)).filter { _ in rng.chance(0.5) }, rows: rows)
            guard IncumbentRule.admits(x, on: lp, feasibility: Suite.tau, modelRows: 0),
                let row = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp)?
                    .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: n)
            else { continue }
            seen += 1
            if row.cutoffShare > 0 { shares += 1 }
            let value = lp.internalObjective(at: x)
            let own = ReviewTRE03Step1.boxed(lp, x, x)
            for cutoff in [value, value * (1 + rng.uniform(in: 0...1)), value + 1e3 * size]
            where !ReviewTRE03Step1.keeps(row, at: cutoff, x, on: own) { lost += 1 }
            var bare = row
            bare.cutoffShare = 0
            if !ReviewTRE03Step1.keeps(bare, at: value, x, on: own) { lostWithout += 1 }
        }
        #expect(seen >= 2_900 && shares >= 2_900, "the premise: \(seen), \(shares)")
        #expect(lost == 0, "\(lost) of \(seen)")
        #expect(lostWithout >= 100, "\(lostWithout) lost without the share")
    }

    /// Of `CutTestsGroupReview/theCopiesOfTheRuleInTheCoreTestsDifferByTheGuardOnly`, which compares texts. The four copies
    /// of the rule in `ZTronLPCoreTests` are the rule without that guard and without the allowance of integer rows, and
    /// nothing else. On the problems that the tree searches they admit every point that the rule admits: a side that the
    /// rule reads further out than they allow is the multiple it is read as there (`CompiledLP.withSidesAsRead`). On a
    /// problem as given the rule takes more in a row of integer columns since 2026-12-24, 1e-6 for their 1e-7.
    @Test func theCopiesOfTheRuleInTheCoreTestsDifferByTheGuardAndTheIntegerRowsOnly() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func admits(in path: String) throws -> String {
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            let start = try #require(text.range(of: "static func admits("), "\(path)")
            let end = try #require(text.range(of: "\n    }\n", range: start.lowerBound..<text.endIndex), "\(path)")
            return text[start.lowerBound..<end.lowerBound].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        var rule = try admits(in: "Sources/ZTronLPBranchAndBound/IncumbentRule.swift")
        for (own, copied) in [
            ("admits( _ point: [Double], on lp: CompiledLP, feasibility: Double, modelRows: Int = .max ) -> Bool",
             "admits(_ point: [Double], on lp: CompiledLP, feasibility: Double) -> Bool"),
            ("if lp.rl[i].isFinite || lp.ru[i].isFinite, !magnitude[i].isFinite { return false } ", ""),
            ("var isInteger: [Bool] = [] ", ""),
        ] {
            #expect(rule.components(separatedBy: own).count == 2, "once: \(own)")
            rule = rule.replacingOccurrences(of: own, with: copied)
        }
        let start = try #require(rule.range(of: "// Only a row that needs more than the tolerance"))
        let end = try #require(rule.range(of: "let slack = ", range: start.lowerBound..<rule.endIndex))
        #expect(rule[start.lowerBound..<end.lowerBound].contains("IntegerRow(i, of: lp, isInteger: isInteger)"))
        rule.removeSubrange(start.lowerBound..<end.lowerBound)
        for file in ["Defects", "FixFindings", "SecondFindings", "Mutants"] {
            #expect(try admits(in: "Tests/ZTronLPCoreTests/PropagationTests+\(file).swift") == rule, "\(file)")
        }
    }
}

/// Findings beside the repair, as failing tests.
@Suite struct WholeRowsRepairFindingTests {
    /// High, in the default search, older than the repair, which does not touch it: a row of large whole numbers
    /// with a continuous column keeps the checker's allowance (specification v0.2 §13.17, items 80 and 91). 200
    /// seeded models against the optimum in exact arithmetic: 25 are wrong at one thread, 23 with `.optimal` at a
    /// point whose whole values are 0.5 to 31 units beyond the side although the continuous column has not the
    /// room for it; 33 with `presolve: .reduce`. HiGHS 1.16.1 on those 33: with its presolve 11 have the
    /// optimum (20, 68, 70, 75, 90, 114, 138, 175, 188, 190, 196), without it 6 (20, 68, 75, 90, 175, 196). On the
    /// other 22 (9, 25, 28, 31, 34, 41, 43, 61, 77, 80, 82, 93, 105, 108, 118, 123, 132, 145, 148, 170, 179, 189) it
    /// says a value beyond the optimum too, mostly at a point such as 3.99999996, whole within its 1e-6.
    @Test(arguments: SearchWay.alone + SearchWay.reducing)
    func onSeededMixedRowsTheSearchFindsTheOptimum(_ way: SearchWay) async throws {
        var wrong: [String] = []
        for index in 0..<200 {
            let model = MixedRowModel.seeded(index)
            let optimum = model.enumerated()
            let answer = try await way.solve(model.lp)
            let found = answer.objectiveValue ?? .nan
            guard answer.status == .optimal, abs(found - (optimum?.value ?? .nan)) <= 1e-6 * max(1, abs(found)) else {
                wrong.append("\(index): \(answer.status) \(found)")
                WholeRowsRepairTests.note(
                    "mixed, \(way.testDescription), \(index): \(answer.status) \(found) at \(answer.primal ?? []), miss "
                        + "\(answer.primal.map(model.miss) ?? .nan), the optimum is \(optimum.map { "\($0)" } ?? "none") MODEL \(model)")
                continue
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 200: \(wrong.prefix(4))")
    }

    /// Low, and by its nature older than the repair (not run on the state before it): the class of
    /// `UnboundedRelaxationTests/aLimitOfTheCallerLeavesTheOldAnswer`, "on which no search ends". Under
    /// 10⁸x − 10⁸y + 100000003w = 5 with w ≤ 1 the points (k, k, 0) miss the side by 5 and (k, k + 1, 1) by 2, an engine holds
    /// the row to 10, and k has no end. An LP point there is 5e-8 off its integers, so the search branches on it as on any
    /// other, x ≤ k or x ≥ k + 1, and goes from one k to the next: 96,109 nodes in 60 s, with `splitsWithoutEnd` at 40. That limits the
    /// splits that a row asks for, and these are none. HiGHS 1.16.1 says infeasible in its presolve; without that, at 1e-9, it
    /// runs into its limit of 10 s too (at 1e-6 it takes w = 5e-8 for a whole number).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aRowThatEndlesslyManyPointsMissEndsTheSearch(_ method: Simplex.Method) async throws {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1e8, -1e8, 100_000_003]], rl: [5], ru: [5], xu: [.infinity, .infinity, 1],
            integer: [0, 1, 2])
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 5
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp, context: context)
        #expect(answer.status == .infeasible, "\(method): \(answer.status), \(answer.nodesProcessed) nodes")
    }

    /// High, left by the repair. The model of `WholeRowsRepairTests/aSideThatWasComputedKeepsItsPoints` ten times as large:
    /// 0.57·10¹¹ is 56999999999.99999, one unit in the last place below 5.7·10¹⁰, and that unit is 7.6e-6 there. The rule reads
    /// a side by the formula of CP-SAT, which stops at 1e-6, less than one unit in the last place from 2³³ on, so x + y = 5700
    /// is refused. A node LP and rule M3 do not see the miss, and the search has the 5,701 points one after another, about
    /// three nodes for each: no answer after 10 s and 900 to 6,000 nodes of a debug build, where 5699 is the best that the rule
    /// takes and the equation has no point. Before the repair ten thousand units in the last
    /// place took the point, up to whole units at 4.5e11. A wider reading has to come in both places at once
    /// (`IntegerRow.reading`, `CPModel.sideAllowance`), or one model has two answers. HiGHS 1.16.1 has no clean answer:
    /// 5699.9999999 at 1e-6 and 5699 at 1e-9 without presolve, a solve error with it.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSideThatWasComputedAtALargerSizeKeepsItsPoints(_ method: Simplex.Method) async throws {
        let side = 0.57 * 1e11
        #expect(side < 57_000_000_000, "the premise")
        try await WholeRowsRepairTests.expectTheComputedSide(side, weight: 1e7, method, .boundsOnly)
    }

    /// Low, with rule M3 of the presolve switched off by the caller; with it both are `.infeasible` before the search. An
    /// equation that no whole activity comes near, x + y = 10⁸ − 5e-6 and 100x + 100y = 10¹⁰ − 5e-6, does not end. In the
    /// first the values of a node LP are 5e-6 beside whole numbers, more than the search takes for whole, and it branches as on
    /// any fraction, now as before the repair. In the second they are taken for whole, the row refuses the point, and
    /// `IntegerRow.refusesEveryActivity` cannot say that it refuses all: four units in the last place of 10⁸ steps, its margin
    /// for the division, are more than the 5e-8 of a step that the side is short by.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func anEquationThatNoWholeActivityMeetsEndsWithoutRuleM3(_ method: Simplex.Method) async throws {
        for weight in [1.0, 100] {
            let side = weight * 1e8 - 5e-6
            let lp = denseMIP(
                c: [1, 0], rows: [[weight, weight]], rl: [side], ru: [side], xu: [2e8, 2e8], integer: [0, 1], sense: .maximize)
            var context = SolveContext()
            context.threads = 1
            context.timeLimit = 5
            let answer = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: Presolve.Options.Rules.all.subtracting(.integerRows)
            ).solve(lp, context: context)
            #expect(answer.status == .infeasible, "\(weight), \(method): \(answer.status), \(answer.nodesProcessed) nodes")
        }
    }
}
