P = 'Sources/ZTronLPCore/Model/Presolve.swift'
D = 'Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift'
EDITS = [
(P,
'''        /// what the rule does with a near multiple. The choice is open (§13.17 item 35) and
        /// is kept as this switch, to be decided by measurement.
''',
'''        /// what the rule does with a near multiple. The choice was left open as this switch
        /// (§13.17 item 35), to be decided by measurement. Since 2026-12-25 the default is
        /// `.left` (§13.17 item 106): the two high findings of the closing review of group
        /// PRE-15 are in what `.acceptedInsideRange` does with a near multiple, and each case
        /// below says what was measured of it. The real models of the sweep have not been
        /// asked yet.
'''),
(P,
'''            /// The default, as built. A rounded multiple is taken whatever the bounds; a
            /// near multiple only where the range `w` of the column that is fixed is finite
            /// and every row has `|r_i|·w` (over `|λ|` when the fixed column is the kept
            /// one) within its removal tolerance. What it leaves: each pair is judged on
            /// its own, so several near multiples fixed into one column can move a row
            /// past its tolerance together, and the reduced cost of a column fixed this
            /// way is off by the duals times the residuals, which nothing bounds
            /// (`ReviewPRE15GroupFindingTests`).
            case acceptedInsideRange
            /// Only a rounded multiple is taken; a near multiple is left to the engine,
            /// both columns staying. What it costs: the reductions `.acceptedInsideRange`
            /// makes through the range test are not made (none on the planted instances).
            case left
''',
'''            /// The rule as built, and the default until 2026-12-25. A rounded multiple is
            /// taken whatever the bounds; a near multiple only where the range `w` of the
            /// column that is fixed is finite and every row has `|r_i|·w` (over `|λ|` when
            /// the fixed column is the kept one) within its removal tolerance. What it
            /// costs: each pair is judged on its own, so several near multiples fixed into
            /// one column can move a row past its tolerance together, and the reduced cost
            /// of a column fixed or merged this way is off by the duals times the
            /// residuals, which nothing bounds (`ReviewPRE15GroupFindingTests`,
            /// `RepairPRE15FindingTests`). Measured (§13.17 item 106): on 400 seeded
            /// problems with 2 to 12 near multiples of one column the dual simplex behind
            /// this reading calls 143 answers optimal that miss a row by more than 1e-7 or
            /// carry a reduced cost beyond 1e-7 on a bound that its column is not on (15
            /// with the near multiples left, as without presolve), and on the review's
            /// problem of three near multiples the presolve answers infeasible where there
            /// is a point.
            case acceptedInsideRange
            /// The default since 2026-12-25 (§13.17 item 106). Only a rounded multiple is
            /// taken; a near multiple is left to the engine, both columns staying, and of
            /// the costs only a rounded product. What it costs, measured (item 106): the
            /// reductions that `.acceptedInsideRange` makes through the range test and
            /// through the dual feasibility tolerance are not made. On 1,000 planted
            /// problems whose copies of columns are moved by up to 4.5e-11 on two seeds of
            /// three the rule fires 2,842 times where that reading fires 6,470; on 1,995
            /// wide planted problems, whose copies are exact, 8,036 times against 8,258
            /// (41,436 columns leave against 41,671: among the 219 merges that are not made,
            /// 62 are of columns that are multiples as written with costs that are a
            /// rounded product as written, and no longer one after an earlier step of the
            /// run rounded them). No planted optimum is lost on either family. On the 400
            /// seeded problems above the engine gets the nearly parallel columns: the dual
            /// simplex ends 75 of them in a numerical failure, as without presolve, where
            /// it ends 53 behind `.acceptedInsideRange`.
            case left
'''),
(P,
'''        /// detection's tolerance; `.acceptedInsideRange` by default. Read by rule P8 only.
''',
'''        /// detection's tolerance; `.left` by default (`.acceptedInsideRange` until
        /// 2026-12-25, §13.17 item 106). Read by rule P8 only.
'''),
(P,
'''            nearDuplicateColumns: NearDuplicateColumns = .acceptedInsideRange,
''',
'''            nearDuplicateColumns: NearDuplicateColumns = .left,
'''),
(D,
'''// `act_moveJ_lower`, `act_moveJ_upper`; `near_v` for the pair above with a range of 100).
// All of it over the rationals: nothing here is proved of the doubles.
''',
'''// `act_moveJ_lower`, `act_moveJ_upper`; `near_v` for the pair above with a range of 100).
// All of it over the rationals: nothing here is proved of the doubles.
//
// Which of the two a run makes is `Presolve.Options.nearDuplicateColumns`. Since 2026-12-25
// (specification §13.17 item 106) the default is `.left`: a rounded multiple is fixed or
// merged, and a near multiple is left to the engine. The range test judges each pair on its
// own (several near multiples fixed into one column move a row past its tolerance together)
// and bounds no dual (a column fixed or merged through it comes back with a reduced cost of
// the wrong sign): the two high findings of the closing review of the group. It is what
// `.acceptedInsideRange` still makes.
'''),
(D,
'''    ///    test under `Presolve.Options.nearDuplicateColumns == .acceptedInsideRange`, the
    ///    default. Under `.accepted` the test is not made at all and every pair that
    ///    passed 1 to 3 is fixed (the row as first written; no residual is computed, so a
    ///    pair this test cannot judge is fixed as well); under `.left` a rounded multiple
    ///    is fixed and any other pair is left alone, whatever its range.
''',
'''    ///    test under `Presolve.Options.nearDuplicateColumns == .acceptedInsideRange`, the
    ///    default until 2026-12-25 (specification §13.17 item 106). Under `.accepted` the
    ///    test is not made at all and every pair that passed 1 to 3 is fixed (the row as
    ///    first written; no residual is computed, so a pair this test cannot judge is fixed
    ///    as well); under `.left`, the default, a rounded multiple is fixed and any other
    ///    pair is left alone, whatever its range.
'''),
(D,
'''    /// - `.acceptedInsideRange` (the default): a rounded multiple
    ///   (`dominationResiduals(kept:removed:ratio:)` says `rounded`; an exact one is
    ///   that), whatever the bounds; or a near multiple where both working bounds of x_k
    ///   are finite and every row with a residual has
    ///   `|r_i|·max(|xl_k|, |xu_k|) ≤ removalTolerance(row: i)`.
    /// - `.left`: a rounded multiple only.
''',
'''    /// - `.acceptedInsideRange`: a rounded multiple
    ///   (`dominationResiduals(kept:removed:ratio:)` says `rounded`; an exact one is
    ///   that), whatever the bounds; or a near multiple where both working bounds of x_k
    ///   are finite and every row with a residual has
    ///   `|r_i|·max(|xl_k|, |xu_k|) ≤ removalTolerance(row: i)`.
    /// - `.left` (the default): a rounded multiple only.
'''),
(D,
'''    /// - `.acceptedInsideRange` (the default): a rounded product,
    ///   `δ ≤ duplicateResidualUnits·2⁻⁵³·max(|c_k|, |p|)` (one rounding of the product
    ///   leaves at most one unit; the constant is the columns' own), or
    ///   `δ ≤ dualFeasibility·min(1, |λ|)`: the reduced cost of either column is then off
    ///   by no more than the tolerance its sign is judged with (that of x_j by δ/|λ|).
    /// - `.left`: a rounded product only.
''',
'''    /// - `.acceptedInsideRange`: a rounded product,
    ///   `δ ≤ duplicateResidualUnits·2⁻⁵³·max(|c_k|, |p|)` (one rounding of the product
    ///   leaves at most one unit; the constant is the columns' own), or
    ///   `δ ≤ dualFeasibility·min(1, |λ|)`: the reduced cost of either column is then off
    ///   by no more than the tolerance its sign is judged with (that of x_j by δ/|λ|).
    /// - `.left` (the default): a rounded product only. The working costs are read, so a
    ///   pair whose costs were a rounded product as written is left where an earlier step
    ///   of the run has rounded one of them (62 merges of the 1,995 wide planted problems:
    ///   specification §13.17 item 106).
'''),
]
