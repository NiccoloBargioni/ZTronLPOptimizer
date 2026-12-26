// Findings of the author of group PRE-23 (rule M3 of specification v0.2 §7.3, integer rows),
// 2026-12-22, kept as bare tests that fail on purpose. Nothing here is repaired.
//
// The two tests on the snap that stood here (an integer x in [2, 3] under `x ≥ 3 + 1.6e-9`
// came out infeasible; `0.5x + 1.5y ≤ 7 − 8e-10` lost three points) were settled by step
// PRE-23.4b and are in `PresolveMILPTests` (`aBoundWithinTheFeasibilityToleranceOfAMultipleIsThatMultiple`).

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: integer rows (M3), findings")
struct PresolveIntegerRowsFindingTests {
    /// Not M3's code: the reason of P1's test (`activityInfeasibility()`). It adds
    /// `lp.ru[i] − ru[i]` to the least activity, reading every difference between the
    /// model's row bound and the working one as a shift by removed columns. A rule that
    /// tightens a row bound makes that false: P7 since PRE-14 (`tighten(row:side:to:rounding:)`),
    /// M3 since PRE-23.3. On `x + y ≤ 0.5` with x in [0.5, 3] and y in [0, 3], both integer,
    /// M3 rounds the row to `≤ 0`, P1 then finds the least activity, 0.5, above it, and the
    /// reason reads "its activity is at least 1.0, above its upper bound 0.5". The verdict
    /// is right (the model has no integer point); the two numbers are not: the least
    /// activity is 0.5.
    @Test func p1sReasonAfterARoundedRowSaysWhatTheActivityIs() {
        let lp = denseLP(
            rows: [[1, 1]], rl: [-inf], ru: [0.5], c: [0, 0], xl: [0.5, 0], xu: [3, 3], integer: [0, 1])
        let pre = Presolve.run(lp, mode: .boundsOnly, options: .init(rules: .integerRows))
        var reason = ""
        if case .infeasible(let text) = pre.outcome { reason = text }
        #expect(reason.contains("at least 0.5"), "the reason is \"\(reason)\"")
    }

    /// The wording of row PRE-23.3 of the specification: "`ru ← g·⌊ru/g + 1e-9⌋` and
    /// `rl ← g·⌈rl/g − 1e-9⌉`". Since step PRE-23.4b the code takes the larger of 1e-9 and
    /// the feasibility tolerance in the row's units, `feasibility / g`, leaves a row alone
    /// where that is 1 or more, and writes an end only where it is tighter (the minimum and
    /// the maximum of `R5b_min_keeps`). With 1e-9 alone a bound within the tolerance of a
    /// multiple is rounded a whole step and a model the search solves comes out infeasible.
    /// Fails while the row's sentence stands.
    @Test func rowPRE233SaysTheSnapIsTheToleranceInTheRowsUnits() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let spec = try String(contentsOf: root.appendingPathComponent("SPECIFICATION-v0.2.md"), encoding: .utf8)
        let row = spec.split(separator: "\n").first { $0.hasPrefix("| PRE-23.3 |") }
        #expect(row != nil, "row PRE-23.3 not found")
        #expect(
            row?.contains("ru/g + 1e-9⌋") == false,
            "PRE-23.3 says the snap is 1e-9 alone; the code takes max(1e-9, feasibility / g) and the minimum with the bound as given")
    }
}
