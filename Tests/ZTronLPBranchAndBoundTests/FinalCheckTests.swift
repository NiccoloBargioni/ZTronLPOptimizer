import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Row DEF-04.9 (specification v0.2 §13.4): the final check of the point a search returns.

@Suite struct FinalCheckTests {
    static let failure = SolveStatus.numericalFailure("the returned point failed its final check")

    /// The row's 50 small MILPs: random bounded models with knapsack rows, pure and mixed,
    /// binary and general integer, with integral and with fractional data.
    static func model(_ k: Int) -> CompiledLP {
        InstanceGenerator.randomMILP(
            rows: 3 + k % 4, columns: 8 + k % 7, seed: UInt64(4_900 + k), integerFraction: k % 3 == 2 ? 0.6 : 1,
            upper: 1 + k % 3, integralData: k % 5 != 4)
    }

    @Test func aCleanAnswerPassesItsFinalCheck() async throws {
        for k in 0..<50 {
            let lp = Self.model(k)
            #expect(!lp.integerColumns.isEmpty, "model \(k) has an integer column to move")
            let search = BranchAndBound(engine: Simplex(.dual))

            let clean = try await search.solve(lp)
            #expect(clean.status == .optimal, "model \(k): \(clean.status)")
            #expect(clean.primal != nil, "model \(k)")
            #expect(clean.finalChecks == 1, "model \(k): \(clean.finalChecks)")
            #expect(clean.defenses.isEmpty, "model \(k): \(clean.defenses)")

            // The hook moves one integer value of the returned point by 0.5.
            let faulty = try await FinalCheck.finalCheckFault.withValue(true) { try await search.solve(lp) }
            #expect(faulty.status == Self.failure, "model \(k): \(faulty.status)")
            #expect(faulty.finalChecks == 1, "model \(k): \(faulty.finalChecks)")
            #expect(faulty.defenses.map(\.kind) == [.finalCheckFailed], "model \(k): \(faulty.defenses)")
            #expect(faulty.primal == nil, "model \(k): the refused point is not returned")
            #expect(faulty.objectiveValue == nil, "model \(k): nor its objective")
            #expect(
                faulty.warnings.filter { $0.contains(DefenseEvent.Kind.finalCheckFailed.description) }.count == 1,
                "model \(k): \(faulty.warnings)")
        }
    }

    @Test func anAnswerWithoutAPointIsNotChecked() async throws {
        // x + y >= 3 over two binaries: infeasible, no point, nothing to check.
        let lp = NodePropagationTests.problem(
            c: [1, 1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1.0), (1, 1.0)], 3, .infinity)])
        let analysis = try await BranchAndBound(engine: Simplex(.dual)).solve(lp)
        #expect(analysis.status == .infeasible)
        #expect(analysis.finalChecks == 0)
        #expect(analysis.defenses.isEmpty)
    }

    @Test func aPureLPIsCheckedAtItsRoot() async throws {
        let analysis = try await BranchAndBound(engine: Simplex(.dual)).solve(try NetlibFixtures.load("afiro"))
        #expect(analysis.status == .optimal)
        #expect(analysis.finalChecks == 1)
        #expect(analysis.defenses.isEmpty, "\(analysis.defenses)")
    }

    /// min x + 2y + 5 with x + y >= 1, x integer in [0, 3], y in [0, 3].
    static var small: CompiledLP {
        let lp = NodePropagationTests.problem(
            c: [1, 2], xl: [0, 0], xu: [3, 3], integers: [0], rows: [([(0, 1.0), (1, 1.0)], 1, .infinity)])
        return CompiledLP(
            a: lp.a, c: lp.c, c0: 5, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: lp.integerColumns)
    }

    @Test func thePointMustBeAdmittedOnTheProblem() {
        let lp = Self.small
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7, on: lp, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: nil, on: lp, feasibility: 1e-7) == nil)
        // An integer column off by 0.5, a bound missed, the row missed, a value that is not finite.
        #expect(FinalCheck.refusal(of: [1.5, 0.5], objective: 7.5, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, 3.5], objective: 13, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [0, 0.5], objective: 6, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, .nan], objective: 7, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1], objective: 6, on: lp, feasibility: 1e-7) != nil)
    }

    @Test func theObjectiveMustBeTheReportedOneToOnePartInABillion() {
        let lp = Self.small
        // At (1, 0.5) the objective is 7: the limit is 7e-9 on either side.
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7 + 6e-9, on: lp, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7 - 6e-9, on: lp, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7 + 8e-9, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7 - 8e-9, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: .nan, on: lp, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: .infinity, on: lp, feasibility: 1e-7) != nil)
        // Below 1 the limit is absolute: 1e-9.
        let zero = CompiledLP(
            a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: [0], ru: lp.ru, integerColumns: lp.integerColumns)
        #expect(FinalCheck.refusal(of: [0, 0], objective: 9e-10, on: zero, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [0, 0], objective: 2e-9, on: zero, feasibility: 1e-7) != nil)
        // A maximization reports the objective in its own sense.
        let most = CompiledLP(
            a: lp.a, c: lp.c.map { -$0 }, c0: -5, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: 7, on: most, feasibility: 1e-7) == nil)
        #expect(FinalCheck.refusal(of: [1, 0.5], objective: -7, on: most, feasibility: 1e-7) != nil)
    }

    @Test func theObjectiveIsSummedWithItsRoundingKept() {
        // 1e16·1 + 1·1 − 1e16·1: the plain sum is 0, the compensated one is 1.
        let base = NodePropagationTests.problem(
            c: [1e16, 1, -1e16], xl: [0, 0, 0], xu: [1, 1, 1], integers: [0, 1, 2],
            rows: [([(0, 1.0), (1, 1.0), (2, 1.0)], -.infinity, 3)])
        #expect(base.objective(at: [1, 1, 1]) == 0)
        #expect(FinalCheck.objective(of: base, at: [1, 1, 1]) == 1)
        #expect(FinalCheck.refusal(of: [1, 1, 1], objective: 1, on: base, feasibility: 1e-7) == nil)
        // Re-read with the repair of finding 3 of the row's review. It was `!= nil`: the plain
        // sum 0 refused, 1 away from the compensated one, at one part in a billion. But 0 is the
        // objective of this very point as every answer sums it, and the rounding of that sum
        // explains up to (3 + 4) · 2⁻⁵³ · 2e16 = 15.5.
        #expect(FinalCheck.refusal(of: [1, 1, 1], objective: 0, on: base, feasibility: 1e-7) == nil)
        // An objective that rounding does not explain is refused as before, on either side.
        #expect(FinalCheck.refusal(of: [1, 1, 1], objective: 17, on: base, feasibility: 1e-7) != nil)
        #expect(FinalCheck.refusal(of: [1, 1, 1], objective: -15, on: base, feasibility: 1e-7) != nil)
    }
}
