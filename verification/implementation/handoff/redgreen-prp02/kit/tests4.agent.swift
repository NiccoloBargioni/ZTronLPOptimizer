
    /// Row PRP-02.4: five marks nested one inside the other, undone in reverse order, the
    /// last level ended `.infeasible`. Columns x0 to x3 are integer, x4 is continuous, all in
    /// [0, 10]; the rows are r0: x0 + x1 ≤ 8, r1: x1 + x2 = 6, r2: x2 + x3 ≤ 5,
    /// r3: x3 + x4 ≥ 3, r4: x0 + x4 ≤ 9. By hand the first propagation gives x0 ∈ [0, 7],
    /// x1 ∈ [1, 6], x2 ∈ [0, 5], x3 ∈ [0, 5], x4 ∈ [0, 9]. The five decisions, each with a mark
    /// before it: 1 fix x1 = 4 (r0: x0 ≤ 4; r1: x2 = 2; r2: x3 ≤ 3); 2 set x3 to [0, 1] (r3:
    /// x4 ≥ 2); 3 fix x0 = 3 (r4: x4 ≤ 6); 4 set x4 to [4, 6]; 5 set x4 to [7, 10], which
    /// leaves x4 ∈ [7, 6] (the lower bound 7 is above the upper 6; also r4 at its least is
    /// 3 + 7 = 10 > 9), so level 5 ends `.infeasible`. After each `undo(to:)` the bounds are
    /// those recorded at the mark, the trail has the height of the mark, and a propagation
    /// of a copy gives what a fresh propagator gives when it is handed those bounds.
    @Test func nestedMarksUnwindInOrder() {
        let inf = Double.infinity
        let lp = Self.problem(
            [[1, 1, 0, 0, 0], [0, 1, 1, 0, 0], [0, 0, 1, 1, 0], [0, 0, 0, 1, 1], [1, 0, 0, 0, 1]],
            rl: [-inf, 6, -inf, 3, -inf], ru: [8, 6, 5, inf, 9],
            xl: [0, 0, 0, 0, 0], xu: [10, 10, 10, 10, 10], integerColumns: [0, 1, 2, 3])
        var propagator = LinearPropagator(lp)
        #expect(propagator.propagate(workLimit: .max) == .consistent)
        let initialActivity = propagator.activity

        // The bounds that the hand arithmetic gives before each of the five decisions; x4 is
        // continuous and carries the allowance of its row, so it is compared within 1e-5.
        let expectedLower: [[Double]] = [
            [0, 1, 0, 0, 0], [0, 4, 2, 0, 0], [0, 4, 2, 0, 2], [3, 4, 2, 0, 2], [3, 4, 2, 0, 4],
        ]
        let expectedUpper: [[Double]] = [
            [7, 6, 5, 5, 9], [4, 4, 2, 3, 9], [4, 4, 2, 1, 9], [3, 4, 2, 1, 6], [3, 4, 2, 1, 6],
        ]
        let decisions: [(column: Int, lower: Double, upper: Double)] = [
            (1, 4, 4), (3, 0, 1), (0, 3, 3), (4, 4, 6), (4, 7, 10),
        ]

        var marks: [Int] = []
        var recordedLower: [[Double]] = []
        var recordedUpper: [[Double]] = []
        for (level, decision) in decisions.enumerated() {
            marks.append(propagator.mark())
            recordedLower.append(propagator.lower)
            recordedUpper.append(propagator.upper)
            for j in 0..<5 {
                #expect(
                    Self.near(propagator.lower[j], expectedLower[level][j], within: 1e-5)
                        && Self.near(propagator.upper[j], expectedUpper[level][j], within: 1e-5),
                    "level \(level + 1), column \(j): the bounds before the decision")
            }
            if decision.lower == decision.upper {
                propagator.fix(column: decision.column, value: decision.lower)
            } else {
                propagator.setBounds(column: decision.column, lower: decision.lower, upper: decision.upper)
            }
            let result = propagator.propagate(workLimit: .max)
            if level < 4 {
                #expect(result == .consistent, "level \(level + 1)")
            } else {
                // Level 5: x4 ∈ [7, 6].
                if case .infeasible = result {} else { #expect(Bool(false), "level 5 ended \(result), not infeasible") }
            }
            #expect(propagator.trail.count > marks[level], "level \(level + 1) changed nothing")
        }
        for level in 1..<5 {
            #expect(marks[level - 1] < marks[level], "the marks \(level) and \(level + 1) are not increasing")
        }

        for level in stride(from: 4, through: 0, by: -1) {
            propagator.undo(to: marks[level])
            #expect(propagator.lower == recordedLower[level], "undo to mark \(level + 1): the lower bounds")
            #expect(propagator.upper == recordedUpper[level], "undo to mark \(level + 1): the upper bounds")
            #expect(
                Self.sameBits(propagator.lower, recordedLower[level])
                    && Self.sameBits(propagator.upper, recordedUpper[level]),
                "undo to mark \(level + 1): the bounds bit for bit")
            #expect(propagator.trail.count == marks[level], "undo to mark \(level + 1): the height")

            var copy = propagator
            var fresh = LinearPropagator(lp)
            for j in 0..<5 {
                fresh.setBounds(column: j, lower: recordedLower[level][j], upper: recordedUpper[level][j])
            }
            let fromCopy = copy.propagate(workLimit: .max)
            let fromFresh = fresh.propagate(workLimit: .max)
            #expect(fromCopy == fromFresh, "undo to mark \(level + 1): \(fromCopy) against \(fromFresh)")
            #expect(copy.lower == fresh.lower && copy.upper == fresh.upper, "undo to mark \(level + 1): the bounds after a propagation")
            #expect(
                Self.sameBits(copy.lower, fresh.lower) && Self.sameBits(copy.upper, fresh.upper),
                "undo to mark \(level + 1): the bounds after a propagation, bit for bit")
        }
        // The last undo is at the first mark: the propagator is where it was after its first
        // propagation.
        #expect(propagator.trail.count == marks[0])
        #expect(propagator.activity == initialActivity)
    }

