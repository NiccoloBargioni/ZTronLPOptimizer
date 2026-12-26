// Closing review of group PRE-14 (2026-12-14): what was confirmed, kept as green tests.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE14GroupConfirmationTests {
    static let inf = Double.infinity

    struct Model: Sendable, CustomStringConvertible {
        var name: String
        var rows: [[Double]]
        var rl: [Double]
        var ru: [Double]
        var c: [Double]
        /// The magnitude of the dual the removed row (row 1) gets, and by how much the
        /// point may miss that row.
        var removedDual: Double
        var removedMiss: Double
        var description: String { name }
    }

    /// Row 1 is a multiple of row 0 and supplies the end the optimum leans on; row 2 keeps
    /// the columns apart. x, y in [0, 4].
    static let models = [
        Model(
            name: "an end moved onto the kept row's end", rows: [[1, 1], [2, 2], [1, -1]], rl: [-inf, 2 + 8e-8, -inf],
            ru: [1, inf, 0.5], c: [1, 2], removedDual: 0.75, removedMiss: 8.0000001e-8),
        Model(
            name: "the same from a negative multiple", rows: [[1, 1], [-2, -2], [1, -1]], rl: [-inf, -inf, -inf],
            ru: [1, -(2 + 8e-8), 0.5], c: [1, 2], removedDual: 0.75, removedMiss: 8.0000001e-8),
        Model(
            name: "an end moved out by the deviation of a near multiple", rows: [[1, 1], [2, 2 * (1 + 5e-11)], [1, -1]],
            rl: [0.2, 3, -inf], ru: [inf, inf, 1], c: [1, 1.5], removedDual: 0.625, removedMiss: 1e-9),
        Model(
            name: "the same from a negative multiple, near", rows: [[1, 1], [-2, -2 * (1 + 5e-11)], [1, -1]],
            rl: [0.2, -inf, -inf], ru: [inf, -3, 1], c: [1, 1.5], removedDual: 0.625, removedMiss: 1e-9),
    ]

    /// The dual of a removed row whose end was moved (onto the kept row's end, or out by its
    /// deviation), through the dual and the primal simplex with their default presolve: the
    /// rule fires once, the point is within the tolerance of the removed row, the removed row
    /// has the whole dual and the kept row 0, and the reduced costs of the two columns, which
    /// are strictly inside their bounds, are 0 to 1e-9 on the model as given.
    @Test(arguments: models)
    func theRemovedRowOfAMovedEndGetsTheDual(model: Model) async throws {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in model.rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 2, entries), c: model.c, xl: [0, 0], xu: [4, 4], rl: model.rl, ru: model.ru)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.duplicateRows) == 1 && pre.outcome == .reduced && pre.reduced.m == 2, "\(pre.outcome)")
        let reference = try await Simplex(.dual, presolve: false).solve(lp)
        for method in [Simplex.Method.dual, .primal] {
            let answer = try await Simplex(method).solve(lp)
            #expect("\(answer.status)" == "optimal", "\(method): \(answer.status)")
            let x = try #require(answer.primal)
            let y = try #require(answer.dual)
            let violation = lp.maxViolation(at: x)
            #expect(violation.bounds == 0 && violation.rows <= model.removedMiss, "\(method): \(violation)")
            #expect(x[0] > 0.5 && x[0] < 3.5 && x[1] > 0.1 && x[1] < 3.5, "\(method): \(x)")
            for j in 0..<2 {
                var reduced = model.c[j]
                for i in 0..<3 { reduced -= model.rows[i][j] * y[i] }
                #expect(abs(reduced) <= 1e-9, "\(method): column \(j) has the reduced cost \(reduced); y = \(y)")
            }
            #expect(y[0] == 0 && abs(abs(y[1]) - model.removedDual) <= 1e-9, "\(method): y = \(y)")
            let objective = try #require(answer.objectiveValue)
            #expect(abs(objective - (reference.objectiveValue ?? .nan)) <= 1e-6, "\(method): \(objective) against \(reference.objectiveValue as Any)")
        }
    }

    /// The netlib fixtures: degen2 is the only one of the thirteen with a pair of duplicate
    /// rows (one), the rule removes that row, and the answer is the pinned one.
    @Test func ofTheNetlibFixturesOnlyDegen2HasADuplicateRowAndItsAnswerIsThePinnedOne() async throws {
        for reference in ReferenceValues.netlib {
            let lp = try NetlibFixtures.load(reference.name)
            let pre = Presolve.run(lp)
            let without = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows)))
            let fired = pre.statistics.fired(.duplicateRows)
            #expect(fired == (reference.name == "degen2" ? 1 : 0), "\(reference.name): \(fired)")
            #expect(without.reduced.m - pre.reduced.m == fired, "\(reference.name)")
            guard fired > 0 else { continue }
            let answer = try await Simplex(.dual).solve(lp)
            #expect("\(answer.status)" == "optimal" && answer.warnings.isEmpty, "\(answer.status) \(answer.warnings)")
            let objective = try #require(answer.objectiveValue)
            #expect(abs(objective - reference.optimalObjective) <= 1e-9 * abs(reference.optimalObjective), "\(objective)")
            let violation = lp.maxViolation(at: try #require(answer.primal))
            #expect(violation.rows <= 1e-9 && violation.bounds <= 1e-9, "\(violation)")
        }
    }
}
