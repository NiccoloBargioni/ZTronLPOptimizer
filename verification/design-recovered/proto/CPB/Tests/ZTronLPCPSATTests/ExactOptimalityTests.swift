// `.optimal` from CP-SAT is a proof, not a gap (findings B5-03 and A5-05).
//
// CP-SAT's objective is an exact integer — the costs times a power of 10, divided by their
// common divisor — so the search knows the smallest improvement that exists and can prove
// that none is left. These tests compare `.optimal` results with exhaustive enumeration on
// the models where a tolerance on the reported objective used to end the search early:
// costs with up to six decimals and objective values below 1, and integral costs under a
// large objective constant. Whenever the status is `.optimal`, the objective is the optimum
// and `bound` equals it.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

@Suite struct ExactOptimalityTests {
    /// The ways a run is configured in these tests.
    private static let configurations: [(name: String, strategy: CPSAT)] = [
        ("deterministic", CPSAT(deterministic: true)),
        ("deterministic, no LP propagator", CPSAT(lpPropagator: false, deterministic: true)),
        ("4 workers", CPSAT(workers: 4)),
        ("3 workers, no LP propagator", CPSAT(workers: 3, lpPropagator: false, seed: 7)),
    ]

    /// A model over integer columns, with its objective given in the model's own sense.
    private func program(
        cost: [Double], constant: Double = 0, maximize: Bool = false, lower: [Double], upper: [Double],
        rows: [(coefficients: [Double], lower: Double, upper: Double)] = []
    ) -> CompiledLP {
        let n = cost.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, a) in row.coefficients.enumerated() where a != 0 { entries.append((i, j, a)) }
        }
        let base = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n),
            sense: maximize ? .maximize : .minimize, xl: lower, xu: upper, rl: rows.map(\.lower), ru: rows.map(\.upper),
            integerColumns: (0..<n).map { Int32($0) })
        return base.withObjective(cost, constant: constant)
    }

    /// What is wrong with `analysis` as the answer to `lp`, judged by enumeration; `nil` when
    /// nothing is. One objective step is at least 1e-6 of the largest value used here, so a
    /// relative 1e-9 tells a step from rounding.
    private func defect(of analysis: CPSATAnalysis, on lp: CompiledLP) -> String? {
        let reference = bruteForce(lp)
        guard let expected = reference.objective else {
            return analysis.status == .infeasible ? nil : "expected infeasible, got \(analysis.status)"
        }
        guard analysis.status == .optimal, let objective = analysis.objectiveValue, let primal = analysis.primal else {
            return "expected optimal \(expected), got \(analysis.status)"
        }
        let bound = analysis.bound.map { "\($0)" } ?? "nil"
        if abs(objective - expected) > 1e-9 * max(1, abs(expected)) {
            return "optimal with objective \(objective) and bound \(bound), the optimum is \(expected)"
        }
        let violation = lp.maxViolation(at: primal)
        if violation.bounds > 1e-9 || violation.rows > 1e-9 || primal.contains(where: { $0 != $0.rounded() }) {
            return "the returned point is not a feasible integer point"
        }
        if abs(lp.objective(at: primal) - objective) > 1e-9 * max(1, abs(objective)) {
            return "the returned point does not have the reported objective"
        }
        if analysis.bound != objective {
            return "optimal with objective \(objective), which is the optimum, and bound \(bound)"
        }
        return nil
    }

    /// Solves `lp` in every configuration and returns the answers that enumeration contradicts.
    private func defects(_ label: String, _ lp: CompiledLP) async throws -> [String] {
        var found: [String] = []
        for (name, strategy) in Self.configurations {
            let analysis = try await strategy.solve(lp)
            if let defect = defect(of: analysis, on: lp) { found.append("\(label), \(name): \(defect)") }
        }
        return found
    }

    /// The models of finding B5-03 and of finding A5-05: costs of 1e-6, objective values far
    /// below 1 or just above a constant.
    @Test func costsWithSixDecimalsAreProvenOptimal() async throws {
        var found: [String] = []
        // max 1e-6·x, x ∈ [0, 50]: the optimum is 5e-5.
        found += try await defects("max 1e-6 x", program(cost: [1e-6], maximize: true, lower: [0], upper: [50]))
        // The same above a constant: the optimum is 3.500007.
        found += try await defects(
            "max 1e-6 x + 3.5", program(cost: [1e-6], constant: 3.5, maximize: true, lower: [0], upper: [7]))
        // min Σ j·1e-6·x_j with Σ x_j ≥ 1 over 12 binaries: the optimum is 1e-6, at x_1 = 1.
        let n = 12
        found += try await defects("cheapest of twelve", program(
            cost: (1...n).map { Double($0) * 1e-6 }, lower: [Double](repeating: 0, count: n),
            upper: [Double](repeating: 1, count: n), rows: [([Double](repeating: 1, count: n), 1, .infinity)]))
        // A knapsack whose weights and values are multiples of 1e-6: the optimum is 2.4e-5.
        found += try await defects("knapsack", program(
            cost: [4e-6, 6e-6, 9e-6, 11e-6, 13e-6], maximize: true, lower: [0, 0, 0, 0, 0], upper: [1, 1, 1, 1, 1],
            rows: [([3e-6, 5e-6, 7e-6, 9e-6, 11e-6], -.infinity, 20e-6)]))
        #expect(found.isEmpty, "\(found.count) answers are not the optimum: \(found.prefix(4))")
    }

    /// The control: integral costs and objective values below 10⁴, where the tolerance was
    /// smaller than one objective step and the proof has always been exact. Nothing here may
    /// change.
    @Test func integralCostsBelowTenThousandWereAndStayExact() async throws {
        var found: [String] = []
        for seed in 0..<30 as Range<UInt64> {
            var options = RandomIPOptions()
            options.variables = 4 + Int(seed % 3)
            options.rows = 2 + Int(seed % 4)
            options.maximize = seed % 2 == 1
            options.fractional = seed % 5 == 0
            found += try await defects("seed \(seed)", randomIntegerProgram(seed: 31_000 + seed, options: options))
        }
        found += try await defects("knapsack", InstanceGenerator.randomMILP(rows: 3, columns: 14, seed: 6))
        #expect(found.isEmpty, "\(found.count) answers are not the optimum: \(found.prefix(4))")
    }
}

extension ExactOptimalityTests {
    /// The family: random small programs whose integral costs are divided by 10⁴, 10⁵ and
    /// 10⁶, and the same programs with integral costs under an objective constant of 10⁶ —
    /// where the tolerance was 100 objective steps as well.
    @Test func scaledAndShiftedObjectivesMatchExhaustiveSearch() async throws {
        var found: [String] = []
        var feasible = 0
        for seed in 0..<45 as Range<UInt64> {
            var options = RandomIPOptions()
            options.variables = 4 + Int(seed % 3)
            options.rows = 2 + Int(seed % 4)
            options.maximize = seed % 2 == 1
            let lp = randomIntegerProgram(seed: 31_000 + seed, options: options)
            if bruteForce(lp).objective != nil { feasible += 1 }
            // The costs and the constant in the model's own sense.
            let cost = (0..<lp.n).map { lp.reportedObjective(lp.c[$0]) }
            let constant = lp.reportedObjective(lp.c0)
            let variant: CompiledLP
            switch seed % 4 {
            case 0: variant = lp.withObjective(cost.map { $0 * 1e-4 }, constant: constant * 1e-4)
            case 1: variant = lp.withObjective(cost.map { $0 * 1e-5 }, constant: constant * 1e-5)
            case 2: variant = lp.withObjective(cost.map { $0 * 1e-6 }, constant: constant * 1e-6)
            default: variant = lp.withObjective(cost, constant: constant + 1_000_000)
            }
            found += try await defects("seed \(seed)", variant)
        }
        // The generator has to produce feasible programs for the test to mean anything.
        #expect(feasible > 25)
        #expect(found.isEmpty, "\(found.count) answers are not the optimum: \(found.prefix(4))")
    }
}
