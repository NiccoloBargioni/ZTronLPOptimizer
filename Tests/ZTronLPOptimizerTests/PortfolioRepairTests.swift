import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// Repair of findings 2 to 4 of the group review of DEF-04: which answers the portfolio's final
// check judges, at which tolerance, and what follows a refusal (specification v0.2 §13.4, row
// DEF-04.10). The review's own tests are in `ReviewDEF04GroupTests.swift`. For each guard there
// are tests that a healthy answer goes through and tests that a wrong one is still refused.

private let inf = Double.infinity
private let failure = SolveStatus.numericalFailure("the returned point failed its final check")

/// A strategy that returns a prepared record at once.
private struct Prepared: SolverStrategy {
    let name: String
    let record: SolveRecord

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { record }

    /// A run that the time limit stopped at the point `x` of a problem with one column.
    static func stopped(_ name: String, at x: Double, on lp: CompiledLP) -> Prepared {
        Prepared(
            name: name,
            record: SolveRecord(
                status: .feasible(stoppedBy: .timeLimit), objectiveValue: lp.objective(at: [x]), primal: [x]))
    }
}

/// A strategy that gives its search another problem than the one it was given, and returns the
/// search's analysis as it is.
private struct Elsewhere: SolverStrategy {
    let other: CompiledLP

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(other, context: context)
    }
}

private enum Models {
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
    /// min x + y, x + y >= 2, x - y >= 1, x + 2y >= 3, x and y in [0, 10]: 7/3 at (5/3, 2/3).
    static let threeRows = lp(
        c: [1, 1], xl: [0, 0], xu: [10, 10],
        rows: [([(0, 1), (1, 1)], 2, inf), ([(0, 1), (1, -1)], 1, inf), ([(0, 1), (1, 2)], 3, inf)])
    /// The least or the greatest x in [0, 10] with a row 1 <= x <= 8.
    static func line(_ sense: ObjectiveSense) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]),
            c: [sense == .minimize ? 1 : -1], sense: sense, xl: [0], xu: [10], rl: [1], ru: [8])
    }
    /// The greatest whole x in [0, 10] with a row x <= `side`, at the cost `cost` for each.
    static func whole(side: Double, cost: Double = -1, integer: Bool = true) -> CompiledLP {
        lp(c: [cost], xl: [0], xu: [10], integers: integer ? [0] : [], rows: [([(0, 1.0)], -inf, side)])
    }

    /// Model 530 of the family `lpwide` of the review of row DEF-04.9 (4 columns, 8 rows), the one
    /// of the review's test of finding 4. A search whose engine has a hundred times the default
    /// tolerances ends on a point that misses a row by 5.7e-6.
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
    static let wideSearch = BranchAndBound(
        engine: Simplex(.dual, tolerances: Tolerances().scaled(by: 100)), deterministic: true)
}

/// The answer of a portfolio with a thread for each strategy, and the statuses of its `.finished`
/// events.
private func run(
    _ strategies: [any SolverStrategy], on lp: CompiledLP
) async throws -> (answer: PortfolioAnalysis, finished: [SolveStatus]) {
    var context = SolveContext()
    context.threads = strategies.count
    let stream = context.makeEventStream()
    let answer = try await Portfolio(strategies).solve(lp, context: context)
    var finished: [SolveStatus] = []
    for await event in stream {
        if case .finished(let status, _) = event { finished.append(status) }
    }
    return (answer, finished)
}

/// The strategies the final check's events name, in the order of the events.
private func refused(in answer: PortfolioAnalysis) -> [String] {
    answer.defenses.filter { $0.kind == .finalCheckFailed }.map { String($0.detail.prefix { $0 != ":" }) }
}

// MARK: - Finding 2: which answers are checked

@Suite struct PortfolioRepairStatusTests {
    /// Healthy. A status that claims no point goes through with all the strategy returned with
    /// it, its point too, however far outside the problem that is.
    @Test func anAnswerThatClaimsNoPointGoesThroughAsItCame() async throws {
        let outside = [-1.0, 20.0]
        let statuses: [SolveStatus] = [
            .infeasible, .infeasibleOrUnbounded, .noSolution(stoppedBy: .timeLimit), .noSolution(stoppedBy: .iterationLimit),
            .numericalFailure("the strategy's own message"),
        ]
        for status in statuses {
            let record = SolveRecord(
                status: status, bound: 1, primal: outside, warnings: ["the strategy's own warning"],
                violation: Violation(bounds: 10, rows: 22))
            let (answer, finished) = try await run([Prepared(name: "stub", record: record)], on: Models.threeRows)
            #expect(answer.status == status, "\(status) became \(answer.status)")
            #expect(answer.primal == outside, "\(status)")
            #expect(answer.violation == record.violation, "\(status): the violation says how far outside")
            #expect(answer.bound == 1, "\(status)")
            #expect(answer.warnings == record.warnings, "\(status): \(answer.warnings)")
            #expect(answer.defenses.isEmpty, "\(status): \(answer.defenses)")
            #expect(finished == [status], "\(status): \(finished)")
        }
    }

    /// Healthy, with the engines: the simplex gives the same answer through a portfolio as
    /// alone, its point, violation, rays and defenses too, on infeasible, unbounded and feasible
    /// models and where an iteration limit stops it.
    @Test func theSimplexGivesItsOwnAnswerThroughAPortfolio() async throws {
        var models = [Models.infeasible, Models.unbounded, Models.threeRows]
        for seed in UInt64(0)..<6 {
            let base = InstanceGenerator.certificateBase(seed)
            models.append(InstanceGenerator.plantedInfeasible(base, seed: seed).lp)
            models.append(InstanceGenerator.plantedUnbounded(base, seed: seed).lp)
            models.append(base.lp)
        }
        var statuses: Set<SolveStatus> = []
        for (k, lp) in models.enumerated() {
            for method in [Simplex.Method.primal, .dual] {
                for limit in [nil, 1, 5] as [Int?] {
                    let member = Simplex(method, maxIterations: limit)
                    let alone = try await member.solve(lp)
                    let through = try await Portfolio([member]).solve(lp)
                    let name = "model \(k), \(method), limit \(limit.map(String.init) ?? "none")"
                    statuses.insert(alone.status)
                    #expect(through.status == alone.status, "\(name): alone \(alone.status), through \(through.status)")
                    #expect(through.primal == alone.primal, "\(name)")
                    #expect(through.violation == alone.violation, "\(name)")
                    #expect(through.defenses == alone.defenses, "\(name): \(through.defenses)")
                    let own = try #require(through.base.unwrap(as: SimplexAnalysis.self), "\(name)")
                    #expect(own.primalRay == alone.primalRay && own.dualRay == alone.dualRay, "\(name)")
                }
            }
        }
        // What the models and the limits are there for.
        let expected: Set<SolveStatus> = [
            .optimal, .infeasible, .unbounded, .noSolution(stoppedBy: .iterationLimit),
        ]
        #expect(statuses.isSuperset(of: expected), "\(statuses)")
    }

    /// Healthy, with every LP strategy of the package and the two that wrap one.
    @Test func everyLPStrategyKeepsItsStatusThroughAPortfolio() async throws {
        let members: [any SolverStrategy] = [
            Simplex(.primal), Simplex(.dual), InteriorPoint(), InteriorPoint(crossover: .none), Automatic(),
            Conditioned(Simplex(.dual)), Portfolio([Simplex(.primal)]), BranchAndBound(),
        ]
        for (name, lp) in [("infeasible", Models.infeasible), ("unbounded", Models.unbounded), ("feasible", Models.threeRows)] {
            for member in members {
                let alone = try await member.solve(lp).status
                let through = try await Portfolio([member]).solve(lp).status
                #expect(through == alone, "\(name), \(member.engineName): alone \(alone), through \(through)")
            }
        }
    }

    /// Healthy. A right "unbounded" is not turned into a failure. On the first hundred models of
    /// the family it goes through as it came. The five models after them are those of the first
    /// 600 whose point misses a bound of the problem as given by more than the check allows, at
    /// one of the two tolerances: there the answer is at least "infeasible or unbounded".
    @Test func aRightUnboundedAnswerIsNeverTurnedIntoAFailure() async throws {
        var unbounded = 0
        for k in Array(0..<100) + [105, 204, 371, 479, 515] {
            let lp = WideModelWithARay.model(k)
            for method in [Simplex.Method.primal, .dual] {
                for scale in [1.0, 100] {
                    let member = Simplex(method, tolerances: Tolerances().scaled(by: scale))
                    let alone = try await member.solve(lp)
                    guard alone.status == .unbounded else { continue }
                    unbounded += 1
                    let through = try await Portfolio([member]).solve(lp)
                    let name = "model \(k), \(method), tolerances times \(scale)"
                    if k < 100 || through.status == .unbounded {
                        #expect(through.status == .unbounded, "\(name): \(through.status)")
                        #expect(through.primal == alone.primal && through.violation == alone.violation, "\(name)")
                        #expect(through.defenses == alone.defenses, "\(name): \(through.defenses)")
                    } else {
                        #expect(through.status == .infeasibleOrUnbounded, "\(name): \(through.status)")
                        #expect(refused(in: through) == [member.engineName], "\(name): \(through.defenses)")
                    }
                    let own = try #require(through.base.unwrap(as: SimplexAnalysis.self), "\(name)")
                    #expect(own.primalRay == alone.primalRay, "\(name): the ray stays with the winner's analysis")
                }
            }
        }
        #expect(unbounded > 380, "\(unbounded) of 420 runs said unbounded: the test shows less than it says")
    }

    /// The defect: "unbounded" for a model that has a ray and no point. The simplex says it of a
    /// few of these models, from a point that its scaled problem holds within the tolerance
    /// (finding F4 of STB-01). Two rows contradict each other by ten times what the independent
    /// checker allows and more, so its point is none of the model: no such answer leaves the
    /// portfolio as "unbounded".
    @Test func anUnboundedAnswerToAModelWithoutAPointDoesNotLeaveAsRight() async throws {
        for gap in [1e-5, 1e-4, 1e-2] {
            // The first forty, and models that the simplex calls unbounded at a gap of 1e-5 or 1e-4.
            for k in Array(0..<40) + [61, 66, 125, 142, 246, 273] {
                let lp = WideModelWithARay.model(k, gap: gap)
                for method in [Simplex.Method.primal, .dual] {
                    for scale in [1.0, 100] {
                        let member = Simplex(method, tolerances: Tolerances().scaled(by: scale))
                        let alone = try await member.solve(lp).status
                        let through = try await Portfolio([member]).solve(lp).status
                        let name = "model \(k), gap \(gap), \(method), tolerances times \(scale)"
                        #expect(through == (alone == .unbounded ? .infeasibleOrUnbounded : alone), "\(name): alone \(alone), through \(through)")
                    }
                }
            }
        }
    }

    /// The rule of the two tests above, without an engine: a refused point takes "unbounded"
    /// back to what the ray shows, a point of the problem leaves it, and so does no point.
    @Test func aRefusedPointTakesUnboundedBackToInfeasibleOrUnbounded() async throws {
        let lp = Models.unbounded
        func answer(_ point: [Double]?) async throws -> (answer: PortfolioAnalysis, finished: [SolveStatus]) {
            let record = SolveRecord(
                status: .unbounded, primal: point, violation: point.map { Violation(of: $0, on: lp) })
            return try await run([Prepared(name: "stub", record: record)], on: lp)
        }
        for outside in [[-1.0, 0], [3, 0]] {
            let (refusal, finished) = try await answer(outside)
            #expect(refusal.status == .infeasibleOrUnbounded, "\(outside): \(refusal.status)")
            #expect(refusal.primal == nil && refusal.violation == nil && refusal.objectiveValue == nil, "\(outside)")
            #expect(refused(in: refusal) == ["stub"], "\(outside): \(refusal.defenses)")
            #expect(refusal.warnings.count == 1, "\(outside): \(refusal.warnings)")
            #expect(finished == [.infeasibleOrUnbounded], "\(outside): \(finished)")
        }
        for healthy in [[1.0, 0], nil] {
            let (kept, finished) = try await answer(healthy)
            #expect(kept.status == .unbounded && kept.primal == healthy, "\(String(describing: healthy)): \(kept.status)")
            #expect(kept.defenses.isEmpty && finished == [.unbounded], "\(String(describing: healthy)): \(kept.defenses)")
        }
    }

    /// The defect the check is for: an answer that is its point is refused where the point is
    /// not the problem's, whatever stopped the run that returned it.
    @Test func anAnswerThatClaimsAPointOutsideTheProblemIsRefused() async throws {
        let lp = Models.threeRows
        let outside = [-1.0, 20.0]
        for status in [.optimal, .feasible(stoppedBy: .timeLimit), .feasible(stoppedBy: .gapReached)] as [SolveStatus] {
            let record = SolveRecord(
                status: status, objectiveValue: lp.objective(at: outside), primal: outside,
                violation: Violation(of: outside, on: lp))
            let (answer, finished) = try await run([Prepared(name: "stub", record: record)], on: lp)
            #expect(answer.status == failure, "\(status) became \(answer.status)")
            #expect(answer.primal == nil && answer.objectiveValue == nil && answer.violation == nil, "\(status)")
            #expect(refused(in: answer) == ["stub"], "\(status): \(answer.defenses)")
            #expect(finished == [failure], "\(status): \(finished)")
        }
    }
}

// MARK: - Finding 3: a race that nobody concluded

@Suite struct PortfolioRepairStoppedRaceTests {
    /// Healthy. The best points are no points of the problem: the best one that is, is returned,
    /// whatever the order of the list, and the refusals of the better ones stay on record.
    @Test func aStoppedRaceReturnsTheBestPointThatPasses() async throws {
        for sense in [ObjectiveSense.minimize, .maximize] {
            let lp = Models.line(sense)
            // From the best objective to the worst.
            let points: [Double] = sense == .minimize ? [-5, 0.5, 2, 3] : [15, 9, 7, 6]
            let names = ["outside a bound", "outside a row", "healthy", "healthy and worse"]
            let members = zip(names, points).map { Prepared.stopped($0, at: $1, on: lp) }
            for first in members.indices {
                let turned = Array(members[first...] + members[..<first])
                for list in [turned, Array(turned.reversed())] {
                    let (answer, finished) = try await run(list, on: lp)
                    let place = "\(sense), listed \(list.map(\.name))"
                    #expect(answer.status == .feasible(stoppedBy: .timeLimit), "\(place): \(answer.status)")
                    #expect(answer.winner == "healthy", "\(place): \(answer.winner)")
                    #expect(answer.primal == [points[2]] && answer.objectiveValue == points[2], "\(place)")
                    #expect(refused(in: answer) == ["outside a bound", "outside a row"], "\(place): \(answer.defenses)")
                    #expect(answer.warnings.count == 2, "\(place), a line for each refusal: \(answer.warnings)")
                    #expect(answer.others.map(\.strategy) == list.map(\.name).filter { $0 != "healthy" }, "\(place)")
                    #expect(finished == [.feasible(stoppedBy: .timeLimit)], "\(place): \(finished)")
                }
            }
        }
    }

    /// Healthy. The best point passes: it is returned, and a worse one that would not pass is
    /// not looked at and leaves no event.
    @Test func aStoppedRaceWithAHealthyBestPointHasNoEvent() async throws {
        for sense in [ObjectiveSense.minimize, .maximize] {
            let lp = Models.line(sense)
            let best = Prepared.stopped("healthy", at: sense == .minimize ? 2 : 7, on: lp)
            let worse = Prepared.stopped("outside and worse", at: sense == .minimize ? 9 : 0.5, on: lp)
            for list in [[best, worse], [worse, best]] {
                let (answer, _) = try await run(list, on: lp)
                #expect(answer.winner == "healthy", "\(sense): \(answer.winner), \(answer.status)")
                #expect(answer.primal == best.record.primal, "\(sense)")
                #expect(answer.defenses.isEmpty, "\(sense): \(answer.defenses)")
            }
        }
    }

    /// The defect: where no incumbent is a point of the problem none is returned. The answer is
    /// the failure of the best one, with an event for each, and not the "no solution" of
    /// another strategy, which would hide that points were claimed.
    @Test func aStoppedRaceWithoutAHealthyPointIsAFailure() async throws {
        let lp = Models.line(.minimize)
        let members = [
            Prepared(name: "stopped with nothing", record: SolveRecord(status: .noSolution(stoppedBy: .timeLimit))),
            Prepared.stopped("outside a row", at: 0.5, on: lp), Prepared.stopped("outside a bound", at: -5, on: lp),
        ]
        let (answer, finished) = try await run(members, on: lp)
        #expect(answer.status == failure, "\(answer.status)")
        #expect(answer.winner == "outside a bound", "\(answer.winner)")
        #expect(answer.primal == nil && answer.objectiveValue == nil && answer.violation == nil)
        #expect(refused(in: answer) == ["outside a bound", "outside a row"], "\(answer.defenses)")
        #expect(finished == [failure], "\(finished)")
    }

    /// What the repair leaves as it was: a winner that concluded and fails its check is the
    /// failure, though another strategy holds a point of the problem.
    @Test func aConcludedRaceDoesNotTurnToAnotherStrategy() async throws {
        let lp = Models.line(.minimize)
        let wrong = Prepared(name: "wrong", record: SolveRecord(status: .optimal, objectiveValue: -5, primal: [-5]))
        let (answer, _) = try await run([Prepared.stopped("healthy", at: 2, on: lp), wrong], on: lp)
        #expect(answer.status == failure, "\(answer.status)")
        #expect(answer.winner == "wrong" && refused(in: answer) == ["wrong"], "\(answer.winner): \(answer.defenses)")
        #expect(answer.primal == nil)
    }
}

// MARK: - Finding 4: at which tolerance

@Suite struct PortfolioRepairToleranceTests {
    /// Healthy. The search checked its point at its own tolerance: the portfolio returns it,
    /// however the search is wrapped on the way.
    @Test func aPointItsSearchCheckedPassesHoweverTheSearchIsWrapped() async throws {
        let lp = Models.wide(), search = Models.wideSearch
        let alone = try await search.solve(lp)
        #expect(alone.status == .optimal && alone.finalChecks == 1, "\(alone.status), \(alone.finalChecks)")
        let wrapped: [any SolverStrategy] = [
            search, Conditioned(search), Portfolio([search]), Conditioned(Portfolio([search])),
            Portfolio([Conditioned(search)]),
        ]
        for strategy in wrapped {
            let through = try await Portfolio([strategy]).solve(lp)
            #expect(through.status == .optimal, "\(strategy.engineName): \(through.status)")
            #expect(through.primal == alone.primal, "\(strategy.engineName)")
            #expect(through.violation == alone.violation, "\(strategy.engineName)")
            #expect(through.defenses.isEmpty, "\(strategy.engineName): \(through.defenses)")
        }
    }

    /// What the repair leaves as it was: the same point from a strategy that did not check it
    /// is held to the default tolerance.
    @Test func aPointNobodyCheckedIsHeldToTheDefaultTolerance() async throws {
        let lp = Models.wide()
        let search = try await Models.wideSearch.solve(lp)
        let record = SolveRecord(
            status: search.status, objectiveValue: search.objectiveValue, bound: search.bound, primal: search.primal,
            violation: search.violation)
        let (answer, _) = try await run([Prepared(name: "stub", record: record)], on: lp)
        #expect(answer.status == failure, "\(answer.status), violation \(String(describing: search.violation))")
    }

    /// The defect a plain "a checked answer is not checked again" would let through: a search
    /// checked its answer, and to another problem than the portfolio's.
    @Test func aSearchsAnswerToAnotherProblemIsRefused() async throws {
        let problem = Models.whole(side: 3.5)
        let same = try await run([Elsewhere(other: problem)], on: problem).answer
        #expect(same.status == .optimal && same.primal == [3], "\(same.status), \(String(describing: same.primal))")
        let twoColumns = Models.lp(
            c: [-1, 0], xl: [0, 0], xu: [10, 10], integers: [0, 1], rows: [([(0, 1.0), (1, 1.0)], -inf, 3.5)])
        for (name, other) in [
            ("a wider row", Models.whole(side: 7.5)), ("another cost", Models.whole(side: 3.5, cost: -2)),
            ("without whole numbers", Models.whole(side: 3.5, integer: false)), ("another column", twoColumns),
        ] {
            let alone = try await Elsewhere(other: other).solve(problem)
            #expect(alone.status == .optimal && alone.finalChecks == 1, "\(name): \(alone.status)")
            let (answer, _) = try await run([Elsewhere(other: other)], on: problem)
            #expect(answer.status == failure, "\(name): \(answer.status), \(String(describing: answer.primal))")
            #expect(answer.primal == nil, "\(name)")
        }
    }
}
