import Testing
@testable import ZTronLPCore

/// Review of PRE-11.4, finding 2 (wording). The header of
/// `PresolveRules+FreeColumnSingletons.swift` says: "In doubles the singleton's reduced cost
/// c_j − a·fl(c_j/a) is the rounding of the quotient, at most 2⁻⁵³·|c_j|". Computed in
/// doubles (`reducedCosts(forDuals:)`, `singletonClaim`) the product a·fl(c_j/a) rounds as
/// well, and the value can reach 2⁻⁵²·|c_j|: here c_j = 0.5142922361015265,
/// a = 0.5124309363887909, d_j = −1.1102230246251565e-16, 1.94 × 2⁻⁵³·|c_j|.
@Suite struct FreeSingletonDualRoundingWordingTests {
    @Test func theSingletonsReducedCostIsWithinTheStatedRounding() {
        let cost = 0.5142922361015265
        let a = 0.5124309363887909
        let lp = denseLP(rows: [[a]], rl: [1], ru: [1], c: [cost], xl: [-.infinity], xu: [.infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0)
        let y = pre.expandDual([])
        #expect(y == [cost / a])
        let d = lp.reducedCosts(forDuals: y)[0]
        #expect(Swift.abs(d) <= 0x1p-53 * Swift.abs(cost), "d = \(d), bound \(0x1p-53 * Swift.abs(cost))")
    }
}
