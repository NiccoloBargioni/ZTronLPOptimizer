import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Repair of group DEF-01, finding I (specification v0.2 §4.1, §4.2): what a solve answers on a
// linear program that is unbounded, where its engine said so with a ray that the rule of §4.1
// refuses.
//
// The relaxation of MIPLIB 2017's `supportcase35` falls for ever along five of its columns, whose
// costs are -19.5, three times 6.49999976158142, and 0: by 7.15e-7 a unit, where the terms add up
// to 39. The rule asks for a fall of a ten-millionth of the terms, 3.9e-6, so it refuses the ray,
// although no row and no column stops it by any amount. The solve then kept the answer of its
// scaled run, which missed by 2.4 tolerances, and called -76800 the optimum; a point of the
// model with -448327 is known. `UnboundedRelaxationCorpusTests` has the instance.
//
// The loops here are that one in small. What is said of them is proved in
// `verification/lean/ThinRays.lean`: `the_loop_is_unbounded`,
// `the_kept_answer_misses_by_seven_tolerances`, `a_clean_measure_does_not_prove_an_optimum`,
// `the_held_loop_has_an_optimum`, `the_kept_answer_is_far_from_it`.

@Suite struct UnboundedAfterRefusedRayTests {
    /// min -19.5·x1 + q·(x2 + x3 + x4) with x1 = x2 = x3 = x4 = 1 + `entry`·x5 and x >= 0, where
    /// q is 6.5 less 2^-26: along (`entry`, `entry`, `entry`, `entry`, 1) the objective falls by
    /// 3·2^-26 for each unit of x1. With `falls` false q is 6.5 and 2^-26 more, the objective
    /// rises by as much, and the optimum is 3·2^-26 at x5 = 0. With `stop` one more row,
    /// `stop`·x1 <= 1, holds the loop.
    static func loop(entry: Double, falls: Bool = true, stop: Double? = nil) -> CompiledLP {
        let q = falls ? 6.5 - 0x1p-26 : 6.5 + 0x1p-26
        var rows: [[Double]] = [[1, 0, 0, -1, 0], [0, 1, 0, 0, -entry], [0, -1, 1, 0, 0], [0, 0, -1, 1, 0]]
        var rl: [Double] = [0, 1, 0, 0]
        var ru = rl
        if let stop {
            rows.append([stop, 0, 0, 0, 0])
            rl.append(-.infinity)
            ru.append(1)
        }
        return denseLP(c: [-19.5, q, q, q, 0], rows: rows, rl: rl, ru: ru)
    }

    static func ray(entry: Double) -> [Double] { [entry, entry, entry, entry, 1] }
    static let start: [Double] = [1, 1, 1, 1, 0]
    static let fall = 3 * 0x1p-26

    /// Whether `ray` is a ray of a loop with no tolerance. Every number of a loop, and of the rays
    /// asked about, has a few binary digits, so these sums are exact.
    static func holdsExactly(_ ray: [Double], on lp: CompiledLP) -> Bool {
        guard ray.count == lp.n, ray.allSatisfy(\.isFinite) else { return false }
        for j in 0..<lp.n where (lp.xl[j].isFinite && ray[j] < 0) || (lp.xu[j].isFinite && ray[j] > 0) { return false }
        let activity = lp.a.multiply(ray)
        for i in 0..<lp.m where (lp.rl[i].isFinite && activity[i] < 0) || (lp.ru[i].isFinite && activity[i] > 0) {
            return false
        }
        return zip(lp.c, ray).reduce(0) { $0 + $1.0 * $1.1 } < 0
    }

    static let failure = SolveStatus.numericalFailure(Simplex.unverifiedRay)

    // MARK: What must hold

    /// The defect. The program is unbounded: a feasible point and an exact ray are handed to it.
    @Test(arguments: bothMethods, [8.0, 16.0])
    func anUnboundedLoopIsNotAnsweredOptimal(_ method: Simplex.Method, entry: Double) async throws {
        let lp = Self.loop(entry: entry)
        #expect(lp.a.multiply(Self.start) == [0, 1, 0, 0] && Self.holdsExactly(Self.ray(entry: entry), on: lp))
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(answer.status != .optimal, "presolve \(presolve): \(answer.status), \(answer.warnings)")
        }
    }

    /// The better end: the claim, with a ray that holds with no tolerance.
    @Test(arguments: bothMethods, [8.0, 16.0])
    func theLoopIsAnsweredUnboundedWithARayThatHoldsExactly(_ method: Simplex.Method, entry: Double) async throws {
        let lp = Self.loop(entry: entry)
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(answer.status == .unbounded, "presolve \(presolve): \(answer.status)")
            let ray = answer.primalRay ?? []
            #expect(Self.holdsExactly(ray, on: lp), "presolve \(presolve): \(ray)")
            #expect(lp.maxViolation(at: answer.primal ?? []).rows <= 1e-9, "presolve \(presolve)")
            #expect(answer.objectiveValue == nil && answer.bound == nil, "presolve \(presolve)")
        }
    }

    /// Where the claim stays refused (the engine's check is made to refuse it both times), the
    /// scaled run's answer, 2.4 or 7.2 tolerances out, is no answer in its place: its multipliers
    /// put no bound under the objective, so nothing speaks against the claim.
    @Test(arguments: bothMethods, [8.0, 16.0])
    func aNearAnswerWithNoBoundIsNotKeptBesideARefusedClaim(_ method: Simplex.Method, entry: Double) async throws {
        let lp = Self.loop(entry: entry)
        let run = try await SecondRunTests.scaledRun(lp, method)
        #expect(Simplex.isNear(run.first, on: lp, tolerances: .default), "\(run.left)")
        #expect(lp.dualBound(y: run.first.y) == nil)
        var faults = SimplexFaultInjection()
        faults.rejectedRays = 2
        let answer = try await ChosenAnswerTests.secondRun(run.strategy, first: run.first, on: lp, faults: faults)
        #expect(answer.outcome.status == .numericalFailure(Simplex.unverifiedRay), "\(answer.outcome.status)")
        #expect(answer.outcome.primalRay == nil && !answer.outcome.status.isOptimal)
        let said = answer.outcome.warnings.last ?? ""
        #expect(said.contains("\(run.left.dual)") && said.contains("unbounded"), "\(said)")
        #expect(answer.heard.last == said)
    }

    /// The same rule at the second solve of a postsolved answer that does not hold (§13.1, D1).
    /// min -2e-7·x + w with 0.3·x = 0.1·y, x, y >= 0 and w = 1: the objective falls for ever along
    /// (1, 3), too little for `rayCheck`, and the doubles of 0.3 and 0.1 do not cancel along it, so
    /// no whole numbers prove it. The answer x = y = 0 misses by 2 tolerances on x, which has no
    /// upper bound.
    @Test(arguments: bothMethods)
    func aPostsolvedAnswerThatLeavesTheClaimOpenIsNotKept(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-2e-7, 0, 1], rows: [[0.3, -0.1, 0]], rl: [0], ru: [0], xl: [0, 0, 1], xu: [.infinity, .infinity, 1])
        #expect(lp.rayCheck([1, 3, 0]) == 0 && lp.wholeRay(near: [1, 3, 0]) == nil)
        let pre = Presolve.run(lp, options: Presolve.Options(rules: .fixedColumns))
        #expect(!pre.isIdentityMapping && pre.unboundedColumn == nil)
        let missed = SimplexAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: 1, bound: 1, primal: [0, 0, 1], dual: [0], reducedCosts: [-2e-7, 0, 1, 0]),
            method: method, basis: Basis(status: [.atLower, .basic, .fixed, .fixed], basic: [1]), iterations: 3,
            phase1Iterations: 0, refactorizations: 1, degeneracy: 0, primalRay: nil, dualRay: nil)
        let answer = try await Simplex(method).certifiedAfterPostsolve(
            missed, reducedRun: nil, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: .none, warnings: ["a warning of the solve"])
        #expect(answer.status == Self.failure, "\(answer.status)")
        #expect(answer.objectiveValue == nil && answer.bound == nil && answer.primalRay == nil)
        #expect(answer.postsolveViolation?.dual == 2e-7 && answer.postsolveRepairs == 1)
        #expect(answer.iterations >= 3 && answer.warnings.first == "a warning of the solve")
        #expect(answer.warnings.contains { $0.contains("unbounded") && $0.contains("2e-07") }, "\(answer.warnings)")
        #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(answer.defenses)")
        #expect(answer.defenses.first?.detail.contains("neither answer was taken") == true, "\(answer.defenses)")
    }

    // MARK: What must not be refused

    /// The healthy twin of the loop: its objective rises by what the other's falls.
    @Test(arguments: bothMethods, [8.0, 16.0])
    func theLoopThatRisesKeepsItsOptimum(_ method: Simplex.Method, entry: Double) async throws {
        let lp = Self.loop(entry: entry, falls: false)
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(answer.status == .optimal, "presolve \(presolve): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? .nan) - Self.fall) <= 1e-12, "\(String(describing: answer.objectiveValue))")
        }
    }

    /// A near answer whose own multipliers bound the objective from below disproves the claim, and
    /// is kept beside it as before. `KeptAnswerTests.rowLP`: 5 tolerances out, every column boxed.
    @Test(arguments: bothMethods)
    func aNearAnswerWithABoundIsKeptBesideARefusedClaim(_ method: Simplex.Method) async throws {
        let (lp, optimum) = KeptAnswerTests.rowLP(c1: 5e-7)
        let run = try await SecondRunTests.scaledRun(lp, method)
        let bound = try #require(lp.dualBound(y: run.first.y, tolerance: 0)).bound
        #expect(bound <= optimum && optimum <= run.first.objective, "\(bound), \(optimum), \(run.first.objective)")
        var withdrawn = run.first
        withdrawn.status = .numericalFailure(Simplex.unverifiedRay)
        var claimed = run.first
        claimed.status = .unbounded
        claimed.primalRay = [0, 1]
        for second in [withdrawn, claimed] {
            let kept = Simplex.resolved(first: run.first, second: second, on: lp, tolerances: .default)
            #expect(UnscaledResolveTests.isTheAnswer(of: run.first, kept.outcome), "\(second.status): \(kept.outcome.status)")
            #expect(kept.warning?.contains("\(run.left.dual)") == true, "\(kept.warning ?? "")")
        }
    }

    /// The same with a column that has no upper bound and is basic in a row of its own, 0.3·z = 0.9:
    /// its reduced cost is zero up to the rounding of a quotient, and for some of the costs below
    /// that rounding leans on the bound that is missing. It is no reason to refuse the answer: what
    /// it misses beyond the tolerance is on a column that has both bounds.
    @Test(arguments: bothMethods)
    func theRoundingOfABasicColumnIsNoReasonToRefuseANearAnswer(_ method: Simplex.Method) async throws {
        var leaning = 0
        for cost in [0.1, 0.2, 0.7, 1.1, 1.3, 1.7, 2.3] {
            let lp = denseLP(
                c: [-1, -5e-7, cost], rows: [[1e-20, 1, 0], [0, 0, 0.3]], rl: [-.infinity, 0.9], ru: [1, 0.9],
                xu: [10, 10, .infinity])
            let run = try await SecondRunTests.scaledRun(lp, method)
            #expect(Simplex.isNear(run.first, on: lp, tolerances: .default), "cost \(cost): \(run.left)")
            #expect(lp.dualBound(y: run.first.y) != nil, "cost \(cost)")
            if lp.dualBound(y: run.first.y, tolerance: 0) == nil { leaning += 1 }
            var withdrawn = run.first
            withdrawn.status = .numericalFailure(Simplex.unverifiedRay)
            let kept = Simplex.resolved(first: run.first, second: withdrawn, on: lp, tolerances: .default)
            #expect(UnscaledResolveTests.isTheAnswer(of: run.first, kept.outcome), "cost \(cost): \(kept.outcome.status)")
        }
        #expect(leaning > 0, "no cost of the list shows the rounding")
    }

    /// The same beside a cost of 1e10, in numbers written down here: the rounding of the reduced
    /// cost of the basic z is up to 1.8e-6, and for three of the costs it leans on the bound that is
    /// missing by more than 1e-7, so `CompiledLP.dualBound` finds no floor under these answers.
    /// What they miss is still on the column that has both bounds, and they are kept.
    @Test func theRoundingBesideLargeTermsIsNoReasonToRefuseANearAnswer() async throws {
        var withoutAFloor = 0
        for cost in [0.1, 0.2, 0.7, 1.1, 1.3, 1.7, 2.3] {
            let large = 1e10
            let lp = denseLP(
                c: [-1, -5e-7, cost, large], rows: [[1e-20, 1, 0, 0], [0, 0, 0.3, 0.1], [0, 0, 0.7, 0.9]],
                rl: [-.infinity, 0.4, 1.6], ru: [1, 0.4, 1.6], xu: [10, 10, .infinity, .infinity])
            var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
            var first = try await UnboundedClaimTests.run(&engine, .dual)
            first.status = .optimal
            first.x = [10, 0, 1, 1]
            first.y = [0, (0.9 * cost - 0.7 * large) / 0.2, (0.3 * large - 0.1 * cost) / 0.2]
            first.d = lp.reducedCosts(forDuals: first.y)
            // As the engine writes them: the basic columns, and the first row's slack.
            for j in 2...4 { first.d[j] = 0 }
            first.basis = Basis(status: [.atUpper, .atLower, .basic, .basic, .basic, .fixed, .fixed], basic: [2, 3, 4])
            let missed = Simplex.unscaledViolation(of: first, on: lp, tolerances: .default)
            #expect(missed == Simplex.UnscaledViolation(primal: 0, dual: 5e-7), "cost \(cost): \(String(describing: missed))")
            if lp.dualBound(y: first.y) == nil { withoutAFloor += 1 }
            var withdrawn = first
            withdrawn.status = .numericalFailure(Simplex.unverifiedRay)
            let kept = Simplex.resolved(first: first, second: withdrawn, on: lp, tolerances: .default)
            #expect(UnscaledResolveTests.isTheAnswer(of: first, kept.outcome), "cost \(cost): \(kept.outcome.status)")
        }
        #expect(withoutAFloor == 3, "\(withoutAFloor)")
    }

    // MARK: What is still refused

    /// The loop held at x1 = 10^12: its direction misses the last row by 10^-12 a unit, far within
    /// every tolerance, and the optimum is -44703. A ray that is wrong by that little proves
    /// nothing, and the claim is refused: by the engine's check, and by the table.
    @Test(arguments: bothMethods)
    func aDirectionThatARowStopsIsStillRefused(_ method: Simplex.Method) async throws {
        let lp = Self.loop(entry: 16, stop: 1e-12)
        let direction = Self.ray(entry: 16)
        #expect(!Self.holdsExactly(direction, on: lp))
        #expect(lp.a.multiply(direction).last == 1.6e-11 && lp.rayCheck(direction) == 0)

        let answer = try await Simplex(method, presolve: false).solve(lp)
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) / (-Self.fall * 1e12) - 1) <= 1e-6, "\(String(describing: answer.objectiveValue))")

        var claim = try await SecondRunTests.scaledRun(Self.loop(entry: 16), method).first
        claim.y.append(0)
        claim.d.append(0)
        claim.basis = Basis(status: claim.basis.status + [.basic], basic: claim.basis.basic + [Int32(lp.n + lp.m - 1)])
        let first = claim
        claim.status = .unbounded
        claim.primalRay = direction
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let verified = engine.unboundedIsVerified(claim)
        #expect(!verified)
        #expect(Simplex.isNear(first, on: lp, tolerances: .default))
        let resolved = Simplex.resolved(first: first, second: claim, on: lp, tolerances: .default).outcome
        #expect(resolved.status == .numericalFailure(Simplex.unverifiedRay), "\(resolved.status), \(resolved.objective)")
    }
}

extension SimplexOutcome.Status {
    fileprivate var isOptimal: Bool { self == .optimal }
}

// The tests of groups STB-01 and STB-02 that hold what this repair changes are left as they are, and
// are red since. Each has its twin here, with what is true.

@Suite struct UnboundedClaimTwinTests {
    /// Twin of `UnboundedClaimTests.findingF1TheEngineDoesNotVerifyItsOwnTrueRays`: the engine
    /// verifies its true rays, and its run ends in its claim, with a ray that holds.
    @Test(arguments: bothMethods)
    func theEngineVerifiesItsOwnTrueRays(_ method: Simplex.Method) async throws {
        for (name, lp, exact) in UnboundedClaimTests.thinFalls {
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            let outcome = try await UnboundedClaimTests.run(&engine, method)
            #expect(outcome.status == .unbounded, "\(name): \(outcome.status)")
            #expect(outcome.primalRay == exact, "\(name): \(String(describing: outcome.primalRay))")
            #expect(UnboundedClaimTests.isATrueRay(lp, outcome.primalRay ?? []), "\(name)")
            #expect(!outcome.warnings.contains { $0.contains("pivot tolerance") }, "\(name): \(outcome.warnings)")
            let verified = engine.unboundedIsVerified(outcome)
            #expect(verified, "\(name)")
            // A search's run keeps to the check of §4.1: its claim is withdrawn, as before.
            let kept = engine.unboundedIsVerified(outcome, inWholeNumbers: false)
            #expect(!kept, "\(name)")
        }
    }

    /// The runs of a search, under a cutoff or an iteration limit, still withdraw the claim: a
    /// node that ends unbounded is dropped, one that fails is tried again.
    @Test(arguments: bothMethods)
    func aRunOfASearchStillWithdrawsTheClaim(_ method: Simplex.Method) async throws {
        for (name, lp, _) in UnboundedClaimTests.thinFalls {
            for (cutoff, limit) in [(1e30, nil), (nil, 10_000)] as [(Double?, Int?)] {
                var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let outcome = try await engine.run(
                    method: method, warmStart: .none, cutoff: cutoff, iterationLimit: limit, gate: &gate)
                #expect(outcome.status == .numericalFailure(Simplex.unverifiedRay), "\(name): \(outcome.status)")
                #expect(outcome.primalRay == nil, "\(name)")
            }
        }
    }

    /// Twin of `PresolveRayCheckMeasurementTests.theThinFallsAreAWithdrawnClaimAgain`, of the
    /// last expectation of `PresolveRayCheckEngineTests
    /// .aRecordWhoseRayIsRefusedGetsTheAnswerOfTheRunWithoutPresolve`, and of `SlackColumnsReviewGapTests
    /// .anUnboundedAnswerCarriesARayThatPassesTheCheckOfTheProblemAsGiven` (its three models are among
    /// these): the public answer is the claim, with presolve and without, and its ray holds with no
    /// tolerance. `rayCheck` still refuses that ray at its own tolerance.
    @Test(arguments: bothMethods)
    func theThinFallsAreAnsweredUnbounded(_ method: Simplex.Method) async throws {
        for (name, lp, exact) in UnboundedClaimTests.thinFalls {
            for presolve in [true, false] {
                let answer = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(answer.status == .unbounded, "\(name), presolve \(presolve): \(answer.status)")
                #expect(answer.primalRay == exact, "\(name), presolve \(presolve): \(String(describing: answer.primalRay))")
                #expect(lp.rayCheck(exact) == 0 && UnboundedClaimTests.isATrueRay(lp, exact), "\(name)")
                #expect(answer.warnings.contains(Simplex.refusedPresolveRay) == presolve, "\(name): \(answer.warnings)")
            }
        }
    }

    /// Twin of the near half of `ChosenAnswerTests.theRayOfAnUnboundedClaimIsCheckedOnTheProblem`.
    /// `falling` is unbounded along (1, 1). A near first answer whose reduced costs are those of
    /// the problem leans on two missing bounds, and is no answer beside a claim whose ray fails.
    /// The far half holds as it stands there.
    @Test func aNearAnswerThatLeavesTheClaimOpenIsNotReturned() {
        let lp = ChosenAnswerTests.falling
        let first = ChosenAnswerTests.first(wrongBy: 5e-7)
        for ray in [[1.0, 0.0], [1.0], nil] as [[Double]?] {
            let unproved = ChosenAnswerTests.claim(.unbounded, primalRay: ray)
            let got = Simplex.resolved(first: first, second: unproved, on: lp, tolerances: .default)
            let label = "ray \(String(describing: ray))"
            #expect(UnscaledResolveTests.isAFailure(Simplex.unverifiedRay, got.outcome), "\(label): \(got.outcome.status)")
            #expect(got.outcome.iterations == first.iterations + unproved.iterations, "\(label)")
            let warning = got.warning ?? ""
            #expect(warning.contains("unbounded") && warning.contains("5e-07"), "\(label): \(warning)")
        }
        // Beside a claim of the other kind nothing changed: it is kept.
        let kept = Simplex.resolved(
            first: first, second: ChosenAnswerTests.claim(.infeasible), on: lp, tolerances: .default)
        #expect(UnscaledResolveTests.isTheAnswer(of: first, kept.outcome), "\(kept.outcome.status)")
    }

    /// Twin of the near half of `ChosenAnswerTests.aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer`,
    /// which calls itself `supportcase35` in small: there as here the problem is unbounded.
    @Test(arguments: bothMethods)
    func aWithdrawnClaimIsNotAnsweredByAnAnswerThatLeavesItOpen(_ method: Simplex.Method) async throws {
        var faults = SimplexFaultInjection()
        faults.rejectedRays = 2
        let near = ChosenAnswerTests.first(wrongBy: 5e-7)
        let got = try await ChosenAnswerTests.secondRun(
            Simplex(method), first: near, on: ChosenAnswerTests.falling, faults: faults).outcome
        #expect(got.status == .numericalFailure(Simplex.unverifiedRay), "\(got.status)")
        #expect(got.warnings.last?.contains("5e-07") == true, "\(got.warnings)")
    }
}
