
    // MARK: CUT-20.1: the relaxation

    /// Row CUT-20.1: `2x̄ + 3t₁ − 4t₂ ≤ 5` keeps `2x̄`, the weight 4 on t₂ and b′. At 1,000
    /// random points with x̄ a nonnegative integer and t₁, t₂ ≥ 0 (multiples of 1/8, so that
    /// every sum below is exact) the relaxed row `2x̄ − 4t₂ ≤ 5` holds wherever the row does
    /// (`R3_example`), and at some points where the row does not (`R4_not_conversely`).
    @Test func nonnegativeContinuousTermsAreDropped() {
        let row = SubstitutedRow(
            integerTerms: [.init(column: 0, coefficient: 2, complemented: false, upper: inf)],
            continuousTerms: [
                .init(column: 1, coefficient: 3, kind: .lowerBound),
                .init(column: 2, coefficient: -4, kind: .upperBound),
            ], rhs: 5)
        let relaxed = MIRCuts.relaxed(row)
        #expect(relaxed.integerTerms == row.integerTerms)
        #expect(relaxed.slackTerms == [.init(column: 2, weight: 4, kind: .upperBound)])
        #expect(relaxed.rhs == 5)
        var rng = SeededGenerator(seed: 0x20_01)
        var (holding, relaxedOnly) = (0, 0)
        for _ in 0..<1000 {
            let x = Double(rng.integer(in: 0...4))
            // The distances by column: column 0 is the integer one.
            let t = [0, Double(rng.integer(in: 0...16)) / 8, Double(rng.integer(in: 0...16)) / 8]
            let rowHolds = 2 * x + 3 * t[1] - 4 * t[2] <= 5
            // The relaxed row as it is stored.
            var activity = 0.0
            for term in relaxed.integerTerms { activity += term.coefficient * x }
            for term in relaxed.slackTerms { activity -= term.weight * t[Int(term.column)] }
            let relaxedHolds = activity <= relaxed.rhs
            if rowHolds {
                holding += 1
                #expect(relaxedHolds, "x̄ = \(x), t = \(t)")
            } else if relaxedHolds {
                relaxedOnly += 1
            }
        }
        // Measured: 667 points of the row, and 227 of the relaxed row alone.
        #expect(holding >= 500 && relaxedOnly >= 100, "\(holding) and \(relaxedOnly)")
    }

    /// What stays is asked as "not c′ ≥ 0": a coefficient of 0, with either sign, is dropped
    /// and the smallest one above 0 too; a negative one stays, however small, in the order of
    /// the row and with its kind; a NaN stays as a weight that is a NaN (the rounding gives no
    /// row for it). The integer terms and b′ are the row's.
    @Test func whatTheRelaxationKeeps() {
        let vub = ContinuousSubstitution.Kind.variableUpperBound(binary: 7, bound: 2.5)
        let row = SubstitutedRow(
            integerTerms: [
                .init(column: 0, coefficient: -3, complemented: true, upper: 4),
                .init(column: 7, coefficient: 1.5, complemented: false, upper: 1),
            ],
            continuousTerms: [
                .init(column: 1, coefficient: -0.5, kind: vub),
                .init(column: 2, coefficient: 0, kind: .lowerBound),
                .init(column: 3, coefficient: -0.0, kind: .lowerBound),
                .init(column: 4, coefficient: 1e-300, kind: .upperBound),
                .init(column: 5, coefficient: -1e-300, kind: .upperBound),
                .init(column: 6, coefficient: -2, kind: .lowerBound),
            ], rhs: -1.25)
        let relaxed = MIRCuts.relaxed(row)
        #expect(relaxed.integerTerms == row.integerTerms)
        #expect(
            relaxed.slackTerms == [
                .init(column: 1, weight: 0.5, kind: vub), .init(column: 5, weight: 1e-300, kind: .upperBound),
                .init(column: 6, weight: 2, kind: .lowerBound),
            ])
        #expect(relaxed.rhs == -1.25)
        let bare = MIRCuts.relaxed(SubstitutedRow(integerTerms: row.integerTerms, continuousTerms: [], rhs: 3))
        #expect(bare.slackTerms.isEmpty && bare.integerTerms == row.integerTerms && bare.rhs == 3)
        let unknown = MIRCuts.relaxed(
            SubstitutedRow(
                integerTerms: [], continuousTerms: [.init(column: 0, coefficient: .nan, kind: .lowerBound)], rhs: 1))
        #expect(unknown.slackTerms.count == 1 && unknown.slackTerms.first?.weight.isNaN == true && unknown.rhs == 1)
    }
