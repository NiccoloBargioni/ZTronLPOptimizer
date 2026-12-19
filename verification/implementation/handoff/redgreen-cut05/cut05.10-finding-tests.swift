// CUT-05.10, the open choice of the quotient (finding 2b of the author's report on CUT-05.7;
// `F2b_pair` of verification/lean/GomorySubstitution.lean, proved and not built). One test,
// failing as the code stands, ready to paste into `CutReviewFindingTests`
// (Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift). It needs nothing but what
// that file already imports and `denseMIP` of the test target.

    /// CUT-05.10, the quotient as one double (the row as written; the session: an open choice
    /// for the owner, not a defect: every number below is a true bound). `GomoryCuts.eliminate`
    /// takes q̂ = fl(entry_k / a_ik) and charges every column of the eliminating row
    /// ε·|a_ij|, with ε = (|rem| + u + |low_k| + error_k) / |a_ik| and rem the remainder of
    /// the division. Where the eliminated entry is noise, ε is of the second order (2⁻¹⁰⁸ / 3 in
    /// the row's own example). Where it is a real entry, rem is the rounding of q̂ itself and
    /// ε is of the first order: about 2⁻⁵³·|q̂|.
    ///
    /// The model of CUT-05.10 (rows x₀ + x₁ + 0.25·x₂ + x₄ = 2.5 and 3·x₁ − x₃ = 0, x₁ free)
    /// with the entry 1 on x₁, as the row of x₀ has it when x₁ is nonbasic: q̂ = fl(1/3),
    /// rem = 1 − 3·fl(1/3) = 2⁻⁵⁴, ε = 2⁻⁵⁴ / 3 = 1.85e-17. x₃ and the logical of row 1 each
    /// move by 1/3 and take the error 1.85e-17: 2⁻⁵⁴ of what they moved by.
    ///
    /// What that costs: the error of the right-hand side of the shifted row takes
    /// error·|bound| for each of them (§6.5 step 2). With x₃ measured from a bound of 1e9 that
    /// is 1.85e-8, and from 1e15 it is 0.0185, which at f₀ = 0.5 takes 0.037 off the cut.
    ///
    /// With the quotient as a pair (q₁ = fl(1/3), q₂ = fl(rem / 3), and the remainder of the
    /// pair, 2⁻¹⁰⁸, in ε) the same columns would take 2⁻¹⁰⁸ / 3 = 1.03e-33: 2⁻¹⁰⁸ of what they
    /// moved by. The test asks for the second order with room to spare: 2⁻¹⁰⁰ of the entry.
    @Test func anEliminatedRealEntryLeavesErrorsOfTheSecondOrder() {
        let (third, inf) = (1.0 / 3, Double.infinity)
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1], rows: [[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rl: [2.5, 0], ru: [2.5, 0],
            xl: [0, -inf, 0, 0, 0], xu: [10, inf, 10, 1e9, 10], integer: [0, 2])
        var row = Tableau.Row(structural: [(0, 1, 0, 0), (1, 1, 0, 0)], logical: [(0, -1, 0, 0)], basicColumn: 0, value: 2.5)
        #expect(GomoryCuts.eliminate(column: 1, in: &row, lp: lp, bounds: GomoryCuts.bounds(of: lp)), "this holds today")
        // Row 1 is taken (3 against 1): x₃ and its logical get the entry fl(1/3).
        let onX3 = row.structural.first { $0.column == 3 }
        let onLogical = row.logical.first { $0.row == 1 }
        #expect(onX3?.entry == third && onLogical?.entry == third, "this holds today")
        // Today both errors are (2⁻⁵⁴ / 3).nextUp = 1.8503717077085944e-17, 2⁻⁵⁴ of the entry.
        #expect((onX3?.error ?? inf) <= 0x1p-100 * third, "the error on x₃ is \(onX3?.error ?? .nan)")
        #expect((onLogical?.error ?? inf) <= 0x1p-100 * third, "the error on the logical is \(onLogical?.error ?? .nan)")
    }
