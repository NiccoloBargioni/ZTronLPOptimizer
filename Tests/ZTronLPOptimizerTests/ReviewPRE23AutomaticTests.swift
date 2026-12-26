// Review of group PRE-23 (rule M3, integer rows), 2026-12-22: `Automatic()`, which takes
// no presolve rules, so M3 is always in its search's root presolve. Confirmations pass,
// findings fail on purpose. Nothing here is repaired.

import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

private func pre23Model(_ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c.map { -$0 }, sense: .maximize,
        xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: (0..<c.count).map { Int32($0) })
}

private func pre23Context(threads: Int) -> SolveContext {
    var context = SolveContext()
    context.threads = threads
    context.timeLimit = 20
    return context
}

@Suite(.serialized) struct ReviewPRE23AutomaticConfirmationTests {
    /// Point 1 through `Automatic()` (2 threads: the portfolio of branch and bound and
    /// CP-SAT): on 60 small models whose sides are at a multiple of g or off it by a
    /// fraction of g (no side within a tolerance of a multiple, where CP-SAT's own snap
    /// is a finding of AUT-01), the answer is the exact one (`IntegerEnumeration.optimum`).
    @Test func automaticAnswersExactlyOnRowsOfMultiples() async throws {
        var rng = SeededGenerator(seed: 0xA070_0023)
        var wrong: [String] = []
        for _ in 0..<60 {
            let g = [1.0, 2, 3, 0.5, 0.25, 100][rng.integer(in: 0...5)]
            let n = rng.integer(in: 2...3)
            let xu = (0..<n).map { _ in Double(rng.integer(in: 1...4)) }
            let row = (0..<n).map { _ in g * Double(rng.integer(in: 1...3)) }
            let reach = zip(row, xu).reduce(0) { $0 + $1.0 * $1.1 }
            let k = ((reach / g) * rng.uniform()).rounded()
            let side = k * g + g * [0, 0.3, 0.5, -0.3][rng.integer(in: 0...3)]
            let equation = rng.chance(0.5)
            let c = (0..<n).map { _ in Double(rng.integer(in: 1...3)) }
            let lp = pre23Model([row], rl: [equation ? side : -.infinity], ru: [side], c: c, xl: [Double](repeating: 0, count: n), xu: xu)
            let truth = IntegerEnumeration.optimum(of: lp)?.objective
            let run = try await Automatic().solve(lp, context: pre23Context(threads: 2))
            let ok = truth == nil ? run.status == .infeasible : (run.status == .optimal && abs((run.objectiveValue ?? .nan) - truth!) <= 1e-6)
            if !ok { wrong.append("\(row) \(equation ? "=" : "<=") \(side), xu \(xu): \(run.status) \(String(describing: run.objectiveValue)), exact \(String(describing: truth))") }
        }
        print("REVIEW-PRE23 automatic: 60 models, wrong \(wrong.count) \(wrong.prefix(3))")
        #expect(wrong.isEmpty)
    }
}

@Suite(.serialized) struct ReviewPRE23AutomaticFindingTests {
    /// Finding A through `Automatic()` (medium): max x subject to `x + y = 10⁸ − 5e-7`, x, y
    /// integer in [0, 2·10⁸]. Before the group the default search answered optimal 10⁸;
    /// with M3 in the default rules it answers `.infeasible`, at one thread and at two.
    /// Expected: optimal 10⁸, the answer of the search without M3.
    @Test func automaticAnswersALargeEquationAsBeforeTheGroup() async throws {
        let lp = pre23Model([[1, 1]], rl: [100_000_000 - 5e-7], ru: [100_000_000 - 5e-7], c: [1, 0], xl: [0, 0], xu: [2e8, 2e8])
        for threads in [1, 2] {
            let run = try await Automatic().solve(lp, context: pre23Context(threads: threads))
            print("REVIEW-PRE23 F-A automatic \(threads) threads: \(run.status) \(String(describing: run.objectiveValue))")
            #expect(run.status == .optimal && run.objectiveValue == 1e8, "\(threads) threads: \(run.status)")
        }
    }
}
