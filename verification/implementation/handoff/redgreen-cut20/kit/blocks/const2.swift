
    /// `MIRCuts.minFraction` and `MIRCuts.maxFraction`: the window of the fraction f of
    /// `b′/δ` in which a row is rounded for the divisor δ, `mirMinFraction ≤ f ≤
    /// mirMaxFraction` (§6.10 step 3).
    /// Protects: nothing of a cut's validity, which holds for every f in [0, 1); the numbers
    /// of the cut at the two ends of the formula (an inference: §6.10 gives the window and
    /// not its reason). The coefficients are divided by `1 − f`: within the window by 0.05
    /// at least, so that a cut's coefficients are at most 20 times the row's and what the
    /// row carries of rounding grows by no more; nearer to 1 they grow without bound. Near 0
    /// the cut takes at most f off the right-hand side.
    static let mirMinFraction = 0.05
    static let mirMaxFraction = 0.95
