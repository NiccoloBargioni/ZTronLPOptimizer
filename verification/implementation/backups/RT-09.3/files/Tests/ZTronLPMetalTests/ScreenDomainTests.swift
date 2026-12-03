// The feasibility screen outside the range of single precision (finding A6-09): it may let a
// point through to the exact check, it must not reject a feasible one.

import Testing
import ZTronLPCore
import ZTronLPNumerics

@testable import ZTronLPMetal

/// One row `a0·x0 + a1·x1` in [`rl`, `ru`]; both columns in [`xl`, `xu`].
private func oneRow(
    _ a: [Double], rl: Double, ru: Double, xl: Double = -.infinity, xu: Double = .infinity
) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: a[0]), (row: 0, col: 1, value: a[1])]),
        c: [0, 0], xl: [xl, xl], xu: [xu, xu], rl: [rl], ru: [ru])
}

@Suite(.requiresMetal) struct ScreenBeyondFloatRangeTests {
    private func flags(_ lp: CompiledLP, _ points: [[Double]]) async throws -> [Bool] {
        let evaluator = try #require(await MetalAccelerator.shared.activityEvaluator(for: lp, policy: .forced))
        return try #require(await evaluator.evaluate(points: points.flatMap { $0 }, count: points.count, tolerance: 1e-7))
    }

    /// Every point here is feasible in exact arithmetic: the activities are ±3.2e38, ±2e38
    /// and 0 against bounds of 1e39, 1e300 or none, and 1e39 − 1e39 = 0 against 5.
    @Test func aBoundBeyondSinglePrecisionNeverRejectsAFeasiblePoint() async throws {
        let points: [[Double]] = [[1.6e38, 1.6e38], [1e38, 1e38], [0, 0]]
        let finite = try await flags(oneRow([1, 1], rl: -.infinity, ru: 1e39), points)
        let infinite = try await flags(oneRow([1, 1], rl: -.infinity, ru: .infinity), points)
        let lower = try await flags(oneRow([-1, -1], rl: -1e39, ru: .infinity), points)
        let both = try await flags(oneRow([1, 1], rl: -1e300, ru: 1e300), points)
        let cancelling = try await flags(oneRow([1, 1], rl: -.infinity, ru: 5), [[1e39, -1e39], [3, 1]])
        // Activities below the stand-in pass today too.
        #expect(Array(finite.suffix(2)) == [true, true] && Array(infinite.suffix(2)) == [true, true])
        withKnownIssue("A6-09: a row bound beyond 3e38 is compared as 3e38 and rejects a feasible point") {
            #expect(finite == [true, true, true])
            #expect(infinite == [true, true, true])
            #expect(lower == [true, true, true])
            #expect(both == [true, true, true])
            #expect(cancelling == [true, true])
        }
    }

    /// Controls: inside the range of single precision the screen still screens.
    @Test func ordinaryAndLargeButRepresentableRowsAreStillScreened() async throws {
        #expect(try await flags(oneRow([1, 1], rl: -.infinity, ru: 10), [[3, 4], [6, 6]]) == [true, false])
        #expect(try await flags(oneRow([1, 1], rl: -.infinity, ru: 1e20), [[4e19, 4e19], [1e20, 1e20]]) == [true, false])
        // Column bounds are exact on the CPU, whatever the size of the coordinate.
        let boxed = oneRow([1, 1], rl: -.infinity, ru: 1e39, xl: 0, xu: 1e38)
        #expect(try await flags(boxed, [[1e39, 0], [1e38, 1e38]]) == [false, true])
    }
}

/// The CPU side of the screen's domain; needs no device.
@Suite struct ScreenDomainTests {
    @Test func theVerdictIsTrustedOnlyWhereSinglePrecisionHoldsTheComputation() {
        func trusted(_ length: Int, _ coefficient: Double, _ component: Double, _ tolerance: Double = 1e-7) -> Bool {
            MetalBatchedActivity.screenIsTrusted(
                rowLength: length, largestCoefficient: coefficient, largestComponent: component, tolerance: tolerance)
        }
        #expect(trusted(2, 1, 10))
        #expect(trusted(100_000, 1e9, 1e9))
        #expect(!trusted(2, 1, 1.6e38))                         // the finding's point
        #expect(trusted(2, 1, 4e29) && !trusted(2, 1, 6e29))    // 8e29 and 1.2e30
        #expect(!trusted(1, 1e39, 1e-20) && !trusted(1, 1e-20, 1e39))   // small product, ∞ in fp32
        #expect(!trusted(1, .infinity, 0) && !trusted(1, .nan, 1))
        #expect(!trusted(1, 1, .infinity) && !trusted(1, 1, .nan))
        #expect(!trusted(2, 1, 1, .infinity) && !trusted(2, 1, 1, .nan) && !trusted(2, 1, 1, 1e30))
        #expect(trusted((1 << 24) - 1, 1, 1) && !trusted(1 << 24, 1, 1))
    }

    @Test func theScaleOfAMatrixIsItsLongestRowAndLargestCoefficient() {
        func scale(_ last: Double) -> (longestRow: Int, largestCoefficient: Double) {
            let a = SparseCSC.fromTriplets(rows: 2, cols: 3, [
                (row: 0, col: 0, value: 2.0), (row: 0, col: 1, value: -7.0), (row: 0, col: 2, value: 0.5),
                (row: 1, col: 1, value: last),
            ])
            let lp = CompiledLP(
                a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-.infinity, -.infinity],
                ru: [.infinity, .infinity])
            return MetalBatchedActivity.screenScale(of: lp.aT)
        }
        let plain = scale(3)
        let negative = scale(-9)
        let broken = scale(.nan)
        #expect(plain.longestRow == 3 && plain.largestCoefficient == 7)
        #expect(negative.longestRow == 3 && negative.largestCoefficient == 9)
        #expect(broken.longestRow == 3 && broken.largestCoefficient == .infinity)
    }
}
