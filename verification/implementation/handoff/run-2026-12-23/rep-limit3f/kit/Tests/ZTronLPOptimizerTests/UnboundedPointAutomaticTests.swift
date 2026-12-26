// "Unbounded" of the default facade on an LP that goes to the interior point (specification v0.2 §4.1 and §13.4): the
// step that the simplex and the interior point take where the checker refuses the point
// (`Simplex.unboundedWithinTheCheck`), through `Automatic()`.

import Testing
@testable import ZTronLPCore
import ZTronLPOptimizer
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct UnboundedPointAutomaticTests {
    /// `1000x ≥ gap` and `1000x ≤ 0`, and y ≥ 0 in no row that improves the cost forever, beside 4,001 rows of one column
    /// each, which are healthy and which presolve makes bounds of: more than `Automatic.interiorPointRows`.
    static func besideHealthyRows(gap: Double) -> CompiledLP {
        let (inf, k) = (Double.infinity, 4001)
        var entries: [(row: Int, col: Int, value: Double)] = [(row: 0, col: 0, value: 1000), (row: 1, col: 0, value: 1000)]
        for i in 0..<k { entries.append((row: 2 + i, col: 2 + i, value: 1)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2 + k, cols: 2 + k, entries), c: [0, -1] + (0..<k).map { Double(1 + $0 % 7) },
            xl: [-inf, 0] + [Double](repeating: 0, count: k), xu: [Double](repeating: inf, count: 2 + k),
            rl: [gap, -inf] + (0..<k).map { Double(1 + $0 % 11) }, ru: [inf, 0] + [Double](repeating: inf, count: k),
            integerColumns: [])
    }

    /// With a gap of ten times the limit the default facade said "unbounded" at a point that misses a row by all of
    /// it, and nothing else. The checker accepts no point there: infeasible. With a gap of 1.5 times the limit it
    /// accepts one in the middle, and the answer has it.
    @Test(arguments: [(1e-5, false), (1.5e-6, true)])
    func anUnboundedAnswerOfTheDefaultFacadeIsHeldToTheLimit(_ set: (gap: Double, hasAPoint: Bool)) async throws {
        let lp = Self.besideHealthyRows(gap: set.gap)
        #expect(Automatic.choice(for: lp) == .interiorPoint)
        let answer = try await Automatic().solve(lp, context: SolveContext())
        let said = answer.warnings.filter { $0.hasPrefix("the point of \"unbounded\" misses") }
        #expect(answer.status == (set.hasAPoint ? .unbounded : .infeasible) && said.count == 1, "\(answer.status) \(said)")
        if set.hasAPoint {
            #expect(Simplex.missByTheCheck(answer.primal ?? [], on: lp) <= 1 && answer.primal?.count == lp.n)
        }
    }
}
