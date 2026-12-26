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

/// What `Probing.conclude` made of the two probes of one column, and how it left the
/// propagator.
struct ProbeConclusion: Sendable {
    /// How the propagator stands after the conclusion.
    enum State: Sendable, Equatable {
        /// At a consistent base (nothing queued): the next column can be probed.
        case consistent
        /// The incumbent rule admits no point of the propagator's problem: both values of
        /// the column are infeasible, by the two probes or by the propagation of what one
        /// of them concluded.
        case infeasible
        /// The propagation of a conclusion passed its work limit. The bounds are valid and
        /// stay, rows are still queued, and no mark may be taken on this base for another
        /// probe: probing stops.
        case limit
    }

    var state: State = .consistent
    /// The value the probed column was fixed at: one probe was infeasible, so the column
    /// takes the other value.
    var fixedAt: Double? = nil
    /// The bounds of other columns that the hull of the two branches replaced, one for
    /// each side.
    var hullSides = 0
    /// The implications of the two probes as edges: pairs of literals that are not both 1
    /// at any mixed-integer point, the probed column's literal first, in the propagator's
    /// column indices. First those of the probe at 1, then those of the probe at 0, each by
    /// ascending column of the other literal.
    var edges: [(Literal, Literal)] = []
}

extension Probing {
    /// What follows from the two probes of one binary column (§7.9's table), written into
    /// the propagator, which is at its base when the function is called.
    ///
    /// - **Both probes infeasible** (PRB-01.3): no mixed-integer point (`.infeasible`;
    ///   `both_probes_infeasible` in `verification/lean/Probing.lean`). Nothing is written.
    /// - **One probe infeasible** (PRB-01.3): the column is fixed at the other value with
    ///   `fix`, and the fixing is propagated with `workLimit`; both stay in the propagator.
    ///   Every mixed-integer point is kept (`one_probe_infeasible_at_one`,
    ///   `one_probe_infeasible_at_zero`), whatever the other probe was: it may have ended at
    ///   its limit. A propagation that ends `.infeasible` says that the other value has no
    ///   point either; one that ends `.limit` leaves the column fixed and stops probing.
    /// - **Neither infeasible, both with bounds** (PRB-01.4): a column other than the probed
    ///   one whose bounds changed in both probes has, at every mixed-integer point, a value
    ///   between the smaller of its two lower bounds and the larger of its two upper bounds
    ///   (`hull_lower_valid`, `hull_upper_valid`). A side of that hull replaces the column's
    ///   bound only where it is tighter, one side at a time: `accepted` decides, and
    ///   `setBounds` writes what it returned. That condition is one of soundness: a hull
    ///   that is looser than the bound in place admits points the problem does not have
    ///   (`hull_loosening_counterexample`; `hull_upper_keeps`, `hull_lower_keeps` carry
    ///   the condition). A column that one probe alone changed keeps its bounds: the other
    ///   branch has the base's bound, and so has the hull. The hulls are then propagated
    ///   with `workLimit`, with the same three ends as the propagation of a fixing.
    /// - **Neither infeasible** (PRB-01.5): a binary column y that the probe x = 1 fixed
    ///   gives the edge (x, y) when it was fixed at 0 and (x, ȳ) when it was fixed at 1; the
    ///   probe x = 0 gives the same with x̄ (`edge_one_zero`, `edge_one_one`,
    ///   `edge_zero_zero`, `edge_zero_one`). The two literals of an edge are not both 1 at
    ///   any mixed-integer point. The other column has to be binary in the base, as it
    ///   stands after the hulls: the proofs need its bounds 0 and 1, and the clique table
    ///   (§7.9) holds literals of binary columns. A column that is fixed, the probed one
    ///   after a fixing or another one by a hull, gets no edge. Edges write nothing into
    ///   the propagator.
    /// - A probe that ended `.limit` concludes nothing by itself, and contributes nothing
    ///   to a hull and no edge; the other probe's implications are edges all the same.
    ///
    /// **Only a binary column is concluded on:** an integer column whose bounds in the
    /// propagator are exactly 0 and 1 when the function is called. For any other column
    /// the function returns with nothing concluded: a continuous column and an integer
    /// column with other bounds have points that neither probe sees
    /// (`continuous_column_counterexample`, `wide_integer_column_counterexample`).
    ///
    /// "Infeasible" is the propagator's judgement, with its allowances (§8.2); the proofs
    /// are about exact arithmetic, and `Probing.lean`, H7 (d), says what a point within
    /// the tolerance can cost.
    ///
    /// - Parameters:
    ///   - column: The probed column, an index into the propagator's problem.
    ///   - atZero: The outcome of its probe at 0.
    ///   - atOne: The outcome of its probe at 1.
    ///   - propagator: The propagator, at the base both probes started from.
    ///   - isInteger: Per column of the propagator's problem, whether it is an integer
    ///     column (`CompiledLP.integerMask()`).
    ///   - workLimit: The work the propagation of a conclusion may do.
    static func conclude(
        column: Int, atZero: ProbeOutcome, atOne: ProbeOutcome, on propagator: inout LinearPropagator,
        isInteger: [Bool], workLimit: Int
    ) -> ProbeConclusion {
        var conclusion = ProbeConclusion()
        guard isInteger[column], propagator.lower[column] == 0, propagator.upper[column] == 1 else {
            return conclusion
        }
        switch (atZero, atOne) {
        case (.infeasible, .infeasible):
            conclusion.state = .infeasible
            return conclusion
        case (.infeasible, _), (_, .infeasible):
            let value: Double = atZero == .infeasible ? 1 : 0
            propagator.fix(column: column, value: value)
            conclusion.fixedAt = value
            conclusion.state = state(of: propagator.propagate(workLimit: workLimit))
            return conclusion
        default:
            break
        }

        // The hull (PRB-01.4). Both lists ascend by column: one walk finds the columns
        // that both probes changed.
        if case .bounds(let zero) = atZero, case .bounds(let one) = atOne {
            var p = 0
            var q = 0
            while p < zero.count && q < one.count {
                if zero[p].column < one[q].column {
                    p += 1
                    continue
                }
                if zero[p].column > one[q].column {
                    q += 1
                    continue
                }
                let k = zero[p].column
                let hullLower = Swift.min(zero[p].lower, one[q].lower)
                let hullUpper = Swift.max(zero[p].upper, one[q].upper)
                p += 1
                q += 1
                guard k != column else { continue }
                let oldLower = propagator.lower[k]
                let oldUpper = propagator.upper[k]
                let range = oldUpper - oldLower
                let lower = propagator.accepted(
                    new: hullLower, old: oldLower, range: range, integer: isInteger[k], lowerSide: true)
                let upper = propagator.accepted(
                    new: hullUpper, old: oldUpper, range: range, integer: isInteger[k], lowerSide: false)
                guard lower != nil || upper != nil else { continue }
                // A side that `accepted` refused is given as no bound: nothing is written
                // on it.
                propagator.setBounds(column: k, lower: lower ?? -.infinity, upper: upper ?? .infinity)
                if propagator.lower[k] != oldLower { conclusion.hullSides += 1 }
                if propagator.upper[k] != oldUpper { conclusion.hullSides += 1 }
            }
            if conclusion.hullSides > 0 {
                conclusion.state = state(of: propagator.propagate(workLimit: workLimit))
            }
        }

        // The implications (PRB-01.5), read on the base as the hulls and their propagation
        // have left it: a column they fixed has nothing left to imply.
        if conclusion.state != .infeasible, propagator.lower[column] == 0, propagator.upper[column] == 1 {
            appendEdges(
                from: atOne, of: Literal(column: Int32(column), complemented: false), on: propagator,
                isInteger: isInteger, to: &conclusion.edges)
            appendEdges(
                from: atZero, of: Literal(column: Int32(column), complemented: true), on: propagator,
                isInteger: isInteger, to: &conclusion.edges)
        }
        return conclusion
    }

    /// The edges of one probe (PRB-01.5): for every other column that the probe fixed at 0
    /// or at 1 and that is binary in the base (an integer column whose bounds in the
    /// propagator are exactly 0 and 1 now), the pair of `literal` with that column's
    /// literal when it was fixed at 0, with its complement when it was fixed at 1. A probe
    /// that did not end with bounds gives none.
    private static func appendEdges(
        from outcome: ProbeOutcome, of literal: Literal, on propagator: LinearPropagator, isInteger: [Bool],
        to edges: inout [(Literal, Literal)]
    ) {
        guard case .bounds(let list) = outcome else { return }
        for bounds in list where bounds.column != Int(literal.column) {
            let k = bounds.column
            guard isInteger[k], propagator.lower[k] == 0, propagator.upper[k] == 1 else { continue }
            if bounds.lower == 0 && bounds.upper == 0 {
                edges.append((literal, Literal(column: Int32(k), complemented: false)))
            } else if bounds.lower == 1 && bounds.upper == 1 {
                edges.append((literal, Literal(column: Int32(k), complemented: true)))
            }
        }
    }

    /// The state a propagation of a conclusion leaves.
    private static func state(of result: LinearPropagator.Result) -> ProbeConclusion.State {
        switch result {
        case .consistent: return .consistent
        case .infeasible: return .infeasible
        case .limit: return .limit
        }
    }
}
