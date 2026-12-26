// The 1,500 models of nearly parallel rows through both simplex methods: no model whose point the step
// past a certificate reaches is called infeasible, and every model without a point that the checker of
// specification v0.2 §13.4 accepts still is (`Simplex.pastTheCertificate`; the seeded test of the
// repair of `thePrimalSimplexFindsTheOptimumOfModel399` and `aModelWithAPointIsNotCalledInfeasible`).

import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct LeftOutColumnsFamiliesTests {
    /// The models of the family that ended "infeasible" by a certificate that leaves a column out and have an
    /// optimum that the step reaches, with that optimum in exact arithmetic on the numbers as stored.
    /// Model 399 ended so with the primal method alone.
    static let reached: [UInt64: Double] = [
        56: 38095234.94250994, 137: 20001793.3460649, 164: -200000390.53447905, 301: -1851851254.755705,
        399: 5566671.762133344, 660: 0, 729: -48616950.06471431, 1205: 14997.855901715966,
        1265: -2769088356.5264277, 1306: 833.8246391069052, 1324: 111666163.37326486, 1368: 5551.983668082599,
        1370: -6666733.781725393,
    ]

    /// The models that ended in the failure "infeasibility was concluded, but no dual ray proves it" and have an
    /// optimum that the step reaches, with that optimum in exact arithmetic.
    static let reachedPastAClaim: [UInt64: Double] = [
        664: 7111.831819084983, 778: -28571.444761895164, 828: -499.99968521316794, 1272: 809.5242486344259,
        1444: -3999.9996669331204,
    ]

    /// Those that ended in that failure and have no point: the step finds a proof with nothing left out.
    static let provedPastAClaim: [UInt64] = [149, 249, 337, 1072, 1098, 1481]

    /// The models above are optimal, to 1e-9 of the optimum, and every optimum is at a point that the checker
    /// accepts. The rest is "infeasible" or as before the repair: 3 of the dual method's answers and 2 of
    /// the primal one's are numerical failures, and 77 are "unbounded", at a point that the checker accepts too (330
    /// since the repair in `UnboundedPointFamiliesTests`, and 756 is optimal since then), by a ray that holds or
    /// with a word (`UnboundedByAToleranceRayFamiliesTests`).
    /// What the step did is pinned: with the dual method it ran on 31 of 841 claims and found the optimum on 12
    /// and a certificate that leaves out nothing but rounding on 12; with the primal one on 44 of 842, 13 and 25.
    ///
    /// Before the step went on from a claim that nothing proves as well, 14 and 13 of the answers were
    /// failures. It ran on 13 of them with either method: 5 have an optimum now, 6 are infeasible by a proof with
    /// nothing left out, and 48 and 510 end as they did.
    ///
    /// Seventeen models more have a point in exact arithmetic and are called infeasible as before the repair
    /// (60, 146, 157, 176, 388, 474, 614, 730, 846, 923, 941, 1073, 1211, 1218, 1287, 1300 and 1414). On
    /// thirteen the certificate leaves out less than `leftOutShare` of its terms, and no optimum is
    /// nearer than 1.3e9; on 157, 614, 846 and 1287 the step runs and ends at no point that holds.
    /// Counted in exact arithmetic on the first 21,500 models of the family on 2026-12-25, the default solve
    /// called 493 with a point infeasible before the repair, 89 of them with one nearer than 1e6; it calls
    /// 327 so now, and 22.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noModelThatTheStepReachesIsCalledInfeasible(_ method: Simplex.Method) async throws {
        var counts = [0, 0, 0, 0], steps = [0, 0, 0], found: [UInt64] = []
        var pastAClaim: [UInt64] = [], proved: [UInt64] = [], failed: [UInt64] = []
        for seed in UInt64(0)..<1500 {
            let lp = ReviewPRE14GroupFamilies.lp(seed)
            let answer = try await Simplex(method).solve(lp, context: SolveContext())
            switch answer.status {
            case .optimal: counts[0] += 1
            case .infeasible: counts[1] += 1
            case .unbounded: counts[2] += 1
            default: counts[3] += 1
            }
            if answer.status == .optimal || answer.status == .unbounded {
                let miss = WithinTheCheckFamiliesTests.miss(answer.primal ?? [], lp)
                #expect(miss <= 1 && answer.primal?.count == lp.n, "seed \(seed): \(answer.status), \(miss)")
            }
            if answer.warnings.contains(Simplex.pointPastTheCertificateWarning) {
                steps[0] += 1
                found.append(seed)
            } else if answer.warnings.contains(Simplex.betterCertificateWarning) {
                steps[1] += 1
                #expect(answer.status == .infeasible && lp.farkasCheck(answer.dualRay ?? []).certifies, "seed \(seed)")
            } else if answer.warnings.contains(where: { $0.hasSuffix("the answer is as it was, and is not proved") }) {
                steps[2] += 1
                #expect(answer.status == .infeasible, "seed \(seed): \(answer.status)")
            } else if answer.warnings.contains(Simplex.pointPastTheClaimWarning) {
                pastAClaim.append(seed)
            } else if answer.warnings.contains(Simplex.proofPastTheClaimWarning) {
                proved.append(seed)
                let shown = Simplex.withTheBoundsThatRowsShow(lp)
                #expect(Simplex.provesWithNothingLeftOut(answer.dualRay ?? [], thatNoPointHolds: shown), "seed \(seed)")
                #expect(answer.status == .infeasible, "seed \(seed): \(answer.status)")
            } else if answer.status == .numericalFailure(Simplex.uncertifiedInfeasibility) {
                failed.append(seed)
            }
            guard let optimum = Self.reached[seed] ?? Self.reachedPastAClaim[seed], seed != 399 || method == .primal else {
                continue
            }
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            let objective = answer.objectiveValue ?? .nan
            #expect(abs(objective - optimum) <= 1e-9 * max(1, abs(optimum)), "seed \(seed): \(objective)")
        }
        #expect(found == Self.reached.keys.filter { $0 != 399 || method == .primal }.sorted(), "\(found)")
        // [564, 829, 93, 14] and [566, 829, 92, 13] before the step went on from a claim that nothing proves, and
        // [569, 835, 93, 3] and [571, 835, 92, 2] before 756 was solved on behind its ray.
        // And [570, 835, 92, 3] and [572, 835, 91, 2] before "unbounded" at an accepted point had to have a ray that
        // holds: 15 and 14 of those have an optimum (`UnboundedByAToleranceRayFamiliesTests.optimal`).
        #expect(counts == (method == .dual ? [585, 835, 77, 3] : [586, 835, 77, 2]), "\(counts)")
        #expect(steps == (method == .dual ? [12, 12, 7] : [13, 25, 6]), "\(steps)")
        #expect(pastAClaim == Self.reachedPastAClaim.keys.sorted() && proved == Self.provedPastAClaim, "\(pastAClaim) \(proved)")
        #expect(failed == [48, 510], "\(failed)")
    }

    /// A failure becomes "infeasible" by a whole proof only. Model 6016 has an optimum in exact arithmetic, and the
    /// run past its failure ends in a certificate that leaves out nothing but the rounding of its terms: the
    /// failure stands, as on 48 and 510, where that run fails too.
    @Test(arguments: [48, 510, 6016] as [UInt64], [Simplex.Method.dual, .primal])
    func aFailureThatTheStepDoesNotSettleStands(_ seed: UInt64, _ method: Simplex.Method) async throws {
        let lp = ReviewPRE14GroupFamilies.lp(seed)
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
            #expect(answer.status == .numericalFailure(Simplex.uncertifiedInfeasibility), "\(answer.status)")
            #expect(answer.dualRay == nil && answer.primalRay == nil && answer.objectiveValue == nil)
            #expect(answer.warnings.contains { $0.hasSuffix("the answer is as it was") }, "\(answer.warnings)")
        }
    }

    /// Ten models of the family, some beyond the 1,500, that have no point in exact arithmetic and that a run
    /// with tolerances calls optimal: at a point that misses a row by less than the checker allows, or by
    /// less than the last place of the row's terms. None of their bases holds with no tolerance, and both
    /// methods call them infeasible, but for the dual one on 1120 and 14318, which ends at such a
    /// point by itself, as before the repair.
    @Test(arguments: [252, 342, 1018, 1120, 1476, 9161, 11672, 14318, 18524, 19393] as [UInt64])
    func aModelWithoutAPointIsCalledInfeasible(_ seed: UInt64) async throws {
        let lp = ReviewPRE14GroupFamilies.lp(seed)
        for method in [Simplex.Method.dual, .primal] {
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
                #expect(!answer.warnings.contains(Simplex.pointPastTheCertificateWarning))
                if method == .dual && [1120, 14318].contains(seed) { continue }
                #expect(answer.status == .infeasible, "\(method): \(answer.status)")
            }
        }
        let count = lp.n + lp.m
        let lower = lp.xl + lp.rl, upper = lp.xu + lp.ru
        for set in 0..<(1 << count) where set.nonzeroBitCount == lp.m {
            var statuses: [[BasisStatus]] = [[]]
            for j in 0..<count {
                var choices: [BasisStatus] = lower[j].isFinite ? [.atLower] : []
                if upper[j].isFinite { choices.append(.atUpper) }
                if choices.isEmpty { choices = [.free] }
                if set >> j & 1 == 1 { choices = [.basic] }
                statuses = statuses.flatMap { start in choices.map { start + [$0] } }
            }
            let basic = (0..<count).filter { set >> $0 & 1 == 1 }.map(Int32.init)
            for status in statuses {
                let basis = Basis(status: status, basic: basic)
                #expect(!Simplex().holdsWithNoTolerance(basis, on: lp, isOptimal: false), "\(basis)")
            }
        }
    }
}
