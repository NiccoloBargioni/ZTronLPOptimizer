// Findings of the author of group PRB-01 (probing), kept as bare failing tests. Nothing is
// repaired. Each comment says what fails and by how much, as measured on the tree of the
// group's sixth step.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct ProbingFindingTests {
    typealias Rules = Presolve.Options.Rules

    /// The propagator's promise (§8.2: it never excludes a point the incumbent rule admits)
    /// is about the problem the propagator stands on. Probing stands on the working
    /// problem, where a substituted column has left the rows: its magnitude, which the
    /// incumbent rule of §4.1 counts in a row's allowance (r·Σ |a·x|) on the model as given,
    /// is gone, and only the absolute part of the allowance is left.
    ///
    /// `0.1·c + x + y ≥ 3e9 + 2 + 1e-5` with c fixed at 3e10 and x, y binary. At (3e10, 1, 1)
    /// the row is missed by about 1e-5; on the model as given the rule allows it about
    /// 1e-7 + 2.2e-12·3e9 = 6.7e-3. The fixed-column rule leaves `x + y ≥ 2.00001`, and the
    /// base propagation of probing calls that infeasible. The run without `.probing` hands
    /// on a reduced problem. (An engine on that reduced problem, held to 1e-7, finds no
    /// point either: the loss is the substitution's, and probing is where the presolve
    /// itself says "infeasible".)
    @Test func probingDoesNotCallInfeasibleWhatTheRunWithoutItHandsOn() {
        let lp = denseLP(
            rows: [[0.1, 1, 1]], rl: [3e9 + 2 + 1e-5], ru: [inf], c: [0, 0, 0],
            xl: [3e10, 0, 0], xu: [3e10, 1, 1], integer: [1, 2])
        let without = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns]))
        let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        let miss = lp.rl[0] - lp.rowActivity([3e10, 1, 1])[0]
        print(
            "PRB-01 finding: without .probing \(without.outcome), reduced rl \(without.reduced.rl);",
            "with .probing \(with.outcome); the row is missed by \(miss) at (3e10, 1, 1)")
        #expect(without.outcome == .reduced)
        #expect(with.outcome == without.outcome, "with .probing: \(with.outcome)")
    }
}
