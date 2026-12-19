
    /// `MIRCuts.boundDistance`: how far from both of its bounds, in absolute value, a
    /// continuous column must be at the point for the aggregation to cancel it with another
    /// row (§6.10, "strictly between its bounds").
    /// Protects: nothing of a cut's validity; the aggregation from spending one of its
    /// `mirMaxAggregation` rows on a column that the bound substitution takes care of: a
    /// column at a bound is the distance 0 from it and leaves the cut's violation as it is,
    /// and one that a solver left within its tolerance of a bound is such a column (an
    /// inference: the specification's row gives the number and not its reason). Absolute, in
    /// the column's own unit, as `mirVubTightness` is.
    static let mirBoundDistance = 1e-6
