// The step that asks an answer for what forcing rows gave up as rounding, by itself (specification v0.2 §13.17
// item 101; `Simplex.withWhatForcingRowsGaveUp`). What a whole solve does is in GivenUpSlackTests.swift.
// Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct GivenUpSlackStepTests {
    /// The engine's answer of the presolved problem, postsolved: what a solve asks about its forcing rows.
    static func postsolved(_ lp: CompiledLP, by pre: Presolve) async throws -> SimplexAnalysis {
        var engine = Simplex().engine(
            on: Scaler.scale(pre.reduced, mode: .none), given: pre.reduced, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        return Simplex.postsolved(run, presolve: pre, original: lp, seconds: 0, warnings: [])
    }

    /// A second solve takes no answer away: where the time is over before it starts, the answer comes back as it was,
    /// bit for bit, with its status and a warning. With time left the same call ends at the optimum. And an answer
    /// that is not the postsolve's any more, here one with other duals, is not asked.
    @Test func aSecondSolveThatIsStoppedTakesNothingAway() async throws {
        let lp = GivenUpSlackTests.rows(0.1, 1000, 100.00000000000004, 5e14)
        let pre = Presolve.run(lp)
        let first = try await Self.postsolved(lp, by: pre)
        #expect(first.status == .optimal && first.objectiveValue == -11, "\(String(describing: first.objectiveValue))")
        func asked(_ deadline: Deadline, expanded: SimplexAnalysis) async throws -> SimplexAnalysis {
            try await Simplex().withWhatForcingRowsGaveUp(
                first, expanded: expanded, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil),
                started: Deadline.now, deadline: deadline)
        }
        let stopped = try await asked(.after(seconds: 0), expanded: first)
        #expect(stopped.status == .optimal && stopped.objectiveValue == first.objectiveValue && stopped.bound == first.bound)
        #expect(stopped.primal == first.primal && stopped.dual == first.dual && stopped.reducedCosts == first.reducedCosts)
        #expect(stopped.basis == first.basis && stopped.forcedRowRepairs == 1)
        #expect(stopped.warnings.contains { $0.contains("timeLimit") && $0.contains("no better") }, "\(stopped.warnings)")
        let whole = try await asked(.none, expanded: first)
        #expect(whole.status == .optimal && (whole.objectiveValue ?? .nan) <= -29.5, "\(String(describing: whole.objectiveValue))")
        var other = first.base
        other.dual = [0, 0, 0, 0]
        let replaced = SimplexAnalysis(
            base: other, method: first.method, basis: first.basis, iterations: 0, phase1Iterations: 0,
            refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
        let untouched = try await asked(.none, expanded: replaced)
        #expect(untouched.objectiveValue == -11 && untouched.forcedRowRepairs == 0 && untouched.warnings.isEmpty)
    }
}
