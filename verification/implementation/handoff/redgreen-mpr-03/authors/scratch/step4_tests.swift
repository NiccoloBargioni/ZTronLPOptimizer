
// MARK: - MPR-03.4: the bounds of the column that leaves

extension PresolveMILPTests {
    /// The doubleton of row 0 of `lp` and the bounds its kept column gets.
    static func transferred(_ lp: CompiledLP) -> (doubleton: PresolveWorkspace.Doubleton, bounds: PresolveWorkspace.DoubletonBounds)? {
        let ws = doubletonWorkspace(lp)
        guard let found = ws.doubleton(row: 0), let bounds = ws.doubletonBounds(found) else { return nil }
        return (found, bounds)
    }

    /// The row of the specification, worded by which bound of the removed column supplies
    /// which end (D4): with `a_k/a_j > 0` the UPPER bound of x gives the lower end of y
    /// and its lower bound the upper end; with `a_k/a_j < 0` lower gives lower and upper
    /// gives upper.
    @Test func theRemovedColumnsBoundsMoveToItsPartner() {
        // x + 2·y = 4, x in [0, 2], y in [0, 5]: y in [1, 2], both ends supplied by x.
        let positive = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (0, 5)))
        #expect(positive?.doubleton.removed == 0)
        #expect(positive?.bounds.lower == 1 && positive?.bounds.upper == 2)
        #expect(positive?.bounds.lowerFromRemoved == true && positive?.bounds.upperFromRemoved == true)
        // The lower end follows x's upper bound, and only it; the upper end x's lower bound.
        let upperMoved = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 3), box1: (0, 5)))
        #expect(upperMoved?.bounds.lower == 0.5 && upperMoved?.bounds.upper == 2)
        let lowerMoved = Self.transferred(Self.pairModel(1, 2, 4, box0: (1, 2), box1: (0, 5)))
        #expect(lowerMoved?.bounds.lower == 1 && lowerMoved?.bounds.upper == 1.5)

        // x − 2·y = −2, x in [0, 2]: y in [1, 2], the lower end from x's lower bound, the
        // upper end from its upper bound.
        let negative = Self.transferred(Self.pairModel(1, -2, -2, box0: (0, 2), box1: (0, 5)))
        #expect(negative?.bounds.lower == 1 && negative?.bounds.upper == 2)
        #expect(negative?.bounds.lowerFromRemoved == true && negative?.bounds.upperFromRemoved == true)
        let upperMovedNegative = Self.transferred(Self.pairModel(1, -2, -2, box0: (0, 3), box1: (0, 5)))
        #expect(upperMovedNegative?.bounds.lower == 1 && upperMovedNegative?.bounds.upper == 2.5)
        let lowerMovedNegative = Self.transferred(Self.pairModel(1, -2, -2, box0: (1, 2), box1: (0, 5)))
        #expect(lowerMovedNegative?.bounds.lower == 1.5 && lowerMovedNegative?.bounds.upper == 2)

        // A negative a_j with a positive a_k is a negative ratio too: −x + 2·y = 2.
        let negated = Self.transferred(Self.pairModel(-1, 2, 2, box0: (0, 3), box1: (0, 5)))
        #expect(negated?.bounds.lower == 1 && negated?.bounds.upper == 2.5)
    }

    /// An infinite bound of the removed column gives no end, and an end is taken only
    /// where it is strictly tighter than the kept column's own bound: the step is told
    /// which column supplied each end.
    @Test func anEndIsTheRemovedColumnsOnlyWhereItIsTighter() {
        // x in [0, ∞): no lower end for y; the upper end 2 from x's lower bound.
        let halfOpen = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, inf), box1: (0, 5)))
        #expect(halfOpen?.bounds.lower == 0 && halfOpen?.bounds.upper == 2)
        #expect(halfOpen?.bounds.lowerFromRemoved == false && halfOpen?.bounds.upperFromRemoved == true)
        // x free: y keeps its box.
        let free = Self.transferred(Self.pairModel(1, 2, 4, box0: (-inf, inf), box1: (0, 5)))
        #expect(free?.bounds.lower == 0 && free?.bounds.upper == 5)
        #expect(free?.bounds.lowerFromRemoved == false && free?.bounds.upperFromRemoved == false)
        // y's own box inside [1, 2], and equal to it: its own bounds, not x's.
        let inside = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1.5, 1.75)))
        #expect(inside?.bounds.lower == 1.5 && inside?.bounds.upper == 1.75)
        #expect(inside?.bounds.lowerFromRemoved == false && inside?.bounds.upperFromRemoved == false)
        let equal = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1, 2)))
        #expect(equal?.bounds.lower == 1 && equal?.bounds.upper == 2)
        #expect(equal?.bounds.lowerFromRemoved == false && equal?.bounds.upperFromRemoved == false)
        // One end each.
        let mixed = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (1.5, 5)))
        #expect(mixed?.bounds.lower == 1.5 && mixed?.bounds.upper == 2)
        #expect(mixed?.bounds.lowerFromRemoved == false && mixed?.bounds.upperFromRemoved == true)
        // An unbounded y takes both ends.
        let open = Self.transferred(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (-inf, inf)))
        #expect(open?.bounds.lower == 1 && open?.bounds.upper == 2)
    }

    /// An integer column that stays has its ends rounded inward, after the workspace's
    /// snap: an end an ulp above a whole number is that number (D9 (e): rounded up to the
    /// next one it loses the row's only point).
    @Test func theEndsOfAnIntegerPartnerAreRoundedInwardAfterTheSnap() {
        // x + 2·y = 4, x in [0, 3] continuous, y integer: y ≥ 1/2 is y ≥ 1.
        let rounded = Self.transferred(Self.pairModel(1, 2, 4, integer: [1], box0: (0, 3), box1: (0, 5)))
        #expect(rounded?.doubleton.removed == 0)
        #expect(rounded?.bounds.lower == 1 && rounded?.bounds.upper == 2)
        // x in [0.5, 3.5]: y in [1/4, 7/4] is y = 1.
        let both = Self.transferred(Self.pairModel(1, 2, 4, integer: [1], box0: (0.5, 3.5), box1: (0, 5)))
        #expect(both?.bounds.lower == 1 && both?.bounds.upper == 1)
        // 0.1·x + 0.7·y = 2.5, x in [0, 4]: the lower end (2.5 − 0.4)/0.7 is 3 and comes out
        // as 3.0000000000000004; the upper end is 25/7. y = 3, not the crossed [4, 3].
        let lp = Self.pairModel(0.1, 0.7, 2.5, integer: [1], box0: (0, 4), box1: (0, 10))
        #expect((2.5 - 0.1 * 4) / 0.7 > 3)
        let snapped = Self.transferred(lp)
        #expect(snapped?.bounds.lower == 3 && snapped?.bounds.upper == 3)
        #expect(snapped?.bounds.lowerFromRemoved == true && snapped?.bounds.upperFromRemoved == true)
        // Two integer columns: y0 + 2·y1 = 4, y0 in [0, 3]: y1 in [1, 2] (the ends of
        // y0 = 4 − 2·y1).
        let integral = Self.transferred(Self.pairModel(1, 2, 4, integer: [0, 1], box0: (0, 3), box1: (0, 5)))
        #expect(integral?.doubleton.integral == true)
        #expect(integral?.bounds.lower == 1 && integral?.bounds.upper == 2)
    }

    /// `moveBounds` writes the box through `setBounds` (the activity follows), and bounds
    /// that cross end the run by the workspace's own rule.
    @Test func theMovedBoundsAreWrittenAndCrossedBoundsEndTheRun() {
        // x + 2·y = 4 with a second row y ≤ 100 that sees y's bounds in its activity.
        var ws = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, others1: 1, box0: (0, 2), box1: (0, 5)))
        let found = ws.doubleton(row: 0)
        let bounds = found.flatMap { ws.doubletonBounds($0) }
        #expect(found != nil && bounds != nil)
        if let found, let bounds {
            #expect(ws.moveBounds(found, to: bounds) == nil)
            #expect(ws.xl[1] == 1 && ws.xu[1] == 2)
            #expect(ws.activity.minActivity(1) == 1 && ws.activity.maxActivity(1) == 2)
            #expect(ws.xl[0] == 0 && ws.xu[0] == 2)
        }

        // y in [3, 5] and x in [0, 2]: y would be in [3, 2].
        var crossed = Self.doubletonWorkspace(Self.pairModel(1, 2, 4, box0: (0, 2), box1: (3, 5)))
        let crossing = crossed.doubleton(row: 0)
        let crossedBounds = crossing.flatMap { crossed.doubletonBounds($0) }
        #expect(crossedBounds?.lower == 3 && crossedBounds?.upper == 2)
        if let crossing, let crossedBounds {
            let reason = crossed.moveBounds(crossing, to: crossedBounds)
            #expect(reason?.contains("lower bound 3.0 above upper bound 2.0") == true)
        }

        // An end that overflows is none to write: no bounds, the row is not taken.
        let huge = Self.doubletonWorkspace(Self.pairModel(1e200, 1, 4, box0: (0, 1e200), box1: (0, 5)))
        let overflowing = huge.doubleton(row: 0)
        #expect(overflowing != nil)
        #expect(overflowing.flatMap { huge.doubletonBounds($0) } == nil)
    }
}
