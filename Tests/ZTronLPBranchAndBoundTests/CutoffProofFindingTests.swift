import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the repair of group TRE-03 met and left (2026-12-24): red until it is repaired or decided.
@Suite struct CutoffProofFindingTests {
    /// The LPs blend and share2b of netlib lose every healthy row to rounding. Some of their
    /// columns have no upper bound, not even one the rows imply, and a cost below 0 on such a
    /// column has no least value. So neither the rows nor the cutoff bound those columns
    /// (`DualProofRow.fromCutoff`, under 3; `CutoffRowRoundingTests`
    /// `.oneCostWithoutALeastValueLeavesTheCutoffNoBound`), and the 1e-17 that is left of a basic
    /// one has `cleaned` refuse the row.
    ///
    /// The nodes: each basic column of the root moved a step to either side, cut off just above
    /// the root's value. Healthy: without its terms of rounding on a missing bound the row lies
    /// above the cutoff on its node's box, before and after `cleaned`.
    @Test(arguments: ["blend", "share2b"])
    func healthyRowsAreKeptWhereACostHasNoLeastValue(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, _) = root.outcome else {
            Issue.record("the root is not optimal")
            return
        }
        let cutoff = objective + 1e-7 * (1 + abs(objective))
        var (healthy, lost) = (0, 0)
        for column in (0..<Int32(lp.n)).filter({ root.state.status[Int($0)] == .basic }) {
            let value = x[Int(column)]
            let step = max(1e-3, 0.1 * abs(value))
            for (lower, upper) in [(lp.xl[Int(column)], value - step), (value + step, lp.xu[Int(column)])] where lower <= upper {
                let changes = [BoundChange(column: column, lower: lower, upper: upper)]
                let node = try await engine.solveNode(
                    &worker, changes: changes, parent: root.state, cutoff: cutoff, iterationLimit: 2_000, gate: &gate)
                guard case .cutoff = node.outcome, let pair = engine.lastDuals(worker) else { continue }
                guard let row = DualProofRow.fromCutoff(y: pair.y, reducedCosts: [], lp: lp) else { continue }
                let closing = ReviewTRE03Step3.Closing(changes: changes, cutoff: cutoff, y: pair.y)
                guard ReviewTRE03Step3.passes(Self.withoutRounding(row, y: pair.y, lp: lp), lp, closing) else { continue }
                healthy += 1
                if !ReviewTRE03Step3.passes(row, lp, closing) { lost += 1 }
            }
        }
        print("REPAIR-A|\(name): \(healthy) healthy rows, \(lost) of them refused")
        #expect(healthy > 0, "the premise")
        #expect(lost == 0, "\(name): \(lost) of \(healthy) healthy rows are refused")
    }

    /// `row` without its terms that are nothing but rounding on a side where the column has no bound.
    static func withoutRounding(_ row: DualProofRow, y: [Double], lp: CompiledLP) -> DualProofRow {
        var result = row
        (result.columns, result.coefficients) = ([], [])
        for (column, d) in zip(row.columns, row.coefficients) {
            let j = Int(column)
            var size = abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { size += abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])]) }
            let isRounding = abs(d) <= BranchAndBoundConstants.dualProofRoundingUnits * Double.ulpOfOne * size
            if isRounding, !(d > 0 ? lp.xl[j] : lp.xu[j]).isFinite { continue }
            result.columns.append(column)
            result.coefficients.append(d)
        }
        return result
    }
}
