
    /// `MIRCuts.complementationGain`: by how much, in absolute value, the efficacy of the
    /// best rounding must rise for an integer term to stay complemented the other way (§6.10
    /// step 4).
    /// Protects: the pass from keeping a change for the rounding of an efficacy, which is a
    /// quotient computed to nearest: a term complemented either way can give the same cut,
    /// and two computations of its efficacy can differ in the last place (an inference: the
    /// specification's row gives the number and not its reason).
    static let mirComplementationGain = 1e-9
