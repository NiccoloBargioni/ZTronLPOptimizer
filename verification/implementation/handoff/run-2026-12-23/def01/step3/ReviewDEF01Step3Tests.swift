// Review of step DEF-01.3 (specification v0.2 §13.1, defense D1): in `Simplex`, an optimal
// answer that came through the presolve's postsolve is measured on the problem as given, the
// measure is counted (`postsolveChecks`) and what it found is kept (`postsolveViolation`).
// `ReviewDEF01Step3FindingTests`: one failing test per finding. `ReviewDEF01Step3ConfirmationTests`:
// what was checked and found right.
// Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum ReviewDEF01Step3 {
    /// The first planted instance (seed 0), and its copy that arrives with scale factors.
    static func scaledPlanted() -> (plain: CompiledLP, arrived: CompiledLP) {
        let plain = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        return (plain, Scaler.scale(plain, mode: .geometricEquilibration))
    }

    /// The step of `pre` whose turned dual moves the expanded duals most (the choice of
    /// `aFlippedDualIsRepaired`), or -1.
    static func dualStep(of pre: Presolve, on lp: CompiledLP) async throws -> Int {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        var duals: [Double] = []
        if pre.reduced.m > 0 || pre.reduced.n > 0 {
            duals = (try await Simplex(.dual, presolve: false).solve(pre.reduced).dual ?? []).map { flip * $0 }
        }
        let expanded = pre.expandDual(duals)
        var step = -1
        var largest = 1e-6
        for k in 0..<pre.stepCount {
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: k)
            let moved = zip(expanded, faulty.expandDual(duals)).map { Swift.abs($0 - $1) }.max() ?? 0
            if moved > largest { (step, largest) = (k, moved) }
        }
        return step
    }

    /// A small feasible LP with integer data: columns of every bound kind (free, fixed, boxed,
    /// one-sided), rows of every kind (equation, ranged, one-sided, without a bound, empty,
    /// singleton, a multiple of another), empty columns, ties, either sense.
    static func smallLP(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: 91_000 + seed)
        let n = rng.integer(in: 1...8)
        let m = rng.integer(in: 0...7)
        var xl: [Double] = [], xu: [Double] = [], x: [Double] = [], c: [Double] = []
        for _ in 0..<n {
            let at = Double(rng.integer(in: -3...3))
            let below = rng.chance(0.4) ? 0 : Double(rng.integer(in: 1...4))
            let above = rng.chance(0.4) ? 0 : Double(rng.integer(in: 1...4))
            switch rng.integer(in: 0...9) {
            case 0: (xl, xu) = (xl + [-inf], xu + [inf])
            case 1: (xl, xu) = (xl + [at], xu + [at])
            case 2, 3: (xl, xu) = (xl + [-inf], xu + [at + above])
            case 4, 5, 6: (xl, xu) = (xl + [at - below], xu + [inf])
            default: (xl, xu) = (xl + [at - below], xu + [at + above])
            }
            x.append(at)
            c.append(Double(rng.integer(in: -3...3)))
        }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        for i in 0..<m {
            var row = [Double](repeating: 0, count: n)
            switch rng.integer(in: 0...7) {
            case 0: row[rng.integer(in: 0...(n - 1))] = rng.chance(0.5) ? 2 : -3
            case 1 where i > 0: row = rows[i - 1].map { -2 * $0 }
            default: for j in 0..<n where rng.chance(0.45) { row[j] = Double(rng.integer(in: -3...3)) }
            }
            let activity = zip(row, x).map { $0 * $1 }.reduce(0, +)
            let slack = rng.chance(0.4) ? 0 : Double(rng.integer(in: 1...5))
            switch rng.integer(in: 0...6) {
            case 0: (rl, ru) = (rl + [activity], ru + [activity])
            case 1: (rl, ru) = (rl + [activity - slack], ru + [activity + 2])
            case 2: (rl, ru) = (rl + [-inf], ru + [inf])
            case 3, 4: (rl, ru) = (rl + [activity - slack], ru + [inf])
            default: (rl, ru) = (rl + [-inf], ru + [activity + slack])
            }
            rows.append(row)
        }
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, sense: rng.chance(0.5) ? .maximize : .minimize)
    }

    /// A larger one with an optimum known to exist: a constructed base of 6 to 15 rows and 10 to
    /// 25 columns whose magnitudes are spread over `spread` decades both ways, with planted rows
    /// and columns of every kind.
    static func badlyScaled(_ seed: UInt64, spread: Double) -> CompiledLP {
        var options = ConstructedOptions()
        options.scaleSpread = spread
        options.degenerate = seed % 2 == 1
        options.freeColumns = seed % 3 == 1
        options.rangeRows = seed % 3 == 2
        options.maximize = seed % 5 < 2
        let base = InstanceGenerator.constructedOptimum(
            rows: 6 + Int(seed % 10), columns: 10 + Int(seed % 16), seed: 40_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 4, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 8, seed: seed &+ 900, kinds: PlantedColumnKind.everyKind).lp
    }

    static func answeredWithoutPresolve(_ answer: SimplexAnalysis) -> Bool {
        answer.postsolveRepairs == 0 && answer.warnings.contains { $0.contains("solved again without presolve") || $0.contains("solving without presolve") }
    }

    /// min x₀ + x₁ s.t. x₀ + x₁ ≥ 1, 0 ≤ x₀, x₁ ≤ 2, and x₂ fixed at 3, a cost of 0.
    static let withFixed = denseLP(
        c: [1, 2, 0], rows: [[1, 1, 0]], rl: [1], ru: [inf], xl: [0, 0, 3], xu: [2, 2, 3])

    static func changed(_ answer: SimplexAnalysis, _ change: (inout SolveRecord) -> Void) -> SimplexAnalysis {
        var base = answer.base
        change(&base)
        return SimplexAnalysis(
            base: base, method: answer.method, basis: answer.basis, iterations: answer.iterations,
            phase1Iterations: answer.phase1Iterations, refactorizations: answer.refactorizations,
            degeneracy: answer.degeneracy, primalRay: nil, dualRay: nil)
    }
}

@Suite struct ReviewDEF01Step3FindingTests {
    /// Finding 1. A problem that arrives with scale factors of its own and goes through the
    /// presolve: the reduced problem has no factors and the answer is in the numbers of the
    /// problem that arrived (`ScaledInputTests.aScaledCopyHasTheSameOptimum`), so it can be
    /// measured like any other. It is not: a wrong postsolve comes back as `.optimal`, silently.
    @Test func aWrongPostsolveOfAProblemThatArrivesScaledIsNoticed() async throws {
        let (_, arrived) = ReviewDEF01Step3.scaledPlanted()
        let pre = Presolve.run(arrived, tolerances: .default, mode: .full)
        let step = try await ReviewDEF01Step3.dualStep(of: pre, on: arrived)
        var strategy = Simplex(.dual)
        strategy.presolveOptions.postsolveFault = .flipDual(step: step)
        let answer = try await strategy.solve(arrived)
        let left = Simplex.postsolveViolation(of: answer, on: arrived, tolerances: .default)
        print("REVIEW DEF-01.3 scaled: \(answer.postsolveChecks) checks, \(answer.postsolveRepairs) repairs, found \(String(describing: answer.postsolveViolation)), left \(String(describing: left)), warnings \(answer.warnings)")
        #expect(
            answer.status != .optimal || left == nil || answer.postsolveViolation != nil,
            "step \(step) of \(pre.stepCount): \(answer.status), \(answer.postsolveChecks) checks, warnings \(answer.warnings), the answer violates \(String(describing: left))")
    }

    /// Finding 1, the count: the row says "when presolve removed something and the answer is
    /// optimal: measure".
    @Test func aProblemThatArrivesScaledIsMeasuredAfterItsPostsolve() async throws {
        let (_, arrived) = ReviewDEF01Step3.scaledPlanted()
        let answer = try await Simplex(.dual).solve(arrived)
        #expect(answer.postsolveChecks == 1, "\(answer.status), \(answer.postsolveChecks) checks")
    }

    /// Finding 2. The documentation of `SimplexAnalysis.postsolveChecks`: "1 for an optimal
    /// answer of a solve whose presolve recorded a step, 0 otherwise". Planted seed 15 is
    /// optimal, its presolve recorded steps, and the count is 0 (the answer is the second
    /// run's, without presolve). The sentence is what is wrong, not the count. It is also the
    /// row's "postsolveChecks == 1 per solve on 60 planted instances".
    @Test func theCountIsWhatItsDocumentationSays() async throws {
        let lp = PresolveRoundTripTests.everyPlantInstance(15).lp
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let answer = try await Simplex(.dual).solve(lp)
        let documented = answer.status == .optimal && pre.stepCount > 0 ? 1 : 0
        #expect(answer.postsolveChecks == documented, "\(answer.status), \(pre.stepCount) steps, \(answer.postsolveChecks) checks")
    }

    /// Finding 3. A record that cannot be measured (no duals, or a basis that does not fit) is
    /// counted as measured, so "measured, and holds" and "not measured" read the same:
    /// `postsolveChecks` 1 and no violation. No solve is known to end so.
    @Test func anAnswerThatCannotBeMeasuredIsNotCountedAsMeasured() async throws {
        let lp = ReviewDEF01Step3.withFixed
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let clean = try await Simplex(.dual).solve(lp)
        let without = ReviewDEF01Step3.changed(clean) { $0.dual = nil }
        let seen = Simplex(.dual).measuredAfterPostsolve(without, presolve: pre, on: lp)
        #expect(seen.postsolveChecks == 0 || seen.postsolveViolation != nil, "\(seen.postsolveChecks) checks, no violation")
    }
}

@Suite struct ReviewDEF01Step3ConfirmationTests {
    /// 1,500 small LPs with integer data, both methods, presolve on and off: the same status,
    /// the same objective; every optimal answer that came through the postsolve is counted
    /// once, every other answer not at all; no healthy answer is reported.
    @Test func noSmallProblemRaisesAFalseAlarm() async throws {
        var counts: [String: Int] = [:]
        for seed in 0..<1_500 as Range<UInt64> {
            let lp = ReviewDEF01Step3.smallLP(seed)
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            for method in [Simplex.Method.dual, .primal] {
                let on = try await Simplex(method).solve(lp)
                let off = try await Simplex(method, presolve: false).solve(lp)
                let name = "seed \(seed), \(method)"
                #expect(on.status == off.status, "\(name): \(on.status) with presolve, \(off.status) without")
                #expect(on.postsolveViolation == nil && on.postsolveRepairs == 0, "\(name): \(String(describing: on.postsolveViolation))")
                #expect(off.postsolveChecks == 0, "\(name): measured without presolve")
                let again = ReviewDEF01Step3.answeredWithoutPresolve(on)
                let expected = on.status == .optimal && pre.stepCount > 0 && !again ? 1 : 0
                #expect(on.postsolveChecks == expected, "\(name): \(on.postsolveChecks) checks, \(on.status), \(pre.stepCount) steps, \(on.warnings)")
                if on.status == .optimal {
                    let (a, b) = (on.objectiveValue ?? .nan, off.objectiveValue ?? .nan)
                    #expect(Swift.abs(a - b) <= 1e-7 * Swift.max(1, Swift.abs(b)), "\(name): \(a), \(b)")
                }
                counts["\(on.status)", default: 0] += 1
                counts["measured", default: 0] += on.postsolveChecks
                if on.postsolveChecks == 1 {
                    if case .solved = pre.outcome { counts["measured, presolve alone", default: 0] += 1 }
                    if lp.sense == .maximize { counts["measured, maximize", default: 0] += 1 }
                }
                if again { counts["answered without presolve", default: 0] += 1 }
            }
        }
        print("REVIEW DEF-01.3 small family: \(counts.sorted { $0.key < $1.key })")
        #expect(counts["measured", default: 0] > 1_000)
    }

    /// Models whose magnitudes are spread over 0, 1, 2 and 3 decades both ways: an answer whose
    /// reduced answer held on the reduced problem is not reported after its postsolve.
    @Test func noBadlyScaledProblemRaisesAFalseAlarm() async throws {
        var measured = 0
        var found = 0
        for spread in [0.0, 1, 2, 3] {
            for seed in 0..<60 as Range<UInt64> {
                let lp = ReviewDEF01Step3.badlyScaled(seed, spread: spread)
                let on = try await Simplex(.dual).solve(lp)
                measured += on.postsolveChecks
                if let violation = on.postsolveViolation {
                    found += 1
                    print("REVIEW DEF-01.3 found: spread \(spread), seed \(seed): \(violation), \(on.postsolveRepairs) repairs, \(on.status), \(on.defenses)")
                }
                #expect(on.postsolveRepairs == 0, "spread \(spread), seed \(seed): \(String(describing: on.postsolveViolation))")
            }
        }
        print("REVIEW DEF-01.3 badly scaled: \(measured) of 240 measured, \(found) found")
        #expect(measured >= 150)
    }

    /// Nothing of the answer is changed: point, duals, reduced costs and basis are the reduced
    /// answer's expanded by hand, bit for bit, and the iterations are its iterations.
    @Test func theWholeAnswerIsThePostsolvesBitForBit() async throws {
        var compared = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 40).members {
            let lp = member.planted.lp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard case .reduced = pre.outcome else { continue }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                guard answer.postsolveChecks == 1 else { continue }
                let inner = try await Simplex(method, presolve: false).solve(pre.reduced)
                let y = (inner.dual ?? []).map { flip * $0 }
                let expanded = pre.expandDual(y)
                let basis = pre.expandBasis(inner.basis, duals: y, primal: inner.primal ?? [])
                let name = "seed \(member.seed), \(method)"
                #expect(answer.primal == pre.expandPrimal(inner.primal ?? []), "\(name): point")
                #expect(answer.dual == expanded.map { flip * $0 }, "\(name): duals")
                #expect(answer.reducedCosts == lp.reducedCosts(forDuals: expanded).map { flip * $0 }, "\(name): reduced costs")
                #expect(answer.basis.status == basis.status && answer.basis.basic == basis.basic, "\(name): basis")
                #expect(answer.iterations == inner.iterations && answer.warnings == inner.warnings && answer.defenses.isEmpty, "\(name)")
                compared += 1
            }
        }
        #expect(compared >= 60, "\(compared)")
    }

    /// The tolerance is a limit from both sides, on a column that presolve removed (x₂ = 3, so
    /// the limit is 3e-7) and on a reduced cost: just inside is clean, just outside is caught.
    @Test func theLimitHoldsFromBothSides() async throws {
        let lp = ReviewDEF01Step3.withFixed
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let clean = try await Simplex(.dual).solve(lp)
        #expect(clean.status == .optimal && clean.postsolveChecks == 1 && clean.postsolveViolation == nil)
        func seen(_ change: (inout SolveRecord) -> Void) -> OptimalityViolation? {
            Simplex(.dual).measuredAfterPostsolve(ReviewDEF01Step3.changed(clean, change), presolve: pre, on: lp).postsolveViolation
        }
        #expect(seen { $0.primal?[2] = 3 + 2.9e-7 } == nil)
        #expect((seen { $0.primal?[2] = 3 + 3.2e-7 }?.primal ?? 0) > 3e-7)
        #expect(seen { $0.reducedCosts?[1] = -0.9e-7 } == nil)
        #expect(seen { $0.reducedCosts?[1] = -3.2e-7 }?.dual == 3.2e-7)
        #expect(seen { $0.primal?[2] = .nan }?.primal == .infinity)
    }

    /// The measure is taken at the caller's tolerances, loose and tight. Kills "measured at
    /// the default tolerances".
    @Test func theCallersTolerancesAreTheLimit() async throws {
        let lp = denseLP(c: [-1, -5e-7, 1], rows: [[1e-20, 1, 0]], rl: [-inf], ru: [1], xu: [10, 10, 10])
        var loose = Tolerances.default
        loose.dualFeasibility = 1e-6
        let answer = try await Simplex(.dual, tolerances: loose).solve(lp)
        #expect(answer.status == .optimal && answer.postsolveChecks == 1)
        #expect(answer.postsolveViolation == nil && answer.postsolveRepairs == 0, "\(String(describing: answer.postsolveViolation))")
        let other = ReviewDEF01Step3.withFixed
        let pre = Presolve.run(other, tolerances: .default, mode: .full)
        let clean = try await Simplex(.dual).solve(other)
        let off = ReviewDEF01Step3.changed(clean) { $0.reducedCosts?[1] = -5e-7 }
        var tight = Tolerances.default
        tight.dualFeasibility = 1e-9
        #expect(Simplex(.dual, tolerances: loose).measuredAfterPostsolve(off, presolve: pre, on: other).postsolveViolation == nil)
        let small = ReviewDEF01Step3.changed(clean) { $0.reducedCosts?[1] = -5e-9 }
        #expect(Simplex(.dual).measuredAfterPostsolve(small, presolve: pre, on: other).postsolveViolation == nil)
        #expect(Simplex(.dual, tolerances: tight).measuredAfterPostsolve(small, presolve: pre, on: other).postsolveViolation?.dual == 5e-9)
    }

    /// The planted family at tolerances 100 times looser and 100 times tighter: no answer is
    /// reported or solved again.
    @Test func noFalseAlarmAtOtherTolerances() async throws {
        var measured = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 20).members {
            for factor in [100, 0.01] {
                for method in [Simplex.Method.dual, .primal] {
                    let answer = try await Simplex(method, tolerances: Tolerances.default.scaled(by: factor)).solve(member.planted.lp)
                    let name = "seed \(member.seed), factor \(factor), \(method)"
                    #expect(answer.postsolveViolation == nil && answer.postsolveRepairs == 0, "\(name): \(answer.status), \(String(describing: answer.postsolveViolation))")
                    measured += answer.postsolveChecks
                }
            }
        }
        #expect(measured >= 60, "\(measured)")
    }

    /// A maximization: the record's duals are in the model's sense and are turned back before
    /// they are measured. Kills "not turned".
    @Test func aMaximizationIsMeasuredInTheMinimizationForm() async throws {
        let lp = denseLP(
            c: [3, 2, 0], rows: [[1, 1, 0]], rl: [-inf], ru: [4], xl: [0, 0, 3], xu: [3, 3, 3], sense: .maximize)
        let answer = try await Simplex(.dual).solve(lp)
        #expect(answer.status == .optimal && answer.objectiveValue == 11 && answer.postsolveChecks == 1)
        #expect(answer.postsolveViolation == nil && answer.postsolveRepairs == 0)
        #expect((answer.dual?[0] ?? 0) > 0, "\(String(describing: answer.dual))")
        let turned = ReviewDEF01Step3.changed(answer) {
            $0.dual = $0.dual?.map { -$0 }
            $0.reducedCosts = $0.reducedCosts?.map { -$0 }
        }
        #expect(Simplex.postsolveViolation(of: turned, on: lp, tolerances: .default) != nil)
    }

    /// A node's start: the measure reads the problem with the bound changes in it.
    @Test func aNodesAnswerIsMeasuredOnTheNodesProblem() async throws {
        let lp = ReviewDEF01Step3.withFixed
        let parent = try await Simplex(.dual).solve(lp)
        var context = SolveContext()
        context.warmStart = .incremental(parent: parent.basis, changes: [BoundChange(column: 2, lower: 5, upper: 5)])
        let node = try await Simplex(.dual).solve(lp, context: context)
        #expect(node.status == .optimal && node.primal?[2] == 5)
        #expect(node.postsolveChecks == 1 && node.postsolveViolation == nil && node.postsolveRepairs == 0)
        #expect((Simplex.postsolveViolation(of: node, on: lp, tolerances: .default)?.primal ?? 0) == 2)
    }

    /// What is not measured: a presolve that records nothing, an infeasible and an unbounded
    /// model, a solve that is stopped. What is: a model presolve solves alone, one without rows.
    @Test func onlyAPostsolvedOptimumIsCounted() async throws {
        let untouched = denseLP(c: [-1, -2, -1.5], rows: [[1, 3, 2], [2, 1, 3]], rl: [-inf, -inf], ru: [4, 5], xu: [9, 9, 9])
        let steps = Presolve.run(untouched, tolerances: .default, mode: .full).stepCount
        let plain = try await Simplex(.dual).solve(untouched)
        #expect(steps == 0 && plain.status == .optimal && plain.postsolveChecks == 0, "\(steps) steps, \(plain.postsolveChecks)")
        let infeasible = try await Simplex(.dual).solve(denseLP(c: [1, 1], rows: [[1, 1], [1, 0]], rl: [5, -inf], ru: [inf, 1], xu: [2, 2]))
        #expect(infeasible.status == .infeasible && infeasible.postsolveChecks == 0)
        let unbounded = try await Simplex(.dual).solve(denseLP(c: [-1, -1, 1], rows: [[1, -1, 0]], rl: [0], ru: [0]))
        #expect(unbounded.status == .unbounded && unbounded.postsolveChecks == 0)
        let member = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let stopped = try await Simplex(.dual, maxIterations: 1).solve(member)
        #expect(stopped.status != .optimal && stopped.postsolveChecks == 0, "\(stopped.status)")
        let alone = try await Simplex(.dual).solve(denseLP(c: [1, -1], rows: [], rl: [], ru: [], xu: [2, 2]))
        #expect(alone.status == .optimal && alone.objectiveValue == -2 && alone.postsolveChecks == 1 && alone.postsolveViolation == nil)
    }

    /// A violation the solve returns is on the record: the only solve known to end so (the
    /// near miss of §4.2). Kills "nothing is ever found", which the row's own test cannot see.
    @Test func aViolationIsKeptOnTheRecord() async throws {
        let lp = denseLP(c: [-1, -5e-7, 1], rows: [[1e-20, 1, 0]], rl: [-inf], ru: [1], xu: [10, 10, 10])
        let answer = try await Simplex(.dual, maxIterations: 1).solve(lp)
        #expect(answer.status == .optimal && answer.postsolveChecks == 1)
        #expect(answer.postsolveViolation?.dual == 5e-7 && answer.postsolveViolation?.basicCount == 0)
    }

    /// The cost: one measure of a 100 by 200 problem against the solve it follows.
    @Test func theMeasureCostsLittle() async throws {
        let lp = InstanceGenerator.constructedOptimum(rows: 100, columns: 200, seed: 5).lp
        let clock = ContinuousClock()
        let start = clock.now
        let answer = try await Simplex(.dual).solve(lp)
        let solve = clock.now - start
        let from = clock.now
        for _ in 0..<10 { _ = Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) }
        let measure = (clock.now - from) / 10
        print("REVIEW DEF-01.3 cost: solve \(solve), one measure \(measure), \(lp.nnz) entries, \(answer.iterations) iterations")
        #expect(answer.status == .optimal && measure * 20 < solve, "\(measure) of \(solve)")
    }
}
