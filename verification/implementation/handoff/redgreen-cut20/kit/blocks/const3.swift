
    /// `MIRCuts.maxDivisors`: the most divisors a row is rounded for before the parts of the
    /// best one (§6.10 step 4).
    /// Protects: the time of a row. Each divisor is one rounding of the whole row, and the
    /// complementation pass asks for the list once per integer term strictly between its
    /// bounds.
    static let mirMaxDivisors = 6

    /// `MIRCuts.divisorTolerance`: how far two coefficients may be apart, relative to the
    /// larger, and be one divisor (§6.10 step 4, "distinct").
    /// Protects: the list of at most `mirMaxDivisors` from holding one divisor several times
    /// in coefficients that differ by rounding alone, each of which would give the same row
    /// again (an inference: the specification's row gives the number and not its reason).
    static let mirDivisorTolerance = 1e-9
