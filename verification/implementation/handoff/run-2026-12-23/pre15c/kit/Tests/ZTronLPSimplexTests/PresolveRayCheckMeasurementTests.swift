// What the two repairs of 2026-12-13 cost and leave, measured, as tests (the owner's rule: a
// measurement gets a test). Written by the session after the repairs and step PRE-11.6 were
// applied; every test passes and pins a number that the report of the repair gives
// (verification/implementation/handoff/pre11-author/repair/report.md). A number that moves
// turns its test red: that is the test's purpose, not a defect by itself.
//
// - The second solve (specification v0.2 §4.1 as revised): on the planted family of PRE-11
//   presolve's record is refused on 3 of 100 problems, the ones where the default case of
//   `Presolve.Options.zeroCost` leaves a cost whose own data were rounded (§13.17 item 28, (c)).
// - What the ray check costs (§13.17 item 28, (a)): a problem that is unbounded in exact
//   arithmetic with a fall below the dual tolerance is answered as the engine without
//   presolve answers it.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRayCheckMeasurementTests {
    /// The planted family of PRE-11 (built as `FreeColumnSingletonsEngineTests` builds it):
    /// the seeds whose answer carries the warning of the second solve. Every answer is
    /// optimal (`FreeColumnSingletonsEngineTests`); these three were solved twice. Since rule
    /// P8 is among the default rules (PRE-16.6) seed 29 is a fourth: there a merge makes a
    /// column without bounds, rule P6 takes it, and the cost left behind is a rounding of the
    /// data (`ReviewPRE163FindingTests`, red; §13.17 items 28 and 37).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onThePlantedFamilyThreeProblemsAreSolvedASecondTime(_ method: Simplex.Method) async throws {
        var again: [UInt64] = []
        for seed in UInt64(0)..<100 {
            var base = ConstructedOptions()
            base.degenerate = seed % 5 == 1
            base.freeColumns = seed % 5 == 2
            base.rangeRows = seed % 5 == 3
            base.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: base)
            let planted = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton])
            let analysis = try await Simplex(method).solve(planted.lp)
            if analysis.warnings.contains(Simplex.refusedPresolveRay) { again.append(seed) }
            // The record is there exactly where the warning is.
            #expect((Presolve.run(planted.lp).unboundedColumn != nil) == analysis.warnings.contains(Simplex.refusedPresolveRay), "seed \(seed)")
        }
        // Read again on 2026-12-24 (finding C of the closing review of PRE-15, repaired): this was
        // [2, 29, 37, 66], the seeds named above. Presolve records no column any more for a cost
        // that is no more than what was rounded in its numbers, and none is solved twice.
        #expect(again == [], "\(again)")
    }

    /// What the check costs, the sharpest case found (the model of
    /// `UnboundedClaimTests.findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees`, which
    /// expects the answer of before the repair and is red since): `min −1e-9·z`, z ≥ 0,
    /// alone and beside `min x`, `x + y ≥ 1`. The problem is unbounded in exact arithmetic
    /// along z. Presolve records z; its ray, an exact one, falls by 1e-9 for each unit, which
    /// is below the dual tolerance, and the ray check refuses it. The answer is the one of
    /// the run without presolve: **optimal with the objective 0**, with the warning. Before
    /// the repair the answer with presolve was `unbounded`.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aFallBelowTheDualToleranceIsAnsweredAsWithoutPresolve(_ method: Simplex.Method) async throws {
        let inf = Double.infinity
        let alone = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, [(row: Int, col: Int, value: Double)]()), c: [-1e-9], xl: [0], xu: [inf],
            rl: [], ru: [])
        let beside = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
            c: [1, 0, -1e-9], xl: [0, 0, 0], xu: [inf, inf, inf], rl: [1], ru: [inf])
        for (name, lp, column) in [("alone", alone, 0), ("beside a feasible rest", beside, 2)] {
            #expect(Presolve.run(lp).unboundedColumn == column, "\(name)")
            let with = try await Simplex(method).solve(lp)
            let without = try await Simplex(method, presolve: false).solve(lp)
            #expect(with.status == .optimal && with.objectiveValue == 0, "\(name): \(with.status), \(String(describing: with.objectiveValue))")
            #expect(without.status == .optimal && without.objectiveValue == 0, "\(name): \(without.status)")
            #expect(with.warnings.contains(Simplex.refusedPresolveRay), "\(name): \(with.warnings)")
        }
    }

    /// The thin falls of finding F1 of STB-01 (`min −c·x`, `−k·x + y = 0`, x, y ≥ 0; true
    /// rays that fall by c/k < 1e-7 for each unit of the largest entry): since PRE-10.6
    /// presolve's record answered them `unbounded`; since the repair they are a withdrawn
    /// claim again, as without presolve.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theThinFallsAreAWithdrawnClaimAgain(_ method: Simplex.Method) async throws {
        for (c, k) in [(1e-5, 1e3), (1e-3, 1e5), (0.05, 1e6)] {
            let a = SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: -k), (row: 0, col: 1, value: 1.0)])
            let lp = CompiledLP(a: a, c: [-c, 0], xl: [0, 0], xu: [.infinity, .infinity], rl: [0], ru: [0])
            let with = try await Simplex(method).solve(lp)
            #expect(with.status == .numericalFailure(Simplex.unverifiedRay), "cost \(c), ratio \(k): \(with.status)")
            #expect(with.warnings.contains(Simplex.refusedPresolveRay), "cost \(c), ratio \(k)")
        }
    }
}
