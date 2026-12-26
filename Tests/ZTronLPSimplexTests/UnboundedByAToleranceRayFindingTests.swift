// "Unbounded" of the default solve by a ray that holds within a tolerance only, at a point that the checker of
// specification v0.2 §13.4 accepts: a measurement of 2026-12-25 beside the second cycle of the repair of
// `anUnboundedAnswerHasAPointThatTheCheckerAccepts`, whose step looks at answers with a refused point only
// (`Simplex.unboundedWithinTheCheck`). Bare failing tests, red on purpose.

import Testing
@testable import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedByAToleranceRayFindingTests {
    static let inf = Double.infinity

    /// Critical by the letter (a wrong answer of the default solve, without a word), and on 24 of the 33 the call of
    /// HiGHS 1.16.1 with its defaults too. Of the first 1,500 models of nearly parallel rows the default calls 92
    /// unbounded, at points within 0.91 of the limit. In exact arithmetic 59 of them are, over the points that the
    /// checker accepts. These 33 are not, as given or over those points: each has an optimum there, and 28 have
    /// one as given. The direction crosses a row or a bound by 4e-10 of its size at the most, which the check of a
    /// ray lets pass (`CompiledLP.rayCheck`), and no ray in whole numbers is near it. Of the 59 a ray in whole numbers
    /// is near that of 42.
    ///
    /// On 1416 the optimum as given is 7.6, with no entry above 7.2. HiGHS does not call it unbounded.
    @Test(arguments: [
        40, 147, 233, 242, 272, 318, 357, 494, 504, 559, 624, 685, 687, 695, 739, 861, 889, 895, 896, 914,
        918, 981, 1089, 1101, 1169, 1254, 1263, 1277, 1291, 1298, 1302, 1305, 1416
    ])
    func aModelWithAnOptimumIsNotCalledUnbounded(_ seed: Int) async throws {
        let lp = try #require(Self.model(seed))
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status != .unbounded)
    }

    /// The models by their seed in the family (`ReviewPRE14GroupFamilies.lp` of the search's target). Above each is
    /// its optimum in exact arithmetic as given and over the points that the checker accepts, with the largest
    /// entry of the point in parentheses, and the call of HiGHS.
    static func model(_ seed: Int) -> CompiledLP? {
        switch seed {
        // As given no point; accepted optimum -82401 (8.2e+04); HiGHS Infeasible.
        case 40:
            return denseLP(
                c: [1, 1, 0],
                rows: [
                    [0.500000000025, 3, 1],
                    [-0.25, -1.5, -0.5],
                    [500, 3000, 1000],
                    [-3.5, -20.99999999811, -7],
                ],
                rl: [0.99999985, -0.499999955, -inf, -7.0000007], ru: [inf, -0.499999955, 999.99991, -7],
                xl: [-inf, -1, -inf], xu: [inf, 1, inf])
        // As given optimum -2.48002e+12 (5e+12); accepted optimum -4.9598e+12 (9.9e+12); HiGHS Unbounded.
        case 147:
            return denseLP(
                c: [0.5, -1, 1],
                rows: [
                    [0.001, -0.002, 1.0000000000000002],
                    [1000, -2000, 1000000],
                    [-1, 2, -999.99999991],
                ],
                rl: [0, -1, -3e-07], ru: [1e-10, inf, inf], xl: [-inf, -10000, -inf], xu: [inf, 10000, inf])
        // As given optimum -1.38888e+09 (1.4e+09); accepted optimum -1.4e+09 (1.4e+09); HiGHS Unbounded.
        case 233:
            return denseLP(
                c: [0, -1],
                rows: [
                    [3, -2.0000000001],
                    [0.8999999999189999, -0.6],
                    [0.8999999999999999, -0.6],
                    [-1.5, 1],
                    [1, -1],
                ],
                rl: [999.999999, 300.0000003, 300, -inf, -inf], ru: [inf, inf, 300.075, -499.9999995, 3],
                xl: [0, 0], xu: [inf, inf])
        // As given no point; accepted optimum -201798 (2e+05); HiGHS Infeasible.
        case 242:
            return denseLP(
                c: [1, 1, 1], rows: [[3, 1, 1000], [9, 3, 3000], [-3, -1.00000000005, -1000]],
                rl: [-4.9999997, -inf, 5.00000005], ru: [-2.9999997, -14.999999850000002, 5.00000005],
                xl: [0, -inf, 0], xu: [inf, inf, inf])
        // As given optimum -2.4975e+09 (2.5e+09); accepted optimum -2.5075e+09 (2.5e+09); HiGHS Unbounded.
        case 272:
            return denseLP(
                c: [-1, 0.5], rows: [[-2, 1000], [-0.0020000000001, 1]],
                rl: [0.99999985, 0.00099999995], ru: [1.24999985, inf], xl: [-inf, -inf], xu: [inf, inf])
        // As given optimum -1000 (1e+03); accepted optimum -2.16173e+13 (2.2e+14); HiGHS Unbounded.
        case 318:
            return denseLP(
                c: [0, -1, 0.5], rows: [[0.30000000000000004, 3, 0.3000000000000001], [0.2, 2, 0.2]],
                rl: [3000, -inf], ru: [3000, 2000], xl: [-inf, 0, 0], xu: [inf, inf, 10])
        // As given optimum -270041 (2.6e+05); accepted optimum -2.26994e+06 (2.3e+06); HiGHS Primal infeasible or unbounded.
        case 357:
            return denseLP(
                c: [0.5, -1, 1],
                rows: [
                    [300, 0.21, 0.03],
                    [3000.0000001500002, 2.0999999999999996, 0.30000000000000004],
                    [-1000.00000005, -0.7, -0.1],
                ],
                rl: [-1.499999955, -16.5, 4.9999989], ru: [-1.4249999549999999, -10.5, 4.999999],
                xl: [0, -10000, -inf], xu: [inf, 10000, inf])
        // As given optimum -2e+10 (2e+10); accepted optimum -2.00002e+10 (2e+10); HiGHS Infeasible.
        case 494:
            return denseLP(
                c: [0, 0, -1],
                rows: [
                    [-0.7, -1000, -0.5],
                    [0.21000000001049998, 300, 0.15],
                    [0.7, 999.99999991, 0.5],
                ],
                rl: [-0.5, -2.6999999999999997e-08, 0], ru: [inf, -2.6999999999999997e-08, inf],
                xl: [-inf, -1, 0], xu: [inf, 1, inf])
        // As given optimum -3.38986e+09 (3.4e+09); accepted optimum -1.38498e+11 (1.4e+11); HiGHS Unbounded.
        case 504:
            return denseLP(
                c: [1, 1, 0], rows: [[-2, 0.99999999991, 1000], [-0.6, 0.3, 300], [1, -0.5, -500], [1, -1, 0]],
                rl: [-inf, -1.50000009, -inf, -inf], ru: [-5.00000005, inf, 2.5005, 3],
                xl: [-inf, 0, -inf], xu: [inf, 10, inf])
        // As given optimum -1.41863e+10 (2.7e+10); accepted optimum -1.89165e+14 (3.6e+14); HiGHS Unbounded.
        case 559:
            return denseLP(
                c: [0.5, 0.5], rows: [[-2, 0.1], [-2, 0.1], [-0.6, 0.03]],
                rl: [-inf, 999.99999995, 300], ru: [999.99999995, inf, 300.00000002999997],
                xl: [-inf, -inf], xu: [inf, inf])
        // As given optimum -1.04762e+10 (1.4e+10); accepted optimum -1.04762e+10 (1.4e+10); HiGHS Unbounded.
        case 624:
            return denseLP(
                c: [-1, 0.5], rows: [[3, 0.700000000035], [6, 1.4]],
                rl: [1.000001, -inf], ru: [inf, 3], xl: [0, -inf], xu: [inf, inf])
        // As given optimum -5.56667e+09 (5.6e+09); accepted optimum -5.5667e+09 (5.6e+09); HiGHS Unbounded.
        case 685:
            return denseLP(
                c: [-1, -1], rows: [[2000, -3.99999999964], [300, -0.6], [2000, -4], [1, -1]],
                rl: [-inf, 0.15, -inf, -inf], ru: [3, 0.75, 2.0000001, 3], xl: [0, -inf], xu: [inf, inf])
        // As given no point; accepted optimum -10049.5 (4e+07); HiGHS Infeasible.
        case 687:
            return denseLP(
                c: [0.5, 1, 0], rows: [[-7000, -7, -3.5], [1.00000000005, 0.001, 0.0005], [1, 0.001, 0.0005]],
                rl: [35, -0.00499999985, -0.00499999991], ru: [inf, -0.00499999985, -0.00499999991],
                xl: [-inf, -1, 0], xu: [inf, 1, inf])
        // As given optimum -2.77777e+09 (5.6e+09); accepted optimum -2.77787e+09 (5.6e+09); HiGHS Unbounded.
        case 695:
            return denseLP(
                c: [0, -1], rows: [[0.5, 1], [0.5, 1], [-0.5, -0.99999999991], [0.15, 0.3], [1, -1]],
                rl: [-5.00000009, -5.00000005, 3, -1.5000003, -inf], ru: [-3.0000000900000003, inf, 5, -1.4250003, 3],
                xl: [-inf, -inf], xu: [inf, inf])
        // As given optimum 1.62146e+10 (1.6e+10); accepted optimum -1.06479e+12 (1.1e+12); HiGHS Infeasible.
        case 739:
            return denseLP(
                c: [1, -1, 0.5], rows: [[0.03, 300, 0.15], [0.0001, 1, 0.000499999999955], [0.1, 1000, 0.5]],
                rl: [-1.500000045, -0.004999999, -5], ru: [-1.500000045, -0.0029999989999999997, -4.75],
                xl: [-inf, -inf, -inf], xu: [inf, inf, inf])
        // As given optimum -7200 (3.6e+04); accepted optimum -87200 (4.4e+05); HiGHS Unbounded.
        case 861:
            return denseLP(
                c: [0, 0, -1], rows: [[0.7, 0.1, 0.5], [-0.7, -0.1, -0.500000000025]],
                rl: [0.99999991, -1.00000009], ru: [2.99999991, -1.00000009],
                xl: [0, -inf, -inf], xu: [inf, inf, inf])
        // As given optimum -1.40737e+14 (4.2e+14); accepted optimum -1.40738e+14 (4.2e+14); HiGHS Unbounded.
        case 889:
            return denseLP(
                c: [1, -1, 1], rows: [[3, -2, 0.1], [-3.000000000000001, 2, -0.1], [-1.5, 1, -0.05]],
                rl: [1e-06, -0.24999991, -inf], ru: [2.000001, 9e-08, -5e-07], xl: [0, 0, -1], xu: [inf, inf, 1])
        // As given optimum -6.7554e+08 (5.4e+08); accepted optimum -1.7564e+10 (1.4e+10); HiGHS Unbounded.
        case 895:
            return denseLP(
                c: [1, 1], rows: [[2, -0.5], [-2, 0.5], [-0.6, 0.15000000000000002], [-4.000000000000001, 1]],
                rl: [1.5e-07, -0.001, -inf, -inf], ru: [1.5e-07, inf, -2.6999999999999997e-08, -1.8e-07],
                xl: [-inf, -inf], xu: [inf, inf])
        // As given optimum -2.14287e+09 (7.1e+09); accepted optimum -2.14287e+09 (7.1e+09); HiGHS Unbounded.
        case 896:
            return denseLP(
                c: [1, 1], rows: [[0.7, 1], [1.4, 2], [1.40000000007, 2], [-4.8999999999999995, -7], [1, -1]],
                rl: [-5e-08, 0, -2e-06, -inf, -inf], ru: [inf, 0.5, 0.499998, 6.3e-07, 3],
                xl: [-inf, 0], xu: [inf, inf])
        // As given no point; accepted optimum -5.44391e+10 (5.4e+10); HiGHS Infeasible.
        case 914:
            return denseLP(
                c: [-1, -1, 0.5], rows: [[-0.6, -0.6, 300], [-2, -2, 1000]],
                rl: [-9e-08, 0], ru: [-9e-08, 0], xl: [0, 0, 0], xu: [10, inf, inf])
        // As given optimum -2.70918e+13 (5.4e+13); accepted optimum -2.7362e+13 (5.5e+13); HiGHS Unbounded.
        case 918:
            return denseLP(
                c: [-1, 0.5, 0.5],
                rows: [
                    [9, 3000, 0.30000000000000004],
                    [-21, -7000, -0.7000000000000001],
                    [0.8999999999189999, 300, 0.03],
                    [1, -1, 0],
                ],
                rl: [-15, -inf, -inf, -inf], ru: [inf, 34.99999965, -1.4996999999999998, 3],
                xl: [-10000, 0, -inf], xu: [10000, inf, inf])
        // As given optimum -2.4995e+17 (2.5e+17); accepted optimum -2.49951e+17 (2.5e+17); HiGHS Unbounded.
        case 981:
            return denseLP(
                c: [-1, 0, 0.5], rows: [[0.1, 1000, -2.0000000000000004], [-0.1, -1000, 2], [0.03, 300, -0.6]],
                rl: [-5.00000005, 3.000001, -1.499999985], ru: [inf, 5.000001, inf],
                xl: [0, -inf, -inf], xu: [inf, inf, inf])
        // As given optimum -900 (1.8e+04); accepted optimum -1.00109e+07 (2e+08); HiGHS Unbounded.
        case 1089:
            return denseLP(
                c: [-1, 0.5, 0], rows: [[-0.002, 0.001, 0.0001], [-4.0000000002, 2, 0.2]],
                rl: [-inf, 1.99999982], ru: [0.001, inf], xl: [-inf, 0, 0], xu: [inf, 10, inf])
        // As given optimum -6.21187e+14 (6.2e+14); accepted optimum -6.23674e+14 (6.2e+14); HiGHS Unbounded.
        case 1101:
            return denseLP(
                c: [0, -1], rows: [[1000, -2], [-1000, 2], [1.0000000000000002, -0.002], [1, -1]],
                rl: [0.99999991, -1.249, 0.0010000000899999999, -inf], ru: [2.99999991, -0.999, 0.0012500000899999999, 3],
                xl: [-inf, 0], xu: [inf, inf])
        // As given optimum -4.8e+13 (9.6e+13); accepted optimum -9.60624e+13 (1.9e+14); HiGHS Unbounded.
        case 1169:
            return denseLP(
                c: [0.5, 0.5], rows: [[1000, 0.5], [1, 0.0005]],
                rl: [-inf, -1e-06], ru: [-3e-07, -1e-06], xl: [0, -inf], xu: [inf, inf])
        // As given optimum -8.88315e+06 (8.9e+06); accepted optimum -8.89744e+06 (8.9e+06); HiGHS Unbounded.
        case 1254:
            return denseLP(
                c: [0, -1, 0.5],
                rows: [
                    [3000.0000001500002, 1000, 1000000],
                    [9, 3, 2999.99999973],
                    [3, 1, 1000],
                    [0.8999999999999999, 0.3, 299.999999973],
                ],
                rl: [8.999999999999999e-05, -inf, -inf, -inf], ru: [8.999999999999999e-05, 9e-07, 0.001, 4.5e-08],
                xl: [-inf, 0, 0], xu: [inf, inf, inf])
        // As given optimum -6.91753e+09 (6.9e+09); accepted optimum -6.91822e+13 (6.9e+13); HiGHS Unbounded.
        case 1263:
            return denseLP(
                c: [-1, 0, 1], rows: [[-2000, 1000000, 500], [-0.6, 300, 0.15], [-0.002, 1, 0.0005], [1, -1, 0]],
                rl: [-inf, -inf, 0.99999999995, -inf], ru: [1000000.00015, 300.000000045, inf, 3],
                xl: [-1, 0, -inf], xu: [1, inf, inf])
        // As given no point; accepted optimum -9.60264e+10 (3.2e+13); HiGHS Infeasible.
        case 1277:
            return denseLP(
                c: [0, 1, -1],
                rows: [
                    [2.99999999973, 1000, 1000],
                    [3000, 1000000, 1000000.00005],
                    [-3, -1000, -1000],
                    [0.003, 1, 1.0000000000000002],
                ],
                rl: [-inf, 1000000, -inf, -inf], ru: [1000, 1000000, -1000.00000005, 0.999999999],
                xl: [0, -inf, 0], xu: [inf, inf, 10])
        // As given optimum -3.60288e+15 (1.8e+16); accepted optimum -3.60649e+15 (1.8e+16); HiGHS Unbounded.
        case 1291:
            return denseLP(
                c: [0.5, 1, 0], rows: [[0.7000000000000001, 1, 3], [-0.35, -0.5, -1.5]],
                rl: [1000, -500.000000005], ru: [1002, -499.999999955], xl: [0, -inf, -1], xu: [inf, inf, 1])
        // As given optimum -9.57015e+16 (7.9e+16); accepted optimum -9.57781e+16 (7.9e+16); HiGHS Unbounded.
        case 1298:
            return denseLP(
                c: [0.5, -1, 1], rows: [[0.5, 0.7, 0.7], [0.15, 0.21, 0.21], [1, -1, 0]],
                rl: [1000, 300.15, -inf], ru: [inf, 300.75, 3], xl: [-inf, -inf, -1], xu: [inf, inf, 1])
        // As given optimum -107086 (1.1e+05); accepted optimum -2.14922e+08 (2.2e+08); HiGHS Unbounded.
        case 1302:
            return denseLP(
                c: [-1, 1, 1],
                rows: [
                    [2.0999999999999996, 0.30000000000000004, 9],
                    [0.0007, 9.9999999991e-05, 0.003],
                    [0.0007, 0.0001, 0.003],
                ],
                rl: [3000, 1.000000001, 0.9999990000000001], ru: [3000.75, 1.000000001, 1.000249],
                xl: [0, -inf, 0], xu: [10, inf, inf])
        // As given optimum -8.82706e+16 (8.8e+16); accepted optimum -8.82709e+16 (8.8e+16); HiGHS Unbounded.
        case 1305:
            return denseLP(
                c: [0, -1], rows: [[-4.8999999999999995, -3.5], [-4.8999999999999995, -3.5], [1.4, 1]],
                rl: [-inf, 21.0000021, -10.0000006], ru: [34.99999895, 35.0000021, inf],
                xl: [-inf, -inf], xu: [inf, inf])
        // As given optimum 7.6 (7.2); accepted optimum -31744.7 (3.2e+04); HiGHS Unknown.
        case 1416:
            return denseLP(
                c: [0, 1, 1],
                rows: [
                    [1000, 0.1, 0.7],
                    [1000, 0.1, 0.7],
                    [2999.99999973, 0.30000000000000004, 2.0999999999999996],
                ],
                rl: [0.99999995, -inf, 2.99999985], ru: [0.99999995, 1.5, inf], xl: [0, 0, -inf], xu: [inf, inf, inf])
        default: return nil
        }
    }
}
