import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPSimplex

// B1-02: `.optimal` is a claim about the problem as given. The engine applies its tolerances
// to the scaled problem; when one row mixes coefficients many decades apart, a column's scale
// factor shrinks its cost below the dual tolerance, and the vertex the engine stops at is not
// optimal in the model's units.

/// min -x0 - c1*x1 subject to 10^(-k)*x0 + x1 <= 1, 0 <= x <= 10.
///
/// The optimum is x = (10, 1 - 10*10^(-k)): a unit of x0 gains 1 and uses row capacity worth
/// c1*10^(-k) < 1, so x0 sits at its upper bound and x1 takes what is left of the row.
func mixedRowLP(k: Int, c1: Double = 1) -> (lp: CompiledLP, optimum: Double) {
    let a = Double("1e-\(k)")!
    let lp = denseLP(c: [-1, -c1], rows: [[a, 1]], rl: [-.infinity], ru: [1], xu: [10, 10])
    return (lp, -10 - c1 * (1 - 10 * a))
}

@Suite struct ScalingOptimalityTests {
    @Test(arguments: [Simplex.Method.dual, .primal])
    func optimalHoldsOnTheProblemAsGiven(_ method: Simplex.Method) async throws {
        for k in [16, 20, 30, 60] {
            for c1 in [1.0, 3.0] {
                let (lp, optimum) = mixedRowLP(k: k, c1: c1)
                let analysis = try await Simplex(method).solve(lp)
                let label = "k = \(k), c1 = \(c1)"
                #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
                let objective = try #require(analysis.objectiveValue)
                #expect(abs(objective - optimum) <= 1e-9, "\(label): objective \(objective), optimum \(optimum)")
                let violation = lp.maxViolation(at: try #require(analysis.primal))
                #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "\(label): \(violation)")
                #expect(
                    analysis.warnings.contains(where: { $0.contains("without scaling") }),
                    "\(label): \(analysis.warnings)")
            }
        }
    }

    /// Controls: spreads the scaled tolerances still resolve, and a run without scaling. The
    /// answer was right before the fix and is still reached by one solve.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aRowTheScaledTolerancesResolveIsSolvedOnce(_ method: Simplex.Method) async throws {
        var runs: [(label: String, strategy: Simplex, k: Int, c1: Double)] = []
        for k in [4, 8, 12] {
            for c1 in [1.0, 3.0] { runs.append(("k = \(k), c1 = \(c1)", Simplex(method), k, c1)) }
        }
        runs.append(("k = 20, no scaling", Simplex(method, scaling: .none), 20, 1))
        for run in runs {
            let (lp, optimum) = mixedRowLP(k: run.k, c1: run.c1)
            let analysis = try await run.strategy.solve(lp)
            #expect(analysis.status == .optimal, "\(run.label): \(analysis.status)")
            let objective = try #require(analysis.objectiveValue)
            #expect(abs(objective - optimum) <= 1e-9, "\(run.label): objective \(objective), optimum \(optimum)")
            #expect(
                !analysis.warnings.contains(where: { $0.contains("without scaling") }),
                "\(run.label): \(analysis.warnings)")
        }
    }
}

@Suite struct UnscaledViolationTests {
    private func outcome(x: [Double], y: [Double], d: [Double], status: [BasisStatus]) -> SimplexOutcome {
        SimplexOutcome(
            status: .optimal, finalMethod: .dual, objective: 0, dualBound: nil, primalFeasible: true,
            dualFeasible: true, x: x, y: y, d: d, basis: Basis(status: status, basic: [2]), primalRay: nil,
            dualRay: nil, iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0, warnings: [])
    }

    private func measure(_ lp: CompiledLP, x: [Double], y: [Double] = [0], d: [Double], _ status: [BasisStatus])
        -> Simplex.UnscaledViolation?
    {
        Simplex.unscaledViolation(of: outcome(x: x, y: y, d: d, status: status), on: lp, tolerances: .default)
    }

    /// The row of the finding with room to spare: (10, 10) is optimal, both columns at their
    /// upper bounds with reduced cost -1, the row's logical basic.
    private let slack = denseLP(c: [-1, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [100], xu: [10, 10])

    @Test func theVertexOfTheFindingIsNotOptimalUnscaled() {
        // x1 at its lower bound with reduced cost -1: what the scaled run reports as optimal.
        let lp = mixedRowLP(k: 20).lp
        #expect(
            measure(lp, x: [10, 0], d: [-1, -1, 0], [.atUpper, .atLower, .basic])
                == Simplex.UnscaledViolation(primal: 0, dual: 1))
        // A row bound exceeded by 1: activity 2 against an upper bound of 1.
        #expect(
            measure(lp, x: [10, 2], d: [-1, 0, 0], [.atUpper, .basic, .atUpper])
                == Simplex.UnscaledViolation(primal: 1, dual: 0))
    }

    @Test func anOptimalAnswerHasNothingToReport() {
        #expect(measure(slack, x: [10, 10], d: [-1, -1, 0], [.atUpper, .atUpper, .basic]) == nil)
        // A fixed column has no sign to violate; a basic one neither.
        #expect(measure(slack, x: [10, 10], d: [-1, 1, 0], [.atUpper, .fixed, .basic]) == nil)
    }

    @Test func theSignRuleIsTheEngines() {
        #expect(measure(slack, x: [10, 10], d: [0.5, -1, 0], [.atUpper, .atUpper, .basic])?.dual == 0.5)
        #expect(measure(slack, x: [0, 10], d: [-0.25, -1, 0], [.atLower, .atUpper, .basic])?.dual == 0.25)
        #expect(measure(slack, x: [0, 10], d: [-0.25, -1, 0], [.free, .atUpper, .basic])?.dual == 0.25)
        #expect(measure(slack, x: [0, 10], d: [0.25, -1, 0], [.free, .atUpper, .basic])?.dual == 0.25)
    }

    @Test func theToleranceIsAbsoluteUpToOneAndRelativeBeyond() throws {
        // A bound of 10 exceeded by 5e-7 is inside 1e-7 * 10; by 1e-5 it is not.
        #expect(measure(slack, x: [10 + 5e-7, 10], d: [-1, -1, 0], [.atUpper, .atUpper, .basic]) == nil)
        let over = try #require(measure(slack, x: [10 + 1e-5, 10], d: [-1, -1, 0], [.atUpper, .atUpper, .basic]))
        #expect(over.primal > 9e-6 && over.primal < 1.1e-5 && over.dual == 0)
        // A reduced cost of the wrong sign next to a cost of 1e9: 50 is inside 1e-7 * 1e9, 500 is not.
        let heavy = denseLP(c: [-1e9, -1], rows: [[1e-20, 1]], rl: [-.infinity], ru: [100], xu: [10, 10])
        #expect(measure(heavy, x: [10, 10], d: [50, -1, 0], [.atUpper, .atUpper, .basic]) == nil)
        #expect(measure(heavy, x: [10, 10], d: [500, -1, 0], [.atUpper, .atUpper, .basic])?.dual == 500)
    }

    @Test func aValueThatIsNotFiniteViolatesEverything() {
        let all = Simplex.UnscaledViolation(primal: .infinity, dual: .infinity)
        #expect(measure(slack, x: [.nan, 10], d: [-1, -1, 0], [.atUpper, .atUpper, .basic]) == all)
        #expect(measure(slack, x: [10, 10], d: [-1, .infinity, 0], [.atUpper, .atUpper, .basic]) == all)
        // Arrays that do not fit the problem are not an answer to it: not measured.
        #expect(measure(slack, x: [10, 10], y: [], d: [-1, -1, 0], [.atUpper, .atUpper, .basic]) == nil)
    }
}
