// When CP-SAT may say `.optimal` on the gap (finding B5-03). Its objective is an exact
// integer times a step (1 for integral costs, 10⁻ᵈ for d decimals). The search may stop when
// incumbent − bound ≤ 1e-4·|incumbent|; where that is less than one step it has to close
// the gap, and `bound` equals `objectiveValue`.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

@Suite struct GapRuleTests {
    /// Integer columns in [0, upper]; the cost is given in the model's own sense.
    private func program(
        cost: [Double], upper: [Double], maximize: Bool = false,
        rows: [(coefficients: [Double], lower: Double, upper: Double)] = []
    ) -> CompiledLP {
        let n = cost.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, a) in row.coefficients.enumerated() where a != 0 { entries.append((i, j, a)) }
        }
        let base = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n),
            sense: maximize ? .maximize : .minimize, xl: [Double](repeating: 0, count: n), xu: upper,
            rl: rows.map { $0.lower }, ru: rows.map { $0.upper }, integerColumns: (0..<n).map { Int32($0) })
        return base.withObjective(cost)
    }

    private func makeStore(for model: CPModel, _ shared: SharedSearchState) -> IncumbentStore {
        IncumbentStore(model: model, shared: shared, sink: EventSink(nil), relativeGap: 1e-4, absoluteGap: 1e-6)
    }

    /// What is wrong with each strategy's answer, given the optimum; empty when nothing is.
    /// One objective step is at least 1e-6 in these models, so 1e-9 tells a step from rounding.
    private func defects(
        _ label: String, _ lp: CompiledLP, optimum: Double, _ strategies: [(name: String, strategy: CPSAT)]
    ) async throws -> [String] {
        var found: [String] = []
        for (name, strategy) in strategies {
            let analysis = try await strategy.solve(lp)
            guard analysis.status == .optimal, let objective = analysis.objectiveValue, let primal = analysis.primal else {
                found.append("\(label), \(name): \(analysis.status)")
                continue
            }
            let violation = lp.maxViolation(at: primal)
            if abs(objective - optimum) > 1e-9 || abs(lp.objective(at: primal) - objective) > 1e-9 {
                found.append("\(label), \(name): objective \(objective), the optimum is \(optimum)")
            } else if analysis.bound != objective || violation.bounds > 1e-9 || violation.rows > 1e-9 {
                found.append("\(label), \(name): bound \(String(describing: analysis.bound)) at the optimum \(objective)")
            }
        }
        return found
    }

    /// The rule itself, on min 1e-6·x over [0, 90]: the integer objective counts steps of 1e-6.
    @Test func theStoreStopsOnlyWithinTheRelativeGap() async throws {
        let model = try CPModel(program(cost: [0.000001], upper: [90]))
        #expect(model.objectiveScale == 1_000_000)
        let shared = SharedSearchState()
        let store = makeStore(for: model, shared)
        #expect(await store.offer(objective: 50, values: [50], worker: 0, conflicts: 0))
        // 49 steps, then one step, from an incumbent of 5e-5: 1e-4·5e-5 is far below one step.
        await store.reportBound(1)
        await store.reportBound(49)
        let open = await store.snapshot()
        #expect(!open.gapReached && !shared.stop.isSet)
        // A bound beyond the incumbent is cut back to it, and closes the gap.
        await store.reportBound(60)
        let closed = await store.snapshot()
        #expect(closed.gapReached && closed.lowerBound == 50 && shared.stop.isSet)
    }

    /// The control: integral costs. 1e-4·30000 is three steps; nothing here may change.
    @Test func integralCostsStopWithinTheRelativeGapAsBefore() async throws {
        let model = try CPModel(program(cost: [1], upper: [100_000]))
        let shared = SharedSearchState()
        let store = makeStore(for: model, shared)
        #expect(await store.offer(objective: 30_000, values: [30_000], worker: 0, conflicts: 0))
        await store.reportBound(29_996)
        #expect(await store.snapshot().gapReached == false)
        await store.reportBound(29_998)
        #expect(await store.snapshot().gapReached && shared.stop.isSet)
    }

    /// Objectives below 10⁴ steps: `.optimal` is the optimum and `bound` equals it.
    @Test func belowTenThousandStepsTheProofIsExact() async throws {
        let single: [(name: String, strategy: CPSAT)] = [
            ("deterministic, no LP propagator", CPSAT(lpPropagator: false, deterministic: true))
        ]
        // max 1e-6·x over [0, 90]: the optimum is 9e-5.
        let widest = program(cost: [0.000001], upper: [90], maximize: true)
        // min Σ j·1e-6·x_j with Σ x_j ≥ 1 over 50 binaries: the optimum is 1e-6, at x_1 alone.
        let cheapest = program(
            cost: (1...50).map { Double($0) / 1e6 }, upper: [Double](repeating: 1, count: 50),
            rows: [(coefficients: [Double](repeating: 1, count: 50), lower: 1, upper: .infinity)])
        var found: [String] = []
        found += try await defects("max 1e-6 x", widest, optimum: 90.0 / 1e6, single)
        found += try await defects("cheapest of fifty", cheapest, optimum: 1.0 / 1e6, single)
        // The rest of the family: the other configurations, a step of 1e-4, a knapsack whose
        // values have six decimals (optimum 2.4e-5).
        let all = single + [
            (name: "deterministic", strategy: CPSAT(deterministic: true)),
            (name: "4 workers", strategy: CPSAT(workers: 4)),
        ]
        found += try await defects("max 1e-6 x", widest, optimum: 90.0 / 1e6, all)
        found += try await defects("cheapest of fifty", cheapest, optimum: 1.0 / 1e6, all)
        found += try await defects(
            "max 1e-4 x", program(cost: [0.0001], upper: [90], maximize: true), optimum: 90.0 / 1e4, all)
        let knapsack = program(
            cost: [4, 6, 9, 11, 13].map { $0 / 1e6 }, upper: [1, 1, 1, 1, 1], maximize: true,
            rows: [(coefficients: [3, 5, 7, 9, 11], lower: -.infinity, upper: 20)])
        found += try await defects("knapsack", knapsack, optimum: try #require(bruteForce(knapsack).objective), all)
        #expect(found.isEmpty, "\(found)")
    }
}
