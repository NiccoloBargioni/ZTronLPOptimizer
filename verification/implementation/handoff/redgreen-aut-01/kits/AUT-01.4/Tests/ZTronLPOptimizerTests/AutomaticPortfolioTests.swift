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

    /// `2x − 2y = 1` over two integers in 0...100,000, without an objective: an even number
    /// equal to an odd one, so no point. The relaxation has points (x − y = 0.5) at every
    /// depth of a tree; CP-SAT divides the row by 2, rounds both sides inward (x − y ≤ 0 and
    /// x − y ≥ 1) and its propagation empties the domains.
    ///
    /// The row AUT-01.3 names `2·Σ xᵢ = 41` over 40 binaries, which CP-SAT does not prove
    /// within 2 s (`AutomaticPortfolioFindingTests`); this is the same kind of model, one
    /// that CP-SAT does prove.
    static func anEvenDifferenceEqualToAnOddNumber() -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 2.0), (row: 0, col: 1, value: -2.0)]),
            c: [0, 0], xl: [0, 0], xu: [100_000, 100_000], rl: [1], ru: [1], integerColumns: [0, 1])
    }
}

/// The name of the portfolio `Automatic` runs on an integer model.
private let portfolioName = "Portfolio(BranchAndBound<Simplex(.primal)>, CPSAT)"

/// The warning of row AUT-01.4, to the letter.
private let oneThreadWarning = "one thread: the integer portfolio was not used"

/// The events of one `Automatic()` solve, and its analysis.
private func automaticWithEvents(
    _ model: CompiledLP, context: SolveContext
) async throws -> (analysis: AnySolutionAnalysis, events: [SolverEvent]) {
    var listening = context
    let stream = listening.makeEventStream()
    let analysis = try await Automatic().solve(model, context: listening)
    var events: [SolverEvent] = []
    for await event in stream { events.append(event) }
    return (analysis, events)
}

private func warningTexts(_ events: [SolverEvent]) -> [String] {
    events.compactMap { if case .warning(let text) = $0 { return text } else { return nil } }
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

    // MARK: AUT-01.3

    @Test func automaticProvesWhatCPSATProves() async throws {
        // Two threads are the fewest the portfolio runs with; eight is this run's other case.
        for threads in [2, 8] {
            var context = SolveContext()
            context.timeLimit = 2
            context.threads = threads
            let analysis = try await Automatic().solve(Models.anEvenDifferenceEqualToAnOddNumber(), context: context)
            #expect(analysis.status == .infeasible, "\(threads) threads: \(analysis.status)")
            #expect(analysis.engine == portfolioName, "\(threads) threads: \(analysis.engine)")
            // The erased analysis is the portfolio's, as the other cases erase their engine's.
            let portfolio = analysis.unwrap(as: PortfolioAnalysis.self)
            #expect(portfolio != nil, "\(threads) threads: the analysis is not a PortfolioAnalysis")
            if let portfolio {
                #expect(Set([portfolio.winner] + portfolio.others.map(\.strategy)) == ["BranchAndBound<Simplex(.primal)>", "CPSAT"])
            }
        }
    }

    /// The first member is the branch and bound the choice `.branchAndBound` runs, with the
    /// cuts the `Automatic` carries; the second is `CPSAT()`.
    @Test func thePortfolioHoldsTheBranchAndBoundOfTheOldChoiceAndCPSAT() {
        for cuts in [Cuts.none, Cuts.default] {
            let portfolio = Automatic(cuts: cuts).integerPortfolio
            #expect(portfolio.strategies.count == 2)
            #expect(portfolio.engineName == portfolioName)
            let expected = BranchAndBound(engine: Simplex(.primal), cuts: cuts)
            if let search = portfolio.strategies.first as? BranchAndBound<Simplex> {
                #expect(search.engine.method == .primal && search.engineName == expected.engineName)
                #expect(search.cuts == cuts)
                #expect(search.branching == expected.branching && search.nodeSelection == expected.nodeSelection)
                #expect(search.heuristics == expected.heuristics && search.presolve == expected.presolve)
                #expect(search.gap == expected.gap && search.nodeLimit == expected.nodeLimit)
                #expect(search.deterministic == expected.deterministic && search.seed == expected.seed)
                #expect(search.presolveRules == expected.presolveRules)
                #expect(search.boundTighteningTolerance == expected.boundTighteningTolerance)
            } else {
                Issue.record("the first member is not a BranchAndBound<Simplex>")
            }
            if let cpsat = portfolio.strategies.last as? CPSAT {
                let plain = CPSAT()
                #expect(cpsat.workers == plain.workers && cpsat.restarts == plain.restarts)
                #expect(cpsat.clauseSharing == plain.clauseSharing && cpsat.lpPropagator == plain.lpPropagator)
                #expect(cpsat.seed == plain.seed && cpsat.deterministic == plain.deterministic)
            } else {
                Issue.record("the second member is not a CPSAT")
            }
        }
    }

    /// With two threads the portfolio answers a small integer model as branch and bound alone
    /// does: the same status and the same objective.
    @Test func thePortfolioAnswersSmallModelsAsBranchAndBoundDoes() async throws {
        let models: [(String, CompiledLP)] = [
            ("knapsack", Models.knapsack()), ("empty domain", Models.withAnEmptyDomain()),
            ("random binary", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)),
            ("random integer", InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 12, upper: 7)),
        ]
        for (name, model) in models {
            var context = SolveContext()
            context.timeLimit = 20
            context.threads = 2
            let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context)
            let automatic = try await Automatic().solve(model, context: context)
            #expect(automatic.engine == portfolioName, "\(name): \(automatic.engine)")
            #expect(automatic.status == alone.status, "\(name): \(automatic.status), alone \(alone.status)")
            #expect(automatic.objectiveValue == alone.objectiveValue, "\(name): \(String(describing: automatic.objectiveValue)), alone \(String(describing: alone.objectiveValue))")
        }
    }

    // MARK: AUT-01.4

    @Test func oneThreadKeepsBranchAndBound() async throws {
        var context = SolveContext()
        context.threads = 1
        let analysis = try await Automatic().solve(Models.knapsack(columns: 10), context: context)
        #expect(analysis.status == .optimal)
        #expect(analysis.engine.hasPrefix("BranchAndBound"), "\(analysis.engine)")
        #expect(analysis.warnings.contains(oneThreadWarning), "\(analysis.warnings)")
    }

    /// With one thread the run is the one the choice `.branchAndBound` makes, and the warning
    /// is the only difference: the same status and objective as branch and bound alone, the
    /// search's own analysis, its warnings after the new one, and its events with the warning
    /// once, right after `.started`.
    @Test func oneThreadGivesTheAnswerOfBranchAndBoundAlone() async throws {
        let models: [(String, CompiledLP)] = [
            ("knapsack", Models.knapsack()), ("empty domain", Models.withAnEmptyDomain()),
            ("random binary", InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)),
            ("random integer", InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 12, upper: 7)),
        ]
        for (name, model) in models {
            var context = SolveContext()
            context.timeLimit = 20
            context.threads = 1
            let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context)
            let deterministic = try await BranchAndBound(engine: Simplex(.primal), deterministic: true).solve(model, context: context)
            let (automatic, events) = try await automaticWithEvents(model, context: context)
            #expect(automatic.engine == "BranchAndBound<Simplex(.primal)>", "\(name): \(automatic.engine)")
            #expect(automatic.status == alone.status, "\(name): \(automatic.status), alone \(alone.status)")
            #expect(automatic.objectiveValue == alone.objectiveValue, "\(name): \(String(describing: automatic.objectiveValue)), alone \(String(describing: alone.objectiveValue))")
            #expect(automatic.status == deterministic.status && automatic.objectiveValue == deterministic.objectiveValue, "\(name): against the deterministic search")
            #expect(automatic.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self) != nil, "\(name): the analysis is not the search's")
            #expect(automatic.warnings == [oneThreadWarning] + alone.warnings, "\(name): \(automatic.warnings)")
            // The events: the search's own start and finish, and the warning once, second.
            if case .started(let engine, _, _, _)? = events.first {
                #expect(engine == "BranchAndBound<Simplex(.primal)>", "\(name): started by \(engine)")
            } else {
                Issue.record("\(name): the first event is not .started")
            }
            #expect(events.filter(\.isFinished).count == 1 && events.last?.isFinished == true, "\(name): .finished")
            #expect(warningTexts(events).filter { $0 == oneThreadWarning }.count == 1, "\(name): \(warningTexts(events))")
            if events.count > 1, case .warning(let text) = events[1] {
                #expect(text == oneThreadWarning, "\(name): the second event warns \(text)")
            } else {
                Issue.record("\(name): the second event is not the warning")
            }
        }
    }

    /// The warning belongs to the choice `.integerPortfolio` on one thread and to nothing
    /// else: an LP, a model with a continuous column and an integer model CP-SAT refuses run
    /// as before at one thread and at two, and the portfolio on two threads does not warn.
    @Test func nothingElseWarnsOrChanges() async throws {
        let others: [(String, CompiledLP, String)] = [
            ("relaxation", Models.oneRow(coefficients: Models.weights(10), integer: []), "Simplex(.dual)"),
            ("continuous column", Models.withAContinuousColumn(), "BranchAndBound<Simplex(.primal)>"),
            ("infinite bound", Models.withAnInfiniteBound(), "BranchAndBound<Simplex(.primal)>"),
            ("seven decimals", Models.withACoefficientOfSevenDecimals(), "BranchAndBound<Simplex(.primal)>"),
        ]
        for threads in [1, 2] {
            var context = SolveContext()
            context.timeLimit = 20
            context.threads = threads
            for (name, model, engine) in others {
                let (automatic, events) = try await automaticWithEvents(model, context: context)
                #expect(automatic.engine == engine, "\(name), \(threads) threads: \(automatic.engine)")
                #expect(!automatic.warnings.contains(oneThreadWarning), "\(name), \(threads) threads: \(automatic.warnings)")
                #expect(!warningTexts(events).contains(oneThreadWarning), "\(name), \(threads) threads: the event")
                // The answer of the strategy the choice names, run directly.
                let direct: (status: SolveStatus, objective: Double?, warnings: [String])
                if engine == "Simplex(.dual)" {
                    let analysis = try await Simplex(.dual).solve(model, context: context)
                    direct = (analysis.status, analysis.objectiveValue, analysis.warnings)
                } else {
                    let analysis = try await BranchAndBound(engine: Simplex(.primal)).solve(model, context: context)
                    direct = (analysis.status, analysis.objectiveValue, analysis.warnings)
                }
                #expect(automatic.status == direct.status, "\(name), \(threads) threads: \(automatic.status), directly \(direct.status)")
                #expect(automatic.objectiveValue == direct.objective, "\(name), \(threads) threads: the objective")
                #expect(automatic.warnings == direct.warnings, "\(name), \(threads) threads: \(automatic.warnings)")
            }
        }
        var context = SolveContext()
        context.timeLimit = 20
        context.threads = 2
        let (portfolio, events) = try await automaticWithEvents(Models.knapsack(), context: context)
        #expect(portfolio.engine == portfolioName)
        #expect(!portfolio.warnings.contains(oneThreadWarning) && !warningTexts(events).contains(oneThreadWarning))
    }
}
