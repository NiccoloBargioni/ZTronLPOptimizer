import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Repair of steps 3, 4 and 5 of group DEF-01: which problems are measured, what an answer that does
// not hold is worth beside its second solve (specification v0.2 §4.2, §13.1), and the twins of the
// tests that hold the behaviour of before.

/// A problem that arrives with scale factors of its own (finding C).
@Suite struct CertifiedPostsolveScaledProblemTests {
    static func arrived(_ count: Int) -> [(seed: UInt64, plain: CompiledLP, scaled: CompiledLP)] {
        PresolveRoundTripTests.plantedFamily(count: count).members.map {
            (UInt64($0.seed), $0.planted.lp, Scaler.scale($0.planted.lp, mode: .geometricEquilibration))
        }
    }

    /// Healthy: measured once and not solved again, and the optimum is the plain problem's.
    @Test(arguments: bothMethods) func aHealthyProblemThatArrivesScaledIsNotSolvedAgain(_ method: Simplex.Method) async throws {
        var checks = 0
        for (seed, plain, scaled) in Self.arrived(20) {
            let answer = try await Simplex(method).solve(scaled)
            let expected = try await Simplex(method).solve(plain).objectiveValue ?? .nan
            #expect(answer.status == .optimal && answer.postsolveRepairs == 0 && answer.defenses.isEmpty, "seed \(seed): \(answer.status), \(String(describing: answer.postsolveViolation))")
            #expect(abs((answer.objectiveValue ?? .nan) - expected) <= 1e-6 * max(1, abs(expected)), "seed \(seed): \(String(describing: answer.objectiveValue)), \(expected)")
            checks += answer.postsolveChecks
        }
        #expect(checks >= 15, "\(checks) measured")
    }

    /// Two models whose presolve is given up, so that a run without presolve answers: max 3x + 5000y +
    /// 1e-9·z with x <= 4, 2000y <= 12, 3x + 2000y <= 18, whose record of z proves nothing (optimum
    /// 36), and the same rows with 3x + 2000y >= 100 for the last, which has no point.
    static let givenUp: [(name: String, lp: CompiledLP, optimum: Double?)] = [
        ("a refused record", denseLP(
            c: [3, 5000, 1e-9], rows: [[1, 0, 0], [0, 2000, 0], [3, 2000, 0]], rl: [-inf, -inf, -inf], ru: [4, 12, 18],
            sense: .maximize), 36),
        ("no point", denseLP(
            c: [3, 5000, 0], rows: [[1, 0, 0], [0, 2000, 0], [3, 2000, 0]], rl: [-inf, -inf, 100], ru: [4, 12, inf],
            sense: .maximize), nil),
    ]

    /// The defect that the healthy test above met on planted seed 15: the run that answers where the
    /// presolve is given up had the factors still, and gave the point of one space with the objective
    /// of another (-9.87 and -5.27 for -54.73), as `optimal`.
    @Test(arguments: bothMethods) func theRunWithoutPresolveAnswersInTheNumbersThatArrived(_ method: Simplex.Method) async throws {
        for (name, plain, optimum) in Self.givenUp {
            let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
            #expect(arrived.scaling?.columns.contains { $0 != 1 } == true, "\(name)")
            let answer = try await Simplex(method).solve(arrived)
            #expect(answer.postsolveChecks == 0 && answer.warnings.contains { $0.contains("without presolve") }, "\(name): \(answer.warnings)")
            let numbers = arrived.withoutScaleFactors
            if let optimum {
                #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-9, "\(name): \(answer.status), \(String(describing: answer.objectiveValue))")
                #expect(Simplex.postsolveViolation(of: answer, on: numbers, tolerances: .default) == nil, "\(name)")
                #expect(abs(numbers.objective(at: answer.primal ?? []) - optimum) <= 1e-9, "\(name): \(String(describing: answer.primal))")
            } else {
                #expect(answer.status == .infeasible, "\(name): \(answer.status)")
                #expect(answer.dualRay.map { numbers.farkasCheck($0).certifies } == true, "\(name): \(String(describing: answer.dualRay))")
            }
        }
    }

    /// The defect: a turned dual is found, and the problem is solved again in its own numbers.
    @Test(arguments: bothMethods) func aWrongPostsolveOfAProblemThatArrivesScaledIsRepaired(_ method: Simplex.Method) async throws {
        var repaired = 0
        for (seed, _, scaled) in Self.arrived(12) {
            let pre = Presolve.run(scaled, tolerances: .default, mode: .full)
            let step = try await ReviewDEF01Step3.dualStep(of: pre, on: scaled)
            guard step >= 0 else { continue }
            let clean = try await Simplex(method).solve(scaled)
            guard clean.status == .optimal, clean.postsolveChecks == 1 else { continue }
            var strategy = Simplex(method)
            strategy.presolveOptions.postsolveFault = .flipDual(step: step)
            let answer = try await strategy.solve(scaled)
            #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
            #expect(Simplex.postsolveViolation(of: answer, on: scaled.withoutScaleFactors, tolerances: .default) == nil, "seed \(seed)")
            let expected = clean.objectiveValue ?? .nan
            #expect(abs((answer.objectiveValue ?? .nan) - expected) <= 1e-6 * max(1, abs(expected)), "seed \(seed)")
            if answer.postsolveRepairs == 1 { repaired += 1 }
        }
        #expect(repaired >= 6, "\(repaired) repaired")
    }

    /// The twin of `ReviewDEF01Step5ConfirmationTests.aProblemWithItsOwnScaleFactorsIsNotMeasured`,
    /// which holds the behaviour of before and is red since: the turned dual is found.
    @Test func aTurnedDualOfAProblemWithItsOwnScaleFactorsIsFound() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 2)]), c: [1], xl: [0], xu: [10], rl: [4],
            ru: [.infinity], scaling: Scaling(rows: [1], columns: [1]))
        let pre = Presolve.run(lp)
        for step in 0..<pre.stepCount {
            var strategy = Simplex(.dual)
            strategy.presolveOptions.postsolveFault = .flipDual(step: step)
            let answer = try await strategy.solve(lp)
            #expect(answer.status == .optimal && answer.postsolveChecks == 1 && answer.dual == [0.5], "step \(step): \(String(describing: answer.dual))")
        }
        let copy = lp.withoutScaleFactors
        #expect(copy.scaling == nil && copy.a == lp.a && copy.c == lp.c && copy.xu == lp.xu && copy.rl == lp.rl)
        #expect(copy.withoutScaleFactors == copy)
    }
}

/// What the table of §4.2 returns beside a second solve (findings D and E).
@Suite struct CertifiedPostsolveTableTests {
    typealias R = ReviewDEF01Step4

    /// Two wrong answers of the first planted instance: `near` is its optimum with one reduced cost
    /// of the wrong sign, by 5 times its allowance (`missed`); `far` has the duals turned and the
    /// all-logical basis, from which a second solve of one iteration ends at its limit.
    static func answers() async throws -> (
        lp: CompiledLP, pre: Presolve, near: SimplexAnalysis, far: SimplexAnalysis, missed: Double
    ) {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let (_, pre, clean, far) = try await CertifiedPostsolveTests.turnedAnswer(basis: Basis.allLogical(for: lp))
        let flip: Double = lp.sense == .maximize ? -1 : 1
        let j = try #require(clean.basis.status[..<lp.n].firstIndex(of: .atLower))
        let y = (clean.dual ?? []).map { flip * $0 }
        var terms = abs(lp.c[j])
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { terms += abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])]) }
        let missed = 5e-7 * max(1, terms)
        var d = (clean.reducedCosts ?? []).map { flip * $0 }
        d[j] = -missed
        return (lp, pre, R.answer(like: clean, y: y, d: d, on: lp), far, missed)
    }

    /// Healthy: a near answer is not lost beside a second solve without time. From the optimum's own
    /// basis the stopped run stands on the optimum, and that is the answer (`optimalAtItsLimit`).
    @Test func aSecondSolveWithoutTimeThatStandsOnTheOptimumIsTheAnswer() async throws {
        let (lp, pre, near, _, missed) = try await Self.answers()
        let violation = try #require(Simplex.postsolveViolation(of: near, on: lp, tolerances: .default))
        #expect(violation.dual == missed && violation.primal == 0 && violation.basicCount == 0)
        let answer = try await R.repair(Simplex(.dual), near, pre: pre, on: lp, deadline: .after(seconds: 0))
        #expect(answer.status == .optimal && answer.postsolveRepairs == 1 && R.holds(answer, on: lp), "\(answer.status)")
        let expected = near.objectiveValue ?? .nan
        #expect(abs((answer.objectiveValue ?? .nan) - expected) <= 1e-12 * max(1, abs(expected)), "\(String(describing: answer.objectiveValue)), \(expected)")
    }

    /// The same where the second solve has a pivot to make (`KeptAnswerTests.rowLP` 5 tolerances out,
    /// beside a fixed column that is presolve's): stopped before it, it has nothing better, and the
    /// near answer is kept, bit for bit. With time it is replaced.
    @Test(arguments: bothMethods) func aNearAnswerIsKeptBesideASecondSolveWithoutTime(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [-1, -5e-7, 1], rows: [[1e-20, 1, 0]], rl: [-.infinity], ru: [1], xl: [0, 0, 1], xu: [10, 10, 1])
        let pre = Presolve.run(lp, options: Presolve.Options(rules: .fixedColumns))
        #expect(!pre.isIdentityMapping)
        let near = SimplexAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: -9, bound: -9, primal: [10, 0, 1], dual: [0], reducedCosts: [-1, -5e-7, 1, 0]),
            method: method, basis: Basis(status: [.atUpper, .atLower, .fixed, .basic], basic: [3]), iterations: 3,
            phase1Iterations: 0, refactorizations: 1, degeneracy: 0, primalRay: nil, dualRay: nil)
        let violation = try #require(Simplex.postsolveViolation(of: near, on: lp, tolerances: .default))
        #expect(violation.dual == 5e-7 && violation.primal == 0 && violation.basicCount == 0, "\(violation)")
        let kept = try await R.repair(Simplex(method), near, pre: pre, on: lp, deadline: .after(seconds: 0))
        #expect(kept.status == .optimal && kept.postsolveRepairs == 1, "\(kept.status)")
        #expect(kept.primal == near.primal && kept.dual == near.dual && kept.reducedCosts == near.reducedCosts && kept.basis == near.basis)
        #expect(kept.objectiveValue == -9 && kept.bound == -9)
        #expect(kept.warnings.contains { $0.contains("on a stop signal, which is no better") }, "\(kept.warnings)")
        let replaced = try await R.repair(Simplex(method), near, pre: pre, on: lp)
        #expect(replaced.status == .optimal && R.holds(replaced, on: lp) && replaced.primal?[1] == 1, "\(String(describing: replaced.primal))")
    }

    /// The defect, and the twin of `CertifiedPostsolveTests
    /// .aRepairThatIsNoBetterKeepsThePostsolvedAnswer`, which asks for the first answer as row
    /// DEF-01.4 words it ("else the first answer with a warning") and is red since: an answer 14.37
    /// off in a dual is not returned as optimal because the second solve hit its limit. The solve
    /// ends at that limit, and says why.
    @Test func aFarAnswerIsNotReturnedBesideASecondSolveAtItsLimit() async throws {
        let (lp, pre, _, far, _) = try await Self.answers()
        let wrong = try #require(Simplex.postsolveViolation(of: far, on: lp, tolerances: .default))
        let answer = try await R.repair(Simplex(.dual, maxIterations: 1), far, pre: pre, on: lp)
        #expect(answer.status.stopReason == .iterationLimit && !answer.status.isOptimal, "\(answer.status)")
        #expect(answer.dual == nil && answer.postsolveViolation == wrong)
        #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 1 && answer.iterations == far.iterations + 1)
        #expect(answer.warnings.contains { $0.contains("is not returned") && $0.contains("at its iteration limit") }, "\(answer.warnings)")
        #expect(answer.defenses.map(\.kind) == [.postsolveRepaired] && answer.defenses[0].detail.contains("neither answer was taken"), "\(answer.defenses)")
    }

    /// The twin of `ReviewDEF01Step4ConfirmationTests.aPassedDeadlineStopsTheSecondSolve`, which asks
    /// for the first answer's wrong duals and is red since: the second solve stops all the same, and
    /// what comes back holds, or is no answer.
    @Test func aPassedDeadlineDoesNotReturnWrongDuals() async throws {
        let (lp, pre, _, turned) = try await CertifiedPostsolveTests.turnedAnswer()
        let answer = try await R.repair(Simplex(.dual), turned, pre: pre, on: lp, deadline: .after(seconds: 0))
        #expect(answer.dual != turned.dual && answer.postsolveRepairs == 1)
        #expect(answer.status.isOptimal ? R.holds(answer, on: lp) : answer.status.stopReason == .timeLimit, "\(answer.status)")
        #expect(answer.iterations == turned.iterations, "\(answer.iterations)")
    }

    /// A run that a limit ended on an optimal vertex is optimal by the measure; one that misses by 2
    /// tolerances anywhere is not, nor one without a point.
    @Test func aRunStoppedAtAnOptimumIsReadAsOne() async throws {
        let lp = PresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let done = try await R.unscaledRun(Simplex(.dual), lp, from: .none)
        #expect(done.status == .optimal)
        var stopped = done
        stopped.status = .iterationLimit
        stopped.primalFeasible = false
        // As a run leaves them: a fixed column or row is named by a bound.
        for j in 0..<(lp.n + lp.m) where stopped.basis.status[j] == .fixed { stopped.basis.status[j] = .atLower }
        let read = Simplex.optimalAtItsLimit(stopped, on: lp, tolerances: .default)
        #expect(read?.status == .optimal && read?.x == done.x && read?.y == done.y && read?.basis.status == done.basis.status)
        let j = try #require(done.basis.status[..<lp.n].firstIndex(of: .atLower))
        var moved = stopped
        moved.x[j] -= 2e-7 * max(1, abs(moved.x[j]))
        #expect(Simplex.optimalAtItsLimit(moved, on: lp, tolerances: .default) == nil)
        var turned = stopped
        turned.y = turned.y.map { -$0 }
        #expect(Simplex.optimalAtItsLimit(turned, on: lp, tolerances: .default) == nil)
        var empty = stopped
        empty.x = []
        #expect(Simplex.optimalAtItsLimit(empty, on: lp, tolerances: .default) == nil)
    }

    /// What a reduced answer's miss excuses: as much again, part by part, and never a count.
    @Test func aReducedMissExcusesNoMoreThanItself() {
        func v(_ p: Double = 0, _ d: Double = 0, _ c: Double = 0, _ count: Int = 0) -> OptimalityViolation {
            OptimalityViolation(primal: p, dual: d, complementarity: c, basicCount: count)
        }
        let carried = v(3e-7, 5e-7)
        for excused in [v(3e-7, 5e-7), v(6e-7), v(0, 1e-6), v(0, 5e-7, 5e-7), v(0, 0, 1e-6)] {
            #expect(Simplex.accounts(carried, for: excused), "\(excused)")
        }
        for notExcused in [v(6.1e-7), v(0, 1.1e-6), v(0, 5e-7, 1.1e-6), v(0, 0.5), v(3e-7, 5e-7, 0, -1), v(0, 0, 0, 1)] {
            #expect(!Simplex.accounts(carried, for: notExcused), "\(notExcused)")
        }
        #expect(!Simplex.accounts(v(3e-7), for: v(0, 2e-7)), "a primal miss excuses no dual one")
        #expect(!Simplex.accounts(v(0, 0, 0, -1), for: v(0, 0, 0, -1)))
    }

    /// Nothing healthy starts a second solve: every optimal answer of three families, both methods.
    @Test(arguments: bothMethods) func noHealthyAnswerStartsASecondSolve(_ method: Simplex.Method) async throws {
        var solves = 0
        var repairs: [String] = []
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let answer = try await Simplex(method).solve(member.planted.lp)
            solves += answer.postsolveChecks
            if answer.postsolveRepairs != 0 { repairs.append("planted \(member.seed): \(String(describing: answer.postsolveViolation))") }
        }
        for seed in 0..<60 {
            let answer = try await Simplex(method).solve(R.small(UInt64(seed)))
            solves += answer.postsolveChecks
            if answer.postsolveRepairs != 0 { repairs.append("small \(seed): \(String(describing: answer.postsolveViolation))") }
        }
        #expect(repairs.isEmpty, "\(repairs)")
        #expect(solves >= 100, "\(solves) measured")
        print("DEF-01 repair, \(method): \(solves) answers measured, \(repairs.count) second solves")
    }
}

/// The twins of two findings that are about a sentence: the sentences say this now.
@Suite struct CertifiedPostsolveWordingTests {
    /// Of `ReviewDEF01Step5FindingTests.stepZeroOfEveryPlantedInstanceIsAFixedColumn`: step 0 is a
    /// redundant row or a relaxed side of one, and turning it moves no dual.
    @Test func stepZeroOfAPlantedInstanceRestoresNoDual() async throws {
        var redundant = 0
        var relaxed = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let pre = Presolve.run(member.planted.lp, tolerances: .default, mode: .full)
            switch pre.steps.first {
            case .redundantRow?: redundant += 1
            case .relaxedRowSide?: relaxed += 1
            default: Issue.record("seed \(member.seed): \(String(describing: pre.steps.first))")
            }
            let y = [Double](repeating: 1, count: pre.reduced.m)
            var turned = pre
            turned.postsolveFault = .flipDual(step: 0)
            #expect(turned.expandDual(y) == pre.expandDual(y), "seed \(member.seed)")
        }
        #expect(redundant == 52 && relaxed == 8, "\(redundant), \(relaxed)")
    }

    /// Of `ReviewDEF01Step3FindingTests.theCountIsWhatItsDocumentationSays`: the count is 1 for an
    /// optimal answer that came through the postsolve, and 0 for the answer of a solve that was
    /// made again without presolve, as on planted seed 15 until 2026-12-24.
    ///
    /// Read again then (finding C of the closing review of PRE-15, repaired): seed 15 was solved
    /// again for a column that presolve recorded as improving forever, for a cost that is no more
    /// than what was rounded in its numbers. No column of the family is recorded now, and a problem
    /// with a true record that the ray check refuses stands for the solve that is made again: the
    /// column falls by 1e-9 for each unit, below the dual tolerance
    /// (`PresolveRayCheckMeasurementTests.aFallBelowTheDualToleranceIsAnsweredAsWithoutPresolve`).
    @Test func theCountIsOneForAnAnswerThatCameThroughThePostsolve() async throws {
        var without: [Int] = []
        for seed in 0..<60 {
            let lp = PresolveRoundTripTests.everyPlantInstance(UInt64(seed)).lp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            let answer = try await Simplex(.dual).solve(lp)
            guard answer.status == .optimal, pre.stepCount > 0 else { continue }
            let again = ReviewDEF01Step3.answeredWithoutPresolve(answer)
            #expect(answer.postsolveChecks == (again ? 0 : 1), "seed \(seed): \(answer.postsolveChecks), \(answer.warnings)")
            if again { without.append(seed) }
        }
        #expect(without == [], "\(without)")  // before the repair it had seed 15
        let falls = denseLP(
            c: [1, 0, -1e-9], rows: [[1, 1, 0]], rl: [1], ru: [.infinity], xl: [0, 0, 0],
            xu: [.infinity, .infinity, .infinity])
        let answer = try await Simplex(.dual).solve(falls)
        #expect(ReviewDEF01Step3.answeredWithoutPresolve(answer) && answer.postsolveChecks == 0, "\(answer.warnings)")
    }
}
