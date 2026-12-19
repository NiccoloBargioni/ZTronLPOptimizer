
    /// `MIRCuts.halvings`: what the best divisor is divided by for three rows more (§6.10
    /// step 4).
    /// Protects: nothing; it is the rule. A divisor that is a part of a coefficient makes
    /// that coefficient a whole number of divisors and can leave the right-hand side a
    /// fraction where the divisor itself left it none.
    static let mirHalvings: [Double] = [2, 4, 8]
