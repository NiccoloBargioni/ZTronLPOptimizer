// PRE-11.1 review, finding F1 (medium): `freeSingletonEntry(column:)` accepts an entry whose
// quotient overflows. The rule then divides by it (PRE-11.2: c_k − c_j·a_ik/a_ij, c0 + c_j·b/a_ij;
// PRE-11.4: y_i = c_j/a_ij), and those are +∞ in doubles although every datum is finite.
// Fails on the code as it stands.

import Testing
@testable import ZTronLPCore

@Suite struct PRE111FindingTests {
    /// 1e-300·t + x = 1, t free with cost 1e10, x in [0, 1]. Every number is finite; c_t/a = 1e310.
    @Test func aRecognisedSingletonHasFiniteQuotients() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [1e-300, 1e10])
        let lp = CompiledLP(a: a, c: [1e10, 1], xl: [-.infinity, 0], xu: [.infinity, 1], rl: [1], ru: [1])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
        let entry = workspace.freeSingletonEntry(column: 0)
        let cost = workspace.c[0]
        let dual = entry.map { cost / $0.coefficient }                         // y_i of PRE-11.4
        let transfer = entry.map { cost * 1e10 / $0.coefficient }               // c_j·a_ik/a_ij of PRE-11.2
        let constant = entry.map { cost * workspace.rl[$0.row] / $0.coefficient } // c_j·b/a_ij of PRE-11.2
        // What should hold: a column the rule takes is one it can divide by.
        #expect(entry == nil || (dual!.isFinite && transfer!.isFinite && constant!.isFinite),
                "entry \(String(describing: entry)), y = \(String(describing: dual)), transfer = \(String(describing: transfer)), c0 += \(String(describing: constant))")
    }
    /// Finding F2 (low, wording): the header says a row a slack widened "is an equation only
    /// where the slack had one value ... otherwise its bounds differ". s + t = 1, s in
    /// [0, 1e-20] with cost 0 (a slack with a range), t free: P5 widens rl to fl(1 − 1e-20) = 1
    /// and ru to 1 − 0 = 1, the bounds are equal and P6 takes t. The test states the header's
    /// sentence; it fails because the slack's range is below an ulp of the bound.
    @Test func aRowASlackWithARangeWidenedIsARange() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [1], c: [0, 1], xl: [0, -inf], xu: [1e-20, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns, .freeColumnSingletons]))
        #expect(workspace.slackColumns() == nil)
        #expect(!workspace.columnActive[0])
        #expect(workspace.rl[0] != workspace.ru[0],
                "rl \(workspace.rl[0]), ru \(workspace.ru[0]), rlRounding \(workspace.rlRounding[0]), free singleton \(workspace.isFreeSingleton(column: 1))")
    }
}
