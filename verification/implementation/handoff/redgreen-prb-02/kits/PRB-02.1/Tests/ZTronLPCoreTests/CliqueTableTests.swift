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
}
