// Closing review of group PRE-16 (2026-12-14): rule P8 on the netlib fixtures. How often it
// fires, what the presolve costs with it and without it, how many passes' worth of columns
// and rows are left, and whether the dual simplex with its default options reaches the
// objective it reaches without presolve. A measurement: prints, and asks only that the two
// objectives agree. Target: ZTronLPSimplexTests. Debug build: compare the two times of a
// line with one another.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE16GroupNetlibMeasurementTests {
    @Test func theRuleOnTheNetlibFixtures() async throws {
        let clock = ContinuousClock()
        var firedOn = 0
        var withTotal = Duration.zero
        var withoutTotal = Duration.zero
        let without = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateColumns))
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            var pre = Presolve.run(lp)
            let withTime = clock.measure { pre = Presolve.run(lp) }
            var other = Presolve.run(lp, options: without)
            let withoutTime = clock.measure { other = Presolve.run(lp, options: without) }
            withTotal += withTime
            withoutTotal += withoutTime
            let fired = pre.statistics.fired(.duplicateColumns)
            if fired > 0 { firedOn += 1 }
            let on = try await Simplex(.dual).solve(lp)
            let off = try await Simplex(.dual, presolve: false).solve(lp)
            var same = on.status == off.status
            if same, let a = on.objectiveValue, let b = off.objectiveValue { same = abs(a - b) <= 1e-6 * (1 + abs(b)) }
            let again = on.warnings.filter { $0.contains("without presolve") }.count
            print(
                "MEASURE netlib \(name) (\(lp.m) x \(lp.n)): P8 fired \(fired); presolve \(withTime) with, \(withoutTime) without; "
                    + "reduced \(pre.reduced.m) x \(pre.reduced.n) with, \(other.reduced.m) x \(other.reduced.n) without; "
                    + "dual simplex \(on.status) \(String(describing: on.objectiveValue)), without presolve \(off.status) "
                    + "\(String(describing: off.objectiveValue)); solved again \(again); warnings \(on.warnings.count)")
            #expect(same, "\(name): \(on.status) \(String(describing: on.objectiveValue)) against \(off.status) \(String(describing: off.objectiveValue))")
        }
        print("MEASURE netlib: P8 fired on \(firedOn) of \(NetlibFixtures.names.count); presolve in all \(withTotal) with the rule, \(withoutTotal) without")
    }
}
