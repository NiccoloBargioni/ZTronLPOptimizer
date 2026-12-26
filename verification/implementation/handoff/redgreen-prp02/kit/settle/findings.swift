
// MARK: - Group PRP-02: the trail and undo (review of 2026-12-19)
//
// Report: verification/implementation/handoff/review-prp02/report.md. What became of each
// finding: SETTLED.md beside it. Each test says what should hold and fails as the code stands.

extension PropagationReviewFindingTests {
    /// a − b ≥ 0, b − c ≥ 0, a ≤ 5 over continuous a, b, c in [0, 100]: one propagation lowers
    /// the three upper bounds, one change each, so its trail has the height 3.
    private static func chain() -> CompiledLP {
        let inf = Double.infinity
        return problem(
            rows: [[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl: [0, 0, -inf], ru: [inf, inf, 5], xl: [0, 0, 0],
            xu: [100, 100, 100])
    }

    /// Finding 1 (high), a sentence of `undo(to:)` that the code does not keep: its parameter
    /// is "a value that `mark()` returned … Anything else stops the process". The
    /// precondition only asks for 0 ≤ mark ≤ the height. Here no mark was ever taken and the
    /// trail is undone to 1, in the middle of what one propagation did.
    /// FAILS: the call returns. a keeps its bound of 5 and a little, b and c are back at 100,
    /// the queue is empty, and the next `propagate` says `.consistent` there (a new
    /// propagator gives 5.0000001, 5.0000003, 5.0000005).
    @Test func anUndoToANumberThatIsNoMarkStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationReviewFindingTests.chain())
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: 1)
        }
    }

    /// Finding 1 again, at the height the trail has: a bound set by the caller has queued two
    /// rows, no mark was taken there, and the undo empties the queue.
    /// FAILS: the call returns, and the next `propagate` says `.consistent` with the upper
    /// bounds 2, 5.0000003, 5.0000005 where a ≤ 2 implies 2, 2.0000002, 2.0000004.
    @Test func anUndoToAHeightWhereNoMarkWasTakenStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationReviewFindingTests.chain())
            _ = propagator.propagate(workLimit: .max)
            propagator.setBounds(column: 0, lower: 0, upper: 2)
            propagator.undo(to: propagator.trail.count)
        }
    }

    /// Finding 1 again, a spent mark: the mark 4 is taken, the trail is undone to 3 and grows
    /// to another 4 and beyond. The 4 of then is not a mark of this trail.
    /// FAILS: the call returns, with bounds of another history and an empty queue.
    @Test func anUndoToASpentMarkStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationReviewFindingTests.chain())
            _ = propagator.propagate(workLimit: .max)
            let outer = propagator.mark()
            propagator.fix(column: 2, value: 1)
            let spent = propagator.mark()
            propagator.undo(to: outer)
            propagator.fix(column: 1, value: 3)
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: spent)
        }
    }

    /// Finding 2 (medium): a propagator that never takes a mark has nothing to undo to, and
    /// still keeps an entry of the trail for every change and, beside it, a saved row of
    /// activities for every stored entry of the changed column (24 and 64 bytes). The cut
    /// loop and the implied column bounds of the presolve use the propagator that way. The
    /// repair the review names, to record nothing before the first `mark()`, departs from the
    /// letter of row PRP-02.1 ("every bound change … pushes"): the owner's choice.
    /// FAILS: three entries after one propagation of the chain.
    @Test func aPropagatorThatNeverMarksKeepsNoTrail() {
        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.isEmpty)
    }

    /// Finding 4 (low): the crossing row outlives an undo of the tightening that it names,
    /// when another column is crossed after the undo. Row 0 is 2y − z = 0 over integers y in
    /// [0, 1] and z in [0, 2]; row 1 is x ≤ 1, with x continuous and its bounds crossed by
    /// the problem, at the very edge of the room that the rule gives. Raising x's lower bound
    /// by one place takes the crossing away (the room is rounded from the bounds), so a
    /// propagation runs, and `fix(z, 1)` crosses y through row 0. After the undo x is crossed
    /// as it was at the mark.
    /// FAILS: `.infeasible(row: 0)`, the row of a tightening that is undone; a propagator
    /// that never made the changes says `.infeasible(row: 1)`.
    @Test func anUndoneCrossingRowIsForgottenWhileAnotherColumnIsCrossed() {
        let lp = Self.problem(
            rows: [[2, -1, 0], [0, 0, 1]], rl: [0, -.infinity], ru: [0, 1],
            xl: [0, 0, 2.9802322387695314e-12], xu: [1, 2, -1.999970197682053e-07], integerColumns: [0, 1])
        var untouched = LinearPropagator(lp)
        #expect(untouched.propagate(workLimit: .max) == .infeasible(row: 1))
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 1))
        let mark = propagator.mark()
        propagator.setBounds(column: 2, lower: 2.9802322387695318e-12, upper: .infinity)
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.undo(to: mark)
        #expect(propagator.lower == untouched.lower && propagator.upper == untouched.upper)
        #expect(propagator.propagate(workLimit: .max) == untouched.propagate(workLimit: .max))
    }
}
