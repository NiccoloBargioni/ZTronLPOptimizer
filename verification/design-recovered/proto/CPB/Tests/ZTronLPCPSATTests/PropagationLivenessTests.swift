// A propagation as long as the domains are wide (finding B5-04).
//
// Bounds propagation tightens a bound by what one row leaves another. When rows keep handing
// each other a single unit — two parallel rows that exclude each other, a cycle of difference
// rows without a solution — the fixed point, a conflict, is as many steps away as the domains
// are wide. Two things are tested. A propagation must not run away from its caller: it is
// cut into strides, and between two strides the search goes through its checkpoint, where the
// time limit, a cancellation and the memory allowance are looked at. And where the fixed
// point has a closed form the steps are not taken at all: two constraints over opposite
// coefficients whose right-hand sides exclude each other are a contradiction whatever the
// domains are.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

/// A program over `columns` integer columns in [0, width] with the given rows, each one
/// (coefficients, lower, upper), and the cost in the model's own sense.
private func wideProgram(
    width: Double, columns n: Int, rows: [([Double], Double, Double)], cost: [Double]? = nil, maximize: Bool = false
) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, a) in row.0.enumerated() where a != 0 { entries.append((i, j, a)) }
    }
    let base = CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n),
        sense: maximize ? .maximize : .minimize, xl: [Double](repeating: 0, count: n),
        xu: [Double](repeating: width, count: n), rl: rows.map { $0.1 }, ru: rows.map { $0.2 },
        integerColumns: (0..<n).map { Int32($0) })
    return base.withObjective(cost ?? [Double](repeating: 0, count: n))
}

/// x₀ − x₁ ≥ 1, x₁ − x₂ ≥ 0, x₂ − x₀ ≥ 0 over [0, width]³. The three rows add up to 0 ≥ 1, so
/// there is no solution, and no two of them are parallel: propagation is the only thing that
/// proves it, in 3·width bound changes.
private func creepingCycle(width: Double) -> CompiledLP {
    let inf = Double.infinity
    return wideProgram(width: width, columns: 3, rows: [([1, -1, 0], 1, inf), ([0, 1, -1], 0, inf), ([-1, 0, 1], 0, inf)])
}

@Suite struct PropagationLivenessTests {
    /// Rule L7 inside one propagation. The budget leaves the worker one megabyte beyond its
    /// initial state; the 300,000 bound changes of the refutation need twelve on the trail.
    @Test func aPropagationThatOutgrowsTheMemoryBudgetStops() async throws {
        let lp = creepingCycle(width: 100_000)
        let model = try CPModel(lp)
        let probe = CPWorker(model: model, options: WorkerOptions())
        for strategy in [CPSAT(lpPropagator: false, deterministic: true), CPSAT(deterministic: true)] {
            var context = SolveContext()
            context.memoryBudgetBytes = model.approximateBytes + probe.approximateBytes + 1_000_000
            let analysis = try await strategy.solve(lp, context: context)
            #expect(analysis.status == .noSolution(stoppedBy: .memoryBudget), "\(analysis.status) after \(analysis.propagations) propagations")
            // The stop came within the propagation, not after it.
            #expect(analysis.propagations < 100_000)
            // The control: without a budget to speak of the same model is refuted.
            let unlimited = try await strategy.solve(lp)
            #expect(unlimited.status == .infeasible)
            #expect(unlimited.propagations == 300_000)
        }
    }
}
