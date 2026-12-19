import Testing
@testable import ZTronLPCore

/// Review of PRE-11.4, gap 1: a forcing row recorded after a P6 firing, on a column of the
/// removed equation (the author's "Not checked"). Green on the code; red on
/// `mutants/M2-forcing-reads-without-p6.diff`.
///
///              x    t    w
///     r0 = 4   1    1    .        costs 5, −1, −1
///     r1 ≥ 8   1    .    1        x in [0, 10], t free, w in [0, 2]
///     r2 ≤ 6   1    .    .
///
/// Rules P3, singleton rows, P6. Pass 1: r1 is not forcing (max 12); r2 makes xu = 6;
/// P6 takes t with r0 (q = −1): c_x ← 5 + 1 = 6. Pass 2: r1 is forcing at its lower side
/// (max activity 6 + 2 = 8): x = 6, w = 2. Nothing is left.
///
/// Back: y_0 = −1/1 = −1, before the walk. r1 is undone first: d⁰_x = 5 − (−1) = 6,
/// d⁰_w = −1, y_1 = max(0, 6, −1) = 6. r2: d_x = 5 + 1 − 6 = 0, no claim. y = (−1, 6, 0);
/// d = (0, 0, −7); x = (6, −2, 2), objective 30 + 2 − 2 = 30. Read without y_0 the forcing
/// row would take 5, and d_x = 1 > 0 would be left on the upper bound x rests on.
@Suite struct FreeSingletonDualGapTests {
    @Test func aForcingRowReadsTheDualOfARemovedEquation() {
        let lp = denseLP(
            rows: [[1, 1, 0], [1, 0, 1], [1, 0, 0]], rl: [4, 8, -.infinity], ru: [4, .infinity, 6],
            c: [5, -1, -1], xl: [0, -.infinity, 0], xu: [10, .infinity, 2])
        let pre = Presolve.run(lp, options: .init(rules: [.forcingRows, .singletonRows, .freeColumnSingletons]))
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0)
        let x = pre.expandPrimal([])
        let y = pre.expandDual([])
        #expect(x == [6, -2, 2], "x = \(x)")
        #expect(y == [-1, 6, 0], "y = \(y)")
        #expect(lp.reducedCosts(forDuals: y)[0..<3] == [0, 0, -7])
        #expect(optimalityViolation(lp, x: x, y: y) == 0)
    }
}
