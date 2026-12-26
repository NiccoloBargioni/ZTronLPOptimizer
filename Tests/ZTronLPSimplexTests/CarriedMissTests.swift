// The repair of the high findings of the review of group DEF-01 (specification v0.2 §13.1,
// defense D1): what the reduced answer missed is not the postsolve's, a second solve that ends
// without an answer takes none away, and a withdrawn "unbounded" of the presolved problem is not
// the answer for the problem as given. The mathematics is in `verification/lean/CarriedMiss.lean`.
// Target: ZTronLPSimplexTests.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

/// The place-by-place measure (`Presolve.carriedMisses`, `optimalityViolation(…, carried:)`).
@Suite struct CarriedMissTests {
    typealias G = ReviewDEF01Group

    /// An answer of the reduced problem of `lp`, minimization form.
    struct Answer {
        let lp: CompiledLP
        var pre: Presolve
        let x: [Double]
        let y: [Double]
        let basis: Basis

        var duals: [Double] { pre.expandDual(y) }

        /// What the expanded answer misses on the problem as given.
        func violation(beside carried: CarriedMisses? = nil) -> OptimalityViolation? {
            let duals = self.duals
            return lp.optimalityViolation(
                x: pre.expandPrimal(x), y: duals, d: lp.reducedCosts(forDuals: duals),
                status: pre.expandBasis(basis, duals: y, primal: x).status, tolerances: .default,
                quotients: pre.postsolveQuotients, carried: carried)
        }

        var carried: CarriedMisses? {
            pre.carriedMisses(x: x, y: y, status: basis.status, tolerances: .default)
        }
    }

    /// The optimal answers of the reduced problems of planted instances, under the default rules or
    /// those of the MILP presolve (doubleton equations) less `without`, and the same answers with
    /// every dual moved by up to `moved` of it: what an engine's solve for the multipliers leaves, a
    /// thousand times as large. The point and the basis are the optimum's.
    static func answers(
        _ count: Int, milp: Bool = false, without: Presolve.Options.Rules = [], moved: Double
    ) async throws -> [(clean: Answer, moved: Answer)] {
        let rules = (milp ? .milp : Presolve.Options().rules).subtracting(without)
        var found: [(Answer, Answer)] = []
        for member in PresolveRoundTripTests.plantedFamily(count: count).members {
            let lp = member.planted.lp.relaxed()
            let pre = Presolve.run(
                lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: rules))
            guard case .reduced = pre.outcome, pre.unboundedColumn == nil, let inner = try await G.reducedAnswer(pre) else { continue }
            var rng = ProbeSplitMix(member.seed &+ 91_000)
            let y = inner.y.map { $0 + moved * Double(rng.int(-4, 4)) / 4 * max(1, abs($0)) }
            found.append((
                Answer(lp: lp, pre: pre, x: inner.x, y: inner.y, basis: inner.basis),
                Answer(lp: lp, pre: pre, x: inner.x, y: y, basis: inner.basis)))
        }
        return found
    }

    /// The defect, in small: the reduced answer's duals are off, its reduced costs with them, by
    /// up to a hundred thousand tolerances, and the postsolve expands them as it should. The
    /// expanded answer misses, and nothing of that is the postsolve's. Without rule P4: a dominated
    /// column reads the signs of the moved duals, and what it makes of them is the postsolve's
    /// (`SecondSolveKeepsHealthyAnswersTests.answer171`).
    @Test(arguments: [false, true]) func whatTheReducedAnswerMissedIsNotThePostsolves(milp: Bool) async throws {
        var answers = 0, missing = 0, cleanMisses = 0
        var held: [String] = []
        var steps: [String: Int] = [:]
        for (index, pair) in try await Self.answers(60, milp: milp, without: .dominatedColumns, moved: 1e-2).enumerated() {
            answers += 1
            if pair.clean.violation() != nil { cleanMisses += 1 }
            let carried = try #require(pair.moved.carried)
            #expect(carried.excess.count == pair.moved.lp.n + pair.moved.lp.m)
            guard pair.moved.violation() != nil else { continue }
            missing += 1
            for step in pair.moved.pre.steps { steps[G.kind(step), default: 0] += 1 }
            if let left = pair.moved.violation(beside: carried) { held.append("\(index): \(left)") }
        }
        print("DEF-01 carried, milp \(milp): of \(answers) moved answers \(missing) miss, \(held.count) of them held against the postsolve; steps \(steps.sorted { $0.key < $1.key })")
        #expect(cleanMisses == 0 && missing >= 40 && held.isEmpty, "\(cleanMisses), \(missing), \(held)")
    }

    /// What must still be seen: a step's dual turned in the postsolve of an answer that carries
    /// misses of its own. Every fault that the measure sees on the clean answer is seen beside the
    /// carried part, at the same steps; without a fault nothing is.
    @Test(arguments: [false, true]) func aFaultBesideACarriedMissIsStillSeen(milp: Bool) async throws {
        var faults = 0, seen = 0, gone = 0
        var unseen: [String] = []
        for (index, pair) in try await Self.answers(60, milp: milp, moved: 1e-4).enumerated() {
            let carried = try #require(pair.moved.carried)
            let clean = try #require(pair.clean.carried)
            for k in 0..<pair.moved.pre.stepCount {
                var turned = pair.clean
                turned.pre.postsolveFault = .flipDual(step: k)
                guard turned.violation() != nil else { continue }
                #expect(turned.violation(beside: clean) != nil, "instance \(index), step \(k): the clean answer carries nothing")
                faults += 1
                var both = pair.moved
                both.pre.postsolveFault = .flipDual(step: k)
                // A singleton row that claims nothing beside the moved duals has no dual to turn.
                guard both.duals != pair.moved.duals else { gone += 1; continue }
                if both.violation(beside: carried) != nil { seen += 1 } else { unseen.append("instance \(index), step \(k), \(G.kind(both.pre.steps[k]))") }
            }
        }
        print("DEF-01 carried, milp \(milp): \(faults) turned duals seen on the clean answers, \(seen) of them beside a carried miss, \(gone) with nothing to turn there")
        #expect(faults >= 200 && gone <= 10 && unseen.isEmpty, "\(faults), \(gone): \(unseen)")
    }

    /// Place by place and with its sign, in numbers written down here. Min x0 + 2·x1 + s with
    /// x0 + x1 − s = 1 (s a slack in [0, 5]) and x1 <= 3: presolve takes the slack out. The reduced
    /// answer has x0 = 2 in the middle of its range and the dual 0.25 on the row, so x0 has the
    /// reduced cost 0.75 off its bound, and the slack −0.25·(−1) = 0.25 at s = 1.
    @Test func aPlaceIsExcusedForItsOwnMissAloneAndWithItsSign() throws {
        let lp = denseLP(
            c: [1, 2, 0], rows: [[1, 1, -1]], rl: [1], ru: [1], xl: [0, 0, 0], xu: [10, 3, 5])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: .slackColumns))
        #expect(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 1)
        let status: [BasisStatus] = [.basic, .atLower, .atLower]
        let carried = try #require(pre.carriedMisses(x: [2, 0], y: [0.25], status: status, tolerances: .default))
        #expect(carried.reducedCost == [0.75, 0, 0.25, 0.25] && carried.excess == [0, 0, 0, 0], "\(carried)")
        func left(_ y: Double, x: [Double] = [2, 0, 1], beside carried: CarriedMisses?) -> OptimalityViolation? {
            lp.optimalityViolation(
                x: x, y: [y], d: lp.reducedCosts(forDuals: [y]), status: [.basic, .atLower, .atLower, .fixed],
                tolerances: .default, quotients: pre.postsolveQuotients, carried: carried)
        }
        // As the postsolve gives it: it misses, and by nothing of the postsolve's.
        #expect(left(0.25, beside: nil)?.complementarity == 0.75)
        #expect(left(0.25, beside: carried) == nil)
        // A thousandth more on the dual: small beside the 0.75 that is carried, and seen.
        #expect(abs((left(0.251, beside: carried)?.complementarity ?? 0) - 0.749) < 1e-12)
        // The turned dual: 0.25 again, of the other sign.
        #expect(left(-0.25, beside: carried) != nil)
        // The point moved off the row by 1e-3: no part of the carried reduced costs.
        #expect((left(0.25, x: [2.001, 0, 1], beside: carried)?.primal ?? 0) > 9e-4)
        // An answer that holds carries nothing.
        let held = try #require(pre.carriedMisses(x: [1, 0], y: [1], status: status, tolerances: .default))
        #expect(held.reducedCost.allSatisfy { $0 == 0 } && held.excess.allSatisfy { $0 == 0 }, "\(held)")
        // Arrays that do not fit, or are not finite, carry nothing that could excuse.
        #expect(pre.carriedMisses(x: [1], y: [1], status: status, tolerances: .default) == nil)
        #expect(pre.carriedMisses(x: [1, .nan], y: [1], status: status, tolerances: .default) == nil)
    }
}

/// What a split of a merged column cuts off a value that is beyond the merged range.
extension CarriedMissTests {
    /// In numbers written down here: min 2e5·x0 + 4e5·x1 + x2 with 1e5·x0 + 2e5·x1 + x2 = 3, x0 >= 0,
    /// x1 in [0, 2] and x2 in [0, 10]. x1 is twice x0 and merges into it. The reduced answer has the
    /// merged column at −2e-11, a five thousandth of its tolerance, and x2 = 3.000002, which closes
    /// the row. Expanded, both columns are 0 and the row is off by 2e-6: 7 of its tolerances, and
    /// two thirds of what the checker allows. At −1e-10 the row is off by 1e-5, which the checker
    /// refuses. And a thousandth that the expansion adds to x2 is seen beside the first.
    @Test func aRowCarriesWhatTheSplitCutsOffItsColumn() throws {
        let lp = denseLP(
            c: [2e5, 4e5, 1], rows: [[1e5, 2e5, 1]], rl: [3], ru: [3], xl: [0, 0, 0], xu: [.infinity, 2, 10])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: .duplicateColumns))
        #expect(pre.stepCount == 1 && pre.reduced.n == 2 && pre.reduced.m == 1)
        let status: [BasisStatus] = [.atLower, .basic, .fixed]
        func left(_ merged: Double, _ rest: Double, beside isCarried: Bool, added: Double = 0) throws -> OptimalityViolation? {
            let point = [merged, rest]
            let carried = try #require(pre.carriedMisses(x: point, y: [1], status: status, tolerances: .default))
            #expect(carried.excess[0] == 0 && carried.excess[1] == 0)
            var x = pre.expandPrimal(point)
            #expect(x[0] == 0 && x[1] == 0 && x[2] == rest, "\(x)")
            x[2] += added
            return lp.optimalityViolation(
                x: x, y: [1], d: lp.reducedCosts(forDuals: [1]), status: [.atLower, .atLower, .basic, .fixed],
                tolerances: .default, quotients: pre.postsolveQuotients, carried: isCarried ? carried : nil)
        }
        let held = try #require(try left(-2e-11, 3.000002, beside: false))
        #expect(abs(held.primal - 2e-6) < 1e-9 && held.complementarity == 1 && held.dual == 0, "\(held)")
        #expect(try left(-2e-11, 3.000002, beside: true) == nil)
        #expect((try left(-1e-10, 3.00001, beside: true)?.primal ?? 0) > 9e-6)
        #expect((try left(-2e-11, 3.000002, beside: true, added: 1e-3)?.primal ?? 0) > 9e-4)
        #expect(try left(0, 3, beside: false) == nil)
    }
}

/// The second solve beside an answer that needs none (findings "a healthy answer is lost to the
/// second solve" and "an unbounded ray could not be verified").
@Suite struct SecondSolveKeepsHealthyAnswersTests {
    typealias G = ReviewDEF01Group

    /// Seeds the review did not use, 1,000 healthy LPs over 6 and 8 decades. (Of the review's 800, 45
    /// were solved again before the repair and 17 of those answers were lost.) Counted: second
    /// solves, answers lost to one, answers returned that the checker refuses where the first
    /// answer of the same solve passed, solves that end in a withdrawn "unbounded" where the solve
    /// without presolve is optimal.
    @Test(arguments: 0..<8) func noHealthyAnswerIsLostOnOtherSeeds(chunk: Int) async throws {
        var solved = 0, repairs = 0, excused = 0
        var lost: [String] = [], worse: [String] = [], withdrawn: [String] = []
        for s in stride(from: 2_000 + chunk, to: 4_500, by: 8) where (s / 5) % 5 >= 3 {
            let planted = G.healthy(s)
            let lp = planted.lp
            let method: Simplex.Method = s % 2 == 0 ? .dual : .primal
            let answer = try await Simplex(method).solve(lp)
            solved += 1
            if answer.postsolveViolation != nil && answer.postsolveRepairs == 0 { excused += 1 }
            if answer.status == .numericalFailure(Simplex.unverifiedRay) {
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if plain.status == .optimal { withdrawn.append("s\(s) \(method)") }
            }
            guard answer.postsolveRepairs == 1 else { continue }
            repairs += 1
            if answer.status != .optimal { lost.append("s\(s) \(method): \(answer.status)") }
            let miss = answer.primal.map { G.checkerMiss(lp, $0) } ?? 0
            if miss > 0 {
                let pre = Presolve.run(lp.relaxed(), tolerances: .default, mode: .full)
                if let inner = try await G.reducedAnswer(pre), G.checkerMiss(lp, pre.expandPrimal(inner.x)) == 0 {
                    worse.append("s\(s) \(method): \(miss)")
                }
            }
        }
        print("DEF-01 other seeds, chunk \(chunk): solved \(solved), a carried miss let pass \(excused), second solves \(repairs), lost \(lost.count), worse \(worse.count), withdrawn \(withdrawn.count)")
        #expect(lost.isEmpty && worse.isEmpty && withdrawn.isEmpty, "\(lost) \(worse) \(withdrawn)")
        #expect(repairs <= 2, "\(repairs) second solves")
    }

    /// The answer of seed 171 of the review as its solve expands it, with §4.2's run without scaling
    /// after the scaled one: a wrong sign of 7.4e-10, within its tolerance, on a row's dual, and 2650
    /// of it on a dominated column, whose entry there is 3.6e12. Far by the measure, made by the
    /// postsolve, and right: the optimum to 1e-11.
    static func answer171(_ method: Simplex.Method = .primal) async throws -> (
        lp: CompiledLP, pre: Presolve, inner: SimplexOutcome, first: SimplexAnalysis, optimum: Double
    ) {
        let planted = G.healthy(171)
        let lp = planted.lp.relaxed()
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let strategy = Simplex(method)
        var engine = strategy.engine(
            on: Scaler.scale(pre.reduced, mode: strategy.scaling), given: pre.reduced, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        var inner = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        if Simplex.unscaledViolation(of: inner, on: pre.reduced, tolerances: .default) != nil {
            inner = try await strategy.secondRun(
                first: inner, on: pre.reduced, context: SolveContext(), sink: nil, gate: &gate, faults: SimplexFaultInjection())
        }
        return (lp, pre, inner, Simplex.postsolved(inner, presolve: pre, original: lp, seconds: 0, warnings: []), planted.objective)
    }

    /// A second solve that is asked for is given the scaling of the first: with it seed 171 is
    /// answered in a few iterations; without it that run ended at its limit of 50,000.
    @Test func theSecondSolveIsScaledAsTheFirst() async throws {
        let (lp, pre, inner, first, optimum) = try await Self.answer171()
        let violation = try #require(Simplex.postsolveViolation(of: first, on: lp, tolerances: .default, quotients: pre.postsolveQuotients))
        #expect(violation.dual > 2_000 && G.relative(first.objectiveValue, optimum) <= 1e-9, "\(violation)")
        let answer = try await ReviewDEF01Step4.repair(Simplex(.primal), first, reducedRun: inner, pre: pre, on: lp)
        #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "\(answer.status)")
        #expect(answer.iterations <= first.iterations + 200, "\(answer.iterations - first.iterations) iterations")
        #expect(G.relative(answer.objectiveValue, optimum) <= 1e-9 && G.checkerMiss(lp, answer.primal ?? []) == 0)
        #expect(answer.warnings.contains(Simplex.postsolveRepairedWarning(violation)), "\(answer.warnings)")
        #expect(ReviewDEF01Step4.holds(answer, on: lp))
    }

    /// Decision D's line in numbers written down here: min −1e-3·x + 1e7·w with x in [0, 1] and w
    /// fixed at 1, a loose row beside them. The answer x = 0 with the duals 0 has a reduced cost of
    /// the wrong sign by 10,000 tolerances, which is far, and it is worth 1e-3 of 1e7. Beside a
    /// second solve without time it stays the answer; with the cost of w at 1 it is worth a
    /// thousandth of the objective, and it is not. (By the primal simplex: the dual one puts x on
    /// its other bound as it loads the basis, and stands on the optimum without a pivot.)
    @Test func theLineOfTheCheckersRuleInNumbers() async throws {
        let method = Simplex.Method.primal
        for (weight, isKept) in [(1e7, true), (1, false)] {
            let lp = denseLP(c: [-1e-3, weight], rows: [[1, 0]], rl: [-.infinity], ru: [5], xl: [0, 1], xu: [1, 1])
            let pre = Presolve.run(lp, options: Presolve.Options(rules: .fixedColumns))
            #expect(!pre.isIdentityMapping)
            let first = SimplexAnalysis(
                base: SolveRecord(
                    status: .optimal, objectiveValue: weight, bound: weight, primal: [0, 1], dual: [0],
                    reducedCosts: [-1e-3, weight, 0]),
                method: method, basis: Basis(status: [.atLower, .fixed, .basic], basic: [2]), iterations: 3,
                phase1Iterations: 0, refactorizations: 1, degeneracy: 0, primalRay: nil, dualRay: nil)
            #expect(Simplex.postsolveViolation(of: first, on: lp, tolerances: .default)?.dual == 1e-3)
            let answer = try await ReviewDEF01Step4.repair(Simplex(method), first, pre: pre, on: lp, deadline: .after(seconds: 0))
            #expect(answer.status.isOptimal == isKept && answer.postsolveRepairs == 1, "\(weight): \(answer.status)")
            #expect(answer.primal == (isKept ? [0, 1] : answer.primal) && (isKept || answer.dual == nil))
            #expect(answer.warnings.contains { $0.contains(isKept ? "the answer is the postsolve's" : "is not returned") && $0.contains("on a stop signal") }, "\(answer.warnings)")
            // With time the second solve has the optimum, x = 1, and that is the answer.
            let replaced = try await ReviewDEF01Step4.repair(Simplex(method), first, pre: pre, on: lp)
            #expect(replaced.status == .optimal && replaced.primal == [1, 1], "\(String(describing: replaced.primal))")
        }
    }

    /// Where decision D's line is. The far answer of seed 171 beside a second solve that ends at
    /// its limit: its point is accepted by the checker's rule and its duals prove its objective, so
    /// it is the answer, with a warning that says both. The same answer with its largest dual
    /// turned, with its point off a bound, or with a dual on a side that is not there is not.
    @Test func aFarAnswerThatHoldsByTheCheckersRuleIsNotLost() async throws {
        let (lp, pre, _, first, optimum) = try await Self.answer171()
        let strategy = Simplex(.primal, maxIterations: 1)
        let kept = try await ReviewDEF01Step4.repair(strategy, first, pre: pre, on: lp)
        #expect(kept.status == .optimal && kept.postsolveRepairs == 1, "\(kept.status)")
        #expect(kept.primal == first.primal && kept.dual == first.dual && kept.basis == first.basis)
        #expect(G.relative(kept.objectiveValue, optimum) <= 1e-9 && kept.iterations == first.iterations + 1)
        #expect(kept.warnings.contains { $0.contains("does not hold") && $0.contains("at its iteration limit") && $0.contains("the answer is the postsolve's") }, "\(kept.warnings)")
        #expect(kept.defenses.map(\.kind) == [.postsolveRepaired] && kept.defenses[0].detail.contains("the postsolved answer was kept"), "\(kept.defenses)")

        let y = G.minimized(first.dual, lp), x = first.primal ?? []
        #expect(Simplex.holdsByTheCheck(x: x, y: y, on: lp, tolerances: .default))
        let i = try #require((0..<lp.m).max { abs(y[$0]) < abs(y[$1]) })
        var turned = y
        turned[i] = -y[i]
        #expect(!Simplex.holdsByTheCheck(x: x, y: turned, on: lp, tolerances: .default))
        let wrong = ReviewDEF01Step4.answer(like: first, y: turned, d: lp.reducedCosts(forDuals: turned), on: lp)
        let refused = try await ReviewDEF01Step4.repair(strategy, wrong, pre: pre, on: lp)
        #expect(refused.status != .optimal && refused.dual == nil, "\(refused.status)")
        #expect(refused.warnings.contains { $0.contains("is not returned") }, "\(refused.warnings)")
        let j = try #require((0..<lp.n).first { lp.xl[$0].isFinite && abs(lp.xl[$0]) <= 1 && x[$0] - lp.xl[$0] <= 1 })
        var off = x
        off[j] = lp.xl[j] - 2e-6
        #expect(Simplex.missBeyondTheCheck(off, on: lp) > 0 && !Simplex.holdsByTheCheck(x: off, y: y, on: lp, tolerances: .default))
    }

    /// Both sides of decision D's line on the review's planted faults: every step of 40 instances
    /// whose turned dual the measure sees, under the default rules and those of the MILP presolve,
    /// 425 in all. Beside a second solve without an answer 402 of them are not returned; the 23
    /// others are optimal pairs, by the review's own arithmetic and not by the function's: a turned
    /// dual that is worth less than 1e-6 of the objective. A clean answer that the rule refuses has a
    /// point that the checker refuses (seed 21, whose rows have terms of 1e12).
    @Test func whatHoldsByTheCheckersRuleIsAnOptimalPair() async throws {
        var clean = 0, faults = 0, kept = 0, beyond = 0
        var wrong: [String] = []
        for milp in [false, true] {
            for seed in 0..<40 {
                let lp = G.healthy(seed * 7).lp.relaxed()
                let pre = Presolve.run(
                    lp, tolerances: .default, mode: .full,
                    options: milp ? Presolve.Options(rules: .milp) : Presolve.Options())
                guard case .reduced = pre.outcome, pre.unboundedColumn == nil, let inner = try await G.reducedAnswer(pre) else { continue }
                let x = pre.expandPrimal(inner.x)
                let status = pre.expandBasis(inner.basis, duals: inner.y, primal: inner.x).status
                func isSeen(_ y: [Double]) -> Bool {
                    lp.optimalityViolation(
                        x: x, y: y, d: lp.reducedCosts(forDuals: y), status: status, tolerances: .default,
                        quotients: pre.postsolveQuotients) != nil
                }
                let y = pre.expandDual(inner.y)
                guard !isSeen(y) else { continue }
                clean += 1
                let accepted = G.checkerMiss(lp, x) == 0
                if !accepted { beyond += 1 }
                if Simplex.holdsByTheCheck(x: x, y: y, on: lp, tolerances: .default) != accepted { wrong.append("\(seed * 7) \(milp), clean") }
                for k in 0..<pre.stepCount {
                    var turned = pre
                    turned.postsolveFault = .flipDual(step: k)
                    let bad = turned.expandDual(inner.y)
                    guard isSeen(bad) else { continue }
                    faults += 1
                    guard Simplex.holdsByTheCheck(x: x, y: bad, on: lp, tolerances: .default) else { continue }
                    kept += 1
                    if !accepted || G.isNoOptimalPair(lp, x: x, y: bad) { wrong.append("\(seed * 7) \(milp), step \(k)") }
                }
            }
        }
        print("DEF-01 the checker's rule: \(clean) clean answers, the point refused by the checker \(beyond); \(faults) turned duals that the measure sees, \(kept) hold by the rule, wrong \(wrong)")
        #expect(clean == 80 && beyond == 2 && faults == 425 && kept == 23 && wrong.isEmpty, "\(clean), \(beyond), \(faults), \(kept), \(wrong)")
    }

    /// The checker's rule on numbers written down here: 1e-6 of the bound, or 1e-6, and not of a
    /// row's terms; no point that is not finite; the duals within 1e-6 of the objective.
    @Test func theCheckersRuleInNumbers() {
        let lp = denseLP(c: [1, 1], rows: [[1, -1]], rl: [0], ru: [0], xl: [2, 0], xu: [.infinity, 10])
        let wide = denseLP(c: [1, 1], rows: [[1, -1]], rl: [0], ru: [0], xl: [2, 0], xu: [.infinity, 1e7])
        #expect(Simplex.missBeyondTheCheck([2, 2], on: lp) == 0)
        #expect(Simplex.missBeyondTheCheck([2 - 1.9e-6, 2 - 1.9e-6], on: lp) == 0)
        #expect(abs(Simplex.missBeyondTheCheck([2 - 3e-6, 2 - 3e-6], on: lp) - 1e-6) < 1e-12)
        // The row: 1e6 − (1e6 + 1.5e-6), refused although the terms are 2e6.
        #expect(Simplex.missBeyondTheCheck([1e6 + 1.5e-6, 1e6], on: wide) > 4e-7)
        #expect(Simplex.missBeyondTheCheck([2, .nan], on: lp) == .infinity && Simplex.missBeyondTheCheck([2], on: lp) == .infinity)
        #expect(Simplex.holdsByTheCheck(x: [2, 2], y: [0.5], on: lp, tolerances: .default) == false)
        #expect(Simplex.holdsByTheCheck(x: [2, 2], y: [-1], on: lp, tolerances: .default))
        #expect(Simplex.holdsByTheCheck(x: [2, 2], y: [-1 - 1e-7], on: lp, tolerances: .default))
        #expect(!Simplex.holdsByTheCheck(x: [3, 3], y: [-1], on: lp, tolerances: .default))
        #expect(!Simplex.holdsByTheCheck(x: [2, 2], y: [2], on: lp, tolerances: .default))
    }

    /// H3, and what it must leave: the seeds of the review end on the optimum, with one warning
    /// that says the presolved problem was called unbounded.
    @Test(arguments: [47, 397, 1422, 1747]) func aWithdrawnClaimOfThePresolvedProblemIsNotTheAnswer(s: Int) async throws {
        let planted = G.healthy(s)
        let answer = try await Simplex(s % 2 == 0 ? .dual : .primal).solve(planted.lp)
        #expect(answer.status == .optimal && G.relative(answer.objectiveValue, planted.objective) <= 1e-6, "\(answer.status)")
        #expect(answer.warnings.filter { $0 == Simplex.unverifiedReducedRay }.count == 1, "\(answer.warnings)")
        #expect(answer.postsolveChecks == 0 && answer.postsolveRepairs == 0)
    }

    /// An unbounded problem still says so, through a presolve that has something to do: the loop of
    /// `UnboundedAfterRefusedRayTests`, whose fall is too thin for the ray check, beside a fixed
    /// column; and one whose claim nothing proves ends in the failure, solved twice and not more.
    @Test(arguments: bothMethods) func anUnboundedProblemStillSaysSo(_ method: Simplex.Method) async throws {
        let loop = UnboundedAfterRefusedRayTests.loop(entry: 8)
        var rows: [[Double]] = (0..<loop.m).map { i in (0..<loop.n).map { j in loop.a[i, j] } + [0] }
        rows.append([0, 0, 0, 0, 0, 1])
        let lp = denseLP(
            c: loop.c + [1], rows: rows, rl: loop.rl + [2], ru: loop.ru + [2], xl: loop.xl + [0], xu: loop.xu + [.infinity])
        #expect(!Presolve.run(lp, tolerances: .default, mode: .full).isIdentityMapping)
        let answer = try await Simplex(method).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status), \(answer.warnings)")
        let ray = answer.primalRay ?? []
        #expect(ray.count == lp.n && UnboundedAfterRefusedRayTests.holdsExactly(ray, on: lp), "\(ray)")
        #expect(answer.objectiveValue == nil && answer.warnings.filter { $0 == Simplex.unverifiedReducedRay }.count <= 1)
    }
}
