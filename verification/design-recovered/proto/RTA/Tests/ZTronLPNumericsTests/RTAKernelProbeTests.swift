// TEMPORARY measurement probe of design agent RTA. Not part of the plan; deleted before the
// final comparison.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

@Suite(.serialized) struct RTAKernelProbeTests {
    @Test func blockedCholeskyAgainstDpotrf() async throws {
        let sizes = (ProcessInfo.processInfo.environment["RTA_SIZES"] ?? "700,1000,2000,3000")
            .split(separator: ",").compactMap { Int($0) }
        for n in sizes {
            var rng = SeededGenerator(seed: UInt64(n))
            // A = G·Gᵀ + n·I through the Gram kernel: full rank, moderately conditioned.
            let g = randomDense(rows: n, cols: n / 2, &rng)
            var a = g.weightedGram([Double](repeating: 1, count: n / 2))
            for i in 0..<n { a[i, i] += 1 }
            var single = Double.infinity
            var blocked = Double.infinity
            var reference: DenseCholesky? = nil
            var chunked: DenseCholesky? = nil
            var checks = 0
            for _ in 0..<3 {
                var t = Deadline.now
                reference = try DenseCholesky(lowerTriangleOf: a)
                single = min(single, Double(Deadline.now &- t) / 1e6)
                var gate = WorkGate(deadline: .none)
                t = Deadline.now
                chunked = try await DenseCholesky(lowerTriangleOf: a, gate: &gate)
                blocked = min(blocked, Double(Deadline.now &- t) / 1e6)
                checks = gate.checks
            }
            let l0 = reference!.factor
            let l1 = chunked!.factor
            var worst = 0.0
            var scale = 0.0
            for j in 0..<n {
                for i in j..<n {
                    worst = max(worst, abs(l0[j * n + i] - l1[j * n + i]))
                    scale = max(scale, abs(l0[j * n + i]))
                }
            }
            let rhs = randomVector(n, &rng)
            var x = rhs
            chunked!.solve(&x)
            var y = rhs
            reference!.solve(&y)
            print("RTA cholesky n=\(n): dpotrf \(String(format: "%.1f", single)) ms, blocked \(String(format: "%.1f", blocked)) ms (\(String(format: "%.2f", blocked / single))x), checks \(checks), max |ΔL| \(worst) of \(scale), max |Δx| \(maxDifference(x, y))")
        }
    }
}
