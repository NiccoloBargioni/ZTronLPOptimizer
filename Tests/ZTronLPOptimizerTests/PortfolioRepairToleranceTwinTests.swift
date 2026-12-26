import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// Twin of `PortfolioRepairToleranceTests.aPointNobodyCheckedIsHeldToTheDefaultTolerance` (written
// by the session on 2026-12-24; specification v0.2 §13.17 items 80 (j) and 88 (b)). That test is
// left as it was written. It takes the point that a search with a hundred times the default
// tolerances ends on, on model 530 of the family `lpwide`, hands it on through a strategy that
// checked nothing, and asks the portfolio to refuse it. When it was written that point missed a
// row by 5.7e-6. Since the repairs of 2026-12-23 the same search ends on a point that holds the
// rows to 3.8e-11, so the portfolio is right to hand it on and the old test is red on a premise
// that no longer holds. Here: what it asked, on points made for it, and the search's point of
// today as a measurement.

private let failure = SolveStatus.numericalFailure("the returned point failed its final check")

/// A strategy that returns a prepared record at once and counts no final check.
private struct Unchecked: SolverStrategy {
    let record: SolveRecord

    var engineName: String { "unchecked" }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { record }
}

@Suite struct PortfolioRepairToleranceTwinTests {
    /// The greatest x in [0, 10] with a row x <= 3.5.
    static let line = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [-1], xl: [0], xu: [10],
        rl: [-.infinity], ru: [3.5])

    /// Model 530 of the family `lpwide`, as `PortfolioRepairTests.swift` has it.
    static func wide() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(2, 0, 0x1.7d31eb851eb85p+9), (4, 0, 0x1.dcbp+12), (0, 1, 0x1.2d26a9b7f4ce8p-8), (1, 1, -0x1.0c75c4a83b1d1p-5), (3, 1, -0x1.2309p+16), (6, 1, -0x1.58db8bac710ccp-1), (0, 2, -0x1.6f0068db8bac8p-4), (1, 2, -0x1.32d4ccccccccdp+12), (2, 2, -0x1.d0d916872b021p+4), (3, 2, -0x1.fba8826aa8eb5p-4), (5, 2, -0x1.286b59146e4c1p-7), (7, 2, -0x1.510327d2ace0ap-9), (0, 3, -0x1.0df212d77319p+2), (1, 3, 0x1.d94af4f0d844dp-3), (2, 3, 0x1.e6234a87e38ecp-5), (3, 3, -0x1.1f404ea4a8c15p+2), (6, 3, -0x1.0c25aee631f8ap+2), (7, 3, 0x1.8d3d70a3d70a4p+6)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 8, cols: 4, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [0x1.04fdf3b645a1dp+2, -0x1.251eb851eb852p+1, -0x1.8916872b020c5p+1, 0x1.0d2f1a9fbe76dp+2],
            xl: [0, 0, 0, 0],
            xu: [0x1.76724d8fd5cb7p+3, 0x1.c82a6f3f52fc2p+0, 0x1.41d136130c773p-6, 0x1.e519fe3684d5p-7],
            rl: [-0x1.27159e9ee1916p-4, -0x1.81b6b6078981ap+6, 0x1.16c401fb2e63bp+13, -0x1.6d18559d98ec8p+12, 0x1.ec7c4c39a7c1p+13, -.infinity, -0x1.d65d36c03fdddp-4, 0x1.785b8e9e3b39ap+0],
            ru: [.infinity, -0x1.81b6b6078981ap+6, .infinity, -0x1.6d18559d98ec8p+12, .infinity, -0x1.0e8148543c0fbp-13, -0x1.d65d36c03fdddp-4, .infinity],
            integerColumns: [])
    }

    private static func throughAPortfolio(_ x: [Double], on lp: CompiledLP) async throws -> PortfolioAnalysis {
        let record = SolveRecord(
            status: .optimal, objectiveValue: lp.objective(at: x), primal: x, violation: Violation(of: x, on: lp))
        var context = SolveContext()
        context.threads = 1
        return try await Portfolio([Unchecked(record: record)]).solve(lp, context: context)
    }

    /// A point that misses the row by more than the default tolerance and by less than a
    /// hundred times it, from a strategy that did not check it: refused, with no point left.
    @Test(arguments: [2e-5, 2.5e-5, 3e-5])
    func aPointBeyondTheDefaultToleranceThatNobodyCheckedIsRefused(_ miss: Double) async throws {
        let lp = Self.line, x = [3.5 + miss]
        let rows = Violation(of: x, on: lp).rows
        // Beyond the default under both readings of it (1e-7 and 1e-6 of the side 3.5), and
        // within a hundred times the smaller one.
        #expect(rows > 3.5e-6 && rows < 3.5e-5, "the premise: the point misses the row by \(rows)")
        let answer = try await Self.throughAPortfolio(x, on: lp)
        #expect(answer.status == failure, "\(answer.status)")
        #expect(answer.primal == nil, "\(String(describing: answer.primal))")
    }

    /// Healthy: the same strategy with a point of the problem is handed on as it came.
    @Test(arguments: [0, 1e-9, -1e-3])
    func aPointOfTheProblemThatNobodyCheckedIsHandedOn(_ miss: Double) async throws {
        let lp = Self.line, x = [3.5 + miss]
        let answer = try await Self.throughAPortfolio(x, on: lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.primal == x, "\(String(describing: answer.primal))")
    }

    /// The measurement that makes the old test's premise outdated: the search with a hundred
    /// times the default tolerances ends on a point of model 530 that holds every row to 1e-9
    /// (3.8e-11 on 2026-12-24; 5.7e-6 when the old test was written), and checked it.
    @Test func theSearchWithWideTolerancesEndsOnAPointThatHoldsTheRows() async throws {
        let search = BranchAndBound(engine: Simplex(.dual, tolerances: Tolerances().scaled(by: 100)), deterministic: true)
        let answer = try await search.solve(Self.wide())
        #expect(answer.status == .optimal && answer.finalChecks == 1, "\(answer.status), \(answer.finalChecks)")
        let rows = try #require(answer.violation).rows
        #expect(rows < 1e-9, "the point misses a row by \(rows)")
    }
}
