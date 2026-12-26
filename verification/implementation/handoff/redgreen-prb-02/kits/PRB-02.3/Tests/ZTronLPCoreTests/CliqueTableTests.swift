// The clique table (specification v0.2 §7.9; group PRB-02, rows PRB-02.1 to PRB-02.5). Each
// section names its row. The claims the code stands on are proved in
// `verification/lean/CliqueTable.lean` (C1 to C5), over 0/1 values in exact arithmetic.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct CliqueTableTests {
    typealias Rules = Presolve.Options.Rules

    /// The literal of a column.
    static func lit(_ column: Int32) -> Literal { Literal(column: column, complemented: false) }
    /// The complemented literal of a column.
    static func not(_ column: Int32) -> Literal { Literal(column: column, complemented: true) }

    // MARK: - PRB-02.1: the table, `add`, `cliquesOf`

    /// The row's case: adding {z, x, y} and {y, x, z} leaves the one clique [x, y, z], with
    /// the origin it came with first, and each of its literals lists clique 0. A literal no
    /// clique holds lists none.
    @Test func cliquesAreStoredSortedAndOnce() {
        let (x, y, z) = (Self.lit(0), Self.lit(1), Self.lit(2))
        var table = CliqueTable()
        #expect(table.cliques.isEmpty && table.origins.isEmpty)
        table.add([z, x, y], origin: .row)
        table.add([y, x, z], origin: .probing)
        #expect(table.cliques == [[x, y, z]])
        #expect(table.origins == [.row])
        for literal in [x, y, z] { #expect(table.cliquesOf(literal) == [0], "\(literal)") }
        #expect(table.cliquesOf(Self.not(0)).isEmpty)
        #expect(table.cliquesOf(Self.lit(7)).isEmpty)
        #expect(table.cliquesOf(Self.lit(-1)).isEmpty)
        requireSendable(CliqueTable.self)
    }

    /// The one order of literals: by column, and of a column's two literals the plain one
    /// first. A clique that holds a literal and its complement is valid (`clique_with_both`)
    /// and is stored as it is.
    @Test func literalsAreOrderedByColumnAndThePlainOneFirst() {
        let (x, notX, y, notY) = (Self.lit(0), Self.not(0), Self.lit(1), Self.not(1))
        #expect(CliqueTable.precedes(x, notX))
        #expect(!CliqueTable.precedes(notX, x))
        #expect(CliqueTable.precedes(notX, y))
        #expect(!CliqueTable.precedes(y, notX))
        #expect(!CliqueTable.precedes(x, x))
        var table = CliqueTable()
        table.add([notY, y, notX, x], origin: .merged)
        #expect(table.cliques == [[x, notX, y, notY]])
        #expect(table.origins == [.merged])
        #expect(table.cliquesOf(notY) == [0])
    }

    /// `add` skips a clique of fewer than two literals. A repeated literal is held once (a
    /// list with a repetition is not a clique by the pairwise test:
    /// `repeated_literal_counterexample`), so [x, x] is skipped as a clique of one literal.
    /// A literal on a column below 0 is no literal: its clique is skipped.
    @Test func aCliqueOfFewerThanTwoLiteralsIsSkippedAndARepeatedLiteralIsHeldOnce() {
        let (x, y) = (Self.lit(0), Self.lit(1))
        var table = CliqueTable()
        table.add([], origin: .row)
        table.add([x], origin: .row)
        table.add([x, x], origin: .row)
        #expect(table.cliques.isEmpty)
        #expect(table.cliquesOf(x).isEmpty)
        table.add([y, x, y, x], origin: .probing)
        #expect(table.cliques == [[x, y]])
        table.add([x, y, y], origin: .row)
        #expect(table.cliques == [[x, y]])
        #expect(table.origins == [.probing])
        table.add([x, Self.lit(-1)], origin: .row)
        #expect(table.cliques == [[x, y]])
        #expect(table.cliquesOf(x) == [0])
    }

    /// A clique's id is its place in `cliques`, in the order of adding, and every literal
    /// lists its cliques in ascending order.
    @Test func eachLiteralListsItsCliquesInAscendingOrder() {
        let (x, notX, y, z) = (Self.lit(0), Self.not(0), Self.lit(1), Self.lit(2))
        var table = CliqueTable()
        table.add([x, y], origin: .row)
        table.add([y, z], origin: .probing)
        table.add([z, notX, y], origin: .merged)
        table.add([z, y], origin: .row)
        #expect(table.cliques == [[x, y], [y, z], [notX, y, z]])
        #expect(table.origins == [.row, .probing, .merged])
        #expect(table.cliquesOf(x) == [0])
        #expect(table.cliquesOf(notX) == [2])
        #expect(table.cliquesOf(y) == [0, 1, 2])
        #expect(table.cliquesOf(z) == [1, 2])
    }

    // MARK: - PRB-02.2: `adjacent`

    /// The row's case: in {x, y, z} every pair is adjacent, in either order; x and w are
    /// not, whether w is in another clique or in none; x and x̄ are; x and x are not
    /// (`self_not_exclusive`, `compl_exclusive`).
    @Test func adjacencyFollowsTheCliques() {
        let (x, y, z, w, v) = (Self.lit(0), Self.lit(1), Self.lit(2), Self.lit(3), Self.lit(4))
        var table = CliqueTable()
        table.add([x, y, z], origin: .row)
        for (a, b) in [(x, y), (x, z), (y, z)] {
            #expect(table.adjacent(a, b), "\(a) \(b)")
            #expect(table.adjacent(b, a), "\(b) \(a)")
        }
        #expect(!table.adjacent(x, w))
        #expect(!table.adjacent(w, x))
        table.add([w, v], origin: .probing)
        #expect(!table.adjacent(x, w))
        #expect(!table.adjacent(w, x))
        #expect(table.adjacent(w, v))
        #expect(table.adjacent(x, Self.not(0)))
        #expect(table.adjacent(Self.not(0), x))
        #expect(!table.adjacent(x, x))
        #expect(!table.adjacent(Self.not(0), Self.not(0)))
    }

    /// Two literals are adjacent when their id lists share an id, wherever in the lists it
    /// stands: a is in cliques 0, 2 and 4, b in 1, 3 and 4, c in 1 and 3.
    @Test func adjacencyIsReadFromTheTwoIdLists() {
        let (a, b, c) = (Self.lit(0), Self.lit(1), Self.lit(2))
        let fill: [Literal] = (10..<15).map { Self.lit($0) }
        var table = CliqueTable()
        table.add([a, fill[0]], origin: .row)
        table.add([b, c, fill[1]], origin: .row)
        table.add([a, fill[2]], origin: .row)
        table.add([b, c, fill[3]], origin: .row)
        table.add([a, b, fill[4]], origin: .row)
        #expect(table.cliquesOf(a) == [0, 2, 4])
        #expect(table.cliquesOf(b) == [1, 3, 4])
        #expect(table.cliquesOf(c) == [1, 3])
        #expect(table.adjacent(a, b) && table.adjacent(b, a))
        #expect(table.adjacent(b, c) && table.adjacent(c, b))
        #expect(!table.adjacent(a, c) && !table.adjacent(c, a))
        #expect(table.adjacent(fill[4], a) && !table.adjacent(fill[4], c))
    }

    /// A literal and its complement are adjacent whatever the table holds, and a literal is
    /// not adjacent to itself, also where no clique holds it. The complement of a literal
    /// inherits nothing: with {x, y} stored, x̄ and y are not adjacent, nor x̄ and ȳ.
    @Test func complementsAreAdjacentWhateverTheTableHolds() {
        let (x, notX, y, notY) = (Self.lit(0), Self.not(0), Self.lit(1), Self.not(1))
        var table = CliqueTable()
        #expect(table.adjacent(x, notX) && table.adjacent(notX, x))
        #expect(!table.adjacent(x, x) && !table.adjacent(notX, notX))
        #expect(!table.adjacent(x, y))
        table.add([x, y], origin: .row)
        #expect(table.adjacent(x, y))
        #expect(!table.adjacent(notX, y) && !table.adjacent(y, notX))
        #expect(!table.adjacent(notX, notY))
        #expect(table.adjacent(Self.lit(90), Self.not(90)))
        #expect(!table.adjacent(Self.lit(90), Self.lit(90)))
        #expect(!table.adjacent(Self.lit(90), x))
    }

    // MARK: - PRB-02.3: `addRows(of:)`

    /// A problem of rows over columns that are binary unless told otherwise; no costs.
    static func model(
        _ rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil,
        integer: [Int32]? = nil
    ) -> CompiledLP {
        let n = rows[0].count
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: [Double](repeating: 0, count: n),
            xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: 1, count: n),
            integer: integer ?? (0..<n).map { Int32($0) })
    }

    /// What `addRows(of:)` leaves in a fresh table.
    static func rowTable(_ lp: CompiledLP) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: lp)
        return table
    }

    /// The cliques of one row over binary columns.
    static func rowCliques(_ row: [Double], rl: Double, ru: Double) -> [[Literal]] {
        rowTable(model([row], rl: [rl], ru: [ru])).cliques
    }

    /// The row's cases: `x + y + z ≤ 1` gives {x, y, z}; `x − y ≤ 0` gives {x, ȳ};
    /// `x + y ≥ 1` gives {x̄, ȳ}; `x + y + z = 1` gives {x, y, z} once; `x + y ≤ 2` and a row
    /// with a continuous column give none (`ex_packing`, `ex_x_minus_y`, `ex_cover`,
    /// `ex_partition_le`, `ex_partition_ge_not_clique`, `ex_le_two_not_clique`).
    @Test func packingRowsBecomeCliques() {
        let (x, y, z) = (Self.lit(0), Self.lit(1), Self.lit(2))
        #expect(Self.rowCliques([1, 1, 1], rl: -inf, ru: 1) == [[x, y, z]])
        #expect(Self.rowCliques([1, -1], rl: -inf, ru: 0) == [[x, Self.not(1)]])
        #expect(Self.rowCliques([1, 1], rl: 1, ru: inf) == [[Self.not(0), Self.not(1)]])
        #expect(Self.rowCliques([1, 1, 1], rl: 1, ru: 1) == [[x, y, z]])
        #expect(Self.rowCliques([1, 1], rl: -inf, ru: 2).isEmpty)
        #expect(Self.rowTable(Self.model([[1, 1, 1]], rl: [-inf], ru: [1], integer: [0, 1])).cliques.isEmpty)
        let packed = Self.rowTable(Self.model([[1, 1, 1]], rl: [-inf], ru: [1]))
        #expect(packed.origins == [.row])
        #expect(packed.adjacent(x, z))
    }

    /// Each side of a row is read by itself: `x + y = 1` gives {x, y} from its ≤ side and
    /// {x̄, ȳ} from its ≥ side, `x − y = 0` gives {x, ȳ} and {x̄, y}; `−x − y ≤ −1` gives
    /// {x̄, ȳ}; `x − y ≥ 0` gives {x̄, y}; `−x − y − z ≥ −1` gives {x, y, z}. A side that is
    /// infinite gives none, and neither does a row of one entry.
    @Test func eachSideOfARowIsReadByItself() {
        let (x, notX, y, notY, z) = (Self.lit(0), Self.not(0), Self.lit(1), Self.not(1), Self.lit(2))
        #expect(Self.rowCliques([1, 1], rl: 1, ru: 1) == [[x, y], [notX, notY]])
        #expect(Self.rowCliques([1, -1], rl: 0, ru: 0) == [[x, notY], [notX, y]])
        #expect(Self.rowCliques([-1, -1], rl: -inf, ru: -1) == [[notX, notY]])
        #expect(Self.rowCliques([1, -1], rl: 0, ru: inf) == [[notX, y]])
        #expect(Self.rowCliques([-1, -1, -1], rl: -1, ru: inf) == [[x, y, z]])
        #expect(Self.rowCliques([1, 1], rl: -inf, ru: inf).isEmpty)
        #expect(Self.rowCliques([1, 0], rl: -inf, ru: 1).isEmpty)
        #expect(Self.rowCliques([1, 0], rl: 0, ru: 1).isEmpty)
    }

    /// The count test is on entries that are exactly +1 or −1, and on a side that is the
    /// whole number exactly. By signs alone `x + y − 2z ≤ 0` and `x/2 + y/2 ≤ 1` would pass
    /// and are no cliques (`sign_test_unsound_minus_two`, `sign_test_unsound_half`).
    /// `2x + y ≤ 1` is a clique the test does not see (`coef_two_clique`): nothing false is
    /// said. A side a rounding away from the count gives none: 1e-17 + 1 is 1 in doubles.
    @Test func theCountTestIsOnEntriesThatAreExactlyPlusOrMinusOne() {
        #expect(Self.rowCliques([1, 1, -2], rl: -inf, ru: 0).isEmpty)
        #expect(Self.rowCliques([0.5, 0.5], rl: -inf, ru: 1).isEmpty)
        #expect(Self.rowCliques([2, 1], rl: -inf, ru: 1).isEmpty)
        #expect(Self.rowCliques([1, 1, 1.0.nextUp], rl: -inf, ru: 1).isEmpty)
        #expect(Self.rowCliques([1, -1], rl: -inf, ru: 1e-17).isEmpty)
        #expect(Self.rowCliques([1, 1], rl: -inf, ru: 1.5).isEmpty)
        #expect(Self.rowCliques([1, 1], rl: 1.0.nextDown, ru: inf).isEmpty)
        #expect(Self.rowCliques([1, 1, 1], rl: -inf, ru: 0).isEmpty)
        #expect(Self.rowCliques([1, 1, 1], rl: 1, ru: inf).isEmpty)
    }

    /// Every column of the row has to be binary: an integer column with bounds exactly 0
    /// and 1. A continuous column in [0, 1], an integer column in [0, 2], in [−1, 1] or
    /// fixed at 0, and the −1 entry on a column in [−1, 2] (`wide_neg_not_exclusive`,
    /// `continuous_pos_not_exclusive`) leave the row without a clique.
    @Test func everyColumnOfARowCliqueIsBinary() {
        let rows: [[Double]] = [[1, 1, 1]]
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1])).cliques.count == 1)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], integer: [0, 1])).cliques.isEmpty)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], integer: [1, 2])).cliques.isEmpty)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], xu: [1, 1, 2])).cliques.isEmpty)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], xl: [0, 0, -1])).cliques.isEmpty)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], xu: [1, 1, 0])).cliques.isEmpty)
        #expect(Self.rowTable(Self.model(rows, rl: [-inf], ru: [1], xl: [0, 1, 0])).cliques.isEmpty)
        let wide = Self.model([[1, 1, -1]], rl: [-inf], ru: [0], xl: [0, 0, -1], xu: [1, 1, 2])
        #expect(Self.rowTable(wide).cliques.isEmpty)
        #expect(Self.rowTable(Self.model([[1, 1, -1]], rl: [-inf], ru: [0])).cliques.count == 1)
    }

    /// One scan, in the order of the rows: the cliques take their ids in row order, the
    /// ≤ side of a row before its ≥ side, after what the table held; a clique a second row
    /// gives again is stored once; the rows that are no cliques are passed over.
    @Test func rowsAreScannedInOrderAndACliqueIsStoredOnce() {
        let (x, y, z, w) = (Self.lit(0), Self.lit(1), Self.lit(2), Self.lit(3))
        let lp = Self.model(
            [[0, 1, 1, 1], [1, 1, 1, 1], [1, 1, 0, 0], [0, 1, 1, 1], [1, 0, 0, -1], [2, 0, 1, 0]],
            rl: [-inf, -inf, 1, 1, -inf, -inf], ru: [1, 2, 1, 1, 0, 1])
        var table = CliqueTable()
        table.add([w, x], origin: .probing)
        table.addRows(of: lp)
        #expect(
            table.cliques == [
                [x, w], [y, z, w], [x, y], [Self.not(0), Self.not(1)], [x, Self.not(3)],
            ])
        #expect(table.origins == [.probing, .row, .row, .row, .row])
        #expect(table.cliquesOf(y) == [1, 2])
        var again = table
        again.addRows(of: lp)
        #expect(again.cliques == table.cliques)
    }
}
