
// MARK: - MPR-03.5: the substitution

extension PresolveMILPTests {
    /// The entries of a row in the columns that are still in the problem, as [column, value].
    static func activeEntries(_ ws: PresolveWorkspace, row: Int) -> [[Double]] {
        list(ws.entries(ofRow: row)).filter { ws.columnActive[Int($0[0])] }
    }

    /// The hand model of `D5_example` in `DoubletonEquations.lean`, with the entry of x1
    /// in the equation and the equation's bound open to the caller:
    ///
    ///     min 3·x0 + x1 + 2·x2 + 5
    ///     row 0:  x0 + 2·x1        = 4
    ///     row 1:  x0 +   x1 + x2  ≤ 10
    ///     row 2:         x1 − x2  ≥ −3
    ///     x0 in [0, 2], x1 in [0, 5], x2 ≥ 0
    ///
    /// x0 has the fewer other entries and leaves: x0 = 4 − 2·x1 (p = 4, q = 2).
    static func substitutionModel(
        _ a01: Double = 2, _ b: Double = 4, row1: [Double] = [1, 1, 1], c: [Double] = [3, 1, 2]
    ) -> CompiledLP {
        denseLP(
            rows: [[1, a01, 0], row1, [0, 1, -1]], rl: [b, -inf, -3], ru: [b, 10, inf], c: c, xl: [0, 0, 0],
            xu: [2, 5, inf], c0: 5)
    }

    /// The row of the specification: on the 3-row hand model the reduced rows, bounds and
    /// costs are the hand result (`D5_example`):
    ///
    ///     min −5·x1 + 2·x2 + 17
    ///     row 1:  −x1 + x2 ≤ 6
    ///     row 2:   x1 − x2 ≥ −3
    ///     x1 in [1, 2], x2 ≥ 0
    ///
    /// and a substitution that would break the 1e8 limit is not made.
    @Test func aDoubletonIsSubstituted() {
        var ws = Self.doubletonWorkspace(Self.substitutionModel())
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, true, true] && ws.columnActive == [false, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[1, -1], [2, 1]])
        #expect(Self.activeEntries(ws, row: 2) == [[1, 1], [2, -1]])
        #expect(ws.rl[1] == -inf && ws.ru[1] == 6 && ws.rl[2] == -3 && ws.ru[2] == inf)
        #expect(ws.c[1] == -5 && ws.c[2] == 2 && ws.c0 == 17)
        #expect(ws.xl[1] == 1 && ws.xu[1] == 2 && ws.xl[2] == 0 && ws.xu[2] == inf)
        #expect(ws.rowCount[1] == 2 && ws.rowCount[2] == 2 && ws.columnCount[1] == 2 && ws.columnCount[2] == 2)
        #expect(ws.changed)

        // The step: everything the rule read and decided.
        #expect(ws.steps.count == 1)
        if ws.steps.count == 1, case .doubleton(let row, let removed, let kept, let record) = ws.steps[0] {
            #expect(row == 0 && removed == 0 && kept == 1)
            #expect(
                record == Presolve.DoubletonRecord(
                    removedCoefficient: 1, keptCoefficient: 2, rhs: 4, constant: 4, ratio: 2, integral: false,
                    cost: 3, column: [Presolve.DoubletonEntry(row: 1, coefficient: 1)], removedLower: 0,
                    removedUpper: 2, lowerFromRemoved: true, upperFromRemoved: true),
                "\(record)")
        } else {
            Issue.record("no doubleton step: \(ws.steps)")
        }
        #expect(ws.statistics.fired(.doubletonEquations) == 1)
        #expect(ws.statistics.rowsRemoved == 1 && ws.statistics.columnsRemoved == 1)
        #expect(ws.statistics.boundsTightened == 2)

        // The reduced problem, against the hand result compiled as it is.
        let reduced = ws.assemble().reduced
        let hand = denseLP(
            rows: [[-1, 1], [1, -1]], rl: [-inf, -3], ru: [6, inf], c: [-5, 2], xl: [1, 0], xu: [2, inf], c0: 17)
        #expect(reduced.n == 2 && reduced.m == 2)
        #expect(reduced.a.colStart == hand.a.colStart && reduced.a.rowIndex == hand.a.rowIndex)
        #expect(Self.bits(reduced.a.values) == Self.bits(hand.a.values))
        #expect(Self.bits(reduced.rl) == Self.bits(hand.rl) && Self.bits(reduced.ru) == Self.bits(hand.ru))
        #expect(Self.bits(reduced.xl) == Self.bits(hand.xl) && Self.bits(reduced.xu) == Self.bits(hand.xu))
        #expect(Self.bits(reduced.c) == Self.bits(hand.c) && reduced.c0 == 17)

        // The 1e8 limit: x0 + 3e8·x1 = 4e8 would write 1 − 3e8 into row 1, whose entries
        // are 1, 1 and 1. Not made, and nothing has changed.
        var refused = Self.doubletonWorkspace(Self.substitutionModel(3e8, 4e8))
        let before = Self.state(refused)
        let found = refused.doubleton(row: 0)
        #expect(found?.removed == 0 && found?.kept == 1 && found?.ratio == 3e8)
        if let found {
            var work = 0
            #expect(refused.substitute(doubleton: found, work: &work) == .refused(.coefficientRatio(row: 1)))
        }
        #expect(Self.state(refused) == before)
        #expect(refused.columnOverlay.isEmpty && refused.editedRows.isEmpty && refused.steps.isEmpty)
        // The pass leaves such a row to the engine and goes on.
        #expect(refused.doubletonEquations() == nil)
        #expect(Self.state(refused) == before && refused.rowActive[0])
        #expect(refused.statistics.fired(.doubletonEquations) == 0)
    }

    /// One substitution with every kind of other row (x0 = 4 − 2·x1 leaves; p = 4, q = 2):
    ///
    ///     row 0:   x0 + 2·x1            = 4
    ///     row 1:   x0        + x2       in [1, 10]   →  −2·x1 + x2 in [−3, 6]     (fill)
    ///     row 2:   x0 + 2·x1      + x3  ≤ 10         →  x3 ≤ 6                    (cancellation)
    ///     row 3:  −x0 +   x1 + x2 + x3  ≤ 8          →  3·x1 + x2 + x3 ≤ 12       (a changed entry)
    ///     row 4:          x1      + x3  ≤ 12         →  as it is
    ///
    /// with the counts, the two views and the step; and the activity is told: M1 run
    /// afterwards tightens what it tightens on the hand result compiled as it is.
    @Test func aSubstitutionWritesFillDropsACancellationAndShiftsBothSides() {
        let lp = denseLP(
            rows: [[1, 2, 0, 0], [1, 0, 1, 0], [1, 2, 0, 1], [-1, 1, 1, 1], [0, 1, 0, 1]],
            rl: [4, 1, -inf, -inf, -inf], ru: [4, 10, 10, 8, 12], c: [3, 1, 2, 0], xl: [0, 0, 0, 0],
            xu: [2, 5, 10, 10])
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.columnCount == [4, 4, 2, 3])
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, true, true, true, true] && ws.columnActive == [false, true, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[2, 1], [1, -2]])
        #expect(Self.activeEntries(ws, row: 2) == [[3, 1]])
        #expect(Self.activeEntries(ws, row: 3) == [[1, 3], [2, 1], [3, 1]])
        #expect(Self.activeEntries(ws, row: 4) == [[1, 1], [3, 1]])
        #expect(Self.list(ws.entries(ofColumn: 1)) == [[0, 2], [1, -2], [3, 3], [4, 1]])
        #expect(Array(ws.rl[1...]) == [-3, -inf, -inf, -inf] && Array(ws.ru[1...]) == [6, 6, 12, 12])
        #expect(Array(ws.rowCount[1...]) == [2, 1, 3, 2])
        #expect(Array(ws.columnCount[1...]) == [3, 2, 3])
        #expect(ws.xl[1] == 1 && ws.xu[1] == 2 && ws.c[1] == -5 && ws.c0 == 12)
        if case .doubleton(_, _, _, let record)? = ws.steps.first {
            #expect(
                record.column == [
                    Presolve.DoubletonEntry(row: 1, coefficient: 1), Presolve.DoubletonEntry(row: 2, coefficient: 1),
                    Presolve.DoubletonEntry(row: 3, coefficient: -1),
                ], "\(record.column)")
        } else {
            Issue.record("no doubleton step: \(ws.steps)")
        }

        // The hand result, with the removed column as an empty one and row 0 empty.
        var hand = Self.doubletonWorkspace(
            denseLP(
                rows: [[0, 0, 0, 0], [0, -2, 1, 0], [0, 0, 0, 1], [0, 3, 1, 1], [0, 1, 0, 1]],
                rl: [-inf, -3, -inf, -inf, -inf], ru: [inf, 6, 6, 12, 12], c: [0, -5, 2, 0], xl: [0, 1, 0, 0],
                xu: [0, 2, 10, 10]))
        #expect(ws.boundTightening() == nil && hand.boundTightening() == nil)
        #expect(Self.bits(Array(ws.xl[1...])) == Self.bits(Array(hand.xl[1...])), "\(ws.xl) \(hand.xl)")
        #expect(Self.bits(Array(ws.xu[1...])) == Self.bits(Array(hand.xu[1...])), "\(ws.xu) \(hand.xu)")
        // M1 has something to say here, and says it through the new entry 3 and the new
        // lower bound 1 of x1: x2 ≤ 12 − 3·1 − 0.
        #expect(ws.xu[2] == 9, "\(ws.xu)")
    }

    /// What is left of an exact 0 by the rounding of the quotient is a cancellation, and a
    /// small entry that is real is an entry: with x0 + 0.1·x1 = 1 (q = fl(0.1)),
    ///
    ///     row 1:  3·x0 + 0.3·x1  + x2 ≤ 10   →  x2 ≤ 7             (0.3 − 3·0.1 is −2.8e-17)
    ///     row 2:  3·x0 + 0.31·x1 + x2 ≤ 10   →  0.01·x1 + x2 ≤ 7
    @Test func aCancellationOfRoundingSizeIsDroppedAndASmallEntryIsKept() {
        let lp = denseLP(
            rows: [[1, 0.1, 0], [3, 0.3, 1], [3, 0.31, 1]], rl: [1, -inf, -inf], ru: [1, 10, 10], c: [0, 0, 1],
            xl: [0, 0, 0], xu: [1, 10, 10])
        // What plain arithmetic leaves: not 0.
        #expect((0.3).addingProduct(-3, 0.1) != 0)
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.columnActive == [false, true, true])
        #expect(Self.activeEntries(ws, row: 1) == [[2, 1]], "\(Self.activeEntries(ws, row: 1))")
        let kept = Self.activeEntries(ws, row: 2)
        #expect(kept.count == 2 && kept.first?[0] == 1 && kept.last == [2, 1], "\(kept)")
        if let value = kept.first?[1] {
            #expect(value == (0.31).addingProduct(-3, 0.1) && abs(value - 0.01) < 1e-15, "\(value)")
        }
        #expect(ws.ru[1] == 7 && ws.ru[2] == 7)
        #expect(ws.rowCount[1] == 1 && ws.rowCount[2] == 2 && ws.columnCount[1] == 1)
        // The ends x0's bounds give x1 are its own: nothing moved.
        #expect(ws.xl[1] == 0 && ws.xu[1] == 10 && ws.statistics.boundsTightened == 0)
    }

    /// What the 1e8 limit compares: a coefficient the substitution writes, with the smallest
    /// and the largest entry of its row before. At the limit it is made, one above it is
    /// not, and a coefficient that is too small is refused as one that is too large; a
    /// number that is not finite refuses too. A refusal changes nothing.
    @Test func theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow() {
        func outcome(_ lp: CompiledLP) -> (PresolveWorkspace.DoubletonOutcome?, unchanged: Bool) {
            var ws = Self.doubletonWorkspace(lp)
            let before = Self.state(ws)
            guard let found = ws.doubleton(row: 0) else { return (nil, true) }
            var work = 0
            let result = ws.substitute(doubleton: found, work: &work)
            return (result, Self.state(ws) == before && ws.columnOverlay.isEmpty && ws.steps.isEmpty)
        }
        // 1 − (1e8 + 1) = −1e8 against entries of 1: at the limit.
        let atTheLimit = outcome(Self.substitutionModel(1e8 + 1, 1e8))
        #expect(atTheLimit.0 == .substituted && !atTheLimit.unchanged)
        // 1 − (1e8 + 2): one above.
        let above = outcome(Self.substitutionModel(1e8 + 2, 1e8))
        #expect(above.0 == .refused(.coefficientRatio(row: 1)) && above.unchanged)
        // (2e9 + 1) − 1e9·2 = 1 against entries of 1e9: too small, by the same ratio.
        let small = outcome(Self.substitutionModel(row1: [1e9, 2e9 + 1, 1e9]))
        #expect(small.0 == .refused(.coefficientRatio(row: 1)) && small.unchanged)
        // The same row with entries the leftover is not small against: made.
        let fine = outcome(Self.substitutionModel(row1: [1e9, 2e9 + 1e3, 1e9]))
        #expect(fine.0 == .substituted)
        // A cost whose constant overflows: x0 = 1e200 − 2·x1 with c0 = 1e200.
        let overflow = outcome(Self.substitutionModel(2, 1e200, c: [1e200, 1, 2]))
        #expect(overflow.0 == .refused(.notFinite) && overflow.unchanged)
    }

    /// The order of a pass. A chain is followed in one pass through the overlay:
    ///
    ///     row 0:  x0 + x1           = 4        x0 leaves (a tie: the lower index): x0 = 4 − x1
    ///     row 1:       x1 + x2      = 6        then x1 leaves: x1 = 6 − x2
    ///     row 2:  x0      + x2 + x3 ≤ 10   →   −x1 + x2 + x3 ≤ 6   →   2·x2 + x3 ≤ 12
    ///
    /// the second substitution reads the entry −1 that the first wrote for x1 in row 2,
    /// which the compiled column of x1 does not have. And a column that is in two
    /// doubleton equations leaves with one of them, after which the other is judged again.
    @Test func aPassTakesTheRowsInOrderAndFollowsAChainThroughTheOverlay() {
        let chain = denseLP(
            rows: [[1, 1, 0, 0], [0, 1, 1, 0], [1, 0, 1, 1]], rl: [4, 6, -inf], ru: [4, 6, 10], c: [1, 2, 3, 0],
            xl: [0, 0, 0, 0], xu: [10, 10, 10, 10])
        var ws = Self.doubletonWorkspace(chain)
        #expect(ws.doubletonEquations() == nil)
        #expect(ws.rowActive == [false, false, true] && ws.columnActive == [false, false, true, true])
        #expect(Self.activeEntries(ws, row: 2) == [[2, 2], [3, 1]] && ws.ru[2] == 12)
        #expect(ws.xl[2] == 2 && ws.xu[2] == 6 && ws.c[2] == 2 && ws.c0 == 10)
        #expect(ws.steps.count == 2)
        if ws.steps.count == 2, case .doubleton(let row0, let removed0, let kept0, let first) = ws.steps[0],
            case .doubleton(let row1, let removed1, let kept1, let second) = ws.steps[1]
        {
            #expect(row0 == 0 && removed0 == 0 && kept0 == 1 && row1 == 1 && removed1 == 1 && kept1 == 2)
            #expect(first.column == [Presolve.DoubletonEntry(row: 2, coefficient: 1)])
            #expect(!first.lowerFromRemoved && first.upperFromRemoved)
            // The entry as the working matrix had it, and the bounds x1 left with.
            #expect(second.column == [Presolve.DoubletonEntry(row: 2, coefficient: -1)], "\(second.column)")
            #expect(second.removedLower == 0 && second.removedUpper == 4 && second.cost == 1)
            #expect(second.lowerFromRemoved && second.upperFromRemoved)
        }
        let reduced = ws.assemble().reduced
        let hand = denseLP(rows: [[2, 1]], rl: [-inf], ru: [12], c: [2, 0], xl: [2, 0], xu: [6, 10], c0: 10)
        #expect(reduced.a.colStart == hand.a.colStart && reduced.a.rowIndex == hand.a.rowIndex)
        #expect(Self.bits(reduced.a.values) == Self.bits(hand.a.values))
        #expect(Self.bits(reduced.xl) == Self.bits(hand.xl) && Self.bits(reduced.xu) == Self.bits(hand.xu))
        #expect(Self.bits(reduced.c) == Self.bits(hand.c) && reduced.c0 == 10 && reduced.ru == [12])

        // x0 is in two doubleton equations: min 3·x0 + x1 + x2 with x0 + x1 = 4, x0 + x2 = 5.
        // Row 0 removes x1 (no other entry), then row 1 removes x0: 14 − x2 is left.
        let shared = denseLP(
            rows: [[1, 1, 0], [1, 0, 1]], rl: [4, 5], ru: [4, 5], c: [3, 1, 1], xl: [0, 0, 0], xu: [10, 3, 10])
        var two = Self.doubletonWorkspace(shared)
        #expect(two.doubletonEquations() == nil)
        #expect(two.rowActive == [false, false] && two.columnActive == [false, false, true])
        #expect(two.xl[2] == 1 && two.xu[2] == 4 && two.c[2] == -1 && two.c0 == 14)
        if two.steps.count == 2, case .doubleton(_, let removed0, let kept0, _) = two.steps[0],
            case .doubleton(_, let removed1, let kept1, let second) = two.steps[1]
        {
            #expect(removed0 == 1 && kept0 == 0 && removed1 == 0 && kept1 == 2)
            #expect(second.removedLower == 1 && second.removedUpper == 4 && second.cost == 2)
        } else {
            Issue.record("not two doubleton steps: \(two.steps)")
        }
    }

    /// The gate: the rule runs in mode `.reduceMILP` when `rules` names it, and nowhere
    /// else. Mode `.full` does not run it whatever the rules (a linear program is presolved
    /// as before), mode `.boundsOnly` removes nothing.
    @Test func theDoubletonRuleRunsInModeReduceMILPAloneAndOnlyWhenNamed() {
        let lp = Self.substitutionModel()
        // The control: here it fires.
        var named = Self.overlayWorkspace(lp, mode: .reduceMILP, rules: .milp)
        #expect(named.doubletonEquations() == nil)
        #expect(named.statistics.fired(.doubletonEquations) == 1)
        for (mode, rules) in [
            (Presolve.Mode.full, Rules.milp), (.boundsOnly, .milp), (.reduceMILP, Rules.milp.subtracting(.doubletonEquations)),
            (.reduceMILP, .all),
        ] {
            var ws = Self.overlayWorkspace(lp, mode: mode, rules: rules)
            let before = Self.state(ws)
            #expect(ws.doubletonEquations() == nil)
            #expect(Self.state(ws) == before && ws.steps.isEmpty && ws.columnOverlay.isEmpty && !ws.changed, "\(mode)")
        }
    }

    /// The substitution against exact arithmetic, on 300 random models whose numbers are
    /// exact in doubles (entries of the equation ±1, ±2 or ±4, everything else whole): for
    /// every point with x_j = p − q·x_k, every other row has the activity it had, less the
    /// shift of its bounds, and the objective is the same number (D2, D3). Healthy data:
    /// the 1e8 limit refuses none of them.
    @Test func aSubstitutionKeepsEveryRowAndTheObjectiveOnRandomModels() {
        var generator = SeededGenerator(seed: 0x0D0B_1E70_0005)
        var substituted = 0
        var refused = 0
        var fill = 0
        var cancelled = 0
        var changedEntries = 0
        for trial in 0..<300 {
            let n = Int.random(in: 3...6, using: &generator)
            let m = Int.random(in: 2...5, using: &generator)
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            let powers: [Double] = [1, 2, 4, -1, -2, -4]
            rows[0][0] = powers[Int.random(in: 0..<6, using: &generator)]
            rows[0][1] = powers[Int.random(in: 0..<6, using: &generator)]
            for r in 1..<m {
                for j in 0..<n where Int.random(in: 0..<3, using: &generator) != 0 {
                    rows[r][j] = Double(Int.random(in: -9...9, using: &generator))
                }
            }
            let b = Double(Int.random(in: -8...8, using: &generator))
            var rl = [b]
            var ru = [b]
            for _ in 1..<m {
                let upper = Double(Int.random(in: 0...40, using: &generator))
                ru.append(upper)
                rl.append(Bool.random(using: &generator) ? -inf : upper - Double(Int.random(in: 1...40, using: &generator)))
            }
            let c = (0..<n).map { _ in Double(Int.random(in: -5...5, using: &generator)) }
            let lp = denseLP(
                rows: rows, rl: rl, ru: ru, c: c, xl: [Double](repeating: -20, count: n),
                xu: [Double](repeating: 20, count: n), c0: Double(Int.random(in: -5...5, using: &generator)))
            let before = Self.doubletonWorkspace(lp)
            var ws = before
            guard let found = ws.doubleton(row: 0) else {
                Issue.record("trial \(trial): no doubleton in \(rows)")
                continue
            }
            var work = 0
            switch ws.substitute(doubleton: found, work: &work) {
            case .substituted: substituted += 1
            case .refused(let why):
                refused += 1
                Issue.record("trial \(trial): refused, \(why), \(rows)")
                continue
            case .infeasible(let reason):
                Issue.record("trial \(trial): \(reason)")
                continue
            }
            let j = found.removed
            let k = found.kept
            for r in 1..<m where rows[r][j] != 0 {
                let after = Self.activeEntries(ws, row: r).first { Int($0[0]) == k }?[1]
                if rows[r][k] == 0 && after != nil { fill += 1 }
                if rows[r][k] != 0 && after == nil { cancelled += 1 }
                if rows[r][k] != 0, let after, after != rows[r][k] { changedEntries += 1 }
            }
            for _ in 0..<4 {
                // A point of the reduced problem's columns, and x_j from the equation.
                var x = (0..<n).map { _ in Double(Int.random(in: -8...8, using: &generator)) }
                x[j] = found.constant - found.ratio * x[k]
                #expect(rows[0][0] * x[0] + rows[0][1] * x[1] == b, "trial \(trial)")
                for r in 1..<m {
                    let was = zip(rows[r], x).reduce(0) { $0 + $1.0 * $1.1 }
                    let isNow = Self.activeEntries(ws, row: r).reduce(0) { $0 + $1[1] * x[Int($1[0])] }
                    #expect(was - before.ru[r] == isNow - ws.ru[r], "trial \(trial), row \(r): \(rows), x \(x)")
                    if before.rl[r] > -inf {
                        #expect(was - before.rl[r] == isNow - ws.rl[r], "trial \(trial), row \(r), the lower side")
                    } else {
                        #expect(ws.rl[r] == -inf)
                    }
                }
                let valueWas = zip(c, x).reduce(lp.c0) { $0 + $1.0 * $1.1 }
                var valueIsNow = ws.c0
                for column in 0..<n where ws.columnActive[column] { valueIsNow += ws.c[column] * x[column] }
                #expect(valueWas == valueIsNow, "trial \(trial): \(rows), c \(c), x \(x)")
            }
        }
        print(
            "MPR-03.5 random models: \(substituted) substituted, \(refused) refused; other rows: \(fill) with fill,"
                + " \(cancelled) with a cancellation, \(changedEntries) with a changed entry")
        #expect(substituted == 300 && refused == 0)
        #expect(fill > 20 && cancelled > 0 && changedEntries > 20, "\(fill) \(cancelled) \(changedEntries)")
    }

    /// The work limit of a pass: 300 equations x0 + t_i = 4 whose substitutions each write
    /// fill into the long column of x0 (a row t_i + x1 ≤ 10 each). One pass stops taking
    /// rows once it has read 20 entries per stored entry and 10,000; the rows it took are
    /// the first ones, and the passes that follow take the rest.
    @Test func aPassOfDoubletonsStopsAtItsWorkLimit() {
        let count = 300
        var rows: [[Double]] = []
        for i in 0..<count {
            var row = [Double](repeating: 0, count: count + 2)
            row[0] = 1
            row[2 + i] = 1
            rows.append(row)
        }
        for i in 0..<count {
            var row = [Double](repeating: 0, count: count + 2)
            row[1] = 1
            row[2 + i] = 1
            rows.append(row)
        }
        let lp = denseLP(
            rows: rows, rl: [Double](repeating: 4, count: count) + [Double](repeating: -inf, count: count),
            ru: [Double](repeating: 4, count: count) + [Double](repeating: 10, count: count),
            c: [Double](repeating: 1, count: count + 2), xl: [Double](repeating: 0, count: count + 2),
            xu: [Double](repeating: 10, count: count + 2))
        var ws = Self.doubletonWorkspace(lp)
        #expect(ws.doubletonEquations() == nil)
        let first = ws.statistics.fired(.doubletonEquations)
        #expect(first > 0 && first < count, "\(first)")
        #expect(ws.rowActive[..<count].firstIndex(of: true) == first, "the rows taken are the first \(first)")
        #expect(!ws.rowActive[..<first].contains(true) && !ws.rowActive[first..<count].contains(false))
        var passes = 1
        while ws.statistics.fired(.doubletonEquations) < count && passes < 20 {
            let had = ws.statistics.fired(.doubletonEquations)
            #expect(ws.doubletonEquations() == nil)
            passes += 1
            if ws.statistics.fired(.doubletonEquations) == had { break }
        }
        print("MPR-03.5 work limit: \(first) of \(count) rows in the first pass, all in \(passes) passes")
        #expect(ws.statistics.fired(.doubletonEquations) == count && passes > 1)
        // Every row t_i + x1 ≤ 10 is now −x0 + x1 ≤ 6 (the row view: the compiled entry of
        // x1 first, then the fill).
        #expect(Self.activeEntries(ws, row: count) == [[1, 1], [0, -1]] && ws.ru[count] == 6)
        #expect(Self.activeEntries(ws, row: 2 * count - 1) == [[1, 1], [0, -1]] && ws.ru[2 * count - 1] == 6)
    }

    /// The duals and the basis of this step are MPR-04's. Until then the functions keep the
    /// model's shape and do not stop on the step: m duals, the removed equation's the 0 the
    /// vector starts with; n + m statuses with m of them basic, the removed column basic and
    /// the logical of its equation `.fixed`; a result of mode `.reduceMILP` owes neither
    /// (`hasDualPostsolve`).
    @Test func theDualSideOfADoubletonKeepsTheModelsShape() {
        var ws = Self.doubletonWorkspace(Self.substitutionModel())
        #expect(ws.doubletonEquations() == nil)
        let pre = ws.assemble()
        #expect(pre.statistics.fired(.doubletonEquations) == 1 && pre.hasDualPostsolve == false)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 2)
        let duals = pre.expandDual([1, 2])
        #expect(duals.count == 3 && duals.first == 0, "\(duals)")
        let basis = pre.expandBasis(.allLogical(for: pre.reduced))
        #expect(basis.status.count == 6 && basis.status.filter { $0 == .basic }.count == 3, "\(basis.status)")
        #expect(basis.status.first == .basic && basis.status.count == 6 && basis.status[3] == .fixed, "\(basis.status)")
        #expect(pre.reduceBasis(basis).status.count == 4)
    }
}
