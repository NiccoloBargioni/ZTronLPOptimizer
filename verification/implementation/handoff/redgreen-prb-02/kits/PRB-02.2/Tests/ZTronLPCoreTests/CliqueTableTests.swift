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
}
