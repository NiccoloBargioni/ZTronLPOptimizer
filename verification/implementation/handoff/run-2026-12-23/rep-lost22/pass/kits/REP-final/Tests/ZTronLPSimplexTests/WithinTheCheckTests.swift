// The answers of the default LP solve against the independent checker of specification v0.2 §13.4:
// an optimal point that it refuses is replaced by a nearer one where there is one
// (`Simplex.withinTheCheck`; repair of `anOptimumOfTheDefaultLPSolveIsWithinTheCheckersLimit` in
// `PresolveGrowthRepairFindingSearchTests`, §13.17 item 80). Both directions: what the checker
// refuses gets nearer, and what is right stays as it is. The families of the search's target are in
// `WithinTheCheckFamiliesTests`.

import Foundation
import Testing
@testable import ZTronLPCore
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The two families of the group review of DEF-04 with rows whose terms cancel (`cancel`, and
/// `cancelmip` as its relaxation), word for word: pairs of terms of 1e5 to 1e10 against a side of
/// the order of 1. The rounding of such a row's terms can be above the checker's limit.
enum CancellingRows {
    struct Random {
        var s: UInt64
        init(_ s: UInt64) { self.s = s &* 0x9E37_79B9_7F4A_7C15 ^ 0x1234_5678 }
        mutating func u() -> Double {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) * 0x1p-53
        }
        mutating func i(_ a: Int, _ b: Int) -> Int { a + Int(u() * Double(b - a + 1)) }
        mutating func dec(_ a: Double, _ b: Double, _ digits: Int) -> Double {
            let v = a + (b - a) * u(); return Double(String(format: "%.\(digits)f", v))!
        }
        mutating func pow(_ a: Int, _ b: Int) -> Double { Foundation.pow(10, Double(i(a, b))) }
    }

    static func lp(_ k: Int, mixed: Bool = false) -> CompiledLP {
        var r = Random(UInt64(k) &+ 7_000_000)
        let inf = Double.infinity
        // Pairs of terms of 1e5 to 1e10 that cancel: the row's side is small beside its terms.
        let pairs = r.i(2, 5), n = 2 * pairs + r.i(0, 3), m = r.i(2, 6)
        var x0 = [Double](), xu = [Double](), ints = [Int32]()
        for j in 0..<n {
            if mixed && j >= 2 * pairs { ints.append(Int32(j)); let u = Double(r.i(1, 5)); xu.append(u); x0.append(Double(r.i(0, Int(u)))) }
            else { let u = r.pow(-1, 2) * r.dec(0.5, 2, 6); xu.append(u); x0.append(u * (r.u() < 0.2 ? 1 : r.dec(0.05, 1, 3))) }
        }
        var rows = [(entries: [(Int, Double)], lower: Double, upper: Double)]()
        for _ in 0..<m {
            var e = [(Int, Double)](); var act = 0.0
            for p in 0..<pairs where r.u() < 0.7 {
                let a = r.dec(1, 9, 3) * r.pow(5, 10)
                // The second coefficient makes the pair's sum at the known point small: a x0 - b x1 of the order of 1.
                let b = (a * x0[2 * p] - r.dec(-3, 3, 2)) / x0[2 * p + 1]
                e.append((2 * p, a)); e.append((2 * p + 1, -b))
                act += a * x0[2 * p]; act += -b * x0[2 * p + 1]
            }
            for j in (2 * pairs)..<n where r.u() < 0.5 { let v = r.dec(-9, 9, 2); if v != 0 { e.append((j, v)); act += v * x0[j] } }
            if e.isEmpty { continue }
            let q = r.u(), slack = r.u() < 0.6 ? 0 : r.dec(0, 2, 3)
            if q < 0.3 { rows.append((e, act, act)) } else if q < 0.65 { rows.append((e, act - slack, inf)) } else { rows.append((e, -inf, act + slack)) }
        }
        if rows.isEmpty { rows = [([(0, 1.0)], -inf, xu[0])] }
        let c = (0..<n).map { _ in r.dec(-5, 5, 3) }
        let entries = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: c, xl: .init(repeating: 0, count: n), xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: ints).relaxed()
    }
}

@Suite struct WithinTheCheckTests {
    static let inf = Double.infinity

    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]
    ) -> CompiledLP {
        let entries = rows.enumerated().flatMap { i, row in
            row.enumerated().filter { $0.element != 0 }.map { (row: i, col: $0.offset, value: $0.element) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru,
            integerColumns: [])
    }

    /// Model 294 of the finding, at five decades: no point holds it, by 1.86e-8 of the sides of its
    /// rows (exact arithmetic), and the vertex that the engine calls optimal misses row 2 by
    /// 1.049e-6. HiGHS 1.16.1 answers "Infeasible", with presolve and without.
    static let moved294 = model(
        [
            [0, 1, 0, 0, 0, -78.32],
            [0, 0, 0, 0, 593.31, 1],
            [0, 2.5, 0, 4.3, -3.2, -0.7],
            [0, 0, 1.7, -3, 2.3, -4.8],
            [0, 0, 0, 0, -4, 0],
            [0, -2.3, 4.9, 0, 0, 1.8],
            [4.1, 0, 0, 1, 0, 4.2],
        ],
        rl: [292.719, 2940.913, -inf, -inf, -inf, -inf, -inf],
        ru: [292.719, 2940.913, 0.09989700008973923, 18.967143268089476, -19.852, -39.27285792008203, -3.8624223021363826],
        c: [-1.1, 0.2, 4.3, -0.1, 2.9, -1.5],
        xl: [0.5840984163371772, 4.146610400036025, -4.715, -2.0214503107115274, 4.963, -6.25458536460798],
        xu: [2.8709914317267073, 5.6502523511061575, -3.751975468743746, 4.698860826003639, 8.611976094128625, 0.2467749317046044])

    /// The relaxation of the model of `aModelBeyondTheCheckersLimitIsStillCalledInfeasible`
    /// (`PresolveGrowthRepairFindingSearchTests`): every point misses a row by 3.4 times the limit.
    static let beyond = model(
        [[1, 0.003], [1e6, 3000.0000001500002], [3000, 9.000000000000002], [3000, 9], [1, -1]],
        rl: [-0.0005, -0.00015, 3e-6, -inf, -inf], ru: [inf, -0.00015, inf, 9e-7, 3], c: [0.5, 0], xl: [-1e4, 0], xu: [1e4, 10])

    /// The largest miss of a bound or a side at `x`, as a multiple of what the checker allows:
    /// 1e-6 times max(1, its size).
    static func miss(_ x: [Double], _ lp: CompiledLP) -> Double {
        let activity = lp.compensatedRowActivity(at: x)
        var worst = 0.0
        func see(_ value: Double, _ lower: Double, _ upper: Double) {
            if lower.isFinite { worst = max(worst, (lower - value) / (1e-6 * max(1, abs(lower)))) }
            if upper.isFinite { worst = max(worst, (value - upper) / (1e-6 * max(1, abs(upper)))) }
        }
        for j in 0..<lp.n { see(x[j], lp.xl[j], lp.xu[j]) }
        for i in 0..<lp.m { see(activity[i], lp.rl[i], lp.ru[i]) }
        return worst
    }

    static func isWarned(_ answer: SimplexAnalysis) -> Bool {
        answer.warnings.contains { $0.contains("that the checker allows") }
    }

    /// The defect: the optimum within the engine's tolerance is 1.049 times the limit away, and the
    /// answer is now the optimum of the rows moved out by 0.037 of the limit, twice what a point
    /// needs. In exact arithmetic that optimum is −2.522445013765135.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func anOptimumBeyondTheLimitIsReplacedByANearerOne(_ method: Simplex.Method, presolve: Bool) async throws {
        let lp = Self.moved294
        let answer = try await Simplex(method, presolve: presolve).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        let point = try #require(answer.primal)
        #expect(Self.miss(point, lp) <= 0.04, "\(Self.miss(point, lp))")
        #expect(abs((answer.objectiveValue ?? .nan) + 2.522445013765135) <= 1e-9, "\(String(describing: answer.objectiveValue))")
        #expect(answer.objectiveValue == lp.objective(at: point) && answer.bound == answer.objectiveValue)
        let measured = lp.maxViolation(at: point)
        #expect(answer.violation?.bounds == measured.bounds && answer.violation?.rows == measured.rows)
        #expect(answer.basis.basic.count == lp.m)
        #expect(answer.warnings.filter { $0.contains("with the sides of the rows moved out by 0.037") }.count == 1, "\(answer.warnings)")
    }

    /// Where no point is within the limit there is none to return. Re-read on 2026-12-24: until then
    /// the answer stayed as it was, `.optimal` at −0.0149999995, with a warning that ended "the answer
    /// is as it was" and said how far the certificate holds, 3.4 times the limit. A certificate that
    /// holds so far proves that the checker accepts no point, and the answer is "infeasible"
    /// (`NoAcceptedPointTests`).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func anOptimumThatNoPointWithinTheLimitCanReplaceStaysAndSaysSo(_ method: Simplex.Method) async throws {
        let lp = Self.beyond
        let answer = try await Simplex(method).solve(lp, context: SolveContext())
        #expect(answer.status == .infeasible, "\(answer.status)")
        #expect(answer.objectiveValue == nil)
        let least = Simplex.shareThatUndoes(answer.dualRay ?? [], on: lp) ?? 0
        #expect(least > 3.4 && least < 3.5, "\(least)")
        #expect(answer.warnings.contains { $0.contains("that the checker allows") && $0.hasSuffix("it accepts no point") }, "\(answer.warnings)")
    }

    /// A caller whose own tolerance is as wide as the limit gets what was asked for: the answer is not
    /// solved again.
    @Test func aToleranceAsWideAsTheLimitIsLeftAlone() async throws {
        var wide = Tolerances()
        wide.primalFeasibility = 1e-6
        let answer = try await Simplex(tolerances: wide).solve(Self.moved294, context: SolveContext())
        #expect(answer.status == .optimal && !Self.isWarned(answer), "\(answer.status) \(answer.warnings)")
        #expect(Self.miss(answer.primal ?? [], Self.moved294) > 1)
    }

    /// The model that maximises the negated objective is the same problem in the minimization form,
    /// which `CompiledLP.c` holds: it has the same answer, what stands of it and what is replaced (58,
    /// 378), with the signs of its own sense.
    @Test(arguments: [58, 79, 194, 237, 263, 322, 325, 333, 378, 398])
    func theMaximisedTwinHasTheSameAnswer(_ k: Int) async throws {
        let lp = CancellingRows.lp(k)
        let twin = CompiledLP(a: lp.a, c: lp.c, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
        for method in [Simplex.Method.dual, .primal] {
            let answer = try await Simplex(method).solve(lp, context: SolveContext())
            let other = try await Simplex(method).solve(twin, context: SolveContext())
            #expect(answer.status == other.status && answer.primal == other.primal, "\(method)")
            #expect(answer.objectiveValue == other.objectiveValue.map { -$0 }, "\(method)")
            #expect(answer.dual == other.dual.map { $0.map { -$0 } }, "\(method)")
            #expect(Self.isWarned(answer) && Self.isWarned(other), "\(method)")
        }
    }

    /// Healthy input: rows and columns of the size of 1 to 1e4, and no answer is solved again.
    /// Every optimum is the planted one, at a point the checker accepts.
    @Test func anOptimumThatTheCheckerAcceptsIsNotSolvedAgain() async throws {
        for seed in 0..<200 {
            let planted = ReviewDEF01Group.healthy(25 * (seed / 10) + seed % 10)
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(planted.lp, context: SolveContext())
                #expect(answer.status == .optimal && !Self.isWarned(answer), "\(seed) \(method): \(answer.status) \(answer.warnings)")
                #expect(Self.miss(answer.primal ?? [], planted.lp) <= 1, "\(seed) \(method)")
                let apart = abs((answer.objectiveValue ?? .nan) - planted.objective) / max(1, abs(planted.objective))
                #expect(apart <= 1e-9, "\(seed) \(method): \(apart)")
            }
        }
    }

    /// A run that fails among terms of 1e11 ends "optimal" at a point that is nearer and worth less:
    /// on each of these models one was found (on 194 at −55.796, within the limit), and its duals
    /// seem to prove it, because `CompiledLP.dualBound` leaves the term of a small multiplier out
    /// that is worth more than the objective there. The answers are the optima in exact arithmetic.
    @Test(arguments: [
        (79, -150.90360862648117), (194, -67.26618481477105), (237, -200.78240810474955), (263, -532.511619793438),
        (322, -529.4851021194906), (325, -308.235228381988), (333, -370.490214927057), (398, -67.07814364522234),
    ], [Simplex.Method.dual, .primal])
    func aNearerPointThatIsWorthLessIsNotTaken(_ model: (k: Int, optimum: Double), _ method: Simplex.Method) async throws {
        let answer = try await Simplex(method).solve(CancellingRows.lp(model.k), context: SolveContext())
        #expect(answer.status == .optimal && Self.isWarned(answer), "\(answer.status) \(answer.warnings)")
        #expect(abs((answer.objectiveValue ?? .nan) - model.optimum) <= 1e-9 * abs(model.optimum), "\(String(describing: answer.objectiveValue))")
    }

    /// An answer below what every point is worth, because its own misses a row by 1.1 and by 30, is
    /// replaced by the optimum (exact arithmetic), although the rounding of the row's terms keeps
    /// that beyond the limit too. The answers were −96.200 and −227.763. (HiGHS 1.16.1: −64.91807
    /// and −206.71349, at points that miss a row by 2,023 and 677 times the limit.)
    @Test(arguments: [(58, -64.91795274638238), (378, -206.71481578776292)])
    func anOptimumThatNoPointIsWorthIsReplaced(_ model: (k: Int, optimum: Double)) async throws {
        let lp = CancellingRows.lp(model.k)
        let answer = try await Simplex().solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(abs((answer.objectiveValue ?? .nan) - model.optimum) <= 2e-5 * abs(model.optimum), "\(String(describing: answer.objectiveValue))")
        #expect(Self.miss(answer.primal ?? [], lp) <= 300, "\(Self.miss(answer.primal ?? [], lp))")
    }

    /// The seeded families of the repair, 1,600 solves of LPs with rows whose terms cancel. Before
    /// the repair the same number was optimal, and 127, 127, 71 and 68 of the points were beyond the
    /// limit. (One more is optimal in each of the first two, which had 498 and 497, since a solve goes on
    /// from a claim of "infeasible" that nothing proves, `Simplex.pastTheCertificate`. And one more in
    /// each but the third, which had 499, 498 and 297 with 117, 118 and 65 beyond the limit, since a solve
    /// that ends without an answer asks for one once more, `Simplex.provedAnswer` and
    /// `Simplex.orWithoutPresolve`.)
    @Test(arguments: [
        (mixed: false, method: Simplex.Method.dual, optimal: 500, beyond: 118), (false, .primal, 499, 118),
        (true, .dual, 299, 64), (true, .primal, 298, 65),
    ])
    func theModelsWhoseTermsCancelKeepTheirOptima(_ set: (mixed: Bool, method: Simplex.Method, optimal: Int, beyond: Int)) async throws {
        var optimal = 0, beyond = 0
        for k in 0..<(set.mixed ? 300 : 500) {
            let lp = CancellingRows.lp(k, mixed: set.mixed)
            let answer = try await Simplex(set.method).solve(lp, context: SolveContext())
            guard answer.status == .optimal else { continue }
            optimal += 1
            let miss = Self.miss(answer.primal ?? [], lp)
            if miss > 1 { beyond += 1 }
            // A point beyond the limit is never returned without a word.
            #expect(miss <= 1 || Self.isWarned(answer), "\(k): \(miss)")
        }
        #expect(optimal == set.optimal && beyond <= set.beyond, "\(optimal) optimal, \(beyond) beyond the limit")
    }

    /// 1,995 healthy LPs with a planted optimum whose rows and columns are spread over 4, 6 and 8
    /// decades: every optimum stays the planted one. Before the repair the same number was optimal
    /// and 26, 26, 23, 21, 26, 15, 22 and 23 of the points were beyond the limit. (253, 254, 254, 255, 254,
    /// 239, 239 and 238 were optimal, with 21 beyond the limit in the second slice, before a solve that ends
    /// without an answer asked for one once more, `Simplex.provedAnswer` and `Simplex.orWithoutPresolve`: the
    /// seven more are the problems 17, 395, 647, 1021, 2274, 3197 and 3324.)
    @Test(arguments: [
        (index: 0, optimal: 255, beyond: 21), (1, 255, 22), (2, 255, 20), (3, 255, 17), (4, 255, 24), (5, 239, 12),
        (6, 239, 20), (7, 240, 17),
    ])
    func theWidePlantedModelsKeepTheirOptima(_ slice: (index: Int, optimal: Int, beyond: Int)) async throws {
        var optimal = 0, beyond = 0
        for k in 0..<3334 where (k / 5) % 5 >= 2 && (k / 25) % 8 == slice.index {
            let planted = ReviewDEF01Group.healthy(k)
            let answer = try await Simplex().solve(planted.lp, context: SolveContext())
            guard answer.status == .optimal else { continue }
            optimal += 1
            if Self.miss(answer.primal ?? [], planted.lp) > 1 {
                beyond += 1
                #expect(Self.isWarned(answer), "\(k)")
            }
            let apart = abs((answer.objectiveValue ?? .nan) - planted.objective) / max(1, abs(planted.objective))
            #expect(apart <= 1e-6, "\(k): \(apart)")
        }
        #expect(optimal == slice.optimal && beyond <= slice.beyond, "\(optimal) optimal, \(beyond) beyond the limit")
    }
}
