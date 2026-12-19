
    // MARK: CUT-21.2: the column to cancel

    /// c₀ in [0, 4], c₁ in [1, 6], c₂ free, z an integer in [0, 5] and c₄ in [0, 4]
    /// (columns 0 to 4), with one row over all of them (the row is not read).
    static func cancelModel() -> CompiledLP {
        denseMIP(
            c: [0, 0, 0, 0, 0], rows: [[1, 1, 1, 1, 1]], rl: [-inf], ru: [20], xl: [0, 1, -inf, 0, 0],
            xu: [4, 6, inf, 5, 4], integer: [3])
    }

    /// Row CUT-21.2. At (0.2, 2.5, 7, 2.5, 0): c₀ is 0.2 from its lower bound, c₁ is 1.5
    /// from its lower bound (and 3.5 from the upper), c₂ is free, z is an integer column
    /// (2.5 from both of its bounds, and never chosen). With the free column in the base it
    /// is the one; without it, c₁; with every continuous column of the base at a bound, none.
    @Test func theFarthestContinuousColumnIsChosen() {
        let lp = Self.cancelModel()
        let x = [0.2, 2.5, 7, 2.5, 0]
        let all = MIRBase(columns: [0, 1, 2, 3], coefficients: [1, -2, 3, 1], rhs: 10)
        #expect(MIRCuts.columnToCancel(all, x: x, lp: lp) == 2)
        let bounded = MIRBase(columns: [0, 1, 3], coefficients: [1, -2, 1], rhs: 10)
        #expect(MIRCuts.columnToCancel(bounded, x: x, lp: lp) == 1)
        // c₀ at its lower bound and c₁ at its upper: nothing to cancel, though z is at 2.5.
        #expect(MIRCuts.columnToCancel(bounded, x: [0, 6, 7, 2.5, 0], lp: lp) == nil)
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [3], coefficients: [1], rhs: 1), x: x, lp: lp) == nil)
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [], coefficients: [], rhs: 1), x: x, lp: lp) == nil)
    }

    /// The distance is to the nearer bound, and a tie goes to the lower column.
    /// - c₀ at 3.9 is 0.1 from its upper bound 4 (3.9 from the lower), c₁ at 1.3 is 0.3 from
    ///   its lower bound 1: c₁, though c₀ is the farther from its lower bound.
    /// - c₀ at 2.5 is 1.5 from 4, c₁ at 2.5 is 1.5 from 1: the lower column, c₀.
    /// - c₀ and c₄ at 2, both 2 from either bound: the lower column again. With c₀ at 1 it
    ///   is c₄, the farther.
    @Test func theNearerBoundCountsAndATieGoesToTheLowerColumn() {
        let lp = Self.cancelModel()
        let base = MIRBase(columns: [0, 1, 4], coefficients: [1, 1, 1], rhs: 10)
        #expect(MIRCuts.columnToCancel(base, x: [3.9, 1.3, 0, 0, 0], lp: lp) == 1)
        #expect(MIRCuts.columnToCancel(base, x: [2.5, 2.5, 0, 0, 0], lp: lp) == 0)
        #expect(MIRCuts.columnToCancel(base, x: [2, 1, 0, 0, 2], lp: lp) == 0)
        #expect(MIRCuts.columnToCancel(base, x: [1, 1, 0, 0, 2], lp: lp) == 4)
    }

    /// Strictly between the bounds is more than 1e-6 from both. c₀ in [0, 4] alone in the
    /// base: at 5e-7 and at 4 − 5e-7 it is not cancelled, at 2e-6 and at 4 − 2e-6 it is. A
    /// value outside the bounds, or one that is a NaN, is not cancelled either.
    @Test func strictlyBetweenIsMoreThanTheDistance() {
        let lp = Self.cancelModel()
        let base = MIRBase(columns: [0], coefficients: [1], rhs: 10)
        func chosen(_ value: Double) -> Int32? { MIRCuts.columnToCancel(base, x: [value, 0, 0, 0, 0], lp: lp) }
        #expect(chosen(5e-7) == nil && chosen(4 - 5e-7) == nil)
        #expect(chosen(2e-6) == 0 && chosen(4 - 2e-6) == 0)
        #expect(chosen(-1) == nil && chosen(5) == nil && chosen(.nan) == nil)
        #expect(MIRCuts.boundDistance == 1e-6)
    }

    /// One bound that is infinite is infinitely far, and the other decides; two free columns
    /// go to the lower one. p in [0, ∞) at 3 is 3 from its bound, q in (−∞, 5] at 4 is 1
    /// from its own, f and g are free.
    @Test func aColumnWithOneBoundIsMeasuredFromIt() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 1, 1]], rl: [-inf], ru: [20], xl: [0, -inf, -inf, -inf],
            xu: [inf, 5, inf, inf], integer: [])
        let x = [3.0, 4, -100, 100]
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 0), x: x, lp: lp) == 0)
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 0), x: [0.5, 4, 0, 0], lp: lp) == 1)
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1, 2, 3], coefficients: [1, 1, 1, 1], rhs: 0), x: x, lp: lp) == 2)
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1, 3], coefficients: [1, 1, 1], rhs: 0), x: x, lp: lp) == 3)
        // At its one bound a column is not cancelled.
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1], coefficients: [1, 1], rhs: 0), x: [0, 5, 0, 0], lp: lp) == nil)
    }

    /// What is not looked at: a term whose coefficient is 0, and the flags of the problem
    /// where others are handed in.
    @Test func whatTheColumnToCancelSkips() {
        let lp = Self.cancelModel()
        let x = [0.2, 2.5, 7, 2.5, 0]
        // The free column with the coefficient 0 is no term of the base.
        #expect(MIRCuts.columnToCancel(MIRBase(columns: [0, 1, 2], coefficients: [1, 1, 0], rhs: 0), x: x, lp: lp) == 1)
        // With z flagged continuous it is the farthest of the bounded ones (2.5), and with
        // c₁ flagged integer only c₀ is left.
        let base = MIRBase(columns: [0, 1, 3], coefficients: [1, 1, 1], rhs: 0)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp, integer: [false, false, false, false, false]) == 3)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp, integer: [false, true, false, true, false]) == 0)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp, integer: [true, true, true, true, true]) == nil)
    }

    /// The bounds read are the simple ones (§13.17, item 51). x ≥ 0 with `x ≤ 3y`, y binary,
    /// at x = 1.5 and y = 0.5: x is on its variable upper bound, where the substitution of
    /// `mirCut` measures it from, and it is 1.5 from its simple lower bound: cancelled all
    /// the same.
    @Test func aColumnOnItsVariableBoundIsCancelledAllTheSame() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, 2], [1, -3, 0]], rl: [-inf, -inf], ru: [4.5, 0], xu: [inf, 1, 3], integer: [1, 2])
        #expect(MIRCuts.variableUpperBounds(of: lp)[0]?.bound == 3)
        let base = MIRBase(columns: [0, 2], coefficients: [1, 2], rhs: 4.5)
        #expect(MIRCuts.columnToCancel(base, x: [1.5, 0.5, 1.5], lp: lp) == 0)
    }
