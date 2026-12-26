import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

// What `.optimal` from `InteriorPoint(crossover: .none)` says about the point (finding A3-05).
//
// The iterations stop on a residual of the presolved, scaled problem, relative to its largest
// right-hand side. That number says little about the rows of the model as read: on beaconfd it
// was 3.9e-12 at a point that missed a row by 2.6e-5.

@Suite struct InteriorFeasibilityTests {
    /// Every row and bound of the model as read holds to `Tolerances.primalFeasibility`, plus
    /// the rounding of the row's own evaluation (`unexplainedViolation`, checked by hand in
    /// `UnexplainedViolationTests`). A numerical failure is an honest answer and passes here;
    /// that every instance is solved is `NetlibInteriorPointTests`' question.
    @Test(arguments: ReferenceValues.netlib)
    func anOptimalInteriorPointSatisfiesTheModel(_ instance: ReferenceInstance) async throws {
        let lp = try NetlibFixtures.load(instance.name)
        let strategy = InteriorPoint(crossover: .none)
        let analysis = try await strategy.solve(lp)
        switch analysis.status {
        case .optimal:
            let x = try #require(analysis.primal)
            let violation = lp.maxViolation(at: x)
            #expect(
                strategy.unexplainedViolation(at: x, of: lp) == 0,
                "\(instance.name): bounds missed by \(violation.bounds), rows by \(violation.rows); reported primal residual \(analysis.primalResidual)")
        case .numericalFailure:
            break
        default:
            Issue.record("\(instance.name): \(analysis.status)")
        }
    }
}
