// Review of group PRE-23 (rule M3 of specification v0.2 §7.3, integer rows), 2026-12-22.
// Findings are bare tests that fail on purpose (`ReviewPRE23FindingTests`); confirmations
// pass (`ReviewPRE23ConfirmationTests`). Nothing here is repaired.
//
// The oracle of this file is its own: every integer point of a small box, the rows' values
// computed in doubles and checked to be exact (each product by a fused multiply-add, each sum
// by the two-sum error), so that "kept" and "lost" are exact statements about the model as
// the doubles hold it, with no tolerance (`ReviewPRE23Oracle`).

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// Exact integer points of small models, and the models the review runs M3 on.
enum ReviewPRE23Oracle {
    typealias Rules = Presolve.Options.Rules

    /// The values each column takes: an integer column the whole numbers in [xl, xu]; a
    /// continuous column only where it is fixed. `nil` for a box that is not small.
    static func values(_ lp: CompiledLP) -> [[Double]]? {
        let isInteger = lp.integerMask()
        var out: [[Double]] = []
        for j in 0..<lp.n {
            if isInteger[j] {
                guard lp.xl[j].isFinite, lp.xu[j].isFinite else { return nil }
                let low = lp.xl[j].rounded(.up)
                let high = lp.xu[j].rounded(.down)
                if high < low {
                    out.append([])
                    continue
                }
                guard high - low <= 64 else { return nil }
                var column: [Double] = []
                var v = low
                while v <= high {
                    column.append(v)
                    v += 1
                }
                out.append(column)
            } else {
                guard lp.xl[j] == lp.xu[j], lp.xl[j].isFinite else { return nil }
                out.append([lp.xl[j]])
            }
        }
        return out
    }

    /// The rows' values at `x`, `nil` where a product or a sum is not exact in doubles.
    static func exactActivity(_ lp: CompiledLP, _ x: [Double]) -> [Double]? {
        var activity = [Double](repeating: 0, count: lp.m)
        let a = lp.a
        for j in 0..<lp.n {
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let product = a.values[p] * x[j]
                guard (-product).addingProduct(a.values[p], x[j]) == 0 else { return nil }
                let sum = activity[i] + product
                let back = sum - activity[i]
                let error = (activity[i] - (sum - back)) + (product - back)
                guard error == 0 else { return nil }
                activity[i] = sum
            }
        }
        return activity
    }

    /// The points of the box whose row values lie in [rl − tolerance, ru + tolerance]
    /// (column bounds exact). `nil` when the box is not small or a value is not exact.
    static func points(_ lp: CompiledLP, tolerance: Double = 0) -> Set<[Double]>? {
        guard let values = values(lp) else { return nil }
        if values.contains(where: \.isEmpty) { return [] }
        var result = Set<[Double]>()
        var digit = [Int](repeating: 0, count: lp.n)
        while true {
            let x = (0..<lp.n).map { values[$0][digit[$0]] }
            guard let activity = exactActivity(lp, x) else { return nil }
            var feasible = true
            for i in 0..<lp.m where !(activity[i] >= lp.rl[i] - tolerance && activity[i] <= lp.ru[i] + tolerance) {
                feasible = false
                break
            }
            if feasible { result.insert(x) }
            var j = 0
            while j < lp.n {
                digit[j] += 1
                if digit[j] < values[j].count { break }
                digit[j] = 0
                j += 1
            }
            if j == lp.n { break }
        }
        return result
    }

    /// The minimum of the (stored, minimizing) objective over `points`, `nil` for none.
    static func optimum(_ lp: CompiledLP, _ points: Set<[Double]>) -> Double? {
        points.map { x in zip(lp.c, x).reduce(0) { $0 + $1.0 * $1.1 } }.min()
    }

    static func infeasible(_ pre: Presolve) -> Bool {
        if case .infeasible = pre.outcome { return true }
        return false
    }

    /// The step g of a family; the coefficients are g times small whole numbers.
    static let steps: [Double] = [1, 2, 3, 6, 7, 0.5, 0.25, 1.5, 0.015625, 0.046875, 100, 128, 1e6]
    /// Offsets of a side from a multiple of g, in the row's units.
    static let offsets: [Double] = [
        0, 1e-10, -1e-10, 1e-9, -1e-9, 5e-9, -5e-9, 5e-8, -5e-8, 9e-8, -9e-8, 1.1e-7, -1.1e-7, 1e-6, -1e-6,
        1e-4, -1e-4,
    ]

    /// One model of the oracle's family, from `seed`: 2 or 3 integer columns in small boxes
    /// (a box of one value is a fixed integer column), sometimes a column fixed at a large
    /// value (2⁴⁸ or 2⁵⁰), sometimes a continuous column fixed at a fraction (it keeps M3
    /// off the rows that hold it in mode `.boundsOnly`, and is a shift in mode
    /// `.reduceMILP`); 1 or 2 rows, each with coefficients g times whole numbers in
    /// [−3, 3] on a random subset of the columns (a row of one entry is a singleton row), a
    /// side kind (upper, lower, range, equation) and sides at a multiple of g within the
    /// row's reach, moved by an offset of `offsets` or a fraction of g.
    static func model(_ seed: UInt64) -> (lp: CompiledLP, g: Double, label: String) {
        var rng = SeededGenerator(seed: seed &+ 0x9E23_0023)
        let g = steps[rng.integer(in: 0...(steps.count - 1))]
        let integers = rng.integer(in: 2...3)
        var xl: [Double] = []
        var xu: [Double] = []
        for _ in 0..<integers {
            let low = Double(rng.integer(in: -2...1))
            xl.append(low)
            xu.append(low + Double(rng.integer(in: 0...3)))
        }
        var integer = (0..<integers).map { Int32($0) }
        let large = rng.chance(0.15)
        if large {
            let value = rng.chance(0.5) ? 281_474_976_710_656.0 : 1_125_899_906_842_624.0   // 2⁴⁸, 2⁵⁰
            xl.append(value)
            xu.append(value)
            integer.append(Int32(xl.count - 1))
        }
        let continuous = rng.chance(0.25)
        let fractions: [Double] = [0.5, 0.25, 0.375, 0.75]
        if continuous {
            let v = fractions[rng.integer(in: 0...3)]
            xl.append(v)
            xu.append(v)
        }
        let n = xl.count
        let m = rng.integer(in: 1...2)
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        var label = "g \(g)"
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where rng.chance(0.7) {
                var k = Double(rng.integer(in: 1...3))
                if rng.chance(0.5) { k = -k }
                row[j] = g * k
            }
            if row.allSatisfy({ $0 == 0 }) { row[0] = g }
            // The continuous column, when it is in the row, with a coefficient of g or 1.
            if continuous, row[n - 1] != 0, rng.chance(0.5) { row[n - 1] = 1 }
            var least = 0.0
            var most = 0.0
            for j in 0..<n {
                least += Swift.min(row[j] * xl[j], row[j] * xu[j])
                most += Swift.max(row[j] * xl[j], row[j] * xu[j])
            }
            func side() -> Double {
                let k = ((least + (most - least) * rng.uniform()) / g).rounded() + Double(rng.integer(in: -1...1))
                let base = k * g
                switch rng.integer(in: 0...2) {
                case 0: return base
                case 1: return base + offsets[rng.integer(in: 0...(offsets.count - 1))]
                default: return base + g * [0.3, -0.3, 0.5, 0.999, -0.999][rng.integer(in: 0...4)]
                }
            }
            switch rng.integer(in: 0...3) {
            case 0:
                rl.append(-.infinity)
                ru.append(side())
            case 1:
                rl.append(side())
                ru.append(.infinity)
            case 2:
                let a = side()
                let b = side()
                rl.append(Swift.min(a, b))
                ru.append(Swift.max(a, b))
            default:
                let a = side()
                rl.append(a)
                ru.append(a)
            }
            rows.append(row)
        }
        label += large ? ", large" : ""
        label += continuous ? ", continuous fixed" : ""
        var c = [Double](repeating: 0, count: n)
        for j in 0..<integers { c[j] = Double(rng.integer(in: -3...3)) }
        let lp = denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer)
        return (lp, g, label + " rl \(rl) ru \(ru) rows \(rows) xl \(xl) xu \(xu)")
    }

    static let count = 4000
}

@Suite("PRE-23 review: confirmations")
struct ReviewPRE23ConfirmationTests {
    typealias Rules = Presolve.Options.Rules
    typealias O = ReviewPRE23Oracle

    /// Point 1 of the brief. On 4,000 models of the oracle's family (steps 1, 2, 3, 6, 7,
    /// 1/2, 1/4, 3/2, 1/64, 3/64, 100, 128, 10⁶; sides at, just inside and just outside a
    /// multiple, by 1e-10 to 1e-4 and by fractions of g; upper, lower, range, equation;
    /// singleton rows; fixed integer columns, columns fixed at 2⁴⁸ and 2⁵⁰, a continuous
    /// column fixed at a fraction):
    ///
    /// - M3 alone in mode `.boundsOnly`: the exact points are those of the model as given;
    ///   a verdict `.infeasible` only where there is no exact point; no end is loosened;
    ///   and the points within 0.9e-7 of the rows (inside the search's tolerance) are kept
    ///   within 0.9e-7 (the snap of PRE-23.4b), with a verdict only where there is none.
    /// - The default rules with M1, less P4 (which keeps an optimum, not every point), in
    ///   mode `.boundsOnly`, with and without M3: where the run without keeps the exact
    ///   points, so does the run with.
    /// - Mode `.reduceMILP` under M3 and the fixed columns: the reduced model's exact
    ///   points, expanded, are those of the model as given; a verdict only where there is
    ///   none (the shifted bound, `R7c_shift`).
    /// - Mode `.reduceMILP` under `Rules.milp` with and without M3: where the run without
    ///   keeps the exact optimum (by enumeration of the reduced model, expanded), so does
    ///   the run with.
    @Test func theRuleKeepsEveryExactPointOnTheOraclesFamily() {
        let defaults = Rules.all.union(.boundTightening).subtracting(.dominatedColumns)
        var counted = 0
        var fired = 0
        var verdicts = 0
        var lost: [String] = []
        var notExact = 0
        var defaultFired = 0
        var reduceFired = 0
        var milpDiffer: [String] = []
        for seed in 0..<UInt64(O.count) {
            let (lp, _, label) = O.model(seed)
            guard let exact = O.points(lp), let near = O.points(lp, tolerance: 0.9e-7) else {
                notExact += 1
                continue
            }
            counted += 1
            let alone = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
            if alone.statistics.fired(.integerRows) > 0 { fired += 1 }
            if O.infeasible(alone) {
                verdicts += 1
                if !exact.isEmpty { lost.append("seed \(seed) alone: infeasible with \(exact.count) exact points; \(label)") }
                if !near.isEmpty { lost.append("seed \(seed) alone: infeasible with \(near.count) points within 0.9e-7; \(label)") }
            } else {
                let r = alone.reduced
                for i in 0..<lp.m where r.rl[i] < lp.rl[i] || r.ru[i] > lp.ru[i] {
                    lost.append("seed \(seed) alone: row \(i) loosened to [\(r.rl[i]), \(r.ru[i])]; \(label)")
                }
                if let after = O.points(r), after != exact {
                    lost.append("seed \(seed) alone: \(exact.count) exact points before, \(after.count) after; \(label)")
                }
                if let after = O.points(r, tolerance: 0.9e-7), after != near {
                    lost.append("seed \(seed) alone: \(near.count) points within 0.9e-7 before, \(after.count) after; \(label)")
                }
            }
            let with = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: defaults))
            let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: defaults.subtracting(.integerRows)))
            if with.statistics.fired(.integerRows) > 0 { defaultFired += 1 }
            let keptWithout = (!O.infeasible(without) && O.points(without.reduced) == exact)
                || (O.infeasible(without) && exact.isEmpty)
            let keptWith = (!O.infeasible(with) && O.points(with.reduced) == exact) || (O.infeasible(with) && exact.isEmpty)
            if keptWithout && !keptWith {
                lost.append("seed \(seed) default: the run without M3 keeps the points, the run with does not; \(label)")
            }
            // (The shift by a fixed column is computed in doubles: a side 1e-10 off a multiple
            // at 2·10⁶ can become the multiple, by the fixed columns alone. So the run with
            // M3 is compared with the same run without it, point for point.)
            let reduce = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.integerRows, .fixedColumns]))
            let shiftOnly = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns]))
            if reduce.statistics.fired(.integerRows) > 0 { reduceFired += 1 }
            let shifted: Set<[Double]>? = O.infeasible(shiftOnly)
                ? [] : O.points(shiftOnly.reduced).map { Set($0.map { shiftOnly.expandPrimal($0) }) }
            if O.infeasible(reduce) {
                if !exact.isEmpty && shifted?.isEmpty != true {
                    lost.append("seed \(seed) reduceMILP: infeasible with \(exact.count) exact points; \(label)")
                }
            } else if let reduced = O.points(reduce.reduced) {
                let expanded = Set(reduced.map { reduce.expandPrimal($0) })
                if expanded != exact && expanded != shifted {
                    lost.append("seed \(seed) reduceMILP: \(exact.count) exact points before, \(expanded.count) after; \(label)")
                }
            }
            let milpWith = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            let milpWithout = Presolve.run(
                lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.integerRows)))
            func best(_ pre: Presolve) -> Double?? {
                if O.infeasible(pre) { return .some(nil) }
                guard pre.outcome == .reduced, let pts = O.points(pre.reduced) else { return nil }
                return .some(O.optimum(lp, Set(pts.map { pre.expandPrimal($0) })))
            }
            let truth = O.optimum(lp, exact)
            if let a = best(milpWith), let b = best(milpWithout), a != b, b == truth {
                milpDiffer.append(
                    "seed \(seed): optimum with M3 \(String(describing: a)), without \(String(describing: b)), exact \(String(describing: truth)); \(label)")
            }
        }
        print(
            "REVIEW-PRE23 oracle: \(counted) models of \(O.count) checked (\(notExact) not exact or not small), M3 alone fired on \(fired),",
            "verdicts \(verdicts); default rules: M3 fired on \(defaultFired); reduceMILP: fired on \(reduceFired); lost \(lost.count); milp optimum differs \(milpDiffer.count)")
        for line in lost.prefix(10) { print("REVIEW-PRE23 lost: \(line)") }
        for line in milpDiffer.prefix(10) { print("REVIEW-PRE23 milp: \(line)") }
        #expect(lost.isEmpty)
        #expect(milpDiffer.isEmpty)
        #expect(counted > 3000 && fired > 500 && verdicts > 50, "the family does not exercise the rule")
    }

    /// Row PRE-23.5 on all 200 models of the family in this build (the author enumerated
    /// 40 in debug): the root presolve with M3 (the rules of `integerRowsKeepEveryIntegerPoint`)
    /// keeps `IntegerEnumeration.feasiblePoints`, also with the planted row.
    @Test func integerRowsKeepEveryIntegerPointOnAll200() {
        let on = PresolveMILPTests.withM1.subtracting(.dominatedColumns)
        var failed: [String] = []
        var changed = 0
        var planted = 0
        var total = 0
        for seed in 0..<UInt64(200) {
            let lp = PresolveMILPTests.tighteningInstance(seed)
            guard let before = IntegerEnumeration.feasiblePoints(of: lp) else {
                failed.append("seed \(seed): no list")
                continue
            }
            total += before.count
            let with = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: on))
            let without = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: on.subtracting(.integerRows)))
            if with.reduced.rl != without.reduced.rl || with.reduced.ru != without.reduced.ru
                || with.reduced.xl != without.reduced.xl || with.reduced.xu != without.reduced.xu {
                changed += 1
            }
            let plant = Presolve.run(PresolveMILPTests.plantedIntegerRow(lp), mode: .boundsOnly, options: .init(rules: on))
            if plant.statistics.fired(.integerRows) > 0 { planted += 1 }
            for (name, pre) in [("with M3", with), ("planted", plant)] {
                guard pre.outcome == .reduced, let after = IntegerEnumeration.feasiblePoints(of: pre.reduced) else {
                    failed.append("seed \(seed) \(name): \(pre.outcome)")
                    continue
                }
                if after != before { failed.append("seed \(seed) \(name): \(before.count) before, \(after.count) after") }
            }
        }
        print("REVIEW-PRE23 200: \(total) points, M3 changed \(changed) of 200, fired on \(planted) planted rows, failed \(failed.count) \(failed.prefix(5))")
        #expect(failed.isEmpty)
        // (One model of the 200 has no entry in its first row: nothing to plant.)
        #expect(changed > 0 && planted >= 199)
    }

    static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    /// Point 3 of the brief (open choice 1). 200 random rows of two to four integer
    /// columns with coefficients of one or two decimals (k/10, k/100): the rule finds a
    /// scale only where every coefficient is a double fraction (k/10 with k a multiple of
    /// 5, k/100 with k a multiple of 25). Counted: rows with a scale, rows rounded, and rows
    /// a decimal reading (the decimals as written, their gcd) would round. Pinned: refusing
    /// keeps every point, and most such rows are refused.
    @Test func decimalRowsAreMostlyRefused() {
        var rng = SeededGenerator(seed: 0xDEC1_0023)
        var rounded = 0
        var decimalWouldRound = 0
        var scaled = 0
        for _ in 0..<200 {
            let n = rng.integer(in: 2...4)
            let hundredths = rng.chance(0.5)
            let denominator = hundredths ? 100 : 10
            let numerators = (0..<n).map { _ in rng.integer(in: 1...(hundredths ? 99 : 30)) }
            let coefficients = numerators.map { Double($0) / Double(denominator) }
            let side = Double(rng.integer(in: 10...99)) / 10
            let lp = denseLP(
                rows: [coefficients], rl: [-inf], ru: [side], c: [Double](repeating: 0, count: n),
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 5, count: n),
                integer: (0..<n).map { Int32($0) })
            let ws = PresolveWorkspace(lp, tolerances: .default, mode: .boundsOnly, options: .init(rules: .integerRows))
            if ws.integerScale(row: 0) != nil { scaled += 1 }
            let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
            if pre.statistics.fired(.integerRows) > 0 { rounded += 1 }
            var divisor = 0
            for k in numerators { divisor = Self.gcd(divisor, k) }
            let sideUnits = Int((side * Double(denominator)).rounded())
            if sideUnits % divisor != 0 { decimalWouldRound += 1 }
            let before = IntegerEnumeration.feasiblePoints(of: lp)
            if pre.outcome != .reduced || IntegerEnumeration.feasiblePoints(of: pre.reduced) != before {
                Issue.record("a decimal row lost a point: \(coefficients) ≤ \(side)")
            }
        }
        print("REVIEW-PRE23 decimals: of 200 rows, a scale for \(scaled), rounded \(rounded); a decimal reading would round \(decimalWouldRound)")
        // Measured 2026-12-22: a scale for 4, rounded 4; the decimal reading would round 22.
        #expect(scaled <= 10 && rounded <= scaled && decimalWouldRound > rounded)
    }

    /// Point 5: on 500 models of the oracle's family the run of M3 alone is the same at 2
    /// and at 5 passes, and a run under the default rules of each mode is the same at 20
    /// and at 21 passes wherever it is without M3.
    @Test func theRuleEndsItsPasses() {
        var notFixed: [String] = []
        for seed in 0..<UInt64(500) {
            let (lp, _, label) = O.model(seed)
            let at2 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows, maxPasses: 2))
            let at5 = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows, maxPasses: 5))
            if at2.reduced != at5.reduced || at2.statistics != at5.statistics { notFixed.append("alone \(seed) \(label)") }
            for mode in [Presolve.Mode.boundsOnly, .reduceMILP] {
                let rules = mode == .boundsOnly ? Rules.all : Rules.milp
                let w20 = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                let w21 = Presolve.run(lp, mode: mode, options: .init(rules: rules, maxPasses: 21))
                let o20 = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows)))
                let o21 = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(.integerRows), maxPasses: 21))
                let without = o20.reduced == o21.reduced && o20.statistics == o21.statistics
                let with = w20.reduced == w21.reduced && w20.statistics == w21.statistics
                if without && !with { notFixed.append("\(mode) \(seed) \(label)") }
            }
        }
        for line in notFixed.prefix(5) { print("REVIEW-PRE23 passes: \(line)") }
        #expect(notFixed.isEmpty)
    }

    /// Point 2, the snap as built where it and HiGHS's reading differ. g = 1/64: the snap
    /// on the quotient is feasibility/g = 6.4e-6, the tolerance in the row's units; HiGHS
    /// adds its tolerance to the quotient, 1e-7/64 in the row's units. On
    /// `x/64 ≤ 3/64 − 5e-8`, x integer in [3, 10], the only point x = 3 misses the row by
    /// 5e-8: kept as built (HiGHS answers infeasible: `review/highs/d1.lp`). Beyond the
    /// tolerance (2e-7) the model is infeasible. g = 100: the snap is the row's 1e-9 on
    /// the quotient, the tolerance in the row's units: `100x + 200y ≤ 300 − 5e-6` is
    /// rounded to 200 (HiGHS: optimum 2, the same), `≤ 300 − 5e-8` stays.
    @Test func theSnapIsTheToleranceInTheRowsUnits() {
        let g64 = denseLP(rows: [[0.015625]], rl: [-inf], ru: [0.046875 - 5e-8], c: [-1], xl: [3], xu: [10], integer: [0])
        let pre = Presolve.run(g64, mode: .boundsOnly, options: .init(rules: .integerRows))
        #expect(pre.outcome == .reduced && pre.reduced.ru == [0.046875 - 5e-8])
        // Under the default rules the model is infeasible with M3 and without: the singleton
        // row's bound goes to the column as 3 − 3.2e-6, which rule 6 rounds to 2 (in the
        // column's units the miss is 3.2e-6). M3's snap changes nothing there.
        let full = Presolve.run(g64, mode: .boundsOnly)
        let fullWithout = Presolve.run(g64, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.integerRows)))
        print("REVIEW-PRE23 g64 default: with M3 \(full.outcome), without \(fullWithout.outcome)")
        #expect(O.infeasible(full) == O.infeasible(fullWithout))
        let beyond = denseLP(rows: [[0.015625]], rl: [-inf], ru: [0.046875 - 2e-7], c: [-1], xl: [3], xu: [10], integer: [0])
        #expect(O.infeasible(Presolve.run(beyond, mode: .boundsOnly)))
        let g100 = denseLP(rows: [[100, 200]], rl: [-inf], ru: [300 - 5e-6], c: [-1, -1], xl: [0, 0], xu: [10, 10], integer: [0, 1])
        #expect(Presolve.run(g100, mode: .boundsOnly, options: .init(rules: .integerRows)).reduced.ru == [200])
        let inside = denseLP(rows: [[100, 200]], rl: [-inf], ru: [300 - 5e-8], c: [-1, -1], xl: [0, 0], xu: [10, 10], integer: [0, 1])
        #expect(Presolve.run(inside, mode: .boundsOnly, options: .init(rules: .integerRows)).reduced.ru == [300 - 5e-8])
    }
}

extension ReviewPRE23ConfirmationTests {
    /// Point 7, a mutant the group's suite lets pass (M14: the end g·k not moved outward
    /// where the product is not exact). `3x ≤ 3·2⁵² + 10`, x integer fixed at 2⁵² + 3 (mode
    /// `.boundsOnly`, M3 alone): the quotient is 2⁵² + 3, and 3·(2⁵² + 3) = 3·2⁵² + 9 is no
    /// double; to nearest it is 3·2⁵² + 8, below the point's exact activity. Moved outward it
    /// is 3·2⁵² + 10, the bound as given, and nothing is written. Without the move the row
    /// would become `≤ 3·2⁵² + 8` and lose x.
    @Test func anEndIsMovedOutwardWhereTheProductIsNotExact() {
        let two52 = 4_503_599_627_370_496.0
        let ru = 3 * two52 + 10
        #expect(3 * (two52 + 3) == 3 * two52 + 8)            // the product, to nearest, is below 3·2⁵² + 9
        let lp = denseLP(rows: [[3]], rl: [-inf], ru: [ru], c: [0], xl: [two52 + 3], xu: [two52 + 3], integer: [0])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
        #expect(pre.outcome == .reduced && pre.reduced.ru == [ru], "\(pre.outcome) \(pre.reduced.ru)")
    }

    /// Point 7, the mutant M11 (the shifted bound's rounding number ignored). `3x + 3z ≤
    /// 3·2⁵² + 6`, x integer in [0, 2], z integer fixed at 2⁵² + 1, mode `.reduceMILP`: z
    /// leaves, its product 3·2⁵² + 3 is stored as 3·2⁵² + 4, and the shifted bound is
    /// stored as 2 where it is 3 (the fixed columns' own rounding: the reduced row `3x ≤ 2`
    /// already refuses x = 1, M3 or not). M3 reads the bound moved outward by its rounding
    /// number and writes nothing; without that move it would write `3x ≤ 0`.
    @Test func theShiftedBoundIsReadWithItsRoundingNumber() {
        let two52 = 4_503_599_627_370_496.0
        let lp = denseLP(
            rows: [[3, 3]], rl: [-inf], ru: [3 * two52 + 6], c: [0, 0], xl: [0, two52 + 1], xu: [2, two52 + 1],
            integer: [0, 1])
        let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.integerRows, .fixedColumns]))
        let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns]))
        print("REVIEW-PRE23 shifted: with M3 \(with.outcome) ru \(with.reduced.ru), without \(without.reduced.ru)")
        #expect(with.reduced.ru == without.reduced.ru, "with M3 \(with.reduced.ru), without \(without.reduced.ru)")
    }
}

@Suite("PRE-23 review: findings")
struct ReviewPRE23FindingTests {
    typealias Rules = Presolve.Options.Rules
    typealias O = ReviewPRE23Oracle

    /// Finding A (medium). M3's snap has no term for the magnitude of the bound: on the
    /// quotient it is max(1e-9, feasibility/g), where rule 6 reads a bound within
    /// `integerSnap` (1e-9 relative, at most the integrality tolerance 1e-6) of a whole
    /// number as that number, and M1 within `boundTighteningSnap` (the same term and two
    /// units in the last place). So at large values M3 cuts what the other rules keep: an
    /// integer x in [0, 2·10⁸] under the singleton row `x ≤ 10⁸ − 5e-7` keeps x ≤ 10⁸
    /// without M3 and gets x ≤ 99,999,999 with it; the equation `x + y = 10⁸ − 5e-7` is
    /// `.infeasible` with M3 and not without. (The incumbent rule admits x + y = 10⁸
    /// there: its allowance is 1e-7 + 2.2e-12·10⁸.) Expected: the default run with M3
    /// reads such a bound as the run without does.
    @Test func atLargeValuesTheSnapReadsABoundAsTheOtherRulesDo() {
        let bound = 100_000_000 - 5e-7
        let single = denseLP(rows: [[1]], rl: [-inf], ru: [bound], c: [-1], xl: [0], xu: [2e8], integer: [0])
        let with = Presolve.run(single, mode: .boundsOnly)
        let without = Presolve.run(single, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.integerRows)))
        print("REVIEW-PRE23 F-A singleton: with M3 xu \(with.reduced.xu) ru \(with.reduced.ru), without xu \(without.reduced.xu) ru \(without.reduced.ru)")
        #expect(with.reduced.xu == without.reduced.xu, "with M3 \(with.reduced.xu), without \(without.reduced.xu)")
        let equation = denseLP(rows: [[1, 1]], rl: [bound], ru: [bound], c: [-1, 0], xl: [0, 0], xu: [2e8, 2e8], integer: [0, 1])
        let eWith = Presolve.run(equation, mode: .boundsOnly)
        let eWithout = Presolve.run(equation, mode: .boundsOnly, options: .init(rules: Rules.all.subtracting(.integerRows)))
        print("REVIEW-PRE23 F-A equation: with M3 \(eWith.outcome), without \(eWithout.outcome)")
        #expect(O.infeasible(eWith) == O.infeasible(eWithout), "with M3 \(eWith.outcome), without \(eWithout.outcome)")
    }

    /// Finding B (low, wording). Row PRE-23.1 says "integral to 1e-9"; what is built is
    /// exact (`isWhole(_:times:)`), because a coefficient integral only within 1e-9 loses
    /// a point (`R7a_near_integral_coefficient`). The author lists it as open choice 1,
    /// with no test. Fails while the row's sentence stands.
    @Test func rowPRE231SaysTheScaleIsExact() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let spec = try String(contentsOf: root.appendingPathComponent("SPECIFICATION-v0.2.md"), encoding: .utf8)
        let row = spec.split(separator: "\n").first { $0.hasPrefix("| PRE-23.1 |") }
        #expect(row != nil)
        #expect(row?.contains("integral to 1e-9") == false, "PRE-23.1 says \"integral to 1e-9\"; the code is exact")
    }

    /// Finding C (low, wording). §7.4 lists one pass without M3 ("One pass: integer
    /// rounding and fixed columns; P1; …"); the code runs M3 after the fixed columns and
    /// before P1 in modes `.boundsOnly` and `.reduceMILP`. Fails while §7.4's sentence
    /// does not name M3.
    @Test func sectionSevenFourNamesM3InThePass() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let spec = try String(contentsOf: root.appendingPathComponent("SPECIFICATION-v0.2.md"), encoding: .utf8)
        let line = spec.split(separator: "\n").first { $0.hasPrefix("One pass: integer rounding and fixed columns;") }
        #expect(line != nil)
        #expect(line?.contains("M3") == true, "§7.4: \(line ?? "")")
    }
}
