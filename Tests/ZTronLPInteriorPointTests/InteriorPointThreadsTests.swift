// `SolveContext.threads` in the interior point (rule C7). The engine has one parallel region
// of its own: forming AΘAᵀ over row blocks. It borrows its tasks from the budget of the solve,
// uses what the budget allows and no more, and gives everything back. The threads Accelerate
// starts inside one sparse factorization are not the package's tasks and are not counted here.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics

@Suite struct InteriorPointThreadsTests {
    /// `m` equality rows with two entries per column, feasible at x = 1.
    static func band(rows m: Int) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<m {
            entries.append((j, j, 2))
            entries.append(((j + 1) % m, j, 1))
        }
        let a = SparseCSC.fromTriplets(rows: m, cols: m, entries)
        let b = a.multiply([Double](repeating: 1, count: m))
        return CompiledLP(
            a: a, c: [Double](repeating: 1, count: m), xl: [Double](repeating: 0, count: m),
            xu: [Double](repeating: .infinity, count: m), rl: b, ru: b)
    }

    /// 2,400 rows: above the 2,000 from which the region is opened.
    @Test(arguments: [1, 2, 3, 4, 8, 12])
    func theNormalEquationsAreFormedWithinTheBudget(_ threads: Int) async throws {
        var worker = try IPMWorker(lp: Self.band(rows: 2_400), config: InteriorPoint(crossover: .none, maxIterations: 3))
        let budget = ConcurrencyBudget(threads: threads)
        worker.threads = threads
        worker.budget = budget
        var gate = WorkGate(deadline: .none)
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.iterations == 3 && outcome.status == .iterationLimit)
        // The region asks for min(threads, 8) blocks and the calling task works on one of
        // them: that many slots were in use at the peak, none beyond the budget, all returned.
        #expect(await budget.peakInUse == min(threads, 8))
        #expect(await budget.peakInUse <= budget.capacity)
        #expect(await budget.slotsInUse == 1)
    }

    /// Below 2,000 rows everything runs on the calling task, whatever the budget.
    @Test func aSmallProblemOpensNoParallelRegion() async throws {
        var worker = try IPMWorker(lp: Self.band(rows: 500), config: InteriorPoint(crossover: .none, maxIterations: 3))
        let budget = ConcurrencyBudget(threads: 8)
        worker.threads = 8
        worker.budget = budget
        var gate = WorkGate(deadline: .none)
        _ = try await worker.run(gate: &gate)
        #expect(await budget.peakInUse == 1)
    }
}
