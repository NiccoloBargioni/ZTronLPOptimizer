import Testing
import ZTronLPOptimizer

// Findings of group AUT-01 in code that is not the group's. Each test fails until its finding
// is repaired.

@Suite struct AutomaticPortfolioFindingTests {
    /// Row AUT-01.3 takes `2·Σ xᵢ = 41` over 40 binaries as a model CP-SAT proves infeasible
    /// within 2 s. Its loader divides the row by 2 and rounds each side inward, to Σ xᵢ ≤ 20
    /// and Σ xᵢ ≥ 21, and does not compare the two; the search then has to prove it.
    @Test func cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible() async throws {
        let n = 40
        let model = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: 2.0) }),
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [41], ru: [41], integerColumns: (0..<n).map { Int32($0) })
        var context = SolveContext()
        context.timeLimit = 2
        let analysis = try await CPSAT().solve(model, context: context)
        #expect(analysis.status == .infeasible, "\(analysis.status) after \(analysis.conflicts) conflicts")
    }
}
