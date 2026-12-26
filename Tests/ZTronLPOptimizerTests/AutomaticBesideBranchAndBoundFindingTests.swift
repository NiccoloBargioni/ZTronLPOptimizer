import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPOptimizer
import ZTronLPTestSupport

// A finding of the session (2026-12-24) on the repair of the two findings of specification v0.2
// §13.17 item 62 (a). The repair gives the two members of the integer portfolio one model: a side
// that is nearly a whole activity is read as the whole activity that the rule for an incumbent
// admits (`CPSAT.withWholeSides`), and `Automatic()` has one answer where it had two. On rows
// with coefficients above 1 that reading is narrower than what branch and bound alone takes
// (its node LPs hold a row in the row's own scale, and the search keeps a point that the final
// check passes), and there the default now says "infeasible", or gives a worse optimum, where
// branch and bound alone and HiGHS 1.16 find the point. The repair says so as a decision taken
// alone; the session reads it as a healthy case lost (the owner's rule: a defense must not refuse
// one) and keeps it here as a failing test.

private func context(threads: Int, timeLimit: Double = 20) -> SolveContext {
    var context = SolveContext()
    context.threads = threads
    context.timeLimit = timeLimit
    return context
}

/// max cost·x over integer columns in [0, 5] with one row between two sides.
private func model(_ row: [Double], _ lower: Double, _ upper: Double, cost: [Double]) -> CompiledLP {
    let n = cost.count
    let entries = row.indices.map { (row: 0, col: $0, value: row[$0]) }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: n, entries), c: cost.map { -$0 }, sense: .maximize,
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 5, count: n), rl: [lower], ru: [upper],
        integerColumns: (0..<n).map { Int32($0) })
}

@Suite(.serialized) struct AutomaticBesideBranchAndBoundFindingTests {
    /// High, in the default. Three models with a side 5e-7 or 1e-6 short of a whole activity of a
    /// row with coefficients 37.3 or 1000. HiGHS 1.16.1 answers 10 on each, with its presolve and
    /// without (`handoff/run-2026-12-23/rep-aut-band/`), and so does branch and bound alone with
    /// either engine. `Automatic()` answers "infeasible" on the two equations and 8 on the
    /// inequality, at every thread count. (Before the repair the race of the two members decided.)
    @Test func whereBranchAndBoundAloneFindsThePointAutomaticFindsItToo() async throws {
        let models: [(name: String, lp: CompiledLP)] = [
            ("37.3x + 37.3y = 186.5 - 1e-6", model([37.3, 37.3], 186.5 - 1e-6, 186.5 - 1e-6, cost: [1, 2])),
            ("37.3x + 37.3y <= 186.5 - 1e-6", model([37.3, 37.3], -.infinity, 186.5 - 1e-6, cost: [1, 2])),
            ("1000x + 1000y = 5000 - 5e-7", model([1000, 1000], 5000 - 5e-7, 5000 - 5e-7, cost: [1, 2])),
        ]
        for (name, lp) in models {
            // What the test stands on: branch and bound alone finds the point.
            for method in [Simplex.Method.primal, .dual] {
                let alone = try await BranchAndBound(engine: Simplex(method)).solve(lp, context: context(threads: 1))
                #expect(
                    alone.status == .optimal && alone.objectiveValue == 10,
                    "\(name): branch and bound alone, \(method): \(alone.status), \(String(describing: alone.objectiveValue))")
            }
            // The finding.
            for (threads, runs) in [(1, 3), (2, 20), (8, 20)] {
                var seen: Set<String> = []
                for _ in 0..<runs {
                    let analysis = try await Automatic().solve(lp, context: context(threads: threads))
                    seen.insert("\(analysis.status) \(analysis.objectiveValue.map { "\($0 + 0)" } ?? "-")")
                }
                #expect(seen == ["optimal 10.0"], "\(name), Automatic() at \(threads) threads: \(seen.sorted())")
            }
        }
    }
}
