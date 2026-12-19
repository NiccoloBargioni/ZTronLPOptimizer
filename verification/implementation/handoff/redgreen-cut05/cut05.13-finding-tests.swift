// CUT-05.13: one finding, measured on the model of the step, as a test that fails as the code
// stands and says what should hold. Ready to paste into `CutReviewFindingTests`
// (Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift); it needs nothing but what
// that file imports, and `denseMIP`.

    /// CUT-05.13, an open choice of the owner's measured (the session: not repaired, the row's
    /// reading is built; the choice is "how the raise scales with a basic column's distance").
    /// A small term on a column without a range cannot be dropped and is raised to the floor,
    /// 2e-6 of the largest γ. The raise costs `(floor − γ)·distance` of the cut's violation at
    /// the LP point, with nothing to hold it: on the model of the step (x₁ in [0, +∞) with
    /// the rounding 2⁻⁵⁴ in the row of x₀, the largest γ is 2) it is 1.2e-4 with x₁ basic at
    /// 30, and the whole right-hand side with x₁ basic at 2.5e5 or more. At 1e6 the left side
    /// at the LP point is 4.0 against a right-hand side of 1: the row is healthy, x₀ is at
    /// 2.5, the cut is valid, and it cuts nothing off. With every term as the formula gives
    /// it, the left side there is 2⁻⁵³ × 1e6 = 1.1e-10.
    ///
    /// What should hold: the cut of a healthy row is violated at the point of the LP it was
    /// derived from. (Two ways that would do it, neither built: the column eliminated through
    /// the row that defines it, as a column without any bound is, here x₁ = K·x₃ / 3, after
    /// which the row has no small term; or the raise bounded by what it may cost.)
    @Test func aNoiseTermOnABasicColumnFarFromItsBoundDoesNotCostTheCut() throws {
        // The model of CUT-05.13 with x₁ basic at 1e6: the rows x₀ + x₁ + 0.25·x₂ + c·x₃ and
        // 3·x₁ − K·x₃, K = 2³², c = 1 − fl(1/3)·K, with the sides 1000002.5 and 3e6.
        let (third, K) = (1.0 / 3, 0x1p32)
        let lp = denseMIP(
            c: [1, 1, 1, 1], rows: [[1, 1, 0.25, 1 - third * K], [0, 3, 0, -K]], rl: [1_000_002.5, 3e6],
            ru: [1_000_002.5, 3e6], xl: [0, 0, 0, 0], xu: [10, .infinity, 10, 10], integer: [0, 2])
        let basis = Basis(status: [.basic, .basic, .atLower, .atLower, .fixed, .fixed], basic: [0, 1])
        let point: [Double] = [2.5, 1e6, 0, 0]
        let tableau = try Tableau(lp: lp, basis: basis, x: point)
        let row = tableau.wholeRow(ofBasicColumn: 0)
        let cut = try GomoryCuts.gomoryRow(row, lp: lp, basis: basis, x: point).get()
        // At the LP point only x₁ is away from its bound: the left side is its term.
        let onX1 = try #require(cut.terms.first { $0.column == 1 })
        let left = onX1.gamma * (point[1] - onX1.bound)
        #expect(left < 1 - cut.relaxation, "the left side at the LP point is \(left), the right-hand side \(1 - cut.relaxation)")
        // The same row with every term as the formula gives it is violated there by all but
        // 1.1e-10: this part holds today.
        let every = try GomoryCuts.coefficients(of: GomoryCuts.shifted(row, lp: lp, basis: basis, x: point).get()).get()
        let before = try #require(every.first { $0.term.column == 1 })
        #expect(before.gamma * before.term.distance <= 1.2e-10 && before.term.distance == 1e6 && before.term.range == .infinity)
    }
