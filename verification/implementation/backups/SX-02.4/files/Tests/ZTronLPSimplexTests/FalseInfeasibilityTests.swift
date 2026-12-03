import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Findings A2-02 and B2-02: the simplex answered `.infeasible`, with a dual ray that proves
// nothing, on LPs that have a known feasible point. A feasible LP is never `.infeasible`.

/// The Klee-Minty cube in Chvátal's form (probe `kmone` of finding B2-02): maximize
/// Σ 10^(k−1−i)·x_i subject to 2·Σ_{j<i} 10^(i−j)·x_j + x_i ≤ 100^i, x ≥ 0. The point x = 0
/// satisfies every row and bound exactly; the optimum is 100^(k−1).
func kleeMintyChvatalLP(_ k: Int) -> (lp: CompiledLP, optimum: Double) {
    var entries: [(row: Int, col: Int, value: Double)] = []
    var ru = [Double](repeating: 0, count: k)
    var c = [Double](repeating: 0, count: k)
    for i in 0..<k {
        for j in 0..<i { entries.append((i, j, 2 * pow(10, Double(i - j)))) }
        entries.append((i, i, 1))
        ru[i] = pow(100, Double(i))
        c[i] = pow(10, Double(k - 1 - i))
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: k, cols: k, entries), c: c.map { -$0 }, sense: .maximize,
        xl: [Double](repeating: 0, count: k), xu: [Double](repeating: .infinity, count: k),
        rl: [Double](repeating: -.infinity, count: k), ru: ru)
    return (lp, pow(100, Double(k - 1)))
}

/// SplitMix64, seeded as the probe of finding A2-02 seeds it.
private struct ProbeRandom {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234567 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func uniform(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
    mutating func int(_ a: Int, _ b: Int) -> Int { a + Int(next() % UInt64(b - a + 1)) }
}

/// Instance k of the family of finding A2-02 (probe `illone`): A = L·D·U with unit triangular
/// L and U and a geometric diagonal, rows A·x = A·1, columns in [−10, 10], costs Aᵀ1 + 1.
/// A is nonsingular, so x = 1 is the only feasible point and the optimum is Σ c_j.
private func illConditionedLP(_ k: Int) -> (lp: CompiledLP, optimum: Double) {
    var r = ProbeRandom(UInt64(900 + k))
    let n = r.int(5, 12)
    let decades = Double(r.int(6, 13))
    var L = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
    var U = L
    for i in 0..<n {
        for j in 0..<n {
            if i == j {
                L[i][j] = 1
                U[i][j] = 1
            } else if i > j {
                L[i][j] = r.uniform(-1, 1)
            } else {
                U[i][j] = r.uniform(-1, 1)
            }
        }
    }
    let d = (0..<n).map { pow(10, -decades * Double($0) / Double(max(1, n - 1))) }
    var entries: [(row: Int, col: Int, value: Double)] = []
    var b = [Double](repeating: 0, count: n)
    var c = [Double](repeating: 0, count: n)
    for i in 0..<n {
        for j in 0..<n {
            var s = 0.0
            for p in 0..<n { s += L[i][p] * d[p] * U[p][j] }
            if s != 0 {
                entries.append((i, j, s))
                b[i] += s
                c[j] += s
            }
        }
    }
    for j in 0..<n { c[j] += 1 }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: n, cols: n, entries), c: c,
        xl: [Double](repeating: -10, count: n), xu: [Double](repeating: 10, count: n), rl: b, ru: b)
    return (lp, c.reduce(0, +))
}

@Suite struct FalseInfeasibilityTests {
    /// What a solve of a feasible, bounded LP may answer: the optimum, or a status that claims
    /// nothing. A numerical failure says so in a warning.
    static func expectHonest(_ analysis: SimplexAnalysis, optimum: Double, _ label: String) {
        switch analysis.status {
        case .optimal:
            let objective = analysis.objectiveValue ?? .nan
            #expect(abs(objective - optimum) <= 1e-6 * (1 + abs(optimum)), "\(label): objective \(objective)")
        case .infeasible, .unbounded, .infeasibleOrUnbounded:
            Issue.record("\(label): \(analysis.status) on a feasible, bounded LP")
        case .numericalFailure:
            #expect(!analysis.warnings.isEmpty, "\(label): a numerical failure without a warning")
        case .feasible, .noSolution:
            break
        }
        if analysis.status != .infeasible { #expect(analysis.dualRay == nil, "\(label): a ray without the claim") }
    }

    @Test func kleeMintyUnscaledIsNotInfeasible() async throws {
        let (lp, optimum) = kleeMintyChvatalLP(14)
        let origin = lp.maxViolation(at: [Double](repeating: 0, count: lp.n))
        #expect(origin.bounds == 0 && origin.rows == 0, "x = 0 is feasible")
        var results: [(String, SimplexAnalysis)] = []
        for method in bothMethods {
            let analysis = try await Simplex(method, maxIterations: 5_000, presolve: true, scaling: .none).solve(lp)
            results.append(("\(method)", analysis))
        }
        withKnownIssue("B2-02: Klee-Minty 14 unscaled is answered .infeasible") {
            for (label, analysis) in results { Self.expectHonest(analysis, optimum: optimum, label) }
        }
    }

    @Test func anIllConditionedEqualitySystemIsNotInfeasible() async throws {
        let (lp, optimum) = illConditionedLP(15)
        let ones = lp.maxViolation(at: [Double](repeating: 1, count: lp.n))
        #expect(lp.n == 11 && ones.bounds == 0 && ones.rows <= 1e-12, "x = 1 is feasible")
        let analysis = try await Simplex(.primal, maxIterations: 5_000).solve(lp)
        withKnownIssue("A2-02: instance k15 (condition 1.5e9) is answered .infeasible") {
            Self.expectHonest(analysis, optimum: optimum, "k15 primal")
        }
    }
}
