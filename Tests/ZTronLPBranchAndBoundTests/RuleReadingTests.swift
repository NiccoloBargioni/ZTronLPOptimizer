import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The parts of the repair of finding F1 of the closing review of group TRE-01 (`RuleReading.swift`):
// where the sides stand for the rule for incumbents, which parts of a search are kept open for it, and
// the second search. What they do for an answer is in `AdmittedOptimumTests.swift`.

private enum SmallestNode {
    /// The smallest model with a node to ask about: x0 whole and x1 not, both in 0...1, x1 to be least,
    /// x0 + x1 ≥ 1 + `by`. No point meets the node x0 ≤ 0 where `by` is above 0.
    static func model(by: Double) -> CompiledLP {
        denseMIP(c: [0, 1], rows: [[1, 1]], rl: [1 + by], ru: [.infinity], xl: [0, 0], xu: [1, 1], integer: [0])
    }
    static let changes = [BoundChange(column: 0, lower: 0, upper: 0)]

    static func reading(of lp: CompiledLP) -> RuleReading {
        RuleReading(lp.withSidesAsAdmitted(feasibility: 1e-7), searched: lp, feasibility: 1e-7)
    }
}

@Suite struct RuleReadingTests {
    private typealias N = SmallestNode
    private typealias G = ReviewTRE01Group

    /// Where the sides stand: 1e-7 of a row's unit further out, 1e-7 for a bound, the last whole number
    /// within 1e-7 for a bound of an integer column, and what a side of integer columns alone is read by.
    @Test func theSidesStandWhereTheRuleReadsThem() {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[4, 0, 2], [1e-3, 0, 1e-3], [3, 2, 0]], rl: [1, -.infinity, 2], ru: [2, 1, .infinity],
            xl: [0.99999995, 1.00000005, -1], xu: [2.00000005, 3, 1], integer: [0, 1])
        let wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
        #expect(wide.xl == [1, 1, -1 - 1e-7])
        #expect(wide.xu == [2, 3, 1 + 1e-7])
        #expect(wide.rl[0] == 1 - 1e-7 && wide.ru[0] == 2 + 1e-7)
        #expect(wide.rl[1] == -.infinity && wide.ru[1] == 1 + 1e-10)
        // 1e-6 for whole numbers this small (`SideReading.reach`).
        #expect(abs(wide.rl[2] - (2 - 1e-6)) < 1e-12 && wide.ru[2] == .infinity)
        let half = lp.withSidesAsAdmitted(feasibility: 1e-7, share: 0.5)
        #expect(half.xl == [1, 1, -1 - 0.5e-7] && half.rl[0] == 1 - 0.5e-7 && half.rl[2] == wide.rl[2])
    }

    /// Every planted point of the family stands at nine tenths of what the rule allows, and is a point
    /// of the problem with its sides moved out: with no tolerance at all, but for rounding.
    @Test func everyPlantedPointIsWithinTheSidesAsRead() {
        for seed in UInt64(1)...1000 {
            let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            let wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
            #expect(IncumbentRule.admits(point, on: wide, feasibility: 0), "seed \(seed)")
        }
    }

    /// A node that is empty by 5e-8 is open for the rule, and one that is empty by 1e-6 is closed.
    /// Without a certificate nothing is asked.
    @Test func aCertificateWorthLessThanTheRuleAllowsLeavesThePartOpen() async {
        for (by, open) in [(5e-8, true), (1e-6, false)] {
            let lp = N.model(by: by)
            #expect(lp.applying(N.changes).farkasCheck([1]).certifies)
            let reading = N.reading(of: lp)
            await reading.close(N.changes, emptyBy: nil)
            #expect(await reading.openParts == [])
            await reading.close(N.changes, emptyBy: [1])
            #expect(await reading.openParts == (open ? [N.changes] : []), "empty by \(by)")
        }
    }

    /// An end of an integer column that the root presolve moved further than it moves it on the sides
    /// as read leaves what is between the two open; one that is further out as searched leaves nothing.
    @Test func anEndThatThePresolveMovedLeavesAPartOpen() async {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [.infinity], xl: [0, 0], xu: [5, 5], integer: [0])
        func parts(_ lower: Double, _ upper: Double) async -> [[BoundChange]] {
            let searched = lp.withColumnBounds(xl: [lower, 1], xu: [upper, 4])
            return await RuleReading(lp, searched: searched, feasibility: 1e-7).openParts
        }
        let both = [[BoundChange(column: 0, lower: 0, upper: 1)], [BoundChange(column: 0, lower: 4, upper: 5)]]
        #expect(await parts(0, 5) == [])
        #expect(await parts(2, 3) == both)
        #expect(await parts(-1, 6) == [])
        // Ends that are not whole, as a rule set without `.integerRounding` leaves them; and a hair off.
        #expect(await parts(1.2, 3.8) == both)
        #expect(await parts(5e-8, 5 - 5e-8) == [])
        #expect(await parts(-.infinity, .infinity) == [])
    }

    /// The parts come in one order, whichever was kept first, and a point lies in one of them or not.
    @Test func thePartsHaveAnOrderAndHoldTheirPoints() async {
        let lp = N.model(by: 0)
        let one = [BoundChange(column: 0, lower: 1, upper: 1)]
        for parts in [[N.changes, one], [one, N.changes]] {
            let reading = N.reading(of: lp)
            for part in parts { await reading.leaveOpen(part) }
            #expect(await reading.openParts == [N.changes, one])
        }
        let points = AdmittedPoints(of: lp, in: [one], feasibility: 1e-7)
        #expect(points.isInAPart([1, 0.5]) && !points.isInAPart([0, 0.5]))
        #expect(AdmittedPoints(of: lp, in: [[]], feasibility: 1e-7).isInAPart([0, 0.5]))
        #expect(points.inside.count == 2)
    }

    /// The searches that keep no reading: the second one of an answer, and one that looks for any point.
    @Test func aSecondSearchAndASearchForAPointKeepNoReading() {
        let lp = N.model(by: 0)
        var search = G.search(.primal)
        #expect(search.ruleReading(of: lp, searched: lp) != nil)
        search.objectiveToBeat = 1
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
        search.objectiveToBeat = nil
        search.stopAtFirstIncumbent = true
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
        search.stopAtFirstIncumbent = false
        search.admittedOn = AdmittedPoints(of: lp, in: [N.changes], feasibility: 1e-7)
        #expect(search.ruleReading(of: lp, searched: lp) == nil)
    }

    /// The corrected twin of two tests of `ReviewTRE02Step6Tests` that count the certificates which the
    /// search asks an engine for: none without `dualProofs` (`withoutTheOptionTheEngineIsNotAsked`), and
    /// none that fails beside it (`besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint`). Since
    /// 2026-12-25 every search asks for the certificate of an LP without a point (`RuleReading`), a
    /// probe's too, and the log there pairs each with the LP that was begun last: probes run beside each
    /// other. Without probes the pairs are right, and every certificate holds.
    @Test func everyCertificateThatIsAskedForHolds() async throws {
        for options in [SearchOptions.none, SearchOptions(nodePropagation: true), SearchOptions(dualProofs: true)] {
            var asked = 0
            for seed in 1...40 {
                let engine = ReviewStep6.Recorder()
                _ = try await BranchAndBound(
                    engine: engine, branching: .mostFractional, search: options, deterministic: true
                ).solve(ReviewStep6.pure(seed), context: SolveContext())
                for case let found in engine.log.rays {
                    guard let ray = found.ray else { continue }
                    asked += 1
                    #expect(engine.log.lps[found.lp].applying(found.changes).farkasCheck(ray).certifies, "seed \(seed)")
                }
            }
            #expect(asked > 0)
        }
    }

    // MARK: The second search

    /// The second search looks in the parts that it is asked about and nowhere else. In
    /// min −x0 − 100·y + 1e5·s with 0.05·x0 + y ≤ 0.05 − 2e-8, y + s ≥ 0, x0 binary, y and s in 0...1,
    /// the optimum is −4.999998 at x0 = 0 (HiGHS 1.16.1, with its defaults and at 1e-9). The value x0 = 1
    /// misses the row by 2e-8, so the rule has points there, and it is a part to look in: they are worth
    /// −1.01. Where x0 = 0 the rule takes s = −1e-7 too, which is worth another −0.01, twenty gaps: 1e5
    /// times what a bound may be missed by. That part has points as written, and its optimum stays.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theSecondSearchLooksOnlyInThePartsItIsAskedAbout(method: Simplex.Method) async throws {
        let lp = denseMIP(
            c: [-1, -100, 1e5], rows: [[0.05, 1, 0], [0, 1, 1]], rl: [-.infinity, 0], ru: [0.05 - 2e-8, .infinity],
            xl: [0, 0, 0], xu: [1, 1, 1], integer: [0])
        let search = G.search(method)
        let searched = search.rootPresolve(lp, tolerances: search.engine.searchTolerances).reduced
        let parts = try #require(await search.ruleReading(of: lp, searched: searched)?.openParts)
        #expect(parts == [[BoundChange(column: 0, lower: 1, upper: 1)]])
        let answer = try await search.solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs(try #require(answer.objectiveValue) + 4.999998) <= 1e-9, "\(answer.objectiveValue ?? .nan)")
        #expect(answer.warnings == [])
        let point = try #require(answer.primal)
        let there = try await search.bestAdmitted(better: point, in: parts, on: lp, after: 1, context: SolveContext())
        // Every part is closed by the tree. That bound may be above the point's objective, which lies in none
        // of the parts: the answer then has no bound, as with the primal simplex here, and is the proof all the
        // same.
        #expect(there.status == .infeasible && there.nodesProcessed > 0 && there.primal == nil, "\(there.status)")
        if method == .primal { #expect(there.bound == nil) }
        // An empty list of bounds is the whole model.
        let all = try await search.bestAdmitted(better: point, in: [[]], on: lp, after: 1, context: SolveContext())
        #expect((all.objectiveValue ?? 0) < -5.005, "\(all.status) \(all.objectiveValue ?? .nan)")
    }

    /// A healthy model can have a part that is empty by less than the rule allows, where nothing better
    /// is: of the 1,300 this one, whose rows of integer columns alone are read by up to 1e-6. The second
    /// search shows it, and the answer keeps its word without a warning.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aHealthyModelWithAnOpenPartKeepsItsAnswer(method: Simplex.Method) async throws {
        let lp = try #require(HealthyReviewModels.all.first { $0.name == "pureint-166" }).lp
        let answer = try await G.search(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal)
        #expect(answer.warnings == [])
        // What a second search with nothing to find ends with, asked about the whole model.
        let point = try #require(answer.primal)
        let second = try await G.search(method).bestAdmitted(
            better: point, in: [[]], on: lp, after: answer.nodesProcessed, context: SolveContext())
        #expect(second.status == .infeasible)
        #expect(second.bound != nil)
        #expect(second.primal == nil)
    }

    /// A second search has a limit on its nodes: four times those of the first, at least 100, and what
    /// is left of the caller's.
    @Test func theSecondSearchHasALimit() {
        var search = G.search(.primal)
        #expect(search.nodesOfASecondSearch(after: 3) == 100)
        #expect(search.nodesOfASecondSearch(after: 1000) == 4000)
        search.nodeLimit = 1200
        #expect(search.nodesOfASecondSearch(after: 1000) == 200)
        #expect(search.nodesOfASecondSearch(after: 1200) == 1)
    }
}
