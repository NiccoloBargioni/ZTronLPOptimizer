// What the simplex engine makes of the forcing rows that rule P3 takes and of those it leaves alone:
// the repair of finding 1 of the closing review of group PRE-08 (specification v0.2 §7.2 P3;
// `PresolveWorkspace.forcingSide(row:)`). The rule itself is tested in ForcingRowSlackTests.swift of
// ZTronLPCoreTests. Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

@Suite struct ForcingRowSlackSolveTests {
    /// Healthy, and lost by the first form of the repair (2026-12-24), which left a forcing row alone
    /// where its slack moved a row beside it by more than that row's tolerance. In these nine planted
    /// problems, coefficients over four to eight decades, one or two rows were left alone so, for a slack
    /// of 0.26 to 0.98 of a unit in the last place of the row's own terms, of which a row beside them
    /// makes 130 to 4e6 times its tolerance, and the engine lost the optimum of every one of
    /// them. The planted optimum has the columns of these rows at their bounds, bit for bit, so the
    /// fixing takes nothing from it.
    @Test(arguments: [
        (146, 12), (170, 17), (921, 27), (1370, 20), (1420, 23), (2021, 23), (2122, 19), (2296, 19), (2796, 24),
    ])
    func aPlantedProblemWithARoundedForcingRowKeepsItsOptimum(_ k: Int, _ steps: Int) async throws {
        let planted = ReviewDEF01Group.healthy(k)
        #expect(Presolve.run(planted.lp).stepCount == steps)
        let answer = try await Simplex().solve(planted.lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        let apart = abs((answer.objectiveValue ?? .nan) - planted.objective) / Swift.max(1, abs(planted.objective))
        #expect(apart <= 1e-6, "\(apart)")
    }

    /// Healthy. Over all 1,995 problems of that family the rule takes 4,331 rows, 3,970 of them planted as
    /// forcing: one row more than before the repair (in problem 371; its bound is missed by one unit in
    /// the last place of terms of 1e12, which the plain tolerance of the first test refused). In the planted
    /// optimum every column of the planted ones is at its bound.
    ///
    /// Read again on 2026-12-25 (§13.17 item 106), 4,331 rows until then: rule P8 leaves a near multiple
    /// of a column, and near costs with it, to the engine by default, and in problem 2999 a third row
    /// is taken as forcing where a merge of two columns is no longer made (two rows before). It is not
    /// one of the planted ones. Behind the reading of before, `.acceptedInsideRange`, the count is the
    /// old one, which the last line holds.
    @Test func everyForcingRowOfThePlantedFamilyIsTakenAndCostsNothing() {
        var taken = 0, planted = 0, moved = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let instance = ReviewDEF01Group.healthy(k)
            for case .forcingRow(let row, _, let columns) in Presolve.run(instance.lp).steps {
                taken += 1
                guard instance.plantedRows.contains(where: { $0.index == row && $0.kind == .forcing }) else { continue }
                planted += 1
                if columns.contains(where: { instance.primal[$0.column] != $0.value }) { moved += 1 }
            }
        }
        #expect((taken, planted, moved) == (4332, 3970, 0), "taken \(taken), planted \(planted), moved \(moved)")
        var takenInsideRange = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 {
            let pre = Presolve.run(ReviewDEF01Group.healthy(k).lp, options: Presolve.Options(nearDuplicateColumns: .acceptedInsideRange))
            for case .forcingRow in pre.steps { takenInsideRange += 1 }
        }
        #expect(takenInsideRange == 4331, "\(takenInsideRange)")
    }

    /// Defect (red before the repair). The slack of `5e-8·x + y ≤ 101000 + 9e-8` lets x go from 2e10 to
    /// 2e10 + 1, and `min −x + y + z` with z fixed at 2e10 is 99999 there; the answer was 100000.
    @Test func whatTheObjectiveMakesOfAStatedSlackIsNotLost() async throws {
        let lp = denseLP(
            c: [-1, 1, 1], rows: [[5e-8, 1, 0]], rl: [-inf], ru: [101000 + 9e-8], xl: [2e10, 1e5, 2e10],
            xu: [2e10 + 1, 1e5 + 5e-4, 2e10])
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status == .optimal && (answer.objectiveValue ?? .nan) <= 99999.0001, "\(answer)")
    }

    /// Defect (red before the repair). `x + y ≤ 1000 + 9e-11` with x ≥ 1000 and a chain of rows
    /// w_1 ≤ m·y, w_2 ≤ m·w_1, … behind it that makes 1e12 of y in one to twelve links; `max w_last` is 90.04
    /// and was answered with 0. An engine may take the tolerance of a row besides, up to the bound of 100
    /// (HiGHS 1.16.1: 90.04 with presolve, 100 without, for the chain of 1000 and 1e9).
    @Test(arguments: [(1, 1e12), (2, 1e6), (3, 1e4), (4, 1e3), (6, 1e2), (12, 10)])
    func whatAChainMakesOfAStatedSlackIsNotLost(_ length: Int, _ multiplier: Double) async throws {
        let n = 2 + length
        var rows = [[1.0, 1] + [Double](repeating: 0, count: length)]
        for link in 0..<length {
            var row = [Double](repeating: 0, count: n)
            (row[1 + link], row[2 + link]) = (multiplier, -1)
            rows.append(row)
        }
        var (c, xl, xu) = ([Double](repeating: 0, count: n), [Double](repeating: 0, count: n), [Double](repeating: 100, count: n))
        (xl[0], xu[0], xu[1], c[n - 1]) = (1000, 2000, 1, 1)
        let lp = denseLP(
            c: c, rows: rows, rl: [-inf] + [Double](repeating: 0, count: length),
            ru: [1000 + 9e-11] + [Double](repeating: inf, count: length), xl: xl, xu: xu, sense: .maximize)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        let objective = answer.objectiveValue ?? .nan
        #expect(objective >= 90 && objective <= 100.0001, "\(objective)")
    }
}
