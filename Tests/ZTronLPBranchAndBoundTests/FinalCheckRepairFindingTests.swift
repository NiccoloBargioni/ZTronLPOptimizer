import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// Found while findings 1 to 3 of the review of row DEF-04.9 were repaired, and not repaired:
// bare failing tests.

private let inf = Double.infinity

@Suite struct FinalCheckRepairFindingTests {
    /// Medium. The objective an answer reports is a plain sum. Where costs of 1e10 and more
    /// cancel, that sum is further from the objective of its own point than the independent
    /// checker of §13.4 accepts (1e-6 · max(1, |v|)): the checker rejects the answer for its
    /// objective, though its point is exact. The final check lets it through, because the
    /// rounding of a plain sum explains it. Reporting `FinalCheck.objective(of:at:)`, the
    /// compensated sum, would be right to the last place.
    @Test(arguments: [1e10, 1e12])
    func theReportedObjectiveIsOneTheCheckerAccepts(_ M: Double) async throws {
        // min 0.1·x + M·a + 0.3·y − M·b with a = b = 1, x + y ≥ 2.3, y ≥ 0.7·a: 0.37.
        for integers: [Int32] in [[1, 3], []] {
            let lp = NodePropagationTests.problem(
                c: [0.1, M, 0.3, -M], xl: [0, 0, 0, 0], xu: [10, 1, 10, 1], integers: integers,
                rows: [
                    ([(1, 1.0), (3, -1.0)], 0, 0), ([(1, 1.0)], 1, inf), ([(0, 1.0), (2, 1.0)], 2.3, inf),
                    ([(2, 1.0), (1, -0.7)], 0, inf),
                ])
            let answer = try await BranchAndBound().solve(lp)
            #expect(answer.status == .optimal, "the premise: \(answer.status)")
            let x = try #require(answer.primal), reported = try #require(answer.objectiveValue)
            let own = FinalCheck.objective(of: lp, at: x)
            #expect(abs(own - 0.37) < 1e-9, "the premise: \(own)")
            #expect(abs(own - reported) <= 1e-6 * max(1, abs(reported)), "reported \(reported), the point's \(own)")
        }
    }

    /// Medium. With `presolve: .reduce` a pure LP has an older guard in front of the final check,
    /// the rule for incumbents alone on the expanded point, and it still refuses healthy
    /// answers: "the optimum of the presolved problem is not a point of the problem as given".
    /// Of 2,000 random LPs it refuses 16, and the checker of §13.4 accepts 14 of those points.
    /// This is the model of finding 1: its point misses a side of 46,230 by 7.7e-5.
    @Test func aPureLPSearchedReducedIsNotRefusedByTheOlderGuard() async throws {
        let lp = NodePropagationTests.problem(
            c: [0.592, 1.133, 3.364], xl: [0, 0, 0], xu: [0.7534564, 0.8102742, 1891.6919], integers: [],
            rows: [
                ([(0, 77629.0), (1, -0.445), (2, -44.766)], -46229.88853020591, inf),
                ([(0, -0.18286), (1, 2.783), (2, -68909.0)], -inf, -83752882.26110461),
            ])
        let answer = try await BranchAndBound(presolve: .reduce).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
    }

    /// High, in the default search, and older than the final check: the tree has the same
    /// absolute tolerance at a guard of its own. A node point whose integer columns are whole
    /// becomes the incumbent by `IncumbentRule.admits` alone (`TreeSearch.expand`), and one that
    /// is refused again after the node's whole solve ends the search as a numerical failure
    /// (`SearchFailure.unresolvedPoint`). Here that is the root's point, the optimum. In model 50
    /// it misses a side of 33,448 by 2.5e-7, where the rule allows 1.8e-7 and the checker of
    /// §13.4 0.033; in model 782 a side of 7,708,348 by 6.7e-5 (1.7e-5 and 7.7). Of 1,000 random
    /// mixed models over many decades these two end so at the root, 136 (dual engine) and 489
    /// (primal) at a node; HiGHS solves all four, and its values are the references here. The
    /// repair is the tree's: before it gives up, it can take the point the final check accepts.
    @Test(arguments: [(50, -530.161128075), (782, -3888.53746684)])
    func aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch(_ model: Int, _ optimum: Double) async throws {
        let lp = model == 50 ? Self.model50 : Self.model782
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
            let root = try #require(answer.root.primal)
            #expect(lp.integerColumns.allSatisfy { root[Int($0)] == root[Int($0)].rounded() }, "the premise: \(root)")
            #expect(FinalCheck.isAcceptedByTheChecker(root, on: lp), "the premise: \(root)")
            #expect(abs(lp.objective(at: root) - optimum) <= 1e-4 * abs(optimum), "the premise: \(root)")

            #expect(answer.status == .optimal, "\(model), \(engine.method): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? inf) - optimum) <= 1e-4 * abs(optimum), "\(model), \(engine.method)")
        }
    }

    private static var model50: CompiledLP {
        NodePropagationTests.problem(
            c: [-4.579, 0.457, 4.648, 0.313, -0.323, -0.762, -0.848], xl: [0, 0, 0, 0, 0, 0, 0],
            xu: [2, 3, 0.010370176, 0.0670178, 2, 0.11714526000000001, 1949.4972], integers: [0, 1, 4],
            rows: [
                ([(0, 7995.4), (3, -0.027792), (6, -582.24)], -inf, -352958.52965563664),
                ([(0, 0.062981), (1, -645.87), (2, -0.0067474), (3, -550.9699999999999), (4, -300.17), (5, 27386.0)],
                 -inf, -572.2167138013649),
                ([(0, 55525.0), (1, 5.9935), (3, 70047.0), (4, 0.04458), (6, -363.14000000000004)], -inf, -142157.9636456768),
                ([(1, 0.18018), (2, -0.03772), (3, -60842.0), (4, -4.9333), (5, -8.1411), (6, 9165.0)],
                 5681216.164209872, 5681216.164209872),
                ([(0, -2291.2), (1, -31264.0), (2, 0.000374), (3, 20591.0), (5, -5268.000000000001), (6, 0.001145)],
                 -inf, -33447.915216001915),
                ([(1, 45.503), (2, 83836.0), (3, 3.2687), (4, 50151.0), (5, 34715.0)], -inf, 50699.00605260051),
                ([(0, 0.0070434), (1, -0.39812000000000003), (4, 0.40815)], 0.01707339999999996, 0.01707339999999996),
                ([(3, -187.57), (5, 0.12897)], -1.6323859665265004, -1.6323859665265004),
            ])
    }

    private static var model782: CompiledLP {
        NodePropagationTests.problem(
            c: [-2.758, 3.495, 0.548, -2.709, 1.055, -3.177, -2.278], xl: [0, 0, 0, 0, 0, 0, 0],
            xu: [4, 0.014321023, 0.016005113, 1, 1.1957477, 1150.9687, 101.17989999999999], integers: [0, 3],
            rows: [
                ([(0, 8821.9), (1, 0.05372), (3, 806.41), (5, 7.2034), (6, -0.88752)], -inf, 9007.49909492841),
                ([(1, -0.023645), (4, 0.065394)], -inf, 0.12952312914279543),
                ([(4, -7.2637)], -inf, -3.1013536708288294),
                ([(0, -0.059303999999999996), (2, -0.68626), (6, -0.0012485)], -0.12991476486309325, -0.12991476486309325),
                ([(2, -0.0017876), (3, 14.000000000000002), (5, 0.085527)], 112.43889064918801, 112.43889064918801),
                ([(1, -798.0), (3, 0.076206), (6, 0.018157000000000003)], -inf, -3.2293499150000002),
                ([(1, 0.0042328), (2, 891.25), (4, 2510.0), (5, 4.0326), (6, 76109.0)], 7708348.396744024, 7708348.396744024),
                ([(4, -0.0085688), (5, -8.6155)], -inf, -9055.795673324592),
            ])
    }
}
