import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// A finding of 2026-12-24 (met by the second pass on the facade, `ReviewAUT01FindingTests.
// automaticHasOneAnswerOnARowOfLargeWholeNumbers`; these are the session's tests of the search
// alone, written before any repair; specification v0.2 §13.17 item 91).
//
// A model in whole numbers: integer columns, a row of whole coefficients of 1e7 to 1e9, a whole
// side. The default search answers `.optimal` with a point whose activity is whole units beyond
// the side. A node LP holds a row in the row's own scale (1e-7 of 8e7 is 8 units), the rule for
// incumbents refuses the point (it allows 1e-7 and 1e4 units in the last place of the terms),
// and the search then takes it because the final check passes it: that rule allows
// 1e-6 · |side|, 330 units here. HiGHS 1.16.1 (presolve on and off,
// `handoff/run-2026-12-23/whole-rows/`), CP-SAT and the enumeration of the 125 points say 32.

@Suite struct WholeNumbersRowFindingTests {
    /// max cost·x over integer columns in 0…4 under one row `row·x ≤ side`.
    static func model(row: [Int], side: Int, cost: [Int]) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: row.count, row.indices.map { (row: 0, col: $0, value: Double(row[$0])) }),
            c: cost.map { -Double($0) }, sense: .maximize, xl: [Double](repeating: 0, count: row.count),
            xu: [Double](repeating: 4, count: row.count), rl: [-.infinity], ru: [Double(side)],
            integerColumns: row.indices.map { Int32($0) })
    }

    /// The best value over the whole points that hold the row, in Int arithmetic.
    static func enumerated(row: [Int], side: Int, cost: [Int]) -> Int {
        var best = Int.min
        var point = [Int](repeating: 0, count: row.count)
        func visit(_ j: Int) {
            if j == row.count {
                guard zip(row, point).reduce(0, { $0 + $1.0 * $1.1 }) <= side else { return }
                best = max(best, zip(cost, point).reduce(0) { $0 + $1.0 * $1.1 })
                return
            }
            for value in 0...4 { point[j] = value; visit(j + 1) }
        }
        visit(0)
        return best
    }

    /// What is wrong with an answer of the search on such a model; `nil` when nothing is.
    static func fault<A: SolutionAnalysis>(of answer: BranchAndBoundAnalysis<A>, row: [Int], side: Int, optimum: Int) -> String? {
        guard answer.status == .optimal, let objective = answer.objectiveValue, let x = answer.primal else {
            return "\(answer.status)"
        }
        let activity = zip(row, x).reduce(0) { $0 + $1.0 * Int($1.1.rounded()) }
        if activity > side { return "optimal \(objective) at \(x), \(activity - side) beyond the side" }
        return objective == Double(optimum) ? nil : "optimal \(objective), the optimum is \(optimum)"
    }

    /// Critical, in the default search. 8x + 2y + 3z under 70000005x + 80000002y + 50000005z ≤
    /// 330000024 over 0…4 is at most 32, at (4, 0, 0). The search answers `.optimal` 35 at
    /// (4, 0, 1), whose activity is 330000025.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theSearchReturnsNoPointBeyondAWholeSide(_ method: Simplex.Method) async throws {
        let (row, side, cost) = ([70_000_005, 80_000_002, 50_000_005], 330_000_024, [8, 2, 3])
        let optimum = Self.enumerated(row: row, side: side, cost: cost)
        #expect(optimum == 32)
        let lp = Self.model(row: row, side: side, cost: cost)
        for (threads, deterministic) in [(1, true), (1, false), (3, false)] {
            var context = SolveContext()
            context.threads = threads
            context.timeLimit = 20
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: deterministic).solve(lp, context: context)
            let fault = Self.fault(of: answer, row: row, side: side, optimum: optimum)
            #expect(fault == nil, "\(method), \(threads) threads, deterministic \(deterministic): \(fault ?? "")")
        }
    }

    /// The same with a continuous column in the row, s in 0…0.5 with the coefficient 1 and no cost:
    /// s cannot pay for a unit, so the optimum is still 32 (HiGHS: 32, `whole-rows/mixed.lp`).
    /// Green when it was written, before any repair (2026-12-24, 06:04 UTC): no finding, a guard
    /// for the repair of the others, which must not make it the next one.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theSearchReturnsNoPointBeyondAWholeSideOfAMixedRow(_ method: Simplex.Method) async throws {
        let row = [70_000_005.0, 80_000_002, 50_000_005, 1]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 4, row.indices.map { (row: 0, col: $0, value: row[$0]) }),
            c: [-8, -2, -3, 0], sense: .maximize, xl: [0, 0, 0, 0], xu: [4, 4, 4, 0.5], rl: [-.infinity],
            ru: [330_000_024], integerColumns: [0, 1, 2])
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 20
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp, context: context)
        #expect(answer.status == .optimal && answer.objectiveValue == 32,
            "\(method): \(answer.status) \(answer.objectiveValue ?? .nan) at \(answer.primal ?? [])")
    }

    /// The same with coefficients of 1e11 to 1e12, where every term is still a whole number that a
    /// double holds exactly (below 2^53): 700000000005x + 800000000002y + 500000000005z ≤
    /// 3300000000024 has the optimum 32 (HiGHS: 32, `whole-rows/huge.lp`). Here the rule for
    /// incumbents takes (4, 0, 1) itself: its allowance for rounding, 2.2e-12 of the terms, is
    /// 7 units at terms of 3.3e12.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theRuleForIncumbentsTakesNoPointAUnitBeyondAWholeSide(_ method: Simplex.Method) async throws {
        let (row, side, cost) = ([700_000_000_005, 800_000_000_002, 500_000_000_005], 3_300_000_000_024, [8, 2, 3])
        #expect(Self.enumerated(row: row, side: side, cost: cost) == 32)
        let lp = Self.model(row: row, side: side, cost: cost)
        #expect(!IncumbentRule.admits([4, 0, 1], on: lp, feasibility: 1e-7), "the rule admits (4, 0, 1), one unit beyond the side")
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 20
        let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp, context: context)
        let fault = Self.fault(of: answer, row: row, side: side, optimum: 32)
        #expect(fault == nil, "\(method): \(fault ?? "")")
    }

    /// The same on 150 seeded models with three columns: coefficients of 1e7 to 1e9 that are no
    /// multiples of one another, and a side one to five units short of the activity of a point
    /// that the costs prefer. Each answer is held against the enumeration.
    @Test func onSeededRowsOfLargeWholeNumbersTheSearchFindsTheEnumeratedOptimum() async throws {
        var rng = SeededGenerator(seed: 0x57E9_0001)
        var wrong: [String] = []
        for index in 0..<150 {
            let size = [10_000_000, 100_000_000, 1_000_000_000][rng.integer(in: 0...2)]
            let row = (0..<3).map { _ in rng.integer(in: 1...9) * size + rng.integer(in: 1...9) }
            let cost = (0..<3).map { _ in rng.integer(in: 1...9) }
            let tempting = (0..<3).map { _ in rng.integer(in: 1...4) }
            let side = zip(row, tempting).reduce(0) { $0 + $1.0 * $1.1 } - rng.integer(in: 1...5)
            let optimum = Self.enumerated(row: row, side: side, cost: cost)
            let lp = Self.model(row: row, side: side, cost: cost)
            var context = SolveContext()
            context.threads = 1
            context.timeLimit = 20
            let method: Simplex.Method = index % 2 == 0 ? .primal : .dual
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp, context: context)
            if let fault = Self.fault(of: answer, row: row, side: side, optimum: optimum) {
                wrong.append("\(row) ≤ \(side), cost \(cost), \(method): \(fault)")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 150: \(wrong.prefix(4))")
    }
}
