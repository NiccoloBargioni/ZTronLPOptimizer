// The repair of the findings of the group review of MPR-03 (2026-12-24): what a doubleton
// equation hands on (specification v0.2 §7.8, §13.17 item 89). The findings' own tests are in
// `ReviewMPR03GroupTests.swift` and `LargeSidesRepairTests.swift`. Every test here is on what a
// solve or the presolve answers; the ones on the repair's own functions are in
// `ReviewMPR03GroupRepairPartsTests.swift`.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReviewMPR03GroupRepair {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity

    /// The rules that take no point of the model away: what is left of the model has them all.
    static let keepsEveryPoint: Rules = [
        .integerRounding, .fixedColumns, .singletonRows, .emptyRows, .redundantRows, .boundTightening, .doubletonEquations,
    ]

    /// Σ a·x − side of one row, exactly but for the last places of a double-double.
    static func distance(_ terms: [(Double, Double)], _ side: Double) -> Double {
        var high = -side
        var low = 0.0
        for (a, x) in terms {
            let product = a * x
            let remainder = (-product).addingProduct(a, x)
            let sum = high + product
            let part = sum - high
            low += (high - (sum - part)) + (product - part) + remainder
            high = sum
        }
        return high + low
    }

    /// By how much `point` of the model misses the problem that the presolve left: the worst row,
    /// the worst continuous bound, and whether a whole value is outside its bounds. `nil` where
    /// the presolve said that there is no point.
    static func missed(_ pre: Presolve, _ point: [Double]) -> (row: Double, bound: Double, whole: Bool)? {
        if case .infeasible = pre.outcome { return nil }
        let left = pre.reduced
        let x = pre.columnOrigin.map { point[Int($0)] }
        let isWhole = left.integerMask()
        var worst = (row: 0.0, bound: 0.0, whole: false)
        for j in 0..<left.n {
            let miss = Swift.max(left.xl[j] - x[j], x[j] - left.xu[j])
            if isWhole[j] { if miss > 0 { worst.whole = true } } else { worst.bound = Swift.max(worst.bound, miss) }
        }
        for i in 0..<left.m {
            var terms: [(Double, Double)] = []
            for p in left.aT.colStart[i]..<left.aT.colStart[i + 1] {
                terms.append((left.aT.values[p], x[Int(left.aT.rowIndex[p])]))
            }
            if left.rl[i].isFinite { worst.row = Swift.max(worst.row, -distance(terms, left.rl[i])) }
            if left.ru[i].isFinite { worst.row = Swift.max(worst.row, distance(terms, left.ru[i])) }
        }
        return worst
    }
}

/// Small models with a known point, of the three kinds that the findings came from.
extension ReviewMPR03GroupRepair {
    struct Planted: Sendable {
        var lp: CompiledLP
        var point: [Double]
        var optimum = 0.0
    }

    static func model(
        _ rows: [[Double]], _ rl: [Double], _ ru: [Double], c: [Double], _ xl: [Double], _ xu: [Double], integer: [Int32]
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, sense: .minimize, xl: xl, xu: xu, rl: rl,
            ru: ru, integerColumns: integer)
    }

    static func pick(_ g: inout SeededGenerator, _ values: [Double]) -> Double { values[g.integer(in: 0...(values.count - 1))] }

    /// Every number is a whole multiple of 1/16 that a double holds, and so is every sum: the
    /// point holds each row and bound exactly. Two columns of 1e9 to 4e9 are in an equation with a
    /// small whole column each, behind an entry (3, 1.5, 7, 0.75, 5) whose quotient no double
    /// holds, and in 2 or 3 rows beside the small columns. What is rounded, the presolve rounds.
    static func exactSides(_ seed: UInt64) -> Planted {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x89A)
        let whole = [Double(g.integer(in: -3...3)), Double(g.integer(in: -3...3))]
        let small = Double(g.integer(in: -16...16)) / 4
        let large = (0..<2).map { _ in Double(g.integer(in: 1_000_000_000...4_000_000_000)) + Double(g.integer(in: 0...3)) / 4 }
        let point = whole + [small] + large
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        func value(_ row: [Double]) -> Double { zip(row, point).reduce(0) { $0 + $1.0 * $1.1 } }
        for k in 0..<2 {
            var row = [0.0, 0, 0, 0, 0]
            row[3 + k] = pick(&g, [3, 1.5, 7, 0.75, 5])
            row[k] = pick(&g, [1, -1, 0.5, 2, -3])
            rows.append(row)
            rl.append(value(row))
            ru.append(value(row))
        }
        for _ in 0..<g.integer(in: 2...3) {
            let row = [
                pick(&g, [0, 1, -1, 2, -3]), pick(&g, [0, 1, -2, 0.5, 3]), pick(&g, [0, 1, -1, 0.5]),
                pick(&g, [1, -1, 2, 4, -4]), pick(&g, [0, 1, -2, 4]),
            ]
            let below = pick(&g, [0, 0.5, 1, inf]), above = pick(&g, [0, 0.5, 1, inf])
            rows.append(row)
            rl.append(value(row) - below)
            ru.append(value(row) + above)
        }
        let c = [pick(&g, [1, -1, 0.5]), pick(&g, [2, -1, 0]), pick(&g, [1, 0, -2]), 0, 0]
        return Planted(
            lp: model(
                rows, rl, ru, c: c, whole.map { $0 - Double(g.integer(in: 0...2)) } + [-4, 0, 0],
                whole.map { $0 + Double(g.integer(in: 0...2)) } + [4, 1e10, 1e10], integer: [0, 1]),
            point: point)
    }

    /// `q·x2 − r·x1 = −r·e` under `a·x1 ≥ a·e`: x2 costs 3e4 to 7e11 and is 0 at the optimum,
    /// where x1 is e; the whole column beside them is at the end its own cost sends it to.
    static func costedEnd(_ seed: UInt64) -> Planted {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x89B)
        let e = Double(g.integer(in: 1...40)) / 8 + 1.0 / 16
        let a = pick(&g, [4, 2, 0.5, 8])
        let q = pick(&g, [0.0005, 0.003, 0.0007, 0.01]), r = pick(&g, [7000, 300, 1000, 5000])
        let cost = pick(&g, [3e4, 7e6, 2.5e9, 7e11])
        let low = Double(g.integer(in: -3...1))
        let costs = [pick(&g, [1.5, 1, 2]), pick(&g, [0.25, 1, 0.5]), cost]
        return Planted(
            lp: model(
                [[0, a, 0], [0, -r, q], [-1.5, -2, 0]], [a * e, -r * e, -inf], [inf, -r * e, 100], c: costs, [low, -2, -4.2e7],
                [low + 2, 8, 1.4e7], integer: [0]),
            point: [low, e, 0], optimum: costs[0] * low + costs[1] * e)
    }

    /// `a·x + b·y = side` with decimals of up to five places, x on its bound of 1e7 to 9e9 and y at
    /// a value of a few units, which is the end that this bound gives it. The numbers are the
    /// doubles nearest to the decimals, as a model file has them.
    static func decimalEnd(_ seed: UInt64) -> (lp: CompiledLP, y: Double, isUpper: Bool) {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x89C)
        // a in units of 1e-4, b of 1e-5, y of 1/4: the side is a whole number of units of 1e-5.
        let a = [1000, 3000, 7000, 15000][g.integer(in: 0...3)], b = [300, 100, 700, 2000][g.integer(in: 0...3)]
        let x = g.integer(in: 1...9) * [10_000_000, 100_000_000, 1_000_000_000][g.integer(in: 0...2)]
        let quarters = g.integer(in: 4...16)
        let units = a * x * 10 + b * quarters / 4
        precondition(units < 1 << 53, "one division then gives the double nearest to the decimal")
        let side = Double(units) / 1e5
        let isUpper = g.chance(0.5)
        let bound = Double(x)
        // x ≥ bound gives y an upper end, x ≤ bound a lower one (a, b > 0).
        return (
            model(
                [[Double(a) / 1e4, Double(b) / 1e5], [1, 1]], [side, -inf], [side, inf], c: [1, 1],
                [isUpper ? bound : 0, 0], [isUpper ? 2 * bound : bound, 5], integer: []),
            Double(quarters) / 4, isUpper
        )
    }
}

@Suite("Doubleton equations: what they hand on")
struct ReviewMPR03GroupRepairTests {
    typealias Support = ReviewMPR03Group
    typealias Repair = ReviewMPR03GroupRepair

    /// Seed 29719 of the review's family, right before the repair and to stay so: with rule M1
    /// repaired in mode `.reduceMILP` alone it was called infeasible.
    @Test func theOptimumOfThreeBillionStays() async {
        let answer = await Support.search(Support.model(29_719), presolve: .reduce)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(abs(answer.objective + 2_999_999_997.125) < 1e-5, "\(answer.text)")
    }

    /// Seed 109158 of the review's family. Two costs of 7e11 that cancel at the optimum
    /// (−1, 0, 4, 1.375, 1.875, 0.3, 0.3), 6.45625 (an exact simplex over fractions, of the numbers
    /// as typed). The row that was left with x6 gave it 0.2999999999979976, 2e-12 below its lower
    /// bound of 0.3 and within the rounding of the row, and the answer was 7.858. (HiGHS 1.16.1
    /// answers 10.872 with its presolve and 11.422 without.)
    @Test func aColumnKeepsItsOwnEndWhereTheRowMissesItByRounding() async {
        let answer = await Support.search(Support.model(109_158), presolve: .reduce)
        #expect(answer.status == "optimal", "\(answer.text)")
        #expect(abs(answer.objective - 6.45625) < 1e-3, "\(answer.text)")
    }

    /// Finding 1 as a family. The point is in what the presolve hands to the engine, to the
    /// billionth that a side is not moved for: the sides are given back the rounding that the
    /// substitutions left in them. (Before, the point of 115 of the 600 was not in it: rows held to
    /// 1e-7 were missed by up to 1.5e-6, and on five a bound was past it, by 0.17 to 5.3.)
    @Test func aPointOfExactNumbersIsInWhatTheEngineGets() {
        var substituted = 0, worst = 0.0
        for seed in 0..<UInt64(600) {
            let model = Repair.exactSides(seed)
            let pre = Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: Repair.keepsEveryPoint))
            substituted += pre.statistics.fired(.doubletonEquations)
            guard let missed = Repair.missed(pre, model.point) else {
                Issue.record("seed \(seed): \(pre.outcome)")
                continue
            }
            worst = Swift.max(worst, missed.row, missed.bound)
            #expect(!missed.whole && missed.row <= 1.1e-9 && missed.bound <= 1.1e-9, "seed \(seed): \(missed)")
        }
        print("exact sides: \(substituted) substitutions, a point misses what is left by \(worst) at most")
        #expect(substituted > 900)
    }

    /// The same models through the search: `presolve: .reduce` says what the search that removes
    /// nothing says.
    @Test func theSearchFindsWhatItFindsWithoutRemoving() async throws {
        for seed in 0..<UInt64(150) {
            let model = Repair.exactSides(seed)
            let plain = try await BranchAndBound(engine: Simplex(.dual)).solve(model.lp, context: Support.context())
            let reduced = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
                model.lp, context: Support.context())
            #expect(reduced.primal != nil, "seed \(seed): \(reduced.status) for a model with a point")
            let (one, other) = (plain.objectiveValue ?? .nan, reduced.objectiveValue ?? .nan)
            #expect(abs(one - other) <= 1e-4 * Swift.max(1, abs(one)), "seed \(seed): \(other) for \(one)")
        }
    }

    /// Finding 3 as a family: a column that costs 3e4 to 7e11 is put on the end that the numbers
    /// give, 0, and not on that end moved outward. (Before, 119 of the 200 were off, at worst with
    /// −34,820 for −3.53.)
    @Test func aCostIsPaidAtTheEndThatTheModelGives() async throws {
        for seed in 0..<UInt64(200) {
            let model = Repair.costedEnd(seed)
            let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce).solve(
                model.lp, context: Support.context())
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            let objective = answer.objectiveValue ?? .nan
            #expect(abs(objective - model.optimum) <= 1e-6 * Swift.max(1, abs(model.optimum)), "seed \(seed): \(objective) for \(model.optimum)")
        }
    }

    /// Finding 4 as a family: the end a doubleton equation hands on holds the value that the
    /// decimals of the model give, whatever the size of the side; and it is no further out than
    /// what the column that leaves may miss, over the ratio.
    @Test func theEndOfDecimalNumbersHoldsTheirValue() {
        var kept = 0, movedFurthest = 0.0
        for seed in 0..<UInt64(600) {
            let model = Repair.decimalEnd(seed)
            let pre = Presolve.run(model.lp, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
            guard pre.outcome == .reduced, pre.reduced.n == 1, pre.columnOrigin.first == 1 else { continue }
            kept += 1
            let end = model.isUpper ? pre.reduced.xu[0] : pre.reduced.xl[0]
            let beyond = model.isUpper ? end - model.y : model.y - end
            movedFurthest = Swift.max(movedFurthest, beyond)
            #expect(beyond >= -1e-9, "seed \(seed): the end \(end) cuts off \(model.y)")
        }
        print("decimal ends: \(kept) judged, the furthest \(movedFurthest) out")
        #expect(kept > 300)
    }
}

/// What the repair met and left: bare failing tests.
@Suite("Doubleton equations: what they hand on, open findings")
struct ReviewMPR03GroupRepairFindingTests {
    typealias Support = ReviewMPR03Group

    /// Low, behind the option; as before the repair. Seed 7063 of the review's family: a column of
    /// 2.5e9 leaves through `5·x5 + 1.5·x6 = 3750000005.625`, and the sides that are left are known to
    /// what the numbers of the model were rounded by when they were stored, 4 units in the last place
    /// of 3.75e9 and not only to what the run rounded. The search of the reduced problem drops two
    /// points that the model does not admit and answers "feasible" −9.70 with the bound −10.05,
    /// where the optimum is −10.05 (an exact simplex over fractions; HiGHS 1.16.1; the default search
    /// answers it as "feasible" too). With the sides moved out by that as well
    /// (`cancellationRounding(row:side:)`) this model is answered −10.0500007, "optimal"; measured
    /// on 40,800 models that also cost two others digits (1219: 3.6e-5 of 6.57; 20887: "optimal" to
    /// "feasible"), so only what the run rounded is given back.
    @Test func aSideThatIsLeftIsKnownToWhatTheModelsNumbersLeaveOpen() async {
        let answer = await Support.search(Support.model(7_063), presolve: .reduce)
        #expect(abs(answer.objective + 10.05) < 1e-4, "\(answer.text)")
    }

    /// Low, behind the option; the repair of 2026-12-24 brings it. Chains of 16 rows whose values
    /// reach 5.8e12 to 1e13 and whose sides are below 1: the value of the answer stands (to 3e-15 of
    /// it), and its point misses by 7.6 of what the checker allows on 22600 and 110704 (0.48 and
    /// 0.00093 before) and by 3.8 on 15268, where nothing is substituted now (0.06 before). The
    /// default search's points miss by 61, 0.48 and 3.8 there. The other way round on 87136: 3.8
    /// before and 0.0007 now.
    @Test(arguments: [15_268, 22_600, 110_704] as [UInt64])
    func aChainOfTrillionsComesBackWithAPointTheCheckerAccepts(_ seed: UInt64) async {
        let answer = await Support.search(Support.model(seed), presolve: .reduce)
        #expect(answer.miss <= 1, "\(answer.text)")
    }

    /// By-catch in the default search, there before this repair and not looked into: a column with a
    /// cost of 3e14 or 3e12 stands beyond the place where its rows hold exactly, by a miss far
    /// inside the tolerances, and the answer is "optimal" with a value that no exact point has.
    /// 34218: 29398.06 for 29504.64, which HiGHS 1.16.1 finds with its presolve and without. 61998:
    /// −223.06 for −9.9, in `Automatic()` too (HiGHS −9.9, and −436.2 without its presolve). With
    /// `presolve: .reduce` both are right now and were wrong by the same numbers before.
    @Test(arguments: [(34_218, 29504.641666666666), (61_998, -9.9)] as [(UInt64, Double)])
    func theDefaultSearchHasNoValueThatNoPointHas(_ seed: UInt64, _ optimum: Double) async {
        let answer = await Support.search(Support.model(seed), presolve: .boundsOnly)
        #expect(abs(answer.objective - optimum) <= 1e-4 * Swift.max(1, abs(optimum)), "\(answer.text)")
    }
}
