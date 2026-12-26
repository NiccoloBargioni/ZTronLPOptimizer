// Review of step MPR-04.4 (the doubleton rule in mode `.full` when named), core side. Reviewer: claude-opus-5-6.
// Findings: bare failing tests, red on the tree of step 4. Confirmations: green.
// What needs a solve is in Tests/ZTronLPSimplexTests/ReviewMPR04Step4SolveTests.swift.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

private typealias Rules = Presolve.Options.Rules

private func source(_ path: String) -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    let text = (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? ""
    // One line, without comment marks, so that a sentence is found across its line breaks.
    return text.split(separator: "\n").map { line in
        line.trimmingCharacters(in: CharacterSet(charactersIn: " /"))
    }.joined(separator: " ")
}

@Suite struct ReviewMPR04Step4FindingTests {
    /// Medium (sentences this step made false; read). The false "not built" of the same header
    /// was reported by the reviews of MPR-03 and is not asked here.
    @Test func noSentenceSaysThatTheRuleStaysOutOfModeFull() {
        let workspace = source("Sources/ZTronLPCore/Model/PresolveWorkspace.swift")
        #expect(!workspace.isEmpty)
        #expect(
            !workspace.contains("Only in mode `.reduceMILP` and when `rules` names the rule (`doubletonEquations()`"),
            "runPasses: the rule runs in mode .full too")
        // The argument why an implied free column is not circular in mode `.full` rests on this;
        // a doubleton equation is a row of two columns and gives the kept one its bounds.
        let singletons = source("Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift")
        #expect(
            !singletons.contains(
                "In mode `.full`, where the rule runs, no rule of `runPasses` derives a column bound from a row with two or more active columns"),
            "P6's header: a doubleton equation does, in mode .full, since MPR-04.4")
        let activity = source("Tests/ZTronLPCoreTests/PresolveActivityTests.swift")
        #expect(
            !activity.contains("so in the modes `.full` and `.boundsOnly` of these tests the member has no rule"),
            "PresolveActivityTests.beyondV01: the member has a rule in mode .full")
    }

    /// Low. The expectations on mode `.full` in the twin
    /// `theFingerprintOfTheLinearProgramsWithTheDoubletonRule` compare a run with itself:
    /// `Rules.milp` without the member is `Rules.all`, the default. They cannot fail.
    @Test func theTwinOfModeFullComparesTwoDifferentRuns() {
        let twin = source("Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift")
        let comparesWithTheDefault = twin.contains("Self.sameBits(fullWithoutTheMember, Presolve.run(lp, mode: .full))")
        #expect(!(comparesWithTheDefault && Rules.milp.subtracting(.doubletonEquations) == Presolve.Options().rules))
    }

    /// Low. The round trip accepts any ten refused records of a hundred (three of thirty in debug),
    /// whichever they are; only one instance is known to need it, and it needs it without the rule
    /// too (`onThePlantedInstancesTheRuleAddsNoRecord`). No mutant tried made use of the room.
    @Test func theRoundTripNamesTheRecordsItExcuses() {
        let test = source("Tests/ZTronLPSimplexTests/DoubletonRoundTripTests.swift")
        #expect(!test.isEmpty)
        #expect(!test.contains("tally.refused.count * 10 <= tally.asked"), "a share, not the one known instance (seed 29)")
    }
}

@Suite struct ReviewMPR04Step4ConfirmationTests {
    /// What the workspace keeps for its live rows and columns against a recomputation from the
    /// working matrix, by the row view and by the column view: both sums, both counts of
    /// contributions that are not summed, the counts of entries.
    static func misses(_ ws: PresolveWorkspace) -> [String] {
        var out: [String] = []
        var byColumn = [[(Int, Double)]](repeating: [], count: ws.lp.m)
        for j in 0..<ws.lp.n { for e in ws.entries(ofColumn: j) { byColumn[Int(e.row)].append((j, e.value)) } }
        for i in 0..<ws.lp.m where ws.rowActive[i] {
            for (view, list) in [("rows", ws.entries(ofRow: i).map { (Int($0.column), $0.value) }), ("columns", byColumn[i])] {
                var low = 0.0, high = 0.0, lowCount = 0, highCount = 0, size = 1.0, count = 0
                for (j, a) in list where ws.columnActive[j] {
                    count += 1
                    if a == 0 { continue }
                    let atLow = a * (a > 0 ? ws.xl[j] : ws.xu[j])
                    let atHigh = a * (a > 0 ? ws.xu[j] : ws.xl[j])
                    if abs(atLow) <= RowActivity.largestSummedContribution { low += atLow; size += abs(atLow) } else { lowCount += 1 }
                    if abs(atHigh) <= RowActivity.largestSummedContribution { high += atHigh; size += abs(atHigh) } else { highCount += 1 }
                }
                let kept = ws.activity
                if kept.minInfinite[i] != lowCount || kept.maxInfinite[i] != highCount { out.append("row \(i), \(view): counts") }
                if abs(kept.minFinite[i] - low) > 1e-12 * size || abs(kept.maxFinite[i] - high) > 1e-12 * size {
                    out.append("row \(i), \(view): sums")
                }
                if ws.rowCount[i] != count { out.append("row \(i), \(view): rowCount") }
            }
        }
        for j in 0..<ws.lp.n where ws.columnActive[j] {
            if ws.columnCount[j] != ws.entries(ofColumn: j).filter({ ws.rowActive[Int($0.row)] }).count { out.append("column \(j): count") }
        }
        return out
    }

    /// The reference of PRE-05.4 (`PresolveActivityTests.swift:615`): the columns as given.
    static func reference(_ ws: PresolveWorkspace) -> RowActivity {
        RowActivity(
            lp: ws.lp, lower: (0..<ws.lp.n).map { ws.columnActive[$0] ? ws.xl[$0] : 0 },
            upper: (0..<ws.lp.n).map { ws.columnActive[$0] ? ws.xu[$0] : 0 })
    }

    /// Sparse equations with small whole numbers: chains, fill, sign changes, infinite bounds.
    static func sparseEquations(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 3)
        let n = rng.integer(in: 5...12), m = rng.integer(in: 4...10)
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = [], xl: [Double] = [], xu: [Double] = []
        let point = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            for _ in 0..<(rng.chance(0.5) ? 2 : rng.integer(in: 2...4)) {
                row[rng.integer(in: 0...(n - 1))] = [-3, -2, -1, 1, 2, 3, 5][rng.integer(in: 0...6)]
            }
            let value = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            let kind = rng.integer(in: 0...3)
            rows.append(row)
            rl.append(kind == 2 ? -.infinity : value - (kind == 3 ? 1 : 0))
            ru.append(kind == 3 ? .infinity : value + (kind == 2 ? 1 : 0))
        }
        for j in 0..<n {
            xl.append(rng.chance(0.4) ? -.infinity : point[j] - Double(rng.integer(in: 0...4)))
            xu.append(rng.chance(0.4) ? .infinity : point[j] + Double(rng.integer(in: 1...4)))
        }
        return denseLP(rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in Double(rng.integer(in: -4...4)) }, xl: xl, xu: xu)
    }

    /// The question of the brief: the activity the workspace keeps is that of the working matrix
    /// after every pass (200 seeds of three families, both removing modes, two rule sets). The
    /// reference of the older test differs from both wherever a substitution changed a row.
    @Test func theActivityIsThatOfTheWorkingMatrixAfterEveryPass() {
        var states = 0, fired = 0, reference = 0, stale: [String] = []
        for mode in [Presolve.Mode.full, .reduceMILP] {
            for rules in [Rules.v01.union(.doubletonEquations), Rules.all.union(.doubletonEquations)] {
                for family in 0..<3 {
                    for seed in 0..<200 {
                        let lp = family == 0
                            ? RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
                            : family == 1 ? PresolveMILPTests.plantedDoubletons(UInt64(seed)).planted.lp : Self.sparseEquations(UInt64(seed))
                        var steps = -1
                        for passes in 1...8 {
                            var ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules, maxPasses: passes))
                            let halt = ws.runPasses(stop: { false })
                            states += 1
                            stale += Self.misses(ws).map { "\(mode) family \(family) seed \(seed) pass \(passes) \($0)" }
                            let old = Self.reference(ws)
                            if old.minInfinite != ws.activity.minInfinite || old.maxInfinite != ws.activity.maxInfinite { reference += 1 }
                            if halt != nil || ws.steps.count == steps || passes == 8 {
                                fired += ws.statistics.fired(.doubletonEquations)
                                break
                            }
                            steps = ws.steps.count
                        }
                    }
                }
            }
        }
        print("MPR-04.4 review: \(states) states, \(fired) doubletons, stale \(stale.count), the older test's reference differs on \(reference)")
        #expect(stale.isEmpty, "\(stale.prefix(5))")
        #expect(fired > 4_000 && reference > 100, "\(fired) \(reference)")
    }

    /// The smallest instance of the same: `x0 + x1 = 4`, `3x0 + x1 + x2 ≥ 1`, x0 ≤ 10, x1 free, x2 ≥ 0.
    /// With x0 = 4 − x1 the second row is `−2x1 + x2 ≥ −11` over x1 ≥ −6: one infinite contribution
    /// on each side, which is what the workspace has. The reference reads x1's entry as given, +1,
    /// and counts none below and two above.
    @Test func theOlderTestsReferenceReadsTheEntriesAsGiven() {
        let lp = denseLP(rows: [[1, 1, 0], [3, 1, 1]], rl: [4, 1], ru: [4, inf], c: [0, 0, 0], xl: [-inf, -inf, 0], xu: [10, inf, inf])
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: Rules.v01.union(.doubletonEquations)))
        #expect(ws.runPasses(stop: { false }) == nil)
        #expect(ws.columnActive == [false, true, true] && ws.rowActive == [false, true] && ws.xl[1] == -6 && ws.rl[1] == -11)
        #expect(ws.entries(ofRow: 1).filter { ws.columnActive[Int($0.column)] }.map(\.value) == [-2, 1])
        #expect(Self.misses(ws).isEmpty)
        #expect(ws.activity.minInfinite[1] == 1 && ws.activity.maxInfinite[1] == 1)
        let old = Self.reference(ws)
        #expect(old.minInfinite[1] == 0 && old.maxInfinite[1] == 2)
    }

    /// What the older test says is still true wherever the rule takes no step: on its 50
    /// instances the counts are those of its reference, and where P1's test ended no run the
    /// workspace is that of `.v01`. So all its red comes from runs in which the rule fired.
    @Test func whereTheRuleTakesNoStepTheOlderTestHolds() {
        var fired = 0, ended = 0, compared = 0
        for seed in 0..<50 {
            let lp = RandomProblems.everyShape(rows: 3 + seed % 7, columns: 4 + seed % 9, seed: UInt64(seed) &* 31 &+ 5)
            for mode in [Presolve.Mode.full, .boundsOnly] {
                var plain = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: .v01))
                var gated = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: Rules.v01.union(.doubletonEquations)))
                _ = plain.runPasses(stop: { false })
                let halt = gated.runPasses(stop: { false })
                if gated.statistics.fired(.doubletonEquations) > 0 { #expect(mode == .full); fired += 1; continue }
                let old = Self.reference(gated)
                #expect(old.minInfinite == gated.activity.minInfinite && old.maxInfinite == gated.activity.maxInfinite, "seed \(seed) \(mode)")
                if case .infeasible(let reason)? = halt, reason.contains("cannot hold") { ended += 1; continue }
                compared += 1
                #expect(gated.xl == plain.xl && gated.xu == plain.xu && gated.rl == plain.rl && gated.ru == plain.ru, "seed \(seed) \(mode)")
                #expect(gated.columnActive == plain.columnActive && gated.statistics == plain.statistics && !gated.usedRulesBeyondV01, "seed \(seed) \(mode)")
            }
        }
        print("MPR-04.4 review: older test: fired \(fired), ended by P1 \(ended), compared \(compared)")
        #expect(fired > 0 && fired < 10 && ended >= 10 && compared > 50, "\(fired) \(ended) \(compared)")
    }

    /// Who writes the record on planted instance 29: rule P4, over the cost P6 left. P8 makes
    /// column 9 a singleton with the row, P6 takes it and writes −2.4e-16 for the cost of column 0
    /// (−1.81 as given; its first and only change), which is above the accounted rounding 2.0e-16;
    /// P4 then sees a cost below 0, no up-lock and no upper bound. The exact cost is not 0 either
    /// (−1.5e-16): the data are rounded. This is §13.17 item 28, known since PRE-16.3 on the same
    /// base (`ReviewPRE163FindingTests`), and the other case of `zeroCost` writes the 0.
    ///
    /// Read again on 2026-12-24 (finding C of the closing review of PRE-15, repaired): P4 asks first
    /// whether the cost is more than what was rounded in its numbers. It is not, so it is written
    /// as 0 and nobody writes a record. The answers of before stand beside those of now.
    @Test func theRecordOnInstance29IsP4sOverACostP6Rounded() {
        let lp = PresolveMILPTests.plantedDoubletons(29).planted.lp.relaxed()
        #expect(Presolve.run(lp, mode: .full).unboundedColumn == nil)  // 0 before the repair
        for rule in [Rules.fixedColumns, .singletonRows, .emptyRows, .emptyColumns, .redundantRows, .forcingRows, .slackColumns, .duplicateRows] {
            // 0 before the repair
            #expect(Presolve.run(lp, mode: .full, options: .init(rules: Rules.all.subtracting(rule))).unboundedColumn == nil)
        }
        for rule in [Rules.dominatedColumns, .freeColumnSingletons, .duplicateColumns] {
            #expect(Presolve.run(lp, mode: .full, options: .init(rules: Rules.all.subtracting(rule))).unboundedColumn == nil)
        }
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: .init(rules: .all))
        #expect(ws.runPasses(stop: { false }) == nil)
        #expect(ws.c[0] == 0 && lp.c[0] < -1.8, "\(ws.c[0])")  // −2.4e-16 before the repair
        var touching: [(cost: Double, given: Double, a: Double, w: Double)] = []
        for case .freeColumnSingleton(let j, let row, let a, let cost, _) in ws.steps {
            for p in lp.aT.range(ofColumn: row) where lp.aT.rowIndex[p] == 0 { touching.append((cost, lp.c[j], a, lp.aT.values[p])) }
        }
        #expect(touching.count == 1, "\(touching)")
        if let one = touching.first {
            #expect(one.cost == one.given)            // the singleton's cost was not changed before
            // c0 − c9·w/a below 0, exactly: c0·a < c9·w (a > 0) by error-free products.
            let left = lp.c[0] * one.a, right = one.cost * one.w
            let leftRest = (-left).addingProduct(lp.c[0], one.a), rightRest = (-right).addingProduct(one.cost, one.w)
            #expect(one.a > 0 && (left - right) + (leftRest - rightRest) < 0)
        }
        for rules in [Rules.all, Rules.all.union(.doubletonEquations)] {
            var options = Presolve.Options(rules: rules)
            options.zeroCost = .withinRoundingFloor
            #expect(Presolve.run(lp, mode: .full, options: options).unboundedColumn == nil)
        }
    }

    /// The named rule writes no record of its own on the 100 planted instances: the records are
    /// those of the default rules: none since the repair of finding C of the closing review of
    /// PRE-15 (2026-12-24), instance 29 alone before it. (What the round trip could pin.)
    @Test func onThePlantedInstancesTheRuleAddsNoRecord() {
        for (rules, name) in [(Rules.all, "default"), (Rules.all.union(.doubletonEquations), "with the rule")] {
            let recorded = (0..<UInt64(100)).filter {
                Presolve.run(PresolveMILPTests.plantedDoubletons($0).planted.lp.relaxed(), mode: .full, options: .init(rules: rules)).unboundedColumn != nil
            }
            #expect(recorded == [], "\(name): \(recorded)")  // [29] before the repair
        }
    }

    /// Kills mutant A (the cost of the kept column written without the zero threshold), which every
    /// test of the group lets through. `3x0 + 5x1 = 15`, minimum of 3x0 + 5x1: the cost of x1 after
    /// the step is exactly 0, and in doubles 5 − 3·fl(5/3) is −2.2e-16. x1 has no upper bound
    /// and no row that holds it from above: with that cost it would "improve forever".
    @Test func aCostThatIsExactlyZeroAfterTheSubstitutionIsZero() {
        #expect((5.0).addingProduct(-(5.0 / 3.0), 3) < 0)
        let lp = denseLP(
            rows: [[3, 5, 0, 0], [0, 1, 1, 1], [0, 1, -1, 2]], rl: [15, 1, 1], ru: [15, inf, inf], c: [3, 5, 1, 1],
            xl: [-inf, 0, 0, 0], xu: [inf, inf, 5, 5])
        for mode in [Presolve.Mode.full, .reduceMILP] {
            for rules in [Rules.v01.union(.doubletonEquations), Rules.v01.union(.doubletonEquations).union(.dominatedColumns)] {
                var ws = PresolveWorkspace(lp, tolerances: .default, mode: mode, options: .init(rules: rules, maxPasses: 1))
                #expect(ws.runPasses(stop: { false }) == nil)
                #expect(ws.statistics.fired(.doubletonEquations) == 1 && !ws.columnActive[0], "\(mode)")
                #expect(ws.c[1] == 0, "\(mode): \(ws.c[1])")
                #expect(Presolve.run(lp, mode: mode, options: .init(rules: rules)).unboundedColumn == nil, "\(mode)")
            }
        }
    }

    /// The gate: without the member nothing of the rule is reached in mode `.full`. No step, no
    /// overlay, no edited row, no recorded row on 300 models that hold doubleton equations.
    @Test func withoutTheMemberNothingOfTheRuleIsReached() {
        #expect(!Rules.all.contains(.doubletonEquations) && Presolve.Options().rules == Rules.all)
        for seed in 0..<UInt64(300) {
            let lp = seed < 100 ? PresolveMILPTests.plantedDoubletons(seed).planted.lp.relaxed() : Self.sparseEquations(seed)
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            _ = ws.runPasses(stop: { false })
            #expect(ws.columnOverlay.isEmpty && ws.editedRows.isEmpty && ws.rowFill.isEmpty && ws.rowsAsRecorded.isEmpty, "seed \(seed)")
            #expect(ws.statistics.fired(.doubletonEquations) == 0, "seed \(seed)")
            #expect(!ws.steps.contains { if case .doubleton = $0 { return true } else { return false } }, "seed \(seed)")
        }
    }
}
