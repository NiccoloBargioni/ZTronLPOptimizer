import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

/// Repair of group DEF-01, finding I, in the interior point: its crossover ends by the table of
/// specification v0.2 §4.2 as the simplex does (`UnboundedAfterRefusedRayTests` has the story).
@Suite struct UnboundedAfterRefusedRayInteriorPointTests {
    /// The loop of `UnboundedAfterRefusedRayTests`: min -19.5·x1 + q·(x2 + x3 + x4) with
    /// x1 = x2 = x3 = x4 = 1 + `entry`·x5, x >= 0 and q = 6.5 - 2^-26. It falls for ever along
    /// (`entry`, `entry`, `entry`, `entry`, 1) (`the_loop_is_unbounded` in
    /// `verification/lean/ThinRays.lean`).
    static func loop(entry: Double) -> CompiledLP {
        let q = 6.5 - 0x1p-26
        let entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 3, -1), (1, 1, 1), (1, 4, -entry), (2, 1, -1), (2, 2, 1), (3, 2, -1), (3, 3, 1),
        ]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 4, cols: 5, entries), c: [-19.5, q, q, q, 0], xl: [0, 0, 0, 0, 0],
            xu: [Double](repeating: .infinity, count: 5), rl: [0, 1, 0, 0], ru: [0, 1, 0, 0])
    }

    /// The defect: the crossover's second run claimed "unbounded", the claim was withdrawn for the
    /// size of the ray's fall, and the first run's answer, which misses by 3.6 and by 7.2 tolerances,
    /// was returned as optimal.
    @Test(arguments: [8.0, 16]) func anUnboundedLoopIsNotAnsweredOptimal(_ entry: Double) async throws {
        for presolve in [true, false] {
            let answer = try await InteriorPoint(presolve: presolve).solve(Self.loop(entry: entry))
            #expect(answer.status == .unbounded, "presolve \(presolve): \(answer.status), \(String(describing: answer.objectiveValue))")
            #expect(
                answer.crossover?.primalRay == [entry, entry, entry, entry, 1],
                "presolve \(presolve): \(String(describing: answer.crossover?.primalRay))")
        }
    }

    /// Healthy, and as before: without crossover the iterations do not decide it and say so.
    @Test(arguments: [8.0, 16]) func withoutCrossoverTheLoopIsNotDecided(_ entry: Double) async throws {
        let answer = try await InteriorPoint(crossover: .none).solve(Self.loop(entry: entry))
        guard case .numericalFailure = answer.status else {
            Issue.record("\(answer.status), \(String(describing: answer.objectiveValue))")
            return
        }
    }
}
