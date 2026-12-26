// "Unbounded" at a point that the checker of specification v0.2 §13.4 accepts, on seeded models through both simplex
// methods, with presolve and without: a ray that holds with no tolerance proves the claim, or the answer says that it
// is not proved (`Simplex.unboundedWithinTheCheck`; the seeded tests of the repair of
// `aModelWithAnOptimumIsNotCalledUnbounded`). What the step does and does not do is in
// `UnboundedByAToleranceRayTests` of the simplex's target, and what it leaves wrong in
// `UnboundedByAToleranceRayLeftFindingTests` there.

import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedByAToleranceRayFamiliesTests {
    static let inf = Double.infinity

    /// What the step says of an answer whose point the checker accepts.
    enum Way: Equatable { case nothing, optimum, laterRay, left, unknown }

    static func way(_ warnings: [String]) -> Way {
        let said = warnings.filter { $0.hasPrefix("the checker accepts the point of \"unbounded\"") }
        guard let text = said.first else { return .nothing }
        guard said.count == 1 else { return .unknown }
        if text.hasSuffix("; the answer is as it was, and the claim is not proved") { return .left }
        if text.hasSuffix("which is that run's: beside it is one that holds with no tolerance") { return .laterRay }
        return text.contains("and the answer is the optimum of that run, whose basis holds with no tolerance") ? .optimum : .unknown
    }

    /// Of the 1,500 models of nearly parallel rows, the 33 of the finding: they have an optimum over the points
    /// that the checker accepts, in exact arithmetic, and were called unbounded without a word. On these an
    /// optimum is found (`UnboundedByAToleranceRayTests.optima` has the values), and on the others nothing is
    /// proved.
    static let optimal: Set<UInt64> = [40, 233, 242, 272, 357, 494, 624, 687, 695, 861, 896, 1089, 1254, 1302, 1416]
    static let notProved: Set<UInt64> = [
        147, 318, 504, 559, 685, 739, 889, 895, 914, 918, 981, 1101, 1169, 1263, 1277, 1291, 1298, 1305,
    ]

    /// Unbounded in exact arithmetic, as given or over the points that the checker accepts, by a ray that is
    /// not found: the answer is right, and says that it is not proved.
    static let rightButNotProved: Set<UInt64> = [166, 514, 599, 879]

    /// No "unbounded" of the 1,500 comes without a proof and without that word. The counts are pinned: how many
    /// are proved by whole numbers near the ray, by the ray that the basis stands for, and by a later run.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func noUnboundedAnswerIsWithoutAProofAndWithoutAWord(_ method: Simplex.Method, _ presolve: Bool) async throws {
        var counts = [0, 0, 0], optimal: Set<UInt64> = [], left: Set<UInt64> = []
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let strategy = Simplex(method, presolve: presolve)
            let answer = try await strategy.solve(lp, context: SolveContext())
            let way = Self.way(answer.warnings)
            if way == .optimum {
                optimal.insert(seed)
                #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            }
            guard answer.status == .unbounded else { continue }
            let ray = answer.primalRay ?? []
            let isWhole = lp.wholeRay(near: ray) != nil
            let isProved = isWhole || strategy.hasRayWithNoTolerance(beside: ray, from: answer.basis, on: lp)
            switch way {
            case .left:
                left.insert(seed)
                #expect(!isProved, "seed \(seed)")
            case .laterRay: counts[2] += 1
            case .nothing:
                counts[isWhole ? 0 : 1] += 1
                #expect(isProved, "seed \(seed): \(ray)")
            default: Issue.record("seed \(seed): \(answer.warnings)")
            }
        }
        let isDual = method == .dual
        #expect(optimal == Self.optimal.subtracting(isDual ? [] : [1302]), "\(optimal.sorted())")
        #expect(left == Self.notProved.union(Self.rightButNotProved.subtracting(isDual ? [879] : [])), "\(left.sorted())")
        // 330 is among the first: its point was refused, and another stands beside whole numbers.
        #expect(counts == (isDual ? [42, 13, 1] : presolve ? [40, 14, 1] : [41, 13, 1]), "\(counts)")
    }

    /// The same of the interior point method, by its three ways: with its defaults 20 of its answers were
    /// wrong, at an accepted point and without a word. Five of these are optimal now, and the others say that
    /// nothing is proved. Presolve's claim has no basis in the record: the five that have no word and no ray in
    /// whole numbers are unbounded in exact arithmetic.
    @Test(arguments: [("default", true, true), ("no presolve", false, true), ("no crossover", true, false)])
    func noUnboundedAnswerOfTheInteriorPointIsWithoutAProofAndWithoutAWord(
        _ way: (name: String, presolve: Bool, crossover: Bool)
    ) async throws {
        var found: Set<UInt64> = [], left: Set<UInt64> = [], ofPresolve: [UInt64] = [], unbounded = 0
        let engine = way.crossover ? InteriorPoint(presolve: way.presolve) : InteriorPoint(crossover: .none)
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await engine.solve(lp, context: SolveContext())
            let said = Self.way(answer.warnings)
            if said == .optimum {
                found.insert(seed)
                #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            }
            guard answer.status == .unbounded else { continue }
            unbounded += 1
            #expect(said == .nothing || said == .left, "seed \(seed): \(answer.warnings)")
            let ray = answer.crossover?.primalRay ?? answer.presolveRay ?? []
            var isProved = lp.wholeRay(near: ray) != nil
            if !isProved, let vertex = answer.crossover {
                isProved = Simplex().hasRayWithNoTolerance(beside: ray, from: vertex.basis, on: lp)
            }
            if said == .left {
                left.insert(seed)
                #expect(!isProved, "seed \(seed)")
            } else if !isProved, answer.crossover == nil {
                ofPresolve.append(seed)
            } else {
                #expect(isProved, "seed \(seed): \(ray)")
            }
        }
        let farOut: Set<UInt64> = [318, 504, 889, 895, 914, 918, 981, 1101, 1169, 1263, 1277, 1291, 1298, 1305]
        switch way.name {
        case "default":
            #expect(found == [233, 357, 494, 685, 1416] && unbounded == 73, "\(found.sorted()) \(unbounded)")
            #expect(left == farOut.union([559, 166, 514, 599, 846]), "\(left.sorted())")
        case "no presolve":
            #expect(found == [233, 301, 357, 494, 685, 896, 1302, 1416] && unbounded == 73, "\(found.sorted()) \(unbounded)")
            #expect(left == farOut.union([166, 514, 599, 846]), "\(left.sorted())")
        default:
            #expect(found.isEmpty && unbounded == 29, "\(found.sorted()) \(unbounded)")
            #expect(left == [318, 559, 895, 981, 1169, 1263, 1305], "\(left.sorted())")
        }
        #expect(ofPresolve == (way.presolve ? [466, 761, 1115, 1234, 1376] : []), "\(ofPresolve)")
    }

    /// Model `seed` of unbounded problems typed in tenths and hundredths: 2 to 6 columns with typed bounds, a
    /// point and a direction in tenths, and 2 to 6 rows with entries in hundredths. About two rows in five are
    /// balances, an equation or a range with a column of its own from 0 up, which takes what the others give
    /// along the direction. The direction does not lead to a side of the others. The objective, in tenths,
    /// falls along it. In exact arithmetic on the doubles each has a point and a ray, whatever its decimals
    /// round to: the own column of a balance moves up by a positive quotient, and the other rows by a hundredth
    /// at least or have no side.
    static func typed(
        _ seed: UInt64, columns: ClosedRange<Int> = 2...6, rows count: ClosedRange<Int> = 2...6, filled: Double = 0.7
    ) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 6_700_417 &+ 0xDEC1)
        func typed(_ low: Int, _ high: Int, _ unit: Double) -> Double { Double(g.integer(in: low...high)) / unit }
        let n = g.integer(in: columns), m = g.integer(in: count)
        var xl: [Double] = [], xu: [Double] = [], at: [Double] = [], move: [Double] = [], c: [Double] = []
        for j in 0..<n {
            at.append(typed(-30, 30, 10))
            switch j == 0 ? g.integer(in: 0...6) : g.integer(in: 0...9) {
            case 0...3: (xl, xu, at[j]) = (xl + [0], xu + [inf], abs(at[j]))
            case 4...5: (xl, xu) = (xl + [at[j] - typed(0, 40, 10)], xu + [inf])
            case 6: (xl, xu) = (xl + [-inf], xu + [inf])
            case 7: (xl, xu) = (xl + [-inf], xu + [at[j] + typed(0, 40, 10)])
            default: (xl, xu) = (xl + [at[j] - typed(0, 40, 10)], xu + [at[j] + typed(1, 40, 10)])
            }
            let size = j == 0 || g.chance(0.6) ? typed(1, 50, 10) : 0
            move.append(xl[j] == -inf ? (xu[j] == inf && g.chance(0.5) ? size : -size) : xu[j] == inf ? size : 0)
            c.append(typed(-50, 50, 10))
        }
        func along(_ row: [Double]) -> Double { zip(row, move).reduce(0) { $0 + $1.0 * $1.1 } }
        if abs(along(c)) < 0.01 { c[0] += c[0] < 0 ? -1.5 : 1.5 }
        if along(c) > 0 { c = c.map { -$0 } }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = [], own: [(row: Int, value: Double)] = []
        for i in 0..<m {
            var row = (0..<n).map { _ in g.chance(filled) ? typed(-999, 999, 100) : 0 }
            if along(row) < 0 { row = row.map { -$0 } }
            let value = zip(row, at).reduce(0) { $0 + $1.0 * $1.1 }
            if along(row) < 0.01 {
                (rl, ru) = (rl + [-inf], ru + [inf])
            } else if g.chance(0.4) {
                own.append((i, -typed(1, 999, 100)))
                let side = ((value + own.last!.value * typed(1, 100, 10)) * 100).rounded() / 100
                (rl, ru) = (rl + [side], ru + [g.chance(0.7) ? side : side + typed(1, 300, 100)])
            } else {
                (rl, ru) = (rl + [((value - typed(0, 300, 100)) * 100).rounded(.down) / 100], ru + [inf])
                if g.chance(0.5) {
                    row = row.map { -$0 }
                    (rl[i], ru[i]) = (-inf, -rl[i])
                }
            }
            rows.append(row)
        }
        for (k, balance) in own.enumerated() {
            for i in 0..<m { rows[i].append(i == balance.row ? balance.value : 0) }
            (xl, xu, c) = (xl + [0], xu + [inf], c + [k % 2 == 0 ? 0 : -0.1])
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: [])
    }

    /// Healthy models are not refused: each of 1,000 typed in decimals is unbounded, and no answer says that
    /// the claim is not proved. Whole numbers are near the ray of about one in four only, which is why the
    /// check asks the basis. On model 286 presolve's claim has no vertex behind it, and a later run gives the
    /// ray.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func modelsTypedInDecimalsAreProvedUnbounded(_ method: Simplex.Method, _ presolve: Bool) async throws {
        var whole = 0, later: [UInt64] = [], iterations = 0
        for seed in UInt64(0)..<1000 {
            let lp = Self.typed(seed)
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            let way = Self.way(answer.warnings)
            #expect(answer.status == .unbounded && (way == .nothing || way == .laterRay), "seed \(seed): \(answer.warnings)")
            #expect(WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp) <= 1, "seed \(seed)")
            if way == .laterRay { later.append(seed) }
            if lp.wholeRay(near: answer.primalRay ?? []) != nil { whole += 1 }
            iterations += answer.iterations
        }
        let isDual = method == .dual
        #expect(later == (presolve ? [286] : []), "\(later)")
        #expect(whole == (isDual ? (presolve ? 274 : 242) : (presolve ? 286 : 260)), "\(whole)")
        #expect(iterations == (isDual ? (presolve ? 3826 : 4141) : (presolve ? 3134 : 3385)), "\(iterations)")
    }

    /// The same with 30 to 80 columns and 20 to 60 rows, where the sums of rows along a ray are rounded by up
    /// to 1e-12 of their terms: none is refused, and no answer has a word.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func largerModelsTypedInDecimalsAreProvedUnboundedToo(_ method: Simplex.Method, _ presolve: Bool) async throws {
        var whole = 0
        for seed in UInt64(0)..<20 {
            let lp = Self.typed(seed, columns: 30...80, rows: 20...60, filled: 0.15)
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            #expect(answer.status == .unbounded && Self.way(answer.warnings) == .nothing, "seed \(seed): \(answer.warnings)")
            if lp.wholeRay(near: answer.primalRay ?? []) != nil { whole += 1 }
        }
        #expect(whole <= 3, "\(whole)")
    }
}
