// CUT-05.11: two open choices that the row makes one way, each as a test that fails as the
// code stands and says what would hold the other way. Ready to paste into
// `CutReviewFindingTests` (Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift); they
// need nothing but what that file imports and `denseMIP` of the test target.

    /// CUT-05.11, a logical without a bound (the session: an open choice, not a defect: the
    /// refusal is valid and counted). The row sends every column without a finite bound to
    /// `eliminate`, which takes structural columns only, so a logical without a bound ends
    /// the row as `.unbounded`. Such a logical is that of a row with both sides infinite
    /// whose activity is not bounded either; it is always basic, and in the row of another
    /// basic column its entry is a 0 or the noise of the solve.
    ///
    /// Its entry can be taken out exactly, with no division: the logical of row i has the
    /// coefficient −ρ_i, and the multiplier ρ − ρ_i·e_i gives a row in which it is 0
    /// (`W3_logical_row` with q = ρ_i; `W3_entries` for the columns of row i, which move by
    /// −ρ_i·a_ij). That needs every column of row i to have a bound, as an elimination does.
    ///
    /// The model: x₀ integer in [0, 10] basic, x₁ and x₂ in [0, +∞) at lower; row 0,
    /// x₀ + x₁ = 2.5, fixed; row 1, x₁ − x₂, with no side, its logical basic. The row of x₀
    /// with the noise 2⁻⁵⁴ on the logical of row 1 is refused today with the column n + 1 = 4.
    /// Taken out, the noise goes to x₁ (0.5 + 2⁻⁵⁴) and x₂ (−2⁻⁵⁴), both at their bound 0, and
    /// the right-hand side stays 2.5.
    @Test func aNoiseEntryOnALogicalWithoutABoundDoesNotCostTheRow() {
        let inf = Double.infinity
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 0], [0, 1, -1]], rl: [2.5, -inf], ru: [2.5, inf], xl: [0, 0, 0], xu: [10, inf, inf],
            integer: [0])
        let basis = Basis(status: [.basic, .atLower, .atLower, .fixed, .basic], basic: [0, 4])
        let row = Tableau.Row(
            structural: [(0, 1, 0, 0), (1, 0.5, 0, 0)], logical: [(0, -1, 0, 0), (1, 0x1p-54, 0, 0)], basicColumn: 0, value: 2.5)
        let result = GomoryCuts.shifted(row, lp: lp, basis: basis, x: [2.5, 0, 0])
        // Today: .failure(.unbounded(column: 4)).
        guard case .success(let shifted) = result else {
            Issue.record("the row is refused: \(result)")
            return
        }
        #expect(shifted.fraction == 0.5 && shifted.terms.map(\.column) == [0, 1, 2])
    }

    /// CUT-05.11, a column whose two bounds are equal (the session: an open choice). The row
    /// sends a column to the right-hand side alone, with no term, when its status is `.fixed`
    /// and its two bounds are equal. A column whose pair is equal under another status is a
    /// term with the range 0: its t is 0 at every feasible point, so the term says nothing,
    /// and it is a coefficient all the same for what follows to carry (CUT-05.13 drops it
    /// when it is small and it costs less than raising it; on a tie of the two costs, which
    /// is the case when the point sits on the bound, it is raised to the floor).
    ///
    /// The case that occurs: the logical of an equality row that is basic at its side (a
    /// degenerate basis). On the 70 solved problems of the suite's helpers, 9 of the 76
    /// logicals of equality rows are basic, the other 67 `.fixed`.
    ///
    /// The model: x₀ integer in [0, 10] basic, x₁ in [0, 10] at lower; row 0, x₀ + x₁ = 2.5,
    /// fixed; row 1, x₁ = 0 as a row, its logical basic. The row of x₀ with the noise 2⁻⁵⁴ on
    /// the logical of row 1 gives a term on it today (column 3, range 0).
    @Test func aColumnWhoseBoundsAreEqualHasNoTermWhateverItsStatus() throws {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1], [0, 1]], rl: [2.5, 0], ru: [2.5, 0], xl: [0, 0], xu: [10, 10], integer: [0])
        let basis = Basis(status: [.basic, .atLower, .fixed, .basic], basic: [0, 3])
        let row = Tableau.Row(
            structural: [(0, 1, 0, 0), (1, 0.5, 0, 0)], logical: [(0, -1, 0, 0), (1, 0x1p-54, 0, 0)], basicColumn: 0, value: 2.5)
        let shifted = try GomoryCuts.shifted(row, lp: lp, basis: basis, x: [2.5, 0]).get()
        #expect(shifted.fraction == 0.5, "this holds today")
        // Today: [0, 1, 3], the last with the range 0.
        #expect(shifted.terms.map(\.column) == [0, 1])
    }
