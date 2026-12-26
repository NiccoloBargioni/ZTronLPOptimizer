// What the repair of group DEF-01's step reviews met and did not repair: one test per finding,
// named by what should hold, that failed when it was written (specification v0.2 §13.1, defense
// D1).

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct CertifiedPostsolveRepairFindingTests {
    /// Medium; passes since the measure takes back the dual of a basic row
    /// (`MeasuredAnswer.takeBack`, 3; 2026-12-23). The false alarm of step 2's finding 2, by rule
    /// P7: the row 1e-6·(x₀ + x₁ + x₂) <= 5e-6 is 1e-6 times the covering row, and merged into it.
    /// The merged row's dual, a reduced cost within the tolerance, leans on the removed row's
    /// end and comes back over 1e-6 on a row that is loose. The answer is healthy; it was solved
    /// a second time.
    @Test(arguments: bothMethods) func aDuplicateRowsDualFromWithinToleranceIsNoViolation(_ method: Simplex.Method) async throws {
        let r = 1e-6
        let lp = denseLP(
            c: [-1e-11, 3, 2], rows: [[1, 1, 1], [r, r, r], [0, 1, -1], [0, 2, 1]], rl: [1, -inf, -5, -inf],
            ru: [inf, 5 * r, inf, 7])
        let answer = try await Simplex(method).solve(lp)
        #expect(
            answer.status == .optimal && answer.postsolveViolation == nil && answer.postsolveRepairs == 0,
            "\(String(describing: answer.postsolveViolation)), second solves \(answer.postsolveRepairs)")
    }

    /// High (a wrong answer behind an option). `UnboundedPresolveRecordTests.pair` falls for ever by
    /// 7.2e-7 for each unit. With presolve its record proves that; without, both engines end
    /// `.optimal` with 0: the reduced cost that shows the fall is less than 1e-7 in the scaled
    /// problem, and on the problem as given the measure allows it 3.9e-6, 1e-7 times the terms it is
    /// made of. So ended the primal simplex on `supportcase35`. HiGHS 1.16.1, whose dual tolerance
    /// is 1e-7 whatever the terms, answers "unbounded" by each of its methods. The measure is the
    /// package's (`optimalityViolation`), and a choice; not repaired.
    @Test(arguments: bothMethods) func withoutPresolveAFallNoEngineSeesIsNoOptimum(_ method: Simplex.Method) async throws {
        let lp = UnboundedPresolveRecordTests.pair
        #expect(lp.rayCheck([1, 1, 0], tolerance: 0) == nil)
        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(answer.status != .optimal, "\(String(describing: answer.objectiveValue)), \(answer.warnings)")
    }
}
