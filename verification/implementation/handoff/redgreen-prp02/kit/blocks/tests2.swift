    /// Row PRP-02.2: after `fix`, `propagate` and `undo` the bounds equal their saved copies
    /// with `==`. On the example the first propagation gives x2 a finite upper bound; the
    /// fix of x0 then moves bounds of two columns. After the undo the trail has the height
    /// of the mark, the queue is empty as it was at the mark, a propagation finds nothing,
    /// and the work has grown by the stored entries of the columns put back.
    @Test func undoRestoresTheBounds() {
        var propagator = LinearPropagator(Self.example())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count >= mark + 2)
        #expect(propagator.lower != lower || propagator.upper != upper)
        let entriesPutBack = propagator.trail[mark...].reduce(0) {
            $0 + propagator.lp.a.range(ofColumn: Int($1.column)).count
        }
        let workBefore = propagator.work
        propagator.undo(to: mark)
        #expect(propagator.lower == lower)
        #expect(propagator.upper == upper)
        #expect(propagator.trail.count == mark && propagator.mark() == mark)
        #expect(propagator.queue.isEmpty)
        #expect(propagator.work == workBefore + entriesPutBack)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(Self.isAtAFixedPoint(propagator))
    }

    /// `2x − y = 0` with x an integer in [0, 1] and y an integer in [0, 2], and beside it
    /// `z ≤ 5` with z continuous in [0, 10], which the row's example does not need and the
    /// last lines of the test do.
    private static func crossingModel() -> CompiledLP {
        problem(
            [[2, -1, 0], [0, 0, 1]], rl: [0, -.infinity], ru: [0, 5], xl: [0, 0, 0], xu: [1, 2, 10],
            integerColumns: [0, 1])
    }

    /// Row PRP-02.2: `fix(y, 1)` and `propagate` give `.infeasible(row: 0)` with x in [1, 0];
    /// after `undo` a `propagate` is `.consistent` at the saved bounds. And the crossing row
    /// is forgotten: a column that is then crossed from outside is reported on its own row,
    /// row 1, where a propagator that still remembered would name row 0.
    @Test func anUndoneCrossingIsForgotten() {
        var propagator = LinearPropagator(Self.crossingModel())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        #expect(propagator.lower[0] == 1 && propagator.upper[0] == 0)
        // It is reported again while the crossing stands.
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.lower == lower && propagator.upper == upper)
        // z crossed by the caller: the first row of the crossed column is named.
        propagator.setBounds(column: 2, lower: 8, upper: 3)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 1))
    }

    /// The same when the mark is taken on the new propagator, with its rows still queued:
    /// the undo leaves them queued, and the propagation that follows is the first one.
    @Test func anUndoneCrossingIsForgottenWithRowsQueuedAtTheMark() {
        var propagator = LinearPropagator(Self.crossingModel())
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        #expect(mark == 0 && propagator.queue.rows == [0, 1])
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .infeasible(row: 0))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.queue.rows == [0, 1])
        var fresh = LinearPropagator(Self.crossingModel())
        #expect(fresh.propagate(workLimit: .max) == .consistent)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.lower, fresh.lower) && Self.sameBits(propagator.upper, fresh.upper))
    }

    /// x + y ≤ 4 and z − x ≤ 0 over continuous columns in [0, 10]: a first propagation
    /// brings the three upper bounds to 4 and a little.
    private static func queuedModel() -> CompiledLP {
        problem([[1, 1, 0], [-1, 0, 1]], rl: [-.infinity, -.infinity], ru: [4, 0], xl: [0, 0, 0], xu: [10, 10, 10])
    }

    /// The first point of the review of PRP-01 that the row leaves open, as it is built: a
    /// mark taken while rows are queued keeps them. On a new propagator every row is queued.
    /// After mark, fix, propagate and undo the rows are queued again in their order, and a
    /// propagation gives the bounds of a new propagator, bit for bit. An undo that only
    /// emptied the queue would answer `.consistent` at the problem's own bounds, about rows
    /// nobody has looked at.
    @Test func aMarkWithRowsQueuedKeepsThem() {
        let lp = Self.queuedModel()
        var fresh = LinearPropagator(lp)
        #expect(fresh.propagate(workLimit: .max) == .consistent)
        #expect(fresh.upper.allSatisfy { $0 > 4 && $0 < 4.001 })

        var propagator = LinearPropagator(lp)
        let mark = propagator.mark()
        propagator.fix(column: 1, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.upper[0] < 3.001 && propagator.upper[2] < 3.001)
        propagator.undo(to: mark)
        #expect(propagator.lower == lp.xl && propagator.upper == lp.xu)
        #expect(propagator.queue.rows == [0, 1])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.lower, fresh.lower) && Self.sameBits(propagator.upper, fresh.upper))
    }

    /// The same after a propagation that ended `.limit`: the rows it left are queued again
    /// after the undo, and the propagation ends where one without a limit ends.
    @Test func aMarkAfterALimitKeepsTheRowsLeft() {
        var full = LinearPropagator(Self.chain())
        #expect(full.propagate(workLimit: .max) == .consistent)

        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: 1) == .limit)
        #expect(propagator.queue.rows == [1, 2])
        let mark = propagator.mark()
        propagator.fix(column: 2, value: 2)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count > mark + 1)
        propagator.undo(to: mark)
        #expect(propagator.upper == [100, 100, 100] && propagator.lower == [0, 0, 0])
        #expect(propagator.queue.rows == [1, 2])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sameBits(propagator.upper, full.upper) && Self.sameBits(propagator.lower, full.lower))
    }

    /// The row's "empty the queue": what was queued since the mark is gone after the undo,
    /// and a queue saved by a mark is dropped once a propagation has looked at its rows. On
    /// x + y ≤ 100 over [0, 10] nothing is to be found: the first mark saves row 0, the
    /// propagation ends `.consistent` at the same height, and from then on an undo to that
    /// height leaves the queue empty and does not make every later undo look at row 0 again.
    @Test func undoEmptiesTheQueue() {
        let lp = Self.problem([[1, 1]], rl: [-.infinity], ru: [100], xl: [0, 0], xu: [10, 10])
        var propagator = LinearPropagator(lp)
        #expect(propagator.mark() == 0)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let mark = propagator.mark()
        #expect(mark == 0)
        propagator.fix(column: 0, value: 2)
        #expect(propagator.queue.rows == [0])
        propagator.undo(to: mark)
        #expect(propagator.queue.isEmpty && !propagator.queue.contains(0))
        #expect(propagator.lower == [0, 0] && propagator.upper == [10, 10])
        // An undo to the height the trail has: no bound moves, the queue is emptied.
        propagator.fix(column: 1, value: 3)
        let higher = propagator.mark()
        #expect(higher == 1 && propagator.queue.rows == [0])
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        propagator.undo(to: higher)
        #expect(propagator.lower == [0, 3] && propagator.upper == [10, 3] && propagator.queue.isEmpty)
    }

    /// A probe at both values of a binary: two undos to one mark. `y − 5x ≤ 2` with x binary
    /// and y continuous in [0, 10]: at x = 0, y ≤ 2; at x = 1, y ≤ 7, which the first
    /// propagation has found already.
    @Test func aMarkCanBeUndoneToTwice() {
        let lp = Self.problem([[-5, 1]], rl: [-.infinity], ru: [2], xl: [0, 0], xu: [1, 10], integerColumns: [0])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(propagator.upper[1], 7, within: 1e-5))
        let lower = propagator.lower
        let upper = propagator.upper
        let mark = propagator.mark()
        propagator.fix(column: 0, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.upper[1] == upper[1])
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        propagator.fix(column: 0, value: 0)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.near(propagator.upper[1], 2, within: 1e-5))
        propagator.undo(to: mark)
        #expect(propagator.lower == lower && propagator.upper == upper)
        #expect(propagator.trail.count == mark && propagator.queue.isEmpty)
    }

    /// Two marks with rows queued at each, one above the other: each undo brings back the
    /// queue of its own mark, and the saved queue of the upper mark goes with it.
    @Test func eachMarkHasItsOwnQueue() {
        var propagator = LinearPropagator(Self.chain())
        let outer = propagator.mark()
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.propagate(workLimit: 1) == .limit)
        propagator.fix(column: 2, value: 2)
        #expect(propagator.queue.rows == [1, 2])
        let inner = propagator.mark()
        #expect(inner == 1)
        propagator.fix(column: 0, value: 4)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count > inner + 1)
        propagator.undo(to: inner)
        #expect(propagator.queue.rows == [1, 2])
        #expect(propagator.lower == [0, 0, 2] && propagator.upper == [100, 100, 2])
        propagator.undo(to: outer)
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.lower == [0, 0, 0] && propagator.upper == [100, 100, 100])
        // The inner mark is spent; a new one at its height starts afresh.
        propagator.fix(column: 1, value: 10)
        #expect(propagator.mark() == 1)
        propagator.fix(column: 0, value: 20)
        propagator.undo(to: 1)
        #expect(propagator.queue.rows == [0, 1, 2])
        #expect(propagator.lower == [0, 10, 0] && propagator.upper == [100, 10, 100])
    }

