// Rule M1 behind large sides (specification v0.2 §7.3, §13.17 item 76), at the level of an answer:
// the default search and `Automatic()` on seed 1305 of the family of `ReviewMPR03GroupTests` and on
// models around it. The presolve's own tests are in `ZTronLPCoreTests/LargeSidesRepairTests.swift`.
//
// In all of them one row, `3000·x4 − x2/scale = side` with x4 at its lower bound, says from where on
// x2 may lie, behind an entry so small that an engine cannot read it there. The repair of 2026-12-24
// kept that end from the engine at first, as known too coarsely, and the search answered 4.0733 for
// 4.25: these tests are for that. The model beside seed 1305 is red on that state
// (`isHeld(_:row:coefficient:doubts:)` always true), and so is seed 1305.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex

@Suite("Default search and Automatic(): an end that its row does not show")
struct LargeSidesRepairSearchTests {
    static func context() -> SolveContext {
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 60
        return context
    }

    /// The model of five columns, x0 and x1 whole, with the third and the fourth row and x4 as
    /// given.
    static func model(
        entry: Double, side: Double, second: Double = 21.1, fourth: Double = 15, xl: Double, xu: Double
    ) -> CompiledLP {
        let rows: [[Double]] = [
            [0, 0.5, 0.5, -4, 0], [4, 0.3, 0, -0.3, -2], [0, 0, entry, 0, 3000], [1, -3, 1, 7, 0], [0, 0.3, -0.5, 4, 0],
        ]
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 5, cols: 5, entries), c: [1, 0, -0.5, -2.5, -2.5], c0: 0, sense: .minimize,
            xl: [0, 0, 0, 1, xl], xu: [6, 3, 4, 3, xu], rl: [-.infinity, -.infinity, side, -.infinity, 4.3],
            ru: [-3.5, second, side, fourth, 4.3], integerColumns: [0, 1])
    }

    /// Seed 1305 with the numbers around its third row moved. x0 and x1 are whole.
    ///
    /// The third row and x4 ≥ −size leave x2 ≥ end. The first and the last row leave x1 ≤ 1, and
    /// over the last one the fourth row reads `x0 − 3.525·x1 + 1.875·x2 ≤ 1.875·turn`. So a point
    /// with x1 = 0 has x2 in [end, turn], and one with x1 = 1 has x2 in [end, turn + 1.88]. The
    /// objective is `2.5·size − 2.6875 + x0 + 0.1875·x1 − 0.8125·x2 − (x2 − end)/(1200·scale)`.
    struct Sibling: Sendable, CustomStringConvertible {
        /// Where x2 starts and up to where a point with x1 = 0 goes, in units of 1e-4.
        var end: Int
        var turn: Int
        /// The entry of x2 in the third row is −1/scale.
        var scale: Int
        /// x4 lies in [−size, −size + 0.001].
        var size: Int

        var description: String { "end \(end)e-4 turn \(turn)e-4 entry 1/\(scale) size \(size)" }

        /// The double nearest to `units / scale`.
        static func typed(_ units: Int, over scale: Int) -> Double {
            precondition(units.magnitude < 1 << 53, "the quotient would round twice")
            return Double(units) / Double(scale)
        }

        var lp: CompiledLP {
            LargeSidesRepairSearchTests.model(
                entry: -Self.typed(1, over: scale),
                side: -Self.typed(3000 * size * 10_000 * scale + end, over: 10_000 * scale),
                second: Self.typed(211 + 20 * (size - 4), over: 10),
                fourth: Self.typed(75_250_000 + 1875 * turn, over: 10_000_000), xl: -Double(size),
                xu: Self.typed(1 - 1000 * size, over: 1000))
        }

        /// The optimum of the model as typed; `nil` where it has no point.
        var optimum: Double? {
            var best: Double?
            for x1 in 0...1 {
                let top = min(40_000, turn + 18_800 * x1)
                guard top >= end else { continue }
                let value =
                    2.5 * Double(size) - 2.6875 + 0.1875 * Double(x1) - 0.8125 * Double(top) / 1e4
                    - Double(top - end) / 1e4 / (1200 * Double(scale))
                best = min(best ?? value, value)
            }
            return best
        }
    }

    static func isRight(_ answer: any SolutionAnalysis, _ optimum: Double, within gap: Double = 1e-6) -> Bool {
        answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - optimum) <= gap * max(1, abs(optimum))
    }

    /// Whether the default search and `Automatic()` both answer `optimum`.
    static func bothAnswer(_ optimum: Double, on lp: CompiledLP) async throws {
        let search = try await BranchAndBound(engine: Simplex(.dual)).solve(lp, context: context())
        #expect(isRight(search, optimum), "\(search.status) \(String(describing: search.objectiveValue))")
        let facade = try await Automatic().solve(lp, context: context())
        #expect(isRight(facade, optimum), "\(facade.status) \(String(describing: facade.objectiveValue))")
    }

    /// Seed 1305: the row leaves x2 the one value 4, its upper bound. (x4 ≥ −3.9999999999999996, as
    /// the review's generator writes it.) HiGHS 1.16.1 answers 4.25 as well.
    @Test func seed1305() async throws {
        try await Self.bothAnswer(
            4.25, on: Self.model(entry: -0.0001, side: -12_000.0004, xl: -3.9999999999999996, xu: -3.9989999999999997))
    }

    /// The model beside it, `3000·x4 − 0.0001·x2 = −12000.000399` with x4 ≥ −4: x2 has [3.99, 4]
    /// left and the model has a point. (0, 1, 4, 1.5, −3.9999999996666667) is the optimum over
    /// fractions, 4.2499999991667, and HiGHS 1.16.1 answers that.
    @Test func theModelBesideSeed1305() async throws {
        try await Self.bothAnswer(4.2499999991667, on: Self.model(entry: -0.0001, side: -12_000.000399, xl: -4, xu: -3.999))
    }

    /// The entry from 1e-5 to 1e-2, x4 at −4, −40 and −400, and x2 with one value left up to nearly
    /// its whole range: on a grid, with the turn a thousandth to a half below the end (x1 = 0 has no
    /// point) and a little above it (it has one), and 1,500 more at random.
    static let siblings: [Sibling] = {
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

    /// The default search, asked for the exact optimum.
    @Test func theSiblingsOfSeed1305() async throws {
        var wrong: [Int: [String]] = [:]
        for model in Self.siblings {
            let optimum = try #require(model.optimum)
            let search = try await BranchAndBound(
                engine: Simplex(.dual), gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true
            ).solve(model.lp, context: Self.context())
            if !Self.isRight(search, optimum) {
                wrong[model.scale, default: []].append(
                    "\(model): \(search.status) \(String(describing: search.objectiveValue)) for \(optimum)")
            }
        }
        let counts = wrong.sorted { $0.key < $1.key }.map { "1/\($0.key): \($0.value.count)" }
        print("siblings of seed 1305: \(Self.siblings.count) models, wrong answers by entry [\(counts.joined(separator: ", "))]")
        #expect(wrong.isEmpty, "\(wrong.values.joined().prefix(12).joined(separator: "\n"))")
    }

    /// `Automatic()` on every seventh of them, within its gap.
    @Test func theSiblingsOfSeed1305InTheFacade() async throws {
        var wrong: [String] = []
        for model in Self.siblings.enumerated().filter({ $0.offset % 7 == 0 }).map(\.element) {
            let optimum = try #require(model.optimum)
            let facade = try await Automatic().solve(model.lp, context: Self.context())
            if !Self.isRight(facade, optimum, within: 1.01e-4) {
                wrong.append("\(model): \(facade.status) \(String(describing: facade.objectiveValue)) for \(optimum)")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.prefix(12).joined(separator: "\n"))")
    }
}
