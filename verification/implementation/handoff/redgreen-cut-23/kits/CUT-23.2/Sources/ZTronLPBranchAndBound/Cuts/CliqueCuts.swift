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

    /// A clique grown greedily from `seed` (row CUT-23.2): the seed, then each literal of
    /// `ordered`, in that order, that is adjacent in `table` to every member the clique has by
    /// then and is not the complement of one.
    ///
    /// **What comes back**: the seed first, then the members in the order they were offered.
    /// No literal twice and no two on one column; every pair adjacent in `table`
    /// (`growClique_inv` of `verification/lean/CliqueCuts.lean`, whatever the order of
    /// `ordered`). So in a valid table, on binary columns, at most one member is 1 at any
    /// mixed-integer point, and the cut of the members holds there (`growClique_cut_valid`).
    /// The result is as valid as the table: one wrong edge gives a clique whose cut loses a
    /// point (`wrong_edge_cuts_off_feasible`).
    ///
    /// **A literal of a column the clique holds is passed over.** A member offered again is
    /// not adjacent to itself. A member's complement is adjacent to it in the table's sense,
    /// and a clique with both would be valid; but it says only that its other members are 0
    /// (`cut_with_both`), which is no sum to cut with, and the row leaves it out. The seed
    /// need not be in `ordered`, nor in the table: a seed that nothing offered is adjacent to
    /// comes back alone.
    ///
    /// - Complexity: for each literal offered, one `adjacent` for each member.
    static func growClique(from seed: Literal, among ordered: [Literal], table: CliqueTable) -> [Literal] {
        var clique = [seed]
        for candidate in ordered {
            if clique.contains(where: { $0.column == candidate.column }) { continue }
            if clique.allSatisfy({ table.adjacent(candidate, $0) }) { clique.append(candidate) }
        }
        return clique
    }
}
