P = "Sources/ZTronLPCore/Model/Presolve.swift"
D = "Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift"
T3 = "Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift"
EDITS = [
    ("append", D, "s1-source-append.swift"),
    # expandDual: the doc
    ("replace", P,
"""    /// Duals that are not finite stay visible on the row that has them: a NaN among the
    /// duals read for a forcing row makes that row's dual NaN""",
"""    /// A doubleton equation (v0.2 §7.8) gets the dual that makes the reduced cost of the
    /// column it removed 0, `y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j` with the cost and the
    /// entries its step recorded (the working ones when the rule fired): the reduced cost
    /// of the kept column is then its reduced cost in the reduced problem, and no other
    /// reduced cost moves (`Y1_identity`, `Y2_xj_basic` in `DoubletonDuals.lean`).
    /// That dual is on the equation from before the walk and is computed again whenever a
    /// dual it reads is written, because the steps undone in the walk read reduced costs
    /// from the costs and the columns of the problem as given
    /// (`PendingDoubletons` in `PresolveRules+Doubleton.swift`). In a dual ray the same
    /// without the cost. Mode `.reduceMILP` owes no duals (`hasDualPostsolve`); the
    /// function does there what it does anywhere.
    ///
    /// Duals that are not finite stay visible on the row that has them: a NaN among the
    /// duals read for a forcing row makes that row's dual NaN"""),
    ("replace", P,
"""    /// O(rows + steps), plus for each singleton-row step the stored entries of its column
    /// and for each forcing-row step those of the columns it fixed. One array of
    /// `original.m` duals; nothing else is allocated.
    public func expandDual(""",
"""    /// O(rows + steps), plus for each singleton-row step the stored entries of its column
    /// and for each forcing-row step those of the columns it fixed. One array of
    /// `original.m` duals; nothing else is allocated unless the presolve substituted a
    /// doubleton equation. Then: the recorded entries of the removed columns once, and
    /// for each dual written in the walk the doubleton steps that read it, each once per
    /// write (`PendingDoubletons.wrote(row:_:)`).
    public func expandDual("""),
    # expandDual: the start
    ("replace", P,
"""        if objective { writeFreeSingletonDuals(into: &full) }
        for step in steps.reversed() {
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .relaxedRowSide, .dominatedColumn:
                // No dual to restore""",
"""        if objective { writeFreeSingletonDuals(into: &full) }
        // Doubleton equations (MPR-04.1), before the walk and during it: the dual of every
        // equation the rule removed, by the first formula, kept right while its step waits.
        var doubletons = PendingDoubletons(steps: steps, objective: objective)
        doubletons.start(&full)
        for step in steps.reversed() {
            switch step {
            case .fixedColumn, .emptyColumn, .emptyRow, .relaxedRowSide, .dominatedColumn:
                // No dual to restore"""),
    ("replace", P,
"""            case .doubleton:
                // Doubleton equations (MPR-03.5): the removed equation keeps the 0 the
                // vector starts with, which is not its dual; the duals of this step are
                // MPR-04. The rule runs in mode `.reduceMILP` only, which owes no dual
                // postsolve (`hasDualPostsolve`).
                continue
""",
"""            case .doubleton:
                // Doubleton equations (MPR-04.1): the equation has the first formula's
                // dual already, under the duals as they are now (`PendingDoubletons`).
                // The removed column's reduced cost is 0 with it and the kept column's is
                // the reduced problem's (`Y2_xj_basic`). From here on it is a dual
                // like any other: the steps recorded before this one read it as it is.
                doubletons.leave()
"""),
    ("replace", P,
"""                    full[removed] = merged / ratio
                    full[kept] = 0
                } else {
                    full[removed] = 0
                }
            case .forcingRow(let row, let atUpper, let columns):
                // The dual of §7.2 P3, from the reduced costs""",
"""                    full[removed] = merged / ratio
                    full[kept] = 0
                } else {
                    full[removed] = 0
                }
                doubletons.wrote(row: removed, &full)
                doubletons.wrote(row: kept, &full)
            case .forcingRow(let row, let atUpper, let columns):
                // The dual of §7.2 P3, from the reduced costs"""),
    ("replace", P,
"""                    row: row, atUpper: atUpper, columns: columns, y: full, objective: objective
                ).dual
            case .singletonRow(""",
"""                    row: row, atUpper: atUpper, columns: columns, y: full, objective: objective
                ).dual
                doubletons.wrote(row: row, &full)
            case .singletonRow("""),
    ("replace", P,
"""                if claim.lower || claim.upper { full[row] = claim.reducedCost / coefficient }
            }
        }
        return full""",
"""                if claim.lower || claim.upper {
                    full[row] = claim.reducedCost / coefficient
                    doubletons.wrote(row: row, &full)
                }
            }
        }
        return full"""),
    # expandedBasis
    ("replace", P,
"""            writeFreeSingletonDuals(into: &full)
        }
        var status = [BasisStatus](repeating: .basic, count: n + m)""",
"""            writeFreeSingletonDuals(into: &full)
        }
        // Doubleton equations (MPR-04.1), as in `expandDual` and only with duals: the
        // first formula's dual of every equation the rule removed, kept right in the walk.
        var doubletons = PendingDoubletons(steps: y == nil ? [] : steps, objective: true)
        doubletons.start(&full)
        var status = [BasisStatus](repeating: .basic, count: n + m)"""),
    ("replace", P,
"""                {
                    full[removed] = merged / ratio
                    full[kept] = 0
                }
                // The end of the merged row that its logical is nonbasic at.""",
"""                {
                    full[removed] = merged / ratio
                    full[kept] = 0
                    doubletons.wrote(row: removed, &full)
                    doubletons.wrote(row: kept, &full)
                }
                // The end of the merged row that its logical is nonbasic at."""),
    ("replace", P,
"""                    full[row] = dual
                    // The exchange.""",
"""                    full[row] = dual
                    doubletons.wrote(row: row, &full)
                    // The exchange."""),
    ("replace", P,
"""                    if claimsLower || claimsUpper { full[row] = reducedCost / coefficient }
""",
"""                    if claimsLower || claimsUpper {
                        full[row] = reducedCost / coefficient
                        doubletons.wrote(row: row, &full)
                    }
"""),
    ("replace", P,
"""                // Doubleton equations (MPR-03.5), until MPR-04 says which of the two
                // columns is basic: the removed column basic and the logical of its
                // equation `.fixed`, which keeps the count (one row more, one basic
                // column more). A start for an engine, not an optimal basis; mode
                // `.reduceMILP` owes none (`hasDualPostsolve`).
                status[removed] = .basic""",
"""                // Doubleton equations (MPR-03.5), until MPR-04.3 says which of the two
                // columns is basic: the removed column basic and the logical of its
                // equation `.fixed`, which keeps the count (one row more, one basic
                // column more). A start for an engine, not an optimal basis. The dual of
                // the equation is the first formula's (MPR-04.1), as in `expandDual`.
                doubletons.leave()
                status[removed] = .basic"""),
    # MPR-03's pin of the placeholder
    ("replace", T3,
"""        #expect(duals.count == 3 && duals.first == 0, "\\(duals)")""",
"""        // MPR-04.1: the removed equation has its dual since then, and no longer the 0 that
        // was pinned here (`duals.first == 0`); the tests of the value are in
        // `PresolveTests+Doubleton.swift`. The shape stays pinned.
        #expect(duals.count == 3, "\\(duals)")"""),
]
