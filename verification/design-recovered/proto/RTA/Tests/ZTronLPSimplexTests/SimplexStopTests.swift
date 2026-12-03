// Rule L1 before the first pivot: presolve and scaling are stages of a simplex solve, and a
// stop that is pending when presolve returns ends the solve there, before the scaled copy,
// the engine and its first factorization exist. Nothing is timed: what is checked is what the
// solve built after it had been told to stop.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct SimplexStopTests {
    static let methods: [Simplex.Method] = [.primal, .dual]

    /// What a solve that stopped before it had an engine returns.
    private func expectNothingWasBuilt(_ analysis: SimplexAnalysis, _ lp: CompiledLP, _ reason: StopReason, _ label: String) {
        #expect(analysis.status == .noSolution(stoppedBy: reason), "\(label): \(analysis.status)")
        #expect(analysis.iterations == 0 && analysis.phase1Iterations == 0, "\(label)")
        // No iterate: there was no engine to hold one.
        #expect(analysis.primal == nil && analysis.objectiveValue == nil && analysis.dual == nil, "\(label): an engine was built after the stop")
        #expect(analysis.primalRay == nil && analysis.dualRay == nil, "\(label)")
        // The basis is the all-logical one of the problem as given, usable as a warm start.
        #expect(analysis.basis == Basis.allLogical(for: lp), "\(label)")
    }

    @Test(arguments: methods)
    func aSolveWhoseLimitHasPassedBuildsNoEngine(_ method: Simplex.Method) async throws {
        var expired = SolveContext()
        expired.timeLimit = 0
        // A problem presolve reduces, one it leaves alone, and one solved without presolve.
        for (name, presolve) in [("degen2", true), ("share2b", true), ("afiro", false)] {
            let lp = try NetlibFixtures.load(name)
            let analysis = try await Simplex(method, presolve: presolve).solve(lp, context: expired)
            expectNothingWasBuilt(analysis, lp, .timeLimit, "\(method) \(name)")
        }
    }

    @Test(arguments: methods)
    func aCancelledTaskBuildsNoEngine(_ method: Simplex.Method) async throws {
        let lp = try NetlibFixtures.load("degen2")
        let task = Task { () -> SimplexAnalysis in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await Simplex(method).solve(lp)
        }
        expectNothingWasBuilt(try await task.value, lp, .cancelled, "\(method)")
    }

    /// A warm start does not change that: the basis handed in is not echoed back, because no
    /// engine checked that it fits.
    @Test func aWarmStartIsNotEchoedByAStoppedSolve() async throws {
        let lp = try NetlibFixtures.load("share2b")
        let solved = try await Simplex(.dual).solve(lp)
        #expect(solved.status == .optimal)
        var context = SolveContext()
        context.warmStart = .basis(solved.basis)
        context.timeLimit = 0
        let stopped = try await Simplex(.dual).solve(lp, context: context)
        expectNothingWasBuilt(stopped, lp, .timeLimit, "warm start")
    }

    /// Control: what presolve concludes on its own is still the answer, limit or no limit —
    /// the stop is only asked about when there is work left.
    @Test(arguments: methods)
    func whatPresolveDecidesIsStillReturned(_ method: Simplex.Method) async throws {
        // min x + y with 2x ≥ 4 and y fixed at 3: a singleton row and a fixed column.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 2)]), c: [1, 1], xl: [0, 3], xu: [.infinity, 3],
            rl: [4], ru: [.infinity])
        var expired = SolveContext()
        expired.timeLimit = 0
        for context in [SolveContext(), expired] {
            let analysis = try await Simplex(method).solve(lp, context: context)
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == 5 && analysis.primal == [2, 3])
        }
    }

    /// Control: a solve that is not stopped is the solve it was, and the strategy value is
    /// reusable after a stop (rule L2).
    @Test(arguments: methods)
    func withoutAStopNothingChanges(_ method: Simplex.Method) async throws {
        let lp = try NetlibFixtures.load("degen2")
        let strategy = Simplex(method)
        var expired = SolveContext()
        expired.timeLimit = 0
        _ = try await strategy.solve(lp, context: expired)
        var generous = SolveContext()
        generous.timeLimit = 3_600
        let reference = try #require(ReferenceValues.netlib(named: "degen2")).optimalObjective
        let plain = try await strategy.solve(lp)
        let limited = try await strategy.solve(lp, context: generous)
        for analysis in [plain, limited] {
            #expect(analysis.status == .optimal)
            #expect(ReferenceValues.relativeError(try #require(analysis.objectiveValue), reference: reference) <= 1e-9)
        }
        // The same pivots with and without a limit that does not bind.
        #expect(plain.iterations == limited.iterations && plain.basis == limited.basis)
    }
}
