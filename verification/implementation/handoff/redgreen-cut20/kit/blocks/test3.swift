
    // MARK: CUT-20.3: the divisors

    /// Row CUT-20.3. Nine terms strictly between their bounds with the nine coefficients
    /// 1 to 9 in magnitude: the divisors are the six of the largest x̄*, in that order. The
    /// values are 8.5 (coefficient 4), 7.5 (6), 6.5 (2), 5.5 (5), 4.5 (−7), 3.5 (8), and then
    /// 2.5, 1.5 and 0.5, which are left out. Then a row of six terms: the coefficient 2 twice
    /// and 3 as 3 and −3, a term at 0 and one at its upper bound; by x̄* the terms come as 3
    /// (coefficient 2), 2 (3), 1 (2 again), 0.5 (−3 again): the divisors are 2 and 3.
    @Test func theDivisorListIsBoundedAndOrdered() {
        let nine = Self.relaxedRow(
            [3, -7, 1, 9, 4, 2, 8, 6, 5], uppers: [Double](repeating: 10, count: 9), weights: [1], rhs: 20)
        let values = MIRPoint(integer: [0.5, 4.5, 2.5, 1.5, 8.5, 6.5, 3.5, 7.5, 5.5], slack: [0])
        #expect(MIRCuts.divisors(nine, at: values) == [4, 6, 2, 5, 7, 8])
        let six = Self.relaxedRow([2, 3, 2, -3, 5, 7], uppers: [4, 4, 4, 4, 4, 1], rhs: 9)
        #expect(MIRCuts.divisors(six, at: MIRPoint(integer: [1, 2, 3, 0.5, 0, 1], slack: [])) == [2, 3])
        // With the two terms at a bound moved inside, their coefficients are divisors too.
        #expect(MIRCuts.divisors(six, at: MIRPoint(integer: [1, 2, 3, 0.5, 3.5, 0.25], slack: [])) == [5, 2, 3, 7])
        #expect(MIRCuts.divisors(Self.relaxedRow([], rhs: 1), at: MIRPoint(integer: [], slack: [])) == [])
    }

    /// "Strictly between" is read by exact comparisons: a value of 1e-12 counts and 0 does
    /// not; a value above the upper bound, below 0 or a NaN does not. A term without an upper
    /// bound needs a value above 0 alone. A coefficient of 0, an infinite one and a NaN give
    /// no divisor. Among equal values the term that comes first in the row is first.
    @Test func whichTermsGiveADivisor() {
        func divisors(_ coefficients: [Double], uppers: [Double], at values: [Double]) -> [Double] {
            MIRCuts.divisors(
                Self.relaxedRow(coefficients, uppers: uppers, rhs: 1), at: MIRPoint(integer: values, slack: []))
        }
        #expect(divisors([2, 3, 5, 7], uppers: [4, 4, 4, 4], at: [1e-12, 0, 4, 4 - 1e-12]) == [7, 2])
        #expect(divisors([2, 3, 5, 7], uppers: [4, 4, 4, 4], at: [4.5, -0.5, .nan, 2]) == [7])
        #expect(divisors([2, 3, 5], uppers: [inf, inf, inf], at: [1e6, 0, 0.5]) == [2, 5])
        #expect(divisors([0, inf, .nan, -inf, 6], uppers: [4, 4, 4, 4, 4], at: [1, 2, 3, 1.5, 0.5]) == [6])
        #expect(divisors([2, 3, 5], uppers: [4, 4, 4], at: [1.5, 1.5, 1.5]) == [2, 3, 5])
        // Bounds that cross leave nothing between them.
        #expect(divisors([2], uppers: [-1], at: [0.5]) == [])
    }

    /// "Distinct" is within 1e-9, relative to the larger of the two: 1 and 1 + 5e-10 are one
    /// divisor, and the number returned is the one met first; 1 and 1 + 4e-9 are two. The
    /// relation is not transitive: with 1, 1 + 0.8e-9 and 1 + 1.6e-9, the two ends are both
    /// returned when the middle one comes last, and the middle one alone when it comes first.
    @Test func whatCountsAsOneDivisor() {
        func divisors(_ coefficients: [Double], at values: [Double]) -> [Double] {
            let uppers = [Double](repeating: 10, count: coefficients.count)
            return MIRCuts.divisors(
                Self.relaxedRow(coefficients, uppers: uppers, rhs: 1), at: MIRPoint(integer: values, slack: []))
        }
        #expect(divisors([1, 1 + 5e-10, 1 + 4e-9], at: [3, 2, 1]) == [1, 1 + 4e-9])
        #expect(divisors([1, 1 + 5e-10, 1 + 4e-9], at: [2, 3, 1]) == [1 + 5e-10, 1 + 4e-9])
        #expect(divisors([1000, -(1000 + 5e-7), 1000 + 4e-6], at: [3, 2, 1]) == [1000, 1000 + 4e-6])
        let (middle, end) = (1 + 0.8e-9, 1 + 1.6e-9)
        #expect(divisors([1, middle, end], at: [3, 1, 2]) == [1, end])
        #expect(divisors([1, middle, end], at: [2, 3, 1]) == [middle])
    }
