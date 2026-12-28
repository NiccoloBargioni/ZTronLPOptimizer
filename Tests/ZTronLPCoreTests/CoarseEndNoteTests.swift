// When the presolve of mode `.reduceMILP` says that it worked with an end of a column that its numbers do not know well
// enough (2026-12-28; `Presolve.restsOnCoarseEnds`, `PresolveWorkspace.isCoarse(_:column:)`). What a search makes of it is
// in `SecondReducedRunTests.swift` of `ZTronLPOptimizerTests`.

import Foundation
import Testing
@testable import ZTronLPCore
import ZTronLPTestSupport

@Suite("Presolve: whether the run worked with an end that is known too coarsely")
struct CoarseEndNoteTests {
    typealias Parts = ReducedEndsPartsTests
    static let inf = Double.infinity

    /// `x + 0.1·z ≤ 0.1·y + 3` with z ≥ y, both continuous, and a second row with the entry `other` of x. The upper end of x is
    /// 3, a difference that is known to a few units in the last place of 0.1·y. Where nothing pays z to leave y it can be taken out
    /// first.
    static func beside(_ y: Double, other: Double = 1, zLeaves: Bool = false, whole: Bool = false) -> CompiledLP {
        denseLP(
            rows: [[1, 0.1, 0], [other, 0, 1], [0, 1, -1]], rl: [-inf, 1, -inf], ru: [(y + 30) / 10, inf, y - 0.5],
            c: [-1, zLeaves ? 1 : -1, 1], xl: [0, y, 0], xu: [9, 2 * y, 9], integer: whole ? [0] : [])
    }

    static func run(_ lp: CompiledLP, _ mode: Presolve.Mode = .reduceMILP) -> Presolve {
        Presolve.run(lp, tolerances: .default, mode: mode, options: .init(rules: mode == .full ? .all : .milp))
    }

    /// The end is worth a note where what it is known to, times the largest entry of its column, is above 1e-9: behind 1e8
    /// (6e-9), not behind 1e4 (2e-12), and there again behind an entry of 1e4.
    @Test func theNoteIsSetWhereAnEndIsKnownTooCoarsely() {
        for zLeaves in [false, true] {
            #expect(Self.run(Self.beside(1e8 + 3, zLeaves: zLeaves)).restsOnCoarseEnds, "\(zLeaves)")
            #expect(!Self.run(Self.beside(1e4 + 3, zLeaves: zLeaves)).restsOnCoarseEnds, "\(zLeaves)")
            #expect(Self.run(Self.beside(1e4 + 3, other: 1e4, zLeaves: zLeaves)).restsOnCoarseEnds, "\(zLeaves)")
        }
    }

    /// A row that is left with one column before any rule has computed an end gives its end as computed, and notes none
    /// (`singletonRows()`); the note is set all the same, for a whole column too. A side as it was given is the model's own number, whatever
    /// its size.
    @Test func aRowThatAColumnHasLeftSaysWhatItsEndIsKnownTo() {
        for whole in [false, true] {
            for (y, coarse) in [(1e9 + 3, true), (1e4 + 3, false)] {
                var ws = Parts.workspace(Self.beside(y, whole: whole))
                ws.substitute(row: 0, coefficient: 0.1, value: y)
                ws.deactivate(column: 1)
                #expect(ws.singletonRows() == nil)
                #expect(abs(ws.xu[0] - 3) < 1e-6 && ws.plainUpperEnds.isEmpty, "\(whole) \(y): \(ws.xu[0])")
                #expect(ws.hasWorkedWithACoarseEnd == coarse, "\(whole) \(y)")
            }
        }
        let given = denseLP(
            rows: [[0.3, 0], [1, 1]], rl: [-Self.inf, 1], ru: [23_310_000_000.1125, Self.inf], c: [-1, 1], xl: [0, 0], xu: [1e12, 9])
        var ws = Parts.workspace(given)
        #expect(ws.singletonRows() == nil)
        #expect(ws.xu[0] == 23_310_000_000.1125 / 0.3 && !ws.hasWorkedWithACoarseEnd)
    }

    /// The other modes say nothing of the kind: `.boundsOnly` keeps such an end from the problem it leaves, and mode `.full`
    /// computes none.
    @Test func noOtherModeSetsIt() {
        for mode in [Presolve.Mode.off, .boundsOnly, .full] {
            #expect(!Self.run(Self.beside(1e8 + 3), mode).restsOnCoarseEnds, "\(mode)")
        }
    }

    /// The limit is the one at which the engine is given an end as computed, for both ends, and what the columns that stand on
    /// the column grow by counts as an entry does.
    @Test func theLimitIsThatOfTheEndThatIsHandedOn() {
        var ws = Parts.workspace(Parts.two)
        #expect(!ws.isCoarse(1e-9, column: 0) && ws.isCoarse(1.01e-9, column: 0))
        #expect(!ws.isCoarse(1e-9 / 8, column: 1) && ws.isCoarse(1e-9, column: 1) && !ws.isCoarse(0, column: 1))
        #expect(ws.isCoarse(.infinity, column: 0) && ws.isCoarse(.nan, column: 0))
        ws.doubletonLoads[0] = PresolveWorkspace.DoubletonLoad(growth: 100)
        #expect(!ws.isCoarse(1e-11, column: 0) && ws.isCoarse(1.01e-11, column: 0))
        for isLower in [true, false] {
            for (known, coarse) in [(1e-9, false), (1.01e-9, true)] {
                var one = Parts.workspace(Parts.two)
                one.setBounds(column: 0, lower: 1 - 1e-6, upper: 3 + 1e-6)
                one.notePlainEnd(isLower ? 1 : 3, column: 0, isLower: isLower, known: known)
                #expect(one.hasWorkedWithACoarseEnd == coarse, "\(isLower) \(known)")
                #expect(one.assemble().restsOnCoarseEnds == coarse, "\(isLower) \(known)")
            }
        }
    }

    /// An end that the run did not take is not one it worked with. Of two ends behind one bound the inner one counts, with what
    /// it is known to itself; and what was worked with once stays said.
    @Test func anEndThatWasNotTakenIsNotNoted() {
        var ws = Parts.workspace(Parts.two)
        ws.setBounds(column: 0, lower: 1, upper: 3)
        ws.notePlainEnd(1 + 1e-7, column: 0, isLower: true, known: 1e-6, isKept: true)
        #expect(!ws.hasWorkedWithACoarseEnd)
        ws.setBounds(column: 0, lower: 1, upper: 3 + 1e-6)
        ws.notePlainEnd(3, column: 0, isLower: false, known: 1e-12)
        ws.notePlainEnd(3 + 1e-7, column: 0, isLower: false, known: 1e-6)
        #expect(!ws.hasWorkedWithACoarseEnd)
        ws.notePlainEnd(3 - 1e-7, column: 0, isLower: false, known: 1e-6)
        #expect(ws.hasWorkedWithACoarseEnd)
        ws.setBounds(column: 0, lower: 1, upper: 2)
        #expect(ws.hasWorkedWithACoarseEnd)
    }

    /// An end that is known well enough behind the entries of its column is not any more once a doubleton equation has given the column
    /// a larger one: `y = 1000·x`-like substitutions do. An end that no longer stands says nothing, nor does one that was kept.
    @Test func anEndIsAskedAgainWhereItsColumnGetsALargerEntry() {
        for (stands, kept, coarse) in [(true, false, true), (false, false, false), (true, true, false)] {
            var ws = Parts.workspace(Parts.two)
            ws.setBounds(column: 0, lower: 0, upper: 3 + 1e-6)
            ws.notePlainEnd(3, column: 0, isLower: false, known: 1e-11, isKept: kept)
            if !stands { ws.setBounds(column: 0, lower: 0, upper: 2) }
            ws.setEntry(row: 0, column: 0, to: 1000)
            #expect(!ws.hasWorkedWithACoarseEnd)
            ws.asksThePlainEndsAgain(ofColumn: 0)
            #expect(ws.hasWorkedWithACoarseEnd == coarse, "\(stands) \(kept)")
        }
    }

    /// The doubleton equation asks it: `x − 0.001·z = 0` takes z out, and row 2 then holds x behind 500. The upper end of x is
    /// known to about 1.5e-11 from row 0.
    @Test func aDoubletonEquationAsksItsKeptColumn() throws {
        let y = 1e5 + 3.0
        let lp = denseLP(
            rows: [[1, 0.1, 0, 0], [1, 0, -0.001, 0], [0, 0, 0.5, 1]], rl: [-Self.inf, 0, 2], ru: [(y + 30) / 10, 0, Self.inf],
            c: [-1, 1, 1, 1], xl: [0, y, 0, 0], xu: [9, 2 * y, 9000, 9])
        var ws = Parts.workspace(lp)
        #expect(ws.tighten(row: 0, column: 0, coefficient: 1) == 1)
        let known = try #require(ws.plainUpperEnds[0]?.known)
        #expect(known > 1e-9 / 500 && known < 1e-9, "\(known)")
        #expect(!ws.hasWorkedWithACoarseEnd)
        var work = 0
        let roles = ws.doubletonRoles(row: 1)
        let doubleton = try #require([roles.first, roles.second].compactMap { $0 }.first { $0.kept == 0 }, "no such role")
        guard case .substituted = ws.substitute(doubleton: doubleton, work: &work) else {
            Issue.record("not substituted")
            return
        }
        #expect(abs(ws.reach(ofColumn: 0) - 500) < 1e-9, "\(ws.reach(ofColumn: 0))")
        #expect(ws.hasWorkedWithACoarseEnd)
    }
}
