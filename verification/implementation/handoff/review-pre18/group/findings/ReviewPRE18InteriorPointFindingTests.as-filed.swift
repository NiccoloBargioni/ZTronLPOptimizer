// Review of group PRE-18 (2026-12-14, Opus 5.5 at high effort): findings in the interior
// point, kept as bare failing tests, red on purpose, nothing repaired. One suite per finding.
// Compiles inside pkg/Tests/ZTronLPInteriorPointTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

private func reviewPRE18IPMKeptBases(_ count: Int) -> [(seed: UInt64, base: PlantedInstance)] {
    var kept: [(seed: UInt64, base: PlantedInstance)] = []
    var seed: UInt64 = 0
    while kept.count < count && seed < UInt64(4 * count) {
        let base = InstanceGenerator.certificateBase(seed)
        if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) }
        seed += 1
    }
    return kept
}

/// Finding 2 (medium). The interior point's second solve for a certificate starts a new
/// time limit: `certifiedOnTheOriginal` calls the private `solve` again, which computes
/// `Deadline.after(seconds: context.timeLimit)` itself (the root of §13.17 item 28 and of
/// `theSecondSolveKeepsTheTimeLimitOfTheFirst`, now reached at three more call sites, on
/// every infeasible or unbounded reduced problem after P2–P8). The simplex holds one
/// deadline (measured: `noSolution(stoppedBy: .timeLimit)` after 0.60 s, both methods).
/// Measured here, the infeasible plant of seed 0, a limit of 0.3 s and a listener that
/// takes 0.6 s over the certificate warning: `InteriorPoint()` answers `infeasible` after
/// 0.61 s. In branch and bound the root's interior point (`solveRoot`, its limit what is
/// left of the search's) may so take up to twice what is left. What should hold: one time
/// limit for the whole solve.
@Suite struct ReviewPRE18InteriorPointDeadlineFindingTests {
    ///
    /// The session's change (2026-12-14): the reviewer's model was the plant on its base of
    /// seed 0. In a whole-suite run its second solve took longer than its own fresh 0.3 s
    /// and the test passed for that reason, not for the one above. The model is now the
    /// plant alone with its first row given twice, so that rule P7 fires:
    ///
    ///     a + b ≥ 3     2a + 2b ≥ 6     a + 2b ≤ 1     a, b ≥ 0     (no objective)
    ///
    /// Its second solve takes a few milliseconds also beside other tests.
    @Test func theCertificateSolveKeepsTheTimeLimitOfTheFirst() async throws {
        let inf = Double.infinity
        let entries: [(row: Int, col: Int, value: Double)] = [
            (row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1), (row: 1, col: 0, value: 2),
            (row: 1, col: 1, value: 2), (row: 2, col: 0, value: 1), (row: 2, col: 1, value: 2),
        ]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 2, entries), c: [0, 0], xl: [0, 0], xu: [inf, inf],
            rl: [3, 6, -inf], ru: [inf, inf, 1])
        let pre = Presolve.run(lp)
        #expect(pre.usedRulesBeyondV01)
        if case .reduced = pre.outcome {} else { Issue.record("presolve decided the model itself: \(pre.outcome)") }
        let warning = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { event in
            if case .warning(let text) = event, text == warning {
                let end = ContinuousClock.now + .milliseconds(600)
                while ContinuousClock.now < end {}
            }
        }
        let answer = try await InteriorPoint().solve(lp, context: context)
        #expect(answer.warnings.contains(warning))
        #expect(
            answer.status == .noSolution(stoppedBy: .timeLimit),
            "\(answer.status) after \(answer.seconds) s under a limit of 0.3 s")
    }
}

/// Finding 4 (low). The record of the interior point's second solve keeps the warnings of
/// the run on the reduced problem, and the second run adds its own: the answer carries
/// "the interior point did not converge (…): … the simplex decided from its last iterate"
/// of a run whose answer was discarded, and a warning text can come twice. The simplex's
/// second solve drops the first run's engine warnings. Measured on the 20 kept plants of
/// each kind with crossover-lite: every record holds two "did not converge" warnings and
/// two dense-column warnings (one of each run); 8 of the 80 records of both crossovers hold
/// a text twice. What should hold: each warning once, and none that speaks of a run whose
/// answer is not the answer (or the record says which run it is from).
@Suite struct ReviewPRE18InteriorPointWarningsFindingTests {
    @Test func theSecondSolvesRecordHoldsEachWarningOnce() async throws {
        var repeated: [UInt64] = []
        for (seed, base) in reviewPRE18IPMKeptBases(20) {
            for lp in [InstanceGenerator.plantedInfeasible(base, seed: seed).lp,
                       InstanceGenerator.plantedUnbounded(base, seed: seed).lp] {
                let answer = try await InteriorPoint().solve(lp)
                let notConverging = answer.warnings.filter { $0.hasPrefix("the interior point did not converge") }.count
                if Set(answer.warnings).count != answer.warnings.count || notConverging > 1 { repeated.append(seed) }
            }
        }
        #expect(repeated.isEmpty, "seeds whose record repeats a warning or holds the reduced run's: \(repeated)")
    }
}
