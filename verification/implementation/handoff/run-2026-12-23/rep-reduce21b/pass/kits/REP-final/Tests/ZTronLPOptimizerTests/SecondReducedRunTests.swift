// The second run of a search behind `presolve: .reduce` (2026-12-28; `SecondReducedRun.swift` of
// `ZTronLPBranchAndBound`, `Presolve.restsOnCoarseEnds`). The findings it repairs are in `ReducedEndsTests.swift`:
// `thePrimalNodesFindThePointBehindLargeSidesToo`, `theReducedSearchFindsThePointOfSeed78427`,
// `behindLargeSidesNoAnswerIsLost`. When the presolve says that it worked with a coarse end is in
// `CoarseEndNoteTests.swift` of `ZTronLPCoreTests`.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPOptimizer
@testable import ZTronLPSimplex
import ZTronLPTestSupport

enum SecondReducedRun {
    typealias Support = ReviewMPR03Group
    typealias Answer = BranchAndBoundAnalysis<SimplexAnalysis>
    typealias Search = BranchAndBound<Simplex>

    static func answer(
        _ lp: CompiledLP, presolve: MILPPresolve = .reduce, primal: Bool = false, nodeLimit: Int? = nil
    ) async throws -> Answer {
        try await BranchAndBound(
            engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: presolve, gap: Gap(relative: 1e-9, absolute: 1e-9),
            nodeLimit: nodeLimit, deterministic: true
        ).solve(lp, context: Support.context())
    }

    /// Whether a warning of `answer` says that the search ran twice.
    static func ranTwice<Root>(_ answer: BranchAndBoundAnalysis<Root>) -> Bool {
        answer.warnings.contains { $0.contains("it ran once more on the problem as given, as with presolve: .boundsOnly") }
    }

    /// Seed 5911 of the review's family with x4 ≥ y for its 2.5e9, the numbers as they are typed: the optimum is
    /// −6.041666666666667 at (2, −2, 2.452…, 2.821…, y). The column x4 leaves at y, and the row
    /// `−3·x1 − 7·x3 − 0.3·x4 ≥ −13.75 − 0.3·y` gives the upper end of x3: known to 6.8e-8 behind 2.5e9.
    static func behind(_ y: Double) -> CompiledLP {
        var model = Support.model(5_911)
        (model.xl[4], model.xu[4]) = (y, 2 * y)
        (model.rl[0], model.rl[2]) = (6 - y, -(30 * y + 1375) / 100)
        (model.rl[4], model.ru[4]) = (-(y + 10_000) / 10, -(y + 10_000) / 10)
        return model.lp
    }

    /// `behind(y)` with two columns more, u and v, both whole, −1 ≤ u − v ≤ 1, at the cost −`fall` each: unbounded, and by no
    /// column alone.
    static func fallsForEver(_ y: Double, by fall: Double = 1) -> CompiledLP {
        let lp = behind(y)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for column in 0..<lp.n {
            for k in lp.a.colStart[column]..<lp.a.colStart[column + 1] {
                entries.append((Int(lp.a.rowIndex[k]), column, lp.a.values[k]))
            }
        }
        entries += [(lp.m, lp.n, 1), (lp.m, lp.n + 1, -1)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + 1, cols: lp.n + 2, entries), c: lp.c + [-fall, -fall], xl: lp.xl + [0, 0],
            xu: lp.xu + [.infinity, .infinity], rl: lp.rl + [-1], ru: lp.ru + [1],
            integerColumns: lp.integerColumns + [Int32(lp.n), Int32(lp.n + 1)])
    }

    /// Siblings of seed 78427, whose typed row `0.003·x3 − 7·x6 = (6.75 − 7000·y)/1000` leaves x3 = 9/4 at x6 = y.
    static func behindAnEquation(_ seed: UInt64) -> (model: Support.Model, optimum: Double) {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x784)
        let y = Double(g.integer(in: 1...90)) * 1e7 + Double(g.integer(in: 0...99))
        var model = Support.model(78_427)
        (model.xl[6], model.xu[6]) = (0.5 * y, y)
        let side = (6.75 - 7000 * y) / 1000
        (model.rl[4], model.ru[4]) = (side, side)
        return (model, 3 * y - 20.875)
    }

    /// Siblings of seed 58531, whose large column has one value: `−1000·x0 + 0.3·x4 = (3·y + 10000)/10`.
    static func pinned(_ seed: UInt64) -> (model: Support.Model, optimum: Double) {
        var g = SeededGenerator(seed: seed &* 2_654_435_761 &+ 0x585)
        let y = Double(g.integer(in: 10...900)) * 1e7 + Double(g.integer(in: 0...9))
        var model = Support.model(58_531)
        (model.xl[4], model.xu[4]) = (-9 * y, 11 * y)
        (model.rl[2], model.ru[2]) = (19 - 2 * y, 21.5 - 2 * y)
        let side = (3 * y + 10_000) / 10
        (model.rl[3], model.ru[3]) = (side, side)
        return (model, 2 * y + 3.75)
    }

    /// The families, `kind` by `kind`, each with the optimum of its numbers as typed and what is allowed beside it.
    static func sibling(_ kind: String, _ seed: UInt64) -> (model: Support.Model, optimum: Double, allowance: Double) {
        switch kind {
        case "94423", "5911":
            let made = ReducedEnds.behindLargeSides(2 * seed + (kind == "5911" ? 1 : 0))
            return (made.model, made.optimum, made.allowance)
        case "94423, an inequality":
            // `15·x3 + 2·x4 ≥ 15·x + 2·y` for the equation: the same one point.
            var made = ReducedEnds.behindLargeSides(2 * seed)
            made.model.ru[3] = .infinity
            return (made.model, made.optimum, made.allowance)
        case "78427":
            let made = behindAnEquation(seed)
            return (made.model, made.optimum, 1e-12 * abs(made.optimum))
        default:
            let made = pinned(seed)
            return (made.model, made.optimum, 1e-12 * abs(made.optimum))
        }
    }
}

@Suite("What the search behind .reduce answers and proves stays what it is")
struct ReducedAnswersThatStayTests {
    typealias Support = ReviewMPR03Group

    /// The optimum of the numbers as typed (an exact simplex over fractions), through either simplex.
    static func check(_ seed: UInt64, _ optimum: Double) async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(seed), presolve: .reduce, primal: primal)
            #expect(answer.status == "optimal", "seed \(seed), primal \(primal): \(answer.text)")
            #expect(
                abs(answer.objective - optimum) <= 1e-6 * Swift.max(1, abs(optimum)),
                "seed \(seed), primal \(primal): \(answer.text) for \(optimum)")
            #expect(answer.miss <= 1, "seed \(seed), primal \(primal): \(answer.text)")
        }
    }

    /// The optima that the first form of this repair, which moved the ends out, lost or left without a proof
    /// (231139, 5347, 69688, 58531), and four others of the family with large numbers.
    @Test(
        arguments: [
            (231_139, 299999994.875), (5_347, 299999997.3333333), (69_688, 74999956664.375), (58_531, 600000003.75),
            (114_211, 1.8125), (57_091, -2.125), (81_379, -0.75),
        ] as [(UInt64, Double)])
    func theOptimumOfTheTypedNumbersIsKept(_ seed: UInt64, _ optimum: Double) async { await Self.check(seed, optimum) }

    /// Seed 216511, where the first form answered another optimum than the default search.
    @Test func theDefaultsOptimumOfSeed216511IsKept() async {
        for primal in [false, true] {
            let reduced = await Support.search(Support.model(216_511), presolve: .reduce, primal: primal)
            let plain = await Support.search(Support.model(216_511), presolve: .boundsOnly, primal: primal)
            #expect(Support.agree(reduced, plain), "primal \(primal): \(reduced.text) for \(plain.text)")
        }
    }

    /// Seed 68983: the optimum of the typed numbers is −8/7, and the package's searches, this one and the default one, stop
    /// 8.2e-7 above it, on an end that the numbers do not know better. That is the answer of before the second run,
    /// bit for bit: the first run ends `.optimal`, and nothing asks it again.
    @Test func theAnswerOfSeed68983IsTheOneOfBefore() async throws {
        for primal in [false, true] {
            let answer = try await SecondReducedRun.answer(Support.model(68_983).lp, primal: primal)
            #expect(answer.status == .optimal && answer.objectiveValue == -1.1428563278345845, "\(answer.objectiveValue ?? .nan)")
            #expect(abs((answer.objectiveValue ?? .nan) + 8.0 / 7) <= 1e-6, "\(answer.objectiveValue ?? .nan)")
            #expect(!SecondReducedRun.ranTwice(answer))
        }
    }

    @Test func aModelWithoutAPointIsStillCalledSo() async {
        for primal in [false, true] {
            let answer = await Support.search(Support.model(80_326), presolve: .reduce, primal: primal)
            #expect(answer.status == "infeasible", "primal \(primal): \(answer.text)")
        }
    }
}

@Suite("A search behind .reduce that worked with a coarse end and has no proof runs once more")
struct SecondReducedRunTests {
    typealias Support = ReviewMPR03Group
    typealias Second = SecondReducedRun
    typealias Search = BranchAndBound<Simplex>

    /// 100 siblings of each diagnosed model, through either simplex: every one has the optimum of its numbers. Without the
    /// second run 94423 loses 2 of 200 with dual nodes and 28 with primal ones, its inequality 26 and 64, 78427
    /// 28 and 28, and 83 of 5911 have no proof. 58531 loses none, and none of it runs twice.
    @Test(arguments: ["94423", "94423, an inequality", "78427", "5911", "58531"], [false, true])
    func noSiblingLosesItsAnswer(_ kind: String, _ primal: Bool) async {
        var twice = 0
        for seed in 0..<UInt64(100) {
            let made = Second.sibling(kind, seed)
            guard let answer = try? await Second.answer(made.model.lp, primal: primal) else {
                Issue.record("\(kind) \(seed) threw")
                continue
            }
            let judged = Support.judged(answer.status, answer.objectiveValue, answer.primal, nil, made.model)
            #expect(judged.status == "optimal" && judged.miss <= 1, "\(kind) \(seed), primal \(primal): \(judged.text)")
            #expect(
                abs(judged.objective - made.optimum) <= made.allowance,
                "\(kind) \(seed), primal \(primal): \(judged.text) for \(made.optimum)")
            if Second.ranTwice(answer) { twice += 1 }
        }
        #expect(kind != "58531" || twice == 0, "\(kind), primal \(primal): \(twice)")
        #expect(kind == "58531" || kind == "94423" && !primal || twice > 0, "\(kind), primal \(primal): \(twice)")
    }

    /// The models of the review's family that ran twice when the second run was built (2026-12-28): 169 of the seeds 0 to
    /// 244,799 with dual nodes, and as many with primal ones. The first 147 were "infeasible or unbounded" before, by a
    /// column that the presolve found to improve for ever, and are unbounded, as the default search says; the others
    /// had no point or no proof, and have the default search's objective.
    static let unbounded: [UInt64] = [
        3_020, 5_468, 6_932, 9_860, 12_128, 17_348, 18_596, 19_364, 19_868, 20_156, 22_124, 23_528, 26_000, 27_452, 28_004,
        29_192, 32_840, 33_416, 34_400, 35_624, 36_500, 37_580, 38_552, 39_152, 39_656, 40_088, 40_436, 42_428, 44_336, 46_928,
        50_192, 50_288, 50_324, 52_856, 55_988, 56_204, 57_920, 60_776, 60_848, 62_576, 65_924, 69_728, 70_760, 74_336, 76_832,
        77_624, 77_696, 77_828, 78_296, 80_924, 81_260, 84_284, 85_832, 86_648, 87_008, 91_496, 94_040, 94_832, 99_272, 103_460,
        104_996, 105_236, 105_680, 105_716, 106_436, 107_864, 111_152, 113_372, 114_272, 115_196, 116_780, 119_024, 119_120,
        119_684, 122_564, 122_732, 123_188, 125_600, 126_212, 127_604, 127_964, 132_848, 134_360, 134_804, 136_136, 136_436,
        139_016, 139_364, 142_028, 145_280, 145_316, 147_668, 147_704, 147_968, 148_580, 151_592, 152_888, 152_912, 153_116,
        158_768, 159_020, 161_480, 164_084, 164_456, 165_356, 170_456, 170_492, 172_472, 173_804, 174_764, 176_900, 177_008,
        179_120, 181_928, 185_240, 189_092, 189_560, 192_728, 192_824, 194_768, 197_708, 202_064, 203_084, 207_764, 211_976,
        212_444, 214_976, 215_168, 216_284, 217_700, 218_216, 220_388, 221_108, 223_880, 226_340, 227_204, 228_152, 229_040,
        230_780, 230_864, 233_552, 239_156, 239_732, 241_076, 241_112, 241_688, 244_604,
    ]
    static let withAPoint: [UInt64] = [
        7_063, 19_545, 32_575, 33_583, 47_624, 57_201, 57_895, 72_645, 78_427, 94_423, 96_199, 100_590, 105_799, 110_911,
        162_932, 171_762, 184_603, 185_324, 185_863, 186_991, 190_932, 206_695, 223_303, 237_429,
    ]

    @Test(arguments: [false, true])
    func theModelsOfTheFamilyThatRunTwiceHaveTheDefaultSearchsAnswer(_ primal: Bool) async throws {
        var twice = 0
        for seed in Self.unbounded {
            let answer = try await Second.answer(Support.model(seed).lp, primal: primal)
            #expect(answer.status == .unbounded, "seed \(seed), primal \(primal): \(answer.status)")
            if Second.ranTwice(answer) { twice += 1 }
        }
        for seed in Self.withAPoint {
            let model = Support.model(seed)
            let answer = try await Second.answer(model.lp, primal: primal)
            let judged = Support.judged(answer.status, answer.objectiveValue, answer.primal, nil, model)
            let plain = await Support.search(model, presolve: .boundsOnly)
            #expect(
                abs(judged.objective - plain.objective) <= 1e-6 * Swift.max(1, abs(plain.objective)) && judged.miss <= 1,
                "seed \(seed), primal \(primal): \(judged.text) for \(plain.text)")
            if Second.ranTwice(answer) { twice += 1 }
        }
        #expect(twice == 169, "primal \(primal): \(twice)")
    }

    /// The note is set on 493 of the first 6,000 models of the family (9,990 of 122,400), nearly all of them with an answer that is
    /// proved: a note that is never set, or always, or by another limit, is another count.
    @Test func theNoteIsSetOnAsManyModelsOfTheFamilyAsItWas() {
        let tolerances = Simplex(.dual).tolerances
        let noted = (0..<UInt64(6_000)).filter { seed in
            Presolve.run(
                Support.model(seed).lp.withSidesAsRead(feasibility: tolerances.primalFeasibility), tolerances: tolerances,
                mode: .reduceMILP, options: .init(rules: .milp)
            ).restsOnCoarseEnds
        }
        #expect(noted.count == 493, "\(noted.count)")
    }

    /// Where the first run has no point, the answer is that of the search with `.boundsOnly`, number for number, and
    /// a warning says so. The counts are those of both runs.
    @Test(arguments: [(78_427, false), (78_427, true), (94_423, true)] as [(UInt64, Bool)])
    func theSecondRunIsTheSearchWithBoundsOnly(_ seed: UInt64, _ primal: Bool) async throws {
        let lp = Support.model(seed).lp
        let answer = try await Second.answer(lp, primal: primal)
        let plain = try await Second.answer(lp, presolve: .boundsOnly, primal: primal)
        #expect(answer.status == .optimal && plain.status == .optimal, "\(answer.status) \(plain.status)")
        #expect(answer.objectiveValue == plain.objectiveValue && answer.primal == plain.primal && answer.bound == plain.bound)
        #expect(answer.gap == plain.gap && answer.root.objectiveValue == plain.root.objectiveValue)
        #expect(answer.warnings == [Search.secondRunWarning(.infeasible)] + plain.warnings, "\(answer.warnings)")
        #expect(answer.incumbentHistory.map(\.objective) == plain.incumbentHistory.map(\.objective))
        #expect(answer.nodesProcessed >= plain.nodesProcessed && answer.lpIterations > plain.lpIterations)
        #expect(answer.finalChecks == 1)
    }

    /// A listener sees one search: one start, one end, and points that only get better.
    @Test func aListenerSeesOneSearch() async throws {
        let (stream, continuation) = AsyncStream<SolverEvent>.makeStream(bufferingPolicy: .unbounded)
        var context = Support.context()
        context.progress = { continuation.yield($0) }
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(
            Support.model(78_427).lp, context: context)
        continuation.finish()
        var started = 0, finished = 0, last = false
        var points: [Double] = []
        for await event in stream {
            if case .started = event { started += 1 }
            if case .newIncumbent(let objective, _, _) = event { points.append(objective) }
            last = event.isFinished
            finished += last ? 1 : 0
        }
        #expect(Second.ranTwice(answer) && started == 1 && finished == 1 && last, "\(started) \(finished) \(last)")
        #expect(!points.isEmpty && points == points.sorted(by: >) && points.last == answer.objectiveValue, "\(points)")
        #expect(points == answer.incumbentHistory.map(\.objective), "\(points)")
    }

    /// Without a coarse end the first run is believed, whatever it says; and one that ends `.optimal` is the answer, coarse
    /// end or not. (`PlannedRoots` says how the first root is made to say something else.)
    @Test func withoutACoarseEndOrWithAProofThereIsOneRun() async throws {
        for (y, root, status) in [
            (2.5e3, PlannedRoots.Root.infeasible, SolveStatus.infeasible), (2.5e3, .unbounded, .infeasibleOrUnbounded),
            (2.5e3, .unproved(), .feasible(stoppedBy: .searchExhausted)), (2.5e3, .asItIs, .optimal), (2.5e9, .asItIs, .optimal),
        ] {
            let engine = PlannedRoots(plan: [root])
            let answer = try await engine.search(Second.behind(y))
            #expect(answer.status == status, "\(y) \(root): \(answer.status)")
            #expect(await engine.tally.roots == 1 && !Second.ranTwice(answer), "\(y) \(root): \(answer.warnings)")
        }
        // The same with the coarse end: twice, unless the first run is a proof.
        for root in [PlannedRoots.Root.infeasible, .unbounded, .unproved()] {
            let engine = PlannedRoots(plan: [root])
            let answer = try await engine.search(Second.behind(2.5e9))
            #expect(answer.status == .optimal, "\(root): \(answer.status)")
            #expect(await engine.tally.roots == 2 && Second.ranTwice(answer), "\(root): \(answer.warnings)")
        }
    }

    /// A run that a limit of the caller ended is never made again: a deadline or a cancellation at the root, one that ends the
    /// search for a point behind an unbounded root, the caller's nodes.
    @Test func aRunThatALimitEndedIsNotMadeAgain() async throws {
        for (signal, reason) in [(StopSignal.deadline, StopReason.timeLimit), (.cancelled, .cancelled)] {
            let engine = PlannedRoots(plan: [.stopped(signal)])
            let answer = try await engine.search(Second.behind(2.5e9))
            #expect(answer.status == .noSolution(stoppedBy: reason), "\(answer.status)")
            #expect(await engine.tally.roots == 1 && !Second.ranTwice(answer), "\(answer.warnings)")
        }
        // Seed 78427 is "infeasible" after 11 nodes. With 10 the limit ends the run; with 11 none is left for another.
        let lp = Support.model(78_427).lp
        let whole = try await Second.answer(lp)
        try #require(whole.status == .optimal && whole.nodesProcessed > 11, "\(whole.status) \(whole.nodesProcessed)")
        for (limit, status) in [(10, SolveStatus.noSolution(stoppedBy: .nodeLimit)), (11, .infeasible)] {
            let answer = try await Second.answer(lp, nodeLimit: limit)
            #expect(answer.status == status && answer.nodesProcessed == limit, "\(limit): \(answer.status) \(answer.nodesProcessed)")
            #expect(!Second.ranTwice(answer), "\(limit): \(answer.warnings)")
        }
        // With one node more the second run has that one, and no more than the caller gave are processed.
        let one = try await Second.answer(lp, nodeLimit: 12)
        #expect(Second.ranTwice(one) && one.nodesProcessed <= 12, "\(one.status) \(one.nodesProcessed) \(one.warnings)")
    }

    /// The second run has what the first one left of the caller's time.
    @Test func theSecondRunHasWhatIsLeftOfTheTime() async throws {
        let engine = PlannedRoots(plan: [.infeasible])
        _ = try await engine.search(Second.behind(2.5e9))
        let limits = await engine.tally.timeLimits.compactMap { $0 }
        try #require(limits.count == 2 && limits[0] == Support.context().timeLimit, "\(limits)")
        #expect(limits[1] < limits[0] && limits[1] > 0, "\(limits)")
    }

    /// The findings' models with every core and in no fixed order.
    @Test(arguments: [(78_427, 233099979.125), (94_423, -23309999993.5625)] as [(seed: UInt64, optimum: Double)], [false, true])
    func severalWorkersFindThePointToo(_ model: (seed: UInt64, optimum: Double), _ primal: Bool) async throws {
        let answer = try await BranchAndBound(
            engine: primal ? Simplex(.primal) : Simplex(.dual), presolve: .reduce, gap: Gap(relative: 1e-9, absolute: 1e-9)
        ).solve(Support.model(model.seed).lp)
        #expect(answer.status == .optimal, "\(answer.status) \(answer.warnings)")
        #expect(
            abs((answer.objectiveValue ?? .nan) - model.optimum) <= 1e-12 * abs(model.optimum), "\(answer.objectiveValue ?? .nan)")
    }

    /// The memory of the caller ends a run with time and nodes left.
    @Test func aRunThatTheMemoryEndedIsNotMadeAgain() async throws {
        var context = Support.context()
        context.memoryBudgetBytes = 1
        let answer = try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(
            Support.model(78_427).lp, context: context)
        #expect(answer.status == .noSolution(stoppedBy: .memoryBudget), "\(answer.status)")
        #expect(!Second.ranTwice(answer), "\(answer.warnings)")
    }

    /// Behind an unbounded reduced root without a point of its own the search looks for one, and a deadline that ends that leaves
    /// the answer open: the caller's limit ended the run. (The reduced problem of seed 94423 has no integer column.)
    @Test func aPointSearchThatALimitEndedIsNotMadeAgain() async throws {
        let engine = PlannedRoots(plan: [.unboundedWithoutAPoint, .stopped(.deadline)])
        let answer = try await engine.search(Support.model(94_423).lp)
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(await engine.tally.roots == 2 && !Second.ranTwice(answer), "\(answer.warnings)")
    }

    /// Where the reduced problem has integer columns a ray of its root is none of the model's, so the first run ends by itself and
    /// open; the second one has the model's own ray, along (1, 1) of the last two columns. Left open there too, the
    /// answer is.
    @Test func aModelThatFallsForEverIsCalledSoByTheSecondRun() async throws {
        let falls = Second.fallsForEver(2.5e9)
        var strategy = BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)
        var answer = try await strategy.solve(falls, context: Support.context())
        #expect(answer.status == .unbounded && Second.ranTwice(answer), "\(answer.status) \(answer.warnings)")
        strategy.feasibilityOutcomeOverride = .undecided
        answer = try await strategy.solve(falls, context: Support.context())
        #expect(answer.status == .infeasibleOrUnbounded && Second.ranTwice(answer), "\(answer.status) \(answer.warnings)")
    }

    /// The same model with a fall so small that the root LP takes it for none: its bound then rests on how far out a column
    /// without a bound is read, and the relaxation of the model as given is solved whole. The ray is the model's own there, so
    /// the first run looks for a point, has one, and is the answer. Left open by a limit it is not made again.
    @Test func aPointSearchBehindTheModelsOwnRayThatALimitEndedIsNotMadeAgain() async throws {
        let falls = Second.fallsForEver(2.5e9, by: 0x1p-26)
        var strategy = BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)
        var answer = try await strategy.solve(falls, context: Support.context())
        #expect(answer.status == .unbounded && !Second.ranTwice(answer), "\(answer.status) \(answer.warnings)")
        strategy.feasibilityOutcomeOverride = .undecided
        answer = try await strategy.solve(falls, context: Support.context())
        #expect(answer.status == .infeasibleOrUnbounded && !Second.ranTwice(answer), "\(answer.status) \(answer.warnings)")
    }

    /// What is taken where the second run has no better answer: the first run's, with a warning, whatever ended the second one,
    /// an error too.
    @Test func theFirstAnswerStandsBesideASecondRunWithoutOne() async throws {
        let lp = Second.behind(2.5e9)
        for second in [PlannedRoots.Root.unfinished, .stopped(.deadline), .fails] {
            for (first, status) in [
                (PlannedRoots.Root.infeasible, SolveStatus.infeasible), (.unbounded, .infeasibleOrUnbounded),
                (.unproved(), .feasible(stoppedBy: .searchExhausted)),
            ] {
                let engine = PlannedRoots(plan: [first, second])
                let answer = try await engine.search(lp)
                #expect(answer.status == status, "\(first), \(second): \(answer.status)")
                #expect(await engine.tally.roots == 2 && Second.ranTwice(answer), "\(first), \(second): \(answer.warnings)")
                #expect((answer.primal != nil) == (status.stopReason == .searchExhausted), "\(first), \(second)")
            }
        }
        // "Infeasible" and "infeasible or unbounded" of the second run beside a point of the first, which the model admits; and
        // the latter beside "infeasible", which says more.
        for (first, second, status) in [
            (PlannedRoots.Root.unproved(), PlannedRoots.Root.infeasible, SolveStatus.feasible(stoppedBy: .searchExhausted)),
            (.unproved(), .unbounded, .feasible(stoppedBy: .searchExhausted)), (.infeasible, .unbounded, .infeasible),
        ] {
            let engine = PlannedRoots(plan: [first, second])
            let answer = try await engine.search(lp)
            #expect(answer.status == status, "\(first), \(second): \(answer.status)")
            #expect(answer.warnings.last?.contains("this is the answer of the first") == true, "\(answer.warnings)")
        }
    }

    /// Two runs without a point: "infeasible" by both, and by the second where the first left it open.
    @Test func whatTheSecondRunProvesWithoutAPointIsTheAnswer() async throws {
        let lp = Second.behind(2.5e9)
        for (first, second, status) in [
            (PlannedRoots.Root.infeasible, PlannedRoots.Root.infeasible, SolveStatus.infeasible),
            (.unbounded, .infeasible, .infeasible), (.unbounded, .unbounded, .infeasibleOrUnbounded),
        ] {
            let engine = PlannedRoots(plan: [first, second])
            let answer = try await engine.search(lp)
            #expect(answer.status == status && answer.primal == nil, "\(first), \(second): \(answer.status)")
            #expect(answer.warnings.first?.contains("this is the answer of that run") == true, "\(answer.warnings)")
        }
    }

    /// Two runs with a point. The better one is the answer's; the status is what the second run's bound proves of it. A first point
    /// that is further below that bound than two objectives of one answer may differ contradicts it, and nothing is called
    /// optimal. (x2 costs −1: `below` makes the optimum of an LP worse by 0.9625 of what it takes off x2.)
    @Test func theBetterOfTwoPointsIsTheAnswer() async throws {
        let lp = Second.behind(2.5e9)
        let end = 2.4523810052487134
        let optimum = try #require(try await Second.answer(lp, presolve: .boundsOnly).objectiveValue)

        // The first point is the worse one: the second run's answer, and every point that was announced was better than the last.
        let (stream, continuation) = AsyncStream<SolverEvent>.makeStream(bufferingPolicy: .unbounded)
        var engine = PlannedRoots(plan: [.unproved(below: end - 0.01)])
        var answer = try await engine.search(lp) { continuation.yield($0) }
        continuation.finish()
        #expect(answer.status == .optimal && answer.objectiveValue == optimum, "\(answer.status) \(answer.objectiveValue ?? .nan)")
        #expect(answer.warnings.first == BranchAndBound<PlannedRoots>.secondRunWarning(.feasible(stoppedBy: .searchExhausted)))
        var events: [SolverEvent] = []
        for await event in stream { events.append(event) }
        let announced = events.compactMap { event -> Double? in
            if case .newIncumbent(let objective, _, _) = event { return objective }
            return nil
        }
        #expect(announced.count == 2 && announced == announced.sorted(by: >) && announced.last == optimum, "\(announced)")
        #expect(answer.incumbentHistory.map(\.objective) == announced && answer.incumbents == 2)
        #expect(answer.nodesProcessed == 2 && answer.incumbentHistory.last?.node == 1, "\(answer.nodesProcessed)")
        #expect(events.filter(\.isFinished).count == 1 && events.last?.isFinished == true)

        // The first point is the better one by less than that: it stays, optimal by the second run's bound.
        engine = PlannedRoots(plan: [.unproved(), .below(end - 2e-6)])
        answer = try await engine.search(lp)
        #expect(answer.status == .optimal, "\(answer.status) \(answer.warnings)")
        #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-12, "\(answer.objectiveValue ?? .nan)")
        #expect(answer.bound == answer.objectiveValue && answer.gap == 0, "\(answer.bound ?? .nan) \(answer.gap ?? .nan)")
        #expect(answer.warnings.last == BranchAndBound<PlannedRoots>.provedBySecondRunWarning, "\(answer.warnings)")

        // By more: it stays, and is not called optimal.
        engine = PlannedRoots(plan: [.unproved(), .below(end - 0.01)])
        answer = try await engine.search(lp)
        #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-12, "\(answer.objectiveValue ?? .nan)")
        #expect(answer.warnings.last?.contains("this is the answer of the first") == true, "\(answer.warnings)")

        // Two points without a proof: the better one, whichever run had it.
        for (first, second) in [(end, end - 0.01), (end - 0.01, end)] {
            engine = PlannedRoots(plan: [.unproved(below: first), .unproved(below: second)])
            answer = try await engine.search(lp)
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(answer.status)")
            #expect(abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(first) \(second): \(answer.objectiveValue ?? .nan)")
        }
    }

    /// The rule for two runs, line by line (`TakenOfTwoRuns.of(first:isAdmitted:second:)`).
    @Test func theRuleForEveryPairOfEnds() {
        func taken(
            _ first: SolveStatus, _ p: Double?, _ second: SolveStatus, _ q: Double? = nil, bound: Double? = nil, admitted: Bool = true
        ) -> TakenOfTwoRuns {
            .of(first: RunEnd(status: first, value: p), isAdmitted: admitted, second: RunEnd(status: second, value: q, bound: bound))
        }
        let exhausted = SolveStatus.feasible(stoppedBy: .searchExhausted), late = SolveStatus.feasible(stoppedBy: .timeLimit)
        let none = [SolveStatus.noSolution(stoppedBy: .timeLimit), .noSolution(stoppedBy: .nodeLimit), .numericalFailure("x")]
        // Without a point of the first run.
        for second in [SolveStatus.optimal, exhausted, late, .unbounded] {
            #expect(taken(.infeasible, nil, second, 3) == .second && taken(.infeasibleOrUnbounded, nil, second, 3) == .second)
        }
        #expect(taken(.infeasible, nil, .infeasible) == .second && taken(.infeasibleOrUnbounded, nil, .infeasible) == .second)
        #expect(taken(.infeasible, nil, .infeasibleOrUnbounded) == .first)
        #expect(taken(.infeasibleOrUnbounded, nil, .infeasibleOrUnbounded) == .second)
        for second in none {
            #expect(taken(.infeasible, nil, second) == .first && taken(.infeasibleOrUnbounded, nil, second) == .first)
        }
        // With one, worth 5.
        for second in none + [.infeasible, .infeasibleOrUnbounded] {
            #expect(taken(exhausted, 5, second) == .first && taken(exhausted, 5, second, admitted: false) == .first)
        }
        #expect(taken(exhausted, 5, .unbounded, 9) == .second && taken(exhausted, 5, .unbounded) == .second)
        for second in [SolveStatus.optimal, exhausted, late] {
            #expect(taken(exhausted, 5, second, 5, bound: 5) == .second && taken(exhausted, 5, second, 4, bound: 4) == .second)
            #expect(taken(exhausted, 5, second, 6, bound: 6) == .first)
            #expect(taken(exhausted, 5, second, 6, bound: 6, admitted: false) == .second)
        }
        // Worse by less than the bound leaves open, and by less than two objectives of one answer may differ (5e-6 here).
        #expect(taken(exhausted, 5, .optimal, 5.0004, bound: 4.9999) == .firstPointBySecondBound)
        #expect(taken(exhausted, 5, .optimal, 5.000004, bound: 5.000004) == .firstPointBySecondBound)
        #expect(taken(exhausted, 5, .optimal, 5.000006, bound: 5.000006) == .first)
        #expect(taken(exhausted, 5, .optimal, 5.000004) == .firstPointBySecondBound && taken(exhausted, 5, .optimal, 5.1) == .first)
        #expect(taken(exhausted, 5, exhausted, 5.0004, bound: 4.9999) == .first && taken(exhausted, 5, late, 5.0004, bound: 4.9999) == .first)
    }

    /// The searches that a search runs inside itself are asked for something else than the answer of the model, and are not asked
    /// again; nor is any status but the three.
    @Test func onlyTheSearchOfACallerIsAskedOnceMore() async throws {
        let lp = Second.behind(2.5e9)
        var strategy = BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)
        var first = try await strategy.solve(lp)
        #expect(first.status == .optimal && first.restsOnCoarseEnds && !strategy.isAskedOnceMore(first))
        let asked = [SolveStatus.infeasible, .infeasibleOrUnbounded, .feasible(stoppedBy: .searchExhausted)]
        for status in asked {
            first.base.status = status
            first.restsOnCoarseEnds = true
            #expect(strategy.isAskedOnceMore(first), "\(status)")
            first.restsOnCoarseEnds = false
            #expect(!strategy.isAskedOnceMore(first), "\(status)")
        }
        first.restsOnCoarseEnds = true
        for status in [
            SolveStatus.unbounded, .numericalFailure("x"), .noSolution(stoppedBy: .timeLimit), .feasible(stoppedBy: .timeLimit),
            .feasible(stoppedBy: .nodeLimit), .feasible(stoppedBy: .cancelled), .feasible(stoppedBy: .memoryBudget),
        ] {
            first.base.status = status
            #expect(!strategy.isAskedOnceMore(first), "\(status)")
        }
        first.base.status = .infeasible
        strategy.stopAtFirstIncumbent = true
        #expect(!strategy.isAskedOnceMore(first))
        (strategy.stopAtFirstIncumbent, strategy.objectiveToBeat) = (false, 3)
        #expect(!strategy.isAskedOnceMore(first))
        (strategy.objectiveToBeat, strategy.admittedOn) = (nil, AdmittedPoints(of: lp, in: [[]], feasibility: 1e-7))
        #expect(!strategy.isAskedOnceMore(first))
        // The default search has no such presolve.
        #expect(try await !BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp).restsOnCoarseEnds)
    }
}

/// `Simplex(.dual)` whose root LPs go as planned, in the order in which they are solved: the first is that of the first run,
/// the next one that of the second. Those beyond the plan go as they go.
struct PlannedRoots: NodeLPStrategy {
    enum Root: Sendable {
        case asItIs
        /// With the column of the cost −1 no higher than this.
        case below(Double)
        /// The same, and without a checked bound: a search that takes it ends without a proof.
        case unproved(below: Double = .infinity)
        case infeasible, unbounded, unfinished, fails
        /// Unbounded, and the analysis has no point to start from.
        case unboundedWithoutAPoint
        case stopped(StopSignal)
    }
    actor Tally {
        private(set) var timeLimits: [Double?] = []
        var roots: Int { timeLimits.count }
        func next(in timeLimit: Double?) -> Int {
            timeLimits.append(timeLimit)
            return timeLimits.count - 1
        }
    }
    struct Worker: ~Copyable {
        var engine: SimplexEngine
        let lp: CompiledLP
        let context: SolveContext
        var keepsThePoint = true
    }
    struct Failure: Error {}

    let inner = Simplex(.dual)
    let plan: [Root]
    let tally = Tally()

    init(plan: [Root]) { self.plan = plan }

    func search(
        _ lp: CompiledLP, progress: (@Sendable (SolverEvent) -> Void)? = nil
    ) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = ReviewMPR03Group.context()
        context.progress = progress
        return try await BranchAndBound(
            engine: self, presolve: .reduce, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
        ).solve(lp, context: context)
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker {
        Worker(engine: inner.makeWorker(lp: lp, context: context), lp: lp, context: context)
    }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let index = await tally.next(in: w.context.timeLimit)
        let root = index < plan.count ? plan[index] : .asItIs
        switch root {
        case .stopped(let signal): throw signal
        case .fails: throw Failure()
        case .below(let most), .unproved(let most):
            var upper = w.lp.xu
            if let column = w.lp.c.firstIndex(of: -1) { upper[column] = Swift.min(upper[column], most) }
            w.engine = inner.makeWorker(lp: w.lp.withColumnBounds(xl: w.lp.xl, xu: upper), context: w.context)
        default: break
        }
        let result = try await inner.solveRoot(&w.engine, gate: &gate)
        switch root {
        case .infeasible: return NodeLPResult(outcome: .infeasible, state: result.state, iterations: result.iterations)
        case .unbounded, .unboundedWithoutAPoint:
            if case .unboundedWithoutAPoint = root { w.keepsThePoint = false }
            return NodeLPResult(outcome: .unbounded, state: result.state, iterations: result.iterations)
        case .unfinished: return NodeLPResult(outcome: .limit, state: result.state, iterations: result.iterations)
        case .unproved: return NodeLPResult(outcome: result.outcome, state: result.state, iterations: result.iterations)
        default: return result
        }
    }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing Worker) -> SimplexAnalysis {
        var analysis = inner.rootAnalysis(result, worker: worker.engine)
        if !worker.keepsThePoint { analysis.base.primal = nil }
        return analysis
    }
}
