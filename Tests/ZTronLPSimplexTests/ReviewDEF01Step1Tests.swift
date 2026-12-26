// Review of step DEF-01.1 (specification v0.2 §13.1): the measure of the primal and the dual
// part moved from `Simplex.unscaledViolation` to `CompiledLP.optimalityViolation`.
// `ReviewDEF01Step1FindingTests`: one failing test per finding. `ReviewDEF01Step1ConfirmationTests`:
// what was checked and found right.
// Target: ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// What both review suites share.
enum ReviewDEF01Step1 {
    struct Random {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
        /// A number of either sign with a magnitude between 1e-2 and 1e4.
        mutating func number() -> Double {
            let size = pow(10, unit() * 6 - 2)
            return below(2) == 0 ? size : -size
        }
    }

    struct Answer {
        var lp: CompiledLP
        var x: [Double]
        var y: [Double]
        var d: [Double]
        var status: [BasisStatus]

        var outcome: SimplexOutcome {
            SimplexOutcome(
                status: .optimal, finalMethod: .dual, objective: 0, dualBound: nil, primalFeasible: true,
                dualFeasible: true, x: x, y: y, d: d, basis: Basis(status: status, basic: []), primalRay: nil,
                dualRay: nil, iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0, warnings: [])
        }
        func measured(_ tolerances: Tolerances = .default) -> OptimalityViolation? {
            lp.optimalityViolation(x: x, y: y, d: d, status: status, tolerances: tolerances)
        }
        func forwarded(_ tolerances: Tolerances = .default) -> Simplex.UnscaledViolation? {
            Simplex.unscaledViolation(of: outcome, on: lp, tolerances: tolerances)
        }
        func before(_ tolerances: Tolerances = .default) -> Simplex.UnscaledViolation? {
            CertifiedPostsolveTests.measureBeforeTheMove(of: outcome, on: lp, tolerances: tolerances)
        }
    }

    /// One thing left out of the measure, or one limit taken from the wrong quantity.
    enum Flaw: String, CaseIterable {
        case columnLowerBoundSkipped, columnUpperBoundSkipped, rowLowerSideSkipped, rowUpperSideSkipped
        case columnLimitAbsolute, rowLimitAbsolute, rowLimitOfTheActivity
        case signAtLowerSkipped, signAtUpperSkipped, signOfFreeSkipped, rowSignsSkipped
        case columnDualLimitAbsolute, columnDualLimitOfTheCostAlone, rowDualLimitAbsolute
    }

    /// The measure written again from its documentation, with `flaw` in it.
    static func measure(_ answer: Answer, flaw: Flaw?, tolerances: Tolerances = .default) -> (primal: Double, dual: Double) {
        let lp = answer.lp
        var primal = 0.0
        var dual = 0.0
        func beyond(_ excess: Double, _ tolerance: Double, _ size: Double) -> Double {
            excess > tolerance * Swift.max(1, size) ? excess : 0
        }
        func wrong(_ d: Double, _ status: BasisStatus) -> Double {
            if status == .atLower { return flaw == .signAtLowerSkipped ? 0 : -d }
            if status == .atUpper { return flaw == .signAtUpperSkipped ? 0 : d }
            if status == .free { return flaw == .signOfFreeSkipped ? 0 : abs(d) }
            return 0
        }
        var activity = [Double](repeating: 0, count: lp.m)
        var sizes = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            var dualSize = abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                activity[i] += lp.a.values[p] * answer.x[j]
                sizes[i] += abs(lp.a.values[p] * answer.x[j])
                if flaw != .columnDualLimitOfTheCostAlone { dualSize += abs(lp.a.values[p] * answer.y[i]) }
            }
            if flaw == .columnDualLimitAbsolute { dualSize = 0 }
            let size = flaw == .columnLimitAbsolute ? 0 : abs(answer.x[j])
            if flaw != .columnLowerBoundSkipped {
                primal = Swift.max(primal, beyond(lp.xl[j] - answer.x[j], tolerances.primalFeasibility, size))
            }
            if flaw != .columnUpperBoundSkipped {
                primal = Swift.max(primal, beyond(answer.x[j] - lp.xu[j], tolerances.primalFeasibility, size))
            }
            dual = Swift.max(dual, beyond(wrong(answer.d[j], answer.status[j]), tolerances.dualFeasibility, dualSize))
        }
        for i in 0..<lp.m {
            var size = sizes[i]
            if flaw == .rowLimitAbsolute { size = 0 }
            if flaw == .rowLimitOfTheActivity { size = abs(activity[i]) }
            if flaw != .rowLowerSideSkipped {
                primal = Swift.max(primal, beyond(lp.rl[i] - activity[i], tolerances.primalFeasibility, size))
            }
            if flaw != .rowUpperSideSkipped {
                primal = Swift.max(primal, beyond(activity[i] - lp.ru[i], tolerances.primalFeasibility, size))
            }
            if flaw != .rowSignsSkipped {
                dual = Swift.max(
                    dual,
                    beyond(
                        wrong(answer.d[lp.n + i], answer.status[lp.n + i]), tolerances.dualFeasibility,
                        flaw == .rowDualLimitAbsolute ? 0 : abs(answer.y[i])))
            }
        }
        return (primal, dual)
    }

    /// A random problem with an answer whose bounds, row sides and reduced costs sit at
    /// chosen shares of their limits: inside, just inside, just outside, far outside.
    static func randomAnswer(_ seed: UInt64) -> Answer {
        var random = Random(state: seed &* 7919 &+ 17)
        let n = 1 + random.below(5)
        let m = random.below(5)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m { for j in 0..<n where random.below(3) > 0 { entries.append((i, j, random.number())) } }
        let a = SparseCSC.fromTriplets(rows: m, cols: n, entries)
        let c = (0..<n).map { _ in random.below(4) == 0 ? 0 : random.number() }
        let x = (0..<n).map { _ in random.below(4) == 0 ? 0 : random.number() }
        let y = (0..<m).map { _ in random.below(3) == 0 ? 0 : random.number() }
        var activity = [Double](repeating: 0, count: m)
        var rowSize = [Double](repeating: 0, count: m)
        var columnSize = c.map { abs($0) }
        for e in entries {
            activity[e.row] += e.value * x[e.col]
            rowSize[e.row] += abs(e.value * x[e.col])
            columnSize[e.col] += abs(e.value * y[e.row])
        }
        // Mostly clean, so that the largest violation is often a single small one.
        func share() -> Double {
            let shares = [0, 0, 0, 0, 0, 0.5, 0.5, 0.999, 1.001, 2, 1e3]
            return shares[random.below(shares.count)]
        }
        func bounds(_ value: Double, _ size: Double) -> (Double, Double) {
            let offset = share() * 1e-7 * Swift.max(1, size)
            switch random.below(6) {
            case 0: return (-.infinity, .infinity)
            case 1: return (value + offset, .infinity)
            case 2: return (-.infinity, value - offset)
            case 3: return (value + offset, value + offset)
            case 4: return (value + offset, value + offset + 3)
            default: return (value - offset - 3, value - offset)
            }
        }
        let columns = (0..<n).map { bounds(x[$0], abs(x[$0])) }
        let rows = (0..<m).map { bounds(activity[$0], rowSize[$0]) }
        let kinds: [BasisStatus] = [.basic, .atLower, .atUpper, .free, .fixed]
        let status = (0..<(n + m)).map { _ in kinds[random.below(5)] }
        let d = (0..<(n + m)).map { k -> Double in
            let size = k < n ? columnSize[k] : abs(y[k - n])
            let value = share() * 1e-7 * Swift.max(1, size)
            return random.below(2) == 0 ? value : -value
        }
        let lp = CompiledLP(
            a: a, c: c, sense: random.below(2) == 0 ? .minimize : .maximize, xl: columns.map(\.0), xu: columns.map(\.1),
            rl: rows.map(\.0), ru: rows.map(\.1))
        return Answer(lp: lp, x: x, y: y, d: d, status: status)
    }

    /// The flaws of `Flaw` that none of `answers` tells from the measure as it is.
    static func unseen(by answers: [Answer]) -> [String] {
        Flaw.allCases.filter { flaw in
            answers.allSatisfy { answer in
                let right = measure(answer, flaw: nil)
                let wrong = measure(answer, flaw: flaw)
                return right.primal == wrong.primal && right.dual == wrong.dual
            }
        }.map(\.rawValue)
    }

    /// The 80 answers `CertifiedPostsolveTests.theMovedMeasureAgrees` compares, made as it
    /// makes them.
    static func answersOfTheStep() async throws -> [Answer] {
        var answers: [Answer] = []
        for member in PresolveRoundTripTests.plantedFamily(count: 20).members {
            let lp = member.planted.lp
            let solved = try await CertifiedPostsolveTests.engineOutcome(lp)
            let point = solved.x.map { $0 + 0.25 }
            let costs = solved.d.map { -$0 - 0.125 }
            for (x, d) in [(solved.x, solved.d), (point, solved.d), (solved.x, costs), (point, costs)] {
                answers.append(Answer(lp: lp, x: x, y: solved.y, d: d, status: solved.basis.status))
            }
        }
        return answers
    }
}

@Suite struct ReviewDEF01Step1FindingTests {
    /// Finding 1. The answers `theMovedMeasureAgrees` compares should tell the measure from
    /// one with a part left out or a limit of the wrong size.
    @Test func theAnswersOfTheStepsTestTellEveryPartOfTheMeasure() async throws {
        let answers = try await ReviewDEF01Step1.answersOfTheStep()
        let unseen = ReviewDEF01Step1.unseen(by: answers)
        #expect(unseen == [], "\(answers.count) answers, not told from the measure: \(unseen)")
    }

    /// Finding 2. A point of finite numbers whose row activity overflows misses the row by
    /// more than any number; the limit overflows with it, and the row counts as kept.
    @Test func aRowWhoseActivityOverflowsIsViolated() {
        let lp = denseLP(c: [0], rows: [[1e200]], rl: [-.infinity], ru: [1])
        let measured = lp.optimalityViolation(
            x: [1e200], y: [0], d: [0, 0], status: [.basic, .atUpper], tolerances: .default)
        #expect(measured?.primal == .infinity, "1e200 * 1e200 <= 1 is measured as \(String(describing: measured))")
    }

    /// Finding 3. The measure takes duals and reduced costs, and reads the duals only for
    /// the size of a limit: duals the reduced costs do not belong to are not noticed.
    @Test func dualsThatDoNotBelongToTheReducedCostsAreNoticed() {
        // The optimum of min x0, x0 + x1 >= 1, 0 <= x <= 2 has the dual 0 and d = (1, 0, 0).
        let lp = CertifiedPostsolveTests.twoColumns
        #expect(lp.reducedCosts(forDuals: [5]) == [-4, -5, 5])
        let measured = lp.optimalityViolation(
            x: [0, 1], y: [5], d: [1, 0, 0], status: [.atLower, .basic, .atLower], tolerances: .default)
        #expect(measured != nil, "the dual 5 beside the reduced costs of the dual 0 is measured as an optimum")
    }
}

@Suite struct ReviewDEF01Step1ConfirmationTests {
    /// The column that is computed by the postsolve from its row: max x - p y subject to
    /// a x + k y = b, x >= 0, 0 <= y <= U, whose optimum is (b/a, 0) and which the presolve
    /// takes apart. The value of y comes back as b - a x, two numbers of size b, and is
    /// measured against its bound 0 with the limit of |y|, not of b. For each size of b, 100
    /// models by both methods.
    static func solvesOfAnEquation(size: Double) async throws -> (repaired: Int, solves: Int, worst: Double, first: String) {
        var random = ReviewDEF01Step1.Random(state: 99)
        var repaired = 0
        var solves = 0
        var worst = 0.0
        var first = ""
        for _ in 0..<100 {
            let a = 0.1 + 9 * random.unit()
            let k = 0.1 + 9 * random.unit()
            let b = size * (1 + random.unit())
            let upper = random.below(2) == 0 ? Double.infinity : 50
            let lp = denseLP(c: [-1, 0.5], rows: [[a, k]], rl: [b], ru: [b], xu: [.infinity, upper])
            for method in [Simplex.Method.dual, .primal] {
                let analysis = try await Simplex(method).solve(lp)
                solves += 1
                #expect(analysis.status == .optimal)
                guard analysis.postsolveRepairs > 0 else { continue }
                repaired += 1
                let excess = analysis.postsolveViolation?.primal ?? 0
                worst = Swift.max(worst, excess)
                if first.isEmpty {
                    first = "a \(a), k \(k), b \(b), U \(upper), \(method): \(String(describing: analysis.postsolveViolation)), warnings \(analysis.warnings)"
                }
            }
        }
        return (repaired, solves, worst, first)
    }

    /// The limit of a column's bound is that of |y| and not of b, and no solve is repaired
    /// for it: the postsolve puts such a value back into its bounds.
    @Test func anAnswerExactToTheRoundingOfItsRowIsNotRepaired() async throws {
        var total = 0
        for size in [1e4, 1e6, 1e8, 1e9, 1e10, 1e12] {
            let result = try await Self.solvesOfAnEquation(size: size)
            print("REVIEW DEF-01.1: b of size \(size): \(result.repaired) of \(result.solves) solves repaired, largest excess \(result.worst); \(result.first)")
            total += result.repaired
        }
        #expect(total == 0, "\(total) of 1200 solves were repaired")
    }

    /// 6,000 random answers near their limits: the moved measure, the function that forwards
    /// to it, the measure before the move and the one written again from the documentation
    /// give the same bits; and these answers tell every flaw of `Flaw` from the measure.
    @Test func theMoveChangedNoBitNearTheLimits() {
        var violated = 0
        var clean = 0
        var answers: [ReviewDEF01Step1.Answer] = []
        for seed in 0..<6_000 {
            let answer = ReviewDEF01Step1.randomAnswer(UInt64(seed))
            answers.append(answer)
            let before = answer.before()
            let measured = answer.measured()
            #expect(answer.forwarded() == before, "seed \(seed)")
            #expect((measured?.primal ?? 0).bitPattern == (before?.primal ?? 0).bitPattern, "seed \(seed)")
            #expect((measured?.dual ?? 0).bitPattern == (before?.dual ?? 0).bitPattern, "seed \(seed)")
            let again = ReviewDEF01Step1.measure(answer, flaw: nil)
            #expect(again.primal == before?.primal ?? 0 && again.dual == before?.dual ?? 0, "seed \(seed)")
            if before == nil { clean += 1 } else { violated += 1 }
        }
        #expect(clean >= 500 && violated >= 500, "clean \(clean), violated \(violated)")
        #expect(ReviewDEF01Step1.unseen(by: answers) == [])
        print("REVIEW DEF-01.1: \(answers.count) random answers, \(clean) clean, \(violated) violated")
    }

    static let exact: Tolerances = {
        var tolerances = Tolerances()
        tolerances.primalFeasibility = 0x1p-20
        tolerances.dualFeasibility = 0x1p-20
        return tolerances
    }()

    /// Kills the mutant "the lower bound of a column is not measured", and holds the limit
    /// of a column: at 2^-20 · |x| clean, one bit more is caught, at both bounds.
    @Test func aColumnIsMeasuredAtBothBoundsToTheBit() {
        func measure(_ x: Double, _ lower: Double, _ upper: Double) -> Double? {
            let lp = denseLP(c: [0], rows: [[0]], rl: [-.infinity], ru: [.infinity], xl: [lower], xu: [upper])
            let answer = ReviewDEF01Step1.Answer(lp: lp, x: [x], y: [0], d: [0, 0], status: [.basic, .free])
            #expect(answer.measured(Self.exact)?.primal == answer.forwarded(Self.exact)?.primal)
            return answer.forwarded(Self.exact)?.primal
        }
        let limit = 8 * 0x1p-20
        #expect(measure(8, 8 + limit, .infinity) == nil)
        #expect(measure(8, (8 + limit).nextUp, .infinity) == (8 + limit).nextUp - 8)
        #expect(measure(-8, -.infinity, -8 - limit) == nil)
        #expect(measure(-8, -.infinity, (-8 - limit).nextDown) == -8 - (-8 - limit).nextDown)
        // Below size 1 the tolerance is absolute.
        #expect(measure(0, 0x1p-20, .infinity) == nil)
        #expect(measure(0, (0x1p-20).nextUp, .infinity) == (0x1p-20).nextUp)
        // A free, a fixed and a boxed column.
        #expect(measure(1e12, -.infinity, .infinity) == nil)
        #expect(measure(3, 3, 3) == nil && measure(3, 4, 4) == 1 && measure(3, 2, 2) == 1)
    }

    /// Kills the mutant "the limit of a row is its activity's": 8 - 4 = 4 has the limit of
    /// 12, at both sides, a ranged row and an equation included.
    @Test func aRowsLimitIsTheSumOfItsTermsToTheBit() {
        func measure(_ lower: Double, _ upper: Double) -> Double? {
            let lp = denseLP(
                c: [0, 0], rows: [[2, -1]], rl: [lower], ru: [upper], xl: [-10, -10], xu: [10, 10])
            return ReviewDEF01Step1.Answer(lp: lp, x: [4, 4], y: [0], d: [0, 0, 0], status: [.basic, .atLower, .atLower])
                .forwarded(Self.exact)?.primal
        }
        let limit = 12 * 0x1p-20
        #expect(measure(-.infinity, 4 - limit) == nil)
        #expect(measure(-.infinity, (4 - limit).nextDown) == 4 - (4 - limit).nextDown)
        #expect(measure(4 + limit, .infinity) == nil)
        #expect(measure((4 + limit).nextUp, .infinity) == (4 + limit).nextUp - 4)
        #expect(measure(5, 6) == 1 && measure(1, 3) == 1 && measure(3, 5) == nil)
        #expect(measure(4, 4) == nil && measure(4.5, 4.5) == 0.5)
    }

    /// Kills the mutants "the limit of a row's dual is absolute" and "the limit of a
    /// reduced cost is its cost's alone": the sizes are |y| and |c| + sum |a y|. With the
    /// signs at a lower and an upper bound, of a free one, a fixed and a basic one.
    @Test func aReducedCostsLimitIsTheSumOfItsTermsToTheBit() {
        let lp = denseLP(c: [1], rows: [[2]], rl: [0], ru: [100], xl: [0], xu: [100])
        func measure(_ column: Double, _ columnStatus: BasisStatus, _ row: Double, _ rowStatus: BasisStatus) -> Double? {
            ReviewDEF01Step1.Answer(lp: lp, x: [1], y: [4], d: [column, row], status: [columnStatus, rowStatus])
                .forwarded(Self.exact)?.dual
        }
        // |c| + |a y| = 9, |y| = 4.
        let column = 9 * 0x1p-20
        let row = 4 * 0x1p-20
        #expect(measure(-column, .atLower, 0, .basic) == nil && measure(-column.nextUp, .atLower, 0, .basic) == column.nextUp)
        #expect(measure(column, .atUpper, 0, .basic) == nil && measure(column.nextUp, .atUpper, 0, .basic) == column.nextUp)
        #expect(measure(column, .free, 0, .basic) == nil && measure(-column.nextUp, .free, 0, .basic) == column.nextUp)
        #expect(measure(0, .basic, -row, .atLower) == nil && measure(0, .basic, -row.nextUp, .atLower) == row.nextUp)
        #expect(measure(0, .basic, row, .atUpper) == nil && measure(0, .basic, row.nextUp, .atUpper) == row.nextUp)
        #expect(measure(0, .basic, row, .free) == nil && measure(0, .basic, -row.nextUp, .free) == row.nextUp)
        // The right signs, however large; a fixed and a basic one have none.
        #expect(measure(7, .atLower, -7, .atUpper) == nil && measure(-7, .atUpper, 7, .atLower) == nil)
        #expect(measure(-7, .fixed, 7, .fixed) == nil && measure(-7, .basic, 7, .basic) == nil)
    }

    /// A status `.fixed` or a bound that is not there hides a wrong sign from the dual part;
    /// step DEF-01.2's complementarity sees it, so the whole measure does not pass it.
    @Test func whatTheDualPartCannotSeeTheWholeMeasureSees() {
        let boxed = denseLP(c: [-1], rows: [[1]], rl: [-.infinity], ru: [.infinity], xl: [0], xu: [2])
        let fixed = ReviewDEF01Step1.Answer(lp: boxed, x: [0], y: [0], d: [-1, 0], status: [.fixed, .basic])
        #expect(fixed.forwarded() == nil && fixed.measured() == OptimalityViolation(complementarity: 1))
        let open = denseLP(c: [1], rows: [[1]], rl: [-.infinity], ru: [.infinity], xl: [-.infinity], xu: [2])
        let below = ReviewDEF01Step1.Answer(lp: open, x: [0], y: [0], d: [1, 0], status: [.atLower, .basic])
        #expect(below.forwarded() == nil && below.measured() == OptimalityViolation(complementarity: 1))
    }

    /// Problems without rows, an empty row and an empty column.
    @Test func emptyProblemsAreMeasured() {
        let rowless = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [1], sense: .minimize, xl: [0], xu: [1], rl: [], ru: [])
        func answer(_ x: Double, _ status: BasisStatus) -> ReviewDEF01Step1.Answer {
            ReviewDEF01Step1.Answer(lp: rowless, x: [x], y: [], d: [1], status: [status])
        }
        #expect(answer(0, .atLower).measured() == nil)
        #expect(answer(1, .atUpper).forwarded() == Simplex.UnscaledViolation(primal: 0, dual: 1))
        #expect(answer(3, .atLower).forwarded() == Simplex.UnscaledViolation(primal: 2, dual: 0))
        let nothing = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 0, []), c: [], sense: .minimize, xl: [], xu: [], rl: [], ru: [])
        #expect(nothing.optimalityViolation(x: [], y: [], d: [], status: [], tolerances: .default) == nil)
        let emptyRow = denseLP(c: [0], rows: [[0]], rl: [1], ru: [2])
        #expect(
            ReviewDEF01Step1.Answer(lp: emptyRow, x: [0], y: [0], d: [0, 0], status: [.atLower, .basic]).forwarded()
                == Simplex.UnscaledViolation(primal: 1, dual: 0))
    }

    /// Healthy answers of both methods are clean: a degenerate vertex, free, fixed and empty
    /// columns, a ranged row, an equation, an empty row, a maximization, large numbers, at a
    /// loose, the default and a tight tolerance; and the maximization's answer with its duals
    /// in the model's own sense is not clean, so the form asked for is the minimization's.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func healthyAnswersAreClean(_ method: Simplex.Method) async throws {
        let inf = Double.infinity
        let models: [(String, CompiledLP)] = [
            ("degenerate", denseLP(c: [-1, -1], rows: [[1, 0], [1, 1], [1, 2]], rl: [-inf, -inf, -inf], ru: [1, 1, 1])),
            ("free", denseLP(c: [2, 1], rows: [[1, 1], [1, -1]], rl: [1, -3], ru: [inf, inf], xl: [-inf, -inf])),
            ("fixed", denseLP(c: [-5, 1], rows: [[1, 1]], rl: [4], ru: [inf], xl: [3, 0], xu: [3, 9])),
            ("ranged", denseLP(c: [-1, 1], rows: [[1, -1]], rl: [-2], ru: [5], xu: [100, 100])),
            ("equation", denseLP(c: [3, 1, 2], rows: [[1, 1, 1], [1, -1, 0]], rl: [6, 1], ru: [6, 1])),
            ("empty row and column", denseLP(c: [1, -1], rows: [[1, 0], [0, 0]], rl: [2, -1], ru: [inf, 1], xu: [9, 4])),
            ("maximize", denseLP(c: [3, 2], rows: [[1, 1], [1, 3]], rl: [-inf, -inf], ru: [4, 6], sense: .maximize)),
            ("large", denseLP(c: [-3e6, -2e5], rows: [[1e4, 3e3], [7, 1e5]], rl: [-inf, -inf], ru: [3e9, 1e9])),
        ]
        for (name, lp) in models {
            for tolerance in [1e-5, 1e-7, 1e-9] {
                var tolerances = Tolerances()
                tolerances.primalFeasibility = tolerance
                tolerances.dualFeasibility = tolerance
                var engine = Simplex(method, presolve: false, tolerances: tolerances)
                    .makeEngine(for: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let solved = try await engine.run(
                    method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                #expect(solved.status == .optimal, "\(name): \(solved.status)")
                let answer = ReviewDEF01Step1.Answer(
                    lp: lp, x: solved.x, y: solved.y, d: solved.d, status: solved.basis.status)
                #expect(answer.measured(tolerances) == nil, "\(name) at \(tolerance)")
                #expect(answer.forwarded(tolerances) == nil, "\(name) at \(tolerance)")
                if name == "maximize" {
                    var turned = answer
                    turned.d = answer.d.map { -$0 }
                    #expect((turned.forwarded(tolerances)?.dual ?? 0) >= 1)
                }
            }
        }
    }

    /// The forwarding function's time beside the measure before the move, on one problem of
    /// 2,000 rows, 3,000 columns and 30,000 entries. Printed; the one thing asked is that
    /// both say the same.
    @Test func theTimeOfTheMovedMeasure() {
        var random = ReviewDEF01Step1.Random(state: 5)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<3_000 { for k in 0..<10 { entries.append(((j * 7 + k * 193) % 2_000, j, random.number())) } }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2_000, cols: 3_000, entries), c: (0..<3_000).map { _ in random.number() },
            sense: .minimize, xl: [Double](repeating: -1, count: 3_000), xu: [Double](repeating: 1, count: 3_000),
            rl: [Double](repeating: -1, count: 2_000), ru: [Double](repeating: 1, count: 2_000))
        let answer = ReviewDEF01Step1.Answer(
            lp: lp, x: (0..<3_000).map { _ in random.unit() }, y: (0..<2_000).map { _ in random.unit() },
            d: (0..<5_000).map { _ in random.unit() },
            status: [BasisStatus](repeating: .basic, count: 2_000) + [BasisStatus](repeating: .atUpper, count: 3_000))
        let clock = ContinuousClock()
        var old = Duration.seconds(1_000)
        var new = Duration.seconds(1_000)
        var body = Duration.seconds(1_000)
        var local = Duration.seconds(1_000)
        for _ in 0..<5 {
            old = Swift.min(old, clock.measure { _ = answer.before() })
            new = Swift.min(new, clock.measure { _ = answer.forwarded() })
            body = Swift.min(body, clock.measure {
                _ = lp.reviewStep1Body(x: answer.x, y: answer.y, d: answer.d, status: answer.status, tolerances: .default)
            })
            local = Swift.min(local, clock.measure {
                _ = lp.reviewStep1BodyLocalMatrix(
                    x: answer.x, y: answer.y, d: answer.d, status: answer.status, tolerances: .default)
            })
        }
        #expect(answer.before() == answer.forwarded())
        print("REVIEW DEF-01.1: best of 5, before the move \(old), forwarded \(new); step 1's body in this module \(body), with the matrix in a local \(local)")
    }
}

/// The body of step DEF-01.1 in this module: as it is, and with the matrix in a local constant
/// as the measure had it before the move. For `theTimeOfTheMovedMeasure` alone.
extension CompiledLP {
    func reviewStep1Body(
        x: [Double], y: [Double], d: [Double], status: [BasisStatus], tolerances: Tolerances
    ) -> OptimalityViolation? {
        guard x.count == n, y.count == m, d.count == n + m, status.count == n + m else { return nil }
        guard x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite), d.allSatisfy(\.isFinite) else {
            return OptimalityViolation(primal: .infinity, dual: .infinity)
        }
        var worstPrimal = 0.0
        var worstDual = 0.0
        /// Records `excess` when it is above `limit` (or is not a number).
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
        var activity = [Double](repeating: 0, count: m)
        var rowTerms = [Double](repeating: 0, count: m)
        for j in 0..<n {
            var terms = Swift.abs(c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(a.values[p] * y[i])
            }
            note(
                Swift.max(xl[j] - x[j], x[j] - xu[j]),
                limit: tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])), into: &worstPrimal)
            note(wrongSign(d[j], status[j]), limit: tolerances.dualFeasibility * Swift.max(1, terms), into: &worstDual)
        }
        for i in 0..<m {
            note(
                Swift.max(rl[i] - activity[i], activity[i] - ru[i]),
                limit: tolerances.primalFeasibility * Swift.max(1, rowTerms[i]), into: &worstPrimal)
            note(
                wrongSign(d[n + i], status[n + i]),
                limit: tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i])), into: &worstDual)
        }
        guard worstPrimal > 0 || worstDual > 0 else { return nil }
        return OptimalityViolation(primal: worstPrimal, dual: worstDual)
    }

    func reviewStep1BodyLocalMatrix(
        x: [Double], y: [Double], d: [Double], status: [BasisStatus], tolerances: Tolerances
    ) -> OptimalityViolation? {
        guard x.count == n, y.count == m, d.count == n + m, status.count == n + m else { return nil }
        guard x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite), d.allSatisfy(\.isFinite) else {
            return OptimalityViolation(primal: .infinity, dual: .infinity)
        }
        let a = self.a
        var worstPrimal = 0.0
        var worstDual = 0.0
        /// Records `excess` when it is above `limit` (or is not a number).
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
        var activity = [Double](repeating: 0, count: m)
        var rowTerms = [Double](repeating: 0, count: m)
        for j in 0..<n {
            var terms = Swift.abs(c[j])
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(a.values[p] * y[i])
            }
            note(
                Swift.max(xl[j] - x[j], x[j] - xu[j]),
                limit: tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])), into: &worstPrimal)
            note(wrongSign(d[j], status[j]), limit: tolerances.dualFeasibility * Swift.max(1, terms), into: &worstDual)
        }
        for i in 0..<m {
            note(
                Swift.max(rl[i] - activity[i], activity[i] - ru[i]),
                limit: tolerances.primalFeasibility * Swift.max(1, rowTerms[i]), into: &worstPrimal)
            note(
                wrongSign(d[n + i], status[n + i]),
                limit: tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i])), into: &worstDual)
        }
        guard worstPrimal > 0 || worstDual > 0 else { return nil }
        return OptimalityViolation(primal: worstPrimal, dual: worstDual)
    }
}
