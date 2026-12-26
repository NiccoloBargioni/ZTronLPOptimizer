// Review of group PRE-21 (rule M1 among the default rules), finding 1 (high): a row of two
// columns, one of them fixed by its own bounds, that asks the other column for a value
// beyond its bound by less than the tolerance in that column's units. `rowCount` is 2 (in
// mode `.boundsOnly` a fixed column is not substituted out), so the repair (b) does not
// leave the row to the singleton-row rule: M1 takes it, writes the crossing, and
// `normalizeBounds` fixes the column at the midpoint, where the row is missed by more than
// the search admits. The search then gives up with the message of §13.17 item 48 at the
// root, with both node engines. Without M1 it answers optimal; so does HiGHS 1.16.1, with and
// without its presolve (objective 2.5, z = 1; `highs-review/fixedNeighbour.lp`).
//
// The model: `1000·z + f ≥ 1001.000001`, f in [1, 1], z in [0, 1] cost 1; w ≥ 0 cost 1 with
// `z + w ≥ 0`; an integer i in [0, 3] cost 1 with `i + w ≥ 1.5` (the model of
// `RowAgainstABoundEngineTests`, first case of `within`, with the fixed column f added).
// Measured: M1 gives z ≥ 1.000000001 against z ≤ 1, a crossing of 1e-9; the midpoint
// 1.0000000005; there the row is missed by 5e-7, beyond the incumbent rule's
// 1e-7·min(1, 1000) + 2.2e-12·1001. Without M1 the search returns z = 1.000000001 (the bound
// missed by 1e-9, within the tolerance), objective 2.500000001.
//
// Target: ZTronLPBranchAndBoundTests. Red on purpose; nothing repaired.

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

enum FixedNeighbourModels {
    static let inf = Double.infinity

    /// `coefficient·z + f` within [rl + 1, ru + 1], f in [1, 1], z in [xl, xu] with cost 1,
    /// w ≥ 0 cost 1 with `z + w ≥ 0`, an integer i in [0, 3] cost 1 with `i + w ≥ 1.5`.
    static func model(_ coefficient: Double, rl: Double, ru: Double, xl: Double, xu: Double) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 4, [
                (0, 0, coefficient), (0, 3, 1), (1, 0, 1), (1, 1, 1), (2, 1, 1), (2, 2, 1),
            ]),
            c: [1, 1, 1, 0], xl: [xl, 0, 0, 1], xu: [xu, inf, 3, 1], rl: [rl + 1, 0, 1.5], ru: [ru + 1, inf, inf],
            integerColumns: [2])
    }

    struct Case: Sendable, CustomStringConvertible {
        var coefficient: Double, rl: Double, ru: Double, xl: Double, xu: Double
        var description: String { "\(coefficient)·z + f in [\(rl) + 1, \(ru) + 1], f = 1, z in [\(xl), \(xu)]" }
    }
}

@Suite("PRE-21 review finding: a crossing within the tolerance through a row with a fixed column")
struct BoundTighteningFixedNeighbourFindingTests {
    typealias Rules = Presolve.Options.Rules

    /// The default search answers as the same search without M1 (and as HiGHS: optimal, 2.5).
    @Test func theDefaultSearchAnswersAsWithoutM1WhereAFixedColumnSharesTheRow() async throws {
        let lp = FixedNeighbourModels.model(1000, rl: 1000.000001, ru: .infinity, xl: 0, xu: 1)
        let pre = Presolve.run(lp, mode: .boundsOnly)
        #expect(pre.statistics.fired(.boundTightening) > 0, "M1 takes the row: it has two active columns")
        for method in [Simplex.Method.primal, .dual] {
            let with = try await BranchAndBound(engine: Simplex(method)).solve(lp)
            let without = try await BranchAndBound(
                engine: Simplex(method), presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            #expect(without.status == .optimal, "\(method): without M1 \(without.status)")
            #expect(
                with.status == without.status,
                "\(method): with M1 \(with.status) (z fixed at \(pre.reduced.xl[0])); without M1 \(without.status) \(without.primal ?? [])")
        }
    }
}
