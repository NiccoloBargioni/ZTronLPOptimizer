// Findings of group MPR-04 (doubleton equations: duals, basis, the round trip), kept as bare
// failing tests. Nothing here is repaired.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct DoubletonFindingTests {
    /// MPR-04.4, found by `DoubletonRoundTripTests.doubletonRoundTrips`: planted instance 29 has
    /// an optimum (its planted pair; the simplex without presolve ends optimal), and presolve
    /// in mode `.full` records a column that improves forever (column 0), under the default
    /// rules and under the default rules with the doubleton rule. Both expectations fail: the
    /// record is not the doubleton rule's. `Simplex.solve` refuses the record by its ray
    /// check and solves again without presolve.
    @Test func aModelWithAnOptimumGetsNoColumnThatImprovesForever() {
        let lp = PresolveMILPTests.plantedDoubletons(29).planted.lp.relaxed()
        let rules = Presolve.Options.Rules.all
        let without = Presolve.run(lp, mode: .full, options: .init(rules: rules.subtracting(.doubletonEquations)))
        let with = Presolve.run(lp, mode: .full, options: .init(rules: rules.union(.doubletonEquations)))
        #expect(without.unboundedColumn == nil, "without the rule: column \(String(describing: without.unboundedColumn))")
        #expect(
            with.unboundedColumn == nil,
            "with the rule: column \(String(describing: with.unboundedColumn)), direction \(with.unboundedDirection); \(with.statistics)")
    }
}
