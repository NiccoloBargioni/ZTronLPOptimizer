import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// Owed by the session's reading of the fifth repair pass of the search (2026-12-24; specification
// v0.2 §13.17 item 89 (g)). The question that a search with `presolve: .reduce` asks of its reduced
// root's "infeasible" reads the bounds of the reduced problem where the presolve tightened them and
// recorded no step. That is right where such a bound is sound to the last places of the model as
// given. These tests ask it of a bound that the presolve can only make from a row whose side
// cancels against a fixed column of 1e12: the model as typed has a point; the stored numbers leave
// the bound short of it by 2.4e-5 and by 9.8e-5, less than four units in the last place of the
// row's terms (4.9e-4), which is what the engine's own solve does not take for a proof
// (`RowSideRoundingTests`). HiGHS 1.16.1, whose tolerance is absolute, is run beside them in the
// specification's item.

private let inf = Double.infinity

@Suite struct SearchRepair5OwedTests {
    static let v = 1e12 + 0.3

    /// z is fixed at V = 1e12 + 0.3 as given. `x + z ≤ 1e12 + 0.4` says x ≤ 0.1 as typed and
    /// x ≤ 0.0999755859375 in the stored numbers. `x + y ≥ 1.1` with y ≤ 1 needs x ≥ 0.1. The point
    /// (0.1, 1, V) holds both rows as stored, the first to the last bit of its sum. Its cost, 1.1,
    /// is the least there is: the second row is the objective.
    static func singleton(integerY: Bool) -> CompiledLP {
        denseMIP(
            c: [1, 1, 0], rows: [[1, 0, 1], [1, 1, 0]], rl: [-inf, 1.1], ru: [1e12 + 0.4, inf],
            xl: [0, 0, v], xu: [10, 1, v], integer: integerY ? [1] : [])
    }

    /// The same with a fourth column w in [0.05, 1] in the first row, `x + z + w ≤ 1e12 + 0.45`: now
    /// x ≤ 0.1 is no singleton row's bound but one that only the activity of the row gives (rule
    /// M1), 0.09990234375 in the stored numbers. The point (0.1, 1, V, 0.05) costs 1.15.
    static func byActivity(integerY: Bool) -> CompiledLP {
        denseMIP(
            c: [1, 1, 0, 1], rows: [[1, 0, 1, 1], [1, 1, 0, 0]], rl: [-inf, 1.1], ru: [1e12 + 0.45, inf],
            xl: [0, 0, v, 0.05], xu: [10, 1, v, 1], integer: integerY ? [1] : [])
    }

    /// The premise, the default search's answer, and what the search on the reduced problem says.
    static func ask(_ lp: CompiledLP, point: [Double], objective: Double, method: Simplex.Method, name: String) async throws {
        try #require(FinalCheck.isAcceptedByTheChecker(point, on: lp), "the premise: the typed point is one of the model")
        let byDefault = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
        let reduced = try await BranchAndBound(engine: Simplex(method), presolve: .reduce, deterministic: true).solve(lp)
        print("S5-OWED|\(name) \(method): default \(byDefault.status) \(byDefault.objectiveValue ?? .nan); "
            + ".reduce \(reduced.status) \(reduced.objectiveValue ?? .nan), warnings \(reduced.warnings)")
        #expect(byDefault.status == .optimal, "the default search: \(byDefault.status)")
        #expect(abs((byDefault.objectiveValue ?? .infinity) - objective) <= 1e-6, "\(String(describing: byDefault.objectiveValue))")
        #expect(reduced.status != .infeasible, "the model has the point \(point)")
        #expect(reduced.status == .optimal, "\(reduced.status)")
        #expect(abs((reduced.objectiveValue ?? .infinity) - objective) <= 1e-6, "\(String(describing: reduced.objectiveValue))")
    }

    @Test(arguments: [Simplex.Method.primal, .dual], [false, true])
    func aBoundOfACancelledSingletonRowIsNoProofBehindReduce(_ method: Simplex.Method, _ integerY: Bool) async throws {
        try await Self.ask(
            Self.singleton(integerY: integerY), point: [0.1, 1, Self.v], objective: 1.1, method: method,
            name: "singleton row, y \(integerY ? "integer" : "continuous")")
    }

    @Test(arguments: [Simplex.Method.primal, .dual], [false, true])
    func aBoundThatM1MadeOfACancelledRowIsNoProofBehindReduce(_ method: Simplex.Method, _ integerY: Bool) async throws {
        try await Self.ask(
            Self.byActivity(integerY: integerY), point: [0.1, 1, Self.v, 0.05], objective: 1.15, method: method,
            name: "row activity, y \(integerY ? "integer" : "continuous")")
    }
}
