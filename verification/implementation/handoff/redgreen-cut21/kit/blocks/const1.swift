
    /// `MIRCuts.rowTightness`: how much slack a side of a row may have at the point, relative
    /// to `max(1, |rhs|)`, and count as tight: for the rows an aggregation starts from and
    /// for the rows it adds (§6.10, "Aggregation").
    /// Protects: nothing of a cut's validity (a sum of rows of the problem holds whether they
    /// are tight or not); the search for a violated cut from rows that the point has slack
    /// on, whose aggregate has that slack too and is the harder to violate for it (an
    /// inference: §6.10 has "tight at x*" and the specification's rows give the number and
    /// not its reason). It is relative to the right-hand side alone: a row whose terms are
    /// large beside its side is read more strictly than the solver that produced the point
    /// reads it.
    static let mirRowTightness = 1e-6

    /// `MIRCuts.minFractionality`: how far from an integer the value of an integer column
    /// must be at the point for a row that holds it to be one an aggregation starts from
    /// (§6.10, "holds an integer column with a fractional value").
    /// Protects: nothing of a cut's validity; the rounds from starting at rows whose integer
    /// columns the search takes as integral (the number is the default of
    /// `Tolerances.integrality`; the specification's row gives none).
    static let mirMinFractionality = 1e-6
