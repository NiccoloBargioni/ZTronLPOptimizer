// The answers that a solve proves where its run without scaling left none, and where its presolved problem did
// (`Simplex+ProvedAnswers.swift`; specification v0.2 §4.2 and §13.17 item 117, part (e), the finding
// `aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms`). Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

/// What a solve has in its hands where the answer of its scaled run does not hold on the problem before scaling.
private struct LostPlace: Sendable {
    var planted: PlantedInstance
    var original: CompiledLP
    var pre: Presolve
    var first: SimplexOutcome
    var strategy: Simplex

    /// The problem before scaling.
    var lp: CompiledLP { pre.reduced }

    /// The place of a default solve of the healthy program `s` by `method`, or of the solve without presolve:
    /// `nil` where the scaled run's answer holds or there is none.
    init?(_ s: Int, _ method: Simplex.Method, presolved: Bool = true) async throws {
        planted = ReviewDEF01Group.healthy(s)
        original = planted.lp.relaxed()
        strategy = Simplex(method, presolve: presolved)
        pre = presolved ? Presolve.run(original, tolerances: .default, mode: .full) : .identity(original)
        guard case .reduced = pre.outcome else { return nil }
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var engine = strategy.engine(on: scaled, given: pre.reduced, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        first = try await engine.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        guard first.status == .optimal,
            Simplex.unscaledViolation(of: first, on: pre.reduced, tolerances: .default) != nil
        else { return nil }
    }

    /// A second run that ended as `status` where it began: the scaled run's counts and warnings.
    func ended(_ status: SimplexOutcome.Status) -> SimplexOutcome {
        var outcome = first
        outcome.status = status
        return outcome
    }

    func proved(
        inPlaceOf ended: SimplexOutcome, on lp: CompiledLP? = nil, deadline: Deadline = .none
    ) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: deadline)
        return try await strategy.provedAnswer(
            inPlaceOf: ended, first: first, on: lp ?? self.lp, context: SolveContext(), sink: nil, gate: &gate)
    }

    /// How far the objective of `x`, a point of `lp`, is from the planted one.
    func off(_ x: [Double]) -> Double {
        ReviewDEF01Group.relative(original.objective(at: pre.expandPrimal(x)), planted.objective)
    }
}

/// A solve of `lp` that ended without an answer.
private func failedSolve(of lp: CompiledLP, _ method: Simplex.Method) -> SimplexAnalysis {
    SimplexAnalysis(
        base: SolveRecord(status: .numericalFailure("lost"), warnings: ["said"]), method: method,
        basis: Basis.allLogical(for: lp), iterations: 3, phase1Iterations: 2, refactorizations: 1, degeneracy: 0,
        primalRay: nil, dualRay: nil)
}

@Suite struct ProvedAnswersTests {
    // MARK: The default solve

    /// The 15 programs of the finding's count whose scaled answer was lost to the run without scaling: at the
    /// iteration limit (50,000 iterations in a circle) or in a numerical failure, of the presolved problem or, for
    /// 6541, 6224 and 23498, of a second solve after it. The checker's rule, with the rows added up in doubles as
    /// here, accepts the point of all but one: a row of 20895 with the sides 0 has terms of 1.1e14, whose last
    /// place is 0.0156, and is missed by that. (HiGHS 1.16.1 misses it by 1.26.) Added up exactly, a row with the
    /// sides 0 of 6224, 20497 and 23421 is missed too, by 7.2e-4, 3.0e-4 and 0.034, at most 1.1 last places of its
    /// largest term, and those answers say so in a warning.
    @Test(arguments: [
        (5372, Simplex.Method.dual), (20022, .dual), (20374, .dual), (20497, .primal), (20895, .primal),
        (21595, .primal), (22424, .dual), (23421, .primal), (23774, .dual), (24722, .dual), (6121, .primal),
        (23146, .dual), (6541, .primal), (6224, .dual), (23498, .dual),
    ])
    func aHealthyAnswerIsNotLostToTheRunWithoutScaling(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off")
        let miss = ReviewDEF01Group.checkerMiss(planted.lp, try #require(answer.primal))
        #expect(miss <= (s == 20895 ? 0.0157 : 0), "s\(s): the checker's limit is missed by \(miss)")
    }

    /// Eight programs whose presolved problem gives no answer: the first run fails on it, because the vertex it
    /// ends at is not optimal when it is computed on factors made afresh, or, for 1021, no further run is proved.
    /// The solve without presolve answers them. (Of 21699 it misses a row by a few times the checker's limit,
    /// below the rounding of the row's terms, and says so.)
    @Test(arguments: [
        (566, Simplex.Method.primal), (2542, .primal), (2870, .primal), (5021, .dual), (21699, .dual), (22473, .dual),
        (23446, .primal), (1021, .dual),
    ])
    func aProgramThatTheSolveWithoutPresolveAnswersIsAnswered(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let answer = try await Simplex(method).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "s\(s): \(answer.status), \(off) off")
        #expect(answer.warnings.contains(Simplex.answerWithoutPresolveWarning), "s\(s): \(answer.warnings)")
        let plain = try await Simplex(method, presolve: false).solve(planted.lp)
        #expect(answer.primal == plain.primal && answer.dual == plain.dual && answer.basis == plain.basis, "s\(s)")
    }

    // MARK: The further runs

    /// 2,000 healthy programs over 6 and 8 decades by both methods: at every place where the scaled answer does
    /// not hold on the presolved problem the further runs are asked, as if the run without scaling had left
    /// none. No answer that they prove is wrong, and they prove 133 of the 143.
    @Test func whatTheFurtherRunsProveIsTheOptimumOnASeededFamily() async throws {
        struct Count: Sendable {
            var places = 0, proved = 0, iterations = 0, worst = 0.0
            var wrong: [String] = [], left: [String] = []
        }
        let seeds = (20_000..<25_000).filter { ($0 / 5) % 5 >= 3 }
        let total = try await withThrowingTaskGroup(of: Count.self) { group in
            for part in 0..<16 {
                group.addTask {
                    var count = Count()
                    for k in stride(from: part, to: seeds.count, by: 16) {
                        for method in [Simplex.Method.dual, .primal] {
                            guard let place = try await LostPlace(seeds[k], method) else { continue }
                            let ended = place.ended(.numericalFailure("lost"))
                            let answer = try await place.proved(inPlaceOf: ended)
                            count.places += 1
                            count.iterations += answer.iterations - ended.iterations
                            guard case .optimal = answer.status else {
                                count.left.append("\(seeds[k]) \(method)")
                                if answer.status != ended.status {
                                    count.wrong.append("\(seeds[k]) \(method): \(answer.status)")
                                }
                                continue
                            }
                            count.proved += 1
                            let off = place.off(answer.x)
                            count.worst = Swift.max(count.worst, off)
                            if !(off <= 1e-6) || ReviewDEF01Group.checkerMiss(place.lp, answer.x) > 0 {
                                count.wrong.append("\(seeds[k]) \(method): \(off) off")
                            }
                        }
                    }
                    return count
                }
            }
            var sum = Count()
            for try await count in group {
                sum.places += count.places
                sum.proved += count.proved
                sum.iterations += count.iterations
                sum.worst = Swift.max(sum.worst, count.worst)
                sum.wrong += count.wrong
                sum.left += count.left
            }
            return sum
        }
        print(
            "PROVED \(total.places) places, \(total.proved) proved, worst \(total.worst) off,",
            "\(total.iterations) iterations, left \(total.left.sorted())")
        #expect(total.wrong.isEmpty, "\(total.wrong.sorted())")
        #expect(total.places >= 130 && total.proved * 100 >= total.places * 90, "\(total.proved) of \(total.places)")
    }

    /// Healthy input is not rejected: where the run without scaling has an answer, that one comes back, bit by
    /// bit and with its counts, and no further run is made.
    @Test(arguments: [
        (24122, Simplex.Method.dual), (24122, .primal), (24470, .dual), (24470, .primal), (20496, .dual),
        (23696, .primal), (22121, .dual), (22121, .primal), (22895, .dual), (23295, .dual), (24773, .dual),
        (23146, .primal),
    ])
    func anAnswerOfTheRunWithoutScalingIsLeftAsItIs(s: Int, method: Simplex.Method) async throws {
        let found = try await LostPlace(s, method)
        let place = try #require(found)
        var gate = WorkGate(deadline: .none)
        let second = try await place.strategy.secondRun(
            first: place.first, on: place.lp, context: SolveContext(), sink: nil, gate: &gate,
            faults: SimplexFaultInjection())
        let both = try await place.strategy.secondRunOrProvedAnswer(
            first: place.first, on: place.lp, isPresolved: true, context: SolveContext(), sink: nil, gate: &gate)
        #expect(second.status == .optimal && second.iterations > place.first.iterations, "\(second.status)")
        #expect(both.status == second.status && both.x == second.x && both.y == second.y && both.basis == second.basis)
        #expect(both.iterations == second.iterations && both.refactorizations == second.refactorizations)
        #expect(both.warnings == second.warnings)
        #expect(place.off(both.x) <= 1e-6)
    }

    /// An answer, a claim, a cutoff and a stop of the solve are no loss: nothing is asked in their place.
    @Test func onlyALostAnswerIsAskedForAgain() async throws {
        let found = try await LostPlace(24722, .dual)
        let place = try #require(found)
        let others: [SimplexOutcome.Status] = [
            .optimal, .infeasible, .unbounded, .cutoff, .stopped(.deadline), .stopped(.cancelled),
        ]
        for status in others {
            let answer = try await place.proved(inPlaceOf: place.ended(status))
            #expect(answer.status == status && answer.iterations == place.first.iterations, "\(status)")
            #expect(answer.warnings == place.first.warnings, "\(status)")
        }
        for status in [SimplexOutcome.Status.iterationLimit, .numericalFailure("lost")] {
            let answer = try await place.proved(inPlaceOf: place.ended(status))
            #expect(answer.status == .optimal && answer.iterations > place.first.iterations, "\(status)")
            #expect(place.off(answer.x) <= 1e-6 && Simplex.isProved(answer, on: place.lp, tolerances: .default))
        }
    }

    /// Programs on which further runs end at optima by the engine's tolerances whose duals do not prove them: every
    /// one of the four runs on 109296 and 5748. On others of the family such an optimum is off by up to 1.2e-4.
    /// None is taken.
    @Test(arguments: [
        (109296, Simplex.Method.dual, false), (109296, .primal, false), (5748, .dual, false), (5748, .primal, false),
        (1021, .dual, true),
    ])
    func anOptimumThatNoDualsProveIsNotTaken(s: Int, method: Simplex.Method, presolved: Bool) async throws {
        let found = try await LostPlace(s, method, presolved: presolved)
        let place = try #require(found)
        let ended = place.ended(.numericalFailure("lost"))
        let answer = try await place.proved(inPlaceOf: ended)
        #expect(answer.status == ended.status, "\(answer.status), \(place.off(answer.x)) off")
        #expect(answer.x == ended.x && answer.basis == ended.basis)
        #expect(answer.iterations > ended.iterations && answer.warnings.last == Simplex.noProvedAnswerWarning)
    }

    /// A run that ended as anything but an optimum has none, whatever its point and its duals prove.
    @Test func aRunWithoutAnOptimumHasNoneThatIsProved() async throws {
        let found = try await LostPlace(24722, .dual)
        let place = try #require(found)
        var run = try await place.proved(inPlaceOf: place.ended(.iterationLimit))
        #expect(Simplex.isProved(run, on: place.lp, tolerances: .default))
        let others: [SimplexOutcome.Status] = [
            .infeasible, .unbounded, .cutoff, .iterationLimit, .stopped(.deadline), .numericalFailure("lost"),
        ]
        for status in others {
            run.status = status
            #expect(!Simplex.isProved(run, on: place.lp, tolerances: .default), "\(status)")
        }
    }

    /// The claim "unbounded" of a presolved problem that no ray proves goes to the step that it has: the problem as
    /// given is solved again without presolve, and no further run is made on the presolved one. Asked of the
    /// problem as given the same second run is a lost answer.
    @Test func anUnprovedClaimOfThePresolvedProblemIsLeftToItsOwnStep() async throws {
        let found = try await LostPlace(1422, .dual)
        let place = try #require(found)
        for isPresolved in [true, false] {
            var gate = WorkGate(deadline: .none)
            let answer = try await place.strategy.secondRunOrProvedAnswer(
                first: place.first, on: place.lp, isPresolved: isPresolved, context: SolveContext(), sink: nil,
                gate: &gate)
            if isPresolved {
                #expect(answer.status == .numericalFailure(Simplex.unverifiedRay), "\(answer.status)")
            } else {
                #expect(answer.status == .optimal && place.off(answer.x) <= 1e-6, "\(answer.status)")
            }
        }
        let planted = ReviewDEF01Group.healthy(1422)
        let answer = try await Simplex(.dual).solve(planted.lp)
        #expect(answer.status == .optimal && answer.warnings.contains(Simplex.unverifiedReducedRay))
        #expect(!answer.warnings.contains { $0.contains("left no answer") }, "\(answer.warnings)")
    }

    /// The iteration limit that the caller set ends the solve. Without one 24722 is answered, at 50,000 iterations
    /// of the run without scaling and a few more.
    @Test func theCallersOwnIterationLimitEndsTheSolve() async throws {
        let planted = ReviewDEF01Group.healthy(24722)
        let answer = try await Simplex(.dual, maxIterations: 500).solve(planted.lp)
        switch answer.status {
        case .noSolution(stoppedBy: .iterationLimit), .feasible(stoppedBy: .iterationLimit): break
        default: Issue.record("\(answer.status) after \(answer.iterations) iterations")
        }
        #expect(answer.iterations <= 600, "\(answer.iterations)")
        #expect(!answer.warnings.contains { $0.contains("left no answer") || $0.contains("ended without an answer") })
    }

    /// The further runs are under the gate of the solve, and have a limit of their own: three times the iterations
    /// of the scaled run, and 500 if that is more.
    @Test func whatStopsTheSolveStopsTheFurtherRunsAndEachHasItsLimit() async throws {
        let found = try await LostPlace(24722, .dual)
        let place = try #require(found)
        let late = try await place.proved(inPlaceOf: place.ended(.iterationLimit), deadline: .after(seconds: 0))
        #expect(late.status == .iterationLimit && late.iterations == place.first.iterations)

        // By the primal method the fourth run on this one goes on for as long as it may.
        let other = try await LostPlace(24242, .primal, presolved: false)
        let long = try #require(other)
        let answer = try await long.proved(inPlaceOf: long.ended(.iterationLimit))
        let limit = Swift.max(500, 3 * long.first.iterations)
        let taken = answer.iterations - long.first.iterations
        #expect(answer.status == .iterationLimit && taken >= limit && taken < 2 * limit, "\(answer.status), \(taken)")
    }

    /// The numbers of a problem that arrived with scale factors are not those of the engine's point: it is left
    /// alone, as by the table of §4.2.
    @Test func aProblemWithScaleFactorsOfItsOwnIsLeftAlone() async throws {
        let found = try await LostPlace(24722, .dual)
        let place = try #require(found)
        let arrived = Scaler.scale(place.lp, mode: .geometricEquilibration)
        #expect(arrived.scaling != nil)
        let ended = place.ended(.numericalFailure("lost"))
        let answer = try await place.proved(inPlaceOf: ended, on: arrived)
        #expect(answer.status == ended.status && answer.iterations == ended.iterations)
        #expect(answer.warnings == ended.warnings)
    }

    // MARK: The solve without presolve, asked last

    /// After a failure of the presolved solve only an optimum of the solve without presolve is taken, and not its
    /// failure on 24997 (nor a claim: `theSolveWithoutPresolveThatIsAskedLastAnswers24773` of
    /// `ProofBesideAnAnswerTests`). Until 2026-12-28 that solve called the healthy program 24773 infeasible, with a
    /// certificate that passes the check, and this test had the case beside 24997; it has the planted optimum now.
    @Test(arguments: [
        (24773, Simplex.Method.dual), (24997, .primal), (24722, .dual), (21699, .dual), (2542, .primal),
        (3341, .primal),
    ])
    func onlyAnOptimumOfTheSolveWithoutPresolveIsTaken(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let original = planted.lp.relaxed()
        let failed = failedSolve(of: original, method)
        let pre = Presolve.run(original, tolerances: .default, mode: .full)
        let plain = try await Simplex(method, presolve: false).solve(original)
        let answer = try await Simplex(method).orWithoutPresolve(
            failed, presolve: pre, on: original, warmStart: .none, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: .none)
        #expect(answer.iterations == failed.iterations + plain.iterations && plain.iterations > 0)
        #expect(answer.warnings.first == "said" && answer.warnings.count >= plain.warnings.count + 2)
        if s == 24997 {
            #expect(plain.status != .optimal && answer.status == failed.status, "\(plain.status), \(answer.status)")
            #expect(answer.primal == nil && answer.basis == failed.basis && answer.dualRay == nil)
        } else {
            let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
            #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off")
            #expect(answer.primal == plain.primal && answer.dual == plain.dual && answer.basis == plain.basis)
        }
    }

    /// What is asked for again is a lost answer of a presolved problem, and nothing else: not a claim, not a stop,
    /// not the failure by which the presolve audit names a faulty step, and not a problem that no presolve changed.
    @Test func onlyALostAnswerIsAskedForWithoutPresolve() async throws {
        let original = ReviewDEF01Group.healthy(24722).lp.relaxed()
        let pre = Presolve.run(original, tolerances: .default, mode: .full)
        func asked(
            _ status: SolveStatus, _ pre: Presolve, audit: AuditOptions = [], limit: Int? = nil
        ) async throws -> SimplexAnalysis {
            var answer = failedSolve(of: original, .dual)
            answer.base.status = status
            var context = SolveContext()
            context.audit = audit
            return try await Simplex(.dual, maxIterations: limit).orWithoutPresolve(
                answer, presolve: pre, on: original, warmStart: .none, context: context, sink: EventSink(nil),
                started: Deadline.now, deadline: .none)
        }
        let failure = SolveStatus.numericalFailure("lost"), limited = SolveStatus.noSolution(stoppedBy: .iterationLimit)
        for status in [failure, limited, .feasible(stoppedBy: .iterationLimit)] {
            let answer = try await asked(status, pre)
            #expect(answer.status == .optimal && answer.iterations > 3 && answer.warnings.first == "said", "\(status)")
        }
        let others: [SolveStatus] = [
            .optimal, .infeasible, .unbounded, .noSolution(stoppedBy: .timeLimit), .feasible(stoppedBy: .timeLimit),
            .noSolution(stoppedBy: .cancelled),
        ]
        for status in others {
            let answer = try await asked(status, pre)
            #expect(answer.status == status && answer.iterations == 3 && answer.warnings == ["said"], "\(status)")
        }
        let audited = try await asked(failure, pre, audit: .presolve)
        #expect(audited.status == failure && audited.iterations == 3, "\(audited.status)")
        let unchanged = try await asked(failure, .identity(original))
        #expect(unchanged.status == failure && unchanged.iterations == 3, "\(unchanged.status)")
        let bounded = try await asked(limited, pre, limit: 500)
        #expect(bounded.status == limited && bounded.iterations == 3, "\(bounded.status)")
    }
}
