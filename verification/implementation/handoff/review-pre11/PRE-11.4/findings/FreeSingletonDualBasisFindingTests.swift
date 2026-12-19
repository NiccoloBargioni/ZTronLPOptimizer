import Testing
@testable import ZTronLPCore

/// Review of PRE-11.4, finding 1. `expandBasis(_:duals:)` rebuilds the duals "as
/// `expandDual` does" (the `full` vector of `expandedBasis`), but it never writes the dual
/// c_j / a_ij of a row that rule P6 removed. A singleton row undone in its walk then reads a
/// reduced cost without that dual and decides a status that the duals `expandDual` returns
/// contradict.
///
///              z    t
///     r0 ≥ 5   1    .          costs 1, 3; z in [0, 5], t free
///     r1 = 4   1    1
///
/// Rules: singleton rows and P6. r0 makes the lower bound of z 5 (bounds [5, 5]); P6 takes t
/// with r1 (q = 3): c_z ← 1 − 3 = −2. Left: z alone, fixed at 5, cost −2.
///
/// expandDual: y_1 = 3; r0 reads d_z = 1 − 3 = −2 < 0 on the lower bound it made: no claim,
/// y_0 = 0. y = (0, 3). So z rests on its own upper bound 5 (d_z ≤ 0 there) and r0 does not
/// bind: z `.atUpper`, the logical of r0 basic.
///
/// expandBasis(_:duals:) reads d_z = 1 − 0 = 1 > 0 (y_1 missing), claims it for r0 and
/// makes z basic with r0's logical `.atLower`: z basic with the reduced cost −2 under the
/// duals returned beside it.
@Suite struct FreeSingletonDualBasisFindingTests {
    @Test func theBasisWithDualsReadsTheDualOfARemovedEquation() {
        let lp = denseLP(
            rows: [[1, 0], [1, 1]], rl: [5, 4], ru: [.infinity, 4], c: [1, 3], xl: [0, -.infinity],
            xu: [5, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.singletonRows, .freeColumnSingletons]))
        #expect(pre.reduced.n == 1 && pre.reduced.m == 0 && pre.reduced.c == [-2])
        let y = pre.expandDual([])
        #expect(y == [0, 3])
        #expect(lp.reducedCosts(forDuals: y)[0] == -2)
        let reducedBasis = Basis(status: [.fixed], basic: [])
        let basis = pre.expandBasis(reducedBasis, duals: [])
        // What the duals of `expandDual` say: z on its upper bound, r0 not binding.
        #expect(basis.status[0] == .atUpper, "z: \(basis.status[0])")
        #expect(basis.status[2] == .basic, "logical of r0: \(basis.status[2])")
    }
}
