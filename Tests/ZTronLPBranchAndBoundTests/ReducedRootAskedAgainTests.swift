// The twin of `SearchRepair5Tests.aReducedRootWithinTheLastPlacesIsAskedOfTheModelAsGiven`, written with
// the repair of 2026-12-24 that hands a side on with its rounding (specification §13.17 item 89). That
// test's model no longer comes to the second run: what the presolve leaves of its row 0 is moved outward
// by 7.0e-9, the reduced problem then has a point, and its root is the answer.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite("An infeasible reduced root is asked of the model as given, with sides that carry their rounding")
struct ReducedRootAskedAgainTests {
    /// The same rows with the numbers of `PresolveGrowthRepairFindingSearchTests`, other in the last
    /// places: the rounding of row 0 is 3.8e-9 here, and with every side moved outward by its own the
    /// reduced problem still has no point (an exact simplex over fractions; HiGHS 1.16.1).
    static let asked = denseMIP(
        c: [-3.018, 3.62, 1.758, 4.192, -4.522],
        rows: [
            [0.0087851, 0.197, -39906, 0, 0], [83.902, 0, 0, 0, 0],
            [0.065751, 83.47899999999998, -521.02, 0.066696, -0.024889],
            [1.6166, -880.29, 4216.599999999999, 0, -0.11022000000000001], [0, 0, 39643, 0, 0],
            [0, 0, 0.0071549, -187.83, 2.6548], [0.011867, -3689.2, 0.0003795, -0.6725300000000001, -764.3],
        ],
        rl: [
            -77744538.6397201, 3752120.550028789, -999119.745524688, 8179608.868271468, 77232694.7793, 310.10555814999,
            -651391.2381125323,
        ],
        ru: [
            -77744538.6397201, Double.infinity, -999119.745524688, 8179608.868271468, 77232694.7793, Double.infinity,
            -651391.2381125323,
        ],
        xu: [94001.28, 153.75707, 1948.2051000000001, 0.5479988, 150.33033], integer: [])

    /// The last places of row 0 are all of the reduced root's "infeasible": the search says so and runs
    /// as with `.boundsOnly`.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aReducedRootWithinTheLastPlacesIsStillAskedOfTheModelAsGiven(_ method: Simplex.Method) async throws {
        let byDefault = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(Self.asked)
        try #require(byDefault.status == .optimal, "\(byDefault.status)")
        let answer = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true).solve(Self.asked)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.objectiveValue == byDefault.objectiveValue && answer.primal == byDefault.primal)
        #expect(answer.warnings == [BranchAndBound<Simplex>.unprovenReducedRootWarning] + byDefault.warnings, "\(answer.warnings)")
        #expect(answer.lpIterations > byDefault.lpIterations, "the reduced root's iterations count")
    }

    /// The model of the older test: one run, and the optimum of the reduced problem as it is handed on,
    /// −170347.3193954 (the same exact simplex, and HiGHS on that problem).
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSideWithItsRoundingNeedsNoSecondRun(_ method: Simplex.Method) async throws {
        let answer = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true).solve(
            SearchRepair5Tests.cancelledSide(factor: 100))
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(!answer.warnings.contains(BranchAndBound<Simplex>.unprovenReducedRootWarning), "\(answer.warnings)")
        #expect(abs((answer.objectiveValue ?? .nan) + 170_347.3193954) <= 1e-6 * 170_347.3193954, "\(answer.objectiveValue ?? .nan)")
    }
}
