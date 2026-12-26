// Repair of the finding `aMappedCertificateThatPassesIsNotSolvedAgain` (group PRE-18, 2026-12-26) in the interior
// point, whose crossover asks the simplex's own check (`Simplex.mappedCertificate`): a claim of the presolved
// problem that its mapped ray proves on the problem as given is the answer, and nothing is solved again.
// The checks themselves are tested in the simplex target's file of the same name.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint

private let marker = "presolve used rules whose rays are not mapped back"

private func isSolvedAgain(_ analysis: InteriorPointAnalysis) -> Bool {
    analysis.warnings.contains { $0.contains(marker) }
}

/// The unbounded plant with the costs −20 and 20 − `fall` on two of its columns: along its ray the objective
/// falls by `fall` beside costs of 20.
private func thinPlant(_ seed: UInt64, fall: Double) -> CompiledLP {
    let plant = InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed)
    var c = plant.lp.c
    c[plant.columns[0]] = -20
    c[plant.columns[2]] = 20 - fall
    return plant.lp.withObjective(c)
}

@Suite struct InteriorPointMappedCertificateRepairTests {
    /// 100 seeds of each plant: the status, and a ray of the crossover that passes the engine's check on the
    /// problem as given, in one solve. In place of
    /// `InteriorPointPresolveCertificateTests.theInteriorPointCertifiesOnTheOriginal`, which expects the warning of
    /// the second solve once on 20 seeds.
    @Test func thePlantsAreCertifiedByTheirMappedRays() async throws {
        for seed in UInt64(0)..<100 {
            let base = InstanceGenerator.certificateBase(seed)
            let infeasible = InstanceGenerator.plantedInfeasible(base, seed: seed).lp
            let first = try await InteriorPoint().solve(infeasible)
            #expect(first.status == .infeasible && !isSolvedAgain(first), "seed \(seed): \(first.status)")
            #expect(first.crossover?.dualRay.map { infeasible.farkasCheck($0).certifies } == true, "seed \(seed)")

            let unbounded = InstanceGenerator.plantedUnbounded(base, seed: seed).lp
            let second = try await InteriorPoint().solve(unbounded)
            #expect(second.status == .unbounded && !isSolvedAgain(second), "seed \(seed): \(second.status)")
            #expect(second.crossover?.primalRay.map { unbounded.rayCheck($0) == nil } == true, "seed \(seed)")
        }
    }

    /// The two models of `ReviewPRE14GroupMergedScaleFindingTests` (seeds 699 and 738 of its family): a certificate
    /// of the presolved problem passes `farkasCheck` on the problem as given, by less than an optimal answer may
    /// miss a side by. The second solve is asked, and its optimum is the answer.
    @Test func aCertificateWithinTheTolerancesTakesNoOptimum() async throws {
        let inf = Double.infinity
        func model(_ rows: [[Double]], _ rl: [Double], _ ru: [Double], _ c: [Double], _ xl: [Double], _ xu: [Double])
            -> CompiledLP {
            var entries: [(row: Int, col: Int, value: Double)] = []
            for (i, row) in rows.enumerated() { for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) } }
            let a = SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries)
            return CompiledLP(a: a, c: c, xl: xl, xu: xu, rl: rl, ru: ru)
        }
        let million = model(
            [[1_000_000, 100, 3000], [1, 0.0001, 0.003], [300.000000015, 0.03, 0.8999999999999999], [1, -1, 0]],
            [500, 0.0010000003, -inf, -inf], [inf, inf, 0.3, 3], [-1, 0.5, 0.5], [0, -inf, 0], [inf, inf, 10])
        let thousand = model(
            [[1000, 1000], [1, 1.00000000005], [1_000_000, 1_000_000], [300, 300], [1, -1]],
            [0.9999997, 0.000999999, -inf, 0.299999955, -inf],
            [1.2499997, 0.000999999, 1000.0000899999999, 0.299999955, 3], [0.5, -1], [0, 0], [10, inf])
        for (lp, objective) in [(million, -1.5006499350064668), (thousand, -0.00099999985)] {
            let answer = try await InteriorPoint().solve(lp)
            #expect(answer.status == .optimal && isSolvedAgain(answer), "\(answer.status), \(answer.warnings)")
            #expect(answer.objectiveValue.map { abs($0 - objective) <= 1e-9 } == true, "\(answer.objectiveValue ?? .nan)")
        }
    }

    /// A fall of 2⁻¹⁶ beside costs of 20 passes the engine's checks and is not proved: solved again. With a limit
    /// that only that solve reaches (12 iterations; the presolved problem needs 11) it ends
    /// `noSolution(stoppedBy: .iterationLimit)`, and the checked claim is the answer, with one warning that says so.
    @Test(arguments: [UInt64(7), 13])
    func aClaimThatPassesStandsWhereTheSecondSolveIsStopped(_ seed: UInt64) async throws {
        let lp = thinPlant(seed, fall: 0x1p-16)
        let whole = try await InteriorPoint().solve(lp)
        #expect(whole.status == .unbounded && isSolvedAgain(whole), "\(whole.status), \(whole.warnings)")
        let reduced = try await InteriorPoint(presolve: false).solve(Presolve.run(lp).reduced)
        let limit = reduced.iterations + 1
        let without = try await InteriorPoint(maxIterations: limit, presolve: false).solve(lp)
        #expect(without.status == .noSolution(stoppedBy: .iterationLimit), "\(without.status)")

        let (stream, continuation) = AsyncStream<SolverEvent>.makeStream(bufferingPolicy: .unbounded)
        var context = SolveContext()
        context.progress = { continuation.yield($0) }
        let answer = try await InteriorPoint(maxIterations: limit).solve(lp, context: context)
        continuation.finish()
        var events: [SolverEvent] = []
        for await event in stream { events.append(event) }
        #expect(answer.status == .unbounded, "\(answer.status), \(answer.warnings)")
        #expect(answer.crossover?.primalRay.map { lp.rayCheck($0) == nil } == true)
        let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: without.status)
        for text in [Simplex.certificateSolveWarning(reducedEnded: "unbounded"), note] {
            #expect(answer.warnings.filter { $0 == text }.count == 1, "\(answer.warnings)")
            #expect(events.filter { $0 == .warning(text) }.count == 1)
        }
        #expect(events.filter(\.isFinished).count == 1)
    }
}

/// Open findings of the review of PRE-18 in the interior point, red on purpose and not repaired here. Their own
/// tests use models that are proved now, so those no longer reach the second solve the findings are about: here
/// they are on one that is still made.
@Suite struct InteriorPointMappedCertificateOpenFindingTests {
    /// Finding 2 (medium): the second solve starts a time limit of its own. With a listener that is over the limit
    /// when it starts, it should end `noSolution(stoppedBy: .timeLimit)`, and the claim, which passes the engine's
    /// checks, should be the answer with the warning that says so. It ends with an answer, after the limit.
    /// `ReviewPRE18InteriorPointDeadlineFindingTests.theCertificateSolveKeepsTheTimeLimitOfTheFirst` stays red too,
    /// and cannot turn green on its model, which has no second solve since 2026-12-26.
    @Test func aSecondSolveKeepsTheTimeLimitOfTheFirst() async throws {
        var context = SolveContext()
        context.timeLimit = 1
        context.progress = { event in
            if case .warning(let text) = event, text.contains(marker) {
                let end = ContinuousClock.now + .milliseconds(1100)
                while ContinuousClock.now < end {}
            }
        }
        let answer = try await InteriorPoint().solve(thinPlant(0, fall: 0x1p-16), context: context)
        #expect(isSolvedAgain(answer))
        let note = Simplex.mappedClaimStandsWarning(secondSolveEnded: .noSolution(stoppedBy: .timeLimit))
        #expect(answer.warnings.contains(note), "\(answer.status) after \(answer.seconds) s, \(answer.warnings)")
    }

    /// Finding 4 (low): the record of a second solve holds the reduced run's warnings beside its own.
    /// `ReviewPRE18InteriorPointWarningsFindingTests.theSecondSolvesRecordHoldsEachWarningOnce` is green since
    /// 2026-12-26 because its models are solved once, and not because this was repaired.
    @Test func aSecondSolvesRecordHoldsEachWarningOnce() async throws {
        let answer = try await InteriorPoint().solve(thinPlant(0, fall: 0x1p-16))
        #expect(isSolvedAgain(answer))
        let notConverging = answer.warnings.filter { $0.hasPrefix("the interior point did not converge") }.count
        #expect(notConverging <= 1 && Set(answer.warnings).count == answer.warnings.count, "\(answer.warnings)")
    }
}
