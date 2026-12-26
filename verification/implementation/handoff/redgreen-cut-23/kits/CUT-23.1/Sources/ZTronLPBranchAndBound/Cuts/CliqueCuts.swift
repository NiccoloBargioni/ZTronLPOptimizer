// Clique cuts (specification v0.2 §6.11, group CUT-23): from the clique table of a problem
// (§7.9, `CliqueTable`) and a point of its relaxation, the cuts `Σ literals of a clique ≤ 1`
// that the point violates. What a cut stands on is proved in
// `verification/lean/CliqueCuts.lean` (K1 to K5), in exact arithmetic.

import ZTronLPCore

/// The separator of clique cuts (§6.11).
enum CliqueCuts {
    /// §6.11: a literal is taken when its value at the point exceeds this, 0.05.
    static let literalFloor = BranchAndBoundConstants.cliqueLiteralFloor

    /// The literals of the cliques of `table` whose value at `x` exceeds `literalFloor`, the
    /// highest value first (row CUT-23.1): the order in which the separator takes its seeds
    /// and tries the members of a clique.
    ///
    /// **The value** of a literal is `x[column]`, and `1 − x[column]` for a complemented one.
    /// **Ties** go by column, the lower first, and of the two literals of a column the plain
    /// one first: the table's order of literals. So the order is total, and the result is
    /// determined by the set of literals the table holds and by `x`: not by the order of the
    /// cliques, nor by that of a dictionary (none is used).
    ///
    /// A literal that several cliques hold is listed once. Left out: a literal whose value
    /// does not exceed the floor (a value of exactly 0.05, and one that is not a number), and
    /// a literal on a column that `x` does not have, which is no literal of the point's
    /// problem. Leaving a literal out costs cuts and never a valid one's validity.
    ///
    /// - Complexity: O(the literals stored in the table's cliques, plus `x.count`), and the
    ///   sort of those listed.
    static func orderedLiterals(table: CliqueTable, x: [Double]) -> [Literal] {
        // Each literal once: a flag at its place in the order of literals, 2·column and one
        // more for the complemented one.
        var listed = [Bool](repeating: false, count: 2 * x.count)
        var found: [(literal: Literal, value: Double)] = []
        for clique in table.cliques {
            for literal in clique {
                let column = Int(literal.column)
                guard column >= 0, column < x.count else { continue }
                let place = 2 * column + (literal.complemented ? 1 : 0)
                if listed[place] { continue }
                listed[place] = true
                let value = literal.complemented ? 1 - x[column] : x[column]
                if value > literalFloor { found.append((literal, value)) }   // false for a NaN
            }
        }
        found.sort { a, b in
            if a.value != b.value { return a.value > b.value }
            if a.literal.column != b.literal.column { return a.literal.column < b.literal.column }
            return !a.literal.complemented && b.literal.complemented
        }
        return found.map(\.literal)
    }
}
