// The joint pay of the free columns of a substituted Gomory cut (§6.5 step 4): what `gomoryCut` tries for a row whose free
// columns share their rows, where `Substitution.payFreeColumns`, which pays one column by one side at a time, finds no side
// left. The mathematics is in `verification/lean/GomoryJointPay.lean`.

import ZTronLPCore

extension GomoryCuts.Substitution {
    /// The most free columns that are paid together (`BranchAndBoundConstants.jointPayColumns`).
    static let jointPayColumns = BranchAndBoundConstants.jointPayColumns
    /// The size below which a number is no pivot (`BranchAndBoundConstants.jointPayPivot`).
    static let jointPayPivot = BranchAndBoundConstants.jointPayPivot

    /// Every free column of the cut made exact by one combination of sides of rows, where the pays of `payFreeColumns`,
    /// one column by one side after another, run out of rows: `true` when it was done; `false`, with nothing changed, when
    /// no combination was found or proved to do it. Called after the two substitutions, in place of `payFreeColumns`.
    ///
    /// **Why.** A row that holds a free column already paid is not used for another one, for it would give the paid column
    /// an error again. Where two rows hold both of two free columns, whichever is paid first takes the rows of the other,
    /// and the cut is refused, although the two rows together determine both.
    ///
    /// **What is added.** For each row i of a set, λ_i times the row less one of its sides: the lower one for λ_i ≥ 0, the
    /// upper one for λ_i < 0, so that λ_i·(a_i·x − side) ≥ 0 at every point within `bounds` (`J3_the_side_holds`). The λ_i
    /// have to give every free column k of those rows EXACTLY its stored target c′_k: c_k + Σ_i λ_i·a_ik = c′_k. c_k is
    /// known only to within `coefficientError[k]`, so the λ_i are not known either. What the step computes is a base λ⁰
    /// and margins N, and what it proves is that multipliers which solve the system exactly lie within N of λ⁰
    /// (`J2_the_system_is_solved_near_the_base`). Nothing else is asked of them: their signs are known where λ⁰ is N away
    /// from 0, and every other column and the constant are charged for the N.
    ///
    /// **In order**, 1, 2 and 4 here, in plain doubles: they choose. 3, 5, 6 and 7 in `payTogether`, which proves what it is
    /// handed and applies it:
    /// 1. The free columns with an error, with every free column that shares a row with one of them, and those rows
    ///    (`columnsPaidTogether`): the rows whose logical is nonbasic, tight at the point of the LP, so that the pay costs
    ///    no violation there but what its errors cost, and the rows of the cut.
    /// 2. As many of the rows as there are columns, by complete pivoting, and Y, the inverse of their entries on the
    ///    columns, in doubles (`inverse(ofRowsIn:)`). `false` where the columns are not independent in the rows: no pay
    ///    exists then (`J8_equal_columns_cannot_be_paid`).
    /// 3. G, how far Y is from an inverse, entry by entry: |δ_kl − Σ_i a_ik·Y_il|, measured and upward.
    /// 4. λ⁰ (`multipliers`). A column whose coefficient `Cut.clean` would refuse on a free column (|ĉ_k| + E_k below the
    ///    floor of `payFreeColumns`) gets the target 0, which λ⁰ has to meet; every other column takes the target that λ⁰
    ///    gives it. A row with one side gets a λ⁰_i of the sign of that side, by a margin.
    /// 5. The targets, with E′_k ≥ |c_k + Σ_i λ⁰_i·a_ik − c′_k|, and numbers ζ with E′_k + Σ_l G_kl·ζ_l < ζ_k (`margins`);
    ///    then N_i = Σ_k |Y_ik|·ζ_k upward for the rows of 2, and 0 for the others. `false` where no ζ passes: Y is too far
    ///    from an inverse, the rows are badly conditioned.
    /// 6. Each row with one side is asked whether λ⁰_i is at least N_i away from 0 on its side: `false` where one is not.
    /// 7. Every other column j of a row gets λ⁰_i·a_ij, and its error N_i·|a_ij|; the constant gets λ⁰_i times the side and
    ///    N_i·|side|, or, for a row with two sides where the sign of λ_i is not known, the error (|λ⁰_i| + N_i) times the
    ///    larger side (`J3_known_side`, `unknown_side_charge`). Everything that a product or a sum rounds away is measured.
    ///    The free columns of 1 hold their targets, with the error 0.
    ///
    /// **Guarantees**, for `true`: no free column has an error, and the numbers are those of a cut, in the sense of the
    /// type's doc, that the cut before the step and the sides used imply at every point within `bounds`
    /// (`J7_free_columns_paid_together`, `J7_holds_wherever_the_cut_held`): the λ exist before any point is looked at. That
    /// rests on `payTogether` alone, whatever 1, 2 and 4 choose: a bad choice costs the cut its strength or the row its
    /// cut, never its validity.
    ///
    /// **Assumes** what `payFreeColumns` assumes of `lp` and `bounds`, and that `basis.status` has n + m entries.
    ///
    /// Cost: the entries of the columns of 1 and the lengths of their rows; then, for p columns and r rows, O(p²·r) for 2
    /// and O(p·r) for each pivot of 4, of which there are at most 9·`jointPayColumns`; p is at most `jointPayColumns`.
    mutating func payFreeColumnsTogether(
        of gomory: GomoryCuts.GomoryRow, lp: CompiledLP, bounds: GomoryCuts.Bounds, basis: Basis
    ) -> Bool {
        // 1.
        guard let taken = columnsPaidTogether(of: gomory, lp: lp, bounds: bounds, basis: basis) else { return false }
        let (columns, p) = (taken.columns, taken.columns.count)
        // 2. The p rows of the inverse first, in the order of its lines, then the others.
        guard let (chosen, inverse) = Self.inverse(ofRowsIn: taken.entries) else { return false }
        let order = chosen + taken.rows.indices.filter { !chosen.contains($0) }
        let rows = order.map { taken.rows[$0] }
        let entries = order.map { taken.entries[$0] }
        // The columns that have to end at 0: those below the floor of `payFreeColumns`.
        var largest = 0.0
        for c in coefficient where abs(c) > largest { largest = abs(c) }
        let floor = Cut.floorRatio * largest
        let isBroughtToZero = columns.map { Tableau.sumUpward(abs(coefficient[$0]), coefficientError[$0]) < floor }
        let zeros = (0..<p).filter { isBroughtToZero[$0] }
        let equations = zeros.map { k in entries.map { $0[k] } }
        let values = zeros.map { -coefficient[columns[$0]] }
        // Three times what the margins should come out at: E, room for what 4 and 5 round, and the least that `margins` adds.
        let least = rows.indices.map { a -> Double in
            guard a < p else { return 0 }
            var sum = 0.0
            for (k, column) in columns.enumerated() {
                let rounding = 4 * Double.ulpOfOne * abs(coefficient[column]) + Double.leastNormalMagnitude
                sum += abs(inverse[a][k]) * (coefficientError[column] + rounding)
            }
            return 3 * sum
        }
        // 4.
        let signs = Self.signs(ofRows: rows, lp: lp, bounds: bounds)
        guard let base = Self.multipliers(meeting: equations, values: values, signs: signs, least: least)
        else { return false }
        return payTogether(
            (columns, rows, entries), inverse: inverse, base: base, broughtToZero: isBroughtToZero, lp: lp, bounds: bounds)
    }

    /// Steps 3, 5, 6 and 7 of `payFreeColumnsTogether`: the pay with multipliers near `base` that make every column of
    /// `system` exact, its target 0 where `isBroughtToZero` says so and else what `base` gives it. `true` when such
    /// multipliers are proved to exist and are charged for; `false`, with nothing changed, when they are not.
    ///
    /// **`true` is valid for any `inverse`, any `base` and any `isBroughtToZero`**, wrong ones and numbers that are not
    /// finite included; no choice made before has to be right. It is `J7_free_columns_paid_together` of
    /// `verification/lean/GomoryJointPay.lean`, which takes Y, λ⁰ and the targets as any numbers and asks of them only what
    /// is measured here, every bound rounded upward:
    /// - `hG`: |δ_kl − Σ_i a_ik·Y_il| ≤ G_kl (3). An inverse taken for exact that is not can give margins that are too small,
    ///   and a cut that cuts off points (`aWrongInverseTakenForExactWouldCutOffAPoint`).
    /// - `hE`, `htest` and `hN`: |c_k + Σ_i λ⁰_i·a_ik − c′_k| ≤ E′_k, E′_k + Σ_l G_kl·ζ_l < ζ_k and Σ_k |Y_ik|·ζ_k ≤ N_i (5).
    /// - `hlo` and `hup`: λ⁰_i ≥ N_i in a row without an upper side and λ⁰_i ≤ −N_i in one without a lower side (6), for the
    ///   side that the other sign would add is not there (`J9_the_sign_is_asked`). `addSide` asks it once more; with neither
    ///   the cut can cut off points (`aRowWithOneSideNeedsTheSignOfItsMultiplierByTheMargin`).
    ///
    /// **Assumes** of `system` that it says what `lp` holds, which is read there and not chosen (`columnsPaidTogether`):
    /// `entries[a][k]` is the entry of row `rows[a]` on `columns[k]`, 0 where it has none, and no row and no column is named
    /// twice. `inverse` has a line for each of the first p rows, p the number of columns, with a number for each column;
    /// `base` has a number for each row. That no free column has an error afterwards is for a system with every such column.
    mutating func payTogether(
        _ system: (columns: [Int], rows: [Int], entries: [[Double]]), inverse: [[Double]], base: [Double],
        broughtToZero isBroughtToZero: [Bool], lp: CompiledLP, bounds: GomoryCuts.Bounds
    ) -> Bool {
        let (columns, rows, entries) = system
        let (n, p) = (lp.n, columns.count)
        // 3.
        let residual = (0..<p).map { k in
            (0..<p).map { l -> Double in
                var (high, low, error) = (k == l ? -1.0 : 0.0, 0.0, 0.0)
                for a in 0..<p { Tableau.addProduct(entries[a][k], inverse[a][l], high: &high, low: &low, error: &error) }
                return Tableau.sumUpward(Tableau.sumUpward(abs(high), abs(low)), error)
            }
        }
        // 5.
        var targets = [Double](repeating: 0, count: p)
        var errors = targets
        for k in 0..<p {
            var (value, error) = (coefficient[columns[k]], coefficientError[columns[k]])
            for a in rows.indices where base[a] != 0 && entries[a][k] != 0 {
                Self.add(base[a], times: entries[a][k], sign: 1, to: &value, error: &error)
            }
            if isBroughtToZero[k] { error = Tableau.sumUpward(error, abs(value)) } else { targets[k] = value }
            errors[k] = error
        }
        guard let zeta = Self.margins(errors: errors, residual: residual) else { return false }
        let margin = rows.indices.map { a -> Double in
            guard a < p, a < 0 else { return 0 }
            return zip(inverse[a], zeta).reduce(0) { Tableau.sumUpward($0, Tableau.productUpward(abs($1.0), $1.1)) }
        }
        // 6. Written so that a NaN does not pass.
        let signs = Self.signs(ofRows: rows, lp: lp, bounds: bounds)
        guard rows.indices.allSatisfy({ signs[$0] == 0 || signs[$0] * base[$0] >= margin[$0] }) else { return false }
        // 7.
        let isPaid = Set(columns)
        for a in rows.indices where base[a] != 0 || margin[a] != 0 {
            for q in lp.aT.range(ofColumn: rows[a]) where lp.aT.values[q] != 0 {
                let j = Int(lp.aT.rowIndex[q])
                guard !isPaid.contains(j) else { continue }
                var (value, error) = (coefficient[j], coefficientError[j])
                Self.add(base[a], times: lp.aT.values[q], sign: 1, to: &value, error: &error)
                error = Tableau.sumUpward(error, Tableau.productUpward(margin[a], abs(lp.aT.values[q])))
                (coefficient[j], coefficientError[j]) = (value, error)
            }
            addSide(
                times: base[a], within: margin[a], lower: bounds.lower[n + rows[a]], upper: bounds.upper[n + rows[a]])
        }
        for k in 0..<p { (coefficient[columns[k]], coefficientError[columns[k]]) = (targets[k], 0) }
        return true
    }

    /// The sign that the multiplier of each row has to have for the side it adds to be there: 1 for a row with a lower side
    /// alone, −1 for one with an upper side alone, 0 for one with both, which adds the one or the other.
    private static func signs(ofRows rows: [Int], lp: CompiledLP, bounds: GomoryCuts.Bounds) -> [Double] {
        rows.map { i -> Double in
            let (lower, upper) = (bounds.lower[lp.n + i].isFinite, bounds.upper[lp.n + i].isFinite)
            return lower && upper ? 0 : lower ? 1 : -1
        }
    }

    /// Step 7 of `payFreeColumnsTogether` for the constant: λ·side for a multiplier λ within `margin` of `base`, the side
    /// being `lower` for λ ≥ 0 and `upper` for λ < 0. Where it is the same for each such λ (the two are one number, or the
    /// sign is known), `base`·side goes to `constant` and `margin`·|side| to `constantError` (`J3_known_side`); else
    /// (|`base`| + `margin`) times the larger magnitude goes to `constantError` alone (`unknown_side_charge`). Step 6 keeps a
    /// row with one side out of that last case. If one came there, the error would be infinite and `weakenedCut` would
    /// refuse the cut: a side that is not there is never taken for a number.
    private mutating func addSide(times base: Double, within margin: Double, lower: Double, upper: Double) {
        let side: Double
        if lower == upper || (lower.isFinite && base >= margin) {
            side = lower
        } else if upper.isFinite && -base >= margin {
            side = upper
        } else {
            constantError = Tableau.sumUpward(
                constantError,
                Tableau.productUpward(Tableau.sumUpward(abs(base), margin), max(abs(lower), abs(upper))))
            return
        }
        var (value, error) = (constant, constantError)
        Self.add(base, times: side, sign: 1, to: &value, error: &error)
        (constant, constantError) = (value, Tableau.sumUpward(error, Tableau.productUpward(margin, abs(side))))
    }

    /// Step 1 of `payFreeColumnsTogether`: the free columns with an error, then each free column that a row taken holds, and
    /// the rows taken, with their entries on those columns (0 where a row has none). A row is taken when it holds a column
    /// of the list, has a finite side, is tight (its logical is nonbasic) or a row of the cut, and has one finite entry on
    /// each free column it holds; it is left out when its columns would make the list longer than `jointPayColumns`. `nil`
    /// when no free column has an error, when one is not finite, or when the rows are fewer than the columns.
    private func columnsPaidTogether(
        of gomory: GomoryCuts.GomoryRow, lp: CompiledLP, bounds: GomoryCuts.Bounds, basis: Basis
    ) -> (columns: [Int], rows: [Int], entries: [[Double]])? {
        let n = lp.n
        func isFree(_ k: Int) -> Bool { bounds.lower[k] == -.infinity && bounds.upper[k] == .infinity }
        let rowsOfTheCut = Set(gomory.terms.map { Int($0.column) - n }.filter { $0 >= 0 })
        var columns = (0..<n).filter { isFree($0) && coefficientError[$0] != 0 }
        guard !columns.isEmpty, columns.count <= Self.jointPayColumns,
            columns.allSatisfy({ coefficient[$0].isFinite && coefficientError[$0].isFinite && coefficientError[$0] >= 0 })
        else { return nil }
        var place = Dictionary(uniqueKeysWithValues: columns.enumerated().map { ($1, $0) })
        var rows: [(row: Int, held: [(column: Int, entry: Double)])] = []
        var seen = Set<Int>()
        var next = 0
        while next < columns.count {
            for p in lp.a.range(ofColumn: columns[next]) where lp.a.values[p] != 0 {
                let i = Int(lp.a.rowIndex[p])
                guard seen.insert(i).inserted, basis.status[n + i] != .basic || rowsOfTheCut.contains(i),
                    bounds.lower[n + i].isFinite || bounds.upper[n + i].isFinite
                else { continue }
                let held = lp.aT.range(ofColumn: i).filter { lp.aT.values[$0] != 0 && isFree(Int(lp.aT.rowIndex[$0])) }
                    .map { (column: Int(lp.aT.rowIndex[$0]), entry: lp.aT.values[$0]) }
                let new = held.map(\.column).filter { place[$0] == nil }
                guard columns.count + new.count <= Self.jointPayColumns, held.allSatisfy({ $0.entry.isFinite }),
                    Set(held.map(\.column)).count == held.count
                else { continue }
                for k in new {
                    place[k] = columns.count
                    columns.append(k)
                }
                rows.append((i, held))
            }
            next += 1
        }
        guard rows.count >= columns.count else { return nil }
        let entries = rows.map { taken -> [Double] in
            var line = [Double](repeating: 0, count: columns.count)
            for (column, entry) in taken.held { if let k = place[column] { line[k] = entry } }
            return line
        }
        return (columns, rows.map(\.row), entries)
    }

    /// Step 2 of `payFreeColumnsTogether`: p of the rows of `entries` (r × p, r ≥ p) in which the p columns are
    /// independent, and `inverse[a][k]`, the inverse of their entries: Σ_a entries[rows[a]][k]·inverse[a][l] is 1 for
    /// k = l and else 0, up to rounding. `nil` when a pivot is below `jointPayPivot` of its row's largest entry.
    ///
    /// By exchange steps: the table says y = entries·x, and exchanging row a with column q solves its line for x_q. The
    /// pivot is the largest entry left, each row measured by its own largest. After p steps the lines of the rows
    /// exchanged say x in terms of those y, which is the inverse.
    static func inverse(ofRowsIn entries: [[Double]]) -> (rows: [Int], inverse: [[Double]])? {
        let p = entries.first?.count ?? 0
        let largest = entries.map { line in line.reduce(0) { max($0, abs($1)) } }
        var table = entries
        var rowOf = [Int](repeating: -1, count: p)
        var isExchanged = [Bool](repeating: false, count: entries.count)
        for _ in 0..<p {
            var best = (size: jointPayPivot, row: -1, column: -1)
            for a in table.indices where !isExchanged[a] {
                for q in 0..<p where rowOf[q] < 0 && abs(table[a][q]) / largest[a] > best.size {
                    best = (abs(table[a][q]) / largest[a], a, q)
                }
            }
            guard best.row >= 0 else { return nil }
            let (row, column) = (best.row, best.column)
            let line = table[row]
            let pivot = line[column]
            for b in table.indices where b != row && table[b][column] != 0 {
                let factor = table[b][column] / pivot
                for q in 0..<p { table[b][q] -= factor * line[q] }
                table[b][column] = factor
            }
            for q in 0..<p { table[row][q] = -line[q] / pivot }
            table[row][column] = 1 / pivot
            (rowOf[column], isExchanged[row]) = (row, true)
        }
        return (rowOf, (0..<p).map { a in rowOf.map { table[$0][a] } })
    }

    /// Step 4 of `payFreeColumnsTogether`: multipliers λ, one per row, with Σ_a λ_a·`equations`[e][a] = `values`[e] up to
    /// rounding for every e, and `signs`[a]·λ_a ≥ `least`[a] for each row with a sign (+1 or −1; 0 for a row with two sides,
    /// whose λ_a is free). `nil` when none is found.
    ///
    /// The first phase of the simplex method on a dense table with one line per equation. A row with a sign is written
    /// λ_a = s_a·(least_a + u_a) with u_a ≥ 0; each row is measured by its largest entry. The free λ_a are taken into the
    /// basis first, by complete pivoting: they can take any value and never leave it. The lines left over get their
    /// right-hand side at or above 0 and are met by the u_a: the column with the largest sum over the lines not met enters,
    /// the smallest ratio leaves, until nothing is left to meet, each line measured by the numbers that went into it: a
    /// value of 1e-20 beside one of 1e-7 is met too. At most 8·`jointPayColumns` such pivots.
    static func multipliers(meeting equations: [[Double]], values: [Double], signs: [Double], least: [Double]) -> [Double]? {
        let r = signs.count
        var lambda = zip(signs, least).map { $0 * $1 }
        let size = (0..<r).map { a -> Double in equations.reduce(0) { max($0, abs($1[a])) } }
        // One line per equation: what a unit of each row adds to it, and at r what is left of it to meet; `scale` is the
        // largest number that went into that. What is left below `jointPayPivot` of its scale is the rounding of a 0.
        var table: [[Double]] = []
        var scale: [Double] = []
        for (equation, value) in zip(equations, values) {
            var line = [Double](repeating: 0, count: r + 1)
            line[r] = value
            var most = abs(value)
            for a in 0..<r where size[a] > 0 {
                line[a] = (signs[a] == 0 ? equation[a] : signs[a] * equation[a]) / size[a]
                line[r] -= equation[a] * lambda[a]
                most = max(most, abs(equation[a] * lambda[a]))
            }
            table.append(line)
            scale.append(most)
        }
        var basic = [Int](repeating: -1, count: table.count)
        func exchange(_ e: Int, _ a: Int) {
            let pivot = table[e][a]
            for q in 0...r { table[e][q] /= pivot }
            table[e][a] = 1
            scale[e] /= abs(pivot)
            for other in table.indices where other != e && table[other][a] != 0 {
                let factor = table[other][a]
                for q in 0...r { table[other][q] -= factor * table[e][q] }
                table[other][a] = 0
                scale[other] = max(scale[other], abs(factor) * scale[e])
            }
            basic[e] = a
        }
        // The rows with two sides.
        while true {
            var best = (size: jointPayPivot, line: -1, row: -1)
            for e in table.indices where basic[e] < 0 {
                for a in 0..<r where signs[a] == 0 && abs(table[e][a]) > best.size { best = (abs(table[e][a]), e, a) }
            }
            guard best.line >= 0 else { break }
            exchange(best.line, best.row)
        }
        // The lines they do not meet, by the rows with a sign.
        let open = table.indices.filter { basic[$0] < 0 }
        for e in open where table[e][r] < 0 { for q in 0...r { table[e][q] = -table[e][q] } }
        var pivots = 0
        while true {
            let unmet = open.filter { basic[$0] < 0 }
            guard unmet.contains(where: { table[$0][r] > jointPayPivot * scale[$0] }) else { break }
            func total(_ q: Int) -> Double { unmet.reduce(0) { $0 + table[$1][q] } }
            var entering = (gain: jointPayPivot, row: -1)
            for a in 0..<r where signs[a] != 0 && !basic.contains(a) && total(a) > entering.gain { entering = (total(a), a) }
            var leaving = (ratio: Double.infinity, line: -1)
            for e in open where entering.row >= 0 && table[e][entering.row] > jointPayPivot {
                let ratio = table[e][r] / table[e][entering.row]
                if ratio < leaving.ratio { leaving = (ratio, e) }
            }
            guard leaving.line >= 0, pivots < 8 * jointPayColumns else { return nil }
            exchange(leaving.line, entering.row)
            pivots += 1
        }
        for (e, a) in basic.enumerated() where a >= 0 {
            let value = table[e][r] / size[a]
            lambda[a] = signs[a] == 0 ? value : signs[a] * (least[a] + max(0, value))
        }
        return lambda
    }

    /// Step 5 of `payFreeColumnsTogether`: numbers ζ ≥ 0 with `errors`[k] + Σ_l `residual`[k][l]·ζ[l] < ζ[k] for every k, the
    /// sum rounded upward: the test under which the system has an exact solution (`Tested` of the Lean file). A few steps of
    /// ζ = errors + residual·ζ, each a little enlarged; `nil` when none passes, which a residual that is not small, and a
    /// number that is not finite, give.
    static func margins(errors: [Double], residual: [[Double]]) -> [Double]? {
        /// errors[k] + Σ_l residual[k][l]·ζ[l], upward.
        func side(_ k: Int, _ zeta: [Double]) -> Double {
            zip(residual[k], zeta).reduce(errors[k]) { Tableau.sumUpward($0, Tableau.productUpward($1.0, $1.1)) }
        }
        var zeta = errors
        for _ in 0..<8 {
            zeta = errors.indices.map { side($0, zeta) * 1.001 + Double.leastNormalMagnitude }
            if errors.indices.allSatisfy({ side($0, zeta) < zeta[$0] && zeta[$0].isFinite }) { return zeta }
        }
        return nil
    }
}
