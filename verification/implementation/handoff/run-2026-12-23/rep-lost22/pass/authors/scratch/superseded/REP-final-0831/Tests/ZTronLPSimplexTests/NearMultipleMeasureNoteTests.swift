// What the measure of finding B of the closing review of group PRE-15 counts, and what the measure
// of an answer (step DEF-01.2) makes of the same reduced costs. Measured by the session on
// 2026-12-25, beside the repair of finding C (§13.17 item 104 (f)); confirmations, green.
//
// The review held the reduced cost of a near multiple that rule P8 fixed to the dual feasibility
// tolerance as a number, 1e-7. The measure of an answer (`CompiledLP.optimalityViolation`) holds a
// reduced cost to that tolerance times max(1, t), t being |c_k| plus the sum of |a_ik·y_i|. A near
// multiple has `|r_i| ≤ 1e-10·|a_ik|`, so what it adds to its reduced cost, `Σ r_i·y_i`, is at most
// 1e-10·t: a thousandth of that allowance, whatever the duals are. What the allowance is worth in
// the objective is another matter: the row tolerances times the duals, which is much where the
// duals are large.
//
// Since 2026-12-25 (§13.17 item 106) options that name no reading leave a near multiple to the
// engine. Both tests name the reading they measured, `.acceptedInsideRange`, where they ran "by
// the default" until then; their numbers are as they were.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPSimplex

private let delta = 9e-11

@Suite struct NearMultipleMeasureNoteTests {
    /// The model of `ReviewPRE15GroupFindingTests.aNearMultipleFixedThroughTheRangeKeepsTheSignOfItsReducedCost`
    /// through the simplex. The answer is the presolve's point (1, 0, 1); the near multiple is at 0
    /// with a reduced cost of −9.0e-7 and −9.0e-3, below −1e-7, which is the finding. The same
    /// answer was measured after its postsolve (step DEF-01.3) and holds by that measure, and the
    /// reduced cost is within a thousandth of what that measure allows it: 2.0e-3 and 20.
    @Test(arguments: [-1e4, -1e8], [Simplex.Method.dual, .primal])
    func byTheMeasureOfAnAnswerTheFixedNearMultipleHolds(_ costOfM: Double, _ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [1, 1 + 1e-9, costOfM], rows: [[1, 1, 1], [1, 1 + delta, 0]], rl: [2, 1], ru: [2, 1], xl: [0, 0, 0],
            xu: [inf, 10, inf])
        var strategy = Simplex(method)
        strategy.presolveOptions.nearDuplicateColumns = .acceptedInsideRange
        let answer = try await strategy.solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        let x = try #require(answer.primal), y = try #require(answer.dual)
        var cost = lp.c[1]
        var terms = Swift.abs(cost)
        for p in lp.a.range(ofColumn: 1) {
            let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
            cost -= part
            terms += Swift.abs(part)
        }
        let allowance = Tolerances.default.dualFeasibility * Swift.max(1, terms)
        print("NEARMEASURE c_m \(costOfM), \(method): point \(x), reduced cost \(cost) of terms \(terms), allowance \(allowance), "
            + "\(answer.postsolveChecks) check(s), found \(String(describing: answer.postsolveViolation))")
        // The finding, as the review measured it.
        #expect(x[1] == 0 && cost < -Tolerances.default.dualFeasibility, "\(x), \(cost)")
        // The measure of an answer.
        #expect(answer.postsolveChecks == 1 && answer.postsolveViolation == nil, "\(String(describing: answer.postsolveViolation))")
        #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil)
        #expect(Swift.abs(cost) <= 1e-3 * allowance, "\(cost) against \(allowance)")
    }

    /// The first slice of the wide planted LPs of `WithinTheCheckTests.theWidePlantedModelsKeepTheirOptima`
    /// (255 of the 1,995; rows and columns over 4, 6 and 8 decades), each solved three ways: with the
    /// near multiples taken inside their range (`nearDuplicateColumns == .acceptedInsideRange`, the
    /// default when this was measured), with the near multiples left to the engine
    /// (`nearDuplicateColumns == .left`), and without presolve. Counted by the review's reading
    /// (`costsOnNoBound`: a reduced cost beyond
    /// 1e-7 and the rounding of its own sum on a bound that its column is not on): 30 on 23 models,
    /// 31 on 24 and 36 on 23. On the whole family (a run of four ways, kept in
    /// `handoff/run-2026-12-23/pre15c/reach-probe.log`): 249 on 174 of 1,986 optima, 249 on 173 of
    /// 1,986, 251 on 173 of 1,964, and 234 on 173 of 1,984 with rule P8 out of the rules. So what that
    /// reading counts on these problems is not the rule's: it is as much without the rule and
    /// without presolve.
    ///
    /// Against the allowance of the measure of an answer, 1e-7 times max(1, the sizes of the
    /// column's terms): of the 30 of the first way 7 are beyond it, the largest 371 times, and of
    /// the 36 without presolve 16, the largest 18,014 times. Those are the engine's duals over 8
    /// decades (§13.17 items 84 and 95), not the rule's either: ten optima of the slice carry in
    /// `postsolveViolation` what the answer of the reduced problem missed already, and none of
    /// them is solved a second time for it.
    ///
    /// The comparisons allow 3 either way: the dense solve of the system library is not the same
    /// to the last bit in every process (§13.17 item 77 (i)).
    ///
    /// (Since 2026-12-28 all 255 are optimal in each of the three ways, where 253, 253 and 250 were: a
    /// solve that ends without an answer asks for one once more, `Simplex.provedAnswer` and
    /// `Simplex.orWithoutPresolve`. With the answers that are new the reading counts 31 on 24 models, 32
    /// on 25 and 39 on 26, and 8, 8 and 17 are beyond the allowance; it was 30 on 23, 31 on 24 and 36 on
    /// 23, and 7, 7 and 16.)
    @Test func whatTheReviewsReadingCountsOnWideProblemsIsNotTheRules() async throws {
        var seen: [(optimal: Int, models: Int, costs: Int, beyond: Int)] = []
        var carried = 0, solvedAgain = 0
        for way in 0..<3 {
            var strategy = way == 2 ? Simplex(.dual, presolve: false) : Simplex()
            if way == 0 { strategy.presolveOptions.nearDuplicateColumns = .acceptedInsideRange }
            if way == 1 { strategy.presolveOptions.nearDuplicateColumns = .left }
            var optimal = 0, models = 0, costs = 0, beyond = 0
            for k in 0..<3334 where (k / 5) % 5 >= 2 && (k / 25) % 8 == 0 {
                let lp = ReviewDEF01Group.healthy(k).lp
                let answer = try await strategy.solve(lp, context: SolveContext())
                guard answer.status == .optimal, let x = answer.primal, let given = answer.dual else { continue }
                optimal += 1
                if way == 0, answer.postsolveViolation != nil { carried += 1 }
                if way == 0 { solvedAgain += answer.postsolveRepairs }
                let named = NearMultipleRepairSimplexTests.costsOnNoBound(lp, x: x, y: given)
                guard named > 0 else { continue }
                models += 1
                costs += named
                // The same reduced costs, held against the allowance of the measure of an answer.
                let y = given.map { lp.sense == .maximize ? -$0 : $0 }
                for j in 0..<lp.n {
                    var cost = lp.c[j]
                    var terms = Swift.abs(cost)
                    for p in lp.a.range(ofColumn: j) {
                        let part = lp.a.values[p] * y[Int(lp.a.rowIndex[p])]
                        cost -= part
                        terms += Swift.abs(part)
                    }
                    guard Swift.abs(cost) > Swift.max(1e-7, 64 * terms.ulp) else { continue }
                    let bound = cost > 0 ? lp.xl[j] : lp.xu[j]
                    if bound.isFinite && Swift.abs(x[j] - bound) <= 1e-9 * Swift.max(1, Swift.abs(bound)) { continue }
                    if Swift.abs(cost) > Tolerances.default.dualFeasibility * Swift.max(1, terms) { beyond += 1 }
                }
            }
            seen.append((optimal, models, costs, beyond))
        }
        print("NEARMEASURE the first slice, near multiples taken inside their range, left, without presolve: \(seen); "
            + "\(carried) optima carry a miss of the reduced answer, \(solvedAgain) solved a second time")
        #expect(seen[0].optimal == 255 && seen[1].optimal == 255, "\(seen)")
        #expect(Swift.abs(seen[0].costs - 31) <= 3 && Swift.abs(seen[0].models - 24) <= 3, "\(seen[0])")
        #expect(Swift.abs(seen[1].costs - 32) <= 3 && Swift.abs(seen[1].models - 25) <= 3, "\(seen[1])")
        #expect(Swift.abs(seen[2].costs - 39) <= 3 && Swift.abs(seen[2].models - 26) <= 3, "\(seen[2])")
        // As many with the near multiples left, and no fewer without presolve.
        #expect(Swift.abs(seen[1].costs - seen[0].costs) <= 3 && seen[2].costs >= seen[0].costs - 3, "\(seen)")
        // Beyond the allowance of the measure of an answer: the engine's, with the rule and without.
        #expect(Swift.abs(seen[0].beyond - 8) <= 3 && Swift.abs(seen[1].beyond - seen[0].beyond) <= 3, "\(seen)")
        #expect(Swift.abs(seen[2].beyond - 17) <= 3, "\(seen[2])")
        #expect(Swift.abs(carried - 10) <= 3 && solvedAgain == 0, "\(carried), \(solvedAgain)")
    }
}
