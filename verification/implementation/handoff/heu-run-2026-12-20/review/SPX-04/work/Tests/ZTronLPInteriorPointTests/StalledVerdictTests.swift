import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

// Feasible, bounded, ill-conditioned models on which the interior point stalls and hands the
// last iterate to the simplex (finding A3-02). The simplex used to answer "infeasible" with a
// dual ray that proved nothing. The generator is the one of the verification probe that found
// it, so the instances are the same.

/// SplitMix64.
private struct ProbeRng {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func gaussian() -> Double {
        let u1 = max(uniform(), 1e-300), u2 = uniform()
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }
}

/// A random orthogonal matrix, column-major: Gram–Schmidt, twice, on Gaussian columns.
private func randomOrthogonal(_ m: Int, _ rng: inout ProbeRng) -> [Double] {
    var q = (0..<(m * m)).map { _ in rng.gaussian() }
    for j in 0..<m {
        for _ in 0..<2 {
            for k in 0..<j {
                var dot = 0.0
                for i in 0..<m { dot += q[k * m + i] * q[j * m + i] }
                for i in 0..<m { q[j * m + i] -= dot * q[k * m + i] }
            }
        }
        var norm = 0.0
        for i in 0..<m { norm += q[j * m + i] * q[j * m + i] }
        norm = norm.squareRoot()
        for i in 0..<m { q[j * m + i] /= norm }
    }
    return q
}

/// U·diag(σ)·Vᵀ with singular values spread geometrically from 1 to 1/κ.
private func matrixWithCondition(_ m: Int, kappa2: Double, _ rng: inout ProbeRng) -> [Double] {
    let u = randomOrthogonal(m, &rng)
    let v = randomOrthogonal(m, &rng)
    var sigma = [Double](repeating: 1, count: m)
    for k in 0..<m { sigma[k] = m == 1 ? 1 : pow(kappa2, -Double(k) / Double(m - 1)) }
    var a = [Double](repeating: 0, count: m * m)
    for j in 0..<m {
        for i in 0..<m {
            var s = 0.0
            for k in 0..<m { s += u[k * m + i] * sigma[k] * v[k * m + j] }
            a[j * m + i] = s
        }
    }
    return a
}

/// min (Aᵀ1)ᵀx subject to A·x = A·1, −10 <= x <= 10: the only feasible point is x = 1.
private func boxedSystem(order m: Int, condition kappa: Double, seed: Int) -> CompiledLP {
    var rng = ProbeRng(UInt64(1000 + seed))
    let a = matrixWithCondition(m, kappa2: kappa, &rng)
    var entries: [(row: Int, col: Int, value: Double)] = []
    var b = [Double](repeating: 0, count: m)
    var c = [Double](repeating: 0, count: m)
    for j in 0..<m {
        for i in 0..<m {
            entries.append((i, j, a[j * m + i]))
            b[i] += a[j * m + i]
            c[j] += a[j * m + i]
        }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: c,
        xl: [Double](repeating: -10, count: m), xu: [Double](repeating: 10, count: m), rl: b, ru: b)
}

private func ones(_ lp: CompiledLP) -> [Double] { [Double](repeating: 1, count: lp.n) }

@Suite struct StalledVerdictTests {
    /// The oracle: x = 1 satisfies every row to rounding and every bound.
    @Test func everyInstanceHasTheSolutionOne() {
        var instances = [boxedSystem(order: 6, condition: 1e8, seed: 0), boxedSystem(order: 6, condition: 1e3, seed: 0)]
        for seed in 0..<30 { instances.append(boxedSystem(order: 8, condition: 1e9, seed: seed)) }
        for lp in instances {
            let violation = lp.maxViolation(at: ones(lp))
            #expect(violation.bounds == 0 && violation.rows <= 1e-12, "\(violation)")
        }
    }

    /// A model with a feasible point inside a box is neither infeasible nor unbounded, and no
    /// status may say so. An optimal answer has to be one: feasible, with the objective of x = 1.
    @Test func noMemberOfTheFamilyIsCalledInfeasible() async throws {
        for seed in 0..<30 {
            let lp = boxedSystem(order: 8, condition: 1e9, seed: seed)
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status != .infeasible && analysis.status != .unbounded, "seed \(seed): \(analysis.status)")
            guard analysis.status == .optimal else { continue }
            let x = try #require(analysis.primal)
            let violation = lp.maxViolation(at: x)
            #expect(
                x.allSatisfy(\.isFinite) && violation.bounds <= 1e-6 && violation.rows <= 1e-6,
                "seed \(seed): \(violation)")
            let optimum = lp.objective(at: ones(lp))
            #expect(
                abs(try #require(analysis.objectiveValue) - optimum) <= 1e-6 * max(1, abs(optimum)), "seed \(seed)")
        }
    }

    /// The instance of the finding (order 6, condition 1e8, seed 0): the interior point stalls
    /// and the simplex finishes at x = 1.
    @Test func theReportedInstanceIsSolved() async throws {
        let lp = boxedSystem(order: 6, condition: 1e8, seed: 0)
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status) \(analysis.warnings)")
        #expect(analysis.crossover != nil)
        for value in try #require(analysis.primal) { #expect(abs(value - 1) <= 1e-5, "\(value)") }
    }

    /// Control: the same construction at a condition number of 1e3 is solved, as before.
    @Test func aWellConditionedMemberConvergesAsBefore() async throws {
        let lp = boxedSystem(order: 6, condition: 1e3, seed: 0)
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        for value in try #require(analysis.primal) { #expect(abs(value - 1) <= 1e-6, "\(value)") }
    }
}
