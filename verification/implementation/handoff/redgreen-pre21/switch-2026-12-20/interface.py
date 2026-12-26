# The switch of specification §13.17 item 42 (i)/(vi): how rule M1 reads the tolerance.
# Step 1: the interface only (the enumeration, the option, the search's parameter). The case
# `.row` does what `.column` does until step 2.
import sys
root = sys.argv[1]
def patch(path, pairs):
    p = root + '/' + path
    s = open(p).read()
    for old, new in pairs:
        assert s.count(old) == 1, (path, old[:70], s.count(old))
        s = s.replace(old, new)
    open(p, 'w').write(s)

patch('Sources/ZTronLPCore/Model/Presolve.swift', [
('''        /// Options with every rule, at most 20 passes and the default reading of a computed
        /// cost and of a near multiple among duplicate columns unless told otherwise.
        public init(
            rules: Rules = .all, maxPasses: Int = 20, zeroCost: ZeroCost = .withinAccountedRounding,
            nearDuplicateColumns: NearDuplicateColumns = .acceptedInsideRange
        ) {
            self.rules = rules
            self.maxPasses = maxPasses
            self.zeroCost = zeroCost
            self.nearDuplicateColumns = nearDuplicateColumns
        }
''',
'''        /// In whose units rule M1 (bound tightening by activity, v0.2 §7.3) reads the
        /// feasibility tolerance (§13.17 item 42; the owner, 2026-12-20: "Build the switch").
        /// Two readings of one rule, to be decided by measurement: neither is the exact one,
        /// which has no tolerance.
        public enum BoundTighteningTolerance: Sendable, Equatable, CaseIterable {
            /// In the column's units, the reading of HiGHS and the default: the bound a row
            /// implies is the exact quotient, an integer column's is rounded inward with a
            /// snap of the feasibility tolerance (`boundTighteningSnap`), and a column whose
            /// bounds then cross by more than the tolerance ends the run as infeasible.
            /// What it costs: a point that misses a row by less than the search admits on a
            /// row can lie outside the bound, behind a coefficient below 1 in magnitude or
            /// at a large magnitude, and the search with M1 then answers otherwise than
            /// the search without it (`BoundTighteningSmallCoefficientFindingTests`,
            /// `BoundTighteningLargeMagnitudeFindingTests`; HiGHS answers such a model
            /// otherwise with its presolve than without).
            case column
            /// In the row's units, as the search's incumbent rule reads it (§9.5): a bound
            /// is taken only where no point that rule admits lies outside it. The bounds
            /// are those of `LinearPropagator` (§8.2), run over the problem's rows from the
            /// run's working bounds: each row with its allowance, the feasibility tolerance
            /// in the row's unit plus the rounding the rule allows on the row's sum. What
            /// it costs: weaker bounds (at a large magnitude the rounding term is the
            /// larger one and a row may give nothing), and a propagation over the whole
            /// problem in each pass.
            case row
        }

        /// How rule M1 reads the tolerance; `.column` by default. Read by M1 only, so in
        /// mode `.boundsOnly` only.
        public var boundTighteningTolerance: BoundTighteningTolerance

        /// Options with every rule, at most 20 passes and the default reading of a computed
        /// cost, of a near multiple among duplicate columns and of M1's tolerance unless
        /// told otherwise.
        public init(
            rules: Rules = .all, maxPasses: Int = 20, zeroCost: ZeroCost = .withinAccountedRounding,
            nearDuplicateColumns: NearDuplicateColumns = .acceptedInsideRange,
            boundTighteningTolerance: BoundTighteningTolerance = .column
        ) {
            self.rules = rules
            self.maxPasses = maxPasses
            self.zeroCost = zeroCost
            self.nearDuplicateColumns = nearDuplicateColumns
            self.boundTighteningTolerance = boundTighteningTolerance
        }
'''),
])

patch('Sources/ZTronLPCore/Model/PresolveWorkspace.swift', [
('''    /// `Tolerances.primalFeasibility` of the run.
    let feasibility: Double
''',
'''    /// The tolerances of the run, whole: what M1 gives the propagator in the reading
    /// `.row` (`Presolve.Options.boundTighteningTolerance`).
    let tolerances: Tolerances
    /// How M1 reads the tolerance (`Presolve.Options.boundTighteningTolerance`).
    let boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance
    /// `Tolerances.primalFeasibility` of the run.
    let feasibility: Double
'''),
('''        self.lp = lp
        feasibility = tolerances.primalFeasibility
''',
'''        self.lp = lp
        self.tolerances = tolerances
        boundTighteningTolerance = options.boundTighteningTolerance
        feasibility = tolerances.primalFeasibility
'''),
])

patch('Sources/ZTronLPBranchAndBound/BranchAndBound.swift', [
('''    public let presolveRules: Presolve.Options.Rules

    public init(''',
'''    public let presolveRules: Presolve.Options.Rules
    /// How the root presolve's rule M1 reads the tolerance
    /// (`Presolve.Options.boundTighteningTolerance`): `.column` by default, the reading of
    /// HiGHS; `.row` takes a bound only where no point the incumbent rule admits lies
    /// outside it. A switch for the measurement that decides between the two
    /// (specification §13.17 item 42).
    public let boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance

    public init('''),
('''        presolveRules: Presolve.Options.Rules = .all
    ) {
        self.engine = engine''',
'''        presolveRules: Presolve.Options.Rules = .all,
        boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance = .column
    ) {
        self.engine = engine'''),
('''        self.presolveRules = presolveRules
    }''',
'''        self.presolveRules = presolveRules
        self.boundTighteningTolerance = boundTighteningTolerance
    }'''),
('''        presolveRules: Presolve.Options.Rules = .all
    ) {
        self.init(''',
'''        presolveRules: Presolve.Options.Rules = .all,
        boundTighteningTolerance: Presolve.Options.BoundTighteningTolerance = .column
    ) {
        self.init('''),
('''            presolveRules: presolveRules)''',
'''            presolveRules: presolveRules, boundTighteningTolerance: boundTighteningTolerance)'''),
('''options: .init(rules: presolveRules))''',
'''options: .init(rules: presolveRules, boundTighteningTolerance: boundTighteningTolerance))'''),
])
print("interface applied to", root)
