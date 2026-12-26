import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCPSAT
import ZTronLPOptimizer
import ZTronLPTestSupport

// `Automatic()` on the family of the repair of 2026-12-24 for the finding "`.optimal` at a point whole
// units beyond a side of a row" (`WholeRowsRepairTests` of the target ZTronLPBranchAndBoundTests, whose
// models these are: the two targets share no code, so the family is written out again here).

/// A sum of doubles without rounding (Shewchuk's expansions: the parts do not overlap and grow in
/// size, so the last one has the sign of the sum).
private struct WholeRowsSum {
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
private struct WholeRowsModel: Sendable, CustomStringConvertible {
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

@Suite struct WholeRowsRepairAutomaticTests {
    /// 600 seeded models with one or two rows of integer columns against their enumeration, by the
    /// default strategy. Before the repair 62 had a wrong answer at one thread and 27 at two, where CP-SAT was
    /// often the first to conclude.
    @Test(arguments: [1, 2])
    func onSeededWholeRowsTheDefaultFindsTheEnumeratedOptimum(_ threads: Int) async throws {
        var wrong: [String] = []
        for index in 0..<600 {
            let model = WholeRowsModel.seeded(index)
            var context = SolveContext()
            context.threads = threads
            context.timeLimit = 120
            let answer = try await Automatic().solve(model.lp, context: context)
            if let fault = model.fault(
                status: answer.status, objective: answer.objectiveValue, point: answer.primal, optimum: model.enumerated()) {
                wrong.append("\(index), by \(answer.engine): \(fault)")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 600: \(wrong.prefix(4))")
    }

    /// The twin of `ReviewAUT01FindingTests/branchAndBoundAloneHasOneAnswerOnASideReadInTwoWays`, which met
    /// "optimal 10" and "feasible 9" by the order of the leaves and asks for the first. 37.3x + 37.3y = 186.5 − 1e-6
    /// over 0…5: the points with x + y = 5 miss the row by 1e-6. The one answer is 10, as HiGHS gives it. (It was
    /// `.infeasible` until 2026-12-24, when the rule for incumbents allowed 1e-7 there; the rule has HiGHS's 1e-6 for a
    /// row of integer columns since then, specification v0.2 §13.17 item 62 (l).)
    @Test func branchAndBoundAloneHasOneAnswerOnASideMissedByAMillionth() async throws {
        let side = 186.5 - 1e-6
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 37.3), (row: 0, col: 1, value: 37.3)]),
            c: [-1, -2], sense: .maximize, xl: [0, 0], xu: [5, 5], rl: [side], ru: [side], integerColumns: [0, 1])
        var seen: Set<String> = []
        for _ in 0..<400 {
            var context = SolveContext()
            context.threads = 2
            context.timeLimit = 20
            let analysis = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context)
            seen.insert("\(analysis.status) \(analysis.objectiveValue ?? .nan)")
        }
        #expect(seen == ["\(SolveStatus.optimal) 10.0"], "\(seen.sorted())")
    }

    /// The two solvers of the default read a side of a row of integer columns with one allowance. 7x + 7y + 3z at its
    /// least over 0…3, −1…2 and 0…2, under 100000004x + 800000006y + 700000006z ≥ 2300000018.0000005: (0, 2, 1), worth 17, is
    /// 4.8e-7 short of the side, and the next is (0, 2, 2), worth 20. `CPSAT.withWholeSides` hands both members the side
    /// 2300000018 (`CPModel.sideAllowance`), so `Automatic()` says 17, and so does branch and bound alone; with an allowance
    /// of 1e-7 on such a row it said 20. HiGHS 1.16.1 says 17 at its tolerance of 1e-6 and 20 at 1e-9. (Model 554 of the
    /// family above, without its first row.)
    @Test(arguments: [1, 2])
    func theDefaultAndTheSearchAloneReadASideAlike(_ threads: Int) async throws {
        let row = [100_000_004.0, 800_000_006, 700_000_006]
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, row.indices.map { (row: 0, col: $0, value: row[$0]) }), c: [7, 7, 3],
            xl: [0, -1, 0], xu: [3, 2, 2], rl: [2_300_000_018.0000005], ru: [.infinity], integerColumns: [0, 1, 2])
        var context = SolveContext()
        context.threads = threads
        context.timeLimit = 20
        let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context)
        let given = try await Automatic().solve(model, context: context)
        #expect(alone.status == .optimal && given.status == .optimal, "\(alone.status), \(given.status)")
        #expect(
            given.objectiveValue == alone.objectiveValue,
            "\(given.engine) says \(given.objectiveValue ?? .nan) at \(given.primal ?? []), branch and bound \(alone.objectiveValue ?? .nan) at \(alone.primal ?? [])")
    }

    /// `IntegerRow.reading` of the search and `CPModel.sideAllowance` of CP-SAT are one formula: the same allowance for the
    /// same row and activity, over rows with up to six decimals and activities up to 1e15. The two targets do not see each
    /// other; the formula stands in a third that both see since 2026-12-24 (`SideReading`). CP-SAT is asked here for a row
    /// without a common divisor: less than half a unit of the row made whole, where the search has half of the row's step.
    @Test func theTwoReadingsOfASideAreOneFormula() throws {
        let rows: [[Double]] = [
            [1, 3], [70_000_005, 80_000_002], [1e6, 1e6], [0.1, 0.3], [0.5, 0.5], [37.3, 37.3], [0.000001, 0.000003], [2.5, 1e5],
        ]
        for row in rows {
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, row.indices.map { (row: 0, col: $0, value: row[$0]) }), c: [0, 0],
                xl: [0, 0], xu: [9, 9], rl: [0], ru: [1], integerColumns: [0, 1])
            let read = try #require(IntegerRow(0, of: lp, isInteger: lp.integerMask()))
            let scale = try #require(CPModel.integralScale(for: row))
            for activity in [0, 1, -1, 1e3, 5e4, -4e5, 1e6, 5.7e9, 1e12, -1e15] {
                let search = min(read.reading(on: lp, at: activity, feasibility: Tolerances.default.primalFeasibility), 0.49 / scale)
                let portfolio = CPModel.sideAllowance(at: activity * scale, scale: scale, largest: row.max()!) / scale
                #expect(abs(search - portfolio) <= 4 * portfolio.ulp, "\(row) at \(activity): \(search), \(portfolio)")
            }
        }
    }
}
