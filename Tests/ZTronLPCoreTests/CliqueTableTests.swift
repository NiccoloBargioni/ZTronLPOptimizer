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

    // MARK: - PRB-02.4: `add(edges:)`, `mergeEdges()`

    /// The table of a list of edges, merged.
    static func merged(_ edges: [(Literal, Literal)]) -> CliqueTable {
        var table = CliqueTable()
        table.add(edges: edges)
        table.mergeEdges()
        return table
    }

    /// Every order of a list.
    static func orders<T>(_ items: [T]) -> [[T]] {
        guard items.count > 1 else { return [items] }
        var all: [[T]] = []
        for index in items.indices {
            var rest = items
            let head = rest.remove(at: index)
            for tail in orders(rest) { all.append([head] + tail) }
        }
        return all
    }

    /// `add(edges:)` stores each edge as a clique of two literals with the origin
    /// `.probing`; the same implication found from both of its columns is stored once, and
    /// an edge of a literal with itself is no clique.
    @Test func edgesAreStoredAsCliquesOfTwo() {
        let (x, y, z) = (Self.lit(0), Self.lit(1), Self.lit(2))
        var table = CliqueTable()
        table.add(edges: [(y, x), (x, y), (z, Self.not(1)), (x, x)])
        #expect(table.cliques == [[x, y], [Self.not(1), z]])
        #expect(table.origins == [.probing, .probing])
        #expect(table.adjacent(z, Self.not(1)))
        table.add(edges: [])
        #expect(table.cliques.count == 2)
    }

    /// The row's case: the edges (a, b), (b, c), (a, c) leave the single clique {a, b, c};
    /// the path a–b–c stays two cliques; both results are the same for every order of the
    /// edges, and for either order of the two literals of an edge.
    @Test func aTriangleOfEdgesBecomesOneClique() {
        let (a, b, c) = (Self.lit(0), Self.lit(1), Self.lit(2))
        for (index, order) in Self.orders([(a, b), (b, c), (a, c)]).enumerated() {
            let table = Self.merged(order)
            #expect(table.cliques == [[a, b, c]], "order \(index)")
            #expect(table.origins == [.merged], "order \(index)")
            #expect(Self.merged(order.map { ($0.1, $0.0) }).cliques == [[a, b, c]], "order \(index), turned")
        }
        for (index, order) in Self.orders([(a, b), (b, c)]).enumerated() {
            let table = Self.merged(order)
            #expect(table.cliques == [[a, b], [b, c]], "order \(index)")
            #expect(table.origins == [.probing, .probing], "order \(index)")
            #expect(!table.adjacent(a, c), "order \(index)")
        }
    }

    /// An edge grows by every literal that is adjacent to all its members, a complemented
    /// one like any other: a, b̄, c, d pairwise adjacent, and e adjacent to a, b̄ and c but
    /// not to d, give the cliques {a, b̄, c, d} and {a, b̄, c, e}.
    @Test func anEdgeGrowsByEveryLiteralAdjacentToAllItsMembers() {
        let (a, notB, c, d, e) = (Self.lit(0), Self.not(1), Self.lit(2), Self.lit(3), Self.lit(4))
        let four = [a, notB, c, d]
        var edges: [(Literal, Literal)] = []
        for i in 0..<4 {
            for j in (i + 1)..<4 { edges.append((four[i], four[j])) }
        }
        edges += [(e, a), (e, notB), (e, c)]
        let table = Self.merged(edges)
        #expect(table.cliques == [[a, notB, c, d], [a, notB, c, e]])
        #expect(table.origins == [.merged, .merged])
        #expect(!table.adjacent(d, e))
    }

    /// A clique never grows by a literal of a column it holds: with the edges (a, b) and
    /// (a, b̄), b̄ is adjacent to a and, as b's complement, to b, and {a, b, b̄} would be a
    /// valid clique (it says a = 0); the edges stay as they are.
    @Test func aCliqueNeverGrowsByALiteralOfAColumnItHolds() {
        let (a, b, notB) = (Self.lit(0), Self.lit(1), Self.not(1))
        let table = Self.merged([(a, b), (a, notB)])
        #expect(table.cliques == [[a, b], [a, notB]])
        #expect(table.origins == [.probing, .probing])
    }

    /// At most `mergeLimit` = 32 literals are tried on an edge, the lowest first. The
    /// triangle a, g, b, with 31 lower literals adjacent to a alone and 31 adjacent to g
    /// alone, is found at the 32nd try; with 32 of each it is not tried and stays three
    /// edges.
    @Test func atMostThirtyTwoLiteralsAreTriedOnAnEdge() {
        #expect(CliqueTable.mergeLimit == 32)
        let (a, g, b) = (Self.lit(100), Self.lit(101), Self.lit(102))
        func table(fillers: Int32) -> CliqueTable {
            var edges = [(a, g), (g, b), (a, b)]
            for k in 0..<fillers {
                edges.append((a, Self.lit(k)))
                edges.append((g, Self.lit(40 + k)))
            }
            return Self.merged(edges)
        }
        let below = table(fillers: 31)
        #expect(below.cliques.contains([a, g, b]))
        #expect(below.cliques.count == 63)
        let at = table(fillers: 32)
        #expect(!at.cliques.contains([a, g, b]))
        #expect(at.cliques.contains([a, g]) && at.cliques.contains([a, b]) && at.cliques.contains([g, b]))
        #expect(at.cliques.count == 67)
        #expect(at.origins.allSatisfy { $0 == .probing })
    }

    /// `mergeEdges()` removes a clique contained in another, whatever its origin, and never
    /// the last copy (`share_without_contained`, `share_lost_when_C_is_D`): an edge inside a
    /// row clique grows into that clique, which is stored once and keeps its origin; of row
    /// cliques, those inside a larger one go. No adjacency is lost.
    @Test func aCliqueContainedInAnotherIsRemoved() {
        let (x, y, z, w) = (Self.lit(0), Self.lit(1), Self.lit(2), Self.lit(3))
        var table = CliqueTable()
        table.add([x, y, z], origin: .row)
        table.add(edges: [(x, y), (z, w)])
        table.mergeEdges()
        #expect(table.cliques == [[x, y, z], [z, w]])
        #expect(table.origins == [.row, .probing])

        var rows = CliqueTable()
        rows.add([x, y], origin: .row)
        rows.add([x, y, z], origin: .row)
        rows.add([y, z], origin: .row)
        rows.add([z, w], origin: .row)
        rows.add([x, y, z, Self.not(3)], origin: .row)
        rows.mergeEdges()
        #expect(rows.cliques == [[z, w], [x, y, z, Self.not(3)]])
        #expect(rows.origins == [.row, .row])
        #expect(rows.cliquesOf(z) == [0, 1])
        #expect(rows.cliquesOf(x) == [1])
        #expect(rows.adjacent(x, y) && rows.adjacent(y, z) && rows.adjacent(z, w))
    }

    /// On 60 seeded graphs of edges beside one row clique: the merged table calls exactly
    /// the pairs adjacent that the table before called adjacent (a merged clique holds
    /// pairs that were adjacent, `merged_valid`; a removal loses none); no clique is
    /// contained in another; the result is the same for five other orders of the edges;
    /// and merging a second time changes nothing.
    @Test func mergingKeepsTheAdjacencyAndDoesNotDependOnTheOrderOfTheEdges() {
        var grown = 0
        for seed in 0..<UInt64(60) {
            var rng = SeededGenerator(seed: seed &* 4099 &+ 5)
            let columns = Int32(rng.integer(in: 4...9))
            var literals: [Literal] = []
            for column in 0..<columns {
                literals.append(Self.lit(column))
                if rng.chance(0.3) { literals.append(Self.not(column)) }
            }
            var edges: [(Literal, Literal)] = []
            for i in 0..<literals.count {
                for j in (i + 1)..<literals.count where literals[i].column != literals[j].column && rng.chance(0.45) {
                    edges.append(rng.chance(0.5) ? (literals[i], literals[j]) : (literals[j], literals[i]))
                }
            }
            let rowClique = (0..<columns).filter { _ in rng.chance(0.3) }.map { Self.lit($0) }
            func table(_ edges: [(Literal, Literal)]) -> (before: CliqueTable, merged: CliqueTable) {
                var before = CliqueTable()
                before.add(rowClique, origin: .row)
                before.add(edges: edges)
                var merged = before
                merged.mergeEdges()
                return (before, merged)
            }
            let (before, merged) = table(edges)
            grown += merged.origins.filter { $0 == .merged }.count
            for a in literals {
                for b in literals {
                    #expect(merged.adjacent(a, b) == before.adjacent(a, b), "seed \(seed): \(a) \(b)")
                }
            }
            for (i, clique) in merged.cliques.enumerated() {
                for (j, other) in merged.cliques.enumerated() where i != j {
                    #expect(!clique.allSatisfy { other.contains($0) }, "seed \(seed): clique \(i) is in \(j)")
                }
            }
            for round in 0..<5 {
                var shuffled = edges
                shuffled.shuffle(using: &rng)
                let other = table(shuffled).merged
                #expect(other.cliques == merged.cliques, "seed \(seed), round \(round)")
                #expect(other.origins == merged.origins, "seed \(seed), round \(round)")
            }
            var twice = merged
            twice.mergeEdges()
            #expect(twice.cliques == merged.cliques, "seed \(seed), twice")
            #expect(twice.origins == merged.origins, "seed \(seed), twice")
        }
        #expect(grown > 60)
    }

    // MARK: - PRB-02.5: `Presolve.cliqueTable`

    /// The row's case: column 0 is fixed at 0 and leaves, and the row on the original
    /// columns 1, 2, 3 is the clique of the reduced columns 0, 1, 2, with or without
    /// probing (whose edges lie inside the row's clique and add nothing). In modes `.full`,
    /// `.boundsOnly` and `.off`, and for `identity`, the table is `nil`, whatever the rules.
    @Test func theTableUsesReducedColumnIndices() {
        let lp = Self.model([[0, 1, 1, 1], [1, 1, 0, 0]], rl: [-inf, -inf], ru: [1, 1], xu: [0, 1, 1, 1])
        for rules in [[.fixedColumns], [.fixedColumns, .probing]] as [Rules] {
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
            #expect(pre.columnOrigin == [1, 2, 3], "rules \(rules.rawValue)")
            #expect(pre.cliqueTable?.cliques == [[Self.lit(0), Self.lit(1), Self.lit(2)]], "rules \(rules.rawValue)")
            #expect(pre.cliqueTable?.origins == [.row], "rules \(rules.rawValue)")
        }
        for mode in [Presolve.Mode.full, .boundsOnly, .off] {
            for rules in [[.fixedColumns], [.fixedColumns, .probing], Rules.milp.union(.probing)] as [Rules] {
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                #expect(pre.cliqueTable == nil, "\(mode), rules \(rules.rawValue)")
            }
        }
        #expect(Presolve.identity(lp).cliqueTable == nil)
    }

    /// A run of mode `.reduceMILP` has a table, with or without `.probing` among its rules,
    /// empty where the reduced problem has no clique and for a run that found the problem
    /// infeasible; the same infeasible problem in mode `.full` has none.
    @Test func aRunOfModeReduceMILPHasATable() {
        let plain = Self.model([[2, 2], [1, 3]], rl: [-inf, -inf], ru: [4, 4])
        for rules in [[], [.fixedColumns], .milp, .all, Rules.milp.union(.probing)] as [Rules] {
            let pre = Presolve.run(plain, mode: .reduceMILP, options: .init(rules: rules))
            #expect(pre.cliqueTable != nil, "rules \(rules.rawValue)")
            #expect(pre.cliqueTable?.cliques.isEmpty == true, "rules \(rules.rawValue)")
        }
        let none = Self.model([[1, 1]], rl: [3], ru: [inf])
        let pre = Presolve.run(none, mode: .reduceMILP, options: .init(rules: Rules.milp.union(.probing)))
        if case .infeasible = pre.outcome {} else { Issue.record("the outcome is \(pre.outcome)") }
        #expect(pre.cliqueTable?.cliques.isEmpty == true)
        #expect(Presolve.run(none, mode: .full, options: .init(rules: Rules.milp.union(.probing))).cliqueTable == nil)
    }

    /// The edges of probing enter in reduced column indices and are merged: with column 0
    /// gone, `2·x1 + 2·x2 ≤ 3`, `2·x2 + 2·x3 ≤ 3` and `2·x1 + 2·x3 ≤ 3` (no row of ±1) give
    /// the one clique of the reduced columns 0, 1, 2; `2·x1 − 2·x2 ≤ 1` gives {x1, x̄2} with
    /// its complement kept. Without `.probing` the table of the same problem is empty.
    @Test func theProbingEdgesEnterInReducedColumnIndicesAndAreMerged() {
        let triangle = Self.model(
            [[1, 2, 2, 0], [0, 0, 2, 2], [0, 2, 0, 2]], rl: [-inf, -inf, -inf], ru: [3, 3, 3], xu: [0, 1, 1, 1])
        let with = Presolve.run(triangle, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        #expect(with.columnOrigin == [1, 2, 3])
        #expect(with.cliqueTable?.cliques == [[Self.lit(0), Self.lit(1), Self.lit(2)]])
        #expect(with.cliqueTable?.origins == [.merged])
        let without = Presolve.run(triangle, mode: .reduceMILP, options: .init(rules: [.fixedColumns]))
        #expect(without.cliqueTable?.cliques.isEmpty == true)

        let implication = Self.model([[1, 2, -2]], rl: [-inf], ru: [1], xu: [0, 1, 1])
        let pre = Presolve.run(implication, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        #expect(pre.columnOrigin == [1, 2])
        #expect(pre.cliqueTable?.cliques == [[Self.lit(0), Self.not(1)]])
        #expect(pre.cliqueTable?.origins == [.probing])
    }

    /// An edge with a literal on a column that has left, or that is no longer binary in the
    /// reduced problem, is dropped. Columns x, y, z, w, v: probing x finds the edges (x, y)
    /// and (x, v); probing y then fixes y at 0 (`y + z ≤ 1` with `y − z ≤ 0`). With
    /// `.fixedColumns`, y leaves in the pass after probing and the table has {x, v} in the
    /// reduced indices 0 and 3; with `.probing` alone y stays, fixed, and the table has
    /// {x, v} alone again. A workspace assembled without asking for the table has none.
    @Test func anEdgeOnAColumnThatLeftOrIsNoLongerBinaryIsDropped() {
        let lp = Self.model(
            [[2, 2, 0, 0, 0], [0, 1, 1, 0, 0], [0, 1, -1, 0, 0], [1, 0, 0, 1, 0], [1, 0, 0, -1, 0], [2, 0, 0, 0, 2]],
            rl: [Double](repeating: -inf, count: 6), ru: [3, 1, 0, 2, 1, 3])
        let (x, y, v) = (Self.lit(0), Self.lit(1), Self.lit(4))
        var workspace = PresolveWorkspace(
            lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        #expect(workspace.runPasses(stop: { false }) == nil)
        #expect(ProbingTests.pairs(workspace.probingEdges) == [[x, y], [x, v], [v, x]])
        let removed = workspace.assemble(withCliqueTable: true)
        #expect(removed.columnOrigin == [0, 2, 3, 4])
        #expect(removed.cliqueTable?.cliques == [[Self.lit(0), Self.lit(3)]])
        #expect(removed.cliqueTable?.origins == [.probing])
        #expect(workspace.assemble().cliqueTable == nil)
        let run = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
        #expect(run.cliqueTable?.cliques == [[Self.lit(0), Self.lit(3)]])

        let kept = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.probing]))
        #expect(kept.columnOrigin == [0, 1, 2, 3, 4])
        #expect(kept.reduced.xu == [1, 0, 1, 1, 1])
        #expect(kept.cliqueTable?.cliques == [[Self.lit(0), Self.lit(4)]])
    }

    /// A small model for the table: 3 to 8 columns, most of them binary, some fixed at 0 or
    /// at 1, some integer in [0, 2] or continuous in [0, 1]; 2 to 6 rows of two to four
    /// entries +1 or −1 (now and then one entry doubled), as packing, covering,
    /// partitioning and loose rows.
    static func binaryModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 6007 &+ 29)
        let n = rng.integer(in: 3...8)
        let m = rng.integer(in: 2...6)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        var integer: [Int32] = []
        for j in 0..<n {
            switch rng.integer(in: 0...11) {
            case 0: xu[j] = 0
            case 1: xl[j] = 1
            case 2: xu[j] = 2
            case 3: continue
            default: break
            }
            integer.append(Int32(j))
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            var pos = 0
            var neg = 0
            for _ in 0..<rng.integer(in: 2...min(4, n)) {
                let j = rng.integer(in: 0...(n - 1))
                guard row[j] == 0 else { continue }
                if rng.integer(in: 0...3) == 0 {
                    row[j] = -1
                    neg += 1
                } else {
                    row[j] = 1
                    pos += 1
                }
            }
            if rng.integer(in: 0...7) == 0, let j = row.firstIndex(where: { $0 != 0 }) { row[j] *= 2 }
            rows.append(row)
            switch rng.integer(in: 0...5) {
            case 0:
                rl.append(Double(pos - 1))
                ru.append(inf)
            case 1:
                rl.append(Double(1 - neg))
                ru.append(Double(1 - neg))
            case 2:
                rl.append(-inf)
                ru.append(Double(2 - neg))
            default:
                rl.append(-inf)
                ru.append(Double(1 - neg))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        return denseLP(rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: integer)
    }

    /// The runs of `theRestOfAResultIsWhatItWasBeforeTheGroup`.
    static let runs: [(String, Presolve.Mode, Rules)] = [
        ("reduceMILP/fixed+probing", .reduceMILP, [.fixedColumns, .probing]),
        ("reduceMILP/milp+probing", .reduceMILP, Rules.milp.union(.probing)),
        ("reduceMILP/milp", .reduceMILP, .milp),
        ("full/milp+probing", .full, Rules.milp.union(.probing)),
        ("boundsOnly/milp+probing", .boundsOnly, Rules.milp.union(.probing)),
    ]

    /// Everything but the new property is what it was before the group, bit for bit: over
    /// 320 models (200 of `binaryModel`, the families `fingerprintFamilies(lps: 10, mixed:
    /// 60)`) and the five runs of `runs`, the fingerprint of everything else a result shows
    /// (`ProbingTests.whole`) hashes to the number a scratch test computed on the tree
    /// before the group's first step (1600 lines). A table is there in mode `.reduceMILP`
    /// and nowhere else, and on these models it is not empty throughout.
    @Test func theRestOfAResultIsWhatItWasBeforeTheGroup() {
        var models: [(String, CompiledLP)] = []
        for seed in 0..<UInt64(200) { models.append(("binary \(seed)", Self.binaryModel(seed))) }
        models += ReviewMPR01Support.fingerprintFamilies(lps: 10, mixed: 60)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        var cliques = 0
        for (name, lp) in models {
            for (label, mode, rules) in Self.runs {
                // (PRE-23.5: `.integerRows` joined `Rules.all` after the number was recorded;
                // the runs keep the rule sets they were recorded with.)
                // (MPR-03.6: the same for `.doubletonEquations`, whose rule joined the pass of
                // mode `.reduceMILP` after the number was recorded; the number is unchanged.
                // With the member:
                // `PresolveMILPTests.theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule`.)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting([.integerRows, .doubletonEquations])))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(pre))\n", into: &hash)
                lines += 1
                #expect((pre.cliqueTable != nil) == (mode == .reduceMILP), "\(name), \(label)")
                cliques += pre.cliqueTable?.cliques.count ?? 0
            }
        }
        #expect(lines == 1600)
        // Repair of 2026-12-23 (`aChainOfFreeColumnSingletonsKeepsTheOptimum`): in mode
        // `.reduceMILP` M1 writes an end of a continuous column no further in than its row
        // gives it, a unit or two in the last place from where it wrote it before; with the
        // ends as before the number is the old one.
        // Before it the fingerprint was 10_678_624_405_203_931_432.
        // Repair of 2026-12-24 (§13.17 item 89, group findings of MPR-03): in mode `.reduceMILP` a
        // column that a rule fixes goes to the end as it was computed and not to that end moved
        // outward, and an end within the rounding of a column's own is no better than that one;
        // the runs of the other modes give the bits they gave.
        // Before it the fingerprint was 113_439_628_072_546_956.
        // Repair of 2026-12-24 (§13.17 item 100, `theDefaultSearchHasNoValueThatNoPointHas`): in
        // mode `.boundsOnly` the engine gets the end of a continuous column as it was computed and
        // no longer that end moved outward, and rule M1 reads the end of a column from the other
        // columns of its row at the ends they were moved out from, which in mode `.reduceMILP` is
        // where a rule puts a column that it fixes. Model by model over the planted, mixed and
        // leaving families (`fingerprintFamilies(lps: 50, mixed: 300)`): the runs of mode `.full`
        // give the bits they gave; in mode `.boundsOnly` bounds of continuous columns move, each
        // by no more than 1.5e-14 of the larger of 1 and its size, and nothing else; in mode
        // `.reduceMILP` a side, a cost or the constant of the objective and a few expanded values
        // move on up to three of the planted models, by no more than 1e-14. No outcome and no
        // structure changes, and with both changes taken out the number is the old one.
        // Before it the fingerprint was 15_352_990_714_084_571_898.
        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward.
        // Before it the fingerprint was 6_168_282_622_775_290_378.
        #expect(hash == 15_140_982_731_647_966_694)
        #expect(cliques > 50)
    }
}

// MARK: - PRB-02.6: the table by enumeration

extension CliqueTableTests {
    /// How many models the row asks for: 40 in a debug build, 200 else.
    #if DEBUG
    static let enumerationCount = 40
    #else
    static let enumerationCount = 200
    #endif

    /// The `seed`-th small binary model: 6 to 10 columns (one in twelve fixed at 0 or at 1),
    /// 4 to 9 rows of two to four entries +1 or -1. Packing rows `x + y + z <= 1` (with a
    /// complemented literal wherever an entry is -1) and implications `x - y <= 0`, covers
    /// `x + y >= 1`, partitions `x + y + z = 1`, and loose rows `x + y + z <= 2` and
    /// `x + y + z >= 1` over three or four entries, which are no cliques but let probing find
    /// edges: where two columns are forced to 1, a loose row forces a third to 0. Packings
    /// and implications come most often, so that most models stay feasible.
    static func enumerationModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 0x02_06)
        let n = rng.integer(in: 6...10)
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 1, count: n)
        for j in 0..<n where rng.integer(in: 0...11) == 0 {
            if rng.chance(0.75) { xu[j] = 0 } else { xl[j] = 1 }
        }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<rng.integer(in: 4...9) {
            let kind = rng.integer(in: 0...11)
            let size: Int
            switch kind {
            case 2, 3, 4: size = 2  // an implication
            case 7, 8, 9, 10: size = rng.integer(in: 3...min(4, n))  // loose
            default: size = rng.integer(in: 2...min(4, n))
            }
            var row = [Double](repeating: 0, count: n)
            var pos = 0
            var neg = 0
            var placed = 0
            while placed < size {
                let j = rng.integer(in: 0...(n - 1))
                guard row[j] == 0 else { continue }
                // A cover or loose row mostly has plain entries; packings and implications any sign.
                let negative = (2...4).contains(kind) ? placed == 1 : rng.integer(in: 0...3) == 0
                if negative { row[j] = -1; neg += 1 } else { row[j] = 1; pos += 1 }
                placed += 1
            }
            rows.append(row)
            switch kind {
            case 0, 1, 2, 3, 4:  // packing over literals: sum of literals <= 1 (2, 3, 4: x - y <= 0)
                rl.append(-inf)
                ru.append(Double(1 - neg))
            case 5:  // partition
                rl.append(Double(1 - neg))
                ru.append(Double(1 - neg))
            case 6:  // a cover of any size
                rl.append(Double(pos - 1))
                ru.append(inf)
            case 7, 8, 9, 10:  // loose: sum of literals <= 2
                rl.append(-inf)
                ru.append(Double(2 - neg))
            default:  // loose on the other side: sum of the complemented literals <= 2
                rl.append(Double(pos - 2))
                ru.append(inf)
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -2...2)) }
        return denseLP(
            rows: rows, rl: rl, ru: ru, c: c, xl: xl, xu: xu, integer: (0..<n).map { Int32($0) })
    }

    /// Every pair of literals inside a packing row of `lp`, a row of entries +1 and -1 over
    /// binary columns, recognised here by its own arithmetic and not by the table's scan. With
    /// P the plain entries and N the -1 entries, and each entry as a literal (x for +1, 1 - x
    /// for -1), the row's activity is the sum of those literals minus |N|, so the upper side
    /// `ru` makes them a packing exactly when `ru + |N| = 1`; with the opposite literals (1 - x
    /// for +1, x for -1) the activity is |P| minus their sum, so the lower side `rl` makes
    /// those a packing exactly when `|P| - rl = 1`. Both sides are tried on every row.
    static func packingPairs(of lp: CompiledLP) -> [(Literal, Literal)] {
        var entries = [[(Int, Double)]](repeating: [], count: lp.m)
        for j in 0..<lp.n {
            for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                entries[Int(lp.a.rowIndex[k])].append((j, lp.a.values[k]))
            }
        }
        let isInteger = lp.integerMask()
        var pairs: [(Literal, Literal)] = []
        for i in 0..<lp.m {
            let row = entries[i]
            guard row.count >= 2, row.allSatisfy({ abs($0.1) == 1 }) else { continue }
            guard row.allSatisfy({ isInteger[$0.0] && lp.xl[$0.0] == 0 && lp.xu[$0.0] == 1 }) else { continue }
            let plain = row.filter { $0.1 == 1 }.count
            let negative = row.count - plain
            var sides: [[Literal]] = []
            if lp.ru[i].isFinite, lp.ru[i] + Double(negative) == 1 {
                sides.append(row.map { Literal(column: Int32($0.0), complemented: $0.1 < 0) })
            }
            if lp.rl[i].isFinite, Double(plain) - lp.rl[i] == 1 {
                sides.append(row.map { Literal(column: Int32($0.0), complemented: $0.1 > 0) })
            }
            for literals in sides {
                for a in 0..<literals.count {
                    for b in (a + 1)..<literals.count { pairs.append((literals[a], literals[b])) }
                }
            }
        }
        return pairs
    }

    /// The row: on 200 small binary models (40 in debug), at most 10 columns, rows with
    /// coefficients +1 and -1, presolved with `[.fixedColumns, .probing]` in mode
    /// `.reduceMILP`. A run that ends `.infeasible` is one where the enumeration of the
    /// original has no point. Otherwise, with the table of the result and the enumeration of
    /// the reduced problem: (1) for every pair of literals, over the reduced columns and both
    /// polarities, that the table calls adjacent, no feasible point has both literals at 1;
    /// (2) every pair of literals inside a packing row of the reduced problem is adjacent;
    /// (3) every stored clique holds each literal once and at least two literals. The summary
    /// line shows what was compared, so that a run that compares nothing is seen.
    @Test func theTableIsSoundByEnumeration() {
        func value(_ l: Literal, _ point: [Double]) -> Double {
            l.complemented ? 1 - point[Int(l.column)] : point[Int(l.column)]
        }
        var infeasible = 0, withTable = 0, withPoints = 0, withProbingOrMerged = 0
        var byOrigin: [CliqueTable.Origin: Int] = [.row: 0, .probing: 0, .merged: 0]
        var adjacentPairs = 0, pointsAgainst = 0, packingPairs = 0, cliqueChecks = 0, failed = 0
        for seed in 0..<UInt64(Self.enumerationCount) {
            let lp = Self.enumerationModel(seed)
            let name = "seed \(seed) (\(lp.m) rows, \(lp.n) columns)"
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.fixedColumns, .probing]))
            if case .infeasible(let reason) = pre.outcome {
                infeasible += 1
                let truth = IntegerEnumeration.feasiblePoints(of: lp)
                #expect(truth?.isEmpty == true, "\(name): the run says infeasible (\(reason)), the enumeration has \(truth?.count ?? -1) points")
                if truth?.isEmpty != true { failed += 1 }
                continue
            }
            guard let table = pre.cliqueTable else {
                Issue.record("\(name): a run of mode .reduceMILP has no table")
                failed += 1
                continue
            }
            let reduced = pre.reduced
            guard let points = IntegerEnumeration.feasiblePoints(of: reduced) else {
                Issue.record("\(name): no enumeration of the reduced problem (\(reduced.m) rows, \(reduced.n) columns)")
                failed += 1
                continue
            }
            var bad = false
            if !table.cliques.isEmpty { withTable += 1 }
            if !points.isEmpty { withPoints += 1 }
            if table.origins.contains(where: { $0 != .row }) { withProbingOrMerged += 1 }
            for origin in table.origins { byOrigin[origin, default: 0] += 1 }

            // (3) each stored clique: at least two literals, each held once, one origin each.
            #expect(table.origins.count == table.cliques.count, "\(name): \(table.origins.count) origins for \(table.cliques.count) cliques")
            for (id, clique) in table.cliques.enumerated() {
                cliqueChecks += 1
                if clique.count < 2 || Set(clique).count != clique.count
                    || clique.contains(where: { $0.column < 0 || Int($0.column) >= reduced.n })
                {
                    bad = true
                    #expect(Bool(false), "\(name): clique \(id) \(clique) holds fewer than two literals, a repeated one, or a column outside the reduced problem")
                }
            }

            // (1) every adjacent pair of literals: no feasible point has both at 1.
            let literals = (0..<reduced.n).flatMap { j in
                [Literal(column: Int32(j), complemented: false), Literal(column: Int32(j), complemented: true)]
            }
            for a in 0..<literals.count {
                for b in (a + 1)..<literals.count where table.adjacent(literals[a], literals[b]) {
                    adjacentPairs += 1
                    #expect(table.adjacent(literals[b], literals[a]), "\(name): adjacency of \(literals[a]), \(literals[b]) is not symmetric")
                    for point in points {
                        pointsAgainst += 1
                        if value(literals[a], point) == 1 && value(literals[b], point) == 1 {
                            bad = true
                            #expect(Bool(false), "\(name): the table calls \(literals[a]) and \(literals[b]) adjacent, the feasible point \(point) of the reduced problem has both at 1")
                        }
                    }
                }
            }

            // (2) every pair of literals inside a packing row of the reduced problem is adjacent.
            for (a, b) in Self.packingPairs(of: reduced) {
                packingPairs += 1
                if !table.adjacent(a, b) {
                    bad = true
                    #expect(Bool(false), "\(name): \(a) and \(b) lie in a packing row of the reduced problem and are not adjacent")
                }
            }
            if bad { failed += 1 }
        }
        print("PRB-02.6 [.fixedColumns, .probing]: \(Self.enumerationCount) models: \(infeasible) infeasible, \(withPoints) with feasible points; tables not empty on \(withTable), a probing or merged clique on \(withProbingOrMerged); cliques by origin: \(byOrigin[.row] ?? 0) row, \(byOrigin[.probing] ?? 0) probing, \(byOrigin[.merged] ?? 0) merged; \(cliqueChecks) cliques checked; \(adjacentPairs) adjacent pairs checked against \(pointsAgainst) points; \(packingPairs) packing pairs checked; \(failed) failed")
        #expect(withTable * 2 >= Self.enumerationCount, "tables not empty on only \(withTable) of \(Self.enumerationCount) models")
        #expect(withProbingOrMerged * 2 >= Self.enumerationCount, "a probing or merged clique on only \(withProbingOrMerged) of \(Self.enumerationCount) models")
        #expect(adjacentPairs > 0 && pointsAgainst > 0 && packingPairs > 0, "nothing was compared")
    }
}
