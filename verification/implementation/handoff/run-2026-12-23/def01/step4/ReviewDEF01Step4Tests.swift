// Review of step DEF-01.4 (specification v0.2 §13.1, §4.2): the repair of a postsolved answer
// that does not hold on the problem as given. Findings are red, confirmations are green.
// Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum ReviewDEF01Step4 {
    /// `clean` with other duals, reduced costs or basis, in the minimization form.
    static func answer(
        like clean: SimplexAnalysis, y: [Double], d: [Double], x: [Double]? = nil, basis: Basis? = nil,
        on lp: CompiledLP
    ) -> SimplexAnalysis {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        var base = clean.base
        base.status = .optimal
        if let x { base.primal = x }
        base.objectiveValue = lp.objective(at: base.primal ?? [])
        base.dual = y.map { flip * $0 }
        base.reducedCosts = d.map { flip * $0 }
        return SimplexAnalysis(
            base: base, method: clean.method, basis: basis ?? clean.basis, iterations: clean.iterations,
            phase1Iterations: clean.phase1Iterations, refactorizations: clean.refactorizations,
            degeneracy: clean.degeneracy, primalRay: nil, dualRay: nil)
    }

    static func turned(_ clean: SimplexAnalysis, on lp: CompiledLP) -> SimplexAnalysis {
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let y = (clean.dual ?? []).map { -flip * $0 }
        return answer(like: clean, y: y, d: lp.reducedCosts(forDuals: y), on: lp)
    }

    static func repair(
        _ strategy: Simplex, _ analysis: SimplexAnalysis, reducedRun: SimplexOutcome? = nil, pre: Presolve,
        on lp: CompiledLP, deadline: Deadline = .none, warnings: [String] = []
    ) async throws -> SimplexAnalysis {
        try await strategy.certifiedAfterPostsolve(
            analysis, reducedRun: reducedRun, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: deadline, warnings: warnings)
    }

    /// The run without scaling on `lp`, as the repair makes it.
    static func unscaledRun(_ strategy: Simplex, _ lp: CompiledLP, from start: WarmStart) async throws -> SimplexOutcome {
        var engine = strategy.engine(on: Scaler.scale(lp, mode: .none), given: lp, context: SolveContext(), sink: nil)
        var gate = WorkGate(deadline: .none)
        return try await engine.run(method: strategy.method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    static func holds(_ answer: SimplexAnalysis, on lp: CompiledLP, _ t: Tolerances = .default) -> Bool {
        Simplex.postsolveViolation(of: answer, on: lp, tolerances: t) == nil
    }

    /// Small bounded LPs with every class of row and column: a free, a fixed and an empty
    /// column, a ranged row, an equation, an empty and a redundant row, singleton rows
    /// (with coefficients up to `scale`), either sense. Feasible at a planted point.
    static func small(_ seed: UInt64, scale: Double = 4) -> CompiledLP {
        var rng = ProbeSplitMix(seed &+ 40_400)
        let n = rng.int(4, 8)
        var xl: [Double] = [], xu: [Double] = [], point: [Double] = [], c: [Double] = []
        for j in 0..<n {
            let l = Double(rng.int(-3, 1)), u = l + Double(rng.int(1, 6))
            let p = l + (u - l) * Double(rng.int(0, 4)) / 4
            switch j {
            case 0: xl.append(-inf); xu.append(inf)
            case 1: xl.append(p); xu.append(p)
            default: xl.append(l); xu.append(u)
            }
            point.append(p)
            c.append(Double(rng.int(-5, 5)))
        }
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        func add(_ row: [Double], _ kind: Int) {
            let v = zip(row, point).map { $0 * $1 }.reduce(0, +)
            let slack = Double(rng.int(0, 2)) * (row.map { Swift.abs($0) }.max() ?? 0) / 2
            rows.append(row)
            switch kind {
            case 0: rl.append(-inf); ru.append(v + slack)
            case 1: rl.append(v - slack); ru.append(inf)
            case 2: rl.append(v - slack); ru.append(v + slack + 1)
            default: rl.append(v); ru.append(v)
            }
        }
        // The free column is held by a row of its own.
        var hold = [Double](repeating: 0, count: n)
        hold[0] = 1; hold[2] = Double(rng.int(-2, 2))
        add(hold, 2)
        for _ in 0..<rng.int(2, 5) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<(n - 1) where rng.int(0, 2) > 0 { row[j] = Double(rng.int(-4, 4)) }
            add(row, rng.int(0, 3))
        }
        for _ in 0..<2 {
            var row = [Double](repeating: 0, count: n)
            row[rng.int(2, n - 1)] = (rng.int(0, 1) == 0 ? 1 : -1) * scale / Double(rng.int(1, 3))
            add(row, rng.int(0, 2))
        }
        add([Double](repeating: 0, count: n), 2)
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, sense: seed % 2 == 0 ? .minimize : .maximize)
    }

    /// `min -x0 - 5e-7 x1` over `1e-20 x0 + x1 <= 1` (the reduced run of `maxIterations: 1`
    /// ends 5 tolerances off and §4.2 keeps it as near), and beside it the
    /// column x2 at cost -1 with a singleton row `2 x2 <= 4` whose dual, -0.5, the postsolve restores.
    static let nearBesideASingletonRow = denseLP(
        c: [-1, -5e-7, -1], rows: [[1e-20, 1, 0], [0, 0, 2]], rl: [-inf, -inf], ru: [1, 4], xu: [10, 10, 10])

    /// Problems whose unscaled run, at a primal tolerance of 5e-17, ends optimal with a
    /// violation of its own that is near (one rounding of a row's activity).
    static func secondWithItsOwnNearMiss() async throws -> (
        lp: CompiledLP, strategy: Simplex, second: SimplexOutcome, own: OptimalityViolation
    )? {
        var t = Tolerances()
        t.primalFeasibility = 5e-17
        let strategy = Simplex(.dual, tolerances: t)
        var wide = t
        wide.primalFeasibility *= 10
        wide.dualFeasibility *= 10
        for seed in 0..<400 {
            var rng = ProbeSplitMix(UInt64(seed) &+ 9_000)
            let a = rng.u(0.1, 1), b = rng.u(0.1, 1), e = rng.u(0.1, 1), f = -rng.u(0.1, 1)
            let lp = denseLP(
                c: [1, 2, 1], rows: [[a, b, 0], [e, f, 0], [0, 0, 1]], rl: [rng.u(0.3, 0.9), rng.u(0.01, 0.05), 0.5],
                ru: [inf, inf, inf])
            let second = try await unscaledRun(strategy, lp, from: .none)
            guard case .optimal = second.status,
                let own = lp.optimalityViolation(
                    x: second.x, y: second.y, d: second.d, status: second.basis.status, tolerances: t),
                lp.optimalityViolation(
                    x: second.x, y: second.y, d: second.d, status: second.basis.status, tolerances: wide) == nil
            else { continue }
            return (lp, strategy, second, own)
        }
        return nil
    }

    static func record(_ s: SimplexOutcome, y: [Double], d: [Double], on lp: CompiledLP) -> SimplexAnalysis {
        SimplexAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: lp.objective(at: s.x), bound: lp.objective(at: s.x), primal: s.x, dual: y,
                reducedCosts: d, seconds: 0, warnings: []),
            method: .dual, basis: s.basis, iterations: s.iterations, phase1Iterations: 0, refactorizations: 0,
            degeneracy: 0, primalRay: nil, dualRay: nil)
    }
}

@Suite struct ReviewDEF01Step4FindingTests {
    typealias R = ReviewDEF01Step4

    /// §4.2: "No answer comes back as `optimal` with a violation beyond the limit" (ten times
    /// the tolerances). The repair hands the table `firstIsNear: true` whatever the measure
    /// found: a first answer about 1e8 tolerances off is returned `.optimal` when the second
    /// solve ends at a limit.
    @Test func aFarPostsolvedAnswerIsNotReturnedAsOptimal() async throws {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let (_, pre, _, turned) = try await CertifiedPostsolveTests.turnedAnswer(basis: Basis.allLogical(for: lp))
        let answer = try await R.repair(Simplex(.dual, maxIterations: 1), turned, pre: pre, on: lp)
        let left = Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default)
        #expect(answer.status != .optimal, "returned optimal with \(String(describing: left))")
    }

    /// The same constant, the other cell of the table: the second answer is optimal and near
    /// (off by one rounding at a tight tolerance), the first is far. §4.2 returns the second;
    /// the repair returns the first.
    @Test func aNearSecondAnswerReplacesAFarFirstOne() async throws {
        let found = try await R.secondWithItsOwnNearMiss()
        #expect(found != nil, "no such problem in the search")
        guard let (lp, strategy, second, own) = found else { return }
        let y = second.y.map { -$0 }
        let first = R.record(second, y: y, d: lp.reducedCosts(forDuals: y), on: lp)
        let pre = Presolve.run(lp, tolerances: strategy.tolerances, mode: .full)
        let answer = try await R.repair(strategy, first, pre: pre, on: lp)
        let left = Simplex.postsolveViolation(of: answer, on: lp, tolerances: strategy.tolerances)
        #expect(answer.postsolveRepairs == 1)
        #expect(
            (left?.dual ?? 0) <= 1e-6,
            "the second answer misses by \(own), the first by \(String(describing: answer.postsolveViolation)); returned: \(String(describing: left))")
    }

    /// A reduced answer that is near by 5 tolerances excuses whatever the postsolve does: a
    /// restored dual of the wrong sign by 0.5 is measured, and is neither repaired nor said.
    /// The whole solve, with the fault hook of step 5.
    @Test func aNearReducedAnswerDoesNotExcuseAWrongPostsolve() async throws {
        let lp = R.nearBesideASingletonRow
        let count = Presolve.run(lp, tolerances: .default, mode: .full).stepCount
        var seen = 0
        for k in 0..<count {
            var strategy = Simplex(.dual, maxIterations: 1)
            strategy.presolveOptions.postsolveFault = .flipDual(step: k)
            let answer = try await strategy.solve(lp)
            guard answer.status == .optimal, let v = answer.postsolveViolation, Swift.max(v.dual, v.complementarity) > 0.1 else { continue }
            seen += 1
            #expect(answer.postsolveRepairs == 1, "step \(k) of \(count): \(v), \(answer.postsolveRepairs) repairs, \(answer.defenses), \(answer.warnings)")
        }
        #expect(seen > 0, "no step of \(count) gives the violation")
    }

    /// The question "did the reduced answer hold" reads all four parts of the measure, §4.2
    /// reads two. A reduced answer whose basis is one short is not repaired, and nothing was
    /// said about it before: the violation leaves in silence.
    @Test func aReducedBasisThatIsShortIsNotPassedInSilence() async throws {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        var run = try await R.unscaledRun(Simplex(.dual), pre.reduced, from: .none)
        let basic = run.basis.status.firstIndex(of: .basic) ?? 0
        run.basis.status[basic] = .atLower
        run.basis.basic.removeAll { Int($0) == basic }
        let analysis = Simplex.postsolved(run, presolve: pre, original: lp, seconds: 0, warnings: [])
        let answer = try await R.repair(Simplex(.dual), analysis, reducedRun: run, pre: pre, on: lp)
        #expect(answer.postsolveViolation != nil)
        #expect(
            answer.postsolveRepairs == 1 || !answer.warnings.isEmpty,
            "\(String(describing: answer.postsolveViolation)), \(answer.status), no repair, no warning, no event")
    }

    /// §4.2: "the warnings of both engines, the first run's first; the table's own warning
    /// comes after them". The repair's warning stands before both.
    @Test func theRepairsWarningComesAfterTheEngines() async throws {
        let (lp, pre, _, turned) = try await CertifiedPostsolveTests.turnedAnswer()
        var run = try await R.unscaledRun(Simplex(.dual), pre.reduced, from: .none)
        run.warnings = ["a warning of the reduced run"]
        let answer = try await R.repair(Simplex(.dual), turned, reducedRun: run, pre: pre, on: lp)
        let own = answer.warnings.firstIndex { $0.contains("solved again without presolve") } ?? -1
        let engine = answer.warnings.firstIndex(of: "a warning of the reduced run") ?? Int.max
        #expect(own > engine, "\(answer.warnings)")
    }

    /// "-1 basic entries beyond one per row".
    @Test func aShortBasisIsSaidInWords() {
        let text = Simplex.described(OptimalityViolation(basicCount: -1))
        #expect(!text.contains("-1 basic entries beyond"), "\(text)")
    }
}

@Suite struct ReviewDEF01Step4ConfirmationTests {
    typealias R = ReviewDEF01Step4

    /// Every step of 60 small LPs of every row and column class turned in turn, both
    /// methods: where the turned answer violates, one second solve, and the answer holds and
    /// has the optimum of the solve without presolve; where it does not, nothing runs.
    @Test func everyTurnedStepOfTheSmallFamilyIsRepaired() async throws {
        var repaired = 0, silent = 0, clean = 0, other = 0
        for seed in 0..<60 {
            let lp = R.small(UInt64(seed))
            for method in [Simplex.Method.dual, .primal] {
                let plain = try await Simplex(method, presolve: false).solve(lp)
                let answer = try await Simplex(method).solve(lp)
                #expect(answer.status == plain.status, "seed \(seed) \(method): \(answer.status), \(plain.status)")
                #expect(answer.postsolveRepairs == 0 && answer.defenses.isEmpty, "seed \(seed) \(method): \(String(describing: answer.postsolveViolation))")
                guard plain.status == .optimal, answer.postsolveChecks == 1 else { other += 1; continue }
                clean += 1
                let optimum = plain.objectiveValue ?? .nan
                #expect(Swift.abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-7 * Swift.max(1, Swift.abs(optimum)), "seed \(seed) \(method)")
                for k in 0..<Presolve.run(lp, tolerances: .default, mode: .full).stepCount {
                    var strategy = Simplex(method)
                    strategy.presolveOptions.postsolveFault = .flipDual(step: k)
                    let bad = try await strategy.solve(lp)
                    let name = "seed \(seed) \(method) step \(k)"
                    #expect(bad.status == .optimal && R.holds(bad, on: lp), "\(name): \(bad.status), \(bad.warnings)")
                    #expect(Swift.abs((bad.objectiveValue ?? .nan) - optimum) <= 1e-7 * Swift.max(1, Swift.abs(optimum)), "\(name)")
                    #expect((bad.postsolveViolation != nil) == (bad.postsolveRepairs == 1), "\(name)")
                    #expect(bad.defenses.count == bad.postsolveRepairs, "\(name): \(bad.defenses)")
                    if bad.postsolveRepairs == 1 { repaired += 1 } else { silent += 1 }
                }
            }
        }
        print("REVIEW4 small family: \(clean) clean, \(other) not measured, \(repaired) turned and repaired, \(silent) turned without a violation")
        #expect(clean >= 60 && repaired >= 30)
    }

    /// Without a fault: singleton rows with large coefficients, whose removal turns a miss of
    /// a column bound within the tolerance into a miss of the row beyond it, were the engine's
    /// refinement not to remove it (measured: 0 repairs in 24 solves). The answer of
    /// the default solve has the status of the one without presolve and holds.
    @Test func aBoundMissThatTheRowEnlargesIsAnsweredRight() async throws {
        var repairs = 0
        for a in [1.0, 1e2, 1e4, 1e6] {
            for delta in [3e-8, 9e-8, 2e-7] {
                for method in [Simplex.Method.dual, .primal] {
                    let lp = denseLP(
                        c: [0, 1, 1], rows: [[a, 0, 0], [1, 1, 0], [1, 1, 1]], rl: [-inf, 1e-4 + delta, 1e-4 + delta],
                        ru: [a * 1e-4, inf, 3], xu: [5, 5, 5])
                    let answer = try await Simplex(method).solve(lp)
                    let plain = try await Simplex(method, presolve: false).solve(lp)
                    #expect(answer.status == plain.status)
                    #expect(answer.status == .optimal && R.holds(answer, on: lp), "a=\(a) delta=\(delta) \(method)")
                    repairs += answer.postsolveRepairs
                }
            }
        }
        #expect(repairs == 0)
    }

    /// Without a fault: a singleton row that crosses its column's bound by less than the
    /// tolerance; presolve collapses the bounds to one value and solves the model alone.
    /// The value is within the tolerance of the bound and on the row: clean, 0 repairs, the
    /// status of the solve without presolve.
    @Test func aCollapsedCrossingEndsAsWithoutPresolve() async throws {
        for a in [1.0, 1e2, 1e4, 1e6] {
            for delta in [3e-10, 3e-8, 9e-8] {
                for upper in [1e-4, 1.0] {
                    let lp = denseLP(c: [1, 1], rows: [[a, 0], [1, 1]], rl: [a * (upper + delta), 0], ru: [inf, 3], xu: [upper, 5])
                    let answer = try await Simplex(.dual).solve(lp)
                    let plain = try await Simplex(.dual, presolve: false).solve(lp)
                    #expect(answer.status == plain.status, "a=\(a) delta=\(delta) u=\(upper): \(answer.status), \(plain.status)")
                    #expect(answer.postsolveRepairs == 0, "a=\(a) delta=\(delta) u=\(upper): \(String(describing: answer.postsolveViolation))")
                }
            }
        }
    }

    /// Without a fault, 150 small LPs with singleton rows of coefficient 1e5: how many are
    /// repaired; every answer holds and agrees with the solve without presolve.
    @Test func largeSingletonRowsAreAnsweredAsWithoutPresolve() async throws {
        var repairs = 0, solved = 0
        for seed in 1_000..<1_150 {
            let lp = R.small(UInt64(seed), scale: 1e5)
            let answer = try await Simplex(.dual).solve(lp)
            let plain = try await Simplex(.dual, presolve: false).solve(lp)
            #expect(answer.status == plain.status, "seed \(seed): \(answer.status), \(plain.status)")
            guard plain.status == .optimal else { continue }
            solved += 1
            repairs += answer.postsolveRepairs
            let optimum = plain.objectiveValue ?? .nan
            #expect(Swift.abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-6 * Swift.max(1, Swift.abs(optimum)), "seed \(seed)")
        }
        print("REVIEW4 large singleton rows: \(solved) optimal, \(repairs) repaired")
        #expect(solved >= 100 && repairs == 0)
    }

    /// "from `.basis(expanded)`": the basis of the turned answer is optimal, so the second
    /// solve makes no iteration and the counts are the first solve's.
    @Test func theSecondSolveStartsFromTheExpandedBasis() async throws {
        for member in PresolveRoundTripTests.plantedFamily(count: 6).members {
            let lp = member.planted.lp
            let clean = try await Simplex(.dual).solve(lp)
            guard clean.status == .optimal, clean.postsolveChecks == 1 else { continue }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            let answer = try await R.repair(Simplex(.dual), R.turned(clean, on: lp), pre: pre, on: lp)
            #expect(answer.postsolveRepairs == 1 && R.holds(answer, on: lp), "seed \(member.seed)")
            #expect(answer.iterations == clean.iterations, "seed \(member.seed): \(answer.iterations), \(clean.iterations)")
        }
    }

    /// The second solve runs under the deadline of the solve: one that has passed stops it,
    /// and the first answer comes back with its values and says so.
    @Test func aPassedDeadlineStopsTheSecondSolve() async throws {
        let (lp, pre, _, turned) = try await CertifiedPostsolveTests.turnedAnswer()
        let answer = try await R.repair(Simplex(.dual), turned, pre: pre, on: lp, deadline: .after(seconds: 0))
        #expect(answer.dual == turned.dual && answer.primal == turned.primal && answer.postsolveRepairs == 1)
        #expect(answer.warnings.contains { $0.contains("on a stop signal") }, "\(answer.warnings)")
    }

    /// A near first answer is kept beside an optimal second one with a violation of its own.
    @Test func aNearFirstAnswerIsKeptBesideASecondThatViolates() async throws {
        let found = try await R.secondWithItsOwnNearMiss()
        #expect(found != nil)
        guard let (lp, strategy, second, _) = found else { return }
        guard let j = second.basis.status.firstIndex(where: { $0 == .atLower }) else { return }
        var d = second.d
        d[j] = -9e-7
        var first = R.record(second, y: second.y, d: d, on: lp)
        first = R.answer(like: first, y: second.y, d: d, on: lp)
        let pre = Presolve.run(lp, tolerances: strategy.tolerances, mode: .full)
        let answer = try await R.repair(strategy, first, pre: pre, on: lp)
        #expect(answer.postsolveRepairs == 1 && answer.status == .optimal)
        #expect(answer.reducedCosts == d, "the second answer came back")
        #expect(answer.warnings.contains { $0.contains("of its own") }, "\(answer.warnings)")
    }

    /// A basis with one basic entry too few or too many starts the second solve all the same.
    @Test func aBasisOfTheWrongSizeIsRepaired() async throws {
        let (lp, pre, clean, _) = try await CertifiedPostsolveTests.turnedAnswer()
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let y = (clean.dual ?? []).map { flip * $0 }, d = (clean.reducedCosts ?? []).map { flip * $0 }
        for extra in [-1, 1] {
            var basis = clean.basis
            if extra < 0 {
                let j = basis.status.firstIndex(of: .basic) ?? 0
                basis.status[j] = .atLower
                basis.basic.removeAll { Int($0) == j }
            } else {
                let j = basis.status.firstIndex { $0 != .basic } ?? 0
                basis.status[j] = .basic
                basis.basic.append(Int32(j))
            }
            let answer = try await R.repair(Simplex(.dual), R.answer(like: clean, y: y, d: d, basis: basis, on: lp), pre: pre, on: lp)
            #expect(answer.postsolveViolation?.basicCount == extra)
            #expect(answer.postsolveRepairs == 1 && R.holds(answer, on: lp), "\(extra): \(answer.status), \(answer.warnings)")
            #expect(Swift.abs((answer.objectiveValue ?? .nan) - (clean.objectiveValue ?? .nan)) <= 1e-7 * Swift.max(1, Swift.abs(clean.objectiveValue ?? 0)))
        }
    }

    /// Every rule has a name, and no two the same.
    @Test func everyRuleHasAName() {
        let names = Presolve.Options.Rules.names
        #expect(Set(names.map(\.name)).count == names.count && Set(names.map(\.rule.rawValue)).count == names.count)
        #expect(names.allSatisfy { $0.rule.rawValue.nonzeroBitCount == 1 })
        let all = names.reduce(into: Presolve.Options.Rules()) { $0.formUnion($1.rule) }
        #expect(Presolve.Options.Rules.v01.isSubset(of: all) && Presolve.Options().rules.isSubset(of: all))
    }
}
