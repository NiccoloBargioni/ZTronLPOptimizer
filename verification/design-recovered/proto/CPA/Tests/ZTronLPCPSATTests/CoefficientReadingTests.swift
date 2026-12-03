// Which coefficients and costs CP-SAT reads, and as what (README §2.5 and §4 "Limits by design").
//
// A value is read as a decimal with at most six places — 0.1 as one tenth — when it is that
// decimal exactly, or the Double nearest to it up to a few units in the last place. Anything
// else is rejected by name: no coefficient is rounded to an integer or dropped for being small.
//
// The expected classifications come from exact rational arithmetic on the bits of each Double
// (python3 with fractions.Fraction), the expected optima from a hand computation.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct CoefficientReadingTests {
    private static let inf = Double.infinity
    private static let two48 = 281_474_976_710_656.0
    private static let two49 = 562_949_953_421_312.0
    private static let two50 = 1_125_899_906_842_624.0

    /// One row `lower ≤ Σ coefficients·x ≤ upper` over integer columns, binary unless bounds are given.
    private func row(
        _ coefficients: [Double], lower: Double = -inf, upper: Double = inf, xl: [Double]? = nil, xu: [Double]? = nil,
        cost: [Double]? = nil, sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        let n = coefficients.count
        let entries = coefficients.enumerated().map { (row: 0, col: $0.offset, value: $0.element) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, entries), c: cost ?? [Double](repeating: 0, count: n),
            sense: sense, xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: 1, count: n),
            rl: [lower], ru: [upper], integerColumns: (0..<n).map { Int32($0) })
    }

    /// The message of the `SolverError.unsupported` that a solve of `lp` throws. Any other
    /// outcome — a result, another error — is recorded as an issue and gives `nil`.
    private func rejection(of lp: CompiledLP) async -> String? {
        var context = SolveContext()
        context.timeLimit = 20
        do {
            let analysis = try await CPSAT(deterministic: true).solve(lp, context: context)
            Issue.record("the model was accepted: \(analysis.status), objective \(String(describing: analysis.objectiveValue))")
            return nil
        } catch SolverError.unsupported(let message) {
            return message
        } catch {
            Issue.record("expected unsupported, got: \(error)")
            return nil
        }
    }

    // MARK: Classification

    /// Values that today pass at scale 1 because they lie within 1e-9, or within four units in
    /// the last place of the *scaled* value, of an integer.
    private func checkValuesThatAreNotIntegers() {
        // 1e-10 and 1.0000000009 would need 10¹⁰; the limit is 10⁶.
        #expect(CPModel.integralScale(for: [1e-10]) == nil)
        #expect(CPModel.integralScale(for: [1, 1e-10]) == nil)
        #expect(CPModel.integralScale(for: [1.0000000009]) == nil)
        // Six places are six places at every magnitude: this is not 4,000,000,000.
        #expect(CPModel.integralScale(for: [4_000_000_000.000001]) == 1_000_000)
        // Halves are not integers. Times 10 they are, and stay below 2⁵³ …
        #expect(CPModel.integralScale(for: [Self.two49 + 0.5]) == 10)
        #expect(CPModel.integralScale(for: [7e14 + 0.5]) == 10)
        // … or do not: (1e15 + 0.5)·10 ≥ 2⁵³.
        #expect(CPModel.integralScale(for: [1e15 + 0.5]) == nil)
        // 2⁴⁹ + 0.375 and 2⁴⁸ + 0.1875 need 10³ and 10⁴, which take them past 2⁵³.
        #expect(CPModel.integralScale(for: [Self.two49 + 0.375]) == nil)
        #expect(CPModel.integralScale(for: [Self.two48 + 0.1875, -Self.two48]) == nil)
    }

    @Test func aValueNearAnIntegerIsNotThatInteger() {
        checkValuesThatAreNotIntegers()
        // Control: what was rejected is still rejected, what was a decimal is still one.
        #expect(CPModel.integralScale(for: [1e-7]) == nil)
        #expect(CPModel.integralScale(for: [1.000000002]) == nil)
        #expect(CPModel.integralScale(for: [0.1, 0.2, 0.3]) == 10)
        #expect(CPModel.integralScale(for: [Self.two48 + 0.5]) == 10)
        #expect(CPModel.integralScale(for: [1_000_000_000.1]) == 10)
    }

    /// Control: data computed from decimals is a unit or two in the last place off the Double
    /// of the decimal it stands for, and is read as that decimal — as it always was.
    @Test func computedDecimalsAreReadAsTheDecimalsTheyStandFor() throws {
        #expect(0.1 + 0.2 != 0.3)
        #expect(CPModel.integralScale(for: [0.1 + 0.2]) == 10)
        #expect(0.07 * 100 != 7)
        #expect(CPModel.integralScale(for: [0.07 * 100]) == 1)
        // 1 + 158381·1e-6 is 1.1583809999999999, one unit in the last place below 1.158381.
        let computed = 1.0 + 158_381.0 * 1e-6
        #expect(computed != 1.158381)
        #expect(CPModel.integralScale(for: [computed]) == 1_000_000)
        let model = try CPModel(row([computed, 1], upper: 2))
        #expect(Set(model.linCoef) == [1_158_381, 1_000_000])
        #expect(model.linRHS == [2_000_000])
        // The LP propagator reads the same integers.
        let products = row([0.07, 4.35], upper: 3)
        let productsModel = try CPModel(products)
        let relaxation = try #require(RelaxationData(problem: products, model: productsModel))
        #expect(relaxation.rowCoef == [7, 435])
        #expect(Set(productsModel.linCoef) == [7, 435])
    }

    // MARK: Rejection by name

    private func checkRejectionsAtLoad() {
        func message(_ lp: CompiledLP) -> String {
            do {
                _ = try CPModel(lp)
                return "(loaded)"
            } catch SolverError.unsupported(let text) {
                return text
            } catch {
                return "(another error: \(error))"
            }
        }
        // 1e-10·x₁ + 1e-10·x₂ ≥ 1e-10.
        let tiny = message(row([1e-10, 1e-10], lower: 1e-10))
        #expect(tiny.contains("integral") && tiny.contains("1e-10") && tiny.contains("x1"), "\(tiny)")
        // x₁ − 1.0000000009·x₂ ≥ 0.
        let almost = message(row([1, -1.0000000009], lower: 0))
        #expect(almost.contains("integral") && almost.contains("-1.0000000009") && almost.contains("x2"), "\(almost)")
        // (2⁴⁹ + 0.375)·x₁ + (2⁴⁹ + 0.375)·x₂ − (2⁵⁰ + 0.75)·x₃ = 0.
        let eighths = message(row([Self.two49 + 0.375, Self.two49 + 0.375, -(Self.two50 + 0.75)], lower: 0, upper: 0))
        #expect(eighths.contains("integral") && eighths.contains("x1"), "\(eighths)")
        // The objective follows the same rule.
        let cost = message(row([1, 1], upper: 1, cost: [1, 1e-10]))
        #expect(cost.contains("objective") && cost.contains("1e-10") && cost.contains("x2"), "\(cost)")
    }

    @Test func whatCannotBeReadIsRejectedByName() {
        checkRejectionsAtLoad()
    }

    /// Models whose answer was wrong, or an internal error, because a coefficient was rounded.
    private func checkRejectionsOfSolves() async {
        // min x₁ + x₂ s.t. 1e-10·x₁ + 1e-10·x₂ ≥ 1e-10 over binaries: the optimum is 1; with
        // the coefficients read as 0 the row vanishes and 0 is "optimal".
        let covering = row([1e-10, 1e-10], lower: 1e-10, cost: [1, 1])
        #expect(await rejection(of: covering)?.contains("integral") == true)
        // max y s.t. 1e-10·x − y ≥ 0, x ≤ 2e10: the optimum is 1 (x ≥ 1e10); read as −y ≥ 0 it is 0.
        let implied = row([1e-10, -1], lower: 0, xu: [2e10, 1], cost: [0, -1], sense: .maximize)
        #expect(await rejection(of: implied)?.contains("integral") == true)
        // min z s.t. 1e-10·z ≥ 1, z ≤ 2e10: the optimum is 1e10; read as 0 ≥ 1 it is "infeasible".
        let single = row([1e-10], lower: 1, xu: [2e10], cost: [1])
        #expect(await rejection(of: single)?.contains("integral") == true)
        // min x s.t. x − 1.0000000009·y ≥ 0 with y = 10⁶: the optimum is 1000001; read as
        // x − y ≥ 0 the answer 1000000 fails the final check, an internal error.
        let almost = row([1, -1.0000000009], lower: 0, xl: [0, 1e6], xu: [2e6, 1e6], cost: [1, 0])
        #expect(await rejection(of: almost)?.contains("integral") == true)
        // max x₁ + x₂ + x₃ over binaries s.t. the row of eighths = 0: (1, 1, 1) satisfies it
        // exactly, so the optimum is 3; with the eighths rounded away it is 0.
        let eighths = row(
            [Self.two49 + 0.375, Self.two49 + 0.375, -(Self.two50 + 0.75)], lower: 0, upper: 0, cost: [-1, -1, -1], sense: .maximize)
        #expect(await rejection(of: eighths)?.contains("integral") == true)
    }

    @Test func aModelWithSuchACoefficientIsRejectedNotSolved() async {
        await checkRejectionsOfSolves()
        // Control: 1e-7 was always rejected.
        #expect(await rejection(of: row([1e-7, 1e-7], lower: 1e-7, cost: [1, 1]))?.contains("integral") == true)
    }

    // MARK: Halves at 2⁴⁹

    /// a·x + y ≥ a + 0.5, x binary, y ∈ [0, 3], minimize y. x = 0 leaves y ≥ a + 0.5, which
    /// y cannot reach, and x = 1 leaves y ≥ 0.5: the optimum is 1, at (1, 1).
    private func checkLargeHalf(_ a: Double) async throws {
        #expect(a != a.rounded() && (a * 2) == (a * 2).rounded())
        let lp = row([a, 1], lower: a + 0.5, xu: [1, 3], cost: [0, 1])
        let analysis = try await CPSAT(deterministic: true).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 1, "a = \(a): objective \(String(describing: analysis.objectiveValue))")
        #expect(analysis.primal == [1, 1])
    }

    @Test func aLargeHalfIsScaledNotRounded() async throws {
        try await checkLargeHalf(Self.two49 + 0.5)
        try await checkLargeHalf(7e14 + 0.5)
        // Control: below 2⁴⁹ a half was always a half.
        try await checkLargeHalf(Self.two48 + 0.5)
        try await checkLargeHalf(1_099_511_627_776.5)
    }

    /// max (2⁴⁹ + 0.5)·x over a binary x is 2⁴⁹ + 0.5, not 2⁴⁹ + 1.
    private func checkLargeHalfAsACost() async throws {
        let cost = Self.two49 + 0.5
        let lp = CompiledLP(
            a: SparseCSC(rows: 0, cols: 1), c: [-cost], sense: .maximize, xl: [0], xu: [1], rl: [], ru: [], integerColumns: [0])
        let analysis = try await CPSAT(deterministic: true).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == cost)
    }

    @Test func aLargeHalfInTheObjectiveIsScaledNotRounded() async throws {
        try await checkLargeHalfAsACost()
    }
}
