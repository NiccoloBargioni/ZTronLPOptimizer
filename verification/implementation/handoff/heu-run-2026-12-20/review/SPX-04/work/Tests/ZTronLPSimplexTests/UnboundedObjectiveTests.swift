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
            #expect(analysis.objectiveValue == nil, "rows \(lp.m), presolve \(presolve)")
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
        #expect(analysis.objectiveValue == nil)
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

    // MARK: A dominated column that improves forever (PRE-09.5; rule P4, v0.2 §7.2)

    /// The default rules with P4, named: the presolve the engine runs once P4 is in `.all`.
    static let withDominatedColumns = Presolve.Options(rules: Presolve.Options.Rules.all.union(.dominatedColumns))

    /// min x − y  s.t.  x + y ≤ 10,  x ≤ 5 (no lower bound),  0 ≤ y ≤ 20.
    ///
    /// x costs 1, has no lower bound, and lowering it can violate nothing (its one row has
    /// a > 0 and no lower side): P4 records it and leaves it in the problem, in its row
    /// (the row is not redundant: x + y reaches 25). (0, 0) is feasible, so the model is
    /// unbounded along −x. `rows` appends rows over (x, y, z) with a third column z in
    /// [0, 10] at cost 0.
    static func improvesForever(extraRows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []) -> CompiledLP {
        denseLP(
            c: [1, -1, 0], rows: [[1, 1, 0]] + extraRows, rl: [-inf] + rl, ru: [10] + ru,
            xl: [-inf, 0, 0], xu: [5, 20, 10])
    }

    @Test(arguments: bothMethods)
    func aColumnThatImprovesForeverIsUnboundedWithAValidRay(_ method: Simplex.Method) async throws {
        let lp = Self.improvesForever()
        // The model is of P4's kind: the column is recorded and kept, with its row.
        let pre = Presolve.run(lp, options: Self.withDominatedColumns)
        #expect(pre.unboundedColumn == 0 && pre.unboundedDirection == -1)
        #expect(pre.outcome == .reduced && pre.columnOrigin.contains(0) && pre.rowOrigin == [0])
        // PRE-09.6: the engine's own presolve (the default rules) makes the same record.
        #expect(Presolve.run(lp).unboundedColumn == 0)
        // The column's own direction is a ray of the model as given (`improves_forever`).
        #expect(isImprovingRay(lp, [-1, 0, 0]))
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .unbounded, "presolve \(presolve)")
            #expect(analysis.objectiveValue == nil && analysis.bound == nil, "presolve \(presolve)")
            let ray = try #require(analysis.primalRay, "presolve \(presolve)")
            #expect(ray.count == lp.n && isImprovingRay(lp, ray), "presolve \(presolve): \(ray)")
        }
    }

    @Test(arguments: bothMethods)
    func aColumnThatImprovesForeverInAnInfeasibleModelIsInfeasible(_ method: Simplex.Method) async throws {
        // The same column, plus y + z ≥ 5 and y + z ≤ 4: no point at all. Without rule P7
        // neither row is one the presolve decides (y + z ranges over [0, 30]), so the reduced
        // problem still holds them, with the record of x beside it: the engine must answer
        // for the rows.
        let lp = Self.improvesForever(extraRows: [[0, 1, 1], [0, 1, 1]], rl: [5, -inf], ru: [inf, 4])
        let beforeDuplicateRows = Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows))
        let pre = Presolve.run(lp, options: beforeDuplicateRows)
        #expect(pre.unboundedColumn == 0 && pre.outcome == .reduced && pre.rowOrigin == [0, 1, 2])
        // Since PRE-14.6 the default rules hold rule P7, which decides the two rows itself:
        // they are multiples of one another and their ranges do not meet. With presolve the
        // engine's answer below is then the presolve's.
        var decidedByTheRule = false
        if case .infeasible(let reason) = Presolve.run(lp).outcome { decidedByTheRule = reason.contains("multiples of one another") }
        #expect(decidedByTheRule, "\(Presolve.run(lp).outcome)")
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .infeasible, "presolve \(presolve): \(analysis.status)")
            #expect(analysis.primalRay == nil && analysis.objectiveValue == nil, "presolve \(presolve)")
        }
    }
}
