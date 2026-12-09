import Testing
import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// The simplex's answers carry the absolute violation of their point (specification v0.2 §4.3,
// step STB-04.2): the record of a solve that returns a point holds
// `original.maxViolation(at:)` of that point, measured on the problem as it was given, and a
// record without a point holds none. `Simplex.solve` builds a record with a point at three
// places: `postsolved`, and the two answers of a model presolve solves completely (its
// optimum, and "unbounded" along a column that is in no row), which do not pass through
// `postsolved` (review of STB-04.1, finding 2). An answer of "infeasible" has none, as the
// step's row says, although the simplex returns a point with it; with
// `Simplex(infeasiblePointViolation: .measured)` it has that point's (the owner, 2026-12-08:
// both are built, the row's is the default, which one stays is decided on measurements).

@Suite struct SimplexViolationTests {
    /// What the record must hold for the point it returns.
    static func measured(_ lp: CompiledLP, at x: [Double]) -> Violation {
        let violation = lp.maxViolation(at: x)
        return Violation(bounds: violation.bounds, rows: violation.rows)
    }

    @Test(arguments: bothMethods)
    func simplexAnswersCarryTheirViolation(_ method: Simplex.Method) async throws {
        let suite = InstanceGenerator.constructedSuite(count: 10, seed: 402)
        #expect(suite.count == 10)
        for instance in suite {
            let analysis = try await Simplex(method).solve(instance.lp)
            #expect(analysis.status == .optimal, "seed \(instance.seed): \(analysis.status)")
            let x = try #require(analysis.primal, "seed \(instance.seed)")
            let violation = try #require(analysis.violation, "seed \(instance.seed): a point and no violation")
            #expect(violation.rows <= 1e-7, "seed \(instance.seed): \(violation.rows)")
            // The value is the measure of the returned point on the problem as given.
            #expect(violation == Self.measured(instance.lp, at: x), "seed \(instance.seed)")
        }

        // x + y ≤ 1 and x + y ≥ 3 with x, y ≥ 0: infeasible, with and without presolve.
        let infeasible = denseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [-inf, 3], ru: [1, inf])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(infeasible)
            #expect(analysis.status == .infeasible)
            #expect(analysis.violation == nil, "presolve \(presolve): \(String(describing: analysis.violation))")
        }
    }

    @Test(arguments: bothMethods)
    func aModelPresolveSolvesCarriesItsViolation(_ method: Simplex.Method) async throws {
        // min x + 2y with the singleton rows x ≥ 1 and y ≥ 2: presolve turns the rows into
        // bounds and fixes both columns. The optimum is (1, 2).
        let bounded = denseLP(c: [1, 2], rows: [[1, 0], [0, 1]], rl: [1, 2], ru: [inf, inf])
        // z is in no row and improves forever: alone, and beside a column presolve fixes.
        let alone = denseLP(c: [-1], rows: [], rl: [], ru: [])
        let beside = denseLP(c: [1, -1], rows: [[1, 0]], rl: [1], ru: [inf])

        for (lp, status) in [(bounded, SolveStatus.optimal), (alone, .unbounded), (beside, .unbounded)] {
            // The answer is one of the two records of `case .solved`, not `postsolved`'s.
            #expect(Presolve.run(lp).outcome == .solved, "rows \(lp.m), columns \(lp.n)")
            let analysis = try await Simplex(method).solve(lp)
            #expect(analysis.status == status)
            #expect(analysis.iterations == 0)
            let x = try #require(analysis.primal)
            let violation = try #require(analysis.violation, "\(status): a point and no violation")
            #expect(violation == Self.measured(lp, at: x))
        }
    }

    /// Found while building the step, shown as it is built: the simplex returns a point with
    /// an answer of "infeasible" too (where its run ended), so the row's "whenever a point is
    /// returned" and its "an infeasible LP has `nil`" disagree there. Built as the row's test
    /// says: that point has no violation in the record, though it exceeds a bound of the model.
    /// This is the default (`.omitted`); the other sentence is `.measured`, below. Which of the
    /// two stays is the owner's decision, on measurements (specification §13.17 item 15).
    @Test(arguments: bothMethods)
    func demonstration_anInfeasibleAnswerReturnsAPointAndNoViolation(_ method: Simplex.Method) async throws {
        let infeasible = denseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [-inf, 3], ru: [1, inf])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(infeasible)
            #expect(analysis.status == .infeasible)
            let x = try #require(analysis.primal, "presolve \(presolve): no point")
            let measured = Self.measured(infeasible, at: x)
            #expect(max(measured.bounds, measured.rows) > 0.5, "presolve \(presolve): \(measured)")
            #expect(analysis.violation == nil)
        }
    }

    /// The other choice, on request: with `.measured` the point of an "infeasible" answer
    /// carries its violation, like every other point the simplex returns.
    @Test(arguments: bothMethods)
    func onRequestAnInfeasibleAnswerCarriesTheViolationOfItsPoint(_ method: Simplex.Method) async throws {
        let infeasible = denseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [-inf, 3], ru: [1, inf])
        for presolve in [true, false] {
            let strategy = Simplex(method, presolve: presolve, infeasiblePointViolation: .measured)
            let analysis = try await strategy.solve(infeasible)
            #expect(analysis.status == .infeasible)
            let x = try #require(analysis.primal, "presolve \(presolve): no point")
            let violation = try #require(analysis.violation, "presolve \(presolve): a point and no violation")
            #expect(violation == Self.measured(infeasible, at: x), "presolve \(presolve)")
            #expect(max(violation.bounds, violation.rows) > 0.5, "presolve \(presolve): \(violation)")
        }
    }

    /// The row's behaviour is the default, and the switch reaches "infeasible" answers only: an
    /// optimum, an unbounded answer and a model presolve solves have, with both settings, the
    /// violation of the point they return.
    @Test(arguments: bothMethods)
    func theSwitchDefaultsToTheRowAndLeavesTheOtherAnswersAlone(_ method: Simplex.Method) async throws {
        #expect(Simplex(method).infeasiblePointViolation == .omitted)
        #expect(Simplex().infeasiblePointViolation == .omitted)

        let optima = InstanceGenerator.constructedSuite(count: 3, seed: 402).map(\.lp)
        let unbounded = denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-inf, -inf], ru: [1, 2])
        let solvedByPresolve = denseLP(c: [1, 2], rows: [[1, 0], [0, 1]], rl: [1, 2], ru: [inf, inf])
        for lp in optima + [unbounded, solvedByPresolve] {
            let asTheRowSays = try await Simplex(method).solve(lp)
            for setting in [Simplex.InfeasiblePointViolation.omitted, .measured] {
                let analysis = try await Simplex(method, infeasiblePointViolation: setting).solve(lp)
                #expect(analysis.status == asTheRowSays.status, "\(setting)")
                let x = try #require(analysis.primal, "\(setting)")
                #expect(analysis.violation == Self.measured(lp, at: x), "\(setting), \(analysis.status)")
            }
        }
    }

    /// "Whenever a point is returned": the answers of `postsolved` that are not an optimum.
    @Test(arguments: bothMethods)
    func aPointThatIsNotAnOptimumCarriesItsViolationToo(_ method: Simplex.Method) async throws {
        // min −x − y  s.t.  x − y ≤ 1,  −x + y ≤ 2,  x, y ≥ 0: unbounded along (1, 1), from a
        // vertex the engine reached.
        let unbounded = denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-inf, -inf], ru: [1, 2])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(unbounded)
            #expect(analysis.status == .unbounded)
            let x = try #require(analysis.primal)
            #expect(analysis.violation == Self.measured(unbounded, at: x), "presolve \(presolve)")
        }

        // Stopped at an iteration limit: the iterate is returned, with whatever it violates.
        let lp = try NetlibFixtures.load("share2b")
        let stopped = try await Simplex(method, maxIterations: 5).solve(lp)
        #expect(stopped.status.stopReason == .iterationLimit)
        let x = try #require(stopped.primal)
        #expect(stopped.violation == Self.measured(lp.relaxed(), at: x))
    }
}

// The fix cycle of the closing review of group STB-04, B4: three gaps of the review of STB-04.2
// (`verification/implementation/handoff/review-stb04-2/report.md`), each closed by a test that
// kills the mutant the review names (`records/mutants.tsv` of the fix kit).
extension SimplexViolationTests {
    /// Finding 2, "measured last". A run whose "unbounded" is withdrawn twice
    /// (`faults.rejectedRays`) ends as a numerical failure, which has no point of its own; on a
    /// model with an empty improving column `postsolved` answers "unbounded" with the vertex the
    /// run ended on, set after the run's own point. What should hold: the record carries the
    /// violation of that point. (Mutant: the measure moved before the block that sets it.)
    @Test(arguments: bothMethods)
    func theWithdrawnClaimsPointCarriesItsViolation(_ method: Simplex.Method) async throws {
        let lp = UnboundedClaimTests.twoRowsAndAnEmptyImprovingColumn()
        let pre = Presolve.run(lp, mode: .full)
        var engine = Simplex(method).makeEngine(for: pre.reduced, context: SolveContext())
        engine.faults.rejectedRays = 2
        let failed = try await UnboundedClaimTests.run(&engine, method)
        #expect(failed.status == .numericalFailure(Simplex.unverifiedRay), "\(failed.status)")
        #expect(!failed.hasPrimalPoint)
        let analysis = Simplex.postsolved(failed, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        let x = try #require(analysis.primal)
        #expect(analysis.violation == Self.measured(lp, at: x), "\(String(describing: analysis.violation))")
    }

    /// Finding 3, "a record without a point holds none": a numerical failure through
    /// `postsolved`, and the answer of a crossed bound, which `solve` builds before presolve.
    /// (Mutants: a violation of (0, 0) where `postsolved` has no point; one given to the answer of
    /// a crossed bound.)
    @Test(arguments: bothMethods)
    func aRecordWithoutAPointHasNoViolation(_ method: Simplex.Method) async throws {
        let lp = UnboundedClaimTests.twoRowsAndAnEmptyImprovingColumn()
        let pre = Presolve.run(lp, mode: .full)
        var engine = Simplex(method).makeEngine(for: pre.reduced, context: SolveContext())
        engine.faults.rejectedRays = 2
        var broken = try await UnboundedClaimTests.run(&engine, method)
        broken.status = .numericalFailure("the basis could not be factored")
        let failure = Simplex.postsolved(broken, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(failure.status == .numericalFailure("the basis could not be factored"), "\(failure.status)")
        #expect(failure.primal == nil)
        #expect(failure.violation == nil, "\(String(describing: failure.violation))")

        // x in [2, 1]: a crossed bound.
        let crossed = denseLP(c: [1], rows: [[1]], rl: [0], ru: [5], xl: [2], xu: [1])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(crossed)
            #expect(analysis.status == .infeasible, "presolve \(presolve): \(analysis.status)")
            #expect(analysis.primal == nil, "presolve \(presolve)")
            #expect(analysis.violation == nil, "presolve \(presolve): \(String(describing: analysis.violation))")
        }
    }

    /// Finding 5: the switch's control covers optima, an unbounded answer and a model presolve
    /// solves; this is the stop. A run stopped at an iteration limit returns its iterate, with
    /// the iterate's violation, under both settings. (Mutant: `.measured` drops the violation of
    /// a stopped answer.)
    @Test(arguments: bothMethods)
    func theSwitchLeavesAStoppedAnswerAlone(_ method: Simplex.Method) async throws {
        let lp = try NetlibFixtures.load("share2b")
        for setting in [Simplex.InfeasiblePointViolation.omitted, .measured] {
            let stopped = try await Simplex(method, maxIterations: 5, infeasiblePointViolation: setting).solve(lp)
            #expect(stopped.status.stopReason == .iterationLimit, "\(setting): \(stopped.status)")
            let x = try #require(stopped.primal, "\(setting)")
            #expect(stopped.violation == Self.measured(lp.relaxed(), at: x), "\(setting)")
        }
    }
}

// The fix cycle of the closing review of group STB-04, B9: two findings of the review of
// STB-04.2 that are the owner's choices, shown as the code answers today. Neither is a repair
// request; each holds the behaviour a decision would change.
extension SimplexViolationTests {
    /// Finding 1 (the owner's; the older finding of `ScaledInputTests`). A problem that arrives
    /// scaled, solved with the presolve off: the point comes back in the space before the first
    /// scaling, and the violation is measured on the problem that arrived, as the objective is
    /// read there. The point is the optimum (2, 0.006) of the problem before scaling, where it
    /// misses nothing; on the problem that arrived the record says rows 2.72 (measured: (0,
    /// 2.724609375), both methods).
    @Test(arguments: bothMethods)
    func demonstration_aScaledInputWithoutPresolveIsMeasuredAcrossTwoSpaces(_ method: Simplex.Method) async throws {
        let plain = ScaledInputTests.plain()
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        let analysis = try await Simplex(method, presolve: false).solve(arrived)
        #expect(analysis.status == .optimal)
        let x = try #require(analysis.primal)
        let onArrived = Self.measured(arrived, at: x)
        let onPlain = Self.measured(plain, at: x)
        #expect(analysis.violation == onArrived, "the record measures the problem that arrived")
        #expect(onPlain == Violation(bounds: 0, rows: 0), "\(onPlain)")
        #expect(onArrived.rows > 1, "\(onArrived)")
    }

    /// Finding 9 (the owner's: which problem "as given" means). Under an incremental warm start
    /// the bound changes are applied to the problem before it is solved, and the violation is
    /// measured on that problem, not on the one handed to `solve`. Here the change widens x ≤ 1
    /// to x ≤ 5 and the optimum is x = 5: (0, 0) on the problem with the change, a bound
    /// exceeded by 4 on the problem as handed in.
    @Test(arguments: bothMethods)
    func demonstration_underAnIncrementalWarmStartTheChangedProblemIsMeasured(_ method: Simplex.Method) async throws {
        // max x + y with x in [0, 1], y in [0, 1], x + y ≤ 10.
        let lp = denseLP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [10], xu: [1, 1], sense: .maximize)
        let first = try await Simplex(method).solve(lp)
        #expect(first.status == .optimal)
        let change = BoundChange(column: 0, lower: 0, upper: 5)
        var context = SolveContext()
        context.warmStart = .incremental(parent: first.basis, changes: [change])
        let warm = try await Simplex(method).solve(lp, context: context)
        #expect(warm.status == .optimal, "\(warm.status)")
        let x = try #require(warm.primal)
        #expect(x == [5, 1], "\(x)")
        #expect(warm.violation == Self.measured(lp.applying([change]), at: x))
        #expect(warm.violation == Violation(bounds: 0, rows: 0))
        #expect(Self.measured(lp, at: x) == Violation(bounds: 4, rows: 0))
    }
}
