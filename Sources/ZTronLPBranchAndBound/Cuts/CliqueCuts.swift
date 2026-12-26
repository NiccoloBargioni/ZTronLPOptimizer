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

    /// The cut of a clique (row CUT-23.3): `Σ literals ≤ 1` written on the columns. A plain
    /// literal is `x_j` and gets +1; a complemented one is `1 − x_j`, gets −1 and moves its 1
    /// to the right-hand side: `Σ_plain x_j − Σ_complemented x_j ≤ 1 − (number complemented)`
    /// (`lsum_eq_cut`, `clique_iff_cut` of `verification/lean/CliqueCuts.lean`). The cut is
    /// of the family `.clique`, stored in `≥` form like every cut; its efficacy is not set.
    ///
    /// Every number is ±1 or a whole number of small magnitude, exact in doubles: the cut is
    /// the inequality itself, with nothing to relax for.
    ///
    /// **It holds at every mixed-integer point** where the literals are of binary columns, no
    /// literal is listed twice and no two are 1 together there, which is what a result of
    /// `growClique` on a valid table is (`cut_valid`). A list with a literal and its
    /// complement is still read rightly: the two terms cancel and the cut says that the
    /// others are 0 (`cut_with_both`). A list with a literal twice is no clique, and its cut
    /// (`2x ≤ 1`) is not valid: `CliqueTable.add` stores none, and `growClique` returns none.
    static func cliqueCut(_ clique: [Literal]) -> Cut {
        var complemented = 0
        for literal in clique where literal.complemented { complemented += 1 }
        return Cut(
            columns: clique.map(\.column), coefficients: clique.map { $0.complemented ? -1 : 1 },
            atMost: Double(1 - complemented), family: .clique)
    }

    /// §6.11: a cut is kept when the point misses it by more than this, 1e-6.
    static let minViolation = BranchAndBoundConstants.cliqueMinViolation

    /// A separation round of §6.11 (row CUT-23.4): the cuts of the cliques grown from the
    /// literals of `table` at `x`, at most `limit` of them.
    ///
    /// **What is tried.** The literals of `orderedLiterals(table:x:)` that are on a column
    /// of `lp` which is an integer column with bounds inside 0 to 1 (see **Validity**), in
    /// that order: each is a seed, and `growClique` grows its clique among the same
    /// literals. A clique is passed over
    /// - when it has one member: its cut is the bound of a column;
    /// - when it was seen before in this call. A clique is its set of literals, compared
    ///   sorted: the seeds of one clique grow it in different orders;
    /// - when a clique of origin `.row` in `table` holds all of its literals: where that row
    ///   holds, the cut holds (`contained_adds_nothing` of
    ///   `verification/lean/CliqueCuts.lean`), so it is no cut, and §6.11 leaves out a cut
    ///   that is a row of the problem. A table after `mergeEdges` can have lost a row's
    ///   clique to a larger one of origin `.merged`: the row's own cut is then not skipped
    ///   here, and is not violated at a point that meets the row;
    /// - when `x` misses its cut by `minViolation` or less.
    ///
    /// **What is returned.** The cuts of the others, as `cliqueCut` makes them, in the
    /// order of their seeds, until there are `limit`; none for a `limit` of 0 or less. The
    /// order is that of `orderedLiterals`, so the same table and point give the same cuts:
    /// the set of cliques seen is asked by key only. The efficacy of a cut is not set and
    /// nothing is cleaned: the round does both (`CutLoop.separate`).
    ///
    /// **Validity.** Each cut holds at every mixed-integer point of `lp` when `table` is a
    /// valid table of `lp`, or of a problem with the same columns of which `lp` is a
    /// restriction (bounds tightened, rows added): the literals of a result of `growClique`
    /// are pairwise adjacent and on different columns (`growClique_cut_valid`). The point
    /// decides which cuts are found, never whether one holds. A table that is wrong in one
    /// edge gives a cut that loses a point (`wrong_edge_cuts_off_feasible`), and nothing
    /// here can tell. What is checked is what can be: a literal on a column that is not an
    /// integer column of `lp`, or whose bounds in `lp` reach below 0 or above 1, is not a
    /// literal of `lp` and is left out (three such columns break a cut,
    /// `three_continuous_cut_off`). A column fixed at 0 or 1 since the table was built stays.
    ///
    /// Cost: `orderedLiterals` once; then for each seed one walk of `growClique` over all the
    /// literals, so the square of their number times the size of a clique in calls of
    /// `adjacent`, whatever `limit` is where few cuts are kept. No gate is looked at.
    ///
    /// - Parameters:
    ///   - x: the point to cut off, one value per structural column.
    ///   - limit: the most cuts to return.
    /// - Precondition: `lp.scaling == nil`; `x.count == lp.n`.
    static func cliqueCuts(lp: CompiledLP, x: [Double], table: CliqueTable, limit: Int) -> [Cut] {
        precondition(lp.scaling == nil, "CliqueCuts: the problem must be the unscaled one")
        precondition(x.count == lp.n, "CliqueCuts: one value per structural column, \(x.count) given for \(lp.n)")
        guard limit > 0 else { return [] }
        let isInteger = lp.integerMask()
        // Every literal listed is on a column below `x.count`, which is `lp.n`.
        let ordered = orderedLiterals(table: table, x: x).filter { literal in
            let j = Int(literal.column)
            return isInteger[j] && lp.xl[j] >= 0 && lp.xu[j] <= 1
        }
        var seen: Set<[Literal]> = []
        var cuts: [Cut] = []
        for seed in ordered {
            var clique = growClique(from: seed, among: ordered, table: table)
            guard clique.count >= 2 else { continue }
            // The table's order of literals: by column, the plain one first.
            clique.sort { a, b in a.column != b.column ? a.column < b.column : !a.complemented && b.complemented }
            guard seen.insert(clique).inserted else { continue }
            if isInARowClique(clique, of: table) { continue }
            let cut = cliqueCut(clique)
            guard cut.violation(at: x) > minViolation else { continue }
            cuts.append(cut)
            if cuts.count >= limit { break }
        }
        return cuts
    }

    /// Whether a clique of origin `.row` in `table` holds every literal of `clique`: the
    /// ids of the row cliques of its first literal, intersected with the id lists of the
    /// others, leave one. `false` for an empty list.
    ///
    /// - Complexity: one merge walk for each literal, over id lists that only shrink.
    static func isInARowClique(_ clique: [Literal], of table: CliqueTable) -> Bool {
        guard let first = clique.first else { return false }
        var common = table.cliquesOf(first).filter { table.origins[$0] == .row }
        for literal in clique.dropFirst() {
            if common.isEmpty { return false }
            let other = table.cliquesOf(literal)
            var both: [Int] = []
            var (p, q) = (0, 0)
            while p < common.count && q < other.count {
                if common[p] == other[q] {
                    both.append(common[p])
                    p += 1
                    q += 1
                } else if common[p] < other[q] {
                    p += 1
                } else {
                    q += 1
                }
            }
            common = both
        }
        return !common.isEmpty
    }
}
