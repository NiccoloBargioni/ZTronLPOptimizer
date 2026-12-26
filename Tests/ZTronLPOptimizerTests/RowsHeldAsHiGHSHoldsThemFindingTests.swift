import Testing
@testable import ZTronLPBranchAndBound
import ZTronLPCPSAT
import ZTronLPOptimizer
import ZTronLPTestSupport

// An open choice kept as a failing test (the session, 2026-12-24; specification v0.2 §13.17 item
// 62 (l)). The owner's rule for a pick that is open is HiGHS's. The package holds a row of whole
// numbers with unit coefficients to its feasibility tolerance, 1e-7; HiGHS holds a row of a MIP
// to 1e-6. The reading that the package has today is pinned by
// `OneModelTests.aModelWithoutAPointWithinTheRuleStaysInfeasibleForBothMembers`.

@Suite(.serialized) struct RowsHeldAsHiGHSHoldsThemFindingTests {
    /// Medium, older than group AUT-01. max x + 2y over integers in 0…5 with x + y = 5 − 2e-7:
    /// HiGHS 1.16.1 answers 10 with its presolve and without
    /// (`handoff/run-2026-12-23/rep-aut-band/eq1.lp`); exact arithmetic says that there is no
    /// point; branch and bound alone, CP-SAT and `Automatic()` say "infeasible".
    @Test func aUnitRowTwoTenMillionthsShortOfAWholeNumberIsAnsweredAsHiGHSAnswersIt() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1)]),
            c: [-1, -2], sense: .maximize, xl: [0, 0], xu: [5, 5], rl: [5 - 2e-7], ru: [5 - 2e-7], integerColumns: [0, 1])
        var context = SolveContext()
        context.timeLimit = 20
        context.threads = 1
        let search = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context)
        #expect(search.status == .optimal && search.objectiveValue == 10, "branch and bound alone: \(search.status)")
        let cpsat = try await CPSAT(deterministic: true).solve(lp, context: context)
        #expect(cpsat.status == .optimal && cpsat.objectiveValue == 10, "CP-SAT alone: \(cpsat.status)")
        context.threads = 2
        let facade = try await Automatic().solve(lp, context: context)
        #expect(facade.status == .optimal && facade.objectiveValue == 10, "Automatic() at 2 threads: \(facade.status)")
    }
}
