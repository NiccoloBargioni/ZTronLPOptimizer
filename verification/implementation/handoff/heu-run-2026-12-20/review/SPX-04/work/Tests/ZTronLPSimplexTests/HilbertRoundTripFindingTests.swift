// Review of PRE-19, finding 1 (high: a test that cannot fail on the presolve's account).
// `PresolveRoundTripTests.hilbertRoundTrips` (PRE-19.6) compares the solve with presolve and the
// solve without it on the 16 Hilbert models of orders 3 to 6. The presolve removes nothing on
// any of them (its own printed line: "presolve removed something on 0 of 16"), so both solves
// run the same model through the same path and the difference is 0.0 by construction: no
// break of any postsolve can turn the test red. Red on purpose; no repair.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct HilbertRoundTripFindingTests {
    /// The models of PRE-19.6 give the presolve something to remove on at least one of them.
    @Test func thePresolveRemovesSomethingOnAHilbertModelOfTheRow() {
        var removed = 0
        for order in 3...6 {
            for form in HilbertForm.allCases {
                let lp = InstanceGenerator.hilbert(order: order, form: form).lp
                if PresolveRoundTripTests.presolveRemovesSomething(lp) { removed += 1 }
            }
        }
        #expect(removed > 0, "the presolve removes nothing on any of the 16 Hilbert models of PRE-19.6")
    }
}
