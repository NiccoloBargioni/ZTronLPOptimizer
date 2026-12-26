import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// `Automatic` as a portfolio on integer models (specification v0.2 §9.4, group AUT-01): a model
// whose columns are all integer and which CP-SAT accepts is run by branch and bound and CP-SAT
// together; every other model is run as before.

private let inf = Double.infinity

/// The small models of this suite: one row `Σ aⱼxⱼ ≤ b`, maximizing `Σ vⱼxⱼ`.
private enum Models {
    static func weights(_ n: Int) -> [Double] { (0..<n).map { Double(3 + ($0 * 7) % 11) } }
    static func values(_ n: Int) -> [Double] { (0..<n).map { Double(5 + ($0 * 5) % 13) } }

    /// The row over `coefficients`, with every column an integer in 0...1 unless said otherwise.
    static func oneRow(
        coefficients: [Double], lower: [Double]? = nil, upper: [Double]? = nil, integer: [Int]? = nil
    ) -> CompiledLP {
        let n = coefficients.count
        let capacity = (weights(n).reduce(0, +) / 2).rounded(.down)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: coefficients[$0]) }),
            // A maximization is stored as the minimization of −v.
            c: values(n).map { -$0 }, sense: .maximize,
            xl: lower ?? [Double](repeating: 0, count: n), xu: upper ?? [Double](repeating: 1, count: n),
            rl: [-inf], ru: [capacity], integerColumns: (integer ?? Array(0..<n)).map { Int32($0) })
    }

    /// A binary knapsack with whole weights and values.
    static func knapsack(columns n: Int = 10) -> CompiledLP {
        oneRow(coefficients: weights(n))
    }

    /// The knapsack with its last column continuous.
    static func withAContinuousColumn(columns n: Int = 10) -> CompiledLP {
        oneRow(coefficients: weights(n), integer: Array(0..<(n - 1)))
    }

    /// The knapsack with an integer column that has no upper bound.
    static func withAnInfiniteBound(columns n: Int = 10) -> CompiledLP {
        var upper = [Double](repeating: 1, count: n)
        upper[0] = inf
        return oneRow(coefficients: weights(n), upper: upper)
    }

    /// The knapsack with a weight that no power of 10 up to 1e6 makes whole.
    static func withACoefficientOfSevenDecimals(columns n: Int = 10) -> CompiledLP {
        var coefficients = weights(n)
        coefficients[0] = 0.1234567
        return oneRow(coefficients: coefficients)
    }

    /// The knapsack with an integer column that has no whole value between its bounds.
    static func withAnEmptyDomain(columns n: Int = 10) -> CompiledLP {
        var lower = [Double](repeating: 0, count: n)
        var upper = [Double](repeating: 1, count: n)
        lower[0] = 0.2
        upper[0] = 0.8
        return oneRow(coefficients: weights(n), lower: lower, upper: upper)
    }
}

/// Whether `CPSAT().solve` throws `SolverError.unsupported` on the model.
private func solveRefuses(_ problem: CompiledLP) async -> Bool {
    var context = SolveContext()
    context.timeLimit = 2
    do {
        _ = try await CPSAT().solve(problem, context: context)
        return false
    } catch SolverError.unsupported {
        return true
    } catch {
        Issue.record("CP-SAT threw \(error)")
        return false
    }
}

@Suite struct AutomaticPortfolioTests {
    // MARK: AUT-01.1

    @Test func cpsatAcceptsItsModelClass() {
        #expect(CPSAT.accepts(Models.knapsack()), "a binary knapsack")
        #expect(!CPSAT.accepts(Models.withAContinuousColumn()), "a continuous column")
        #expect(!CPSAT.accepts(Models.withAnInfiniteBound()), "an integer column with an infinite bound")
        #expect(!CPSAT.accepts(Models.withACoefficientOfSevenDecimals()), "a coefficient 0.1234567")
    }

    /// The loader goes on with a harmless domain where a column has no whole value, and
    /// reports infeasibility: such a model is in the class, and its answer is a result.
    @Test func aModelTheLoaderFindsInfeasibleIsAccepted() async throws {
        let model = Models.withAnEmptyDomain()
        #expect(CPSAT.accepts(model))
        let analysis = try await CPSAT().solve(model)
        #expect(analysis.status == .infeasible)
    }

    /// `accepts` is the loader's own test: it says no exactly where `solve` throws
    /// `unsupported`.
    @Test func acceptsSaysWhatSolveDoes() async {
        let models: [(String, CompiledLP)] = [
            ("knapsack", Models.knapsack()), ("empty domain", Models.withAnEmptyDomain()),
            ("random integer", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)),
            ("continuous column", Models.withAContinuousColumn()),
            ("infinite bound", Models.withAnInfiniteBound()),
            ("seven decimals", Models.withACoefficientOfSevenDecimals()),
            ("random mixed", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3, integerFraction: 0.5)),
            ("random data", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3, integralData: false)),
        ]
        var accepted = 0
        for (name, model) in models {
            let refused = await solveRefuses(model)
            #expect(CPSAT.accepts(model) == !refused, "\(name): solve \(refused ? "refuses" : "runs")")
            if !refused { accepted += 1 }
        }
        // Both answers are in the list.
        #expect(accepted == 3, "\(accepted) of \(models.count) models run")
    }

    // MARK: AUT-01.2

    @Test func integerModelsChooseThePortfolio() {
        #expect(Automatic.choice(for: Models.knapsack()) == .integerPortfolio)
        #expect(Automatic.choice(for: Models.withAContinuousColumn()) == .branchAndBound)
    }

    /// Every integer model that CP-SAT accepts, one that its loader finds infeasible included.
    @Test func everyAcceptedIntegerModelChoosesThePortfolio() {
        #expect(Automatic.choice(for: Models.knapsack(columns: 40)) == .integerPortfolio)
        #expect(Automatic.choice(for: Models.withAnEmptyDomain()) == .integerPortfolio)
        #expect(Automatic.choice(for: InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)) == .integerPortfolio)
        #expect(Automatic.choice(for: InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 12, upper: 7)) == .integerPortfolio)
    }

    /// What this group must not change: the choice for a model with an integer and a
    /// continuous column, for an integer model that CP-SAT refuses, and for every LP. Each
    /// expectation is the choice as it was before the group.
    @Test func everyOtherModelKeepsItsChoice() {
        // An integer and a continuous column.
        #expect(Automatic.choice(for: Models.withAContinuousColumn()) == .branchAndBound)
        #expect(Automatic.choice(for: InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3, integerFraction: 0.5)) == .branchAndBound)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 10, columns: 5, integer: true)) == .branchAndBound)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 20_000, columns: 50, integer: true, denseColumn: true)) == .branchAndBound)
        // Every column integer, and CP-SAT refuses the model.
        #expect(Automatic.choice(for: Models.withAnInfiniteBound()) == .branchAndBound)
        #expect(Automatic.choice(for: Models.withACoefficientOfSevenDecimals()) == .branchAndBound)
        #expect(Automatic.choice(for: InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3, integralData: false)) == .branchAndBound)
        // No integer column: the knapsack's relaxation, and the shapes of `AutomaticTests`.
        #expect(Automatic.choice(for: Models.oneRow(coefficients: Models.weights(10), integer: [])) == .dualSimplex)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 4_000, columns: 50)) == .dualSimplex)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 4_001, columns: 50)) == .interiorPoint)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 10_001, columns: 50, denseColumn: true)) == .sparseSimplex)
        #expect(Automatic.choice(for: AutomaticTests.shell(rows: 9_000, columns: 50, denseColumn: true)) == .interiorPoint)
    }
}
