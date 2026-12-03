// The table "Linear programs: ill-conditioned ones" of README §5, computed.
//
// `ZTronLPBenchmarks hilbert` prints it and `ReadmeHilbertTableTests` compares it with the
// table in README.md, so the published table cannot drift away from what the engines do.

import Foundation
import ZTronLPCore
import ZTronLPNumerics

public enum HilbertTable {
    /// The orders of the published table.
    public static let orders = 3...12

    /// One row: what a set of engines returns on the four formulations of one order.
    public struct Row: Sendable {
        public let order: Int
        /// LAPACK's estimate of the 1-norm condition number of the Hilbert matrix
        /// (`DenseLU.conditionEstimate()`); NaN when the factorization fails.
        public let conditionEstimate: Double
        /// The largest |x_j − 1| of a dense solve of H·x = b (`denseSolve`); NaN when it fails.
        public let denseSolve: Double
        /// Per engine, the largest |x_j − 1| over the four formulations; infinite when an
        /// answer has no primal values.
        public let distance: [Double]
        /// The largest relative error of an objective value, over all answers that have one.
        public let objectiveError: Double
        /// Per engine, the answers whose `warnings` is not empty, whatever the warning says.
        public let warnedByEngine: [Int]
        /// Answers in all: engines × formulations.
        public let answers: Int
        /// The answers whose status is not `.optimal`, as "formulation, engine: status".
        public let notOptimal: [String]

        /// Answers with a warning, over all engines.
        public var warned: Int { warnedByEngine.reduce(0, +) }

        /// The row as it is printed in README §5.
        public var markdown: String {
            let cells = [String(order), oneDigit(conditionEstimate), oneDigit(denseSolve)]
                + distance.map(oneDigit) + [oneDigit(objectiveError), "\(warned) of \(answers)"]
            return "| " + cells.joined(separator: " | ") + " |"
        }
    }

    /// Solves the four formulations of one order with every engine.
    public static func row(
        order: Int, engines: [(name: String, strategy: any SolverStrategy)]
    ) async throws -> Row {
        let system = InstanceGenerator.hilbert(order: order, form: .equality).lp
        let matrix = DenseMatrix(system.a)
        let condition = (try? DenseLU(matrix))?.conditionEstimate() ?? .nan
        let dense = denseSolve(matrix, system.rl).map(distanceFromOnes) ?? .nan

        var distance = [Double](repeating: 0, count: engines.count)
        var warned = [Int](repeating: 0, count: engines.count)
        var objectiveError = 0.0
        var notOptimal: [String] = []
        for form in HilbertForm.allCases {
            let instance = InstanceGenerator.hilbert(order: order, form: form)
            for (k, engine) in engines.enumerated() {
                let analysis = try await solve(engine.strategy, instance.lp)
                if analysis.status != .optimal {
                    notOptimal.append("\(form.rawValue), \(engine.name): \(analysis.status)")
                }
                distance[k] = Swift.max(distance[k], analysis.primal.map(distanceFromOnes) ?? .infinity)
                if let objective = analysis.objectiveValue {
                    objectiveError = Swift.max(
                        objectiveError, ReferenceValues.relativeError(objective, reference: instance.objective))
                }
                if !analysis.warnings.isEmpty { warned[k] += 1 }
            }
        }
        return Row(
            order: order, conditionEstimate: condition, denseSolve: dense, distance: distance,
            objectiveError: objectiveError, warnedByEngine: warned,
            answers: engines.count * HilbertForm.allCases.count, notOptimal: notOptimal)
    }

    /// The two header lines of the table, for the given engine names.
    public static func header(engines: [String]) -> [String] {
        let titles = ["Order", "Condition estimate", "Dense solve"] + engines.map { "`\($0)`" }
            + ["Objective, worst relative error", "Answers with a warning"]
        return [
            "| " + titles.joined(separator: " | ") + " |",
            "|" + String(repeating: "---|", count: titles.count),
        ]
    }

    /// One significant digit, the way the table prints a number: 7e2, 1e-15, 2.
    public static func oneDigit(_ value: Double) -> String {
        guard value.isFinite else { return value.isNaN ? "nan" : "inf" }
        if value == 0 { return "0" }
        // "%.0e" gives "7e+02": keep the digit, print the exponent as an integer.
        let parts = String(format: "%.0e", value).split(separator: "e")
        guard parts.count == 2, let exponent = Int(parts[1]) else { return String(value) }
        return exponent == 0 ? String(parts[0]) : "\(parts[0])e\(exponent)"
    }

    private static func distanceFromOnes(_ x: [Double]) -> Double {
        var worst = 0.0
        for value in x { worst = Swift.max(worst, abs(value - 1)) }
        return worst
    }

    private static func solve(_ strategy: any SolverStrategy, _ lp: CompiledLP) async throws -> any SolutionAnalysis {
        try await strategy.solve(lp, context: SolveContext())
    }
}
