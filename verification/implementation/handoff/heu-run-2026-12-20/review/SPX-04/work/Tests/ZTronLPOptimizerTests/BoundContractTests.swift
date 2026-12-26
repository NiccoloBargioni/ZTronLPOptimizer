import Testing
import ZTronLPOptimizer

private let inf = Double.infinity

/// What the doc comment of `SolutionAnalysis.bound` promises, engine by engine: the bound is on
/// the side of the optimum that the sense of the model says, an optimal answer lies within the
/// gap of it, and the two are equal only when that gap is zero.
@Suite struct BoundContractTests {
    static let profit: [Double] = [10_000, 3.3, 2, 2]
    static let weight: [Double] = [0, 3, 2, 2]
    static let capacity = 4.0

    /// The knapsack `profit·x` over `weight·x ≤ capacity`, x binary, as a maximization, or the
    /// same model as the minimization of `−profit·x`.
    ///
    /// Its optimum is 10004 at (1, 0, 1, 1). The relaxation gives 10004.3, and rounding its
    /// solution down gives 10003.3 at (1, 1, 0, 0): one unit below the bound, which the default
    /// gap of 1e-4 relative (1.00033 here) accepts as optimal.
    static func knapsack(_ sense: ObjectiveSense) -> CompiledLP {
        let entries = weight.enumerated().filter { $0.element != 0 }.map { (row: 0, col: $0.offset, value: $0.element) }
        // `c` is stored for minimization: the negated profit either way.
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 4, entries), c: profit.map { -$0 }, sense: sense,
            xl: [0, 0, 0, 0], xu: [1, 1, 1, 1], rl: [-inf], ru: [capacity], integerColumns: [0, 1, 2, 3])
    }

    /// The best profit over the sixteen binary points, by enumeration.
    static var bestProfit: Double {
        var best = -inf
        for mask in 0..<16 {
            let x = (0..<4).map { Double((mask >> $0) & 1) }
            let load = zip(weight, x).map(*).reduce(0, +)
            if load <= capacity { best = max(best, zip(profit, x).map(*).reduce(0, +)) }
        }
        return best
    }

    /// The largest difference between incumbent and bound that `gap` calls optimal (README, risk 10).
    static func slack(_ gap: Gap, for objective: Double) -> Double {
        max(gap.absolute, gap.relative * max(1, abs(objective)))
    }

    static let searches: [(name: String, strategy: BranchAndBound<Simplex>)] = [
        ("default", BranchAndBound()), ("dual", BranchAndBound(engine: Simplex(.dual))),
        ("deterministic", BranchAndBound(deterministic: true)),
    ]

    @Test func aMaximizationOptimalWithinTheGapReportsAnUpperBoundAboveItsObjective() async throws {
        #expect(Self.bestProfit == 10_004)
        for (name, strategy) in Self.searches {
            let analysis = try await strategy.solve(Self.knapsack(.maximize))
            #expect(analysis.status == .optimal, "\(name): \(analysis.status)")
            let objective = try #require(analysis.objectiveValue)
            let bound = try #require(analysis.bound)
            // The bound is on the optimum's far side: objective ≤ optimum ≤ bound.
            #expect(objective <= Self.bestProfit + 1e-9 && Self.bestProfit <= bound + 1e-9, "\(name): \(objective), \(bound)")
            // Optimal means within the gap of the bound …
            #expect(bound - objective <= Self.slack(strategy.gap, for: objective) + 1e-9, "\(name): \(objective), \(bound)")
            // … not equal to it: this search stopped on the gap, a unit short of its bound.
            #expect(objective < bound, "\(name): \(objective), \(bound)")
            #expect(try #require(analysis.gap) > 0)
        }
    }

    @Test func aMinimizationOptimalWithinTheGapReportsALowerBoundBelowItsObjective() async throws {
        for (name, strategy) in Self.searches {
            let analysis = try await strategy.solve(Self.knapsack(.minimize))
            #expect(analysis.status == .optimal, "\(name): \(analysis.status)")
            let objective = try #require(analysis.objectiveValue)
            let bound = try #require(analysis.bound)
            #expect(bound <= -Self.bestProfit + 1e-9 && -Self.bestProfit <= objective + 1e-9, "\(name): \(objective), \(bound)")
            #expect(objective - bound <= Self.slack(strategy.gap, for: objective) + 1e-9, "\(name): \(objective), \(bound)")
            #expect(bound < objective, "\(name): \(objective), \(bound)")
        }
    }

    /// Control: with a gap of zero the search goes on to the optimum, and the bound equals it.
    @Test func withAZeroGapTheBoundEqualsTheObjective() async throws {
        for sense in [ObjectiveSense.maximize, .minimize] {
            let exact = try await BranchAndBound(gap: Gap(relative: 0, absolute: 0)).solve(Self.knapsack(sense))
            let optimum = sense == .maximize ? Self.bestProfit : -Self.bestProfit
            #expect(exact.status == .optimal)
            #expect(abs(try #require(exact.objectiveValue) - optimum) <= 1e-9)
            #expect(exact.bound == exact.objectiveValue, "\(String(describing: exact.bound)) vs \(String(describing: exact.objectiveValue))")
            #expect(exact.gap == 0)
        }
    }

    /// Control: an LP solve has no gap. The relaxation's optimum is 10004.3 with every engine,
    /// and the bound is that same number.
    @Test func anLPSolveReportsItsObjectiveAsItsBound() async throws {
        for sense in [ObjectiveSense.maximize, .minimize] {
            let lp = Self.knapsack(sense).relaxed()
            let optimum = sense == .maximize ? 10_004.3 : -10_004.3
            let simplex = [try await Simplex(.primal).solve(lp), try await Simplex(.dual).solve(lp)]
            for analysis in simplex {
                #expect(analysis.status == .optimal)
                #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-9)
                #expect(analysis.bound == analysis.objectiveValue)
            }
            let interior = try await InteriorPoint().solve(lp)
            #expect(interior.status == .optimal)
            #expect(abs(try #require(interior.objectiveValue) - optimum) <= 1e-6)
            #expect(interior.bound == interior.objectiveValue)
            let automatic = try await Automatic().solve(lp)
            #expect(automatic.status == .optimal && automatic.bound == automatic.objectiveValue)
        }
    }
}
