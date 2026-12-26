import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Findings of group TRE-01 (propagation at the nodes of the search) that are not repaired:
/// each is a test that fails until it is.
@Suite struct NodePropagationFindingTests {
    /// Finding F1 (row TRE-01.6). With `SearchOptions.nodePropagation` the search ends in a
    /// numerical failure on 4 of these 40 small mixed models (seeds 27, 35, 37, 57) at the
    /// default settings: "a node LP solution is integral within the integrality tolerance,
    /// but its integral point violates the problem as given and no integer column is left to
    /// branch on". The search without the option is `.optimal` on all 40.
    ///
    /// What causes it are the tightened bounds of continuous columns handed to the node's LP:
    /// with those bounds taken out of the change list at the engine, and everything else as
    /// built, no model of the 40 fails (measured 2026-12-22, a wrapper around the primal
    /// simplex; `authors/scratch/NodePropagationFindingTests.probe2.swift` of the run). The
    /// propagator writes such a bound 1e-7 outward of what the row gives, so the LP gets a
    /// second bound one feasibility tolerance beside a row it already has.
    @Test func noMixedModelEndsInANumericalFailureWithPropagation() async throws {
        var failed: [Int] = []
        for seed in 21...60 {
            let lp = InstanceGenerator.randomMILP(
                rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
            let off = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
            let with = try await BranchAndBound(search: SearchOptions(nodePropagation: true), deterministic: true)
                .solve(lp, context: SolveContext())
            #expect(off.status == .optimal, "seed \(seed)")
            if case .numericalFailure = with.status { failed.append(seed) }
        }
        #expect(failed == [])
    }
}
