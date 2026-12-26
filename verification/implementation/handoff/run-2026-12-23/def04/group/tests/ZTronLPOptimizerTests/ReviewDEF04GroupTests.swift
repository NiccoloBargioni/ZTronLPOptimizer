import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// Group review of DEF-04 (row DEF-04.10: "the whole group"), the portfolio's side: the final
// check of the portfolio's winner, specification v0.2 §13.4 and row DEF-04.10.
//
// `ReviewDEF04GroupFindingTests`: one failing test per finding, named by what should hold.
// `ReviewDEF04GroupConfirmationTests`: what the review ran and found sound.

private let inf = Double.infinity

/// A strategy that returns a prepared record at once.
private struct Prepared: SolverStrategy {
    let name: String
    let record: SolveRecord

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { record }
}

private enum ReviewDEF04Models {
    static let failure = SolveStatus.numericalFailure("the returned point failed its final check")

    static func lp(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32] = [], rows: [([(Int, Double)], Double, Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.0.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.1), ru: rows.map(\.2), integerColumns: integers)
    }

    /// min x + y, x + y <= -1, x and y >= 0: no point.
    static let infeasible = lp(c: [1, 1], xl: [0, 0], xu: [inf, inf], rows: [([(0, 1), (1, 1)], -inf, -1)])
    /// min -x - y, x - y <= 1, x and y >= 0: no best point.
    static let unbounded = lp(c: [-1, -1], xl: [0, 0], xu: [inf, inf], rows: [([(0, 1), (1, -1)], -inf, 1)])
    /// min x + y, x + y >= 2, x - y >= 1, x + 2y >= 3, x and y in [0, 10]: 7/3 at (5/3, 2/3); the dual
    /// simplex needs more than one step.
    static let threeRows = lp(
        c: [1, 1], xl: [0, 0], xu: [10, 10],
        rows: [([(0, 1), (1, 1)], 2, inf), ([(0, 1), (1, -1)], 1, inf), ([(0, 1), (1, 2)], 3, inf)])
    /// max 3x + 2y + 10, x + y <= 5, x and y in [0, 4]: 24 at (4, 1).
    static let maximization = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
        c: [-3, -2], c0: -10, sense: .maximize, xl: [0, 0], xu: [4, 4], rl: [-inf], ru: [5])
    /// 20 binary columns under 6 knapsack rows, a maximization; the origin is feasible.
    static let mip = InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 12)

    /// Model 530 of the family `lpwide` of the step review and the repair (4 columns, 8 rows, sides of 1e4 to 1e9).
    static func lpwide530() -> CompiledLP {
        let entries: [(Int, Int, Double)] = [(2, 0, 0x1.7d31eb851eb85p+9), (4, 0, 0x1.dcbp+12), (0, 1, 0x1.2d26a9b7f4ce8p-8), (1, 1, -0x1.0c75c4a83b1d1p-5), (3, 1, -0x1.2309p+16), (6, 1, -0x1.58db8bac710ccp-1), (0, 2, -0x1.6f0068db8bac8p-4), (1, 2, -0x1.32d4ccccccccdp+12), (2, 2, -0x1.d0d916872b021p+4), (3, 2, -0x1.fba8826aa8eb5p-4), (5, 2, -0x1.286b59146e4c1p-7), (7, 2, -0x1.510327d2ace0ap-9), (0, 3, -0x1.0df212d77319p+2), (1, 3, 0x1.d94af4f0d844dp-3), (2, 3, 0x1.e6234a87e38ecp-5), (3, 3, -0x1.1f404ea4a8c15p+2), (6, 3, -0x1.0c25aee631f8ap+2), (7, 3, 0x1.8d3d70a3d70a4p+6)]
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 8, cols: 4, entries.map { (row: $0.0, col: $0.1, value: $0.2) }),
            c: [0x1.04fdf3b645a1dp+2, -0x1.251eb851eb852p+1, -0x1.8916872b020c5p+1, 0x1.0d2f1a9fbe76dp+2],
            xl: [0x0p+0, 0x0p+0, 0x0p+0, 0x0p+0],
            xu: [0x1.76724d8fd5cb7p+3, 0x1.c82a6f3f52fc2p+0, 0x1.41d136130c773p-6, 0x1.e519fe3684d5p-7],
            rl: [-0x1.27159e9ee1916p-4, -0x1.81b6b6078981ap+6, 0x1.16c401fb2e63bp+13, -0x1.6d18559d98ec8p+12, 0x1.ec7c4c39a7c1p+13, -.infinity, -0x1.d65d36c03fdddp-4, 0x1.785b8e9e3b39ap+0],
            ru: [.infinity, -0x1.81b6b6078981ap+6, .infinity, -0x1.6d18559d98ec8p+12, .infinity, -0x1.0e8148543c0fbp-13, -0x1.d65d36c03fdddp-4, .infinity],
            integerColumns: [])
    }
}

@Suite struct ReviewDEF04GroupFindingTests {
    /// Finding 2 (high: a healthy answer is refused). The portfolio checks `winner.primal`
    /// whatever the winner's status, and the simplex returns the point it stopped at with
    /// "infeasible". So a right "infeasible" becomes the numerical failure of the final check.
    /// `Portfolio([Simplex(.primal)])` and `Portfolio([Automatic()])` do the same; with
    /// `InteriorPoint()` or `BranchAndBound()` as the member the answer stays "infeasible", and
    /// in a race of the two LP engines it depends on which one wins.
    @Test func anInfeasibleLPStaysInfeasibleThroughAPortfolioOfTheSimplex() async throws {
        let alone = try await Simplex(.dual).solve(ReviewDEF04Models.infeasible)
        let through = try await Portfolio([Simplex(.dual)]).solve(ReviewDEF04Models.infeasible)
        #expect(through.status == alone.status, "alone \(alone.status), through the portfolio \(through.status)")
    }

    /// Finding 2, a second face: a member stopped by its iteration limit says `noSolution` and
    /// returns the point it stopped at (outside a row by 1). The portfolio turns the honest
    /// "stopped, no solution" into a numerical failure.
    @Test func aMemberStoppedByItsIterationLimitStaysStoppedThroughAPortfolio() async throws {
        let member = Simplex(.dual, maxIterations: 1)
        let alone = try await member.solve(ReviewDEF04Models.threeRows)
        let through = try await Portfolio([member]).solve(ReviewDEF04Models.threeRows)
        #expect(through.status == alone.status, "alone \(alone.status), through the portfolio \(through.status)")
    }

    /// Finding 3 (medium). Row DEF-04.10's code comment gives as the reason for returning the
    /// failure that the other members "were stopped when the winner concluded". In a race that
    /// the limit stopped, nobody concluded: both members hold a point, the one with the better
    /// objective is no point of the model, and the healthy point of the other is lost with it.
    @Test func aStoppedRaceWhoseBestPointIsRefusedKeepsTheHealthyPointOfTheOtherMember() async throws {
        let mip = ReviewDEF04Models.mip
        let origin = [Double](repeating: 0, count: mip.n), outside = [Double](repeating: 2, count: mip.n)
        let bad = Prepared(
            name: "bad",
            record: SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: mip.objective(at: outside), primal: outside))
        let good = Prepared(
            name: "good", record: SolveRecord(status: .feasible(stoppedBy: .timeLimit), objectiveValue: 0, primal: origin))
        let answer = try await Portfolio([bad, good]).solve(mip)
        #expect(answer.primal == origin, "\(answer.status), winner \(answer.winner)")
    }

    /// Finding 4 (medium). The search checks its answer at its engine's feasibility tolerance,
    /// the portfolio at `Tolerances().primalFeasibility` whatever its members were built with.
    /// A search built with `Tolerances().scaled(by: 100)` (the panel's `--tolerance-scale 100`)
    /// returns `.optimal` here, rows within 5.7e-6, and the portfolio around it refuses the same
    /// point: 1 of 599 models of the family at this scale, none of 599 at a scale of 10.
    @Test func aPointThatPassedItsSearchsFinalCheckPassesThePortfolios() async throws {
        let lp = ReviewDEF04Models.lpwide530()
        let search = BranchAndBound(engine: Simplex(.dual, tolerances: Tolerances().scaled(by: 100)), deterministic: true)
        let alone = try await search.solve(lp)
        let through = try await Portfolio([search]).solve(lp)
        #expect(through.status == alone.status, "alone \(alone.status), through the portfolio \(through.status)")
    }
}

@Suite struct ReviewDEF04GroupConfirmationTests {
    /// With `InteriorPoint()` or `BranchAndBound()` as the member, and through `Automatic()`
    /// alone (an LP does not go through a portfolio there), "infeasible" stays what it is.
    @Test func anInfeasibleLPStaysInfeasibleWhereTheMemberReturnsNoPoint() async throws {
        let lp = ReviewDEF04Models.infeasible
        #expect(try await Portfolio([InteriorPoint()]).solve(lp).status == .infeasible)
        #expect(try await Portfolio([BranchAndBound()]).solve(lp).status == .infeasible)
        #expect(try await Automatic().solve(lp).status == .infeasible)
    }

    /// "Unbounded" is kept, with the point the engine returned and no objective.
    @Test func anUnboundedLPStaysUnboundedThroughAPortfolio() async throws {
        for member in [Simplex(.primal), Simplex(.dual)] {
            let answer = try await Portfolio([member]).solve(ReviewDEF04Models.unbounded)
            #expect(answer.status == .unbounded, "\(answer.status)")
            #expect(answer.objectiveValue == nil)
            #expect(answer.defenses.isEmpty, "\(answer.defenses)")
        }
        #expect(try await Portfolio([BranchAndBound()]).solve(ReviewDEF04Models.unbounded).status == .unbounded)
    }

    /// A maximization with a constant in its objective: the answer's objective is in the
    /// model's sense with the constant, the check compares in that sense, and an objective with
    /// its sign turned or without the constant is refused.
    @Test func theCheckComparesTheObjectiveInTheModelsSenseWithItsConstant() async throws {
        let lp = ReviewDEF04Models.maximization
        for member in [Simplex(.dual) as any SolverStrategy, InteriorPoint(), BranchAndBound()] {
            let answer = try await Portfolio([member]).solve(lp)
            #expect(answer.status == .optimal, "\(answer.status)")
            #expect(abs((answer.objectiveValue ?? 0) - 24) <= 1e-6, "\(String(describing: answer.objectiveValue))")
            #expect(answer.defenses.isEmpty, "\(answer.defenses)")
        }
        for wrong in [-24.0, 14.0] {
            let stub = Prepared(name: "stub", record: SolveRecord(status: .optimal, objectiveValue: wrong, primal: [4, 1]))
            let answer = try await Portfolio([stub]).solve(lp)
            #expect(answer.status == ReviewDEF04Models.failure, "\(wrong): \(answer.status)")
            #expect(answer.primal == nil && answer.objectiveValue == nil)
        }
        let right = Prepared(name: "stub", record: SolveRecord(status: .optimal, objectiveValue: 24, primal: [4, 1]))
        #expect(try await Portfolio([right]).solve(lp).status == .optimal)
    }

    /// The author's open choice "the portfolio's check uses exact integrality", after the repair
    /// of row DEF-04.9: the portfolio calls the search's own rule, so an integer column within
    /// 1e-6 of a whole number is accepted as the checker accepts it, and one farther is not; a
    /// row is accepted to 1e-6 * max(1, |side|) too. The two checks differ only in the
    /// feasibility they hand to the first half of the rule (finding 4).
    @Test func thePortfoliosRuleIsTheSearchsAfterTheRepair() async throws {
        let whole = ReviewDEF04Models.lp(c: [-1], xl: [0], xu: [10], integers: [0], rows: [([(0, 1.0)], -inf, 3.5)])
        func answer(_ lp: CompiledLP, at v: Double) async throws -> SolveStatus {
            let stub = Prepared(name: "stub", record: SolveRecord(status: .optimal, objectiveValue: -v, primal: [v]))
            return try await Portfolio([stub]).solve(lp).status
        }
        #expect(try await answer(whole, at: 3 - 9e-7) == .optimal)
        #expect(try await answer(whole, at: 3 - 1.1e-6) == ReviewDEF04Models.failure)
        #expect(try await answer(whole, at: 2.5) == ReviewDEF04Models.failure)
        let unit = ReviewDEF04Models.lp(c: [-1], xl: [0], xu: [10], rows: [([(0, 1.0)], -inf, 1)])
        #expect(try await answer(unit, at: 1 + 9e-7) == .optimal)
        #expect(try await answer(unit, at: 1 + 5e-6) == ReviewDEF04Models.failure)
    }

    /// A race stopped before it began returns "no solution", with no point and no event of the
    /// final check; a portfolio inside a portfolio hands the failure on unchanged.
    @Test func aStoppedRaceWithoutAPointAndANestedPortfolio() async throws {
        let mip = ReviewDEF04Models.mip
        var none = SolveContext()
        none.timeLimit = 0
        let stopped = try await Portfolio([BranchAndBound(), CPSAT()]).solve(mip, context: none)
        #expect(stopped.status == .noSolution(stoppedBy: .timeLimit), "\(stopped.status)")
        #expect(stopped.primal == nil && stopped.defenses.isEmpty)

        let outside = [Double](repeating: 2, count: mip.n)
        let wrong = Prepared(
            name: "wrong", record: SolveRecord(status: .optimal, objectiveValue: mip.objective(at: outside), primal: outside))
        let nested = try await Portfolio([Portfolio([wrong])]).solve(mip)
        #expect(nested.status == ReviewDEF04Models.failure, "\(nested.status)")
        #expect(nested.primal == nil)
    }
}
