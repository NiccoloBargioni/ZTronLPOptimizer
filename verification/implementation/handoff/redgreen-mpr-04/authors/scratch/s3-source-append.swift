
// MARK: - MPR-04.3: the basis

extension Presolve {
    /// An end of the kept column's box in the problem after a doubleton step.
    enum DoubletonEnd: Sendable, Equatable {
        case lower
        case upper
    }

    /// The end of its box after a doubleton step that the kept column x_k rests on, for the
    /// basis expansion; `nil` where it rests on none (basic, or free).
    ///
    /// - Where the two ends differ (`keptLowerAfter < keptUpperAfter` in the record), the
    ///   status names the end: `.atLower` the lower one, `.atUpper` the upper one. The
    ///   sign of the reduced cost is not asked: at a vertex it is rounding that could say
    ///   either.
    /// - Where they are one value (the fixed case), or the status is `.fixed`, no status
    ///   names the end. The reduced cost of x_k in the problem after the step does: the
    ///   lower end where it leans there, the upper end where it leans there
    ///   (`leansLower`, `leansUpper`: `doubletonLean`, which also says what "= 0" is).
    ///   Either end keeps the pair optimal for a reduced cost of 0 (`Y8_optimal_basis`
    ///   in `DoubletonDuals.lean` has the ties), and then, or without duals, an end that
    ///   is x_k's own bound is taken where there is one, the lower one first: the removed
    ///   column is then basic and no bound of it has to be named. The lower end where
    ///   both are the removed column's.
    ///
    /// The supplier of the end then decides which of the two columns is basic
    /// (`lowerFromRemoved`, `upperFromRemoved` in the record: one flag per end, and a tie
    /// of the suppliers recorded as x_k's own).
    static func doubletonEnd(
        status: BasisStatus, leansLower: Bool, leansUpper: Bool, record: DoubletonRecord
    ) -> DoubletonEnd? {
        let oneValue = record.keptLowerAfter == record.keptUpperAfter
        switch status {
        case .basic, .free: return nil
        case .atLower: if !oneValue { return .lower }
        case .atUpper: if !oneValue { return .upper }
        case .fixed: break
        }
        if leansLower { return .lower }
        if leansUpper { return .upper }
        if !record.lowerFromRemoved { return .lower }
        if !record.upperFromRemoved { return .upper }
        return .lower
    }
}
