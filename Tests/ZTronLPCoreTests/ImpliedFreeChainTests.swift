// Rule P6 on chains of implied free columns: what a step misses is measured and carried
// (`ImpliedFreeLoad`), the repair of `aChainOfImpliedFreeColumnsKeepsItsFirstBound`
// (`PresolveGrowthRepairFindingTests`). Here: that no sound step is given up for it.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct ImpliedFreeChainTests {
    /// Rows `x_i = ratio·x_{i+1} + shift`, i = 0..<links, with the given bounds, and the last
    /// column beside z in `x_links + z ≤ 3`, 0 ≤ z ≤ 10; minimize x_0 − z.
    static func chain(ratio: Double, shift: Double, lower: [Double], upper: [Double]) -> CompiledLP {
        let t = lower.count - 1
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<t { entries += [(i, i, 1), (i, i + 1, -ratio)] }
        entries += [(t, t, 1), (t, t + 1, 1)]
        let c = [1.0] + [Double](repeating: 0, count: t) + [-1.0]
        let side = [Double](repeating: shift, count: t)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: t + 1, cols: t + 2, entries), c: c, c0: 0, sense: .minimize,
            xl: lower + [0], xu: upper + [10], rl: side + [-.infinity], ru: side + [lower[t] + 2], integerColumns: [])
    }

    /// The healthy case: twelve links of ratio 10 whose bounds are implied exactly. The first
    /// column moves by 1e12 per unit of the last one, and every link is taken all the same:
    /// a growth of any size times a miss of 0 is 0 (`exact_steps_are_kept`).
    @Test(arguments: [3, 12]) func aChainWithExactlyImpliedBoundsIsTakenWhole(links: Int) throws {
        let lower = [Double](repeating: 1, count: links + 1)
        var upper = [Double](repeating: 2, count: links + 1)
        for i in (0..<links).reversed() { upper[i] = 10 * upper[i + 1] - 9 }
        let lp = Self.chain(ratio: 10, shift: -9, lower: lower, upper: upper)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.freeColumnSingletons) == links)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("no optimum: \(pre.outcome)")
            return
        }
        let back = pre.expandPrimal(point)
        #expect(back[0] == 1 && lp.maxViolation(at: back).bounds == 0 && lp.maxViolation(at: back).rows == 0)
    }

    /// The healthy case, with misses: 1e-12 at every one of five links of ratio 10, which make
    /// 1.1e-8 at the first column. All five are taken, as before the repair.
    @Test func aChainWhoseMissesStayWithinTheToleranceIsTakenWhole() throws {
        let links = 5
        var lower = [Double](repeating: 1, count: links + 1)
        var upper = [Double](repeating: 2, count: links + 1)
        for i in (0..<links).reversed() { (lower[i], upper[i]) = (10 * lower[i + 1] - 9 + 1e-12, 10 * upper[i + 1] - 9) }
        let lp = Self.chain(ratio: 10, shift: -9, lower: lower, upper: upper)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.freeColumnSingletons) == links)
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else {
            Issue.record("no optimum: \(pre.outcome)")
            return
        }
        #expect(lp.maxViolation(at: pre.expandPrimal(point)).bounds <= 1e-7)
    }

    /// The healthy case, one side: x_1 can miss its UPPER bound by 9e-8, and x_0, which moves
    /// up with it, has no upper bound. Nothing is behind x_1 on that side, so both leave.
    @Test func aMissOnTheSideThatPushesNoBoundRefusesNothing() throws {
        let lp = Self.chain(ratio: 10, shift: -9, lower: [1, 1, 1], upper: [.infinity, 11 - 0.9e-7, 2])
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.freeColumnSingletons) == 2)
        // The same miss on the lower side is the first column's, ten times over.
        let other = Self.chain(ratio: 10, shift: -9, lower: [1 + 0.9e-6, 1 + 0.9e-7, 1], upper: [.infinity, 11, 2])
        #expect(Presolve.run(other).statistics.fired(.freeColumnSingletons) == 1)
        // … and is nothing where the first column has no lower bound.
        let free = Self.chain(ratio: 10, shift: -9, lower: [-.infinity, 1 + 0.9e-7, 1], upper: [1e6, 11, 2])
        #expect(Presolve.run(free).statistics.fired(.freeColumnSingletons) == 2)
    }

    /// The healthy case, large bounds: ten links x_i = x_{i+1} + 0.1 beside 3e8, where a unit
    /// in the last place is 6e-8 and every bound is the implied one rounded. The misses are the
    /// rounding of the data, 1e-16 of the bounds, and refuse nothing.
    @Test func roundingBesideLargeBoundsRefusesNothing() throws {
        let links = 10
        var lower = [Double](repeating: 3e8 + 0.3, count: links + 1)
        var upper = [Double](repeating: 3e8 + 7.7, count: links + 1)
        for i in (0..<links).reversed() { (lower[i], upper[i]) = (lower[i + 1] + 0.1, upper[i + 1] + 0.1) }
        let pre = Presolve.run(Self.chain(ratio: 1, shift: 0.1, lower: lower, upper: upper))
        #expect(pre.statistics.fired(.freeColumnSingletons) == links)
    }

    /// The defect in its other form: two columns of one row leave later, each 9e-8 below its
    /// bound, and the first column is 1.8e-7 below its own. The account keeps the larger of
    /// the two, so both are taken and the check at the end sees the sum: the run is made
    /// again with free columns only (`two_partners_add_up` in `SingletonReach.lean`).
    @Test func twoMissesThatAddUpAreSeenAtTheEnd() throws {
        // x_0 = x_1 + x_2, x_1 = y_1, x_2 = y_2, y_1 + y_2 + z ≤ 3; minimize x_0 − z.
        let e = 0.9e-7
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 4, cols: 6, [
                (0, 0, 1), (0, 1, -1), (0, 2, -1), (1, 1, 1), (1, 3, -1), (2, 2, 1), (2, 4, -1),
                (3, 3, 1), (3, 4, 1), (3, 5, 1),
            ]), c: [1, 0, 0, 0, 0, -1], c0: 0, sense: .minimize,
            xl: [2 * e, e, e, 0, 0, 0], xu: [2, 1, 1, 1, 1, 10], rl: [0, 0, 0, -.infinity], ru: [0, 0, 0, 3],
            integerColumns: [])
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(first.runPasses(stop: { false }) == nil)
        #expect(first.statistics.fired(.freeColumnSingletons) == 3 && !first.impliedFreePromisesHold())
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.freeColumnSingletons) == 0)
        // The point the first run gave back: every kept column at 0.
        let lost = first.assemble().expandPrimal([Double](repeating: 0, count: first.columnActive.filter { $0 }.count))
        #expect(lp.maxViolation(at: lost).bounds > 1.7e-7)
    }

    /// The measure: `excess` is not below the exact number and at most a few units in the last
    /// place of its terms above it, and 0 where the bound is met exactly.
    @Test func theExcessIsRoundedUp() {
        #expect(PresolveWorkspace.excess(rhs: -9, rest: -10, coefficient: 1, bound: 1, above: false) == 0)
        #expect(PresolveWorkspace.excess(rhs: -9, rest: -20, coefficient: 1, bound: 11, above: true) == 0)
        #expect(PresolveWorkspace.excess(rhs: 3, rest: 1, coefficient: -2, bound: -1, above: true) == 0)
        #expect(PresolveWorkspace.excess(rhs: .infinity, rest: .infinity, coefficient: 1, bound: 1, above: true) == .infinity)
        var g = SeededGenerator(seed: 1223)
        for _ in 0..<20_000 {
            let a = (g.chance(0.5) ? 1 : -1) * pow2(g.integer(in: -8...8)) * g.uniform(in: 1...2)
            let rest = g.uniform(in: -1e3...1e3), rhs = g.uniform(in: -1e3...1e3)
            let near = (rhs - rest) / a
            let bound = near + (g.chance(0.5) ? 0 : g.uniform(in: -1e-7...1e-7))
            // (rhs − rest) − a·bound in four exact parts.
            var exact = ExactParts()
            exact.add(rhs); exact.add(-rest); exact.add(product: -a, bound)
            let sign = exact.sign * (a > 0 ? 1 : -1)
            for above in [false, true] {
                let e = PresolveWorkspace.excess(rhs: rhs, rest: rest, coefficient: a, bound: bound, above: above)
                let beyond = above ? sign > 0 : sign < 0
                #expect(!beyond || e > 0)
                #expect(e >= (beyond ? exact.magnitude / a.magnitude : 0) * (1 - 1e-15))
                #expect(e <= (beyond ? exact.magnitude / a.magnitude : 0) + 16 * (rhs.magnitude + rest.magnitude).ulp / a.magnitude)
            }
        }
    }

    private func pow2(_ k: Int) -> Double { Double(sign: .plus, exponent: k, significand: 1) }

    /// A sum of doubles kept as doubles that do not overlap, so that its sign is exact.
    struct ExactParts {
        var parts: [Double] = []
        /// Adds `a·b`, both parts of the product.
        mutating func add(product a: Double, _ b: Double) {
            let p = a * b
            add(p)
            add((-p).addingProduct(a, b))
        }
        mutating func add(_ value: Double) {
            var q = value
            var kept: [Double] = []
            for p in parts {
                let s = q + p, b = s - q
                let e = (q - (s - b)) + (p - b)
                if e != 0 { kept.append(e) }
                q = s
            }
            if q != 0 { kept.append(q) }
            parts = kept
        }
        var sign: Double { parts.last.map { $0 > 0 ? 1 : -1 } ?? 0 }
        var magnitude: Double { abs(parts.reduce(0, +)) }
    }
}
