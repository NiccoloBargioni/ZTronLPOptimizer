
// MARK: - MPR-03.3: a doubleton equation and the column that leaves

extension PresolveMILPTests {
    /// A workspace of mode `.reduceMILP` under the rules of that mode, as the rule meets it.
    static func doubletonWorkspace(_ lp: CompiledLP) -> PresolveWorkspace {
        overlayWorkspace(lp, mode: .reduceMILP, rules: .milp)
    }

    /// One equation `a0·x0 + a1·x1 = b` over two columns with the boxes given, and `others`
    /// further rows `x0 ≤ 100` and `others1` rows `x1 ≤ 100`, so that the two columns have
    /// that many entries in other rows.
    static func pairModel(
        _ a0: Double, _ a1: Double, _ b: Double, integer: [Int32] = [], others0: Int = 0, others1: Int = 0,
        box0: (Double, Double) = (0, 10), box1: (Double, Double) = (0, 10)
    ) -> CompiledLP {
        var rows: [[Double]] = [[a0, a1]]
        for _ in 0..<others0 { rows.append([1, 0]) }
        for _ in 0..<others1 { rows.append([0, 1]) }
        let m = rows.count
        return denseLP(
            rows: rows, rl: [b] + [Double](repeating: -inf, count: m - 1),
            ru: [b] + [Double](repeating: 100, count: m - 1), c: [1, 1], xl: [box0.0, box1.0],
            xu: [box0.1, box1.1], integer: integer)
    }

    /// The row of the specification, on six hand-built rows of one model: a continuous
    /// pair, a mixed pair, an integral integer pair, an integer pair that is not integral
    /// (`nil`), three columns (`nil`), a column with 5 other entries (`nil`).
    ///
    ///     row 0:  x0 + 2·x1 = 4            x0 in 1 other row, x1 in 3
    ///     row 1:  3·y2 + 2·x3 = 6          y2 integer in no other row, x3 in 2
    ///     row 2:  y4 + 2·y5 = 4            y4 in 2 other rows, y5 in none
    ///     row 3:  2·y6 + 3·y7 = 5
    ///     row 4:  x0 + x1 + x8 = 3
    ///     row 5:  x8 + y9 = 2              x8 in 5 other rows
    ///     rows 6 to 9: inequalities that give the columns their other entries
    @Test func doubletonsAreRecognised() {
        let lp = denseLP(
            rows: [
                [1, 2, 0, 0, 0, 0, 0, 0, 0, 0],
                [0, 0, 3, 2, 0, 0, 0, 0, 0, 0],
                [0, 0, 0, 0, 1, 2, 0, 0, 0, 0],
                [0, 0, 0, 0, 0, 0, 2, 3, 0, 0],
                [1, 1, 0, 0, 0, 0, 0, 0, 1, 0],
                [0, 0, 0, 0, 0, 0, 0, 0, 1, 1],
                [0, 1, 0, 1, 0, 0, 0, 0, 1, 0],
                [0, 2, 0, 1, 0, 0, 0, 0, 3, 0],
                [0, 0, 0, 0, 1, 0, 0, 0, 1, 0],
                [0, 0, 0, 0, 1, 0, 0, 0, 2, 0],
            ],
            rl: [4, 6, 4, 5, 3, 2, -inf, -inf, -inf, -inf], ru: [4, 6, 4, 5, 3, 2, 50, 60, 70, 80],
            c: [Double](repeating: 1, count: 10), xl: [Double](repeating: 0, count: 10),
            xu: [Double](repeating: 10, count: 10), integer: [2, 4, 5, 6, 7, 9])
        let ws = Self.doubletonWorkspace(lp)
        #expect(ws.columnCount == [2, 4, 1, 3, 3, 1, 1, 1, 6, 1])

        // A continuous pair: the column with fewer other entries leaves.
        let continuous = ws.doubleton(row: 0)
        #expect(continuous?.removed == 0 && continuous?.kept == 1)
        #expect(continuous?.removedCoefficient == 1 && continuous?.keptCoefficient == 2 && continuous?.rhs == 4)
        #expect(continuous?.constant == 4 && continuous?.ratio == 2)
        #expect(continuous?.integral == false)
        // A mixed pair: the continuous column leaves, though the integer one has fewer
        // other entries and the lower index.
        let mixed = ws.doubleton(row: 1)
        #expect(mixed?.removed == 3 && mixed?.kept == 2)
        #expect(mixed?.constant == 3 && mixed?.ratio == 1.5)
        #expect(mixed?.integral == false)
        // An integral integer pair: y4 = 4 − 2·y5; y5 = 2 − y4/2 is not whole, so y4 leaves
        // though it has more other entries.
        let integral = ws.doubleton(row: 2)
        #expect(integral?.removed == 4 && integral?.kept == 5)
        #expect(integral?.constant == 4 && integral?.ratio == 2)
        #expect(integral?.integral == true)
        // An integer pair without a whole ratio in either role, three columns, and a
        // continuous column with 5 other entries beside an integer column.
        #expect(ws.doubleton(row: 3) == nil)
        #expect(ws.doubleton(row: 4) == nil)
        #expect(ws.doubleton(row: 5) == nil)
        // A row that is no equation.
        #expect(ws.doubleton(row: 6) == nil)
    }

    /// What a doubleton equation is: an active equation with exactly two stored entries in
    /// two columns that are in the problem and not fixed. Each row that is none stands
    /// beside the same row as one.
    @Test func aDoubletonIsAnEquationOfTwoColumnsThatCanMove() {
        let found = Self.doubletonWorkspace(Self.pairModel(1, 2, 4)).doubleton(row: 0)
        #expect(found?.removed == 0 && found?.kept == 1)

        // An inequality and a range (D9 (f)).
        for (lower, upper) in [(-inf, 4.0), (4.0, inf), (3.0, 4.0)] {
            let lp = denseLP(rows: [[1, 2]], rl: [lower], ru: [upper], c: [1, 1], xl: [0, 0], xu: [10, 10])
            #expect(Self.doubletonWorkspace(lp).doubleton(row: 0) == nil, "\(lower) to \(upper)")
        }
        // A fixed column: the row is a singleton row for rules 1 and 2.
        #expect(Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (3, 3))).doubleton(row: 0) == nil)
        #expect(Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box1: (3, 3))).doubleton(row: 0) == nil)
        // A row that has left.
        var gone = Self.doubletonWorkspace(Self.pairModel(1, 2, 4))
        gone.rowActive[0] = false
        #expect(gone.doubleton(row: 0) == nil)
        // A column with an infinite box is none of this: it can move.
        let free = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (-inf, inf), box1: (-inf, inf)))
        #expect(free.doubleton(row: 0)?.removed == 0)

        // Three columns, of which one leaves the row through the overlay: a doubleton
        // then, with the entries the overlay holds.
        let three = denseLP(rows: [[1, 2, 3], [0, 0, 1]], rl: [4, -inf], ru: [4, 9], c: [1, 1, 1], xl: [0, 0, 0], xu: [10, 10, 10])
        var ws = Self.doubletonWorkspace(three)
        #expect(ws.doubleton(row: 0) == nil)
        ws.setEntry(row: 0, column: 2, to: nil)
        ws.setEntry(row: 0, column: 1, to: 8)
        let overlaid = ws.doubleton(row: 0)
        #expect(overlaid?.removed == 0 && overlaid?.kept == 1 && overlaid?.keptCoefficient == 8)
        #expect(overlaid?.ratio == 8 && overlaid?.constant == 4)
        // Two columns and a stored zero: not taken.
        ws.setEntry(row: 0, column: 2, to: 0)
        #expect(ws.doubleton(row: 0) == nil)

        // The same column stored twice is one column: no doubleton.
        let stored = SparseCSC(rows: 1, cols: 2, colStart: [0, 2, 2], rowIndex: [0, 0], values: [1, 2])
        let twice = Self.doubletonWorkspace(
            CompiledLP(a: stored, c: [0, 0], xl: [0, 0], xu: [10, 10], rl: [4], ru: [4]))
        #expect(twice.rowCount == [2])
        #expect(twice.doubleton(row: 0) == nil)
    }

    /// Of two continuous columns the one with fewer other entries leaves, then the one
    /// with the lower index; and a column leaves only with at most 4 other entries.
    @Test func theColumnThatLeavesHasTheFewerOtherEntriesAndAtMostFour() {
        func removed(_ others0: Int, _ others1: Int, integer: [Int32] = []) -> Int? {
            Self.doubletonWorkspace(Self.pairModel(1, 2, 4, integer: integer, others0: others0, others1: others1))
                .doubleton(row: 0)?.removed
        }
        #expect(removed(2, 1) == 1)
        #expect(removed(1, 2) == 0)
        #expect(removed(2, 2) == 0)
        #expect(removed(0, 0) == 0)
        // 4 other entries are allowed, 5 are not: the other column leaves, or none.
        #expect(removed(4, 5) == 0)
        #expect(removed(5, 4) == 1)
        #expect(removed(5, 5) == nil)
        #expect(PresolveWorkspace.doubletonMaxColumn == 4)
        // A mixed pair: the continuous column or none, whatever the counts.
        #expect(removed(3, 0, integer: [1]) == 0)
        #expect(removed(4, 0, integer: [1]) == 0)
        #expect(removed(5, 0, integer: [1]) == nil)
        #expect(removed(0, 5, integer: [0]) == nil)
        #expect(removed(0, 3, integer: [0]) == 1)
    }

    /// Two integer columns: the column that leaves is one whose role keeps integrality
    /// (D6 (b), (d)); without such a role there is no doubleton and no verdict; a row
    /// without an integer point is left to M3, which finds it.
    @Test func twoIntegerColumnsNeedWholeRatiosInTheRoleTaken() {
        func found(_ a0: Double, _ a1: Double, _ b: Double, others0: Int = 0, others1: Int = 0) -> PresolveWorkspace.Doubleton? {
            Self.doubletonWorkspace(Self.pairModel(a0, a1, b, integer: [0, 1], others0: others0, others1: others1))
                .doubleton(row: 0)
        }
        // x0 + 2·x1 = 3: x0 = 3 − 2·x1 may leave, x1 may not.
        #expect(found(1, 2, 3)?.removed == 0)
        #expect(found(1, 2, 3, others0: 3)?.removed == 0)
        // 2·x0 + x1 = 3: x0 must not leave (x0 = 3/2 − x1/2), x1 may.
        let second = found(2, 1, 3)
        #expect(second?.removed == 1 && second?.kept == 0)
        #expect(second?.ratio == 2 && second?.constant == 3 && second?.integral == true)
        // 3·x0 + 3·x1 = 6: both roles keep integrality; fewer other entries, then the index.
        #expect(found(3, 3, 6)?.removed == 0)
        #expect(found(3, 3, 6, others0: 2, others1: 1)?.removed == 1)
        #expect(found(3, 3, 6)?.ratio == 1 && found(3, 3, 6)?.constant == 2)
        // A negative ratio: x0 − 2·x1 = −2.
        #expect(found(1, -2, -2)?.ratio == -2 && found(1, -2, -2)?.constant == -2)
        // 2·x0 + 3·x1 = 5: no role, and the row holds at (1, 1): no doubleton, no verdict.
        var neither = Self.doubletonWorkspace(Self.pairModel(2, 3, 5, integer: [0, 1]))
        #expect(neither.doubleton(row: 0) == nil)
        #expect(neither.integerRows() == nil)
        // 2·x0 + 4·x1 = 7 and 3·x0 + 3·x1 = 7: q whole and p not, no integer point (D6
        // (c)). No doubleton; M3 says that the row cannot hold.
        for (a0, a1, b) in [(2.0, 4.0, 7.0), (3.0, 3.0, 7.0)] {
            var none = Self.doubletonWorkspace(Self.pairModel(a0, a1, b, integer: [0, 1]))
            #expect(none.doubleton(row: 0) == nil, "\(a0), \(a1), \(b)")
            #expect(none.integerRows() != nil, "\(a0), \(a1), \(b): M3 finds the row")
        }
        // The control: the same rows over continuous columns are doubletons.
        #expect(Self.doubletonWorkspace(Self.pairModel(2, 3, 5)).doubleton(row: 0)?.removed == 0)
    }

    /// A ratio that is whole only within 1e-9 passes the row's test and is taken only
    /// where what it misses the row by, over the box of the column that stays, is within
    /// the feasibility tolerance (D8): `x0 + 2.0000000004·x1 = 4`.
    @Test func aRatioWholeWithinTheToleranceIsTakenOnlyWhereItsMissIsTolerated() {
        let near = 2.0000000004
        func test(_ upper: Double) -> PresolveWorkspace.DoubletonIntegrality {
            Self.doubletonWorkspace(Self.pairModel(1, near, 4, integer: [0, 1], box1: (0, upper)))
                .doubletonIntegrality(removedCoefficient: 1, keptCoefficient: near, rhs: 4, kept: 1)
        }
        func found(_ a1: Double, _ upper: Double) -> PresolveWorkspace.Doubleton? {
            Self.doubletonWorkspace(Self.pairModel(1, a1, 4, integer: [0, 1], box1: (0, upper))).doubleton(row: 0)
        }
        // The row's test passes whatever the box: |q − 2| = 4e-10.
        #expect(test(100).ratiosAreWhole && test(1000).ratiosAreWhole && test(inf).ratiosAreWhole)
        #expect(test(100).ratio == 2 && test(100).constant == 4)
        #expect(abs(test(100).ratioMiss - 4e-10) < 1e-15)
        #expect(test(100).constantMiss == 0)
        // Over [0, 100] the miss is 4e-8, within 1e-7: taken, with the whole ratio.
        #expect(test(100).missIsTolerated)
        #expect(found(near, 100)?.removed == 0 && found(near, 100)?.ratio == 2)
        // Over [0, 1000] it is 4e-7, and over an unbounded box it has no bound: refused.
        #expect(!test(1000).missIsTolerated)
        #expect(found(near, 1000) == nil)
        #expect(!test(inf).missIsTolerated)
        #expect(found(near, inf) == nil)
        // An exact ratio is taken over any box.
        #expect(found(2, 1000)?.removed == 0 && found(2, inf)?.removed == 0)
        // A ratio beyond 1e-9 fails the row's test.
        #expect(found(2.000000002, 1) == nil)
        // A ratio that rounds to 0 is none.
        #expect(found(0.0000000001, 1)?.removed != 0)
    }

    /// The cost of the second test in numbers (the owner's rule: a defense must not refuse
    /// a healthy case). Over 3,000 integer pairs: no pair of whole data is refused by
    /// either test; of the pairs of decimal data (tenths, whole ratios in exact
    /// arithmetic) the second test refuses only pairs with an unbounded box; and of the
    /// pairs whose ratio is off a whole number by a relative 1e-13 to 2e-10, it refuses
    /// some that the first test accepts.
    @Test func theMissTestRefusesNoPairOfWholeData() {
        var rng = SeededGenerator(seed: 0x5EED_0303)
        var whole = (pairs: 0, refusedByRatios: 0, refusedByMiss: 0)
        var decimal = (pairs: 0, refusedByRatios: 0, refusedByMiss: 0, refusedInABoundedBox: 0)
        var near = (pairs: 0, acceptedByRatios: 0, refusedByMiss: 0)
        for index in 0..<3000 {
            let t = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let q = Double(Int.random(in: 1...9, using: &rng)) * (Bool.random(using: &rng) ? 1 : -1)
            let p = Double(Int.random(in: -20...20, using: &rng))
            let bounded = Int.random(in: 0..<4, using: &rng) > 0
            let reach = bounded ? Double(Int.random(in: 1...1_000_000, using: &rng)) : inf
            let box = (-reach, reach)
            func test(_ a: Double, _ w: Double, _ b: Double) -> PresolveWorkspace.DoubletonIntegrality {
                Self.doubletonWorkspace(Self.pairModel(a, w, b, integer: [0, 1], box1: box))
                    .doubletonIntegrality(removedCoefficient: a, keptCoefficient: w, rhs: b, kept: 1)
            }
            switch index % 3 {
            case 0:
                let result = test(t, t * q, t * p)
                whole.pairs += 1
                if !result.ratiosAreWhole { whole.refusedByRatios += 1 }
                if !result.missIsTolerated { whole.refusedByMiss += 1 }
            case 1:
                let result = test(t / 10, (t * q) / 10, (t * p) / 10)
                decimal.pairs += 1
                if !result.ratiosAreWhole { decimal.refusedByRatios += 1 }
                if !result.missIsTolerated {
                    decimal.refusedByMiss += 1
                    if bounded { decimal.refusedInABoundedBox += 1 }
                }
            default:
                let off = [1e-13, 1e-11, 2e-10][Int.random(in: 0..<3, using: &rng)]
                let result = test(t, t * q * (1 + off), t * p)
                near.pairs += 1
                if result.ratiosAreWhole {
                    near.acceptedByRatios += 1
                    if !result.missIsTolerated { near.refusedByMiss += 1 }
                }
            }
        }
        print("MPR-03.3 theMissTestRefusesNoPairOfWholeData: whole data \(whole), tenths \(decimal), near-whole ratios \(near)")
        #expect(whole.pairs == 1000 && whole.refusedByRatios == 0 && whole.refusedByMiss == 0)
        #expect(decimal.refusedByRatios == 0)
        #expect(decimal.refusedInABoundedBox == 0)
        #expect(near.acceptedByRatios > 0 && near.refusedByMiss > 0)
    }
}
