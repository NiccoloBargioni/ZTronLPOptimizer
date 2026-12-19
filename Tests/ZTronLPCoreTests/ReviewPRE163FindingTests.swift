import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

/// Review of PRE-16.3. Planted seed 29 (the duplicate family of PRE-15.2, a maximization with a
/// known optimum 5.1713...) under the default rules with P8: column 11 is merged into column 9
/// with λ = −0.822 (both in [0, ∞)), the merged column is free, rule P6 then takes column 9 as a
/// free column singleton of row 7, and column 0 is recorded as improving forever. The ray that
/// `unboundedColumnRay()` gives (1 on column 0, 1.1455 on column 9) is refused by
/// `rayCheck` on the problem as given (excess 0.0: its objective slope is not improving), and
/// the problem has an optimum. Measured in `pkg`. What should hold: a column recorded as
/// improving forever carries a ray of the problem as given.
@Suite struct ReviewPRE163FindingTests {
    static func base(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    @Test func aRecordedImprovingColumnAfterAMergeCarriesARay() {
        let planted = InstanceGenerator.planted(
            Self.base(29), columns: 6, seed: 29, kinds: [.duplicateProportional, .duplicateDominated])
        let lp = planted.lp
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.all.union([.duplicateColumns])))
        if let ray = pre.unboundedColumnRay() {
            #expect(lp.rayCheck(ray) == nil, "column \(String(describing: pre.unboundedColumn)) recorded as improving forever on a problem with optimum \(planted.objective); ray refused: \(String(describing: lp.rayCheck(ray)))")
        }
    }
}
