// How coefficients become integers (specification §10.1): an integer exactly, a decimal with
// at most six places as that decimal, anything else rejected with `SolverError.unsupported`.
// Findings A5-02, B5-02 and case (b) of A5-01.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct CoefficientReadingTests {
    private let p48 = 281_474_976_710_656.0     // 2⁴⁸
    private let p49 = 562_949_953_421_312.0     // 2⁴⁹
    private let inf = Double.infinity

    /// One row over integer columns with lower bound 0.
    private func row(
        _ coefficients: [Double], _ lower: Double, _ upper: Double, xu: [Double], cost: [Double]? = nil,
        maximize: Bool = false
    ) -> CompiledLP {
        let n = coefficients.count
        let entries = coefficients.enumerated().map { (row: 0, col: $0.offset, value: $0.element) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, entries), c: cost ?? [Double](repeating: 0, count: n),
            sense: maximize ? .maximize : .minimize, xl: [Double](repeating: 0, count: n), xu: xu,
            rl: [lower], ru: [upper], integerColumns: (0..<n).map { Int32($0) })
    }

    /// The message of the `.unsupported` that loading throws; `nil` when the model is accepted.
    private func rejection(_ lp: CompiledLP) -> String? {
        do {
            _ = try CPModel(lp)
            return nil
        } catch SolverError.unsupported(let message) {
            return message
        } catch {
            return "another error: \(error)"
        }
    }

    // MARK: The defect

    @Test func unreadableCoefficientsAreRejectedAtLoad() {
        withKnownIssue("A5-02, B5-02: a coefficient within max(1e-9, 4 ulp) of an integer is rounded") { checkRejections() }
    }

    @Test func theSolveReportsUnsupported() async {
        await withKnownIssue("A5-02 D3: internalInconsistency instead of unsupported") { await checkTheSolveRejects() }
    }

    @Test func aLargeDecimalIsReadExactly() async {
        await withKnownIssue("B5-02 M7b: 2^48 + 0.1875 is rounded to 2^48") { try await checkLargeDecimal() }
    }

    private func checkRejections() {
        // A5-02 D3 and B5-02 M4: 1e-10 is not zero.
        #expect(rejection(row([1e-10, 1], -inf, 1, xu: [1e9, 1]))?.contains("integral") == true)
        #expect(rejection(row([1e-10, 1e-10], 1e-10, inf, xu: [1, 1]))?.contains("integral") == true)
        // B5-02 M7: ten decimals.
        #expect(rejection(row([1, -1.0000000009], 0, inf, xu: [1e6, 1e6]))?.contains("integral") == true)
        // B5-02 M3: 0.375 at 2⁴⁹ is no integer, and as a decimal its scaled value passes 2⁵².
        let m3 = row([p49 + 0.375, p49 + 0.375, -(2 * p49 + 0.75)], 0, 0, xu: [1, 1, 1])
        #expect(rejection(m3)?.contains("integral") == true)
        // A5-01 (b), probe D14.
        #expect(rejection(row([1e15 + 0.5, 1], 1e15 + 1, inf, xu: [1, 3]))?.contains("integral") == true)
        // The objective is read by the same rule.
        #expect(rejection(row([1, 1], -inf, 1, xu: [1, 1], cost: [p49 + 0.375, 1]))?.contains("objective") == true)
    }

    private func checkTheSolveRejects() async {
        // max x + y subject to 1e-10·x + y ≤ 1.
        let lp = row([1e-10, 1], -inf, 1, xu: [1e9, 1], cost: [1, 1], maximize: true)
        do {
            _ = try await CPSAT(deterministic: true).solve(lp)
            Issue.record("the model was accepted")
        } catch SolverError.unsupported(let message) {
            #expect(message.contains("integral"))
        } catch {
            Issue.record("expected unsupported, got \(error)")
        }
    }

    private func checkLargeDecimal() async throws {
        // 281474976710656.2 is stored as 2⁴⁸ + 0.1875: the Double nearest to that decimal.
        #expect(CPModel.integralScale(for: [p48 + 0.1875]) == 10)
        // (2⁴⁸ + 0.1875)·x − 2⁴⁸·y ≤ 0 over binaries excludes x = 1 for either y.
        let lp = row([p48 + 0.1875, -p48], -inf, 0, xu: [1, 1], cost: [1, 0], maximize: true)
        let analysis = try await CPSAT(deterministic: true).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 0)
        if let x = analysis.primal {
            #expect(lp.maxViolation(at: x).rows == 0)
        }
    }

    // MARK: Control

    @Test func integersDecimalsAndComputedValuesAreReadAsBefore() {
        #expect(CPModel.integralScale(for: [1, 2, -3]) == 1)
        #expect(CPModel.integralScale(for: [0.1, 0.2, 0.3]) == 10)
        #expect(CPModel.integralScale(for: [0.1 + 0.2]) == 10)                          // one ulp above 0.3
        #expect(CPModel.integralScale(for: [17.0 + 123_456.0 * 1e-6]) == 1_000_000)     // computed, not parsed
        #expect(CPModel.integralScale(for: [123_456.789012]) == 1_000_000)
        #expect(CPModel.integralScale(for: [9_007_199_254_740_991]) == 1)               // 2⁵³ − 1
        #expect(CPModel.integralScale(for: [9_007_199_254_740_992]) == nil)
        #expect(rejection(row([1e-7, 1], -inf, 1, xu: [1, 1]))?.contains("integral") == true)
        #expect(rejection(row([4e-10, 1e-6], -inf, 1, xu: [1, 1]))?.contains("integral") == true)
        #expect(rejection(row([0.125, 0.000001], 0.125, inf, xu: [1, 1])) == nil)
    }
}

@Suite struct ScaledIntegerTests {
    @Test func readings() {
        #expect(CPModel.scaledInteger(3, scale: 1) == 3)
        #expect(CPModel.scaledInteger(0, scale: 1_000_000) == 0)
        #expect(CPModel.scaledInteger(0.1, scale: 1) == nil)
        #expect(CPModel.scaledInteger(0.1, scale: 10) == 1)
        #expect(CPModel.scaledInteger(-0.25, scale: 100) == -25)
        #expect(CPModel.scaledInteger(0.1 + 0.2, scale: 10) == 3)
        #expect(CPModel.scaledInteger(1e-10, scale: 1) == nil)
        #expect(CPModel.scaledInteger(1.0000000009, scale: 1) == nil)
        #expect(CPModel.scaledInteger(1e15 + 0.5, scale: 1) == nil)
        #expect(CPModel.scaledInteger(562_949_953_421_312.375, scale: 1) == nil)        // 2⁴⁹ + 0.375
        #expect(CPModel.scaledInteger(562_949_953_421_312.375, scale: 10) == nil)       // beyond 2⁵²
        #expect(CPModel.scaledInteger(281_474_976_710_656.2, scale: 10) == 2_814_749_767_106_562)
        #expect(CPModel.scaledInteger(9_007_199_254_740_991, scale: 1) == 9_007_199_254_740_991)
        #expect(CPModel.scaledInteger(9_007_199_254_740_992, scale: 1) == nil)
        #expect(CPModel.scaledInteger(.nan, scale: 1) == nil)
    }
}
