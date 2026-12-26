// The review of group MPR-03 as a whole (specification v0.2 §7.8, rows MPR-03.1 to MPR-03.7:
// doubleton equations in the MILP presolve, rule `.doubletonEquations`), by the group's
// reviewer on 2026-12-24, on the state after the two repair passes of §13.17 items 76 and 85.
// `ReviewMPR03GroupFindingTests`: one bare failing test per finding, named for what must hold.
// `ReviewMPR03GroupConfirmationTests`: what was run and found sound. Target:
// ZTronLPOptimizerTests, because the models go through `Simplex`, the search and `Automatic()`.
//
// The seeded family below is printed on request (`MPR03_DUMP=1`) so that HiGHS can be asked
// about every model outside the test; nothing is written to a file.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReviewMPR03Group {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity
    static let decades: [Double] = [1e-3, 1e-2, 0.1, 1, 10, 100, 1e3]
    static let mantissas: [Double] = [1, 2, 0.5, 3, 7, 0.3, 1.5, 0.1]

    /// A model as lists, so that the checker below reads what was written and not what a
    /// solver stored.
    struct Model: Sendable {
        var family = 0
        var n = 0
        var m = 0
        var entries: [(row: Int, col: Int, value: Double)] = []
        var c: [Double] = []
        var xl: [Double] = []
        var xu: [Double] = []
        var rl: [Double] = []
        var ru: [Double] = []
        var integer: [Int32] = []
        /// The planted point (a point of the model up to rounding, where the family has one).
        var at: [Double] = []
        var planted = 0

        var lp: CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, c0: 0, sense: .minimize, xl: xl, xu: xu,
                rl: rl, ru: ru, integerColumns: integer)
        }

        var relaxed: Model {
            var copy = self
            copy.integer = []
            return copy
        }

        /// One line that holds the model, every number as its shortest exact decimal.
        var line: String {
            func list(_ values: [Double]) -> String { values.map { "\($0)" }.joined(separator: ",") }
            let cells = entries.map { "\($0.row):\($0.col):\($0.value)" }.joined(separator: ",")
            let whole = integer.map { "\($0)" }.joined(separator: ",")
            return "n=\(n) m=\(m) c=\(list(c)) xl=\(list(xl)) xu=\(list(xu)) rl=\(list(rl)) ru=\(list(ru)) int=\(whole) a=\(cells)"
        }
    }

    static func pick(_ g: inout SeededGenerator, _ values: [Double]) -> Double {
        values[g.integer(in: 0...(values.count - 1))]
    }

    static func signed(_ g: inout SeededGenerator, _ value: Double) -> Double {
        g.chance(0.5) ? value : -value
    }

    static func entry(_ g: inout SeededGenerator) -> Double {
        let value = pick(&g, [1, 2, 3, 0.5, 4, 1.5, 0.3, 7])
        return signed(&g, value)
    }

    /// A row over some of `columns` that the planted point satisfies, with or without slack.
    static func addRow(_ model: inout Model, _ g: inout SeededGenerator, over columns: [Int], density: Double) {
        let r = model.m
        var activity = 0.0
        var count = 0
        for j in columns {
            if !g.chance(density) { continue }
            let value = entry(&g)
            model.entries.append((row: r, col: j, value: value))
            activity += value * model.at[j]
            count += 1
        }
        if count == 0 {
            let value = entry(&g)
            model.entries.append((row: r, col: columns[0], value: value))
            activity += value * model.at[columns[0]]
            count = 1
        }
        let slack = pick(&g, [0, 0.5, 1.25, 2, 3.5])
        let above = pick(&g, [0.5, 1, 2])
        switch g.integer(in: 0...4) {
        case 0, 1:
            model.rl.append(-inf)
            model.ru.append(activity + slack)
        case 2:
            model.rl.append(activity - slack)
            model.ru.append(inf)
        case 3:
            model.rl.append(activity - slack)
            model.ru.append(activity + above)
        default:
            if count >= 3 {
                model.rl.append(activity)
                model.ru.append(activity)
            } else {
                model.rl.append(-inf)
                model.ru.append(activity + slack)
            }
        }
        model.m += 1
    }

    /// The planted equation `a·t + w·x_k = b` with a new column t worth `value` at the planted
    /// point, and t in up to `others` of the rows `candidates`, their sides moved with it.
    /// Returns t.
    static func plant(
        _ model: inout Model, _ g: inout SeededGenerator, kept k: Int, a: Double, w: Double, value: Double,
        lower: Double, upper: Double, cost: Double, integer: Bool, others: Int, rows candidates: [Int],
        rhs: Double? = nil
    ) -> Int {
        let t = model.n
        let r = model.m
        model.entries.append((row: r, col: t, value: a))
        model.entries.append((row: r, col: k, value: w))
        let b = rhs ?? (a * value + w * model.at[k])
        model.rl.append(b)
        model.ru.append(b)
        model.m += 1
        model.xl.append(lower)
        model.xu.append(upper)
        model.at.append(value)
        model.c.append(cost)
        if integer { model.integer.append(Int32(t)) }
        model.n += 1
        var pool = candidates
        var left = others
        while left > 0 && !pool.isEmpty {
            let row = pool.remove(at: g.integer(in: 0...(pool.count - 1)))
            let coefficient = entry(&g)
            model.entries.append((row: row, col: t, value: coefficient))
            let shift = coefficient * value
            model.rl[row] += shift
            model.ru[row] += shift
            left -= 1
        }
        model.planted += 1
        return t
    }

    /// A box around `value` for a planted column that moves by about `unit` per unit of its
    /// partner. `open`: 1 no lower bound, 2 no upper bound, 3 neither.
    static func box(
        _ g: inout SeededGenerator, value: Double, unit: Double, integer: Bool, open: Int
    ) -> (lower: Double, upper: Double) {
        let below = unit * pick(&g, [0, 0.5, 1, 3, 10])
        let above = unit * pick(&g, [0, 0.5, 1, 3, 10])
        var lower = value - below
        var upper = value + above
        if integer {
            lower = lower.rounded(.down)
            upper = upper.rounded(.up)
        }
        if lower == upper { upper = lower + (integer ? 1 : unit) }
        if open == 1 || open == 3 { lower = -inf }
        if open == 2 || open == 3 { upper = inf }
        return (lower, upper)
    }

    /// Model `seed` of the review's family: a small mixed base (1 to 3 integer and 1 to 3
    /// continuous columns in boxes, 2 to 4 rows through a planted point) and planted
    /// equations of two columns, by `seed % 12`:
    /// 0 two continuous columns, ratios 1e-6 to 1e6; 1 a continuous and an integer column;
    /// 2 two integer columns in a whole ratio; 3 two integer columns in no whole ratio;
    /// 4 a chain of 2 to 12 equations; 5 the partner in 5 to 30 other rows; 6 costs of 1e4 to
    /// 1e14 beside 0.3; 7 values and sides of 1e5 to 1e10; 8 free and half free columns;
    /// 9 ends that cross within 1e-5; 10 ends that cross by 1e-3 or more (no point);
    /// 11 a pair that improves forever (or, one time in four, is held by a bound).
    static func model(_ seed: UInt64) -> Model {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x3D0B)
        var model = Model()
        let family = Int(seed % 12)
        model.family = family
        let ni = g.integer(in: 1...3)
        let nc = g.integer(in: 1...3)
        let base = ni + nc
        for j in 0..<base {
            let low = Double(g.integer(in: -3...2))
            let width = g.integer(in: 1...6)
            let eighths = g.integer(in: 0...8)
            let whole = g.integer(in: 0...width)
            let step = j < ni ? Double(whole) : Double(width) * Double(eighths) / 8
            model.xl.append(low)
            model.xu.append(low + Double(width))
            model.at.append(low + step)
            model.c.append(Double(g.integer(in: -6...6)) / 2)
            if j < ni { model.integer.append(Int32(j)) }
        }
        model.n = base
        let continuousPartner = ni + g.integer(in: 0...(nc - 1))
        let integerPartner = g.integer(in: 0...(ni - 1))
        var k = g.chance(0.5) ? continuousPartner : integerPartner
        if family == 0 { k = continuousPartner }
        if family == 1 || family == 2 || family == 3 { k = integerPartner }
        if family == 9 || family == 10 { model.at[k] = model.xu[k] }
        if family == 8 {
            for j in ni..<base {
                let open = g.integer(in: 0...3)
                if open == 1 || open == 3 { model.xl[j] = -inf }
                if open == 2 || open == 3 { model.xu[j] = inf }
            }
        }
        let all = Array(0..<base)
        let baseRows = g.integer(in: 2...4)
        for _ in 0..<baseRows { addRow(&model, &g, over: all, density: 0.7) }
        if family == 5 {
            let many = g.integer(in: 5...30)
            for _ in 0..<many {
                var rest = all.filter { $0 != k }
                let first = rest.remove(at: g.integer(in: 0...(rest.count - 1)))
                var columns = [k, first]
                if !rest.isEmpty && g.chance(0.5) { columns.append(rest[g.integer(in: 0...(rest.count - 1))]) }
                addRow(&model, &g, over: columns, density: 1)
            }
        }
        let rows = Array(0..<model.m)

        // One planted pair with a continuous new column, by the family's settings.
        func plantPair(partner: Int, others: Int) {
            let magnitudeA = pick(&g, mantissas)
            let magnitudeW = pick(&g, mantissas)
            let decadeA = family == 7 ? 1 : pick(&g, family == 5 ? [0.1, 1, 10] : decades)
            let decadeW = pick(&g, family == 5 ? [0.1, 1, 10] : decades)
            let a = signed(&g, magnitudeA * decadeA)
            let w = signed(&g, magnitudeW * decadeW)
            var unit = Swift.abs(w / a)
            var value = pick(&g, [0, 1, 2.5, -1.75, 0.3, 10, -4])
            if family == 7 {
                let size = pick(&g, [1e5, 1e6, 1e7, 1e8, 1e9])
                let digits = pick(&g, [1, 0.3, 2.5, 7.77])
                value = size * digits
                unit = value
            }
            let rare = g.chance(0.15)
            let which = g.integer(in: 1...3)
            let open = family == 8 ? g.integer(in: 0...3) : (rare ? which : 0)
            let ends = box(&g, value: value, unit: unit, integer: false, open: open)
            var cost = Double(g.integer(in: -6...6)) / 2
            if family == 6 {
                let size = pick(&g, [1e4, 1e6, 1e8, 1e10, 1e12, 1e14])
                let digits = pick(&g, [1, 3, 0.7])
                cost = signed(&g, size * digits)
                model.c[partner] = pick(&g, [0.3, 0.29, -0.7, 1.1, 0])
            }
            _ = plant(
                &model, &g, kept: partner, a: a, w: w, value: value, lower: ends.lower, upper: ends.upper, cost: cost,
                integer: false, others: others, rows: rows)
        }

        switch family {
        case 2:
            let scale = pick(&g, [1, 2, 0.1, 0.3, 5])
            let s = signed(&g, scale)
            let size = pick(&g, [1, 2, 3, 5, 10, 1000, 1e6])
            let r = signed(&g, size)
            let direct = g.chance(0.5)
            let value = Double(g.integer(in: -4...4))
            var lower = value - Double(g.integer(in: 0...6))
            var upper = value + Double(g.integer(in: 0...6))
            if lower == upper { upper += 1 }
            if direct && size >= 1000 && g.chance(0.7) {
                lower = value - size * 7
                upper = value + size * 7
            }
            let cost = Double(g.integer(in: -6...6)) / 2
            let others = g.integer(in: 0...2)
            _ = plant(
                &model, &g, kept: k, a: direct ? s : s * r, w: direct ? s * r : s, value: value, lower: lower,
                upper: upper, cost: cost, integer: true, others: others, rows: rows)
        case 3:
            let pairs: [(Double, Double)] = [(2, 3), (3, 2), (2, 5), (4, 6), (3, 7)]
            let pair = pairs[g.integer(in: 0...4)]
            let scale = pick(&g, [1, 0.1, 10])
            let s = signed(&g, scale)
            let value = Double(g.integer(in: -4...4))
            let lower = value - Double(g.integer(in: 0...6))
            let upper = value + Double(g.integer(in: 1...6))
            let cost = Double(g.integer(in: -6...6)) / 2
            let others = g.integer(in: 0...2)
            _ = plant(
                &model, &g, kept: k, a: s * pair.0, w: s * pair.1, value: value, lower: lower, upper: upper, cost: cost,
                integer: true, others: others, rows: rows)
        case 4:
            var previous = k
            let length = g.integer(in: 2...12)
            let fixed = pick(&g, [0.1, 0.5, 2, 3, 10, 100, -2, -10, 0.25, 1, -1])
            let varies = g.chance(0.3)
            let d = pick(&g, [-1, 0, 1, 0.5])
            for link in 0..<length {
                let drawn = pick(&g, [0.1, 0.5, 2, 3, 10, -2, 0.25])
                let ratio = varies ? drawn : fixed
                // previous − ratio·new = d
                let value = (model.at[previous] - d) / ratio
                let below = pick(&g, [0, 1, 50, 100])
                let above = pick(&g, [0.5, 2, 100])
                let isLast = link == length - 1
                let withCost = g.chance(0.3)
                let drawnCost = Double(g.integer(in: -6...6)) / 2
                let cost = (isLast || withCost) ? drawnCost : 0
                let inOne = g.chance(0.25)
                let inLast = g.integer(in: 1...2)
                let others = isLast ? inLast : (inOne ? 1 : 0)
                previous = plant(
                    &model, &g, kept: previous, a: -ratio, w: 1, value: value, lower: value - below,
                    upper: value + above, cost: cost, integer: false, others: others, rows: rows, rhs: d)
            }
        case 5:
            let long = g.chance(0.3)
            let few = g.integer(in: 0...4)
            let more = g.integer(in: 5...12)
            plantPair(partner: k, others: long ? more : few)
        case 9, 10:
            let magnitudeA = pick(&g, mantissas)
            let magnitudeW = pick(&g, mantissas)
            let decadeA = pick(&g, decades)
            let decadeW = pick(&g, decades)
            let a = signed(&g, magnitudeA * decadeA)
            let w = signed(&g, magnitudeW * decadeW)
            let q = w / a
            let near = pick(&g, [-1e-9, 0, 1e-10, 1e-9, 1e-8, 5e-8, 9e-8, 1.5e-7, 3e-7, 1e-6, 1e-5])
            let far = pick(&g, [1e-3, 0.1, 1])
            let delta = family == 9 ? near : far
            let value = pick(&g, [0, 1, 2.5, -1.75, 0.3, 10, -4])
            let b = a * value + w * model.at[k]
            // With the partner δ above its upper bound the new column is worth value − q·δ:
            // that is the bound of it which gives the partner the end "own upper bound + δ".
            let bound = value - q * delta
            let width = Swift.max(Swift.abs(q), 1e-3) * pick(&g, [1, 3, 10])
            let cost = Double(g.integer(in: -6...6)) / 2
            let others = g.integer(in: 0...2)
            _ = plant(
                &model, &g, kept: k, a: a, w: w, value: value, lower: q > 0 ? bound - width : bound,
                upper: q > 0 ? bound : bound + width, cost: cost, integer: false, others: others, rows: rows, rhs: b)
        case 11:
            // u ≥ 0 without an upper bound and better the larger it is; t = p − q·u follows it.
            let u = model.n
            let wholeU = g.chance(0.3)
            model.xl.append(0)
            model.xu.append(inf)
            model.at.append(1)
            model.c.append(-1)
            if wholeU { model.integer.append(Int32(u)) }
            model.n += 1
            let magnitudeA = pick(&g, mantissas)
            let magnitudeW = pick(&g, mantissas)
            let decadeA = pick(&g, [0.1, 1, 10, 100])
            let decadeW = pick(&g, [0.1, 1, 10, 100])
            let a = signed(&g, magnitudeA * decadeA)
            let w = signed(&g, magnitudeW * decadeW)
            let q = w / a
            let value = pick(&g, [0, 1, 2.5, -1.75, 0.3])
            let held = g.chance(0.25)
            let room = Swift.abs(q) * pick(&g, [0, 1, 4.5])
            // q > 0: t falls as u grows.
            var lower = q > 0 ? -inf : value - 2
            var upper = q > 0 ? value + 2 : inf
            if held {
                if q > 0 { lower = value - room } else { upper = value + room }
            }
            let size = pick(&g, [0, 0.5, 2])
            let cost = q > 0 ? size : -size
            _ = plant(
                &model, &g, kept: u, a: a, w: w, value: value, lower: lower, upper: upper, cost: cost, integer: false,
                others: 0, rows: rows)
        default:
            let others = g.integer(in: 0...3)
            plantPair(partner: k, others: others)
        }
        if [0, 1, 2, 6, 8].contains(family) && g.chance(0.35) {
            let partner = g.integer(in: 0...(base - 1))
            let others = g.integer(in: 0...2)
            plantPair(partner: partner, others: others)
        }
        if g.chance(0.3) {
            var order = Array(0..<model.m)
            order.shuffle(using: &g)
            var place = [Int](repeating: 0, count: model.m)
            for (new, old) in order.enumerated() { place[old] = new }
            let oldLower = model.rl
            let oldUpper = model.ru
            let oldEntries = model.entries
            model.entries = oldEntries.map { (row: place[$0.row], col: $0.col, value: $0.value) }
            model.rl = order.map { oldLower[$0] }
            model.ru = order.map { oldUpper[$0] }
        }
        return model
    }

    // MARK: The checker's rule, on the lists

    /// The rule of the independent checker of §13.4 on `x`: the largest miss of a bound, a
    /// side or a whole number, each over 1e-6·max(1, |b|) (over 1e-6 for a whole number). At
    /// most 1: the checker accepts the point. Plain sums in doubles: a judge for misses well
    /// away from 1, and the fractions of `G/scratch/judge.py` for the rest.
    static func miss(_ x: [Double], _ model: Model) -> Double {
        guard x.count == model.n, x.allSatisfy(\.isFinite) else { return .infinity }
        var worst = 0.0
        func take(_ miss: Double, _ side: Double) {
            if side.isFinite { worst = Swift.max(worst, miss / Swift.max(1, Swift.abs(side))) }
        }
        for j in 0..<model.n {
            take(model.xl[j] - x[j], model.xl[j])
            take(x[j] - model.xu[j], model.xu[j])
        }
        for j in model.integer { worst = Swift.max(worst, Swift.abs(x[Int(j)] - x[Int(j)].rounded())) }
        var activity = [Double](repeating: 0, count: model.m)
        for cell in model.entries { activity[cell.row] += cell.value * x[cell.col] }
        for i in 0..<model.m {
            take(model.rl[i] - activity[i], model.rl[i])
            take(activity[i] - model.ru[i], model.ru[i])
        }
        return worst / 1e-6
    }

    /// How far the duals `y` are from the signs the point `x` asks of them: d = c − Aᵀy must
    /// not be positive on a column above its lower bound nor negative below its upper bound
    /// (over max(1, |c_j|)), and y must not be positive on a row above its lower side nor
    /// negative below its upper side.
    static func dualMiss(_ x: [Double], _ y: [Double], _ model: Model) -> Double {
        guard x.count == model.n, y.count == model.m else { return .infinity }
        var d = model.c
        var activity = [Double](repeating: 0, count: model.m)
        for cell in model.entries {
            d[cell.col] -= cell.value * y[cell.row]
            activity[cell.row] += cell.value * x[cell.col]
        }
        func room(_ side: Double) -> Double { 1e-6 * Swift.max(1, Swift.abs(side)) }
        var worst = 0.0
        for j in 0..<model.n {
            let aboveLower = model.xl[j] == -inf || x[j] > model.xl[j] + room(model.xl[j])
            let belowUpper = model.xu[j] == inf || x[j] < model.xu[j] - room(model.xu[j])
            let scale = Swift.max(1, Swift.abs(model.c[j]))
            if aboveLower { worst = Swift.max(worst, d[j] / scale) }
            if belowUpper { worst = Swift.max(worst, -d[j] / scale) }
        }
        for i in 0..<model.m {
            let aboveLower = model.rl[i] == -inf || activity[i] > model.rl[i] + room(model.rl[i])
            let belowUpper = model.ru[i] == inf || activity[i] < model.ru[i] - room(model.ru[i])
            if aboveLower { worst = Swift.max(worst, y[i]) }
            if belowUpper { worst = Swift.max(worst, -y[i]) }
        }
        return worst
    }

    // MARK: The solves

    struct Outcome: Sendable {
        var status = "none"
        var objective = Double.nan
        /// `miss(_:_:)` of the returned point; NaN without a point.
        var miss = Double.nan
        /// `dualMiss(_:_:_:)`; NaN without duals.
        var dual = Double.nan

        var text: String { "\(status),\(objective),\(miss),\(dual)" }
        var isUnbounded: Bool { status == "unbounded" || status == "infOrUnb" }
        var hasNoPoint: Bool { status == "infeasible" || status == "infOrUnb" }
    }

    static func word(_ status: SolveStatus) -> String {
        switch status {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        case .infeasibleOrUnbounded: return "infOrUnb"
        case .feasible: return "feasible"
        case .noSolution: return "noSolution"
        case .numericalFailure: return "numFail"
        }
    }

    static func judged(
        _ status: SolveStatus, _ objective: Double?, _ point: [Double]?, _ duals: [Double]?, _ model: Model
    ) -> Outcome {
        var outcome = Outcome()
        outcome.status = word(status)
        outcome.objective = objective ?? .nan
        if let point {
            outcome.miss = miss(point, model)
            if let duals { outcome.dual = dualMiss(point, duals, model) }
        }
        return outcome
    }

    static func context() -> SolveContext {
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 60
        return context
    }

    /// The search, one thread, exact gap, deterministic.
    static func search(_ model: Model, presolve: MILPPresolve, primal: Bool = false) async -> Outcome {
        let gap = Gap(relative: 1e-9, absolute: 1e-9)
        do {
            let answer = try await BranchAndBound(
                engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: presolve, gap: gap, deterministic: true
            ).solve(model.lp, context: context())
            return judged(answer.status, answer.objectiveValue, answer.primal, nil, model)
        } catch {
            return Outcome(status: "threw")
        }
    }

    /// The reduced problem of mode `.reduceMILP` under `rules`, searched without a further
    /// presolve, and the answer expanded: what `presolve: .reduce` does, with the rule set
    /// in the caller's hand (the search has no switch for the rule).
    static func reducedSearch(_ model: Model, rules: Rules) async -> (outcome: Outcome, fired: Int, pre: String) {
        let pre = Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: rules))
        let fired = pre.statistics.fired(.doubletonEquations)
        let described = "\(pre.outcome)"
        let name = String(described.prefix(while: { $0 != "(" }))
        if case .infeasible = pre.outcome { return (Outcome(status: "infeasible"), fired, name) }
        if pre.reduced.n == 0 {
            let point = pre.expandPrimal([])
            var outcome = Outcome(status: "optimal")
            outcome.objective = model.lp.objective(at: point)
            outcome.miss = miss(point, model)
            return (outcome, fired, name)
        }
        do {
            let answer = try await BranchAndBound(
                engine: Simplex(.dual), presolve: .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9),
                deterministic: true
            ).solve(pre.reduced, context: context())
            var outcome = Outcome(status: word(answer.status))
            if let reducedPoint = answer.primal {
                let point = pre.expandPrimal(reducedPoint)
                outcome.objective = model.lp.objective(at: point)
                outcome.miss = miss(point, model)
            }
            return (outcome, fired, name)
        } catch {
            return (Outcome(status: "threw"), fired, name)
        }
    }

    /// The relaxation through `Simplex(.dual)`: without presolve, with the default presolve,
    /// or with the presolve of mode `.full` under `rules`.
    static func linear(_ model: Model, presolve: Bool, rules: Rules? = nil) async -> Outcome {
        var engine = Simplex(.dual, presolve: presolve)
        if let rules { engine.presolveOptions = Presolve.Options(rules: rules) }
        do {
            let answer = try await engine.solve(model.lp.relaxed(), context: context())
            return judged(answer.status, answer.objectiveValue, answer.primal, answer.dual, model.relaxed)
        } catch {
            return Outcome(status: "threw")
        }
    }

    static func automatic(_ model: Model) async -> Outcome {
        do {
            let answer = try await Automatic().solve(model.lp, context: context())
            return judged(answer.status, answer.objectiveValue, answer.primal, nil, model)
        } catch {
            return Outcome(status: "threw")
        }
    }

    /// Whether two answers to one model say the same: the same status (an undecided
    /// "infeasible or unbounded" beside either of the two), and for two optima values within
    /// 1e-6 of the larger of 1 and their size.
    static func agree(_ one: Outcome, _ other: Outcome) -> Bool {
        if one.status != other.status {
            if one.status == "infOrUnb" { return other.isUnbounded || other.hasNoPoint }
            if other.status == "infOrUnb" { return one.isUnbounded || one.hasNoPoint }
            return false
        }
        guard one.status == "optimal" else { return true }
        let size = Swift.max(1, Swift.abs(one.objective), Swift.abs(other.objective))
        return Swift.abs(one.objective - other.objective) <= 1e-6 * size
    }

    static func environment(_ name: String) -> Int? {
        ProcessInfo.processInfo.environment[name].flatMap { Int($0) }
    }

    /// Solves models `seeds` every way and prints one line each; returns the lines of the
    /// models on which the rule changed an answer or returned a point the checker refuses.
    /// What `run` found: the lines of the models on which two solves differ, the seeds on
    /// which the rule is the difference (the same reduction with the rule and without it
    /// answer differently), and the seeds on which the search with the rule answers
    /// "optimal" with a point the checker's rule refuses.
    struct Report: Sendable {
        var flagged: [String] = []
        var ruleSide: [UInt64] = []
        var refused: [UInt64] = []
    }

    static func run(_ seeds: Range<UInt64>) async -> Report {
        let dump = environment("MPR03_DUMP") ?? 0
        var report = Report()
        for seed in seeds {
            let model = Self.model(seed)
            if dump == 1 { print("@@M seed=\(seed) fam=\(model.family) \(model.line)") }
            let on = await search(model, presolve: .reduce)
            let off = await search(model, presolve: .boundsOnly)
            let withRule = Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: .milp))
            let fired = withRule.statistics.fired(.doubletonEquations)
            let linearOn = await linear(model, presolve: true, rules: .milp)
            let linearDefault = await linear(model, presolve: true)
            let linearOff = await linear(model, presolve: false)
            let full = Presolve.run(model.lp.relaxed(), mode: .full, options: .init(rules: .milp))
            let firedFull = full.statistics.fired(.doubletonEquations)
            var line = "@@R seed=\(seed) fam=\(model.family) fired=\(fired) firedLP=\(firedFull)"
            line += " son=\(on.text) soff=\(off.text)"
            line += " xon=\(linearOn.text) xdef=\(linearDefault.text) xno=\(linearOff.text)"
            var bad: [String] = []
            if !agree(on, off) { bad.append("search") }
            if on.status == "optimal" && !(on.miss <= 1) { bad.append("searchPoint") }
            if !agree(linearOn, linearOff) { bad.append("lp") }
            if linearOn.status == "optimal" && !(linearOn.miss <= 1) { bad.append("lpPoint") }
            if (seed / 12) % 3 == 1 {
                let primal = await search(model, presolve: .reduce, primal: true)
                let primalOff = await search(model, presolve: .boundsOnly, primal: true)
                line += " sonp=\(primal.text) soffp=\(primalOff.text)"
                if !agree(primal, primalOff) { bad.append("searchPrimal") }
                if primal.status == "optimal" && !(primal.miss <= 1) { bad.append("searchPrimalPoint") }
            }
            if (seed / 12) % 6 == 0 {
                let facade = await automatic(model)
                line += " aut=\(facade.text)"
                if !agree(facade, off) { bad.append("automatic") }
            }
            if !bad.isEmpty {
                // Whose answer it is: the same reduction without the rule.
                let without = await reducedSearch(model, rules: Rules.milp.subtracting(.doubletonEquations))
                let kept = await reducedSearch(model, rules: .milp)
                line += " roff=\(without.outcome.text) ron=\(kept.outcome.text)"
                line += " pre=\(kept.pre) bad=\(bad.joined(separator: "+"))"
                report.flagged.append(line)
                if !agree(kept.outcome, without.outcome) { report.ruleSide.append(seed) }
                if on.status == "optimal" && !(on.miss <= 1) { report.refused.append(seed) }
                if dump == 2 { print("@@M seed=\(seed) fam=\(model.family) \(model.line)") }
            }
            print(line)
        }
        return report
    }

    /// The model of a line as `Model.line` writes it (and `@@M` prints it).
    static func fixed(_ line: String) -> Model {
        var model = Model()
        func numbers(_ text: Substring) -> [Double] {
            text.split(separator: ",").map { cell -> Double in
                if cell == "inf" { return Double.infinity }
                if cell == "-inf" { return -Double.infinity }
                return Double(String(cell)) ?? Double.nan
            }
        }
        for field in line.split(separator: " ") {
            guard let cut = field.firstIndex(of: "=") else { continue }
            let key = field[field.startIndex..<cut]
            let value = field[field.index(after: cut)...]
            switch key {
            case "n": model.n = Int(value) ?? 0
            case "m": model.m = Int(value) ?? 0
            case "c": model.c = numbers(value)
            case "xl": model.xl = numbers(value)
            case "xu": model.xu = numbers(value)
            case "rl": model.rl = numbers(value)
            case "ru": model.ru = numbers(value)
            case "int": model.integer = value.split(separator: ",").compactMap { Int32(String($0)) }
            case "a":
                for cell in value.split(separator: ",") {
                    let parts = cell.split(separator: ":")
                    guard parts.count == 3, let row = Int(String(parts[0])), let col = Int(String(parts[1])),
                        let number = Double(String(parts[2]))
                    else { continue }
                    model.entries.append((row: row, col: col, value: number))
                }
            default: continue
            }
        }
        return model
    }

    // The models of the findings, as the seeded family printed them (`@@M`).

    /// Seed 895. The point (1, −3, −1, 1, 2.5e9) holds every row and bound exactly, objective 6.
    static let twoSubstitutions =
        "n=5 m=5 c=2.5,-0.5,1.0,3.0,0.0 xl=-2.0,-3.0,-3.0,1.0,1250000000.0 xu=3.0,-1.0,0.0,2.0,27500000000.0"
        + " rl=-2500000002.5,10000000014.5,9999999997.5,-7.5,749999999.979"
        + " ru=-2500000001.0,10000000014.5,inf,-6.5,749999999.979 int=0,1,2"
        + " a=0:0:-0.5,0:2:-1.5,0:3:-3.0,0:4:-1.0,1:1:-3.0,1:2:-1.5,1:3:4.0,1:4:4.0,2:0:-2.0,2:1:0.5,2:3:1.0,2:4:4.0"
        + ",3:0:1.5,3:1:3.0,4:4:0.3,4:1:0.007"

    /// Seed 29346. The optimum is −0.975 at (−1, 1.75, 0).
    static let costOfThirtyThousand =
        "n=3 m=5 c=1.5,0.3,30000.0 xl=-1.0,-2.0,-42000000.0 xu=1.0,3.0,14000000.0"
        + " rl=-inf,7.0,-inf,-3.125,-12250.0 ru=6.875,inf,0.0,inf,-12250.0 int=0"
        + " a=0:0:-4.0,0:1:0.5,0:2:4.0,1:1:4.0,2:0:-1.5,2:1:-2.0,2:2:4.0,3:1:-1.5,4:2:0.0005,4:1:-7000.0"

    /// Seed 48438. The optimum is 1009.4904761904762 at (3, 52/21, 0, 1/7, 0).
    static let costOfSevenHundredBillion =
        "n=5 m=4 c=1.1,2.5,0.29,7000.0,-700000000000.0 xl=1.0,-2.0,0.0,-inf,-inf xu=7.0,3.0,2.0,inf,inf"
        + " rl=-10.25,12.0,1000.0,30.0 ru=inf,12.0,1000.0,30.0 int=0"
        + " a=0:0:-3.0,1:0:1.5,1:1:3.0,1:2:-1.0,1:3:0.5,1:4:0.5,2:3:7000.0,2:2:-3000.0,3:4:0.003,3:0:10.0"

    /// Seed 43507. The point (−1, 2, 2, −2.125, 3, 777000000) holds every row and bound
    /// exactly, objective 2.5.
    static let sideOfEightyMillion =
        "n=6 m=5 c=-1.5,2.0,1.5,0.0,-2.0,0.0 xl=-3.0,1.0,2.0,-3.0,2.0,-6993000000.0 xu=-1.0,6.0,3.0,2.0,5.0,3108000000.0"
        + " rl=-inf,-inf,-7.625,-10.0,77699999.998 ru=10.6,5.625,-4.625,inf,77699999.998 int=0,1,2"
        + " a=0:0:-3.0,0:1:0.3,0:3:0.5,0:4:-0.5,1:2:3.0,1:4:-1.0,2:0:-0.5,2:1:-7.0,2:2:4.0,2:3:1.0,3:0:-2.0,3:1:1.5"
        + ",3:2:-1.5,3:4:-4.0,4:5:0.1,4:2:-0.001"

    /// Seed 10195. HiGHS 1.16.1: optimal, −2500000006.070513.
    static let sidesOfBillions =
        "n=5 m=3 c=1.5,2.0,-1.0,-0.5,-1.0 xl=1.0,-2.0,0.0,2.0,-22500000000.0 xu=2.0,4.0,4.0,5.0,27500000000.0"
        + " rl=5000000005.0,-7500000000.05,3749999999.99 ru=5000000005.0,-7499999998.55,3749999999.99 int=0,1"
        + " a=0:0:1.5,0:1:-1.5,0:2:1.5,0:3:-0.5,1:1:-3.0,1:2:-3.0,1:3:-0.3,2:4:1.5,2:0:-0.010000000000000002"
        + ",0:4:2.0,1:4:-3.0"

    /// Seed 64504: a chain of twelve equations `x_k − 100 x_next = −1` under the whole column x1.
    /// The default search answers 0.4191919191919192 with x1 = 1.
    static let chainOfTwelve = [
        "n=16 m=16 c=1.0,2.0,-0.5,2.5,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,-2.5,-2.5,-3.0 xl=-3.0,0.0,1.0,",
        "2.0,-0.98,-99.9898,-49.989898,0.01010102,-99.9898989898,0.010101010102000001,-49.98989898989898,",
        "-49.98989898989899,0.010101010101010102,0.010101010101010102,0.010101010101010102,",
        "-0.98989898989899 xu=-2.0,2.0,7.0,5.0,100.02,100.0102,0.510102,2.01010102,2.0101010102,",
        "2.010101010102,100.01010101010102,100.01010101010101,0.51010101010101,2.01010101010101,",
        "0.51010101010101,100.01010101010101 rl=-1.0,-1.0,-0.4071969696969697,-1.0,-1.0,-1.0,-1.0,-1.0,",
        "-inf,-inf,-1.0,-1.0,-1.0,-1.0,-1.0,-inf ru=-1.0,-1.0,inf,-1.0,-1.0,-1.0,-1.0,-1.0,-8.2050505051,",
        "5.590151515151516,-1.0,-1.0,-1.0,-1.0,-1.0,1.9595959595959596 int=0,1,2 a=9:1:-0.3,9:3:1.0,",
        "8:1:-4.0,8:2:0.3,8:3:-4.0,15:0:-0.5,2:1:-2.0,2:3:1.5,13:4:-100.0,13:1:1.0,3:5:-100.0,3:4:1.0,",
        "11:6:-100.0,11:5:1.0,12:7:-100.0,12:6:1.0,6:8:-100.0,6:7:1.0,8:8:-0.5,14:9:-100.0,14:8:1.0,",
        "0:10:-100.0,0:9:1.0,10:11:-100.0,10:10:1.0,7:12:-100.0,7:11:1.0,5:13:-100.0,5:12:1.0,",
        "1:14:-100.0,1:13:1.0,9:14:1.5,4:15:-100.0,4:14:1.0,15:15:-4.0,2:15:3.0",
    ].joined()

    /// A model of about 100,000 entries: 10,000 columns in boxes (every third whole), 14,000
    /// rows of 5 entries through a planted point, and 15,000 planted equations of two columns,
    /// each with a new continuous column that has a cost.
    static func large() -> CompiledLP {
        var g = SeededGenerator(seed: 0x1A26E)
        let base = 10_000
        var entries: [(row: Int, col: Int, value: Double)] = []
        var xl: [Double] = []
        var xu: [Double] = []
        var at: [Double] = []
        var c: [Double] = []
        var integer: [Int32] = []
        for j in 0..<base {
            xl.append(0)
            xu.append(10)
            at.append(Double(g.integer(in: 0...10)))
            c.append(Double(g.integer(in: -6...6)) / 2)
            if j % 3 == 0 { integer.append(Int32(j)) }
        }
        var rl: [Double] = []
        var ru: [Double] = []
        for r in 0..<14_000 {
            var activity = 0.0
            let start = g.integer(in: 0...(base - 1))
            for step in 0..<5 {
                let j = (start + step * 1_237) % base
                let value = entry(&g)
                entries.append((row: r, col: j, value: value))
                activity += value * at[j]
            }
            rl.append(-inf)
            ru.append(activity + Double(g.integer(in: 0...4)))
        }
        var n = base
        for index in 0..<15_000 {
            let k = g.integer(in: 0...(base - 1))
            let a = entry(&g)
            let w = entry(&g)
            let value = Double(g.integer(in: 0...8)) / 2
            let r = 14_000 + index
            entries.append((row: r, col: n, value: a))
            entries.append((row: r, col: k, value: w))
            let b = a * value + w * at[k]
            rl.append(b)
            ru.append(b)
            // One entry in a row above, so that the column is not alone in its equation.
            let other = g.integer(in: 0...13_999)
            let coefficient = entry(&g)
            entries.append((row: other, col: n, value: coefficient))
            ru[other] += coefficient * value
            xl.append(value - 40)
            xu.append(value + 40)
            c.append(Double(g.integer(in: -6...6)) / 2)
            n += 1
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 29_000, cols: n, entries), c: c, c0: 0, sense: .minimize, xl: xl, xu: xu,
            rl: rl, ru: ru, integerColumns: integer)
    }

    static func seconds(_ body: () -> Void) -> Double {
        let clock = ContinuousClock()
        let start = clock.now
        body()
        let elapsed = start.duration(to: clock.now)
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
    }
}

@Suite struct ReviewMPR03GroupConfirmationTests {
    typealias Support = ReviewMPR03Group
    typealias Rules = Presolve.Options.Rules

    /// Where the rule runs: in `Rules.milp` and in no other named set, so in the search with
    /// `presolve: .reduce` and in no default (the default search is `.boundsOnly`, the default
    /// LP presolve has `Rules.all`).
    @Test func theRuleIsInNoDefault() {
        #expect(Rules.milp.contains(.doubletonEquations))
        #expect(!Rules.all.contains(.doubletonEquations))
        #expect(!Presolve.Options().rules.contains(.doubletonEquations))
        #expect(BranchAndBound(engine: Simplex(.dual)).presolve == .boundsOnly)
        #expect(BranchAndBound(engine: Simplex(.dual)).presolveRules == Rules.all)
        var fired = (milp: 0, defaultLP: 0, fullWithRule: 0, boundsOnly: 0)
        for seed in 0..<60 as Range<UInt64> {
            let lp = Support.model(seed).lp
            fired.milp += Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp)).statistics.fired(.doubletonEquations)
            fired.defaultLP += Presolve.run(lp.relaxed()).statistics.fired(.doubletonEquations)
            fired.fullWithRule +=
                Presolve.run(lp.relaxed(), mode: .full, options: .init(rules: .milp)).statistics.fired(.doubletonEquations)
            fired.boundsOnly +=
                Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .milp)).statistics.fired(.doubletonEquations)
        }
        print("@@F \(fired)")
        #expect(fired.milp > 20 && fired.fullWithRule > 20 && fired.defaultLP == 0 && fired.boundsOnly == 0, "\(fired)")
    }

    /// The seeded family (twelve kinds of planted doubletons; 150 models a part, 3,600 in
    /// all, or `MPR03_PER` a part from `MPR03_FROM`): with the rule in the rule set the
    /// search answers what the same reduction answers without it, and no "optimal" of it
    /// comes with a point that the checker's rule refuses. The models named are the ones on
    /// which the rule is the difference today; each is in the report, and seed 895 has a
    /// failing test of its own.
    @Test(arguments: 0..<24) func withTheRuleTheSearchAnswersWhatItAnswersWithoutIt(_ part: Int) async {
        let per = Support.environment("MPR03_PER") ?? 150
        let from = Support.environment("MPR03_FROM") ?? 0
        let first = UInt64(from + part * per)
        let report = await Support.run(first..<(first + UInt64(per)))
        let named: Set<UInt64> = [895, 1746, 9270, 29346, 48438, 55866]
        let unnamed = report.ruleSide.filter { !named.contains($0) }
        #expect(unnamed.isEmpty, "the rule is the difference on \(unnamed)")
        #expect(report.refused.isEmpty, "optimal with a refused point on \(report.refused)")
    }

    /// What the rule costs on a model of 100,000 entries: the presolve of mode `.reduceMILP`
    /// with the rule and without, the better of two runs each. Printed; the limit asked is
    /// loose (the rule may cost as much again as the whole presolve without it, and a second).
    @Test func whatTheRuleCostsOnAModelOfAHundredThousandEntries() {
        let lp = Support.large()
        var best = (on: Double.infinity, off: Double.infinity)
        var fired = 0
        var size = (on: (0, 0), off: (0, 0))
        for _ in 0..<2 {
            best.off = min(
                best.off,
                Support.seconds {
                    let pre = Presolve.run(
                        lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
                    size.off = (pre.reduced.n, pre.reduced.m)
                })
            best.on = min(
                best.on,
                Support.seconds {
                    let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
                    fired = pre.statistics.fired(.doubletonEquations)
                    size.on = (pre.reduced.n, pre.reduced.m)
                })
        }
        var line = "@@T entries=\(lp.nnz) on=\(best.on) off=\(best.off) fired=\(fired)"
        line += " reduced on=\(size.on) off=\(size.off)"
        print(line)
        #expect(fired > 5_000, "\(fired) substitutions")
        #expect(best.on <= 2 * best.off + 1, "\(best)")
    }

    /// What the presolve and the search do on the models that `MPR03_SEEDS` names (a list of
    /// seeds with commas): printed, nothing asked. Without the variable the test says nothing.
    @Test func whatHappensOnTheModelsNamed() async throws {
        guard let text = ProcessInfo.processInfo.environment["MPR03_SEEDS"] else { return }
        let exact = Gap(relative: 1e-9, absolute: 1e-9)
        for seed in text.split(separator: ",").compactMap({ UInt64($0) }) {
            let model = Support.model(seed)
            let lp = model.lp
            print("@@M seed=\(seed) fam=\(model.family) \(model.line)")
            let sets: [(String, Rules)] = [("with", Rules.milp), ("without", Rules.milp.subtracting(.doubletonEquations))]
            for (name, rules) in sets {
                let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
                print("@@D \(seed) \(name): outcome \(pre.outcome)")
                print("@@D \(seed) \(name): \(pre.statistics)")
                for step in pre.steps { print("@@D \(seed) \(name): step \(step)") }
                let r = pre.reduced
                print("@@D \(seed) \(name): reduced n=\(r.n) m=\(r.m) columns=\(pre.columnOrigin) rows=\(pre.rowOrigin)")
                print("@@D \(seed) \(name): c=\(r.c) c0=\(r.c0) int=\(r.integerColumns)")
                print("@@D \(seed) \(name): xl=\(r.xl)")
                print("@@D \(seed) \(name): xu=\(r.xu)")
                for i in 0..<r.m {
                    var cells: [String] = []
                    for p in r.aT.range(ofColumn: i) { cells.append("\(r.aT.values[p])*y\(r.aT.rowIndex[p])") }
                    print("@@D \(seed) \(name): row \(i): \(r.rl[i]) <= \(cells.joined(separator: " + ")) <= \(r.ru[i])")
                }
                guard r.n > 0 else {
                    if case .infeasible = pre.outcome { continue }
                    let point = pre.expandPrimal([])
                    print("@@D \(seed) \(name): the presolve's point \(point) objective \(lp.objective(at: point))")
                    continue
                }
                let root = try await Simplex(.dual, presolve: false).solve(r.relaxed(), context: Support.context())
                var line = "@@D \(seed) \(name): root LP \(root.status) \(String(describing: root.objectiveValue))"
                line += " at \(String(describing: root.primal))"
                print(line)
                let answer = try await BranchAndBound(
                    engine: Simplex(.dual), presolve: .boundsOnly, gap: exact, deterministic: true
                ).solve(r, context: Support.context())
                line = "@@D \(seed) \(name): search of the reduced problem \(answer.status)"
                line += " \(String(describing: answer.objectiveValue)) bound \(String(describing: answer.bound))"
                line += " nodes \(answer.nodesProcessed) warnings \(answer.warnings)"
                print(line)
                if let reducedPoint = answer.primal {
                    let point = pre.expandPrimal(reducedPoint)
                    line = "@@D \(seed) \(name): reduced point \(reducedPoint) expanded \(point)"
                    line += " objective \(lp.objective(at: point)) miss \(Support.miss(point, model))"
                    print(line)
                }
            }
            for (name, presolve) in [("reduce", MILPPresolve.reduce), ("boundsOnly", MILPPresolve.boundsOnly)] {
                for primal in [false, true] {
                    let answer = try await BranchAndBound(
                        engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: presolve, gap: exact,
                        deterministic: true
                    ).solve(lp, context: Support.context())
                    var line = "@@D \(seed) search \(name) \(primal ? "primal" : "dual"): \(answer.status)"
                    line += " \(String(describing: answer.objectiveValue)) bound \(String(describing: answer.bound))"
                    line += " nodes \(answer.nodesProcessed) warnings \(answer.warnings)"
                    line += " point \(String(describing: answer.primal))"
                    print(line)
                }
                let plain = try await BranchAndBound(engine: Simplex(.dual), presolve: presolve).solve(
                    lp, context: Support.context())
                var line = "@@D \(seed) search \(name), every default else: \(plain.status)"
                line += " \(String(describing: plain.objectiveValue)) bound \(String(describing: plain.bound))"
                line += " nodes \(plain.nodesProcessed) warnings \(plain.warnings) point \(String(describing: plain.primal))"
                print(line)
            }
            let facade = try await Automatic().solve(lp, context: Support.context())
            print("@@D \(seed) Automatic(): \(facade.status) \(String(describing: facade.objectiveValue))")
            for (name, rules) in [("full with the rule", Rules.milp), ("default", Rules.all)] {
                var engine = Simplex(.dual)
                engine.presolveOptions = Presolve.Options(rules: rules)
                let answer = try await engine.solve(lp.relaxed(), context: Support.context())
                var line = "@@D \(seed) relaxation, \(name): \(answer.status) \(String(describing: answer.objectiveValue))"
                line += " at \(String(describing: answer.primal)) warnings \(answer.warnings)"
                print(line)
            }
        }
    }

    /// How often the rule fires on the MIPLIB 3 models of the corpus (`MPR03_CORPUS` names a
    /// folder of `.mps` files; without it the test says nothing).
    @Test func howOftenTheRuleFiresOnTheCorpus() throws {
        guard let directory = ProcessInfo.processInfo.environment["MPR03_CORPUS"] else { return }
        let names = try FileManager.default.contentsOfDirectory(atPath: directory).filter { $0.hasSuffix(".mps") }.sorted()
        for name in names {
            let lp = try MPSFormat.read(contentsOf: URL(fileURLWithPath: directory).appendingPathComponent(name))
            let on = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            let off = Presolve.run(
                lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
            let full = Presolve.run(lp.relaxed(), mode: .full, options: .init(rules: .milp))
            var line = "@@C \(name) n=\(lp.n) m=\(lp.m) entries=\(lp.nnz)"
            line += " fired=\(on.statistics.fired(.doubletonEquations))"
            line += " reduced on=\(on.reduced.n)x\(on.reduced.m) off=\(off.reduced.n)x\(off.reduced.m)"
            line += " firedLP=\(full.statistics.fired(.doubletonEquations))"
            print(line)
        }
    }
}

/// The findings of the group review of MPR-03, each a failing test. The first three are the
/// rule's (the search with `presolve: .reduce`); the last two are by-catch in the default
/// search, where the rule does not run.
@Suite struct ReviewMPR03GroupFindingTests {
    typealias Support = ReviewMPR03Group

    /// Critical, behind the option. Two substitutions (x0 through `1.5 x0 + 3 x1 = −7.5`, x4
    /// through `0.3 x4 + 0.007 x1 = 749999999.979`) shift the sides of the rows of 1e10 by
    /// 4·2499999999.93; what is left of them, 14.78 and −12.22, is off by 6.9e-7 each, in
    /// opposite senses, and the search of the reduced problem runs empty after 3 nodes. The
    /// search answers "infeasible"; the model has the point (1, −3, −1, 1, 2.5e9), exact, and
    /// HiGHS 1.16.1, the search with `.boundsOnly` and the same reduction without the rule
    /// answer 6.
    @Test func aModelWithAPointIsNotInfeasibleBehindTwoSubstitutions() async throws {
        let model = Support.fixed(Support.twoSubstitutions)
        #expect(Support.miss([1, -3, -1, 1, 2.5e9], model) <= 1)
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
            model.lp, context: Support.context())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - 6) <= 1e-4 * 6)
    }

    /// High, behind the option. The rule hands the bound x1 ≥ 1.75 on to x2 through
    /// `0.0005 x2 − 7000 x1 = −12250` as x2 ≥ −1.2434e-8, where the exact end is 0; the
    /// column, cost 30000, is then put on that end, and the search answers "optimal"
    /// −0.975373, 3.7 times its default gap below the optimum −0.975 that HiGHS 1.16.1, the
    /// search with `.boundsOnly` and the same reduction without the rule give. The point
    /// returned passes the checker's rule (x1 is 9e-16 below its bound).
    @Test func aColumnWithACostIsNotPutOnAnEndMovedOutward() async throws {
        let model = Support.fixed(Support.costOfThirtyThousand)
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
            model.lp, context: Support.context())
        #expect(answer.status == .optimal)
        #expect(abs((answer.objectiveValue ?? .nan) + 0.975) <= 1e-4, "\(String(describing: answer.objectiveValue))")
    }

    /// High, behind the option. With the rule in the rule set the free column x4, cost
    /// −7e11, is left with the upper end 1.18e-12 (the exact one is 0: x0 = 3 and
    /// `0.003 x4 + 10 x0 = 30`) and is put on it: "optimal" 1008.6615, 8.2 times the default
    /// gap below the optimum 1009.4904761904762 that HiGHS 1.16.1, the search with
    /// `.boundsOnly` and the same reduction without the rule give.
    @Test func anEndMovedOutwardCostsNoMoreThanTheGap() async throws {
        let model = Support.fixed(Support.costOfSevenHundredBillion)
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
            model.lp, context: Support.context())
        #expect(answer.status == .optimal)
        let optimum = 1009.4904761904762
        #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-4 * optimum, "\(String(describing: answer.objectiveValue))")
    }

    /// High, critical by the letter, behind the option. A chain of twelve equations
    /// `x_k − 100 x_next = −1` hangs under the whole column x1. With the rule in the rule set
    /// the presolve fixes x1 at 2 and the search answers "optimal" 3.3566919192. The default
    /// search, the same reduction without the rule and HiGHS 1.16.1 answer 0.4191919192 with
    /// x1 = 1, at a point that the checker's rule accepts (in fractions it misses by 4.8e-5 of
    /// what the rule allows). The step on row 14 raises the lower end of the kept column x7
    /// by 8.3e-15, the rounding of the bound of x9 times 1e4, and the four equations above
    /// make 8.3e-7 of it at x1. Taken exactly the stored model has no point at all (the
    /// bounds of x13 and x14 ask x1 ≥ 8586), so every answer on it is one by tolerance.
    /// Written after the reviewer's last build: parsed, not compiled.
    @Test func aChainDoesNotLoseAWholeValueThatTheCheckerAccepts() async throws {
        let model = Support.fixed(Support.chainOfTwelve)
        let plain = try await BranchAndBound(engine: Simplex(.dual)).solve(model.lp, context: Support.context())
        #expect(Support.miss(plain.primal ?? [], model) <= 1, "this holds today")
        #expect(abs((plain.objectiveValue ?? .nan) - 0.4191919191919192) <= 1e-6, "this holds today")
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
            model.lp, context: Support.context())
        #expect(answer.status == .optimal)
        #expect(abs((answer.objectiveValue ?? .nan) - 0.4191919191919192) <= 1e-4, "\(String(describing: answer.objectiveValue))")
    }

    /// By-catch, critical, in the default search and in `Automatic()`; the rule does not run
    /// there. `0.1 x5 − 0.001 x2 = 77699999.998` with x2 whole in [2, 3]: the search answers
    /// "optimal" 6.5 with x2 = 3, and the point (−1, 2, 2, −2.125, 3, 777000000) holds every
    /// row and bound exactly at 2.5, which is what HiGHS 1.16.1 and the search with
    /// `presolve: .reduce` answer.
    @Test func theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion() async throws {
        let model = Support.fixed(Support.sideOfEightyMillion)
        #expect(Support.miss([-1, 2, 2, -2.125, 3, 777_000_000], model) <= 1)
        let answer = try await BranchAndBound(engine: Simplex(.dual)).solve(model.lp, context: Support.context())
        #expect(answer.status == .optimal)
        #expect(abs((answer.objectiveValue ?? .nan) - 2.5) <= 1e-4 * 2.5, "\(String(describing: answer.objectiveValue))")
        let facade = try await Automatic().solve(model.lp, context: Support.context())
        #expect(abs((facade.objectiveValue ?? .nan) - 2.5) <= 1e-4 * 2.5, "\(String(describing: facade.objectiveValue))")
    }

    /// By-catch, critical, in the default search; the rule does not run there. Sides of 3.7e9
    /// to 7.5e9: the search answers "infeasible"; HiGHS 1.16.1 and the search with
    /// `presolve: .reduce` answer −2500000006.070513, at a point the checker's rule accepts.
    @Test func theDefaultSearchFindsThePointBehindSidesOfBillions() async throws {
        let model = Support.fixed(Support.sidesOfBillions)
        let reduced = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
            model.lp, context: Support.context())
        #expect(reduced.status == .optimal, "this holds today")
        #expect(Support.miss(reduced.primal ?? [], model) <= 1, "this holds today")
        let answer = try await BranchAndBound(engine: Simplex(.dual)).solve(model.lp, context: Support.context())
        #expect(answer.status == .optimal, "\(answer.status)")
    }
}
