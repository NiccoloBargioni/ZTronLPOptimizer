// Review of group PRE-17 (2026-12-14): the findings, each a bare failing test, red on
// purpose. No repair. Target: ZTronLPCoreTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore          // `PresolveWorkspace` is internal

@Suite struct ReviewPRE17FindingTests {
    /// The model of `PresolveTests.aRowWithinTheToleranceOfItsBoundWithdrawsTheFirstRun`
    /// (copied: the helper is private there), eps = 5e-8: the first run's implied-free
    /// promise does not hold and `Presolve.run` runs the passes a second time in a fresh
    /// workspace.
    static func withdrawnAndFeasible(eps: Double = 5e-8) -> CompiledLP {
        let r = 1e6
        return denseLP(
            rows: [[1, r, 0, 1], [0, 1, 1, 0], [0, 0, 1, 0]], rl: [r + 1, 6 + eps, 5], ru: [r + 1, .infinity, 5],
            c: [1, 2 * r, 0, 0.5], xl: [0, 0, 0, 0], xu: [r + 1, 1, 10, 1])
    }

    /// Finding M1 (PRE-17.2 against its row and §7.4): "P7 and P8 ... run at most twice per
    /// solve" / "in at most two passes of a solve". The count lives on the workspace, and
    /// `Presolve.run` builds a second workspace with a fresh count where an implied-free
    /// promise fails: one call of `Presolve.run` (one solve) then hashes in the passes of
    /// both workspaces. This test replays what `Presolve.run` does, step for step, and sums
    /// the two counts. Red: measured 2 + 2 = 4.
    @Test func oneCallOfPresolveRunHashesInAtMostTwoPasses() {
        let lp = Self.withdrawnAndFeasible()
        let options = Presolve.Options()
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        #expect(first.runPasses(stop: { false }) == nil)
        var total = first.hashingPasses
        let withdrawn = !first.impliedFreePromisesHold()
        #expect(withdrawn, "the first run was not withdrawn: the model no longer shows the case")
        if withdrawn {
            var second = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            second.takesImpliedFree = false
            #expect(second.runPasses(stop: { false }) == nil)
            total += second.hashingPasses
            print("PRE-17 review M1: hashing passes, first workspace \(first.hashingPasses), second \(second.hashingPasses), one call \(total)")
        }
        #expect(total <= PresolveWorkspace.hashingPassLimit, "one call of Presolve.run hashed in \(total) passes")
    }

    /// Step 3's instance (`PresolveTests.everyPlantInstance`, copied: private there).
    static func everyPlantInstance(_ seed: UInt64) -> PlantedInstance {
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

    /// Finding L1 (PRE-17.3 against its row): "50 instances with every row and column kind".
    /// The instances are drawn by the seed from every kind, six rows and fourteen columns,
    /// and the test asserts each kind over the 50 only ("planted > 0 on the 50 instances").
    /// Per instance, some kinds are missing (the author measured `duplicateDominated` on 49
    /// of 50). Red: the instances without a kind are listed.
    @Test func everyInstanceOfEveryPlantAtOnceHoldsEveryKind() {
        var missing: [String] = []
        for seed in UInt64(0)..<50 {
            let planted = Self.everyPlantInstance(seed)
            let rowKinds = Set(planted.plantedRows.map(\.kind))
            let columnKinds = Set(planted.plantedColumns.map(\.kind))
            for kind in PlantedRowKind.allCases where !rowKinds.contains(kind) { missing.append("seed \(seed): row \(kind.rawValue)") }
            for kind in PlantedColumnKind.everyKind where !columnKinds.contains(kind) { missing.append("seed \(seed): column \(kind.rawValue)") }
        }
        print("PRE-17 review L1: instances missing a kind: \(missing)")
        #expect(missing.isEmpty, "\(missing.count) kinds missing: \(missing)")
    }
}
