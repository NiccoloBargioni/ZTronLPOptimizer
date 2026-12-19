
extension MIRCutTests {
    // MARK: The closing review of CUT-19, findings 2, 5 and 6 (the integer step)

    /// Four integer columns in [0, 10].
    private static func fourIntegers() -> CompiledLP {
        denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 1, 1]], rl: [-inf], ru: [inf], xu: [10, 10, 10, 10],
            integer: [0, 1, 2, 3])
    }

    /// Finding 5 a: the point of an integer column is read by its column, not by its place in
    /// the row. Mutant: `x[p]` for `x[j]`.
    @Test func thePointOfAnIntegerColumnIsReadByItsColumn() {
        // 2x₁ + 5x₃ ≤ 20 at x₁ = 1 (shifted) and x₃ = 9 (complemented); the columns at the
        // places 0 and 1 of the point, x₀ = 9 and x₁ = 1, would say the opposite of both.
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [1, 3], integerCoefficients: [2, 5], continuousTerms: [], rhs: 20),
            x: [9, 1, 9, 9], lp: Self.fourIntegers())
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [
                        .init(column: 1, coefficient: 2, complemented: false, upper: 10),
                        .init(column: 3, coefficient: -5, complemented: true, upper: 10),
                    ], continuousTerms: [], rhs: -30))
    }

    /// Finding 5 b: the nearness is measured from the rounded bounds. x in [0, 3.5] at 1.9 is
    /// 1.9 from ⌊0⌋ and 2.1 from ⌈3.5⌉ = 4: shifted. From the bounds as they stand it would be
    /// 1.6 from 3.5 and complemented. Mutant: the bounds as they stand in the comparison.
    @Test func theNearnessOfAnIntegerColumnIsMeasuredFromTheRoundedBounds() {
        let lp = denseMIP(c: [0], rows: [[2]], rl: [-inf], ru: [7], xl: [0], xu: [3.5], integer: [0])
        let row = Self.substituted(MIRCuts.mirBases(row: 0, lp: lp)[0], at: [1.9], lp: lp)
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [.init(column: 0, coefficient: 2, complemented: false, upper: 4)],
                    continuousTerms: [], rhs: 7))
    }

    /// Finding 5 c: the continuous terms pass through the integer step as they are, in their
    /// order. Mutants: the terms reversed; the coefficient of a variable-bound term negated.
    @Test func theContinuousTermsPassThroughAsTheyAre() {
        let terms: [ContinuousSubstitution.Term] = [
            .init(column: 2, coefficient: -0.5, kind: .variableUpperBound(binary: 1, bound: 8)),
            .init(column: 0, coefficient: 3, kind: .lowerBound),
            .init(column: 3, coefficient: -7, kind: .upperBound),
        ]
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [1], integerCoefficients: [4], continuousTerms: terms, rhs: 6),
            x: [0, 1, 0, 0], lp: Self.fourIntegers())
        #expect(row?.continuousTerms == terms)
        #expect(row?.integerTerms == [.init(column: 1, coefficient: 4, complemented: false, upper: 10)])
        #expect(row?.rhs == 6)
    }

    /// Finding 5 d: a term of an integer column with the coefficient 0 is no term, and its
    /// column disqualifies nothing, free or not. Mutant: the zero term not skipped.
    @Test func aZeroTermOfAnIntegerColumnIsNoTerm() {
        // Column 0 is a free integer column; 0·x₀ + 3x₁ ≤ 10 at x₁ = 1.
        let lp = denseMIP(
            c: [0, 0], rows: [[1, 1]], rl: [-inf], ru: [inf], xl: [-inf, 0], xu: [inf, 5], integer: [0, 1])
        let row = MIRCuts.substituteIntegers(
            ContinuousSubstitution(integerColumns: [0, 1], integerCoefficients: [0, 3], continuousTerms: [], rhs: 10),
            x: [0, 1], lp: lp)
        #expect(
            row
                == SubstitutedRow(
                    integerTerms: [.init(column: 1, coefficient: 3, complemented: false, upper: 5)],
                    continuousTerms: [], rhs: 10))
        // With a coefficient the free column does disqualify the row.
        #expect(
            MIRCuts.substituteIntegers(
                ContinuousSubstitution(
                    integerColumns: [0, 1], integerCoefficients: [1, 3], continuousTerms: [], rhs: 10),
                x: [0, 1], lp: lp) == nil)
    }

    /// Finding 5 e: a side of the integer step that is not finite gives no row. Mutant: the
    /// test of a finite side removed.
    @Test func aSideOfTheIntegerStepThatIsNotFiniteGivesNoRow() {
        // 1e300·x ≤ 1e308 with x in [−1e10, 0] at its lower bound: the product taken off is
        // beyond the largest double.
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [-1e10], xu: [0], integer: [0])
        func row(_ coefficient: Double, _ rhs: Double) -> SubstitutedRow? {
            MIRCuts.substituteIntegers(
                ContinuousSubstitution(
                    integerColumns: [0], integerCoefficients: [coefficient], continuousTerms: [], rhs: rhs),
                x: [-1e10], lp: lp)
        }
        #expect(row(1e300, 1e308) == nil)
        #expect(row(1, 1e308) != nil)
        // A side or a coefficient that comes in not finite.
        #expect(row(1, .infinity) == nil)
        #expect(row(1, .nan) == nil)
        #expect(row(.infinity, 1) == nil)
        #expect(row(.nan, 1) == nil)
    }

    /// Finding 5 f: a bound of an integer column that is a NaN, or infinite the wrong way
    /// round, is no bound; a point that is infinite or a NaN still picks a bound. Mutants:
    /// `upper` computed without asking whether both bounds are finite; the complement chosen
    /// without asking whether there is a lower bound.
    @Test func aBoundOfAnIntegerColumnThatIsNoNumberIsNoBound() {
        func term(xl: Double, xu: Double, at point: Double) -> SubstitutedRow.IntegerTerm?? {
            let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [xl], xu: [xu], integer: [0])
            let row = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [2], continuousTerms: [], rhs: 50),
                x: [point], lp: lp)
            return row.map { $0.integerTerms.first }
        }
        let shifted = SubstitutedRow.IntegerTerm(column: 0, coefficient: 2, complemented: false, upper: inf)
        let complemented = SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: inf)
        // A NaN on one side: measured from the other, wherever the point is.
        #expect(term(xl: .nan, xu: 5, at: 0) == complemented)
        #expect(term(xl: 2, xu: .nan, at: 100) == shifted)
        // Infinite the wrong way round.
        #expect(term(xl: inf, xu: 5, at: 0) == complemented)
        #expect(term(xl: 2, xu: -inf, at: 100) == shifted)
        // No bound at all.
        #expect(term(xl: .nan, xu: .nan, at: 0) == nil)
        #expect(term(xl: inf, xu: -inf, at: 0) == nil)
        // A point that is infinite or a NaN, both bounds finite: +∞ is nearer to the upper
        // bound, −∞ to the lower one, and a NaN is shifted.
        let both = SubstitutedRow.IntegerTerm(column: 0, coefficient: 2, complemented: false, upper: 3)
        #expect(term(xl: 2, xu: 5, at: -inf) == both)
        #expect(term(xl: 2, xu: 5, at: .nan) == both)
        #expect(
            term(xl: 2, xu: 5, at: inf)
                == SubstitutedRow.IntegerTerm(column: 0, coefficient: -2, complemented: true, upper: 3))
    }

    /// Finding 2 b and c, the edges of `upper` that the type's doc names: `+∞` where the
    /// difference of two finite bounds overflows, below 0 where the bounds cross by 1 or more,
    /// and above 0 where they cross by less.
    @Test func theUpperOfAnIntegerTermAtItsEdges() {
        func upper(xl: Double, xu: Double) -> Double? {
            let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [inf], xl: [xl], xu: [xu], integer: [0])
            return MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [1], continuousTerms: [], rhs: 0),
                x: [0], lp: lp)?.integerTerms.first?.upper
        }
        #expect(upper(xl: -1e308, xu: 1e308) == inf)
        #expect(upper(xl: 5, xu: 2) == -3)
        #expect(upper(xl: 2.6, xu: 2.4) == 1)
    }

    /// Finding 5 g: the preconditions of the two substitutions stop the process: a scaled
    /// working copy, a point shorter than the problem, a base out of order, flags shorter than
    /// the problem. Mutants: each precondition removed.
    @Test func thePreconditionsOfTheSubstitutionsStopTheProcess() async {
        let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-inf], ru: [6], xu: [3, 1], integer: [0])
        #expect(Scaler.scale(lp, mode: .equilibration).scaling != nil, "the copies below are scaled ones")
        // The same calls on the problem itself go through.
        #expect(Self.substituted(MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), at: [1, 0.5], lp: lp) != nil)
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), x: [1, 0.5],
                lp: Scaler.scale(lp, mode: .equilibration), vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [4], continuousTerms: [], rhs: 6),
                x: [1, 0.5], lp: Scaler.scale(lp, mode: .equilibration))
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), x: [1], lp: lp, vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteIntegers(
                ContinuousSubstitution(integerColumns: [0], integerCoefficients: [4], continuousTerms: [], rhs: 6),
                x: [1], lp: lp)
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [1, 0], coefficients: [2, 4], rhs: 6), x: [1, 0.5], lp: lp, vubs: [:])
        }
        await #expect(processExitsWith: .failure) {
            let lp = denseMIP(c: [1, 1], rows: [[4, 2]], rl: [-Double.infinity], ru: [6], xu: [3, 1], integer: [0])
            _ = MIRCuts.substituteContinuous(
                MIRBase(columns: [0, 1], coefficients: [4, 2], rhs: 6), x: [1, 0.5], lp: lp, vubs: [:],
                integer: [true])
        }
    }
}
