// Rows that leave the problem because the bounds of their columns imply them (rule P2) or
// because they are such a bound (rule 2), read over where those columns come back: rule P6
// can take a column of the row afterwards, whose bounds its equation implies only to within
// the tolerance. The repair of `aRowThatHeldOverABoundStillHoldsWhereRuleP6LeavesTheBound`
// (`PresolveGrowthRepairFindingTests`); the proofs are in `verification/lean/RemovedRows.lean`.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite struct RemovedRowsHoldTests {
    struct Model: Sendable, CustomStringConvertible {
        let name: String
        let lp: CompiledLP
        var description: String { name }
    }

    static let inf = Double.infinity
    /// What x_0 can be above its upper bound, or below its lower one, in most models here.
    static let e = 9.9e-8

    /// Models in which a column that rule P6 took comes back up to `e` outside a bound that a
    /// removed row with an entry of 1000 or 2000 rested on.
    static let defects: [Model] = [
        // x_0 leaves with x_0 − x_1 = ±e.
        Model(name: "P2, the upper side", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [e, -inf], ru: [e, 0.5], c: [-0.5, -0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])),
        Model(name: "P2, the lower side", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [-e, 999.5], ru: [-e, inf], c: [0.5, 0.5, 1],
            xl: [0, 0, 0.9995], xu: [1, 1, 5])),
        Model(name: "P2, a negative entry", lp: denseLP(
            rows: [[1, -1, 0], [-1000, 0, 1000]], rl: [-e, -inf], ru: [-e, 999.5], c: [0.5, 0.5, -1],
            xl: [0, 0, 0], xu: [1, 1, 0.9995])),
        Model(name: "rule 2, the row makes the bound", lp: denseLP(
            rows: [[1, -1], [1000, 0]], rl: [e, -inf], ru: [e, 1000], c: [-0.5, -0.5], xl: [0, 0], xu: [5, 1])),
        Model(name: "rule 2, a bound the column has", lp: denseLP(
            rows: [[1, -1], [1000, 0]], rl: [e, -inf], ru: [e, 1000], c: [-0.5, -0.5], xl: [0, 0], xu: [1, 1])),
        Model(name: "rule 2, the lower side through a negative entry", lp: denseLP(
            rows: [[1, -1], [-1000, 0]], rl: [-e, -inf], ru: [-e, -1000], c: [0.5, 0.5], xl: [0, 1], xu: [5, 5])),
        // The upper side of the second row is relaxed first; x_0 leaves with −2·x_0 + x_3.
        Model(name: "a side that P2 relaxed, the row then redundant", lp: denseLP(
            rows: [[-2, 0, 0, 1], [-1000, 1000, -1000, -1000], [0, 1, 0, 0]],
            rl: [-6.999999901, -3999.999901, 1.00000003], ru: [-6.999999901, 9000, 3], c: [0.5, 0, 0.5, 1],
            xl: [1, 1, -2, -5], xu: [4, 3, 0, 1])),
        // x_2 leaves with x_0 − 2·x_2 = 3 − 3e-8, then x_0 with x_0 − 2·x_3 = 3.
        Model(name: "a side that P2 relaxed, the row then of one column", lp: denseLP(
            rows: [[1, 0, -2, 0], [1, 0, 0, -2], [0, 1000, 2000, 0]], rl: [2.99999997, 3, -7999.999901],
            ru: [2.99999997, 3, -1000], c: [-0.5, -0.5, -0.5, -1], xl: [-3, -2, -3, -1], xu: [3, -1, 0, 0])),
        // Rule P7 merges the fourth row into the third, which is within the tolerance of its own.
        Model(name: "a row that a thousand times larger one was merged into", lp: denseLP(
            rows: [[1, 0, -2, 0], [1, 0, 0, -2], [0, 1, 2, 0], [0, 1000, 2000, 0], [0, 1, 0, 0]],
            rl: [2.99999997, 3, -inf, -inf, -inf], ru: [2.99999997, 3, -0.5, -1000, -1], c: [-0.5, -0.5, -0.5, -1],
            xl: [-3, -2, -3, -1], xu: [3, 0, 0, 0])),
        // Rule P5 takes x_3 out of 2000·x_1 + x_3 = 0 and leaves −6000 ≤ 2000·x_1 ≤ 0.
        Model(name: "rule 2 after rule P5", lp: denseLP(
            rows: [[1, -2, 0, 0], [1, 0, -2, 0], [0, 2000, 0, 1]], rl: [2.99999997, 3, 0], ru: [2.99999997, 3, 0],
            c: [-0.5, -0.5, -1, 0], xl: [-3, -3, -1, 0], xu: [3, 0, 0, 6000])),
    ]

    /// The optimum of what `pre` leaves of a model, put back.
    static func optimumPutBack(_ pre: Presolve) -> [Double]? {
        if pre.reduced.n == 0 { return pre.expandPrimal([]) }
        guard case .optimal(_, let point) = ReviewMPR01Support.optimum(of: pre.reduced) else { return nil }
        return pre.expandPrimal(point)
    }

    /// What a point misses of the model, a bound or a row.
    static func missed(_ lp: CompiledLP, at x: [Double]) -> Double {
        let violation = lp.maxViolation(at: x)
        return max(violation.bounds, violation.rows)
    }

    /// The defect, by the rule that removed the row: the first run of the passes hands back an
    /// optimum that misses a row or a slack's bound by 3e-5 to 1e-4, the check at the end of
    /// the run sees it, and what `Presolve.run` returns has the model's optimum within the
    /// tolerance of every row.
    @Test(arguments: defects) func everyRemovedRowHoldsAtTheOptimum(model: Model) throws {
        let lp = model.lp
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(first.runPasses(stop: { false }) == nil)
        let alone = try #require(Self.optimumPutBack(first.assemble()))
        #expect(Self.missed(lp, at: alone) > 1e-5, "the first run does not show the defect: \(first.steps)")
        #expect(!first.impliedFreePromisesHold())

        let back = try #require(Self.optimumPutBack(Presolve.run(lp)))
        #expect(Self.missed(lp, at: back) <= 1.001e-7, "\(lp.maxViolation(at: back)) at \(back)")
        guard case .optimal(let objective, _) = ReviewMPR01Support.optimum(of: lp) else {
            Issue.record("the model has no optimum")
            return
        }
        #expect(abs(lp.internalObjective(at: back) - objective) <= 1.001e-7, "\(lp.internalObjective(at: back)), \(objective)")
    }

    /// The same column comes back `e` outside its bound, or by a rounding, or inside its bounds
    /// after all, and the removed row holds.
    static let healthy: [Model] = [
        // 0.100099 of the row is left where x_0 comes back.
        Model(name: "P2, a row with room for it", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [e, -inf], ru: [e, 0.6], c: [-0.5, -0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])),
        // No room, and what the row is missed by is what x_0 is out by: within the tolerance.
        Model(name: "P2, a row with entries of 1", lp: denseLP(
            rows: [[1, -1, 0], [1, 0, 1]], rl: [e, -inf], ru: [e, 0.0005], c: [-0.5, -0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])),
        // x_0 comes back above its upper bound, and the row leans on the lower one.
        Model(name: "P2, the side that x_0 is not pushed at", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [e, 999.5], ru: [e, inf], c: [-0.5, -0.5, 1],
            xl: [0, 0, 0.9995], xu: [1, 1, 5])),
        Model(name: "rule 2, an entry of 1", lp: denseLP(
            rows: [[1, -1], [1, 0]], rl: [e, -inf], ru: [e, 1], c: [-0.5, -0.5], xl: [0, 0], xu: [5, 1])),
        Model(name: "rule 2, a row with room for it", lp: denseLP(
            rows: [[1, -1], [1000, 0]], rl: [e, -inf], ru: [e, 1001], c: [-0.5, -0.5], xl: [0, 0], xu: [1, 1])),
        // x_1 leaves after x_0 and at 0, by its cost: x_0 comes back at 9.9e-8. Over the box
        // [0, 1] that x_1 had it could be 1 + 9.9e-8 (`the_value_it_left_with`).
        Model(name: "P2, the column behind it left empty at its other bound", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [e, -inf], ru: [e, 0.5], c: [0.5, 0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])),
        // The same, x_1 dominated: x_1 − x_3 ≤ 0.5 lets it fall.
        Model(name: "P2, the column behind it left dominated at its other bound", lp: denseLP(
            rows: [[1, -1, 0, 0], [1000, 0, 1000, 0], [0, 1, 0, -1]], rl: [e, -inf, -inf], ru: [e, 0.5, 0.5],
            c: [0.5, 0.5, -1, 1], xl: [0, 0, -5, 0], xu: [1, 1, -0.9995, 1])),
        // The same, x_1 forced: x_3 ≥ 1 leaves x_1 + x_3 ≤ 1 one point, x_1 = 0.
        Model(name: "P2, the column behind it was forced to its other bound", lp: denseLP(
            rows: [[1, -1, 0, 0], [1000, 0, 1000, 0], [0, 1, 0, 1], [0, 0, 0, 1]], rl: [e, -inf, -inf, 1],
            ru: [e, 0.5, 1, inf], c: [-0.5, -0.5, -1, -2], xl: [0, 0, -5, 0], xu: [1, 1, -0.9995, 2])),
        // The bounds are implied exactly: nothing comes back outside anything.
        Model(name: "P2, a bound that is implied exactly", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [0, -inf], ru: [0, 0.5], c: [-0.5, -0.5, -1],
            xl: [0, 0, -5], xu: [1, 1, -0.9995])),
        // Terms of 3e11, one unit in whose last place is 6e-5: x_0 is out by the rounding of
        // the bound (6e-8), and the row by the rounding of its own terms.
        Model(name: "P2, the rounding of large terms", lp: denseLP(
            rows: [[1, -1, 0], [1000, 0, 1000]], rl: [0.1, -inf], ru: [0.1, 1000 * (3e8 + 7.8) + 1000],
            c: [-0.5, -0.5, -1], xl: [3e8, 3e8, 0], xu: [3e8 + 7.8, 3e8 + 7.7, 1])),
    ]

    /// The healthy case: the row is still removed, x_0 still leaves with its equation, and the
    /// first run is the result.
    @Test(arguments: healthy) func aRowThatStillHoldsIsRemovedAndItsColumnLeaves(model: Model) throws {
        let lp = model.lp
        var first = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(first.runPasses(stop: { false }) == nil)
        #expect(first.impliedFreePromisesHold())
        let pre = Presolve.run(lp)
        #expect("\(pre.steps)" == "\(first.assemble().steps)")
        let rowsRemoved = pre.statistics.fired(.redundantRows) + pre.statistics.fired(.singletonRows)
        #expect(rowsRemoved >= 1 && pre.statistics.fired(.freeColumnSingletons) == 1, "\(pre.steps)")
        let back = try #require(Self.optimumPutBack(pre))
        #expect(Self.missed(lp, at: back) <= max(1.001e-7, 4 * (1000 * abs(back[0])).ulp), "\(back)")
    }

    // MARK: A row that stands for a larger one, without rule P6

    /// `x + y ≤ 2.5`, `1000x + 1000y ≤ side`, `x − y ≥ −0.5`, `x ≤ 1`: maximize x + y over x in
    /// [0, 2], y in [0, 1]. Rule P7 merges the first two rows while x can still be 2.
    static func merged(side: Double) -> CompiledLP {
        denseLP(
            rows: [[1, 1], [1000, 1000], [1, -1], [1, 0]], rl: [-inf, -inf, -0.5, -inf], ru: [2.5, side, inf, 1],
            c: [-1, -1], xl: [0, 0], xu: [2, 1])
    }

    /// With `side = 1999.999901` the merged row is x + y ≤ 1.999999901, short of the largest
    /// x + y by 9.9e-8: within the tolerance of that row, and the row it stands for would be
    /// missed by 9.9e-5 (`the_kept_rows_tolerance_is_not_enough`). It stays.
    @Test func aRowIsNotRemovedWhereTheLargerOneItStandsForWouldBeMissed() throws {
        let lp = Self.merged(side: 1999.999901)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.duplicateRows) == 1, "\(pre.steps)")
        let back = try #require(Self.optimumPutBack(pre))
        #expect(Self.missed(lp, at: back) <= 1e-9, "\(lp.maxViolation(at: back)) at \(back)")
        #expect(abs(back[0] + back[1] - 1.999999901) <= 1e-9, "\(back)")
    }

    /// With `side = 2000` the larger row holds at every point of the box: both leave.
    @Test func aRowThatStandsForALargerOneIsRemovedWhereBothHold() throws {
        let lp = Self.merged(side: 2000)
        let pre = Presolve.run(lp)
        #expect(pre.statistics.fired(.duplicateRows) == 1 && pre.statistics.fired(.redundantRows) >= 1, "\(pre.steps)")
        #expect(pre.reduced.m == 0)
        let back = try #require(Self.optimumPutBack(pre))
        #expect(back == [1, 1])
    }

    /// Two merges, one behind the other. `x + y + z ≤ 3.5`, `x + y ≤ 2.5`,
    /// `1000x + 1000y ≤ 1999.999901`, `z ≥ 1`, `x + z ≤ 2`, `x − y ≥ −0.5`: the third row is
    /// merged into the second in the first pass, the second into the first when z has left,
    /// and x ≤ 1 comes after that. The first row stands for the third through the second
    /// (`copy_of_a_copy`), is short by 9.9e-8 and stays.
    @Test func aRowStandsForALargerOneBehindTwoMerges() throws {
        let inf = Self.inf
        let lp = denseLP(
            rows: [[1, 1, 1], [1, 1, 0], [1000, 1000, 0], [0, 0, 1], [1, 0, 1], [1, -1, 0]],
            rl: [-inf, -inf, -inf, 1, -inf, -0.5], ru: [3.5, 2.5, 1999.999901, inf, 2, inf], c: [-1, -1, -1],
            xl: [0, 0, 0], xu: [2, 1, 1])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        #expect(workspace.runPasses(stop: { false }) == nil)
        #expect(workspace.rowActive == [true, false, false, false, false, true], "\(workspace.steps)")
        #expect(workspace.largestMultiple == [0: 1000, 1: 1000], "\(workspace.largestMultiple)")
        let back = try #require(Self.optimumPutBack(Presolve.run(lp)))
        #expect(Self.missed(lp, at: back) <= 1e-9, "\(lp.maxViolation(at: back)) at \(back)")
        #expect(abs(back[0] + back[1] - 1.999999901) <= 1e-9 && back[2] == 1, "\(back)")
    }

    /// `x + y ≥ 1.50000006` and `x + y ≤ 1.5`, whose ends cross by 6e-8. Rule P7 moves the
    /// second one's end by that much, and the end of what it stands for by |λ| times as much:
    /// with a row a thousand times as large behind it both rows stay. Behind the row that is
    /// kept such a row changes nothing, because the end it gave stays where it is.
    @Test(arguments: [(nil, true), (0, true), (1, false)] as [(Int?, Bool)])
    func aCrossedEndIsMovedInTheUnitsOfTheRowsThatMove(standsForALargerOne: Int?, merged: Bool) {
        let inf = Self.inf
        let lp = denseLP(rows: [[1, 1], [1, 1]], rl: [1.50000006, -inf], ru: [inf, 1.5], c: [1, 1], xl: [0, 0], xu: [2, 1])
        var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full)
        if let row = standsForALargerOne { workspace.largestMultiple[row] = 1000 }
        #expect(workspace.duplicateRows() == nil)
        #expect(workspace.rowActive == [true, !merged], "\(workspace.steps)")
        #expect(workspace.rl[0] == 1.50000006 && workspace.ru[0] == (merged ? 1.50000006 : inf))
    }

    // MARK: A family

    /// Small models whose numbers nearly meet: one or two links x_a = r·x_b + d that imply an
    /// end of x_a to within 9.9e-8, two to four rows that hold at a corner of the box or miss
    /// it by a hair, a third of them of one column, entries of 1, 10 or 1000, and multiples of
    /// them. Before the repair the default LP presolve handed back a vertex outside a removed
    /// row of one column in 39 of the first 3,000, and outside one that rule P2 removed in 30,
    /// by up to 0.099; with free columns only, in none.
    static func nearlyMeeting(_ seed: UInt64) -> CompiledLP {
        var g = SeededGenerator(seed: seed &* 7919 &+ 0x0420)
        let n = g.integer(in: 3...5)
        var xl = [Double](), xu = [Double]()
        for _ in 0..<n {
            let l = Double(g.integer(in: -3...1))
            xl.append(l)
            xu.append(l + Double(g.integer(in: 1...3)))
        }
        var rows = [[Double]](), rl = [Double](), ru = [Double]()
        let offsets = [0, 0, 3e-8, 9.9e-8, -3e-8, -9.9e-8]
        func offset() -> Double { offsets[g.integer(in: 0...5)] }
        for _ in 0..<g.integer(in: 1...2) {
            let a = g.integer(in: 0...(n - 1)), b = (a + g.integer(in: 1...(n - 1))) % n
            let r = [1.0, 1, -1, 2, 0.5][g.integer(in: 0...4)]
            let (least, most) = r > 0 ? (r * xl[b], r * xu[b]) : (r * xu[b], r * xl[b])
            let atUpper = g.chance(0.5)
            let d = (atUpper ? xu[a] - most : xl[a] - least) + offset()
            // The other end of x_a is moved out of the way.
            if atUpper { xl[a] = min(xl[a], (least + d).rounded(.down)) } else { xu[a] = max(xu[a], (most + d).rounded(.up)) }
            var row = [Double](repeating: 0, count: n)
            (row[a], row[b]) = (1, -r)
            rows.append(row)
            rl.append(d)
            ru.append(d)
        }
        for _ in 0..<g.integer(in: 2...4) {
            let s = [1.0, 1, 10, 1000, 1000][g.integer(in: 0...4)]
            var row = [Double](repeating: 0, count: n)
            if g.chance(0.35) {
                row[g.integer(in: 0...(n - 1))] = g.chance(0.5) ? s : -s
            } else {
                for j in 0..<n where g.chance(0.6) { row[j] = s * (g.chance(0.5) ? 1 : -1) * (g.chance(0.8) ? 1 : 2) }
                if row.allSatisfy({ $0 == 0 }) { row[0] = s }
            }
            var least = 0.0, most = 0.0
            for j in 0..<n where row[j] != 0 {
                least += row[j] > 0 ? row[j] * xl[j] : row[j] * xu[j]
                most += row[j] > 0 ? row[j] * xu[j] : row[j] * xl[j]
            }
            func inside() -> Double { g.chance(0.6) ? 0 : g.chance(0.5) ? s * offset() : s * Double(g.integer(in: 0...1)) }
            let upper = g.chance(0.6), both = g.chance(0.25)
            rows.append(row)
            rl.append(!upper || both ? least + inside() : -inf)
            ru.append(upper || both ? most - inside() : inf)
            if g.chance(0.25) {
                let t = [1000.0, 0.001, -1000, 1][g.integer(in: 0...3)]
                rows.append(row.map { $0 * t })
                let (p, q) = (rl.last! * t, ru.last! * t)
                rl.append(min(p, q))
                ru.append(max(p, q))
            }
        }
        let c = (0..<n).map { _ in [-1.0, -0.5, 0, 0.5, 1][g.integer(in: 0...4)] }
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu)
    }

    #if DEBUG
    static let familySize: UInt64 = 600
    #else
    static let familySize: UInt64 = 3000
    #endif

    /// No vertex of a reduced problem, the optimum of its own costs and of two others, comes
    /// back outside a row or a bound of its model by more than the tolerance; and the rule is
    /// at work in the family.
    @Test func noVertexOfAReducedProblemMissesARemovedRow() {
        var points = 0, taken = 0, again = 0
        for seed in 0..<Self.familySize {
            let lp = Self.nearlyMeeting(seed)
            guard (0..<lp.m).allSatisfy({ lp.rl[$0] <= lp.ru[$0] }) else { continue }
            var first = PresolveWorkspace(lp, tolerances: .default, mode: .full)
            if first.runPasses(stop: { false }) == nil, !first.impliedFreePromisesHold() { again += 1 }
            let pre = Presolve.run(lp)
            guard pre.outcome == .reduced || pre.outcome == .solved, pre.reduced.n <= 4 else { continue }
            taken += pre.statistics.fired(.freeColumnSingletons)
            var g = SeededGenerator(seed: seed &+ 99)
            for round in 0..<(pre.reduced.n == 0 ? 1 : 3) {
                let r = pre.reduced
                let c = round == 0 ? r.c : (0..<r.n).map { _ in Double(g.integer(in: -4...4)) + 0.25 }
                let costed = CompiledLP(
                    a: r.a, c: c, c0: 0, sense: .minimize, xl: r.xl, xu: r.xu, rl: r.rl, ru: r.ru, integerColumns: [])
                var point: [Double] = []
                if r.n > 0 {
                    // (The enumeration takes a vertex within 1e-9 of the size of each side.)
                    guard case .optimal(_, let vertex) = ReviewMPR01Support.optimum(of: costed),
                        Self.missed(costed, at: vertex) <= 1e-9
                    else { continue }
                    point = vertex
                }
                points += 1
                let back = pre.expandPrimal(point)
                #expect(Self.missed(lp, at: back) <= 1.01e-7, "seed \(seed): \(lp.maxViolation(at: back)) at \(back)")
            }
        }
        print("REP-row family: \(points) points put back, \(taken) columns of P6, \(again) first runs refused")
        #expect(points >= 600 && taken >= 100 && again >= 5)
    }
}
