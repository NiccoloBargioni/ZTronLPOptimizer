
    // MARK: The closing review of CUT-19

    /// Finding 2 (medium). An integer term says whether it is shifted or complemented and
    /// what its range is, and not the bound it is measured from: L = ⌊xl⌋ or U = ⌈xu⌉. CUT-20
    /// needs it twice (x̄ at the point, and the way back to the problem's columns) and has to
    /// round outward again; with the bound as it stands, as §6.10 writes it, the cut is wrong
    /// (x in [0.5, 3.5] at 3.4: `−x̄ ≤ −1` undone from 3.5 is `x ≤ 2.5`, which removes 3).
    /// The reviewer's proposal is a stored value `origin`.
    @Test func anIntegerTermCarriesTheBoundItIsMeasuredFrom() {
        let term = SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: 4)
        let labels = Mirror(reflecting: term).children.compactMap(\.label)
        #expect(labels.contains("complemented") && labels.contains("upper"), "this holds today")
        #expect(labels.contains("origin"), "the term holds \(labels)")
    }

    /// Finding 2 b (low). `upper` of an integer term is `U − L` to nearest. From 2⁵³ on that
    /// can be a double below the range: L = −1 and U = 2⁵³ give 2⁵³ where the range is
    /// 2⁵³ + 1, so a term flipped the other way with it, `x̄′ = upper − x̄`, is −1 at x = U.
    @Test func theUpperOfAnIntegerTermIsNotBelowTheRange() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [-1], xu: [0x1p53], integer: [0])
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [0], integerCoefficients: [1], continuousTerms: [], rhs: 0),
            x: [0], lp: lp)
        #expect(row?.integerTerms.first?.complemented == false, "this holds today")
        // The range is 2⁵³ + 1; the least double not below it is 2⁵³ + 2.
        #expect((row?.integerTerms.first?.upper ?? 0) >= 0x1p53 + 2)
    }

    /// Finding 3 (low, the owner's choice). The bounds of an integer column are rounded
    /// outward, which is valid and gives away a whole unit on a bound a hair outside an
    /// integer: 2.9999999999 is read as 2 and 3.0000000001 as 4, where the propagator
    /// (`roundedInward`), presolve rule 6 and the oracle's own `integerBox` read both as 3.
    /// On the reviewer's row the best cut is then `3x₁ + 2x₂ ≤ 12` (efficacy 0.139) where
    /// from 3 it is `x₁ + x₂ ≤ 4` (0.530).
    @Test func aBoundAHairOutsideAnIntegerIsThatInteger() {
        // 3x₁ + 2x₂ ≤ 12.5, x₁ in [2.9999999999, 10] at 3, x₂ in [0, 10] at 1.75.
        let low = denseMIP(
            c: [0, 0], rows: [[3, 2]], rl: [-inf], ru: [12.5], xl: [2.9999999999, 0], xu: [10, 10], integer: [0, 1])
        let shifted = MIRCuts.substituteContinuous(MIRCuts.mirBases(row: 0, lp: low)[0], x: [3, 1.75], lp: low, vubs: [:])
            .flatMap { MIRCuts.substituteIntegers($0, x: [3, 1.75], lp: low) }
        #expect(shifted?.integerTerms.first?.complemented == false, "this holds today")
        #expect(shifted?.integerTerms.first?.upper == 7, "x̄₁ = x₁ − 3 is at most 7")
        #expect(shifted?.rhs == 3.5, "12.5 − 3·3")
        // 2x ≤ 20 with x in [0, 3.0000000001] at 3: complemented from 3.
        let high = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [20], xl: [0], xu: [3.0000000001], integer: [0])
        let complemented = MIRCuts.substituteContinuous(MIRCuts.mirBases(row: 0, lp: high)[0], x: [3], lp: high, vubs: [:])
            .flatMap { MIRCuts.substituteIntegers($0, x: [3], lp: high) }
        #expect(complemented?.integerTerms.first?.complemented == true, "this holds today")
        #expect(complemented?.integerTerms.first?.upper == 3)
        #expect(complemented?.rhs == 14, "20 − 2·3")
    }

    /// Finding 7 (low). What `variableUpperBounds` returns for a column is the binary and the
    /// bound, as row CUT-19.4 has it, and neither the row it was read from nor the column's
    /// coefficient there. CUT-20 needs both: the row is a source of every cut that used the
    /// bound (`Cut.origin`), and a point admitted with a tolerance τ on that row is above the
    /// bound by up to τ over the size of that coefficient.
    @Test func aVariableUpperBoundCarriesItsRowAndItsCoefficient() {
        let lp = denseMIP(c: [0, 0], rows: [[1, -5]], rl: [-inf], ru: [0], xu: [10, 1], integer: [1])
        let found = MIRCuts.variableUpperBounds(of: lp)[0]
        #expect(found?.binary == 1 && found?.bound == 5, "this holds today")
        let labels = found.map { Mirror(reflecting: $0).children.compactMap(\.label) } ?? []
        #expect(labels.contains("row"), "an entry holds \(labels)")
    }
}
