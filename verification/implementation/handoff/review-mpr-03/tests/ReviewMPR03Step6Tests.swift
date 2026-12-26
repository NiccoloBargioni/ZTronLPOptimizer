// Review of step MPR-03.6 (specification v0.2 §7.8: the primal postsolve of the doubleton
// equations and the rule in the pass of mode `.reduceMILP`), written by the step's reviewer
// on 2026-12-22. `ReviewMPR03Step6FindingTests`: one bare failing test per finding.
// `ReviewMPR03Step6ConfirmationTests`: what was checked and found sound and the group's own
// tests do not pin. Target: ZTronLPCoreTests.

import Foundation
import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

enum ReviewMPR03Step6Support {
    typealias Rules = Presolve.Options.Rules
    static let inf = Double.infinity

    static func reduced(_ lp: CompiledLP, _ rules: Rules = .milp) -> Presolve {
        Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
    }

    /// The optimum of the reduced problem (by the vertices and the integer values:
    /// `ReviewMPR01Support.optimum`), expanded; `nil` where it has none.
    static func answer(_ pre: Presolve) -> [Double]? {
        if case .infeasible = pre.outcome { return nil }
        if pre.reduced.n == 0 { return pre.expandPrimal([]) }
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else { return nil }
        return pre.expandPrimal(point)
    }

    /// The chain `x_t − r·x_{t+1} = d` for t = 0 ..< length, every x_t in [0, box] and
    /// continuous, `sign` the cost of x_0; and an integer z in [0, box] with cost −1 and
    /// `x_length + 2·z ≤ box + 6.5`.
    static func chain(ratio r: Double, shift d: Double, box: Double, length: Int, sign: Double) -> CompiledLP {
        let n = length + 2
        var rows: [[Double]] = []
        for t in 0..<length {
            var row = [Double](repeating: 0, count: n)
            row[t] = 1
            row[t + 1] = -r
            rows.append(row)
        }
        var last = [Double](repeating: 0, count: n)
        last[length] = 1
        last[length + 1] = 2
        rows.append(last)
        var c = [Double](repeating: 0, count: n)
        c[0] = sign
        c[length + 1] = -1
        return denseLP(
            rows: rows, rl: [Double](repeating: d, count: length) + [-inf],
            ru: [Double](repeating: d, count: length) + [box + 6.5], c: c, xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: box, count: n), integer: [Int32(length + 1)])
    }

    /// A point of `chain` that starts at `first` and takes `x_{t+1} = (x_t − d)/r`, z as
    /// large as the last row lets it.
    static func pointOfChain(from first: Double, ratio r: Double, shift d: Double, box: Double, length: Int) -> [Double] {
        var x = [first]
        for t in 0..<length { x.append((x[t] - d) / r) }
        x.append(((box + 6.5 - x[length]) / 2).rounded(.down))
        return x
    }

    /// `x + M·y = b`, x in [0, M] with cost −1 and continuous, y in [0, 10] whole;
    /// `y + z + 2.5·w ≤ 14.3`, z in [0, 9] whole, w in [0, 1], costs −1.
    static func capacity(_ size: Double, _ b: Double) -> CompiledLP {
        denseLP(
            rows: [[1, size, 0, 0], [0, 1, 1, 2.5]], rl: [b, -inf], ru: [b, 14.3], c: [-1, 0, -1, -1],
            xl: [0, 0, 0, 0], xu: [size, 10, 9, 1], integer: [1, 2])
    }

    /// `x + 2·y = 4`; row 1: `5 ≤ x + y + 3·z + Σ a_i·s_i ≤ 5 + slacks/2`; row 2:
    /// `x + 2·y + Σ s_i ≤ 4 + slacks`, which the substitution of x turns into `Σ s_i ≤ slacks`,
    /// a row that cannot bind. The s_i in [0, 1] have no cost.
    static func slacksOfOneRow(_ slacks: Int) -> CompiledLP {
        let n = 3 + slacks
        var entries: [(row: Int, col: Int, value: Double)] = [
            (0, 0, 1), (0, 1, 2), (1, 0, 1), (1, 1, 1), (1, 2, 3), (2, 0, 1), (2, 1, 2),
        ]
        for i in 0..<slacks {
            entries.append((1, 3 + i, 1 + Double(i) / 1024))
            entries.append((2, 3 + i, 1))
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: n, entries), c: [1, 1, 1] + [Double](repeating: 0, count: slacks),
            c0: 0, sense: .minimize, xl: [Double](repeating: 0, count: n),
            xu: [4, 2, 3] + [Double](repeating: 1, count: slacks), rl: [4, 5, -inf],
            ru: [4, 5 + Double(slacks) / 2, 4 + Double(slacks)], integerColumns: [2])
    }

    /// A small mixed model with one or two doubleton equations, seeded: 2 or 3 integer and 2
    /// or 3 continuous columns in small boxes, the pair in turn continuous and continuous,
    /// integer and continuous, integer and integer with a whole ratio, integer and integer
    /// with the ratio 3/2, entries of both signs; 2 to 4 other rows with most columns in
    /// them, so that P5 and P6 take little; feasible by a planted point.
    static func mixedDoubletonModel(_ seed: UInt64) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 99_991 &+ 0xD5E)
        let ni = g.integer(in: 2...3)
        let nc = g.integer(in: 2...3)
        let n = ni + nc
        var xl: [Double] = []
        var xu: [Double] = []
        var at: [Double] = []
        for j in 0..<n {
            let low = Double(g.integer(in: -2...1))
            let high = low + Double(g.integer(in: 2...4))
            xl.append(low)
            xu.append(high)
            at.append(j < ni ? Double(g.integer(in: Int(low)...Int(high))) : low + (high - low) * Double(g.integer(in: 0...8)) / 8)
        }
        let magnitudes: [Double] = [1, 2, 3, 0.5, 4, 1.5, 0.3, 7]
        func signed(_ value: Double) -> Double { g.chance(0.5) ? value : -value }
        func entry() -> Double { signed(magnitudes[g.integer(in: 0...7)]) }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        func activity(_ row: [Double]) -> Double { zip(row, at).reduce(0) { $0 + $1.0 * $1.1 } }
        for d in 0..<g.integer(in: 1...2) {
            var row = [Double](repeating: 0, count: n)
            switch (Int(seed) + d) % 4 {
            case 0:
                row[ni] = entry()
                row[ni + 1] = entry()
            case 1:
                row[g.integer(in: 0...(ni - 1))] = entry()
                row[ni + g.integer(in: 0...(nc - 1))] = entry()
            case 2:
                let scale = signed([1.0, 2, 3, 0.1][g.integer(in: 0...3)])
                row[0] = scale
                row[1] = scale * signed(Double(g.integer(in: 1...3)))
            default:
                row[0] = signed(2)
                row[1] = signed(3)
            }
            rows.append(row)
            rl.append(activity(row))
            ru.append(activity(row))
        }
        for _ in 0..<g.integer(in: 2...4) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<n where g.chance(0.8) { row[j] = entry() }
            rows.append(row)
            rl.append(g.chance(0.4) ? activity(row) - Double(g.integer(in: 0...4)) / 2 : -inf)
            ru.append(activity(row) + Double(g.integer(in: 0...4)) / 2)
        }
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: (0..<n).map { _ in Double(g.integer(in: -5...5)) }, xl: xl, xu: xu,
            sense: seed % 2 == 0 ? .minimize : .maximize, integer: (0..<ni).map { Int32($0) })
    }

    /// The text of a source file of ZTronLPCore/Model, its comment marks and line breaks
    /// folded into single spaces.
    static func source(_ name: String) throws -> String {
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(
            contentsOf: package.appendingPathComponent("Sources/ZTronLPCore/Model/\(name)"), encoding: .utf8)
        return text.split(separator: "\n").map { line in
            var rest = line.drop { $0 == " " }
            rest = rest.drop { $0 == "/" }
            return String(rest.drop { $0 == " " })
        }.joined(separator: " ")
    }
}

@Suite struct ReviewMPR03Step6FindingTests {
    typealias Support = ReviewMPR03Step6Support

    /// Finding 1 (critical): a chain of doubletons loses the optimum, silently. On
    /// `x_t − 10·x_{t+1} = −1`, t = 0 ... 19, every x in [0, 100], minimize x_0 (and −z), the
    /// point x_0 = 0, x_{t+1} = (x_t + 1)/10 holds every row to 3e-16 and has the objective
    /// −53. The rule substitutes 19 times; the last column stands for x_0 with the ratio
    /// 10^19, so one unit in its last place is about 10^2 of x_0. The reduced optimum comes back
    /// with x_0 = 77.2, the objective 24.2 and no violation: a search with
    /// `presolve: .reduce` answers `.optimal` with it. Without the member the optimum is −53.
    @Test func aChainOfDoubletonsKeepsTheOptimum() throws {
        for (length, sign) in [(15, 1.0), (20, 1), (20, -1), (30, 1)] {
            let lp = Support.chain(ratio: 10, shift: -1, box: 100, length: length, sign: sign)
            let known = Support.pointOfChain(
                from: sign > 0 ? 0 : 100, ratio: 10, shift: -1, box: 100, length: length)
            let violation = lp.maxViolation(at: known)
            try #require(violation.bounds == 0 && violation.rows <= 1e-14)
            let pre = Support.reduced(lp)
            let back = try #require(Support.answer(pre), "\(pre.outcome)")
            #expect(
                lp.objective(at: back) <= lp.objective(at: known) + 1e-6,
                "length \(length), sign \(sign): \(pre.statistics.fired(.doubletonEquations)) doubletons; the reduced optimum has the objective \(lp.objective(at: back)), a point of the model \(lp.objective(at: known))")
        }
    }

    /// Finding 2 (high): one doubleton with a large right-hand side brings its column back
    /// outside its bounds. `x + a·y = b` with x in [0, 1], y continuous: y takes over the end
    /// (b − 1)/a, rounded; x = b − a·y is then off its bound by up to about a unit in the last
    /// place of b (2.2e-7 to 3.1e-6 here, b from 7e9 to 1.2e11), beyond the feasibility tolerance of 1e-7 (the
    /// row itself, left in the problem, would hold to a relative 1e-16 with x on its bound).
    /// The search drops the point and ends `.numericalFailure`.
    @Test func aLargeRightHandSideKeepsTheRemovedColumnInsideItsBounds() throws {
        var outside: [String] = []
        var fired = 0
        for a in [3e6, 7e6, 1.1e7, 3e7] {
            for top in [1000.125, 2345.5, 4000.875] {
                for sign in [1.0, -1] {
                    let b = a * top
                    let lp = denseLP(
                        rows: [[1, a, 0, 0], [0, 1, 1, 2.5], [0, 0, 2, 3]], rl: [b, -.infinity, 1],
                        ru: [b, top + 7.7, 12.5], c: [sign, 0, -1, -1], xl: [0, 0, 0, 0], xu: [1, 2 * top + 5, 9, 1],
                        integer: [2])
                    let pre = Support.reduced(lp)
                    fired += pre.statistics.fired(.doubletonEquations)
                    let back = try #require(Support.answer(pre), "\(pre.outcome)")
                    let off = max(-back[0], back[0] - 1)
                    if off > 1e-7 { outside.append("a \(a), b \(b), cost \(sign): x = \(back[0])") }
                }
            }
        }
        try #require(fired > 0)
        print("review MPR-03.6: large right-hand sides, the rule fired on \(fired) of 24, outside \(outside.count)")
        #expect(outside.isEmpty, "\(outside.count) of 24 outside by more than 1e-7: \(outside)")
    }

    /// Finding 3 (high): the end an integer partner takes over is snapped by 1e-9 of ITS
    /// value, whatever that is worth to the removed column. `x + 1e8·y = 4e8 + 0.25` with x in
    /// [0, 1e8]: y = 3 asks x = 1e8 + 0.25, so y = 4 is the only point; the end 3.0000000025
    /// is read as 3, the reduced problem gains y = 3, and its optimum comes back with x above
    /// its bound by 0.25 (by 2 at 1e9). The search ends `.numericalFailure` where it finds
    /// the optimum with every column kept.
    @Test func theSnapOfAnIntegerPartnersEndIsWorthNoMoreThanTheTolerance() throws {
        for (size, b) in [(1e6, 9e6 + 0.005), (1e8, 4e8 + 0.25), (1e9, 4e9 + 2)] {
            let lp = Support.capacity(size, b)
            let pre = Support.reduced(lp)
            try #require(pre.statistics.fired(.doubletonEquations) == 1)
            let back = try #require(Support.answer(pre), "\(pre.outcome)")
            let off = lp.maxViolation(at: back).bounds
            #expect(off <= 1e-7, "size \(size): x = \(back[0]), y = \(back[1]), outside its bound by \(off)")
        }
    }

    /// Finding 4 (medium): every slack that P5 takes from a rewritten row records the whole
    /// row again. 400 slacks of one row: 161,200 entries kept for a model of 807 stored
    /// entries, n² entries of 12 bytes for n slacks (4.8 GB for 20,000). One copy of the row
    /// would do, since the row does not change between them.
    @Test func theRowsKeptForThePostsolveStayWithinTheSizeOfTheModel() {
        let lp = Support.slacksOfOneRow(400)
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(ws.runPasses(stop: { false }) == nil)
        #expect(
            ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.slackColumns) >= 400,
            "\(ws.statistics)")
        // The entries that take memory: rows that share one buffer are counted once.
        var buffers: Set<UInt> = []
        var kept = 0
        for row in ws.rowsAsRecorded.values {
            let address = row.values.withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) }
            if buffers.insert(address).inserted { kept += row.values.count }
        }
        #expect(kept <= 4 * lp.a.nnz, "\(kept) entries in \(ws.rowsAsRecorded.count) rows, the model has \(lp.a.nnz)")
    }

    /// Finding 5 (medium): sentences that the rule in the pass makes false.
    @Test func noSentenceSaysThatTheRuleIsNotBuilt() throws {
        let presolve = try Support.source("Presolve.swift")
        let unbuilt = presolve.contains("doubleton equations have their members in `Options.Rules` and no rule behind them yet")
        #expect(!unbuilt, "the header of Presolve.swift")
        let reserved = presolve.contains("Doubleton equations (reserved)")
        #expect(!reserved, "the member `.doubletonEquations`")
        let sameSteps = presolve.contains(
            "removes rows and columns by the same forms of the rules as a run in mode `.full`, and records the same steps")
        #expect(!sameSteps, "the mode `.reduceMILP`")
        let singletons = try Support.source("PresolveRules+FreeColumnSingletons.swift")
        let notBuilt = singletons.contains("(Doubleton equations are mode `.reduceMILP` and not built.)")
        #expect(!notBuilt, "the header of PresolveRules+FreeColumnSingletons.swift")
    }

    /// Finding 6 (low): the comments of the two public ray maps list the removed columns that
    /// move (P5, P6, P8) and say "0 elsewhere"; the partner of a doubleton moves too.
    @Test func theCommentsOfTheRayMapsNameTheDoubletons() throws {
        let text = try Support.source("Presolve.swift")
        for (start, end) in [
            ("Maps a primal ray of the reduced problem", "public func expandPrimalRay"),
            ("The ray of the problem as given along the column", "public func unboundedColumnRay"),
        ] {
            let from = try #require(text.range(of: start))
            let to = try #require(text.range(of: end, range: from.upperBound..<text.endIndex))
            let named = text[from.lowerBound..<to.lowerBound].lowercased().contains("doubleton")
            #expect(named, "\(end)")
        }
    }
}

@Suite struct ReviewMPR03Step6ConfirmationTests {
    typealias Support = ReviewMPR03Step6Support
    typealias Rules = Presolve.Options.Rules

    /// 50 small mixed models that hold doubleton equations of every kind: under `Rules.milp`
    /// and under the rule alone the reduced optimum, expanded, is the model's to 1e-9, holds
    /// the model to 1e-9 and is whole on the integer columns. (The family with up to
    /// four integer columns, 400 models, in the search with `.reduce` and with `.boundsOnly`:
    /// the review's report.)
    @Test func theReducedOptimumIsTheModelsOnMixedModelsWithDoubletons() {
        var fired = 0
        var firedAlone = 0
        for seed in 0..<UInt64(50) {
            let lp = Support.mixedDoubletonModel(seed)
            let whole = Support.reduced(lp)
            let alone = Support.reduced(lp, .doubletonEquations)
            if whole.statistics.fired(.doubletonEquations) > 0 { fired += 1 }
            if alone.statistics.fired(.doubletonEquations) > 0 { firedAlone += 1 }
            for pre in [whole, alone] {
                if let what = ReviewMPR01Support.disagreement(lp, pre, tolerance: 1e-9) {
                    Issue.record("seed \(seed): \(what)")
                }
            }
        }
        #expect(fired >= 12 && firedAlone >= 30, "the rule fires on \(fired) and, alone, on \(firedAlone)")
    }

    /// The ray through an integral pair: `x0 = 6 − 3·x1` moves by −3 for each unit of x1.
    /// (Kills the mutant that turns the sign in `doubletonRay`'s integral branch.)
    @Test func theRayOfAnIntegralPairKeepsTheEquation() throws {
        let lp = PresolveMILPTests.pairModel(1, 3, 6, integer: [0, 1], box0: (-.infinity, 10), box1: (0, .infinity))
        let pre = Support.reduced(lp, .doubletonEquations)
        try #require(pre.columnOrigin == [1])
        #expect(pre.expandPrimalRay([1]) == [-3, 1])
        #expect(pre.expandPrimal([4]) == [-6, 4])
    }

    /// A row recorded for a slack after a fixed column left it: the fixed column's product is
    /// in the row's bounds and not in the sum. `x0 + 2·x1 = 4`, `x0 + x2 + s + 3·w = 13` with
    /// w fixed at 1. (Kills the mutant that sums a recorded row over all its columns.)
    @Test func aRecordedRowIsSummedOverTheColumnsItHadThen() {
        let lp = denseLP(
            rows: [[1, 2, 0, 0, 0], [1, 0, 1, 1, 3], [0, 1, 1, 0, 0]], rl: [4, 13, -.infinity], ru: [4, 13, 8],
            c: [0, 0, 0, 0, 0], xl: [0, 0, 0, 0, 1], xu: [2, 5, 10, 5, 1])
        var ws = PresolveMILPTests.doubletonWorkspace(lp)
        #expect(ws.fixedColumns() == nil)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.slackColumns() == nil)
        #expect(ws.statistics.fired(.doubletonEquations) == 1 && ws.statistics.fired(.slackColumns) == 1)
        #expect(ws.rowsAsRecorded.count == 1)
        let back = ws.assemble().expandPrimal([1.5, 5])
        #expect(back == [1, 1.5, 5, 4, 1], "\(back)")
        let violation = lp.maxViolation(at: back)
        #expect(violation.bounds == 0 && violation.rows == 0)
    }

    /// A column that improves forever and is the partner of a removed column: the ray of the
    /// problem as given moves both, and passes the ray check. min −x0, `x0 − 2·x1 = 3`.
    @Test func theRayOfAnUnboundedPartnerMovesTheRemovedColumn() throws {
        let lp = denseLP(
            rows: [[1, -2]], rl: [3], ru: [3], c: [-1, 0], xl: [0, 0], xu: [.infinity, .infinity])
        let pre = Support.reduced(lp, [.doubletonEquations, .emptyColumns])
        try #require(pre.statistics.fired(.doubletonEquations) == 1)
        let ray = try #require(pre.unboundedColumnRay())
        #expect(ray == [2, 1], "\(ray)")
        #expect(lp.rayCheck(ray) == nil)
    }

    /// The pass loop ends by itself with the rule in it: ten times the pass limit changes no
    /// bit of the result on 200 mixed models. (Each firing removes a column, so the rule can
    /// ask for no more passes than the model has columns.)
    @Test func thePassesEndBeforeTheirLimitWithTheRule() {
        var fired = 0
        for seed in 0..<UInt64(200) {
            let lp = seed % 2 == 0 ? Support.mixedDoubletonModel(seed) : ReviewMPR01Support.mixedModel(seed)
            let usual = Support.reduced(lp)
            let more = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp, maxPasses: 200))
            fired += usual.statistics.fired(.doubletonEquations)
            #expect(PresolveMILPTests.sameBits(usual, more), "seed \(seed)")
        }
        #expect(fired > 0)
    }

    /// The probing that the rule takes away on the mixed models of `ReviewPRB01Tests`,
    /// derived again without the replication of the substitutions: every edge probing drew
    /// without the rule, on a model where it draws none with it, holds at EVERY point of the
    /// reduced problem's box, expanded, its rows not even asked. So the box and the
    /// substitutions say what the edge said, and nothing the search could use is lost.
    @Test func everyEdgeLostToTheRuleHoldsOnTheReducedBox() {
        var lost = 0
        var edges = 0
        var points = 0
        var byEquations = 0
        for seed in 0..<UInt64(150) {
            let lp = ReviewPRB01Support.model(seed)
            let without = Rules.milp.subtracting(.doubletonEquations)
            guard Support.reduced(lp, without.union(.probing)).statistics.fired(.probing) > 0,
                Support.reduced(lp, Rules.milp.union(.probing)).statistics.fired(.probing) == 0
            else { continue }
            lost += 1
            var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: without))
            _ = ws.runPasses(stop: { false })
            let found = PresolveMILPTests.MixedProbing.found(ws).edges
            edges += found.count
            for edge in found where Self.equationsExclude(edge, in: ws) { byEquations += 1 }
            let pre = Support.reduced(lp)
            let r = pre.reduced
            let mask = r.integerMask()
            // The values of each reduced column: whole ones, or the two ends (0 for none).
            let values: [[Double]] = (0..<r.n).map { k in
                if mask[k] { return Array(stride(from: r.xl[k], through: r.xu[k], by: 1)) }
                return [r.xl[k].isFinite ? r.xl[k] : 0, r.xu[k].isFinite ? r.xu[k] : 0]
            }
            var digit = [Int](repeating: 0, count: r.n)
            while true {
                let x = pre.expandPrimal((0..<r.n).map { values[$0][digit[$0]] })
                points += 1
                func isOne(_ literal: Literal) -> Bool {
                    let v = x[Int(literal.column)]
                    return (literal.complemented ? 1 - v : v) > 0.5
                }
                for edge in found where isOne(edge.0) && isOne(edge.1) {
                    Issue.record("seed \(seed): the edge \(edge) fails at \(x)")
                }
                var k = r.n - 1
                while k >= 0 && digit[k] == values[k].count - 1 {
                    digit[k] = 0
                    k -= 1
                }
                if k < 0 { break }
                digit[k] += 1
            }
        }
        print("review MPR-03.6: \(lost) models lose their probing, \(edges) edges, \(points) points of the reduced boxes; \(byEquations) edges by the two-column equations alone")
        #expect(lost > 0 && edges > 0)
        #expect(Double(byEquations) >= 0.8 * Double(edges), "\(byEquations) of \(edges)")
    }

    /// Whether the equations of `ws` that have two active columns, both binary, exclude by
    /// themselves that both literals of `edge` are 1: every 0/1 assignment of the columns
    /// tied to the edge's by such equations is tried (at most 2^12).
    static func equationsExclude(_ edge: (Literal, Literal), in ws: PresolveWorkspace) -> Bool {
        var equations: [(columns: [Int], values: [Double], rhs: Double)] = []
        for i in 0..<ws.lp.m where ws.rowActive[i] && ws.rowCount[i] == 2 && ws.rl[i] == ws.ru[i] {
            let entries = ws.entries(ofRow: i).filter { ws.columnActive[Int($0.column)] }
            equations.append((entries.map { Int($0.column) }, entries.map(\.value), ws.rl[i]))
        }
        func binary(_ j: Int) -> Bool { ws.isInteger[j] && ws.xl[j] == 0 && ws.xu[j] == 1 }
        equations = equations.filter { $0.columns.allSatisfy(binary) }
        var tied = [Int(edge.0.column), Int(edge.1.column)]
        var grew = true
        while grew {
            grew = false
            for equation in equations where equation.columns.contains(where: tied.contains) {
                for j in equation.columns where !tied.contains(j) {
                    tied.append(j)
                    grew = true
                }
            }
        }
        guard tied.count <= 12 else { return false }
        for bits in 0..<(1 << tied.count) {
            func value(_ j: Int) -> Double { tied.firstIndex(of: j).map { Double(bits >> $0 & 1) } ?? 0 }
            func isOne(_ literal: Literal) -> Bool {
                value(Int(literal.column)) == (literal.complemented ? 0 : 1)
            }
            guard isOne(edge.0), isOne(edge.1) else { continue }
            let holds = equations.allSatisfy { equation in
                guard tied.contains(equation.columns[0]) else { return true }
                let sum = zip(equation.columns, equation.values).reduce(0) { $0 + $1.1 * value($1.0) }
                return abs(sum - equation.rhs) <= 1e-9
            }
            if holds { return false }
        }
        return true
    }
}
