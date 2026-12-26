// The repair of what the step reviews of group DEF-01 found (specification v0.2 §13.1, defense
// D1): per finding a test that a healthy answer is left alone and one that a wrong one is still
// caught. The findings' own tests are in the `ReviewDEF01Step…Tests.swift` files.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// Models of the tests below.
enum CertifiedPostsolveRepair {
    typealias Random = ReviewDEF01Step2.Random

    /// The step 2 reviewer's 470 models: `m` covering rows and one loose singleton row
    /// `coefficient·x_j <= 1000·coefficient` per column. With `spread` the covering rows are
    /// nearly parallel.
    static func looseSingletonRows(
        seed: UInt64, coefficient: Double, cost: Double, spread: Double = 0
    ) -> CompiledLP {
        var random = Random(seed)
        let m = random.whole(4...10)
        let n = m + random.whole(2...6)
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            rows.append((0..<n).map { _ in
                spread > 0 ? 1 + spread * random.unit() : (random.unit() < 0.7 ? 1 + 9 * random.unit() : 0)
            })
            rl.append(10 + 90 * random.unit())
            ru.append(.infinity)
        }
        for j in 0..<n {
            var row = [Double](repeating: 0, count: n)
            row[j] = coefficient
            rows.append(row)
            rl.append(-.infinity)
            ru.append(coefficient * 1000)
        }
        return denseLP(c: (0..<n).map { _ in cost * (0.1 + random.unit()) }, rows: rows, rl: rl, ru: ru)
    }

    /// Rows `A x + a·s = b` around a planted point: entries of either sign, a right-hand side of
    /// about `size`, one slack or surplus of the entry `a` per row, in [0, `upper`]. With
    /// `boundRow` that bound stands as a row, `2·s <= 2·upper`; with `twin` each row has a
    /// second slack of half the entry.
    static func slackRows(
        seed: UInt64, m: Int, coefficient a: Double, size: Double, upper: Double = .infinity, boundRow: Bool = false,
        twin: Bool = false
    ) -> CompiledLP {
        var random = Random(seed)
        let k = 2 * m
        let slacks = twin ? 2 * m : m
        let point = (0..<k).map { _ in random.unit() < 0.5 ? 0 : size * random.unit() }
        var rows: [[Double]] = []
        var b: [Double] = []
        for i in 0..<m {
            var row = [Double](repeating: 0, count: k + slacks)
            for _ in 0..<4 {
                row[random.whole(0...(k - 1))] = (random.unit() < 0.4 ? -1 : 1) * (0.1 + 10 * random.unit())
            }
            row[random.whole(0...(k - 1))] = 3
            let value = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            row[k + i] = a
            if twin { row[k + m + i] = a / 2 }
            rows.append(row)
            b.append(value + a * random.unit() * Swift.min(upper, size))
        }
        var rl = b
        var ru = b
        if boundRow {
            for i in 0..<m {
                var row = [Double](repeating: 0, count: k + slacks)
                row[k + i] = 2
                rows.append(row)
                rl.append(-.infinity)
                ru.append(2 * upper)
            }
        }
        let c = (0..<k).map { _ in 1 + 50 * random.unit() } + [Double](repeating: 0, count: slacks)
        let bound = boundRow ? Double.infinity : upper
        return denseLP(
            c: c, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: 0, count: k + slacks),
            xu: [Double](repeating: .infinity, count: k) + [Double](repeating: bound, count: slacks))
    }

    /// An answer in the minimization form.
    struct Pair {
        var x: [Double]
        var y: [Double]
        var d: [Double]
        var status: [BasisStatus]
    }

    static func pair(_ answer: SimplexAnalysis, on lp: CompiledLP) -> Pair? {
        guard answer.status == .optimal, let x = answer.primal, let y = answer.dual, let d = answer.reducedCosts else {
            return nil
        }
        let flip: Double = lp.sense == .maximize ? -1 : 1
        return Pair(x: x, y: y.map { flip * $0 }, d: d.map { flip * $0 }, status: answer.basis.status)
    }

    static func measure(
        _ pair: Pair, on lp: CompiledLP, _ quotients: PostsolveQuotients? = nil, tolerances: Tolerances = .default
    ) -> OptimalityViolation? {
        lp.optimalityViolation(
            x: pair.x, y: pair.y, d: pair.d, status: pair.status, tolerances: tolerances, quotients: quotients)
    }

    /// The sum of the magnitudes of row `i`'s terms and the number of its entries.
    static func terms(ofRow i: Int, _ lp: CompiledLP, _ x: [Double]) -> (sum: Double, entries: Int) {
        let range = lp.aT.colStart[i]..<lp.aT.colStart[i + 1]
        return (range.reduce(0) { $0 + Swift.abs(lp.aT.values[$1] * x[Int(lp.aT.rowIndex[$1])]) }, range.count)
    }
}

/// Repair of step 1's finding 1, a gap of a test: `CertifiedPostsolveTests.theMovedMeasureAgrees`.
@Suite struct CertifiedPostsolveMeasureDataTests {
    /// The twin of `ReviewDEF01Step1FindingTests.theAnswersOfTheStepsTestTellEveryPartOfTheMeasure`,
    /// which makes the 80 answers of the step again by itself, as they were, and so stays red:
    /// the same question, asked of the answers the test compares now.
    @Test func theAnswersTheTestComparesTellEveryPartOfTheMeasure() async throws {
        let answers = try await CertifiedPostsolveTests.answersNearEveryLimit().map { near in
            ReviewDEF01Step1.Answer(
                lp: near.answer.lp, x: near.answer.outcome.x, y: near.answer.outcome.y, d: near.answer.outcome.d,
                status: near.answer.outcome.basis.status)
        }
        #expect(answers.count == 80)
        #expect(ReviewDEF01Step1.unseen(by: answers) == [])
        #expect(ReviewDEF01Step1.unseen(by: try await ReviewDEF01Step1.answersOfTheStep()).count == 11, "the old answers")
    }
}

/// Repair of step 2's findings 1 and 2: what the postsolve divides by a small entry.
@Suite struct CertifiedPostsolveQuotientTests {
    typealias M = CertifiedPostsolveRepair

    /// Which of `models` were reported and solved again, and how many of the answers would be
    /// without the quotients: as many as before the repair.
    private func alarms(_ models: [CompiledLP], _ method: Simplex.Method) async throws -> (now: [String], plain: Int) {
        var now: [String] = []
        var plain = 0
        for (k, lp) in models.enumerated() {
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .optimal, "model \(k): \(answer.status)")
            #expect(answer.postsolveRepairs == (answer.postsolveViolation == nil ? 0 : 1))
            if let violation = answer.postsolveViolation {
                now.append("model \(k): \(violation)")
            } else if Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) != nil {
                plain += 1
            }
        }
        return (now, plain)
    }

    /// Healthy. A slack is off its bound by the rounding of its row over its entry (the
    /// reviewer's test is `aSurplusOffItsBoundByTheRoundingOfItsRowIsNoViolation`). Each list
    /// has answers that were solved again before the repair. The last two: the bound is a row
    /// of its own; the slack is two columns.
    @Test(arguments: bothMethods) func aSlackOffItsBoundByARoundingIsNotSolvedAgain(_ method: Simplex.Method) async throws {
        let lists: [(String, [CompiledLP])] = [
            ("10 rows of 1e9", (0..<30).map { M.slackRows(seed: $0, m: 10, coefficient: -1, size: 1e9) }),
            ("30 rows of 1e9", (0..<10).map { M.slackRows(seed: $0, m: 30, coefficient: -1, size: 1e9) }),
            ("rows of 1e5, entry 1e-4", (0..<30).map { M.slackRows(seed: $0, m: 6, coefficient: 1e-4, size: 1e5, upper: 1) }),
            ("the bound is a row", (0..<30).map { M.slackRows(seed: $0, m: 6, coefficient: 1e-2, size: 1e8, upper: 1, boundRow: true) }),
            ("two slacks a row", (0..<30).map { M.slackRows(seed: $0, m: 6, coefficient: -1, size: 1e9, twin: true) }),
        ]
        for (name, models) in lists {
            let (now, plain) = try await alarms(models, method)
            #expect(now.isEmpty, "\(name): \(now.count) of \(models.count) solved again: \(now)")
            #expect(plain > 0, "\(name): no answer that the quotients matter to")
            print("REPAIR DEF-01: \(name), \(method): \(plain) of \(models.count) were solved again before the repair")
        }
    }

    /// Healthy. The dual a loose singleton row gets from a reduced cost within the tolerance:
    /// the reviewer's 470 models, and the loose row of his finding with a slack of its own.
    @Test(arguments: bothMethods) func aLooseRowsDualFromWithinToleranceIsNotSolvedAgain(_ method: Simplex.Method) async throws {
        var models: [CompiledLP] = []
        for (coefficient, cost) in [(1e-2, 1e6), (1e-3, 1e5), (1e-3, 1e4), (1e-4, 1e4), (1e-3, 1e3), (1e-5, 1e2), (1e-6, 1), (1, 1)] {
            models += (0..<30).map { M.looseSingletonRows(seed: $0, coefficient: coefficient, cost: cost) }
        }
        for (coefficient, cost, spread) in [(1e-3, 1e4, 1e-6), (1e-5, 1e3, 1e-6), (1e-3, 1e4, 1e-4), (1e-6, 1, 1e-4), (1e-2, 1e6, 1e-5)] {
            models += (0..<40).map { M.looseSingletonRows(seed: $0, coefficient: coefficient, cost: cost, spread: spread) }
        }
        models += (0..<30).map { M.looseSingletonRows(seed: $0, coefficient: 1e-3, cost: 1e5) }
        for coefficient in [1e-4, 1e-6, 1e-8] {
            for slack in [1.0, 0.25] {
                // coefficient·x₀ + slack·s = 500·coefficient, s in [0, 1e6]
                models.append(denseLP(
                    c: [2 - 1e-11, 3, 3, 0], rows: [[1, 1, 2, 0], [1, 2, 1, 0], [coefficient, 0, 0, slack]],
                    rl: [3, 3, 500 * coefficient], ru: [inf, inf, 500 * coefficient], xu: [inf, inf, inf, 1e6]))
            }
        }
        #expect(models.count == 476)
        let (now, plain) = try await alarms(models, method)
        #expect(now.isEmpty, "\(now.count) of \(models.count) solved again: \(now)")
        #expect(method == .primal || plain > 0, "no answer that the quotients matter to")
        print("REPAIR DEF-01: loose rows, \(method): \(plain) of \(models.count) were solved again before the repair")
    }

    /// The defect. A slack moved beyond the rounding of its row is off its bound: on the answers
    /// of the list whose healthy ones were reported, each slack with a reduced cost beyond the
    /// tolerance at half its allowance is not reported, at three times (and at 1) it is.
    @Test func aSlackBeyondTheRoundingOfItsRowIsCaught() async throws {
        var moved = 0
        for (seeds, a, size) in [(30 as UInt64, -1.0, 1e9), (30, -1e-3, 1e6)] {
            for seed in 0..<seeds {
                let lp = M.slackRows(seed: seed, m: 10, coefficient: a, size: size)
                let pre = Presolve.run(lp)
                guard let pair = M.pair(try await Simplex(.dual).solve(lp), on: lp) else { continue }
                let quotients = pre.postsolveQuotients
                #expect(M.measure(pair, on: lp, quotients) == nil, "seed \(seed)")
                for value in quotients.values where Swift.abs(pair.d[value.column]) > 1e-3 {
                    let row = M.terms(ofRow: value.row, lp, pair.x)
                    let room = Double(row.entries + 4) * 0x1p-53 * row.sum / Swift.abs(value.coefficient)
                    for (distance, caught) in [(room / 2, false), (3 * room + 3e-7, true), (3 * room + 1, true)] {
                        var off = pair
                        off.x[value.column] = distance
                        let measured = M.measure(off, on: lp, quotients)?.complementarity ?? 0
                        #expect(
                            caught ? measured >= Swift.abs(pair.d[value.column]) : measured == 0,
                            "seed \(seed), column \(value.column) at \(distance), \(distance / room) of its allowance: \(measured)")
                    }
                    moved += 1
                }
            }
        }
        #expect(moved >= 100, "\(moved) slacks moved")
    }

    /// The defect. The dual of a loose singleton row is taken back only where the reduced cost
    /// it came from is within its column's allowance: the entry 1e-4 times the dual, against
    /// 1e-7·max(1, the column's terms). Beyond it, and for the dual without its step, it is
    /// reported.
    @Test func aLooseRowsDualFromBeyondTheToleranceIsCaught() {
        // min 2 x₀ + 3 x₁ over x₀ + x₁ >= 3 and 1e-4·x₀ <= 1 at (3, 0): duals (2, 0), x₀ basic.
        let lp = denseLP(c: [2, 3], rows: [[1, 1], [1e-4, 0]], rl: [3, -inf], ru: [inf, 1])
        let quotients = PostsolveQuotients(values: [], duals: [.init(row: 1, column: 0, coefficient: 1e-4)])
        func measured(reducedCost: Double, _ quotients: PostsolveQuotients?) -> OptimalityViolation? {
            let y = [2 - reducedCost, reducedCost / 1e-4]
            return M.measure(
                M.Pair(x: [3, 0], y: y, d: lp.reducedCosts(forDuals: y), status: [.basic, .atLower, .atLower, .basic]),
                on: lp, quotients)
        }
        // The column's terms are 2 and 2, so its allowance is 4e-7.
        for reducedCost in [-1e-10, -1e-7, -3.9e-7] {
            #expect(measured(reducedCost: reducedCost, quotients) == nil, "\(reducedCost)")
            #expect(measured(reducedCost: reducedCost, nil)?.complementarity == Swift.abs(reducedCost / 1e-4), "\(reducedCost)")
        }
        for reducedCost in [-4.1e-7, -1e-6, -0.5] {
            #expect(measured(reducedCost: reducedCost, quotients)?.complementarity == Swift.abs(reducedCost / 1e-4), "\(reducedCost)")
        }
    }

    /// The defect. A dual with its sign turned is not taken back, however small the reduced cost
    /// it came from: min 4e-8·x over 1e-3·x >= 2e-3, 0 <= x <= 10. The row's dual is 4e-5; turned
    /// it leaves x twice its cost, 8e-8, which is within the tolerance, and is itself 400
    /// tolerances off its sign.
    @Test(arguments: bothMethods) func aTurnedDualFromWithinTheToleranceIsCaught(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [4e-8], rows: [[1e-3]], rl: [2e-3], ru: [inf], xu: [10])
        let step = try #require(Presolve.run(lp).steps.firstIndex {
            if case .singletonRow = $0 { return true }
            return false
        })
        var strategy = Simplex(method)
        let clean = try await strategy.solve(lp)
        #expect(clean.status == .optimal && clean.postsolveRepairs == 0 && clean.dual == [4e-8 / 1e-3])
        strategy.presolveOptions.postsolveFault = .flipDual(step: step)
        let answer = try await strategy.solve(lp)
        #expect(answer.status == .optimal && answer.postsolveRepairs == 1, "\(String(describing: answer.postsolveViolation))")
        #expect((answer.dual?.first ?? 0) > 0, "\(String(describing: answer.dual))")
    }

    /// Without quotients the measure is what it was before the repair, bit for bit: against the
    /// old text of the function, on answers near every limit. With them it never finds a
    /// larger dual part or a new primal one.
    @Test func withoutQuotientsNothingOfTheMeasureChanged() {
        var compared = 0
        var violated = 0
        var tookBack = 0
        for seed in 0..<4000 as Range<UInt64> {
            let answer = ReviewDEF01Step1.randomAnswer(seed)
            let old = Self.before(answer)
            let now = answer.lp.optimalityViolation(
                x: answer.x, y: answer.y, d: answer.d, status: answer.status, tolerances: .default)
            #expect(now == old, "seed \(seed): \(String(describing: now)) against \(String(describing: old))")
            compared += 1
            if old != nil { violated += 1 }
            var quotients = PostsolveQuotients()
            for i in 0..<answer.lp.m {
                for p in answer.lp.aT.colStart[i]..<answer.lp.aT.colStart[i + 1] where answer.lp.aT.values[p] != 0 {
                    let column = Int(answer.lp.aT.rowIndex[p])
                    if (UInt64(p) &+ seed) % 3 == 0 {
                        quotients.duals.append(.init(row: i, column: column, coefficient: answer.lp.aT.values[p]))
                    } else {
                        quotients.values.append(.init(column: column, row: i, coefficient: answer.lp.aT.values[p]))
                    }
                }
            }
            let taken = answer.lp.optimalityViolation(
                x: answer.x, y: answer.y, d: answer.d, status: answer.status, tolerances: .default,
                quotients: quotients)
            #expect((taken?.primal ?? 0) == (old?.primal ?? 0) && (taken?.basicCount ?? 0) == (old?.basicCount ?? 0))
            #expect(
                Swift.max(taken?.dual ?? 0, taken?.complementarity ?? 0)
                    <= Swift.max(old?.dual ?? 0, old?.complementarity ?? 0), "seed \(seed)")
            if taken != old { tookBack += 1 }
        }
        #expect(compared == 4000 && violated >= 1000 && violated <= 3900, "\(violated) of \(compared) violate")
        #expect(tookBack >= 1, "\(tookBack) answers measured otherwise with quotients")
    }

    /// `CompiledLP.optimalityViolation` as it stood before the repair, for finite answers.
    private static func before(_ answer: ReviewDEF01Step1.Answer) -> OptimalityViolation? {
        let lp = answer.lp
        let (x, y, d, status, tolerances) = (answer.x, answer.y, answer.d, answer.status, Tolerances.default)
        let basic = status.filter { $0 == .basic }.count
        var worstPrimal = 0.0
        var worstDual = 0.0
        var worstOffBound = 0.0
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
        func noteOffBound(
            _ reducedCost: Double, limit: Double, value: Double, lower: Double, upper: Double, allowed: Double
        ) {
            if Swift.abs(reducedCost) <= limit { return }
            let named = reducedCost > 0 ? lower : upper
            if Swift.abs(value - named) <= allowed { return }
            worstOffBound = Swift.max(worstOffBound, Swift.abs(reducedCost))
        }
        var activity = [Double](repeating: 0, count: lp.m)
        var rowTerms = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            var terms = Swift.abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                let term = lp.a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(lp.a.values[p] * y[i])
            }
            let primal = tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j]))
            let dual = tolerances.dualFeasibility * Swift.max(1, terms)
            note(Swift.max(lp.xl[j] - x[j], x[j] - lp.xu[j]), limit: primal, into: &worstPrimal)
            note(wrongSign(d[j], status[j]), limit: dual, into: &worstDual)
            noteOffBound(d[j], limit: dual, value: x[j], lower: lp.xl[j], upper: lp.xu[j], allowed: primal)
        }
        for i in 0..<lp.m {
            let primal = tolerances.primalFeasibility * Swift.max(1, rowTerms[i])
            let dual = tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i]))
            note(Swift.max(lp.rl[i] - activity[i], activity[i] - lp.ru[i]), limit: primal, into: &worstPrimal)
            note(wrongSign(d[lp.n + i], status[lp.n + i]), limit: dual, into: &worstDual)
            noteOffBound(d[lp.n + i], limit: dual, value: activity[i], lower: lp.rl[i], upper: lp.ru[i], allowed: primal)
        }
        guard worstPrimal > 0 || worstDual > 0 || worstOffBound > 0 || basic != lp.m else { return nil }
        return OptimalityViolation(
            primal: worstPrimal, dual: worstDual, complementarity: worstOffBound, basicCount: basic - lp.m)
    }

    /// Healthy, under the `.presolve` audit: the replay measures with the quotients of the steps
    /// it has undone, or it would name the rule that took the slack as faulty.
    @Test func aHealthySlackPassesTheAuditOfThePostsolve() async throws {
        var context = SolveContext()
        context.audit = [.presolve]
        for (a, size) in [(-1.0, 1e9), (-1, 1e10), (-0.1, 1e8), (-1e-3, 1e6)] {
            for seed in 0..<40 as Range<UInt64> {
                let lp = ReviewDEF01Step2.surplusRows(seed: seed, coefficient: a, size: size)
                let answer = try await Simplex(.dual).solve(lp, context: context)
                #expect(answer.status == .optimal, "surplus \(a), rows of \(size), seed \(seed): \(answer.status)")
            }
        }
        for coefficient in [1e-4, 1e-6] {
            let answer = try await Simplex(.dual).solve(
                ReviewDEF01Step2.looseRow(coefficient: coefficient), context: context)
            #expect(answer.status == .optimal, "loose row \(coefficient): \(answer.status)")
        }
    }
}
