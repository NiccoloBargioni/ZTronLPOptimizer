// Review of group PRE-20, confirmation: the round trip of step 4 also holds without crossover,
// where no simplex runs after the expansion and nothing can repair the expanded point. On the
// family, `InteriorPoint(crossover: .none)` with and without presolve: both optimal, objectives
// within 1e-7·max(1, |objective without presolve|), the point with presolve within 1e-6 of the
// model as given, and its duals' checked bound within 1e-7 relative of its objective. Measured
// by the reviewer on 300 in a debug build: differences at most 8.9e-9, violations at most
// 7.3e-8, gap of the duals at most 9.6e-9, 12 second solves (the margins are 11x, 14x, 10x:
// far closer than with crossover-lite, whose numbers are near 1e-14).

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

@Suite struct InteriorPointNoCrossoverRoundTripTests {
    @Test func presolveKeepsTheAnswerWithoutCrossover() async throws {
        let family = InteriorPointPresolveRoundTripTests.plantedFamily(
            count: InteriorPointPresolveRoundTripTests.familyCount).members
        var worstDifference = 0.0, worstViolation = 0.0, worstGap = 0.0, compared = 0
        for member in family {
            let lp = member.planted.lp
            let on = try await InteriorPoint(crossover: .none).solve(lp)
            let off = try await InteriorPoint(crossover: .none, presolve: false).solve(lp)
            #expect(on.status == .optimal, "seed \(member.seed): with presolve \(on.status)")
            #expect(off.status == .optimal, "seed \(member.seed): without presolve \(off.status)")
            guard let a = on.objectiveValue, let b = off.objectiveValue, let x = on.primal, let y = on.dual else {
                Issue.record("seed \(member.seed): an answer without an objective, a point or duals")
                continue
            }
            let difference = abs(a - b) / Swift.max(1, abs(b))
            let v = lp.maxViolation(at: x)
            let violation = Swift.max(v.bounds, v.rows)
            let flip: Double = lp.sense == .maximize ? -1 : 1
            guard let checked = lp.dualBound(y: y.map { flip * $0 }) else {
                Issue.record("seed \(member.seed): the duals give no checked bound")
                continue
            }
            let gap = abs(lp.reportedObjective(checked.bound) - a) / Swift.max(1, abs(a))
            #expect(difference <= 1e-7, "seed \(member.seed): \(a) with presolve, \(b) without")
            #expect(violation <= 1e-6, "seed \(member.seed): violation \(violation)")
            #expect(gap <= 1e-7, "seed \(member.seed): objective \(a), bound of the duals \(lp.reportedObjective(checked.bound))")
            worstDifference = Swift.max(worstDifference, difference)
            worstViolation = Swift.max(worstViolation, violation)
            worstGap = Swift.max(worstGap, gap)
            compared += 1
        }
        #expect(compared == family.count)
        print("PRE-20 review confirmation, crossover none: \(compared) instances, largest difference \(worstDifference), largest violation \(worstViolation), largest gap of the duals \(worstGap)")
    }
}
