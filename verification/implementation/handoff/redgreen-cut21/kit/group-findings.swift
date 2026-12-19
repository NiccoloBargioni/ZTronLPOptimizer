
    // MARK: Closing review of CUT-21 (the group)

    /// Finding 7 (low; §13.17, item 51 (j)). What is rounded is paid for by the lower bound
    /// wherever the column has one, whatever that costs, though the upper bound would pay
    /// less: the price is then a number of the size of the cuts' violations, and a cut that
    /// is violated by less is lost. Valid either way. `MIRCutTests.pricedModel`, base
    /// `c + z ≤ 0`, u = 2⁻⁵⁶:
    /// - t in [−1e15, 5], multiplier the double below 1/10: `3·multiplier` lies between two
    ///   doubles 4u apart. Stored downward, the lower bound pays 4u·1e15 = 0.0555; stored
    ///   upward, the upper bound would pay 4u·5 = 2.8e-16.
    /// - c in [−1e15, 5]: `partner` rounds the multiplier downward for a residue of 6u, and
    ///   the lower bound pays 6u·1e15 = 0.083; with the multiplier 0.1 the residue is −4u,
    ///   and the upper bound pays 4u·5.
    @Test func theCheaperBoundPaysForWhatIsRounded() throws {
        let base = MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0)
        let wide = MIRCutTests.pricedModel(c: 0...8, t: -1e15...5)
        let rounded = try #require(MIRCuts.aggregate(base, row: 0, multiplier: (0.1).nextDown, cancelling: 0, lp: wide))
        #expect(rounded.rhs <= 1e-12, "the side is \(rounded.rhs)")
        let lp = MIRCutTests.pricedModel(c: -1e15...5, t: 0...8)
        let found = try #require(MIRCuts.partner(for: 0, in: base, used: [], x: [0, 0, 0], lp: lp))
        let next = try #require(MIRCuts.aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: 0, lp: lp))
        #expect(next.rhs <= 1e-12, "the side is \(next.rhs)")
    }

    /// The closing review, point 3 (§13.17, item 51 (h)): where the farthest column has no
    /// row the aggregation ends, though the next farthest has one. The row of the step names
    /// one call of each function, and that is what is built; the reviewer would have it
    /// among the open findings, for a continuous column that the start row alone holds
    /// (overtime, a backlog, a slack) ends an aggregation at once. The model of
    /// `MIRCutTests.whenTheFarthestColumnHasNoRowTheAggregationEnds`: c₁ is named and has no
    /// row; through c₂ the aggregate is `z + c₁ − w ≤ 0.375` and the cut `z ≤ 0`, violated by
    /// 0.25. HiGHS tries one more column, the best of the other sign.
    @Test func whenTheFarthestColumnHasNoRowTheNextIsTried() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, -1, 0], [0, 0, 1, -1]], rl: [-inf, 0], ru: [0.375, 0], xu: [3, 10, 10, 0.375],
            integer: [0])
        let x = [0.25, 0.5, 0.375, 0.375]
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        let cuts = MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:])
        #expect(cuts.contains { $0.violation(at: x) == 0.25 }, "\(cuts.count) cuts")
    }
