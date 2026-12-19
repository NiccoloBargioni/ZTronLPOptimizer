    /// The number of sides (the lower or the upper bound of a column) on which two sets of
    /// bounds differ, bit for bit.
    private static func sidesChanged(
        from before: (lower: [Double], upper: [Double]), to after: (lower: [Double], upper: [Double])
    ) -> Int {
        zip(before.lower, after.lower).filter { $0.bitPattern != $1.bitPattern }.count
            + zip(before.upper, after.upper).filter { $0.bitPattern != $1.bitPattern }.count
    }

    /// The trail of `propagator` walked back from its working bounds to the height `mark`:
    /// the bounds that gives, and whether every entry on the way was a change (the bounds of
    /// its column after it differ from the ones it holds).
    private static func walkedBack(
        _ propagator: LinearPropagator, to mark: Int
    ) -> (lower: [Double], upper: [Double], everyEntryIsAChange: Bool) {
        var lower = propagator.lower
        var upper = propagator.upper
        var changes = true
        for entry in propagator.trail[mark...].reversed() {
            let j = Int(entry.column)
            if lower[j].bitPattern == entry.lower.bitPattern && upper[j].bitPattern == entry.upper.bitPattern {
                changes = false
            }
            lower[j] = entry.lower
            upper[j] = entry.upper
        }
        return (lower, upper, changes)
    }

    /// The chain of `propagationReachesAFixedPoint`: a − b ≥ 0, b − c ≥ 0, a ≤ 5 over
    /// continuous a, b, c in [0, 100]. One propagation lowers the three upper bounds once
    /// each, a first, then b, then c.
    private static func chain() -> CompiledLP {
        let inf = Double.infinity
        return problem(
            [[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl: [0, 0, -inf], ru: [inf, inf, 5], xl: [0, 0, 0],
            xu: [100, 100, 100])
    }

    /// Row PRP-02.1: every change of bounds is on the trail, and `mark()` is its height. In
    /// the propagation of the chain three bounds change, one a change, and the height grows
    /// by exactly three; each entry holds its column's bounds as they were, so walking the
    /// trail back gives the bounds from before the propagation.
    @Test func everyBoundChangeIsTrailed() {
        var propagator = LinearPropagator(Self.chain())
        #expect(propagator.trail.isEmpty)
        #expect(propagator.mark() == 0)
        let before = (lower: propagator.lower, upper: propagator.upper)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(Self.sidesChanged(from: before, to: (propagator.lower, propagator.upper)) == 3)
        #expect(propagator.trail.count == 3)
        #expect(propagator.mark() == 3)
        #expect(propagator.trail.map(\.column) == [0, 1, 2])
        #expect(propagator.trail.allSatisfy { $0.lower == 0 && $0.upper == 100 })
        let back = Self.walkedBack(propagator, to: 0)
        #expect(back.everyEntryIsAChange)
        #expect(back.lower == before.lower && back.upper == before.upper)
        // A second propagation finds nothing and leaves the trail as it is.
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        #expect(propagator.trail.count == 3)
    }

    /// The row says "in `tighten`, `setBounds` and `fix`": one entry from each, with the
    /// bounds as they were before it, a column that changes twice having two.
    @Test func tightenSetBoundsAndFixEachPushTheOldBounds() throws {
        // 2x + 3y ≤ 6 over integers in [0, 10]: `tighten` gives x ≤ 3 and y ≤ 2.
        let lp = Self.problem([[2, 3]], rl: [-.infinity], ru: [6], xl: [0, 0], xu: [10, 10], integerColumns: [0, 1])
        var propagator = LinearPropagator(lp)
        propagator.tighten(row: 0)
        #expect(propagator.upper == [3, 2])
        #expect(propagator.trail.count == 2)
        #expect(propagator.trail.map(\.column) == [0, 1])
        #expect(propagator.trail.allSatisfy { $0.lower == 0 && $0.upper == 10 })
        propagator.setBounds(column: 0, lower: 1, upper: 10)
        try #require(propagator.trail.count == 3)
        #expect(propagator.trail[2].column == 0 && propagator.trail[2].lower == 0 && propagator.trail[2].upper == 3)
        propagator.fix(column: 1, value: 2)
        try #require(propagator.trail.count == 4)
        #expect(propagator.trail[3].column == 1 && propagator.trail[3].lower == 0 && propagator.trail[3].upper == 2)
        #expect(propagator.mark() == 4)
        let back = Self.walkedBack(propagator, to: 0)
        #expect(back.everyEntryIsAChange && back.lower == [0, 0] && back.upper == [10, 10])
        // To the height 2: the bounds after the tightening.
        let partly = Self.walkedBack(propagator, to: 2)
        #expect(partly.lower == [0, 0] && partly.upper == [3, 2])
    }

    /// A point of the review of PRP-01 that the row leaves open, as it is built: an entry
    /// holds both bounds of its column, and a change that moves both sides is one entry. So
    /// the height counts changes; it is the number of changed bounds only where each change
    /// moves one side, as in the chain. One tightening of 0.05 ≤ x ≤ 1 moves both sides of
    /// x, and so does a `fix` strictly inside the bounds.
    @Test func aChangeOfBothSidesIsOneEntry() throws {
        let ranged = Self.problem([[1]], rl: [0.05], ru: [1], xl: [0], xu: [100])
        var narrowed = LinearPropagator(ranged)
        let before = (lower: narrowed.lower, upper: narrowed.upper)
        #expect(narrowed.propagate(workLimit: .max) == .consistent)
        #expect(Self.sidesChanged(from: before, to: (narrowed.lower, narrowed.upper)) == 2)
        try #require(narrowed.trail.count == 1)
        #expect(narrowed.trail[0].column == 0 && narrowed.trail[0].lower == 0 && narrowed.trail[0].upper == 100)

        var fixed = LinearPropagator(Self.chain())
        fixed.fix(column: 1, value: 40)
        #expect(fixed.lower[1] == 40 && fixed.upper[1] == 40)
        try #require(fixed.trail.count == 1)
        #expect(fixed.trail[0].column == 1 && fixed.trail[0].lower == 0 && fixed.trail[0].upper == 100)
        // One side alone is one entry too.
        fixed.setBounds(column: 2, lower: 0, upper: 60)
        #expect(fixed.trail.count == 2)
    }

    /// A call that changes no bound leaves no entry: bounds no tighter than the working
    /// ones, a NaN, a column fixed again at its value, a row with nothing to find.
    @Test func aCallThatChangesNothingLeavesNoEntry() {
        var propagator = LinearPropagator(Self.chain())
        propagator.setBounds(column: 0, lower: -5, upper: 200)
        propagator.setBounds(column: 0, lower: 0, upper: 100)
        propagator.setBounds(column: 1, lower: .nan, upper: .nan)
        propagator.tighten(row: 0)
        #expect(propagator.trail.isEmpty && propagator.mark() == 0)
        propagator.fix(column: 2, value: 7)
        #expect(propagator.trail.count == 1)
        propagator.fix(column: 2, value: 7)
        propagator.setBounds(column: 2, lower: 7, upper: 7)
        #expect(propagator.trail.count == 1)
    }

    /// The trail belongs to the value: a copy goes its own way.
    @Test func aCopyHasItsOwnTrail() {
        var first = LinearPropagator(Self.chain())
        first.fix(column: 0, value: 3)
        var second = first
        second.fix(column: 1, value: 2)
        #expect(first.trail.count == 1 && second.trail.count == 2)
        #expect(first.mark() == 1 && second.mark() == 2)
    }

