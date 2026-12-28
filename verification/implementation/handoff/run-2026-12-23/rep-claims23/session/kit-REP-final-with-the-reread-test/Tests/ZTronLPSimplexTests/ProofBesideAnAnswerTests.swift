// The answers of a solve that a proved optimum contradicts: an "infeasible" of the run without scaling on a problem
// that has a point, and an optimum of it that is short of the optimum (`Simplex.unlessAProofContradicts`;
// specification v0.2 §4.2 and §13.17; the findings `aHealthyProgramIsNotCalledInfeasible` and
// `anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows`). Target: ZTronLPSimplexTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

/// What a solve has in its hands where the answer of its scaled run does not hold on the problem before scaling.
private struct DoubtedPlace: Sendable {
    var original: CompiledLP
    var pre: Presolve
    var first: SimplexOutcome
    var strategy: Simplex

    /// The problem before scaling.
    var lp: CompiledLP { pre.reduced }

    /// `nil` where the scaled run's answer holds or there is none. No run takes more than `limit` iterations.
    init?(
        _ problem: CompiledLP, _ method: Simplex.Method, presolved: Bool, limit: Int? = nil
    ) async throws {
        original = problem.relaxed()
        strategy = Simplex(method, maxIterations: limit, presolve: presolved)
        pre = presolved ? Presolve.run(original, tolerances: .default, mode: .full) : .identity(original)
        guard case .reduced = pre.outcome else { return nil }
        let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
        var engine = strategy.engine(on: scaled, given: pre.reduced, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        first = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        guard first.status == .optimal,
            Simplex.unscaledViolation(of: first, on: pre.reduced, tolerances: .default) != nil
        else { return nil }
    }

    /// What the run without scaling and the table of §4.2 come to.
    func second() async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: .none)
        return try await strategy.secondRun(
            first: first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: SimplexFaultInjection())
    }

    /// `ended` held against a proof.
    func held(
        _ ended: SimplexOutcome, on problem: CompiledLP? = nil, deadline: Deadline = .none
    ) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: deadline)
        return try await strategy.unlessAProofContradicts(
            ended, first: first, on: problem ?? lp, context: SolveContext(), sink: nil, gate: &gate)
    }

    /// How far the objective of `x`, a point of `lp`, is from `planted`.
    func off(_ x: [Double], _ planted: PlantedInstance) -> Double {
        ReviewDEF01Group.relative(original.objective(at: pre.expandPrimal(x)), planted.objective)
    }
}

private func isTheSame(_ one: SimplexOutcome, _ other: SimplexOutcome) -> Bool {
    one.status == other.status && one.x == other.x && one.y == other.y && one.basis == other.basis
        && one.dualRay == other.dualRay
}

/// The healthy program with the sum of two of its tight rows asked for once more, the other way round and moved by
/// `share` of its side: it has no point, and the planted one misses the new row by that.
private func withoutAPoint(_ planted: PlantedInstance, by share: Double) throws -> CompiledLP {
    let lp = planted.lp
    let tight = (0..<lp.m).filter { planted.dual[$0] != 0 }.sorted { abs(planted.dual[$0]) > abs(planted.dual[$1]) }
    try #require(tight.count >= 2)
    var row: [Int: Double] = [:], side = 0.0, size = 0.0
    for i in tight.prefix(2) {
        var entries: [(column: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where Int(lp.a.rowIndex[p]) == i {
                entries.append((j, lp.a.values[p]))
            }
        }
        let largest = entries.map { abs($0.value) }.max() ?? 1
        let weight = (planted.dual[i] > 0 ? 1.0 : -1.0) * pow(2, -(log2(largest)).rounded())
        for entry in entries { row[entry.column, default: 0] += weight * entry.value }
        let bound = planted.dual[i] > 0 ? lp.rl[i] : lp.ru[i]
        side += weight * bound
        size += abs(weight * bound)
    }
    let columns = row.keys.sorted()
    return lp.appendingRows([
        (columns.map(Int32.init), columns.map { row[$0]! }, -.infinity, side - share * Swift.max(1, size))
    ])
}

/// `lp` with a column more that is in no row, costs nothing and is 0.
private func withAnEmptyColumn(_ lp: CompiledLP) -> CompiledLP {
    CompiledLP(
        a: SparseCSC(
            rows: lp.a.rows, cols: lp.a.cols + 1, colStart: lp.a.colStart + [lp.a.colStart[lp.n]],
            rowIndex: lp.a.rowIndex, values: lp.a.values),
        c: lp.c + [0], c0: lp.c0, sense: lp.sense, xl: lp.xl + [0], xu: lp.xu + [0], rl: lp.rl, ru: lp.ru)
}

@Suite struct ProofBesideAnAnswerTests {
    // MARK: Whole solves

    /// A third healthy program that was called infeasible, on none of the samples that the finding was counted on:
    /// 107,220 by the primal method without presolve.
    @Test func aThirdHealthyProgramIsNotCalledInfeasible() async throws {
        let planted = ReviewDEF01Group.healthy(107_220)
        let answer = try await Simplex(.primal, presolve: false).solve(planted.lp)
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off")
        let point = try #require(answer.primal)
        #expect(ReviewDEF01Group.checkerMiss(planted.lp, point) == 0)
    }

    /// The "infeasible" of the presolved problem of 5748, that the solve without presolve has no answer to put in
    /// its place, gives way to the optimum that a further run on the presolved problem proves. The record has the
    /// work of all of them (the solve without presolve goes to its limit of 50,000 iterations) and says why the claim
    /// is not the answer. (Mapped back, the point misses a row whose terms are 1e14 by one of their last places,
    /// 0.0156, as that of 20895 does.)
    @Test func aClaimOfThePresolvedProblemThatWouldStandIsHeldAgainstAProof() async throws {
        let planted = ReviewDEF01Group.healthy(5748)
        let found = try await DoubtedPlace(planted.lp, .primal, presolved: true)
        let place = try #require(found)
        let second = try await place.second()
        let held = try await place.held(second)
        #expect(second.status == .infeasible && held.status == .optimal, "\(second.status), \(held.status)")
        let answer = try await Simplex(.primal).solve(planted.lp)
        let plain = try await Simplex(.primal, presolve: false).solve(planted.lp)
        #expect(answer.status == .optimal && answer.dualRay == nil, "\(answer.status)")
        #expect(ReviewDEF01Group.relative(answer.objectiveValue, planted.objective) <= 1e-9)
        let point = try #require(answer.primal), said = try #require(held.warnings.last)
        #expect(ReviewDEF01Group.checkerMiss(planted.lp, point) <= 0.0157)
        #expect(answer.iterations >= plain.iterations + held.iterations, "\(answer.iterations)")
        #expect(answer.phase1Iterations >= plain.phase1Iterations + held.phase1Iterations)
        #expect(answer.refactorizations >= plain.refactorizations + held.refactorizations)
        #expect(plain.defenses.allSatisfy(answer.defenses.contains))
        #expect(answer.warnings.contains(Simplex.certificateSolveWarning(reducedEnded: "infeasible")))
        #expect(answer.warnings.contains(Simplex.noProvedAnswerWarning), "\(answer.warnings)")
        #expect(answer.warnings.contains(said), "\(answer.warnings)")
        #expect(!answer.warnings.contains { $0.contains("whose certificate, mapped back, passes its check") })
    }

    /// The same where presolve used the rules of v0.1 alone, here to take out an empty column: no step after that asks
    /// an "infeasible" again (107,220). Where the claim holds by no more than the last places of the rows, the step
    /// that it has comes first, the solve without presolve (24773).
    @Test(arguments: [(107_220, Simplex.Method.primal, false), (24773, .dual, true)])
    func aClaimAfterThePresolveOfV01IsHeldAgainstAProofToo(
        s: Int, method: Simplex.Method, isWithinRounding: Bool
    ) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let lp = withAnEmptyColumn(planted.lp.relaxed())
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.emptyColumns]))
        #expect(!pre.isIdentityMapping && !pre.usedRulesBeyondV01 && pre.reduced.n == planted.lp.n)
        let answer = try await Simplex(method).solveReduced(
            original: lp, pre: pre, warmStart: .none, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: .none, warnings: [])
        let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
        #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off")
        #expect(answer.primal?.count == lp.n)
        #expect(answer.warnings.contains(Simplex.reducedClaimIsWithinRoundingWarning) == isWithinRounding)
        #expect(answer.warnings.filter { $0.contains("called the problem infeasible") }.count == 1)
    }

    /// The solve without presolve that is asked last answers 24773 now. A claim of it is still not taken, nor a
    /// failure (`onlyAnOptimumOfTheSolveWithoutPresolveIsTaken` of `ProvedAnswersTests` has the same with the
    /// "infeasible" that this program was called before).
    @Test func theSolveWithoutPresolveThatIsAskedLastAnswers24773() async throws {
        let planted = ReviewDEF01Group.healthy(24773)
        let failed = SimplexAnalysis(
            base: SolveRecord(status: .numericalFailure("lost"), warnings: ["said"]), method: .dual,
            basis: Basis.allLogical(for: planted.lp), iterations: 3, phase1Iterations: 2, refactorizations: 1,
            degeneracy: 0, primalRay: nil, dualRay: nil)
        for lp in [planted.lp.relaxed(), try withoutAPoint(planted, by: 1e-3).relaxed()] {
            let pre = Presolve.run(planted.lp.relaxed(), tolerances: .default, mode: .full)
            let plain = try await Simplex(.dual, presolve: false).solve(lp)
            let answer = try await Simplex(.dual).orWithoutPresolve(
                failed, presolve: pre, on: lp, warmStart: .none, context: SolveContext(), sink: EventSink(nil),
                started: Deadline.now, deadline: .none)
            if lp.m == planted.lp.m {
                let off = ReviewDEF01Group.relative(answer.objectiveValue, planted.objective)
                #expect(answer.status == .optimal && off <= 1e-6, "\(answer.status), \(off) off")
                #expect(answer.primal == plain.primal)
            } else {
                #expect(plain.status == .infeasible && answer.status == failed.status, "\(plain.status)")
            }
        }
    }

    // MARK: What is replaced and what stays

    /// 110,648: the optimum of the run without scaling holds by the tolerances and is 3.7e-6 off; the first further
    /// run proves the planted one.
    @Test func anOptimumThatAProofContradictsIsReplaced() async throws {
        let planted = ReviewDEF01Group.healthy(110_648)
        let found = try await DoubtedPlace(planted.lp, .primal, presolved: true)
        let place = try #require(found)
        let second = try await place.second()
        #expect(second.status == .optimal && place.off(second.x, planted) > 1e-6)
        #expect(!Simplex.isProved(second, on: place.lp, tolerances: .default))
        let held = try await place.held(second)
        #expect(held.status == .optimal && place.off(held.x, planted) <= 1e-9, "\(place.off(held.x, planted)) off")
        #expect(Simplex.isProved(held, on: place.lp, tolerances: .default))
        #expect(held.iterations > second.iterations && held.warnings.starts(with: second.warnings))
        #expect(held.warnings.last?.contains("the answer is that run's") == true, "\(held.warnings)")
    }

    /// Healthy input is not rejected: an optimum that no duals prove and that is right comes back bit by bit, with
    /// the work of the runs that were asked and a warning. Of 2246 the optimum that a further run proves is the
    /// one with the larger error, 6.2e-8 beside 9.6e-9 (dual).
    @Test(arguments: [
        (2246, Simplex.Method.dual, true, 1), (2246, .primal, true, 1), (20346, .dual, true, 0),
        (5146, .dual, false, 0),
    ])
    func aRightOptimumThatNothingProvesStays(
        s: Int, method: Simplex.Method, presolved: Bool, asked: Int
    ) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let found = try await DoubtedPlace(planted.lp, method, presolved: presolved)
        let place = try #require(found)
        let second = try await place.second()
        #expect(second.status == .optimal && place.off(second.x, planted) <= 1e-6)
        #expect(!Simplex.isProved(second, on: place.lp, tolerances: .default))
        let held = try await place.held(second)
        #expect(isTheSame(held, second), "\(place.off(held.x, planted)) off, before \(place.off(second.x, planted))")
        #expect(held.iterations >= second.iterations + asked, "\(held.iterations) after \(second.iterations)")
        #expect(held.warnings.last == Simplex.notContradictedWarning(second, wasProved: true), "\(held.warnings)")
    }

    /// A program without a point whose certificate holds by 1.4e-7 has a point within the checker's tolerance, with
    /// duals that prove what it is worth. Its "infeasible" is right and stays: the certificate shuts that point out.
    @Test func anInfeasibleWhoseCertificateShutsTheProvedPointOutStays() async throws {
        let lp = try withoutAPoint(ReviewDEF01Group.healthy(300_569), by: 1e-6)
        let found = try await DoubtedPlace(lp, .primal, presolved: false)
        let place = try #require(found)
        let second = try await place.second()
        #expect(second.status == .infeasible)
        let held = try await place.held(second)
        #expect(isTheSame(held, second) && held.iterations > second.iterations, "\(held.status)")
        #expect(held.warnings.last == Simplex.notContradictedWarning(second, wasProved: true), "\(held.warnings)")
        let answer = try await Simplex(.primal, presolve: false).solve(lp)
        let ray = try #require(answer.dualRay)
        #expect(answer.status == .infeasible && lp.farkasCheck(ray).certifies)
        #expect(answer.warnings.filter { $0.contains("called the problem infeasible") }.count == 1)
    }

    /// An optimum of a presolved problem that nothing proves is held against further runs once, and not again where
    /// an "infeasible" of it would be.
    @Test func anOptimumOfAPresolvedProblemIsAskedOnce() async throws {
        let planted = ReviewDEF01Group.healthy(200_947)
        let answer = try await Simplex(.dual).solve(planted.lp)
        #expect(ReviewDEF01Group.relative(answer.objectiveValue, planted.objective) <= 1e-9)
        #expect(answer.warnings.filter { $0.contains("is an optimum that its own duals do not prove") }.count == 1)
    }

    /// An "infeasible" of a presolved problem that stands is held against further runs once. The program has no point,
    /// and the limit of iterations is one that the solve of the presolved problem ends within and the solve without
    /// presolve does not.
    @Test func aClaimOfThePresolvedProblemThatStandsIsAskedOnce() async throws {
        let lp = try withoutAPoint(ReviewDEF01Group.healthy(300_521), by: 1e-6).relaxed()
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        #expect(pre.usedRulesBeyondV01)
        var counts: [Int] = []
        for method in [Simplex.Method.dual, .primal] {
            for limit in 5...20 {
                let sink = EventSink(nil)
                let answer = try await Simplex(method, maxIterations: limit).solveReduced(
                    original: lp, pre: pre, warmStart: .none, context: SolveContext(), sink: sink,
                    started: Deadline.now, deadline: .none, warnings: [])
                let asked = await sink.warnings.filter { $0.contains("called the problem infeasible") }
                counts.append(asked.count)
                if !asked.isEmpty { #expect(answer.status == .infeasible && answer.warnings.contains(asked[0])) }
            }
        }
        #expect(counts.max() == 1, "\(counts)")
    }

    /// A claim that stands after a second solve without an answer has the events of both and names each once: the
    /// second solve starts with those of the first, and the further runs that the claim was held against add theirs.
    @Test func aClaimThatStandsHasTheEventsOfBothSolves() {
        func ended(_ status: SolveStatus, _ details: [String]) -> SimplexAnalysis {
            let events = details.map { DefenseEvent(kind: .updateDemoted, detail: $0) }
            return SimplexAnalysis(
                base: SolveRecord(status: status, defenses: events), method: .dual, basis: Basis(status: [], basic: []),
                iterations: 1, phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
        }
        for (claim, second, both) in [
            (["a", "b"], ["a", "c"], ["a", "c", "b"]), (["a"], ["a"], ["a"]), (["a"], [], ["a"]), ([], ["c"], ["c"]),
        ] {
            let without = ended(.noSolution(stoppedBy: .iterationLimit), second)
            let stands = Simplex.standing(ended(.infeasible, claim), after: without, warning: "stands", seconds: 1)
            #expect(stands.status == .infeasible && stands.defenses.map { $0.detail } == both, "\(stands.defenses)")
        }
    }

    /// An "infeasible" whose certificate shows that the checker accepts no point at all is not asked about: it comes
    /// back untouched, with its counts and its warnings, and so does an optimum that its own duals prove.
    @Test func whatIsProvedAsksForNoFurtherRun() async throws {
        let without = try await DoubtedPlace(
            withoutAPoint(ReviewDEF01Group.healthy(300_521), by: 1e-5), .primal, presolved: false)
        let with = try await DoubtedPlace(ReviewDEF01Group.healthy(24122).lp, .dual, presolved: true)
        let places = [(try #require(without), SimplexOutcome.Status.infeasible), (try #require(with), .optimal)]
        for (place, status) in places {
            let second = try await place.second()
            #expect(second.status == status)
            let held = try await place.held(second)
            #expect(isTheSame(held, second) && held.iterations == second.iterations, "\(held.iterations)")
            #expect(held.warnings == second.warnings && held.refactorizations == second.refactorizations)
        }
    }

    /// An "infeasible" of a presolved problem goes to the step that it has: the problem as given is solved again
    /// without presolve and has the answer, and no further run is made on the presolved one.
    @Test(arguments: [(3747, Simplex.Method.dual), (3747, .primal), (113_396, .primal)])
    func aClaimOfThePresolvedProblemGoesToItsOwnStepFirst(s: Int, method: Simplex.Method) async throws {
        let planted = ReviewDEF01Group.healthy(s)
        let found = try await DoubtedPlace(planted.lp, method, presolved: true)
        let place = try #require(found)
        let second = try await place.second()
        var gate = WorkGate(deadline: .none)
        let left = try await place.strategy.secondRunOrProvedAnswer(
            first: place.first, on: place.lp, isPresolved: true, context: SolveContext(), sink: nil, gate: &gate)
        #expect(second.status == .infeasible && isTheSame(left, second) && left.iterations == second.iterations)
        let answer = try await Simplex(method).solve(planted.lp)
        let plain = try await Simplex(method, presolve: false).solve(planted.lp)
        #expect(answer.status == .optimal && answer.primal == plain.primal && answer.dual == plain.dual)
        #expect(ReviewDEF01Group.relative(answer.objectiveValue, planted.objective) <= 1e-6)
        #expect(!answer.warnings.contains { $0.contains("called the problem infeasible") }, "\(answer.warnings)")
    }

    /// An "infeasible" of the scaled run itself is not held against further runs, beside no optimum that they could
    /// go on from: after a presolve by the rules of v0.1, and without presolve.
    @Test func anInfeasibleOfTheScaledRunStandsAsItIs() async throws {
        let lp = withAnEmptyColumn(try withoutAPoint(ReviewDEF01Group.healthy(300_009), by: 1e-6).relaxed())
        let rules = Presolve.Options(rules: [.emptyColumns])
        for pre in [Presolve.run(lp, tolerances: .default, mode: .full, options: rules), .identity(lp)] {
            for method in [Simplex.Method.dual, .primal] {
                var engine = Simplex(method).engine(
                    on: Scaler.scale(pre.reduced, mode: Simplex(method).scaling), given: pre.reduced,
                    context: SolveContext(), sink: nil)
                var gate = WorkGate(deadline: .none)
                let run = try await engine.run(
                    method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                #expect(run.status == .infeasible)
                let answer = try await Simplex(method).solveReduced(
                    original: lp, pre: pre, warmStart: .none, context: SolveContext(), sink: EventSink(nil),
                    started: Deadline.now, deadline: .none, warnings: [])
                #expect(answer.status == .infeasible && answer.iterations >= run.iterations, "\(answer.iterations)")
                #expect(!answer.warnings.contains { $0.contains("called the problem infeasible") })
            }
        }
    }

    // MARK: The rules

    /// min 10^6·x₁ - 10^6·x₂ with x₁ ≥ 1 and x₁ ≥ 1 - 9e-7 in two rows, 0 ≤ x₁ ≤ 10 and x₂ = 1: the optimum is 0.
    private var small: CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (1, 0, 1)]), c: [1e6, -1e6], xl: [0, 1],
            xu: [10, 1], rl: [1, 1 - 9e-7], ru: [.infinity, .infinity])
    }

    /// An outcome of `small` at `x` with the row duals `y`.
    private func outcome(_ x: Double, _ y: [Double]) async throws -> SimplexOutcome {
        var engine = Simplex(.dual).engine(
            on: Scaler.scale(small, mode: .none), given: small, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        var run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(run.status == .optimal)
        (run.x, run.y) = ([x, 1], y)
        return run
    }

    /// An optimum is proved where the checker accepts its point and its duals prove what that is worth, and by neither
    /// alone.
    @Test func aProofIsAPointThatTheCheckerAcceptsAndDualsThatProveIt() async throws {
        for (x, y, isProved) in [
            (1.0, [1e6, 0.0], true), (1 - 2e-6, [1e6, 0], false), (1, [0, 0], false), (1.00001, [1e6, 0], false),
        ] {
            let run = try await outcome(x, y)
            #expect(Simplex.isProved(run, on: small, tolerances: .default) == isProved, "\(x), \(y)")
        }
    }

    /// Two optima contradict each other where they are more than 1e-6 of the objective, or 1e-6, apart, whichever
    /// is the larger one, and the proved one is worth no less than a point can be by the duals of either.
    @Test func whatContradictsAnOptimum() async throws {
        let solver = Simplex()
        let right = try await outcome(1, [1e6, 0])
        #expect(Simplex.isProved(right, on: small, tolerances: .default))
        // 10 more and 0.5 less than the optimum, and 5e-7 to either side of it.
        for (x, isWrong) in [(1.00001, true), (1 - 5e-7, true), (1 + 5e-13, false), (1 - 5e-13, false)] {
            let other = try await outcome(x, [0, 0])
            #expect(solver.contradicts(right, other, on: small) == isWrong, "\(x)")
        }
        // Points that the checker accepts, worth -0.9: below the floor 0 of the run's own duals, and below that of
        // the other answer's, which is -0.1. Neither says anything about the optimum 0.
        let below = try await outcome(1 - 9e-7, [1e6, 0])
        #expect(Simplex.isProved(below, on: small, tolerances: .default))
        let unproved = try await outcome(1, [0, 0])
        #expect(!solver.contradicts(below, unproved, on: small))
        let beside = try await outcome(1 - 9e-7, [0, 1e6])
        #expect(Simplex.isProved(beside, on: small, tolerances: .default))
        let open = try await outcome(1, [999_999.9, 0])
        #expect(!Simplex.isProved(open, on: small, tolerances: .default))
        #expect(!solver.contradicts(beside, open, on: small))
        // An "infeasible" whose certificate does not shut the point out: the same.
        var claimed = try await outcome(1, [0, 0])
        (claimed.status, claimed.dualRay) = (.infeasible, [1, 0])
        #expect(solver.contradicts(right, claimed, on: small) && !solver.contradicts(below, claimed, on: small))
        // No other end is contradicted, and an "infeasible" without a certificate is a crossed bound.
        let others: [SimplexOutcome.Status] = [
            .infeasible, .unbounded, .cutoff, .iterationLimit, .stopped(.deadline), .numericalFailure("lost"),
        ]
        for status in others {
            var other = try await outcome(1.5, [0, 0])
            other.status = status
            #expect(other.dualRay == nil && !solver.contradicts(right, other, on: small), "\(status)")
            #expect(!solver.isOpenToDoubt(other, on: small), "\(status)")
        }
    }

    /// A certificate that leaves a column out shuts the points out that are near, and not those that are as far out
    /// as the column has to be: 5e-12·x₁ + x₂ ≥ 1 with x₂ ≤ 0.99997 (and x₁ ≥ 0 in a second row, for the size of
    /// the column) has the points from x₁ = 6e6 on. One that holds by 1e-7 shuts out a point near 1, and not one at
    /// 1e9, where the rows are known to no more than that.
    @Test func whatACertificateShutsOut() throws {
        let far = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 5e-12), (0, 1, 1), (1, 0, 1)]), c: [0, 0],
            xl: [0, 0], xu: [.infinity, 0.99997], rl: [1, 0], ru: [.infinity, .infinity])
        #expect(far.farkasCheck([1, 0]).certifies)
        #expect(Simplex.shutsOut([1, 0.99997], by: [1, 0], on: far, tolerance: 1e-7))
        #expect(!Simplex.shutsOut([6.1e6, 0.99997], by: [1, 0], on: far, tolerance: 1e-7))

        let large = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, -1), (1, 0, -1), (1, 1, 1)]), c: [0, 0],
            xl: [0, 0], xu: [1e10, 1e10], rl: [1e-7, 0], ru: [.infinity, .infinity])
        #expect(large.farkasCheck([1, 1]).certifies)
        #expect(Simplex.shutsOut([1, 1], by: [1, 1], on: large, tolerance: 1e-7))
        #expect(!Simplex.shutsOut([1e9, 1e9], by: [1, 1], on: large, tolerance: 1e-7))
    }

    /// A stop of the solve, a problem that arrived with scale factors and any other end leave the answer as it is.
    @Test func aStopAScaleFactorAndAnyOtherEndLeaveTheAnswerAsItIs() async throws {
        let planted = ReviewDEF01Group.healthy(110_648)
        let found = try await DoubtedPlace(planted.lp, .primal, presolved: true)
        let place = try #require(found)
        let second = try await place.second()
        let late = try await place.held(second, deadline: .after(seconds: 0))
        #expect(isTheSame(late, second) && late.iterations == second.iterations && late.warnings == second.warnings)
        let arrived = Scaler.scale(place.lp, mode: .geometricEquilibration)
        #expect(arrived.scaling != nil)
        let scaled = try await place.held(second, on: arrived)
        #expect(isTheSame(scaled, second) && scaled.iterations == second.iterations)
        #expect(scaled.warnings == second.warnings)
        let others: [SimplexOutcome.Status] = [
            .unbounded, .cutoff, .iterationLimit, .stopped(.deadline), .numericalFailure("lost"),
        ]
        for status in others {
            var ended = second
            ended.status = status
            let held = try await place.held(ended)
            #expect(held.status == status && held.iterations == second.iterations, "\(status)")
            #expect(held.warnings == second.warnings, "\(status)")
        }
    }

    /// An optimum costs no more than four runs of 500 iterations to be held against, however long the scaled run was:
    /// on 24242, by the primal method without presolve, the fourth run goes on for as long as it may.
    @Test func anOptimumIsHeldAgainstShortRunsOnly() async throws {
        let found = try await DoubtedPlace(ReviewDEF01Group.healthy(24242).lp, .primal, presolved: false)
        var place = try #require(found)
        place.first.iterations = 10_000
        #expect(!Simplex.isProved(place.first, on: place.lp, tolerances: .default))
        let held = try await place.held(place.first)
        let taken = held.iterations - place.first.iterations
        #expect(isTheSame(held, place.first) && taken >= 500 && taken <= 2_000, "\(held.status), \(taken)")
    }

    // MARK: Seeded families

    /// 2,000 healthy programs over 6 and 8 decades by both methods, without presolve: wherever the run without
    /// scaling ends in an answer that is right, that one comes back bit by bit, and wherever it ends in a wrong one,
    /// "infeasible" or more than 1e-6 off, the planted optimum does.
    @Test func noRightAnswerMovesAndNoWrongOneStaysOnASeededFamily() async throws {
        let seeds = (20_000..<25_000).filter { ($0 / 5) % 5 >= 3 }
        let found = try await counted(seeds) { s, count in
            let planted = ReviewDEF01Group.healthy(s)
            for method in [Simplex.Method.dual, .primal] {
                let found = try await DoubtedPlace(planted.lp, method, presolved: false, limit: 3_000)
                guard let place = found else { continue }
                let second = try await place.second()
                guard second.status == .optimal || second.status == .infeasible else { continue }
                count.places += 1
                let held = try await place.held(second)
                if held.warnings.count > second.warnings.count { count.asked += 1 }
                let isRight = second.status == .optimal && place.off(second.x, planted) <= 1e-6
                if !isRight { count.replaced += 1 }
                let isWell =
                    isRight
                    ? isTheSame(held, second) : held.status == .optimal && place.off(held.x, planted) <= 1e-6
                if !isWell { count.wrong.append("\(s) \(method): \(second.status) and \(held.status)") }
            }
        }
        print("BESIDE healthy: \(found.places) places, \(found.asked) asked, \(found.replaced) replaced")
        #expect(found.wrong.isEmpty, "\(found.wrong)")
        #expect(found.places >= 100 && found.asked >= 20 && found.replaced >= 1)
    }

    /// 640 programs without a point, short of one by 1e-6 and by 1e-7 of a side, by both methods: no "infeasible" of
    /// a run without scaling becomes an optimum, though a program that near to one with a point can have points
    /// within the checker's tolerance.
    @Test func noProgramWithoutAPointIsGivenOneOnASeededFamily() async throws {
        let found = try await counted(Array(300_000..<300_320)) { s, count in
            for share in [1e-6, 1e-7] {
                let lp = try withoutAPoint(ReviewDEF01Group.healthy(s), by: share)
                for method in [Simplex.Method.dual, .primal] {
                    let found = try await DoubtedPlace(lp, method, presolved: false, limit: 3_000)
                    guard let place = found else { continue }
                    let second = try await place.second()
                    guard second.status == .infeasible else { continue }
                    count.places += 1
                    let held = try await place.held(second)
                    if held.warnings.count > second.warnings.count { count.asked += 1 }
                    if !isTheSame(held, second) { count.wrong.append("\(s) \(method) \(share): \(held.status)") }
                }
            }
        }
        print("BESIDE without a point: \(found.places) places, \(found.asked) asked")
        #expect(found.wrong.isEmpty, "\(found.wrong)")
        #expect(found.places >= 10 && found.asked >= 5)
    }

    private struct Count: Sendable {
        var places = 0, asked = 0, replaced = 0
        var wrong: [String] = []
    }

    /// The sum of what `one` counts on each seed, in 16 parts at once.
    private func counted(
        _ seeds: [Int], _ one: @escaping @Sendable (Int, inout Count) async throws -> Void
    ) async throws -> Count {
        try await withThrowingTaskGroup(of: Count.self) { group in
            for part in 0..<16 {
                group.addTask {
                    var count = Count()
                    for k in stride(from: part, to: seeds.count, by: 16) { try await one(seeds[k], &count) }
                    return count
                }
            }
            var sum = Count()
            for try await count in group {
                sum.places += count.places
                sum.asked += count.asked
                sum.replaced += count.replaced
                sum.wrong += count.wrong
            }
            return sum
        }
    }
}
