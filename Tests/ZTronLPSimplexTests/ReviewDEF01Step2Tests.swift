// Review of step DEF-01.2 (specification v0.2 §13.1, defense D1): the two basis tests of the
// measure, `basicCount` and `complementarity` (OptimalityCheck.swift). Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// Models, and what the two suites below read of an answer.
enum ReviewDEF01Step2 {
    struct Random {
        var state: UInt64
        init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1 }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
        mutating func whole(_ range: ClosedRange<Int>) -> Int {
            range.lowerBound + Int(next() % UInt64(range.count))
        }
    }

    /// min c x, A x + a·s = b, x ≥ 0, s ≥ 0, a < 0: rows `A x ≥ b` as a model in standard form
    /// writes them, right-hand sides of about `size`, A of whole numbers.
    static func surplusRows(seed: UInt64, coefficient a: Double, size: Double) -> CompiledLP {
        var random = Random(seed)
        let m = random.whole(3...6)
        let k = 2 * m
        var rows: [[Double]] = []
        for i in 0..<m {
            var surplus = [Double](repeating: 0, count: m)
            surplus[i] = a
            rows.append((0..<k).map { _ in Double(random.whole(1...9)) } + surplus)
        }
        let b = (0..<m).map { _ in Double(Int(size * (0.5 + random.unit()))) }
        let c = (0..<k).map { _ in Double(random.whole(1...50)) } + [Double](repeating: 0, count: m)
        return denseLP(c: c, rows: rows, rl: b, ru: b)
    }

    /// min (2 − 1e-11) x₀ + 3 x₁ + 3 x₂ over x₀ + x₁ + 2 x₂ ≥ 3, x₀ + 2 x₁ + x₂ ≥ 3 and the loose
    /// row `coefficient·x₀ ≤ 500·coefficient`. At (0, 1, 1) the duals are (1, 1, 0) and the
    /// reduced cost of x₀ is −1e-11.
    static func looseRow(coefficient: Double) -> CompiledLP {
        denseLP(
            c: [2 - 1e-11, 3, 3], rows: [[1, 1, 2], [1, 2, 1], [coefficient, 0, 0]], rl: [3, 3, -inf],
            ru: [inf, inf, 500 * coefficient])
    }

    /// Each column or row whose reduced cost is off its bound, with |d|, the distance from the
    /// bound and their product (what the pair is off in the objective).
    static func offBound(_ lp: CompiledLP, _ answer: SimplexAnalysis) -> [(index: Int, d: Double, gap: Double)] {
        guard let x = answer.primal, let reducedCosts = answer.reducedCosts else { return [] }
        let flip: Double = lp.sense == .maximize ? -1 : 1
        var values = x
        var activity = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { activity[Int(lp.a.rowIndex[p])] += lp.a.values[p] * x[j] }
        }
        values += activity
        let lower = lp.xl + lp.rl
        let upper = lp.xu + lp.ru
        var found: [(index: Int, d: Double, gap: Double)] = []
        for k in values.indices {
            let d = flip * reducedCosts[k]
            let gap = Swift.abs(values[k] - (d > 0 ? lower[k] : upper[k]))
            if Swift.abs(d) > 1e-7 && gap > 1e-7 { found.append((k, d, gap)) }
        }
        return found
    }
}

/// One failing test per finding, named by what should hold.
@Suite struct ReviewDEF01Step2FindingTests {
    typealias R = ReviewDEF01Step2

    /// Finding 1 (high). Rows `A x ≥ b` written in standard form, `A x − s = b`, s ≥ 0. Presolve
    /// takes s out (rule P5) and gives it back as (b − A x)/a, so at the bound 0 it comes back
    /// as the rounding of the row over its coefficient: 2.4e-7 for one unit in the last place
    /// of a row of 1e9 and the coefficient 1. `complementarity` compares that with
    /// 1e-7·max(1, |s|) = 1e-7 and reports the reduced cost, 0.15. The answer is right: the
    /// solve without presolve has the same objective. It is solved a second time with a
    /// warning that it does not hold.
    @Test func aSurplusOffItsBoundByTheRoundingOfItsRowIsNoViolation() async throws {
        for (a, size) in [(-1.0, 1e9), (-1, 1e10), (-0.1, 1e8), (-1e-3, 1e6)] {
            var alarms: [String] = []
            for seed in 0..<40 as Range<UInt64> {
                let lp = R.surplusRows(seed: seed, coefficient: a, size: size)
                let answer = try await Simplex(.dual).solve(lp)
                guard let v = answer.postsolveViolation else { continue }
                alarms.append("seed \(seed): complementarity \(v.complementarity), second solves \(answer.postsolveRepairs)")
            }
            #expect(alarms.isEmpty, "surplus coefficient \(a), rows of \(size): \(alarms.count) of 40 healthy answers reported: \(alarms)")
        }
    }

    /// Finding 2 (high). A loose singleton row 1e-4·x₀ ≤ 0.05 and a column x₀ nonbasic at 0 whose
    /// reduced cost is −1e-11, far within the dual tolerance. The dual postsolve gives the
    /// row that reduced cost over its coefficient, −1e-7 (−1e-5 with the coefficient 1e-6),
    /// on a row whose logical is basic, and `complementarity` reports it. The solve without
    /// presolve ends at the same point and the same basis and its answer measures clean.
    @Test func theDualALooseRowGetsFromAReducedCostWithinToleranceIsNoViolation() async throws {
        for coefficient in [1e-4, 1e-6] {
            let answer = try await Simplex(.dual).solve(R.looseRow(coefficient: coefficient))
            #expect(
                answer.postsolveViolation == nil && answer.postsolveRepairs == 0,
                "coefficient \(coefficient): \(String(describing: answer.postsolveViolation)), second solves \(answer.postsolveRepairs)")
        }
    }

    /// Finding 3 (low). A basis with an entry missing, or none at all, has fewer than m basic
    /// entries and passes as an answer that holds: arrays that do not fit are "not
    /// measured", and `nil` is also the word for "holds".
    @Test func anOptimalAnswerWithoutAWholeBasisIsCaught() async throws {
        let lp = R.looseRow(coefficient: 1)
        let answer = try await Simplex(.dual).solve(lp)
        for status in [[BasisStatus](), [BasisStatus](answer.basis.status.dropLast())] {
            let cut = SimplexAnalysis(
                base: answer.base, method: answer.method, basis: Basis(status: status, basic: []),
                iterations: answer.iterations, phase1Iterations: answer.phase1Iterations,
                refactorizations: answer.refactorizations, degeneracy: answer.degeneracy, primalRay: nil, dualRay: nil)
            #expect(
                Simplex.postsolveViolation(of: cut, on: lp, tolerances: .default) != nil,
                "\(status.count) statuses for \(lp.n + lp.m) columns and rows")
        }
    }

    /// Finding 4 (low, beyond the row's words). The count is right and every reduced cost is 0,
    /// but the nonbasic x₀ is at 1 where its status says 0: the basis returned is not the
    /// point's (its vertex is (0, 1)). Neither basis test sees it.
    @Test func aNonbasicColumnAwayFromTheBoundOfItsStatusIsCaught() {
        let lp = denseLP(c: [0, 0], rows: [[1, 1]], rl: [1], ru: [inf], xl: [0, 0], xu: [2, 2])
        #expect(
            lp.optimalityViolation(
                x: [1, 1], y: [0], d: [0, 0, 0], status: [.atLower, .basic, .atLower], tolerances: .default) != nil)
    }
}

/// What was checked and found right.
@Suite struct ReviewDEF01Step2ConfirmationTests {
    typealias R = ReviewDEF01Step2

    /// The two basis tests written a second time, from §13.1 alone: per column and row, the
    /// value, the reduced cost, the two allowances, and the bound the sign names.
    static func byHand(
        _ lp: CompiledLP, x: [Double], y: [Double], d: [Double], status: [BasisStatus], tolerances: Tolerances
    ) -> (complementarity: Double, count: Int) {
        var value = x + [Double](repeating: 0, count: lp.m)
        var size = x.map { Swift.abs($0) } + [Double](repeating: 0, count: lp.m)
        var terms = lp.c.map { Swift.abs($0) } + y.map { Swift.abs($0) }
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                value[lp.n + i] += lp.a.values[p] * x[j]
                size[lp.n + i] += Swift.abs(lp.a.values[p] * x[j])
                terms[j] += Swift.abs(lp.a.values[p] * y[i])
            }
        }
        var worst = 0.0
        for k in value.indices where Swift.abs(d[k]) > tolerances.dualFeasibility * Swift.max(1, terms[k]) {
            let lower = k < lp.n ? lp.xl[k] : lp.rl[k - lp.n]
            let upper = k < lp.n ? lp.xu[k] : lp.ru[k - lp.n]
            let bound = d[k] > 0 ? lower : upper
            let at = bound.isFinite && Swift.abs(value[k] - bound) <= tolerances.primalFeasibility * Swift.max(1, size[k])
            if !at { worst = Swift.max(worst, Swift.abs(d[k])) }
        }
        return (worst, status.filter { $0 == .basic }.count - lp.m)
    }

    /// The sign rule on every class of column and of row (boxed, one-sided, free, fixed or an
    /// equation), at every place of the value, for both signs and all five statuses.
    @Test func theSignNamesTheBoundOnEveryClass() {
        let classes: [(Double, Double)] = [(1, 3), (1, inf), (-inf, 3), (-inf, inf), (2, 2)]
        for (lower, upper) in classes {
            for value in [1.0, 2, 3] where value >= lower && value <= upper {
                for sign in [1.0, -1] {
                    for status in [BasisStatus.basic, .atLower, .atUpper, .free, .fixed] {
                        let bound = sign > 0 ? lower : upper
                        let expected = value == bound ? 0.0 : 0.5
                        let column = denseLP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [lower], xu: [upper])
                        let ofColumn = column.optimalityViolation(
                            x: [value], y: [0], d: [0.5 * sign, 0], status: [status, .basic], tolerances: .default)
                        #expect((ofColumn?.complementarity ?? 0) == expected, "column [\(lower), \(upper)] at \(value), sign \(sign), \(status)")
                        let row = denseLP(c: [0], rows: [[1]], rl: [lower], ru: [upper], xl: [-inf], xu: [inf])
                        let ofRow = row.optimalityViolation(
                            x: [value], y: [0.5 * sign], d: [0, 0.5 * sign], status: [.basic, status], tolerances: .default)
                        #expect((ofRow?.complementarity ?? 0) == expected, "row [\(lower), \(upper)] at \(value), sign \(sign), \(status)")
                    }
                }
            }
        }
    }

    /// The four allowances, just inside and just outside: the primal one is relative to |x_j|
    /// and to the row's terms, the dual one to the column's terms and to |y_i|; both are
    /// absolute below 1 and follow the caller's tolerances. (The step's own tests have
    /// quantities of size 1 at most.)
    @Test func theAllowancesAreTheOnesOfThePrimalAndTheDualMeasure() {
        func column(x: Double, lower: Double, d: Double, c: Double, tolerances: Tolerances = .default) -> Double {
            let lp = denseLP(c: [c], rows: [[1]], rl: [-inf], ru: [inf], xl: [lower], xu: [inf])
            return lp.optimalityViolation(x: [x], y: [0], d: [d, 0], status: [.atLower, .basic], tolerances: tolerances)?.complementarity ?? 0
        }
        #expect(column(x: 0.9e-7, lower: 0, d: 1, c: 1) == 0 && column(x: 1.1e-7, lower: 0, d: 1, c: 1) == 1)
        #expect(column(x: 1_000_000.05, lower: 1e6, d: 1, c: 1) == 0 && column(x: 1_000_000.2, lower: 1e6, d: 1, c: 1) == 1)
        #expect(column(x: 5, lower: 0, d: 0.9e-7, c: 1) == 0 && column(x: 5, lower: 0, d: 1.1e-7, c: 1) == 1.1e-7)
        #expect(column(x: 5, lower: 0, d: 0.05, c: 1e6) == 0 && column(x: 5, lower: 0, d: 0.2, c: 1e6) == 0.2)
        func row(activity terms: (Double, Double), lower: Double, y: Double) -> Double {
            let lp = denseLP(c: [0, 0], rows: [[1, 1]], rl: [lower], ru: [inf], xl: [-inf, -inf], xu: [inf, inf])
            return lp.optimalityViolation(
                x: [terms.0, terms.1], y: [y], d: [0, 0, y], status: [.basic, .free, .atLower], tolerances: .default)?.complementarity ?? 0
        }
        #expect(row(activity: (0.5, 0.5 + 0.9e-7), lower: 1, y: 1) == 0 && row(activity: (0.5, 0.5 + 1.2e-7), lower: 1, y: 1) == 1)
        #expect(row(activity: (1e6, -1e6 + 0.1), lower: 0, y: 1) == 0 && row(activity: (1e6, -1e6 + 0.3), lower: 0, y: 1) == 1)
        #expect(row(activity: (5, 0), lower: 0, y: 0.9e-7) == 0 && row(activity: (5, 0), lower: 0, y: 1.1e-7) == 1.1e-7)
        #expect(row(activity: (5, 0), lower: 0, y: 1e9) == 1e9)
        var loose = Tolerances.default
        loose.primalFeasibility = 1e-3
        loose.dualFeasibility = 1e-2
        #expect(column(x: 0.9e-3, lower: 0, d: 1, c: 1, tolerances: loose) == 0 && column(x: 1.1e-3, lower: 0, d: 1, c: 1, tolerances: loose) == 1)
        #expect(column(x: 5, lower: 0, d: 0.9e-2, c: 1, tolerances: loose) == 0 && column(x: 5, lower: 0, d: 1.1e-2, c: 1, tolerances: loose) == 1.1e-2)
        var tight = Tolerances.default
        tight.primalFeasibility = 1e-10
        tight.dualFeasibility = 1e-11
        #expect(column(x: 0.9e-10, lower: 0, d: 1, c: 1, tolerances: tight) == 0 && column(x: 1.1e-10, lower: 0, d: 1, c: 1, tolerances: tight) == 1)
        #expect(column(x: 5, lower: 0, d: 1.1e-11, c: 1, tolerances: tight) == 1.1e-11)
    }

    /// The measure against the second writing of it, on the planted family's answers (both
    /// senses of the objective are in it) as solved and each with one nonbasic column of a
    /// reduced cost above 1e-3 moved to the middle of its range (or by 1): the clean ones
    /// report nothing, each moved one at least that reduced cost, whatever its status says.
    @Test func aColumnMovedOffItsBoundIsCaughtOnTheFamily() async throws {
        var moved = 0
        var maximized = 0
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let lp = member.planted.lp
            let answer = try await Simplex(.dual).solve(lp)
            guard let x = answer.primal, let dual = answer.dual, let reducedCosts = answer.reducedCosts else { continue }
            if lp.sense == .maximize { maximized += 1 }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            let y = dual.map { flip * $0 }
            let d = reducedCosts.map { flip * $0 }
            let status = answer.basis.status
            #expect(lp.optimalityViolation(x: x, y: y, d: d, status: status, tolerances: .default) == nil, "seed \(member.seed)")
            let clean = Self.byHand(lp, x: x, y: y, d: d, status: status, tolerances: .default)
            #expect(clean == (0, 0), "seed \(member.seed): \(clean)")
            for j in 0..<lp.n where Swift.abs(d[j]) > 1e-3 && lp.xl[j] < lp.xu[j] {
                var off = x
                off[j] = lp.xl[j].isFinite && lp.xu[j].isFinite ? (lp.xl[j] + lp.xu[j]) / 2 : x[j] + (d[j] > 0 ? 1 : -1)
                let terms = Swift.abs(lp.c[j]) + 1
                guard Swift.abs(d[j]) > 1e-5 * terms, Swift.abs(off[j] - x[j]) > 1e-5 * Swift.max(1, Swift.abs(off[j])) else { continue }
                let measured = lp.optimalityViolation(x: off, y: y, d: d, status: status, tolerances: .default)
                let expected = Self.byHand(lp, x: off, y: y, d: d, status: status, tolerances: .default)
                #expect(measured?.complementarity == expected.complementarity && measured?.basicCount == 0, "seed \(member.seed), column \(j)")
                #expect((measured?.complementarity ?? 0) >= Swift.abs(d[j]), "seed \(member.seed), column \(j)")
                moved += 1
            }
            // The count, one basic entry fewer and one more.
            var short = status
            if let k = short.firstIndex(of: .basic) { short[k] = .fixed }
            #expect(lp.optimalityViolation(x: x, y: y, d: d, status: short, tolerances: .default)?.basicCount == -1)
            var long = status
            if let k = long.firstIndex(where: { $0 != .basic }) { long[k] = .basic }
            #expect(lp.optimalityViolation(x: x, y: y, d: d, status: long, tolerances: .default)
                == OptimalityViolation(primal: 0, dual: 0, complementarity: 0, basicCount: 1))
        }
        #expect(moved >= 200 && maximized >= 5, "\(moved) moved, \(maximized) maximizations")
        print("REVIEW DEF-01.2: \(moved) columns moved, \(maximized) maximizations")
    }

    /// What the dual measure does not see and this one does: a wrong reduced cost behind the
    /// statuses `.fixed` and `.basic`, which have no sign rule.
    @Test func aStatusWithoutASignRuleDoesNotHideAReducedCost() {
        let lp = denseLP(c: [-1, 0], rows: [[1, 1]], rl: [-inf], ru: [10], xl: [0, 0], xu: [2, 2])
        for status in [BasisStatus.fixed, .basic] {
            let v = lp.optimalityViolation(x: [0, 0], y: [0], d: [-1, 0, 0], status: [status, .atLower, .basic], tolerances: .default)
            #expect(v?.dual == 0 && v?.complementarity == 1, "\(status): \(String(describing: v))")
        }
    }

    /// Answers of shapes the family lacks hold and are not repaired: an empty row and an
    /// empty column, a fixed column, an equation, a ranged row, a free column, a degenerate
    /// optimum, a maximization, a model presolve solves alone, one it removes nothing from.
    @Test(arguments: bothMethods) func smallShapesAreClean(_ method: Simplex.Method) async throws {
        let models: [(String, CompiledLP)] = [
            ("empty row and column", denseLP(c: [1, -1, 2], rows: [[1, 0, 1], [0, 0, 0]], rl: [1, -1], ru: [inf, 1], xu: [5, 5, 5])),
            ("fixed column", denseLP(c: [-3, 1, 1], rows: [[1, 1, 2], [1, 2, 1]], rl: [4, 4], ru: [inf, inf], xl: [1, 0, 0], xu: [1, 9, 9])),
            ("fixed column, positive cost", denseLP(c: [30, 1, 1], rows: [[1, 1, 2], [1, 2, 1]], rl: [4, 4], ru: [inf, inf], xl: [1, 0, 0], xu: [1, 9, 9])),
            ("equations", denseLP(c: [1, 2, 3], rows: [[1, 1, 1], [1, -1, 2]], rl: [4, 1], ru: [4, 1])),
            ("ranged row", denseLP(c: [-1, -2, 1], rows: [[1, 1, 1], [1, 3, -1]], rl: [1, 2], ru: [4, 6])),
            ("free column", denseLP(c: [1, 2, 1], rows: [[1, 1, 1], [1, -1, 2]], rl: [4, 1], ru: [inf, inf], xl: [-inf, 0, 0])),
            ("degenerate", denseLP(c: [1, 1, 1], rows: [[1, 1, 0], [0, 1, 1], [1, 0, 1], [1, 1, 1]], rl: [2, 2, 2, 3], ru: [inf, inf, inf, inf])),
            ("maximization", denseLP(c: [3, 5, 1], rows: [[1, 0, 1], [0, 2, 1], [3, 2, 4]], rl: [-inf, -inf, -inf], ru: [4, 12, 18], sense: .maximize)),
            ("bounds only", denseLP(c: [1, -1], rows: [[2, 0], [0, 4]], rl: [1, -inf], ru: [inf, 2])),
        ]
        for (name, lp) in models {
            let answer = try await Simplex(method).solve(lp)
            #expect(answer.status == .optimal, "\(name): \(answer.status)")
            #expect(answer.postsolveViolation == nil && answer.postsolveRepairs == 0, "\(name): \(String(describing: answer.postsolveViolation))")
            #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil, "\(name)")
        }
    }

    /// Findings 1 and 2 are healthy answers. 1: every surplus reported is off its bound by at
    /// most 8 rounding units of its row's terms over its coefficient, the pair is off the
    /// optimum by less than 1e-15 of it, and the solve without presolve has that objective and
    /// measures clean. 2: the same point, the same basis and a clean measure without presolve;
    /// the reduced answer measures clean on the reduced problem.
    @Test func theAnswersOfTheTwoHighFindingsAreHealthy() async throws {
        var reported = 0
        var largestUnits = 0.0
        for (a, size) in [(-1.0, 1e9), (-1, 1e10), (-0.1, 1e8), (-1e-3, 1e6)] {
            for seed in 0..<40 as Range<UInt64> {
                let lp = R.surplusRows(seed: seed, coefficient: a, size: size)
                let answer = try await Simplex(.dual).solve(lp)
                guard answer.postsolveViolation != nil else { continue }
                let pre = Presolve.run(lp)
                let inner = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                let y = pre.expandDual(inner.dual ?? [])
                var base = inner.base
                base.primal = pre.expandPrimal(inner.primal ?? [])
                base.dual = y
                base.reducedCosts = lp.reducedCosts(forDuals: y)
                let first = SimplexAnalysis(
                    base: base, method: .dual, basis: pre.expandBasis(inner.basis, duals: inner.dual ?? [], primal: inner.primal ?? []),
                    iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
                #expect(Simplex.postsolveViolation(of: first, on: lp, tolerances: .default) == answer.postsolveViolation)
                let plain = try await Simplex(.dual, presolve: false).solve(lp)
                #expect(Simplex.postsolveViolation(of: plain, on: lp, tolerances: .default) == nil)
                let optimum = plain.objectiveValue ?? .nan
                #expect(Swift.abs(lp.objective(at: base.primal ?? []) - optimum) <= 1e-14 * optimum)
                let off = R.offBound(lp, first)
                #expect(!off.isEmpty)
                for entry in off {
                    #expect(entry.index >= lp.n - lp.m && entry.index < lp.n, "not a surplus column: \(entry)")
                    let i = entry.index - (lp.n - lp.m)
                    let units = Swift.abs(a) * entry.gap / (lp.rl[i] * Double.ulpOfOne)
                    largestUnits = Swift.max(largestUnits, units)
                    #expect(units <= 8 && Swift.abs(entry.d) * entry.gap <= 1e-15 * optimum, "\(entry), \(units) units")
                    if a == -1 { print("REVIEW DEF-01.2: rows of \(size), seed \(seed): surplus \(entry.gap), reduced cost \(entry.d), objective \(optimum)") }
                }
                reported += 1
            }
        }
        print("REVIEW DEF-01.2: \(reported) of 160 healthy answers reported, off by at most \(largestUnits) units")
        for coefficient in [1e-4, 1e-6] {
            let lp = R.looseRow(coefficient: coefficient)
            let pre = Presolve.run(lp)
            let inner = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            #expect(Simplex.postsolveViolation(of: inner, on: pre.reduced, tolerances: .default) == nil)
            let plain = try await Simplex(.dual, presolve: false).solve(lp)
            #expect(Simplex.postsolveViolation(of: plain, on: lp, tolerances: .default) == nil)
            #expect(plain.primal == [0, 1, 1] && pre.expandPrimal(inner.primal ?? []) == [0, 1, 1])
            #expect(pre.expandBasis(inner.basis, duals: inner.dual ?? [], primal: inner.primal ?? []).status == plain.basis.status)
        }
    }

    /// Tighter and looser tolerances of the caller raise no alarm on the planted family.
    @Test(arguments: [1e-4, 1e-9, 1e-10, 1e-12]) func theFamilyIsCleanAtOtherTolerances(_ tolerance: Double) async throws {
        var tolerances = Tolerances.default
        tolerances.primalFeasibility = tolerance
        tolerances.dualFeasibility = tolerance
        for member in PresolveRoundTripTests.plantedFamily(count: 60).members {
            let answer = try await Simplex(.dual, tolerances: tolerances).solve(member.planted.lp)
            #expect(answer.status == .optimal && answer.postsolveViolation == nil, "seed \(member.seed): \(String(describing: answer.postsolveViolation))")
        }
    }

    /// What one measure costs beside the solve it follows (printed; no limit is asked).
    @Test func theCostOfTheMeasure() async throws {
        for name in ["israel", "scagr7", "beaconfd"] {
            let lp = try NetlibFixtures.load(name)
            let clock = ContinuousClock()
            let begun = clock.now
            let answer = try await Simplex(.dual).solve(lp)
            let solved = clock.now - begun
            let measuring = clock.now
            #expect(Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) == nil)
            print("REVIEW DEF-01.2: \(name), the solve \(solved), the measure \(clock.now - measuring)")
        }
    }
}
