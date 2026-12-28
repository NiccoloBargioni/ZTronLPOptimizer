// The parts of the repair of what rule M1 works with behind large sides (2026-12-28, specification
// v0.2 §7.3, §7.8; `verification/lean/OpenEnds.lean`), each on its own: in mode `.reduceMILP` an end that
// the numbers of its row leave open is moved out by all of that for the run (`PlainEnd.known`), and the
// engine gets it moved out by half a unit in the last place of each number (`PlainEnd.open`). What a solve
// answers is in `OpenEndsTests.swift` of `ZTronLPOptimizerTests`.

import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: an end that the numbers of its row leave open")
struct OpenEndsPartsTests {
    static let inf = Double.infinity

    static func workspace(_ lp: CompiledLP) -> PresolveWorkspace {
        PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: .milp))
    }

    /// `0.003·x − 7·y = −543899999.99325` of seed 78427 of the family in `ReviewMPR03GroupTests`, which has
    /// x = 2.25 with y = 77700000, its upper bound; the entry 1.5 that x has in another row; and `z ≤ 10·x`.
    static func large(yFrom lower: Double = 38_850_000) -> CompiledLP {
        denseLP(
            rows: [[0.003, -7, 0], [1.5, 0, 1], [-10, 0, 1]], rl: [-543_899_999.99325, -inf, -inf],
            ru: [-543_899_999.99325, 1000, 0], c: [-1, 1, -1], xl: [-3, lower, 0], xu: [3, 77_700_000, 100])
    }

    /// The upper end of x as computed is 2.2499958674112954, inside the 2.25 of the numbers as typed. The run
    /// has room for four units of the terms, the engine for the half unit of the side, 2e-5 of x, and both
    /// have 2.25.
    @Test func theRunAndTheEngineHaveTheEndAsTyped() throws {
        var ws = Self.workspace(Self.large())
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.003) == 1)
        let end = try #require(ws.plainUpperEnds[0])
        #expect(end.plain < 2.25 - 4e-6 && end.known > 1e-4 && end.open < 2.1e-5, "\(end)")
        #expect(ws.xu[0] > end.plain + 0.999 * end.known, "\(ws.xu[0]) \(end)")
        let engine = ws.handedOnEnd(column: 0, atUpper: true)
        #expect(engine >= 2.25 && engine < 2.25 + 2e-5, "\(engine)")
    }

    /// An end that is known well enough stays where the run's own rounding puts it, a few of its last places
    /// from the end as computed, and the engine gets it as computed: `0.3·x + 3·y ≤ 23.1` with y ≥ 7.
    @Test func anEndThatIsKnownWellStaysWhereItWas() throws {
        var ws = Self.workspace(
            denseLP(rows: [[0.3, 3], [1, 0]], rl: [-Self.inf, 0], ru: [23.1, 90], c: [-1, 1], xl: [0, 7], xu: [50, 9]))
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.3) == 1)
        let end = try #require(ws.plainUpperEnds[0])
        #expect(end.known > 1e-14 && end.known < 1e-12 && abs(end.plain - 7) < 1e-13, "\(end)")
        #expect(ws.xu[0] >= end.plain && ws.xu[0] - end.plain <= 4 * end.plain.ulp, "\(ws.xu[0]) \(end)")
        #expect(ws.handedOnEnd(column: 0, atUpper: true) == end.plain)
    }

    /// An end that is worth writing as computed and not any more where it is moved out is not written: the
    /// column keeps its own bound. `0.00010006·x + y ≤ 1000000000.00009954` with y ≥ 1e9: x ≤ 0.9948 as
    /// computed, 0.9996 moved out, and a bound of 1 moves by a thousandth or not at all.
    @Test func anEndThatIsNotWorthWritingOnceItIsMovedOutIsNotWritten() {
        var ws = Self.workspace(
            denseLP(
                rows: [[0.00010006, 1], [1, 0]], rl: [-Self.inf, 0], ru: [1_000_000_000.00009954, 9], c: [-1, 1],
                xl: [0, 1e9], xu: [1, 2e9]))
        let implied = ws.impliedBounds(column: 0, row: 0, coefficient: 0.00010006)
        #expect(implied.upper.map { $0 > 0.99 && ws.improves($0, column: 0, isLower: false) } == true, "\(implied)")
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.00010006) == 0)
        #expect(ws.xu[0] == 1 && ws.plainUpperEnds[0] == nil, "\(ws.xu[0]) \(String(describing: ws.plainUpperEnds[0]))")
    }

    /// Two ends that meet as computed are one value where no row can tell the values that they leave open
    /// from it, and stay two where one can. With y = 77700000 the row of seed 78427 gives x both ends,
    /// 2.2499958674 for 2.25, and behind the entry 1.5 of the next row that is sixty tolerances: two. In
    /// `0.3·x + 3·y = 2331000.1125` with y = 777000 the value 0.375 is open by 7.8e-10, within the tolerance:
    /// one value. In `0.3·x − 1000·y = 900001000` with y = −1 the value 3e9 is open by 2.8e-7, more than the
    /// tolerance behind the entry −2 and less than four of its own last places: one value.
    @Test func twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart() {
        var ws = Self.workspace(Self.large(yFrom: 77_700_000))
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.003) == 2)
        #expect(ws.xl[0] < 2.25 && ws.xu[0] > 2.25, "\(ws.xl[0]) \(ws.xu[0])")
        #expect(ws.handedOnEnd(column: 0, atUpper: false) <= 2.25 && ws.handedOnEnd(column: 0, atUpper: true) >= 2.25)

        var near = Self.workspace(
            denseLP(
                rows: [[0.3, 3], [1.5, 0]], rl: [2_331_000.1125, -Self.inf], ru: [2_331_000.1125, 9], c: [1, 1], xl: [0, 777_000],
                xu: [5, 777_000]))
        #expect(near.tighten(row: 0, column: 0, coefficient: 0.3) == 2)
        #expect(near.xl[0] == near.xu[0] && abs(near.xl[0] - 0.375) < 1e-9, "\(near.xl[0]) \(near.xu[0])")
        #expect((near.plainUpperEnds[0]?.known ?? 0) > near.coarseEnd, "\(near.plainUpperEnds)")

        var pinned = Self.workspace(Self.pinned(3e9))
        #expect(pinned.tighten(row: 0, column: 0, coefficient: 0.3) == 2)
        #expect(pinned.xl[0] == 3e9 && pinned.xu[0] == 3e9, "\(pinned.xl[0]) \(pinned.xu[0])")
    }

    /// `0.3·x − 1000·y = 0.3·value + 1000` with y = −1, and the entry −2 of x in another row.
    static func pinned(_ value: Double) -> CompiledLP {
        denseLP(
            rows: [[0.3, -1000], [-2, 4]], rl: [0.3 * value + 1000, -2 * value], ru: [0.3 * value + 1000, 0], c: [2, -3],
            xl: [-9 * value, -1], xu: [11 * value, -1])
    }

    /// What an end is open by, part by part. The entry of the column itself, alone rounded in `0.3·x =
    /// 9e7`: half a unit of 0.3 times 3e8, over 0.3. What the run has rounded in the side. And a side that
    /// a column has moved into, `0.3·x + 3·y ≤ 23310000000.1125` with y gone at 7.77e9: 0.1125 is what is
    /// left of two numbers of 2.3e10, and x ≤ 0.375 comes out as 0.3749974568684896.
    @Test func everyPartOfWhatIsOpenCounts() throws {
        var entry = Self.workspace(Self.pinned(3e8))
        #expect(entry.tighten(row: 0, column: 0, coefficient: 0.3) == 2)
        let one = try #require(entry.plainUpperEnds[0])
        #expect(one.open > 2.7e-8 && one.open < 2.8e-8, "\(one)")

        var side = Self.workspace(
            denseLP(
                rows: [[0.003, -7, 1], [1.5, 0, 0]], rl: [-543_899_999.99325, -Self.inf], ru: [-543_899_999.99325, 1000],
                c: [-1, 1, 1], xl: [-3, 38_850_000, 0], xu: [3, 77_700_000, 0]))
        side.substitute(row: 0, coefficient: 1, value: 0, valueRounding: 1e-6)
        side.deactivate(column: 2)
        #expect(side.tighten(row: 0, column: 0, coefficient: 0.003) == 1)
        let two = try #require(side.plainUpperEnds[0])
        #expect(two.open > 1e-6 / 0.003 && two.open < 1.1e-6 / 0.003, "\(two)")

        var moved = Self.workspace(
            denseLP(
                rows: [[0.3, 3], [15, 0]], rl: [-Self.inf, -Self.inf], ru: [23_310_000_000.1125, 90], c: [-1, 1], xl: [0, 7.77e9],
                xu: [5, 7.77e9]))
        moved.substitute(row: 0, coefficient: 3, value: 7.77e9)
        moved.deactivate(column: 1)
        #expect(moved.tighten(row: 0, column: 0, coefficient: 0.3) == 1)
        let engine = moved.handedOnEnd(column: 0, atUpper: true)
        #expect(moved.placed(column: 0, atUpper: true) < 0.375 && engine >= 0.375 && engine < 0.3752, "\(engine)")
    }

    /// What an end is open by goes on to the end that is computed from it, times the ratio of the two
    /// entries: `z ≤ 10·x` gives z the upper end 22.4999587 from that of x, 22.5 as typed.
    @Test func whatAnEndIsOpenByGoesOnToTheNextOne() throws {
        var ws = Self.workspace(Self.large())
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.003) == 1)
        #expect(ws.tighten(row: 2, column: 2, coefficient: 1) == 1)
        let end = try #require(ws.plainUpperEnds[2])
        #expect(end.plain < 22.5 - 4e-5 && end.open < 2.1e-4, "\(end)")
        let engine = ws.handedOnEnd(column: 2, atUpper: true)
        #expect(engine >= 22.5 && engine < 22.5 + 2e-4 && ws.xu[2] >= engine, "\(engine) \(ws.xu[2])")
    }

    /// Where a bound is written between an end as computed and that end moved out, the inner end still says
    /// where the column stops (`an_inner_end_stays_behind_a_tighter_bound`): a row that is left with one
    /// column gives `x ≤ 2.25001`, inside the 2.2501 that rule M1 works with.
    @Test func anInnerEndStaysBehindTheBoundOfARowThatIsLeftWithOneColumn() throws {
        let lp = denseLP(
            rows: [[0.003, -7], [1.5, 0]], rl: [-543_899_999.99325, -Self.inf], ru: [-543_899_999.99325, 3.375015], c: [-1, 1],
            xl: [-3, 38_850_000], xu: [3, 77_700_000])
        var ws = Self.workspace(lp)
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.003) == 1)
        let end = try #require(ws.plainUpperEnds[0])
        #expect(end.plain < 2.25 && ws.xu[0] > 2.2501, "\(ws.xu[0]) \(end)")
        #expect(ws.singletonRows() == nil)
        let after = try #require(ws.plainUpperEnds[0])
        #expect(abs(ws.xu[0] - 2.25001) < 1e-9 && after.written == ws.xu[0], "\(ws.xu[0]) \(after)")
        #expect(after.plain == end.plain && after.known == end.known && after.open == end.open, "\(after) for \(end)")
        #expect(ws.placed(column: 0, atUpper: true) == end.plain)
        // The end as computed, moved out by what it is open by, is outside the new bound: the engine gets that.
        #expect(end.plain + end.open > ws.xu[0] && ws.handedOnEnd(column: 0, atUpper: true) == ws.xu[0])

        // An end that the run did not take (`PlainEnd.isKept`) says nothing behind another bound.
        var kept = Self.workspace(lp)
        kept.handsOnComputedEnds = true
        kept.setBounds(column: 0, lower: -3, upper: 2.2502)
        kept.notePlainEnd(2.2, column: 0, isLower: false, known: 1e-4, isKept: true)
        #expect(kept.singletonRows() == nil)
        #expect(kept.placed(column: 0, atUpper: true) > 2.25, "\(kept.placed(column: 0, atUpper: true))")
    }

    /// The two rules that put a single column on its end give its rows what the run rounded in that end, and
    /// neither the distance to the bound nor what the numbers leave open: a dominated column, and the
    /// dearer one of a pair, which is twice the first.
    @Test func aColumnThatIsPutOnItsEndGivesItsRowsWhatTheRunRounded() {
        let (known, open, rounded) = (1e-6, 1e-7, 1e-9)
        var dominated = Self.workspace(
            denseLP(rows: [[1, 1]], rl: [-Self.inf], ru: [10], c: [1, -1], xl: [0, 0], xu: [5, 20]))
        dominated.setBounds(column: 0, lower: 1 - known, upper: 5)
        dominated.notePlainEnd(1, column: 0, isLower: true, known: known, open: open, rounded: rounded)
        #expect(dominated.dominatedColumns() == nil)
        #expect(dominated.removedValue[0] == 1 && dominated.ru[0] == 9)
        #expect(dominated.ruRounding[0] >= rounded && dominated.ruRounding[0] < 1.01 * rounded, "\(dominated.ruRounding)")

        var duplicate = Self.workspace(
            denseLP(
                rows: [[1, 2], [2, 4]], rl: [-Self.inf, -Self.inf], ru: [10, 10], c: [1, 3], xl: [1, 0],
                xu: [Self.inf, Self.inf]))
        duplicate.setBounds(column: 1, lower: 1 - known, upper: Self.inf)
        duplicate.notePlainEnd(1, column: 1, isLower: true, known: known, open: open, rounded: rounded)
        #expect(duplicate.duplicateColumns() == nil)
        #expect(duplicate.removedValue[1] == 1 && duplicate.ru == [8, 6])
        #expect(duplicate.ruRounding[0] >= 2 * rounded && duplicate.ruRounding[0] < 2.02 * rounded, "\(duplicate.ruRounding)")
    }

    /// What an end is open by is rounded upward: a third of half a unit of 0.1 is not a double.
    @Test func whatAnEndIsOpenByIsRoundedUpward() throws {
        var ws = Self.workspace(
            denseLP(rows: [[3, 1], [1, 0]], rl: [-Self.inf, 0], ru: [0.1, 9], c: [-1, 1], xl: [0, 0], xu: [5, 1]))
        #expect(ws.tighten(row: 0, column: 0, coefficient: 3) == 1)
        let end = try #require(ws.plainUpperEnds[0])
        #expect((-0x1p-57).addingProduct(end.open, 3) >= 0 && end.open < 0x1p-58, "\(end)")
    }

    /// A forcing row puts a column whose bound stands out by all that is open where the row holds
    /// (`a_forced_column_is_near_its_end`), and the rows that read the column get what the run rounded and
    /// not the distance to that bound (`a_column_put_on_its_end`). With y = 1e9 in the side of `0.3·x + 3·y ≤
    /// 3006000000.075` the end of x as computed is 6.3e-7 inside 20000000.25 and the bound 5.7e-6 outside;
    /// `x + v ≥ 50000000.25` with v ≤ 3e7 holds from 20000000.25 on.
    @Test func aForcingRowPutsAColumnWhereTheRowHolds() throws {
        var ws = Self.workspace(
            denseLP(
                rows: [[0.3, 3, 0], [1, 0, 1], [1, 0, 0]], rl: [-Self.inf, 50_000_000.25, -Self.inf],
                ru: [3_006_000_000.075, Self.inf, 20_000_000.25], c: [1, -1, 1], xl: [0, 1e9, 0], xu: [6e7, 2e9, 3e7]))
        #expect(ws.tighten(row: 0, column: 0, coefficient: 0.3) == 1)
        let end = try #require(ws.plainUpperEnds[0])
        #expect(end.plain < 20_000_000.25 - 5e-7 && ws.xu[0] > 20_000_000.25 + 5e-6, "\(ws.xu[0]) \(end)")
        ws.forcingRows()
        #expect(!ws.rowActive[1] && ws.removedValue[2] == 3e7)
        #expect(abs(ws.removedValue[0] - 20_000_000.25) < 1e-7, "\(ws.removedValue[0])")
        #expect(ws.ruRounding[2] < 1e-7, "\(ws.ruRounding[2]) \(end)")
    }

    /// Rows `a·x + b·y + d·z ≤ s` of decimal numbers whose end of x as typed is a number T that a double
    /// holds, with b·y up to 6e9 or x up to 2e8: the end that the run works with and the one that the
    /// engine gets are never inside T, where the end is known to more than the limit. (Without the room
    /// 1,524 of these 6,000 ends are inside.) The engine's is the nearer of the two.
    @Test func theEngineHasEveryEndAsTyped() {
        var g = SeededGenerator(seed: 0x2112)
        func pick(_ values: [Int]) -> Int { values[g.integer(in: 0...(values.count - 1))] }
        var coarse = 0, inside = 0, nearer = 0
        for seed in 0..<6000 {
            // Entries in thousandths, y and z in tenths, T in quarters; the side in units of 1e-5.
            let a = pick([3, -3, 15, 300, -300, 7, -70, 2500]), d = pick([700, -300, 1100])
            let far = seed % 3 == 0
            let b = far ? pick([300, -700]) : pick([3000, 700, -7000, 300, 5000])
            let y = far ? g.integer(in: 1...90) : g.integer(in: 10_000_000...900_000_000) * (seed % 2 == 0 ? 10 : 1)
            let z = g.integer(in: 1...99)
            let t = far ? g.integer(in: 40_000_000...800_000_000) : g.integer(in: -20...40)
            let side = Double(25 * a * t + 10 * (b * y + d * z)) / 1e5
            let (yAt, zAt, end) = (Double(y) / 10, Double(z) / 10, Double(t) / 4)
            let lp = denseLP(
                rows: [[Double(a) / 1000, Double(b) / 1000, Double(d) / 1000], [1, 0, 0]], rl: [-Self.inf, -Self.inf],
                ru: [side, Self.inf], c: [1, 1, 1],
                xl: [end - 1e6, b > 0 ? yAt : yAt - 1e9, d > 0 ? zAt : zAt - 50],
                xu: [end + 1e6, b > 0 ? yAt + 1e9 : yAt, d > 0 ? zAt + 50 : zAt])
            var ws = Self.workspace(lp)
            let upper = a > 0
            guard ws.tighten(row: 0, column: 0, coefficient: Double(a) / 1000) == 1,
                let noted = upper ? ws.plainUpperEnds[0] : ws.plainLowerEnds[0], noted.known > ws.coarseEnd
            else { continue }
            coarse += 1
            let run = upper ? ws.xu[0] : ws.xl[0]
            let engine = ws.handedOnEnd(column: 0, atUpper: upper)
            if upper ? noted.plain < end : noted.plain > end { inside += 1 }
            if upper ? engine < run : engine > run { nearer += 1 }
            #expect(upper ? run >= end : run <= end, "seed \(seed): the run has \(run) for \(end), \(noted)")
            #expect(upper ? engine >= end : engine <= end, "seed \(seed): the engine gets \(engine) for \(end), \(noted)")
        }
        #expect(coarse > 3000 && inside > 1000 && nearer > coarse / 2, "\(coarse) \(inside) \(nearer)")
        print("ends as typed: \(coarse) known to more than the limit, \(inside) of them inside as computed, \(nearer) nearer")
    }
}
