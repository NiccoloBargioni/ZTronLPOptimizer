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

    /// The cases on which the search without M1 does not answer optimal: it answers
    /// "infeasible" (the two with an entry of 1e6) or gives up (the entry of 1000 on the
    /// upper side). That is the older finding of the engines on a row against a bound
    /// (`RowAgainstABoundEngineFindingTests`), not M1's.
    ///
    /// Read again by the session on 2026-12-24 (the value before: `[1, 2, 3]`): since the kits
    /// of the night of 2026-12-23 the search without M1 answers optimal on case 2 (the entry
    /// of 1000 on the upper side) with both simplex methods, and its value is the default
    /// search's to 1e-6 (the comparison below passed in the same run), on a model that is
    /// feasible within the tolerance. The list was still right in the tree of 21:10 UTC; which
    /// of the kits since moved it (the fourth repair pass of the search, or the three merged
    /// beside it) was not found out.
    static let withoutM1NotOptimal: Set<Int> = [1, 3]

    /// Changed by the session on 2026-12-20, after the repair of the review's finding 1 (a
    /// crossing within the tolerance takes the row's value): as the reviewer wrote it, the
    /// test asked that the default search answer as the search without M1, and it passed
    /// because on three of the five cases both answered "infeasible" or gave up, the midpoint
    /// missing the row as the engines' own point does. Since the repair the default search
    /// answers optimal on all five, each a model that is feasible within the tolerance (the
    /// column's bound is missed by at most 5e-8), and agrees with the search without M1 where
    /// that one answers optimal. HiGHS 1.16.1 on the second case: infeasible with its
    /// presolve, optimal 2.50000005 without
    /// (`handoff/redgreen-pre21/repair-2026-12-20/highs-fixed-neighbour-1e6.txt`).
    @Test(arguments: cases.indices)
    func theDefaultSearchAnswersOptimal(_ index: Int) async throws {
        let item = Self.cases[index]
        let lp = FixedNeighbourModels.model(item.coefficient, rl: item.rl, ru: item.ru, xl: item.xl, xu: item.xu)
        for method in [Simplex.Method.primal, .dual] {
            let with = try await BranchAndBound(engine: Simplex(method)).solve(lp)
            let without = try await BranchAndBound(
                engine: Simplex(method), presolveRules: Rules.all.subtracting(.boundTightening)).solve(lp)
            #expect(with.status == .optimal, "\(item), \(method): with M1 \(with.status)")
            #expect(
                (without.status != .optimal) == Self.withoutM1NotOptimal.contains(index),
                "\(item), \(method): without M1 \(without.status)")
            if without.status == .optimal, let a = with.objectiveValue, let b = without.objectiveValue {
                #expect(abs(a - b) <= 1e-6, "\(item), \(method): \(a) against \(b)")
            }
            // The point of the default search meets the model within the tolerance.
            if let point = with.primal {
                let violation = lp.maxViolation(at: point)
                #expect(violation.rows <= 1.1e-7 && violation.bounds <= 1e-7, "\(item), \(method): rows \(violation.rows), bounds \(violation.bounds)")
            }
        }
    }
}
