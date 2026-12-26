// The measurement of ZTronLPSimplexTests/PresolveRayCheckMeasurementTests.swift for the
// interior point (the repairs of 2026-12-13, specification v0.2 §4.1 as revised): on the
// planted family of PRE-11 presolve's record is refused on the same three problems, which
// are solved a second time without presolve. Written by the session after the repairs were
// applied; the test passes and pins the number. Since rule P8 is among the default rules
// (PRE-16.6, 2026-12-14) seed 29 is a fourth, as for the simplex: there a merge makes a
// column without bounds, rule P6 takes it, and the cost left behind is a rounding of the
// data (`ReviewPRE163FindingTests`, red; §13.17 items 28 and 37).

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PresolveRayCheckInteriorPointMeasurementTests {
    @Test func onThePlantedFamilyThreeProblemsAreSolvedASecondTime() async throws {
        var again: [UInt64] = []
        for seed in UInt64(0)..<100 {
            var base = ConstructedOptions()
            base.degenerate = seed % 5 == 1
            base.freeColumns = seed % 5 == 2
            base.rangeRows = seed % 5 == 3
            base.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: base)
            let planted = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton])
            let answer = try await InteriorPoint().solve(planted.lp)
            if answer.warnings.contains(Simplex.refusedPresolveRay) { again.append(seed) }
        }
        // Read again on 2026-12-24 (finding C of the closing review of PRE-15, repaired): this was
        // [2, 29, 37, 66], the seeds named above. Presolve records no column any more for a cost
        // that is no more than what was rounded in its numbers, and none is solved twice.
        #expect(again == [], "\(again)")
    }
}
