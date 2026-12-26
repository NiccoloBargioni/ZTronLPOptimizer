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

    /// Row TRE-01.7 exactly as worded, on the whole family of 100 models in both builds
    /// (`NodePropagationTests.smallMILP`, models 1 to 100: 67 pure integer, 33 mixed): "same
    /// status and objective to 1e-9; the node LPs, summed over the models, rise by at most
    /// 5%; twenty runs with propagation on are identical" (the twenty runs on the models of
    /// `NodePropagationTests.twentyRunModels`).
    ///
    /// Red by the status alone (measured 2026-12-22, debug): models 27 and 57, both mixed,
    /// are `.optimal` without the option and `.numericalFailure` with it. They are the
    /// problems of seeds 27 and 57 in finding F1 above (the same generator call), and the
    /// cause is F1's as measured there; it was not measured again here. On the other 98 the
    /// status and the objective agree to 1e-9; over all 100 the node LPs fall from 7,257 to
    /// 4,458. The regular suite holds the row in the form that is true
    /// (`NodePropagationTests/propagationKeepsTheOptimum`).
    @Test func propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays() async throws {
        let options = SearchOptions(nodePropagation: true)
        let outcomes = try await NodePropagationTests.outcomes(1...100, with: options)
        var otherStatus: [String] = [], otherObjective: [String] = []
        for o in outcomes {
            if o.status.on != o.status.off {
                var name = "\(o.status.on)"
                if case .numericalFailure = o.status.on { name = "numericalFailure" }
                otherStatus.append("\(o.model): \(o.status.off) without, \(name) with")
            } else if !(abs(o.objective.off - o.objective.on) <= 1e-9 * max(1, abs(o.objective.off))) {
                otherObjective.append("\(o.model)\(o.mixed ? " mixed" : " integer"): \(o.objective.off) without, \(o.objective.on) with")
            }
        }
        #expect(otherStatus == [], "the status differs")
        #expect(otherObjective == [], "the objective differs by more than 1e-9")
        let sums = NodePropagationTests.sums(outcomes)
        #expect(Double(sums.nodeLPs.on) <= 1.05 * Double(sums.nodeLPs.off))
        let runs = NodePropagationTests.twentyRunModels(of: 1...100)
        let differing = try await NodePropagationTests.modelsWhoseTwentyRunsDiffer(runs, with: options)
        #expect(differing == [])
        print("TRE-01.7 as worded, all \(sums.line)")
        print("TRE-01.7 as worded: status differs on \(otherStatus); objective differs on \(otherObjective); twenty runs differ on \(differing)")
    }
}
