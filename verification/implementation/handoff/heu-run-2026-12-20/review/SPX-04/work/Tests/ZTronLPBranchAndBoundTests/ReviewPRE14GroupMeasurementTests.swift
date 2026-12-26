// Closing review of group PRE-14 (2026-12-14): the measurements on the review's generated
// families, kept as a green test. A family is two to four rows that are multiples of one base
// row (factors 1, 2, −1, −7, 1000, 0.001, 3, 0.3, −0.5; one entry in ten off by 2⁻⁵², 5e-11
// or 9e-11), with ends that nearly meet (offsets from 0 to 0.5 around one value), sometimes a
// row beside them, and columns in a box, half bounded or free. Most are infeasible by design.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

enum ReviewPRE14GroupFamilies {
    static let inf = Double.infinity
    static let withoutP7 = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))

    static func lp(_ seed: UInt64) -> CompiledLP {
        let f = family(seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in f.rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: f.rows.count, cols: f.c.count, entries), c: f.c, xl: f.xl, xu: f.xu, rl: f.rl, ru: f.ru)
    }

    /// A family of parallel rows whose ends nearly meet, by seed.
    static func family(_ seed: UInt64) -> (rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) {
        var rng = SeededGenerator(seed: 0xC0FFEE &+ seed &* 7919)
        func pick<T>(_ pool: [T]) -> T { pool[rng.integer(in: 0...(pool.count - 1))] }
        let n = rng.integer(in: 2...3)
        let base = (0..<n).map { _ in pick([1.0, -2, 0.5, 3, 0.1, 0.7, 1000]) }
        let k = rng.integer(in: 2...4)
        let v = pick([0.0, 1, -5, 1000])
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for r in 0..<k {
            let lambda = r == 0 && rng.chance(0.5) ? 1.0 : pick([1.0, 2, -1, -7, 1000, 0.001, 3, 0.3, -0.5])
            var row = base.map { lambda * $0 }
            let j = rng.integer(in: 0...(n - 1))
            switch rng.integer(in: 0...9) {
            case 0: row[j] = row[j] * (1 + 0x1p-52)
            case 1: row[j] = row[j] * (1 + 5e-11)
            case 2: row[j] = row[j] * (1 - 9e-11)
            default: break
            }
            let o = pick([0.0, 0, 5e-8, -5e-8, 9e-8, -9e-8, 1.5e-7, -1.5e-7, 3e-7, -3e-7, 1e-6, -1e-6, 1e-3, -1e-3, 0.5, -0.5])
            var lower = -inf
            var upper = inf
            switch rng.integer(in: 0...3) {
            case 0: upper = v + o
            case 1: lower = v + o
            case 2: lower = v + o; upper = v + o
            default: lower = v + o; upper = v + o + pick([0.25, 1e-7, 2])
            }
            rows.append(row)
            if lambda > 0 { rl.append(lambda * lower); ru.append(lambda * upper) } else { rl.append(lambda * upper); ru.append(lambda * lower) }
        }
        if rng.chance(0.3) {
            var extra = [Double](repeating: 0, count: n)
            extra[0] = 1
            extra[1] = -1
            rows.append(extra)
            rl.append(-inf)
            ru.append(3)
        }
        var xl: [Double] = []
        var xu: [Double] = []
        var c: [Double] = []
        for _ in 0..<n {
            let pool: [(Double, Double)] = [(-1.0, 1.0), (0, inf), (0, 10), (-inf, inf), (-1e4, 1e4)]
            let bounds = pick(pool)
            xl.append(bounds.0)
            xu.append(bounds.1)
            c.append(pick([-1.0, 0, 1, 0.5]))
        }
        return (rows, rl, ru, c, xl, xu)
    }
}

@Suite struct ReviewPRE14GroupMeasurementTests {
    typealias Families = ReviewPRE14GroupFamilies

    /// Of the first 1,500 families: on 339 the default presolve ends with rule P7's verdict,
    /// and on 279 of those the default rules without rule P7 give no verdict of their own.
    /// On each of the 279 the simplex now warns and solves a second time without presolve
    /// (its answer is that solve's); the interior point takes the verdict as its answer,
    /// and on 15 of the 279 it answers something else without presolve (of the 14 read:
    /// optimal 12 times, at points 1.05e-6 to 9.1e-4 outside a row; unbounded once; a
    /// numerical failure once).
    @Test func theVerdictsOfTheRuleOnTheFamilies() async throws {
        var verdicts = 0
        var onlyWithTheRule = 0
        var interiorDiffers = 0
        var secondSolves = 0
        for seed in UInt64(0)..<1500 {
            let lp = Families.lp(seed)
            guard case .infeasible(let reason) = Presolve.run(lp).outcome, reason.contains("multiples of one another") else { continue }
            verdicts += 1
            if case .infeasible = Presolve.run(lp, options: Families.withoutP7).outcome { continue }
            onlyWithTheRule += 1
            let dual = try await Simplex(.dual).solve(lp)
            if dual.warnings.contains(where: { $0.contains("solving without presolve for the certificate") }) { secondSolves += 1 }
            let interior = try await InteriorPoint().solve(lp)
            let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
            #expect("\(interior.status)" == "infeasible", "seed \(seed): \(interior.status)")
            if "\(interiorOff.status)" != "infeasible" { interiorDiffers += 1 }
        }
        print("ReviewPRE14GroupMeasurementTests: verdicts \(verdicts), only with the rule \(onlyWithTheRule), second solves of the dual simplex \(secondSolves), interior point differs \(interiorDiffers)")
        #expect(verdicts == 339 && onlyWithTheRule == 279, "\(verdicts), \(onlyWithTheRule)")
        #expect(secondSolves == 279, "\(secondSolves)")
        #expect(interiorDiffers == 15, "\(interiorDiffers)")
    }

    /// Mode `.boundsOnly` on the same 1,500 families: the rule removes no row and gives no
    /// verdict on any of them.
    @Test func inBoundsOnlyTheRuleDoesNothingOnTheFamilies() {
        for seed in UInt64(0)..<1500 {
            let lp = Families.lp(seed)
            let pre = Presolve.run(lp, mode: .boundsOnly)
            #expect(pre.statistics.fired(.duplicateRows) == 0 && pre.reduced.m == lp.m, "seed \(seed)")
            if case .infeasible(let reason) = pre.outcome { #expect(!reason.contains("multiples of one another"), "seed \(seed)") }
        }
    }
}
