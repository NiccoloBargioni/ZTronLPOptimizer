// PRE-17.3, second half: the expanded optimum of the reduced problem of every plant at once
// (the instances of `PresolveTests.everyPlantInstance`, whose own test expands the known
// point because the Core tests have no engine). The reduced problem is solved by the simplex
// and the answer is expanded by the presolve's postsolve; the default solve of the model as
// given is beside it.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct EveryPlantAtOnceEngineTests {
    /// Instance `seed` as `PresolveTests.everyPlantInstance(seed)` builds it, which calls
    /// `PresolveTests.plantingBase(seed)` (copied here) and plants six rows of every kind and
    /// fourteen columns of every kind. The two must stay the same: a change there is a change
    /// here.
    private static func everyPlantInstance(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: seed &+ 500, kinds: PlantedColumnKind.everyKind)
    }

    /// PRE-17.3. On the 50 instances: with the default options, the presolve's reduced problem
    /// is solved by the simplex without a presolve of its own and the answer is expanded. It is
    /// optimal; the expanded point violates the model as given by at most 1e-7; its objective
    /// is the known one to 1e-9 relative to max(1, |objective|). The default solve of the model
    /// as given (`presolve: true`) has the same status and objective to the same tolerance.
    /// Prints the largest violation and the largest differences.
    @Test func theExpandedOptimumOfEveryPlantAtOnceHasTheKnownObjective() async throws {
        var worstViolation = 0.0
        var worstExpanded = 0.0
        var worstDirect = 0.0
        var solved = 0
        for seed in UInt64(0)..<50 {
            let planted = Self.everyPlantInstance(seed)
            let lp = planted.lp
            let known = planted.objective
            let scale = Swift.max(1, abs(known))
            let pre = Presolve.run(lp)
            var reducedX: [Double] = []
            switch pre.outcome {
            case .reduced:
                let analysis = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                #expect(analysis.status == .optimal, "seed \(seed): the reduced problem is \(analysis.status)")
                guard analysis.status == .optimal, let x = analysis.primal else { continue }
                reducedX = x
            case .solved:
                solved += 1
            default:
                Issue.record("seed \(seed): the presolve answered \(pre.outcome)")
                continue
            }
            let x = pre.expandPrimal(reducedX)
            let violation = lp.maxViolation(at: x)
            let worst = Swift.max(violation.bounds, violation.rows)
            worstViolation = Swift.max(worstViolation, worst)
            #expect(worst <= 1e-7, "seed \(seed): the expanded point violates the model by \(violation)")
            let difference = abs(lp.objective(at: x) - known) / scale
            worstExpanded = Swift.max(worstExpanded, difference)
            #expect(difference <= 1e-9, "seed \(seed): expanded objective \(lp.objective(at: x)), known \(known), relative difference \(difference)")

            let direct = try await Simplex(.dual, presolve: true).solve(lp)
            #expect(direct.status == .optimal, "seed \(seed): the default solve is \(direct.status)")
            if let value = direct.objectiveValue {
                let gap = abs(value - known) / scale
                worstDirect = Swift.max(worstDirect, gap)
                #expect(gap <= 1e-9, "seed \(seed): default solve objective \(value), known \(known), relative difference \(gap)")
            }
        }
        print("PRE-17.3 engine: largest violation \(worstViolation), largest relative objective difference \(worstExpanded) (expanded reduced optimum), \(worstDirect) (default solve); solved by the presolve alone: \(solved) of 50")
    }
}
