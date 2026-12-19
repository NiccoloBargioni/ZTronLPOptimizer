// Filed by the session on 2026-12-13 as the reviewer wrote it (Fable 5.2 at xhigh effort, the
// closing review of group PRE-11; report: verification/implementation/handoff/review-pre11/group/report.md).
// The suite fails on purpose: nothing here was repaired, the findings are put to the owner. A
// test leaves this file when its finding is repaired or decided. The numbers "3" and "4" in
// the comments below are findings 2 and 3 of the report (its "2" is matter C: finding F1 of
// the step review of PRE-11.3, open since that review, reaching a default answer).
//
// Closing review of group PRE-11 (2026-12-13). Findings kept as failing tests: each test is
// red on the code as the group leaves it and says what should hold.
// Compiles inside pkg/Tests/ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

private let reviewInf = Double.infinity
private func reviewLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var t: [(row: Int, col: Int, value: Double)] = []
    for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

@Suite struct ReviewPRE11GroupSimplexFindingTests {
    /// Finding 4 of the closing review (low, the notes): `Presolve.Options.zeroCost` cannot
    /// be set by a caller of the engines. `Simplex.solve` (Simplex.swift, the call of
    /// `Presolve.run`) and `InteriorPoint.solve` pass no options, so both always run the
    /// default case; the other case is reached through `Presolve.run(_:options:)` only.
    /// Neither `notes.md` nor §7.2 says so, and the choice "is kept as this switch" to be
    /// decided later by measurement, which through the engines cannot be made.
    /// What should hold: the engine carries the choice, or the notes say that it does not.
    /// (The test reads the stored properties of `Simplex`: there is no API to compile
    /// against.)
    @Test func aCallerOfTheSimplexCanChooseHowAComputedCostIsReadAsZero() {
        let names = Mirror(reflecting: Simplex()).children.compactMap { $0.label }
        #expect(
            names.contains { $0.lowercased().contains("zerocost") || $0.lowercased().contains("presolveoptions") },
            "the stored properties of Simplex: \(names)")
    }

    /// Matter C of the brief: finding F1 of the review of PRE-11.5 (open) reaches a default
    /// answer since PRE-11.6.
    ///
    ///     min x + t     1 ≤ x + t + 1024·f ≤ 1 + 2⁻⁵²     0 ≤ x ≤ 5, t free, f = 1
    ///
    /// The row is a range. The fixed column takes 1024 off both sides, each rounded on its
    /// own, and both come out as −1023: P6 reads an equation and the basis comes back with
    /// the logical `.fixed`. Measured: `.fixed` with presolve, `.atLower` without, both
    /// methods. What should hold: the logical of a row whose bounds as given differ is not
    /// `.fixed`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theLogicalOfARangeRowIsNotFixedInTheBasisOfTheAnswer(_ method: Simplex.Method) async throws {
        let lp = reviewLP(
            c: [1, 1, 0], rows: [[1, 1, 1024]], rl: [1], ru: [1 + 0x1p-52], xl: [0, -reviewInf, 1], xu: [5, reviewInf, 1])
        #expect(lp.rl[0] != lp.ru[0])
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .optimal)
        #expect(answer.basis.status[lp.n + 0] != .fixed, "the basis: \(answer.basis.status)")
        let without = try await Simplex(method, presolve: false).solve(lp)
        #expect(without.basis.status[lp.n + 0] != .fixed, "without presolve: \(without.basis.status)")
    }
}
