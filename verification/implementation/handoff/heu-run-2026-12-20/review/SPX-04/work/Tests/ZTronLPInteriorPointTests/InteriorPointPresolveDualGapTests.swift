// Review of group PRE-20, gap 1: none of the four tests reads the duals of the interior point's
// answer. A postsolve that gives a removed duplicate row a dual of 0 and leaves the merged dual
// on the kept row (rule P7 broken in the reviewer's copy) left all four green. This test asks
// the duals returned with presolve to prove the objective on the model as given: the checked
// bound of `answer.dual` (`CompiledLP.dualBound`) within 1e-7·max(1, |objective|) of it.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

@Suite struct InteriorPointPresolveDualGapTests {
    @Test func theDualsWithPresolveProveTheObjectiveOnTheModelAsGiven() async throws {
        let family = InteriorPointPresolveRoundTripTests.plantedFamily(
            count: InteriorPointPresolveRoundTripTests.familyCount).members
        var checked = 0
        var largestGap = 0.0
        for member in family {
            let lp = member.planted.lp
            let answer = try await InteriorPoint().solve(lp)
            guard answer.status == .optimal, let objective = answer.objectiveValue, let dual = answer.dual else {
                Issue.record("seed \(member.seed): \(answer.status) without an objective or duals")
                continue
            }
            if InteriorPointPresolveRoundTripTests.isSecondSolve(answer) { continue }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            guard let checkedBound = lp.dualBound(y: dual.map { flip * $0 }) else {
                Issue.record("seed \(member.seed): the duals give no checked bound")
                continue
            }
            let bound = lp.reportedObjective(checkedBound.bound)
            let scale = Swift.max(1, abs(objective))
            let gap = abs(bound - objective) / scale
            #expect(gap <= 1e-7, "seed \(member.seed): objective \(objective), bound of the duals \(bound), dropped \(checkedBound.droppedMultipliers)")
            largestGap = Swift.max(largestGap, gap)
            checked += 1
        }
        #expect(checked > 0)
        print("PRE-20 review gap 1: \(checked) answers with presolve, largest relative gap between objective and the duals' bound \(largestGap)")
    }
}
