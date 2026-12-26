import Testing
import ZTronLPCore
@testable import ZTronLPBranchAndBound

/// A defect met while the findings of group DEF-01's reviews were repaired, outside that repair.
/// Bare failing test: no repair.
@Suite struct ThinFallSearchFindingTests {
    /// Grade: high. min -19.5·x1 + q·(x2 + x3 + x4) with x1 = x2 = x3 = x4 = 1 + `entry`·x5, x >= 0
    /// and whole, q = 6.5 - 2^-26: the objective falls by 3·2^-26 for each unit of x1, for ever, so
    /// the model has no optimum and no bound (the relaxation of `supportcase35` in small;
    /// `the_loop_is_unbounded` in `verification/lean/ThinRays.lean`). The default search takes the
    /// scaled root relaxation for solved within its tolerances and gives the model a bound: it ends
    /// `.optimal` for `entry` 1 (bound -4.5e-5), and `.feasible` with the bounds -3.6e-4 and -7.2e-4
    /// for 8 and 16. The point asked about is whole, meets every row exactly and is below them all.
    @Test(arguments: [1.0, 8, 16]) func aModelThatFallsForEverIsNotGivenABound(_ entry: Double) async throws {
        let q = 6.5 - 0x1p-26
        let lp = denseMIP(
            c: [-19.5, q, q, q, 0],
            rows: [[1, 0, 0, -1, 0], [0, 1, 0, 0, -entry], [0, -1, 1, 0, 0], [0, 0, -1, 1, 0]], rl: [0, 1, 0, 0],
            ru: [0, 1, 0, 0], integer: [0, 1, 2, 3, 4])
        let far = 1 + entry * 0x1p16
        let point = [far, far, far, far, 0x1p16]
        #expect(lp.a.multiply(point) == [0, 1, 0, 0])
        let value = lp.objective(at: point)
        #expect(value == -3 * 0x1p-26 * far)
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status != .optimal, "entry \(entry): \(answer.status), \(String(describing: answer.objectiveValue))")
        #expect(
            (answer.bound ?? -.infinity) <= value,
            "entry \(entry): \(answer.status), bound \(String(describing: answer.bound)), a point has \(value)")
    }

    /// Grade: high. The same with a fall of 7 dual tolerances, 7.2e-7 for each unit: min -19.5·x1 +
    /// q·x2 + x3 with x1 = x2, 1e8·x2 + x3 >= 0, x >= 0 and whole, q = 19.5 - 3·2^-22. HiGHS 1.16.1
    /// answers "unbounded". The relaxation ends within the tolerances at 0 (the reduced cost of x2 is
    /// that fall beside terms of 39), and the search, which does not read presolve's record by
    /// default, ends `.feasible(stoppedBy: .searchExhausted)` with the bound -7.2e-4, 1000 times the
    /// fall.
    @Test func aModelWhoseFallNoEngineSeesIsNotGivenABound() async throws {
        let lp = denseMIP(
            c: [-19.5, 19.5 - 3 * 0x1p-22, 1], rows: [[1, -1, 0], [0, 1e8, 1]], rl: [0, 0], ru: [0, .infinity],
            integer: [0, 1, 2])
        let far = [0x1p20, 0x1p20, 0]
        #expect(lp.a.multiply(far)[0] == 0 && lp.objective(at: far) == -0.75)
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status != .optimal, "\(answer.status), \(String(describing: answer.objectiveValue))")
        #expect((answer.bound ?? -.infinity) <= -0.75, "\(answer.status), bound \(String(describing: answer.bound))")
    }
}
