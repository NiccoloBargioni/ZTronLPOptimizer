// The fault hook of the certified postsolve (specification v0.2 §13.1, defense D1, step
// DEF-01.5): a wrong postsolve on demand, so that the measure and the repair of steps
// DEF-01.3 and DEF-01.4, and the replay of step DEF-01.8, can be seen at work. Off unless a
// test sets `Presolve.Options.postsolveFault`.

extension Presolve.Options {
    /// A fault for the postsolve to commit.
    package enum PostsolveFault: Sendable, Equatable {
        /// The dual that step `step` (its index among the recorded steps) restores is
        /// negated when `Presolve.expandDual` undoes the step, for a dual point and not
        /// for a ray. The steps undone after it read the negated dual; the basis
        /// expansion, which walks the steps by itself, is not touched. A step that
        /// restores no dual, or the dual 0, is left as it is.
        case flipDual(step: Int)
    }
}

extension Presolve {
    /// The row whose dual the postsolve of `step` restores, `nil` for a step that restores
    /// none: the row a singleton row, a forcing row, a redundant row, a free column
    /// singleton or a doubleton equation removed, and the removed row of a duplicate pair.
    static func restoredDualRow(of step: Step) -> Int? {
        switch step {
        case .singletonRow(let row, _, _, _, _), .forcingRow(let row, _, _), .redundantRow(let row):
            return row
        case .freeColumnSingleton(_, let row, _, _, _):
            return row
        case .doubleton(let row, _, _, _):
            return row
        case .duplicateRow(_, let removed, _, _, _):
            return removed
        case .fixedColumn, .emptyColumn, .emptyRow, .relaxedRowSide, .dominatedColumn, .mergedColumn, .slackColumn:
            return nil
        }
    }
}
