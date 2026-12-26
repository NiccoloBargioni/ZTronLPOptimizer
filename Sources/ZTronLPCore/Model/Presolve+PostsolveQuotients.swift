// What the postsolve divided by an entry of the matrix, for the measure of a postsolved answer
// (specification v0.2 §13.1, defense D1; repair of the group's step reviews, step 2, findings 1
// and 2). A small entry turns an error the reduced answer has within its tolerances, or its
// rounding, into a large one on the problem as given, where the tolerances know nothing of the
// division: a healthy answer was called wrong and solved again. The mathematics is in
// `verification/lean/PostsolveQuotients.lean`. The measure takes back one thing more, which no
// postsolve made: the dual that rounding leaves on a basic row (`MeasuredAnswer.takeBack`, 3).

/// The numbers of a postsolved answer that are quotients by an entry of the matrix.
package struct PostsolveQuotients: Sendable, Equatable {
    /// The column `column` got its value from row `row`, what the row's other terms leave over
    /// `coefficient`, its entry there.
    package struct Value: Sendable, Equatable {
        package var column: Int
        package var row: Int
        package var coefficient: Double
    }

    /// Row `row` got its dual from column `column`: the reduced cost the column had without the
    /// row, over `coefficient`, the column's entry there.
    package struct Dual: Sendable, Equatable {
        package var row: Int
        package var column: Int
        package var coefficient: Double
    }

    package var values: [Value]
    package var duals: [Dual]

    /// Without arguments: those of an answer that came through no postsolve, none.
    package init(values: [Value] = [], duals: [Dual] = []) {
        self.values = values
        self.duals = duals
    }
}

extension Presolve {
    /// The quotients of this presolve's postsolve, in the original's indices: the value of a
    /// slack column (rule P5, `slackValue`) and of the two columns such a slack was merged from
    /// (rule P8), and the dual of a singleton row (`singletonClaim`). The other quotients are
    /// not listed: a column that rule P6 or a doubleton equation defines, a duplicate row's
    /// dual (rule P7). A row that a doubleton equation rewrote before the slack left it is
    /// named as it was given.
    ///
    /// O(steps).
    package var postsolveQuotients: PostsolveQuotients {
        var found = PostsolveQuotients()
        // The place in `found.values` of a column that comes back as a quotient. Last step
        // first, as the postsolve runs: a merged slack has its value before it is split.
        var place: [Int: Int] = [:]
        for step in steps.reversed() {
            switch step {
            case .slackColumn(let column, let row, let coefficient, _, _, _, _):
                place[column] = found.values.count
                found.values.append(.init(column: column, row: row, coefficient: coefficient))
            case .mergedColumn(let kept, let removed, let ratio, _, _, _, _):
                guard let source = place[kept].map({ found.values[$0] }) else { continue }
                place[removed] = found.values.count
                found.values.append(.init(column: removed, row: source.row, coefficient: source.coefficient * ratio))
            case .singletonRow(let row, let column, let coefficient, _, _):
                found.duals.append(.init(row: row, column: column, coefficient: coefficient))
            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .relaxedRowSide, .forcingRow, .dominatedColumn,
                .freeColumnSingleton, .duplicateRow, .doubleton:
                continue
            }
        }
        return found
    }
}

extension PostsolveQuotients {
    /// These quotients for a problem made of the columns `columns` and the rows `rows` of this
    /// one, in that order; a quotient whose column or row is not among them is left out.
    func restricted(toColumns columns: [Int32], rows: [Int32]) -> PostsolveQuotients {
        var newColumn: [Int: Int] = [:]
        var newRow: [Int: Int] = [:]
        for (position, column) in columns.enumerated() { newColumn[Int(column)] = position }
        for (position, row) in rows.enumerated() { newRow[Int(row)] = position }
        var result = PostsolveQuotients()
        for value in values {
            guard let column = newColumn[value.column], let row = newRow[value.row] else { continue }
            result.values.append(.init(column: column, row: row, coefficient: value.coefficient))
        }
        for dual in duals {
            guard let column = newColumn[dual.column], let row = newRow[dual.row] else { continue }
            result.duals.append(.init(row: row, column: column, coefficient: dual.coefficient))
        }
        return result
    }
}

extension MeasuredAnswer {
    /// Takes back what a division by an entry of the matrix made of an error that the reduced
    /// answer has within its tolerances or its rounding (1 and 2), and the dual that the solve
    /// for the multipliers leaves on a basic row (3). No test of the measure is dropped: a value
    /// is asked for its bound with that rounding added, a dual on the columns of its row.
    ///
    /// 1. **Values.** A column that rests on its bound comes back from `(b − r)/a` with the
    ///    rounding of its row over `|a|`. With u = 2⁻⁵³, n the entries of the row and T the sum
    ///    of its terms' magnitudes it is off by at most `(n + 4)·u·T/|a|`: the row's sum by
    ///    `γ_(n−1)·T` (Higham, Accuracy and Stability of Numerical Algorithms, §3.1), four
    ///    more roundings (the widened bound's product and difference, the difference and the
    ///    quotient here), and the reduced answer's miss of the widened row, for which u·T is
    ///    taken (`slack_off_by_the_rounding`). That is added to what "at its bound" allows
    ///    the column, and times its entry to what it allows each row the column is in, where
    ///    the row can be the bound (`another_row_moves`). The miss of the reduced answer is
    ///    an engine's and measured, not proved: the largest distance seen was 2.8·u·T/|a|.
    /// 2. **Duals.** The dual of a singleton row is `δ/a`, with δ the reduced cost its column
    ///    had. Where |δ| is within the column's own dual allowance it says nothing, and the
    ///    row can be loose. It is asked on the column: the row's dual is set to 0 and every
    ///    column of the row gets its part back (`dual_taken_off_its_row`,
    ///    `the_claim_goes_back`, `a_slack_of_the_row_goes_back`), only where the row or one of
    ///    its columns violates, and only where that makes the worst of them smaller. A dual
    ///    from a reduced cost beyond the allowance stays where it is, and so does one that
    ///    leaves its column a larger reduced cost than the column has without it: such a dual
    ///    has the wrong sign (`a_claim_takes_the_cost_off_its_column`).
    /// 3. **Basic rows.** The multipliers of a basis are 0 on a basic row
    ///    (`a_basic_row_has_no_dual` in `verification/lean/RoundedRowDuals.lean`). What stands
    ///    there is the rounding of the solve they come from, and its size is that of the
    ///    largest multipliers and not of the row: 3.7e-6, 37 times what a row's dual is
    ///    allowed, beside multipliers of 5e11, in an answer right to 3e-9 of the optimum. Or
    ///    it is a reduced cost within its allowance over the small ratio of two duplicate rows,
    ///    on the one that rule P7 removed. What it is worth shows on the columns of the row.
    ///    Where each has its part within its own dual allowance, the row's dual is set to 0 and
    ///    the parts go to the columns, as in 2: the same point is measured with multipliers that
    ///    are 0 there, and it holds with them or it does not (`duals_taken_off_their_rows`,
    ///    `what_is_left_on_a_column`). A dual that is worth more to one of its columns stays
    ///    (`not_every_dual_can_be_taken_off`), and so does one on a row that is not basic: such
    ///    a row is said to rest on its bound.
    mutating func takeBack(_ quotients: PostsolveQuotients) {
        let byRow = lp.aT
        if !quotients.values.isEmpty {
            columnRoom = [Double](repeating: 0, count: lp.n)
            rowRoom = [Double](repeating: 0, count: lp.m)
        }
        for value in quotients.values {
            let entries = byRow.colStart[value.row + 1] - byRow.colStart[value.row]
            let roundings = Double(entries) + CoreConstants.quotientRoundings
            let room = roundings * (Double.ulpOfOne / 2) * rowTerms[value.row] / Swift.abs(value.coefficient)
            guard room.isFinite else { continue }
            columnRoom[value.column] = room
            for p in lp.a.colStart[value.column]..<lp.a.colStart[value.column + 1] {
                rowRoom[Int(lp.a.rowIndex[p])] += Swift.abs(lp.a.values[p]) * room
            }
        }
        for dual in quotients.duals where y[dual.row] != 0 {
            let taken = dual.coefficient * y[dual.row]
            let left = d[dual.column]
            guard Swift.abs(taken) <= tolerances.dualFeasibility * Swift.max(1, columnTerms[dual.column]),
                Swift.abs(left) <= Swift.abs(left + taken)
            else { continue }
            takeDual(offRow: dual.row)
        }
        for i in 0..<lp.m where status[lp.n + i] == .basic && violation(ofRow: i).complementarity > 0 {
            let dual = Swift.abs(y[i])
            let isNothingToItsColumns = (byRow.colStart[i]..<byRow.colStart[i + 1]).allSatisfy {
                Swift.abs(byRow.values[$0]) * dual
                    <= tolerances.dualFeasibility * Swift.max(1, columnTerms[Int(byRow.rowIndex[$0])])
            }
            if isNothingToItsColumns { takeDual(offRow: i, recounting: false) }
        }
    }

    /// Sets the dual of row `i` to 0 and gives every column of the row its part of the reduced
    /// cost back, where the worst violation of a reduced cost in the row and its columns gets
    /// smaller by it; else changes nothing. O(entries of the row and of its columns); without
    /// `recounting`, for a dual whose parts are within the allowances, the sums the allowances
    /// are read from stay as they are, and it is O(entries of the row).
    private mutating func takeDual(offRow i: Int, recounting: Bool = true) {
        let entries = lp.aT.colStart[i]..<lp.aT.colStart[i + 1]
        func worst() -> Double {
            let ofRow = violation(ofRow: i)
            var worst = Swift.max(ofRow.dual, ofRow.complementarity)
            for p in entries {
                let ofColumn = violation(ofColumn: Int(lp.aT.rowIndex[p]))
                worst = Swift.max(worst, ofColumn.dual, ofColumn.complementarity)
            }
            return worst
        }
        let before = worst()
        guard before > 0 else { return }
        let dual = y[i]
        let ofTheRow = d[lp.n + i]
        let reducedCosts = entries.map { d[Int(lp.aT.rowIndex[$0])] }
        func recount() {
            guard recounting else { return }
            for p in entries { columnTerms[Int(lp.aT.rowIndex[p])] = terms(ofColumn: Int(lp.aT.rowIndex[p])) }
        }
        y[i] = 0
        d[lp.n + i] -= dual
        for p in entries { d[Int(lp.aT.rowIndex[p])] += lp.aT.values[p] * dual }
        recount()
        guard worst() >= before else { return }
        y[i] = dual
        d[lp.n + i] = ofTheRow
        for (p, reducedCost) in zip(entries, reducedCosts) { d[Int(lp.aT.rowIndex[p])] = reducedCost }
        recount()
    }
}
