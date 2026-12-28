// What forcing rows gave up as rounding, asked again (specification v0.2 §13.17 item 101): the repair of the
// finding `GivenUpSlackFindingTests/aSlackOfRoundingThatARowMultipliesIsNotLostBehindTheEngine`, by the answers
// of a whole solve. The step by itself is in GivenUpSlackStepTests.swift. Target: ZTronLPSimplexTests.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct GivenUpSlackTests {
    /// The finding's rows with the numbers `a·x + y ≤ side`, x ≥ x0 and `v ≤ multiplier·y`, and beside them two
    /// columns with an optimum of −11, which the presolve leaves to the engine.
    static func rows(_ a: Double, _ x0: Double, _ side: Double, _ multiplier: Double) -> CompiledLP {
        denseLP(
            c: [0, 0, -1, -3, -2],
            rows: [[a, 1, 0, 0, 0], [0, multiplier, -1, 0, 0], [0, 0, 0, 1, 1], [0, 0, 0, 1, 3]],
            rl: [-inf, 0, -inf, -inf], ru: [side, inf, 4, 7], xl: [x0, 0, 0, 0, 0], xu: [2 * x0, 1, 100, 3, 3])
    }

    /// Whether the problem was solved again for what its forcing rows gave up, by the events of the record.
    static func askedAgain(_ answer: SimplexAnalysis) -> Bool {
        answer.defenses.contains { $0.kind == .postsolveRepaired && $0.detail.contains("what forcing rows gave up") }
    }

    /// What the rows that rule P3 takes of `lp` are worth to `answer`, measured by the test itself: Σ |y_i|·s_i, the
    /// slack of the row on the side it was forcing at as one sum that loses nothing; and how many rows these are.
    static func worth(_ answer: SimplexAnalysis, on lp: CompiledLP) -> (loss: Double, rows: Int) {
        guard let x = answer.primal, let y = answer.dual else { return (0, 0) }
        var (loss, rows) = (0.0, 0)
        for case .forcingRow(let row, let atUpper, _) in Presolve.run(lp).steps {
            rows += 1
            let sign: Double = atUpper ? 1 : -1
            var left = ZTronLPNumerics.CompensatedSum()
            left.add(atUpper ? lp.ru[row] : -lp.rl[row])
            for j in 0..<lp.n {
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where Int(lp.a.rowIndex[p]) == row {
                    left.addProduct(-sign * lp.a.values[p], x[j])
                }
            }
            loss += Swift.abs(y[row]) * Swift.max(0, left.value)
        }
        return (loss, rows)
    }

    /// The defect, fixed: 1,024 seeded models (`GivenUpSlackModel`) in which rows multiply by 1e10 to 1e16 what a
    /// side one to four units in the last place away leaves, one row or a chain of two, each with both methods.
    /// Every answer is the optimum of the doubles as they are stored, to 1e-6 of max(1, |optimum|), and every point
    /// one that the checker accepts. Before the repair no answer was: all 1,024 models ended worse, 479 of them by
    /// more than half.
    @Test(arguments: 0..<8) func noSlackThatRowsMultiplyIsLost(_ slice: Int) async throws {
        var lost: [Int] = [], beyond: [Int] = [], asked = 0
        for k in 0..<1024 where (k / 8) % 8 == slice {
            let model = GivenUpSlackModel(k)
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(model.lp, context: SolveContext())
                if Self.askedAgain(answer) { asked += 1 }
                let loss = answer.status == .optimal ? model.loss(at: answer.primal) : .infinity
                if loss > 1e-6 { lost.append(k) }
                if loss < -1e-6 { beyond.append(k) }
                #expect(Simplex.missBeyondTheCheck(answer.primal ?? [], on: model.lp) == 0, "\(k)")
            }
        }
        #expect(lost.isEmpty, "\(lost.count) of 256 answers are worse than the optimum: \(lost)")
        #expect(beyond.isEmpty, "\(beyond.count) of 256 answers are beyond the optimum: \(beyond)")
        #expect(asked == 256, "\(asked) of 256 were asked again")
    }

    /// The healthy case, not asked again: of the 1,995 wide planted problems (`ReviewDEF01Group.healthy`) 1,986 end
    /// optimal, with 4,315 rows that rule P3 takes, 286 of them with a slack at the answer, and none is solved
    /// again for one. The most that such slacks are worth is 2.3e-12 of max(1, |objective|), on problem 337, where
    /// 1e-6 is let pass. And 218 of them are solved again for the reasons that there were before, no one more: a
    /// defense that asks a healthy problem twice costs a solve.
    ///
    /// (Since 2026-12-28 1,993 of them end optimal and 225 of those are solved again: 34, 35, 35, 24, 28, 19, 22 and
    /// 28 by slice, where it was 32, 34, 34, 24, 27, 19, 22 and 26. The seven more are the problems 17, 395, 647,
    /// 1021, 2274, 3197 and 3324. They were solved again without scaling before too, were lost in that run, and have
    /// an answer since a solve asks for one once more: `Simplex.provedAnswer`, and on 1021
    /// `Simplex.orWithoutPresolve`.)
    @Test(arguments: zip(0..<8, [34, 35, 35, 24, 28, 19, 22, 28]))
    func noPlantedProblemIsAskedAgainForItsForcingRows(_ slice: Int, _ before: Int) async throws {
        var rows = 0, asked: [Int] = [], again = 0, worst = 0.0
        for k in 0..<3334 where (k / 5) % 5 >= 2 && (k / 25) % 8 == slice {
            let lp = ReviewDEF01Group.healthy(k).lp
            let answer = try await Simplex().solve(lp, context: SolveContext())
            if Self.askedAgain(answer) { asked.append(k) }
            guard answer.status == .optimal, let x = answer.primal else { continue }
            if answer.warnings.contains(where: { $0.contains("solved again") }) { again += 1 }
            let worth = Self.worth(answer, on: lp)
            rows += worth.rows
            worst = Swift.max(worst, worth.loss / Swift.max(1, Swift.abs(lp.internalObjective(at: x))))
        }
        #expect(asked.isEmpty, "solved again for their forcing rows: \(asked)")
        #expect(again <= before, "\(again) solved again, \(before) before")
        #expect(rows > 400 && worst < 1e-11, "\(rows) forcing rows, the most a slack is worth \(worst)")
    }

    /// The healthy case, as typed: `0.7·x + y ≤ 700` with x ≥ 1000 is forcing as written in decimals. The double
    /// next to 0.7 is below it, and the doubles as they are stored leave y 4.4e-14, which 5e14 behind it makes 22.2
    /// of. But 0.7·1000 is 700 in doubles too, and the answer is the one of the numbers as typed, −11, as before,
    /// without a word and without a second solve, whatever is behind the row. HiGHS 1.16.1 answers −11 on these
    /// rows, with its presolve and without it.
    @Test(arguments: [0.3, 0.6, 0.7], [1e6, 1e10, 5e14])
    func aRowThatIsForcingAsWrittenIsNotAskedAgain(_ a: Double, _ multiplier: Double) async throws {
        let side = (a * 10).rounded() * 100
        let slack = -(-side).addingProduct(a, 1000)
        #expect(side - a * 1000 == 0 && slack > 1e-14, "\(slack)")
        let answer = try await Simplex().solve(Self.rows(a, 1000, side, multiplier), context: SolveContext())
        #expect(answer.status == .optimal && answer.objectiveValue == -11, "\(String(describing: answer.objectiveValue))")
        #expect(answer.warnings.isEmpty && answer.defenses.isEmpty, "\(answer.warnings)")
    }

    /// Where the doubles of a row that is forcing as typed do leave a slack, in their own products too, they are
    /// what the answer is measured by: 0.7·700 is one unit in the last place below 490 in doubles,
    /// `0.7·x + y ≤ 490` with x ≥ 700 leaves y 3.1e-14, and 5e14 behind it makes 15.54 of that. The numbers as
    /// typed have −11, the doubles as stored −26.54; HiGHS 1.16.1 has −39.42, with its presolve and without it,
    /// which is the slack that the rounded product leaves. Before the repair the answer was −11. Rows like it are
    /// not to be told from the finding's by their numbers.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theDoublesDecideWhereTheyLeaveARowAsTypedASlack(_ method: Simplex.Method) async throws {
        let slack = (490 - 0.7 * 700) - (-(0.7 * 700)).addingProduct(0.7, 700)
        #expect(490 - 0.7 * 700 == 490.0.ulp && Swift.abs(slack - 3.1e-14) < 1e-15, "\(slack)")
        let answer = try await Simplex(method).solve(Self.rows(0.7, 700, 490, 5e14), context: SolveContext())
        #expect(answer.status == .optimal && Self.askedAgain(answer), "\(answer.status), \(answer.defenses)")
        #expect(Swift.abs((answer.objectiveValue ?? .nan) + 11 + 5e14 * slack) < 1e-6, "\(String(describing: answer.objectiveValue))")
    }

    /// The same row with a slack that its side does state, too little to matter: one unit in the last place, 1.1e-13,
    /// which 1e6 behind it makes 1.6e-7 of beside an objective of 11. Nothing runs again and nothing is said.
    @Test func aSlackThatIsWorthLessThanTheCheckerAllowsIsNotAskedFor() async throws {
        let lp = Self.rows(0.7, 1000, 700.0.nextUp, 1e6)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        let worth = Self.worth(answer, on: lp)
        #expect(answer.status == .optimal && answer.objectiveValue == -11, "\(String(describing: answer.objectiveValue))")
        #expect(worth.rows == 1 && worth.loss > 1e-7 && worth.loss < 2e-7, "\(worth)")
        #expect(answer.warnings.isEmpty && answer.defenses.isEmpty, "\(answer.warnings)")
    }

    /// The slack need not be lost. `v ≤ z` and `z + u ≤ 0` hold v at 0 beside `v ≤ 5e14·y`, and the postsolve gives the
    /// dual to the row that it met first: by it the slack is worth 18.54, and it is worth nothing. The run without
    /// presolve ends no better, and the answer is the one that the presolve gave, with a word on that run.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theAnswerStandsWhereTheSlackIsWorthNothing(_ method: Simplex.Method) async throws {
        let lp = denseLP(
            c: [0, 0, -1, 0, 0],
            rows: [[0.1, 1, 0, 0, 0], [0, 5e14, -1, 0, 0], [0, 0, -1, 1, 0], [0, 0, 0, 1, 1]], rl: [-inf, 0, 0, -inf],
            ru: [100.00000000000004, inf, inf, 0], xl: [1000, 0, 0, 0, 0], xu: [2000, 1, 100, 5, 5])
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal && answer.objectiveValue == 0, "\(String(describing: answer.objectiveValue))")
        #expect(answer.primal == [1000, 0, 0, 0, 0], "\(String(describing: answer.primal))")
        #expect((answer.dual ?? []).first == -5e14, "\(String(describing: answer.dual))")
        #expect(Self.askedAgain(answer) && answer.defenses.count == 1, "\(answer.defenses)")
        #expect(answer.warnings.contains { $0.contains("which is no better; the answer is the postsolve's") }, "\(answer.warnings)")
    }

    /// The record of an answer that was asked again: one warning, which the listener hears once, one event
    /// that names the rules, the work of both solves and the count; and the answer that comes back is
    /// one of the problem as given, with duals that prove it to the checker's 1e-6.
    @Test func theRecordSaysThatTheProblemWasSolvedAgain() async throws {
        let lp = Self.rows(0.1, 1000, 100.00000000000004, 5e14)
        let (heard, hears) = AsyncStream.makeStream(of: String.self)
        var context = SolveContext()
        context.progress = { event in if case .warning(let text) = event { hears.yield(text) } }
        let answer = try await Simplex().solve(lp, context: context)
        let said = answer.warnings.filter { $0.contains("gave up as rounding what is left on their sides") }
        #expect(said.count == 1 && said.first?.hasSuffix("the answer is that run's") == true, "\(answer.warnings)")
        hears.finish()
        var times = 0
        for await text in heard where text == said.first { times += 1 }
        #expect(times == 1, "heard \(times) times")
        #expect(answer.defenses.map(\.kind) == [.postsolveRepaired], "\(answer.defenses)")
        #expect(answer.defenses.first?.detail.contains(Presolve.run(lp).statistics.firedRules) == true, "\(answer.defenses)")
        #expect(answer.postsolveRepairs == 0 && answer.postsolveChecks == 1)
        #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil)
        #expect(Self.worth(answer, on: lp).loss < 1e-6, "\(String(describing: answer.primal))")
    }
}

