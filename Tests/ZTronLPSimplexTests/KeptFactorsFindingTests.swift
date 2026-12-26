import Testing
import ZTronLPCore
import ZTronLPSimplex

/// What the conclusion on kept factors (specification v0.2 §5.11, rows SPX-04.7 and SPX-04.8)
/// leaves open, as tests that fail on purpose.
@Suite struct KeptFactorsFindingTests {
    /// Seen in the dual loop where a row has no usable entry
    /// (`Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, lines 555 to 572), with the default
    /// conclusion. Input: 0.7·z ≥ 7e8 with 0 ≤ z ≤ 1e9, beside w ≥ 0 and z + w ≥ 0, cost z + w,
    /// without presolve (the model "0.7·z ≥ 7e8, z ≤ 1e9" of `CrossedBoundsEngineNoteTests`, on
    /// which HiGHS 1.16.1 says "optimal"). After one pivot z is basic. Through a factorization
    /// built afresh its value is 1e9, its bound, and the run is optimal. Through the kept
    /// factors, with their one update, it is 1000000000.0000001, one unit in the last place
    /// above the bound: 1.19e-7 against a feasibility tolerance of 1e-7. The row then has no
    /// usable entry, the loop says "infeasible" on those values, and the certificate check
    /// accepts it. The solve error measured before the factors are kept is exactly 0.
    @Test func theTwoConclusionsGiveTheSameAnswerOnACrossingWithinTheTolerance() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 0.7), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1e9, Double.infinity], rl: [7e8, 0], ru: [Double.infinity, Double.infinity])
        let afresh = try await Simplex(.dual, presolve: false, conclusion: .afterRefactoring).solve(lp)
        let kept = try await Simplex(.dual, presolve: false, conclusion: .onKeptFactors).solve(lp)
        #expect(afresh.status == .optimal)
        #expect(kept.status == afresh.status, "on kept factors: \(kept.status); after refactoring: \(afresh.status)")
    }

    /// The same in both loops at a larger magnitude: 0.7·z ≥ 7e11 with 0 ≤ z ≤ 1e12, beside
    /// w ≥ 0 and z + w ≥ 0, cost z + w, without presolve. It is the model of
    /// `RowAgainstABoundEngineTests.everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`
    /// (target ZTronLPBranchAndBoundTests), which expects "optimal" at z = 1e12 from every
    /// engine and fails since the default conclusion is the one on kept factors: both simplex
    /// methods answer "infeasible" there, with z = 1000000000000.0001, one unit in the last
    /// place above the bound. (That test's own note on HiGHS 1.16.1: "infeasible" with its
    /// presolve, "unknown" without.)
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theTwoConclusionsGiveTheSameAnswerOnTheCrossingAtALargeMagnitude(_ method: Simplex.Method) async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 0.7), (1, 0, 1), (1, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [1e12, Double.infinity], rl: [7e11, 0], ru: [Double.infinity, Double.infinity])
        let afresh = try await Simplex(method, presolve: false, conclusion: .afterRefactoring).solve(lp)
        let kept = try await Simplex(method, presolve: false, conclusion: .onKeptFactors).solve(lp)
        #expect(afresh.status == .optimal && afresh.primal?.first == 1e12, "after refactoring: \(afresh.status), \(afresh.primal ?? [])")
        #expect(
            kept.status == afresh.status,
            "on kept factors: \(kept.status), \(kept.primal ?? []), \(kept.refactorizations) factorizations in \(kept.iterations) iterations; after refactoring: \(afresh.status), \(afresh.refactorizations) in \(afresh.iterations)")
    }
}
