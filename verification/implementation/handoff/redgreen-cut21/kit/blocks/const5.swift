
    /// `MIRCuts.maxAggregation`: the most rows an aggregation adds to the row it starts from
    /// (§6.10, "Aggregation").
    /// Protects: the time of a start row, which is one `mirCut` per row added and one for
    /// the start, each on a base as long as the rows used together; and the cuts from the
    /// length of such a base (an inference: §6.10 gives the number and not its reason).
    static let mirMaxAggregation = 4

    /// `MIRCuts.minViolation`: by how much, in absolute value on the structural columns, the
    /// point must violate a cut of an aggregation for the cut to be returned.
    /// Protects: the cut loop from cuts that the point violates by a rounding of the way
    /// back alone (in the substituted space the violation was above 0; the cut's own is that
    /// up to rounding); the least efficacy of `Cut.clean` is asked later and is relative to
    /// the cut's norm (an inference: the specification's row gives the number and not its
    /// reason).
    static let mirMinViolation = 1e-6
