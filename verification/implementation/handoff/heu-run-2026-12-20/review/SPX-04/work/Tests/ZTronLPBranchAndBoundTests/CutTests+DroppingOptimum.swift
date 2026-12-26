// What dropping the slack cuts leaves (CUT-13.3): the optimum of the smaller LP and the
// engine's run from its basis. The mathematics is in `verification/lean/DroppedCuts.lean`.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension CutTests {
    /// Loop results, each with the model it was made from: `count` of them, taken from relaxations
    /// that alternate between integers in [0, 3] (even `k`) and binaries (odd `k`, where there are
    /// covers), kept when the loop went through a round and did not end infeasible. The models
    /// come from a fixed seed in the order of `k`, so the first 10 are the same in every build.
    func droppingOptimumResults(count: Int) async throws -> [(solved: SolvedLP, result: CutLoopResult)] {
        var results: [(solved: SolvedLP, result: CutLoopResult)] = []
        var k: UInt64 = 0
        while results.count < count && k < 40 * UInt64(count) {
            defer { k += 1 }
            let size = Int(k / 2)
            let lp =
                k % 2 == 0
                ? InstanceGenerator.randomMILP(rows: 3 + size % 4, columns: 6 + size % 5, seed: 0x13_03_00 &+ k, upper: 3)
                : InstanceGenerator.randomMILP(rows: 4 + size % 3, columns: 10 + size % 4, seed: 0x13_03_00 &+ k)
            let analysis = try await Simplex(.dual, presolve: false).solve(lp)
            guard analysis.status == .optimal, let x = analysis.primal else { continue }
            let solved = SolvedLP(lp: lp, basis: analysis.basis, x: x)
            let result = try await roundsRun(solved)
            if result.summary.rounds > 0 && !result.infeasible { results.append((solved, result)) }
        }
        return results
    }

    /// Row CUT-13.3, as amended. The row said that the LP without the slack cuts has the same
    /// optimum to 1e-9 and that `Simplex(.dual, presolve: false)` warm-started with its basis is
    /// optimal in 0 pivots. Measured on 599 loop results before the step was built, neither
    /// holds on every result: 577 lost a cut (5,343 cuts dropped, 2,832 kept); the cold
    /// optimum of the reduced LP was within 1e-9 of the loop's point on 598, the worst 7.8e-9;
    /// it was below the cold optimum of the LP with every cut by more than 1e-9 on 9, by 4.2e-7
    /// at worst, and on each of the 9 the loop's point misses a dropped cut within the
    /// engine's tolerance; the engine's run from the reduced basis was optimal on all 599 and
    /// took one pivot on 4; from the loop's own basis the LP with every cut took none on all
    /// 599. (A whole `Simplex.solve` from a basis takes pivots on 170 of the 599 LPs with every
    /// cut from their own basis, so it measures nothing about the dropping: the test uses the
    /// engine's run, `loopRun`.) What is asserted instead, on 30 loop results (10 in a debug
    /// build), in the minimization form, "to t" meaning `abs(a − b) ≤ t · max(1, abs(b))`:
    /// 1. a cold dual solve of the reduced LP is optimal and its objective equals that of the
    ///    loop's point to 1e-7, and to 1e-9 on all but at most one result in ten;
    /// 2. that cold optimum is not above the cold optimum of the LP with every cut by more than
    ///    1e-9, the smaller LP being a relaxation of it;
    /// 3. the engine's run from the reduced basis is optimal on every result and takes 0 pivots
    ///    on all but at most one result in ten; where it takes none, its objective and its
    ///    point equal the loop's to 1e-9, the point entry by entry; where it takes pivots, its
    ///    objective equals the cold optimum of the reduced LP to 1e-9 and that of the loop's
    ///    point to 1e-7;
    /// 4. as a control, the engine's run on the LP with every cut from the loop's own basis
    ///    takes 0 pivots on every result, so a pivot in 3 is the dropping's;
    /// 5. floors, so that the test cannot pass empty: the number of results is the one asked
    ///    for, at least two thirds of them lost a cut, at least as many cuts were dropped as
    ///    there are results, and some cut was kept.
    /// In a debug build (10 results): 8 lost a cut, 62 cuts were dropped and 41 kept, no run from
    /// the reduced basis took a pivot, and the worst difference between the cold optimum of the
    /// reduced LP and the loop's point was 4.1e-10, so none missed 1e-9. In a release build (30
    /// results): 26 lost a cut, 208 cuts were dropped and 122 kept, and one run took pivots,
    /// that of result 18 (two). There the loop's last basis holds a Gomory cut as basic that its
    /// point misses by 2.5e-8, and a column at its bound whose reduced cost has the wrong sign
    /// by 2.3e-6, both within the engine's tolerances; without that cut the engine moves the
    /// column, and ends at a vertex 1.75 away in two entries with an objective 1.3e-8 lower
    /// (relative), which is the cold optimum of the reduced LP. The first form of sentence 3
    /// asked for the loop's objective to 1e-9 on every result and was red in a release build on
    /// that result (2026-12-18); the failing tests for the row's own words are
    /// `theLPWithoutTheSlackCutsHasTheOptimumOfTheLPWithThem`,
    /// `theRunFromTheReducedBasisTakesNoPivot` and `aWholeSolveFromTheReducedBasisTakesNoPivot`
    /// in `CutReviewFindingTests`.
    @Test func droppingKeepsTheOptimum() async throws {
        #if DEBUG
        let count = 10
        #else
        let count = 30
        #endif
        let allowed = count / 10
        func close(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool {
            abs(a - b) <= tolerance * max(1, abs(b))
        }
        func minimized(_ objective: Double?, _ lp: CompiledLP) -> Double? {
            objective.map { lp.sense == .maximize ? -$0 : $0 }
        }
        let loopResults = try await droppingOptimumResults(count: count)
        var (lostACut, dropped, kept, pivoted, pivots, looser, worst) = (0, 0, 0, 0, 0, 0, 0.0)
        for (k, (solved, result)) in loopResults.enumerated() {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            let target = zip(result.lp.c, result.x).reduce(result.lp.c0) { $0 + $1.0 * $1.1 }
            let scale = max(1, abs(target))
            lostACut += reduced.cuts.count < result.cuts.count ? 1 : 0
            dropped += result.cuts.count - reduced.cuts.count
            kept += reduced.cuts.count
            // 1 and 2.
            let cold = try await Simplex(.dual, presolve: false).solve(reduced.lp)
            let coldOptimum = cold.status == .optimal ? minimized(cold.objectiveValue, reduced.lp) : nil
            if let objective = coldOptimum {
                worst = max(worst, abs(objective - target) / scale)
                #expect(close(objective, target, 1e-7), "result \(k): cold optimum \(objective), loop's point \(target)")
                if !close(objective, target, 1e-9) { looser += 1 }
                let full = try await Simplex(.dual, presolve: false).solve(result.lp)
                if full.status == .optimal, let all = minimized(full.objectiveValue, result.lp) {
                    #expect(
                        objective - all <= 1e-9 * max(1, abs(all)), "result \(k): reduced \(objective) above full \(all)")
                } else {
                    Issue.record("result \(k): the LP with every cut is \(full.status)")
                }
            } else {
                Issue.record("result \(k): the cold solve of the reduced LP is \(cold.status)")
            }
            // 3.
            let run = try await loopRun(reduced.lp, from: .basis(reduced.basis))
            if case .optimal = run.status {
                if run.iterations > 0 {
                    pivoted += 1
                    pivots += run.iterations
                    #expect(close(run.objective, target, 1e-7), "result \(k): run \(run.objective), loop's point \(target)")
                    if let objective = coldOptimum {
                        #expect(close(run.objective, objective, 1e-9), "result \(k): run \(run.objective), cold \(objective)")
                    }
                } else {
                    #expect(close(run.objective, target, 1e-9), "result \(k): run \(run.objective), loop's point \(target)")
                    #expect(run.x.count == result.x.count, "result \(k)")
                    for (j, (a, b)) in zip(run.x, result.x).enumerated() {
                        #expect(close(a, b, 1e-9), "result \(k), column \(j): \(a) against \(b)")
                    }
                }
            } else {
                Issue.record("result \(k): the run from the reduced basis ends \(run.status)")
            }
            // 4.
            let control = try await loopRun(result.lp, from: .basis(result.basis))
            if case .optimal = control.status {
                #expect(control.iterations == 0, "result \(k): \(control.iterations) pivots from the loop's own basis")
            } else {
                Issue.record("result \(k): the control run ends \(control.status)")
            }
        }
        // 5, and the allowances of 1 and 3.
        #expect(loopResults.count == count, "\(loopResults.count) loop results of \(count)")
        #expect(3 * lostACut >= 2 * count, "\(lostACut) of \(count) results lost a cut")
        #expect(dropped >= count, "\(dropped) cuts dropped over \(count) results")
        #expect(kept >= 1, "\(kept) cuts kept over \(count) results")
        #expect(pivoted <= allowed, "\(pivoted) of \(count) runs from the reduced basis took pivots (\(pivots) in all)")
        #expect(
            looser <= allowed,
            "\(looser) of \(count) cold optima are further than 1e-9 from the loop's point (the worst by \(worst))")
    }

    /// The number of loop results that the tests of the measurements read: those of
    /// `droppingKeepsTheOptimum`.
    private var droppingMeasuredCount: Int {
        #if DEBUG
        return 10
        #else
        return 30
        #endif
    }

    /// Measured while CUT-13.3 was built, and `D5b` of `DroppedCuts.lean` in the engine's
    /// arithmetic: the bound that the loop gives, which is the bound of the LP with every cut, is
    /// not above the optimum of the LP without the slack ones. On 599 loop results it was above a
    /// cold optimum of the reduced LP by 5.2e-10 at worst (relative); on these it is above by
    /// 1.5e-16 at worst, and on result 18 of the release build it is 1.5e-8 below.
    @Test func theBoundOfTheLoopHoldsWithoutTheSlackCuts() async throws {
        let loopResults = try await droppingOptimumResults(count: droppingMeasuredCount)
        var (dropped, checked) = (0, 0)
        for (k, (solved, result)) in loopResults.enumerated() {
            let reduced = CutLoop.droppingSlackCuts(result, original: solved.lp)
            #expect(reduced.bound == result.bound, "result \(k): \(reduced.bound), \(result.bound)")
            dropped += result.cuts.count - reduced.cuts.count
            let cold = try await Simplex(.dual, presolve: false).solve(reduced.lp)
            guard cold.status == .optimal, let value = cold.objectiveValue else {
                Issue.record("result \(k): the cold solve of the reduced LP is \(cold.status)")
                continue
            }
            let optimum = reduced.lp.sense == .maximize ? -value : value
            #expect(reduced.bound.isFinite, "result \(k): \(reduced.bound)")
            #expect(
                reduced.bound <= optimum + 1e-9 * max(1, abs(optimum)),
                "result \(k): bound \(reduced.bound), optimum without the slack cuts \(optimum)")
            checked += 1
        }
        #expect(checked == droppingMeasuredCount && dropped >= checked, "\(checked) results, \(dropped) cuts dropped")
    }

    /// Measured while CUT-13.3 was built, and `D2a` of `DroppedCuts.lean` in the engine's
    /// arithmetic: the row of a cut whose logical is basic has a zero multiplier, which is why
    /// the reduced costs of the others do not move when it goes. In the engine's run on the LP
    /// with every cut, from the loop's own basis, the multipliers of the rows that go were not
    /// zero on 1,131 of 5,343 and 4.1e-14 at worst over 599 loop results (1.8e-14 on these);
    /// asked here to 1e-12. (On LPs of mixed scales with cuts made by hand the worst was 2.7e-7,
    /// where a multiplier of a kept row is of the order of 1e6: the claim is for loop results.)
    /// The second expectation is the floor: some cut that stays has a multiplier above 1e-6, so
    /// the multipliers read are not zero everywhere.
    @Test func theMultipliersOfTheDroppedCutsAreRoundingErrors() async throws {
        let loopResults = try await droppingOptimumResults(count: droppingMeasuredCount)
        var (rows, worst, largestKept) = (0, 0.0, 0.0)
        for (k, (solved, result)) in loopResults.enumerated() {
            let (m, n) = (solved.lp.m, solved.lp.n)
            let run = try await loopRun(result.lp, from: .basis(result.basis))
            guard case .optimal = run.status else {
                Issue.record("result \(k): the run on the LP with every cut ends \(run.status)")
                continue
            }
            for i in m..<result.lp.m {
                if result.basis.status[n + i] == .basic {
                    rows += 1
                    worst = max(worst, abs(run.y[i]))
                    #expect(abs(run.y[i]) <= 1e-12, "result \(k), row \(i): multiplier \(run.y[i])")
                } else {
                    largestKept = max(largestKept, abs(run.y[i]))
                }
            }
        }
        #expect(rows >= droppingMeasuredCount && largestKept > 1e-6, "\(rows) rows that go, worst \(worst); kept \(largestKept)")
    }

    /// Measured while CUT-13.3 was built: which cuts go is decided by the status of the logical
    /// alone (row CUT-13.1, and HiGHS's `removeObsoleteRows`), and among the cuts that go there
    /// are some that the loop's point holds with equality or misses within the engine's
    /// tolerance. Over 599 loop results, 1,002 of the 5,343 cuts dropped were within 1e-7 of
    /// their bound and 283 of them were missed, by 2.3e-6 of the bound at worst (the review
    /// computed four of them in exact arithmetic: up to 2.1e-5 in the row's own units). Here:
    /// among these results a dropped cut is missed (by 9.8e-8 in result 4), and none by more
    /// than 1e-5 times the scale of its row. Whether such a cut should stay is §13.17, item 47.
    @Test func aCutThatGoesCanBeTightOrMissedWithinTheTolerance() async throws {
        let loopResults = try await droppingOptimumResults(count: droppingMeasuredCount)
        var (dropped, tight, missed, worst) = (0, 0, 0, 0.0)
        for (k, (solved, result)) in loopResults.enumerated() {
            let m = solved.lp.m
            let binding = Set(CutLoop.bindingCuts(of: result, originalRows: m))
            for i in m..<result.lp.m where !binding.contains(i) {
                let cut = result.cuts[i - m]
                let activity = zip(cut.columns, cut.coefficients).reduce(0.0) { $0 + $1.1 * result.x[Int($1.0)] }
                let scale = max(1, abs(cut.lower), cut.coefficients.map { abs($0) }.max() ?? 0)
                let slack = (activity - cut.lower) / scale
                dropped += 1
                if slack <= 1e-7 { tight += 1 }
                if slack < 0 { missed += 1 }
                worst = min(worst, slack)
                #expect(slack >= -1e-5, "result \(k), row \(i): a cut that goes is missed by \(-slack)")
            }
        }
        #expect(missed >= 1 && tight >= missed, "\(dropped) cuts dropped: \(tight) tight, \(missed) missed, worst \(worst)")
    }
}
