import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// A result whose status carries no solution (`status.hasSolution == false`) carries no
// objective value: `SolutionAnalysis.objectiveValue` is "nil without a primal solution".
// Finding A1-09: an unbounded simplex result reported the objective of its last vertex.

@Suite struct UnboundedObjectiveTests {
    /// min −x − y  s.t.  x − y ≤ 1,  −x + y ≤ 2,  x, y ≥ 0: unbounded along (1, 1).
    static func twoRows(upper: Double = inf) -> CompiledLP {
        denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1]], rl: [-inf, -inf], ru: [1, 2], xu: [upper, upper])
    }

    @Test(arguments: bothMethods)
    func unboundedResultHasNoObjective(_ method: Simplex.Method) async throws {
        var cases: [(CompiledLP, Bool)] = [(Self.twoRows(), true), (Self.twoRows(), false)]
        if method == .primal {
            // The finding's model: one row.
            let oneRow = denseLP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1])
            cases += [(oneRow, true), (oneRow, false)]
        }
        for (lp, presolve) in cases {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .unbounded)
            #expect(!analysis.status.hasSolution)
            #expect(analysis.bound == nil)
            withKnownIssue("A1-09: an unbounded result reports the objective of its last vertex") {
                #expect(analysis.objectiveValue == nil, "rows \(lp.m), presolve \(presolve)")
            }
        }
    }

    @Test func engineLevelAnalysisHasNoObjective() async throws {
        // The builder branch and bound uses for its root analysis.
        let lp = Self.twoRows()
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        let analysis = engine.analysis(from: outcome, seconds: 0)
        #expect(analysis.status == .unbounded)
        withKnownIssue("A1-09: the engine-level analysis of an unbounded run reports an objective") {
            #expect(analysis.objectiveValue == nil)
        }
    }

    @Test(arguments: bothMethods)
    func unboundedThroughAnEmptyColumnHasNoObjective(_ method: Simplex.Method) async throws {
        // z appears in no row and improves forever. With the row, presolve leaves a reduced
        // problem; without it, presolve solves the model outright. Both paths report nil.
        let withRow = denseLP(c: [1, 1, -1], rows: [[1, 1, 0]], rl: [2], ru: [inf])
        let alone = denseLP(c: [-1], rows: [], rl: [], ru: [])
        for lp in [withRow, alone] {
            let analysis = try await Simplex(method).solve(lp)
            #expect(analysis.status == .unbounded)
            #expect(analysis.objectiveValue == nil && analysis.bound == nil)
        }
    }

    @Test(arguments: bothMethods)
    func control_boundedVariantKeepsItsObjective(_ method: Simplex.Method) async throws {
        // The same rows with x, y ≤ 3: optimum (3, 3), value −6.
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(Self.twoRows(upper: 3))
            #expect(analysis.status == .optimal)
            let objective = try #require(analysis.objectiveValue)
            #expect(abs(objective + 6) < 1e-9)
            #expect(analysis.bound == analysis.objectiveValue)
        }
    }
}
