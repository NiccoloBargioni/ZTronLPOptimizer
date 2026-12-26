import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Which points of the rule for incumbents `.optimal` speaks of (`RootEnds.swift`): those that lie at most
// 1e-6, in each column's own units, beyond the ends that the rows as written leave the columns at the
// root. The two families that draw the line are here beside each other: the planted models of the
// closing review of group TRE-01 (specification v0.2 §13.17, item 75), whose better points lie within it
// and have to be found, and the siblings of seed 1305 (item 92), whose points lie beyond it and beat the
// optimum that every solver has.

/// The siblings of seed 1305 as `LargeSidesRepairSearchTests` of the Optimizer's tests has them, 2,184
/// models of five columns: the row `3000·x4 − x2/scale = side` and x4 ≥ −size leave x2 ≥ end, and with
/// x1 = 0 the other rows leave x2 ≤ turn.
private struct Sibling {
    var end: Int, turn: Int, scale: Int, size: Int

    static let all: [Sibling] = {
        var all: [Sibling] = []
        for scale in [100, 1000, 10_000, 100_000] {
            for size in [4, 40, 400] {
                for end in [40_000, 39_990, 39_900, 39_000, 35_000, 30_000, 20_000, 10_000, 5000, 100] {
                    for below in [10, 33, 133, 1000, 5000, -133] where end - below >= 0 {
                        all.append(Sibling(end: end, turn: end - below, scale: scale, size: size))
                    }
                }
            }
        }
        var state: UInt64 = 1305
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        for _ in 0..<1500 {
            let end = 100 + next(39_901)
            let below = min(end, 10 + next(next(2) == 0 ? 200 : 8000))
            all.append(
                Sibling(
                    end: end, turn: next(8) == 0 ? end + below : end - below, scale: [100, 1000, 10_000, 100_000][next(4)],
                    size: [4, 7, 40, 125, 400][next(5)]))
        }
        return all
    }()

    var lp: CompiledLP { lp(behindARowOf: nil) }

    /// The model, and where `row` is given behind the row `1000·y + 0.001·z = row`, whose two columns are
    /// fixed at 1.
    func lp(behindARowOf row: Double?) -> CompiledLP {
        let side = -Double(3000 * size * 10_000 * scale + end) / Double(10_000 * scale)
        let fixed: [Double] = row == nil ? [] : [1, 1], first = row.map { [$0] } ?? []
        let rows = [
            [0, 0.5, 0.5, -4, 0], [4, 0.3, 0, -0.3, -2], [0, 0, -1 / Double(scale), 0, 3000], [1, -3, 1, 7, 0],
            [0, 0.3, -0.5, 4, 0],
        ]
        return denseMIP(
            c: [1, 0, -0.5, -2.5, -2.5] + fixed.map { _ in 0 },
            rows: first.map { _ in [0, 0, 0, 0, 0, 1000, 0.001] } + rows.map { $0 + fixed.map { _ in 0 } },
            rl: first + [-.infinity, -.infinity, side, -.infinity, 4.3],
            ru: first + [
                -3.5, Double(211 + 20 * (size - 4)) / 10, side, Double(75_250_000 + 1875 * turn) / 10_000_000, 4.3,
            ],
            xl: [0, 0, 0, 1, -Double(size)] + fixed, xu: [6, 3, 4, 3, Double(1 - 1000 * size) / 1000] + fixed,
            integer: [0, 1])
    }

    /// The optimum of the model as written: x1 = 0 has a point where the turn is not below the end, and
    /// x1 = 1 where it is at most 1.88 below.
    var optimum: Double? {
        (0...1).compactMap { x1 -> Double? in
            let top = min(40_000, turn + 18_800 * x1)
            guard top >= end else { return nil }
            return 2.5 * Double(size) - 2.6875 + 0.1875 * Double(x1) - 0.8125 * Double(top) / 1e4
                - Double(top - end) / 1e4 / (1200 * Double(scale))
        }.min()
    }

    /// The point with x0 = x1 = 0 and x2 at the turn. Where that is below the end, x4 is below its bound by
    /// `(end − turn)/(3000·scale)`: often less than 1e-7, and the rule for incumbents takes the point.
    var pointAtTheTurn: [Double] {
        let x2 = Double(turn) / 1e4
        return [0, 0, x2, (4.3 + 0.5 * x2) / 4, -Double(size) - Double(end - turn) / 1e4 / Double(3000 * scale)]
    }
}

@Suite struct RootEndsTests {
    private typealias G = ReviewTRE01Group

    // MARK: The two families

    /// Beyond the line. Of 2,184 siblings 1,560 have a point with x1 = 0 that the rule for incumbents takes
    /// where the model as written has none, 9.9e-4 to 0.80 beyond an end; 218 of those beat the optimum.
    /// Every answer is the optimum of the model as written, the 218 too. (With the repair of item 75 and
    /// without this line, 218 answers were worth less than that.)
    @Test func thePointsOfTheSiblingsLieBeyondTheLineAndBeatNoAnswer() async throws {
        var beyond = 0, within = 0, better = 0, wrong: [String] = []
        for model in Sibling.all {
            let lp = model.lp, optimum = try #require(model.optimum), point = model.pointAtTheTurn
            if model.turn < model.end, IncumbentRule.admits(point, on: lp, feasibility: 1e-7) {
                if RootEnds(of: lp).hold(point) { within += 1 } else { beyond += 1 }
                if lp.objective(at: point) < optimum - 1e-6 * max(1, abs(optimum)) { better += 1 }
            }
            let answer = try await BranchAndBound(
                engine: Simplex(.dual), gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
            ).solve(lp, context: SolveContext())
            let value = answer.objectiveValue ?? .nan
            if answer.status != .optimal || !(abs(value - optimum) <= 1e-6 * max(1, abs(optimum))) {
                wrong.append("\(model): \(answer.status) \(value), not \(optimum)")
            }
        }
        #expect(Sibling.all.count == 2184)
        #expect(within == 0 && beyond == 1560 && better == 218, "\(within) within, \(beyond) beyond, \(better) better")
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(8).joined(separator: "\n"))")
    }

    /// Within the line. The planted point of each of 1,000 models stands at nine tenths of what the rule
    /// allows; 921 lie at most 1e-6 beyond the ends, and 79 further out. No `.optimal` answer is worse than
    /// one of them, by the gap: than none of the 921, for which `.optimal` promises it, and as it happens than
    /// none of the 79 either. The answers of the finding are among the models that this asks about
    /// (`ReviewTRE01Group.witnesses`): their better points are within the line, all of them.
    @Test func thePlantedPointsBeatNoAnswer() async throws {
        var within = 0, beyond = 0, better: [String] = [], optimal = 0
        for seed in UInt64(1)...1000 {
            let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "seed \(seed)")
            if RootEnds(of: lp).hold(point) { within += 1 } else { beyond += 1 }
            let answer = try await G.search(.primal).solve(lp, context: SolveContext())
            guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
            optimal += 1
            if G.isBetter(lp.objective(at: point), than: value) {
                better.append("\(seed): \(value), and its point is worth \(lp.objective(at: point))")
            }
        }
        #expect(within == 921 && beyond == 79, "\(within) within, \(beyond) beyond")
        #expect(better == [])
        #expect(optimal >= 628, "\(optimal) answers are optimal")
        for (seed, point) in G.witnesses { #expect(RootEnds(of: G.planted(seed)).hold(point), "seed \(seed)") }
    }

    /// A row that contradicts itself in the last places takes no end from the columns of the others. With y
    /// and z fixed at 1, `1000·y + 0.001·z = 1000.001` is missed by 2.4e-14, and the ends of z, which cross by
    /// 2.4e-11, meet. With a side that is 1e-10 less they cross by 1e-7, and a row reads z beyond both. Behind
    /// either row the siblings whose point beats the optimum keep their ends and their answers. (A run that
    /// stopped where two ends cross left 207 of 222 models behind the first row `.optimal` below their
    /// optimum. HiGHS 1.16.1 has the optimum of each of 29 that it was asked, behind either row.)
    @Test(arguments: [(1000.001, true), (1000.001 - 1e-10, false)] as [(Double, Bool)])
    func aRowThatContradictsItselfInItsLastPlacesTakesNoEndFromTheOthers(row: Double, meet: Bool) async throws {
        var asked = 0, wrong: [String] = []
        for model in Sibling.all where model.turn < model.end {
            let lp = model.lp, optimum = try #require(model.optimum), point = model.pointAtTheTurn
            guard IncumbentRule.admits(point, on: lp, feasibility: 1e-7),
                lp.objective(at: point) < optimum - 1e-6 * max(1, abs(optimum))
            else { continue }
            asked += 1
            let behind = model.lp(behindARowOf: row)
            #expect(IncumbentRule.admits(point + [1, 1], on: behind, feasibility: 1e-7))
            let alone = RootEnds(of: lp), ends = RootEnds(of: behind)
            #expect(!alone.hold(point) && !ends.hold(point + [1, 1]), "\(model)")
            #expect((ends.lower[6] <= ends.upper[6]) == meet, "\(model)")
            // To 1e-8: the limit on the work counts the nonzeros, and the row brings two.
            let pairs = zip(alone.lower + alone.upper, ends.lower.prefix(5) + ends.upper.prefix(5))
            #expect(pairs.allSatisfy { abs($0 - $1) < 1e-8 }, "\(model)")
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await BranchAndBound(
                    engine: Simplex(method), gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
                ).solve(behind, context: SolveContext())
                let value = answer.objectiveValue ?? .nan
                if answer.status != .optimal || !(abs(value - optimum) <= 1e-6 * max(1, abs(optimum))) {
                    wrong.append("\(model), \(method): \(answer.status) \(value), not \(optimum)")
                }
            }
        }
        #expect(asked == 218)
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(8).joined(separator: "\n"))")
    }

    // MARK: Either side of the line

    /// A whole number `d` beyond the end of its column. In min −x0 with a·x0 + y ≤ 2a − 0.9e-7, x0 whole in
    /// 0...3 and y in 0...1, the row leaves x0 at most 2 − d for a = 0.9e-7/d, so x0 = 2 is none as written,
    /// and misses the row by nine tenths of what the rule allows. HiGHS 1.16.1 answers −2 up to
    /// d = 0.99e-6 and −1 from 1.01e-6 on.
    @Test(arguments: [(0.99e-6, -2), (1.01e-6, -1)] as [(Double, Double)])
    func aWholeNumberBesideTheEndOfItsColumn(d: Double, optimum: Double) async throws {
        let a = 0.9e-7 / d
        let lp = denseMIP(
            c: [-1, 0], rows: [[a, 1]], rl: [-.infinity], ru: [2 * a - 0.9e-7], xl: [0, 0], xu: [3, 1], integer: [0])
        #expect(IncumbentRule.admits([2, 0], on: lp, feasibility: 1e-7))
        #expect(abs(RootEnds(of: lp).upper[0] - (2 - d)) < 1e-13)
        #expect(RootEnds(of: lp).hold([2, 0]) == (optimum == -2))
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await G.search(method).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
            #expect(answer.objectiveValue == optimum, "\(method): \(answer.objectiveValue ?? .nan)")
        }
    }

    /// The same behind a choice, for a continuous column: x0 whole in 0...1 costs 1, and z ≥ end + d by the
    /// row 0.05·z + w ≥ 0.05·(end + d), w ≤ 0. With x0 = 0 the row z − 2·x0 ≤ end leaves z at most the end, and
    /// there the rule takes a point for a d up to 4.1e-6. The best of them lies d − 1e-7 beyond the end of z,
    /// because that row may be missed as well, so the answer turns at 1.1e-6 here. HiGHS 1.16.1 answers 0
    /// at 0.99e-6 and 1 from 1.01e-6 on. (Just beyond the turn, at 1.11e-6 to 1.2e-6, the node engine has a
    /// point within its own 1e-7 that lies beyond the line: the answer is 1 there too, and `.feasible`.)
    @Test(arguments: [
        (1, 0.99e-6, 0), (20, 0.99e-6, 0), (200, 0.99e-6, 0), (1, 1.5e-6, 1), (20, 1.5e-6, 1), (200, 1.5e-6, 1),
    ] as [(Double, Double, Double)])
    func aContinuousColumnBesideItsEndBehindAChoice(end: Double, d: Double, optimum: Double) async throws {
        let lp = denseMIP(
            c: [1, 0, 0], rows: [[0, 0.05, 1], [-2, 1, 0]], rl: [0.05 * (end + d), -.infinity], ru: [.infinity, end],
            xl: [0, 0, -1], xu: [1, end + 5, 0], integer: [0])
        #expect(IncumbentRule.admits([0, end + 0.9e-7, 0.9e-7], on: lp, feasibility: 1e-7))
        #expect(abs(RootEnds(of: lp).lower[1] - (end + d)) < 1e-12)
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await G.search(method).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
            #expect(answer.objectiveValue == optimum, "\(method): \(answer.objectiveValue ?? .nan)")
        }
    }

    // MARK: The ends

    /// No point of a problem as written lies beyond an end, by not even a rounding: 2,000 models with whole
    /// numbers up to 3e9 and powers of two, whose rows are met by a planted whole point exactly, two of
    /// three as equations.
    @Test func noPointAsWrittenLiesBeyondAnEnd() {
        var rng = SeededGenerator(seed: 0x7E01_E4D5), moved = 0
        for model in 1...2000 {
            let n = 3 + rng.integer(in: 0...5), m = 2 + rng.integer(in: 0...4)
            let point = (0..<n).map { _ in Double(rng.integer(in: -40...40)) }
            var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
            for _ in 0..<m {
                let row = (0..<n).map { _ -> Double in
                    guard rng.chance(0.6) else { return 0 }
                    return Double(rng.integer(in: -9...9)) * [1, 0x1p-12, 1024, 3e8][rng.integer(in: 0...3)]
                }
                let activity = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
                rows.append(row)
                rl.append(rng.chance(0.7) ? activity : -.infinity)
                ru.append(rng.chance(0.9) ? activity : .infinity)
            }
            let lp = denseMIP(
                c: point.map { _ in 0 }, rows: rows, rl: rl, ru: ru,
                xl: point.map { rng.chance(0.2) ? -.infinity : $0 - Double(rng.integer(in: 0...3)) },
                xu: point.map { rng.chance(0.2) ? .infinity : $0 + Double(rng.integer(in: 0...3)) },
                integer: Array(0..<(n / 2)))
            let ends = RootEnds(of: lp)
            #expect((0..<n).allSatisfy { ends.lower[$0] <= point[$0] && point[$0] <= ends.upper[$0] }, "model \(model)")
            moved += (0..<n).count { ends.lower[$0] > lp.xl[$0] || ends.upper[$0] < lp.xu[$0] }
        }
        #expect(moved > 2000, "\(moved) columns have an end that a row gives them")
    }

    /// The ends run on until nothing moves: x0 ≥ 1 behind seven rows x(k+1) ≥ 2·x(k), the last of them
    /// first, leaves x7 ≥ 128, and a single round leaves x7 ≥ 0. (The chain of seed 29680, item 100, needs
    /// eight rounds.) And an end behind an entry of 1e-4 beside a term of 12,000 is where the row puts it.
    @Test func theEndsRunOnUntilNothingMoves() {
        var rows: [[Double]] = []
        for k in (0..<7).reversed() {
            rows.append([Double](repeating: 0, count: 8))
            (rows[rows.count - 1][k], rows[rows.count - 1][k + 1]) = (-2, 1)
        }
        let chain = denseMIP(
            c: [Double](repeating: 1, count: 8), rows: rows, rl: [Double](repeating: 0, count: 7),
            ru: [Double](repeating: .infinity, count: 7), xl: [1, 0, 0, 0, 0, 0, 0, 0], xu: [Double](repeating: 1000, count: 8),
            integer: [])
        let ends = RootEnds(of: chain)
        for k in 0..<8 {
            #expect(abs(ends.lower[k] - Double(1 << k)) < 1e-9, "x\(k) ≥ \(ends.lower[k])")
            #expect(abs(ends.upper[k] - 1000 / Double(1 << (7 - k))) < 1e-9, "x\(k) ≤ \(ends.upper[k])")
        }
        // 3000·x4 − 0.0001·x2 = −12000.000399 with x4 ≥ −4 leaves x2 ≥ 3.99.
        let large = denseMIP(
            c: [0, 0], rows: [[-0.0001, 3000]], rl: [-12_000.000399], ru: [-12_000.000399], xl: [0, -4], xu: [4, -3.999],
            integer: [])
        #expect(abs(RootEnds(of: large).lower[0] - 3.99) < 1e-7)
    }

    /// Where two ends cross there is no point as written. By up to 1e-9 they meet. By up to 2e-6 the column
    /// keeps the values in reach of both, and the row x1 ≤ 1000·x0 reads it 1e-6 beyond them; by more it has
    /// none, and a search has nothing to ask about.
    @Test(arguments: [
        (1e-12, 0, true), (1e-7, 1e-6, true), (1.9e-6, 1e-6, true), (2.1e-6, nil, false),
    ] as [(Double, Double?, Bool)])
    func endsThatCrossLeaveTheColumnWhatIsInReachOfBoth(by: Double, read: Double?, isThere: Bool) {
        for crossesAbove in [true, false] {
            // x0 is at least 1 + by and at most 1, the one that comes second crossing the other.
            var rows: [(Double, Double)] = [(1 + by, .infinity), (-.infinity, 1)]
            if !crossesAbove { rows.reverse() }
            let lp = denseMIP(
                c: [1, 1], rows: [[1, 0], [1, 0], [-1000, 1]], rl: rows.map(\.0) + [-.infinity], ru: rows.map(\.1) + [0],
                xl: [0, 0], xu: [5, 5000], integer: [1])
            let ends = RootEnds(of: lp), wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
            #expect((ends.lower[0] > ends.upper[0]) == (by > 1e-9))
            #expect((ends.narrowing(wide) != nil) == isThere)
            #expect((G.search(.primal).ruleReading(of: lp, searched: lp) != nil) == isThere)
            if let read { #expect(abs(ends.upper[1] - 1000 * (1 + read)) < 1e-8, "\(ends.upper[1])") }
        }
    }

    /// What `narrowing` leaves a column.
    @Test func aColumnKeepsWhatLiesWithinTheLine() throws {
        // The whole numbers of an integer column within reach, and a share of the reach for the others.
        let lp = denseMIP(
            c: [1, 1], rows: [[1, 0], [0, 1]], rl: [1 + 0.9e-6, 0.5], ru: [3 - 1.1e-6, 0.75], xl: [0, 0], xu: [5, 1], integer: [0])
        let half = try #require(RootEnds(of: lp).narrowing(lp, share: 0.5))
        #expect(half.xl[0] == 1 && half.xu[0] == 2)
        #expect(abs(half.xl[1] - (0.5 - 0.5e-6)) < 1e-12 && abs(half.xu[1] - (0.75 + 0.5e-6)) < 1e-12)
    }

    /// A part that the first search kept is asked about as far as it reaches within the line, and not at
    /// all where it lies beyond it. With 0.05·x0 + y ≤ 0.15 − 2e-8 the row leaves x0 at most 3 − 4e-7, and with
    /// 0.01·x1 − z ≥ 0.02 + 5e-8 it leaves x1 at least 2 + 5e-6.
    @Test func aPartIsKeptAsFarAsItReachesWithinTheLine() async throws {
        let lp = denseMIP(
            c: [-1, 1, 1, 1], rows: [[0.05, 0, 1, 0], [0, 0.01, 0, -1]], rl: [-.infinity, 0.02 + 5e-8],
            ru: [0.15 - 2e-8, .infinity], xl: [0, 0, 0, 0], xu: [9, 9, 1, 1], integer: [0, 1])
        let asked = try #require(G.search(.primal).ruleReading(of: lp, searched: lp)).problem
        #expect(asked.xu[0] == 3 && asked.xl[1] == 3, "\(asked.xu) \(asked.xl)")
        // The same without what the presolve makes of the costs.
        let near = try #require(RootEnds(of: lp).narrowing(lp.withSidesAsAdmitted(feasibility: 1e-7)))
        let reading = RuleReading(near, searched: lp, feasibility: 1e-7)
        #expect(await reading.openParts == [])
        await reading.leaveOpen([BoundChange(column: 0, lower: 2, upper: 9)])
        await reading.leaveOpen([BoundChange(column: 0, lower: 4, upper: 9)])
        await reading.leaveOpen([BoundChange(column: 1, lower: 0, upper: 2)])
        let kept = await reading.openParts
        #expect(kept == [[BoundChange(column: 0, lower: 2, upper: 3)]], "\(kept)")
    }
}
