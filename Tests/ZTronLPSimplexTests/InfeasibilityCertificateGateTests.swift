import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// The engine reports "infeasible" only with a dual ray that `CompiledLP.farkasCheck`
// certifies (findings A2-02, B2-02). `faults.rejectedCertificates` makes the check fail on
// demand, so the paths behind it can be seen on a problem that is infeasible beyond doubt.

@Suite struct InfeasibilityCertificateGateTests {
    /// x + y ≥ 1 with x, y ≤ 0.25: infeasible, proved by the row itself (1 − 0.5 > 0).
    static func unrepairableRow() -> CompiledLP {
        denseLP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [0.25, 0.25])
    }

    static func run(
        _ lp: CompiledLP, _ method: Simplex.Method, rejecting rejected: Int = 0, iterationLimit: Int? = nil
    ) async throws -> SimplexOutcome {
        var engine = Simplex(method, presolve: false, scaling: .none).makeEngine(for: lp, context: SolveContext())
        engine.faults.rejectedCertificates = rejected
        var gate = WorkGate(deadline: .none)
        return try await engine.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: iterationLimit, gate: &gate)
    }

    /// The control: a proven infeasibility is reported as before.
    @Test(arguments: bothMethods)
    func aProvenInfeasibilityKeepsItsRay(_ method: Simplex.Method) async throws {
        let lp = Self.unrepairableRow()
        let outcome = try await Self.run(lp, method)
        #expect(outcome.status == .infeasible)
        #expect(lp.farkasCheck(try #require(outcome.dualRay)).certifies)
        #expect(outcome.warnings.isEmpty, "\(outcome.warnings)")
    }

    @Test(arguments: bothMethods)
    func anUnprovenInfeasibilityIsNotReported(_ method: Simplex.Method) async throws {
        // One rejection: the other method is asked, and proves it.
        let lp = Self.unrepairableRow()
        let second = try await Self.run(lp, method, rejecting: 1)
        #expect(second.status == .infeasible)
        #expect(lp.farkasCheck(try #require(second.dualRay)).certifies)
        #expect(second.warnings.count == 1 && second.warnings[0].contains("all-logical basis"), "\(second.warnings)")
        // Two rejections: nobody could prove it, so it is not claimed.
        let outcome = try await Self.run(lp, method, rejecting: 2)
        #expect(outcome.status == .numericalFailure(Simplex.uncertifiedInfeasibility))
        #expect(outcome.dualRay == nil)
        #expect(outcome.warnings.last == Simplex.uncertifiedInfeasibility && outcome.warnings.count == 2)
    }

    /// x = 0 is feasible, so no ray can certify: whatever the run does, it cannot end "infeasible".
    @Test(arguments: bothMethods)
    func aFeasibleProblemNeverLeavesTheEngineAsInfeasible(_ method: Simplex.Method) async throws {
        let outcome = try await Self.run(kleeMintyChvatalLP(14).lp, method, iterationLimit: 2_000)
        #expect(outcome.status != .infeasible)
        #expect(outcome.dualRay == nil)
    }
}
