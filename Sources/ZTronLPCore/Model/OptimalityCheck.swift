// The optimality conditions of a linear program, measured on a problem as it stands
// (specification v0.2 §13.1, defense D1). Step DEF-01.1 moved the measure of the primal and
// the dual part here from `Simplex.unscaledViolation` (ZTronLPSimplex), which forwards to it;
// step DEF-01.2 added the two basis tests of §13.1. The repair of the group's step reviews
// gave the measure its parts (`MeasuredAnswer`) and what it takes back of the postsolve's
// quotients (`Presolve+PostsolveQuotients.swift`); that of the group's review, what the reduced
// answer missed before the postsolve touched it (`CarriedMisses`).

/// What an answer of a linear program violates on the problem it is measured on, beyond the
/// tolerances. Every part is 0 where the answer holds.
package struct OptimalityViolation: Sendable, Equatable {
    /// The largest excess over a column bound or a row bound.
    package var primal: Double
    /// The largest reduced cost of the wrong sign at a nonbasic column or row.
    package var dual: Double
    /// Complementary slackness, the second basis test of §13.1: the largest magnitude of a
    /// reduced cost beyond the dual tolerance on a column or a row whose value is not at the
    /// bound the sign names (the lower bound for a positive one, the upper bound for a
    /// negative one, in the minimization form). Read off the values, whatever the statuses
    /// say.
    package var complementarity: Double
    /// The first basis test of §13.1: the number of `.basic` entries of the statuses minus
    /// the number of rows. Not 0: the statuses are not those of a basis.
    package var basicCount: Int

    package init(primal: Double = 0, dual: Double = 0, complementarity: Double = 0, basicCount: Int = 0) {
        self.primal = primal
        self.dual = dual
        self.complementarity = complementarity
        self.basicCount = basicCount
    }

    /// Whether the point and its duals hold and only the count of basic entries is off.
    package var isOfTheCountAlone: Bool { primal == 0 && dual == 0 && complementarity == 0 }
}

/// What an answer of the reduced problem misses, at every place of the problem as given: its
/// columns, then its rows (`Presolve.carriedMisses(x:y:status:tolerances:)`). The measure of the
/// expanded answer takes it as what was there before the postsolve.
package struct CarriedMisses: Sendable {
    /// By how much the value lies beyond a bound, whatever the size. For a row of a merged column
    /// whose value is beyond the merged range, with what the split moves the row by; 0 for that
    /// column, and at any other place that the reduced problem does not have.
    package var excess: [Double]
    /// The reduced cost (a row's is its dual) that the place has if the postsolve adds nothing to
    /// it, where the reduced answer has one that may not be: of the sign its status forbids, or off
    /// the bound its sign names. 0 elsewhere.
    package var reducedCost: [Double]
}

extension Presolve {
    /// What the answer `x`, `y`, `status` of the reduced problem, in the minimization form, misses
    /// there, by place of the problem as given. `nil` for arrays that do not fit or are not finite,
    /// and for a reduced problem with scale factors.
    ///
    /// The reduced costs are those its duals give, as the expanded answer's are. An engine's own
    /// say 0 on a basic column whatever its duals say, and the two are apart by the solve for the
    /// multipliers: by more than a tolerance beside terms of eight decades (0.0078 on 45 of 800
    /// healthy programs, none of them in the engine's own numbers). Measured with the engine's own,
    /// each of these misses looked like the postsolve's.
    ///
    /// A place that the reduced problem has carries what the answer misses there. Of the others,
    /// those carry something whose reduced cost the postsolve makes of one other place's by a
    /// factor, where that one does: a slack column (rule P5, `−a·y_i`), a merged column (rule P8,
    /// `ratio·d_kept`), a singleton row (`d_j/a`), a duplicate row (rule P7, `y_kept/ratio`) and the
    /// column of a doubleton equation (`−d_kept/q`), in the order in which the postsolve undoes the
    /// steps. `verification/lean/CarriedMiss.lean` has the formulas. A dominated column (rule P4)
    /// carries nothing: its reduced cost is a sum over rows, and a wrong sign within the tolerance
    /// of a row's dual becomes one of any size there.
    ///
    /// A miss of the point can change its place. `splitMergedColumn` puts a merged column whose
    /// value is beyond the merged range, by e, on the end of the range, and each row that the
    /// column is in moves by its entry times e (`the_split_moves_a_row_by_what_it_cuts_off`; 2.2e-11
    /// beside an entry of 1.2e5 was 2.7e-6 in the row of a healthy vertex). The rows carry that where
    /// it is no more than the checker of §13.4 lets a point miss them by, `Violation.reportThreshold`
    /// times max(1, |side|); more than that is held against the postsolve.
    ///
    /// O(stored entries, rows and columns of the reduced problem + rows, columns and steps).
    package func carriedMisses(
        x: [Double], y: [Double], status: [BasisStatus], tolerances: Tolerances
    ) -> CarriedMisses? {
        guard reduced.scaling == nil, x.count == reduced.n, y.count == reduced.m, status.count == reduced.n + reduced.m,
            x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite)
        else { return nil }
        let answer = MeasuredAnswer(
            of: reduced, x: x, y: y, d: reduced.reducedCosts(forDuals: y), status: status, tolerances: tolerances)
        let n = original.n
        var carried = CarriedMisses(
            excess: [Double](repeating: 0, count: n + original.m),
            reducedCost: [Double](repeating: 0, count: n + original.m))
        for (j, origin) in columnOrigin.enumerated() {
            (carried.excess[Int(origin)], carried.reducedCost[Int(origin)]) = answer.miss(ofColumn: j)
        }
        for (i, origin) in rowOrigin.enumerated() {
            (carried.excess[n + Int(origin)], carried.reducedCost[n + Int(origin)]) = answer.miss(ofRow: i)
        }
        for step in steps.reversed() {
            switch step {
            case .slackColumn(let column, let row, let coefficient, _, _, _, _):
                carried.reducedCost[column] = -coefficient * carried.reducedCost[n + row]
            case .mergedColumn(let kept, let removed, let ratio, _, _, _, _):
                carried.reducedCost[removed] = ratio * carried.reducedCost[kept]
            case .singletonRow(let row, let column, let coefficient, _, _):
                carried.reducedCost[n + row] = carried.reducedCost[column] / coefficient
            case .duplicateRow(let kept, let removed, let ratio, _, _):
                carried.reducedCost[n + removed] = carried.reducedCost[n + kept] / ratio
            case .doubleton(_, let removed, let kept, let record):
                carried.reducedCost[removed] = -carried.reducedCost[kept] / record.ratio
            case .fixedColumn, .emptyColumn, .emptyRow, .redundantRow, .relaxedRowSide, .forcingRow, .dominatedColumn,
                .freeColumnSingleton:
                continue
            }
        }
        carryWhatTheSplitsCutOff(&carried)
        return carried
    }

    /// Moves the excess of the merged columns of the reduced problem to the rows they are in.
    private func carryWhatTheSplitsCutOff(_ carried: inout CarriedMisses) {
        var isMerged = [Bool](repeating: false, count: original.n)
        for case .mergedColumn(let kept, _, _, _, _, _, _) in steps { isMerged[kept] = true }
        var moved = [Double](repeating: 0, count: original.m)
        for origin in columnOrigin where isMerged[Int(origin)] && carried.excess[Int(origin)] > 0 {
            let j = Int(origin)
            for p in original.a.colStart[j]..<original.a.colStart[j + 1] {
                moved[Int(original.a.rowIndex[p])] += Swift.abs(original.a.values[p]) * carried.excess[j]
            }
            carried.excess[j] = 0
        }
        for i in 0..<original.m where moved[i] > 0 {
            // The side nearer to 0 has the smaller allowance. A row without a side cannot be missed.
            let side = Swift.min(Swift.abs(original.rl[i]), Swift.abs(original.ru[i]))
            if moved[i] <= Violation.reportThreshold * Swift.max(1, side) { carried.excess[original.n + i] += moved[i] }
        }
    }
}

extension CompiledLP {
    /// This problem without its scale factors: the same numbers, as a problem of its own. What
    /// comes back through a presolve of a problem that arrived scaled is in those numbers,
    /// and so is measured, and solved again, on this copy (step 3's review, finding 1).
    package var withoutScaleFactors: CompiledLP {
        guard scaling != nil else { return self }
        return CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns,
            names: names, scaling: nil, transpose: aT)
    }

    /// Measures an answer of this problem, the point `x`, the row duals `y`, the reduced costs
    /// `d` (n for the columns, then m for the rows, where a row's is its dual:
    /// `reducedCosts(forDuals:)`) and the statuses of a basis, all in the minimization form.
    /// `nil` when every bound and every reduced-cost sign holds, no reduced cost is off its
    /// bound and the statuses name as many basic entries as there are rows.
    ///
    /// A violation counts when it exceeds the feasibility tolerance times max(1, t), where t
    /// is the sum of the magnitudes of the terms the quantity is computed from: |x_j| for a
    /// column bound, the sum of |a_ij x_j| for a row, |c_j| plus the sum of |a_ij y_i| for a
    /// column's reduced cost, |y_i| for a row's. So the tolerance is absolute for quantities
    /// of size up to 1, as documented, and relative beyond, where an absolute 1e-7 lies below
    /// rounding. The sign rule is the engine's (`SimplexEngine.dualInfeasibility`): at its
    /// lower bound a reduced cost must not be negative, at its upper bound not positive, on a
    /// free nonbasic column it must vanish; basic and fixed columns have none.
    ///
    /// The two basis tests (step DEF-01.2). `basicCount` counts the `.basic` statuses
    /// against m. `complementarity` asks every column and every row with a reduced cost
    /// beyond the dual allowance above (a row's is its dual) where its value is, the row's
    /// being its activity: a positive reduced cost pays for the lower bound and a negative
    /// one for the upper bound, so the value must be at that bound, within the primal
    /// allowance above; a bound that is not finite cannot be rested on. The statuses are
    /// not read for it: a basic column with a reduced cost is asked like any other, and a
    /// nonbasic one that was moved off its bound is found by its value.
    ///
    /// With `quotients` the measure takes back what is rounding (`MeasuredAnswer.takeBack` says
    /// what, how much and why): what a presolve's postsolve made of an error within the
    /// reduced answer's tolerances, or of its rounding, by dividing by an entry of the matrix
    /// (the values and the duals of `Presolve.postsolveQuotients`; an answer that came through
    /// no postsolve has an empty list), and the dual that is left on a basic row. Without it, the
    /// default, the answer is measured as it stands.
    ///
    /// With `carried`, what a reduced answer missed before the postsolve expanded it, the measure
    /// asks what the postsolve has to answer for. A place counts where its value is further beyond a
    /// bound, or further from the bound its reduced cost names, than the carried excess by more than
    /// the primal allowance above, and where its reduced cost is not the carried one within the dual
    /// allowance above. So where the reduced
    /// answer misses nothing it is the measure as it is, and elsewhere what the postsolve added at
    /// the place is held against the tolerance, however large the carried part
    /// (`an_addition_is_seen_whatever_was_carried`, `what_was_carried_starts_nothing` in
    /// `verification/lean/CarriedMiss.lean`). A count that is off was carried by nothing.
    ///
    /// An answer with a value that is not finite violates everything it is measured for
    /// (`primal`, `dual` and `complementarity` are infinite; the count is the count). Arrays
    /// that do not fit this problem are not an answer to it and are not measured: `nil`.
    ///
    /// The problem must carry no scale factors of its own (`scaling == nil`), or the values
    /// must be in the space of its numbers: nothing is unscaled here.
    ///
    /// O(stored entries + rows + columns); two arrays of m numbers and one of n, and with
    /// `quotients` one more of each.
    package func optimalityViolation(
        x: [Double], y: [Double], d: [Double], status: [BasisStatus], tolerances: Tolerances,
        quotients: PostsolveQuotients? = nil, carried: CarriedMisses? = nil
    ) -> OptimalityViolation? {
        guard x.count == n, y.count == m, d.count == n + m, status.count == n + m else { return nil }
        var basic = 0
        for entry in status where entry == .basic { basic += 1 }
        guard x.allSatisfy(\.isFinite), y.allSatisfy(\.isFinite), d.allSatisfy(\.isFinite) else {
            return OptimalityViolation(
                primal: .infinity, dual: .infinity, complementarity: .infinity, basicCount: basic - m)
        }
        var answer = MeasuredAnswer(of: self, x: x, y: y, d: d, status: status, tolerances: tolerances)
        if let quotients { answer.takeBack(quotients) }
        var worst = OptimalityViolation(basicCount: basic - m)
        func note(
            _ found: (primal: Double, dual: Double, complementarity: Double), at place: Int,
            allowed: (primal: Double, dual: Double), value: Double, lower: Double, upper: Double
        ) {
            var found = found
            if let carried {
                let room = carried.excess[place] + allowed.primal
                if found.primal <= room { found.primal = 0 }
                if Swift.abs(value - (answer.d[place] > 0 ? lower : upper)) <= room { found.complementarity = 0 }
                // Beside the reduced cost as it stands, before anything was taken back.
                let before = carried.reducedCost[place]
                if before != 0, Swift.abs(d[place] - before) <= allowed.dual { (found.dual, found.complementarity) = (0, 0) }
            }
            worst.primal = Swift.max(worst.primal, found.primal)
            worst.dual = Swift.max(worst.dual, found.dual)
            worst.complementarity = Swift.max(worst.complementarity, found.complementarity)
        }
        for j in 0..<n {
            note(
                answer.violation(ofColumn: j), at: j, allowed: answer.limits(ofColumn: j), value: x[j], lower: xl[j],
                upper: xu[j])
        }
        for i in 0..<m {
            note(
                answer.violation(ofRow: i), at: n + i, allowed: answer.limits(ofRow: i), value: answer.activity[i],
                lower: rl[i], upper: ru[i])
        }
        guard worst.primal > 0 || worst.dual > 0 || worst.complementarity > 0 || basic != m else { return nil }
        return worst
    }

    /// Whether an answer of this problem, its values finite and in the form in which
    /// `optimalityViolation` takes them, leaves it open that the problem is unbounded: a
    /// reduced cost or a row's dual beyond what that measure allows it leans on a bound that
    /// is not there.
    ///
    /// The multipliers of an answer put a floor under the objective where each of them leans on a
    /// bound (`weak_duality`, `dualBound_none_iff` in `verification/lean/DualBound.lean`), and a
    /// problem with a floor is not unbounded (`not_unbounded_of_lower` in `RayCheck.lean`). One
    /// within its allowance is let pass, as in every answer that holds: it can be the rounding of
    /// a zero. (`dualBound` has an allowance that does not grow with the terms of a reduced cost;
    /// beside terms of 1e9 their rounding alone is beyond it.) So is a row's dual that is
    /// nothing to the columns of the row: they are asked with 0 in its place
    /// (`MeasuredAnswer.takeBack`, 3). False for arrays that do not fit. O(stored entries + rows
    /// + columns).
    package func leavesUnboundedOpen(x: [Double], y: [Double], d: [Double], tolerances: Tolerances) -> Bool {
        guard x.count == n, y.count == m, d.count == n + m else { return false }
        // Complementarity reads no status. Every value is off a bound that is not there, so it
        // has each reduced cost that names one.
        var answer = MeasuredAnswer(
            of: self, x: x, y: y, d: d, status: [BasisStatus](repeating: .basic, count: n + m), tolerances: tolerances)
        answer.takeBack(PostsolveQuotients())
        for j in 0..<n where !(answer.d[j] > 0 ? xl[j] : xu[j]).isFinite {
            if answer.violation(ofColumn: j).complementarity > 0 { return true }
        }
        for i in 0..<m where !(answer.d[n + i] > 0 ? rl[i] : ru[i]).isFinite {
            if answer.violation(ofRow: i).complementarity > 0 { return true }
        }
        return false
    }
}

/// An answer beside its problem, with the sums its measure reads, and the rules of
/// `CompiledLP.optimalityViolation` for one column and for one row.
struct MeasuredAnswer {
    let lp: CompiledLP
    let x: [Double]
    var y: [Double]
    var d: [Double]
    let status: [BasisStatus]
    let tolerances: Tolerances
    /// The activity of every row, and the sum of the magnitudes of its terms.
    let activity: [Double]
    let rowTerms: [Double]
    /// |c_j| plus the sum of |a_ij y_i|, for every column.
    var columnTerms: [Double]
    /// What "at its bound" allows a column, a row beside the primal allowance: the rounding of
    /// a value that is a quotient (`takeBack`). Empty: nothing.
    var columnRoom: [Double] = []
    var rowRoom: [Double] = []

    /// O(stored entries + rows + columns).
    init(of lp: CompiledLP, x: [Double], y: [Double], d: [Double], status: [BasisStatus], tolerances: Tolerances) {
        var activity = [Double](repeating: 0, count: lp.m)
        var rowTerms = [Double](repeating: 0, count: lp.m)
        var columnTerms = [Double](repeating: 0, count: lp.n)
        for j in 0..<lp.n {
            var terms = Swift.abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                let term = lp.a.values[p] * x[j]
                activity[i] += term
                rowTerms[i] += Swift.abs(term)
                terms += Swift.abs(lp.a.values[p] * y[i])
            }
            columnTerms[j] = terms
        }
        self.lp = lp
        self.x = x
        self.y = y
        self.d = d
        self.status = status
        self.tolerances = tolerances
        self.activity = activity
        self.rowTerms = rowTerms
        self.columnTerms = columnTerms
    }

    /// What the measure allows column `j`: its value beyond a bound, and its reduced cost.
    func limits(ofColumn j: Int) -> (primal: Double, dual: Double) {
        (tolerances.primalFeasibility * Swift.max(1, Swift.abs(x[j])),
            tolerances.dualFeasibility * Swift.max(1, columnTerms[j]))
    }

    /// The same of row `i`: its activity, and its dual.
    func limits(ofRow i: Int) -> (primal: Double, dual: Double) {
        (tolerances.primalFeasibility * Swift.max(1, rowTerms[i]),
            tolerances.dualFeasibility * Swift.max(1, Swift.abs(y[i])))
    }

    /// What column `j` violates: its bounds, the sign of its reduced cost, the bound that sign
    /// names.
    func violation(ofColumn j: Int) -> (primal: Double, dual: Double, complementarity: Double) {
        let allowed = limits(ofColumn: j)
        return (
            Self.beyond(Swift.max(lp.xl[j] - x[j], x[j] - lp.xu[j]), limit: allowed.primal),
            Self.beyond(Self.wrongSign(d[j], status[j]), limit: allowed.dual),
            Self.offBound(
                d[j], limit: allowed.dual, value: x[j], lower: lp.xl[j], upper: lp.xu[j],
                allowed: allowed.primal + (columnRoom.isEmpty ? 0 : columnRoom[j]))
        )
    }

    /// The same of row `i`, whose value is its activity and whose reduced cost is its dual.
    func violation(ofRow i: Int) -> (primal: Double, dual: Double, complementarity: Double) {
        let allowed = limits(ofRow: i)
        return (
            Self.beyond(Swift.max(lp.rl[i] - activity[i], activity[i] - lp.ru[i]), limit: allowed.primal),
            Self.beyond(Self.wrongSign(d[lp.n + i], status[lp.n + i]), limit: allowed.dual),
            Self.offBound(
                d[lp.n + i], limit: allowed.dual, value: activity[i], lower: lp.rl[i], upper: lp.ru[i],
                allowed: allowed.primal + (rowRoom.isEmpty ? 0 : rowRoom[i]))
        )
    }

    /// What column `j` misses, whatever the size: the excess of its value over a bound, and its
    /// reduced cost where that has the sign the status forbids or its value is not at the bound the
    /// sign names (within the primal allowance), else 0.
    func miss(ofColumn j: Int) -> (excess: Double, reducedCost: Double) {
        let isOff = Self.wrongSign(d[j], status[j]) > 0
            || Self.offBound(
                d[j], limit: 0, value: x[j], lower: lp.xl[j], upper: lp.xu[j], allowed: limits(ofColumn: j).primal) > 0
        return (Swift.max(0, lp.xl[j] - x[j], x[j] - lp.xu[j]), isOff ? d[j] : 0)
    }

    /// The same of row `i`.
    func miss(ofRow i: Int) -> (excess: Double, reducedCost: Double) {
        let dual = d[lp.n + i]
        let isOff = Self.wrongSign(dual, status[lp.n + i]) > 0
            || Self.offBound(
                dual, limit: 0, value: activity[i], lower: lp.rl[i], upper: lp.ru[i], allowed: limits(ofRow: i).primal) > 0
        return (Swift.max(0, lp.rl[i] - activity[i], activity[i] - lp.ru[i]), isOff ? dual : 0)
    }

    /// `excess` when it is above `limit`, else 0; infinity for one that is not a number.
    private static func beyond(_ excess: Double, limit: Double) -> Double {
        if excess <= limit { return 0 }
        return excess.isNaN ? .infinity : excess
    }

    private static func wrongSign(_ reducedCost: Double, _ status: BasisStatus) -> Double {
        switch status {
        case .atLower: return -reducedCost
        case .atUpper: return reducedCost
        case .free: return Swift.abs(reducedCost)
        case .basic, .fixed: return 0
        }
    }

    /// The size of `reducedCost` when it is beyond `limit` and `value` is not within `allowed`
    /// of the bound its sign names, else 0.
    private static func offBound(
        _ reducedCost: Double, limit: Double, value: Double, lower: Double, upper: Double, allowed: Double
    ) -> Double {
        if Swift.abs(reducedCost) <= limit { return 0 }
        let named = reducedCost > 0 ? lower : upper
        return Swift.abs(value - named) <= allowed ? 0 : Swift.abs(reducedCost)
    }

    /// |c_j| plus the sum of |a_ij y_i| again, for the duals as they are now.
    func terms(ofColumn j: Int) -> Double {
        var terms = Swift.abs(lp.c[j])
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
            terms += Swift.abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])])
        }
        return terms
    }
}
