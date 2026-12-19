// Review of group PRE-20, finding 1 (medium): step 3's instances are not all of a unique
// optimum. On 12 of the 300 seeds of `uniqueOptimumInstance` (3, 6, 36, 37, 42, 67, 113, 163,
// 265, 269, 282, 288; the first five in the debug count of 60) a planted `dominated` column
// sits at its bound with reduced cost 0 under the known duals, and with the objective held to
// 1e-9 relative of the known optimum that column moves by 0.25 to 1.5 (measured by the dual
// simplex without presolve, minimizing and maximizing each column over the optimal face). The
// doc comment of `interiorPointAndSimplexAgreeOnUniqueOptima` says agreement with the known
// point "shows the optimum is the unique one"; on these seeds it does not, and the test passes
// only because both engines happen to land on the known point. Red on purpose: the optimum of
// each seed below is asked to be unique (every column's range over the optimal face ≤ 1e-6).

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct InteriorPointUniqueOptimaFindingTests {
    /// The largest move of a column over the optimal face of `planted`, from its known point.
    static func widestMove(_ planted: PlantedInstance) async throws -> (move: Double, column: Int) {
        let lp = planted.lp
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for q in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((Int(lp.a.rowIndex[q]), j, lp.a.values[q])) }
            if lp.c[j] != 0 { entries.append((lp.m, j, lp.c[j])) }
        }
        let value = zip(lp.c, planted.primal).reduce(0.0) { $0 + $1.0 * $1.1 }
        let eps = 1e-9 * Swift.max(1, abs(value))
        let a = SparseCSC.fromTriplets(rows: lp.m + 1, cols: lp.n, entries)
        var widest = (move: 0.0, column: -1)
        for j in 0..<lp.n {
            for sign in [1.0, -1.0] {
                var c = [Double](repeating: 0, count: lp.n)
                c[j] = sign
                let face = CompiledLP(
                    a: a, c: c, c0: 0, sense: .minimize, xl: lp.xl, xu: lp.xu,
                    rl: lp.rl + [value - eps], ru: lp.ru + [value + eps])
                let answer = try await Simplex(.dual, presolve: false).solve(face)
                guard answer.status == .optimal, let x = answer.primal else { continue }
                let move = abs(x[j] - planted.primal[j])
                if move > widest.move { widest = (move, j) }
            }
        }
        return widest
    }

    @Test(arguments: [UInt64(3), 6, 36, 37, 42])
    func theOptimumOfStepThreesInstanceIsUnique(_ seed: UInt64) async throws {
        let planted = InteriorPointPresolveRoundTripTests.uniqueOptimumInstance(seed)
        let widest = try await Self.widestMove(planted)
        let kind = planted.plantedColumns.first { $0.index == widest.column }.map { "\($0.kind)" } ?? "base"
        #expect(widest.move <= 1e-6, "seed \(seed): column \(widest.column) (\(kind)) moves by \(widest.move) over the optimal face")
    }
}
