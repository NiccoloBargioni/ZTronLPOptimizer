import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// What the repair of findings 2 to 4 of the group review of DEF-04 met and did not repair: each
// test fails as it stands, and says what it would take.

@Suite struct PortfolioRepairFindingTests {
    /// Medium. On an LP the search answers "unbounded" without the point its engine's ray leaves
    /// from, so neither its own final check nor the portfolio's has a point to look at, and a
    /// wrong "unbounded" of the engine (finding F4 of STB-01) leaves both as right. The models
    /// have a ray and two rows that contradict each other by 1e-5 or 1e-4 of their side: they
    /// have no point. The same answers of `Simplex` alone come with their point, and the
    /// portfolio takes them back to `.infeasibleOrUnbounded`
    /// (`anUnboundedAnswerToAModelWithoutAPointDoesNotLeaveAsRight`).
    ///
    /// Smallest repair seen, not built: `BranchAndBound` hands on the root's point with this
    /// answer, as it does with an optimum of an LP; its own final check then reads it.
    @Test func theSearchsUnboundedAnswerToAnLPHasAPointToCheck() async throws {
        let search = BranchAndBound()
        var wrong: [String] = []
        for gap in [1e-5, 1e-4] {
            for k in 0..<300 {
                let lp = WideModelWithARay.model(k, gap: gap)
                let alone = try await search.solve(lp)
                let through = try await Portfolio([search]).solve(lp).status
                guard alone.status == .unbounded || through == .unbounded else { continue }
                let miss = alone.root.primal.map { Violation(of: $0, on: lp).rows }
                wrong.append(
                    "model \(k), gap \(gap): alone \(alone.status), through a portfolio \(through); point "
                        + "\(alone.primal == nil ? "none" : "given"), the root's misses a row by \(miss.map { "\($0)" } ?? "?")")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 600: \(wrong)")
    }
}
