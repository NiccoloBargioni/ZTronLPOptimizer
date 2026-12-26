// What the repair of the slack that forcing rows give up leaves at the level of `Presolve.run` (specification v0.2
// §13.17 item 112; added by the session at the audit of the kit). A bare failing test, red on purpose. Target:
// ZTronLPCoreTests.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct GivenUpSlackAloneFindingTests {
    /// MEDIUM by the session's grade (the solves that call the presolve are repaired: they read the package's flag
    /// `forcedFloor` and solve the problem as given again; by the letter of the scale a wrong `.solved` of a public
    /// function is high). `Presolve.run` is public, and `.solved` says that `expandPrimal([])` is an optimal
    /// solution. On the models of `GivenUpSlackModel` that the presolve solves alone its point is short of the
    /// optimum of the doubles as stored by more than 1e-6 of it, with rule P3 and after the second run without it,
    /// and a caller outside the package cannot read the flag that says so.
    @Test func thePresolveAloneDoesNotCallAPointOptimalThatIsShortOfTheOptimum() {
        var alone = 0, short: [Int] = []
        for k in 0..<1024 {
            let model = GivenUpSlackModel(k)
            let pre = Presolve.run(model.lp)
            guard pre.outcome == .solved else { continue }
            alone += 1
            if model.loss(at: pre.expandPrimal([])) > 1e-6 { short.append(k) }
        }
        #expect(short.isEmpty, "\(short.count) of \(alone) answers of the presolve alone are short of the optimum")
    }
}
