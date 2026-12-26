// Review of group PRE-21, a gap beside finding 1: the other models of
// `RowAgainstABoundEngineTests.within` with a fixed column f = 1 added to the row. M1 takes
// the row (two active columns) and the midpoint it leaves meets the row within what the
// search admits: the default search answers as the search without M1. No test held a row
// of several columns of which all but one are fixed.
// Target: ZTronLPBranchAndBoundTests (reads `FixedNeighbourModels` of
// `BoundTighteningFixedNeighbourFindingTests.swift`; copy both).

import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPSimplex

@Suite("PRE-21 review gap: rows with a fixed column whose crossing the midpoint survives")
struct BoundTighteningFixedNeighbourGapTests {
    typealias Rules = Presolve.Options.Rules

    static let cases: [FixedNeighbourModels.Case] = [
        .init(coefficient: 2, rl: 2.00000015, ru: .infinity, xl: 0, xu: 1),
        .init(coefficient: 1e6, rl: 1e6 + 0.05, ru: .infinity, xl: 0, xu: 1),
        .init(coefficient: 1000, rl: -.infinity, ru: 999.999999, xl: 1, xu: 2),
        .init(coefficient: 1e6, rl: -.infinity, ru: 1e6 - 0.05, xl: 1, xu: 2),
        .init(coefficient: 1, rl: 1 + 5e-8, ru: .infinity, xl: 0, xu: 1),
    ]

    @Test(arguments: cases)
    func theDefaultSearchAnswersAsWithoutM1(_ item: FixedNeighbourModels.Case) async throws {
        let lp = FixedNeighbourModels.model(item.coefficient, rl: item.rl, ru: item.ru, xl: item.xl, xu: item.xu)
        for method in [Simplex.Method.primal, .dual] {
            let with = try await BranchAndBound(engine: Simplex(method)).solve(lp)
            let without = try await BranchAndBound(
                engine: Simplex(method), presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            #expect(with.status == without.status, "\(method): with M1 \(with.status); without \(without.status)")
            if let a = with.objectiveValue, let b = without.objectiveValue {
                #expect(abs(a - b) <= 1e-6, "\(method): \(a) against \(b)")
            }
        }
    }
}
