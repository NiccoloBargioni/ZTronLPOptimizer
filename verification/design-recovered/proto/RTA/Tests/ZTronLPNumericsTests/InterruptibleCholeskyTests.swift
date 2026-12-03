// `DenseCholesky.init(lowerTriangleOf:gate:)`: the dense Cholesky that asks its gate while it
// works (rule L1). The factor is checked against the one-call `dpotrf` and against the matrix
// itself; the checks are counted, never timed.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

/// A symmetric positive definite matrix G·Gᵀ + I in full storage.
private func positiveDefinite(_ n: Int, seed: UInt64) -> DenseMatrix {
    var rng = SeededGenerator(seed: seed)
    let g = randomDense(rows: n, cols: n / 2 + 1, &rng)
    var m = g.weightedGram([Double](repeating: 1, count: n / 2 + 1))
    for j in 0..<n {
        m[j, j] += 1
        for i in 0..<j { m[i, j] = m[j, i] }
    }
    return m
}

/// The largest difference between the lower triangles of two n × n factors.
private func lowerDifference(_ a: [Double], _ b: [Double], _ n: Int) -> Double {
    var worst = 0.0
    for j in 0..<n {
        for i in j..<n { worst = max(worst, abs(a[j * n + i] - b[j * n + i])) }
    }
    return worst
}

@Suite("Interruptible dense Cholesky")
struct InterruptibleCholeskyTests {
    /// 669 is the largest order one `dpotrf` call is allowed: ⅓·669³ ≤ 1e8 < ⅓·670³.
    @Test func theSizeOfOneCheck() {
        #expect(DenseCholesky.flopsPerCheck == 1e8)
        #expect(669.0 * 669 * 669 / 3 <= DenseCholesky.flopsPerCheck)
        #expect(670.0 * 670 * 670 / 3 > DenseCholesky.flopsPerCheck)
    }

    @Test(arguments: [0, 1, 7, 64, 300, 669])
    func upToOneCheckItIsTheSameCall(_ n: Int) async throws {
        let matrix = positiveDefinite(n, seed: UInt64(n) &+ 11)
        var gate = WorkGate(deadline: .none)
        let interruptible = try await DenseCholesky(lowerTriangleOf: matrix, gate: &gate)
        let plain = try DenseCholesky(lowerTriangleOf: matrix)
        #expect(interruptible.n == n)
        #expect(interruptible.factor == plain.factor)       // bit for bit
        #expect(gate.checks == 1)
    }

    @Test(arguments: [670, 700, 833, 1_100])
    func aboveItTheFactorIsTheSameUpToRounding(_ n: Int) async throws {
        let matrix = positiveDefinite(n, seed: UInt64(n) &+ 12)
        var lowerOnly = matrix
        for j in 0..<n { for i in 0..<j { lowerOnly[i, j] = .nan } }      // poison the upper triangle
        var gate = WorkGate(deadline: .none)
        let blocked = try await DenseCholesky(lowerTriangleOf: lowerOnly, gate: &gate)
        let plain = try DenseCholesky(lowerTriangleOf: lowerOnly)
        // The entries of the factor are at most √(max diagonal) ≈ √n; 1e-11 leaves three
        // digits over the rounding of an n³/3-flop factorization.
        #expect(lowerDifference(blocked.factor, plain.factor, n) <= 1e-11 * Double(n))
        // The strict upper triangle was neither read nor written.
        for j in stride(from: 1, to: n, by: 97) { #expect(blocked.factor[j * n].isNaN) }
        // It solves the system the matrix defines.
        var rng = SeededGenerator(seed: UInt64(n))
        let rhs = randomVector(n, &rng)
        var x = rhs
        blocked.solve(&x)
        #expect(residual(matrix, x, rhs) <= 1e-9)
        // One check on entry, at least one per block of 64 columns.
        #expect(gate.checks >= 1 + (n + 63) / 64)
    }

    @Test func theChecksAreAtMostOneCheckOfWorkApart() async throws {
        // 1,400 columns: ⅓·n³ = 9.1e8 flops, so at least nine stretches of 1e8.
        let n = 1_400
        let matrix = positiveDefinite(n, seed: 5)
        var gate = WorkGate(deadline: .none)
        _ = try await DenseCholesky(lowerTriangleOf: matrix, gate: &gate)
        let flops = Double(n) * Double(n) * Double(n) / 3
        #expect(Double(gate.checks) >= flops / DenseCholesky.flopsPerCheck)
    }

    @Test func aMatrixThatIsNotPositiveDefiniteIsReportedWhereDpotrfReportsIt() async {
        // The identity with one negative diagonal entry: the leading minor of order k + 1 fails.
        for k in [0, 63, 64, 450, 699] {
            let n = 700
            var matrix = DenseMatrix.identity(n)
            matrix[k, k] = -1
            var gate = WorkGate(deadline: .none)
            var blockedError: NumericalError? = nil
            do {
                _ = try await DenseCholesky(lowerTriangleOf: matrix, gate: &gate)
            } catch {
                blockedError = error as? NumericalError
            }
            var plainError: NumericalError? = nil
            do throws(NumericalError) {
                _ = try DenseCholesky(lowerTriangleOf: matrix)
            } catch {
                plainError = error
            }
            #expect(blockedError == .notPositiveDefinite(k + 1), "k = \(k): \(String(describing: blockedError))")
            #expect(blockedError == plainError)
        }
    }

    @Test(arguments: [40, 700])
    func aPendingStopEndsItAtTheNextCheck(_ n: Int) async {
        let matrix = positiveDefinite(n, seed: 3)
        let flag = StopFlag()
        flag.set()
        var flagged = WorkGate(deadline: .none)
        flagged.stopFlag = flag
        var late = WorkGate(deadline: .after(seconds: 0))
        var signals: [StopSignal?] = []
        for index in 0..<2 {
            do {
                if index == 0 {
                    _ = try await DenseCholesky(lowerTriangleOf: matrix, gate: &flagged)
                } else {
                    _ = try await DenseCholesky(lowerTriangleOf: matrix, gate: &late)
                }
                signals.append(nil)
            } catch {
                signals.append(error as? StopSignal)
            }
        }
        #expect(signals == [.cancelled, .deadline])
        // Each stopped at its first check: nothing was factored after the stop.
        #expect(flagged.checks == 1 && late.checks == 1)
    }
}
