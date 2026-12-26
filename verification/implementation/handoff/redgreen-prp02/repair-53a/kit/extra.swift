    /// The check is on the marks, not on the range alone: a number below zero and one above
    /// the height stop the process as before.
    @Test func anUndoBelowZeroOrAboveTheHeightStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.mark()
            propagator.undo(to: -1)
        }
        await #expect(processExitsWith: .failure) {
            var propagator = LinearPropagator(PropagationTests.chain())
            _ = propagator.mark()
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: propagator.trail.count + 1)
        }
    }

    /// What stays allowed. A mark is live until the trail is undone below it: it can be
    /// undone to twice, the marks below it stay live through an undo to it, a second mark of
    /// the same height is the same mark, and a height that was spent is live again once a
    /// mark is taken at it anew. The bounds after each undo are those recorded at the mark.
    @Test func aLiveMarkCanBeUndoneToAndASpentHeightMarkedAgain() {
        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let outer = propagator.mark()
        let atOuter = (propagator.lower, propagator.upper)
        propagator.fix(column: 2, value: 1)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let inner = propagator.mark()
        #expect(propagator.mark() == inner)
        let atInner = (propagator.lower, propagator.upper)
        #expect(inner > outer)
        for value in [3.0, 4.0] {
            propagator.fix(column: 1, value: value)
            _ = propagator.propagate(workLimit: .max)
            propagator.undo(to: inner)
            #expect(propagator.lower == atInner.0 && propagator.upper == atInner.1)
        }
        // The outer mark is live through all of that; the inner one is spent by this undo.
        propagator.undo(to: outer)
        #expect(propagator.lower == atOuter.0 && propagator.upper == atOuter.1)
        // The trail grows to the inner mark's height again, by other changes, and a mark
        // taken there is a mark of this history.
        propagator.fix(column: 1, value: 2)
        while propagator.trail.count < inner { propagator.setBounds(column: 0, lower: 0, upper: propagator.upper[0] - 1) }
        #expect(propagator.trail.count == inner)
        let again = propagator.mark()
        let atAgain = (propagator.lower, propagator.upper)
        #expect(again == inner)
        propagator.fix(column: 2, value: 0)
        _ = propagator.propagate(workLimit: .max)
        propagator.undo(to: again)
        #expect(propagator.lower == atAgain.0 && propagator.upper == atAgain.1)
        propagator.undo(to: outer)
        #expect(propagator.lower == atOuter.0 && propagator.upper == atOuter.1 && propagator.trail.count == outer)
    }
