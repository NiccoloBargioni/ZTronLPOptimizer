// Probing on binary columns (specification v0.2 §7.9, group PRB-01).
//
// After Savelsbergh (1994). The rule `Presolve.Options.Rules.probing` runs in mode
// `.reduceMILP` after the pass loop: each binary column of the working problem is fixed at 1
// and at 0 on a `LinearPropagator` (§8.2), and what the two propagations show is concluded.
// What is concluded keeps every mixed-integer point of the working problem
// (`verification/lean/Probing.lean`, H2 to H6, in exact arithmetic).

/// A binary column or its complement: the literal of column x is 1 where x is 1, the
/// complemented literal x̄ is 1 where x is 0 (§7.9; the clique table of group PRB-02 holds
/// cliques of literals).
public struct Literal: Sendable, Hashable {
    /// The column, as an index into the problem the literal belongs to.
    public var column: Int32
    /// False for the column itself, true for its complement.
    public var complemented: Bool

    /// The literal of `column`, complemented or not.
    public init(column: Int32, complemented: Bool) {
        self.column = column
        self.complemented = complemented
    }
}

extension PresolveWorkspace {
    /// The columns probing takes, in the order it takes them (PRB-01.1): the binary columns
    /// of the working problem, the longest first, a tie to the lower index.
    ///
    /// Binary is: active, an integer column, working bounds exactly 0 and 1. That is a
    /// condition of soundness and not of economy: a continuous column and an integer column
    /// with other bounds have points that neither probe sees
    /// (`continuous_column_counterexample`, `wide_integer_column_counterexample` in
    /// `verification/lean/Probing.lean`). The length of a column is the number of its
    /// stored entries in active rows.
    ///
    /// The order depends on the working problem alone: no dictionary is walked and nothing
    /// is timed. O(stored entries of the binary columns + b·log b) for b binary columns.
    func probingOrder() -> [Int32] {
        let a = lp.a
        var columns: [(length: Int, column: Int32)] = []
        for j in 0..<lp.n where columnActive[j] && isInteger[j] && xl[j] == 0 && xu[j] == 1 {
            var length = 0
            for p in a.colStart[j]..<a.colStart[j + 1] where rowActive[Int(a.rowIndex[p])] { length += 1 }
            columns.append((length, Int32(j)))
        }
        columns.sort { $0.length != $1.length ? $0.length > $1.length : $0.column < $1.column }
        return columns.map(\.column)
    }
}
