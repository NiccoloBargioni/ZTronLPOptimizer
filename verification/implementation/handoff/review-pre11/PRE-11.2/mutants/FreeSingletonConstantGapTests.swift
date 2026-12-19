import Testing
@testable import ZTronLPCore

/// Review of PRE-11.2, gap G1: the header says the constant is one fused operation,
/// `fl(c0 + q·b)`. No test of the step sees the difference from two roundings,
/// `c0 + fl(q·b)` (mutant `mutants/M1-constant-two-roundings.diff`): every hand model has
/// dyadic numbers or c0 = 0.
///
///     min t + 3    3t = 5    t free
///
/// q = fl(1/3); the fused constant is 0x1.2aaaaaaaaaaabp+2 (also the double nearest the exact
/// 3 + 5/3 = 14/3); two roundings give 0x1.2aaaaaaaaaaaap+2, one unit below.
@Suite struct FreeSingletonConstantGapTests {
    @Test func theConstantIsOneFusedOperation() {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [3])
        let lp = CompiledLP(a: a, c: [1], c0: 3, xl: [-.infinity], xu: [.infinity], rl: [5], ru: [5])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.statistics.fired(.freeColumnSingletons) == 1)
        #expect(pre.reduced.c0 == 0x1.2aaaaaaaaaaabp+2, "\(pre.reduced.c0.debugDescription)")
    }
}
