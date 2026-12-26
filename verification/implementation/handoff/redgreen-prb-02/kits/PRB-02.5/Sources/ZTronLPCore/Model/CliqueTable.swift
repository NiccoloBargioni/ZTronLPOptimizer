// The clique table (specification v0.2 §7.9, group PRB-02).
//
// A clique is a set of literals of binary columns of which at most one is 1 at any
// mixed-integer point of a problem: Σ literals ≤ 1. The table holds the cliques of one
// problem, in that problem's column indices. What it stands on is proved in
// `verification/lean/CliqueTable.lean` (C1 to C5), over 0/1 values in exact arithmetic.

/// The cliques of a problem: sets of literals of binary columns of which at most one is 1
/// at any mixed-integer point (§7.9).
///
/// The table does not check a clique it is handed: what `add` stores is the caller's claim,
/// and every literal has to be on a binary column (an integer column with bounds exactly 0
/// and 1) of the problem the table is for. A value that is not 0 or 1 breaks what the table
/// concludes from pairs (`half_literals_counterexample`).
///
/// **The order of literals** is one total order, used wherever literals are sorted or taken
/// "lowest first": by column, and of the two literals of a column the plain one before the
/// complemented one. It is the order of the number `2·column + (complemented ? 1 : 0)`.
///
/// Nothing in the table depends on the iteration of a dictionary or a set: every list is a
/// sorted array.
public struct CliqueTable: Sendable {
    /// Where a clique came from.
    public enum Origin: Sendable, Hashable {
        /// A row that reads Σ literals ≤ 1 after complementing.
        case row
        /// An implication that probing found: an edge, a clique of two literals.
        case probing
        /// Edges merged into a larger clique.
        case merged
    }

    /// The cliques. Each is sorted in the order of literals and holds a literal once, at
    /// least two of them; no two cliques are equal. A clique's id is its index here.
    public private(set) var cliques: [[Literal]] = []
    /// The origin of each clique, by id.
    public private(set) var origins: [Origin] = []
    /// Per literal, at the index `index(of:)`: the ids of the cliques that hold it,
    /// ascending. As long as the highest literal a clique holds needs.
    private var ids: [[Int]] = []

    /// The empty table.
    public init() {}

    /// The place of a literal in the order of literals: `2·column`, and one more for the
    /// complemented literal. Not negative for a literal on a column that is not.
    static func index(of literal: Literal) -> Int {
        2 * Int(literal.column) + (literal.complemented ? 1 : 0)
    }

    /// Whether `a` comes before `b` in the order of literals (strictly).
    static func precedes(_ a: Literal, _ b: Literal) -> Bool { index(of: a) < index(of: b) }

    /// Stores a clique, sorted, under the next id, with its origin.
    ///
    /// Skipped, with nothing stored:
    /// - a clique of fewer than two literals, counted after a repeated literal has been
    ///   taken once. A stored clique holds each literal once: the sum of a list with a
    ///   repetition is not bounded by the pairwise test (`repeated_literal_counterexample`),
    ///   while the list without the repetition claims less than the list with it;
    /// - a clique that is already stored (the same literals); the stored one keeps its
    ///   origin;
    /// - a clique with a literal on a column below 0, which is no column.
    ///
    /// A clique that holds a literal and its complement is stored as it is: it is valid, and
    /// says that its other literals are 0 (`clique_with_both`).
    ///
    /// - Complexity: O(k·log k) for k literals, plus the comparison with the cliques of
    ///   its lowest literal, plus the growth of the id lists to the highest literal.
    public mutating func add(_ clique: [Literal], origin: Origin) {
        guard clique.count >= 2, clique.allSatisfy({ $0.column >= 0 }) else { return }
        var sorted = clique.sorted(by: Self.precedes)
        var kept = 1
        for k in 1..<sorted.count where sorted[k] != sorted[kept - 1] {
            sorted[kept] = sorted[k]
            kept += 1
        }
        sorted.removeLast(sorted.count - kept)
        guard sorted.count >= 2 else { return }
        for id in cliquesOf(sorted[0]) where cliques[id] == sorted { return }

        let id = cliques.count
        cliques.append(sorted)
        origins.append(origin)
        let top = Self.index(of: sorted[sorted.count - 1])
        if ids.count <= top { ids.append(contentsOf: repeatElement([], count: top + 1 - ids.count)) }
        for literal in sorted { ids[Self.index(of: literal)].append(id) }
    }

    /// The ids of the cliques that hold `literal`, ascending; empty for a literal that no
    /// clique holds. O(1) to find the list.
    public func cliquesOf(_ literal: Literal) -> [Int] {
        guard literal.column >= 0 else { return [] }
        let index = Self.index(of: literal)
        return index < ids.count ? ids[index] : []
    }

    /// Whether the table knows that `a` and `b` are not both 1 at a mixed-integer point:
    /// true when a clique holds both, or when one is the complement of the other, which no
    /// clique has to say (`compl_exclusive`); false for a literal and itself, which is 1
    /// with itself wherever it is 1 (`self_not_exclusive`).
    ///
    /// False says only that no stored clique holds the two: the complement of a literal
    /// inherits nothing, and nothing is deduced through a third literal.
    ///
    /// - Complexity: one merge walk over the two ascending id lists, O(their lengths).
    public func adjacent(_ a: Literal, _ b: Literal) -> Bool {
        if a.column == b.column { return a.complemented != b.complemented }
        let first = cliquesOf(a)
        let second = cliquesOf(b)
        var p = 0
        var q = 0
        while p < first.count && q < second.count {
            if first[p] == second[q] { return true }
            if first[p] < second[q] { p += 1 } else { q += 1 }
        }
        return false
    }

    /// Adds the cliques that the rows of `lp` are, with the origin `.row`, in one scan of
    /// the rows in their order; the table has to be the table of `lp`.
    ///
    /// A row counts when it has at least two stored entries, every one of them exactly +1
    /// or −1, on columns that are all binary in `lp`: integer columns with bounds exactly 0
    /// and 1. With P the columns of its +1 entries and N those of its −1 entries:
    ///
    /// - its ≤ side is a clique when `ru + |N| == 1`: the literals of P and the
    ///   complemented literals of N (`row_le_clique`, `row_le_exclusive`);
    /// - its ≥ side is a clique when `|P| − rl == 1`: the complemented literals of P and
    ///   the literals of N (`row_ge_clique`, `row_ge_exclusive`).
    ///
    /// Each side is read by itself, the ≤ side first: an equality row can give two cliques
    /// (`x + y = 1` gives {x, y} and {x̄, ȳ}). A side that is infinite gives none.
    ///
    /// The three conditions are conditions of soundness, and each is tested exactly:
    /// - the entries: by signs alone, `x + y − 2z ≤ 0` and `x/2 + y/2 ≤ 1` pass the count
    ///   and are no cliques (`sign_test_unsound_minus_two`, `sign_test_unsound_half`);
    /// - the columns: a column wider than 0 to 1, or one that can take a fraction, breaks
    ///   the exclusion or what is concluded from it (`wide_neg_not_exclusive`,
    ///   `continuous_pos_not_exclusive`, `half_literals_counterexample`);
    /// - the count: the side is compared with the whole number `1 − |N|` (or `|P| − 1`)
    ///   itself, not with a sum in doubles, in which a side a rounding away from the
    ///   count would pass (`1e-17 + 1` is 1).
    ///
    /// A clique the test does not see (`2x + y ≤ 1`, `coef_two_clique`; a side that is not
    /// whole; a row with a stored zero) is left out, and nothing false is said.
    ///
    /// - Complexity: O(stored entries of `lp`), plus the `add` of each clique found.
    public mutating func addRows(of lp: CompiledLP) {
        let isInteger = lp.integerMask()
        let rows = lp.aT
        var positive: [Int32] = []
        var negative: [Int32] = []
        for i in 0..<lp.m {
            let start = rows.colStart[i]
            let end = rows.colStart[i + 1]
            guard end - start >= 2 else { continue }
            positive.removeAll(keepingCapacity: true)
            negative.removeAll(keepingCapacity: true)
            var counts = true
            for p in start..<end {
                let j = rows.rowIndex[p]
                guard isInteger[Int(j)], lp.xl[Int(j)] == 0, lp.xu[Int(j)] == 1 else {
                    counts = false
                    break
                }
                if rows.values[p] == 1 {
                    positive.append(j)
                } else if rows.values[p] == -1 {
                    negative.append(j)
                } else {
                    counts = false
                    break
                }
            }
            guard counts else { continue }
            if lp.ru[i] == Double(1 - negative.count) {
                add(
                    positive.map { Literal(column: $0, complemented: false) }
                        + negative.map { Literal(column: $0, complemented: true) }, origin: .row)
            }
            if lp.rl[i] == Double(positive.count - 1) {
                add(
                    positive.map { Literal(column: $0, complemented: true) }
                        + negative.map { Literal(column: $0, complemented: false) }, origin: .row)
            }
        }
    }

    /// How many literals `mergeEdges()` tries on one edge (§7.9): 32,
    /// `CoreConstants.cliqueMergeLimit`.
    static let mergeLimit = CoreConstants.cliqueMergeLimit

    /// Stores each edge, a pair of literals that are not both 1 at any mixed-integer
    /// point, as a clique of two literals with the origin `.probing`, through `add`: the
    /// same pair in either order, or given twice, is stored once; a pair that a stored
    /// clique of two already is keeps that clique's origin; a pair of a literal with itself
    /// is no clique and is skipped.
    public mutating func add(edges: [(Literal, Literal)]) {
        for (a, b) in edges { add([a, b], origin: .probing) }
    }

    /// Grows the edges into larger cliques, then removes every clique that is contained in
    /// another.
    ///
    /// **An edge** is a stored clique of two literals with the origin `.probing`. Each is
    /// grown by itself, on the table as it stands when the function is called: a literal
    /// joins when it is adjacent to every member the clique has by then, through a stored
    /// clique. The literals of a valid table are 0/1 valued and pairwise not both 1, so the
    /// grown clique is valid (`grow_clique`, `merged_valid`). A clique never grows by a
    /// literal of a column it already holds: not by a member, which would repeat it, and
    /// not by a member's complement, which would be valid and says only that the other
    /// members are 0.
    ///
    /// **The literals tried** on an edge are those that share a stored clique with its
    /// lowest member, in the order of literals, the lowest first; any literal adjacent to
    /// all members is among them. At most `mergeLimit` of them are tried: a literal of a
    /// column the clique holds is passed over and does not count, every other one counts,
    /// whether it joins or not. At the limit the clique stays as far as it has grown.
    ///
    /// **The table afterwards** holds, in this order: the cliques that were no edges, as
    /// they were ordered; the cliques grown from edges, with the origin `.merged`, in the
    /// order of the edges they grew from (by lowest member, then by the other); the edges
    /// that did not grow, in the same order, still `.probing`. Of equal cliques the first
    /// stays, with its origin. Then every clique that another, different clique of the
    /// table contains is removed, whatever its origin: the larger one answers for each of
    /// its pairs (`share_without_contained`), and a clique is never removed for a copy of
    /// itself, since no two stored cliques are equal (`share_lost_when_C_is_D`). The ids
    /// are those of the new order.
    ///
    /// The pairs the table calls adjacent are the same before and after. The result does
    /// not depend on the order in which the edges were added, only on which cliques were
    /// no edges, in their order, and on the set of edges. A second call changes nothing.
    ///
    /// - Complexity: per distinct lowest member, the literals of its cliques, sorted; per
    ///   edge at most `mergeLimit` tries, each one walk of `adjacent` per member; then, per
    ///   clique, the intersection of its literals' id lists.
    public mutating func mergeEdges() {
        var edges: [Int] = []
        var merged = CliqueTable()
        for id in cliques.indices {
            if origins[id] == .probing && cliques[id].count == 2 {
                edges.append(id)
            } else {
                merged.add(cliques[id], origin: origins[id])
            }
        }
        edges.sort { first, second in
            let a = cliques[first]
            let b = cliques[second]
            return a[0] != b[0] ? Self.precedes(a[0], b[0]) : Self.precedes(a[1], b[1])
        }

        var lowest: Literal? = nil
        var candidates: [Literal] = []
        var kept: [[Literal]] = []
        for id in edges {
            var clique = cliques[id]
            // Consecutive edges share their lowest member: its list is made once.
            if lowest != clique[0] {
                lowest = clique[0]
                candidates = neighbours(of: clique[0])
            }
            var tried = 0
            for candidate in candidates {
                if clique.contains(where: { $0.column == candidate.column }) { continue }
                guard tried < Self.mergeLimit else { break }
                tried += 1
                if clique.allSatisfy({ adjacent(candidate, $0) }) { clique.append(candidate) }
            }
            if clique.count > 2 {
                merged.add(clique, origin: .merged)
            } else {
                kept.append(clique)
            }
        }
        for clique in kept { merged.add(clique, origin: .probing) }

        var result = CliqueTable()
        for id in merged.cliques.indices where !merged.isContainedInAnother(id) {
            result.add(merged.cliques[id], origin: merged.origins[id])
        }
        self = result
    }

    /// The literals that share a stored clique with `literal`, on other columns than its
    /// own, each once, in the order of literals.
    private func neighbours(of literal: Literal) -> [Literal] {
        var all: [Literal] = []
        for id in cliquesOf(literal) {
            for other in cliques[id] where other.column != literal.column { all.append(other) }
        }
        all.sort(by: Self.precedes)
        var count = 0
        for k in all.indices where k == 0 || all[k] != all[count - 1] {
            all[count] = all[k]
            count += 1
        }
        all.removeLast(all.count - count)
        return all
    }

    /// Whether another stored clique holds every literal of clique `id`: the id lists of
    /// its literals, intersected, hold an id besides its own. No two stored cliques are
    /// equal, so that other clique is a larger one.
    private func isContainedInAnother(_ id: Int) -> Bool {
        let clique = cliques[id]
        var common = cliquesOf(clique[0])
        for literal in clique.dropFirst() {
            guard common.count > 1 else { break }
            let other = cliquesOf(literal)
            var both: [Int] = []
            var p = 0
            var q = 0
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
        return common.count > 1
    }
}

extension PresolveWorkspace {
    /// The clique table of the reduced problem this workspace has arrived at (§7.9,
    /// PRB-02.5), in the reduced problem's column indices: the cliques its rows are
    /// (`addRows(of:)`), the edges of probing, then `mergeEdges()`. `assemble` calls it for
    /// the result of a run of mode `.reduceMILP`.
    ///
    /// **The edges** are `probingEdges`, in the workspace's column indices, which are the
    /// given problem's. An edge is taken, with each literal on its column's reduced index,
    /// when both of its columns are in the reduced problem and binary there: integer
    /// columns with bounds exactly 0 and 1. It is dropped
    /// - when a column of it has left the problem since probing found it: its exclusion
    ///   needs that column's value, which the reduced problem does not have; the rows of
    ///   the reduced problem keep what the edge said, and dropping it claims nothing
    ///   (`removed_edge_example`);
    /// - when a column of it is in the reduced problem and no longer binary (probing, or
    ///   the pass after it, fixed it and no rule removed it): the table holds literals of
    ///   binary columns only.
    ///
    /// An edge that is taken was valid for the working problem when probing found it; the
    /// reduced problem's points expand to points of that problem with the same values on
    /// the columns that stayed, so it is valid in the reduced problem
    /// (`clique_in_reduced`, `valid_in_reduced`, on the expansion that
    /// `verification/lean/MILPReduction.lean` states for the rules). The same implication
    /// found from both of its columns is in `probingEdges` twice and in the table once.
    ///
    /// - Parameters:
    ///   - reduced: The reduced problem of `assemble`.
    ///   - columnOrigin: The workspace's column of each reduced column.
    /// - Complexity: `addRows(of:)` and `mergeEdges()`, plus O(n + edges).
    func cliqueTable(of reduced: CompiledLP, columnOrigin: [Int32]) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: reduced)
        if !probingEdges.isEmpty {
            let isInteger = reduced.integerMask()
            // The reduced index of each column that is binary in the reduced problem; −1
            // for a column that has left and for one that is not binary there.
            var binaryIndex = [Int32](repeating: -1, count: lp.n)
            for (k, origin) in columnOrigin.enumerated() where isInteger[k] && reduced.xl[k] == 0 && reduced.xu[k] == 1 {
                binaryIndex[Int(origin)] = Int32(k)
            }
            var edges: [(Literal, Literal)] = []
            edges.reserveCapacity(probingEdges.count)
            for (first, second) in probingEdges {
                let a = binaryIndex[Int(first.column)]
                let b = binaryIndex[Int(second.column)]
                guard a >= 0, b >= 0 else { continue }
                edges.append(
                    (
                        Literal(column: a, complemented: first.complemented),
                        Literal(column: b, complemented: second.complemented)
                    ))
            }
            table.add(edges: edges)
        }
        table.mergeEdges()
        return table
    }
}
