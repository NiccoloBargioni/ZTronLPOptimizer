import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// Met by the sixth repair pass of the search (2026-12-24) in runs with four workers, older than that pass and
/// left open: red until the search holds what the test says.
@Suite struct SearchRepair6OwedFindingTests {
    /// What the search holds after one leaf of `ReviewTRE02Group.edgeCycle(26)`, the child x_6 = 1 of the node
    /// x_1 = 0, x_3 = 1 (columns from 1 on), if it holds an incumbent worth `known` when the leaf arrives.
    static func bestAfterTheLeaf(known: Double?, options: SearchOptions) async throws -> Double {
        let model = ReviewTRE02Group.edgeCycle(26).lp
        let engine = Simplex(.dual)
        let lp = BranchAndBound(engine: engine).rootPresolve(model, tolerances: engine.searchTolerances).reduced
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        func fixed(_ column: Int32, _ value: Double) -> BoundChange { BoundChange(column: column, lower: value, upper: value) }
        let above = try await rig.search.process(
            NodePropagationTests.node([fixed(0, 0), fixed(2, 1)], id: 1), worker: &worker, gate: &gate, scratch: &scratch)
        let child = try #require(above.children.first { $0.branch?.column == 5 && $0.branch?.up == true })
        if let known {
            let point = [1, 1, 0, 1, 0, 0, 0.029858688318822317, 0, 0.00746467208346574]
            #expect(await rig.search.offer(objective: known, x: point, node: 2, source: "the test"))
        }
        let leaf = Node(
            id: 3, changes: child.changes, bound: child.bound, depth: child.depth, estimate: child.estimate,
            parentState: child.parentState, branch: child.branch, attempt: 0)
        _ = try await rig.search.process(leaf, worker: &worker, gate: &gate, scratch: &scratch)
        return await rig.tree.incumbent.objective
    }

    /// The leaf has a point worth -26.4 that the final check takes, and the search with it, where the leaf
    /// arrives before any incumbent. Where the search holds -24.1 already, the reduced-cost fixing at
    /// that cutoff sets x_4 = 1 and x_5 = 0, both rightly; every integer column of the leaf is then fixed,
    /// nothing is left to pay the 1.5e-6 a side is short of, its whole solve is infeasible, and the leaf is
    /// closed: the worse point keeps the better one out. It is the cause of the finding the pass repaired, with
    /// bounds of another source, and needs none of the options. Which one arrives first is a matter of the
    /// order: with four workers the search with `nodePropagation` alone ends at -24.1 in 17 of 300 runs.
    @Test(arguments: [SearchOptions.none, SearchOptions(nodePropagation: true)])
    func anIncumbentKeepsNoBetterPointOut(_ options: SearchOptions) async throws {
        let first = try await Self.bestAfterTheLeaf(known: nil, options: options)
        try #require(abs(first + 26.4) < 1e-6, "the premise: \(first)")
        let second = try await Self.bestAfterTheLeaf(known: -24.1, options: options)
        #expect(abs(second + 26.4) < 1e-6, "\(second)")
    }
}
