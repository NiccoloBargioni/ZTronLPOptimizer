import Testing
import ZTronLPCore
import ZTronLPInteriorPoint

// `InteriorPoint(crossover: .none)` and the objective it reports (finding B3-02).
//
// A column with a finite bound of magnitude B is shifted to x' = x − l inside the interior
// point, and its convergence test is relative to the magnitudes of that shifted problem.

/// What `.optimal` allows for the objective of the model below: the gap, 1e-8·(1 + 2/3), plus
/// 1e-7 (the two feasibility tolerances) times the sizes they act on: the optimal duals (2/3
/// in sum), the solution (2/3) and the row activities (2). Together 3.5e-7.
private let objectiveAllowance = 4e-7

/// min x + y subject to x + 2y ≥ 1 and 2x + y ≥ 1, the same bounds on both columns. The optimum
/// is 2/3 at (1/3, 1/3), with duals (1/3, 1/3), whenever the bounds contain that point.
private func twoRows(lower: Double, upper: Double) -> CompiledLP {
    let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, 2), (1, 0, 2), (1, 1, 1)]
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, entries), c: [1, 1],
        xl: [lower, lower], xu: [upper, upper], rl: [1, 1], ru: [.infinity, .infinity])
}

/// `.optimal` with the optimum, or a numerical failure where the model need not be solved.
private func expectOptimumOrFailure(_ analysis: InteriorPointAnalysis, mustSolve: Bool, _ label: String) {
    switch analysis.status {
    case .optimal:
        let objective = analysis.objectiveValue ?? .nan
        #expect(
            abs(objective - 2.0 / 3) <= objectiveAllowance,
            "\(label): .optimal with objective \(objective), the optimum is 2/3")
    case .numericalFailure(let message):
        #expect(!mustSolve, "\(label): \(message)")
    default:
        Issue.record("\(label): \(analysis.status)")
    }
}

@Suite struct InteriorObjectiveTests {
    /// The box of the finding, and a lower bound alone, which shifts the column just the same.
    @Test func aLargeBoxDoesNotChangeTheReportedOptimum() async throws {
        var cases: [(label: String, lp: CompiledLP, mustSolve: Bool)] = []
        for box in [1e2, 1e4, 1e6, 1e8, 1e9, 1e10, 1e11] {
            cases.append(("box ±\(box)", twoRows(lower: -box, upper: box), box <= 1e6))
        }
        for lower in [1e4, 1e10] {
            cases.append(("lower bound −\(lower) alone", twoRows(lower: -lower, upper: .infinity), lower <= 1e6))
        }
        var analyses: [InteriorPointAnalysis] = []
        for example in cases {
            analyses.append(try await InteriorPoint(crossover: .none).solve(example.lp))
        }
        withKnownIssue("B3-02: InteriorPoint(crossover: .none) reports .optimal with a wrong objective inside a large box") {
            for (example, analysis) in zip(cases, analyses) {
                expectOptimumOrFailure(analysis, mustSolve: example.mustSolve, example.label)
            }
        }
    }

    /// Controls: bounds of ordinary size without crossover, and the default strategy on large
    /// boxes. Their answers must not change.
    @Test func ordinaryBoundsAndTheDefaultStrategyAreUnaffected() async throws {
        for (lower, upper) in [(0.0, Double.infinity), (-2.0, 2.0), (-1.0, 1.0)] {
            let analysis = try await InteriorPoint(crossover: .none).solve(twoRows(lower: lower, upper: upper))
            #expect(analysis.status == .optimal, "[\(lower), \(upper)]: \(analysis.status)")
            #expect(abs((analysis.objectiveValue ?? .nan) - 2.0 / 3) <= objectiveAllowance)
        }
        for box in [1e6, 1e11] {
            let crossed = try await InteriorPoint().solve(twoRows(lower: -box, upper: box))
            #expect(crossed.status == .optimal, "box ±\(box): \(crossed.status)")
            #expect(abs((crossed.objectiveValue ?? .nan) - 2.0 / 3) <= 1e-9, "box ±\(box)")
        }
    }
}
