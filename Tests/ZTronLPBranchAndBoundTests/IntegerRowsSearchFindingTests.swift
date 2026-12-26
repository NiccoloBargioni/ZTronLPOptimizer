// Finding 3 of the author of group PRE-23 (rule M3 of specification v0.2 §7.3, integer rows),
// 2026-12-22: the one that needs the search. A bare test that fails on purpose; nothing here
// is repaired. Target: ZTronLPBranchAndBoundTests.

import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite("Integer rows (M3) in the search, findings")
struct IntegerRowsSearchFindingTests {
    /// Not M3's code: the warning of the search where its root presolve ends infeasible
    /// (`BranchAndBound.swift`, "bound tightening found the model infeasible: …"). The
    /// sentence names bound tightening whatever rule gave the verdict. On `2x + 4y = 7`
    /// over integers in [0, 5] the verdict is M3's (the reason ends "(integer rows)": the
    /// left side is even), bound tightening found nothing, and the warning reads "bound
    /// tightening found the model infeasible: row c1 cannot hold: over its integer columns
    /// it takes whole multiples of 2.0 alone, …". The answer `.infeasible` is right; the
    /// warning names a rule that did not find it.
    @Test func theWarningOfAnInfeasibleRootPresolveNamesWhatFoundIt() async throws {
        let lp = denseMIP(c: [1, 1], rows: [[2, 4]], rl: [7], ru: [7], xu: [5, 5], integer: [0, 1])
        let answer = try await BranchAndBound().solve(lp)
        #expect(answer.status == .infeasible, "\(answer.status)")
        let byIntegerRows = answer.warnings.filter { $0.contains("(integer rows)") }
        #expect(byIntegerRows.count == 1, "the premise: the verdict is M3's: \(answer.warnings)")
        #expect(
            !byIntegerRows.contains { $0.hasPrefix("bound tightening found") },
            "the warning says bound tightening found what integer rows found: \(byIntegerRows)")
    }
}
