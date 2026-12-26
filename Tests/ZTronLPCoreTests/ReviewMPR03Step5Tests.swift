// Review of step MPR-03.5 (the substitution of a doubleton equation, the step `.doubleton`, the
// 1e8 limit): one failing test per finding, and green tests for what was checked and found
// sound that the group's own tests do not pin.

import Foundation
import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` is internal
import ZTronLPTestSupport

/// A workspace of mode `.reduceMILP` under the rules of that mode.
private func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
    PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
}

/// The one doubleton step of `ws`, with x_j put back from the row as recorded: the primal
/// postsolve of the specification, `x_j = (b − a_k·x_k) / a_j`.
private func putBack(_ ws: PresolveWorkspace, into x: [Double]) -> [Double] {
    var x = x
    for step in ws.steps.reversed() {
        guard case .doubleton(_, let removed, let kept, let record) = step else { continue }
        x[removed] = record.rhs.addingProduct(-record.keptCoefficient, x[kept]) / record.removedCoefficient
    }
    return x
}

/// The entries of a row in the columns that are still in the problem, by column.
private func row(_ ws: PresolveWorkspace, _ i: Int) -> [Int: Double] {
    var found: [Int: Double] = [:]
    for entry in ws.entries(ofRow: i) where ws.columnActive[Int(entry.column)] {
        found[Int(entry.column), default: 0] += entry.value
    }
    return found
}

/// A source file of the package, found from this file's own path.
private func source(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent("Sources/" + path), encoding: .utf8)
}

@Suite struct ReviewMPR03Step5FindingTests {
    /// Finding 1. The ratio q carries a crossing of the kept column's bounds into the removed
    /// column, multiplied by |q|, and nothing looks at it.
    ///
    ///     x0 + q·x1 = q,   x1 ≥ 1 + 8e-8,   x0 in [0, 1], x1 in [0, 1.0005]
    ///
    /// (and three rows with x2 that keep x1 the longer column). (0, 1, 0.3) misses the model by
    /// 8e-8, inside the feasibility tolerance. The bound x0 ≥ 0 gives x1 ≤ 1, which crosses
    /// 1 + 8e-8 within the tolerance; `normalizeBounds` takes the middle, 1 + 4e-8, the
    /// substitution is `.substituted`, and x0 comes back as −4e-8·q: −0.04 for q = 1e6 and −4
    /// for q = 1e8, where the model says x0 ≥ 0. (The defect the promise check of rule P6 was
    /// built for: "nothing limits the ratio of the two entries".) Run here: the rules of one
    /// pass under `Rules.milp`, in the order of `runPasses`.
    @Test func aCrossingWithinTheToleranceDoesNotThrowTheRemovedColumnOutOfItsBox() {
        for q in [1e6, 1e8] {
            let lp = denseLP(
                rows: [[1, q, 0], [0, 1, 0], [1, 0, 1], [0, 1, 1], [0, 1, -1]], rl: [q, 1 + 8e-8, -inf, 0.5, -inf],
                ru: [q, inf, 3, inf, 0.75], c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 1.0005, 5])
            let near = lp.maxViolation(at: [0, 1, 0.3])
            #expect(max(near.bounds, near.rows) <= 1e-7)
            var ws = workspace(lp)
            var reasons = [ws.fixedColumns(), ws.integerRows(), ws.activityInfeasibility(), ws.boundTightening()]
            ws.redundantRows()
            ws.forcingRows()
            reasons += [ws.singletonRows(), ws.dominatedColumns(), ws.slackColumns()]
            ws.freeColumnSingletons()
            #expect(reasons.allSatisfy { $0 == nil }, "\(reasons)")
            #expect(ws.doubletonEquations() == nil)
            // Not substituted: nothing to judge.
            guard !ws.columnActive[0] else { continue }
            #expect(ws.xl[1] == ws.xu[1], "the box of x1 is one point")
            let point = putBack(ws, into: [0, ws.xl[1], 0.3])
            let violation = lp.maxViolation(at: point)
            #expect(max(violation.bounds, violation.rows) <= 1.1e-7, "q = \(q): \(point) misses by \(violation)")
        }
    }

    /// Finding 2. The shift `a_rj·p` of a row bound has no limit: where |a_rj·b/a_j| is large
    /// beside the row, the bound loses the digits the row is judged by.
    ///
    ///     x0 + x1 = b,   x0 + x2 ≤ 10.3,   x0 in [0, 20], x2 in [0, 5]
    ///
    /// Every number of the second row is at most 20. Written in x1 its bound is fl(10.3 − b), off
    /// by up to half a unit in the last place of b. The point x0 = 10, x1 = b − 10, x2 = 0.3
    /// holds the model exactly in doubles; reduced, it misses the reduced row, or a point that
    /// holds the reduced row misses the model's. The workspace knows the loss (`ruRounding`) and
    /// substitutes all the same.
    @Test func theShiftOfARowBoundDoesNotLoseTheRowsOwnDigits() {
        for b in [1e10, 1e12] {
            for side in [10.3, 10.1, 10.7, 10.9] {
                let lp = denseLP(
                    rows: [[1, 1, 0], [1, 0, 1], [0, 1, 1], [0, 1, -1]], rl: [b, -inf, 1, 0], ru: [b, side, inf, inf],
                    c: [0, 0, -1], xl: [0, 0, 0], xu: [20, b, 5])
                let point = [10, b - 10, side - 10]
                let given = lp.maxViolation(at: point)
                #expect(given.bounds == 0 && given.rows <= 1e-14, "the point is the model's")
                var ws = workspace(lp)
                guard let found = ws.doubleton(row: 0) else {
                    Issue.record("no doubleton")
                    return
                }
                #expect(found.removed == 0)
                var work = 0
                guard ws.substitute(doubleton: found, work: &work) == .substituted else { continue }
                // −x1 + x2 ≤ fl(side − b): how far the bound is from side − b, by an exact sum.
                let stored = ws.ru[1]
                let exactMiss = abs((stored + b) - side)          // stored + b is exact here
                #expect(exactMiss <= 1e-7, "b = \(b), bound \(side): the row moved by \(exactMiss)")
            }
        }
    }

    /// Finding 3. The 1e8 limit refuses a substitution that does not make the row worse: a
    /// coefficient is compared with every entry the row had, so
    /// (a) a row that spans more than 1e8 as the model gives it (a big M of 1e9) refuses even
    ///     q = ±1, which writes the same magnitude back, and
    /// (b) the entry of the column that leaves counts, so a fill of the size of the row's other
    ///     entries is refused: `x0 + 1e9·x2` with x0 = p − 1e9·x1 becomes `−1e9·x1 + 1e9·x2`.
    /// Not one of the 100 healthy models of (a) is reduced.
    @Test func theLimitDoesNotRefuseARowTheSubstitutionLeavesNoWorse() {
        var generator = SeededGenerator(seed: 0x0D0B_1E70_0A01)
        var refused = 0
        for _ in 0..<100 {
            let sign = Bool.random(using: &generator) ? 1.0 : -1.0
            let b = Double(Int.random(in: 1...9, using: &generator))
            // x0 + sign·x1 = b; x0 + x2 − 1e9·y ≤ 0; x1 + x2 ≥ 1; x1 − x2 ≤ 9.
            let lp = denseLP(
                rows: [[1, sign, 0, 0], [1, 0, 1, -1e9], [0, 1, 1, 0], [0, 1, -1, 0]], rl: [b, -inf, 1, -inf],
                ru: [b, 0, inf, 9], c: [1, 1, 1, 1], xl: [0, -10, 0, 0], xu: [10, 10, 10, 1], integer: [3])
            var ws = workspace(lp)
            guard let found = ws.doubleton(row: 0) else { continue }
            var work = 0
            if ws.substitute(doubleton: found, work: &work) == .refused(.coefficientRatio(row: 1)) { refused += 1 }
        }
        #expect(refused == 0, "\(refused) of 100 models with a big M of 1e9 refused")

        let scaled = denseLP(
            rows: [[1, 1e9, 0], [1, 0, 1e9], [0, 1, 1], [0, 1, -1]], rl: [5e9, -inf, 1, -inf], ru: [5e9, 9e9, inf, 9],
            c: [0, 1, 1], xl: [0, 0, 0], xu: [1e9, 5, 5])
        var ws = workspace(scaled)
        var work = 0
        #expect(ws.doubleton(row: 0).map { ws.substitute(doubleton: $0, work: &work) } == .substituted)
    }

    /// Finding 4. The work limit does not see what a pass reads: `work` counts the entries a row
    /// view hands out, but for an edited row the view walks the overlaid column of each of
    /// its entries down to the row (`entries(ofRow:)`), and none of that is counted.
    ///
    ///     t_i + x_i = 4,   Σ t_i ≤ 1000 (the last row),   x_i in `length` rows of its own
    ///
    /// Each substitution puts x_i into the long row, and each later one walks all of them. The
    /// walks alone pass the limit several times over and the pass takes every row; they grow with
    /// count²·length where the counted work grows with count².
    @Test func theWorkLimitCountsTheWalksOfTheOverlay() {
        let count = 200
        let length = 100
        let last = count + count * length
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<count {
            entries.append((i, i, 1))
            entries.append((i, count + i, 1))
            entries.append((last, i, 1))
            for k in 0..<length { entries.append((count + i * length + k, count + i, 1)) }
        }
        let m = last + 1
        let n = 2 * count
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 1, count: n), c0: 0,
            sense: .minimize, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n),
            rl: [Double](repeating: 4, count: count) + [Double](repeating: -inf, count: m - count),
            ru: [Double](repeating: 4, count: count) + [Double](repeating: 1000, count: m - count), integerColumns: [])
        let limit = PresolveWorkspace.doubletonWorkPerEntry * lp.a.nnz + PresolveWorkspace.doubletonWorkFloor
        var ws = workspace(lp)
        var counted = 0
        var walked = 0
        var taken = 0
        for i in 0..<count {
            if counted + walked > limit { break }
            guard let found = ws.doubleton(row: i) else { continue }
            // What `entries(ofRow: last)` is about to walk: each overlaid column, to the row.
            var walk = 0
            for column in ws.rowFill[last] ?? [] {
                let overlaid = ws.columnOverlay[Int(column)] ?? []
                walk += (overlaid.firstIndex { $0.row == Int32(last) } ?? overlaid.count) + 1
            }
            guard ws.substitute(doubleton: found, work: &counted) == .substituted else { continue }
            walked += walk
            taken += 1
        }
        #expect(taken < count || counted + walked <= limit)
        var pass = workspace(lp)
        #expect(pass.doubletonEquations() == nil)
        let fired = pass.statistics.fired(.doubletonEquations)
        #expect(
            fired <= taken,
            "limit \(limit): reached after \(taken) rows (counted \(counted), walked \(walked)); the pass took \(fired)")
    }

    /// Finding 5. The 1e8 limit bounds no ratio q of the equation itself: a column without
    /// another row is substituted with any q (1e13 here). The comment on the transferred ends
    /// ("far inside the feasibility tolerance for any ratio the rule's 1e8 limit lets through")
    /// rests on a bound that is not there: at the upper end of x1's box, fl(0.1), x0 is −5.6e-5
    /// where the model says x0 ≥ 0. (Without the rule the same 5.6e-5 would be a miss of the
    /// equation, beside terms of 1e12; the rule turns it into a miss of a bound of size 1.)
    @Test func anEndOfTheKeptColumnKeepsTheRemovedColumnInItsBoxForEveryRatioTaken() {
        let q = 1e13
        let lp = denseLP(
            rows: [[1, q, 0], [0, 1, 1], [0, 1, -1]], rl: [1e12, -inf, -inf], ru: [1e12, 5, 5], c: [0, 1, 1],
            xl: [0, 0, 0], xu: [1, 1, 5])
        var ws = workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        guard !ws.columnActive[0] else { return }          // not substituted: nothing to judge
        for end in [ws.xl[1], ws.xu[1]] {
            let x0 = putBack(ws, into: [0, end, 0])[0]
            #expect(x0 >= -1e-7 && x0 <= 1 + 1e-7, "x1 = \(end) gives x0 = \(x0), whose box is [0, 1]")
        }
    }

    /// Finding 6. Sentences the step makes false, in the state after step 7 as well.
    @Test func noSentenceSaysTheRuleIsNotThere() throws {
        let presolve = try source("ZTronLPCore/Model/Presolve.swift")
        // (Each search has a name, so that a failure does not print the file.)
        let reserved = presolve.contains("/// Doubleton equations (reserved).")
        #expect(!reserved, "the member has its rule")
        let noRule = presolve.contains(
            "coefficient tightening and doubleton equations\n// have their members in `Options.Rules` and no rule behind them yet")
        #expect(!noRule, "the header of Presolve.swift")
        let singletons = try source("ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift")
        let notBuilt = singletons.contains("(Doubleton equations are\n//   mode `.reduceMILP` and not built.)")
        #expect(!notBuilt, "the header of PresolveRules+FreeColumnSingletons.swift")
        // `boundsTightened`: the list of who counts there has no doubleton equation.
        if let from = presolve.range(of: "/// Column bounds that were tightened: by a singleton row"),
            let to = presolve.range(of: "public internal(set) var boundsTightened", range: from.upperBound..<presolve.endIndex)
        {
            let named = presolve[from.lowerBound..<to.lowerBound].lowercased().contains("doubleton")
            #expect(named, "the list of who counts in `boundsTightened`")
        }
    }

    /// Finding 7. An entry dropped as a cancellation leaves no trace in the row's rounding
    /// number, so the row is judged as if nothing had been dropped:
    ///
    ///     x0 + x1 = 0,   x0 + (1 + 2⁻⁵¹)·x1 ≥ 3e-7,   x1 in [0, 1e9]
    ///
    /// holds exactly at (−1e9, 1e9), whose second row is 4.4e-7; dropped (2⁻⁵¹ is 4 units of the
    /// product), the row is `0 ≥ 3e-7`, and the empty-row check calls the model infeasible.
    @Test func aDroppedEntryIsInTheRowsRounding() {
        let near = 1 + 4 * (Double.ulpOfOne / 2)
        let lp = denseLP(
            rows: [[1, 1], [1, near]], rl: [0, 3e-7], ru: [0, inf], c: [0, 1], xl: [-1e9, 0], xu: [0, 1e9])
        let held = lp.maxViolation(at: [-1e9, 1e9])
        #expect(held.bounds == 0 && held.rows == 0)
        var ws = workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        let reason = ws.emptyRows()
        #expect(reason == nil, "\(reason ?? "")")
    }
}

@Suite struct ReviewMPR03Step5ConfirmationTests {
    /// 200 seeded models of whole numbers, infinite bounds among them: after one substitution
    /// every quantity the workspace keeps equals the one of a fresh workspace built from the
    /// assembled problem: counts, the four parts of the activity, the bounds, the two views.
    @Test func everyCachedQuantityIsThatOfAFreshWorkspace() {
        var generator = SeededGenerator(seed: 0x0D0B_1E70_0A02)
        var substituted = 0
        var infinite = 0
        for trial in 0..<200 {
            let n = Int.random(in: 3...7, using: &generator)
            let m = Int.random(in: 2...6, using: &generator)
            let units: [Double] = [1, 2, 4, -1, -2, -4]
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            rows[0][0] = units[Int.random(in: 0..<6, using: &generator)]
            rows[0][n - 1] = units[Int.random(in: 0..<6, using: &generator)]
            for r in 1..<m {
                for j in 0..<n where Int.random(in: 0..<3, using: &generator) != 0 {
                    rows[r][j] = Double(Int.random(in: -6...6, using: &generator))
                }
            }
            let b = Double(4 * Int.random(in: -4...4, using: &generator))
            var rl = [b]
            var ru = [b]
            for _ in 1..<m {
                ru.append(Int.random(in: 0..<4, using: &generator) == 0 ? inf : Double(Int.random(in: 0...50, using: &generator)))
                rl.append(Int.random(in: 0..<2, using: &generator) == 0 ? -inf : -Double(Int.random(in: 1...50, using: &generator)))
            }
            let xl = (0..<n).map { _ in Int.random(in: 0..<4, using: &generator) == 0 ? -inf : -64.0 }
            let xu = (0..<n).map { _ in Int.random(in: 0..<4, using: &generator) == 0 ? inf : 64.0 }
            let lp = denseLP(rows: rows, rl: rl, ru: ru, c: (0..<n).map { Double($0 - 2) }, xl: xl, xu: xu)
            var ws = workspace(lp)
            guard let found = ws.doubleton(row: 0) else { continue }
            var work = 0
            guard ws.substitute(doubleton: found, work: &work) == .substituted else {
                Issue.record("trial \(trial): not substituted")
                continue
            }
            substituted += 1
            let pre = ws.assemble()
            let fresh = workspace(pre.reduced)
            for (new, old) in pre.rowOrigin.enumerated() {
                let i = Int(old)
                #expect(ws.rowCount[i] == fresh.rowCount[new], "trial \(trial), row \(i)")
                #expect(ws.rl[i] == fresh.rl[new] && ws.ru[i] == fresh.ru[new])
                #expect(ws.rlRounding[i] == 0 && ws.ruRounding[i] == 0, "exact data")
                #expect(
                    ws.activity.minFinite[i] == fresh.activity.minFinite[new]
                        && ws.activity.maxFinite[i] == fresh.activity.maxFinite[new]
                        && ws.activity.minInfinite[i] == fresh.activity.minInfinite[new]
                        && ws.activity.maxInfinite[i] == fresh.activity.maxInfinite[new], "trial \(trial), row \(i)")
                if ws.activity.minInfinite[i] + ws.activity.maxInfinite[i] > 0 { infinite += 1 }
                var reducedRow: [Int: Double] = [:]
                for entry in fresh.entries(ofRow: new) { reducedRow[Int(pre.columnOrigin[Int(entry.column)])] = entry.value }
                #expect(row(ws, i) == reducedRow, "trial \(trial), row \(i): the two views")
            }
            for (new, old) in pre.columnOrigin.enumerated() {
                #expect(ws.columnCount[Int(old)] == fresh.columnCount[new], "trial \(trial), column \(old)")
            }
        }
        #expect(substituted > 180 && infinite > 50, "\(substituted) \(infinite)")
    }

    /// What the step records is enough for the duals of MPR-04: for any row duals y of the
    /// reduced problem and either choice of y_i, `d_k − q·d_j = d'_k` with d of the problem as
    /// it was, computed from the record alone (c_j, the entries of x_j, a_j, q), also for the
    /// second of two substitutions, whose x_j is the first one's x_k.
    @Test func theRecordHoldsWhatTheDualsNeed() {
        // x0 + 2·x1 = 4;  x1 − 2·x2 = 6 (x1 leaves: q = −2);  two rows of everything.
        let rows: [[Double]] = [[1, 2, 0, 0], [0, 1, -2, 0], [3, 1, 2, 1], [-1, 4, 0, 2], [0, 0, 1, 1], [0, 0, 5, -1]]
        let lp = denseLP(
            rows: rows, rl: [4, 6, -inf, -inf, -inf, -inf], ru: [4, 6, 90, 90, 90, 90], c: [3, 1, 2, 7],
            xl: [-50, -50, -50, -50], xu: [50, 50, 50, 50])
        var ws = workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.steps.count == 2)
        var y: [Double] = [0, 0, 5, -3, 2, 1]
        // The reduced costs of the reduced problem.
        var d = [Double](repeating: 0, count: 4)
        for k in 0..<4 where ws.columnActive[k] {
            d[k] = ws.c[k]
            for r in 2..<6 { d[k] -= (row(ws, r)[k] ?? 0) * y[r] }
        }
        for step in ws.steps.reversed() {
            guard case .doubleton(let i, let removed, let kept, let record) = step else { continue }
            // x_j basic: its reduced cost is 0.
            var sum = record.cost
            for entry in record.column { sum -= entry.coefficient * y[entry.row] }
            y[i] = sum / record.removedCoefficient
            d[removed] = 0                       // and d_k = d'_k
            _ = kept
        }
        for j in 0..<4 {
            var cost = lp.c[j]
            for r in 0..<6 { cost -= rows[r][j] * y[r] }
            #expect(cost == d[j], "column \(j): \(cost), \(d[j])")
        }
    }

    /// The same pair in two rows: a multiple leaves an empty row that holds, a contradiction
    /// one that ends the run, and decimals within rounding are no contradiction.
    @Test func aSecondRowOfTheSamePairIsJudgedAsAnEmptyRow() {
        func reason(_ second: [Double], _ b: Double) -> String? {
            var ws = workspace(
                denseLP(rows: [[0.1, 0.3], second], rl: [0.7, b], ru: [0.7, b], c: [1, 1], xl: [0, 0], xu: [9, 9]))
            if let reason = ws.doubletonEquations() { return reason }
            #expect(!ws.columnActive[0] && ws.rowCount[1] == 0 && ws.columnCount[1] == 0)
            return ws.emptyRows()
        }
        #expect(reason([0.2, 0.6], 1.4) == nil)
        #expect(reason([0.7, 2.1], 4.9) == nil)
        #expect(reason([0.2, 0.6], 1.5) != nil)
    }

    /// The rounding of the quotient p = b / a_j goes into the rounding number of every row it
    /// shifts (kills: `constantRounding` left at 0).
    @Test func theRoundingOfTheQuotientIsAccountedInTheRow() {
        let lp = denseLP(
            rows: [[3, 1, 0], [1, 0, 1]], rl: [1, -inf], ru: [1, 8], c: [0, 0, 1], xl: [0, 0, 0], xu: [1, 1, 5])
        var ws = workspace(lp)
        var work = 0
        guard let found = ws.doubleton(row: 0), found.removed == 0 || found.removed == 1 else {
            Issue.record("no doubleton")
            return
        }
        // x1 has the fewer entries; take the role with the rounded quotient by hand.
        let role = PresolveWorkspace.Doubleton(
            row: 0, removed: 0, kept: 1, removedCoefficient: 3, keptCoefficient: 1, rhs: 1, constant: 1.0 / 3,
            ratio: 1.0 / 3, integral: false)
        #expect(ws.substitute(doubleton: role, work: &work) == .substituted)
        let offBy = abs((-1.0).addingProduct(1.0 / 3, 3)) / 3
        #expect(offBy > 0)
        // 8 − fl(1/3): what the difference rounds away, by an exact two-sum, and p's own error.
        let p = 1.0 / 3
        let after = 8 - p
        let lost = abs((8 - after) - p)
        #expect(ws.ru[1] == after)
        #expect(ws.ruRounding[1] >= offBy + lost && ws.ruRounding[1] <= 1.01 * (offBy + lost), "\(ws.ruRounding[1])")
    }

    /// A stored zero of x_j in another row leaves that row's count and nothing else (kills:
    /// the loop over `storedZeros` dropped).
    @Test func aStoredZeroOfTheRemovedColumnLeavesTheCount() {
        // Column 0: rows 0 (1) and 1 (a stored 0); column 1: rows 0, 1, 2; column 2: rows 1, 2.
        let a = SparseCSC(
            rows: 3, cols: 3, colStart: [0, 2, 5, 7], rowIndex: [0, 1, 0, 1, 2, 1, 2], values: [1, 0, 1, 1, 1, 1, 1])
        let lp = CompiledLP(
            a: a, c: [1, 1, 1], c0: 0, sense: .minimize, xl: [0, 0, 0], xu: [9, 9, 9], rl: [4, -inf, 1], ru: [4, 7, inf],
            integerColumns: [])
        var ws = workspace(lp)
        #expect(ws.rowCount == [2, 3, 2])
        #expect(ws.doubletonEquations() == nil)
        #expect(!ws.columnActive[0] && ws.rowCount[1] == 2 && ws.rowCount[2] == 2)
        #expect(ws.ru[1] == 7 && row(ws, 1) == [1: 1, 2: 1])
        guard case .doubleton(_, _, _, let record)? = ws.steps.first else {
            Issue.record("no step")
            return
        }
        #expect(record.column.isEmpty)
    }

    /// The limit reads the columns that are still in the problem: the entry 1e12 of a column
    /// that has left refuses nothing (kills: the test of `columnActive` in the walk dropped).
    @Test func anEntryOfAColumnThatHasLeftIsNotInTheLimit() {
        let lp = denseLP(
            rows: [[1, 1, 0, 0], [1, 0, 1, 1e12], [0, 1, 1, 0], [0, 1, -1, 0]], rl: [4, -inf, 1, -inf],
            ru: [4, 9, inf, 9], c: [1, 1, 1, 0], xl: [0, 0, 0, 0], xu: [9, 9, 9, 0])
        var ws = workspace(lp)
        #expect(ws.fixedColumns() == nil)
        #expect(!ws.columnActive[3])
        #expect(ws.doubletonEquations() == nil)
        #expect(!ws.columnActive[0] && row(ws, 1) == [1: -1, 2: 1])
    }

    /// Where a cancellation ends: 4 units (2⁻⁵³ of the product) are dropped, 6 are an entry, which
    /// the 1e8 limit then refuses (kills: more units).
    @Test func fourUnitsAreACancellationAndSixAreNot() {
        func outcome(_ units: Double) -> (PresolveWorkspace.DoubletonOutcome?, PresolveWorkspace) {
            let lp = denseLP(
                rows: [[1, 1, 0], [1, 1 + units * (Double.ulpOfOne / 2), 1], [0, 1, 1]], rl: [4, -inf, 1],
                ru: [4, 9, inf], c: [1, 1, 1], xl: [0, 0, 0], xu: [9, 9, 9])
            var ws = workspace(lp)
            var work = 0
            guard let found = ws.doubleton(row: 0) else { return (nil, ws) }
            let result = ws.substitute(doubleton: found, work: &work)
            return (result, ws)
        }
        let four = outcome(4)
        #expect(four.0 == .substituted && row(four.1, 1) == [2: 1])
        #expect(outcome(6).0 == .refused(.coefficientRatio(row: 1)))
    }

    /// A row that x_j stores twice: both entries go into x_k's one entry and both leave the
    /// count (kills: the second entry planned from the row as it was).
    @Test func aRowTheRemovedColumnStoresTwiceIsRewrittenWhole() {
        // Column 0: row 0 (1), row 1 twice (2 and 3); column 1: rows 0, 1, 2, 3; column 2: 1, 2, 3.
        let a = SparseCSC(
            rows: 4, cols: 3, colStart: [0, 3, 7, 10], rowIndex: [0, 1, 1, 0, 1, 2, 3, 1, 2, 3],
            values: [1, 2, 3, 1, 1, 1, 1, 1, 1, -1])
        let lp = CompiledLP(
            a: a, c: [1, 1, 1], c0: 0, sense: .minimize, xl: [0, 0, 0], xu: [9, 9, 9], rl: [4, -inf, 1, -9],
            ru: [4, 30, inf, 9], integerColumns: [])
        var ws = workspace(lp)
        #expect(ws.doubletonEquations() == nil)
        // 5·x0 + x1 + x2 ≤ 30 with x0 = 4 − x1: −4·x1 + x2 ≤ 10.
        #expect(!ws.columnActive[0] && row(ws, 1) == [1: -4, 2: 1] && ws.ru[1] == 10 && ws.rowCount[1] == 2)
    }

    /// 200 models in tenths and hundredths with a chain of two doubletons: the model's own point
    /// stays a point of the reduced problem, comes back from the records, and keeps its
    /// objective, all to 1e-9; and the limit refuses none.
    @Test func aPointOfADecimalModelSurvivesAChain() {
        var generator = SeededGenerator(seed: 0x0D0B_1E70_0A03)
        var worst = 0.0
        var taken = 0
        var refused = 0
        func tenth(_ range: ClosedRange<Int>) -> Double {
            let value = Double(Int.random(in: range, using: &generator)) / 10
            return Bool.random(using: &generator) ? value : -value
        }
        for _ in 0..<200 {
            let point = (0..<5).map { _ in tenth(0...90) }
            var rows: [[Double]] = [[tenth(1...40), tenth(1...40), 0, 0, 0], [0, tenth(1...40), tenth(1...40), 0, 0]]
            for _ in 0..<3 { rows.append((0..<5).map { _ in tenth(1...40) }) }
            let sums = rows.map { zip($0, point).reduce(0) { $0 + $1.0 * $1.1 } }
            let lp = denseLP(
                rows: rows, rl: [sums[0], sums[1]] + [-inf, -inf, -inf],
                ru: [sums[0], sums[1]] + sums[2...].map { $0 }, c: (0..<5).map { _ in tenth(0...30) },
                xl: point.map { $0 - 5 }, xu: point.map { $0 + 5 })
            var ws = workspace(lp)
            for i in 0..<2 {
                guard let found = ws.doubleton(row: i) else { continue }
                var work = 0
                switch ws.substitute(doubleton: found, work: &work) {
                case .substituted: taken += 1
                case .refused: refused += 1
                case .infeasible(let reason): Issue.record("\(reason)")
                }
            }
            let pre = ws.assemble()
            let reduced = pre.columnOrigin.map { point[Int($0)] }
            let miss = pre.reduced.maxViolation(at: reduced)
            var full = point
            for step in ws.steps { if case .doubleton(_, let removed, _, _) = step { full[removed] = .nan } }
            let back = putBack(ws, into: full)
            let given = lp.maxViolation(at: back)
            worst = max(
                worst, max(miss.bounds, miss.rows, given.bounds), max(given.rows, abs(lp.objective(at: back) - pre.reduced.objective(at: reduced))))
        }
        print("review MPR-03.5: \(taken) substitutions in decimals, \(refused) refused, worst difference \(worst)")
        #expect(worst <= 1e-9 && refused == 0 && taken > 350, "\(worst) \(refused) \(taken)")
    }
}
