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
    /// Matter C of the brief: finding F1 of the review of PRE-11.3 (open) reaches a default
    /// answer since PRE-11.6.
    ///
    ///     min x + 1e-300·t     x + 1e-300·t = 1e9     x ≥ 0, t free
    ///
    /// The objective is 1e9 at every feasible point (x = 1e9, t = 0 is one). With the
    /// default presolve P6 takes t, x is left without a row and goes to 0, and t comes back
    /// as 1e9 / 1e-300 = +∞. Measured: status optimal, objective +∞, point [0, +∞], both
    /// methods, no warning. Without presolve the simplex says "numerical failure".
    /// What should hold: an answer "optimal" has a finite point and a finite objective.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anOptimalAnswerThroughAFreeSingletonHasAFinitePoint(_ method: Simplex.Method) async throws {
        let lp = reviewLP(
            c: [1, 1e-300], rows: [[1, 1e-300]], rl: [1e9], ru: [1e9], xl: [0, -reviewInf], xu: [reviewInf, reviewInf])
        let answer = try await Simplex(method).solve(lp)
        if answer.status == .optimal {
            let point = answer.primal ?? []
            #expect(point.allSatisfy { $0.isFinite }, "optimal with the point \(point)")
            #expect(answer.objectiveValue?.isFinite == true, "optimal with the objective \(String(describing: answer.objectiveValue))")
        }
    }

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
