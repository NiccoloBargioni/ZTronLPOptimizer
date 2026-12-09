#if !DEBUG
import Foundation
import Testing
import ZTronLPOptimizer

/// Findings of group STB-08: the tests of the stability rows that fail on the code as it stands,
/// written as the rows state them, with no `withKnownIssue`. They are red on purpose, in a suite
/// of their own so that `--filter MIPLIB2017StabilityTests` stays green. When the code is
/// repaired, a test moves into `MIPLIB2017StabilityTests` (the helpers it uses are that suite's:
/// `Self.` becomes `MIPLIB2017StabilityTests.` here, and back there).
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017StabilityFindingTests {

    // MARK: STB-08.3

    /// `neos-3421095-cinca` with the interior point does not return the same answer twice (the
    /// interior iterate differs from run to run: review of group STB-08, finding 4, and
    /// `MIPLIB2017StabilityTests.demonstration_theInteriorIterateOfCincaChangesFromRunToRunUnlessAccelerateRunsOnOneThread`).
    /// Before the fix cycle of that review, on about every other run the point missed a row by 47
    /// to 107 (floor 3e-14 to 1.5e-11) and the record had no warning naming the row. Since it
    /// (finding 3), the crossover's vertex is measured on the problem before scaling: on those
    /// runs it misses rows by 73 to 92 there, it is solved again without scaling, and that run
    /// reaches the limit of 60 s (about 60000 iterations); the answer is
    /// `.noSolution(stoppedBy: .timeLimit)`, its point (the stopped run's iterate) misses row R1139
    /// by 9870, and no warning names the row. Measured in release on 2026-12-09: 2 runs of 5 and 1
    /// of 6 so; with `VECLIB_MAXIMUM_THREADS=1`, every run (2 of 2), from the one iterate there
    /// is. On the other runs the worst row is missed by 1e-11, under its floor. So the row's test
    /// is run five times here, and every run must be at the floor.
    @Test func acceptedPointsOfCincaAreAtTheFloorOnEveryRun() async throws {
        for _ in 0..<5 {
            try await MIPLIB2017StabilityTests.checkAcceptedPoint(.init(name: "neos-3421095-cinca", engine: .interiorPoint))
        }
    }

    // MARK: STB-08.4

    /// `shiftreg5-1` stopped by its limit: the interior point reported the bound 520.84, the
    /// objective of its own interior solution, which it returned beside a crossover simplex that
    /// was stopped; the optimum is 520.2562364680399 (§2.3 RC6, §4.4). The problem is a
    /// minimization, so a bound is a lower bound and must not exceed the optimum. A run that
    /// returns no bound is within the row. The run must have been stopped by the limit, in the
    /// interior point or in its crossover: a run that finishes inside the limit does not reach
    /// the case of the row (review of group STB-08, finding 7).
    ///
    /// Since the fix cycle of that review (finding 2), the interior solution beside a stopped
    /// crossover is returned `.optimal` only if it passes the check of §4.4 on the problem as
    /// given. Here it does (measured 2026-12-09: duality gap 2.5e-7, allowed 5.2e-6), so the
    /// answer is unchanged. Measured the same day, the relaxation of the file as it is read has
    /// its optimum at 520.839888 (GLPK 5.0, apart from this package), above the optimum this
    /// test reads: see `MIPLIB2017StabilityTests.theRelaxationOfShiftregHasABoundAboveTheReferenceOfTheRow`.
    /// The test stays as the row states it; which of the two is right is the owner's question.
    @Test func aStoppedRunClaimsNoBoundAboveTheOptimum() async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("shiftreg5-1"))
        #expect(lp.sense == .minimize)
        var context = SolveContext()
        context.timeLimit = 60
        let result = try await InteriorPoint().solve(lp, context: context)
        print("STB-08.4 shiftreg5-1: status \(result.status), objective \(String(describing: result.objectiveValue)), bound \(String(describing: result.bound)), iterations \(result.iterations), \(result.seconds) s, warnings \(result.warnings)")
        #expect(
            result.crossover?.status.stopReason == .timeLimit || result.status.stopReason == .timeLimit,
            "shiftreg5-1: the run was not stopped by its limit: \(result.status), crossover \(String(describing: result.crossover?.status))")
        let optimum = 520.2562364680399
        if let bound = result.bound {
            #expect(bound <= optimum + 1e-6, "shiftreg5-1: bound \(bound) above the optimum \(optimum), status \(result.status)")
        }
    }
}
#endif
