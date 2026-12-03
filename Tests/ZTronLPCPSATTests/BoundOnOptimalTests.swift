// What `bound` holds on an `.optimal` CP-SAT result (finding A5-05): the proven bound when the
// search stopped within the relative gap, the objective itself when the proof is complete.

import Testing
import ZTronLPCore
import ZTronLPCPSAT

@Suite struct BoundOnOptimalTests {
    /// `slope`·x + 3.5 over one integer column x ∈ [0, upper], in the model's own sense.
    private func line(slope: Double, upper: Double, _ sense: ObjectiveSense) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [0], sense: sense, xl: [0], xu: [upper],
            rl: [], ru: [], integerColumns: [0]
        ).withObjective([slope], constant: 3.5)
    }

    private let strategy = CPSAT(lpPropagator: false, deterministic: true)

    @Test func withinTheGapTheBoundIsTheProvenBound() async throws {
        // The search starts at x = 0, 200 steps of 1e-6 from the bound: inside 1e-4·3.5.
        for sense in [ObjectiveSense.maximize, .minimize] {
            let sign = sense == .maximize ? 1.0 : -1.0
            let analysis = try await strategy.solve(line(slope: sign * 0.000001, upper: 200, sense))
            let objective = try #require(analysis.objectiveValue)
            let bound = try #require(analysis.bound)
            let optimum = 3.5 + sign * 200.0 / 1e6
            #expect(analysis.status == .optimal)
            #expect(abs(bound - optimum) <= 1e-12, "\(sense): bound \(bound)")
            // The objective is on the near side of the bound, and within the relative gap of it.
            #expect(sign * (bound - objective) > 0, "\(sense): objective \(objective), bound \(bound)")
            #expect(sign * (bound - objective) <= 1e-4 * abs(objective) + 1e-12)
        }
    }

    @Test func aCompleteProofReportsTheObjectiveAsTheBound() async throws {
        // Integral costs: 1e-4·|objective| is below the step 1, so the gap closes only at zero.
        for sense in [ObjectiveSense.maximize, .minimize] {
            let analysis = try await strategy.solve(line(slope: 1, upper: 7, sense))
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == (sense == .maximize ? 10.5 : 3.5))
            #expect(analysis.bound == analysis.objectiveValue)
        }
    }
}
