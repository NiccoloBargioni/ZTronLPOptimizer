P = "Sources/ZTronLPCore/Model/Presolve.swift"
D = "Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift"
EDITS = [
    ("append", D, "s2-source-append.swift"),
    ("replace", P,
"""    /// A doubleton equation (v0.2 §7.8) gets the dual that makes the reduced cost of the
    /// column it removed 0, `y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j` with the cost and the
    /// entries its step recorded (the working ones when the rule fired): the reduced cost
    /// of the kept column is then its reduced cost in the reduced problem, and no other
    /// reduced cost moves (`Y1_identity`, `Y2_xj_basic` in `DoubletonDuals.lean`).
""",
"""    /// A doubleton equation (v0.2 §7.8) gets the dual that makes the reduced cost of the
    /// column it removed 0, `y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j` with the cost and the
    /// entries its step recorded (the working ones when the rule fired): the reduced cost
    /// of the kept column is then its reduced cost in the reduced problem, and no other
    /// reduced cost moves (`Y1_identity`, `Y2_xj_basic` in `DoubletonDuals.lean`).
    /// Where that reduced cost leans on an end of the kept column's box that a bound of
    /// the removed column gave it (the lower end for a positive one, the upper end for a
    /// negative one), the equation gets `y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k` instead:
    /// the kept column then has the reduced cost 0 and the removed one `−d'_k / q`, of the
    /// sign of its bound that supplied the end (`Y3_transferred`, `Y3_four_cases`;
    /// `doubletonLean(kept:y:objective:)` and
    /// `doubletonDualGoesToRemoved(leansLower:leansUpper:record:)` have the rule, and what
    /// "= 0" is). This function has no statuses: it reads the end off the sign.
"""),
    ("replace", P,
"""            case .doubleton:
                // Doubleton equations (MPR-04.1): the equation has the first formula's
                // dual already, under the duals as they are now (`PendingDoubletons`).
                // The removed column's reduced cost is 0 with it and the kept column's is
                // the reduced problem's (`Y2_xj_basic`). From here on it is a dual
                // like any other: the steps recorded before this one read it as it is.
                doubletons.leave()
""",
"""            case .doubleton(let row, _, let kept, let record):
                // Doubleton equations (MPR-04.1): the equation has the first formula's
                // dual already, under the duals as they are now (`PendingDoubletons`).
                // The removed column's reduced cost is 0 with it and the kept column's is
                // the reduced problem's (`Y2_xj_basic`). From here on it is a dual
                // like any other: the steps recorded before this one read it as it is.
                doubletons.leave()
                // MPR-04.2: where that reduced cost leans on an end the removed column
                // supplied, the second formula, written as the step from the first.
                let lean = doubletonLean(kept: kept, y: full, objective: objective)
                if Self.doubletonDualGoesToRemoved(leansLower: lean.lower, leansUpper: lean.upper, record: record) {
                    full[row] += lean.reducedCost / record.keptCoefficient
                    doubletons.wrote(row: row, &full)
                }
"""),
    ("replace", P,
"""            case .doubleton(let row, let removed, _, _):
                // Doubleton equations (MPR-03.5), until MPR-04.3 says which of the two
                // columns is basic: the removed column basic and the logical of its
                // equation `.fixed`, which keeps the count (one row more, one basic
                // column more). A start for an engine, not an optimal basis. The dual of
                // the equation is the first formula's (MPR-04.1), as in `expandDual`.
                doubletons.leave()
                status[removed] = .basic""",
"""            case .doubleton(let row, let removed, let kept, let record):
                // Doubleton equations (MPR-03.5), until MPR-04.3 says which of the two
                // columns is basic: the removed column basic and the logical of its
                // equation `.fixed`, which keeps the count (one row more, one basic
                // column more). A start for an engine, not an optimal basis. The dual of
                // the equation is `expandDual`'s, by the same two functions on the same
                // number (MPR-04.1 and MPR-04.2).
                doubletons.leave()
                if y != nil {
                    let lean = doubletonLean(kept: kept, y: full)
                    if Self.doubletonDualGoesToRemoved(leansLower: lean.lower, leansUpper: lean.upper, record: record) {
                        full[row] += lean.reducedCost / record.keptCoefficient
                        doubletons.wrote(row: row, &full)
                    }
                }
                status[removed] = .basic"""),
]
