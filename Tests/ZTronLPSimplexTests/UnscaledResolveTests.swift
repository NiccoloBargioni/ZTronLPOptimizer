import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Specification v0.2 §4.2 (STB-02): the run without scaling repairs an answer that was already
// optimal within the tolerances of the scaled problem, so it may replace that answer only by a
// better one. `Simplex.resolved` is the table of §4.2 as a pure function. These tests hand it
// made-up outcomes, one for each way a second run can end, and read which answer comes back,
// with which counters and which warning.
//
// The limit (the owner's decision of 2026-12-06, "limit it, but document this choice as
// potentially problematic"): an answer that violates something on the problem as given is
// returned as optimal only if it is near, which is to say that it violates nothing at
// `Simplex.nearMissFactor` times the tolerances. The exact statements are in
// `verification/lean/UnscaledResolve.lean`; the tests name the theorem they stand on.

@Suite struct UnscaledResolveTests {
    /// What the scaled run's answer violates on the problem as given. It is the violation that
    /// remains whenever that answer is kept.
    static let left = Simplex.UnscaledViolation(primal: 0.125, dual: 0.25)
    /// A violation of the second run's own answer.
    static let secondOwn = Simplex.UnscaledViolation(primal: 0.5, dual: 0.75)

    /// A made-up outcome of a problem with two columns and one row. `mark` tells the answers of
    /// the two runs apart: it is the objective and every value of the answer.
    static func outcome(
        _ status: SimplexOutcome.Status, mark: Double, method: Simplex.Method, iterations: Int, phase1: Int,
        refactorizations: Int, warnings: [String]
    ) -> SimplexOutcome {
        SimplexOutcome(
            status: status, finalMethod: method, objective: mark, dualBound: status == .optimal ? mark : nil,
            primalFeasible: status == .optimal || status == .unbounded,
            dualFeasible: status == .optimal || status == .infeasible,
            x: [mark, mark], y: [mark], d: [mark, mark, mark],
            basis: Basis(status: [mark == 1 ? .atLower : .atUpper, .atLower, .basic], basic: [2]),
            primalRay: status == .unbounded ? [mark, 0] : nil, dualRay: status == .infeasible ? [mark] : nil,
            iterations: iterations, phase1Iterations: phase1, refactorizations: refactorizations,
            degeneracy: mark / 8, warnings: warnings)
    }

    /// The scaled run: optimal within the tolerances of the scaled problem.
    static let first = outcome(
        .optimal, mark: 1, method: .dual, iterations: 7, phase1: 3, refactorizations: 2,
        warnings: ["a warning of the scaled run"])

    /// The run without scaling, ending as `status` says.
    static func second(_ status: SimplexOutcome.Status) -> SimplexOutcome {
        outcome(
            status, mark: 2, method: .primal, iterations: 11, phase1: 5, refactorizations: 4,
            warnings: ["a warning of the run without scaling"])
    }

    /// Whether `result` is the answer of `run`: everything but the counters and the engines'
    /// warnings, which belong to the solve and not to one of its runs.
    static func isTheAnswer(of run: SimplexOutcome, _ result: SimplexOutcome) -> Bool {
        result.status == run.status && result.finalMethod == run.finalMethod && result.objective == run.objective
            && result.dualBound == run.dualBound && result.primalFeasible == run.primalFeasible
            && result.dualFeasible == run.dualFeasible && result.x == run.x && result.y == run.y && result.d == run.d
            && result.basis == run.basis && result.primalRay == run.primalRay && result.dualRay == run.dualRay
            && result.degeneracy == run.degeneracy
    }

    /// Whether `result` is a failure the table made itself, for `reason`: a run that
    /// established nothing, as the engine's own failures say it (no point that counts, no
    /// bound, no ray).
    static func isAFailure(_ reason: String, _ result: SimplexOutcome) -> Bool {
        result.status == .numericalFailure(reason) && !result.primalFeasible && !result.dualFeasible
            && result.dualBound == nil && result.primalRay == nil && result.dualRay == nil && !result.hasPrimalPoint
    }

    /// Both runs are work the solve did, whichever answer it returns.
    static func carriesBothRuns(_ result: SimplexOutcome, of second: SimplexOutcome) -> Bool {
        result.iterations == first.iterations + second.iterations
            && result.phase1Iterations == first.phase1Iterations + second.phase1Iterations
            && result.refactorizations == first.refactorizations + second.refactorizations
            && result.warnings == first.warnings + second.warnings
    }

    /// The table with every argument named once.
    static func resolved(
        _ status: SimplexOutcome.Status, violation: Simplex.UnscaledViolation? = nil, firstIsNear: Bool,
        secondIsNear: Bool = false, certified: Bool = false
    ) -> (second: SimplexOutcome, outcome: SimplexOutcome, warning: String?) {
        let second = Self.second(status)
        let result = Simplex.resolved(
            first: first, firstViolation: left, firstIsNear: firstIsNear, second: second, secondViolation: violation,
            secondIsNear: secondIsNear, certified: certified)
        return (second, result.outcome, result.warning)
    }

    static func names(_ violation: Simplex.UnscaledViolation, in warning: String) -> Bool {
        warning.contains("\(violation.primal)") && warning.contains("\(violation.dual)")
    }

    /// The answer the strategy returns, by the table of §4.2.
    enum Returned: Sendable {
        /// The second answer as it is, and no warning.
        case second
        /// The first answer, with the warning of an ill-conditioned optimum, which names the
        /// violation that remains: the first answer's.
        case firstWithItsViolation
        /// The first answer, with a warning that names the unverified claim.
        case firstBesideAnUnverifiedClaim(String)
        /// The second answer, optimal and near, with the warning of an ill-conditioned optimum,
        /// which names the violation that remains: the second answer's.
        case secondWithItsViolation
        /// What the second run ended as, its limit or its failure, with a warning that says
        /// why the scaled run's answer is not returned in its place.
        case secondAsItEnded
        /// A numerical failure the table makes, with this reason and a warning that names it.
        case failure(reason: String, names: [String])
    }

    /// One way the second run can end, and what the table of §4.2 returns for it: where the
    /// first answer is near, and where it is not.
    struct Line: Sendable, CustomTestStringConvertible {
        var name: String
        var status: SimplexOutcome.Status
        var violation: Simplex.UnscaledViolation? = nil
        var secondIsNear = false
        var certified = false
        var nearFirst: Returned
        var farFirst: Returned
        var testDescription: String { name }
    }

    static let table: [Line] = [
        // Row 1: optimal, and nothing is violated on the problem as given.
        Line(name: "clean optimal", status: .optimal, nearFirst: .second, farFirst: .second),
        // Row 2: optimal with a violation, a limit, a numerical failure.
        Line(
            name: "optimal with a violation beyond the limit", status: .optimal, violation: secondOwn,
            nearFirst: .firstWithItsViolation,
            farFirst: .failure(reason: Simplex.noAnswerHolds, names: ["\(left.dual)", "\(secondOwn.dual)"])),
        Line(
            name: "optimal with a violation within the limit", status: .optimal, violation: secondOwn,
            secondIsNear: true, nearFirst: .firstWithItsViolation, farFirst: .secondWithItsViolation),
        Line(name: "iteration limit", status: .iterationLimit, nearFirst: .firstWithItsViolation, farFirst: .secondAsItEnded),
        Line(name: "cancelled", status: .stopped(.cancelled), nearFirst: .firstWithItsViolation, farFirst: .secondAsItEnded),
        Line(name: "deadline", status: .stopped(.deadline), nearFirst: .firstWithItsViolation, farFirst: .secondAsItEnded),
        Line(name: "cutoff", status: .cutoff, nearFirst: .firstWithItsViolation, farFirst: .secondAsItEnded),
        Line(
            name: "numerical failure", status: .numericalFailure("the basis is singular"),
            nearFirst: .firstWithItsViolation, farFirst: .secondAsItEnded),
        // Row 3: infeasible or unbounded with a verified certificate.
        Line(name: "certified infeasible", status: .infeasible, certified: true, nearFirst: .second, farFirst: .second),
        Line(name: "certified unbounded", status: .unbounded, certified: true, nearFirst: .second, farFirst: .second),
        // Row 4: infeasible or unbounded without one.
        Line(
            name: "uncertified infeasible", status: .infeasible,
            nearFirst: .firstBesideAnUnverifiedClaim("infeasible"),
            farFirst: .failure(reason: Simplex.uncertifiedInfeasibility, names: ["infeasible"])),
        Line(
            name: "uncertified unbounded", status: .unbounded,
            nearFirst: .firstBesideAnUnverifiedClaim("unbounded"),
            farFirst: .failure(reason: Simplex.unverifiedRay, names: ["unbounded"])),
    ]

    /// STB-02.1, the row's check: every row of the table of §4.2 gives the outcome and the
    /// warning the table names, where the first answer is near and where it is not, and the
    /// outcome carries the counters of both runs. With a near first answer the table is the
    /// one from before the limit (`b1_new_eq_old_when_first_near`).
    @Test(arguments: table, [true, false])
    func theTableOfOutcomes(_ line: Line, firstIsNear: Bool) throws {
        let (second, result, warning) = Self.resolved(
            line.status, violation: line.violation, firstIsNear: firstIsNear, secondIsNear: line.secondIsNear,
            certified: line.certified)
        let label = "\(line.name), the first answer \(firstIsNear ? "near" : "far")"
        #expect(Self.carriesBothRuns(result, of: second), "\(label): \(result)")
        switch firstIsNear ? line.nearFirst : line.farFirst {
        case .second:
            #expect(Self.isTheAnswer(of: second, result), "\(label): \(result.status)")
            #expect(warning == nil, "\(label): \(warning ?? "")")
        case .firstWithItsViolation:
            #expect(Self.isTheAnswer(of: Self.first, result), "\(label): \(result.status)")
            let warning = try #require(warning, "\(label): no warning")
            #expect(warning.contains("ill-conditioned"), "\(label): \(warning)")
            #expect(Self.names(Self.left, in: warning), "\(label): \(warning)")
        case .firstBesideAnUnverifiedClaim(let claim):
            #expect(Self.isTheAnswer(of: Self.first, result), "\(label): \(result.status)")
            let warning = try #require(warning, "\(label): no warning")
            #expect(warning.contains(claim), "\(label): \(warning)")
        case .secondWithItsViolation:
            #expect(Self.isTheAnswer(of: second, result), "\(label): \(result.status)")
            let warning = try #require(warning, "\(label): no warning")
            #expect(warning.contains("ill-conditioned"), "\(label): \(warning)")
            #expect(Self.names(Self.secondOwn, in: warning), "\(label): \(warning)")
        case .secondAsItEnded:
            #expect(Self.isTheAnswer(of: second, result), "\(label): \(result.status)")
            let warning = try #require(warning, "\(label): no warning")
            #expect(Self.names(Self.left, in: warning), "\(label): \(warning)")
        case .failure(let reason, let names):
            #expect(Self.isAFailure(reason, result), "\(label): \(result)")
            let warning = try #require(warning, "\(label): no warning")
            #expect(names.allSatisfy { warning.contains($0) }, "\(label): \(warning)")
            #expect(Self.names(Self.left, in: warning), "\(label): \(warning)")
        }
    }

    /// Every way a second run can end, with the flags the table reads beside it.
    static let endings: [(status: SimplexOutcome.Status, violation: Simplex.UnscaledViolation?)] = [
        (.optimal, nil), (.optimal, secondOwn), (.iterationLimit, nil), (.stopped(.cancelled), nil),
        (.stopped(.deadline), nil), (.cutoff, nil), (.numericalFailure("singular"), nil), (.infeasible, nil),
        (.unbounded, nil),
    ]

    /// The decision, whatever the second run ends as and whatever the flags are: an answer
    /// that comes back as optimal is the second run's clean one, or a near one
    /// (`b2_optimal_is_clean_or_near`); a first answer beyond the limit never comes back
    /// (`b3_far_first_never_returned`); a claim comes back only with its certificate
    /// (`b5_claim_second_only_if_certified`).
    @Test func noAnswerBeyondTheLimitComesBackAsOptimal() {
        for ending in Self.endings {
            for firstIsNear in [true, false] {
                for secondIsNear in [true, false] {
                    for certified in [true, false] {
                        let (second, result, _) = Self.resolved(
                            ending.status, violation: ending.violation, firstIsNear: firstIsNear,
                            secondIsNear: secondIsNear, certified: certified)
                        let label = "\(ending.status), \(firstIsNear), \(secondIsNear), \(certified)"
                        let isFirst = Self.isTheAnswer(of: Self.first, result)
                        let isSecond = Self.isTheAnswer(of: second, result)
                        if result.status == .optimal {
                            let clean = isSecond && ending.violation == nil
                            let nearFirst = isFirst && firstIsNear
                            let nearSecond = isSecond && ending.violation != nil && secondIsNear && !firstIsNear
                            #expect(clean || nearFirst || nearSecond, "\(label): \(result)")
                        }
                        if !firstIsNear { #expect(!isFirst, "\(label): \(result)") }
                        if result.status == .infeasible || result.status == .unbounded {
                            #expect(isSecond && certified, "\(label): \(result)")
                        }
                    }
                }
            }
        }
    }

    /// The table reads a violation of an optimal second answer, whether that answer is near
    /// where the first one is not, and a certificate of a second claim, and nothing else: a
    /// certificate does not excuse a violation, a violation measured on an outcome that is not
    /// optimal does not undo a verified claim, a clean optimum needs no certificate, and a
    /// healthy second run is taken whatever the first answer was
    /// (`b4_healthy_untouched`).
    @Test func eachRowReadsOnlyWhatBelongsToIt() {
        let violated = Self.resolved(.optimal, violation: Self.secondOwn, firstIsNear: true, certified: true)
        #expect(Self.isTheAnswer(of: Self.first, violated.outcome))
        // A near second answer does not displace a near first one.
        let both = Self.resolved(.optimal, violation: Self.secondOwn, firstIsNear: true, secondIsNear: true)
        #expect(Self.isTheAnswer(of: Self.first, both.outcome))
        for firstIsNear in [true, false] {
            for secondIsNear in [true, false] {
                let clean = Self.resolved(.optimal, firstIsNear: firstIsNear, secondIsNear: secondIsNear)
                #expect(Self.isTheAnswer(of: clean.second, clean.outcome) && clean.warning == nil)
                for status in [SimplexOutcome.Status.infeasible, .unbounded] {
                    let proved = Self.resolved(
                        status, violation: Self.secondOwn, firstIsNear: firstIsNear, secondIsNear: secondIsNear,
                        certified: true)
                    #expect(Self.isTheAnswer(of: proved.second, proved.outcome) && proved.warning == nil, "\(status)")
                    // A claim is not an answer that could be near.
                    let unproved = Self.resolved(status, firstIsNear: firstIsNear, secondIsNear: secondIsNear)
                    #expect(!Self.isTheAnswer(of: unproved.second, unproved.outcome), "\(status)")
                }
                for status in [SimplexOutcome.Status.iterationLimit, .stopped(.deadline), .cutoff, .numericalFailure("singular")] {
                    // Neither a certificate nor nearness is read beside a run that stopped.
                    let stopped = Self.resolved(
                        status, firstIsNear: firstIsNear, secondIsNear: secondIsNear, certified: true)
                    let expected = firstIsNear ? Self.first : stopped.second
                    #expect(Self.isTheAnswer(of: expected, stopped.outcome), "\(status)")
                }
            }
        }
    }

    /// "The violation that remains" is the one of the answer that is returned. A second run
    /// that ends at a limit or in a failure has no answer to measure, and one that ends optimal
    /// with a violation of its own beside a near first answer is not the answer returned: the
    /// warning names the first run's violation as what remains, and says how the second run
    /// ended (its own violation, or the reason of its failure). Where the second answer is the
    /// one returned, its violation is the one that remains, and the warning says what the
    /// scaled run's answer was left with.
    @Test func theViolationNamedIsTheOneOfTheAnswerReturned() throws {
        // No second violation exists: the numbers can only be the first run's.
        let failed = try #require(Self.resolved(.numericalFailure("the basis is singular"), firstIsNear: true).warning)
        #expect(Self.names(Self.left, in: failed), "\(failed)")
        #expect(failed.contains("the basis is singular"), "\(failed)")
        let limited = try #require(Self.resolved(.iterationLimit, firstIsNear: true).warning)
        #expect(Self.names(Self.left, in: limited), "\(limited)")

        // Both exist: the first run's remains, the second run's is how that run ended.
        let violated = try #require(Self.resolved(.optimal, violation: Self.secondOwn, firstIsNear: true).warning)
        #expect(Self.names(Self.left, in: violated) && Self.names(Self.secondOwn, in: violated), "\(violated)")

        // The second answer is returned: its violation remains; the first run's is why.
        let taken = try #require(
            Self.resolved(.optimal, violation: Self.secondOwn, firstIsNear: false, secondIsNear: true).warning)
        #expect(Self.names(Self.secondOwn, in: taken) && Self.names(Self.left, in: taken), "\(taken)")

        // Neither is returned: the failure names both.
        let neither = try #require(Self.resolved(.optimal, violation: Self.secondOwn, firstIsNear: false).warning)
        #expect(Self.names(Self.secondOwn, in: neither) && Self.names(Self.left, in: neither), "\(neither)")

        // A second run that stopped beside a far first answer: the reason of its failure, and
        // what the scaled run's answer misses by.
        let stopped = try #require(Self.resolved(.numericalFailure("the basis is singular"), firstIsNear: false).warning)
        #expect(Self.names(Self.left, in: stopped) && stopped.contains("the basis is singular"), "\(stopped)")

        // The answer kept beside an unverified claim has the same violation left, and the
        // failure made of an unverified claim says what the scaled run's answer misses by.
        for status in [SimplexOutcome.Status.infeasible, .unbounded] {
            for firstIsNear in [true, false] {
                let unproved = try #require(Self.resolved(status, firstIsNear: firstIsNear).warning)
                #expect(Self.names(Self.left, in: unproved), "\(unproved)")
            }
        }
    }

    /// A second run that changes nothing in what is returned changes nothing else either: the
    /// first answer comes back value for value, its own warnings first. A failure the table
    /// makes keeps the second run's iterate and claims nothing with it.
    @Test func theInputsAreNotMixed() {
        let kept = Self.resolved(.iterationLimit, firstIsNear: true).outcome
        #expect(kept.x == [1, 1] && kept.y == [1] && kept.d == [1, 1, 1] && kept.objective == 1)
        #expect(kept.warnings == ["a warning of the scaled run", "a warning of the run without scaling"])
        #expect(kept.iterations == 18 && kept.phase1Iterations == 8 && kept.refactorizations == 6)

        let taken = Self.resolved(.optimal, firstIsNear: true).outcome
        #expect(taken.x == [2, 2] && taken.y == [2] && taken.d == [2, 2, 2] && taken.objective == 2)
        #expect(taken.warnings == ["a warning of the scaled run", "a warning of the run without scaling"])
        #expect(taken.iterations == 18 && taken.phase1Iterations == 8 && taken.refactorizations == 6)

        let failed = Self.resolved(.unbounded, firstIsNear: false).outcome
        #expect(Self.isAFailure(Simplex.unverifiedRay, failed))
        #expect(failed.x == [2, 2] && failed.basis == Self.second(.unbounded).basis)
        #expect(failed.warnings == ["a warning of the scaled run", "a warning of the run without scaling"])
        #expect(failed.iterations == 18 && failed.phase1Iterations == 8 && failed.refactorizations == 6)
    }
}

// The limit itself: `Simplex.isNear`, the measure of `Simplex.unscaledViolation` asked again at
// `Simplex.nearMissFactor` times the tolerances (`a3_near_iff_clean_scaled`).

@Suite struct NearMissTests {
    /// (10, 10) is optimal: both columns at their upper bounds with reduced cost -1, the row's
    /// logical basic.
    static let slack = denseLP(c: [-1, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [100], xu: [10, 10])
    /// The same with a cost of -1e9 on the first column: its reduced cost is allowed 100.
    static let heavy = denseLP(c: [-1e9, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [100], xu: [10, 10])

    static func answer(x: [Double] = [10, 10], d: [Double] = [-1, -1, 0]) -> SimplexOutcome {
        SimplexOutcome(
            status: .optimal, finalMethod: .dual, objective: 0, dualBound: nil, primalFeasible: true,
            dualFeasible: true, x: x, y: [0], d: d, basis: Basis(status: [.atUpper, .atUpper, .basic], basic: [2]),
            primalRay: nil, dualRay: nil, iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0,
            warnings: [])
    }

    /// Whether the answer violates something at the tolerances, and whether it is near.
    static func standing(_ outcome: SimplexOutcome, on lp: CompiledLP = slack, _ tolerances: Tolerances = .default)
        -> (violated: Bool, near: Bool)
    {
        (
            Simplex.unscaledViolation(of: outcome, on: lp, tolerances: tolerances) != nil,
            Simplex.isNear(outcome, on: lp, tolerances: tolerances)
        )
    }

    /// §4.9 names the constant.
    @Test func theLimitIsTenTimesTheTolerances() {
        #expect(Simplex.nearMissFactor == 10)
    }

    @Test func aReducedCostWithinTenAllowancesIsNear() {
        // A reduced cost of the wrong sign beside a cost of 1: the allowance is 1e-7.
        #expect(Self.standing(Self.answer(d: [5e-7, -1, 0])) == (true, true))
        #expect(Self.standing(Self.answer(d: [9e-7, -1, 0])) == (true, true))
        // Half an allowance on either side of the limit: it is 10, not 9 and not 11.
        #expect(Self.standing(Self.answer(d: [9.5e-7, -1, 0])) == (true, true))
        #expect(Self.standing(Self.answer(d: [1.05e-6, -1, 0])) == (true, false))
        #expect(Self.standing(Self.answer(d: [1.1e-6, -1, 0])) == (true, false))
        #expect(Self.standing(Self.answer(d: [1, -1, 0])) == (true, false))
        // The allowance is relative: beside a cost of 1e9 it is 100, and the limit 1000.
        #expect(Self.standing(Self.answer(d: [500, -1, 0]), on: Self.heavy) == (true, true))
        #expect(Self.standing(Self.answer(d: [1500, -1, 0]), on: Self.heavy) == (true, false))
    }

    @Test func aBoundWithinTenAllowancesIsNear() {
        // A bound of 10: the allowance is 1e-6.
        #expect(Self.standing(Self.answer(x: [10 + 5e-6, 10])) == (true, true))
        #expect(Self.standing(Self.answer(x: [10 + 2e-5, 10])) == (true, false))
        // The row: an activity of 10 against an upper bound of 100 has room; against 9.99999 it
        // exceeds it by 1e-5, ten times the allowance of 1e-6 and a little more.
        let tight = denseLP(c: [-1, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [10 - 5e-6], xu: [10, 10])
        #expect(Self.standing(Self.answer(), on: tight) == (true, true))
        let tighter = denseLP(c: [-1, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [10 - 2e-5], xu: [10, 10])
        #expect(Self.standing(Self.answer(), on: tighter) == (true, false))
    }

    /// The limit is a multiple of the tolerances the caller set, not a number of its own.
    @Test func theLimitMovesWithTheTolerances() {
        var strict = Tolerances.default
        strict.primalFeasibility = 1e-9
        strict.dualFeasibility = 1e-9
        #expect(Self.standing(Self.answer(d: [5e-9, -1, 0]), strict) == (true, true))
        #expect(Self.standing(Self.answer(d: [5e-8, -1, 0]), strict) == (true, false))
        #expect(Self.standing(Self.answer(d: [5e-8, -1, 0])) == (false, true))
    }

    /// An answer that holds is near (`a2_clean_near`); one with a value that is not a number
    /// is not, at any multiple.
    @Test func aCleanAnswerIsNearAndOneThatIsNoNumberIsNot() {
        #expect(Self.standing(Self.answer()) == (false, true))
        #expect(Self.standing(Self.answer(x: [.nan, 10])) == (true, false))
        #expect(Self.standing(Self.answer(d: [-1, .infinity, 0])) == (true, false))
    }
}

// The table and the limit on answers the engine gives. The model is `mixedRowLP` with a bound
// on its row and on its second column:
//
//     min -x0 - c1*x1   subject to   1e-20*x0 + x1 <= row,   0 <= x0 <= 10,   0 <= x1 <= column.
//
// The scaled run ends "optimal" at (10, 0), objective -10, with the reduced cost of x1 of the
// wrong sign by c1 on the problem as given; the optimum is -10 - c1*(row - 1e-19), at
// (10, row - 1e-19) (`c9_N_optimum`). So the miss is c1 / 1e-7 tolerances and the distance from
// the optimum is c1*row: the two can be set apart at will, which is what makes the limit a
// choice that can be wrong both ways.

@Suite struct KeptAnswerTests {
    static func rowLP(c1: Double, row: Double = 1, column: Double = 10) -> (lp: CompiledLP, optimum: Double) {
        let lp = denseLP(c: [-1, -c1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [row], xu: [10, column])
        return (lp, -10 - c1 * (row - 1e-19))
    }

    /// The two runs of `Simplex.solveReduced` on `lp`, made as it makes them (the scaled run,
    /// then no scaling from the basis reached), measured on `lp`, and what the table returns.
    /// `failingResidualChecks` is the hook row STB-02.3 names: with 3 the second run ends in a
    /// numerical failure, with 0 it is healthy.
    static func solved(_ lp: CompiledLP, _ method: Simplex.Method, failingResidualChecks: Int) async throws -> (
        first: SimplexOutcome, left: Simplex.UnscaledViolation, firstIsNear: Bool, second: SimplexOutcome,
        returned: SimplexOutcome, warning: String?
    ) {
        let strategy = Simplex(method)
        var scaled = strategy.engine(
            on: Scaler.scale(lp, mode: strategy.scaling), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        let first = try await scaled.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let left = try #require(Simplex.unscaledViolation(of: first, on: lp, tolerances: strategy.tolerances))
        let firstIsNear = Simplex.isNear(first, on: lp, tolerances: strategy.tolerances)

        var unscaled = strategy.engine(on: Scaler.scale(lp, mode: .none), given: lp, context: SolveContext(), sink: nil)
        unscaled.faults.failingResidualChecks = failingResidualChecks
        var again = WorkGate(deadline: .none)
        let second = try await unscaled.run(
            method: method, warmStart: .basis(first.basis), cutoff: nil, iterationLimit: nil, gate: &again)
        let own = second.status == .optimal ? Simplex.unscaledViolation(of: second, on: lp, tolerances: strategy.tolerances) : nil
        let result = Simplex.resolved(
            first: first, firstViolation: left, firstIsNear: firstIsNear, second: second, secondViolation: own,
            secondIsNear: own != nil && Simplex.isNear(second, on: lp, tolerances: strategy.tolerances),
            certified: false)
        return (first, left, firstIsNear, second, result.outcome, result.warning)
    }

    static let residualFailure = "the basis residual check failed three times in a row"

    /// A healthy second run is taken whatever the first answer misses by: the optimum, and no
    /// warning of the table (`b4_healthy_untouched`).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aHealthySecondRunIsTaken(_ method: Simplex.Method) async throws {
        for c1 in [5e-7, 1.0] {
            let (lp, optimum) = Self.rowLP(c1: c1)
            let run = try await Self.solved(lp, method, failingResidualChecks: 0)
            #expect(run.returned.status == .optimal, "c1 = \(c1): \(run.returned.status)")
            #expect(abs(run.returned.objective - optimum) <= 1e-9, "c1 = \(c1): \(run.returned.objective)")
            #expect(run.warning == nil, "c1 = \(c1): \(run.warning ?? "")")
        }
    }

    /// For STB-02.3, which puts the table into `solveReduced`: a failed second run keeps a near
    /// miss and does not keep a far one.
    ///
    /// With c1 = 5e-7 the scaled answer misses by 5 tolerances and is 5e-7 above the optimum
    /// (`c8_near_at_Klimit`): it is kept, `.optimal`, with the warning that names the 5e-7.
    /// With c1 = 1, `mixedRowLP(k: 20)`, it misses by 1e7 tolerances and is 1 above the optimum
    /// (`c8_far_when_c_one`, `c7_gap`): the answer is the second run's failure, and the warning
    /// says what the scaled answer missed by. Before the limit that answer was `.optimal`, -10.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aFailedSecondRunKeepsANearMissAndNotAFarOne(_ method: Simplex.Method) async throws {
        let (nearLP, nearOptimum) = Self.rowLP(c1: 5e-7)
        let near = try await Self.solved(nearLP, method, failingResidualChecks: 3)
        #expect(near.second.status == .numericalFailure(Self.residualFailure), "\(near.second.status)")
        #expect(near.left.primal == 0 && abs(near.left.dual - 5e-7) <= 1e-15 && near.firstIsNear, "\(near.left)")
        #expect(near.returned.status == .optimal, "\(near.returned.status)")
        #expect(abs(near.returned.objective - nearOptimum) <= 1e-6, "\(near.returned.objective), \(nearOptimum)")
        let kept = try #require(near.warning)
        #expect(kept.contains("\(near.left.dual)") && kept.contains("ill-conditioned"), "\(kept)")

        let (farLP, farOptimum) = Self.rowLP(c1: 1)
        let far = try await Self.solved(farLP, method, failingResidualChecks: 3)
        #expect(far.first.status == .optimal && abs(far.first.objective + 10) <= 1e-9, "\(far.first.objective)")
        #expect(abs(far.first.objective - farOptimum) >= 0.99, "\(far.first.objective), \(farOptimum)")
        #expect(far.left.primal == 0 && abs(far.left.dual - 1) <= 1e-9 && !far.firstIsNear, "\(far.left)")
        #expect(far.returned.status == .numericalFailure(Self.residualFailure), "\(far.returned.status)")
        let refused = try #require(far.warning)
        #expect(refused.contains("\(far.left.dual)"), "\(refused)")
    }

    /// POTENTIALLY PROBLEMATIC, one way (§13.17): the limit keeps an answer that is far from
    /// the optimum. A demonstration of what the rule does, not a promise of the specification.
    ///
    /// The limit is on the violation, in tolerances; the distance from the optimum is the
    /// violation times how far the column can still move, and nothing bounds that
    /// (`c10_near_miss_gap`, `c10_gap_unbounded`). With c1 = 5e-7 and a row bound of 1e9 the
    /// scaled answer misses by 5 tolerances, as the kept answer of `supportcase35` misses by
    /// 2.4, and is 500 above the optimum: after a failed second run the answer is `.optimal`,
    /// -10, where the optimum is -510.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theLimitKeepsAnAnswerFarFromTheOptimum(_ method: Simplex.Method) async throws {
        let (lp, optimum) = Self.rowLP(c1: 5e-7, row: 1e9, column: 1e10)
        #expect(abs(optimum + 510) <= 1e-9)
        let healthy = try await Self.solved(lp, method, failingResidualChecks: 0)
        #expect(healthy.returned.status == .optimal && abs(healthy.returned.objective - optimum) <= 1e-6)

        let run = try await Self.solved(lp, method, failingResidualChecks: 3)
        #expect(run.second.status == .numericalFailure(Self.residualFailure), "\(run.second.status)")
        #expect(run.left.primal == 0 && abs(run.left.dual - 5e-7) <= 1e-15 && run.firstIsNear, "\(run.left)")
        #expect(run.returned.status == .optimal, "\(run.returned.status)")
        #expect(abs(run.returned.objective + 10) <= 1e-9, "\(run.returned.objective)")
        #expect(run.returned.objective - optimum >= 499, "\(run.returned.objective), optimum \(optimum)")
        #expect(run.warning != nil)
    }

    /// POTENTIALLY PROBLEMATIC, the other way (§13.17): the limit refuses an answer that is as
    /// good as the optimum. A demonstration of what the rule does, not a promise of the
    /// specification.
    ///
    /// With c1 = 1e-5 and a row bound of 1e-3 the scaled answer misses by 100 tolerances and is
    /// 1e-8 above the optimum (`c11_far_miss_small_gap`): after a failed second run the answer
    /// is that run's failure, where the answer refused was right to 1e-8. It is the cost the
    /// owner's rule of 2026-12-03 warns of (a defense that refuses a healthy case).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theLimitRefusesAnAnswerCloseToTheOptimum(_ method: Simplex.Method) async throws {
        let (lp, optimum) = Self.rowLP(c1: 1e-5, row: 1e-3)
        let run = try await Self.solved(lp, method, failingResidualChecks: 3)
        #expect(run.second.status == .numericalFailure(Self.residualFailure), "\(run.second.status)")
        #expect(run.first.status == .optimal && abs(run.first.objective - optimum) <= 2e-8, "\(run.first.objective)")
        #expect(run.left.primal == 0 && abs(run.left.dual - 1e-5) <= 1e-15 && !run.firstIsNear, "\(run.left)")
        #expect(run.returned.status == .numericalFailure(Self.residualFailure), "\(run.returned.status)")
    }
}

// `Simplex.secondRun` (STB-02.2): the run without scaling of `Simplex.solveReduced`, as a
// function of its own. It is handed the scaled run's answer and the problem before scaling,
// makes the engine as the solve made it, starts it from the basis reached and returns what that
// run concludes, with the counters of both runs and the warnings of both engines. `faults` is
// set on that engine before it runs: it is how a test makes the second run of a solve fail.
// (Since STB-02.3 what it returns is the table's choice between the two answers, which is the
// second run's wherever these tests look: `ChosenAnswerTests` has the choice.)
//
// The step moves code and changes no answer. What is tested here is what the move has to keep
// (the run is reached, from the basis reached, without scaling, under the solve's gate, with
// the sums) and the one thing it adds (the hook). Each test uses a second run that ends as it
// would whatever §4.2's table does with it: a healthy one, which is taken (`b4_healthy_untouched`),
// or one beside the first answer of `mixedRowLP(k: 20)`, which misses by 1e7 tolerances and is
// never kept.

@Suite struct SecondRunTests {
    /// The scaled run of `Simplex.solveReduced` on `lp`, made as it makes it, and what its
    /// answer violates on `lp`: the reason for a second run.
    static func scaledRun(_ lp: CompiledLP, _ method: Simplex.Method) async throws -> (
        strategy: Simplex, first: SimplexOutcome, left: Simplex.UnscaledViolation
    ) {
        let strategy = Simplex(method)
        var scaled = strategy.engine(
            on: Scaler.scale(lp, mode: strategy.scaling), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        let first = try await scaled.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(first.status == .optimal, "\(first.status)")
        let left = try #require(Simplex.unscaledViolation(of: first, on: lp, tolerances: strategy.tolerances))
        return (strategy, first, left)
    }

    /// The block of `solveReduced` as it was before the move: an engine on `lp` without
    /// scaling, run from `basis`.
    static func blockBeforeTheMove(_ strategy: Simplex, _ lp: CompiledLP, from basis: Basis) async throws
        -> SimplexOutcome
    {
        var unscaled = strategy.engine(on: Scaler.scale(lp, mode: .none), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        return try await unscaled.run(
            method: strategy.method, warmStart: .basis(basis), cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// The check of row STB-02.2: the move leaves the solve as it was. `mixedRowLP` still warns
    /// that it was solved again without scaling and still reaches its optimum; and the function,
    /// handed the scaled run's answer, which stops c1 short of the optimum, is what reaches it.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondRunIsStillReached(_ method: Simplex.Method) async throws {
        for k in [16, 20, 30, 60] {
            for c1 in [1.0, 3.0] {
                let (lp, optimum) = mixedRowLP(k: k, c1: c1)
                let label = "k = \(k), c1 = \(c1)"
                let analysis = try await Simplex(method).solve(lp)
                #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
                let objective = try #require(analysis.objectiveValue)
                #expect(abs(objective - optimum) <= 1e-9, "\(label): objective \(objective), optimum \(optimum)")
                #expect(
                    analysis.warnings.contains(where: { $0.contains("without scaling") }),
                    "\(label): \(analysis.warnings)")

                let run = try await Self.scaledRun(lp, method)
                #expect(run.first.objective - optimum >= 0.99 * c1, "\(label): \(run.first.objective)")
                var gate = WorkGate(deadline: .none)
                let second = try await run.strategy.secondRun(
                    first: run.first, on: lp, context: SolveContext(), sink: nil, gate: &gate,
                    faults: SimplexFaultInjection())
                #expect(second.status == .optimal, "\(label): \(second.status)")
                #expect(abs(second.objective - optimum) <= 1e-9, "\(label): \(second.objective), optimum \(optimum)")
                #expect(
                    Simplex.unscaledViolation(of: second, on: lp, tolerances: run.strategy.tolerances) == nil,
                    "\(label)")
            }
        }
    }

    /// `faults` is set on the second engine before it runs: with three failing residual checks
    /// that run ends in the engine's numerical failure, where without them it reaches the
    /// optimum. This is the hook row STB-02.3 needs.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theFaultsAreSetOnTheSecondEngineBeforeItRuns(_ method: Simplex.Method) async throws {
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        #expect(!Simplex.isNear(run.first, on: lp, tolerances: run.strategy.tolerances), "\(run.left)")

        var faults = SimplexFaultInjection()
        faults.failingResidualChecks = 3
        var gate = WorkGate(deadline: .none)
        let failed = try await run.strategy.secondRun(
            first: run.first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: faults)
        #expect(failed.status == .numericalFailure(KeptAnswerTests.residualFailure), "\(failed.status)")

        // The control: the same call with no fault.
        var again = WorkGate(deadline: .none)
        let healthy = try await run.strategy.secondRun(
            first: run.first, on: lp, context: SolveContext(), sink: nil, gate: &again,
            faults: SimplexFaultInjection())
        #expect(healthy.status == .optimal, "\(healthy.status)")
        #expect(abs(healthy.objective - optimum) <= 1e-9, "\(healthy.objective), optimum \(optimum)")
    }

    /// What comes back is what the block of `solveReduced` gave before the move: the answer of
    /// an engine without scaling started from the first answer's basis, with the counters of
    /// both runs. The first answer is marked, so that a sum can be told from its terms.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func whatComesBackIsTheRunWithoutScalingFromTheBasisReached(_ method: Simplex.Method) async throws {
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        var first = run.first
        first.iterations += 100
        first.phase1Iterations += 10
        first.refactorizations += 1_000
        first.warnings = ["a warning of the scaled run"] + first.warnings

        let expected = try await Self.blockBeforeTheMove(run.strategy, lp, from: first.basis)
        var gate = WorkGate(deadline: .none)
        let second = try await run.strategy.secondRun(
            first: first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: SimplexFaultInjection())
        #expect(UnscaledResolveTests.isTheAnswer(of: expected, second), "\(second.status), \(second.x)")
        #expect(second.iterations == first.iterations + expected.iterations, "\(second.iterations)")
        #expect(second.phase1Iterations == first.phase1Iterations + expected.phase1Iterations)
        #expect(second.refactorizations == first.refactorizations + expected.refactorizations)
        #expect(second.warnings == first.warnings + expected.warnings, "\(second.warnings)")

        // From the basis it is handed, not from scratch: the run above has pivots to make, and
        // handed the basis of the optimum it has none.
        #expect(expected.status == .optimal && expected.iterations > 0, "\(expected.status), \(expected.iterations)")
        var atTheOptimum = expected
        atTheOptimum.iterations = 100
        var other = WorkGate(deadline: .none)
        let settled = try await run.strategy.secondRun(
            first: atTheOptimum, on: lp, context: SolveContext(), sink: nil, gate: &other,
            faults: SimplexFaultInjection())
        #expect(settled.status == .optimal && abs(settled.objective - optimum) <= 1e-9, "\(settled.status)")
        #expect(settled.iterations == 100, "\(settled.iterations)")
    }

    /// The warnings of both engines come back, the first run's first (§4.2). The second engine
    /// is made to warn by a basis that does not fit the problem, which it says before it starts
    /// from the all-logical one.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theWarningsOfTheFirstRunComeFirst(_ method: Simplex.Method) async throws {
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        var first = run.first
        first.warnings = ["a warning of the scaled run"]
        first.basis = Basis(status: [], basic: [])

        let expected = try await Self.blockBeforeTheMove(run.strategy, lp, from: first.basis)
        #expect(expected.warnings.count == 1 && expected.warnings[0].contains("does not fit"), "\(expected.warnings)")
        var gate = WorkGate(deadline: .none)
        let second = try await run.strategy.secondRun(
            first: first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: SimplexFaultInjection())
        #expect(second.status == .optimal && abs(second.objective - optimum) <= 1e-9, "\(second.status)")
        #expect(second.warnings == ["a warning of the scaled run"] + expected.warnings, "\(second.warnings)")
    }

    /// The second run is a stage of the same solve: it runs under the gate it is handed, the
    /// one of the scaled run, so that what stops the solve stops it too (rule L1). With the
    /// gate's flag raised it ends stopped, and it is that gate which was asked.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondRunStopsWithTheSolve(_ method: Simplex.Method) async throws {
        let (lp, _) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        let flag = StopFlag()
        flag.set()
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        let stopped = try await run.strategy.secondRun(
            first: run.first, on: lp, context: SolveContext(), sink: nil, gate: &gate, faults: SimplexFaultInjection())
        #expect(stopped.status == .stopped(.cancelled), "\(stopped.status)")
        #expect(gate.checks > 0)
    }

    /// The second engine reports to the sink it is handed, the one of the solve: its iterations
    /// reach the solve's listener. (`heard` is a one-way flag the listener raises.)
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondEngineReportsToTheSinkOfTheSolve(_ method: Simplex.Method) async throws {
        let (lp, _) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        let heard = StopFlag()
        let sink = EventSink { event in
            if case .simplexIteration = event { heard.set() }
        }
        var gate = WorkGate(deadline: .none)
        let second = try await run.strategy.secondRun(
            first: run.first, on: lp, context: SolveContext(), sink: sink, gate: &gate, faults: SimplexFaultInjection())
        #expect(second.status == .optimal, "\(second.status)")
        #expect(heard.isSet)
    }

    /// And the solve hands its own sink on: after the warning that the problem is solved again
    /// without scaling, the listener of the solve still hears iterations, which only the second
    /// engine can report. A problem the scaled tolerances resolve has no such warning.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theListenerOfASolveHearsItsSecondRun(_ method: Simplex.Method) async throws {
        for (k, twoRuns) in [(20, true), (4, false)] {
            let warned = StopFlag()
            let heardAfterwards = StopFlag()
            var context = SolveContext()
            context.progress = { event in
                if case .warning(let text) = event, text.contains("without scaling") { warned.set() }
                if case .simplexIteration = event, warned.isSet { heardAfterwards.set() }
            }
            let (lp, optimum) = mixedRowLP(k: k)
            let analysis = try await Simplex(method).solve(lp, context: context)
            #expect(analysis.status == .optimal, "k = \(k): \(analysis.status)")
            #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-9, "k = \(k)")
            #expect(warned.isSet == twoRuns, "k = \(k)")
            #expect(heardAfterwards.isSet == twoRuns, "k = \(k)")
        }
    }

    /// The second engine has the run-level resources of the context it is handed, the one of
    /// the solve. A kernel provider and the policy that forces it at any size make them
    /// visible on a small problem: the engine of the primal method asks the provider for its
    /// scanner, once (`KernelSeamTests`; the dual method prices rows and asks for none).
    @Test func theSecondEngineHasTheResourcesOfTheContext() async throws {
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, .primal)
        let log = ScanLog()
        var context = SolveContext()
        context.metal = .forced
        context.accelerator = StubProvider(honest: true, log: log)
        var gate = WorkGate(deadline: .none)
        let second = try await run.strategy.secondRun(
            first: run.first, on: lp, context: context, sink: nil, gate: &gate, faults: SimplexFaultInjection())
        #expect(second.status == .optimal && abs(second.objective - optimum) <= 1e-9, "\(second.status)")
        #expect(await log.requests == 1)
    }

    /// And the solve hands its own context on: one request for each engine it makes, two where
    /// there is a second run and one where the scaled tolerances resolve the problem.
    @Test func bothEnginesOfASolveHaveItsResources() async throws {
        for (k, engines) in [(20, 2), (4, 1)] {
            let log = ScanLog()
            var context = SolveContext()
            context.metal = .forced
            context.accelerator = StubProvider(honest: true, log: log)
            let (lp, optimum) = mixedRowLP(k: k)
            let analysis = try await Simplex(.primal).solve(lp, context: context)
            #expect(analysis.status == .optimal, "k = \(k): \(analysis.status)")
            #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-9, "k = \(k)")
            #expect(await log.requests == engines, "k = \(k)")
        }
    }

    /// `mixedRowLP(k: 20)` with `rows` rows: min -x0 - x1 - ... - xN subject to
    /// 1e-20*x0 + xj <= 1 for j = 1...N, 0 <= x <= 10. The scaled run ends at x0 = 10 with
    /// every other column at 0, and the run without scaling has every one of them to bring in.
    static func manyRowLP(rows: Int) -> CompiledLP {
        var matrix = [[Double]](repeating: [Double](repeating: 0, count: rows + 1), count: rows)
        for i in 0..<rows {
            matrix[i][0] = 1e-20
            matrix[i][i + 1] = 1
        }
        return denseLP(
            c: [Double](repeating: -1, count: rows + 1), rows: matrix, rl: [Double](repeating: -.infinity, count: rows),
            ru: [Double](repeating: 1, count: rows), xu: [Double](repeating: 10, count: rows + 1))
    }

    /// What the gate of a solve has that another gate has not is the solve's deadline, and
    /// nothing else that stops a run. Under a gate whose deadline has passed the second run
    /// ends stopped; under one with no deadline, which is what a solve handing in a gate of
    /// its own would give it, it reaches the optimum. A cancellation stops it under either,
    /// since every gate asks the task: a cancelled solve cannot tell which gate its second
    /// run has.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onlyTheDeadlineTellsTheGateOfTheSolveFromAnother(_ method: Simplex.Method) async throws {
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await Self.scaledRun(lp, method)
        let (strategy, first) = (run.strategy, run.first)
        @Sendable func second(under deadline: Deadline, cancelled: Bool) async throws -> SimplexOutcome {
            try await Task {
                if cancelled { withUnsafeCurrentTask { $0?.cancel() } }
                var gate = WorkGate(deadline: deadline)
                return try await strategy.secondRun(
                    first: first, on: lp, context: SolveContext(), sink: nil, gate: &gate,
                    faults: SimplexFaultInjection())
            }.value
        }
        let passed = Deadline.after(seconds: 0)
        #expect(try await second(under: passed, cancelled: false).status == .stopped(.deadline))
        let free = try await second(under: .none, cancelled: false)
        #expect(free.status == .optimal && abs(free.objective - optimum) <= 1e-9, "\(free.status)")
        #expect(try await second(under: passed, cancelled: true).status == .stopped(.cancelled))
        #expect(try await second(under: .none, cancelled: true).status == .stopped(.cancelled))
    }

    /// The solve hands its second run the gate of its first, so its time limit holds for both
    /// runs. What can sit between the two runs is a listener: the warning that the problem is
    /// solved again without scaling reaches it before the second run starts, and the solve
    /// waits for it to return. Here it holds the solve until the time limit has passed. The
    /// second run then has 200 columns to bring in, more pivots than the 64 ticks a gate can go
    /// without asking the clock, so it is stopped by the time limit whatever the stride the
    /// first run left the gate with. A solve that handed in a gate of its own would come back
    /// optimal, as the control without a limit does.
    ///
    /// The limit has to outlast the scaled run, and no test can promise that of a clock: a
    /// limit the scaled run does not end in gives no such warning, and a longer one is tried.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theTimeLimitOfASolveHoldsForItsSecondRun(_ method: Simplex.Method) async throws {
        let lp = Self.manyRowLP(rows: 200)
        let control = try await Simplex(method, presolve: false).solve(lp)
        #expect(control.status == .optimal, "\(control.status)")
        #expect(control.warnings.contains(where: { $0.contains("without scaling") }), "\(control.warnings)")
        let run = try await Self.scaledRun(lp, method)
        let alone = try await Self.blockBeforeTheMove(run.strategy, lp, from: run.first.basis)
        #expect(alone.status == .optimal && alone.iterations >= 100, "\(alone.status), \(alone.iterations)")

        for limit in [0.05, 0.5, 5.0] {
            let held = StopFlag()
            var context = SolveContext()
            context.timeLimit = limit
            context.progress = { event in
                guard case .warning(let text) = event, text.contains("without scaling") else { return }
                held.set()
                // The solve's deadline was set before this warning: `limit` from now it has passed.
                let until = Deadline.now &+ UInt64(limit * 1e9)
                while Deadline.now < until {}
            }
            let analysis = try await Simplex(method, presolve: false).solve(lp, context: context)
            guard held.isSet else { continue }
            #expect(analysis.status.stopReason == .timeLimit, "limit \(limit): \(analysis.status)")
            return
        }
        Issue.record("the scaled run did not end within a time limit of 5 seconds")
    }
}

// `Simplex.secondRun` with the table in it (STB-02.3). The function measures both answers on the
// problem before scaling (`unscaledViolation`, `isNear`), checks the certificate of a claim there
// (`farkasCheck`, `rayCheck`), and returns what the table of §4.2 chooses, with the table's
// warning after the warnings of both engines; the same warning is sent to the sink.
//
// The measuring is a function of its own, `Simplex.resolved(first:second:on:tolerances:)`, so
// that it can be handed second answers no engine gives: an engine withdraws a claim it cannot
// prove before it returns, and its refinement leaves no optimum with a violation on a one-row
// model. Through `secondRun` the tests use the hook of STB-02.2.

@Suite struct ChosenAnswerTests {
    /// Three failing residual checks: the hook the row names, which ends the second run in the
    /// engine's numerical failure.
    static func failing() -> SimplexFaultInjection {
        var faults = SimplexFaultInjection()
        faults.failingResidualChecks = 3
        return faults
    }

    /// The run without scaling by itself, made as `secondRun` makes it, with `faults` on its
    /// engine: how that run ends, before anything is chosen.
    static func runAlone(
        _ strategy: Simplex, _ lp: CompiledLP, from basis: Basis, faults: SimplexFaultInjection = SimplexFaultInjection()
    ) async throws -> SimplexOutcome {
        var unscaled = strategy.engine(on: Scaler.scale(lp, mode: .none), given: lp, context: SolveContext(), sink: nil)
        unscaled.faults = faults
        var gate = WorkGate(deadline: .none)
        return try await unscaled.run(
            method: strategy.method, warmStart: .basis(basis), cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// `secondRun`, and every warning its sink was sent, in order.
    static func secondRun(
        _ strategy: Simplex, first: SimplexOutcome, on lp: CompiledLP,
        faults: SimplexFaultInjection = SimplexFaultInjection()
    ) async throws -> (outcome: SimplexOutcome, heard: [String]) {
        let sink = EventSink(nil)
        var gate = WorkGate(deadline: .none)
        let outcome = try await strategy.secondRun(
            first: first, on: lp, context: SolveContext(), sink: sink, gate: &gate, faults: faults)
        return (outcome, await sink.warnings)
    }

    /// Whether `got` is `expected`: the same answer, the same counters, the same warnings of
    /// the engines, the same warning of the table.
    static func agree(
        _ got: (outcome: SimplexOutcome, warning: String?), _ expected: (outcome: SimplexOutcome, warning: String?)
    ) -> Bool {
        UnscaledResolveTests.isTheAnswer(of: expected.outcome, got.outcome)
            && got.outcome.iterations == expected.outcome.iterations
            && got.outcome.phase1Iterations == expected.outcome.phase1Iterations
            && got.outcome.refactorizations == expected.outcome.refactorizations
            && got.outcome.warnings == expected.outcome.warnings && got.warning == expected.warning
    }

    /// STB-02.3, the row's check. With three failing residual checks the second run ends in a
    /// numerical failure. On `mixedRowLP(k: 20, c1: 5e-7)` the first answer misses by 5
    /// tolerances: it is kept, `.optimal`, its objective the optimum to 1e-6, with a warning
    /// that names the violation left. On `mixedRowLP(k: 20)` it misses by 1e7 tolerances and is
    /// 1 above the optimum: the answer is the second run's failure, with a warning that names
    /// what the first answer missed by.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aFailedSecondRunKeepsANearFirstAnswer(_ method: Simplex.Method) async throws {
        let (nearLP, nearOptimum) = mixedRowLP(k: 20, c1: 5e-7)
        let near = try await SecondRunTests.scaledRun(nearLP, method)
        #expect(near.left.primal == 0 && abs(near.left.dual - 5e-7) <= 1e-15, "\(near.left)")
        #expect(Simplex.isNear(near.first, on: nearLP, tolerances: near.strategy.tolerances))
        let nearAlone = try await Self.runAlone(near.strategy, nearLP, from: near.first.basis, faults: Self.failing())
        #expect(nearAlone.status == .numericalFailure(KeptAnswerTests.residualFailure), "\(nearAlone.status)")

        let kept = try await Self.secondRun(near.strategy, first: near.first, on: nearLP, faults: Self.failing()).outcome
        #expect(kept.status == .optimal, "\(kept.status)")
        #expect(abs(kept.objective - nearOptimum) <= 1e-6, "\(kept.objective), optimum \(nearOptimum)")
        #expect(UnscaledResolveTests.isTheAnswer(of: near.first, kept), "\(kept.x)")
        let left = kept.warnings.last ?? ""
        #expect(UnscaledResolveTests.names(near.left, in: left) && left.contains("ill-conditioned"), "\(kept.warnings)")
        #expect(left.contains(KeptAnswerTests.residualFailure), "\(kept.warnings)")

        let (farLP, farOptimum) = mixedRowLP(k: 20)
        let far = try await SecondRunTests.scaledRun(farLP, method)
        #expect(far.left.primal == 0 && abs(far.left.dual - 1) <= 1e-9, "\(far.left)")
        #expect(!Simplex.isNear(far.first, on: farLP, tolerances: far.strategy.tolerances))
        #expect(far.first.objective - farOptimum >= 0.99, "\(far.first.objective), optimum \(farOptimum)")
        let farAlone = try await Self.runAlone(far.strategy, farLP, from: far.first.basis, faults: Self.failing())

        let refused = try await Self.secondRun(far.strategy, first: far.first, on: farLP, faults: Self.failing()).outcome
        #expect(refused.status == .numericalFailure(KeptAnswerTests.residualFailure), "\(refused.status)")
        #expect(UnscaledResolveTests.isTheAnswer(of: farAlone, refused), "\(refused.status)")
        let missed = refused.warnings.last ?? ""
        #expect(UnscaledResolveTests.names(far.left, in: missed), "\(refused.warnings)")
        #expect(missed.contains(KeptAnswerTests.residualFailure), "\(refused.warnings)")
    }

    /// What comes back is the table's choice on what is measured, once: the answer, the
    /// counters of both runs (the first answer is marked, so that a sum can be told from its
    /// terms and from a sum made twice) and the warnings of both engines, the first run's
    /// first. The table's warning comes after them, and the sink is sent it after whatever the
    /// second engine sent; the warnings of the first run are not sent again.
    @Test(arguments: [Simplex.Method.dual, .primal], [5e-7, 1.0])
    func whatComesBackIsTheTableOnWhatIsMeasured(_ method: Simplex.Method, c1: Double) async throws {
        let (lp, _) = mixedRowLP(k: 20, c1: c1)
        let run = try await SecondRunTests.scaledRun(lp, method)
        var first = run.first
        first.iterations += 100
        first.phase1Iterations += 10
        first.refactorizations += 1_000
        first.warnings = ["a warning of the scaled run"] + first.warnings

        let alone = try await Self.runAlone(run.strategy, lp, from: first.basis, faults: Self.failing())
        let expected = Simplex.resolved(
            first: first, firstViolation: run.left, firstIsNear: c1 == 5e-7, second: alone, secondViolation: nil,
            secondIsNear: false, certified: false)
        let warning = try #require(expected.warning)
        #expect(expected.outcome.status == (c1 == 5e-7 ? .optimal : .numericalFailure(KeptAnswerTests.residualFailure)))

        let got = try await Self.secondRun(run.strategy, first: first, on: lp, faults: Self.failing())
        #expect(UnscaledResolveTests.isTheAnswer(of: expected.outcome, got.outcome), "\(got.outcome.status)")
        #expect(got.outcome.iterations == first.iterations + alone.iterations, "\(got.outcome.iterations)")
        #expect(got.outcome.phase1Iterations == first.phase1Iterations + alone.phase1Iterations)
        #expect(got.outcome.refactorizations == first.refactorizations + alone.refactorizations)
        #expect(got.outcome.warnings == first.warnings + alone.warnings + [warning], "\(got.outcome.warnings)")
        #expect(got.heard == alone.warnings + [warning], "\(got.heard)")
    }

    /// A healthy second run is taken as it is and nothing is said of the choice, whatever the
    /// first answer missed by (`b4_healthy_untouched`): the outcome has the warnings of the two
    /// engines and no other, and the sink is sent nothing the second engine did not send.
    @Test(arguments: [Simplex.Method.dual, .primal], [5e-7, 1.0])
    func aHealthySecondRunIsTakenWithoutAWord(_ method: Simplex.Method, c1: Double) async throws {
        let (lp, optimum) = mixedRowLP(k: 20, c1: c1)
        let run = try await SecondRunTests.scaledRun(lp, method)
        let alone = try await Self.runAlone(run.strategy, lp, from: run.first.basis)
        let got = try await Self.secondRun(run.strategy, first: run.first, on: lp)
        #expect(got.outcome.status == .optimal && abs(got.outcome.objective - optimum) <= 1e-9, "\(got.outcome.status)")
        #expect(UnscaledResolveTests.isTheAnswer(of: alone, got.outcome))
        #expect(got.outcome.warnings == run.first.warnings + alone.warnings, "\(got.outcome.warnings)")
        #expect(got.heard == alone.warnings, "\(got.heard)")
    }

    /// An answer on `NearMissTests.slack` whose first column has a reduced cost of the wrong
    /// sign by `wrong` (none: the answer holds), marked so that the two answers of a solve can
    /// be told apart.
    static func answer(wrongBy wrong: Double?, iterations: Int, warning: String) -> SimplexOutcome {
        var outcome = NearMissTests.answer(d: [wrong ?? -1, -1, 0])
        outcome.iterations = iterations
        outcome.phase1Iterations = iterations / 2
        outcome.refactorizations = iterations / 3
        outcome.warnings = [warning]
        return outcome
    }

    static func violation(_ wrong: Double) -> Simplex.UnscaledViolation {
        Simplex.UnscaledViolation(primal: 0, dual: wrong)
    }

    /// The second answer is measured as the first is, each on its own values: an optimal second
    /// answer that holds is taken; one with a violation is taken only where it is near and the
    /// first is not; two answers beyond the limit make the failure of the table. Each case is
    /// the table's row for the flags a reader of the numbers would state (the allowance of the
    /// reduced cost is 1e-7: 5e-7 and 9e-7 are near, 1e-5 and 1 are not).
    @Test func anOptimalSecondAnswerIsMeasuredOnTheProblem() throws {
        let lp = NearMissTests.slack
        func chosen(first: Double, second: Double?) -> (
            got: (outcome: SimplexOutcome, warning: String?), expected: (outcome: SimplexOutcome, warning: String?),
            first: SimplexOutcome, second: SimplexOutcome
        ) {
            let firstAnswer = Self.answer(wrongBy: first, iterations: 7, warning: "a warning of the scaled run")
            let secondAnswer = Self.answer(wrongBy: second, iterations: 12, warning: "a warning of the run without scaling")
            let got = Simplex.resolved(first: firstAnswer, second: secondAnswer, on: lp, tolerances: .default)
            let expected = Simplex.resolved(
                first: firstAnswer, firstViolation: Self.violation(first), firstIsNear: first <= 1e-6,
                second: secondAnswer, secondViolation: second.map(Self.violation),
                secondIsNear: second.map { $0 <= 1e-6 } ?? false, certified: false)
            return (got, expected, firstAnswer, secondAnswer)
        }
        // A second answer that holds, beside a far first answer and beside a near one.
        for first in [1.0, 9e-7] {
            let clean = chosen(first: first, second: nil)
            #expect(UnscaledResolveTests.isTheAnswer(of: clean.second, clean.got.outcome) && clean.got.warning == nil)
            #expect(Self.agree(clean.got, clean.expected), "first \(first)")
        }
        // Near, beside a far first answer: taken, and the warning names both violations.
        let near = chosen(first: 1, second: 5e-7)
        #expect(UnscaledResolveTests.isTheAnswer(of: near.second, near.got.outcome), "\(near.got.outcome.d)")
        let nearWarning = try #require(near.got.warning)
        #expect(nearWarning.contains("5e-07") && nearWarning.contains("1.0"), "\(nearWarning)")
        #expect(Self.agree(near.got, near.expected))
        // Beyond the limit, beside a far first answer: neither is returned.
        let neither = chosen(first: 1, second: 1e-5)
        #expect(UnscaledResolveTests.isAFailure(Simplex.noAnswerHolds, neither.got.outcome), "\(neither.got.outcome.status)")
        #expect(Self.agree(neither.got, neither.expected))
        // Beside a near first answer the first is kept, whatever the second's violation is, and
        // the violation that remains is the first answer's.
        for second in [5e-7, 1e-5] {
            let kept = chosen(first: 9e-7, second: second)
            #expect(UnscaledResolveTests.isTheAnswer(of: kept.first, kept.got.outcome), "second \(second)")
            #expect((kept.got.warning ?? "").contains("9e-07"), "second \(second): \(kept.got.warning ?? "")")
            #expect(Self.agree(kept.got, kept.expected), "second \(second)")
        }
    }

    /// A first answer that violates nothing is no reason for a second run, and `solveReduced`
    /// makes none. Handed in all the same, it is measured as it is: nothing is violated, so it
    /// is near (`a2_clean_near`) and the table never makes a failure of it
    /// (`d3_clean_first_is_never_failed`): it is kept where the second run fails, and a second
    /// run that ends in a clean optimum is taken.
    @Test func aFirstAnswerThatViolatesNothingIsKept() throws {
        let lp = NearMissTests.slack
        let first = Self.answer(wrongBy: nil, iterations: 7, warning: "a warning of the scaled run")
        var failed = Self.answer(wrongBy: nil, iterations: 12, warning: "a warning of the run without scaling")
        failed.status = .numericalFailure("the basis is singular")
        failed.primalFeasible = false
        failed.dualFeasible = false
        let got = Simplex.resolved(first: first, second: failed, on: lp, tolerances: .default)
        #expect(got.outcome.status == .optimal && UnscaledResolveTests.isTheAnswer(of: first, got.outcome))
        let expected = Simplex.resolved(
            first: first, firstViolation: Self.violation(0), firstIsNear: true, second: failed, secondViolation: nil,
            secondIsNear: false, certified: false)
        #expect(Self.agree(got, expected), "\(got.warning ?? "")")
        #expect((got.warning ?? "").contains("the basis is singular"), "\(got.warning ?? "")")

        let healthy = Self.answer(wrongBy: nil, iterations: 12, warning: "a warning of the run without scaling")
        let taken = Simplex.resolved(first: first, second: healthy, on: lp, tolerances: .default)
        #expect(UnscaledResolveTests.isTheAnswer(of: healthy, taken.outcome) && taken.warning == nil)
    }

    /// POTENTIALLY PROBLEMATIC (§13.17, item 12), seen at the bound. STB-03.3 changed the
    /// outcome's bound only: the public analysis of an optimal answer still reports its objective
    /// as its bound (`Simplex.postsolved`), so a caller of `solve` sees what was seen before
    /// (review of STB-03.3, finding 2). Not repaired.
    ///
    /// The answer that is kept is the scaled run's as it is. Before STB-03.3 an optimal outcome
    /// carried its objective as its dual bound: on the model of
    /// `theLimitKeepsAnAnswerFarFromTheOptimum` (5 tolerances out, 500 above the optimum) what
    /// `secondRun` returned after a failed second run said that -10 is a lower bound of an
    /// optimum of -510 (this test under its earlier name,
    /// `theAnswerKeptCarriesItsObjectiveAsItsBound`; the run that turned it red is
    /// `handoff/redgreen-stb03/stb03.3-after-run.txt`). The bound is now the checked one of the
    /// run's multipliers (§4.4): it is below the optimum, and no longer the objective.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theAnswerKeptCarriesACheckedBound(_ method: Simplex.Method) async throws {
        let (lp, optimum) = KeptAnswerTests.rowLP(c1: 5e-7, row: 1e9, column: 1e10)
        let run = try await SecondRunTests.scaledRun(lp, method)
        let kept = try await Self.secondRun(run.strategy, first: run.first, on: lp, faults: Self.failing()).outcome
        #expect(kept.status == .optimal && abs(kept.objective + 10) <= 1e-9, "\(kept.status), \(kept.objective)")
        let bound = try #require(kept.dualBound)
        #expect(bound <= optimum + 1e-7 * (1 + abs(optimum)) && bound < kept.objective, "bound \(bound), optimum \(optimum)")
    }

    // The claims. `certified` is the claim's certificate checked on the problem before scaling:
    // the dual ray, or its negative, by `CompiledLP.farkasCheck`, or a crossed bound where the
    // run gave no ray; the primal ray by `CompiledLP.rayCheck` at the strategy's dual
    // feasibility tolerance. In exact arithmetic each proves what it is taken for
    // (`verification/lean/UnscaledResolve.lean`, section D: `d2_farkas_proves_infeasible`,
    // `d2_negated_farkas_proves_infeasible`, `d1_crossed_column`, `d1_crossed_row`;
    // `RayCheck.lean`: `unbounded_of_ray_rows`), and the table returns a claim with its
    // certificate and never without (`d3_certified_claim_is_returned`,
    // `d3_claim_only_with_certificate`).

    /// A made-up outcome of a problem with two columns and one row. Unless the arguments say
    /// otherwise the columns are at their lower bounds, at 0, and the row's logical is basic.
    static func outcome(
        _ status: SimplexOutcome.Status, x: [Double] = [0, 0], d: [Double] = [0, 0, 0],
        basis: [BasisStatus] = [.atLower, .atLower, .basic], primalRay: [Double]? = nil, dualRay: [Double]? = nil,
        iterations: Int, warning: String
    ) -> SimplexOutcome {
        SimplexOutcome(
            status: status, finalMethod: .dual, objective: 0, dualBound: status == .optimal ? 0 : nil,
            primalFeasible: status == .optimal || status == .unbounded, dualFeasible: status == .optimal, x: x,
            y: [0], d: d, basis: Basis(status: basis, basic: basis.indices.filter { basis[$0] == .basic }.map(Int32.init)),
            primalRay: primalRay, dualRay: dualRay, iterations: iterations, phase1Iterations: iterations / 2,
            refactorizations: iterations / 3, degeneracy: 0, warnings: [warning])
    }

    /// A first answer, "optimal", whose first column has a reduced cost of the wrong sign by
    /// `wrong`: 5e-7 is 5 allowances, near; 1 is 1e7 of them.
    static func first(wrongBy wrong: Double) -> SimplexOutcome {
        outcome(.optimal, d: [-wrong, 0, 0], iterations: 7, warning: "a warning of the scaled run")
    }

    /// A second run that ended in a claim.
    static func claim(_ status: SimplexOutcome.Status, primalRay: [Double]? = nil, dualRay: [Double]? = nil)
        -> SimplexOutcome
    {
        outcome(
            status, primalRay: primalRay, dualRay: dualRay, iterations: 12,
            warning: "a warning of the run without scaling")
    }

    /// The table's row for a claim, with the flags stated by hand.
    static func row(
        _ first: SimplexOutcome, wrongBy wrong: Double, _ second: SimplexOutcome, certified: Bool
    ) -> (outcome: SimplexOutcome, warning: String?) {
        Simplex.resolved(
            first: first, firstViolation: violation(wrong), firstIsNear: wrong <= 1e-6, second: second,
            secondViolation: nil, secondIsNear: false, certified: certified)
    }

    /// min -x - y subject to x - y <= 1, x, y >= 0: unbounded along (1, 1), and (1, 0) leaves
    /// the row (`RayCheckTests.rowsBoundTheRay`).
    static let falling = denseLP(c: [-1, -1], rows: [[1, -1]], rl: [-.infinity], ru: [1])

    /// An "unbounded" of the second run is returned where its ray passes `rayCheck` on the
    /// problem, whatever the first answer is, and is not used where it does not: a near first
    /// answer is then kept, with a warning that names the claim, and beside a far one the solve
    /// ends in the failure of a ray that nothing verifies.
    @Test func theRayOfAnUnboundedClaimIsCheckedOnTheProblem() throws {
        let lp = Self.falling
        #expect(lp.rayCheck([1, 1]) == nil && lp.rayCheck([1, 0]) == 1)
        for wrong in [5e-7, 1.0] {
            let first = Self.first(wrongBy: wrong)
            #expect(Simplex.unscaledViolation(of: first, on: lp, tolerances: .default) == Self.violation(wrong))

            let proved = Self.claim(.unbounded, primalRay: [1, 1])
            let returned = Simplex.resolved(first: first, second: proved, on: lp, tolerances: .default)
            #expect(returned.outcome.status == .unbounded && returned.outcome.primalRay == [1, 1], "\(wrong)")
            #expect(returned.warning == nil && UnscaledResolveTests.isTheAnswer(of: proved, returned.outcome), "\(wrong)")
            #expect(Self.agree(returned, Self.row(first, wrongBy: wrong, proved, certified: true)), "\(wrong)")

            // A ray that leaves the row, one of the wrong length, and none at all.
            for ray in [[1.0, 0.0], [1.0], nil] as [[Double]?] {
                let unproved = Self.claim(.unbounded, primalRay: ray)
                let got = Simplex.resolved(first: first, second: unproved, on: lp, tolerances: .default)
                let label = "first wrong by \(wrong), ray \(String(describing: ray))"
                #expect(got.outcome.status != .unbounded, "\(label)")
                if wrong == 5e-7 {
                    #expect(UnscaledResolveTests.isTheAnswer(of: first, got.outcome), "\(label): \(got.outcome.status)")
                } else {
                    #expect(UnscaledResolveTests.isAFailure(Simplex.unverifiedRay, got.outcome), "\(label): \(got.outcome.status)")
                }
                #expect((got.warning ?? "").contains("unbounded"), "\(label): \(got.warning ?? "")")
                #expect(Self.agree(got, Self.row(first, wrongBy: wrong, unproved, certified: false)), "\(label)")
            }
        }
    }

    /// The ray is checked at the dual feasibility tolerance the strategy was given. (1, 1 - 5e-7)
    /// leaves the row by 5e-7, where the allowance is twice the tolerance: refused at 1e-7,
    /// passed at 1e-6.
    @Test func theRayIsCheckedAtTheTolerancesOfTheStrategy() {
        let lp = Self.falling
        let first = Self.first(wrongBy: 1)
        let thin = Self.claim(.unbounded, primalRay: [1, 1 - 5e-7])
        let strict = Simplex.resolved(first: first, second: thin, on: lp, tolerances: .default)
        #expect(UnscaledResolveTests.isAFailure(Simplex.unverifiedRay, strict.outcome), "\(strict.outcome.status)")
        var loose = Tolerances.default
        loose.dualFeasibility = 1e-6
        let passed = Simplex.resolved(first: first, second: thin, on: lp, tolerances: loose)
        #expect(passed.outcome.status == .unbounded && passed.warning == nil, "\(passed.outcome.status)")
    }

    /// x + y >= 5 with x and y at most `upper`: no point where `upper` is 1, and the row's
    /// multiplier 1 proves it (5 - 2 = 3 above zero); with room where it is 10.
    static func short(upper: Double) -> CompiledLP {
        denseLP(c: [1, 1], rows: [[1, 1]], rl: [5], ru: [.infinity], xu: [upper, upper])
    }

    /// An "infeasible" of the second run is returned where its dual ray, or the negative of it,
    /// is a Farkas certificate on the problem (`farkasCheck`), and the ray that comes back is
    /// the one that certifies; a ray that proves nothing there is not used.
    @Test func theProofOfAnInfeasibleClaimIsCheckedOnTheProblem() throws {
        let short = Self.short(upper: 1)
        #expect(short.farkasCheck([1]).certifies && !short.farkasCheck([-1]).certifies)
        let far = Self.first(wrongBy: 1)
        for ray in [[1.0], [-1.0]] {
            let proved = Self.claim(.infeasible, dualRay: ray)
            let returned = Simplex.resolved(first: far, second: proved, on: short, tolerances: .default)
            #expect(returned.outcome.status == .infeasible && returned.warning == nil, "ray \(ray): \(returned.outcome.status)")
            #expect(returned.outcome.dualRay == [1], "ray \(ray): \(String(describing: returned.outcome.dualRay))")
            #expect(returned.outcome.iterations == 19 && returned.outcome.warnings.count == 2, "ray \(ray)")
        }

        // With room the same multipliers prove nothing, in either sign: (5, 0) is a point.
        let roomy = Self.short(upper: 10)
        #expect(!roomy.farkasCheck([1]).certifies && !roomy.farkasCheck([-1]).certifies)
        for wrong in [5e-7, 1.0] {
            // The vertex (5, 0): the first column basic, the second at its lower bound with a
            // reduced cost of the wrong sign, the row at its lower bound.
            let first = Self.outcome(
                .optimal, x: [5, 0], d: [0, -wrong, 1], basis: [.basic, .atLower, .atLower], iterations: 7,
                warning: "a warning of the scaled run")
            #expect(Simplex.unscaledViolation(of: first, on: roomy, tolerances: .default) == Self.violation(wrong))
            for ray in [[1.0], [-1.0], nil] as [[Double]?] {
                let unproved = Self.claim(.infeasible, dualRay: ray)
                let got = Simplex.resolved(first: first, second: unproved, on: roomy, tolerances: .default)
                let label = "first wrong by \(wrong), ray \(String(describing: ray))"
                if wrong == 5e-7 {
                    #expect(UnscaledResolveTests.isTheAnswer(of: first, got.outcome), "\(label): \(got.outcome.status)")
                } else {
                    #expect(
                        UnscaledResolveTests.isAFailure(Simplex.uncertifiedInfeasibility, got.outcome),
                        "\(label): \(got.outcome.status)")
                }
                #expect((got.warning ?? "").contains("infeasible"), "\(label): \(got.warning ?? "")")
                #expect(Self.agree(got, Self.row(first, wrongBy: wrong, unproved, certified: false)), "\(label)")
            }
        }
    }

    /// x + y <= 5 with the first column's lower bound, 2, above its upper bound, 1.
    static let crossed = denseLP(
        c: [1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [5], xl: [2, 0], xu: [1, 1])

    /// An "infeasible" with no dual ray is the engine's answer to a crossed bound, which no
    /// combination of rows proves: it is certified by the bound that is crossed on the problem
    /// (`CompiledLP.firstCrossedBound`, `d1_crossed_column`), and by nothing where none is.
    @Test func anInfeasibleClaimWithoutARayIsProvedByACrossedBound() throws {
        #expect(Self.crossed.firstCrossedBound() != nil && Self.short(upper: 10).firstCrossedBound() == nil)
        let first = Self.first(wrongBy: 1)
        let claim = Self.claim(.infeasible)
        let returned = Simplex.resolved(first: first, second: claim, on: Self.crossed, tolerances: .default)
        #expect(returned.outcome.status == .infeasible && returned.outcome.dualRay == nil && returned.warning == nil)
        let refused = Simplex.resolved(first: first, second: claim, on: Self.short(upper: 10), tolerances: .default)
        #expect(UnscaledResolveTests.isAFailure(Simplex.uncertifiedInfeasibility, refused.outcome), "\(refused.outcome.status)")

        // The crossing is judged at the primal tolerance handed in, as the engine judges it
        // before it answers: 1e-8 over a bound of 1 is rounding at 1e-7 and a crossing at 1e-9.
        let barely = denseLP(
            c: [1, 1], rows: [[1, 1]], rl: [-.infinity], ru: [5], xl: [1 + 1e-8, 0], xu: [1, 1])
        var strict = Tolerances.default
        strict.primalFeasibility = 1e-9
        #expect(barely.firstCrossedBound() == nil && barely.firstCrossedBound(tolerance: 1e-9) != nil)
        let rounding = Simplex.resolved(first: first, second: claim, on: barely, tolerances: .default)
        #expect(UnscaledResolveTests.isAFailure(Simplex.uncertifiedInfeasibility, rounding.outcome), "\(rounding.outcome.status)")
        let crossing = Simplex.resolved(first: first, second: claim, on: barely, tolerances: strict)
        #expect(crossing.outcome.status == .infeasible && crossing.warning == nil, "\(crossing.outcome.status)")
    }

    /// Through the engine: a claim of the second run that its certificate proves is returned as
    /// it is, with nothing said of the choice. The first answers are made up, since no scaled
    /// run of these models ends "optimal"; what is returned does not depend on them.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aCertifiedClaimOfTheSecondRunIsReturned(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method)
        let first = Self.first(wrongBy: 1)

        let falling = Self.falling
        let unbounded = try await Self.runAlone(strategy, falling, from: first.basis)
        #expect(unbounded.status == .unbounded, "\(unbounded.status)")
        let ray = try await Self.secondRun(strategy, first: first, on: falling)
        #expect(ray.outcome.status == .unbounded, "\(ray.outcome.status)")
        #expect(falling.rayCheck(try #require(ray.outcome.primalRay)) == nil)
        #expect(ray.outcome.warnings == first.warnings + unbounded.warnings, "\(ray.outcome.warnings)")
        #expect(ray.heard == unbounded.warnings, "\(ray.heard)")
        #expect(ray.outcome.iterations == first.iterations + unbounded.iterations)

        let short = Self.short(upper: 1)
        let infeasible = try await Self.runAlone(strategy, short, from: first.basis)
        #expect(infeasible.status == .infeasible, "\(infeasible.status)")
        let proof = try await Self.secondRun(strategy, first: first, on: short)
        #expect(proof.outcome.status == .infeasible, "\(proof.outcome.status)")
        #expect(short.farkasCheck(try #require(proof.outcome.dualRay)).certifies)
        #expect(proof.outcome.warnings == first.warnings + infeasible.warnings, "\(proof.outcome.warnings)")

        // A crossed bound: the engine answers without a ray, and names the bound.
        let bound = try await Self.secondRun(strategy, first: first, on: Self.crossed)
        #expect(bound.outcome.status == .infeasible && bound.outcome.dualRay == nil, "\(bound.outcome.status)")
        #expect(bound.outcome.warnings.last?.contains("lower bound 2.0 above upper bound 1.0") == true, "\(bound.outcome.warnings)")
    }

    /// `supportcase35` in small (§4.2): the second run concludes "unbounded" with a ray that
    /// fails the check twice, and the engine withdraws the claim (`faults.rejectedRays = 2`,
    /// STB-01.4). Beside a near first answer that answer is kept, `.optimal`, and the warning
    /// names the violation left and the withdrawn claim; beside a far one the withdrawal is
    /// what comes back, with a warning that names what the first answer missed by.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method)
        let lp = Self.falling
        var faults = SimplexFaultInjection()
        faults.rejectedRays = 2
        let withdrawn = try await Self.runAlone(strategy, lp, from: Self.first(wrongBy: 1).basis, faults: faults)
        #expect(withdrawn.status == .numericalFailure(Simplex.unverifiedRay), "\(withdrawn.status)")

        let near = Self.first(wrongBy: 5e-7)
        let kept = try await Self.secondRun(strategy, first: near, on: lp, faults: faults).outcome
        #expect(kept.status == .optimal && UnscaledResolveTests.isTheAnswer(of: near, kept), "\(kept.status)")
        let left = kept.warnings.last ?? ""
        #expect(left.contains("5e-07") && left.contains(Simplex.unverifiedRay), "\(kept.warnings)")

        let far = Self.first(wrongBy: 1)
        let refused = try await Self.secondRun(strategy, first: far, on: lp, faults: faults).outcome
        #expect(refused.status == .numericalFailure(Simplex.unverifiedRay), "\(refused.status)")
        #expect(UnscaledResolveTests.isTheAnswer(of: withdrawn, refused))
        let missed = refused.warnings.last ?? ""
        #expect(missed.contains("1.0") && missed.contains(Simplex.unverifiedRay), "\(refused.warnings)")
    }

    /// A problem that carries scale factors of its own is not a problem before scaling (§4.1):
    /// an outcome's values are in the space before those factors, which is not the space of its
    /// numbers, so what an answer "violates" there is no violation and no ray is one of it.
    /// Nothing is measured on such a problem: the second run's outcome comes back as it ended,
    /// with the counters and the warnings of both runs and no word of the table, as before
    /// STB-02.3. The control is the same pair of answers on the problem without factors.
    ///
    /// A solve reaches this only with a problem that arrives scaled and the presolve off, the
    /// finding of `ScaledInputTests`, which is older than this group and the owner's to decide:
    /// `findingAScaledInputWithoutPresolveReportsAnotherObjective` holds what the solve
    /// answers there, and it is what it was.
    @Test func aProblemThatCarriesFactorsIsNotMeasured() throws {
        let plain = NearMissTests.slack
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        #expect(plain.scaling == nil && arrived.scaling != nil)
        let first = Self.answer(wrongBy: 9e-7, iterations: 7, warning: "a warning of the scaled run")
        let far = Self.answer(wrongBy: 1, iterations: 7, warning: "a warning of the scaled run")
        var failed = Self.answer(wrongBy: nil, iterations: 12, warning: "a warning of the run without scaling")
        failed.status = .numericalFailure("the basis is singular")
        let violated = Self.answer(wrongBy: 1e-5, iterations: 12, warning: "a warning of the run without scaling")
        let claim = Self.claim(.unbounded)

        // On the problem without factors the table chooses: the near first answer, a failure of
        // its own, a failure of a claim without a ray.
        let kept = Simplex.resolved(first: first, second: failed, on: plain, tolerances: .default)
        #expect(UnscaledResolveTests.isTheAnswer(of: first, kept.outcome) && kept.warning != nil)
        let neither = Simplex.resolved(first: far, second: violated, on: plain, tolerances: .default)
        #expect(UnscaledResolveTests.isAFailure(Simplex.noAnswerHolds, neither.outcome), "\(neither.outcome.status)")
        let unproved = Simplex.resolved(first: far, second: claim, on: plain, tolerances: .default)
        #expect(UnscaledResolveTests.isAFailure(Simplex.unverifiedRay, unproved.outcome), "\(unproved.outcome.status)")

        // On the one that carries factors it does not.
        for (first, second) in [(first, failed), (far, violated), (far, claim)] {
            let got = Simplex.resolved(first: first, second: second, on: arrived, tolerances: .default)
            #expect(UnscaledResolveTests.isTheAnswer(of: second, got.outcome), "\(second.status): \(got.outcome.status)")
            #expect(got.warning == nil, "\(second.status): \(got.warning ?? "")")
            #expect(got.outcome.iterations == first.iterations + second.iterations, "\(second.status)")
            #expect(got.outcome.phase1Iterations == first.phase1Iterations + second.phase1Iterations, "\(second.status)")
            #expect(got.outcome.refactorizations == first.refactorizations + second.refactorizations, "\(second.status)")
            #expect(got.outcome.warnings == first.warnings + second.warnings, "\(second.status)")
        }
    }

    /// Both answers are measured at the tolerances handed in, and the limit is ten times those,
    /// not ten times the default. A reduced cost of the wrong sign by 5e-8 holds at the default
    /// tolerances and is 50 tolerances out at 1e-9; one by 5e-9 is 5 of those out.
    @Test func theAnswersAreMeasuredAtTheTolerancesHandedIn() {
        let lp = NearMissTests.slack
        var strict = Tolerances.default
        strict.primalFeasibility = 1e-9
        strict.dualFeasibility = 1e-9
        var failed = Self.answer(wrongBy: nil, iterations: 12, warning: "a warning of the run without scaling")
        failed.status = .numericalFailure("the basis is singular")

        // The first answer, beside a second run that failed.
        let first = Self.answer(wrongBy: 5e-8, iterations: 7, warning: "a warning of the scaled run")
        let kept = Simplex.resolved(first: first, second: failed, on: lp, tolerances: .default)
        #expect(UnscaledResolveTests.isTheAnswer(of: first, kept.outcome), "\(kept.outcome.status)")
        let refused = Simplex.resolved(first: first, second: failed, on: lp, tolerances: strict)
        #expect(UnscaledResolveTests.isTheAnswer(of: failed, refused.outcome), "\(refused.outcome.status)")
        #expect((refused.warning ?? "").contains("5e-08"), "\(refused.warning ?? "")")

        // The second answer, beside a first one that is far at either.
        let far = Self.answer(wrongBy: 1, iterations: 7, warning: "a warning of the scaled run")
        let second = Self.answer(wrongBy: 5e-8, iterations: 12, warning: "a warning of the run without scaling")
        let clean = Simplex.resolved(first: far, second: second, on: lp, tolerances: .default)
        #expect(UnscaledResolveTests.isTheAnswer(of: second, clean.outcome) && clean.warning == nil)
        let neither = Simplex.resolved(first: far, second: second, on: lp, tolerances: strict)
        #expect(UnscaledResolveTests.isAFailure(Simplex.noAnswerHolds, neither.outcome), "\(neither.outcome.status)")
        let near = Self.answer(wrongBy: 5e-9, iterations: 12, warning: "a warning of the run without scaling")
        let taken = Simplex.resolved(first: far, second: near, on: lp, tolerances: strict)
        #expect(UnscaledResolveTests.isTheAnswer(of: near, taken.outcome) && taken.warning != nil, "\(taken.outcome.status)")
    }

    /// And the tolerances `secondRun` hands in are its strategy's. The first answer of
    /// `mixedRowLP(k: 20, c1: 5e-7)`, which a strategy with the default tolerances keeps (the
    /// row's check: 5 tolerances out), is 50 tolerances out for one with feasibility tolerances
    /// of 1e-8, and that one does not keep it.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theLimitIsInTheTolerancesOfTheStrategy(_ method: Simplex.Method) async throws {
        var strict = Tolerances.default
        strict.primalFeasibility = 1e-8
        strict.dualFeasibility = 1e-8
        let strategy = Simplex(method, tolerances: strict)
        let (lp, _) = mixedRowLP(k: 20, c1: 5e-7)
        var scaled = strategy.engine(
            on: Scaler.scale(lp, mode: strategy.scaling), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        let first = try await scaled.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(first.status == .optimal && abs(first.objective + 10) <= 1e-9, "\(first.status), \(first.objective)")
        let left = try #require(Simplex.unscaledViolation(of: first, on: lp, tolerances: strict))
        #expect(abs(left.dual - 5e-7) <= 1e-15 && !Simplex.isNear(first, on: lp, tolerances: strict), "\(left)")

        let refused = try await Self.secondRun(strategy, first: first, on: lp, faults: Self.failing()).outcome
        #expect(refused.status == .numericalFailure(KeptAnswerTests.residualFailure), "\(refused.status)")
        #expect((refused.warnings.last ?? "").contains("\(left.dual)"), "\(refused.warnings)")
    }
}

// STB-02.4: the choice of §4.2 on the public path. `ChosenAnswerTests` reads what `secondRun`
// returns; these read what a caller of the solver is handed: the record a solve builds from
// that answer (`Simplex.postsolved`, which `solveReduced` ends in) and, with the presolve off,
// the whole `Simplex.solve`. The bookkeeping is the one §4.2 states: whichever answer is
// returned carries the iteration and refactorization counts of both runs, once, and the
// warnings as the record lists them: the solve's own first (the one that says it solved again
// without scaling is among them), then the first run's, then the second's, then the table's.
// That is not the order they were made in, which is the order the listener hears them in; the
// two agree wherever the scaled run says nothing, as it does on every model here (review of
// STB-02, finding 4, left to the owner).
// A second run that ends clean is taken as it is.

// Open findings of the review of group STB-02 (Opus 5.5 · high; none changed, the owner's word of
// 2026-12-06 "do not change it yet"): 4, 5 and 6 each have a test under `withKnownIssue` in the
// suite below (`theRecordListsTheWarningsInTheOrderTheyWereMade`,
// `theSecondRunSharesTheIterationCapOfTheSolve`, `aFeasiblePointIsNotDroppedAtAnIterationLimit`);
// when one is repaired its test fails as a known issue that no longer happens, and is made plain.
// Finding 7 (`KeptAnswerTests.solved` measures the four models of §13.17 by itself and calls the
// pure table, so they never go through `secondRun`; `ChosenAnswerTests` kills every mutant of
// that measuring, so nothing escapes today) and finding 8 (§4.2 says a problem with factors of
// its own reaches the table "only when it arrives scaled and the presolve is off", and the
// presolve's own infeasibility hands `solveReduced` the original too; no input was built that
// reaches the table that way) are gaps of a test and of a sentence, with no wrong answer to
// pin, so they have no test under `withKnownIssue`.

@Suite struct ChoiceBookkeepingTests {
    /// The record `solveReduced` builds from `chosen` on a problem the presolve leaves as it is.
    static func record(_ chosen: SimplexOutcome, on lp: CompiledLP, warnings: [String]) -> SimplexAnalysis {
        Simplex.postsolved(chosen, presolve: .identity(lp), original: lp, seconds: 0, warnings: warnings)
    }

    /// STB-02.4, the row's check. A whole solve, both methods, on a model whose scaled answer
    /// does not hold: the second run is reached and ends clean. The counters of the record are
    /// the sums of the two runs made by hand (each run refactorizes, a different number of times,
    /// so that a sum can be told from either term and from a run counted twice), the warnings are the solve's own, the first
    /// run's and the second's in that order, and nothing is said of the choice.
    ///
    /// Then the same record where the second run does not end clean, which only `secondRun`
    /// can be made to do by a hook (a solve reaches the table's rows by an iteration limit,
    /// `aSolveStoppedInItsSecondRunIsHeardOnce`): kept, for a first answer that is near, and
    /// refused, for one that is not. Each carries both runs' counters and warnings,
    /// and the table's warning last; and, from a second run that is clean once more, the record
    /// has the second engine's own warning after the first's and nothing of the table.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func countersAndWarningsSurviveTheChoice(_ method: Simplex.Method) async throws {
        // 1. The whole solve, the second run clean.
        let (lp, optimum) = mixedRowLP(k: 20)
        let run = try await SecondRunTests.scaledRun(lp, method)
        let alone = try await ChosenAnswerTests.runAlone(run.strategy, lp, from: run.first.basis)
        // The refactorizations are what tell a sum from either term here (1 and 2 for both
        // methods); the dual method's scaled run makes no pivot, so its iterations are told
        // apart by the marked answers below.
        #expect(
            run.first.refactorizations > 0 && alone.refactorizations > run.first.refactorizations && alone.iterations > 0,
            "\(run.first.refactorizations), \(alone.refactorizations), \(alone.iterations)")
        #expect(alone.status == .optimal && abs(alone.objective - optimum) <= 1e-9, "\(alone.status)")

        let solved = try await Simplex(method, presolve: false).solve(lp)
        #expect(solved.status == .optimal, "\(solved.status)")
        #expect(solved.iterations == run.first.iterations + alone.iterations, "\(solved.iterations)")
        #expect(solved.phase1Iterations == run.first.phase1Iterations + alone.phase1Iterations)
        #expect(solved.refactorizations == run.first.refactorizations + alone.refactorizations)
        let told = Simplex.unscaledWarning(run.left)
        #expect(solved.warnings == [told] + run.first.warnings + alone.warnings, "\(solved.warnings)")
        // The second run's answer, as it ended, and not one of the table's.
        #expect(solved.primal == alone.x, "\(String(describing: solved.primal)), \(alone.x)")
        #expect(solved.objectiveValue == alone.objective, "\(String(describing: solved.objectiveValue))")

        // 2. A first answer that is near and a second run that fails: kept.
        let (nearLP, _) = mixedRowLP(k: 20, c1: 5e-7)
        let near = try await SecondRunTests.scaledRun(nearLP, method)
        var first = near.first
        first.iterations += 100
        first.phase1Iterations += 10
        first.refactorizations += 1_000
        first.warnings = ["a warning of the scaled run"] + first.warnings
        let failed = try await ChosenAnswerTests.runAlone(
            near.strategy, nearLP, from: first.basis, faults: ChosenAnswerTests.failing())
        let kept = try await ChosenAnswerTests.secondRun(
            near.strategy, first: first, on: nearLP, faults: ChosenAnswerTests.failing()).outcome
        let keptWarning = try #require(kept.warnings.last)
        let keptRecord = Self.record(kept, on: nearLP, warnings: ["a warning of the solve", told])
        #expect(keptRecord.status == .optimal, "\(keptRecord.status)")
        #expect(keptRecord.iterations == first.iterations + failed.iterations, "\(keptRecord.iterations)")
        #expect(keptRecord.phase1Iterations == first.phase1Iterations + failed.phase1Iterations)
        #expect(keptRecord.refactorizations == first.refactorizations + failed.refactorizations)
        #expect(
            keptRecord.warnings == ["a warning of the solve", told] + first.warnings + failed.warnings + [keptWarning],
            "\(keptRecord.warnings)")
        #expect(keptRecord.primal == near.first.x, "the first answer is the one returned")

        // 3. A first answer that is not near and a second run that fails: refused, with what
        // the first answer missed by.
        let (farLP, _) = mixedRowLP(k: 20)
        let far = try await SecondRunTests.scaledRun(farLP, method)
        var firstFar = far.first
        firstFar.iterations += 100
        firstFar.phase1Iterations += 10
        firstFar.refactorizations += 1_000
        firstFar.warnings = ["a warning of the scaled run"] + firstFar.warnings
        let failedFar = try await ChosenAnswerTests.runAlone(
            far.strategy, farLP, from: firstFar.basis, faults: ChosenAnswerTests.failing())
        let refused = try await ChosenAnswerTests.secondRun(
            far.strategy, first: firstFar, on: farLP, faults: ChosenAnswerTests.failing()).outcome
        let refusedWarning = try #require(refused.warnings.last)
        let refusedRecord = Self.record(refused, on: farLP, warnings: ["a warning of the solve"])
        #expect(refusedRecord.status == .numericalFailure(KeptAnswerTests.residualFailure), "\(refusedRecord.status)")
        #expect(refusedRecord.iterations == firstFar.iterations + failedFar.iterations, "\(refusedRecord.iterations)")
        #expect(refusedRecord.phase1Iterations == firstFar.phase1Iterations + failedFar.phase1Iterations)
        #expect(refusedRecord.refactorizations == firstFar.refactorizations + failedFar.refactorizations)
        #expect(
            refusedRecord.warnings
                == ["a warning of the solve"] + firstFar.warnings + failedFar.warnings + [refusedWarning],
            "\(refusedRecord.warnings)")
        #expect(UnscaledResolveTests.names(far.left, in: refusedWarning), "\(refusedWarning)")

        // 4. The same first answer and a second run that ends clean: taken as it ended, the
        // warnings of the two engines in their order and no word of the table. A basis that does
        // not fit makes the second engine warn, so that the order can be seen: it says so and
        // starts from the all-logical basis.
        firstFar.basis = Basis(status: [], basic: [])
        let cleanAlone = try await ChosenAnswerTests.runAlone(far.strategy, farLP, from: firstFar.basis)
        #expect(cleanAlone.warnings.count == 1 && cleanAlone.warnings[0].contains("does not fit"), "\(cleanAlone.warnings)")
        let clean = try await ChosenAnswerTests.secondRun(far.strategy, first: firstFar, on: farLP).outcome
        #expect(clean.status == .optimal && UnscaledResolveTests.isTheAnswer(of: cleanAlone, clean), "\(clean.status)")
        let cleanRecord = Self.record(clean, on: farLP, warnings: ["a warning of the solve", told])
        #expect(cleanRecord.status == .optimal, "\(cleanRecord.status)")
        #expect(cleanRecord.iterations == firstFar.iterations + cleanAlone.iterations, "\(cleanRecord.iterations)")
        #expect(cleanRecord.phase1Iterations == firstFar.phase1Iterations + cleanAlone.phase1Iterations)
        #expect(cleanRecord.refactorizations == firstFar.refactorizations + cleanAlone.refactorizations)
        #expect(
            cleanRecord.warnings == ["a warning of the solve", told] + firstFar.warnings + cleanAlone.warnings,
            "\(cleanRecord.warnings)")
    }

    /// A model whose scaled answer holds on the problem as given has no second run: the record
    /// is that run's, with its counters and its warnings, and nothing says "without scaling".
    /// `mixedRowLP(k: 2)` has a row whose coefficients are two decades apart, which the scaled
    /// tolerances read right.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSolveWithoutASecondRunKeepsTheCountersOfItsOnlyRun(_ method: Simplex.Method) async throws {
        let (lp, optimum) = mixedRowLP(k: 2)
        let strategy = Simplex(method, presolve: false)
        var scaled = strategy.engine(
            on: Scaler.scale(lp, mode: strategy.scaling), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        let only = try await scaled.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(only.status == .optimal, "\(only.status)")
        #expect(Simplex.unscaledViolation(of: only, on: lp, tolerances: strategy.tolerances) == nil)
        #expect(only.iterations > 0)

        let solved = try await strategy.solve(lp)
        #expect(solved.status == .optimal && abs((solved.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(solved.status)")
        #expect(solved.iterations == only.iterations, "\(solved.iterations)")
        #expect(solved.phase1Iterations == only.phase1Iterations)
        #expect(solved.refactorizations == only.refactorizations)
        #expect(solved.warnings == only.warnings, "\(solved.warnings)")
        #expect(!solved.warnings.contains(where: { $0.contains("without scaling") }), "\(solved.warnings)")
    }

    /// What a listener hears of a solve, in order.
    final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var texts: [String] = []
        func add(_ text: String) { lock.lock(); texts.append(text); lock.unlock() }
        var warnings: [String] { lock.lock(); defer { lock.unlock() }; return texts }
        var context: SolveContext {
            var context = SolveContext()
            context.progress = { [self] event in if case .warning(let text) = event { add(text) } }
            return context
        }
    }

    /// Review of STB-02, finding 1. A solve reaches the table's rows without a hook: with an
    /// iteration limit of 1 the scaled run ends optimal and the run without scaling stops at
    /// the limit. The record and the listener have the same warnings, each once: the one that
    /// says the solve went on without scaling and the table's, which comes last. A near first
    /// answer is kept (`.optimal`, the objective of the first answer); one that is not near is
    /// not returned as optimal.
    @Test(arguments: [true, false])
    func aSolveStoppedInItsSecondRunIsHeardOnce(presolve: Bool) async throws {
        // The dual method only: the primal method's scaled run takes the one iteration the
        // limit allows, and ends at the limit itself, with no second run.
        let method = Simplex.Method.dual
        for (c1, kept) in [(5e-7, true), (1.0, false)] {
            let (lp, _) = mixedRowLP(k: 20, c1: c1)
            let heard = Heard()
            let analysis = try await Simplex(method, maxIterations: 1, presolve: presolve)
                .solve(lp, context: heard.context)
            let label = "c1 = \(c1): \(analysis.status), \(analysis.warnings)"
            if kept {
                #expect(analysis.status == .optimal && abs((analysis.objectiveValue ?? .nan) + 10) <= 1e-9, "\(label)")
            } else {
                #expect(analysis.status != .optimal, "\(label)")
            }
            #expect(analysis.warnings.count == 2, "\(label)")
            #expect(analysis.warnings.first?.contains("without scaling") == true, "\(label)")
            #expect(analysis.warnings.last?.contains("iteration limit") == true, "\(label)")
            #expect(heard.warnings == analysis.warnings, "heard \(heard.warnings); \(label)")
        }
    }

    /// Review of STB-02, finding 3. With the presolve on, something it removes and a second
    /// run in the same solve: `mixedRowLP(k: 20, c1: 5e-7)` and a column in no row, which
    /// presolve fixes. The kept answer comes back with a point of the problem as given, the
    /// optimum of the model, and the warnings of the solve once.
    @Test func aSecondRunAfterAPresolveThatRemovedAColumn() async throws {
        let method = Simplex.Method.dual
        let a = 1e-20
        let lp = denseLP(c: [-1, -5e-7, 1], rows: [[a, 1, 0]], rl: [-.infinity], ru: [1], xu: [10, 10, 10])
        let pre = Presolve.run(lp, tolerances: .default, mode: .full, stop: { false })
        #expect(pre?.reduced.n == 2 && pre?.reduced.m == 1, "\(String(describing: pre?.reduced.n))")

        let heard = Heard()
        let kept = try await Simplex(method, maxIterations: 1).solve(lp, context: heard.context)
        #expect(kept.status == .optimal && abs((kept.objectiveValue ?? .nan) + 10) <= 1e-9, "\(kept.status), \(kept.warnings)")
        #expect(kept.primal?.count == 3 && kept.primal?[2] == 0, "\(String(describing: kept.primal))")
        #expect(kept.warnings.count == 2 && heard.warnings == kept.warnings, "\(kept.warnings); heard \(heard.warnings)")

        let whole = try await Simplex(method).solve(lp)
        let (reducedLP, optimum) = mixedRowLP(k: 20, c1: 5e-7)
        #expect(reducedLP.n == 2)
        #expect(whole.status == .optimal && abs((whole.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(whole.status)")
        #expect(whole.primal?.count == 3, "\(String(describing: whole.primal))")
    }

    /// Review of STB-02, finding 2: a model with work in phase 1 (`x0 >= 1` is violated
    /// at the all-logical start), so that the phase-1 count of the first run is not 0. The
    /// record's count is the sum of the runs' counts, once.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func thePhaseOneCountIsTheSumOfBothRuns(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, -1], rows: [[1e-20, 1], [1, 0]], rl: [-.infinity, 1], ru: [1, .infinity], xu: [10, 10])
        let run = try await SecondRunTests.scaledRun(lp, method)
        let alone = try await ChosenAnswerTests.runAlone(run.strategy, lp, from: run.first.basis)
        // The primal method's scaled run has a pivot of phase 1 and the run without scaling none, so
        // that the sum is told from the second run's count; the dual method has none in either.
        #expect(method == .dual || run.first.phase1Iterations > 0, "\(run.first.phase1Iterations)")
        let solved = try await Simplex(method, presolve: false).solve(lp)
        #expect(solved.phase1Iterations == run.first.phase1Iterations + alone.phase1Iterations, "\(solved.phase1Iterations)")
        #expect(solved.iterations == run.first.iterations + alone.iterations, "\(solved.iterations)")
    }

    /// Review of STB-02, finding 4 (open, for the owner; nothing is changed). `solveReduced`
    /// hands `postsolved` the solve's warnings and then the engines', so the record lists the
    /// warning that says the solve went on without scaling BEFORE the warnings of the scaled
    /// run, which were made before it and which the listener hears before it. No real scaled
    /// run warns on any model tried (12 variants of `mixedRowLP`, `manyRowLP(200)`), so the
    /// order of the record is built here the way `solveReduced` builds it. The order they were
    /// made in is the first run's, the solve's warning, the second run's, the table's.
    @Test func theRecordListsTheWarningsInTheOrderTheyWereMade() {
        let (lp, _) = mixedRowLP(k: 20)
        var outcome = UnscaledResolveTests.outcome(
            .optimal, mark: 1, method: .dual, iterations: 1, phase1: 0, refactorizations: 1,
            warnings: ["a warning of the scaled run", "a warning of the second run", "the table's warning"])
        outcome.x = [10, 0]
        let told = "the solve went on without scaling"
        // What `solveReduced` does, and what the listener heard.
        let record = Self.record(outcome, on: lp, warnings: [told])
        let made = ["a warning of the scaled run", told, "a warning of the second run", "the table's warning"]
        withKnownIssue("the record lists the solve's own warnings before the first run's, not in the order made") {
            #expect(record.warnings == made, "\(record.warnings)")
        }
    }

    /// Review of STB-02, finding 6 (open, for the owner, and a cost to the rule that a defense
    /// does not refuse a healthy case; nothing is changed). With an iteration limit of 10 the
    /// scaled run of `manyRowLP(rows: 200)` ends optimal at x = (10, 0, ...), which breaks no
    /// bound on the problem as given and is far from its reduced costs only; the run without
    /// scaling stops at the limit. §4.2 returns "what the second run ended as", and a feasible
    /// point is dropped: the answer is no solution at all. The same before the group.
    @Test func aFeasiblePointIsNotDroppedAtAnIterationLimit() async throws {
        let lp = SecondRunTests.manyRowLP(rows: 200)
        let solved = try await Simplex(.dual, maxIterations: 10, presolve: false).solve(lp)
        let run = try await SecondRunTests.scaledRun(lp, .dual)
        #expect(run.left.primal == 0, "the scaled answer breaks no bound: \(run.left)")
        withKnownIssue("a feasible point of the scaled run is dropped when the second run stops at its limit") {
            #expect(solved.primal != nil && solved.status == .feasible(stoppedBy: .iterationLimit), "\(solved.status)")
        }
    }

    /// Review of STB-02, finding 5, older than the group: the second run is handed
    /// `iterationLimit: nil`, so it has the whole cap of the strategy again and a solve with
    /// `maxIterations: 150` makes 151 iterations or more. The cap is the cap of a solve
    /// (`Simplex.iterationCap`). Known issue, for the owner.
    @Test func theSecondRunSharesTheIterationCapOfTheSolve() async throws {
        let lp = SecondRunTests.manyRowLP(rows: 200)
        let solved = try await Simplex(.primal, maxIterations: 150, presolve: false).solve(lp)
        withKnownIssue("the second run has the whole iteration cap again") {
            #expect(solved.iterations <= 150, "\(solved.iterations)")
        }
    }
}
