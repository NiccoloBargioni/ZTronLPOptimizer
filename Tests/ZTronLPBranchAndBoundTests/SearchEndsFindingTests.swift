import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

@testable import ZTronLPBranchAndBound

// Found by the review of step TRE-02.7 (2026-12-22, its finding 6, "outside the step, every
// option off") and run again by the session on the checkout, which holds neither TRE-01 nor
// TRE-02: a search on three binaries with most-fractional branching and no heuristics does
// not end. §13.17 item 79 of the specification.

/// min −5a − 4.9b − 2c over binaries a, b, c and continuous z1, z2, z3 in [0, 1000] with
///
///     z1 − z2 − 0.003·a ≥ −0.002
///     z2 − z3 − 0.003·b ≥ −0.002
///     z3 − z1 − 0.002·c ≥ −(0.001 − 3e-9)
///
/// The three rows add up to 3a + 3b + 2c ≤ 5 − 3e-6 (in thousandths): a model at the edge of
/// the feasibility tolerance, one constant 3e-9 too small.
enum ThreeBinariesModel {
    static func lp() -> CompiledLP {
        let inf = Double.infinity
        let s = 1e-3
        let rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
            ([(3, 1), (4, -1), (0, -3 * s)], -2 * s, inf), ([(4, 1), (5, -1), (1, -3 * s)], -2 * s, inf),
            ([(5, 1), (3, -1), (2, -2 * s)], -(s - 3e-9), inf),
        ]
        let c: [Double] = [-5, -4.9, -2, 0, 0, 0]
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: [0, 0, 0, 0, 0, 0],
            xu: [1, 1, 1, 1000, 1000, 1000], rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: [0, 1, 2])
    }
}

@Suite struct SearchEndsFindingTests {
    /// What should hold: a search on three binaries ends within 2³ leaves and their parents.
    /// The node limit of 2,000 only keeps the test short.
    @Test func aSearchOnThreeBinariesEnds() async throws {
        let answer = try await BranchAndBound(
            engine: Simplex(.dual), branching: .mostFractional, heuristics: .none, nodeLimit: 2_000, deterministic: true
        ).solve(ThreeBinariesModel.lp(), context: SolveContext())
        #expect(answer.nodesProcessed <= 15, "\(answer.status), \(answer.nodesProcessed) nodes")
    }
}

@Suite struct SearchEndsConfirmationTests {
    /// The same model with the package's defaults: the search ends.
    @Test func theDefaultSearchEndsOnThatModel() async throws {
        let answer = try await BranchAndBound().solve(ThreeBinariesModel.lp(), context: SolveContext())
        #expect(answer.nodesProcessed <= 15, "\(answer.status), \(answer.nodesProcessed) nodes")
        print("SEARCHENDS|default: \(answer.status), \(answer.nodesProcessed) nodes, \(String(describing: answer.objectiveValue))")
    }
}
