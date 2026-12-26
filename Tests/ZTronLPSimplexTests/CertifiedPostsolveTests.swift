// DEF-01 (specification v0.2 §13.1, defense D1): the certified postsolve. An answer that went
// through the presolve's postsolve is measured on the problem as given, and one that does
// not hold there is solved again.
// Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct CertifiedPostsolveTests {
    /// `Simplex.unscaledViolation` as it stood before step DEF-01.1 moved its measure to
    /// `CompiledLP.optimalityViolation`, kept word for word: the reference of
    /// `theMovedMeasureAgrees`.
    static func measureBeforeTheMove(
        of outcome: SimplexOutcome, on lp: CompiledLP, tolerances: Tolerances
    ) -> Simplex.UnscaledViolation? {
        let n = lp.n
        let m = lp.m
        let x = outcome.x
        let y = outcome.y
        let d = outcome.d
        let status = outcome.basis.status
        guard x.count == n, y.count == m, d.count == n + m, status.count == n + m else { return nil }
        guard x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite), d.allSatisfy(\.isFinite) else {
            return Simplex.UnscaledViolation(primal: .infinity, dual: .infinity)
        }
        var worstPrimal = 0.0
        var worstDual = 0.0
        func note(_ excess: Double, limit: Double, into worst: inout Double) {
            if excess <= limit { return }
            worst = Swift.max(worst, excess.isNaN ? .infinity : excess)
        }
        func wrongSign(_ reducedCost: Double, _ status: BasisStatus) -> Double {
            switch status {
            case .atLower: return -reducedCost
            case .atUpper: return reducedCost
            case .free: return Swift.abs(reducedCost)
            case .basic, .fixed: return 0
            }
        }
        let a = lp.a
        var activity = [Double](repeating: 0, count: m)
        var rowTerms = [Double](repeating: 0, count: m)
        for j in 0..<n {
            var terms = Swift.abs(lp.c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(a.values[p] * y[i])
            }
            note(
                Swift.max(lp.xl[j] - x[j], x[j] - lp.xu[j]),
                limit: tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])), into: &worstPrimal)
            note(wrongSign(d[j], status[j]), limit: tolerances.dualFeasibility * Swift.max(1, terms), into: &worstDual)
        }
        for i in 0..<m {
            note(
                Swift.max(lp.rl[i] - activity[i], activity[i] - lp.ru[i]),
                limit: tolerances.primalFeasibility * Swift.max(1, rowTerms[i]), into: &worstPrimal)
            note(
                wrongSign(d[n + i], status[n + i]),
                limit: tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i])), into: &worstDual)
        }
        guard worstPrimal > 0 || worstDual > 0 else { return nil }
        return Simplex.UnscaledViolation(primal: worstPrimal, dual: worstDual)
    }

    /// The outcome of an engine's run on `lp` as it is: no presolve.
    static func engineOutcome(_ lp: CompiledLP) async throws -> SimplexOutcome {
        var engine = Simplex(.dual, presolve: false).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        return try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// The limits of the primal and the dual measure: a column at either bound, a row at either
    /// side, and the reduced cost of a column or a row under each status with a sign rule.
    enum Limit: CaseIterable {
        case columnLower, columnUpper, rowLower, rowUpper
        case columnAtLower, columnAtUpper, columnFree, rowAtLower, rowAtUpper, rowFree
    }

    /// An answer of the engine and its problem, one quantity of which is put to `share` of
    /// the limit `limit`, on its wrong side: at a share above 1 it violates. A bound is moved,
    /// not the point, so that one quantity changes and no other. `largest` takes the column
    /// or row whose limit has the largest relative part, else the one with the smallest.
    struct AnswerAtALimit {
        var lp: CompiledLP
        var outcome: SimplexOutcome

        mutating func put(_ limit: Limit, at share: Double, largest: Bool) {
            let (n, m) = (lp.n, lp.m)
            let x = outcome.x
            let y = outcome.y
            var activity = [Double](repeating: 0, count: m)
            var rowTerms = [Double](repeating: 0, count: m)
            var columnTerms = lp.c.map { Swift.abs($0) }
            for j in 0..<n {
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                    let i = Int(lp.a.rowIndex[p])
                    activity[i] += lp.a.values[p] * x[j]
                    rowTerms[i] += Swift.abs(lp.a.values[p] * x[j])
                    columnTerms[j] += Swift.abs(lp.a.values[p] * y[i])
                }
            }
            /// The index of the smallest `size`, or of the largest one beside `part`, a
            /// number that a wrong limit could be taken from.
            func pick(_ size: [Double], beside part: [Double]? = nil) -> Int {
                guard largest else { return size.indices.min { size[$0] < size[$1] } ?? 0 }
                let ratio = size.indices.map { size[$0] / Swift.max(1, Swift.abs(part?[$0] ?? 1)) }
                return ratio.indices.max { ratio[$0] < ratio[$1] } ?? 0
            }
            var (xl, xu, rl, ru) = (lp.xl, lp.xu, lp.rl, lp.ru)
            switch limit {
            case .columnLower, .columnUpper:
                let j = pick(x.map { Swift.abs($0) })
                let off = share * 1e-7 * Swift.max(1, Swift.abs(x[j]))
                if limit == .columnLower { xl[j] = x[j] + off } else { xu[j] = x[j] - off }
            case .rowLower, .rowUpper:
                let i = pick(rowTerms, beside: activity)
                let off = share * 1e-7 * Swift.max(1, rowTerms[i])
                if limit == .rowLower { rl[i] = activity[i] + off } else { ru[i] = activity[i] - off }
            case .columnAtLower, .columnAtUpper, .columnFree:
                let j = pick(columnTerms, beside: lp.c)
                let off = share * 1e-7 * Swift.max(1, columnTerms[j])
                outcome.d[j] = limit == .columnAtUpper ? off : -off
                outcome.basis.status[j] = limit == .columnAtLower ? .atLower : limit == .columnAtUpper ? .atUpper : .free
            case .rowAtLower, .rowAtUpper, .rowFree:
                let i = pick(y.map { Swift.abs($0) })
                let off = share * 1e-7 * Swift.max(1, Swift.abs(y[i]))
                outcome.d[n + i] = limit == .rowAtUpper ? off : -off
                outcome.basis.status[n + i] = limit == .rowAtLower ? .atLower : limit == .rowAtUpper ? .atUpper : .free
            }
            lp = CompiledLP(
                a: lp.a, c: lp.c, c0: lp.c0, sense: lp.sense, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: lp.integerColumns, names: lp.names, scaling: nil, transpose: lp.aT)
        }
    }

    /// The 80 answers `theMovedMeasureAgrees` compares, four for each of 20 planted LPs: the
    /// answer as solved, and three with one quantity at 1.5 times its limit, where the
    /// relative part is small, and another at 0.7 of its own, where it is large. Each kind of
    /// `Limit` is six times the one and six times the other. A measure without one of its
    /// parts loses the violation, and one with too small a limit finds a second, larger one.
    static func answersNearEveryLimit() async throws -> [(name: String, answer: AnswerAtALimit)] {
        var answers: [(name: String, answer: AnswerAtALimit)] = []
        let limits = Limit.allCases
        var next = 0
        let family = PresolveRoundTripTests.plantedFamily(count: 20)
        #expect(family.members.count == 20)
        for member in family.members {
            let solved = AnswerAtALimit(lp: member.planted.lp, outcome: try await engineOutcome(member.planted.lp))
            #expect(solved.outcome.status == .optimal, "seed \(member.seed): \(solved.outcome.status)")
            answers.append(("seed \(member.seed), solved", solved))
            for _ in 0..<3 {
                let beyond = limits[next % limits.count]
                let within = limits[(next + 1 + next / limits.count) % limits.count]
                var answer = solved
                answer.put(within, at: 0.7, largest: true)
                answer.put(beyond, at: 1.5, largest: false)
                answers.append(("seed \(member.seed), \(beyond) beyond, \(within) within", answer))
                next += 1
            }
        }
        return answers
    }

    /// DEF-01.1. On 80 answers of 20 LPs, 60 of them with a violation just beyond a limit of
    /// the measure (`answersNearEveryLimit`), `CompiledLP.optimalityViolation` and
    /// `Simplex.unscaledViolation`, which forwards to it, return the same primal and dual
    /// values, and they are the values of the measure before the move. (The answers of the
    /// step were the solved ones with every value moved by 0.25 and every reduced cost turned:
    /// step 1's review showed that 11 of 14 flaws of the measure passed them.)
    @Test func theMovedMeasureAgrees() async throws {
        var compared = 0
        var violated = 0
        for (name, near) in try await Self.answersNearEveryLimit() {
            let lp = near.lp
            let answer = near.outcome
            let reference = Self.measureBeforeTheMove(of: answer, on: lp, tolerances: .default)
            let moved = lp.optimalityViolation(
                x: answer.x, y: answer.y, d: answer.d, status: answer.basis.status, tolerances: .default)
            let forwarded = Simplex.unscaledViolation(of: answer, on: lp, tolerances: .default)
            #expect(
                (moved?.primal ?? 0) == (reference?.primal ?? 0) && (moved?.dual ?? 0) == (reference?.dual ?? 0),
                "\(name): moved \(String(describing: moved)), before \(String(describing: reference))")
            #expect(
                forwarded == reference,
                "\(name): forwarded \(String(describing: forwarded)), before \(String(describing: reference))")
            compared += 1
            if reference != nil { violated += 1 }
        }
        #expect(compared == 80)
        #expect(violated >= 40, "only \(violated) of the 80 answers violate something: the values compared are mostly nil")
    }

    /// min x₀  s.t.  x₀ + x₁ ≥ 1,  0 ≤ x₀, x₁ ≤ 2. An optimum is (0, 1) with the dual 0 and the
    /// reduced costs (1, 0): x₀ nonbasic at its lower bound, x₁ basic, the row's logical
    /// nonbasic at the row's lower bound (activity 1) with the dual 0.
    static let twoColumns = denseLP(c: [1, 0], rows: [[1, 1]], rl: [1], ru: [.infinity], xl: [0, 0], xu: [2, 2])
    static let twoColumnsBasis: [BasisStatus] = [.atLower, .basic, .atLower]

    /// The measure of `twoColumns` at the default tolerances.
    static func measured(
        x: [Double], y: [Double] = [0], d: [Double], status: [BasisStatus] = twoColumnsBasis
    ) -> OptimalityViolation? {
        twoColumns.optimalityViolation(x: x, y: y, d: d, status: status, tolerances: .default)
    }

    /// DEF-01.2, the first basis test of §13.1: `basicCount` is the number of `.basic`
    /// entries minus m. One entry too few is −1, one too many +1, and nothing else is
    /// reported for them; `Simplex.unscaledViolation` does not read the count.
    @Test func aBasisWithTooFewBasicEntriesIsCaught() async throws {
        #expect(Self.measured(x: [0, 1], d: [1, 0, 0]) == nil, "the optimum itself is reported")
        let short = Self.measured(x: [0, 1], d: [1, 0, 0], status: [.atLower, .atLower, .atLower])
        #expect(short == OptimalityViolation(primal: 0, dual: 0, complementarity: 0, basicCount: -1))
        // x₀ basic at the value 0, which is its lower bound, the bound its reduced cost names.
        let long = Self.measured(x: [0, 1], d: [1, 0, 0], status: [.basic, .basic, .atLower])
        #expect(long == OptimalityViolation(primal: 0, dual: 0, complementarity: 0, basicCount: 1))
        // The count beside values that are not finite.
        let lost = Self.measured(x: [.nan, 1], d: [1, 0, 0], status: [.atLower, .atLower, .atLower])
        #expect(lost?.basicCount == -1 && lost?.primal == .infinity && lost?.complementarity == .infinity)
        // The scaled run's question is the one it was: a basis of the wrong size alone is
        // not its business.
        var outcome = try await Self.engineOutcome(Self.twoColumns)
        #expect(outcome.status == .optimal)
        var status = outcome.basis.status
        if let basic = status.firstIndex(of: .basic) { status[basic] = outcome.x[1] == 0 ? .atLower : .fixed }
        outcome.basis = Basis(status: status, basic: [])
        let measured = Self.twoColumns.optimalityViolation(
            x: outcome.x, y: outcome.y, d: outcome.d, status: status, tolerances: .default)
        #expect(measured?.basicCount == -1)
        #expect(Simplex.unscaledViolation(of: outcome, on: Self.twoColumns, tolerances: .default) == nil)
    }

    /// DEF-01.2, the second basis test of §13.1: `complementarity` is the largest reduced
    /// cost beyond the dual tolerance on a column or row that is not at the bound its sign
    /// names. A nonbasic column moved 0.5 inside its bounds with d = 1 reports 1.
    @Test func aReducedCostOffItsBoundIsCaught() {
        // The row's case: x₀ moved 0.5 inside [0, 2]; the row holds (activity 1.5) with dual 0.
        let moved = Self.measured(x: [0.5, 1], d: [1, 0, 0])
        #expect(moved == OptimalityViolation(primal: 0, dual: 0, complementarity: 1, basicCount: 0))
        // The other sign names the upper bound: at it nothing, 0.5 below it the reduced cost.
        let upper: [BasisStatus] = [.atUpper, .basic, .atLower]
        #expect(Self.measured(x: [2, 1], d: [-1, 0, 0], status: upper) == nil)
        #expect(
            Self.measured(x: [1.5, 1], d: [-1, 0, 0], status: upper)
                == OptimalityViolation(primal: 0, dual: 0, complementarity: 1, basicCount: 0))
        // A basic column is asked too: its status has no sign rule, its value has a place.
        #expect(
            Self.measured(x: [0, 1], d: [1, 0.25, 0])
                == OptimalityViolation(primal: 0, dual: 0, complementarity: 0.25, basicCount: 0))
        // A row: the dual 0.5 names the row's lower bound 1, and the activity is 1.5.
        #expect(
            Self.measured(x: [0.5, 1], y: [0.5], d: [0, 0, 0.5])
                == OptimalityViolation(primal: 0, dual: 0, complementarity: 0.5, basicCount: 0))
        // The row at that bound: nothing.
        #expect(Self.measured(x: [0, 1], y: [0.5], d: [0, 0, 0.5]) == nil)
        // A bound that is not there cannot be rested on: the row has no upper bound.
        #expect(
            Self.measured(x: [0, 1], y: [-0.5], d: [0, 0, -0.5])
                == OptimalityViolation(primal: 0, dual: 0.5, complementarity: 0.5, basicCount: 0))
        // Within the dual tolerance a reduced cost is none, and within the primal tolerance
        // of its bound a value is at it.
        #expect(Self.measured(x: [0.5, 1], d: [5e-8, 0, 0]) == nil)
        #expect(Self.measured(x: [5e-8, 1], d: [1, 0, 0]) == nil)
        // The largest is reported: x₀ and x₁ both off, 1 and 0.25.
        #expect(Self.measured(x: [0.5, 1], d: [1, 0.25, 0])?.complementarity == 1)
    }

    /// DEF-01.3. Every optimal answer that went through the postsolve is measured on the
    /// problem as given, once, and on the 60 planted instances nothing is found. The answer
    /// is the one it was: the point is, bit for bit, the reduced problem's point expanded by
    /// the presolve by hand, and the objective is that point's (to 1e-12). A solve without
    /// presolve measures nothing.
    ///
    /// Not every one of the 60 returns a postsolved answer: where presolve's record of a
    /// column that improves forever is refused, the solve answers from a second run without
    /// presolve (`Simplex.refusedPresolveRay`; seeds 15, 22, 37, 46 and 50 on 2026-12-23,
    /// with both methods). That answer was never expanded and is not measured: the count
    /// is 0 there, and 1 on every other solve.
    @Test func everyPresolvedSolveIsMeasuredOnce() async throws {
        let family = PresolveRoundTripTests.plantedFamily(count: 60)
        #expect(family.members.count == 60)
        var measured = 0
        for member in family.members {
            let lp = member.planted.lp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            #expect(!pre.isIdentityMapping, "seed \(member.seed): the presolve did nothing")
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                #expect(answer.status == .optimal, "seed \(member.seed), \(method): \(answer.status)")
                #expect(
                    answer.postsolveViolation == nil,
                    "seed \(member.seed), \(method): \(String(describing: answer.postsolveViolation))")
                if answer.warnings.contains(Simplex.refusedPresolveRay) {
                    #expect(
                        answer.postsolveChecks == 0,
                        "seed \(member.seed), \(method): an answer that was not expanded was measured")
                    continue
                }
                #expect(
                    answer.postsolveChecks == 1,
                    "seed \(member.seed), \(method): measured \(answer.postsolveChecks) times; warnings \(answer.warnings)")
                measured += answer.postsolveChecks
                let inner = try await Simplex(method, presolve: false).solve(pre.reduced)
                let expanded = pre.expandPrimal(inner.primal ?? [])
                let byHand = lp.objective(at: expanded)
                let objective = answer.objectiveValue ?? .nan
                #expect(
                    Swift.abs(objective - byHand) <= 1e-12 * Swift.max(1, Swift.abs(byHand)),
                    "seed \(member.seed), \(method): objective \(objective), by hand \(byHand)")
                let apart = zip(answer.primal ?? [], expanded).map { Swift.abs($0 - $1) }.max() ?? .nan
                #expect(
                    answer.primal == expanded,
                    "seed \(member.seed), \(method): the point changed by \(apart); warnings \(answer.warnings)")
            }
            let plain = try await Simplex(.dual, presolve: false).solve(lp)
            #expect(plain.status == .optimal)
            #expect(plain.postsolveChecks == 0 && plain.postsolveViolation == nil, "seed \(member.seed): measured without presolve")
        }
        #expect(measured >= 100, "only \(measured) of the 120 solves returned a postsolved answer")
    }

    /// DEF-01.4. A clean run repairs nothing: on the 60 planted instances and the 13 netlib
    /// instances, with both methods, no defense event is recorded and no second solve runs.
    @Test func aCleanRunRepairsNothing() async throws {
        var solves = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(member.planted.lp)
                #expect(answer.status == .optimal, "seed \(member.seed), \(method): \(answer.status)")
                #expect(answer.defenses.isEmpty, "seed \(member.seed), \(method): \(answer.defenses)")
                #expect(answer.postsolveRepairs == 0, "seed \(member.seed), \(method): a second solve ran")
                solves += 1
            }
        }
        for instance in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(instance.name)
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                #expect(answer.status == .optimal, "\(instance.name), \(method): \(answer.status)")
                #expect(answer.postsolveChecks == 1, "\(instance.name), \(method): not measured")
                #expect(answer.defenses.isEmpty, "\(instance.name), \(method): \(answer.defenses)")
                #expect(answer.postsolveRepairs == 0, "\(instance.name), \(method): a second solve ran")
                solves += 1
            }
        }
        #expect(solves == 146)
    }

    /// The first planted instance with its presolve, its presolved answer, and that answer
    /// with the duals turned: the reduced costs are those of the turned duals, the point and
    /// the basis are the answer's. What a postsolve with a sign error in its duals returns.
    /// `basis`, where given, replaces the basis too.
    static func turnedAnswer(basis: Basis? = nil) async throws -> (
        lp: CompiledLP, pre: Presolve, clean: SimplexAnalysis, turned: SimplexAnalysis
    ) {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let clean = try await Simplex(.dual).solve(lp)
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let y = (clean.dual ?? []).map { -flip * $0 }
        let d = lp.reducedCosts(forDuals: y)
        var base = clean.base
        base.dual = y.map { flip * $0 }
        base.reducedCosts = d.map { flip * $0 }
        let turned = SimplexAnalysis(
            base: base, method: clean.method, basis: basis ?? clean.basis, iterations: clean.iterations,
            phase1Iterations: clean.phase1Iterations, refactorizations: clean.refactorizations,
            degeneracy: clean.degeneracy, primalRay: nil, dualRay: nil)
        return (lp, pre, clean, turned)
    }

    /// DEF-01.4, the repair. A postsolved answer with turned duals does not hold; the problem
    /// as given is solved again without presolve from its basis, that run's optimum holds
    /// and is returned, with one `.postsolveRepaired` event that names the rules that fired,
    /// one warning, and the count of one second solve.
    @Test func aWrongPostsolvedAnswerIsSolvedAgain() async throws {
        let (lp, pre, clean, turned) = try await Self.turnedAnswer()
        #expect(clean.status == .optimal && clean.postsolveChecks == 1 && clean.postsolveViolation == nil)
        let wrong = Simplex.postsolveViolation(of: turned, on: lp, tolerances: .default)
        #expect(wrong != nil, "the turned duals violate nothing")
        let answer = try await Simplex(.dual).certifiedAfterPostsolve(
            turned, reducedRun: nil, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: .none, warnings: ["a warning of the solve"])
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 1, "\(answer.postsolveChecks), \(answer.postsolveRepairs)")
        #expect(answer.postsolveViolation == wrong, "\(String(describing: answer.postsolveViolation))")
        #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "the answer returned does not hold")
        let objective = answer.objectiveValue ?? .nan
        let expected = clean.objectiveValue ?? .nan
        #expect(Swift.abs(objective - expected) <= 1e-9 * Swift.max(1, Swift.abs(expected)), "\(objective), \(expected)")
        #expect(answer.dual != turned.dual, "the turned duals came back")
        #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(answer.defenses)")
        #expect(answer.defenses.first?.detail.contains(pre.statistics.firedRules) == true, "\(answer.defenses)")
        #expect(pre.statistics.firedRules != "none")
        if let wrong {
            #expect(answer.warnings.contains(Simplex.postsolveRepairedWarning(wrong)), "\(answer.warnings)")
        }
        #expect(answer.warnings.first == "a warning of the solve", "\(answer.warnings)")
    }

    /// DEF-01.4, "else the first answer with a warning". The same wrong answer with the
    /// all-logical basis, and a strategy that may make one iteration: the second solve ends
    /// at its iteration limit, and the postsolved answer comes back as it was, bit for bit,
    /// with the event, the warning that says how the second solve ended, and its count.
    @Test func aRepairThatIsNoBetterKeepsThePostsolvedAnswer() async throws {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let (_, pre, _, turned) = try await Self.turnedAnswer(basis: Basis.allLogical(for: lp))
        let wrong = Simplex.postsolveViolation(of: turned, on: lp, tolerances: .default)
        #expect(wrong != nil)
        let answer = try await Simplex(.dual, maxIterations: 1).certifiedAfterPostsolve(
            turned, reducedRun: nil, presolve: pre, on: lp, context: SolveContext(), sink: EventSink(nil),
            started: Deadline.now, deadline: .none, warnings: [])
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.primal == turned.primal && answer.dual == turned.dual && answer.reducedCosts == turned.reducedCosts)
        #expect(answer.basis.status == turned.basis.status && answer.objectiveValue == turned.objectiveValue)
        #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 1, "\(answer.postsolveChecks), \(answer.postsolveRepairs)")
        #expect(answer.postsolveViolation == wrong)
        #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(answer.defenses)")
        if let wrong {
            #expect(
                answer.warnings.contains(Simplex.postsolveKeptWarning(wrong, repairEnded: "at its iteration limit")),
                "\(answer.warnings)")
        }
        #expect(answer.iterations == turned.iterations + 1, "\(answer.iterations), \(turned.iterations)")
    }

    /// DEF-01.4, what is not the postsolve's. The reduced answer of
    /// `SecondRunRecordTests`' model misses the reduced problem by 5 tolerances and is kept
    /// as near by the table of §4.2, with its warning; expanded, it misses the problem as
    /// given by the same. Nothing is solved again for it: no event, no warning of this
    /// defense, and the violation is still on the record.
    @Test func aMissThatThePostsolveDidNotMakeIsNotRepaired() async throws {
        let lp = denseLP(c: [-1, -5e-7, 1], rows: [[1e-20, 1, 0]], rl: [-.infinity], ru: [1], xu: [10, 10, 10])
        let kept = try await Simplex(.dual, maxIterations: 1).solve(lp)
        #expect(kept.status == .optimal, "\(kept.status)")
        #expect(kept.postsolveChecks == 1 && kept.postsolveRepairs == 0, "\(kept.postsolveChecks), \(kept.postsolveRepairs)")
        #expect(kept.postsolveViolation?.dual == 5e-7, "\(String(describing: kept.postsolveViolation))")
        #expect(kept.defenses.isEmpty && kept.warnings.count == 2, "\(kept.warnings)")
    }

    /// DEF-01.5. The fault hook on a step with a dual postsolve: the solve notices, solves
    /// again and returns an optimum that holds, with one `.postsolveRepaired` event.
    ///
    /// Step 0 of every instance of the planted family is a redundant row or a relaxed side of
    /// one, which restores no dual, so the hook is put on the step that restores the largest
    /// dual: the one whose turning moves the expanded duals most. An instance counts where
    /// that moves a dual by more than 1e-6 and the turned duals are not optimal duals
    /// themselves (on a degenerate vertex they can be, and then there is nothing to repair).
    /// 30 instances.
    @Test func aFlippedDualIsRepaired() async throws {
        var repaired = 0
        var stillOptimal = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members where repaired < 30 {
            let lp = member.planted.lp
            let clean = try await Simplex(.dual).solve(lp)
            guard clean.status == .optimal, clean.postsolveChecks == 1, let x = clean.primal else { continue }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            let flip: Double = lp.sense == .maximize ? -1 : 1
            var reducedDuals: [Double] = []
            if pre.reduced.m > 0 || pre.reduced.n > 0 {
                let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                reducedDuals = (reduced.dual ?? []).map { flip * $0 }
            }
            let expanded = pre.expandDual(reducedDuals)
            var step = -1
            var largest = 1e-6
            var turned = expanded
            for k in 0..<pre.stepCount {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let y = faulty.expandDual(reducedDuals)
                let moved = zip(expanded, y).map { Swift.abs($0 - $1) }.max() ?? 0
                if moved > largest { (step, largest, turned) = (k, moved, y) }
            }
            guard step >= 0 else { continue }
            let seen = lp.optimalityViolation(
                x: x, y: turned, d: lp.reducedCosts(forDuals: turned), status: clean.basis.status, tolerances: .default)
            if seen == nil {
                stillOptimal += 1
                continue
            }

            var strategy = Simplex(.dual)
            strategy.presolveOptions.postsolveFault = .flipDual(step: step)
            let answer = try await strategy.solve(lp)
            let name = "seed \(member.seed), step \(step) of \(pre.stepCount)"
            #expect(answer.status == .optimal, "\(name): \(answer.status)")
            #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(name): \(answer.defenses)")
            #expect(answer.defenses.first?.detail.contains(pre.statistics.firedRules) == true, "\(name): \(answer.defenses)")
            #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 1, "\(name): \(answer.postsolveRepairs) second solves")
            #expect(answer.postsolveViolation == seen, "\(name): \(String(describing: answer.postsolveViolation))")
            let objective = answer.objectiveValue ?? .nan
            let expected = clean.objectiveValue ?? .nan
            #expect(Swift.abs(objective - expected) <= 1e-9 * Swift.max(1, Swift.abs(expected)), "\(name): \(objective), \(expected)")
            #expect(
                Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil,
                "\(name): the duals returned are not feasible and complementary")
            repaired += 1
        }
        #expect(repaired == 30, "\(repaired) instances with a dual postsolve; \(stillOptimal) whose turned duals are optimal too")
        print("DEF-01.5: \(repaired) repaired, \(stillOptimal) passed over because the turned duals are optimal too")
    }

    /// DEF-01.5, the hook by itself: with it off the expanded duals are the same bit for
    /// bit, and a step that restores no dual (step 0, a redundant row) turns nothing.
    @Test func theHookTurnsOnlyTheDualOfItsStep() async throws {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        var asked = Presolve.Options()
        asked.postsolveFault = .flipDual(step: 0)
        let hooked = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
        #expect(hooked.postsolveFault == .flipDual(step: 0) && pre.postsolveFault == nil)
        #expect(hooked.reduced == pre.reduced && hooked.statistics == pre.statistics && hooked.stepCount == pre.stepCount)
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
        let y = (reduced.dual ?? []).map { flip * $0 }
        let expanded = pre.expandDual(y)
        #expect(hooked.expandDual(y) == expanded, "step 0 restores no dual and was turned")
        var turnedRows = 0
        for k in 0..<pre.stepCount {
            var faulty = pre
            faulty.postsolveFault = .flipDual(step: k)
            let turned = faulty.expandDual(y)
            if turned != expanded { turnedRows += 1 }
            #expect(faulty.expandDual(y, objective: false) == pre.expandDual(y, objective: false), "step \(k): a ray was turned")
        }
        #expect(turnedRows >= 1, "no step of \(pre.stepCount) turns a dual")
    }

    /// Two problems, entry for entry.
    static func expectSame(_ a: CompiledLP, _ b: CompiledLP, _ name: String) {
        #expect(a.m == b.m && a.n == b.n, "\(name): \(a.m) x \(a.n), \(b.m) x \(b.n)")
        #expect(a.a == b.a, "\(name): the matrix")
        #expect(a.c == b.c && a.c0 == b.c0 && a.sense == b.sense, "\(name): the costs")
        #expect(a.xl == b.xl && a.xu == b.xu, "\(name): the column bounds")
        #expect(a.rl == b.rl && a.ru == b.ru, "\(name): the row bounds")
        #expect(a.integerColumns == b.integerColumns && a.names == b.names, "\(name): the integer columns, the names")
    }

    /// DEF-01.7. A run that keeps its snapshots is the same run, and the snapshots rebuild
    /// the problems between the steps: before step 0 the original, after the last step the
    /// reduced problem, entry for entry, on 20 planted instances. In between, three problems
    /// per instance (before step 1, the middle one, the last one) have the optimum of the
    /// original; an instance on which presolve records a column that improves forever is
    /// left out of that (its reduced problem is not claimed to have the optimum).
    @Test func snapshotsRebuildTheIntermediateProblems() async throws {
        var asked = Presolve.Options()
        asked.keepsSnapshots = true
        var rebuilt = 0
        var solved = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 20).members {
            let lp = member.planted.lp
            let name = "seed \(member.seed)"
            let plain = Presolve.run(lp, tolerances: .default, mode: .full)
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
            #expect(plain.snapshots == nil && plain.problem(beforeStep: 0) == nil, "\(name): snapshots without the option")
            #expect(pre.reduced == plain.reduced && pre.statistics == plain.statistics && pre.stepCount == plain.stepCount, "\(name): another run")
            #expect(pre.snapshots?.count == pre.stepCount + 1, "\(name): \(String(describing: pre.snapshots?.count)) snapshots for \(pre.stepCount) steps")
            #expect(pre.problem(beforeStep: -1) == nil && pre.problem(beforeStep: pre.stepCount + 1) == nil)
            guard let snapshots = pre.snapshots, let first = pre.problem(beforeStep: 0),
                  let last = pre.problem(beforeStep: pre.stepCount)
            else { continue }
            Self.expectSame(first, lp, "\(name), before step 0")
            Self.expectSame(last, pre.reduced, "\(name), after step \(pre.stepCount - 1)")
            // Each step has the one rule that recorded it, and the rules are the ones that fired.
            #expect(snapshots.dropLast().allSatisfy { $0.rule.rawValue.nonzeroBitCount == 1 } && snapshots.last?.rule == [])
            for entry in Presolve.Options.Rules.names where pre.statistics.fired(entry.rule) == 0 {
                #expect(!snapshots.contains { $0.rule == entry.rule }, "\(name): a step of \(entry.name), which did not fire")
            }
            rebuilt += 1
            guard pre.unboundedColumn == nil else { continue }
            let whole = try await Simplex(.dual, presolve: false).solve(lp)
            let optimum = whole.objectiveValue ?? .nan
            #expect(whole.status == .optimal, "\(name): \(whole.status)")
            for k in Set([1, pre.stepCount / 2, pre.stepCount - 1]).sorted() where k > 0 && k < pre.stepCount {
                guard let middle = pre.problem(beforeStep: k) else { continue }
                let answer = try await Simplex(.dual, presolve: false).solve(middle)
                let objective = answer.objectiveValue ?? .nan
                #expect(
                    answer.status == .optimal && Swift.abs(objective - optimum) <= 1e-7 * Swift.max(1, Swift.abs(optimum)),
                    "\(name), before step \(k) of \(pre.stepCount) (\(snapshots[k].rule.name)): \(answer.status), \(objective), \(optimum)")
                solved += 1
            }
        }
        #expect(rebuilt == 20, "\(rebuilt) of 20 instances with snapshots")
        print("DEF-01.7: \(rebuilt) instances rebuilt, \(solved) intermediate problems solved")
    }

    /// DEF-01.7, the budget and the audit: the constant is the row's 50,000,000, a solve
    /// keeps snapshots only under the `.presolve` audit, and an answer is the same with it.
    @Test func snapshotsAreKeptUnderThePresolveAuditOnly() async throws {
        #expect(Presolve.Options().keepsSnapshots == false)
        #expect(Presolve.Options().auditing([]).keepsSnapshots == false)
        #expect(Presolve.Options().auditing([.cuts, .hotStart, .prunes]).keepsSnapshots == false)
        #expect(Presolve.Options().auditing(.presolve).keepsSnapshots && Presolve.Options().auditing(.all).keepsSnapshots)
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        var context = SolveContext()
        context.audit = [.presolve]
        let audited = try await Simplex(.dual).solve(lp, context: context)
        let plain = try await Simplex(.dual).solve(lp)
        #expect(audited.status == .optimal && audited.primal == plain.primal && audited.dual == plain.dual)
        #expect(audited.objectiveValue == plain.objectiveValue && audited.warnings == plain.warnings && audited.defenses.isEmpty)
    }

    /// The optimum of `pre.reduced` as a solve without presolve gives it, in the
    /// minimization form: the point, the duals, the reduced costs and the basis. The empty
    /// answer for a model presolve solved alone.
    static func reducedAnswer(_ pre: Presolve) async throws -> (x: [Double], y: [Double], d: [Double], basis: Basis) {
        guard pre.reduced.m > 0 || pre.reduced.n > 0 else { return ([], [], [], Basis(status: [], basic: [])) }
        let flip: Double = pre.reduced.sense == .maximize ? -1 : 1
        let answer = try await Simplex(.dual, presolve: false).solve(pre.reduced)
        return (
            answer.primal ?? [], (answer.dual ?? []).map { flip * $0 }, (answer.reducedCosts ?? []).map { flip * $0 },
            answer.basis
        )
    }

    /// DEF-01.8. Without the hook the replay names no step on the 60 planted instances and
    /// an audited solve answers as a plain one. With `.flipDual(step: k)` for 5 values of
    /// k (on five instances, each the first step whose turning moves a dual by more than
    /// 1e-3) the replay names step k and its rule, and the audited solve ends as a numerical
    /// failure that names both; without the audit the same fault is repaired.
    ///
    /// An instance on which presolve records a column that improves forever claims no
    /// optimum: there is nothing to replay, and the solve answers it without presolve.
    @Test func theReplayNamesTheFaultyStep() async throws {
        var asked = Presolve.Options()
        asked.keepsSnapshots = true
        var context = SolveContext()
        context.audit = [.presolve]
        var replayed = 0
        var nothingToReplay = 0
        var faults: [(seed: UInt64, lp: CompiledLP, step: Int)] = []
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let lp = member.planted.lp
            let name = "seed \(member.seed)"
            let pre = Presolve.run(lp, tolerances: .default, mode: .full, options: asked)
            let reduced = try await Self.reducedAnswer(pre)
            #expect(pre.snapshots != nil, "\(name): no snapshots")
            let found = pre.auditedExpand(x: reduced.x, y: reduced.y, d: reduced.d, basis: reduced.basis)
            #expect(found == nil, "\(name): the replay names \(String(describing: found)) of \(pre.stepCount) steps")
            let audited = try await Simplex(.dual).solve(lp, context: context)
            let plain = try await Simplex(.dual).solve(lp)
            #expect(
                audited.status == plain.status && audited.objectiveValue == plain.objectiveValue
                    && audited.primal == plain.primal && audited.dual == plain.dual && audited.warnings == plain.warnings,
                "\(name): the audited solve answers \(audited.status), the plain one \(plain.status)")
            if pre.unboundedColumn != nil {
                nothingToReplay += 1
                continue
            }
            replayed += 1
            guard faults.count < 5 else { continue }
            let expanded = pre.expandDual(reduced.y)
            for k in 0..<pre.stepCount where !faults.contains(where: { $0.step == k }) {
                var faulty = pre
                faulty.postsolveFault = .flipDual(step: k)
                let moved = zip(expanded, faulty.expandDual(reduced.y)).map { Swift.abs($0 - $1) }.max() ?? 0
                if moved > 1e-3 {
                    faults.append((member.seed, lp, k))
                    break
                }
            }
        }
        #expect(replayed + nothingToReplay == 60, "\(replayed) replayed, \(nothingToReplay) with nothing to replay")
        #expect(faults.count == 5 && Set(faults.map(\.step)).count == 5, "\(faults.map(\.step))")

        for fault in faults {
            var hooked = asked
            hooked.postsolveFault = .flipDual(step: fault.step)
            let pre = Presolve.run(fault.lp, tolerances: .default, mode: .full, options: hooked)
            let reduced = try await Self.reducedAnswer(pre)
            let rule = pre.snapshots?[fault.step].rule ?? []
            let name = "seed \(fault.seed), step \(fault.step) of \(pre.stepCount) (\(rule.name))"
            let found = pre.auditedExpand(x: reduced.x, y: reduced.y, d: reduced.d, basis: reduced.basis)
            #expect(found?.index == fault.step && found?.rule == rule, "\(name): the replay names \(String(describing: found))")

            var strategy = Simplex(.dual)
            strategy.presolveOptions.postsolveFault = .flipDual(step: fault.step)
            let answer = try await strategy.solve(fault.lp, context: context)
            var message = ""
            if case .numericalFailure(let text) = answer.status { message = text }
            #expect(
                message.contains("step \(fault.step) of \(pre.stepCount)") && message.contains("rule \(rule.name)"),
                "\(name): the audited solve ended \(answer.status)")
            #expect(answer.primal == nil && answer.dual == nil && answer.objectiveValue == nil, "\(name): a failure with an answer")
            #expect(answer.postsolveRepairs == 0 && answer.defenses.isEmpty && answer.warnings.contains(message), "\(name): \(answer.warnings)")
            // Without the audit nothing is replayed: the fault is repaired (step DEF-01.4).
            let repaired = try await strategy.solve(fault.lp)
            #expect(repaired.status == .optimal && repaired.postsolveRepairs == 1, "\(name): without the audit \(repaired.status)")
        }
        print("DEF-01.8: \(replayed) replayed, \(nothingToReplay) with nothing to replay; faults on steps \(faults.map(\.step)) of seeds \(faults.map(\.seed))")
    }
}
