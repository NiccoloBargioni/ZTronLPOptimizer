// The dual that rounding leaves on a basic row, in the measure of a solve's answer (specification
// v0.2 §13.1, defense D1; `MeasuredAnswer.takeBack`, 3). Found on 2026-12-23 when the repair of
// group DEF-01 was merged: on node LPs with nearly parallel rows a right answer was called wrong
// for such a dual, solved again, and replaced by a worse answer or by none. Here the measure; the
// solves are in `CertifiedPostsolveNodeTests` (ZTronLPBranchAndBoundTests), where the models are.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct CertifiedPostsolveBasicRowTests {
    /// min 2·x₀ + c₁·x₁ with x₀ + x₁ >= 1, and with (x₀ + x₁)/1000 >= −1, which is loose.
    private func problem(secondCost: Double = 3) -> CompiledLP {
        denseLP(c: [2, secondCost], rows: [[1, 1], [1e-3, 1e-3]], rl: [1, -1], ru: [.infinity, .infinity])
    }

    /// What its point (1, 0) violates with the multipliers 2 and `dual`: 2 and 0 prove it for
    /// c₁ >= 2. Column 0 is allowed 4e-7: a dual of 4e-4 on the loose row.
    private func measured(
        dual: Double, secondCost: Double = 3, status: [BasisStatus] = [.basic, .atLower, .atLower, .basic],
        quotients: PostsolveQuotients? = PostsolveQuotients()
    ) -> OptimalityViolation? {
        let lp = problem(secondCost: secondCost)
        let y = [2, dual]
        return lp.optimalityViolation(
            x: [1, 0], y: y, d: lp.reducedCosts(forDuals: y), status: status, tolerances: .default, quotients: quotients)
    }

    /// Healthy: what rounding left on the loose row is nothing to the columns.
    @Test(arguments: [3.7e-6, -3.7e-6, 1.6e-4, -1.6e-4, 3.9e-4, -3.9e-4])
    func aRoundedDualOnABasicRowIsNoViolation(_ dual: Double) {
        #expect(measured(dual: dual) == nil)
        #expect(measured(dual: dual, quotients: nil) == OptimalityViolation(complementarity: abs(dual)))
    }

    /// Wrong: the same row with a dual that one of its columns notices.
    @Test(arguments: [4.1e-4, -4.1e-4, 0.5, -0.5, 2, -2])
    func aDualThatIsWorthSomethingToAColumnIsFound(_ dual: Double) {
        #expect(measured(dual: dual)?.complementarity == abs(dual))
    }

    /// Wrong: the statuses say that the row rests on its bound, and it does not.
    @Test func aLooseRowThatIsNotBasicKeepsItsDual() {
        let status: [BasisStatus] = [.basic, .atLower, .basic, .atLower]
        #expect(measured(dual: 3.7e-6, status: status) == OptimalityViolation(complementarity: 3.7e-6))
        #expect(measured(dual: -3.7e-6, status: status) == OptimalityViolation(dual: 3.7e-6, complementarity: 3.7e-6))
    }

    /// Wrong: column 1 is cheaper than the multipliers say by 6e-7, and the loose row's dual pays
    /// half of that. Taken off the row it shows where it is: 6e-7 on the column.
    @Test func whatTheDualOfALooseRowHidesOnAColumnIsFoundThere() throws {
        let found = try #require(measured(dual: -3e-4, secondCost: 2 - 6e-7))
        #expect(abs(found.dual - 6e-7) < 1e-12 && found.complementarity == found.dual && found.primal == 0)
        #expect(measured(dual: -3e-4, secondCost: 2 - 2e-7) == nil)
    }

    /// Beside an "unbounded" that nothing proves, a near answer is refused where one of its duals
    /// leans on a side that is not there. The rounding on the loose row does not count, and a
    /// dual that a column notices does.
    @Test(arguments: [(3.7e-6, false), (3.9e-4, false), (4.1e-4, true), (0.5, true)])
    func onlyADualThatIsWorthSomethingLeavesUnboundedOpen(_ size: Double, isOpen: Bool) {
        let lp = problem()
        let y = [2, -size]
        #expect(lp.leavesUnboundedOpen(x: [1, 0], y: y, d: lp.reducedCosts(forDuals: y), tolerances: .default) == isOpen)
    }

    /// Exactly the answers pass that hold with multipliers of 0 on their loose basic rows, measured
    /// afresh and as they stand, where no column has more of such a dual than its allowance.
    @Test func whatPassesHoldsWithTheMultipliersThatAreZeroOnBasicRows() async throws {
        var passed = 0
        var found = 0
        for seed in 0..<150 as Range<UInt64> {
            let lp = CertifiedPostsolveRepair.looseSingletonRows(seed: seed, coefficient: 0.01, cost: 10)
            let answer = try await Simplex(.dual, presolve: false).solve(lp)
            let exact = try #require(CertifiedPostsolveRepair.pair(answer, on: lp))
            #expect(CertifiedPostsolveRepair.measure(exact, on: lp) == nil, "seed \(seed)")
            var random = CertifiedPostsolveRepair.Random(seed)
            for _ in 0..<20 {
                var rounded = exact
                for i in 0..<lp.m where exact.status[lp.n + i] == .basic && random.unit() < 0.3 {
                    var size = 1e-8
                    for _ in 0..<random.whole(0...6) { size *= 10 }
                    rounded.y[i] = (random.unit() < 0.5 ? -1 : 1) * size * random.unit()
                }
                rounded.d = lp.reducedCosts(forDuals: rounded.y)
                let terms = MeasuredAnswer(
                    of: lp, x: rounded.x, y: rounded.y, d: rounded.d, status: rounded.status, tolerances: .default)
                var withZeros = rounded
                var isNothingToTheColumns = true
                for i in 0..<lp.m where rounded.status[lp.n + i] == .basic && terms.violation(ofRow: i).complementarity > 0 {
                    withZeros.y[i] = 0
                    for p in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
                        let allowed = 1e-7 * Swift.max(1, terms.columnTerms[Int(lp.aT.rowIndex[p])])
                        if abs(lp.aT.values[p] * rounded.y[i]) > allowed { isNothingToTheColumns = false }
                    }
                }
                withZeros.d = lp.reducedCosts(forDuals: withZeros.y)
                let holds = CertifiedPostsolveRepair.measure(withZeros, on: lp) == nil
                let passes = CertifiedPostsolveRepair.measure(rounded, on: lp, PostsolveQuotients()) == nil
                #expect(passes == (holds && isNothingToTheColumns), "seed \(seed)")
                if passes { passed += 1 } else { found += 1 }
            }
        }
        #expect(passed >= 300 && found >= 300, "\(passed) passed, \(found) found")
    }
}
