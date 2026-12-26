// The test a point passes before it becomes an incumbent (specification §9.5).

import ZTronLPCore

/// What a point must satisfy to become an incumbent. It is measured on the search's working
/// problem, unscaled, so it holds whatever scaling the node engine applies. Where the presolve
/// freed a side of that problem, the side counts too (`TreeSearch.isFeasible`). One point can become
/// an incumbent without it: that of a leaf the search would have to give up on, where the final
/// check passes it and this rule refuses it in no row of integer columns alone
/// (`TreeSearch.takenAsTheFinalCheckDoes`, `FinalCheck.isTakenByTheSearch`). Neither way takes a point whose whole
/// values the continuous columns of a row cannot complete (`takes(_:on:feasibility:)`).
enum IncumbentRule {
    /// Allowance for rounding, relative to the magnitudes a value is computed from (the sum of
    /// |aᵢⱼ·xⱼ| for a row activity, |bound| for a column): 1e4 units in the last place. It keeps
    /// a feasible point with large values from being rejected for the rounding of A·x or of the
    /// LP solve behind it; at 2.2e-12 it stays below one unit of integer data up to 4.5e11. A row
    /// whose columns are all integer columns has no LP solve behind it, and an allowance of its own
    /// (`IntegerRow.allowance`).
    static var roundoff: Double { BranchAndBoundConstants.roundoff }

    /// Whether `point` may become an incumbent of `lp`: every value finite, every integer
    /// column exactly integral, every column bound met within `feasibility` (absolute, plus
    /// rounding), every row bound met within `feasibility` in the model's units and in the
    /// row's own units (the row divided by its largest coefficient), plus rounding: `roundoff`
    /// times its magnitude, Σⱼ |aᵢⱼ·xⱼ| as computed. A row of integer columns alone has another allowance
    /// in place of that one: how its side is read, 1e-6 or two units in the last place and less than half a
    /// step (`IntegerRow.reading`), and what that sum can round by, which in whole numbers below 2⁵³ is
    /// nothing (`IntegerRow.allowance`). A point one unit beyond a side of whole numbers is refused there,
    /// whatever their size. A row with a finite bound is met only where its magnitude is finite:
    /// where it overflows, the allowance for rounding is +∞ and the bound limits nothing. Where
    /// it is finite, the activity as computed is finite too (G3 of
    /// `verification/lean/KnapsackGuards.lean`). A row without a finite bound is tested as
    /// before, whatever its magnitude.
    ///
    /// `modelRows` says how many rows of `lp`, from the first, are a model's own as it was given: the
    /// allowance of integer rows is for these (`TreeSearch.modelRows`). In the others, and in all
    /// of them for the final check of an answer (`FinalCheck.refusal`), `roundoff` stands.
    static func admits(
        _ point: [Double], on lp: CompiledLP, feasibility: Double, modelRows: Int = .max
    ) -> Bool {
        guard point.count == lp.n else { return false }
        for column in lp.integerColumns {
            let v = point[Int(column)]
            if v != v.rounded() { return false }
        }
        for j in 0..<lp.n {
            let v = point[j]
            guard v.isFinite else { return false }
            if v < lp.xl[j] - (feasibility + roundoff * Swift.abs(lp.xl[j])) { return false }
            if v > lp.xu[j] + (feasibility + roundoff * Swift.abs(lp.xu[j])) { return false }
        }
        var activity = [Double](repeating: 0, count: lp.m)
        var magnitude = [Double](repeating: 0, count: lp.m)
        var largest = [Double](repeating: 0, count: lp.m)
        let a = lp.a
        for j in 0..<lp.n {
            let v = point[j]
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                let term = a.values[p] * v
                activity[i] += term
                magnitude[i] += Swift.abs(term)
                largest[i] = Swift.max(largest[i], Swift.abs(a.values[p]))
            }
        }
        var isInteger: [Bool] = []
        for i in 0..<lp.m {
            if lp.rl[i].isFinite || lp.ru[i].isFinite, !magnitude[i].isFinite { return false }
            // A row without coefficients has no units of its own.
            let unit = largest[i] > 0 ? Swift.min(1, largest[i]) : 1
            // Only a row that needs more than the tolerance is asked what its columns are.
            let tolerance = feasibility * unit
            if i < modelRows, !(activity[i] >= lp.rl[i] - tolerance && activity[i] <= lp.ru[i] + tolerance) {
                if isInteger.isEmpty { isInteger = lp.integerMask() }
                if let row = IntegerRow(i, of: lp, isInteger: isInteger) {
                    if row.side(on: lp, beyondAt: (activity[i], magnitude[i]), feasibility: feasibility) != nil { return false }
                    continue
                }
            }
            let slack = feasibility * unit + roundoff * magnitude[i]
            if !(activity[i] >= lp.rl[i] - slack && activity[i] <= lp.ru[i] + slack) { return false }
        }
        return true
    }
}

extension CompiledLP {
    /// This problem, the one a search works on after the bounds-only presolve, with the sides given
    /// back that rule P2 freed in `given`, the problem it was made of; `nil` where P2 freed none.
    /// A point is judged on it, and a leaf whose point only such a side refuses is solved whole on it
    /// (`TreeSearch.unfreed`).
    ///
    /// Every point inside the column bounds holds a freed side, so a node LP does without it
    /// (`verification/lean/BoundRulesAsBounds.lean`,
    /// `freed_sides_redundant_over_box_same_mfeasible`). But an LP point, and one that the rule for
    /// incumbents takes, may stand outside a bound by the tolerance, and it misses the side by that
    /// much times the coefficient (`verification/lean/RemovedRows.lean`,
    /// `columns_within_tolerance_are_not_enough`): `1000·x + 1000·y ≥ 0`, freed over x, y ≥ 0, is
    /// missed by 9e-5 at x = −9e-8, and the problem as given refuses the point. y = 9e-8 would
    /// make up for it, but with the side gone nothing kept y off its bound, and rule P4 has fixed it
    /// there. So a continuous column of a freed row that the presolve fixed has the bounds it was
    /// given again, beside the value it was fixed at.
    ///
    /// All of this only adds to the points of this problem: a lower bound on the objective over the
    /// result is one over this problem. The rows below those of `given`, the cuts, stay.
    func givingBackFreedSides(of given: CompiledLP) -> CompiledLP? {
        var (rl, ru, xl, xu) = (rl, ru, xl, xu)
        var isFreed = [Bool](repeating: false, count: m)
        for i in 0..<Swift.min(m, given.m) {
            if rl[i] == -.infinity, given.rl[i] > -.infinity { (rl[i], isFreed[i]) = (given.rl[i], true) }
            if ru[i] == .infinity, given.ru[i] < .infinity { (ru[i], isFreed[i]) = (given.ru[i], true) }
        }
        guard isFreed.contains(true) else { return nil }
        let isInteger = integerMask()
        for j in 0..<n where !isInteger[j] && xl[j] == xu[j] && given.xl[j] < given.xu[j] {
            if a.rowIndex[a.colStart[j]..<a.colStart[j + 1]].contains(where: { isFreed[Int($0)] }) {
                (xl[j], xu[j]) = (Swift.min(xl[j], given.xl[j]), Swift.max(xu[j], given.xu[j]))
            }
        }
        return CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns,
            names: names, scaling: scaling, transpose: aT)
    }
}
