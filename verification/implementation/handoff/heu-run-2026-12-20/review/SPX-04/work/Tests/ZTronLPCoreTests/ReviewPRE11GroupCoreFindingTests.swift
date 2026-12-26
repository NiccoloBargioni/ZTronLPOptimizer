// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report: verification/implementation/handoff/review-pre11/group/report.md).
// The suite fails on purpose: nothing here was repaired, the findings are put to the owner. A
// test leaves this file when its finding is repaired or decided. The numbers "3" and "4" in
// the comments below are findings 2 and 3 of the report (its "2" is matter C: finding F1 of
// the step review of PRE-11.3, open since that review, reaching a default answer).
//
// Closing review of group PRE-11 (2026-12-13). A finding on wording, kept as a failing test.
// Compiles inside pkg/Tests/ZTronLPCoreTests.

import Foundation
import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE11GroupCoreFindingTests {
    /// Finding 3 of the closing review (low, wording). The header of
    /// `PresolveRules+FreeColumnSingletons.swift` says what the default case of
    /// `Presolve.Options.zeroCost` leaves: "A cost whose data are a unit or more in the last
    /// place off the product (a compensation the modeller summed in another order) is
    /// kept". That reads as: a cost less than a unit off the product is written as 0. It
    /// is not so. A cost that is the nearest double to the product c_j·w/a, off by at most
    /// half a unit in its last place, is kept in part of the cases: here c_j, a and w are
    /// small whole numbers and c_k = fl(c_j·w / a), one correctly rounded quotient of an
    /// exact product. (On the planted family the three recorded columns, seeds 2, 37 and
    /// 66, are 0.24, 0.42 and 0.55 of a unit off, measured in exact arithmetic.)
    /// What should hold: the sentence says what is kept, or nothing this close is kept.
    @Test func aCostHalfAUnitOffItsProductIsNotKeptIfTheHeaderIsRight() {
        var cases = 0, kept = 0, keptWithTheFloor = 0
        var first = ""
        for cj in 1...40 { for a in [3.0, 7, 11, 13] { for w in 1...40 {
            let product = Double(cj * w)                      // exact
            let ck = product / a                              // the nearest double to c_j·w/a
            guard ck * a != product || product.truncatingRemainder(dividingBy: a) != 0 else { continue }
            let q = Double(cj) / a
            cases += 1
            let written = PresolveWorkspace.freeSingletonCost(
                ck, quotient: q, entry: Double(w), exactQuotient: false, zeroCost: .withinAccountedRounding)
            if PresolveWorkspace.freeSingletonCost(
                ck, quotient: q, entry: Double(w), exactQuotient: false, zeroCost: .withinRoundingFloor) != 0 {
                keptWithTheFloor += 1
            }
            if written != 0 {
                kept += 1
                if first.isEmpty { first = "c_j=\(cj) a=\(a) w=\(w): c_k=\(ck), written \(written)" }
            }
        } } }
        print("REVIEWHALFUNIT cases=\(cases) kept=\(kept) keptWithTheFloor=\(keptWithTheFloor) first=\(first)")
        #expect(kept == 0, "\(kept) of \(cases) costs within half a unit of their product are kept; the first: \(first)")
    }
}
