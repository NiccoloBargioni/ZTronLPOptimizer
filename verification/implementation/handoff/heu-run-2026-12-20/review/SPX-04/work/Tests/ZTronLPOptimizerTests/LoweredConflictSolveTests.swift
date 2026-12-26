import Testing
import ZTronLPOptimizer

private enum Pair: LPVariable {
    case x, y
}

// Findings A1-04 and B1-08: an infeasible one-variable constraint is reported by the solve, as
// `.infeasible`, and not thrown by the compilation.
@Suite struct LoweredConflictSolveTests {
    @Test func aContradictedOneVariableConstraintSolvesToInfeasible() async throws {
        // A1-04: x ≥ 0 by its domain, x ≤ −1 by a constraint.
        let belowDomain = LPModel<Pair>().minimizing(Pair.x + Pair.y).subjectTo {
            Pair.x <= -1
            Pair.x + Pair.y >= 0
        }
        let first = try await Simplex().solve(belowDomain)
        #expect(first.status == .infeasible)

        // B1-08: x ≥ 3 and x ≤ 2.
        let contradictory = LPModel<Pair>().minimizing(Pair.x).subjectTo {
            Pair.x >= 3
            Pair.x <= 2
        }
        let second = try await Simplex(.dual).solve(contradictory)
        #expect(second.status == .infeasible)
    }

    @Test func aConsistentOneVariableConstraintStillSolves() async throws {
        // min x + y, x ≥ 3, x + y ≥ 4: the optimum is 4 (every point with x + y = 4, x ≥ 3).
        let model = LPModel<Pair>().minimizing(Pair.x + Pair.y).subjectTo {
            Pair.x >= 3
            Pair.x + Pair.y >= 4
        }
        let solution = try await Simplex().solve(model)
        #expect(solution.status == .optimal)
        let objective = try #require(solution.analysis.objectiveValue)
        #expect(Swift.abs(objective - 4) <= 1e-9)
    }
}
