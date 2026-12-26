// Findings of the closing review of group PRP-01 (2026-12-17) that are not repaired: both are
// low, and no bound or verdict is wrong because of them. Each test says what should hold and
// fails as the code stands. The suite fails on purpose and is not part of the filter
// `PropagationTests`. A test leaves this file when its finding is repaired or decided.
// Report: verification/implementation/handoff/review-prp01-group/report.md.
//
// The findings of the review of group PRP-02 (2026-12-19; one high, one medium, one low) are in
// a section of their own at the end of the file, with their report named there.

import Testing
@testable import ZTronLPCore

@Suite("LinearPropagator: findings of the group review")
struct PropagationReviewFindingTests {
    private static func problem(
        rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double], integerColumns: [Int32] = []
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { triplets.append((row: i, col: j, value: value)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, triplets),
            c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns)
    }

    /// G1. `.consistent` is not a fixed point where a bound is very large (the documentation of
    /// `tighten(row:)` and `Result.consistent` says so since the review). A dominant term that one
    /// call takes out of the running sums leaves its last places in E′ for that call only, so a
    /// second call gives bounds that are tighter by far more than the threshold.
    /// FAILS: x ends in [−16.65, 18.65]; one more `tighten(row: 0)` gives [−2.0000002, 4.0000002].
    @Test func consistentMeansThatNoRowHasMoreToGive() {
        let lp = Self.problem(rows: [[1, 1]], rl: [0], ru: [5], xl: [-1e28, 1], xu: [1e28, 2])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        var again = propagator
        again.tighten(row: 0)
        #expect(again.lower == propagator.lower)
        #expect(again.upper == propagator.upper)
        #expect(again.queue.isEmpty)
    }

    /// G1 again, at a bound of 1e20 given through the API (the MPS and LP readers make it infinite), in a
    /// row of 100,001 entries.
    /// FAILS: x ends in about [−0.04, 5.04]; one more `tighten(row: 0)` gives about [−0.01, 5.01].
    @Test func consistentMeansThatALongRowHasNoMoreToGive() {
        let n = 100_000
        let ones = [Double](repeating: 1, count: n)
        let lp = Self.problem(
            rows: [[1] + ones], rl: [Double(n)], ru: [Double(n) + 5], xl: [-1e20] + ones, xu: [1e20] + ones)
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        var again = propagator
        again.tighten(row: 0)
        #expect(again.lower[0] == propagator.lower[0])
        #expect(again.upper[0] == propagator.upper[0])
    }

    /// G2. §8.2 and row PRP-01.5: the row named is "the row that fails or whose `tighten` crossed a
    /// column"; the first row of the column is for one "crossed before any row was processed".
    /// `tighten(row:)` is public and does not note the row: only `propagate` does.
    /// FAILS: row 0 is named, which crossed nothing (the same rows through `propagate` name row 1).
    @Test func aCrossingMadeByACallOfTightenNamesItsRow() {
        let lp = Self.problem(
            rows: [[1, 1], [2, 0]], rl: [-.infinity, 1], ru: [10, 1], xl: [0, 0], xu: [1, 1], integerColumns: [0, 1])
        var propagator = LinearPropagator(lp)
        propagator.tighten(row: 1)
        #expect(propagator.lower[0] == 1 && propagator.upper[0] == 0)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 1))
    }
}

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
