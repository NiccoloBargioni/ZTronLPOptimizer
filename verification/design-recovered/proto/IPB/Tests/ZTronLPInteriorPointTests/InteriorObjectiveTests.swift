import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

// `InteriorPoint(crossover: .none)` and the objective it reports.
//
// Every model here has an optimum known by construction, so the expected value owes nothing to
// the engine. What the models share is a column with a finite bound of large magnitude B: the
// interior point shifts such a column to x' = x − l, the shifted problem has magnitudes of the
// order of B, and a duality gap measured relative to them says nothing about the objective of
// the problem as given.

/// Ten times `Tolerances.ipmResidual`, relative to 1 + |optimum|: what `.optimal` promises for
/// the objective (a duality gap of 1e-8 against duals that are feasible to 1e-7), with room.
private let objectiveTolerance = 1e-7

/// min x + y subject to x + 2y ≥ 1 and 2x + y ≥ 1, with the same bounds on both columns. The
/// optimum is 2/3 at (1/3, 1/3) whenever the bounds contain that point.
private func twoRows(lower: Double, upper: Double) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, 2), (1, 0, 2), (1, 1, 1)]), c: [1, 1],
        xl: [lower, lower], xu: [upper, upper], rl: [1, 1], ru: [.infinity, .infinity])
}

/// A planted optimum (15 % of the columns free), with every infinite column bound replaced by
/// ±`box`. The planted values lie between −5 and 12, so no such bound is active and the
/// optimum does not move.
private func planted(seed: UInt64, box: Double?) -> ConstructedInstance {
    var options = ConstructedOptions()
    options.freeColumns = true
    let instance = InstanceGenerator.constructedOptimum(rows: 20, columns: 30, seed: seed, options: options)
    guard let box else { return instance }
    let lp = instance.lp
    let boxed = lp.withColumnBounds(
        xl: lp.xl.map { $0 == -.infinity ? -box : $0 }, xu: lp.xu.map { $0 == .infinity ? box : $0 })
    return ConstructedInstance(
        lp: boxed, primal: instance.primal, dual: instance.dual, objective: instance.objective, seed: seed)
}

/// What one solve may answer on a model whose optimum is `optimum`: `.optimal` with that
/// objective, or a numerical failure. Anything else, and `.optimal` with another objective, is
/// recorded.
private func expectOptimumOrFailure(
    _ analysis: InteriorPointAnalysis, optimum: Double, mustSolve: Bool, _ label: String
) {
    switch analysis.status {
    case .optimal:
        let objective = analysis.objectiveValue ?? .nan
        #expect(
            abs(objective - optimum) <= objectiveTolerance * (1 + abs(optimum)),
            "\(label): .optimal with objective \(objective), the optimum is \(optimum)")
    case .numericalFailure(let message):
        #expect(!mustSolve, "\(label): \(message)")
    default:
        Issue.record("\(label): \(analysis.status)")
    }
}

@Suite struct InteriorObjectiveTests {
    /// The reproduction of B3-02 and its neighbours: the box from ±100 to ±1e11, and a lower
    /// bound alone, which shifts the column just the same.
    @Test func aLargeBoxDoesNotChangeTheReportedOptimum() async throws {
        var results: [(label: String, analysis: InteriorPointAnalysis, mustSolve: Bool)] = []
        for box in [1e2, 1e4, 1e6, 1e8, 1e9, 1e10, 1e11] {
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(crossover: .none, presolve: presolve).solve(twoRows(lower: -box, upper: box))
                results.append(("box ±\(box), presolve \(presolve)", analysis, box <= 1e6))
            }
        }
        for lower in [1e4, 1e8, 1e10] {
            let analysis = try await InteriorPoint(crossover: .none).solve(twoRows(lower: -lower, upper: .infinity))
            results.append(("lower bound −\(lower)", analysis, lower <= 1e6))
        }
        for result in results {
            expectOptimumOrFailure(result.analysis, optimum: 2.0 / 3, mustSolve: result.mustSolve, result.label)
        }
    }

    /// The second family of B3-02: planted optima of 20 × 30 models inside a box that never binds.
    @Test func aPlantedOptimumInsideALargeBoxIsNotMisreported() async throws {
        var results: [(label: String, analysis: InteriorPointAnalysis, optimum: Double)] = []
        for box in [1e9, 1e10, 1e11] {
            for seed in 100..<110 {
                let instance = planted(seed: UInt64(seed), box: box)
                let analysis = try await InteriorPoint(crossover: .none).solve(instance.lp)
                results.append(("seed \(seed), box ±\(box)", analysis, instance.objective))
            }
        }
        for result in results {
            expectOptimumOrFailure(result.analysis, optimum: result.optimum, mustSolve: false, result.label)
        }
    }

    /// Controls: the same models with bounds of ordinary size, and the default strategy on the
    /// largest box. Their answers must not change.
    @Test func ordinaryBoundsAndTheDefaultStrategyAreUnaffected() async throws {
        for (lower, upper) in [(0.0, Double.infinity), (-10.0, 10.0), (-1.0, 1.0)] {
            let analysis = try await InteriorPoint(crossover: .none).solve(twoRows(lower: lower, upper: upper))
            #expect(analysis.status == .optimal, "[\(lower), \(upper)]: \(analysis.status)")
            #expect(abs((analysis.objectiveValue ?? .nan) - 2.0 / 3) <= objectiveTolerance * (1 + 2.0 / 3))
        }
        for box in [1e6, 1e11] {
            let crossed = try await InteriorPoint().solve(twoRows(lower: -box, upper: box))
            #expect(crossed.status == .optimal, "box ±\(box): \(crossed.status)")
            #expect(abs((crossed.objectiveValue ?? .nan) - 2.0 / 3) <= 1e-12)
            #expect(crossed.iterations == 7 && crossed.crossover?.iterations == 0, "box ±\(box): \(crossed.iterations) iterations")
        }
    }
}
