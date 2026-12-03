import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

// Badly scaled feasible, bounded LPs (finding B3-04). `planted` is a port of the finder's
// generator (verification/probes/cycle-B/Slots/F3/Gen.swift, `knownOptimum`, default options):
// the optimum is planted through the KKT conditions. The order of the random draws is part
// of the instance; do not reorder them.

private struct SplitMix {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x1234_5678_9ABC_DEF1 }
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func u() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func u(_ a: Double, _ b: Double) -> Double { a + (b - a) * u() }
    mutating func chance(_ p: Double) -> Bool { u() < p }
    mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() % UInt64(b - a + 1)) }
}

/// m rows, n columns, density 0.3, row and column scale factors 10^(±spread).
private func planted(seed: UInt64, m: Int, n: Int, spread: Double) -> (lp: CompiledLP, objective: Double, x: [Double]) {
    var rng = SplitMix(seed)
    var a = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
    let rs = (0..<m).map { _ in pow(10, spread * rng.u(-1, 1)) }
    let cs = (0..<n).map { _ in pow(10, spread * rng.u(-1, 1)) }
    for i in 0..<m {
        for j in 0..<n where rng.chance(0.3) {
            a[i][j] = (rng.chance(0.5) ? 1 : -1) * rng.u(0.1, 1) * rs[i] * cs[j]
        }
    }
    for i in 0..<m where a[i].allSatisfy({ $0 == 0 }) {
        let j = rng.int(0, n - 1)
        a[i][j] = rng.u(0.2, 1) * rs[i] * cs[j]
    }
    for j in 0..<n where (0..<m).allSatisfy({ a[$0][j] == 0 }) {
        let i = rng.int(0, m - 1)
        a[i][j] = -rng.u(0.2, 1) * rs[i] * cs[j]
    }
    // Columns: the value, its bounds and its reduced cost d.
    var x = [Double](repeating: 0, count: n), xl = x, xu = x, d = x
    var between = 0
    for j in 0..<n {
        let t = rng.u()
        if t < 0.25 && between < m / 2 {  // strictly between its bounds
            between += 1
            x[j] = rng.u(-5, 5)
            xl[j] = rng.chance(0.3) ? -.infinity : x[j] - rng.u(0.5, 3)
            xu[j] = rng.chance(0.3) ? .infinity : x[j] + rng.u(0.5, 3)
        } else if t < 0.55 {  // at its lower bound
            x[j] = rng.u(-3, 3).rounded()
            xl[j] = x[j]
            xu[j] = rng.chance(0.4) ? .infinity : x[j] + rng.u(1, 5)
            d[j] = rng.u(0.1, 2)
        } else if t < 0.8 {  // at its upper bound
            x[j] = rng.u(-3, 3).rounded()
            xu[j] = x[j]
            xl[j] = rng.chance(0.4) ? -.infinity : x[j] - rng.u(1, 5)
            d[j] = -rng.u(0.1, 2)
        } else if t < 0.9 {  // fixed
            x[j] = rng.u(-2, 2)
            xl[j] = x[j]
            xu[j] = x[j]
            d[j] = rng.u(-1, 1)
        } else if between < m / 2 {  // free
            between += 1
            x[j] = rng.u(-5, 5)
            xl[j] = -.infinity
            xu[j] = .infinity
        } else {  // at its lower bound 0
            xu[j] = .infinity
            d[j] = rng.u(0.1, 2)
        }
    }
    // Rows: bounds around the activity r, and the dual y.
    var r = [Double](repeating: 0, count: m)
    for i in 0..<m { for j in 0..<n { r[i] += a[i][j] * x[j] } }
    var rl = r, ru = r, y = [Double](repeating: 0, count: m)
    for i in 0..<m {
        let t = rng.u()
        if t < 0.25 {  // inactive
            rl[i] = rng.chance(0.4) ? -.infinity : r[i] - rng.u(0.5, 3)
            ru[i] = (rl[i] == -.infinity || rng.chance(0.5)) ? r[i] + rng.u(0.5, 3) : .infinity
        } else if t < 0.55 {  // active at its lower bound
            ru[i] = rng.chance(0.3) ? r[i] + rng.u(1, 5) : .infinity
            y[i] = rng.u(0.1, 2)
        } else if t < 0.8 {  // active at its upper bound
            rl[i] = rng.chance(0.3) ? r[i] - rng.u(1, 5) : -.infinity
            y[i] = -rng.u(0.1, 2)
        } else {  // equality
            y[i] = rng.u(-2, 2)
        }
    }
    var c = d
    for j in 0..<n { for i in 0..<m { c[j] += a[i][j] * y[i] } }
    let c0 = rng.u(-10, 10).rounded()
    var objective = c0
    for j in 0..<n { objective += c[j] * x[j] }
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m { for j in 0..<n where a[i][j] != 0 { entries.append((i, j, a[i][j])) } }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, c0: c0, xl: xl, xu: xu, rl: rl, ru: ru)
    return (lp, objective, x)
}

/// The finding's instances (m = 30, n = 50, scale factors 10^±3) and the optimum the finder's
/// run printed for each (verification/cycle-B/F3-raw/kkt_S3.txt, `known=`).
private let reported: [(seed: UInt64, optimum: Double)] = [
    (3050, 785976.9903495781), (3023, -4917039.714420717), (3043, -707360.1878832793), (3069, -376185.2387462499),
]

@Suite struct BadlyScaledTests {
    /// The oracle: the planted point satisfies the model, and the port builds the instances
    /// of the finding.
    @Test func thePlantedOptimaAreTheReportedOnes() {
        for (seed, optimum) in reported {
            let instance = planted(seed: seed, m: 30, n: 50, spread: 3)
            let violation = instance.lp.maxViolation(at: instance.x)
            #expect(violation.bounds == 0 && violation.rows <= 1e-6, "seed \(seed): \(violation)")
            #expect(abs(instance.objective - optimum) <= 1e-9 * abs(optimum), "seed \(seed): \(instance.objective)")
        }
    }

    /// README §4, defect 10: "The default, with crossover, is not affected." The simplex
    /// finishes what the iteration left, on either side of the worker's 1e-4 boundary.
    @Test func theDefaultFinishesWithTheSimplex() async throws {
        for (seed, optimum) in reported {
            let lp = planted(seed: seed, m: 30, n: 50, spread: 3).lp
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                let label = "seed \(seed), presolve \(presolve)"
                #expect(analysis.status == .optimal, "\(label): \(analysis.status) \(analysis.warnings)")
                guard let objective = analysis.objectiveValue else { continue }
                #expect(abs(objective - optimum) <= 1e-6 * abs(optimum), "\(label): \(objective)")
            }
        }
    }

    /// Control: the same generator without the scale factors.
    @Test func aWellScaledInstanceIsUntouched() async throws {
        let instance = planted(seed: 3050, m: 30, n: 50, spread: 0)
        for strategy in [InteriorPoint(), InteriorPoint(presolve: false)] {
            let analysis = try await strategy.solve(instance.lp)
            #expect(analysis.status == .optimal, "\(analysis.status)")
            #expect(!analysis.warnings.contains { $0.contains("did not converge") }, "\(analysis.warnings)")
            let objective = try #require(analysis.objectiveValue)
            #expect(abs(objective - instance.objective) <= 1e-6 * max(1, abs(instance.objective)), "\(objective)")
        }
    }
}

@Suite struct BadlyScaledWithoutCrossoverTests {
    /// Without crossover the answer is the optimum or a failure that says what the iteration
    /// did; never a claim that the model is infeasible or unbounded.
    @Test func aResidualAboveTheCeilingIsNotBlamedOnTheModel() async throws {
        await withKnownIssue("B3-04: a residual above 1e-4 makes InteriorPoint(crossover: .none) answer .infeasibleOrUnbounded") {
            for (seed, optimum) in reported {
                let lp = planted(seed: seed, m: 30, n: 50, spread: 3).lp
                for presolve in [true, false] {
                    let analysis = try await InteriorPoint(crossover: .none, presolve: presolve).solve(lp)
                    let label = "seed \(seed), presolve \(presolve)"
                    switch analysis.status {
                    case .numericalFailure(let message):
                        #expect(message.contains("did not converge") || message.contains("stalled"), "\(label): \(message)")
                    case .optimal:
                        let objective = try #require(analysis.objectiveValue)
                        #expect(abs(objective - optimum) <= 1e-6 * abs(optimum), "\(label): \(objective)")
                    default:
                        Issue.record("\(label): \(analysis.status)")
                    }
                }
            }
            // The same exit with a residual of 5e-2: the instance of finding A3-03, whose only
            // feasible point is x = (1, …, 1).
            let hilbert = InstanceGenerator.hilbert(order: 6, form: .equalityFree).lp
            let costly = CompiledLP(
                a: hilbert.a, c: hilbert.c.map { $0 * 1e8 }, xl: hilbert.xl, xu: hilbert.xu, rl: hilbert.rl,
                ru: hilbert.ru)
            let analysis = try await InteriorPoint(crossover: .none).solve(costly)
            if case .numericalFailure(let message) = analysis.status {
                #expect(message.contains("did not converge") || message.contains("stalled"), "\(message)")
            } else {
                Issue.record("Hilbert order 6, costs × 1e8: \(analysis.status)")
            }
        }
    }
}
