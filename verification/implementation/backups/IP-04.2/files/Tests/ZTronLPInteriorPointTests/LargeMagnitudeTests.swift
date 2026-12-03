import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

// Feasible, bounded models whose solution, duals or bounds are of the order of 1e12 and more
// (finding B3-03). The starting point of the interior point already has that size and the
// iteration gives up before its first step, which says nothing about the model.
//
// Every model has the rows x + 2y and 2x + y. They add up to 3(x + y), so x + y is at most
// 2B/3 under "<= B" and at least 2/3 under ">= 1"; x = y = B/3, respectively 1/3, attains it.

private let inf = Double.infinity

private struct Example {
    let name: String
    let lp: CompiledLP
    let optimum: Double
    /// x = y at the optimum.
    let point: Double
}

/// `c` is the stored objective: the minimization form, as `CompiledLP` keeps it.
private func model(
    c: [Double], sense: ObjectiveSense = .minimize, lower: Double = 0, upper: Double = inf, rl: [Double], ru: [Double]
) -> CompiledLP {
    let entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 1), (0, 1, 2), (1, 0, 2), (1, 1, 1)]
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, entries), c: c, sense: sense, xl: [lower, lower],
        xu: [upper, upper], rl: rl, ru: ru)
}

private func large() -> [Example] {
    var list: [Example] = []
    for b in [1e13, 1e14] {
        // min −x − y, x + 2y <= B, 2x + y <= B, x, y >= 0: a solution of size B/3.
        let lp = model(c: [-1, -1], rl: [-inf, -inf], ru: [b, b])
        list.append(Example(name: "solution of \(b)/3", lp: lp, optimum: -2 * b / 3, point: b / 3))
    }
    // The same model written as max x + y: the engine sees the same numbers.
    let maximized = model(c: [-1, -1], sense: .maximize, rl: [-inf, -inf], ru: [1e13, 1e13])
    list.append(Example(name: "maximized", lp: maximized, optimum: 2e13 / 3, point: 1e13 / 3))
    for cost in [3e12, 1e13] {
        // min C·x + C·y, x + 2y >= 1, 2x + y >= 1, x, y >= 0: row duals of size C/3.
        let lp = model(c: [cost, cost], rl: [1, 1], ru: [inf, inf])
        list.append(Example(name: "duals of \(cost)/3", lp: lp, optimum: 2 * cost / 3, point: 1.0 / 3))
    }
    // min x + y over the same rows with −1e12 <= x, y <= 1e12: bounds that never bind.
    let boxed = model(c: [1, 1], lower: -1e12, upper: 1e12, rl: [1, 1], ru: [inf, inf])
    list.append(Example(name: "box of 1e12", lp: boxed, optimum: 2.0 / 3, point: 1.0 / 3))
    return list
}

@Suite struct LargeMagnitudeTests {
    /// With crossover the simplex decides, and reaches the optimum.
    @Test func theDefaultReachesTheOptimum() async throws {
        for example in large() {
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(presolve: presolve).solve(example.lp)
                let label = "\(example.name), presolve \(presolve)"
                #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
                guard let x = analysis.primal, let objective = analysis.objectiveValue else { continue }
                #expect(abs(objective - example.optimum) <= 1e-9 * abs(example.optimum), "\(label): \(objective)")
                for value in x {
                    #expect(abs(value - example.point) <= 1e-9 * max(1, example.point), "\(label): \(value)")
                }
            }
        }
    }

    /// Without crossover there is no engine to ask. The answer is then the optimum, if the
    /// iteration gets there, or a failure that says the run did not converge; never a claim
    /// that the model is infeasible or unbounded.
    @Test func withoutCrossoverTheRunIsNotBlamedOnTheModel() async throws {
        await withKnownIssue("B3-03: InteriorPoint(crossover: .none) answers .infeasibleOrUnbounded at iteration 0") {
            for example in large() {
                for presolve in [true, false] {
                    let analysis = try await InteriorPoint(crossover: .none, presolve: presolve).solve(example.lp)
                    let label = "\(example.name), presolve \(presolve)"
                    switch analysis.status {
                    case .numericalFailure(let message):
                        #expect(message.contains("did not converge"), "\(label): \(message)")
                        #expect(analysis.objectiveValue == nil && analysis.primal == nil, "\(label)")
                    case .optimal:
                        let objective = try #require(analysis.objectiveValue)
                        #expect(abs(objective - example.optimum) <= 1e-6 * abs(example.optimum), "\(label): \(objective)")
                    default:
                        Issue.record("\(label): \(analysis.status)")
                    }
                }
            }
        }
    }

    /// Controls: at 1e6 the iteration itself solves the models, with and without crossover.
    @Test func ordinaryMagnitudesAreUntouched() async throws {
        let solution = model(c: [-1, -1], rl: [-inf, -inf], ru: [1e6, 1e6])
        let costs = model(c: [1e6, 1e6], rl: [1, 1], ru: [inf, inf])
        for (lp, optimum) in [(solution, -2e6 / 3), (costs, 2e6 / 3)] {
            for strategy in [InteriorPoint(), InteriorPoint(crossover: .none)] {
                let analysis = try await strategy.solve(lp)
                #expect(analysis.status == .optimal, "\(strategy.engineName): \(analysis.status)")
                #expect(!analysis.warnings.contains { $0.contains("did not converge") }, "\(analysis.warnings)")
                let objective = try #require(analysis.objectiveValue)
                #expect(abs(objective - optimum) <= 1e-6 * abs(optimum), "\(strategy.engineName): \(objective)")
            }
        }
    }
}
