// Review of PRE-19, finding 2 (medium). `theFamilyIsPlanted` (PRE-19.1) asks that every instance
// lists a plant of every kind; specification v0.2 §10 says of planted structure "the rule must
// find it". On four of the 60 debug instances a listed kind's rule does not fire at all under
// the default presolve: seed 2 (dominatedColumns), 41 (duplicateRows), 52 (slackColumns,
// duplicateRows), 53 (duplicateRows). Not looked into: another rule may take the plant first.
// Red on purpose; no repair.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PlantedFamilyFiringFindingTests {
    @Test(arguments: [UInt64(2), 41, 52, 53])
    func everyPlantedKindsRuleFiresOnTheInstance(_ seed: UInt64) {
        let planted = PresolveRoundTripTests.everyPlantInstance(seed)
        #expect(PresolveRoundTripTests.listsEveryKind(planted))
        let pre = Presolve.run(planted.lp)
        let rules: [(String, Presolve.Options.Rules)] = [
            ("redundantRows", .redundantRows), ("forcingRows", .forcingRows), ("dominatedColumns", .dominatedColumns),
            ("slackColumns", .slackColumns), ("freeColumnSingletons", .freeColumnSingletons),
            ("duplicateRows", .duplicateRows), ("duplicateColumns", .duplicateColumns),
        ]
        for (name, rule) in rules {
            #expect(pre.statistics.fired(rule) > 0, "seed \(seed): \(name) did not fire")
        }
    }
}
