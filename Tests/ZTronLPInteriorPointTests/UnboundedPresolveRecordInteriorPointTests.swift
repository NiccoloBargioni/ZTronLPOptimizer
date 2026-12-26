import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

/// Repair of group DEF-01, finding I, second part, in the interior point: presolve's record of a
/// column that improves forever (`UnboundedPresolveRecordTests` has the model and the story).
@Suite struct UnboundedPresolveRecordInteriorPointTests {
    /// The two-column problem of `UnboundedPresolveRecordTests.pair`: falls for ever by 7.2e-7 for
    /// each unit, and no engine sees it.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func aFallNoEngineSeesIsAnsweredUnbounded(_ crossover: InteriorPoint.Crossover) async throws {
        let inf = Double.infinity
        let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, -1), (1, 1, 1e8), (1, 2, 1)]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 3, entries), c: [-19.5, 19.5 - 3 * 0x1p-22, 1], xl: [0, 0, 0],
            xu: [inf, inf, inf], rl: [0, 0], ru: [0, inf])
        #expect(Presolve.run(lp).unboundedColumn != nil, "presolve records no column")
        let answer = try await InteriorPoint(crossover: crossover).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), \(String(describing: answer.objectiveValue))")
    }

    /// The defect: without crossover the solve ended in a numerical failure, and with it after a
    /// second solve. With a rest (two columns, three rows, optimum 1) the iterations run before the
    /// record is read.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none], [false, true])
    func aRecordedFallIsProvedInWholeNumbers(_ crossover: InteriorPoint.Crossover, besideARest: Bool) async throws {
        let inf = Double.infinity
        let q = 6.5 - 0x1p-22
        var entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 3, -1), (1, 1, 1), (1, 4, -1), (2, 1, -1), (2, 2, 1), (3, 2, -1), (3, 3, 1),
            (4, 4, 1e6), (4, 5, 1),
        ]
        var c = [-19.5, q, q, q, 0, 1]
        var rl = [0.0, 1, 0, 0, 0]
        var ru = [0, 1, 0, 0, inf]
        if besideARest {
            entries += [(5, 6, 1), (5, 7, 1), (6, 6, 1), (6, 7, -1), (7, 6, 1), (7, 7, 2)]
            c += [1, 2]
            rl += [1, -1, -inf]
            ru += [inf, inf, 4]
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: c.count, entries), c: c,
            xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: inf, count: c.count), rl: rl, ru: ru)
        #expect(Presolve.run(lp).unboundedColumn != nil, "presolve records no column")
        let answer = try await InteriorPoint(crossover: crossover).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), \(String(describing: answer.objectiveValue))")
        #expect(!answer.warnings.contains(Simplex.refusedPresolveRay), "\(answer.warnings)")
    }
}
