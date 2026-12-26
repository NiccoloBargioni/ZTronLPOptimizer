# MPR-03.3, the code: applied on top of step3_stub.py.
import runpy, pathlib
HERE = pathlib.Path(__file__).parent
_stub = runpy.run_path(str(HERE / 'step3_stub.py'))
TYPES = _stub['TYPES']

D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'

HEADER_OLD = '''// (`D1_row_iff_substitution` in `verification/lean/DoubletonEquations.lean`; the file's
// sections D1 to D9 are cited below by number).
'''

HEADER_NEW = '''// (`D1_row_iff_substitution` in `verification/lean/DoubletonEquations.lean`; the file's
// sections D1 to D9 are cited below by number).
//
// MPR-03.3, this step: `doubleton(row:)` recognises such a row and says which of its two
// columns leaves.
//
// What a doubleton equation is here:
//
// - the row is active and an equation: its two working bounds are equal and finite. An
//   inequality or a range is not one (D9 (f): read as an equation it loses points and the
//   optimum);
// - it has exactly two stored entries in columns that are still in the problem, in two
//   different columns, both finite and not 0. A row with a stored zero beside two entries
//   is not taken (a reduction missed, nothing wrong); a zero entry is no entry to divide by
//   (D9 (a));
// - neither column is fixed (`xl < xu` for both): with a fixed column the row is a
//   singleton row once rule 1 has taken the column, and that rule's.
//
// Which column leaves (§7.8, rows MPR-03.3):
//
// - of a continuous and an integer column, the continuous one, never the integer one (D6
//   (e): removing the integer column gains a point);
// - of two continuous columns, the one with fewer entries in other active rows, then the
//   one with the lower index;
// - of two integer columns, one for which `a_k/a_j` and `b/a_j` are whole (the pair then
//   keeps integrality: D6 (b)); both roles are tried, in the order of two continuous
//   columns (D6 (d): `2·x_j + x_k = 3` must not remove x_j and may remove x_k). No role:
//   no doubleton, and NOT an infeasible row (`2·x_j + 3·x_k = 5` holds at (1, 1)). A
//   whole q with a p that is not whole means no integer point (D6 (c)); the rule says
//   nothing there either, and M3 finds the row (`2·x + 4·y = 7`: tested);
// - a column that leaves has at most `doubletonMaxColumn` entries in other active rows,
//   and `allows(.doubletonEquations, column:)` is asked for it (MPR-01).
//
// "Whole" in doubles is two tests (`doubletonIntegrality`), because the first alone is
// refuted: with p̂ and q̂ the rounded quotients and |x_k| ≤ M, the point (p̂ − q̂·x_k, x_k)
// misses the row by up to `|a_j|·(|q − q̂|·M + |p − p̂|)`, attained
// (`D8_rounded_row_miss`, `D8_rounded_row_miss_attained`).
//
// 1. The row's test: `|q − q̂| ≤ 1e-9` and `|p − p̂| ≤ 1e-9`, absolute, with q̂ not 0.
// 2. The miss: `d = |q − q̂|·M + |p − p̂|` over the working box of x_k is below 1/2 (so
//    that p̂ − q̂·x_k is the whole number nearest to the row's value: D8) and `|a_j|·d` is
//    at most the feasibility tolerance. A box that is not bounded has no M: there the
//    pair is taken only where both quotients are whole numbers as doubles compute them.
//
// The two distances are measured by fused residuals, `|a_k − q̂·a_j| / |a_j|`, which are
// exact but for one rounding each; `q − q̂` formed from the rounded quotient would be 0 for
// every ratio within half a unit in the last place of a whole number.
'''

FUNCTIONS = '''
    /// The two tests of an integral pair for one role: x_j, with the entry
    /// `removedCoefficient`, leaves, and x_k = `kept`, with the entry `keptCoefficient`,
    /// stays; `rhs` is the row's bound. The header of this file says what they are and why
    /// there are two. Reads the working bounds of x_k. O(1).
    ///
    /// Data that is not finite fails both tests (every comparison with a NaN is false).
    func doubletonIntegrality(
        removedCoefficient: Double, keptCoefficient: Double, rhs: Double, kept: Int
    ) -> DoubletonIntegrality {
        let q = keptCoefficient / removedCoefficient
        let p = rhs / removedCoefficient
        let wholeQ = q.rounded()
        let wholeP = p.rounded()
        // q̂·a_j − a_k and p̂·a_j − b, each exact but for the one rounding of the fused
        // product, over |a_j|.
        let ratioMiss = Swift.abs((-keptCoefficient).addingProduct(wholeQ, removedCoefficient))
            / Swift.abs(removedCoefficient)
        let constantMiss = Swift.abs((-rhs).addingProduct(wholeP, removedCoefficient)) / Swift.abs(removedCoefficient)
        let whole =
            wholeQ != 0 && ratioMiss <= Self.doubletonIntegralRatio && constantMiss <= Self.doubletonIntegralRatio
        let reach = Swift.max(Swift.abs(xl[kept]), Swift.abs(xu[kept]))
        let tolerated: Bool
        if reach.isFinite {
            let miss = ratioMiss * reach + constantMiss
            tolerated = miss < 0.5 && Swift.abs(removedCoefficient) * miss <= feasibility
        } else {
            tolerated = q == wholeQ && p == wholeP
        }
        return DoubletonIntegrality(
            constant: wholeP, ratio: wholeQ, constantMiss: constantMiss, ratioMiss: ratioMiss,
            ratiosAreWhole: whole, missIsTolerated: tolerated)
    }

    /// Row `row` as a doubleton equation, with the column that leaves and the column that
    /// stays, or `nil` where it is none or no column of it may leave (the header of this
    /// file has the rule). Reads the working problem as it stands (the row through
    /// `entries(ofRow:)`, so with the values an earlier substitution left) and changes
    /// nothing. `nil` never says that the row cannot hold.
    ///
    /// O(the row's stored entries), no allocation for a row nobody edited.
    ///
    /// - Precondition: `row` is a row of the problem.
    func doubleton(row: Int) -> Doubleton? {
        guard rowActive[row], rowCount[row] == 2 else { return nil }
        let b = rl[row]
        guard b == ru[row], b.isFinite else { return nil }
        var first: (column: Int, value: Double)?
        var second: (column: Int, value: Double)?
        for entry in entries(ofRow: row) where columnActive[Int(entry.column)] {
            if first == nil {
                first = (Int(entry.column), entry.value)
            } else if second == nil {
                second = (Int(entry.column), entry.value)
            } else {
                return nil
            }
        }
        guard let first, let second, first.column != second.column else { return nil }
        for entry in [first, second] {
            guard entry.value.isFinite, entry.value != 0, xl[entry.column] < xu[entry.column] else { return nil }
        }
        // The order in which the two roles are tried: fewer entries in other active rows
        // first, then the lower index. (Both columns have the entry of this row.)
        let firstLeaves =
            columnCount[first.column] != columnCount[second.column]
            ? columnCount[first.column] < columnCount[second.column] : first.column < second.column
        for (removed, kept) in firstLeaves ? [(first, second), (second, first)] : [(second, first), (first, second)] {
            let j = removed.column
            let k = kept.column
            guard allows(.doubletonEquations, column: j), columnCount[j] - 1 <= Self.doubletonMaxColumn else {
                continue
            }
            if isInteger[j] {
                // Never the integer column of a mixed pair (D6 (e)).
                guard isInteger[k] else { continue }
                let test = doubletonIntegrality(
                    removedCoefficient: removed.value, keptCoefficient: kept.value, rhs: b, kept: k)
                guard test.accepted else { continue }
                return Doubleton(
                    row: row, removed: j, kept: k, removedCoefficient: removed.value,
                    keptCoefficient: kept.value, rhs: b, constant: test.constant, ratio: test.ratio, integral: true)
            }
            let q = kept.value / removed.value
            let p = b / removed.value
            // A quotient that overflowed, or underflowed to 0, is none to substitute with.
            guard q.isFinite, q != 0, p.isFinite else { continue }
            return Doubleton(
                row: row, removed: j, kept: k, removedCoefficient: removed.value, keptCoefficient: kept.value,
                rhs: b, constant: p, ratio: q, integral: false)
        }
        return nil
    }
}
'''

CODE = TYPES.replace(HEADER_OLD, HEADER_NEW) + FUNCTIONS
assert HEADER_OLD in TYPES

EDITS = [
    ('write', D, CODE),
]
