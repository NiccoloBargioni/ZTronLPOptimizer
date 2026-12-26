// `DenseCholesky.interruptible(lowerTriangleOf:gate:)` (RT-01): checked against the one-call
// `dpotrf`; the checks of the gate are counted, never timed.

import Testing
import ZTronLPCore
import ZTronLPNumerics

/// Symmetric and strictly diagonally dominant with a positive diagonal, hence positive
/// definite: diagonal n, off-diagonal entries in [-3/8, 3/8]. Only the lower triangle is stored.
private func dominant(_ n: Int) -> DenseMatrix {
    var matrix = DenseMatrix(rows: n, cols: n)
    for j in 0..<n {
        matrix.storage[j * n + j] = Double(n)
        for i in (j + 1)..<n { matrix.storage[j * n + i] = Double((i * 31 + j * 17) % 7 - 3) / 8 }
    }
    return matrix
}

@Suite struct InterruptibleCholeskyTests {
    @Test func upToOneStretchItIsTheSameCall() async throws {
        let matrix = dominant(300)
        var gate = WorkGate(deadline: .none)
        let checked = try await DenseCholesky.interruptible(lowerTriangleOf: matrix, gate: &gate)
        let plain = try DenseCholesky(lowerTriangleOf: matrix)
        #expect(checked.factor == plain.factor)                // bit for bit
        #expect(gate.checks == 1)
    }

    @Test func aboveItTheGateIsAskedAfterEveryBlock() async throws {
        let n = 1_500                                          // ⅓·n³ = 1.125e9 > flopsPerCheck
        let matrix = dominant(n)
        var gate = WorkGate(deadline: .none)
        let blocked = try await DenseCholesky.interruptible(lowerTriangleOf: matrix, gate: &gate)
        let plain = try DenseCholesky(lowerTriangleOf: matrix)
        var worst = 0.0
        for j in 0..<n {
            for i in j..<n { worst = max(worst, abs(blocked.factor[j * n + i] - plain.factor[j * n + i])) }
        }
        #expect(worst <= 1e-10)                                // entries are at most √1500 ≈ 39
        #expect(gate.checks == 1 + (n + 63) / 64)              // on entry, then after each of 24 blocks
    }

    @Test func aMatrixThatIsNotPositiveDefiniteIsReportedAsDpotrfReportsIt() async {
        for k in [0, 1_000] {
            var matrix = dominant(1_500)
            matrix.storage[k * 1_500 + k] = -1                 // the leading minor of order k + 1 fails
            var gate = WorkGate(deadline: .none)
            var failure: NumericalError? = nil
            do {
                _ = try await DenseCholesky.interruptible(lowerTriangleOf: matrix, gate: &gate)
            } catch {
                failure = error as? NumericalError
            }
            #expect(failure == .notPositiveDefinite(k + 1))
        }
    }

    @Test(arguments: [300, 1_500])
    func aPendingStopEndsItAtTheFirstCheck(_ n: Int) async {
        let matrix = dominant(n)
        let flag = StopFlag()
        flag.set()
        var flagged = WorkGate(deadline: .none)
        flagged.stopFlag = flag
        var late = WorkGate(deadline: Deadline(uptimeNanoseconds: 1))
        var signals: [StopSignal?] = []
        do {
            _ = try await DenseCholesky.interruptible(lowerTriangleOf: matrix, gate: &flagged)
            signals.append(nil)
        } catch {
            signals.append(error as? StopSignal)
        }
        do {
            _ = try await DenseCholesky.interruptible(lowerTriangleOf: matrix, gate: &late)
            signals.append(nil)
        } catch {
            signals.append(error as? StopSignal)
        }
        #expect(signals == [.cancelled, .deadline])
        #expect(flagged.checks == 1 && late.checks == 1)
    }
}
