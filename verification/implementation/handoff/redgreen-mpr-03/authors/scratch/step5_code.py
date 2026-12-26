# MPR-03.5, the code: applied on top of step5_stub.py.
import runpy, pathlib
HERE = pathlib.Path(__file__).parent
_stub = runpy.run_path(str(HERE / 'step5_stub.py'))
STUB = _stub['STUB']
OUTCOME = _stub['OUTCOME']

D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'
W = 'Sources/ZTronLPCore/Model/PresolveWorkspace.swift'

OUTCOME_OLD = '''
// MARK: - MPR-03.5: the substitution

extension PresolveWorkspace {
'''

OUTCOME_NEW = '''
// MARK: - MPR-03.5: the substitution

//
// With `x_j = p − q·x_k` the column x_j and its equation leave the problem
// (`D5_reduced_feasible_of_feasible`, `D5_expanded_feasible_of_reduced`,
// `D5_optimal_of_reduced_optimal`: the two problems have the same points, values,
// infeasibility and optimum, for any number of other rows and columns):
//
// - another row r of x_j, `… + a_rj·x_j + a_rk·x_k + …`, becomes
//   `… + (a_rk − a_rj·q)·x_k + …` with both bounds less `a_rj·p` (`D2_other_row`,
//   `D2_bounds_shift`). The coefficient is written through the overlay
//   (`setEntry(row:column:to:)`): an entry x_k has in r changes, one it has not is fill
//   (`D2_fill`), and one that cancels is dropped (`D2_cancellation`); the bounds through
//   `substitute(row:coefficient:value:valueRounding:)`, which accounts the rounding;
// - the cost: `c_k − c_j·q`, and `c_j·p` to the constant (`D3_cost`);
// - the bounds of x_j become bounds of x_k (MPR-03.4).
//
// In doubles:
//
// - the new coefficient is one fused operation, `fl(a_rk − a_rj·q)`, with q the quotient
//   the row gave, rounded once (for two integer columns the whole number, which is exact
//   by decision). It is dropped where it is exactly 0, **and where its magnitude is at
//   most `doubletonCancellationUnits` (4) rounding units of the product `a_rj·q`**:
//   that much is what the rounding of q and of decimal data leaves of an exact 0
//   (`0.3 − 3·0.1` is 2.8e-17). What dropping costs: an entry that truly is that small
//   is lost, 4.5e-16 of the product at most, times x_k of the row's activity;
// - the cost is P6's update with the same form, `c − q·w` with a rounded quotient
//   (`freeSingletonCost`): a cost that comes out within the rounding of its own update is
//   written as 0 where `Presolve.Options.zeroCost` says so;
// - the shift of a row bound, `a_rj·p`, carries the rounding of p: what the quotient
//   `b / a_j` rounded away (a fused residual, 0 for exact data), and what the equation's
//   own bound had accumulated, over |a_j|. Both go into the row's rounding numbers with
//   the product's own.
//
// The 1e8 limit (§7.8: "no new coefficient differs from the old ones of its row by more
// than 1e8 in ratio"; a judgement, D9 (d)). Read here: a coefficient the substitution
// writes into row r (changed or new, not one that is dropped or left as it is) is compared
// in magnitude with the smallest and the largest entry the row has in the columns still
// in the problem before the substitution, the entry of x_j among them; more than 1e8 times
// the smallest, or less than the largest over 1e8, and the substitution is not made.
//
// **Everything is decided before the first write.** `substitute(doubleton:)` computes the
// bounds, every new coefficient, every shift and the cost, refuses where one of them is not
// finite or breaks the limit, and only then writes. A refusal has changed nothing. Bounds
// that cross are the one verdict that comes after a write: the run ends there.

extension PresolveWorkspace {
'''
assert OUTCOME_OLD in OUTCOME

FUNCTIONS = '''
    /// Makes the substitution of `doubleton` (the header above says what it is), or refuses
    /// it and changes nothing. `work` is raised by the entries read.
    ///
    /// On `.substituted`: the row and the removed column are out of the problem, the other
    /// rows of the column, the cost and the bounds of the kept column are rewritten, the
    /// step is recorded with the ends that moved as `boundsTightened`, and `changed` is
    /// set. On `.infeasible` the workspace is not to be used further.
    ///
    /// - Precondition: `doubleton` is what `doubleton(row:)` answers for the workspace as
    ///   it stands.
    mutating func substitute(doubleton: Doubleton, work: inout Int) -> DoubletonOutcome {
        let i = doubleton.row
        let j = doubleton.removed
        let k = doubleton.kept
        let p = doubleton.constant
        let q = doubleton.ratio

        // --- What will be written. Nothing is written yet. ---
        guard let bounds = doubletonBounds(doubleton) else { return .refused(.notFinite) }
        // The other rows of x_j: its entry there, and the entry x_k gets (`nil`: none).
        var rows: [(row: Int, removedEntry: Double, keptEntry: Double?)] = []
        var storedZeros: [Int] = []
        let removedColumn = entries(ofColumn: j)
        work += removedColumn.count
        for entry in removedColumn {
            let r = Int(entry.row)
            guard rowActive[r], r != i else { continue }
            if entry.value == 0 {
                storedZeros.append(r)
                continue
            }
            let shift = entry.value * p
            let product = entry.value * q
            guard shift.isFinite, product.isFinite else { return .refused(.notFinite) }
            // One walk of the row: the entry x_k has there (the first, where the row is
            // stored twice in its column: the one `setEntry` writes), and the smallest and
            // the largest magnitude among the columns still in the problem.
            var old: Double?
            var met = false
            var smallest = Double.infinity
            var largest = 0.0
            let stored = entries(ofRow: r)
            work += stored.count
            for other in stored {
                let column = Int(other.column)
                if column == k && !met {
                    old = other.value
                    met = true
                }
                if columnActive[column] && other.value != 0 {
                    smallest = Swift.min(smallest, Swift.abs(other.value))
                    largest = Swift.max(largest, Swift.abs(other.value))
                }
            }
            // A row that x_j stores twice: its second entry goes on from what the first
            // planned for x_k.
            if let planned = rows.lastIndex(where: { $0.row == r }) { old = rows[planned].keptEntry }
            let value = (old ?? 0).addingProduct(-entry.value, q)
            guard value.isFinite else { return .refused(.notFinite) }
            var new: Double? = value
            let unit = Double.ulpOfOne / 2
            if Swift.abs(value) <= Self.doubletonCancellationUnits * unit * Swift.abs(product) {
                new = nil
            } else if old.map({ $0.bitPattern != value.bitPattern }) ?? true {
                // A coefficient the row gets: the 1e8 limit, against the entries it has.
                // Written so that a NaN among them refuses.
                let limit = Self.doubletonCoefficientRatio
                guard Swift.abs(value) <= limit * smallest, largest <= limit * Swift.abs(value) else {
                    return .refused(.coefficientRatio(row: r))
                }
            }
            rows.append((r, entry.value, new))
        }
        // The cost of x_k and the constant.
        let cost = c[j]
        var keptCost = c[k]
        var constant = c0
        if cost != 0 {
            keptCost = Self.freeSingletonCost(
                c[k], quotient: q, entry: cost, exactQuotient: doubleton.integral, zeroCost: zeroCost)
            constant = c0.addingProduct(cost, p)
            guard keptCost.isFinite, constant.isFinite else { return .refused(.notFinite) }
        }
        // How far p may be from the quotient it stands for: its own rounding (measured, not
        // bounded: exact data adds nothing to a row's number), and what the equation's
        // bound has accumulated, over |a_j|. For two integer columns p is the whole number
        // the rule decided on, and exact.
        var constantRounding = 0.0
        if !doubleton.integral {
            // p·a_j − b by a fused product: what p is off by, times |a_j|; 0 for exact data.
            let residual = Swift.abs((-doubleton.rhs).addingProduct(p, doubleton.removedCoefficient))
            let accumulated = Swift.max(rlRounding[i], ruRounding[i])
            if residual != 0 || accumulated != 0 {
                constantRounding = ((residual + accumulated) / Swift.abs(doubleton.removedCoefficient)).nextUp
            }
        }

        // --- The writes. ---
        let written = Presolve.DoubletonRecord(
            removedCoefficient: doubleton.removedCoefficient, keptCoefficient: doubleton.keptCoefficient,
            rhs: doubleton.rhs, constant: p, ratio: q, integral: doubleton.integral, cost: cost,
            column: rows.map { Presolve.DoubletonEntry(row: $0.row, coefficient: $0.removedEntry) },
            removedLower: xl[j], removedUpper: xu[j], lowerFromRemoved: bounds.lowerFromRemoved,
            upperFromRemoved: bounds.upperFromRemoved)
        if let reason = moveBounds(doubleton, to: bounds) { return .infeasible(reason) }
        // Each row once for its coefficient (the last plan of a row stored twice holds the
        // whole change), and once per entry of x_j for its bounds and its count.
        for (index, planned) in rows.enumerated() {
            if rows.lastIndex(where: { $0.row == planned.row }) == index {
                // `setEntry` copies the column: its length is work.
                work += entries(ofColumn: k).count
                setEntry(row: planned.row, column: k, to: planned.keptEntry)
            }
            substitute(row: planned.row, coefficient: planned.removedEntry, value: p, valueRounding: constantRounding)
        }
        for r in storedZeros { substitute(row: r, coefficient: 0, value: 0) }
        c[k] = keptCost
        c0 = constant
        rowActive[i] = false
        columnCount[k] -= 1
        deactivate(column: j)
        removedValue[j] = 0
        record(
            .doubleton(row: i, removed: j, kept: k, record: written), rule: .doubletonEquations,
            boundsTightened: (bounds.lowerFromRemoved ? 1 : 0) + (bounds.upperFromRemoved ? 1 : 0))
        changed = true
        return .substituted
    }

    /// The doubleton equations, one pass over the rows (§7.8; in the pass of mode
    /// `.reduceMILP` after P6, §7.4). Returns a reason where the problem has no point.
    ///
    /// - Gate: nothing happens unless `rules` holds `.doubletonEquations` and the mode is
    ///   `.reduceMILP` (`tightensWhereItRemoves`). Not in mode `.full`, whatever the rules:
    ///   the rule has no dual postsolve (MPR-04), and a linear program is presolved as
    ///   before, bit for bit. Not in mode `.boundsOnly`: nothing is removed there.
    /// - The rows are taken in ascending index, each as the workspace stands when its turn
    ///   comes (`doubleton(row:)`), so the result depends on the problem alone:
    ///   - a column that is in two doubleton equations leaves with the first of them (or
    ///     stays, and its partner leaves); the second row then has other columns, and is
    ///     judged with them when its turn comes: often a singleton row or a doubleton of
    ///     the kept column;
    ///   - a chain (x1 with x2 in one equation, x2 with x3 in the next) is followed in this
    ///     one pass where the rows ascend along it: the second equation is read through the
    ///     overlay, with the entries the first substitution left;
    ///   - a row that only becomes a doubleton after its turn waits for the next pass,
    ///     which `changed` asks for.
    /// - A substitution that is refused leaves the row for the engine, and the pass goes on.
    /// - The work limit: once the entries read exceed `doubletonWorkPerEntry` times the
    ///   stored entries of the problem plus `doubletonWorkFloor`, no further row is taken
    ///   in this pass.
    mutating func doubletonEquations() -> String? {
        guard tightensWhereItRemoves, rules.contains(.doubletonEquations) else { return nil }
        let limit = Self.doubletonWorkPerEntry * lp.a.nnz + Self.doubletonWorkFloor
        var work = 0
        for i in 0..<lp.m where rowActive[i] && rowCount[i] == 2 {
            if work > limit { break }
            work += lp.aT.count(inColumn: i)
            guard let found = doubleton(row: i) else { continue }
            if case .infeasible(let reason) = substitute(doubleton: found, work: &work) { return reason }
        }
        return nil
    }
}
'''

EDITS = [
    ('replace', D, STUB, OUTCOME.replace(OUTCOME_OLD, OUTCOME_NEW) + FUNCTIONS),
    # `substitute(row:coefficient:value:)` learns the rounding of the value itself.
    ('replace', W,
     '''    /// - Precondition: the row is active.
    mutating func substitute(row: Int, coefficient: Double, value: Double) {
        precondition(rowActive[row], "substitute: nothing moves into the bounds of a removed row")
''',
     '''    /// `valueRounding` (MPR-03.5): how far `value` may be from the number it stands for,
    /// where it is itself a rounded result (the doubleton equations hand in the quotient
    /// `b / a_j`). `|coefficient|` times it goes into both numbers of the row with the
    /// product's own rounding. 0, the default, is every caller before that rule: for them
    /// nothing changes, bit for bit.
    ///
    /// - Precondition: the row is active.
    mutating func substitute(row: Int, coefficient: Double, value: Double, valueRounding: Double = 0) {
        precondition(rowActive[row], "substitute: nothing moves into the bounds of a removed row")
'''),
    ('replace', W,
     '''        if Swift.abs(product) < Self.exactRemainderFloor && coefficient != 0 && value != 0 {
            productRounding += Double.leastNonzeroMagnitude
        }
''',
     '''        if Swift.abs(product) < Self.exactRemainderFloor && coefficient != 0 && value != 0 {
            productRounding += Double.leastNonzeroMagnitude
        }
        if valueRounding != 0 {
            // Not below the true sum: the product and the sum each rounded up.
            productRounding = (productRounding + (Swift.abs(coefficient) * valueRounding).nextUp).nextUp
        }
'''),
]
