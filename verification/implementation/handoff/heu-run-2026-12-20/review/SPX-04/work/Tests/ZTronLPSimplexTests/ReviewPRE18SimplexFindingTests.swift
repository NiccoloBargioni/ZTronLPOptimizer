// Review of group PRE-18 (2026-12-14, Opus 5.5 at high effort): findings in the simplex,
// kept as bare failing tests, red on purpose, nothing repaired. One suite per finding.
// Compiles inside pkg/Tests/ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

private func reviewPRE18KeptBases(_ count: Int) -> [(seed: UInt64, base: PlantedInstance)] {
    var kept: [(seed: UInt64, base: PlantedInstance)] = []
    var seed: UInt64 = 0
    while kept.count < count && seed < UInt64(4 * count) {
        let base = InstanceGenerator.certificateBase(seed)
        if Presolve.run(base.lp).unboundedColumn == nil { kept.append((seed, base)) }
        seed += 1
    }
    return kept
}

/// Finding 1 (high, a loss on healthy models; the row's own design). The second solve of
/// §7.5 refuses certificates that, mapped back, already pass their check on the problem as
/// given. `Simplex.certificateSolve` reads only `usedRulesBeyondV01` and the status: it
/// never looks at the ray. Measured: on the 50 kept plants of each kind, both methods, the
/// reduced problem's ray mapped by `expandDual(_:objective: false)` passes `farkasCheck` on
/// the model as given 100 of 100 times, and the ray mapped by `expandPrimalRay` passes
/// `rayCheck` 100 of 100 times; every one of these 200 default solves solves twice
/// (seconds 0.82 against 0.38 without presolve, the same 3 503 iterations). On 600 small
/// random models with duplicated rows and columns and slack columns (1 200 solves), 162
/// solved twice, and the mapped certificate passed in all 162 (16 infeasible, 146
/// unbounded). Only the merged-scale models of `ReviewPRE14GroupMergedScaleFindingTests`
/// are known to need the second solve. Under a time limit the second solve can end
/// `noSolution(.timeLimit)` where the first run held a checked answer (measured with a
/// slow listener: `noSolution(stoppedBy: .timeLimit)` after 0.60 s under 0.3 s, both methods).
/// What should hold (the owner's rule that a defense does not refuse a healthy case): a
/// mapped certificate that passes its check on the problem as given is the answer; the
/// second solve is for one that does not pass.
@Suite struct ReviewPRE18MappedCertificateFindingTests {
    @Test func aMappedCertificateThatPassesIsNotSolvedAgain() async throws {
        for (seed, base) in reviewPRE18KeptBases(5) {
            for method in [Simplex.Method.dual, .primal] {
                let infeasible = InstanceGenerator.plantedInfeasible(base, seed: seed).lp
                let pre = Presolve.run(infeasible)
                let reduced = try await Simplex(method, presolve: false).solve(pre.reduced)
                let mapped = try #require(reduced.dualRay).map { $0 }
                #expect(infeasible.farkasCheck(pre.expandDual(mapped, objective: false)).certifies)
                let answer = try await Simplex(method).solve(infeasible)
                #expect(
                    !answer.warnings.contains(Simplex.certificateSolveWarning(reducedEnded: "infeasible")),
                    "seed \(seed), \(method): the mapped ray passes farkasCheck, and the model was solved again")

                let unbounded = InstanceGenerator.plantedUnbounded(base, seed: seed).lp
                let preU = Presolve.run(unbounded)
                let reducedU = try await Simplex(method, presolve: false).solve(preU.reduced)
                let ray = try #require(reducedU.primalRay)
                #expect(unbounded.rayCheck(preU.expandPrimalRay(ray)) == nil)
                let answerU = try await Simplex(method).solve(unbounded)
                #expect(
                    !answerU.warnings.contains(Simplex.certificateSolveWarning(reducedEnded: "unbounded")),
                    "seed \(seed), \(method): the mapped ray passes rayCheck, and the model was solved again")
            }
        }
    }
}

/// Finding 3 (low). A warm start that does not fit the problem: its warning is in the
/// record twice after the second solve, once from each `solveReduced`, and on the
/// progress listener not at all (`solveReduced` appends it without `sink.warn`; the second
/// half is older than this group, the doubling is reached by every second solve).
/// Measured, both methods, the infeasible plant of seed 0 with a one-entry basis: warnings
/// ["the warm-start basis does not fit …", the certificate warning, "the warm-start basis
/// does not fit …"]. What should hold: each warning once, in the record and on the sink.
@Suite struct ReviewPRE18WarmStartWarningFindingTests {
    @Test func aWarmStartThatDoesNotFitIsWarnedOnce() async throws {
        let lp = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(0), seed: 0).lp
        let text = "the warm-start basis does not fit the problem and was ignored"
        for method in [Simplex.Method.dual, .primal] {
            var context = SolveContext()
            context.warmStart = .basis(Basis(status: [.basic], basic: [0]))
            let answer = try await Simplex(method).solve(lp, context: context)
            #expect(answer.status == .infeasible)
            #expect(answer.warnings.filter { $0 == text }.count == 1, "\(method): \(answer.warnings)")
        }
    }
}
