// Findings of the reviews of the presolve groups (PRE) that are not repaired: one test each,
// failing as the code stands, saying what should hold. The suite fails on purpose and is not
// part of the filter `PresolveTests`. A test leaves this file when its finding is repaired or
// decided. Reports: verification/implementation/handoff/review-pre*/report.md.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct PresolveReviewFindingTests {
    // MARK: The closing review of group PRE-08 (forcing rows)

    /// Closing review of PRE-08, finding 1 (high, on constructed data; the rule as §7.2
    /// designs it, in the default rules since PRE-08.6). ρ treats a slack below
    /// 1e-10·min|a_ij|·max(1, |b_j|) as rounding even where the data state it, and another
    /// row with a large coefficient multiplies what the column lost.
    /// `x + y ≤ 1000 + 9e-11` (x in [1000, 2000], y in [0, 1]) is within σ = 1e-9 and
    /// ρ = 1e-10: P3 fixes y at 0. (a) With `1e12·y − v ≥ 50`, v in [0, 100], the point
    /// (1000, 9.004e-11, 40) is feasible with no violation, and the presolve says
    /// infeasible. (b) With `min −v`, `v − 1e12·y ≤ 0`, the point (1000, 9.004e-11, 90) is
    /// feasible with the objective −90, and the presolve solves the problem whole with the
    /// objective 0. Whether this is a defect or the price §7.2 accepts for ρ is the owner's
    /// to decide.
    @Test func aSlackTheDataStateIsNotGivenUpWhereAnotherRowMultipliesIt() {
        let ru0 = 1000 + 9e-11
        let needs = denseLP(
            rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [ru0, inf], c: [0, 0, 1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(needs.maxViolation(at: [1000, ru0 - 1000, 40]) == (0, 0))
        #expect(Presolve.run(needs).outcome == .reduced)                       // today: .infeasible
        let lp = denseLP(
            rows: [[1, 1, 0], [0, -1e12, 1]], rl: [-inf, -inf], ru: [ru0, 0], c: [0, 0, -1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(lp.maxViolation(at: [1000, ru0 - 1000, 90]) == (0, 0))
        let pre = Presolve.run(lp)
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -90)   // today: solved, 0
    }

    /// The twin of the test above, with the outcome of (a) put right (the repair of finding 1,
    /// 2026-12-24). Once the row is left alone the presolve answers (a) by itself, as it did
    /// before with `.forcingRows` taken out of the rules: P4 fixes x at 1000 and v at 0, the two
    /// rows become 5e-11 ≤ y ≤ 9.004e-11, and y leaves as an empty column. The outcome is
    /// `.solved` and not `.reduced`, with the point HiGHS 1.16.1 finds without presolve:
    /// (1000, 5e-11, 0), objective 0.
    @Test func theModelsWhoseSlackAnotherRowMultipliesKeepTheirPoints() {
        let ru0 = 1000 + 9e-11
        let needs = denseLP(
            rows: [[1, 1, 0], [0, 1e12, -1]], rl: [-inf, 50], ru: [ru0, inf], c: [0, 0, 1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        let pre = Presolve.run(needs)
        #expect(pre.outcome == .solved)                                        // before: .infeasible
        if pre.outcome == .solved {
            let x = pre.expandPrimal([])
            #expect(x == [1000, 5e-11, 0] && needs.maxViolation(at: x) == (0, 0) && needs.internalObjective(at: x) == 0)
        }
        let without = Presolve.run(needs, options: .init(rules: Presolve.Options.Rules.all.subtracting(.forcingRows)))
        #expect(without.outcome == .solved && without.expandPrimal([]) == [1000, 5e-11, 0])
        let lp = denseLP(
            rows: [[1, 1, 0], [0, -1e12, 1]], rl: [-inf, -inf], ru: [ru0, 0], c: [0, 0, -1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        let best = Presolve.run(lp)
        #expect(best.outcome == .solved && lp.internalObjective(at: best.expandPrimal([])) <= -90)  // before: 0
    }

    /// Met while finding 1 was repaired (high: the default answers with 0 where −90 is right; older than
    /// the repair, and still so in its first form). A tolerance on what the fixing takes from the rows
    /// beside a forcing one does not hold behind them: `x + y ≤ 1000 + 9e-11` lets y up to 9.004e-11,
    /// `w ≤ 1000·y` lets w up to 9.004e-8, within the tolerance of that row, and `v ≤ 1e9·w` lets v up to 90.
    /// The optimum of `min −v` is −90.04 (HiGHS 1.16.1 with presolve; −100 without, by the tolerance
    /// of the second row). Repaired: a slack that the data state is given up only
    /// where no other row and not the cost loses anything (`ForcingRowSlackTests` has longer chains).
    @Test func aSlackIsNotGivenUpWhereAChainOfRowsMultipliesIt() {
        let ru0 = 1000 + 9e-11
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [0, 1000, -1, 0], [0, 0, 1e9, -1]], rl: [-inf, 0, 0], ru: [ru0, inf, inf],
            c: [0, 0, 0, -1], xl: [1000, 0, 0, 0], xu: [2000, 1, 1, 100])
        #expect(lp.maxViolation(at: [1000, ru0 - 1000, 1000 * (ru0 - 1000), 90]) == (0, 0))
        let pre = Presolve.run(lp)
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -90)   // before: solved, 0
    }

    /// Met while finding 2 was repaired (40 of the same 2,000 rows written as equations; older than the
    /// repair). The other side of the row was compared against the plain tolerance alone
    /// (`rl ≤ L_i + τ`), so an equation of large terms with slack at its upper side was refused for the
    /// rounding that σ and ρ let pass. `6.04e6·x + 99.6e6·y = 7890680000` with x ≥ 68 and y ≥ 75.1,
    /// forcing as written: 75.1 is not a double, L is 5.7e-7 below the bound (one unit in its last
    /// place, 9.5e-7, on the high part), σ = 7.9e-3 and ρ = 4.1e-2. Repaired: the other side may be missed
    /// by the rounding of the row's own numbers (`openDistance(row:atMinimum:)`).
    @Test func anEquationOfLargeTermsWithinBothMeasuresIsForcing() {
        let row: [Double] = [6_040_000, 99_600_000]
        let side = 7_890_680_000.0
        func workspace(_ rl: Double) -> PresolveWorkspace {
            PresolveWorkspace(
                denseLP(rows: [row], rl: [rl], ru: [side], c: [0, 0], xl: [68, 75.1], xu: [69, 82.1]),
                tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        }
        #expect(workspace(side).minActivity(row: 0) - side == -side.ulp)
        #expect(workspace(-inf).forcingSide(row: 0) == .upper)
        #expect(workspace(side).forcingSide(row: 0) == .upper)                 // before: nil
    }

    /// The limit of the repair of finding 1 (medium, on constructed data; older than the repair). A slack
    /// of the size of rounding beside numbers that are rounded is given up unasked, and another row can
    /// multiply it: `0.1·x + y ≤ 100.00000000000004` with x ≥ 1000 has a slack of 3.7e-14 in doubles, 2.6
    /// units in the last place of its terms, and `v ≤ 5e14·y` makes 18.54 of it, which is the optimum
    /// of `min −v` with these doubles. The presolve answers 0. (HiGHS 1.16.1 answers −21.3: it reads
    /// the slack as three such units.) The row does not say whether its slack is meant: written in
    /// decimals 0.1·1000 is 100, and rows that are forcing as written have as much. 403 of 4,333 such
    /// rows of the planted problems have a row beside them that makes more than its tolerance of it, and
    /// nine of those problems lose their optimum when the rows are left to the engine.
    @Test func aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt() {
        let lp = denseLP(
            rows: [[0.1, 1, 0], [0, 5e14, -1]], rl: [-inf, 0], ru: [100.00000000000004, inf], c: [0, 0, -1],
            xl: [1000, 0, 0], xu: [2000, 1, 100])
        #expect(lp.maxViolation(at: [1000, 3.7e-14, 18.5]) == (0, 0))
        let pre = Presolve.run(lp)
        #expect(pre.outcome != .solved || lp.internalObjective(at: pre.expandPrimal([])) <= -18.5)  // today: solved, 0
    }

    /// Closing review of PRE-08, finding 2 (high by the rule that a defense must not refuse
    /// a healthy case: 101 of 2,000 rows with coefficients of 1e3 to 1e6 that are forcing as
    /// written in decimals, all of them within σ and ρ on the true numbers). The first test
    /// of `forcingSide` compares the high part of the activity bound with the row bound
    /// against the plain feasibility tolerance; §7.2 words it as P1's τ, which grows with the
    /// row's magnitude. `87.3e6·x + 25.7e6·y ≥ 1071690000` with x ≤ 0 and y ≤ 41.7, written
    /// as `−87.3e6·x − 25.7e6·y ≤ −1071690000`: forcing as written (25.7e6 × 41.7 =
    /// 1071690000). In doubles the row has a slack of 7.3e-8 (41.7 is not a double), 6.8e-17
    /// of what it sums; σ = 1.07e-3 and ρ = 8.73e-3. The high part of L is one unit in the
    /// last place (1.19e-7) off the bound, and the row is refused.
    @Test func aRowOfLargeTermsWithinBothMeasuresIsForcing() {
        let lp = denseLP(
            rows: [[-87_300_000, -25_700_000]], rl: [-inf], ru: [-1_071_690_000], c: [0, 0],
            xl: [-2, 33.7], xu: [0, 41.7])
        let ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.forcingRows]))
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        let distance = (ws.minActivity(row: 0) - ws.ru[0]) + ws.activity.minFiniteLow[0]
        #expect(ws.minActivity(row: 0) - ws.ru[0] == -0x1p-23)                // one ulp: 1.19e-7
        #expect(abs(distance) < 1e-7 && abs(distance) <= allowed.rounding && abs(distance) <= allowed.range)
        #expect(ws.forcingBoundRounding(row: 0, atMinimum: true) == 0)
        #expect(ws.forcingSide(row: 0) == .upper)                              // today: nil
    }

    /// Closing review of PRE-08, finding 3 (medium; known in the notes, its share measured
    /// by the review: 10, 38, 104 and 2 of 2,000 rows in four families with one fixed
    /// column). σ is 1e-12 × the larger of the row bound and the contributions of what
    /// *remains*, so after an inexact substitution a rounding of 1e-16 of what the row
    /// summed fails it. `0.1·z + x + y ≤ 0.3` with z fixed at 3 and x, y in [0, 1]: forcing
    /// as written. The substitution leaves ru = 0.3 − fl(0.1·3) = −2⁻⁵⁴ and L = 0:
    /// d = 5.6e-17, which is 1.9e-16 of the 0.3 the row summed and far below ρ = 1e-10, but
    /// σ counts only what is left (1e-12·|ru| = 5.6e-29).
    @Test func aRowLeftByAnInexactSubstitutionIsForcing() {
        let lp = denseLP(rows: [[0.1, 1, 1]], rl: [-inf], ru: [0.3], c: [0, 1, 1], xl: [3, 0, 0], xu: [3, 1, 1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: .init(rules: Presolve.Options.Rules.v01.union(.forcingRows)))
        #expect(ws.fixedColumns() == nil && ws.ru == [-0x1p-54] && ws.minActivity(row: 0) == 0)
        let allowed = ws.forcingAllowances(row: 0, atMinimum: true)
        #expect(allowed.rounding == 1e-12 * 0x1p-54 && allowed.range == 1e-10)
        #expect(0x1p-54 + ws.forcingBoundRounding(row: 0, atMinimum: true) <= allowed.range)
        #expect(ws.rowShift[0] == 0.1 * 3 && 0x1p-54 <= 1e-12 * ws.rowShift[0])
        #expect(ws.forcingSide(row: 0) == .upper)                              // today: nil
    }

    // MARK: Found while group PRE-09 was built (dominated columns)

    /// The rules of the default presolve with P4, named so that the tests below read the
    /// same before and after PRE-09.6 puts the rule among the defaults.
    private static let withP4 = Presolve.Options(rules: Presolve.Options.Rules.all.union(.dominatedColumns))

    /// Author of PRE-09, finding 1. `1e12·x − 1e12·y ≥ 1e-3` with x in [0, 1], y in [1, 2]
    /// and costs (1, 1) has no feasible point (it asks x − y ≥ 1e-15 where x ≤ 1 ≤ y). P4
    /// fixes y at 1, rightly; the row is then a singleton row that gives x ≥ 1 + 4.4e-16
    /// against x ≤ 1, the noise collapse of v0.1 (`normalizeBounds`) makes one value of the
    /// two bounds, and the presolve answers the model alone: solved, with the row at
    /// 4.8828125e-4 where it asks 1e-3, missed by 5.1e-4. Without P4 the model reaches the
    /// engine, whose pass returns the row met to 1e-6 (`aLargeTermRowIsMetAfterThePass`,
    /// `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound`: both red once P4 is among
    /// the default rules). The collapse is v0.1's and P4 only supplies the fixed column: the
    /// second model is the singleton row alone under the rules of v0.1.
    @Test func anAnswerOfThePresolveAloneDoesNotMissARowOfLargeTerms() {
        let lp = denseLP(rows: [[1e12, -1e12]], rl: [1e-3], ru: [inf], c: [1, 1], xl: [0, 1], xu: [1, 2])
        let pre = Presolve.run(lp, options: Self.withP4)
        #expect(pre.outcome != .solved || lp.maxViolation(at: pre.expandPrimal([])).rows <= 1e-6)   // today: solved, 5.1e-4
        let alone = denseLP(rows: [[1e12]], rl: [1e12 + 1e-3], ru: [inf], c: [1], xl: [0], xu: [1])
        let v01 = Presolve.run(alone, options: .init(rules: .v01))
        #expect(v01.outcome != .solved || alone.maxViolation(at: v01.expandPrimal([])).rows <= 1e-6)
    }

    // MARK: The review of group PRE-09 (dominated columns): wording, all low

    /// A source file of the package, found from this file's own path.
    private static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The lines of the doc comment just above the first line that contains `declaration`.
    private static func docComment(above declaration: String, in source: String) -> String {
        let lines = source.components(separatedBy: "\n")
        guard let k = lines.firstIndex(where: { $0.contains(declaration) }) else { return "" }
        var doc: [String] = []
        var i = k - 1
        while i >= 0, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("///") {
            doc.insert(lines[i], at: 0)
            i -= 1
        }
        return doc.joined(separator: "\n")
    }

    /// Review of PRE-09, finding W1 (low). `PresolveWorkspace.unboundedColumn` is documented
    /// as "The first empty column whose cost improves forever". Since PRE-09.3 P4 records a
    /// column that is in rows and stays in them: `min x − y`, `x + y ≤ 10`, x ≤ 5 without a
    /// lower bound, y in [0, 20] records column 0, which keeps its row.
    @Test func theRecordOfAnImprovingColumnIsNotDocumentedAsAnEmptyColumn() throws {
        let lp = denseLP(rows: [[1, 1]], rl: [-inf], ru: [10], c: [1, -1], xl: [-inf, 0], xu: [5, 20])
        let pre = Presolve.run(lp)
        #expect(pre.unboundedColumn == 0 && pre.columnOrigin.contains(0) && pre.reduced.m == 1)
        let doc = Self.docComment(
            above: "var unboundedColumn: Int?", in: try Self.source("Sources/ZTronLPCore/Model/PresolveWorkspace.swift"))
        #expect(!doc.contains("first empty column"), "the doc comment reads: \(doc)")             // today: it does
    }

    /// Review of PRE-09, finding W3 (low). The doc comment of `record(_:rule:boundsTightened:)`
    /// says what one firing is for every rule up to `.forcingRows`; `.dominatedColumns` (one
    /// column removed; the record of an improving column is none) is not among them.
    @Test func theDocOfRecordSaysWhatAFiringOfP4Is() throws {
        let doc = Self.docComment(
            above: "mutating func record(", in: try Self.source("Sources/ZTronLPCore/Model/PresolveWorkspace.swift"))
        #expect(doc.contains("`.forcingRows`, one row removed"))
        #expect(doc.contains("`.dominatedColumns`"), "the doc comment reads: \(doc)")             // today: not there
    }

    /// Review of PRE-09, the reviewer's possible fifth (low), taken up by the session. The
    /// doc comment of `Options.Rules.dominatedColumns` says the column is one "that no row
    /// keeps there", at the bound: the rule asks the opposite, that no row keeps the column
    /// *from* that bound (no lock on the way to it).
    @Test func theDocOfTheRuleSaysWhatTheRowsMustNotDo() throws {
        let doc = Self.docComment(
            above: "public static let dominatedColumns", in: try Self.source("Sources/ZTronLPCore/Model/Presolve.swift"))
        #expect(doc.contains("Rule P4"))
        #expect(!doc.contains("that no row keeps there"), "the doc comment reads: \(doc)")        // today: it does
    }

    // MARK: The step review of PRE-10.1 (what a slack is)

    /// Step review of PRE-10.1, finding F1 (low, wording) and one of its two minor wording
    /// points. The header of `PresolveRules+SlackColumns.swift` says of a column whose only
    /// entries in active rows are stored zeros that "it is rule 4's, or P4's". Rule 4 takes
    /// a column with `columnCount == 0`, and a stored zero is counted there; P4 takes a
    /// column without a cost only at a finite bound. A free column without a cost whose one
    /// entry is a stored zero is taken by neither: it stays (harmless; the sentence is
    /// wrong). And "such a column is not a slack, wherever the entry is" is said of an entry
    /// that is not finite: one in a row that was removed is no entry, and the column is a
    /// slack.
    @Test func theHeaderOfTheSlackRuleSaysWhatHoldsOfAStoredZeroAndOfARemovedRow() throws {
        let zero = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [0, 1])
        let lp = CompiledLP(a: zero, c: [0, 1], xl: [-inf, 0], xu: [inf, 1], rl: [-1], ru: [1])
        var ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.emptyColumns, .dominatedColumns]))
        #expect(!ws.isSlackSingleton(column: 0))
        #expect(ws.runPasses(stop: { false }) == nil)
        #expect(ws.columnActive[0])                                            // neither rule takes it
        let removed = SparseCSC(rows: 2, cols: 1, colStart: [0, 2], rowIndex: [0, 1], values: [1, .nan])
        var other = PresolveWorkspace(
            CompiledLP(a: removed, c: [0], xl: [0], xu: [1], rl: [0, -inf], ru: [5, inf]), tolerances: .default,
            mode: .full, options: Presolve.Options(rules: [.slackColumns]))
        other.rowActive[1] = false
        #expect(other.isSlackSingleton(column: 0))                             // the NaN is in a removed row
        let header = try Self.source("Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift")
        #expect(!header.contains("it is rule 4's, or P4's"))                   // today: it says so
        #expect(!header.contains("wherever the entry is"))                     // today: it says so
    }

    /// Step review of PRE-10.1, finding F2 (low; a healthy case refused, on constructed
    /// data). A column whose two stored entries lie in the same row is in one row, with the
    /// coefficient 1 + 2 = 3 (the product `a·x` sums them), and is refused as "two entries".
    /// Only the memberwise `SparseCSC` initializer builds such a matrix (`fromTriplets`
    /// merges duplicates), and the count of a singleton row treats duplicates the same way.
    @Test func twoStoredEntriesInOneRowAreOneEntry() {
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 2])
        let lp = CompiledLP(a: a, c: [0], xl: [0], xu: [1], rl: [0], ru: [5])
        let ws = PresolveWorkspace(
            lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.slackColumns]))
        #expect(lp.a.multiply([1]) == [3])
        #expect(ws.slackEntry(column: 0).map { [Double($0.row), $0.coefficient] } == [0, 3])   // today: nil
    }

    // MARK: The step review of PRE-10.2 (the reduction: a slack removed, its row widened)

    /// Step review of PRE-10.2, finding F2 (low, wording). The header of
    /// `PresolveRules+SlackColumns.swift` says of a row whose bounds cross by less than the
    /// engines call crossed that it can only be in the model as given, because `substitute`
    /// and the widening "are monotone" and never make a row cross. A product that overflows
    /// does: `3 ≤ x + y + 1e10·s ≤ 8` with s in [−2e300, −1e300] is not crossed, and the
    /// widening leaves it [+∞, +∞], which `CompiledLP.boundsCross` calls crossed. The verdict
    /// "infeasible" that follows is right for doubles; the sentence is what is false.
    @Test func theHeaderOfTheSlackRuleDoesNotSayAWideningNeverMakesARowCross() throws {
        let lp = denseLP(rows: [[1, 1, 1e10]], rl: [3], ru: [8], c: [1, 1, 0], xl: [0, 0, -2e300], xu: [10, 10, -1e300])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns]))
        #expect(workspace.slackColumns() == nil)
        #expect(workspace.rl == [inf] && workspace.ru == [inf])
        #expect(CompiledLP.boundsCross(lower: workspace.rl[0], upper: workspace.ru[0], tolerance: 1e-7))
        let header = try Self.source("Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift")
        #expect(!header.contains("never make a row cross"))                    // today: it says so
    }

    // MARK: The step review of PRE-10.3 (the value a removed slack gets back)

    /// Step review of PRE-10.3, finding (low, wording). The doc comment of
    /// `Presolve.expandPrimal` says the value of a slack "is always inside the column's
    /// working bounds". With a NaN in the reduced point it is not: the value is NaN, as the
    /// doc of `slackValue` itself says ("a NaN apart"). Row `3 ≤ x + y + 2s ≤ 8`, s in [1, 4].
    /// Either repair passes: the sentence names the exception, or the value is in the bounds.
    @Test func theDocOfExpandPrimalNamesThePointWhoseSlackIsNotInsideItsBounds() throws {
        let lp = denseLP(rows: [[1, 1, 2]], rl: [3], ru: [8], c: [1, 1, 0], xl: [-10, -10, 1], xu: [10, 10, 4])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let x = pre.expandPrimal([.nan, 0])
        let inside = 1 <= x[2] && x[2] <= 4
        let doc = Self.docComment(
            above: "public func expandPrimal(", in: try Self.source("Sources/ZTronLPCore/Model/Presolve.swift"))
        #expect(doc.contains("always inside the column's"))
        #expect(inside || doc.contains("NaN"), "the slack comes back as \(x[2])")   // today: NaN, and no word of it
    }

    // MARK: The step review of PRE-10.5 (the basis of a removed slack)

    /// Step review of PRE-10.5, finding F1 (high when it was found: these were the forms
    /// the simplex called). Repaired at the callers in the fix cycle of 2026-12-12, on the
    /// owner's word: the simplex now passes its point, `expandBasis(_:primal:)` and
    /// `expandBasis(_:duals:primal:)` (`SlackColumnsBasisEngineTests` holds that through the
    /// engine). The two forms without the point are as they were, and what becomes of them
    /// is the owner's to decide: this test and the next stay red for them. `expandBasis(_:)`
    /// and `expandBasis(_:duals:)` are given no point, and for a slack in a row that is not
    /// an equation they name a bound by the bounds alone (their doc comments now call that a
    /// hint and send an engine to the forms with the point). On the
    /// reviewer's generated family (seeds 0 to 399, P5 alone, 393 instances, 1,142 slack
    /// statuses per form, 886 of them in rows that are not equations) 105 statuses per form
    /// name a bound the value `expandPrimal` gives is not on, and every one of the 210
    /// describes a vertex that breaks its row. First: seed 14, column 2, `.atUpper` (bound 2),
    /// value −1.86, row ≥ 0, activity with the named bound −7.72. The reduced costs stay
    /// consistent (the logical is basic, so y = 0 and d_s = 0): the basis is dual feasible,
    /// primal infeasible, and is returned beside a point it does not describe. The author's
    /// `aSlackComesBackByTheThreeCases` pins the hint (its lines without the point).
    @Test func theBasisFormsWithoutThePointNameTheValuesOfTheSlacks() {
        var instances = 0, slacks = 0, disagree = 0, infeasibleVertex = 0, rangeSlacks = 0
        var example = ""
        for seed in UInt64(0)..<400 {
            guard let f = SlackBasisFamily.make(seed) else { continue }
            instances += 1
            let full = f.pre.expandPrimal(f.x)
            for basis in [f.pre.expandBasis(f.basis), f.pre.expandBasis(f.basis, duals: f.y)] {
                for j in f.lp.m..<f.lp.n {
                    slacks += 1
                    let i = (0..<f.lp.m).first { f.lp.a.range(ofColumn: j).map { Int(f.lp.a.rowIndex[$0]) }.contains($0) }!
                    if f.lp.rl[i] != f.lp.ru[i] { rangeSlacks += 1 }
                    if !SlackBasisFamily.statusNamesValue(basis.status[j], full[j], f.lp.xl[j], f.lp.xu[j]) {
                        disagree += 1
                        // The vertex the statuses describe: the slack at the named bound, the rest of
                        // the row at the point. Is the row then inside its bounds?
                        let named = basis.status[j] == .atLower ? f.lp.xl[j] : f.lp.xu[j]
                        var act = 0.0
                        for p in f.lp.aT.colStart[i]..<f.lp.aT.colStart[i + 1] {
                            let k = Int(f.lp.aT.rowIndex[p])
                            act += f.lp.aT.values[p] * (k == j ? named : full[k])
                        }
                        if act < f.lp.rl[i] - 1e-9 || act > f.lp.ru[i] + 1e-9 { infeasibleVertex += 1 }
                        if example.isEmpty {
                            example = "seed \(seed) col \(j): status \(basis.status[j]) value \(full[j]) bounds [\(f.lp.xl[j]), \(f.lp.xu[j])], row \(i) [\(f.lp.rl[i]), \(f.lp.ru[i])] activity with the named bound \(act)"
                        }
                    }
                }
            }
        }
        #expect(disagree == 0, "instances \(instances), slack statuses \(slacks) (in non-equation rows \(rangeSlacks)), disagree \(disagree), vertex infeasible \(infeasibleVertex); first: \(example)")
    }

    /// Step review of PRE-10.5, finding F1 by hand, the author's own example of the second
    /// case: `3 ≤ x + s ≤ 8`, s in [1, 4], x = 0 at its lower bound, the reduced logical
    /// basic. `expandPrimal` gives s = 4; the forms without the point say `.atLower` (s = 1),
    /// which puts the row at 1 < 3.
    @Test func aSlackWhoseRowIsARangeIsNamedAtTheBoundItsValueIsOn() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [8], c: [1, 0], xl: [0, 1], xu: [20, 4])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let reduced = Basis(status: [.atLower, .basic], basic: [1])
        #expect(pre.expandPrimal([0]) == [0, 4])
        #expect(pre.expandBasis(reduced, duals: [0]).status == [.atLower, .atUpper, .basic])
        #expect(pre.expandBasis(reduced).status == [.atLower, .atUpper, .basic])
    }

    /// Step review of PRE-10.5, finding F2 (medium; not in the fix cycle of 2026-12-12, and
    /// since that cycle on the simplex's own path, which now calls the forms with the
    /// point). With the point, the first case never reads the value. `x + 1e-6·s = 5`, s in [0, 1]: widened `5 − 1e-6 ≤ x ≤ 5`; an engine
    /// point 1e-9 inside the widened bound with the logical `.atLower`. The slack is called
    /// `.atUpper` while `expandPrimal` gives 0.999000000057: off by the tolerance over |a|,
    /// 1e-3. With |a| = 1 the gap stays within 1e-9. The doc comment's "so that statuses and
    /// values agree" is false of this case.
    @Test func withThePointASlackOfASmallEntryIsNamedByItsValue() {
        let lp = denseLP(rows: [[1, 1e-6]], rl: [5], ru: [5], c: [1, 0], xl: [-20, 0], xu: [20, 1])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let wl = pre.reduced.rl[0]
        let x = wl + 1e-9
        let reduced = Basis(status: [.basic, .atLower], basic: [0])
        let value = pre.expandPrimal([x])[1]
        for basis in [pre.expandBasis(reduced, primal: [x]), pre.expandBasis(reduced, duals: [1], primal: [x])] {
            #expect(SlackBasisFamily.statusNamesValue(basis.status[1], value, 0, 1), "status \(basis.status[1]), value \(value), off by \(1 - value)")
        }
    }

    /// Step review of PRE-10.5, finding F3 (low). With the point, a reduced logical that is
    /// nonbasic and `.free` (a widened row left free) is handed through and the slack is
    /// called `.free`, which says it is at 0, while `expandPrimal` gives it 3: `x + s ≥ 3`,
    /// s free, x = 0.
    @Test func withThePointAFreeSlackOfAFreeRowIsNamedByItsValue() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [.infinity], c: [1, 0], xl: [0, -.infinity], xu: [20, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        let reduced = Basis(status: [.basic, .free], basic: [0])
        let value = pre.expandPrimal([0])[1]
        let basis = pre.expandBasis(reduced, primal: [0])
        #expect(SlackBasisFamily.statusNamesValue(basis.status[1], value, -.infinity, .infinity), "status \(basis.status), value \(value)")
    }

    /// Step review of PRE-10.5, finding F4 (low). `reduceBasis` of a factorable basis of the
    /// problem as given with a free slack nonbasic (`.free`, at 0) and its row's logical
    /// `.atLower`: `x + s ≥ 3`, s free, x basic at 3. The widened row is free, and the reduced
    /// logical keeps `.atLower`: a bound the row does not have.
    @Test func reducingABasisNamesNoBoundAFreeRowDoesNotHave() {
        let lp = denseLP(rows: [[1, 1]], rl: [3], ru: [.infinity], c: [1, 0], xl: [0, -.infinity], xu: [20, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
        #expect(pre.reduced.rl == [-.infinity] && pre.reduced.ru == [.infinity])
        let original = Basis(status: [.basic, .free, .atLower], basic: [0])
        #expect(SlackBasisFamily.isFactorable(original, of: lp))
        let reduced = pre.reduceBasis(original)
        #expect(reduced.status[1] == .basic || reduced.status[1] == .free, "\(reduced.status)")
    }

    // MARK: The closing review of group PRE-10 (the whole group and its fix cycle)

    /// Closing review of group PRE-10, finding G6 (medium; through the simplex it is
    /// `aRoundingOfTheRowsDirectionDoesNotMoveASlackAgainstItsBound` in
    /// `SlackColumnsReviewFindingTests`). `slackRay` compares the row's direction with 0 exactly, and the
    /// direction is a sum in doubles. `0.1·x + 0.2·y − 0.3·z + a·s = 0` with s in [0, 1] and
    /// the direction (1, 1, 1) of the three other columns: the row's direction is
    /// fl(fl(0.1 + 0.2) − 0.3) = 5.6e-17, a rounding, where three coefficients that sum to 0
    /// were meant. The direction passes `rayCheck` on the reduced problem (the row moves by
    /// 5.6e-17). Expanded, the slack is given −5.6e-17 / a, against its lower bound 0: for
    /// a = 1e-10 that is −5.6e-7 and `rayCheck` refuses the ray on the problem as given. With
    /// the slack left at 0 the same ray passes there, as it passed on the reduced problem.
    @Test func aRoundingOfTheRowsDirectionIsNotMultipliedIntoASlackThatHasABoundThere() {
        let inf = Double.infinity
        for a in [1e-10, -1e-10, 1e-12] {
            let lp = denseLP(
                rows: [[0.1, 0.2, -0.3, a]], rl: [0], ru: [0], c: [-1, -1, -1, 0], xl: [0, 0, 0, a > 0 ? 0 : -1],
                xu: [inf, inf, inf, a > 0 ? 1 : 0])
            let pre = Presolve.run(lp, options: .init(rules: [.slackColumns]))
            #expect(pre.statistics.fired(.slackColumns) == 1 && pre.reduced.n == 3 && pre.reduced.m == 1)
            let direction: [Double] = [1, 1, 1]
            #expect(pre.reduced.rayCheck(direction) == nil, "the direction is a ray of the reduced problem")
            #expect(lp.rayCheck([1, 1, 1, 0]) == nil, "with the slack at rest the ray passes on the problem as given")
            let ray = pre.expandPrimalRay(direction)
            #expect(
                lp.rayCheck(ray) == nil,
                "entry \(a): expanded ray \(ray), excess \(String(describing: lp.rayCheck(ray)))")
        }
    }

    // MARK: Finding G1 of the closing review of PRE-10, through the collapse of crossed bounds
    // (specification §13.17 item 27 (b); written 2026-12-12 before the empty-row check was made
    // stricter, and still red after it: this verdict is not the empty-row check)

    /// Closing review of group PRE-10, finding G1, without rule P5 (the reviewer: of 777
    /// generated problems that go from infeasible to optimal, 759 do so without P5 as well;
    /// after the repair of the empty-row check 125 still do, 112 of them without P5).
    ///
    ///     row 0: 10100000304 ≤ −x0 + x1 + x2 − x3 ≤ 10100000305      row 1: x2 = 1e10
    ///     x0 = −100, x1 = 4, x3 = −1e8 (equal bounds)
    ///
    /// Every term is an integer: the activity of row 0 is 100 + 4 + 1e10 + 1e8 = 10100000104
    /// exactly and the row is missed by 200. The three fixed columns are substituted, and
    /// row 0 is then a singleton row of x2, `1e10 + 200 ≤ x2 ≤ 1e10 + 201`, beside row 1,
    /// `x2 = 1e10`. The bounds of x2 cross by 200, which is under the feasibility tolerance ×
    /// (1 + the bound) = 1e-7·(1 + 1e10 + 200) = 1000, so `normalizeBounds` makes them one
    /// value, the midpoint 1e10 + 100, and the presolve answers "solved" (c0 9999999996) with
    /// row 0 and row 1 each missed by 100. Nothing was rounded.
    ///
    /// The name and the comment this test had when it was written said the row ends empty.
    /// It does not: the session read the path wrong, the author of the repair found it, and
    /// only the name and this comment were corrected; the body is as it was written.
    @Test func aRowMissedByFarMoreThanItsRoundingIsRefusedWhereItEndsAsASingletonRow() {
        let lp = denseLP(
            rows: [[-1, 1, 1, -1], [0, 0, 1, 0]], rl: [10_100_000_304, 1e10], ru: [10_100_000_305, 1e10],
            c: [1, -1, 1, 0], xl: [-100, 4, -inf, -1e8], xu: [-100, 4, inf, -1e8])
        #expect(lp.maxViolation(at: [-100, 4, 1e10, -1e8]).rows == 200)
        for (name, rules) in [("v01", Presolve.Options.Rules.v01), ("all", Presolve.Options.Rules.all)] {
            let pre = Presolve.run(lp, options: .init(rules: rules))
            var isInfeasible = false
            if case .infeasible = pre.outcome { isInfeasible = true }
            #expect(isInfeasible, "rules \(name): \(pre.outcome), c0 \(pre.reduced.c0)")   // today: solved
        }
    }

    // MARK: Group PRE-11 (rule P6, free column singletons): the step reviews of 2026-12-12
    // (Opus 5.5 at high effort; reports in verification/implementation/handoff/review-pre11/)

    /// Review of PRE-11.1, F2 (low, wording). The header of the rule's file says a row that a
    /// slack widened "is an equation only where the slack had one value ... otherwise its
    /// bounds differ". `s + t = 1`, s in [0, 1e-20] with cost 0 (a slack with a range), t
    /// free: P5 widens rl to fl(1 − 1e-20) = 1 and ru to 1 − 0 = 1, the bounds are equal and
    /// P6 takes t. Taking the row as an equation is sound (the rounding is accounted, 1e-20);
    /// the sentence is not true. The test states the sentence, as the reviewer wrote it.
    @Test func aRowASlackWithARangeWidenedIsARange() {
        let lp = denseLP(rows: [[1, 1]], rl: [1], ru: [1], c: [0, 1], xl: [0, -inf], xu: [1e-20, inf])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.slackColumns, .freeColumnSingletons]))
        #expect(workspace.slackColumns() == nil)
        #expect(!workspace.columnActive[0])
        #expect(workspace.rl[0] != workspace.ru[0],
                "rl \(workspace.rl[0]), ru \(workspace.ru[0]), rlRounding \(workspace.rlRounding[0]), free singleton \(workspace.isFreeSingleton(column: 1))")
    }

    /// Review of PRE-11.1, F1 (medium): `freeSingletonEntry(column:)` accepts an entry whose
    /// quotient overflows. `1e-300·t + x = 1`, t free with cost 1e10, x in [0, 1]: every
    /// number is finite and c_t/a = 1e310. The test is the reviewer's, on the predicate. The
    /// rule itself (PRE-11.2) declines such a column where it takes the quotient, which
    /// `aSingletonWhoseQuotientOverflowsIsNotTaken` (the review-gap tests) holds; the
    /// predicate still says yes, so this test stays red.
    @Test func aRecognisedSingletonHasFiniteQuotients() {
        let a = SparseCSC(rows: 1, cols: 2, colStart: [0, 1, 2], rowIndex: [0, 0], values: [1e-300, 1e10])
        let lp = CompiledLP(a: a, c: [1e10, 1], xl: [-.infinity, 0], xu: [.infinity, 1], rl: [1], ru: [1])
        let workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: [.freeColumnSingletons]))
        let entry = workspace.freeSingletonEntry(column: 0)
        let cost = workspace.c[0]
        let dual = entry.map { cost / $0.coefficient }                         // y_i of PRE-11.4
        let transfer = entry.map { cost * 1e10 / $0.coefficient }               // c_j·a_ik/a_ij of PRE-11.2
        let constant = entry.map { cost * workspace.rl[$0.row] / $0.coefficient } // c_j·b/a_ij of PRE-11.2
        // What should hold: a column the rule takes is one it can divide by.
        #expect(entry == nil || (dual!.isFinite && transfer!.isFinite && constant!.isFinite),
                "entry \(String(describing: entry)), y = \(String(describing: dual)), transfer = \(String(describing: transfer)), c0 += \(String(describing: constant))")
    }

    /// Review of PRE-11.2, F1 (high; found by the author of the group first), on the planted
    /// family: the 100 instances with four planted free singletons each have a known
    /// optimum, and no column of them improves forever. With P6 alone, beside the rules of
    /// v0.1 and beside the default rules: 300 runs. Before the repair of 2026-12-13 (a cost
    /// within the accounted rounding of its update is written as 0, §7.2) 12 of them
    /// recorded such a column (3 with v0.1 and P6, 9 with the defaults and P6; seeds 0, 2,
    /// 22, 27, 37, 46, 66, 72, 95) and none without P6. **Since the repair 4 do: seed 2
    /// (defaults and P6), seed 37 (v0.1 and P6, defaults and P6), seed 66 (defaults and
    /// P6).** There the cost's own data are rounded (the generator summed the compensation
    /// in another order), which the default case of `Presolve.Options.zeroCost` leaves and
    /// the other case, the floor, catches
    /// (`withTheFloorNoColumnOfAPlantedProblemIsRecordedAsImprovingForever`); the engines put
    /// the record to the ray check before they answer from it (§4.1), so no answer is wrong
    /// (`FreeColumnSingletonsEngineTests`). Open: §13.17 item 28 (c). The two tests of the
    /// same finding on the smallest model were settled by the repair and are in
    /// `PresolveTests+ReviewGaps.swift`. The instance is built as `PresolveTests.freeInstance`
    /// builds it (private to that file; the eight lines are repeated here).
    @Test func noColumnOfAPlantedProblemIsRecordedAsImprovingForever() {
        var runs = 0
        for seed in UInt64(0)..<100 {
            var base = ConstructedOptions()
            base.degenerate = seed % 5 == 1
            base.freeColumns = seed % 5 == 2
            base.rangeRows = seed % 5 == 3
            base.maximize = seed % 5 == 4
            let constructed = InstanceGenerator.constructedOptimum(
                rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: base)
            let lp = InstanceGenerator.planted(constructed, columns: 4, seed: seed, kinds: [.freeSingleton]).lp
            for (name, rules) in [
                ("P6", Presolve.Options.Rules([.freeColumnSingletons])), ("v01+P6", Presolve.Options.Rules.v01.union(.freeColumnSingletons)),
                ("all+P6", Presolve.Options.Rules.all.union(.freeColumnSingletons)),
            ] {
                let pre = Presolve.run(lp, options: .init(rules: rules))
                if case .infeasible = pre.outcome { continue }
                runs += 1
                #expect(pre.unboundedColumn == nil, "seed \(seed), \(name): column \(String(describing: pre.unboundedColumn))")
                // Without P6 nothing is recorded: the claim is the rule's.
                let without = Presolve.run(lp, options: .init(rules: rules.subtracting(.freeColumnSingletons)))
                #expect(without.unboundedColumn == nil, "seed \(seed), \(name) without P6")
            }
        }
        #expect(runs == 300)
    }

    /// Review of PRE-11.2, L2 (low, wording; the review of PRE-11.4 says the same). The
    /// header of the rule's file cites `two_in_a_row_costs` and `two_in_a_row_const` for a
    /// column that a firing left with one row (a chain). Both theorems assume that neither
    /// singleton has an entry in the other's row (`ajl = 0`, `alj = 0`). A wrong citation is
    /// not a property of the code; the attempt at a test states the theorems' hypothesis on
    /// the chain of `twoFreeSingletonsInAChainAreRemoved`, where t2 has the entry 2 in the
    /// row of t1: that entry is why t2 becomes a singleton. The chain itself is right
    /// (`objective_preserved`, twice; the chain test is green).
    @Test func theChainMeetsTheHypothesesOfTheTheoremsCitedForIt() {
        let rows: [[Double]] = [[1, 0, 4, 2], [0, 1, 0, -4]]  // columns x, y, t1, t2
        let lp = denseLP(rows: rows, rl: [8, 10], ru: [8, 10], c: [1, 1, 2, 3], xl: [0, 0, -inf, -inf], xu: [10, 10, inf, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.statistics.fired(.freeColumnSingletons) == 2)
        #expect(rows[1][2] == 0, "ajl: the entry of t1 in the row of t2")
        #expect(rows[0][3] == 0, "alj: the entry of t2 in the row of t1 is \(rows[0][3])")
    }

    /// Review of PRE-11.3, F1 (medium): the value of a free column singleton overflows and the
    /// expanded point is returned with an infinity in it. `x + 1e-300·t = 1e9`, x in [0, 1]
    /// with cost 1, t free with cost 0: q = 0 is finite, the new constant and cost are
    /// finite, P6 fires. The reduced problem is `min x`, optimum x = 0, and
    /// t = (1e9 − 0)/1e-300 = 1e309, +∞ in doubles. What should hold: the postsolve never
    /// hands back a coordinate that is not finite for a finite reduced point (a column whose
    /// value cannot be written is not removed, or the overflow is reported).
    ///
    /// State of 2026-12-13 (the owner: "Yes, repair the overflow case, then PRE-12"): the
    /// overflow is read by the engines, which solve again without presolve (specification
    /// v0.2 §7.5; `PresolvePointFinite…Tests`). No rule of presolve changed, so this test
    /// is red as before, and it stays red under either reading: its second expectation asks
    /// for a point of doubles that satisfies the row at x in [0, 1], and there is none
    /// (`PresolvePointFiniteCoreTests.theModelOfTheOverflowFindingHasNoFeasiblePointInDoubles`).
    /// Whether presolve should leave such a column in the problem is §13.17 item 29.
    @Test func aFreeSingletonValueThatOverflowsIsNotReturnedAsAPoint() {
        let lp = denseLP(rows: [[1, 1e-300]], rl: [1e9], ru: [1e9], c: [1, 0], xl: [0, -inf], xu: [1, inf])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        let x = pre.expandPrimal(pre.columnOrigin.map { _ in 0.0 })
        let violation = lp.maxViolation(at: x)
        let finite = x.allSatisfy { $0.isFinite }
        #expect(finite, "expanded \(x), removed columns \(lp.n - pre.columnOrigin.count)")
        #expect(violation.rows <= 1e-9, "row violation \(violation.rows)")
    }

    /// Review of PRE-11.4, finding 2 (low, wording). The header of the rule's file says: "In
    /// doubles the singleton's reduced cost c_j − a·fl(c_j/a) is the rounding of the quotient,
    /// at most 2⁻⁵³·|c_j|". Computed in doubles (`reducedCosts(forDuals:)`, `singletonClaim`)
    /// the product a·fl(c_j/a) rounds as well, and the value can reach 2⁻⁵²·|c_j|: here
    /// c_j = 0.5142922361015265, a = 0.5124309363887909, d_j = −1.1102230246251565e-16,
    /// 1.94 × 2⁻⁵³·|c_j|. The test states the header's bound.
    @Test func theSingletonsReducedCostIsWithinTheStatedRounding() {
        let cost = 0.5142922361015265
        let a = 0.5124309363887909
        let lp = denseLP(rows: [[a]], rl: [1], ru: [1], c: [cost], xl: [-.infinity], xu: [.infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        #expect(pre.reduced.n == 0 && pre.reduced.m == 0)
        let y = pre.expandDual([])
        #expect(y == [cost / a])
        let d = lp.reducedCosts(forDuals: y)[0]
        #expect(Swift.abs(d) <= 0x1p-53 * Swift.abs(cost), "d = \(d), bound \(0x1p-53 * Swift.abs(cost))")
    }

    /// Review of PRE-11.5, F1 (medium). `expandedBasis` writes `.fixed` for the logical of a
    /// P6 row on the argument "a row whose working bounds are equal was an equation there
    /// (... no rule makes a range an equation)". A substitution rounds: the range
    /// `1 ≤ z + t ≤ 1 + 2⁻⁵²` with z fixed at −3 becomes `fl(1 + 3) = 4 = fl(1 + 2⁻⁵² + 3)`,
    /// an equation in the working bounds, and P6 takes t with it. The logical of a row that
    /// is a range in the problem as given then comes back `.fixed`; the arms of
    /// `.relaxedRowSide` and `.forcingRow` decide `.fixed` by `original.rl == original.ru`,
    /// which would give `.atLower` here (the expanded point has the row at 1, its lower
    /// bound).
    @Test func aRangeRowRoundedToAnEquationIsNotFixedInTheExpandedBasis() throws {
        let upper = 1 + Double.ulpOfOne  // 1 + 2⁻⁵²: a range, one unit wide
        let lp = denseLP(
            rows: [[1, 1]], rl: [1], ru: [upper], c: [0, 1], xl: [-3, -.infinity], xu: [-3, .infinity])
        let pre = Presolve.run(lp, options: .init(rules: [.fixedColumns, .freeColumnSingletons]))
        try #require(pre.outcome == .solved && pre.statistics.fired(.freeColumnSingletons) == 1)
        let x = pre.expandPrimal([])
        #expect(x == [-3, 4])
        let none = Basis(status: [], basic: [])
        for basis in [pre.expandBasis(none), pre.expandBasis(none, duals: [])] {
            // The column t basic, and the logical of a row with rl < ru nonbasic at a bound
            // it has: `.fixed` is no status of that row in the problem as given.
            #expect(basis.status[1] == .basic)
            #expect(basis.status[2] == .atLower, "\(basis.status)")
        }
    }
}
