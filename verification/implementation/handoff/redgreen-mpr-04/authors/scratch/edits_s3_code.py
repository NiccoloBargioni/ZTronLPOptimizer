P = "Sources/ZTronLPCore/Model/Presolve.swift"
D = "Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift"
T3 = "Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift"
EDITS = [
    ("append", D, "s3-source-append.swift"),
    ("replace", D,
"""        let written = Presolve.DoubletonRecord(
            removedCoefficient: doubleton.removedCoefficient, keptCoefficient: doubleton.keptCoefficient,
            rhs: doubleton.rhs, constant: p, ratio: q, integral: doubleton.integral, cost: cost,
            column: rows.map { Presolve.DoubletonEntry(row: $0.row, coefficient: $0.removedEntry) },
            removedLower: xl[j], removedUpper: xu[j], keptLower: 0, keptUpper: 0, keptLowerAfter: 0,
            keptUpperAfter: 0, lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
""",
"""        let keptLower = xl[k]
        let keptUpper = xu[k]
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
        // The record, made once the bounds of x_k have moved: it holds the box of x_k on
        // both sides of the step (MPR-04.3).
        let written = Presolve.DoubletonRecord(
            removedCoefficient: doubleton.removedCoefficient, keptCoefficient: doubleton.keptCoefficient,
            rhs: doubleton.rhs, constant: p, ratio: q, integral: doubleton.integral, cost: cost,
            column: rows.map { Presolve.DoubletonEntry(row: $0.row, coefficient: $0.removedEntry) },
            removedLower: xl[j], removedUpper: xu[j], keptLower: keptLower, keptUpper: keptUpper,
            keptLowerAfter: xl[k], keptUpperAfter: xu[k], lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
"""),
    ("replace", P,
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
                status[removed] = .basic
                status[n + row] = .fixed
""",
"""            case .doubleton(let row, let removed, let kept, let record):
                // Doubleton equations (MPR-04.3; the doc comment of `expandBasis(_:)` has
                // the cases). The dual of the equation first, as `expandDual` writes it:
                // the same two functions on the same number (MPR-04.1 and MPR-04.2).
                doubletons.leave()
                var leansLower = false
                var leansUpper = false
                if y != nil {
                    let lean = doubletonLean(kept: kept, y: full)
                    leansLower = lean.lower
                    leansUpper = lean.upper
                    if Self.doubletonDualGoesToRemoved(leansLower: leansLower, leansUpper: leansUpper, record: record) {
                        full[row] += lean.reducedCost / record.keptCoefficient
                        doubletons.wrote(row: row, &full)
                    }
                }
                // The end x_k rests on, and who supplied it. `status[kept]` is the status
                // in the problem after the step: the reduced one, or what the steps
                // recorded later and undone before made of it.
                let end = Self.doubletonEnd(
                    status: status[kept], leansLower: leansLower, leansUpper: leansUpper, record: record)
                var transferred = false
                if let end { transferred = end == .lower ? record.lowerFromRemoved : record.upperFromRemoved }
                if let end, transferred {
                    // A bound of x_j made the end: x_k is basic and x_j nonbasic on that
                    // bound, its upper one for the lower end where q > 0 and for the upper
                    // end where q < 0 (`doubletonBounds`), `.fixed` where its two bounds
                    // are equal.
                    let atUpper = (end == .lower) == (record.ratio > 0)
                    status[kept] = .basic
                    if record.removedLower == record.removedUpper {
                        status[removed] = .fixed
                    } else {
                        status[removed] = atUpper ? .atUpper : .atLower
                    }
                } else {
                    // x_k basic, free, or on a bound of its own: x_j is basic. On a bound,
                    // x_k gets the status of that bound among its bounds before the step
                    // (`.fixed` only where those are equal), not the one it came with: a
                    // `.fixed` of the reduced basis names a box that is gone.
                    status[removed] = .basic
                    if let end {
                        if record.keptLower == record.keptUpper {
                            status[kept] = .fixed
                        } else {
                            status[kept] = end == .lower ? .atLower : .atUpper
                        }
                    }
                }
                // One basic column more for the row that comes back, and its logical
                // nonbasic: the equation is one in the problem as given too.
                status[n + row] = .fixed
"""),
    ("replace", P,
"""    /// reduced costs have the signs the composing bounds ask for.
    public func expandBasis(_ basis: Basis) -> Basis {""",
"""    /// reduced costs have the signs the composing bounds ask for.
    ///
    /// A doubleton equation (v0.2 §7.8) comes back with its logical nonbasic, `.fixed`,
    /// and one of its two columns basic for it. Which, by the end of its box after the
    /// step that the kept column x_k rests on (`doubletonEnd`):
    ///
    /// - x_k basic or free in the basis so far: the removed column x_j is basic and x_k
    ///   keeps its status;
    /// - x_k on an end that is a bound of its own: x_j is basic and x_k nonbasic on that
    ///   bound, `.atLower` or `.atUpper` by its bounds before the step (`.fixed` only
    ///   where those are equal), not the status it came with;
    /// - x_k on an end that a bound of x_j gave it: x_k is basic and x_j nonbasic on that
    ///   bound (for q > 0 its upper bound gives the lower end, for q < 0 its lower one).
    ///
    /// Where the two ends differ the status of x_k names the end. Where they are one value
    /// (the fixed case) it does not, and this form has no reduced cost to ask: it takes an
    /// end that is x_k's own where there is one (x_j basic), the lower end otherwise. So
    /// the result has `original.m` basic columns and is a basis whenever the reduced one
    /// is (`Y6_count`, `Y6_nonsingular` in `DoubletonDuals.lean`: neither entry of the
    /// equation is 0), with every nonbasic column of the pair on the value `expandPrimal`
    /// gives it. Outside the fixed case it is the basis `expandBasis(_:duals:)` returns
    /// (`Y7_duals_only_matter_when_fixed`). In the fixed case it is a basis of the point
    /// that need not be optimal where the reduced one is (`Y7_fixed_case_undecided`): no
    /// start without iterations is promised there. (Row MPR-04.3 had "without duals: x_j
    /// basic" in every case; that names a basic solution outside the bounds of x_j where
    /// x_k is on a transferred end: `Y7_always_xj_basic_refuted`.)
    ///
    /// A row without bounds that holds x_j and whose logical is nonbasic, `.free`, in the
    /// reduced basis keeps that status, and it is then not the status of the point: the
    /// row's activity in the problem as given is `a_rj·p` more than in the reduced problem
    /// (`Y5_free_row_refuted`); its dual 0 stays right. Rule P2 removes such rows before
    /// an engine sees them; under rules without `.redundantRows` the status is a hint.
    ///
    /// `reduceBasis` drops the two statuses and changes no other: where x_k came back
    /// basic for a transferred end, the basis it returns has one basic column too many,
    /// as a hint may.
    public func expandBasis(_ basis: Basis) -> Basis {"""),
    ("replace", P,
"""    /// The basis therefore agrees with `expandDual(y)`, and has `original.m` basic columns.
    /// Duals of the wrong length are ignored (the result is that of `expandBasis(_:)`).
""",
"""    /// A doubleton equation (v0.2 §7.8) gets its dual as in `expandDual`, by the same two
    /// functions on the same number, and the statuses `expandBasis(_:)` describes. In the
    /// fixed case (the box of the kept column after the step is one value, or its status
    /// is `.fixed`) the end is the one its reduced cost leans on, the lower end for a
    /// positive one and the upper end for a negative one, above the rounding of its own
    /// sum (`doubletonLean`); for a reduced cost of 0 an end that is the kept column's
    /// own. With an optimal basis and optimal duals of the reduced problem the expanded
    /// basis is optimal, ties included (`Y8_optimal_basis` in `DoubletonDuals.lean`, in
    /// exact arithmetic). In doubles the status and the sign can disagree by what the
    /// reduced pair is off: a kept column on a transferred end whose reduced cost has the
    /// other sign by δ comes back basic with that δ, or leaves the removed column with
    /// `δ / |q|` of the wrong sign where the other end is transferred too.
    ///
    /// The basis therefore agrees with `expandDual(y)`, and has `original.m` basic columns.
    /// Duals of the wrong length are ignored (the result is that of `expandBasis(_:)`).
"""),
    ("replace", T3,
"""    /// The duals and the basis of this step are MPR-04's. Until then the functions keep the
    /// model's shape and do not stop on the step: m duals, the removed equation's the 0 the
    /// vector starts with; n + m statuses with m of them basic, the removed column basic and
    /// the logical of its equation `.fixed`; a result of mode `.reduceMILP` owes neither
    /// (`hasDualPostsolve`).
""",
"""    /// The duals and the basis of this step are MPR-04's (built since: rows MPR-04.1 to
    /// MPR-04.3, tested in `PresolveTests+Doubleton.swift`). What stays pinned here is that
    /// the functions keep the model's shape and do not stop on the step in mode
    /// `.reduceMILP`: m duals; n + m statuses with m of them basic and the logical of the
    /// removed equation `.fixed`; a result of that mode owes neither (`hasDualPostsolve`).
"""),
    ("replace", T3,
"""        #expect(basis.status.first == .basic && basis.status.count == 6 && basis.status[3] == .fixed, "\\(basis.status)")""",
"""        // MPR-04.3: which of the two columns is basic is decided since then. The all-logical
        // basis has x1 on its lower end 1, which the upper bound of x0 made: x1 comes back
        // basic and x0 on its upper bound (the placeholder pinned here had x0 basic).
        #expect(
            basis.status.count == 6 && basis.status[0] == .atUpper && basis.status[1] == .basic
                && basis.status[3] == .fixed,
            "\\(basis.status)")"""),
]
