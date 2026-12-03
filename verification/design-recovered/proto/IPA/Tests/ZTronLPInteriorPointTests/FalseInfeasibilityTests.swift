import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

// Feasible, bounded, ill-conditioned models that the default strategy calls infeasible
// (finding A3-02).
//
// The interior point stalls on them, as it must at a condition number of 1e9, and hands the
// last iterate to the simplex. The verdict that comes back, "infeasible", is false, and its
// dual ray is no certificate: the primal simplex's phase 1 reads "no direction of descent
// above the tolerance" as a proof. The constraint matrices are built, not drawn, so the
// instances are the same on every run.

/// Equality rows A·x = A·1 over columns boxed in [−10, 10], with costs Aᵀ1, where
/// A = H(u)·diag(σ)·H(v) for Householder reflections H(w) = I − 2wwᵀ/wᵀw and singular values
/// σ_k = κ^(−k/(m−1)): the 2-norm condition number of A is κ, and x = 1 is the only point
/// that satisfies the rows.
private func illConditionedLP(order m: Int, condition kappa: Double, u: (Int) -> Double, v: (Int) -> Double) -> CompiledLP {
    let uu = (0..<m).map(u)
    let vv = (0..<m).map(v)
    let uNorm = uu.reduce(0) { $0 + $1 * $1 }
    let vNorm = vv.reduce(0) { $0 + $1 * $1 }
    var entries: [(row: Int, col: Int, value: Double)] = []
    var b = [Double](repeating: 0, count: m)
    var c = [Double](repeating: 0, count: m)
    for j in 0..<m {
        for i in 0..<m {
            var value = 0.0
            for k in 0..<m {
                let sigma = pow(kappa, -Double(k) / Double(m - 1))
                let left = (i == k ? 1 : 0) - 2 * uu[i] * uu[k] / uNorm
                let right = (k == j ? 1 : 0) - 2 * vv[k] * vv[j] / vNorm
                value += left * sigma * right
            }
            entries.append((i, j, value))
            b[i] += value
            c[j] += value
        }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: c,
        xl: [Double](repeating: -10, count: m), xu: [Double](repeating: 10, count: m), rl: b, ru: b)
}

private func ones(_ index: Int) -> Double { 1 }
private func counting(_ index: Int) -> Double { Double(index + 1) }
private func alternating(_ index: Int) -> Double { index % 2 == 0 ? 1 : -2 }
private func descending(_ index: Int) -> Double { 7.5 - Double(index) }

/// The instances on which the false verdict was seen, and one of the same family, two decades
/// better conditioned, on which the simplex finishes correctly.
private let falselyInfeasible: [(name: String, lp: CompiledLP)] = [
    ("order 8, condition 1e9", illConditionedLP(order: 8, condition: 1e9, u: ones, v: counting)),
    ("order 6, condition 1e9", illConditionedLP(order: 6, condition: 1e9, u: alternating, v: descending)),
    ("order 10, condition 1e9", illConditionedLP(order: 10, condition: 1e9, u: alternating, v: descending)),
]

/// As `InfeasibleModelTests`: positive only for a certificate of infeasibility.
private func farkasValue(_ lp: CompiledLP, _ r: [Double]) -> Double {
    var largest = 0.0
    for value in r { largest = max(largest, abs(value)) }
    var total = 0.0
    for i in 0..<lp.m where abs(r[i]) > 1e-9 * largest {
        let bound = r[i] > 0 ? lp.rl[i] : lp.ru[i]
        if bound.isInfinite { return -.infinity }
        total += r[i] * bound
    }
    for j in 0..<lp.n {
        var z = 0.0
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { z += lp.a.values[p] * r[Int(lp.a.rowIndex[p])] }
        if abs(z) <= 1e-9 * largest { continue }
        let bound = z > 0 ? lp.xu[j] : lp.xl[j]
        if bound.isInfinite { return -.infinity }
        total -= z * bound
    }
    return total
}

@Suite struct FalseInfeasibilityTests {
    /// The oracle: x = 1 satisfies every row and bound exactly, so no instance is infeasible,
    /// and the box makes each bounded.
    @Test func everyInstanceHasAFeasiblePoint() {
        for (name, lp) in falselyInfeasible {
            let violation = lp.maxViolation(at: [Double](repeating: 1, count: lp.n))
            #expect(violation.bounds == 0 && violation.rows == 0, "\(name): \(violation)")
        }
    }

    /// Whatever the solve can or cannot recover at this conditioning, the model has a
    /// feasible point and a bounded objective, and no status may deny that. An optimal answer
    /// has to be one: feasible, with the objective of x = 1.
    @Test func aFeasibleBoundedModelIsNotCalledInfeasible() async throws {
        for (name, lp) in falselyInfeasible {
            let analysis = try await InteriorPoint().solve(lp)
            #expect(
                analysis.status != .infeasible && analysis.status != .unbounded
                    && analysis.status != .infeasibleOrUnbounded,
                "\(name): \(analysis.status)")
            if analysis.status == .infeasible, let ray = analysis.crossover?.dualRay {
                #expect(farkasValue(lp, ray) > 0, "\(name): the dual ray is not a certificate: \(farkasValue(lp, ray))")
            }
            if analysis.status == .optimal {
                let x = try #require(analysis.primal)
                let violation = lp.maxViolation(at: x)
                #expect(violation.bounds <= 1e-6 && violation.rows <= 1e-6, "\(name): \(violation)")
                let optimum = lp.objective(at: [Double](repeating: 1, count: lp.n))
                #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-6 * max(1, abs(optimum)), "\(name)")
            }
        }
    }

    /// Control: at a condition number of 1e7 the same construction is solved, by the same
    /// path: the interior point stalls and the simplex finishes at x = 1.
    @Test func theSameFamilyTwoDecadesBetterConditionedIsSolved() async throws {
        let lp = illConditionedLP(order: 8, condition: 1e7, u: ones, v: counting)
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.crossover?.status == .optimal)
        for value in try #require(analysis.primal) { #expect(abs(value - 1) <= 1e-6) }
    }
}
