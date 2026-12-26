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

/// What one probe found (PRB-01.2): a binary column fixed at one of its values on a
/// propagator, and propagated.
enum ProbeOutcome: Sendable, Equatable {
    /// The working bounds of one column at the end of a probe.
    struct Bounds: Sendable, Equatable {
        /// The column, as an index into the propagator's problem.
        var column: Int
        var lower: Double
        var upper: Double
    }

    /// The propagation ended `.infeasible`: the incumbent rule admits no point of the
    /// propagator's problem with the column at the value (§8.2).
    case infeasible
    /// The propagation passed its work limit. Nothing is known: such a probe concludes
    /// nothing by itself.
    case limit
    /// The propagation ended `.consistent`: every column whose bounds changed since the
    /// mark, the probed column among them, each once and in ascending column order, with
    /// the bounds it ended with. They hold at every admitted point with the column at the
    /// value. A column that is not listed kept the bounds of the base.
    case bounds([Bounds])
}

/// The probe and what is concluded from two of them (§7.9), as functions on a
/// `LinearPropagator`; `PresolveWorkspace.probeAll()` drives them.
enum Probing {
    /// One probe (PRB-01.2): `mark`, `fix` the column at `value`, `propagate`, read the
    /// outcome, `undo(to:)`. Afterwards the propagator's bounds, activities and queue are
    /// those it had before, bit for bit; only its `work` has grown (by the propagation and
    /// by the undo).
    ///
    /// The caller propagates the base to `.consistent` first: a mark taken with rows queued
    /// puts those rows ahead of every probe (the review of PRP-02, §13.17 item 53).
    ///
    /// - Parameters:
    ///   - column: A column of the propagator's problem. Probing takes binary columns only;
    ///     the function itself fixes whatever column it is given.
    ///   - value: The value to fix it at, 0 or 1 for a binary column.
    ///   - propagator: The propagator, at its base.
    ///   - workLimit: The work the propagation may do (`LinearPropagator.propagate`).
    /// - Complexity: the propagation, plus O(k·log k) for k changes of bounds.
    static func probe(
        column: Int, value: Double, on propagator: inout LinearPropagator, workLimit: Int
    ) -> ProbeOutcome {
        let mark = propagator.mark()
        propagator.fix(column: column, value: value)
        let outcome: ProbeOutcome
        switch propagator.propagate(workLimit: workLimit) {
        case .infeasible:
            outcome = .infeasible
        case .limit:
            outcome = .limit
        case .consistent:
            // One entry of the trail is one change of a column: a column can be there more
            // than once, and is reported once.
            var columns: [Int] = []
            columns.reserveCapacity(propagator.trail.count - mark)
            for entry in propagator.trail[mark...] { columns.append(Int(entry.column)) }
            columns.sort()
            var bounds: [ProbeOutcome.Bounds] = []
            var last = -1
            for k in columns where k != last {
                bounds.append(.init(column: k, lower: propagator.lower[k], upper: propagator.upper[k]))
                last = k
            }
            outcome = .bounds(bounds)
        }
        propagator.undo(to: mark)
        return outcome
    }
}
