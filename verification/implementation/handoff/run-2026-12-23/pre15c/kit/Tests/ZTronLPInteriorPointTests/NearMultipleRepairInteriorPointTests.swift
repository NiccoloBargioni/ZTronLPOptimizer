// What the repair of finding C of the closing review of group PRE-15 does to the answers of the
// interior point on the planted copies of columns of rule P8 (2026-12-24, with Opus 5.6). The
// repair itself is tested in the core target (`RoundedCostRepairTests`). The pass's repair of
// finding B is not in the package (§13.17 item 104): what it left is
// `RepairPRE15InteriorPointFindingTests` below.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint

private let inf = Double.infinity
private let delta = 9e-11

private func problem(
    rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() { for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) } }
    return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
}

@Suite struct NearMultipleRepairInteriorPointTests {
    /// Finding C and healthy input: 200 of the planted LPs with duplicated and nearly duplicated
    /// columns, each answered with its optimum in one solve. Before the repair seed 29 was solved
    /// twice, for a column that presolve recorded as improving forever.
    @Test func theCopiesOfColumnsAreTakenAndTheOptimaStay() async throws {
        var twice: [UInt64] = []
        for seed in UInt64(0)..<200 {
            var options = ConstructedOptions()
            options.degenerate = seed % 5 == 1
            options.freeColumns = seed % 5 == 2
            options.rangeRows = seed % 5 == 3
            options.maximize = seed % 5 == 4
            let base = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
            let planted = InstanceGenerator.planted(
                base, columns: 6, seed: seed, kinds: [.duplicateProportional, .duplicateDominated])
            var lp = planted.lp
            if seed % 3 != 0 {
                var rng = SeededGenerator(seed: 90_000 + seed)
                var values = lp.a.values
                for column in planted.plantedColumns {
                    for p in lp.a.range(ofColumn: column.index) { values[p] *= 1 + rng.uniform(in: -4.5e-11...4.5e-11) }
                }
                let a = SparseCSC(
                    rows: Int32(lp.m), cols: Int32(lp.n), colStart: lp.a.colStart, rowIndex: lp.a.rowIndex, values: values)
                lp = CompiledLP(
                    a: a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: [],
                    names: nil)
            }
            let answer = try await InteriorPoint().solve(lp)
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            let off = Swift.abs((answer.objectiveValue ?? .nan) - planted.objective) / (1 + Swift.abs(planted.objective))
            #expect(off <= 1e-6, "seed \(seed): \(String(describing: answer.objectiveValue))")
            if answer.postsolveRepairs > 0 || answer.warnings.contains(where: { $0.contains("improves forever") }) { twice.append(seed) }
        }
        #expect(twice.isEmpty, "\(twice)")
    }
}

/// Met at the audit of the repair pass, 2026-12-24; not repaired (a bare failing test, red on
/// purpose).
@Suite struct RepairPRE15InteriorPointFindingTests {
    /// Finding B of the closing review of group PRE-15 through the interior point, by the measure
    /// of an answer (`RepairPRE15SimplexFindingTests.noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn`
    /// has the numbers): the answer is ".optimal" at the presolve's point (1, 0, 1), and one
    /// reduced cost, −9.0e-7 and −9.0e-3, names the upper bound of a column that is at its lower
    /// one. What should hold: no reduced cost of an optimal answer, beyond 1e-7 and the rounding
    /// of its own sum, names a bound that the column is not on.
    @Test(arguments: [-1e4, -1e8])
    func noReducedCostOfTheAnswerNamesABoundThatItsColumnIsNotOn(costOfM: Double) async throws {
        let lp = problem(
            rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1], c: [1, 1 + 1e-9, costOfM], xl: [0, 0, 0],
            xu: [inf, 10, inf])
        let answer = try await InteriorPoint().solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let x = try #require(answer.primal), y = try #require(answer.dual)
        var named = 0
        for j in 0..<lp.n {
            var cost = lp.c[j]
            var terms = Swift.abs(cost)
            for p in lp.a.range(ofColumn: j) {
                let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
                cost -= part
                terms += Swift.abs(part)
            }
            guard Swift.abs(cost) > Swift.max(1e-7, 64 * terms.ulp) else { continue }
            let bound = cost > 0 ? lp.xl[j] : lp.xu[j]
            if !(bound.isFinite && Swift.abs(x[j] - bound) <= 1e-9 * Swift.max(1, Swift.abs(bound))) { named += 1 }
        }
        #expect(named == 0, "\(named) reduced cost(s) of \(String(describing: answer.reducedCosts)) at \(x)")
    }
}
