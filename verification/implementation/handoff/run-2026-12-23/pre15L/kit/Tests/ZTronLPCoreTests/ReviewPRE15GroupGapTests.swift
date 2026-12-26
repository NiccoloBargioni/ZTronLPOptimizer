// Gap tests of the closing review of group PRE-15 (rule P8; Opus 5.5 at high effort,
// 2026-12-14). Each passes on the code as it stands and fails on the mutant of
// `PresolveRules+DuplicateColumns.swift` it names
// (`verification/implementation/handoff/review-pre15/group/mutants/`).

import Testing
@testable import ZTronLPCore

@Suite struct ReviewPRE15GroupGapTests {
    private static let onlyP8 = Presolve.Options(rules: [.duplicateColumns])
    /// Rule P8 alone under the reading that has the range test (the default until 2026-12-25,
    /// specification §13.17 item 106).
    private static let insideRange = Presolve.Options(rules: [.duplicateColumns], nearDuplicateColumns: .acceptedInsideRange)

    private static func run(_ lp: CompiledLP, options: Presolve.Options = onlyP8) -> (pre: Presolve, workspace: PresolveWorkspace)? {
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
        guard workspace.runPasses(stop: { false }) == nil else { return nil }
        return (workspace.assemble(), workspace)
    }

    private static func fixings(_ steps: [Presolve.Step]) -> [(column: Int, value: Double, atUpper: Bool)] {
        steps.compactMap { step -> (column: Int, value: Double, atUpper: Bool)? in
            if case .dominatedColumn(let column, let value, let atUpper) = step { return (column, value, atUpper) }
            return nil
        }
    }

    /// The `/|λ|` of the range test when the fixed column is j (mutant
    /// `01-no-division-by-ratio.diff`). Columns j = (1, 1) on [1, 11] and
    /// k = (1000, 1000·(1 + 9e-11)) on [0, ∞), costs (1, 999): k is the cheaper column
    /// (999 < 1000·1), λ = 1000, j is fixed at 1. The residual in row 1 is 9e-8; moving j
    /// over its range of 10 moves row 1 by 9e-8·10/1000 = 9e-10, within the row's removal
    /// tolerance of 1e-7: fixed. Without the division the test reads 9e-7 and leaves the
    /// pair. (The range test is the reading `.acceptedInsideRange`, which this test names
    /// since 2026-12-25; until then options that name no reading were that reading.)
    @Test func aNearMultipleWithAFixedKeptColumnIsJudgedPerUnitOfZ() throws {
        let lp = denseLP(
            rows: [[1, 1000], [1, 1000 * (1 + 9e-11)]], rl: [-50, -inf], ru: [inf, 1e6],
            c: [1, 999], xl: [1, 0], xu: [11, inf])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Self.insideRange)
        let test = try #require(workspace.dominationResiduals(kept: 0, removed: 1, ratio: 1000))
        #expect(!test.rounded && test.residuals.count == 1, "\(test)")
        #expect(workspace.removalTolerance(row: 1) == 1e-7)
        let result = try #require(Self.run(lp, options: Self.insideRange))
        let steps = Self.fixings(result.workspace.steps)
        #expect(steps.count == 1 && steps.first?.column == 0 && steps.first?.value == 1, "steps \(steps)")
    }

    /// The skip of a pair whose kept column an earlier pair of the same call fixed (mutant
    /// `02-no-skip-of-a-fixed-kept-column.diff`; on it the code stops on the precondition
    /// of `deactivate`, in this test and in the group's own). Columns j = (1, 3) on
    /// [1, 10], k1 = 2·j and k2 = 3·j on [0, ∞), costs (3, 5, 8): both copies are cheaper
    /// per unit of z than j. The first pair fixes j at 1; the second finds j gone and is
    /// left (the next pass then pairs k1 with k2 and fixes k2 at 0, which moves no row).
    /// Column j is fixed once, and the rows moved once: `x_j + … ≥ −51`, `3x_j + … ≤ 197`.
    @Test func aKeptColumnFixedByAnEarlierPairIsNotFixedAgain() throws {
        let lp = denseLP(
            rows: [[1, 2, 3], [3, 6, 9]], rl: [-50, -inf], ru: [inf, 200],
            c: [3, 5, 8], xl: [1, 0, 0], xu: [10, inf, inf])
        let result = try #require(Self.run(lp))
        let steps = Self.fixings(result.workspace.steps)
        #expect(steps.filter { $0.column == 0 }.count == 1 && steps.first?.column == 0 && steps.first?.value == 1, "steps \(steps)")
        #expect(result.pre.reduced.rl == [-51, -inf] && result.pre.reduced.ru == [inf, 197],
            "rows \(result.pre.reduced.rl) to \(result.pre.reduced.ru)")
        #expect(result.pre.reduced.c0 == 3, "c0 \(result.pre.reduced.c0)")
    }
}
