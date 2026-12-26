// The repair of the finding `withoutPresolveAFallNoEngineSeesIsNoOptimum` (specification v0.2 §4.1, §4.2): an optimal
// answer from whose point the objective falls for ever, by less for each unit than the measure of an optimum sees.
// `Simplex.unlessItFallsForEver` looks for the ray, and `Simplex.mayFall` says where that is needed. The mathematics is in
// `verification/lean/FallBound.lean`. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

/// Seeded models with a loop: a few new columns at 0 beside a healthy planted LP, which move together along whole
/// numbers and whose costs cancel along them but for a little.
enum ThinFallModels {
    static let inf = Double.infinity
    static let floor = Tolerances.default.dualFeasibility
    static let configurations: [(name: String, strategy: Simplex)] = [
        ("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual without presolve", Simplex(.dual, presolve: false)),
        ("primal without presolve", Simplex(.primal, presolve: false)),
    ]

    /// What holds the loop.
    enum End {
        /// Nothing: the objective falls for ever, by `fall` for each unit of the ray's largest entry.
        case none
        /// Its last column ends far out.
        case farBound
        /// A row that has no room at the vertex: the loop rests at 0.
        case rowAtTheVertex
        /// Nothing, and its costs are typed so that they cancel: what is left is the rounding of the last one.
        case roundingOfTheCosts
    }

    /// The healthy LP is `ReviewDEF01Group.healthy`, its rows and columns over 0, 4, 6 or 8 decades. The loop's rows are
    /// r_{i+1}·z_i − r_i·z_{i+1} = 0, and up to four rows of the healthy part have entries of two of its columns that
    /// cancel along r. With `end == .none` the ray is (0, r), exactly, and in a third of the models one row of the loop is
    /// left out, so that some fall by far more along a part of it.
    static func model(_ s: Int, _ end: End) -> (lp: CompiledLP, ray: [Double], fall: Double) {
        var g = SeededGenerator(seed: 8_800_000 + UInt64(s))
        func pick(_ a: Int, _ b: Int) -> Int { Int.random(in: a...b, using: &g) }
        let lp = ReviewDEF01Group.healthy(25 * s + [0, 10, 15, 20][s % 4] + (s / 4) % 5).lp.relaxed()
        let k = pick(2, 5)
        var r = [Double](repeating: 1, count: k)
        if s % 3 == 0 { for i in 0..<k { r[i] = i == k - 1 ? [1.0, 2, 4][pick(0, 2)] : Double(pick(1, 4)) } }
        let largest = r.max() ?? 1
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                entries.append((row: Int(lp.a.rowIndex[p]), col: j, value: lp.a.values[p]))
            }
        }
        var (rl, ru) = (lp.rl, lp.ru)
        for i in 0..<((end == .none && k > 2 && s % 3 == 1) ? k - 2 : k - 1) {
            entries.append((row: rl.count, col: lp.n + i, value: r[i + 1]))
            entries.append((row: rl.count, col: lp.n + i + 1, value: -r[i]))
            rl.append(0)
            ru.append(0)
        }
        var used = Set<Int>()
        for _ in 0..<pick(0, 4) {
            let (i, p, q) = (pick(0, lp.m - 1), pick(0, k - 1), pick(0, k - 1))
            let a = Double(pick(1, 8)) * [1.0, 0x1p10, 0x1p-10, 0x1p20][pick(0, 3)]
            guard p != q, used.insert(i).inserted else { continue }
            entries.append((row: i, col: lp.n + p, value: a * r[q]))
            entries.append((row: i, col: lp.n + q, value: -a * r[p]))
        }
        let size = [4.0, 19.5, 64, 1000][pick(0, 3)]
        var fall = (1 + Double(pick(0, 7)) / 8) * [0x1p-18, 0x1p-20, 0x1p-22, 0x1p-23, 0x1p-24, 0x1p-26, 0x1p-29, 0x1p-34][pick(0, 7)]
        var (c, left) = ([Double](repeating: 0, count: k), 0.0)
        for i in 0..<(k - 1) {
            // In 64ths the costs and their sum are exact; in tenths neither is.
            c[i] = end == .roundingOfTheCosts ? Double(pick(-99, 99)) / 10 : Double(pick(-64, 64)) / 64 * size
            left -= c[i] * r[i]
        }
        if end == .roundingOfTheCosts { fall = 0 }
        c[k - 1] = (left - fall * largest) / r[k - 1]
        var xu = lp.xu + r.map { _ in inf }
        switch end {
        case .none, .roundingOfTheCosts: break
        case .farBound: xu[lp.n + k - 1] = [1.0, 0x1p10, 0x1p20][s % 3]
        case .rowAtTheVertex:
            entries.append((row: rl.count, col: lp.n, value: 1))
            entries.append((row: rl.count, col: lp.n + k - 1, value: 1))
            rl.append(-inf)
            ru.append(0)
        }
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: lp.n + k, entries), c: lp.c + c, c0: lp.c0, sense: lp.sense,
            xl: lp.xl + r.map { _ in 0 }, xu: xu, rl: rl, ru: ru)
        return (model, [Double](repeating: 0, count: lp.n) + r, fall)
    }

    /// The reduced costs of an answer in the minimization form.
    static func reducedCosts(_ answer: SimplexAnalysis, on lp: CompiledLP) -> [Double] {
        (answer.reducedCosts ?? []).map { lp.sense == .maximize ? -$0 : $0 }
    }

    /// Whether `answer` is "unbounded" with all that proves it: a point that the checker accepts, and a ray that holds
    /// with no tolerance.
    static func isProvedUnbounded(_ answer: SimplexAnalysis, on lp: CompiledLP) -> Bool {
        guard answer.status == .unbounded, let point = answer.primal, let ray = answer.primalRay else { return false }
        return Simplex.missByTheCheck(point, on: lp) <= 1 && lp.wholeRay(near: ray) != nil
            && answer.objectiveValue == nil && answer.bound == nil
    }
}

@Suite struct ThinFallRepairTests {
    typealias M = ThinFallModels
    static let inf = Double.infinity

    /// The defect: the finding's model, with all that comes with an "unbounded".
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theFallOfThePairIsFoundBehindTheOptimalEnd(_ method: Simplex.Method) async throws {
        let lp = UnboundedPresolveRecordTests.pair
        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(M.isProvedUnbounded(answer, on: lp), "\(answer.status), \(String(describing: answer.primalRay))")
        #expect(answer.primalRay == [1, 1, 0] && lp.rayCheck([1, 1, 0], tolerance: 0) == nil)
        #expect(answer.warnings.contains(Simplex.fallsForEverWarning(by: 3 * 0x1p-22)), "\(answer.warnings)")
        #expect(answer.dual == nil && answer.reducedCosts == nil)
    }

    /// The same model turned over: a maximization that rises for ever.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aMaximizationThatRisesForEverIsNoOptimumEither(_ method: Simplex.Method) async throws {
        let pair = UnboundedPresolveRecordTests.pair
        let lp = CompiledLP(a: pair.a, c: pair.c, sense: .maximize, xl: pair.xl, xu: pair.xu, rl: pair.rl, ru: pair.ru)
        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(M.isProvedUnbounded(answer, on: lp), "\(answer.status)")
    }

    /// Healthy. A fall within the dual tolerance for each unit of the ray is taken for none by a solve, as before: the
    /// column of cost −1e-9, and pairs that fall by 2⁻²⁴ and 2⁻²⁶ beside terms of 39. The reduced costs say it, and no
    /// ray is looked for.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aFallWithinTheToleranceIsStillAnOptimum(_ method: Simplex.Method) async throws {
        func pair(_ fall: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: -1.0)]),
                c: [19.5 - fall, -19.5], xl: [0, 0], xu: [Self.inf, Self.inf], rl: [0], ru: [0])
        }
        let beside = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
            c: [1, 0, -1e-9], xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf], rl: [1], ru: [Self.inf])
        for (lp, objective) in [(beside, 0.0), (pair(0x1p-24), 0), (pair(0x1p-26), 0)] {
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(answer.status == .optimal && answer.objectiveValue == objective, "\(answer.status)")
                #expect(!Simplex.mayFall(byMoreThan: M.floor, on: lp, reducedCosts: M.reducedCosts(answer, on: lp)))
                #expect(!answer.warnings.contains { $0.contains("falls for ever") })
            }
        }
    }

    /// Healthy. The pair with a row that ends it at 1e6: the reduced cost has the wrong sign past the tolerance, so a ray is
    /// looked for, and there is none. The answer is the one of before. (The optimum is 0.72 below it at x1 = 1e6, which is
    /// the tolerance's doing and not this look's.)
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aWrongSignWithoutARayLeavesTheAnswerAsItIs(_ method: Simplex.Method) async throws {
        let pair = UnboundedPresolveRecordTests.pair
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3,
                [
                    (row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: -1), (row: 1, col: 1, value: 1e8),
                    (row: 1, col: 2, value: 1), (row: 2, col: 0, value: 1),
                ]),
            c: pair.c, xl: pair.xl, xu: pair.xu, rl: [0, 0, -Self.inf], ru: [0, Self.inf, 1e6])
        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(answer.status == .optimal && answer.objectiveValue == 0, "\(answer.status)")
        #expect(Simplex.mayFall(byMoreThan: M.floor, on: lp, reducedCosts: M.reducedCosts(answer, on: lp)))
        #expect(!answer.warnings.contains { $0.contains("falls for ever") } && answer.primalRay == nil)
    }

    /// The bound on the fall, in numbers written down here. min x0 − 2·x1 + 3·x2 with x1 − x2 <= 5 and
    /// 0 <= x0 <= 1, x1, x2 >= 0, and the multiplier y = −1/2 of the row: d = (1, −3/2, 5/2). Only x1 has a wrong
    /// sign, and the row's multiplier has the right one. With y = 1/2 instead, d = (1, −5/2, 7/2), the
    /// row may go down for ever and takes 1/2 off for each unit that x2 goes up, but x2 has a cost of 7/2 against it and
    /// goes no farther than the whole fall over that.
    @Test func theBoundOnTheFallCountsWhatMayMove() {
        let lp = denseLP(c: [1, -2, 3], rows: [[0, 1, -1]], rl: [-Self.inf], ru: [5], xu: [1, Self.inf, Self.inf])
        func may(_ y: Double, _ floor: Double) -> Bool {
            Simplex.mayFall(byMoreThan: floor, on: lp, reducedCosts: lp.reducedCosts(forDuals: [y]))
        }
        #expect(may(-0.5, 1.4999) && !may(-0.5, 1.5))
        // 5/2 + 1/2 = 3 at first, then 5/2 + 1/2·min(1, 3/3.5), then with the sum before it once more.
        let second = 2.5 + 0.5 * 3 / 3.5, third = 2.5 + 0.5 * second / 3.5
        #expect(may(0.5, third * (1 - 1e-12)) && !may(0.5, third * (1 + 1e-12)))
        // The ray (0, 1, 1) falls by −1, that is it rises, and (0, 1, 0) is none: the bound is no answer.
        #expect(lp.wholeRay(near: [0, 1, 1]) == nil && lp.wholeRay(near: [0, 1, 0]) == nil)
        // No column and no row that may move for ever the wrong way: no fall at all.
        #expect(!Simplex.mayFall(byMoreThan: 0, on: lp, reducedCosts: [1, 0, 0, 0]))
        // Wrong by a rounding beside terms of 1e12: the sum is past the floor, and what is left without the rounding is not.
        let wide = denseLP(c: [1e12, 1], rows: [[1, 1]], rl: [1], ru: [Self.inf])
        #expect(!Simplex.mayFall(byMoreThan: 1e-7, on: wide, reducedCosts: [-1e-4, 1, 1e12]))
        #expect(Simplex.mayFall(byMoreThan: 1e-7, on: wide, reducedCosts: [-0.1, 1, 1e12]))
    }

    /// Seeded, of 200 models whose objective falls for ever by 6e-11 to 7e-6 for each unit, by both methods, with presolve
    /// and without: how many answers are "unbounded", each one proved, and how many are optimal beside a fall past the
    /// tolerance. Before the repair the latter were 36, 37, 34 and 34 of 109; now they are 3 or 4
    /// (`ThinFallLeftFindingTests`).
    @Test(arguments: 0..<4) func mostThinFallsAreFound(_ which: Int) async throws {
        let (name, strategy) = M.configurations[which]
        var past = 0, optimalPast = 0, optimalWithin = 0, unproved: [Int] = [], byTheLook = 0
        for s in 0..<200 {
            let (lp, ray, fall) = M.model(s, .none)
            #expect(lp.wholeRay(near: ray) != nil, "model \(s)")
            let answer = try await strategy.solve(lp)
            if fall > M.floor { past += 1 }
            if answer.status == .optimal { if fall > M.floor { optimalPast += 1 } else { optimalWithin += 1 } }
            if answer.status == .unbounded, answer.warnings.contains(where: { $0.contains("falls for ever") }) {
                byTheLook += 1
                if !M.isProvedUnbounded(answer, on: lp) { unproved.append(s) }
            }
        }
        print("THINFALL \(name): \(past) of 200 fall by more than the tolerance; optimal beside such a fall \(optimalPast), beside a thinner one \(optimalWithin); found behind an optimal end \(byTheLook)")
        #expect(unproved.isEmpty, "\(unproved)")
        #expect(optimalPast <= 8 && byTheLook >= 20, "\(optimalPast), \(byTheLook)")
    }

    /// Healthy. 300 built LPs that have an optimum and a loop whose reduced cost has the wrong sign by less than the measure
    /// sees: the loop ends far out, or at the vertex itself, or its costs cancel but for a rounding. None is "unbounded",
    /// by either method, with presolve and without.
    @Test(arguments: 0..<4) func aLoopThatEndsIsNotCalledUnbounded(_ which: Int) async throws {
        let (name, strategy) = M.configurations[which]
        var called: [Int] = [], optimal = 0, wrongSigns = 0, open = 0
        for s in 0..<300 {
            let lp = M.model(s, [M.End.farBound, .rowAtTheVertex, .roundingOfTheCosts][(s / 5) % 3]).lp
            let answer = try await strategy.solve(lp)
            if answer.status == .unbounded { called.append(s) }
            guard answer.status == .optimal else { continue }
            optimal += 1
            let d = M.reducedCosts(answer, on: lp)
            if (lp.n - 5..<lp.n).contains(where: { d[$0] < 0 && d[$0] > -1e-5 }) { wrongSigns += 1 }
            if Simplex.mayFall(byMoreThan: M.floor, on: lp, reducedCosts: d) { open += 1 }
        }
        print("THINFALL held, \(name): optimal \(optimal) of 300, a wrong sign on the loop \(wrongSigns), a ray looked for \(open)")
        #expect(called.isEmpty, "\(called)")
        #expect(optimal >= 290 && wrongSigns >= 50, "\(optimal), \(wrongSigns)")
    }

    /// Healthy. 2,000 planted LPs over 4, 6 and 8 decades, seeds that no other test uses, by both methods, with presolve and
    /// without: none is "unbounded", and every optimum is the planted one. Before the repair, without a limit, 1988, 1997,
    /// 1963 and 1986 of the 2,000 were optimal, each of them right. The limit on the iterations here is for the time of the
    /// test: 30 of these take more, a few of them 50,000.
    @Test(arguments: 0..<16) func thePlantedOptimaStay(chunk: Int) async throws {
        var wrong: [String] = [], other = 0, solved = 0
        for s in stride(from: 10_000 + chunk, to: 13_340, by: 16) where (s / 5) % 5 >= 2 {
            let planted = ReviewDEF01Group.healthy(s)
            for (name, configured) in M.configurations {
                let strategy = Simplex(configured.method, maxIterations: 1_000, presolve: configured.presolve)
                let answer = try await strategy.solve(planted.lp)
                solved += 1
                if answer.status == .unbounded { wrong.append("\(s) \(name): unbounded") }
                guard answer.status == .optimal else { other += 1; continue }
                let error = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
                if error > 1e-6 { wrong.append("\(s) \(name): off by \(error)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong)")
        #expect(other <= solved / 25, "\(other) of \(solved)")
    }

    /// Netlib: the reduced costs of every answer leave no room for a fall, by four orders of magnitude, so nothing is looked
    /// for there.
    @Test func netlibLeavesNoRoomForAFall() async throws {
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            for (configuration, strategy) in M.configurations {
                let answer = try await strategy.solve(lp)
                #expect(answer.status == .optimal, "\(name) \(configuration): \(answer.status)")
                #expect(
                    !Simplex.mayFall(byMoreThan: 1e-11, on: lp, reducedCosts: M.reducedCosts(answer, on: lp)),
                    "\(name) \(configuration)")
            }
        }
    }
}
