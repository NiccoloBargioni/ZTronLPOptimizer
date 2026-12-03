import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// Findings A2-01 and B1-03: a problem with a lower bound above its upper bound (xl > xu or
// rl > ru) has no feasible point. `CompiledLP` accepts such bounds, so every way of solving
// one must answer `.infeasible`, never a point outside the bounds with a success status.

/// Problems that hold a crossed bound, from the two findings' probes.
private func crossedProblems() -> [(String, CompiledLP)] {
    let sum = SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1.0), (0, 1, 1.0)])
    return [
        ("column 2 > 1, no rows", CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [1], xl: [2], xu: [1], rl: [], ru: [])),
        ("row 3 > 1", denseLP(c: [1, 1], rows: [[1, 1]], rl: [3], ru: [1], xu: [5, 5])),
        ("row 5 > 3, min x", CompiledLP(a: sum, c: [1, 0], xl: [0, 0], xu: [inf, inf], rl: [5], ru: [3])),
        ("row 5 > 3, max x + y", CompiledLP(a: sum, c: [-1, -1], sense: .maximize, xl: [0, 0], xu: [10, 10], rl: [5], ru: [3])),
        ("row 3.001 > 3", CompiledLP(a: sum, c: [1, 0], xl: [0, 0], xu: [10, 10], rl: [3.001], ru: [3])),
        ("column 5 > 3 under x + y ≥ 1", CompiledLP(a: sum, c: [1, 1], xl: [5, 0], xu: [3, 10], rl: [1], ru: [inf])),
        // No finite value is ≥ +∞: the same family, decided before the presolve sees it.
        ("column lower bound +∞", denseLP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xl: [inf, 0])),
    ]
}

/// min −x − y  s.t.  x + 2y ≤ 4,  0 ≤ x, y ≤ 3.  Optimum (3, 0.5), value −3.5.
private func boxed() -> CompiledLP {
    denseLP(c: [-1, -1], rows: [[1, 2]], rl: [-inf], ru: [4], xu: [3, 3])
}

@Suite struct SimplexCrossedBoundsTests {
    @Test(arguments: bothMethods)
    func aProblemWithCrossedBoundsIsInfeasible(_ method: Simplex.Method) async throws {
        var results: [(String, SimplexAnalysis)] = []
        for (label, lp) in crossedProblems() {
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                results.append(("\(label), presolve \(presolve)", analysis))
            }
        }
        do {
            for (label, analysis) in results {
                #expect(analysis.status == .infeasible, "\(label): \(analysis.status)")
                #expect(analysis.objectiveValue == nil && analysis.primal == nil, "\(label)")
                // No combination of rows proves a crossed bound: the warning names it instead.
                #expect(analysis.dualRay == nil && analysis.primalRay == nil, "\(label)")
                #expect(
                    analysis.warnings.contains(where: { $0.contains("above upper bound") }),
                    "\(label): \(analysis.warnings)")
            }
        }
    }

    @Test func aBoundChangeThatCrossesIsInfeasible() async throws {
        let base = boxed()
        let cold = try await Simplex(.dual).solve(base)
        #expect(cold.status == .optimal)
        let change = BoundChange(column: 0, lower: 2.5, upper: 1.5)
        var context = SolveContext()
        context.warmStart = .incremental(parent: cold.basis, changes: [change])
        let incremental = try await Simplex(.dual).solve(base, context: context)
        let derived = try await Simplex(.primal).solve(base.withColumnBounds(xl: [2.5, 0], xu: [1.5, 3]))
        let applied = try await Simplex(.dual, presolve: false).solve(base.applying([change]))
        do {
            #expect(incremental.status == .infeasible, "incremental: \(incremental.status)")
            #expect(derived.status == .infeasible, "withColumnBounds: \(derived.status)")
            #expect(applied.status == .infeasible, "applying: \(applied.status)")
        }
    }

    @Test func theEngineItselfReportsCrossedBounds() async throws {
        // What branch and bound does at a node: bound changes on a solved engine, then a warm run.
        let base = boxed()
        let strategy = Simplex(.dual)
        var engine = SimplexEngine(lp: base, strategy: strategy, factorization: strategy.makeFactorization(rows: base.m))
        var gate = WorkGate(deadline: .none)
        let first = try await engine.solve(method: .dual, warmStart: .none, gate: &gate)
        #expect(first.status == .optimal)
        engine.applyBoundChanges([BoundChange(column: 0, lower: 2.5, upper: 1.5)])
        let crossed = try await engine.solve(method: .dual, warmStart: .basis(engine.basis), gate: &gate)

        // A scaled engine judges the bounds of the problem as given: 5000 > 3000.
        let scaledRow = denseLP(c: [1, 0], rows: [[1000, 1000]], rl: [5000], ru: [3000], xu: [10, 10])
        var second = Simplex(.dual).makeEngine(for: scaledRow, context: SolveContext())
        let outcome = try await second.run(
            method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)

        withKnownIssue("A2-01: SimplexEngine runs to .optimal on crossed bounds") {
            #expect(crossed.status == .infeasible, "applyBoundChanges: \(crossed.status)")
            #expect(crossed.dualRay == nil)
            #expect(crossed.warnings.contains(where: { $0.contains("lower bound 2.5 above upper bound 1.5") }))
            #expect(outcome.publicStatus == .infeasible, "scaled: \(outcome.publicStatus)")
            #expect(outcome.dualRay == nil)
            #expect(
                outcome.warnings.contains(where: { $0.contains("lower bound 5000.0 above upper bound 3000.0") }),
                "\(outcome.warnings)")
        }

        // The engine stays usable: consistent bounds again (x fixed at 2), optimum (2, 1).
        engine.applyBoundChanges([BoundChange(column: 0, lower: 2, upper: 2)])
        let again = try await engine.solve(method: .dual, warmStart: .basis(engine.basis), gate: &gate)
        #expect(again.status == .optimal)
        let objective = try #require(again.objectiveValue)
        #expect(abs(objective + 3) < 1e-9)
    }

    @Test(arguments: bothMethods)
    func control_consistentBoundsAreUntouched(_ method: Simplex.Method) async throws {
        for presolve in [true, false] {
            let open = try await Simplex(method, presolve: presolve).solve(boxed())
            #expect(open.status == .optimal)
            let openObjective = try #require(open.objectiveValue)
            #expect(abs(openObjective + 3.5) < 1e-9)
            // lower == upper is a fixed column, not a crossed one: x = 2, y = 1.
            let fixed = try await Simplex(method, presolve: presolve).solve(
                boxed().withColumnBounds(xl: [2, 0], xu: [2, 3]))
            #expect(fixed.status == .optimal)
            let fixedObjective = try #require(fixed.objectiveValue)
            #expect(abs(fixedObjective + 3) < 1e-9)
        }
        // Bounds that cross by rounding noise (1e-9, under primalFeasibility · (1 + |lower|))
        // describe a fixed column: min x + y, x + y ≥ 3, x ∈ [1 + 1e-9, 1] has the value 3.
        let noise = denseLP(c: [1, 1], rows: [[1, 1]], rl: [3], ru: [inf], xl: [1 + 1e-9, 0], xu: [1, inf])
        let analysis = try await Simplex(method).solve(noise)
        #expect(analysis.status == .optimal)
        let objective = try #require(analysis.objectiveValue)
        #expect(abs(objective - 3) < 1e-8)
    }
}
