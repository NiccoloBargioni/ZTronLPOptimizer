import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

/// What the conclusion on kept factors (specification v0.2 §5.11, rows SPX-04.7 to SPX-04.9)
/// leaves open on the LPs of wide scale of the cut tests, as a test that fails on purpose.
@Suite struct KeptFactorsWideScaleFindingTests {
    /// Seen through `CutTests.wideScaleResolvesSayWhatColdSolvesSay`, which lost its one
    /// `.infeasible` re-solve when the default became the conclusion on kept factors: seed 12
    /// of `CutTests.loopWideCase` then has no LP, because the solves of `CutTests.loopStep`
    /// find it no step. Input: the LP of seed 12 (18 rows, 12 columns, rows and columns scaled
    /// by up to 10^±6), solved by the dual method without presolve, and the fourth LP that
    /// `loopStep` lays around its optimum x*: the same rows, every column within 10 of x*,
    /// costs drawn in [−1, 1] (the draws of the helper, in its order). The primal method
    /// without presolve solves that LP once under each conclusion. What should hold: one
    /// status and one objective to 1e-9, as `HotStartTests.theTwoConclusionsGiveTheSameAnswer`
    /// asks. Measured 2026-12-22 (debug), both "optimal":
    /// - after refactoring: −7.113652576525518 in 56 iterations (48 in phase 1), at a point
    ///   0.249 away from x* in one column;
    /// - on kept factors: −6.867995126408941 in 50,019 iterations (571 in phase 1; the
    ///   engine's cap is 50,000), at x*.
    /// The two differ by 3.5 % of the objective. The dual method says −6.867994958512016 in
    /// 50,017 iterations under both conclusions. The same on the sixth, seventh, ninth and
    /// tenth LP of the seed (−3.9753 against −3.8744, −5.6200 against −5.5914, 1.5496 against
    /// 1.6373, −7.4917 against −7.4617). The point of the run after refactoring was checked
    /// against the LP as given: it misses a bound by 1.1e-10 at most and a row by 2.4e-7 at
    /// most, 1.2e-10 of that row's terms. So the answer on kept factors, and the dual
    /// method's under either conclusion, is called optimal 3.5 % above a point of the LP.
    /// HiGHS was not run on the LP.
    /// (The test takes about a minute in a debug build: the run on kept factors is long.)
    @Test func thePrimalMethodGivesOneOptimumUnderBothConclusionsOnALPOfWideScale() async throws {
        var rng = SeededGenerator(seed: 12)
        let m = rng.integer(in: 4...18)
        let n = rng.integer(in: max(4, m / 2)...24)
        var options = ConstructedOptions()
        options.density = max(0.05, min(0.5, 6 / Double(m)))
        options.scaleSpread = [2, 4, 6][rng.integer(in: 0...2)]
        switch rng.integer(in: 0...3) {
        case 1: options.degenerate = true
        case 2: options.freeColumns = true
        case 3: options.rangeRows = true
        default: break
        }
        let lp = InstanceGenerator.constructedOptimum(rows: m, columns: n, seed: rng.next(), options: options).lp
        let solved = try await Simplex(.dual, presolve: false, conclusion: .afterRefactoring).solve(lp)
        let x = try #require(solved.primal)
        _ = rng.integer(in: 0...2)
        var around = lp
        for _ in 0..<4 {
            around = CompiledLP(
                a: lp.a, c: x.map { _ in rng.uniform(in: -1...1) }, c0: 0, sense: .minimize,
                xl: zip(lp.xl, x).map { max($0, $1 - 10) }, xu: zip(lp.xu, x).map { min($0, $1 + 10) },
                rl: lp.rl, ru: lp.ru)
        }
        let afresh = try await Simplex(.primal, presolve: false, conclusion: .afterRefactoring).solve(around)
        let kept = try await Simplex(.primal, presolve: false, conclusion: .onKeptFactors).solve(around)
        #expect(kept.status == afresh.status, "on kept factors: \(kept.status); after refactoring: \(afresh.status)")
        let (before, now) = (try #require(afresh.objectiveValue), try #require(kept.objectiveValue))
        #expect(
            abs(now - before) <= 1e-9 * max(1, abs(before)),
            "after refactoring \(before) in \(afresh.iterations) iterations; on kept factors \(now) in \(kept.iterations)")
    }
}
