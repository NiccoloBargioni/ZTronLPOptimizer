import Testing
import ZTronLPCore

/// Probe (review of PRE-11.5): the two paths the author reasoned and did not test.
@Suite("PRE-11.5 review probe, paths")
struct FreeSingletonUntestedPathsProbe {
    /// A fixed slack of the same row (P5) taken before the singleton.
    @Test func aFixedSlackBeforeTheSingleton() {
        let lp = denseLP(rows: [[1, 1]], rl: [4], ru: [4], c: [0, 1], xl: [1, -.infinity], xu: [1, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns, .freeColumnSingletons]))
        print("fixed slack: fired P5 \(pre.statistics.fired(.slackColumns)) P6 \(pre.statistics.fired(.freeColumnSingletons)) reduced n \(pre.reduced.n) m \(pre.reduced.m)")
        let rb = Basis.allLogical(for: pre.reduced)
        for b in [pre.expandBasis(rb), pre.expandBasis(rb, duals: [Double](repeating: 0, count: pre.reduced.m))] {
            print("  \(b.status)")
            #expect(b.status.filter { $0 == .basic }.count == lp.m && b.basic.count == lp.m)
        }
    }

    /// A singleton row on the singleton column that tightened nothing.
    @Test func aSingletonRowThatTightenedNothing() {
        let lp = denseLP(rows: [[2, 0], [1, 1]], rl: [-.infinity, 3], ru: [.infinity, 3], c: [1, 2], xl: [-.infinity, 0], xu: [.infinity, 4])
        let pre = Presolve.run(lp, options: .init(rules: [.singletonRows, .freeColumnSingletons]))
        print("no-tighten row: fired SR \(pre.statistics.fired(.singletonRows)) P6 \(pre.statistics.fired(.freeColumnSingletons)) reduced n \(pre.reduced.n) m \(pre.reduced.m)")
        let rb = Basis.allLogical(for: pre.reduced)
        for b in [pre.expandBasis(rb), pre.expandBasis(rb, duals: [Double](repeating: 0, count: pre.reduced.m))] {
            print("  \(b.status)")
            #expect(b.status.filter { $0 == .basic }.count == lp.m && b.basic.count == lp.m)
        }
    }
}
