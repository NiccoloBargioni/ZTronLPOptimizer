import Testing
import ZTronLPOptimizer

// Findings A2-01 and B1-03 through the entry points other than `Simplex` itself: a problem
// with a lower bound above its upper bound is infeasible for every engine.

@Suite struct CrossedBoundsAcrossEnginesTests {
    /// min x + y over x, y ∈ [0, 10] with `lower ≤ x + y ≤ upper`.
    static func sumRow(lower: Double, upper: Double, integer: Bool) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1.0), (0, 1, 1.0)]), c: [1, 1],
            xl: [0, 0], xu: [10, 10], rl: [lower], ru: [upper], integerColumns: integer ? [0, 1] : [])
    }

    @Test func anLPFileWithACrossedRowIsInfeasible() async throws {
        // The reader accepts a range whose sides cross; the problem it returns is infeasible.
        let lp = try LPFormat.read("Minimize\n obj: x\nSubject To\n c1: 5 <= x + y <= 3\nEnd\n")
        #expect(lp.rl == [5] && lp.ru == [3])
        let automatic = try await Automatic().solve(lp)
        let simplex = try await Simplex(.primal).solve(lp)
        withKnownIssue("B1-03: a crossed row read from an LP file is solved to .optimal") {
            #expect(automatic.status == .infeasible, "Automatic: \(automatic.status)")
            #expect(simplex.status == .infeasible, "Simplex(.primal): \(simplex.status)")
            #expect(simplex.warnings.contains(where: { $0.contains("row c1 has lower bound 5.0 above upper bound 3.0") }))
        }
    }

    @Test func branchAndBoundOnACrossedRowIsInfeasible() async throws {
        let analysis = try await BranchAndBound().solve(Self.sumRow(lower: 5, upper: 3, integer: true))
        withKnownIssue("B1-03: branch and bound answers .optimal on a crossed row") {
            #expect(analysis.status == .infeasible, "\(analysis.status)")
            #expect(analysis.primal == nil && analysis.objectiveValue == nil)
        }
    }

    @Test func control_branchAndBoundOnACrossedColumnIsInfeasible() async throws {
        // Its bound-only presolve reports this one today.
        let lp = Self.sumRow(lower: 1, upper: .infinity, integer: true).withColumnBounds(xl: [5, 0], xu: [3, 10])
        let analysis = try await BranchAndBound().solve(lp)
        #expect(analysis.status == .infeasible)
    }

    @Test func control_theUncrossedRowIsSolved() async throws {
        // 3 ≤ x + y ≤ 5: the minimum of x + y is 3.
        let analysis = try await BranchAndBound().solve(Self.sumRow(lower: 3, upper: 5, integer: true))
        #expect(analysis.status == .optimal)
        let objective = try #require(analysis.objectiveValue)
        #expect(abs(objective - 3) < 1e-9)
    }
}
