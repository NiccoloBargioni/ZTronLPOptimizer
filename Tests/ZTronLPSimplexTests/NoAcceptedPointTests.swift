// "Infeasible" where the independent checker of specification v0.2 §13.4 accepts no point: the
// certificate that decides it (`Simplex.proofThatNonePasses`), what it must not call infeasible, and
// the solves that end on it (`Simplex.withinTheCheck`; the repair of the finding
// `aModelWithoutAPointWithinTheCheckersLimitIsNotCalledOptimal`).

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct NoAcceptedPointTests {
    static func column(_ rows: [Double], rl: [Double], ru: [Double], xl: Double, xu: Double) -> CompiledLP {
        denseLP(c: [1], rows: rows.map { [$0] }, rl: rl, ru: ru, xl: [xl], xu: [xu])
    }

    /// Whether `ray` or its negative proves in the package's own check that `lp` has no point.
    static func isACertificate(_ ray: [Double], of lp: CompiledLP) -> Bool {
        lp.farkasCheck(ray).certifies || lp.farkasCheck(ray.map { -$0 }).certifies
    }

    // MARK: - The sides moved out

    /// 20,000 sides over 24 decades: each moves out by no less than 1e-6 times max(1, its size), the
    /// decimal number, and by less than four last places more. `1e-6` as a double is below the decimal
    /// one, and a difference rounded to nearest is off by as much as it is on: both would shut out
    /// points that the checker accepts.
    @Test func everyBoundMovesOutByNoLessThanTheCheckerAllows() {
        var rng = SeededGenerator(seed: 24)
        var plain = 0
        for k in 0..<5000 {
            let size = k == 0 ? 0 : pow(10, rng.uniform(in: -12...12))
            let bounds = [size, -size, size, -size]
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1)]), c: [0], xl: [bounds[0]],
                xu: [bounds[1]], rl: [bounds[2]], ru: [bounds[3]], integerColumns: [])
            let moved = Simplex.withEveryBoundMovedOut(lp)
            for (bound, out, sign) in [
                (lp.xl[0], moved.xl[0], 1.0), (lp.xu[0], moved.xu[0], -1), (lp.rl[0], moved.rl[0], 1), (lp.ru[0], moved.ru[0], -1),
            ] {
                // A million times the move, less max(1, |bound|): products and sums that keep their rounding.
                var beyond = ZTronLPNumerics.CompensatedSum()
                beyond.addProduct(1e6 * sign, bound)
                beyond.addProduct(-1e6 * sign, out)
                beyond.add(-max(1, abs(bound)))
                #expect(beyond.value >= 0 && beyond.value <= 4e6 * max(1e-6, abs(bound)).ulp, "\(bound): \(beyond.value)")

                var nearest = ZTronLPNumerics.CompensatedSum()
                nearest.addProduct(1e6 * sign, bound)
                nearest.addProduct(-1e6 * sign, bound - sign * 1e-6 * max(1, abs(bound)))
                nearest.add(-max(1, abs(bound)))
                if nearest.value < 0 { plain += 1 }
            }
        }
        // What the outward steps are for: rounded to nearest, half of the sides do not move far enough.
        #expect(plain > 8000, "\(plain)")
        let open = Simplex.withEveryBoundMovedOut(Self.column([1], rl: [-.infinity], ru: [.infinity], xl: -.infinity, xu: .infinity))
        #expect(open.xl == [-.infinity] && open.xu == [.infinity] && open.rl == [-.infinity] && open.ru == [.infinity])
    }

    /// The bounds of the columns count as the sides do. With x in [0, 1] and the row x ≥ 1 + g the
    /// checker accepts a point up to g = 2e-6 and a little: 1e-6 beyond the bound and 1e-6 short of
    /// the side. The certificate of the rows alone holds until they are moved out by 1.9 times the
    /// allowance at g = 1.9e-6, and there x = 1.00000095 is accepted.
    @Test(arguments: [(1.9e-6, false), (1.9999e-6, false), (2.0001e-6, true), (2.1e-6, true)])
    func aPointBetweenABoundAndASideIsNotOverlooked(_ gap: (size: Double, proved: Bool)) throws {
        let lp = Self.column([1], rl: [1 + gap.size], ru: [.infinity], xl: 0, xu: 1)
        let least = try #require(Simplex.shareThatUndoes([1], on: lp))
        #expect(least > 1.8 && Self.isACertificate([1], of: lp), "\(least)")
        #expect((WithinTheCheckTests.miss([1 + gap.size / 2], lp) <= 1) == !gap.proved)
        #expect(Simplex.proofThatNonePasses([1], on: lp) == (gap.proved ? [1] : nil))
        #expect(Simplex.proofThatNonePasses([-1], on: lp) == (gap.proved ? [1] : nil))
    }

    // MARK: - Bounds that are not there

    /// Rows 1 and 2 of model 395 of the nearly parallel family: −9e-5 over 3000·x + 3000·y and
    /// 1.05e-6 under 21·x + 21·y. The multipliers (−0.007, −1) leave 4e-16 on x, which is free. With y
    /// in [0, 10] the rows show the lower bound that x leans on, and the certificate stands; where y
    /// has no upper bound they show none, and nothing is proved, although `farkasCheck` takes the
    /// 4e-16 for nothing.
    @Test(arguments: [(10.0, true), (.infinity, false)])
    func aMissingBoundIsReadFromTheRows(_ box: (upper: Double, proved: Bool)) throws {
        let lp = denseLP(
            c: [1, 0], rows: [[3000, 3000.0000001500002], [-21, -21]], rl: [-.infinity, -1.75e-6],
            ru: [-8.999999999999999e-05, -1.05e-6], xl: [-.infinity, 0], xu: [.infinity, box.upper])
        let ray = [-0.007, -1.0]
        let moved = Simplex.withEveryBoundMovedOut(lp)
        #expect(Self.isACertificate(ray, of: lp) && Self.isACertificate(ray, of: moved))
        #expect(!Simplex.provesWithNothingLeftOut(ray, thatNoPointHolds: moved))
        let shown = Simplex.withTheBoundsThatRowsShow(moved)
        #expect(shown.xl[0].isFinite == box.proved && shown.xu[0].isFinite, "\(shown.xl) \(shown.xu)")
        #expect((Simplex.proofThatNonePasses(ray, on: lp) != nil) == box.proved)
    }

    /// Model 399 of that family has an optimum, worth 5,566,671.762, at (5,561,110.65, 11,122.22).
    /// The primal simplex ends with multipliers that leave 1.3e-9 on x, which is free, and
    /// `farkasCheck` skips that as negligible: a "certificate" of a model with a point. Here it is none.
    @Test func aMultiplierThatIsNoRoundingIsNotLeftOut() {
        let lp = denseLP(
            c: [1, 0.5], rows: [[-2000, 1_000_000], [13.99999999874, -7000], [-4, 2000.0000000000005]],
            rl: [999.999, -.infinity, -.infinity], ru: [999.999, -7.007, 2.000002], xl: [-.infinity, 0],
            xu: [.infinity, .infinity])
        let ray = [-0.006999999999999999, -1.0, 0]
        #expect(lp.farkasCheck(ray).certifies)
        #expect(WithinTheCheckTests.miss([5561110.650982362, 11122.222301963724], lp) < 0.001)
        #expect(!Simplex.provesWithNothingLeftOut(ray, thatNoPointHolds: lp))
        #expect(Simplex.proofThatNonePasses(ray, on: lp) == nil)
    }

    /// The bounds that the rows show hold at every point: 2,000 seeded models with bounds left out at
    /// random, and points of them. A chain of rows is followed (x ≤ 1, y ≤ 2x, z ≤ 2y).
    @Test func theBoundsThatTheRowsShowHoldAtEveryPoint() {
        var rng = SeededGenerator(seed: 7)
        var shownBounds = 0, missing = 0
        for _ in 0..<2000 {
            let n = rng.integer(in: 1...5), m = rng.integer(in: 1...5)
            let point = (0..<n).map { _ in rng.uniform(in: -5...5) }
            let rows = (0..<m).map { _ in (0..<n).map { _ in rng.chance(0.4) ? 0 : rng.uniform(in: -3...3) } }
            let activity = rows.map { zip($0, point).map(*).reduce(0, +) }
            func below(_ v: Double, _ p: Double) -> Double { rng.chance(p) ? -.infinity : v - rng.uniform(in: 1e-9...2) }
            func above(_ v: Double, _ p: Double) -> Double { rng.chance(p) ? .infinity : v + rng.uniform(in: 1e-9...2) }
            let lp = denseLP(
                c: [Double](repeating: 0, count: n), rows: rows, rl: activity.map { below($0, 0.3) },
                ru: activity.map { above($0, 0.3) }, xl: point.map { below($0, 0.5) }, xu: point.map { above($0, 0.5) })
            let shown = Simplex.withTheBoundsThatRowsShow(lp)
            for j in 0..<n {
                #expect(shown.xl[j] <= point[j] && point[j] <= shown.xu[j])
                #expect(!lp.xl[j].isFinite || shown.xl[j] == lp.xl[j])
                #expect(!lp.xu[j].isFinite || shown.xu[j] == lp.xu[j])
                for (had, has) in [(lp.xl[j], shown.xl[j]), (lp.xu[j], shown.xu[j])] where !had.isFinite {
                    missing += 1
                    if has.isFinite { shownBounds += 1 }
                }
            }
        }
        #expect(shownBounds > 1000 && missing > shownBounds, "\(shownBounds) of \(missing)")
        let chain = denseLP(
            c: [0, 0, 0], rows: [[-2, 1, 0], [0, -2, 1]], rl: [-.infinity, -.infinity], ru: [0, 0], xl: [0, 0, 0],
            xu: [1, .infinity, .infinity])
        let shown = Simplex.withTheBoundsThatRowsShow(chain)
        #expect(shown.xu[1] >= 2 && shown.xu[2] >= 4 && shown.xu[2].isFinite, "\(shown.xu)")
    }

    /// A chain of rows, x₀ ≤ 1 and xᵢ ≤ xᵢ₋₁, and a row 2⁻³⁰·x ≥ 9 on the last x: no point, and only the
    /// chain shows it. A pass over the rows shows the next bound of the chain, so the certificate
    /// stands for as many links as there are passes, and for one more it proves nothing.
    @Test func aChainOfRowsIsFollowedAsFarAsThePassesGo() {
        let passes = SimplexConstants.shownBoundPasses
        for (links, proved) in [(1, true), (passes, true), (passes + 1, false), (3 * passes, false)] {
            var rows = (1...links).map { i in (0...links).map { $0 == i ? 1.0 : $0 == i - 1 ? -1 : 0 } }
            rows.append((0...links).map { $0 == links ? 0x1p-30 : 0 })
            let open = [Double](repeating: .infinity, count: links)
            let lp = denseLP(
                c: [Double](repeating: 0, count: links + 1), rows: rows, rl: open.map { -$0 } + [9],
                ru: open.map { _ in 0 } + [.infinity], xl: [0] + open.map { _ in 0 }, xu: [1] + open)
            let ray = open.map { _ in 0.0 } + [1]
            #expect((Simplex.proofThatNonePasses(ray, on: lp) != nil) == proved, "\(links)")
        }
    }

    // MARK: - What the certificate must not call infeasible, and what it must

    /// 4,000 seeded models around a point that the checker accepts, by up to 0.999 of its limit, on
    /// sides and bounds of every size, some of them not there. No multipliers prove anything against
    /// one: neither the ray of the engine's own run, nor the difference of two rows, nor random ones.
    /// Of the models 100 and more have a certificate as written, and of those some stand until the
    /// sides alone are moved out by more than the limit.
    @Test func noModelWithAnAcceptedPointIsProvedToHaveNone() async throws {
        var rng = SeededGenerator(seed: 80)
        var asWritten = 0, beyondTheRows = 0
        for k in 0..<4000 {
            let n = rng.integer(in: 1...4), m = rng.integer(in: 2...5)
            let unit = pow(10, Double(rng.integer(in: -2...3)))
            let point = (0..<n).map { _ in Double(rng.integer(in: -3...3)) * unit }
            var rows = (0..<m).map { _ in (0..<n).map { _ in Double(rng.integer(in: -3...3)) } }
            // Half of the models have two rows that say nearly the same.
            if k % 2 == 0 { rows[1] = rows[0].map { $0 * 2 } }
            let activity = rows.map { zip($0, point).map(*).reduce(0, +) }
            /// A side that `value` misses by `share` of what the checker allows there, or keeps.
            func side(_ value: Double, _ sign: Double) -> Double {
                if rng.chance(0.3) { return -sign * .infinity }
                let share = rng.chance(0.5) ? rng.uniform(in: 0.5...0.999) : rng.uniform(in: -5...0)
                let guess = value + sign * share * 1e-6 * max(1, abs(value))
                return value + sign * share * 1e-6 * max(1, min(abs(guess), abs(value)))
            }
            let lp = denseLP(
                c: (0..<n).map { _ in rng.uniform(in: -1...1) }, rows: rows, rl: activity.map { side($0, 1) },
                ru: activity.map { side($0, -1) }, xl: point.map { side($0, 1) }, xu: point.map { side($0, -1) })
            try #require(WithinTheCheckTests.miss(point, lp) <= 1, "\(k)")
            var rays = (0..<4).map { _ in (0..<m).map { _ in Double(rng.integer(in: -2...2)) } }
            rays.append([2, -1] + [Double](repeating: 0, count: m - 2))
            rays += (0..<m).map { i in (0..<m).map { $0 == i ? 1 : 0 } }
            let run = try await Simplex(k % 4 < 2 ? .dual : .primal, presolve: false, scaling: .none).solve(lp, context: SolveContext())
            if let ray = run.dualRay { rays.append(ray) }
            for ray in rays {
                #expect(Simplex.proofThatNonePasses(ray, on: lp) == nil, "\(k): \(ray)")
                if let least = Simplex.shareThatUndoes(ray, on: lp) {
                    asWritten += 1
                    if least > 1 { beyondTheRows += 1 }
                }
            }
        }
        #expect(asWritten > 1000 && beyondTheRows > 100, "\(asWritten), \(beyondTheRows)")
    }

    /// The other way: 1,000 seeded pairs of rows whose sides pass each other by 1.0001 to 3 times what
    /// the checker allows them together, over eight decades. Every one is proved, by the difference of
    /// the rows, with the columns in a box or, every third time, with one column free.
    @Test func rowsThatPassEachOtherByMoreThanTheLimitAreProved() {
        var rng = SeededGenerator(seed: 81)
        for k in 0..<1000 {
            let n = rng.integer(in: 1...4)
            let row = (0..<n).map { _ in rng.uniform(in: 0.1...3) * (rng.chance(0.5) ? 1 : -1) }
            let factor = pow(2, Double(rng.integer(in: -8...8)))
            let side = rng.uniform(in: -1...1) * pow(10, Double(rng.integer(in: -4...4)))
            // row·x ≤ side and factor·row·x ≥ factor·(side + gap): the multipliers (−factor, 1).
            let allowed = factor * 1e-6 * max(1, abs(side)) + 1e-6 * max(1, factor * abs(side) + 1e-3)
            let gap = rng.uniform(in: 1.0001...3) * allowed / factor
            var (xl, xu) = ([Double](repeating: -100, count: n), [Double](repeating: 100, count: n))
            if k % 3 == 0 { (xl[0], xu[0]) = (-.infinity, .infinity) }
            let lp = denseLP(
                c: row, rows: [row, row.map { factor * $0 }], rl: [-.infinity, factor * (side + gap)],
                ru: [side, .infinity], xl: xl, xu: xu)
            #expect(Simplex.proofThatNonePasses([-factor, 1], on: lp) == [-factor, 1], "\(k): \(factor) \(side) \(gap)")
        }
    }

    /// A ray that does not fit, is not finite or is all 0 proves nothing.
    @Test func whatIsNoRayProvesNothing() {
        let lp = Self.column([1], rl: [2], ru: [.infinity], xl: 0, xu: 1)
        #expect(Simplex.proofThatNonePasses([1], on: lp) == [1])
        for ray in [[], [1, 1], [Double.nan], [.infinity], [0]] {
            #expect(Simplex.proofThatNonePasses(ray, on: lp) == nil, "\(ray)")
        }
    }

    // MARK: - The solve

    /// The relaxation of the model of `aModelBeyondTheCheckersLimitIsStillCalledInfeasible`: every
    /// point misses a row or a bound by 3.4 times the limit. "Infeasible", with the certificate, no
    /// objective and one warning that says why the run's own optimum is not the answer.
    @Test(arguments: [Simplex.Method.dual, .primal], [true, false])
    func aModelWithoutAnAcceptedPointEndsInfeasible(_ method: Simplex.Method, presolve: Bool) async throws {
        let lp = WithinTheCheckTests.beyond
        let twin = CompiledLP(a: lp.a, c: lp.c, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru)
        for problem in [lp, twin] {
            let answer = try await Simplex(method, presolve: presolve).solve(problem, context: SolveContext())
            #expect(answer.status == .infeasible, "\(answer.status)")
            #expect(answer.objectiveValue == nil && answer.dual == nil && answer.primalRay == nil)
            let ray = try #require(answer.dualRay)
            #expect(problem.farkasCheck(ray).certifies && Simplex.proofThatNonePasses(ray, on: problem) == ray, "\(ray)")
            #expect(answer.warnings.filter { $0.contains("it accepts no point") }.count == 1, "\(answer.warnings)")
            #expect(answer.basis.basic.count == problem.m && answer.iterations > 0)
        }
    }

    /// A model whose rows no point holds, by 0.037 of the limit, keeps its optimum: a certificate as
    /// written is not enough.
    @Test func aModelThatThePointMissesByLessKeepsItsOptimum() async throws {
        let lp = WithinTheCheckTests.moved294
        var strategy = Simplex(.dual, presolve: false, scaling: .none)
        let unscaled = try await strategy.solve(lp, context: SolveContext())
        let ray = try #require(unscaled.dualRay)
        #expect(Self.isACertificate(ray, of: lp) && Simplex.proofThatNonePasses(ray, on: lp) == nil)
        strategy = Simplex()
        let answer = try await strategy.solve(lp, context: SolveContext())
        #expect(answer.status == .optimal && WithinTheCheckTests.miss(answer.primal ?? [], lp) <= 0.04, "\(answer.status)")
    }

    // MARK: - The floor under an answer that stands

    /// `holdsByTheCheck` on the smallest model of the finding `anAnswerFarAboveTheOptimumDoesNotHoldByTheCheck`:
    /// min −5e-8·x with x ≥ 0 and the row x ≤ 1e9. At x = 0 the reduced cost is within the tolerance
    /// and leans on a bound the column does not have; what it is worth on the way to the row is 50. A
    /// reduced cost that is rounding, or worth less than 1e-6, changes nothing.
    @Test(arguments: [(-5e-8, false), (-5e-14, false), (-5e-16, true), (0, true)])
    func aFloorLeavesNothingOut(_ cost: (size: Double, holds: Bool)) {
        let lp = denseLP(c: [cost.size], rows: [[1]], rl: [-.infinity], ru: [1e9], xl: [0], xu: [.infinity])
        #expect(Simplex.holdsByTheCheck(x: [0], y: [0], on: lp, tolerances: .default) == cost.holds)
        // At the optimum the row's multiplier has the reduced cost, and the answer holds.
        #expect(Simplex.holdsByTheCheck(x: [1e9], y: [cost.size], on: lp, tolerances: .default))
    }
}
