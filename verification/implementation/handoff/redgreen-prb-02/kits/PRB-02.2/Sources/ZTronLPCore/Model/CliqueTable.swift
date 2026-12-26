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
}
